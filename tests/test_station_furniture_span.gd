extends RefCounted
## Platform furniture (lamps, benches, number boards: game/station_furniture.gd) stands
## on the platform as the railway lays it (sim/berth_clearance.gd `platform_span`). The
## furniture kept its own copy of the old centred rule, which did not know the mapped
## platform spans of the stations rebuilt on 6 Dec 2026 (the other PC's hand-over).
const Furniture := preload("res://game/station_furniture.gd")
const Berths := preload("res://sim/berth_clearance.gd")
const Times := preload("res://persistence/railway_times.gd")
const Kerala := preload("res://sim/layouts/kerala_coast.gd")

func test_furniture_and_the_railway_agree_on_every_platform():
	Kerala.todays_railway(false)
	var catalogue := Times.catalogue()
	if not catalogue.ok: return "no catalogue: " + str(catalogue.reason)
	var w: RailWorld = Times.load_state(catalogue.data.states[0]).world
	var checked := 0
	var mapped := 0
	for station: Dictionary in w.stations:
		for road: String in station.get("platform_tracks", []):
			if not w.graph.edges.has(road): continue
			var railway: Vector2 = Berths.platform_span(w, road)
			var furniture: Vector2 = Furniture._span_of(w.graph.edges[road])
			if not railway.is_equal_approx(furniture): return "%s: furniture %s, railway %s" % [road, furniture, railway]
			checked += 1
			if w.graph.edges[road].has("platform_span"): mapped += 1
	if mapped == 0: return "no road with a mapped platform span: the test no longer covers the rebuilt stations"
	return true if checked > 300 else "only %d platform roads checked" % checked
