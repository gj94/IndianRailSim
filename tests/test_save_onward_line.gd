extends RefCounted
## What the dispatcher keeps of a train's way is the same whenever it is asked. A railway loaded from a save asks anew, with the
## train farther on: of an express running through a station onto a single line, its head past the middle of the road, it was told
## "goes onto no single line", and gave away the road that the railway running on had kept (Madurai East, the day of 917 trains, 01:34).
const Planner := preload("res://sim/dispatch_planner.gd")
const Map := preload("res://tests/test_crossing_plan_way_out.gd")

## E runs from WA through KA, PA and EA to NA; `calls`: its calls, `at`: [the next one, does it stand there].
func _east(calls: Array, index: int, standing: bool, edge: String, part: float) -> Array:
	var m = Map.new(); var w: RailWorld = m._map(); w.clock_start = 8.0 * 3600.0
	var t: Train = m._train(w, "E", calls, 1)
	t.timetable.index = index; t.timetable.at_stop = standing
	w.place_train(t, edge, w.graph.edges[edge].length * part, 1)
	return [w, t]

func _asked(made: bool, calls: Array, index: int, standing: bool, edge: String, part: float) -> String:
	var it := _east(calls, index, standing, edge, part); var w: RailWorld = it[0]
	var ka: Dictionary = w.stations.filter(func(st): return st.code == "KA")[0]
	return Planner.new().onward_section(w, it[1], ka, true) if made else Planner.new().onward_section(w, it[1], ka)

func test_the_line_a_train_goes_onto_is_the_same_all_the_way_through_a_station():
	for row: Array in [[["WA_P1", "NA_P1"], 1], [["PA_P1", "NA_P1"], 0]]:
		var first := ""
		for at: Array in [["WA_KA_M0", .5], ["KA_P1", .2], ["KA_P1", .45], ["KA_P1", .55], ["KA_P1", .98]]:
			var line := _asked(false, row[0], row[1], false, at[0], at[1])
			if first.is_empty(): first = line
			if line.is_empty() or line != first: return "next call %d of %s, on %s at %d %%: '%s', before it '%s'" % [row[1], row[0], at[0], roundi(at[1] * 100), line, first]
	return true

func test_the_order_of_trains_sees_one_that_has_just_left_its_call():
	var stands := _asked(true, ["WA_P1", "KA_P1", "NA_P1"], 1, true, "KA_P1", .9)
	var leaves := _asked(true, ["WA_P1", "KA_P1", "NA_P1"], 2, false, "KA_P1", .95)
	return true if not stands.is_empty() and stands == leaves else "standing '%s', leaving '%s'" % [stands, leaves]

## Before its first call a train's booked way begins where it is, not where it was when somebody first asked.
func test_a_booked_way_leaves_out_what_lies_behind():
	var it := _east(["EA_P1", "NA_P1"], 0, false, "WA_KA_M0", .5); var w: RailWorld = it[0]; var t: Train = it[1]
	var way = preload("res://sim/booked_way.gd").new()
	if not way.comes_to(w, t, "KA"): return "it does not come to KA: this test shows nothing"
	w.place_train(t, "KA_PA_M2", 300.0, 1)
	var fresh = preload("res://sim/booked_way.gd").new()
	return true if way.comes_to(w, t, "KA") == fresh.comes_to(w, t, "KA") else "kept: comes to KA; asked now: does not"
