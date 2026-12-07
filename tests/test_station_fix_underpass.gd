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
