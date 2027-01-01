extends RefCounted
## A road's cutting under a rail bridge (Earthworks.underpass, 1 December 2026) may not
## take the ground from under a track that has no bridge. The first version did, at
## Kollam's loops beside the bridged main line and beyond both ends of ten short spans.
const Layout := preload("res://sim/layouts/kerala_coast.gd")
const WHERE := ["QLN_P3", "QLN_P5", "TCR_XRD0", "TCR_XOVER_R0", "TRVL_P4", "ALLP_PUPR_M1", "TZH_KVTA_D1", "VTK_MUC_D1_C1"]

func test_no_track_off_a_bridge_stands_over_a_road_cutting():
	var w := Layout.build()
	var geo = preload("res://game/geographic_data.gd").new(w.scenery.route)
	geo.install_railway(w)
	geo.station_sites = preload("res://game/coastal_station_sites.gd").build(w)
	for id: String in WHERE:
		if not w.graph.edges.has(id): return "the layout no longer has " + id
		var edge: Dictionary = w.graph.edges[id]
		for s in range(10, int(edge.length) - 10, 20):
			var p: Vector3 = w.graph.position(id, s)
			if geo.nearest_rail(p.x, p.z).bridge: continue
			var under: float = geo.ground_at(p.x, p.z) - (p.y - .15)
			if under < -.5: return "%s at %d m: the ground is %.1f m below the track bed" % [id, s, -under]
	return true

func test_the_cutting_is_still_made_under_the_bridge_itself():
	# Kayamkulam, state highway SH5: the road must keep its headroom under the span.
	var w := Layout.build()
	var geo = preload("res://game/geographic_data.gd").new(w.scenery.route)
	geo.install_railway(w)
	geo.station_sites = preload("res://game/coastal_station_sites.gd").build(w)
	var deepest := 0.0
	for dx in range(-30, 31, 3):
		for dz in range(-30, 31, 3):
			var x := 23920.0 + dx
			var z := 87391.0 + dz
			var rail: Dictionary = geo.nearest_rail(x, z)
			if not rail.bridge or rail.distance > 3.0: continue
			deepest = maxf(deepest, float(rail.height) - geo.ground_at(x, z))
	return true if deepest >= 6.0 else "headroom under the Kayamkulam bridge is %.1f m" % deepest

func test_beside_water_a_road_under_the_railway_stays_dry_or_ends():
	# As tools/maps/road_surfaces.py: by the canals of Kochi the trench would lie under the water, and there is no room
	# between the water and the girders. Nothing is dug there; the roads end on both sides.
	var w := Layout.build()
	var geo = preload("res://game/geographic_data.gd").new(w.scenery.route)
	geo.install_railway(w)
	var Earth := preload("res://game/geographic_earthworks.gd")
	for at in [Vector2(530.8, 2275.6), Vector2(107.2, 1874.6), Vector2(1619.0, 8559.9)]:
		var level: float = Earth.water_near(geo, at)
		if level < -1.0: return "no water beside %s" % at
		for road in Earth.underpass_roads(geo, Vector2i((at / 512).floor())):
			if road.crossing.distance_to(at) < 20: return "a road is dug at %s, the water beside it is at %.1f" % [at, level]
	# By Chilavannur Lake there is room: the road goes through, dry, with its height bar.
	var lake := Vector2(940.6, 2723.9)
	var kept: Array = Earth.underpass_roads(geo, Vector2i(1, 5)).filter(func(r): return r.crossing.distance_to(lake) < 20)
	if kept.is_empty() or not kept[0].low: return "the road at %s does not go through" % lake
	var floor_y: float = kept[0].rail_y - Earth.UNDERPASS_DEPTH
	if absf(floor_y - Earth.water_near(geo, lake) - .3) > .01: return "its floor is at %.2f" % floor_y
	# Its cutting goes on along the road it leads into: no cliff between the two.
	var before := INF
	for x: Vector2 in [Vector2(936.9, 2729.7), Vector2(934, 2733.6), Vector2(930.6, 2735.1), Vector2(926.3, 2735.8), Vector2(922.1, 2734.8)]:
		var h: float = geo.ground_at(x.x, x.y)
		if before < INF and absf(h - before) > 1.5: return "a step of %.1f m at %s" % [h - before, x]
		before = h
	# Away from water nothing changes (Kayamkulam).
	if Earth.water_near(geo, Vector2(23920, 87391)) != -INF: return "water at Kayamkulam's bridge"
	return true

func test_the_height_bar_stands_where_a_road_ends_soon():
	var Over := preload("res://game/crossing_dressing_over.gd")
	# A skew bridge: its far corner is 20 m off, the road leaves it after 5 m and ends after 9.
	var ring := PackedVector2Array([Vector2(-20, -5), Vector2(20, -5), Vector2(20, 5), Vector2(-20, 5)])
	var road := [Vector2(0, -40), Vector2(0, 9)]
	var out: float = Over._way_out(road, 1, Vector2.ZERO, 1, ring, 20.0)
	if absf(out - 5) > .6: return "the road leaves the bridge after %.1f m" % out
	return true if not Over._walk(road, 1, Vector2.ZERO, 1, out + 2.5).is_empty() else "no room for the bar"

func test_the_wall_of_a_low_road_stands_on_the_side_of_the_water():
	var Over := preload("res://game/crossing_dressing_over.gd")
	var lake := {corner = Vector2.ZERO, feature = {kind = "water", water_height = 1.0,
		geometry = {type = "Polygon", coordinates = [[[5, 0], [50, 0], [50, 50], [5, 50], [5, 0]]]}}}
	if Over._wet_sides([lake], Vector2(1, 25), Vector2(2.5, 0)) != [1]: return "not at the lake alone"
	if Over._wet_sides([lake], Vector2(-30, 25), Vector2(2.5, 0)) != []: return "a wall far from the lake"
	return true
