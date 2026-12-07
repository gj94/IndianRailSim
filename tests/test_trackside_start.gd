extends RefCounted
## Starts chosen in Explore by time (game/trackside_start.gd): beside any track picked on
## the map, and on a chosen platform. The user, 6 Dec 2026: "spawn anywhere on map within
## 2m of tracks".
const Trackside := preload("res://game/trackside_start.gd")

## Two parallel tracks 4.5 m apart running east (+x), 1 km long, rail at 10 m.
static func _world() -> RailWorld:
	var w := RailWorld.new()
	var g := TrackGraph.new()
	g.add_node("a", Vector3(0, 10, 0)); g.add_node("b", Vector3(1000, 10, 0))
	g.add_node("c", Vector3(0, 10, 4.5)); g.add_node("d", Vector3(1000, 10, 4.5))
	g.add_edge("NEAR", "a", "b"); g.add_edge("FAR", "c", "d")
	w.graph = g
	w.stations.append({name = "Here", origin = Vector3(500, 10, 0)})
	return w

func test_the_track_nearest_a_point_is_found_with_its_place_along_it():
	var w := _world()
	var hit := Trackside.nearest_track(w.graph, Vector2(321.0, -6.0))
	if hit.get("edge", "") != "NEAR": return "found %s, not NEAR" % [hit]
	if absf(hit.s - 321.0) > .5 or absf(hit.distance - 6.0) > .1: return "s %.1f distance %.1f" % [hit.s, hit.distance]
	return true if Trackside.nearest_track(w.graph, Vector2(321.0, -200.0)).is_empty() else "a track 200 m off was taken as near"

func test_the_start_stands_two_metres_off_on_the_side_clear_of_the_other_track():
	var w := _world()
	var spot := Trackside.spot(w, "NEAR", 400.0)
	var at := Vector3(400, 10, 0)
	var off := Vector2(spot.eye.x - at.x, spot.eye.z - at.z)
	if not is_equal_approx(off.length(), Trackside.SIDE): return "%.2f m from the track, not %.1f" % [off.length(), Trackside.SIDE]
	# FAR lies at +z: the start must be on the -z side, away from it.
	if off.y > 0.0: return "the start is between the two tracks"
	if not is_equal_approx(spot.eye.y, 10.0 + Trackside.EYE): return "eye at %.2f" % spot.eye.y
	if absf(spot.forward.x) < .9: return "not looking along the track: %s" % [spot.forward]
	return true if spot.station == "Here" else "named %s" % spot.station

func test_platforms_are_listed_by_number_and_roads_without_a_platform_left_out():
	var station := {platform_tracks = ["X_P1", "X_P2", "X_P3"], platform_details = {
		X_P1 = {platform_width = 3.4, platform_numbers = [3.0]},
		X_P2 = {platform_width = 0.0},
		X_P3 = {platform_width = 3.4, platform_numbers = [1.0, 2.0]}}}
	var listed: Array = Trackside.platforms(station).map(func(p): return p.label)
	return true if listed == ["Platform 1/2", "Platform 3"] else "listed %s" % [listed]
