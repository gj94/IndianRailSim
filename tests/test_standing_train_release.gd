extends RefCounted
## The Turavur standstill (R72 delayed-day run, 30 Nov 2026). A southbound train
## stands at a two-road single-line station; a northbound train is already on
## the single line it must leave by, and a second southbound train is on the
## line behind it. Each approaching train was held outside to keep the one free
## road for the other, so nothing could ever move. The northbound train must be
## received: only its arrival lets the standing train go.
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const Planner := preload("res://sim/dispatch_planner.gd")
## The standing train is on road 2; road 3 is the one passenger road left.
const FREE := "TUVR_P3"

func fixture() -> Dictionary:
	var w := Kerala.build_traffic()
	w.dispatcher().future_clearances.enabled = false
	for id in w.trains.keys():
		if id not in ["K1", "K3", "K4"]: w.trains.erase(id)
	var standing: Train = w.trains.K1   # southbound stopping train, on to Nagercoil
	var north: Train = w.trains.K4      # northbound, calls at Turavur then Ernakulam
	var behind: Train = w.trains.K3     # southbound Vande Bharat
	w.place_train(standing, "TUVR_P2", w.graph.edges["TUVR_P2"].length - 60.0, 1)
	standing.speed = 0.0
	# Northbound, 150 m short of the Turavur home on the single line from Vayalar.
	var from_south := ""
	for id: String in w.graph.edges:
		if id.begins_with("TUVR_VAY_M") and w.single_line_sections.has(id) and (from_south.is_empty() or w.graph.edges[id].chainage_start < w.graph.edges[from_south].chainage_start): from_south = id
	w.place_train(north, from_south, north.length + 150.0, -1)
	# Southbound, on the last block from Ezhupunna.
	var from_north := ""
	for id: String in w.graph.edges:
		if id.begins_with("EZP_TUVR_M") and w.single_line_sections.has(id) and (from_north.is_empty() or w.graph.edges[id].chainage_end > w.graph.edges[from_north].chainage_end): from_north = id
	w.place_train(behind, from_north, w.graph.edges[from_north].length - 150.0, 1)
	for t: Train in [north, behind]:
		for i in t.timetable.stops.size():
			if str(t.timetable.stops[i].block).begins_with("TUVR_"): t.timetable.index = i
		t.timetable.at_stop = false; t.speed = 0.0
	for i in standing.timetable.stops.size():
		if str(standing.timetable.stops[i].block).begins_with("TUVR_"): standing.timetable.index = i
	return {w=w, standing=standing, north=north, behind=behind}

func _into_free_road(w: RailWorld, t: Train) -> Array:
	var sig: Dictionary = w.next_signal(t)
	if sig.is_empty(): return []
	return w.route_options(sig.id).filter(func(o): return o.edges[-1].edge == FREE)

func test_the_train_that_frees_the_standing_one_is_received():
	var f := fixture(); var w: RailWorld = f.w
	var options := _into_free_road(w, f.north)
	if options.is_empty(): return "No route from the Vayalar side into the free road"
	var planner := Planner.new()
	# The situation is the real one: three trains claim two passenger roads.
	var turavur: Dictionary = w.stations.filter(func(s): return s.code == "TUVR")[0]
	var others: Array = planner._station_claims(w, turavur).filter(func(c): return c.id != f.north.id)
	if Planner._can_berth(others + [{id=f.north.id, roads=[FREE]}]): return "Fixture does not fill the station"
	var reason: Dictionary = planner.admission_reason(w, f.north, options[0])
	if not reason.is_empty(): return "Northbound train held outside: " + str(reason.reason)
	return true

func test_the_train_behind_the_standing_one_still_waits_for_a_road():
	var f := fixture(); var w: RailWorld = f.w
	var options := _into_free_road(w, f.behind)
	if options.is_empty(): return "No route from the Ezhupunna side into the free road"
	# Receiving it would fill the station with two southbound trains facing a
	# northbound one on their only way out.
	var reason: Dictionary = Planner.new().admission_reason(w, f.behind, options[0])
	if reason.is_empty(): return "Southbound train took the last road ahead of the train that frees the station"
	return true

func test_a_terminating_standing_train_is_no_reason_to_receive():
	var f := fixture(); var w: RailWorld = f.w
	# The standing train ends here: receiving the northbound train frees nothing.
	var stops: Array = f.standing.timetable.stops
	f.standing.timetable.stops = stops.slice(0, f.standing.timetable.index + 1)
	var options := _into_free_road(w, f.north)
	if options.is_empty(): return "No route into the free road"
	var turavur: Dictionary = w.stations.filter(func(s): return s.code == "TUVR")[0]
	if Planner.new()._frees_a_standing_train(w, f.north, turavur, [{id="K1", roads=["TUVR_P2"]}, {id="K3", roads=["TUVR_P2", FREE]}], FREE): return "A finished train was treated as waiting to leave"
	return true
