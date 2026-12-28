extends RefCounted
## Rules turn_kept and room_kept (sim/dispatch_engine.gd, _turn_of and _room_of): a train that
## has waited long for a single line has the next turn, and the next road at its far end. docs/new-day.md, "Long waits for a single line".
const Line := preload("res://tests/test_crossing_plan_way_out.gd")
const Ends := preload("res://tests/test_way_out.gd")
const Departs := preload("res://tests/test_overtake_departs.gd")
const Policy := preload("res://sim/priority_dispatch.gd")
const Frames := preload("res://sim/line_frames.gd")
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const Timetable := preload("res://sim/timetable.gd")

## O and T stand side by side at Thiruvananthapuram Central for the single line to Nemom; X is
## on it, coming in, so neither can go. T's road would come clear first. `waited`: how long O
## has stood, in seconds.
func _asked(waited: float, change: Callable = func(_w): pass) -> String:
	var w := Kerala.build_traffic()
	w.dispatcher().future_clearances.enabled = false
	w.trains.clear()
	_train(w, "O", "TVC_P3", 1); _train(w, "T", "TVC_P2", 1)
	var x := _train(w, "X", "NEM_P2", -1)
	for id: String in w.single_line_sections:
		if w.single_line_sections[id] == "TVC_single" and w.graph.edges[id].length > 600.0: w.place_train(x, id, 500.0, -1); break
	x.timetable.at_stop = false
	var e = w.dispatcher()
	e._wait_since["O"] = w.time - waited
	e.states["O"] = {status = "blocked", alternatives = e._planner.candidates(w, w.trains.O, w.next_signal(w.trains.O).id)}
	change.call(w)
	var source: String = w.next_signal(w.trains.T).id
	for option in w.route_options(source):
		if option.edges.any(func(p): return w.single_line_sections.has(p.edge)): return e._turn_of(w, w.trains.T, source, {destination = option.destination})
	return "no route onto the line"

func _train(w: RailWorld, id: String, road: String, dir: int) -> Train:
	var t := Train.new(id, 180.0)
	t.dispatch_priority = 30; t.automatic = true
	w.place_train(t, road, float(w.graph.edges[road].length) - 100.0 if dir == 1 else 100.0, dir)
	var tt := Timetable.new()
	tt.departure = w.clock_seconds() - 10.0
	tt.stops = [{block = road, name = road, direction = dir, s = t.head_s, minutes_from_origin = 0.0, dwell_minutes = 0.0},
		{block = "NYY_P1" if dir == 1 else "TVC_P1", name = "end", direction = dir, s = 400.0, minutes_from_origin = 30.0, dwell_minutes = 0.0}]
	tt.index = 0; tt.at_stop = true
	t.timetable = tt
	return t

func test_a_train_that_has_waited_longer_goes_first():
	if _asked(60.0) != "": return "O goes first after a minute"
	var first := _asked(200.0)
	return true if first == "O" else "T takes the line ahead of O (%s)" % first

func test_not_before_a_vande_bharat_nor_one_that_has_waited_longer():
	if _asked(1500.0, func(w): w.trains.T.dispatch_priority = 95) != "": return "a Vande Bharat waits its turn behind a local"
	if _asked(400.0, func(w): w.dispatcher()._wait_since["T"] = w.time - 500.0) != "": return "the one that has waited longer gives way"
	# A higher class keeps its place until two thirds of the half hour allowed.
	if _asked(1000.0, func(w): w.trains.T.dispatch_priority = 60) != "": return "a mail gives way to a local too soon"
	return true if _asked(1300.0, func(w): w.trains.T.dispatch_priority = 60) == "O" else "nothing bounds O's wait against a higher class"

func test_not_when_it_waits_for_something_else():
	# Held for an overtake or a crossing.
	if _asked(400.0, func(w): w.dispatcher().states.O.status = "held") != "": return "T waits for a train that is itself held"
	# The station full: T's going is what lets X in.
	var full := func(w): _train(w, "Y", "TVC_P1", 1); _train(w, "Z", "TVC_P4", 1); _train(w, "Q", "TVC_P5", 1)
	return true if _asked(400.0, full) == "" else "T is kept in a full station"

## O stands at PA for EA, the end of the single line, where X has one road; T, on the double
## line from NA, asks for the other.
func _far_end(waited: float, with_x: bool = true) -> String:
	var w := Ends._map()
	w.clock_start = 8.0 * 3600.0
	Line._train(w, "O", ["PA_P1", "NA_P2"], 1)
	if with_x: Line._train(w, "X", ["EA_P2", "WA_P1"], -1)
	var t := Line._train(w, "T", ["NA_P1", "EA_P1", "WA_P1"], -1)
	w.place_train(t, "EA_NA_U1", 600.0, -1)
	t.timetable.index = 1; t.timetable.at_stop = false
	for x: Train in w.trains.values(): x.dispatch_priority = 30
	var e = w.dispatcher()
	e._wait_since["O"] = w.time - waited
	for option in w.route_options("EA_NA_U1-H"):
		if option.edges[-1].edge == "EA_P1": return e._room_of(w, t, "EA_NA_U1-H", {destination = option.destination})
	return "no route to EA_P1"

func test_the_last_road_at_the_far_end_is_kept_for_a_train_that_has_waited_long():
	if _far_end(60.0) != "": return "kept after a minute"
	if _far_end(400.0) != "O": return "T takes the only road O could come on to (%s)" % _far_end(400.0)
	return true if _far_end(400.0, false) == "" else "kept although another road is free"

## Rule ends_here: a superfast running in to end at the Central never passes a train that is to
## leave it over the single line.
func _held_for(ends: bool, rule: bool) -> String:
	var w := Kerala.build_traffic()
	w.dispatcher().future_clearances.enabled = false
	w.trains.clear()
	var l := _train(w, "L", "TVC_P3", 1)
	var s := _train(w, "S", "TVCN_P1", 1)
	s.dispatch_priority = 75
	s.timetable.at_stop = false
	s.timetable.stops[0].block = "TVC_P1"
	if ends: s.timetable.stops.resize(1)
	w.place_train(s, "TVP_P1", 500.0, 1)
	w.dispatcher().rules.ends_here = rule
	return Policy.conflict(w, l, Frames.by_code(w, "TVC")).get("other", "")

func test_no_train_waits_to_be_passed_by_one_that_goes_no_further():
	if _held_for(true, false) != "S": return "not held without the rule: rework this test"
	if _held_for(true, true) != "": return "held for a train that ends its run beside it"
	return true if _held_for(false, true) == "S" else "not held for one that goes on"

## Rule hold_bound: at a station of this size a train is not held past half an hour in all, and
## not past a quarter where it goes on over a single line.
func _held_after(minutes: float, priority: int, rule: bool, over_line := false) -> String:
	var f: Dictionary = Departs.new().fixture(150.0)
	var w: RailWorld = f.w
	w.dispatch_holds.clear()
	f.held.timetable.departure = w.clock_seconds() - minutes * 60.0
	f.overtaker.dispatch_priority = priority
	w.dispatcher().rules.hold_bound = rule
	var st := Frames.by_code(w, "TVCN")
	if over_line:
		var planner = w.dispatcher()._planner
		planner.onward_section(w, f.held, st)
		for key: String in planner._onward_cache: planner._onward_cache[key] = "a single line"
	return Policy.conflict(w, f.held, st).get("other", "")

func test_the_holds_for_one_train_after_another_have_an_end():
	if _held_after(29.0, 55, false) != "M062": return "not held without the rule: rework this test"
	if _held_after(29.0, 55, true) != "": return "held past half an hour for a mail"
	if _held_after(5.0, 55, true) != "M062": return "not held after five minutes"
	if _held_after(14.5, 55, true) != "M062": return "not held after a quarter of an hour on double line"
	if _held_after(14.5, 55, true, true) != "": return "held past a quarter of an hour before a single line"
	return true if _held_after(29.0, 95, true) == "M062" else "let out in front of a Vande Bharat"
