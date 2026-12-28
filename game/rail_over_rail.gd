extends RefCounted
## Where one track passes over another (Podanur's flyover): the wires below keep their supports out of
## that bridge (game/geographic_ohe_layout.gd), and its piers stand clear of the tracks below
## (game/geographic_bridge_deck.gd). Road bridges have their own data; these are found on the railway itself.
const APART := 4.0         # metres between the two at least: less is no bridge
const CELL := 24.0
const STEP := 12.0
const ALONG := 45.0        # metres each way of the crossing that belong to it
const PIER_ROOM := 2.6     # a pier from the centre line of a track below: the train and half a metre

## [{over, s, under, t, gap}], each place once: edge ids, metres along them, metres between the rails.
## Over a second for the whole railway: the wires' layout asks once and is kept with the prepared scenery
## (geographic_ohe_layout.gd `rail_bridges`).
static func find(graph) -> Array:
	# The lowest and highest rail of each cell; then the tracks of those with room for a bridge.
	var low := {}; var high := {}
	for id: String in graph.edges:
		var points: PackedVector3Array = graph.edges[id].points
		var before := points[0]
		for p: Vector3 in points:
			var parts := ceili(before.distance_to(p) / STEP)
			for k in range(1, parts + 1):
				var q := before.lerp(p, float(k) / parts)
				var cell := Vector2i(floori(q.x / CELL), floori(q.z / CELL))
				var y: float = low.get(cell, INF)
				if q.y < y: low[cell] = q.y
				if y == INF or q.y > high[cell]: high[cell] = q.y
			before = p
	var asked := {}
	for cell: Vector2i in low:
		# (The two may lie on either side of a cell's border.)
		var least: float = low[cell]; var most: float = high[cell]
		for beside: Vector2i in [cell + Vector2i(1, 0), cell + Vector2i(0, 1), cell + Vector2i(1, 1), cell + Vector2i(1, -1)]:
			if low.has(beside): least = minf(least, low[beside]); most = maxf(most, high[beside])
		if most - least >= APART:
			for x in range(-1, 2):
				for z in range(-1, 2): asked[cell + Vector2i(x, z)] = {}
	if asked.is_empty(): return []
	for id: String in graph.edges:
		var points: PackedVector3Array = graph.edges[id].points
		var before := points[0]
		for p: Vector3 in points:
			for k in range(1, ceili(before.distance_to(p) / STEP) + 1):
				var q := before.lerp(p, float(k) / ceili(before.distance_to(p) / STEP))
				var cell := Vector2i(floori(q.x / CELL), floori(q.z / CELL))
				if asked.has(cell): asked[cell][id] = true
			before = p
	var done := {}; var found := []
	for cell: Vector2i in asked:
		var names: Array = asked[cell].keys(); names.sort()
		for i in names.size():
			for j in range(i + 1, names.size()):
				var pair: String = names[i] + "|" + names[j]
				if done.has(pair): continue
				done[pair] = true
				_cross(graph, names[i], names[j], found)
	return found

static func _cross(graph, one: String, two: String, found: Array) -> void:
	var p: PackedVector3Array = graph.edges[one].points; var q: PackedVector3Array = graph.edges[two].points
	var box := AABB(q[0], Vector3.ZERO)
	for v in q: box = box.expand(v)
	for i in p.size() - 1:
		if maxf(p[i].x, p[i + 1].x) < box.position.x or minf(p[i].x, p[i + 1].x) > box.end.x or maxf(p[i].z, p[i + 1].z) < box.position.z or minf(p[i].z, p[i + 1].z) > box.end.z: continue
		var a := Vector2(p[i].x, p[i].z); var b := Vector2(p[i + 1].x, p[i + 1].z)
		for j in q.size() - 1:
			var c := Vector2(q[j].x, q[j].z); var d := Vector2(q[j + 1].x, q[j + 1].z)
			var at = Geometry2D.segment_intersects_segment(a, b, c, d)
			if at == null: continue
			var u: float = a.distance_to(at) / maxf(.001, a.distance_to(b)); var v: float = c.distance_to(at) / maxf(.001, c.distance_to(d))
			var gap: float = lerpf(p[i].y, p[i + 1].y, u) - lerpf(q[j].y, q[j + 1].y, v)
			if absf(gap) < APART: continue
			var s: float = lerpf(graph.edges[one].cum[i], graph.edges[one].cum[i + 1], u); var t: float = lerpf(graph.edges[two].cum[j], graph.edges[two].cum[j + 1], v)
			found.append({over = one, s = s, under = two, t = t, gap = gap} if gap > 0.0 else {over = two, s = t, under = one, t = s, gap = -gap})

## `places`: what find() gave. Whether a pier over this footprint (world x and z) stands clear of every track that passes under `over`.
static func pier_clear(graph, places: Array, over: String, ring: PackedVector2Array) -> bool:
	for place: Dictionary in places:
		if place.over != over: continue
		var length: float = graph.edges[place.under].length
		var before := Vector2.INF
		for k in range(-int(ALONG / 3.0), int(ALONG / 3.0) + 1):
			var p: Vector3 = graph.position(place.under, clampf(place.t + k * 3.0, 0.0, length))
			var here := Vector2(p.x, p.z)
			if Geometry2D.is_point_in_polygon(here, ring): return false
			if before.is_finite() and before != here:
				for i in ring.size():
					var pair := Geometry2D.get_closest_points_between_segments(before, here, ring[i], ring[(i + 1) % ring.size()])
					if pair[0].distance_to(pair[1]) < PIER_ROOM: return false
			before = here
	return true
