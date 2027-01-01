extends RefCounted
## Where the station buildings stand: station_precinct_plan.gd's places, but on the railway with the line into Chennai a building without a
## surveyed site that another line's track would run through (Kattangulathur's, on the third line) stands further out, clear of it.
## In a file of its own: the heights of the roads are fingerprinted with station_precinct_plan.gd. Without that line nothing is moved.
const Plans := preload("res://game/station_precinct_plan.gd")
const CLEAR := 2.0   # metres from the walls to a track's centre line, at least

static func plans(world, station: Dictionary) -> Array:
	var out := Plans.plans(world, station)
	if preload("res://game/station_platform_bands.gd").chennai():
		for plan: Dictionary in out: _off_the_tracks(world.graph, plan)
	return out

static func build(world, data = null) -> Dictionary:
	var bins := Plans.build(world, data)
	if preload("res://game/station_platform_bands.gd").chennai():
		var seen := {}
		for zones: Array in bins.values():
			for zone: Dictionary in zones:
				if zone.get("standin", false) and not seen.has(zone.id): seen[zone.id] = true; _off_the_tracks(world.graph, zone)
	return bins

static func _off_the_tracks(graph, plan: Dictionary) -> void:
	if not plan.get("standin", false) or plan.get("cabin", false): return
	var tracks = preload("res://game/scenery_clearance.gd").of(graph)
	var out := 0
	while out < 60 and _crossed(tracks, plan, out): out += 1
	if out == 0: return
	for key: String in ["building", "centre", "solid_centre"]: plan[key] -= plan.basis.z * float(out)

static func _crossed(tracks, plan: Dictionary, out: int) -> bool:
	var ring := PackedVector2Array(); var size: Vector2 = plan.footprint; var area := Rect2()
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		var at: Vector3 = plan.building + plan.basis * Vector3(corner.x * (size.x * .5 + CLEAR), 0, corner.y * (size.y * .5 + CLEAR) - out)
		area = Rect2(at.x, at.z, 0, 0) if ring.is_empty() else area.expand(Vector2(at.x, at.z))
		ring.append(Vector2(at.x, at.z))
	for index: int in tracks.candidates(area):
		if not Geometry2D.intersect_polyline_with_polygon(PackedVector2Array(tracks.segment(index)), ring).is_empty(): return true
	return false
