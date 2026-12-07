extends RefCounted
## A train running through a station asks for the starter once it is between the
## green and the yellow (dispatch_engine._prepare_run_through, 3 December 2026).
## Straight line along +X, 600 m roads: AUTO (automatic) | HOME | station e2-e3 | STARTER | on to e6.
func fixture(call_block: String = "e6", place_on: String = "e1", place_s: float = 100.0) -> RailWorld:
	var w := RailWorld.new()
	for i in 8:w.graph.add_node(str(i), Vector3(i * 600, 0, 0))
	for i in 7:w.graph.add_edge("e" + str(i), str(i), str(i + 1))
	w.add_signal("AUTO", "e0", 1);w.automatic_signals.append("AUTO")
	w.add_signal("HOME", "e1", 1);w.add_signal("STARTER", "e3", 1);w.add_signal("ADV", "e5", 1)
	var t := Train.new("T", 100);w.place_train(t, place_on, place_s, 1)
	t.timetable = preload("res://sim/timetable.gd").new()
	t.timetable.configure({departure="08:00", stops=[{block=place_on, minutes_from_origin=0}, {block=call_block, minutes_from_origin=8}]}, w, t)
	t.timetable.index = 1;t.timetable.at_stop = false;t.automatic = true;t.speed = 25
	w._update_automatic_blocks()
	return w

func cycles(w: RailWorld, n: int = 2) -> void:
	for i in n:w.dispatcher().run_cycle(true)

func test_run_through_clears_the_starter_and_the_home_shows_green():
	var w := fixture();cycles(w)
	if w.signals.HOME.route.is_empty():return "Home not set"
	if w.signals.STARTER.route.is_empty():return "Starter not asked for"
	return w.aspect("HOME") == RailWorld.Aspect.GREEN

func test_a_train_calling_at_the_station_keeps_the_yellow():
	var w := fixture("e3");cycles(w)
	return not w.signals.HOME.route.is_empty() and w.signals.STARTER.route.is_empty() and w.aspect("HOME") == RailWorld.Aspect.YELLOW

func test_not_before_the_train_passes_the_green():
	# Still approaching AUTO: the home may be prepared, the starter not yet.
	var w := fixture("e6", "e0", 300);cycles(w)
	return w.signals.STARTER.route.is_empty()

func test_occupied_line_beyond_keeps_the_starter_red():
	var w := fixture();w.place_train(Train.new("AHEAD", 80), "e4", 300, 1);cycles(w)
	return w.signals.STARTER.route.is_empty() and w.aspect("HOME") == RailWorld.Aspect.YELLOW

func test_operator_red_and_holds_still_rule():
	var w := fixture();w.dispatcher().inhibited_signals.STARTER = true;cycles(w)
	if not w.signals.STARTER.route.is_empty():return "Operator red overridden"
	w = fixture();cycles(w, 1);w.dispatcher().operator_holds.T = true;cycles(w)
	return w.signals.STARTER.route.is_empty()

func test_rule_off_is_the_old_behaviour():
	var w := fixture();w.dispatcher().rules.run_through = false;cycles(w)
	return not w.signals.HOME.route.is_empty() and w.signals.STARTER.route.is_empty()

func test_not_onto_a_single_line():
	# Taking a single line's direction early upsets planned crossings: as before there.
	var w := fixture();w.single_line_sections["e4"] = "S";cycles(w)
	return not w.signals.HOME.route.is_empty() and w.signals.STARTER.route.is_empty()
