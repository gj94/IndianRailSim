extends RefCounted
## No earth lies across a track, and no road's railing stands on one (game/geographic_data.gd install_railway,
## game/geographic_road_surface.gd on_a_track).
const Surface := preload("res://game/geographic_road_surface.gd")
const Tunnels := preload("res://game/geographic_tunnels.gd")
const TOP := .5     # rail top over the track's own height

## Every track beside its line's middle (loops, throats), every 4 m: the ground is no higher than the ballast.
func test_no_ridge_lies_across_a_track():
	# (With the line into Chennai, whose tables stand beside the shared ones: tests/test_chennai_scenery.gd.)
	var w = preload("res://tests/test_mapped_loops.gd").without_chennai()
	var Kerala := preload("res://sim/layouts/kerala_coast.gd")
	Kerala.todays_railway(false); Kerala.chennai_line = false   # (the land reads the same switches)
	var geo = preload("res://game/geographic_data.gd").new(w.scenery.route)
	geo.install_railway(w)
	var bad := _ridge(w, geo)
	Kerala.todays_railway()
	return bad if bad != "" else true

func _ridge(w: RailWorld, geo) -> String:
	var looked := 0
	for id: String in w.graph.edges:
		var e: Dictionary = w.graph.edges[id]
		if maxf(absf(e.lateral), maxf(absf(w.graph.nodes[e.a].lateral), absf(w.graph.nodes[e.b].lateral))) <= 6.0: continue
		for s in range(0, ceili(e.length) + 1, 4):
			var p: Vector3 = w.graph.position(id, minf(s, e.length))
			looked += 1
			var over: float = geo.ground_at(p.x, p.z) - p.y - TOP
			if over > -.2 and Tunnels.at(lerpf(e.chainage_start, e.chainage_end, minf(1.0, s / e.length)), 40.0).is_empty(): return "%s at %d m: ground %.2f m over the rails" % [id, s, over]
	return "" if looked > 50000 else "only %d places looked at" % looked

class Land extends RefCounted:
	var vegetation_clearance = preload("res://game/geographic_scenery_occupancy.gd").new()
	func nearest_rail(_x: float, _z: float) -> Dictionary: return {height = 10.0, distance = 0.0}

func test_a_roads_railing_stops_at_a_track_on_the_level_only():
	var land := Land.new()
	land.vegetation_clearance.add_road(Vector2(-50, 0), Vector2(50, 0), 0.0)
	for row: Array in [[10.4, 0.0, true], [10.4, 12.0, false], [17.0, 0.0, false], [4.0, 0.0, false]]:
		var a := Vector3(0, row[0], row[1] - 2.0); var b := Vector3(0, row[0], row[1] + 2.0)
		if Surface.on_a_track(land, a, b) != row[2]: return "road at %.1f m, %.0f m from the track: %s" % [row[0], row[1], not row[2]]
	return true
