extends RefCounted
## Two tracks that share no points but come too close for two trains (sim/fouling.gd): a diamond
## made by hand. A runs west to east (A0 with signal SA, A1, A2), B south to north (B0 with SB, B1,
## B2); A1 and B1 cross at their middle. Every question both ways, and in the script and the library.
const ROWS := [{a = "A1", a0 = 480.0, a1 = 520.0, b = "B1", b0 = 480.0, b1 = 520.0}]

static func _map(rows: Array = ROWS) -> RailWorld:
	var w := RailWorld.new()
	for line in ["A", "B"]:
		for i in 4:
			var along := -1500.0 + 1000.0 * i
			w.graph.add_node("%s_%d" % [line, i], Vector3(along, 0, 0) if line == "A" else Vector3(0, 0, along))
		for i in 3: w.graph.add_edge("%s%d" % [line, i], "%s_%d" % [line, i], "%s_%d" % [line, i + 1])
		w.add_signal("S" + line, line + "0", 1, 40.0)
		w.add_signal("E" + line, line + "1", 1, 40.0)
		w.add_signal("X" + line, line + "2", 1, 40.0)
		w.add_signal("W" + line, line + "2", -1, 40.0)
	w.set_fouls(rows)
	return w

static func _train(w: RailWorld, id: String, edge: String, head: float, dir: int = 1, length: float = 200.0) -> Train:
	var t := Train.new(id, length)
	w.place_train(t, edge, head, dir)
	return t

func _asked(w: RailWorld, line: String) -> String:
	return w.route_reason("S" + line, "E" + line)

func test_a_route_over_the_one_keeps_the_other_shut():
	for pair in [["A", "B"], ["B", "A"]]:
		var w := _map()
		if _asked(w, pair[1]) != "": return "refused with nothing there: " + _asked(w, pair[1])
		if not w.set_route("S" + pair[0], "E" + pair[0]).ok: return "no first route"
		if _asked(w, pair[1]) != "Conflicts with route from S" + pair[0]: return "%s over the route of %s: %s" % [pair[1], pair[0], _asked(w, pair[1])]
	return true if _asked(_map([]), "A") == "" else "without places: refused"

func test_a_train_there_keeps_the_other_shut_and_only_there():
	for pair in [["A", "B"], ["B", "A"]]:
		# [head, direction, whether it is in the way]
		for case in [[510.0, 1, true], [700.0, 1, true], [721.0, 1, false], [300.0, 1, true], [270.0, -1, false], [600.0, -1, true], [490.0, -1, true]]:
			var w := _map()
			_train(w, "T", pair[0] + "1", case[0], case[1])
			var said := _asked(w, pair[1])
			if (said != "") != case[2]: return "T on %s1 at %.0f running %d: %s" % [pair[0], case[0], case[1], said]
			if case[2] and not "occupied by T" in said: return said
	return true

## A signal between the train and the place, and none set: it stands there and is in nobody's way;
## with its route set it is.
func test_a_train_behind_its_signal_is_in_nobodys_way():
	for pair in [["A", "B"], ["B", "A"]]:
		var w := _map()
		w.add_signal("M" + pair[0], pair[0] + "1", 1, 600.0)
		w.set_fouls(ROWS)
		_train(w, "T", pair[0] + "1", 390.0)
		if _asked(w, pair[1]) != "": return "standing before its signal: " + _asked(w, pair[1])
		if not w.set_route("M" + pair[0], "X" + pair[0]).ok: return "M has no route: " + w.route_reason("M" + pair[0], "X" + pair[0])
		if _asked(w, pair[1]) != "Conflicts with route from M" + pair[0]: return "M set, but: " + _asked(w, pair[1])
		# And the other way round: M is refused while the other track has the place.
		var v := _map()
		v.add_signal("M" + pair[0], pair[0] + "1", 1, 600.0)
		v.set_fouls(ROWS)
		_train(v, "T", pair[0] + "1", 390.0)
		if not v.set_route("S" + pair[1], "E" + pair[1]).ok: return "no route on the other track"
		if v.route_reason("M" + pair[0], "X" + pair[0]) != "Conflicts with route from S" + pair[1]: return "M over the other's route: " + v.route_reason("M" + pair[0], "X" + pair[0])
	return true

## One train may lie on both tracks of a place, and its own route behind it does not hold it.
func test_a_train_is_not_in_its_own_way():
	var w := _map([{a = "A0", a0 = 700.0, a1 = 800.0, b = "A1", b0 = 100.0, b1 = 200.0}])
	_train(w, "T", "A0", 900.0)
	return true if _asked(w, "A") == "" else _asked(w, "A")

## Both trains get over it, one after the other, and are never on it together.
func test_both_pass_and_never_together():
	for native in [false, true]:
		var w := _map()
		w.native_core = native
		for line in ["A", "B"]:
			var t := _train(w, line, line + "0", 700.0)
			t.automatic = true
			t.destination = line
			w.set_timetable(line, {departure = "08:00", stops = [{block = line + "0", position_m = 700.0, minutes_from_origin = 0.0}, {block = line + "2", position_m = 600.0, minutes_from_origin = 5.0}]})
		w.dispatcher().enabled = true
		var over := 0
		for i in 9000:
			w.step(.1)
			if not w.events.is_empty(): return str(w.events)
			var on := 0
			for line in ["A", "B"]:
				if w.Fouling.on_it(w, w.trains[line], line + "1", 480.0, 520.0): on += 1
			if on == 2: return "both on the diamond at %.0f s (library %s)" % [w.time, native]
			over = maxi(over, on)
			if w.trains.values().all(func(t): return t.service_complete): break
		if over == 0 or not w.trains.values().all(func(t): return t.service_complete): return "they did not both get over it (library %s): %s" % [native, w.dispatcher().states.values().map(func(s): return s.get("reason", ""))]
	return true

## Two roads of a station too close together along their platforms hold one train between them, and
## the dispatcher counts them so: PA of the made-up line of test_crossing_plan_way_out.gd.
func test_roads_too_close_count_as_one():
	const Line := preload("res://tests/test_crossing_plan_way_out.gd")
	const Planner := preload("res://sim/dispatch_planner.gd")
	var said := []
	for rows in [[], [{a = "PA_P1", a0 = 300.0, a1 = 900.0, b = "PA_P2", b0 = 300.0, b1 = 900.0}]]:
		var w: RailWorld = Line._crossing(false)
		w.set_fouls(rows)
		var engine = w.dispatcher()
		w.trains.O.path[0].edge = "KA_PA_M1"; w.trains.erase("O")
		Planner.one_road = w._fouls.get("as_one", {})
		var st: Dictionary = w.stations[2]
		var way = preload("res://sim/way_out.gd").new()
		said.append([engine._planner.station_full(w, w.trains.V, st).is_empty(), Planner._can_berth([{id = "V", roads = ["PA_P2"]}, {id = "X", roads = ["PA_P1"]}]),
			way._bits(w, "PA", ["PA_P1", "PA_P2"]), w.route_reason("KA_PA_M2-HS", "PA-S2")])
		Planner.one_road = {}
	if said[0].slice(0, 3) != [true, true, 3] or said[0][3] != "": return "apart: %s" % [said[0]]
	return true if said[1].slice(0, 3) == [false, false, 1] and "occupied by X" in said[1][3] else "too close: %s" % [said[1]]

## A train that has the place behind it, no signal between, does not change ends under the wheels
## of another: only when the other track is free there again; and from then on it keeps that shut.
func test_a_train_does_not_turn_towards_a_place_another_has():
	for pair in [["A", "B"], ["B", "A"]]:
		var w := _map()
		var t := _train(w, "T", pair[0] + "1", 800.0)
		if not w.set_route("S" + pair[1], "E" + pair[1]).ok: return "no route on the other track"
		var said: Dictionary = w.reverse_train("T")
		if said.ok or t.path[0].dir != 1: return "it turned towards the place, a route over the other track set"
		w.signals["S" + pair[1]].route = []; w.signals["S" + pair[1]].cleared = false; w.dispatch_memo(false)
		if w.has_method("native_invalidate"): w.native_invalidate()
		if _asked(w, pair[1]) != "": return "facing away it keeps the other shut: " + _asked(w, pair[1])
		if not w.reverse_train("T").ok: return "it cannot turn with nobody there"
		if not "occupied by T" in _asked(w, pair[1]): return "turned towards the place, and the other track is open: " + _asked(w, pair[1])
	return true

## An automatic signal sets its own route again behind each train: with such a place in its block it
## would keep the other track shut for good. It becomes a signal cleared by a route; others stay.
func test_an_automatic_signal_before_a_place_is_cleared_by_a_route():
	for pair in [["A", "B"], ["B", "A"]]:
		var w := _map([])
		w.automatic_signals.assign(["S" + pair[0], "E" + pair[0]])
		w.set_fouls([])
		if not w.is_automatic("S" + pair[0]): return "no longer automatic without a place"
		w.set_fouls(ROWS)
		if w.is_automatic("S" + pair[0]) or not w.is_automatic("E" + pair[0]): return "automatic now: %s" % [w.automatic_signals]
		w.step(.1); w.step(.1)
		if _asked(w, pair[1]) != "": return "the other track is shut with nobody there: " + _asked(w, pair[1])
		if not w.set_route("S" + pair[0], "E" + pair[0]).ok: return "it takes no route"
		if _asked(w, pair[1]) == "": return "its route does not keep the other shut"
	return true
