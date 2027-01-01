extends RefCounted
## Policy.station_ahead (sim/priority_dispatch.gd): where a starter's routes lead partly to a depot
## and partly, with no home signal between, to the next station's roads, the road there is chosen
## as from a home signal: the train's own main before the other.
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const Services := preload("res://sim/trial_services.gd")
const Policy := preload("res://sim/priority_dispatch.gd")

func test_the_road_at_the_next_station_is_chosen_from_a_starter_that_leads_there():
	Kerala.todays_railway(false)
	var w := Kerala.build(true)
	Kerala.todays_railway(true)
	w.clock_start = 10.0 * 3600.0
	var t := Services.service(w, "T", "memu3", [["NJT", 1], ["NCJ", 1, "R"], ["AAY", 1]], "09:30", 60.0, true)
	if t == null: return "not booked"
	var road: String = t.timetable.stops[1].block
	w.place_train(t, road, w.graph.edges[road].length * .5, -1)
	t.lifecycle = "active"; t.timetable.index = 2; t.timetable.at_stop = false
	var starter: String = road.replace("_P", "-N")
	var options: Array = w.route_options(starter)
	if Policy.station(w, options[0].edges[-1].edge).get("code", "") == "NBPB": return "its first route leads to the station: rework this test"
	if Policy.station_ahead(w, options).get("code", "") != "NBPB": return "no station seen ahead of " + starter
	var choice := Policy.choose_platform(w, t, options, t.timetable.stop_ahead(), starter)
	if choice.is_empty(): return "no road chosen"
	return true if choice.option.edges[-1].edge == "NBPB_P1" else "sent to " + choice.option.edges[-1].edge
