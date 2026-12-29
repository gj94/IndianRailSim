extends RefCounted
## Rule rake_in (28 Dec 2026, sim/dispatch_engine.gd): the rake of an ended service gives
## way at the points to a booked train about to use them, and never without end.
const Depot := preload("res://sim/depot_workings.gd")
const Timetable := preload("res://sim/timetable.gd")

## Two platform roads joining into one lead, and behind it the main line and a depot road.
## T has ended its run on the first; O stands on the second and leaves in `leaves_in`.
func scene(leaves_in: float) -> RailWorld:
	var w := RailWorld.new()
	for n in [["a", 0, 0], ["a2", 0, 50], ["b", 1000, 0], ["c", 1300, 0], ["d", 3000, 0], ["e", 2300, 100]]:
		w.graph.add_node(n[0], Vector3(n[1], 0, n[2]))
	w.graph.add_edge("one", "a", "b"); w.graph.add_edge("two", "a2", "b")
	w.graph.add_edge("lead", "b", "c"); w.graph.add_edge("main", "c", "d")
	w.graph.add_edge("depot", "c", "e", [], 15.0 / 3.6)
	w.graph.add_switch("b", "lead", "one", "two", 50); w.graph.add_switch("c", "lead", "main", "depot", 50)
	w.add_signal("S1", "one", 1, 100); w.add_signal("S2", "two", 1, 100)
	w.depots.depot = {name="Test depot", direction=1, station="TEST"}
	var t := Train.new("T", 400); w.place_train(t, "one", 700, 1)
	booked(t, "one", "one", 0.0); t.timetable.index = 1; t.timetable.at_stop = true
	t.timetable.actual_arrivals.assign([0.0, 0.0]); t.service_complete = true; t.controller = -1
	var o := Train.new("O", 400); w.place_train(o, "two", 700, 1)
	o.dispatch_priority = 55; o.automatic = true
	w.dispatcher().enabled = true; w.dispatcher().rules.rake_in = true
	Depot.update(w, t); w.time += 91; Depot.update(w, t)
	booked(o, "two", "main", w.clock_seconds() + leaves_in); o.timetable.at_stop = true
	o.timetable.actual_arrivals.assign([w.clock_seconds(), -1.0])
	return w

func booked(t: Train, from: String, to: String, departure: float) -> void:
	t.timetable = Timetable.new(); t.timetable.departure = departure
	t.timetable.stops = [{block=from, name="Here", direction=1, s=700.0, minutes_from_origin=0.0, dwell_minutes=0.0},
		{block=to, name="There", direction=1, s=1000.0 if to == "main" else 700.0, minutes_from_origin=5.0, dwell_minutes=0.0}]
	t.timetable.actual_arrivals.assign([-1.0, -1.0]); t.timetable.actual_departures.assign([-1.0, -1.0])

func rake_goes(w) -> bool:
	w.dispatcher().run_cycle(true)
	return not w.signals.S1.route.is_empty()

func test_the_rake_lets_the_booked_train_go_first():
	var w := scene(60.0)
	if not Depot.active(w.trains.T): return "The rake has no depot working: rework this test"
	if rake_goes(w): return "The rake took the points a minute before the booked train needs them"
	var said: Dictionary = w.dispatcher().states.T
	if said.status != "held" or said.blockers.is_empty() or said.blockers[0].train != "O": return str(said)
	for i in 1200:
		w.step(.5)
		if not w.events.is_empty(): return str(w.events)
		if Depot.finished(w, w.trains.T): return true if w.trains.O.path[0].edge == "main" else "The rake went first"
	return "The rake never went: " + str(w.dispatcher().states.T.reason)

func test_it_goes_at_once_without_the_rule_or_with_nobody_near():
	var w := scene(60.0); w.dispatcher().rules.rake_in = false
	if not rake_goes(w): return "It waits without the rule too: " + str(w.dispatcher().states.T)
	return true if rake_goes(scene(600.0)) else "It waits for a train that leaves in ten minutes"

func test_it_does_not_wait_for_a_train_that_cannot_go_nor_without_end():
	var w := scene(60.0)
	w.place_train(Train.new("X", 200), "main", 1500, 1)
	if not rake_goes(w): return "It waits for a train whose road is taken: " + str(w.dispatcher().states.T)
	w = scene(60.0)
	w.dispatcher()._vb_yield.T = {source="S1", since=w.clock_seconds() - w.dispatcher().VB_YIELD_MAX - 1.0}
	return true if rake_goes(w) else "It has waited its longest and still waits"
