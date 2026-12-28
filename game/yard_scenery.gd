extends Node3D
## Yards that look used (docs/yard-scenery.md): rakes stabled on the yard roads laid
## in R109 (Ernakulam Jn's pit lines behind the headshunt, Shoranur Jn's yard roads),
## a pit-line shed with inspection pits, a coach-washing apron with water standposts,
## high-mast lighting, walkways, a yard office and stacked materials. Render only:
## nothing here is simulated, and nothing stands on a track the simulation uses.
##
## Only roads that the simulation passes over are filled: stabling roads behind a
## headshunt (depots marked `shunt`, sim/depot_starts.gd and sim/depot_workings.gd
## skip them) while the shunting move is off (no yard in w.scenery.shunt_yards, the
## default: docs/yards.md). A yard the move works stays empty. tests/test_yard_scenery.gd
## proves the installed day never uses a filled road.
##
## Cost: each yard is one node built on a worker thread when the camera comes within
## BUILD_RANGE (on the spot behind the loading screen), freed beyond FREE_RANGE. Its
## geometry is a few merged batches by material, the stock one MultiMesh per fleet
## model (game/yard_stock.gd); everything fades by distance (never pops). At night the
## mast lamps are emissive with glow points (the station lamps' own materials) and a
## pool of light under each mast is a decal's emission, not a light.
const Stock := preload("res://game/yard_stock.gd")
const MeshBuilder := preload("res://game/geographic_mesh.gd")
const BUILD_RANGE := 3400.0
const FREE_RANGE := 4600.0
const STOCK_RANGE := 2400.0
const FAR_RANGE := 2600.0
const GROUND_RANGE := 1500.0
const DETAIL_RANGE := 520.0
const FADE := 260.0
const RAIL_TOP := .5
const SLAB := .345           # apron and walkway top over the formation: the rail foot
const FOUL := 4.0            # track centres closer than this: the fouling point
const MAST_HEIGHT := 24.0
const POOL_RADIUS := 38.0
const POOL_ENERGY := .42     # the pools' emission at full night (decals, no light)
const FLOOD := .1           # the stock's own colour as emission at full night (yard_stock.gdshader)
const LAMP := Color(1.0, .9, .74)
## The yards and what stands in them. Roads: [model, count] laid from `from` metres
## off the dead end towards the turnout (["gap", m] leaves a space); a model ending
## in "~" stands the other way round. `shed`, `apron`: metres along the first road;
## `masts`: metres along the outer road on the outer side.
const YARDS := {
	"ERS": {name = "Ernakulam Jn coaching depot", kind = "pit",
		roads = {
			"ERS_DEPOT_CY_ROAD_1": {from = 16.0, rake = [["lhb_gs", 2], ["lhb_sl", 10], ["lhb_3a", 6], ["lhb_2a", 3], ["lhb_gs", 1]]},
			"ERS_DEPOT_CY_ROAD_2": {from = 140.0, rake = [["icf_gs", 2], ["icf_sl", 7], ["icf_2s", 5], ["icf_gs", 2], ["ir_wdm3d", 1]]}},
		apron = [10.0, 236.0], shed = [262.0, 478.0], masts = [64.0, 318.0, 566.0], office = true},
	"SRR": {name = "Shoranur Jn yard", kind = "yard",
		roads = {
			"SRR_DEPOT_SY_ROAD_1": {from = 22.0, rake = [["lhb_gs", 2], ["lhb_sl", 8], ["lhb_3a", 4], ["lhb_2a", 1], ["lhb_gs", 1], ["wap7~", 1]]},
			"SRR_DEPOT_SY_ROAD_2": {from = 46.0, rake = [["ir_memu_dmc", 8]]},
			"SRR_DEPOT_SY_ROAD_3": {from = 12.0, rake = [["wag9", 1], ["gap", 34.0], ["icf_gs", 2], ["icf_sl", 6], ["icf_gs", 2]]}},
		masts = [60.0, 250.0, 430.0], office = true},
}

var world: RailWorld
var wv
var origin := Vector3.ZERO
var yards: Array = []          # plan(world) entries, with node/task/state added
var _clock := 0.0
var _night := -1.0
var _pool_texture: GradientTexture2D

# --- Plan (pure data, no rendering: the test reads it) -----------------------------

## Every yard that is drawn: {code, name, kind, roads, filled, vehicles, items, anchor}.
## `filled`: the roads stock stands on. `vehicles`: {model, edge, s, reverse}.
## `items`: furniture {kind, at (absolute), forward, ...}. `rows`: overhead-line support
## chainages (game/geographic_ohe_layout.gd) that masts and shed columns keep clear of.
static func plan(w: RailWorld, rows: PackedFloat64Array = PackedFloat64Array()) -> Array:
	var out := []
	var worked: Dictionary = w.scenery.get("shunt_yards", {})
	for code: String in YARDS:
		var spec: Dictionary = YARDS[code]
		# The shunting move puts rakes on these roads (sim/shunt.gd): leave them to it.
		if worked.has(code):continue
		var roads := []
		for id: String in spec.roads:
			if w.graph.edges.has(id) and w.depots.has(id) and bool(w.depots[id].get("shunt", false)):roads.append(id)
		if roads.is_empty():continue
		var yard := {code = code, name = spec.name, kind = spec.kind, roads = roads, filled = [], vehicles = [], items = []}
		var g: TrackGraph = w.graph
		var mid: Vector3 = g.position(roads[0], g.edges[roads[0]].length * .5)
		yard.anchor = Vector3(roundf(mid.x), roundf(mid.y), roundf(mid.z))
		var others := _nearby_edges(g, mid, roads)
		yard.others = others
		# Spatial indexes for the clearance checks: the railway's other tracks, each road.
		yard.near_others = index(g, others)
		yard.near_road = {}
		for id: String in roads:yard.near_road[id] = index(g, [id])
		# Which way is out of the yard from each road: away from its neighbours in it.
		var out_side := {}
		for id: String in roads:
			var f := _frame(g, id, g.edges[id].length * .5)
			var lean := 0.0
			for other: String in roads:
				if other == id:continue
				var q: Vector3 = g.position(other, g.edges[other].length * .5)
				lean += signf((q - f.p).dot(f.r))
			out_side[id] = -signf(lean) if lean != 0.0 else 1.0
		yard.out_side = out_side
		for id: String in roads:
			var road: Dictionary = spec.roads[id]
			# Up to its fouling point with any other track, the yard's own included.
			var end := _usable_end(g, yard, id)
			var s: float = road.from
			var placed := false
			for group: Array in road.rake:
				var model: String = str(group[0])
				if model == "gap":
					s += float(group[1]); continue
				var reverse := model.ends_with("~")
				model = model.trim_suffix("~")
				if not Stock.PROFILES.has(Stock.family(model)):continue
				for k in int(group[1]):
					var length := Stock.pitch(model)
					if s + length > end:break
					# A multiple unit's two-car units couple cab to cab, cabs outward.
					var turned := reverse != (model == "ir_memu_dmc" and k % 2 == 1)
					yard.vehicles.append({model = model, edge = id, s = s + length * .5, reverse = turned})
					s += length
					placed = true
			if placed:yard.filled.append(id)
		_furnish(w, yard, spec, rows)
		out.append(yard)
	return out

## Edges near a yard other than its own roads (plan distance checks).
static func _nearby_edges(g: TrackGraph, at: Vector3, own: Array) -> Array:
	var found := []
	var reach := 1500.0
	for id: String in g.edges:
		if id in own:continue
		var e: Dictionary = g.edges[id]
		var pts: PackedVector3Array = e.points
		# No point of an edge lies nearer than its first point less its length.
		if Vector2(pts[0].x - at.x, pts[0].z - at.z).length() - float(e.length) > reach:continue
		for p: Vector3 in pts:
			if absf(p.x - at.x) < reach and absf(p.z - at.z) < reach:
				found.append(id);break
	return found

const CELL := 16.0
## A grid of the plan segments of `edges`, for clearance(): {segs, bins}.
static func index(g: TrackGraph, edges: Array) -> Dictionary:
	var segs := PackedVector2Array()
	var bins := {}
	for id: String in edges:
		var pts: PackedVector3Array = g.edges[id].points
		for i in range(1, pts.size()):
			var a := Vector2(pts[i - 1].x, pts[i - 1].z); var b := Vector2(pts[i].x, pts[i].z)
			var n := segs.size() / 2
			segs.append(a); segs.append(b)
			for x in range(floori(minf(a.x, b.x) / CELL), floori(maxf(a.x, b.x) / CELL) + 1):
				for z in range(floori(minf(a.y, b.y) / CELL), floori(maxf(a.y, b.y) / CELL) + 1):
					var key := Vector2i(x, z)
					if not bins.has(key):bins[key] = PackedInt32Array()
					bins[key].append(n)
	return {segs = segs, bins = bins}

## Plan distance from `p` to the nearest segment of an index, or REACH when none is
## that near (every check here asks about a few metres).
const REACH := 24.0
static func clearance(near: Dictionary, p: Vector3) -> float:
	var q := Vector2(p.x, p.z)
	var best := REACH
	var segs: PackedVector2Array = near.segs
	var c := Vector2i(floori(q.x / CELL), floori(q.y / CELL))
	var seen := {}
	for x in range(c.x - 2, c.x + 3):
		for z in range(c.y - 2, c.y + 3):
			for n: int in near.bins.get(Vector2i(x, z), PackedInt32Array()):
				if seen.has(n):continue
				seen[n] = true
				best = minf(best, q.distance_to(Geometry2D.get_closest_point_to_segment(q, segs[n * 2], segs[n * 2 + 1])))
	return best

## Plan distance from `p` to the yard's own roads (all of them, or all but `except`).
static func _own(yard: Dictionary, p: Vector3, except: String = "") -> float:
	var best := REACH
	for id: String in yard.near_road:
		if id != except:best = minf(best, clearance(yard.near_road[id], p))
	return best

## How far from its dead end a road may hold stock: up to its fouling point, where
## another track comes within FOUL metres (its turnout), less a few metres.
static func _usable_end(g: TrackGraph, yard: Dictionary, id: String) -> float:
	var e: Dictionary = g.edges[id]
	var s := 0.0
	while s < e.length:
		var p: Vector3 = g.position(id, s)
		if minf(clearance(yard.near_others, p), _own(yard, p, id)) < FOUL:return maxf(0.0, s - 4.0)
		s += 2.0
	return e.length - 4.0

## Position, forward (level) and right on a road.
static func _frame(g: TrackGraph, id: String, s: float) -> Dictionary:
	var e: Dictionary = g.edges[id]
	s = clampf(s, 0.0, e.length)
	var f: Vector3 = g.tangent(id, s, 1); f.y = 0; f = f.normalized()
	return {p = g.position(id, s), f = f, r = f.cross(Vector3.UP)}

## A point `offset` metres out of the yard (+) or into it (-) from road `id` at `s`.
static func _beside(g: TrackGraph, yard: Dictionary, id: String, s: float, offset: float) -> Vector3:
	var f := _frame(g, id, s)
	return f.p + f.r * float(yard.out_side[id]) * offset

## Chainage of a point of a road (for the overhead-line rows).
static func _chainage(g: TrackGraph, id: String, s: float) -> float:
	var e: Dictionary = g.edges[id]
	return lerpf(e.chainage_start, e.chainage_end, clampf(s / e.length, 0.0, 1.0))

## `s` moved off the overhead-line support rows by at least `keep` metres.
static func _off_rows(g: TrackGraph, id: String, s: float, rows: PackedFloat64Array, keep: float) -> float:
	if rows.is_empty():return s
	var e: Dictionary = g.edges[id]
	var per := absf(e.chainage_end - e.chainage_start) / maxf(1.0, e.length)
	if per < .5:return s
	for attempt in 6:
		var c := _chainage(g, id, s)
		var k := rows.bsearch(c)
		var near := INF
		var row := 0.0
		for j in [k - 1, k]:
			if j >= 0 and j < rows.size() and absf(rows[j] - c) < near:near = absf(rows[j] - c); row = rows[j]
		if near >= keep:return s
		s += (keep - near + .5) * (1.0 if c >= row else -1.0) / per * signf(e.chainage_end - e.chainage_start)
	return s

## The yard's furniture as data, every piece checked clear of the tracks the railway
## uses (`others`): standing things at least 3.2 m from a track centre, ground slabs
## clear of other tracks' sleepers.
static func _furnish(w: RailWorld, yard: Dictionary, spec: Dictionary, rows: PackedFloat64Array) -> void:
	var g: TrackGraph = w.graph
	var roads: Array = yard.roads
	var others: Array = yard.others
	var items: Array = yard.items
	var first: String = roads[0]
	var last: String = roads[-1]
	# Standing things: `room` from every track the railway uses, `own` from the yard's roads.
	var stand := func(p: Vector3, room: float, own: float = 2.9) -> bool:
		return clearance(yard.near_others, p) >= room and _own(yard, p) >= own
	# Metres along the first road, on another road (the roads' dead ends differ).
	var on := func(id: String, s: float) -> float:
		return s if id == first else _closest_s(g, id, g.position(first, s))
	if spec.kind == "pit":
		# Both pit roads: concrete apron with drains (washing) towards the dead ends, the
		# shed with inspection pits over the middle.
		for id: String in roads:
			var end: float = g.edges[id].length - 40.0
			if spec.has("apron"):
				var s0: float = on.call(id, spec.apron[0]); var s1: float = minf(on.call(id, spec.apron[1]), end)
				if s1 - s0 > 20.0:items.append({kind = "apron", road = id, s0 = s0, s1 = s1, out = yard.out_side[id]})
			if spec.has("shed"):
				var s0: float = on.call(id, spec.shed[0]); var s1: float = minf(on.call(id, spec.shed[1]), end)
				if s1 - s0 > 20.0:items.append({kind = "pits", road = id, s0 = s0, s1 = s1, out = yard.out_side[id]})
		if spec.has("apron"):
			# Water standposts on the walkways, one a coach length: between the pit roads
			# and outside the outer one.
			var s: float = spec.apron[0] + 8.0
			while s < spec.apron[1] - 4.0:
				for pair in [[first, -2.65], [last, 2.55]]:
					var id: String = pair[0]
					var at: float = on.call(id, s)
					if at < 4.0:continue
					var p := _beside(g, yard, id, at, pair[1])
					if stand.call(p, 2.6, 2.45):items.append({kind = "standpost", at = p, forward = _frame(g, id, at).f})
				s += 23.0
		if spec.has("shed") and roads.size() >= 2:
			# One line of columns between the two pit roads: the outer pit road lies too
			# close to the running road beside it for columns outside it.
			var columns := []
			var s: float = spec.shed[0]
			while s <= spec.shed[1] + .1:
				var at := _off_rows(g, first, s, rows, 2.2)
				var a := _frame(g, first, at)
				var b := _frame(g, last, _closest_s(g, last, a.p))
				var p: Vector3 = (a.p + b.p) * .5
				if stand.call(p, 3.0, 2.45):columns.append({at = p, forward = a.f, across = (b.p - a.p).normalized(), s = at})
				s += 9.0
			if columns.size() >= 3:
				items.append({kind = "shed", columns = columns, half = 4.6, eave = 9.7, ridge = 10.4})
		# A walkway outside the outer pit road (beside the inner one runs a running road).
		var s := 20.0
		while s < g.edges[last].length - 40.0:
			var p := _beside(g, yard, last, s, 2.9)
			if stand.call(p, 2.1, 2.5):items.append({kind = "walk", at = p, forward = _frame(g, last, s).f, length = 24.0})
			s += 24.0
		# Odds and ends beyond the walkway: oil drums, worn brake blocks.
		for pair: Array in [[96.0, "drums"], [122.0, "blocks"], [556.0, "blocks"], [586.0, "drums"]]:
			var p := _beside(g, yard, last, pair[0], 4.4)
			if stand.call(p, 3.1, 3.4):items.append({kind = pair[1], at = p, forward = _frame(g, last, pair[0]).f})
	else:
		# Stabling roads: a walkway beside the outer road, standposts between roads.
		var s := 30.0
		while s < g.edges[last].length - 30.0:
			var p := _beside(g, yard, last, s, 2.9)
			if stand.call(p, 2.1, 2.5):items.append({kind = "walk", at = p, forward = _frame(g, last, s).f, length = 24.0})
			s += 24.0
		for i in range(1, roads.size()):
			var a: String = roads[i - 1]; var b: String = roads[i]
			s = 40.0
			while s < minf(g.edges[a].length, g.edges[b].length) - 40.0:
				var pa: Vector3 = g.position(a, s)
				var pb: Vector3 = g.position(b, _closest_s(g, b, pa))
				if pa.distance_to(pb) > 5.0:
					var p := (pa + pb) * .5
					if stand.call(p, 2.6, 2.45):items.append({kind = "standpost", at = p, forward = _frame(g, a, s).f})
				s += 47.0
	# High masts on the outer side, clear of the overhead-line rows.
	for m: float in spec.get("masts", []):
		for room in [3.9, 5.0, 6.5, 8.0]:
			var at := _off_rows(g, last, m, rows, 3.0)
			var p := _beside(g, yard, last, at, room)
			if stand.call(p, 3.4, 3.0):
				var f := _frame(g, last, at)
				items.append({kind = "mast", at = p, forward = f.f, inward = -f.r * float(yard.out_side[last]), height = MAST_HEIGHT});break
	if spec.get("office", false):
		_office(g, yard, items, stand)

## The yard office (a C&W / TXR office: a single-storey flat-roofed cabin) and the
## materials stacked beside it: where there is room, beyond the dead ends or outside.
static func _office(g: TrackGraph, yard: Dictionary, items: Array, stand: Callable) -> void:
	var roads: Array = yard.roads
	var candidates := []
	if yard.kind == "pit":
		# North of the pit roads' dead ends, between the running roads either side.
		var f := _frame(g, roads[0], 0.0)
		var q := _frame(g, roads[-1], 0.0)
		var centre: Vector3 = (f.p + q.p) * .5
		for back in [22.0, 30.0, 40.0, 52.0]:
			candidates.append({at = centre - f.f * back, forward = f.f})
	else:
		var last: String = roads[-1]
		for s in [120.0, 160.0, 200.0, 80.0]:
			for room in [10.0, 12.5]:
				candidates.append({at = _beside(g, yard, last, s, room), forward = _frame(g, last, s).f})
	for c: Dictionary in candidates:
		var right: Vector3 = c.forward.cross(Vector3.UP)
		var ok := true
		for dx in [-4.2, 0.0, 4.2]:
			for dz in [-2.4, 2.4]:
				if not stand.call(c.at + c.forward * dx + right * dz, 3.3):ok = false
		if not ok:continue
		items.append({kind = "office", at = c.at, forward = c.forward})
		# Stacks beside it: sleepers, rails, wheelsets on a stub, oil drums.
		var spots := [[-9.5, 0.0, "sleepers"], [9.5, 0.0, "wheelsets"], [-9.5, 4.2, "drums"], [9.5, 4.0, "rails"], [-9.5, -4.0, "blocks"]]
		for spot: Array in spots:
			var p: Vector3 = c.at + c.forward * float(spot[0]) + right * float(spot[1])
			if stand.call(p, 3.0):items.append({kind = spot[2], at = p, forward = c.forward})
		return

static func _closest_s(g: TrackGraph, id: String, p: Vector3) -> float:
	var e: Dictionary = g.edges[id]
	var pts: PackedVector3Array = e.points
	var best := INF; var s := 0.0
	var q := Vector2(p.x, p.z)
	for i in range(1, pts.size()):
		var a := Vector2(pts[i - 1].x, pts[i - 1].z); var b := Vector2(pts[i].x, pts[i].z)
		var c := Geometry2D.get_closest_point_to_segment(q, a, b)
		var d := q.distance_squared_to(c)
		if d < best:
			best = d
			var t := 0.0 if a.distance_squared_to(b) < .0001 else a.distance_to(c) / a.distance_to(b)
			s = lerpf(e.cum[i - 1], e.cum[i], t)
	return s

# --- View --------------------------------------------------------------------------

func setup(w: RailWorld, view) -> void:
	world = w; wv = view; origin = view.coordinate_origin; name = "Yards"
	# TRAIN_GAME_YARD_SCENERY=0 leaves the yards empty (A/B measurements).
	if OS.get_environment("TRAIN_GAME_YARD_SCENERY") == "0":return
	var rows := PackedFloat64Array()
	if view.get("ohe_layout") != null:rows = view.ohe_layout.rows
	for yard: Dictionary in plan(w, rows):
		# Every key the build task sets exists before it starts: a task inserting a key while
		# the main thread reads the dictionary crashes (thread audit, 10 December 2026).
		yard.node = null; yard.task = -1; yard.built = null; yard.pools = []; yard.glows = null
		yards.append(yard)
	var gradient := Gradient.new()
	gradient.set_color(0, Color(1, 1, 1, 1)); gradient.set_color(1, Color(0, 0, 0, 1))
	gradient.add_point(.45, Color(.42, .42, .42, 1))
	_pool_texture = GradientTexture2D.new()
	_pool_texture.gradient = gradient
	_pool_texture.fill = GradientTexture2D.FILL_RADIAL
	_pool_texture.fill_from = Vector2(.5, .5); _pool_texture.fill_to = Vector2(1.0, .5)
	_pool_texture.width = 128; _pool_texture.height = 128

func rebase(coordinate_origin: Vector3) -> void:
	origin = coordinate_origin
	for yard: Dictionary in yards:
		if yard.node != null:yard.node.position = yard.anchor - origin

const OwnThread := preload("res://game/own_thread.gd") # long jobs, not in the shared pool
func _exit_tree() -> void:
	for yard: Dictionary in yards:
		if yard.task >= 0:
			OwnThread.wait_for_task_completion(yard.task); yard.task = -1
			if yard.built != null:yard.built.free(); yard.built = null

func _process(delta: float) -> void:
	if world == null or wv == null:return
	_clock += delta
	var loading: bool = wv.get("loading") == true
	for yard: Dictionary in yards:
		if yard.task >= 0 and OwnThread.is_task_completed(yard.task):
			OwnThread.wait_for_task_completion(yard.task); yard.task = -1
			_attach(yard)
	if _clock < .25 and not loading:return
	_clock = 0.0
	var camera: Vector3 = wv.camera_absolute
	var night: float = 0.0
	if wv.get("day_night") != null and not wv.day_night.state.is_empty():night = float(wv.day_night.state.night)
	for yard: Dictionary in yards:
		var d := Vector2(camera.x - yard.anchor.x, camera.z - yard.anchor.z).length()
		if yard.node == null and yard.task < 0 and d < BUILD_RANGE:
			if loading:
				# Behind the loading screen: at once, so it is there when the screen lifts.
				_build(yard); _attach(yard)
			else:
				yard.task = OwnThread.add_task(_build.bind(yard), false, "Yard " + yard.code)
		elif yard.node != null and d > FREE_RANGE:
			yard.node.queue_free(); yard.node = null
			yard.pools = []; yard.glows = null
		if yard.node != null:_light(yard, night)
	_night = night

func _attach(yard: Dictionary) -> void:
	if yard.built == null:return
	yard.node = yard.built; yard.built = null
	yard.node.position = yard.anchor - origin
	add_child(yard.node)
	_light(yard, _night if _night >= 0.0 else 0.0, true)

## Night: the pools of light under the masts and the shed's fittings.
func _light(yard: Dictionary, night: float, force: bool = false) -> void:
	if not force and is_equal_approx(night, _night):return
	var level := smoothstep(0.0, .5, night)
	for decal: Decal in yard.get("pools", []):
		decal.visible = level > .02
		decal.emission_energy = POOL_ENERGY * level
	var glows = yard.get("glows")
	if glows is MultiMeshInstance3D:(glows as MultiMeshInstance3D).visible = level > .02
	Stock.set_flood(FLOOD * level)

## Builds a yard's node (a worker thread, or the main thread behind the loading screen).
func _build(yard: Dictionary) -> void:
	var g: TrackGraph = world.graph
	var root := Node3D.new(); root.name = "Yard_" + yard.code
	var anchor: Vector3 = yard.anchor
	_stock(yard, root, g, anchor)
	var batch := MeshBuilder.new()
	var detail := MeshBuilder.new()
	var lamps := []
	for item: Dictionary in yard.items:
		match str(item.kind):
			"apron":_apron(batch, g, item, anchor)
			"pits":_pits(batch, g, item, anchor)
			"walk":_walk(batch, item, anchor)
			"shed":_shed(batch, detail, item, anchor, lamps)
			"mast":_mast(batch, item, anchor, lamps)
			"standpost":_standpost(detail, item, anchor)
			"office":_office_building(batch, detail, item, anchor)
			"sleepers", "rails", "wheelsets", "drums", "blocks":_stack(detail, item, anchor)
	var materials := _materials()
	var ground := Node3D.new(); ground.name = "Works"; root.add_child(ground)
	batch.finish(ground, materials, "Yard")
	for node: GeometryInstance3D in ground.get_children():
		var far: bool = str(node.name).ends_with("_steel") or str(node.name).ends_with("_roof") or str(node.name).ends_with("_galvanised") or str(node.name).ends_with("_lens") or str(node.name).ends_with("_walls")
		_range(node, FAR_RANGE if far else GROUND_RANGE)
		# Flat or hidden under the roof: no shadow draws for them.
		for kind in ["_slab", "_pit", "_grating", "_lens", "_white"]:
			if str(node.name).ends_with(kind):node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var small := Node3D.new(); small.name = "Details"; root.add_child(small)
	detail.finish(small, materials, "YardDetail")
	# Small things: no shadow draws (a draw for each cascade they reach).
	for node: GeometryInstance3D in small.get_children():
		_range(node, DETAIL_RANGE)
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_night_parts(yard, root, lamps, anchor)
	yard.built = root

func _range(node: GeometryInstance3D, end: float) -> void:
	node.visibility_range_end = end
	node.visibility_range_end_margin = FADE if end > 1000.0 else 90.0
	node.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF

## The stabled vehicles: one MultiMesh per model.
func _stock(yard: Dictionary, root: Node3D, g: TrackGraph, anchor: Vector3) -> void:
	var by_model := {}
	for v: Dictionary in yard.vehicles:
		if not Stock.available(v.model):continue
		var half: float = Stock.pitch(v.model) * .3
		var a: Vector3 = g.position(v.edge, maxf(0.0, v.s - half))
		var b: Vector3 = g.position(v.edge, minf(g.edges[v.edge].length, v.s + half))
		var forward := (b - a).normalized()
		if v.reverse:forward = -forward
		var basis := Basis.looking_at(-forward, Vector3.UP)
		var at: Vector3 = (a + b) * .5 + Vector3.UP * RAIL_TOP - anchor
		if not by_model.has(v.model):by_model[v.model] = []
		by_model[v.model].append(Transform3D(basis, at))
	for model: String in by_model:
		var list: Array = by_model[model]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = Stock.mesh(model)
		mm.instance_count = list.size()
		for i in list.size():mm.set_instance_transform(i, list[i])
		var node := MultiMeshInstance3D.new()
		node.name = "Stock_" + model
		node.multimesh = mm
		node.visibility_range_end = STOCK_RANGE
		node.visibility_range_end_margin = FADE
		node.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		root.add_child(node)

## Shared materials: the station and bridge finishes the railway already uses, so the
## yards add no material of their own except the stock's.
func _materials() -> Dictionary:
	var m: Dictionary = wv.materials
	var lens: Material = wv.night_lights.lens_material if wv.get("night_lights") != null else m.get("station_white")
	return {slab = m.get("concrete"), pit = m.get("station_drain"), steel = m.get("bridge_steel"), roof = m.get("roof"),
		galvanised = m.get("ohe_steel"), blue = m.get("bridge_steel_blue"), walls = m.get("paint"), dark = m.get("station_drain"),
		lens = lens, sign = m.get("sign"), red = _red(), iron = m.get("metal"), white = m.get("station_white"),
		grating = m.get("ohe_steel")}

static var _red_material: StandardMaterial3D
static var _red_lock := Mutex.new()
static func _red() -> StandardMaterial3D:
	_red_lock.lock()
	if _red_material == null:
		var made := StandardMaterial3D.new()
		made.albedo_color = Color(.48, .12, .09); made.roughness = .7
		made.vertex_color_use_as_albedo = true
		_red_material = preload("res://game/weather_soak.gd").add(made, .3)
	_red_lock.unlock()
	return _red_material

# --- Pieces (local to the yard's anchor) ------------------------------------------

## A strip along a road between s0 and s1 from lateral `o0` to `o1` (metres, + out of
## the yard), `h` over the formation.
func _strip(batch, kind: String, g: TrackGraph, id: String, yard_out: float, s0: float, s1: float, o0: float, o1: float, h: float, anchor: Vector3, colour: Color = Color.WHITE, step: float = 6.0) -> void:
	var s := s0
	while s < s1 - .01:
		var t := minf(s + step, s1)
		var a := _frame(g, id, s); var b := _frame(g, id, t)
		var ra: Vector3 = a.r * yard_out; var rb: Vector3 = b.r * yard_out
		var up := Vector3.UP * h
		var p0: Vector3 = a.p + ra * o0 + up - anchor; var p1: Vector3 = a.p + ra * o1 + up - anchor
		var p2: Vector3 = b.p + rb * o1 + up - anchor; var p3: Vector3 = b.p + rb * o0 + up - anchor
		batch.quad(kind, p0, p1, p2, p3, Vector3.UP, colour, [Vector2(p0.x, p0.z), Vector2(p1.x, p1.z), Vector2(p2.x, p2.z), Vector2(p3.x, p3.z)])
		s = t

## Washing apron: the track on concrete between and beside the rails, a drain down the
## middle of each road and along each side.
func _apron(batch, g: TrackGraph, item: Dictionary, anchor: Vector3) -> void:
	var id: String = item.road
	var out: float = item.out
	var lift := .0015 if out > 0 else 0.0
	for pair in [[-2.62, -.95], [-.66, .66], [.95, 2.4]]:
		_strip(batch, "slab", g, id, out, item.s0, item.s1, pair[0], pair[1], SLAB + lift, anchor, Color(.92, .9, .86))
	# Drains: a channel down the middle of the road and a grated one along each walkway.
	for pair in [[-.09, .09], [2.12, 2.26], [-2.26, -2.12]]:
		_strip(batch, "grating", g, id, out, item.s0, item.s1, pair[0], pair[1], SLAB + .004 + lift, anchor, Color(.36, .36, .34))

## Inspection pits: the pit between the rails (dark, its lip lighter), concrete floor
## either side to the walkways.
func _pits(batch, g: TrackGraph, item: Dictionary, anchor: Vector3) -> void:
	var id: String = item.road
	var out: float = item.out
	var lift := .0015 if out > 0 else 0.0
	_strip(batch, "pit", g, id, out, item.s0, item.s1, -.52, .52, SLAB + .002 + lift, anchor)
	for pair in [[-.66, -.52], [.52, .66]]:
		_strip(batch, "slab", g, id, out, item.s0, item.s1, pair[0], pair[1], SLAB + .003 + lift, anchor, Color(.55, .55, .53))
	for pair in [[-2.62, -.95], [.95, 2.4]]:
		_strip(batch, "slab", g, id, out, item.s0, item.s1, pair[0], pair[1], SLAB + lift, anchor, Color(.86, .85, .82))

## A length of concrete walkway, 1 m wide.
func _walk(batch, item: Dictionary, anchor: Vector3) -> void:
	var f: Vector3 = item.forward; var r := f.cross(Vector3.UP)
	var c: Vector3 = item.at - anchor + Vector3.UP * .1
	var half: float = item.length * .5
	batch.box("slab", c, Vector3(1.0, .2, item.length - .25), Color(.84, .83, .8), Basis(r, Vector3.UP, -f))

## The pit-line shed: one line of steel columns between the pit roads, a rafter each
## way to the eaves, purlins, a gabled sheet roof above the overhead-line girders,
## gutters, LED high-bay fittings under it.
func _shed(batch, detail, item: Dictionary, anchor: Vector3, lamps: Array) -> void:
	var columns: Array = item.columns
	var half: float = item.half; var eave: float = item.eave; var ridge: float = item.ridge
	for i in columns.size():
		var c: Dictionary = columns[i]
		var base: Vector3 = c.at - anchor
		var across: Vector3 = c.across
		var along: Vector3 = c.forward
		var basis := Basis(across, Vector3.UP, -along)
		batch.box("steel", base + Vector3.UP * (SLAB + ridge * .5 - .2), Vector3(.42, ridge - .4, .32), Color.WHITE, basis)
		batch.box("slab", base + Vector3.UP * (SLAB + .12), Vector3(.9, .3, .8), Color(.8, .79, .76), basis)
		for side: float in [-1.0, 1.0]:
			var top := base + Vector3.UP * (SLAB + ridge - .25)
			var tip := base + across * side * half + Vector3.UP * (SLAB + eave - .05)
			_beam(batch, "steel", top, tip, .2, .5, along)
			# Knee brace from the column to the rafter.
			var knee := base + Vector3.UP * (SLAB + ridge - 2.2)
			_beam(batch, "steel", knee, top.lerp(tip, .38) - Vector3.UP * .2, .12, .14, along)
			# LED high-bay fittings over each pit road, halfway out.
			var lamp: Vector3 = top.lerp(tip, .5) - Vector3.UP * .7
			detail.box("steel", lamp + Vector3.UP * .25, Vector3(.05, .5, .05), Color.WHITE, basis)
			batch.box("galvanised", lamp, Vector3(.55, .14, .55), Color(.5, .5, .5), basis)
			batch.box("lens", lamp - Vector3.UP * .075, Vector3(.46, .02, .46), Color.WHITE, basis)
			lamps.append({at = lamp - Vector3.UP * .1 + anchor, kind = "shed"})
		if i == 0:continue
		var prev: Dictionary = columns[i - 1]
		var pb: Vector3 = prev.at - anchor
		var pacross: Vector3 = prev.across
		# Roof: two pitched sheets, top and underside, purlins and gutters between frames.
		for side: float in [-1.0, 1.0]:
			var r0 := pb + Vector3.UP * (SLAB + ridge + .12)
			var r1 := base + Vector3.UP * (SLAB + ridge + .12)
			var e0 := pb + pacross * side * (half + .25) + Vector3.UP * (SLAB + eave + .1 - .03)
			var e1 := base + across * side * (half + .25) + Vector3.UP * (SLAB + eave + .1 - .03)
			var n := (r1 - r0).cross(e0 - r0).normalized()
			if n.y < 0:n = -n
			batch.quad("roof", r0, r1, e1, e0, n, Color.WHITE)
			# The sheets' underside, lighter than their weathered top.
			batch.quad("white", r0 - Vector3.UP * .03, e0 - Vector3.UP * .03, e1 - Vector3.UP * .03, r1 - Vector3.UP * .03, -n, Color.WHITE)
			for k in range(1, 5):
				var t := float(k) / 4.6
				var a := r0.lerp(e0, t) - Vector3.UP * .12
				var b := r1.lerp(e1, t) - Vector3.UP * .12
				_beam(detail, "galvanised", a, b, .07, .14, n)
			_beam(batch, "galvanised", e0 + pacross * side * .05 - Vector3.UP * .12, e1 + across * side * .05 - Vector3.UP * .12, .22, .2, Vector3.UP)
		_beam(batch, "galvanised", pb + Vector3.UP * (SLAB + ridge + .2), base + Vector3.UP * (SLAB + ridge + .2), .5, .1, Vector3.UP)
		# Bracing in every third bay along the column line.
		if i % 3 == 0:
			_beam(detail, "steel", pb + Vector3.UP * (SLAB + 1.5), base + Vector3.UP * (SLAB + ridge - 2.6), .05, .05, across)
			_beam(detail, "steel", base + Vector3.UP * (SLAB + 1.5), pb + Vector3.UP * (SLAB + ridge - 2.6), .05, .05, across)

## A box beam from a to b, `width` across and `depth` deep, its depth along `up_hint`.
func _beam(batch, kind: String, a: Vector3, b: Vector3, width: float, depth: float, up_hint: Vector3) -> void:
	var along := b - a
	if along.length() < .01:return
	var z := along.normalized()
	var y := (up_hint - z * up_hint.dot(z))
	if y.length() < .01:y = Vector3.UP - z * z.y
	y = y.normalized()
	var x := y.cross(z)
	batch.box(kind, (a + b) * .5, Vector3(width, depth, along.length()), Color.WHITE, Basis(x, y, z))

## A high mast: a tapered galvanised octagonal pole on a concrete plinth, a ring of
## floodlights at the top aimed down into the yard.
func _mast(batch, item: Dictionary, anchor: Vector3, lamps: Array) -> void:
	var base: Vector3 = item.at - anchor
	var h: float = item.height
	_prism(batch, "slab", base - Vector3.UP * .3, base + Vector3.UP * .55, .75, .7, 8, Color(.8, .79, .76))
	_prism(batch, "galvanised", base + Vector3.UP * .55, base + Vector3.UP * h, .3, .13, 8, Color(.72, .72, .7))
	var top := base + Vector3.UP * h
	var f: Vector3 = item.forward; var r := f.cross(Vector3.UP)
	# Head frame: a square ring and its arms.
	for k: int in 4:
		var a := top + (f if k % 2 == 0 else r) * (1.0 if k < 2 else -1.0) * 1.15
		var b := top + (r if k % 2 == 0 else -f) * (1.0 if k < 2 else -1.0) * 1.15
		_beam(batch, "galvanised", a - Vector3.UP * .2, b - Vector3.UP * .2, .08, .08, Vector3.UP)
	_prism(batch, "galvanised", top - Vector3.UP * .35, top + Vector3.UP * .25, .2, .2, 8, Color(.6, .6, .6))
	for k: int in 8:
		var ang := TAU * k / 8.0
		var dir := (f * cos(ang) + r * sin(ang)).normalized()
		var at := top + dir * 1.25 - Vector3.UP * .2
		# Floodlight body tilted 35 degrees down, lens on its face.
		var face := (dir * .82 - Vector3.UP * .57).normalized()
		var side := dir.cross(Vector3.UP).normalized()
		var up := side.cross(face).normalized()
		var basis := Basis(side, up, -face)
		batch.box("galvanised", at, Vector3(.62, .42, .22), Color(.45, .46, .46), basis)
		batch.box("lens", at + face * .115, Vector3(.54, .34, .02), Color.WHITE, basis)
		lamps.append({at = at + face * .2 + anchor, kind = "mast"})

## A regular prism from a to b (radii ra, rb), sides and its top cap.
func _prism(batch, kind: String, a: Vector3, b: Vector3, ra: float, rb: float, sides: int, colour: Color) -> void:
	var axis := (b - a).normalized()
	var u := axis.cross(Vector3.RIGHT if absf(axis.x) < .9 else Vector3.FORWARD).normalized()
	var v := axis.cross(u)
	for k: int in sides:
		var t0 := TAU * k / sides; var t1 := TAU * (k + 1) / sides
		var d0 := u * cos(t0) + v * sin(t0); var d1 := u * cos(t1) + v * sin(t1)
		var n := (d0 + d1).normalized()
		batch.quad(kind, a + d0 * ra, a + d1 * ra, b + d1 * rb, b + d0 * rb, n, colour, [Vector2(t0 * ra, 0), Vector2(t1 * ra, 0), Vector2(t1 * rb, (b - a).length()), Vector2(t0 * rb, (b - a).length())])
		batch.triangle(kind, b, b + d0 * rb, b + d1 * rb, axis, colour)

## A water standpost: a blue riser with a gooseneck and a red valve wheel, on a pad.
func _standpost(batch, item: Dictionary, anchor: Vector3) -> void:
	var p: Vector3 = item.at - anchor
	var f: Vector3 = item.forward; var r := f.cross(Vector3.UP)
	batch.box("slab", p + Vector3.UP * .05, Vector3(.6, .12, .6), Color(.75, .74, .7))
	_prism(batch, "blue", p, p + Vector3.UP * 1.15, .055, .05, 6, Color.WHITE)
	_beam(batch, "blue", p + Vector3.UP * 1.12, p + Vector3.UP * 1.12 + f * .35, .09, .09, Vector3.UP)
	_prism(batch, "blue", p + Vector3.UP * 1.12 + f * .35, p + Vector3.UP * .9 + f * .35, .045, .04, 6, Color.WHITE)
	_prism(batch, "red", p + Vector3.UP * .8 + r * .06, p + Vector3.UP * .8 + r * .1, .13, .13, 8, Color.WHITE)

## The yard office: a single-storey cabin, cream walls over a maroon dado, flat roof
## with a parapet and sunshades over the windows, a yellow board.
func _office_building(batch, detail, item: Dictionary, anchor: Vector3) -> void:
	var p: Vector3 = item.at - anchor
	var f: Vector3 = item.forward; var r := f.cross(Vector3.UP)
	var basis := Basis(r, Vector3.UP, -f)
	var l := 8.4; var w := 4.6; var h := 3.3
	batch.box("slab", p + Vector3.UP * .2, Vector3(w + 1.4, .4, l + 1.4), Color(.78, .77, .74), basis)
	batch.box("walls", p + Vector3.UP * (.4 + h * .5), Vector3(w, h, l), Color.WHITE, basis)
	batch.box("red", p + Vector3.UP * (.4 + .5), Vector3(w + .04, 1.0, l + .04), Color(1, 1, 1), basis)
	batch.box("white", p + Vector3.UP * (.4 + h + .08), Vector3(w + .3, .16, l + .3), Color.WHITE, basis)
	batch.box("white", p + Vector3.UP * (.4 + h + .4), Vector3(w + .3, .5, l + .3) - Vector3(.0, 0, 0), Color.WHITE, basis)
	# Windows and their sunshades on both long sides; a door on the track side.
	for side: float in [-1.0, 1.0]:
		for k: int in 3:
			var z := (float(k) - 1.0) * 2.6
			var c := p + r * side * (w * .5 + .02) + f * z + Vector3.UP * 2.1
			detail.box("dark", c, Vector3(.05, 1.15, 1.2), Color.WHITE, basis)
			detail.box("white", c + r * side * .3 + Vector3.UP * .72, Vector3(.6, .07, 1.5), Color.WHITE, basis)
	detail.box("dark", p - f * (l * .5 + .02) + Vector3.UP * (.4 + 1.05), Vector3(1.0, 2.1, .05), Color.WHITE, basis)
	detail.box("sign", p - f * (l * .5 + .06) + Vector3.UP * (.4 + 2.75), Vector3(3.2, .55, .05), Color.WHITE, basis)

## Stacked materials beside the office.
func _stack(batch, item: Dictionary, anchor: Vector3) -> void:
	var p: Vector3 = item.at - anchor
	var f: Vector3 = item.forward; var r := f.cross(Vector3.UP)
	var basis := Basis(r, Vector3.UP, -f)
	match str(item.kind):
		"sleepers":
			for layer: int in 5:
				for k: int in 6:
					var across := (float(k) - 2.5) * .36
					batch.box("slab", p + r * across + Vector3.UP * (.11 + layer * .24) + f * (.1 if layer % 2 else 0.0), Vector3(.26, .22, 2.75), Color(.82, .8, .76), basis)
		"rails":
			for k: int in 6:
				batch.box("iron", p + r * (float(k) - 2.5) * .3 + Vector3.UP * .2, Vector3(.07, .16, 13.0), Color.WHITE, basis)
			for z in [-5.0, 0.0, 5.0]:
				batch.box("slab", p + f * z + Vector3.UP * .06, Vector3(2.2, .12, .25), Color(.7, .69, .66), basis)
		"wheelsets":
			# A short stub of rail with spare wheelsets on it, as in any coaching depot.
			for side: float in [-1.0, 1.0]:
				batch.box("iron", p + r * side * .84 + Vector3.UP * .08, Vector3(.07, .16, 9.0), Color.WHITE, basis)
			for k: int in 4:
				var c := p + f * (float(k) - 1.5) * 2.1 + Vector3.UP * .62
				_prism(batch, "iron", c - r * 1.15, c + r * 1.15, .08, .08, 8, Color.WHITE)
				for side: float in [-1.0, 1.0]:
					_prism(batch, "iron", c + r * side * .74, c + r * side * .9, .46, .46, 12, Color.WHITE)
		"drums":
			for k: int in 7:
				var c := p + f * ((k % 4) - 1.5) * .65 + r * (float(k / 4) - .5) * .7
				_prism(batch, "blue" if k % 3 else "red", c, c + Vector3.UP * .88, .29, .29, 10, Color.WHITE)
		"blocks":
			# Worn brake blocks in a heap.
			for k: int in 14:
				var c := p + f * ((k % 5) - 2.0) * .38 + r * (float(k / 5) - 1.0) * .3 + Vector3.UP * (.06 + (k % 3) * .1)
				batch.box("iron", c, Vector3(.08, .09, .34), Color(.6, .45, .35), basis.rotated(Vector3.UP, k * .7))

## Night: glow points at every lamp and a pool of light under each mast and along the shed.
func _night_parts(yard: Dictionary, root: Node3D, lamps: Array, anchor: Vector3) -> void:
	yard.pools = []
	yard.glows = null
	if lamps.is_empty():return
	if wv.get("night_lights") != null:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		var quad := QuadMesh.new(); quad.size = Vector2(1, 1)
		quad.material = wv.night_lights.glow_material
		mm.mesh = quad
		mm.instance_count = lamps.size()
		for i in lamps.size():
			mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, lamps[i].at - anchor))
			mm.set_instance_color(i, Color(LAMP.r, LAMP.g, LAMP.b, 1.0 if lamps[i].kind == "mast" else .55))
		var glows := MultiMeshInstance3D.new(); glows.name = "LampGlows"
		glows.multimesh = mm
		glows.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		glows.custom_aabb = AABB(Vector3(-3000, -500, -3000), Vector3(6000, 1000, 6000))
		glows.visible = false
		root.add_child(glows)
		yard.glows = glows
	for item: Dictionary in yard.items:
		if item.kind == "mast":
			# The floodlights aim into the yard: the pool lies on the tracks, not round the pole.
			_pool(yard, root, item.at + item.inward * 9.0 - anchor, POOL_RADIUS)
		elif item.kind == "shed":
			var columns: Array = item.columns
			for i in range(1, columns.size(), 3):
				_pool(yard, root, columns[i].at - anchor, 14.0)

## A pool of light on the ground: a decal's emission over the ground, the track and
## the lowest metres of what stands there, fading upwards. Not a light.
func _pool(yard: Dictionary, root: Node3D, at: Vector3, radius: float) -> void:
	var decal := Decal.new()
	decal.name = "LightPool"
	decal.size = Vector3(radius * 2.0, 3.4, radius * 2.0)
	decal.position = at + Vector3.UP * .8
	decal.texture_emission = _pool_texture
	decal.modulate = LAMP
	decal.emission_energy = 0.0
	decal.albedo_mix = 0.0
	decal.normal_fade = .2
	decal.upper_fade = .6; decal.lower_fade = .25
	decal.distance_fade_enabled = true
	decal.distance_fade_begin = 1400.0; decal.distance_fade_length = 300.0
	decal.visible = false
	root.add_child(decal)
	yard.pools.append(decal)
