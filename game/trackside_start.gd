extends RefCounted
## Places to start a journey chosen in Explore by time: beside any track, picked on the
## map, and on a chosen platform of a station. The user, 6 December 2026: "I want to be
## able to spawn anywhere on map within 2m of tracks. Say I wanna check the recent track
## work, I should be able to spawn there."
##
## Beside the track the player starts in the free camera (fly with WASD or the sticks,
## RT/LT for speed), standing SIDE metres from the track's centre line at eye height and
## looking along it. Nothing on the railway changes: the trains stay with the AI.
const Platform := preload("res://game/platform_camera.gd")
const Surface := preload("res://game/platform_navigation.gd")
const SIDE := 2.0      # metres from the centre line: 1.2 m outside the rail
const EYE := 1.7       # eye above the rail
const OPEN := 12.0     # metres of room beyond which a side counts as open ground

## The track nearest `point` (world x, z) within `reach` metres: {edge, s, distance}, or
## {} when there is none. Looks only at edges whose bounds come within reach.
static func nearest_track(graph, point: Vector2, reach: float = 80.0, skip: String = "") -> Dictionary:
	var best := {}
	var gap := reach
	for id: String in graph.edges:
		if id == skip: continue
		var e: Dictionary = graph.edges[id]
		var box: AABB = e.get("bounds", AABB())
		if point.x < box.position.x - gap or point.x > box.end.x + gap or point.y < box.position.z - gap or point.y > box.end.z + gap: continue
		var found := _on_edge(graph, id, point)
		if found.distance < gap:
			gap = found.distance
			best = found
	return best

## The nearest point of one edge to `point`: {edge, s, distance}.
static func _on_edge(graph, id: String, point: Vector2) -> Dictionary:
	var e: Dictionary = graph.edges[id]
	var length: float = e.length
	var steps := maxi(2, ceili(length / 4.0))
	var best_s := 0.0
	var best := INF
	for i in steps + 1:
		var s := length * i / steps
		var p: Vector3 = graph.position(id, s)
		var d := Vector2(p.x, p.z).distance_squared_to(point)
		if d < best: best = d; best_s = s
	# Refine within the sample either side.
	var step := length / steps
	var lo := maxf(0.0, best_s - step)
	var hi := minf(length, best_s + step)
	for i in 16:
		var a := lerpf(lo, hi, .382)
		var b := lerpf(lo, hi, .618)
		var pa: Vector3 = graph.position(id, a)
		var pb: Vector3 = graph.position(id, b)
		if Vector2(pa.x, pa.z).distance_squared_to(point) < Vector2(pb.x, pb.z).distance_squared_to(point): hi = b
		else: lo = a
	best_s = (lo + hi) * .5
	var at: Vector3 = graph.position(id, best_s)
	return {edge = id, s = best_s, distance = Vector2(at.x, at.z).distance_to(point)}

## Where to stand beside the track at (edge, s): SIDE metres to one side, the side with
## more room from other tracks (the outside of a pair or a yard, not the gap between two
## tracks; left of the track's direction when both are open), eye height above the rail,
## looking along the track and a little towards it.
static func spot(world, edge: String, s: float) -> Dictionary:
	var graph = world.graph
	var at: Vector3 = graph.position(edge, s)
	var ahead: Vector3 = graph.tangent(edge, s, 1)
	ahead.y = 0.0
	ahead = ahead.normalized()
	var left := Vector3.UP.cross(ahead).normalized()
	var choice := 1.0
	var room := -1.0
	for side: float in [1.0, -1.0]:
		var place := at + left * side * SIDE
		var other := nearest_track(graph, Vector2(place.x, place.z), OPEN, edge)
		var clear: float = other.distance if not other.is_empty() else OPEN
		if clear > room + .05: choice = side; room = clear
	var eye := at + left * choice * SIDE + Vector3.UP * EYE
	var toward := at - eye
	toward.y = 0.0
	var forward := (ahead + toward.normalized() * .25).normalized()
	return {eye = eye, forward = forward, edge = edge, s = s, station = near_station(world, at), side = choice}

## The name of the nearest station, for the start's caption ("" beyond 30 km).
static func near_station(world, at: Vector3) -> String:
	var best := ""
	var gap := 30000.0
	for st: Dictionary in world.stations:
		var d: float = Vector2(st.origin.x - at.x, st.origin.z - at.z).length()
		if d < gap: gap = d; best = str(st.name)
	return best

## A station's platforms the player can stand on: [{road, label}], in platform order.
static func platforms(station: Dictionary) -> Array:
	var result := []
	var details: Dictionary = station.get("platform_details", {})
	for road: String in station.get("platform_tracks", []):
		var d: Dictionary = details.get(road, {})
		if float(d.get("platform_width", 0.0)) <= 0.0: continue
		var numbers: Array = d.get("platform_numbers", [])
		var label := "Platform " + "/".join(numbers.map(func(n): return str(int(n)))) if not numbers.is_empty() else "Road " + road
		result.append({road = road, label = label, first = int(numbers[0]) if not numbers.is_empty() else 999})
	result.sort_custom(func(a, b): return a.first < b.first)
	return result

## A place on one road's platform, near its middle, with room to look round: as
## persistence/railway_times.gd `station_spot` gives for a station, on the chosen road.
static func platform_spot(world, station_index: int, road: String) -> Dictionary:
	if station_index < 0 or station_index >= world.stations.size(): return {}
	var station: Dictionary = world.stations[station_index]
	var nav := Surface.new(world, road)
	if nav.edge.is_empty(): return {}
	var middle: float = (nav.start + nav.end) * .5
	for offset in [0.0, 6.0, -6.0, 12.0, -12.0, 24.0, -24.0, 48.0, -48.0, 90.0, -90.0]:
		var landing := Platform.spectator_point(nav, middle + offset)
		if landing.is_empty(): continue
		var point: Vector2 = landing.point
		if nav.obstacles.any(func(r): return r.grow(.8).has_point(point)): continue
		var eye: Vector3 = nav.point(point) + Vector3.UP * 1.65
		var toward: Vector3 = world.graph.position(road, point.x) - eye
		toward.y = 0.0
		var along: Vector3 = world.graph.tangent(road, point.x, 1)
		along.y = 0.0
		return {eye = eye, forward = (along.normalized() + toward.normalized() * .4).normalized(), station = station.name, road = road, point = point}
	return {}
