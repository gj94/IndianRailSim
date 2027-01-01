extends RefCounted
## What is remembered while the railway runs, and not saved, is what a railway loaded from a save finds when it asks anew:
## no kept answer may hang on where a train was, or how late it was, when somebody first asked. Each case asks, lets the
## train go on, and asks again: once with the answers kept, once afresh. (The day of 917 trains, 17:05: a rake that had
## changed ends was told the way to its yard with the change still to come.)
const Map := preload("res://tests/test_crossing_plan_way_out.gd")
const Planner := preload("res://sim/dispatch_planner.gd")
const Yard := preload("res://sim/yard_turn.gd")
const Reversal := preload("res://sim/reversal.gd")
const Shunt := preload("res://sim/shunt.gd")
const DepotStarts := preload("res://sim/depot_starts.gd")

func _train_on(calls: Array) -> Array:
	var m = Map.new(); var w: RailWorld = m._map(); w.clock_start = 8.0 * 3600.0
	return [w, m._train(w, "E", calls, 1)]

func test_the_way_to_a_yard_is_that_of_the_rake_that_asks():
	var it := _train_on(["KA_P1", "PA_P1"]); var w: RailWorld = it[0]; var t: Train = it[1]
	w.depots = {NA_P1 = {name = "NA", station = "NA", direction = 1, stock = "any"}}
	w.scenery.turn_starts = {NA = ["NA_P1"]}
	w.place_train(t, "KA_P1", 700.0, 1)
	var first: Dictionary = Yard._way_to(w, t, "KA", "NA", "NA_P1", false).duplicate(true)
	if first.is_empty(): return "no way to the yard: this test shows nothing"
	w.place_train(t, "KA_P1", 735.0, 1)
	var kept: Dictionary = Yard._way_to(w, t, "KA", "NA", "NA_P1", false)
	return true if absf(float(first.distance) - float(kept.distance) - 35.0) < .001 else "35 m nearer it is told %.1f m, before %.1f m" % [kept.distance, first.distance]

## It asks before it changes ends, and again when it has: then the change is behind it.
func test_the_way_to_a_yard_after_the_change_of_ends_is_without_it():
	var it := _train_on(["PA_P1", "NA_P1"]); var w: RailWorld = it[0]; var t: Train = it[1]
	w.depots = {WA_P1 = {name = "WA", station = "WA", direction = -1, stock = "any"}}
	w.scenery.turn_starts = {WA = ["WA_P1"]}
	w.place_train(t, "PA_P1", 700.0, 1)
	var before: Dictionary = Yard._way_to(w, t, "PA", "WA", "WA_P1", true).duplicate(true)
	w.place_train(t, "PA_P1", 500.0, -1)
	var kept: Dictionary = Yard._way_to(w, t, "PA", "WA", "WA_P1", false).duplicate(true)
	w.scenery.erase("yard_ways")
	var fresh: Dictionary = Yard._way_to(w, t, "PA", "WA", "WA_P1", false)
	if before.is_empty() or fresh.is_empty() or before.cost == fresh.cost: return "the same before and after: this test shows nothing"
	return true if kept == fresh else "turned, it is told a cost of %.0f, asked now %.0f" % [kept.cost, fresh.cost]

## Out through KA, where it calls, to PA, where it turns, and back through KA without a call.
func test_the_ways_of_a_train_that_comes_through_a_station_twice():
	var it := _train_on(["WA_P1", "KA_P1", "PA_P1", "WA_P1"]); var w: RailWorld = it[0]; var t: Train = it[1]
	var ka: Dictionary = w.stations.filter(func(st): return st.code == "KA")[0]
	ka.platform_details["KA_P2"].platform_width = 0.0
	var stops: Array = t.timetable.stops
	Reversal.mark(stops[2], t, 5.0)
	stops[3].direction = -1; stops[3].s = 300.0
	var planner = Planner.new(); var way = planner.way_out
	t.timetable.index = 1; t.timetable.at_stop = false
	w.place_train(t, "WA_KA_M1", 500.0, 1)
	var out: Array = [way._onward(w, planner, t, "KA"), way._roads(w, planner, t, "KA")]
	stops[2].reversed = true; stops[2].direction = -1; stops[2].s = stops[2].depart_s
	t.timetable.index = 3
	w.place_train(t, "KA_PA_M1", 500.0, -1)
	var kept: Array = [way._onward(w, planner, t, "KA"), way._roads(w, planner, t, "KA")]
	var other = Planner.new()
	var fresh: Array = [other.way_out._onward(w, other, t, "KA"), other.way_out._roads(w, other, t, "KA")]
	if out[0] == fresh[0] or out[1] == fresh[1]: return "the same out and back (%s, %s): this test shows nothing" % [out, fresh]
	return true if kept == fresh else "coming back, kept %s, asked now %s" % [kept, fresh]

## The roads a train can come in on are those from its last call, wherever on the way it is when it is first asked.
func test_the_roads_of_a_station_do_not_hang_on_the_place_first_asked():
	var said := []
	for at: Array in [["WA_KA_M0", 300.0], ["KA_P1", 900.0], ["KA_PA_M1", 500.0]]:
		var it := _train_on(["WA_P1", "NA_P1"]); var w: RailWorld = it[0]; var t: Train = it[1]
		w.graph.edges["KA_P2"].allowed_dir = -1
		t.timetable.index = 1; t.timetable.at_stop = false
		w.place_train(t, at[0], at[1], 1)
		var planner = Planner.new()
		said.append(planner.way_out._roads(w, planner, t, "KA"))
	return true if said.all(func(x): return x == said[0]) else "from three places on its way: %s" % [said]

func test_a_call_within_the_metre_is_seen_as_behind():
	var it := _train_on(["WA_P1", "KA_P1", "NA_P1"]); var w: RailWorld = it[0]; var t: Train = it[1]
	t.timetable.index = 1; t.timetable.at_stop = false
	t.timetable.stops[1].s = 700.0
	var planner = Planner.new()
	planner._gates = {"KA-S1": w.single_line_sections["KA_PA_M0"]}
	w.place_train(t, "KA_P1", 701.0, 1)
	var before: Dictionary = planner._gate_option(w, t, "KA-S1").duplicate(true)
	w.place_train(t, "KA_P1", 701.4, 1)
	var kept: Dictionary = planner._gate_option(w, t, "KA-S1").duplicate(true)
	planner._gate_calls.clear()
	var fresh: Dictionary = planner._gate_option(w, t, "KA-S1")
	if before == fresh: return "the same before and behind the call: this test shows nothing"
	return true if kept == fresh else "kept %s, asked now %s" % [kept.keys(), fresh.keys()]

## A rake that has come out of a yard for its service within the ten seconds for which the list is kept.
func test_a_train_whose_rake_has_just_come_out_is_among_those_that_start_soon():
	var it := _train_on(["KA_P1", "PA_P1"]); var w: RailWorld = it[0]; var t: Train = it[1]
	w.depots = {WA_P1 = {name = "yard", station = "WA", direction = 1, stock = "any"}}
	w.dispatcher().rules.start_road = true
	t.lifecycle = "scheduled"
	Shunt.begin_out(w, t, {road = "WA_P1", at = 600.0, dir = 1, calls = [], platform = "KA_P1", s = 700.0, run = 9000.0, direction = 1}, "")
	if not Shunt.coming_out(t): return "it does not come out: this test shows nothing"
	var ka: Dictionary = w.stations.filter(func(st): return st.code == "KA")[0]
	DepotStarts.start_roads(w, ka)
	w.place_train(t, "KA_P1", 700.0, 1)
	t.timetable.index = t.timetable.stops.size() - 1; t.timetable.at_stop = true; t.speed = 0.0; t.timetable.actual_arrivals.fill(w.clock_seconds())
	Shunt.arrived(w, t)
	if Shunt.coming_out(t): return "its service does not begin: this test shows nothing"
	t.depot = {phase = "positioning"}
	var kept: Dictionary = DepotStarts.start_roads(w, ka).duplicate()
	w.dispatcher().starting_soon.clear()
	var fresh: Dictionary = DepotStarts.start_roads(w, ka)
	return true if kept == fresh and not fresh.is_empty() else "kept %s, asked now %s" % [kept, fresh]

## A save made within a decision cycle: its later slices go by the road claims the first one made.
func test_the_claims_of_a_cycle_under_way_are_saved_and_old_saves_still_load():
	var it := _train_on(["KA_P1", "PA_P1"]); var w: RailWorld = it[0]
	var from = w.dispatcher().predictive
	from.enabled = true; from._road_owners = {PA_P1 = "E"}; from._claims_dirty = false
	var into = preload("res://sim/predictive_dispatch.gd").new()
	var saved: Dictionary = from.checkpoint(true)
	var why: String = into.restore(w, saved)
	if not why.is_empty(): return why
	if into._claims_dirty or into._road_owners != {PA_P1 = "E"}: return "loaded without the claims: %s" % into._road_owners
	if from.checkpoint(false).has("owners"): return "between two cycles nothing more may be saved"
	saved.erase("owners")
	why = into.restore(w, saved)
	if not why.is_empty() or not into._claims_dirty: return "a save from before this: %s" % why
	saved.owners = {NOWHERE = "E"}
	return true if not into.restore(w, saved).is_empty() else "a road that is not there was taken"

## Going back after a skip: since when a train gives way goes back too.
func test_going_back_after_a_skip_forgets_what_came_later():
	var it := _train_on(["KA_P1", "PA_P1"]); var w: RailWorld = it[0]
	w.dispatcher()._vb_yield = {E = {source = "KA-S1", since = 100.0}}
	var history = preload("res://sim/skip_history.gd").new()
	var then: Dictionary = history.capture(w)
	w.dispatcher()._vb_yield = {E = {source = "PA-S1", since = 900.0}}
	history.restore(w, then)
	return true if w.dispatcher()._vb_yield == {E = {source = "KA-S1", since = 100.0}} else str(w.dispatcher()._vb_yield)
