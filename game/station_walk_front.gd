extends RefCounted
## The way from the platforms to the station's front (docs/walking.md). The station buildings are
## solid; so beside each one's end a gate in the platform's rear leads to a paved way, 1.8 m wide,
## down to the paving before the entrance: a slope of 1 in 8, or a flight of steps first where the
## drop is too great for that. Drawn by draw(), walked by the walker (station_walk.gd) through the
## same function.
const Words := preload("res://game/label_words.gd")
const Plans := preload("res://game/station_building_places.gd")
const Bands := preload("res://game/station_platform_bands.gd")
const HALF := .9
const BESIDE := 1.15         # the way's middle this far past the building's end
const SLOPE := .125
const RISE := .165
const GOING := .3
const LAMP := 2.75           # lamp heads this high over the platform
const EVERY := 1.0           # a section this often
static var _plans := {}
static var _lock := Mutex.new()

## One for each station building a way leads to: {plan (station_precinct_plan.gd), edge, side, s
## (the gate on its road), x (across the building's own frame), back, front (z of the way's two
## ends in that frame)}. Absolute coordinates; no ground is asked.
static func ways(world, station: Dictionary) -> Array:
	var key := str(world.graph.get_instance_id()) + "/" + String(station.get("code", ""))
	_lock.lock()
	var known: bool = _plans.has(key)
	var found: Array = _plans[key] if known else []
	_lock.unlock()
	if known: return found
	found = _ways(world, station)
	_lock.lock(); _plans[key] = found; _lock.unlock()
	return found

static func _ways(world, station: Dictionary) -> Array:
	var out := []
	if station.get("platform_tracks", []).is_empty(): return out
	var graph: TrackGraph = world.graph
	var Civil := preload("res://game/station_platform_civil.gd")
	for plan: Dictionary in Plans.plans(world, station):
		if plan.get("cabin", false): continue
		var best := {}; var least := INF
		for face: Dictionary in Bands.faces(station):
			if not Bands.fenced(face) or not Bands.usable(face): continue
			var span: Vector2 = preload("res://sim/berth_clearance.gd").platform_span(world, face.edge)
			var furniture: Array = preload("res://game/station_furniture.gd").footprints(graph, station, face)
			for x: float in [plan.footprint.x * .5 + BESIDE, -plan.footprint.x * .5 - BESIDE]:
				var corner: Vector3 = plan.building + plan.basis * Vector3(x, 0, plan.footprint.y * .5)
				var s := Bands.closest_s(graph, face.edge, corner)
				var cost := 0.0
				# A platform shorter than its building, or beyond it: the gate stands at its end.
				var held := clampf(s, span.x + 3.0, span.y - 3.0)
				cost += absf(held - s) * 3.0
				var p: Vector3 = graph.position(face.edge, held)
				var away: Vector3 = graph.tangent(face.edge, held, 1).cross(Vector3.UP) * float(face.platform_side)
				var rear: Vector3 = p + away * (2.02 + float(face.platform_width))
				if away.dot(-plan.basis.z) < .8: continue
				var gap := (corner - rear).dot(-plan.basis.z)
				if gap < -2.0 or gap > 70.0: continue
				cost += maxf(gap, 0.0)
				if Civil.near_bridge(graph, station, face.edge, held, -3.0, 16.0): cost += 40.0
				for rect: Rect2 in furniture:
					if rect.grow(.3).intersects(Rect2(held - 1.2, 2.02 + float(face.platform_width) - 1.2, 2.4, 1.2)): cost += 25.0
				# (Two platforms back to back, or the building beyond another line: nobody is led over the tracks.)
				if cost < least and gap > 4.0 and _track_between(graph, rear, corner): continue
				if cost < least:
					least = cost
					var local: Vector3 = plan.basis.inverse() * (rear - plan.building)
					best = {plan = plan, edge = face.edge, side = float(face.platform_side), s = held, x = local.x, back = local.z, front = plan.front - 1.4 if not plan.halt or plan.get("standin", false) else plan.front + 1.3, top = p.y + 1.26}
					if plan.get("standin", false): best.front = -plan.footprint.y * .5 - 1.6
		if not best.is_empty(): out.append(best)
	return out

static func _track_between(graph: TrackGraph, a: Vector3, b: Vector3) -> bool:
	var from := Vector2(a.x, a.z); var to := Vector2(b.x, b.z)
	for e: Dictionary in graph.edges.values():
		var points: PackedVector3Array = e.points
		if Vector2(points[0].x, points[0].z).distance_to(from) > float(e.length) + 100.0: continue
		for i in range(1, points.size()):
			if Geometry2D.segment_intersects_segment(from, to, Vector2(points[i - 1].x, points[i - 1].z), Vector2(points[i].x, points[i].z)) != null: return true
	return false

## Whether the platform's fence is open at s on this face for a gate.
static func open_at(world, station: Dictionary, road: String, side: float, s: float) -> bool:
	return ways(world, station).any(func(way): return way.edge == road and is_equal_approx(float(way.side), side) and absf(float(way.s) - s) < 2.2)

## The lamps along a way, absolute: heads on posts at its outer side (drawn below; their light:
## station_lighting.gd), the first by the paving, then every ten metres or so up to the gate, where
## the platform's own light reaches.
static func lamps(way: Dictionary) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var from: float = float(way.front) + .8; var to: float = float(way.back) - 4.0
	var count := maxi(1, ceili((to - from) / 10.0))
	for i in count:
		var p: Vector3 = way.plan.building + way.plan.basis * Vector3(float(way.x) + signf(way.x) * (HALF - .28), 0, from + (to - from) * i / count)
		out.append(Vector3(p.x, float(way.top) + LAMP, p.z))
	return out

## Whether the way comes down beside the forecourt and not on it.
static func aside(way: Dictionary) -> bool:
	return not way.plan.halt and not way.plan.get("standin", false) and absf(way.x) + HALF > float(way.plan.half) + .1

## Where the forecourt's side fence is open for such a way (z in the building's frame).
static func side_gate(world, station: Dictionary, plan: Dictionary, side: float) -> Array:
	var out := []
	for way: Dictionary in ways(world, station):
		if way.plan.id == plan.id and aside(way) and signf(way.x) == side: out.append(float(way.front) - .9)
	return out

## The height of the paving before the entrance, absolute.
static func paving(geo, way: Dictionary) -> float:
	var plan: Dictionary = way.plan
	if plan.get("standin", false) or plan.halt: return apron(geo, plan).y + .035
	return plan.building.y + .16

## The middle of the apron before a building without a surveyed forecourt, absolute, at the
## height it is laid (station_precinct_view.gd): the highest ground under it, never over the
## building's floor.
static func apron(geo, plan: Dictionary) -> Vector3:
	var size := apron_size(plan)
	var face: float = -plan.footprint.y * .5 if plan.get("standin", false) else plan.front + 2.6
	var centre: Vector3 = plan.building + plan.basis * Vector3(0, 0, face - size.y * .5)
	var top: float = plan.building.y
	for u in [-.5, 0.0, .5]:
		for v in [-.5, 0.0, .5]:
			var q: Vector3 = centre + plan.basis * Vector3(u * size.x, 0, v * size.y)
			top = maxf(top, geo.ground_at(q.x, q.z) + .03)
	centre.y = minf(top, plan.building.y + 1.0)
	return centre

static func apron_size(plan: Dictionary) -> Vector2:
	if plan.get("standin", false): return Vector2(plan.half * 2.0, plan.apron)
	return Vector2(plan.footprint.x + 4.6, 5.4)   # to a stride past the foot of the front steps

## The way's floor from the platform out: [[z (building frame), height (absolute), step?]], with
## the ground never through it.
static func profile(geo, way: Dictionary) -> Array:
	var plan: Dictionary = way.plan
	var length: float = float(way.back) - float(way.front)
	var last := paving(geo, way)
	var drop: float = float(way.top) - last
	# Level through the gate, then steps for what the slope cannot take.
	var level := .5
	var steps := 0
	while steps < 60 and drop - steps * RISE > (length - level - steps * GOING - .4) * SLOPE: steps += 1
	var out := [[way.back, way.top, false], [float(way.back) - level, way.top, false]]
	var z: float = float(way.back) - level; var h: float = way.top
	for i in steps:
		h -= RISE; z -= GOING
		out.append([z, h, true])
	var rest := z - float(way.front)
	var count := maxi(1, ceili(rest / EVERY))
	var heights := []
	for i in range(1, count + 1):
		var at := lerpf(z, float(way.front), float(i) / count)
		var y := lerpf(h, last, float(i) / count)
		if i < count:
			for side in [-HALF, 0.0, HALF]:
				var q: Vector3 = plan.building + plan.basis * Vector3(float(way.x) + side, 0, at)
				y = maxf(y, geo.ground_at(q.x, q.z) + .05)
		heights.append([at, y])
	# Ground that stands over the line is climbed no steeper than 1 in 4, before and after.
	for i in range(heights.size() - 2, -1, -1): heights[i][1] = maxf(heights[i][1], heights[i + 1][1] - .25 * rest / count)
	for i in range(1, heights.size() - 1): heights[i][1] = maxf(heights[i][1], heights[i - 1][1] - .25 * rest / count)
	for item: Array in heights: out.append([item[0], item[1], false])
	return out

static func draw(batch, root: Node3D, geo, world, station: Dictionary, origin: Vector3) -> void:
	var Dressing := preload("res://game/station_dressing.gd")
	const UNSHADOWED := "furniture_unshadowed"
	for way: Dictionary in ways(world, station):
		var plan: Dictionary = way.plan
		var basis: Basis = plan.basis
		var place := func(x: float, y: float, z: float) -> Vector3:
			var p: Vector3 = plan.building + basis * Vector3(float(way.x) + x, 0, z)
			return Vector3(p.x - origin.x, y, p.z - origin.z)
		if plan.halt: _apron(batch, geo, plan, origin)
		var line := profile(geo, way)
		var steel := Dressing.lin(Color(.70, .72, .72))
		for i in range(1, line.size()):
			var z0: float = line[i - 1][0]; var z1: float = line[i][0]
			var y0: float = line[i - 1][1]; var y1: float = line[i][1]
			if line[i][2]: y0 = y1   # a step: level, its riser drawn below
			var a: Vector3 = place.call(-HALF, y0, z0); var b: Vector3 = place.call(HALF, y0, z0)
			var c: Vector3 = place.call(HALF, y1, z1); var d: Vector3 = place.call(-HALF, y1, z1)
			batch.quad("concrete", a, b, c, d, Vector3.UP)
			if line[i][2]:
				batch.quad("concrete", a, b, b + Vector3.UP * RISE, a + Vector3.UP * RISE, -basis.z)
				batch.box(UNSHADOWED, (a + b) * .5 + Vector3.UP * (RISE + .002) + basis.z * .02, Vector3(HALF * 2 - .02, .006, .05), Dressing.lin(Color(.90, .74, .18)), basis)
			# Its sides, down into the ground.
			for edge: Array in [[a, d, -basis.x], [b, c, basis.x]]:
				var p: Vector3 = edge[0]; var q: Vector3 = edge[1]
				var gp: float = minf(geo.ground_at(p.x + origin.x, p.z + origin.z) - .3, p.y - .3); var gq: float = minf(geo.ground_at(q.x + origin.x, q.z + origin.z) - .3, q.y - .3)
				batch.quad("concrete", Vector3(p.x, gp, p.z), Vector3(q.x, gq, q.z), q, p, edge[2])
			if i == line.size() - 1: batch.quad("concrete", d - Vector3.UP * .8, c - Vector3.UP * .8, c, d, -basis.z)
		# A forecourt narrower than its building does not reach the way: a landing over to it.
		if aside(way):
			var y := paving(geo, way)
			var inner: float = signf(way.x) * (float(plan.half) - .1) - float(way.x); var outer: float = signf(way.x) * HALF
			var z0: float = way.front; var z1: float = float(way.front) - 1.8
			var corners := [place.call(inner, y, z0), place.call(outer, y, z0), place.call(outer, y, z1), place.call(inner, y, z1)]
			batch.quad("concrete", corners[0], corners[1], corners[2], corners[3], Vector3.UP)
			for k: Array in [[0, 1, basis.z], [1, 2, basis.x * signf(way.x)], [2, 3, -basis.z]]:
				var p: Vector3 = corners[k[0]]; var q: Vector3 = corners[k[1]]
				batch.quad("concrete", Vector3(p.x, minf(geo.ground_at(p.x + origin.x, p.z + origin.z) - .3, y - .3), p.z), Vector3(q.x, minf(geo.ground_at(q.x + origin.x, q.z + origin.z) - .3, y - .3), q.z), q, p, k[2])
		# Pipe rails both sides, posts every two metres.
		var run: float = float(way.back) - float(way.front)
		var posts := maxi(2, ceili((run - 1.0) / 2.0))
		for side: float in [-1.0, 1.0]:
			var before := Vector3.INF
			for k in posts + 1:
				var z: float = float(way.back) - .25 - (run - 1.2) * k / posts
				var foot: Vector3 = place.call(side * (HALF - .04), height(line, z), z)
				batch.box("furniture", foot + Vector3.UP * .5, Vector3(.05, 1.0, .05), steel, basis)
				if before.is_finite():
					batch.beam("furniture", before + Vector3.UP * .98, foot + Vector3.UP * .98, .05, steel)
					batch.beam("furniture", before + Vector3.UP * .52, foot + Vector3.UP * .52, .035, steel)
				before = foot
		for head: Vector3 in lamps(way):
			var local: Vector3 = basis.inverse() * (head - plan.building)
			var outward: float = signf(way.x)
			var foot: Vector3 = place.call(outward * (HALF + .05), height(line, local.z), local.z)
			var top: float = head.y + .1
			batch.box("furniture", Vector3(foot.x, (foot.y - .3 + top) * .5, foot.z), Vector3(.07, top - foot.y + .3, .07), steel, basis)
			batch.box("furniture", Vector3(head.x - origin.x, top, head.z - origin.z) + basis.x * outward * .14, Vector3(.46, .05, .05), steel, basis)
		_sign(batch, root, way, place, station, Dressing)
		_sill(batch, plan, way, world, origin)

## "Way out" over the gate, on two posts at the platform's rear edge; read from the platform.
static func _sign(batch, root: Node3D, way: Dictionary, place: Callable, station: Dictionary, Dressing) -> void:
	var basis: Basis = way.plan.basis
	var steel: Color = Dressing.lin(Color(.86, .86, .84))
	var at: Vector3 = place.call(0.0, float(way.top), float(way.back) - .3)
	for side in [-1.0, 1.0]: batch.box("furniture", at + basis.x * side * (HALF + .06) + Vector3.UP * 1.45, Vector3(.08, 2.9, .08), steel, basis)
	batch.box("furniture", at + Vector3.UP * 2.6, Vector3(HALF * 2 + .2, .56, .04), Dressing.lin(Color(.93, .76, .12)), basis)
	if root == null: return
	for face in [1.0, -1.0]:
		var label := Label3D.new()
		Words.put(label,&"font",Dressing._font())
		var tamil: bool = Dressing._tamil(station)
		Words.put(label,&"text",(("வெளியே செல்லும் வழி" if tamil else "പുറത്തേക്കുള്ള വഴി") + "\nWAY OUT") if face > 0 else (("நடைமேடைக்கு" if tamil else "പ്ലാറ്റ്ഫോമിലേക്ക്") + "\nTO THE TRAINS"))
		Words.put(label,&"font_size",40); Words.put(label,&"pixel_size",.0037); Words.put(label,&"line_spacing",-4)
		Words.put(label,&"modulate",Color(.05, .05, .05)); Words.put(label,&"outline_size",0);
		label.position = at + Vector3.UP * 2.6 + basis.z * face * .035
		label.basis = basis if face > 0 else basis * Basis(Vector3.UP, PI)
		label.visibility_range_end = 90; label.visibility_range_end_margin = 10
		Words.put(label,&"shaded",true)
		root.add_child(label)

## Where the building stands close behind the platform: the floor between them, a strip of a hand
## or two that was open down to the ground.
static func _sill(batch, plan: Dictionary, way: Dictionary, world, origin: Vector3) -> void:
	var gap: float = float(way.back) - plan.footprint.y * .5
	if gap < .02 or gap > .8 or not preload("res://game/kerala_station_building.gd").replaces(plan.id): return
	var graph: TrackGraph = world.graph
	var pieces := ceili(plan.footprint.x / 6.0)
	# (To the way's own edge on its side, a hand past the building's corner.)
	var from: float = minf(-plan.footprint.x * .5, float(way.x) + HALF - .02 if way.x < 0 else INF); var to: float = maxf(plan.footprint.x * .5, float(way.x) - HALF + .02 if way.x > 0 else -INF)
	for i in pieces:
		var x0: float = lerpf(from, to, float(i) / pieces); var x1: float = lerpf(from, to, float(i + 1) / pieces)
		var row := []
		for x: float in [x0, x1]:
			var inner: Vector3 = plan.building + plan.basis * Vector3(x, 0, plan.footprint.y * .5 - .05)
			var s := Bands.closest_s(graph, way.edge, inner)
			var rear: Vector3 = graph.position(way.edge, s) + graph.tangent(way.edge, s, 1).cross(Vector3.UP) * float(way.side) * (2.02 + rear_width(way, world))
			row.append([rear - origin, Vector3(inner.x - origin.x, rear.y - origin.y, inner.z - origin.z)])
		if (row[0][1] - row[0][0]).dot(-plan.basis.z) < .0 and (row[1][1] - row[1][0]).dot(-plan.basis.z) < .0: continue
		var up := Vector3.UP * (1.26 - .002)
		batch.quad("concrete", row[0][0] + up, row[1][0] + up, row[1][1] + up, row[0][1] + up, Vector3.UP)

static func rear_width(way: Dictionary, world) -> float:
	var station: Dictionary = preload("res://sim/priority_dispatch.gd").station(world, way.edge)
	return float(Bands.face(station, way.edge, way.side).platform_width)

## A halt's paving before its building.
static func _apron(batch, geo, plan: Dictionary, origin: Vector3) -> void:
	var size := apron_size(plan)
	var centre := apron(geo, plan) - origin
	preload("res://game/geographic_station_foundation.gd").draw(batch, geo, centre - Vector3.UP * .035, plan.basis, size, origin)
	batch.box("forecourt", centre - Vector3.UP * .015, Vector3(size.x, .10, size.y), Color.WHITE, plan.basis)

## The way's height at z in the building's frame (over a flight, the line through its steps).
static func height(line: Array, z: float) -> float:
	for i in range(1, line.size()):
		if z >= float(line[i][0]): return lerpf(line[i][1], line[i - 1][1], clampf(inverse_lerp(float(line[i][0]), float(line[i - 1][0]), z), 0.0, 1.0))
	return line[-1][1]

## Where the way leaves the platform and where it brings people, absolute, at the floor.
static func ends(geo, way: Dictionary) -> Array:
	var plan: Dictionary = way.plan
	var gate: Vector3 = plan.building + plan.basis * Vector3(float(way.x), 0, float(way.back) - .2); gate.y = way.top
	var out: Vector3 = plan.building + plan.basis * Vector3(0, 0, -plan.footprint.y * .5 - 1.8 if not plan.halt or plan.get("standin", false) else plan.front - 2.0)
	out.y = paving(geo, way)
	return [gate, out]
