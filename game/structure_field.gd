extends RefCounted
## Where the track runs on or under something that changes how a train sounds
## (docs/structure-sounds.md): along each edge of the railway, the stretches on a bridge (by
## what its deck is), on a level crossing's panels, and under a road bridge. Read from the
## data the structures are drawn from: the bridges and their researched types
## (game/geographic_data.gd, game/geographic_bridge_styles.gd), data/terrain/level_crossings.json,
## data/terrain/road_overbridges.json (tools/find_road_overbridges.py). Pure rules, no nodes.
const PoolJob := preload("res://game/pool_job.gd")   # (never on the render thread)
const Styles := preload("res://game/geographic_bridge_styles.gd")
const OVERBRIDGES := "res://data/terrain/road_overbridges.json"
enum {GIRDER, TRUSS, CONCRETE, PANELS, OVER}
const NAMES := ["girder", "truss", "concrete", "panels", "over"]
const CELL := 64.0
## A crossing's or road bridge's place is on the mapped railway; the game's tracks are the ones
## within this far of it across the line (yards are rebuilt up to about 40 m from the map).
const CROSSING_REACH := 8.0
const OVER_REACH := 40.0
## The generic slab's underside below the rails (game/geographic_bridge_deck.gd DEPTH).
const GENERIC_UNDER := 1.35
## A bogie counts in full this far onto a deck: its own wheelbase and the sleepers' spread.
const RAMP := 3.0
const PANEL_RAMP := 1.0

## Edge id -> [{a, b (m along the edge, a < b), kind, span (m)}] in order; built once a journey.
var edges := {}
## Platform road -> [{side (+1 right of the edge's direction, -1 left), lo, hi (the platform),
## shed_lo, shed_hi (its roof; equal without one)}], for the walls and roofs beside a train.
var platforms := {}
## Road bridges' places in cells of CELL m, each with its track's height (`rail`).
var overs := {}
var ready := false
var _task := -1

static var _shared: Object = null
static var _shared_for = null

## One for a railway: the sound (game/structure_audio.gd) and the passing trains' water
## (game/weather_spray.gd) read the same. Built off the main thread; see `ready`.
static func of(world, bridges: Array):
	if _shared == null or not is_same(_shared_for, world):
		if _shared != null: _shared.finish()
		_shared = new(); _shared_for = world
		_shared.start(world, bridges)
	return _shared

## The journey is over: the next one makes its own.
static func release(field) -> void:
	if is_same(_shared, field): _shared = null; _shared_for = null

## Builds off the main thread (a journey's edges take a fraction of a second); `ready` after.
func start(world, bridges: Array) -> void:
	_task = PoolJob.add_task(func(): build(world, bridges))

func finish() -> void:
	if _task >= 0:
		PoolJob.wait_for_task_completion(_task)
		_task = -1

func build(world, bridges: Array, crossings = null, roads_over = null) -> void:
	var made := {}
	var bins := {}
	for span: Dictionary in bridges:
		for key in range(floori(float(span.start) / 500.0), floori(float(span.end) / 500.0) + 1):
			if not bins.has(key): bins[key] = []
			bins[key].append(span)
	var cells := _cells(_crossings() if crossings == null else crossings, _overs() if roads_over == null else roads_over)
	for id: String in world.graph.edges:
		var edge: Dictionary = world.graph.edges[id]
		var found := []
		_bridges(found, edge, id, bins, world)
		_places(found, edge, cells)
		if found.is_empty(): continue
		found.sort_custom(func(p, q): return p.a < q.a)
		made[id] = found
	for key: Vector2i in cells:
		var over: Array = cells[key].filter(func(site): return site.kind == OVER and site.has("rail"))
		if not over.is_empty(): overs[key] = over
	_stations(world)
	edges = made
	ready = true

func _stations(world) -> void:
	const Bands := preload("res://game/station_platform_bands.gd")
	const Civil := preload("res://game/station_platform_civil.gd")
	const Berth := preload("res://sim/berth_clearance.gd")
	for station: Dictionary in world.stations:
		for face: Dictionary in Bands.faces(station):
			var id: String = face.edge
			if not Bands.usable(face) or not world.graph.edges.has(id): continue
			var along: Vector2 = Berth.platform_span(world, id)
			var shed: Vector2 = Civil.shed_span(world.graph, station, face)
			if not platforms.has(id): platforms[id] = []
			platforms[id].append({side = signf(float(face.platform_side)), lo = along.x, hi = along.y, shed_lo = shed.x - shed.y, shed_hi = shed.x + shed.y})

static func _crossings() -> Array:
	var path: String = preload("res://game/level_crossing_view.gd").sites_path()
	return preload("res://game/scenery_tables.gd").gates(path)

static func _overs() -> Array:
	var rows: Array = JSON.parse_string(FileAccess.get_file_as_string(OVERBRIDGES)).bridges if FileAccess.file_exists(OVERBRIDGES) else []
	return rows + preload("res://game/scenery_tables.gd").more(OVERBRIDGES).get("bridges", [])

static func _cells(crossings: Array, overs: Array) -> Dictionary:
	var out := {}
	for row: Dictionary in crossings:
		# (`rails`: where each track crosses the road, metres along it from the point.)
		var far: float = float(row.get("span", 0.0))
		for rail: Array in row.get("rails", []): far = maxf(far, absf(rail[0]))
		_put(out, {at = Vector2(row.point[0], row.point[2]), y = float(row.point[1]), road = Vector2(row.road[0], row.road[1]).normalized(),
			half = float(row.width) * .5, reach = CROSSING_REACH + far, kind = PANELS})
	for row: Dictionary in overs:
		_put(out, {at = Vector2(row.point[0], row.point[1]), y = NAN, road = Vector2(row.road[0], row.road[1]).normalized(),
			half = float(row.width) * .5, reach = OVER_REACH, kind = OVER})
	return out

static func _put(out: Dictionary, site: Dictionary) -> void:
	for x in range(floori((site.at.x - site.reach) / CELL), floori((site.at.x + site.reach) / CELL) + 1):
		for z in range(floori((site.at.y - site.reach) / CELL), floori((site.at.y + site.reach) / CELL) + 1):
			var key := Vector2i(x, z)
			if not out.has(key): out[key] = []
			out[key].append(site)

## What a deck is made of, for the ear: open steel with the rails on it, a truss, or anything
## with ballast under the track (girders, boxes, slabs, culverts).
static func kind_of(span: Dictionary, id: String, layout = null) -> int:
	match str(Styles.spec(span, id, layout).get("deck", "")):
		"plate_girder": return GIRDER
		"through_truss": return TRUSS
	return CONCRETE

static func _bridges(found: Array, edge: Dictionary, id: String, bins: Dictionary, world) -> void:
	if not edge.has("chainage_start") or bins.is_empty(): return
	var from := float(edge.chainage_start)
	var to := float(edge.chainage_end)
	# A lead that joins two lines runs from one line's kilometres to the other's: it says
	# nothing about where it is on either.
	var scale: float = absf(to - from) / maxf(1.0, float(edge.length))
	if scale < .5 or scale > 2.0: return
	var seen := []
	for key in range(floori(minf(from, to) / 500.0), floori(maxf(from, to) / 500.0) + 1):
		for span: Dictionary in bins.get(key, []):
			if is_same(span, seen.back() if not seen.is_empty() else null) or seen.any(func(s): return is_same(s, span)): continue
			seen.append(span)
			var p: float = (float(span.start) - from) / (to - from) * float(edge.length)
			var q: float = (float(span.end) - from) / (to - from) * float(edge.length)
			var a := maxf(0.0, minf(p, q))
			var b := minf(edge.length, maxf(p, q))
			# (a, b) is this edge's part; `whole` the bridge's own ends on this edge's scale, so
			# that a bridge cut by an edge's end (points on it) does not fade there.
			if b <= a: continue
			var spec: Dictionary = Styles.spec(span, id, world)
			var water = span.get("water_height")
			# `under`: from the rails down to the deck's underside; `water`: the river's height, NAN on dry land.
			found.append({a = a, b = b, from = minf(p, q), to = maxf(p, q), kind = kind_of(span, id, world), span = float(span.end) - float(span.start),
				# `edge`: half the deck's width; `sides`: 0 both sides of this track are open air, or the
				# one side that is (+1 right of the edge's direction): the generic slab carries both lines.
				edge = 3.3 if not spec.is_empty() else 4.2, sides = 0 if not spec.is_empty() else _outer(edge, id),
				bridge = span,
				under = Styles.underside(spec) if not spec.is_empty() else GENERIC_UNDER, water = float(water) if water != null else NAN})

## The outer side of one of two lines on a shared deck, 0 for a line alone on it.
static func _outer(edge: Dictionary, id: String) -> int:
	if not Styles.lane(id) in ["D", "U"]: return 0
	var lateral: float = float(edge.get("lateral", 0.0))
	return 0 if absf(lateral) < .5 else int(signf(lateral) * signf(float(edge.chainage_end) - float(edge.chainage_start)))

static func _places(found: Array, edge: Dictionary, cells: Dictionary) -> void:
	var points: PackedVector3Array = edge.points
	var cum: PackedFloat32Array = edge.cum
	for i in points.size() - 1:
		var p := Vector2(points[i].x, points[i].z)
		var q := Vector2(points[i + 1].x, points[i + 1].z)
		var length := p.distance_to(q)
		if length < .001: continue
		var tangent := (q - p) / length
		var tried := {}
		var steps := ceili(length / CELL)
		for k in steps + 1:
			var at := p.lerp(q, float(k) / maxi(1, steps))
			var key := Vector2i(floori(at.x / CELL), floori(at.y / CELL))
			if tried.has(key): continue
			tried[key] = true
			for site: Dictionary in cells.get(key, []):
				# Where the road's centre line meets this piece of track.
				var normal := Vector2(-site.road.y, site.road.x)
				var across := tangent.dot(normal)
				if absf(across) < .2: continue
				var along: float = (site.at - p).dot(normal) / across
				if along < 0.0 or along >= length: continue
				var meet: Vector2 = p + tangent * along
				if meet.distance_to(site.at) > site.reach: continue
				if not is_nan(site.y) and absf(lerpf(points[i].y, points[i + 1].y, along / length) - site.y) > 3.0: continue
				var s: float = cum[i] + along / length * (cum[i + 1] - cum[i])
				var half: float = site.half / absf(across)
				if site.kind == OVER: site.rail = lerpf(points[i].y, points[i + 1].y, along / length)
				if found.any(func(f): return f.kind == site.kind and absf((f.from + f.to) * .5 - s) < 2.0): continue
				found.append({a = maxf(0.0, s - half), b = minf(edge.length, s + half), from = s - half, to = s + half, kind = site.kind, span = 2.0 * half})

## The deck under a place on the track: its record, or {} (road bridges overhead left out).
func deck_at(id: String, s: float) -> Dictionary:
	var deck := {}
	for f: Dictionary in edges.get(id, []):
		if f.kind == OVER or s < f.a or s > f.b: continue
		if f.kind == PANELS: return f        # a road over a culvert: its panels are what the wheels pass
		if deck.is_empty(): deck = f
	return deck

## A deck as it is drawn: its girders are made shallower where the ground or the water leaves less room
## (geographic_bridge_styles.gd fitted()). Worked out when first asked for: some tens of height look-ups.
func fit(deck: Dictionary, id: String, world, geo) -> void:
	if deck.get("fitted", false) or not deck.has("bridge"): return
	deck.fitted = true
	var spec: Dictionary = Styles.spec(deck.bridge, id, world)
	if not spec.is_empty(): deck.under = Styles.underside(Styles.fitted(spec, world.graph, geo, id, {span = deck.bridge, start = deck.a, end = deck.b}))

## How fully a bogie is on a deck `inside` metres from its nearer end: 0 off it.
static func weight(inside: float, ramp: float) -> float:
	return smoothstep(-.5 * ramp, .5 * ramp, inside)

## A train's stretches on structures, in metres behind its head (its route's own snapshot,
## game/platform_audio.gd RouteSnap): [{kind, lo, hi, span, from, to}], lo < hi. Cheap when there are none.
func under(snap) -> Array:
	var out := []
	var before: float = -float(snap.lag)
	for i in int(snap.size):
		var here: Array = edges.get(snap.edges[i], [])
		if not here.is_empty():
			var from: float = snap.from[i]
			var dir: float = snap.dirs[i]
			var reach: float = snap.avail[i]
			for f: Dictionary in here:
				var p: float = (from - float(f.from)) * dir
				var q: float = (from - float(f.to)) * dir
				var lo := minf(p, q)
				var hi := maxf(p, q)
				# Ahead of the head, or wholly on the next edge back.
				if hi < -RAMP or lo > reach + RAMP: continue
				# `from`, `to`: the part of the train this edge carries (a bridge runs on over the next).
				out.append({kind = f.kind, lo = before + lo, hi = before + hi, span = f.span,
					from = before if i > 0 else -INF, to = before + reach if i < int(snap.size) - 1 else INF})
		before += float(snap.avail[i])
	return out

## Tests and tools: a road bridge by hand.
func put_over(at: Vector2, road: Vector2, half: float, rail: float) -> void:
	var cells := {}
	_put(cells, {at = at, y = NAN, road = road.normalized(), half = half, reach = OVER_REACH, kind = OVER, rail = rail})
	for key in cells: overs[key] = overs.get(key, []) + cells[key]

## 0..1: how far under a road bridge a listener is (absolute metres): 0 over it, or beside the line.
func under_road(eye: Vector3) -> float:
	var most := 0.0
	for site: Dictionary in overs.get(Vector2i(floori(eye.x / CELL), floori(eye.z / CELL)), []):
		var up: float = eye.y - float(site.rail)
		if up < -3.0 or up > 5.5: continue
		var to := Vector2(eye.x, eye.z) - (site.at as Vector2)
		if absf(to.dot(site.road)) > OVER_REACH: continue
		var off: float = absf(to.dot(Vector2(-site.road.y, site.road.x)))
		most = maxf(most, 1.0 - smoothstep(float(site.half) - 1.0, float(site.half) + 2.5, off))
	return most

## What stands beside a place on a platform road: {left, right, roof}, 0..1 each: a platform's
## face on the left and right of the edge's direction, and its shed's roof.
func beside(id: String, s: float) -> Dictionary:
	var out := {left = 0.0, right = 0.0, roof = 0.0}
	for face: Dictionary in platforms.get(id, []):
		var w := _within(s, float(face.lo), float(face.hi), 4.0)
		if w <= 0.0: continue
		var key := "right" if float(face.side) > 0.0 else "left"
		out[key] = maxf(out[key], w)
		if float(face.shed_hi) > float(face.shed_lo): out.roof = maxf(out.roof, _within(s, float(face.shed_lo), float(face.shed_hi), 6.0))
	return out

static func _within(s: float, lo: float, hi: float, ramp: float) -> float:
	return smoothstep(-ramp * .5, ramp * .5, minf(s - lo, hi - s))
