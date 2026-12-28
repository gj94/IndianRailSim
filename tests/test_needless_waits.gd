extends RefCounted
## Three rules against waiting or going slowly for a train that is not there (docs/whole-map/dispatch.md):
## keep_if_coming (a road kept for trains off a single line only while one could come),
## another_open (no wait for "another road" that the train may not have) and loop_for_hold (a
## train that does not call goes through the loop only where it will be held to be passed).
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const Services := preload("res://sim/trial_services.gd")
const Policy := preload("res://sim/priority_dispatch.gd")
const Frames := preload("res://sim/line_frames.gd")
const Planner := preload("res://sim/dispatch_planner.gd")
const Line := preload("res://tests/test_crossing_plan_way_out.gd")
static var _built: RailWorld

static func _map() -> RailWorld:
	if _built == null:
		Kerala.todays_railway(false)
		_built = Kerala.build(true)
		Kerala.todays_railway(true)
	_built.trains.clear(); _built.dispatch_holds.clear()
	return _built

## A stands at Kollengode, two roads with a platform on the single line to Palakkad Town, and goes on there; B,
## behind it at Muthalamada, asks for the other road. X, if any, is at Palakkad Town for Pollachi.
func _kept(rule: bool, with_x: bool, later: float = 0.0) -> Dictionary:
	var w := _map()
	w.clock_start = 8.0 * 3600.0
	var on := 1 if Services.service(w, "A", "memu3", [["KLGD", 1], ["PGTN", 1]], "08:00") != null else -1
	w.trains.erase("A")
	var a := Services.service(w, "A", "memu3", [["KLGD", on], ["PGTN", on]], "08:00")
	var b := Services.service(w, "B", "memu3", [["MMDA", on], ["KLGD", on], ["PGTN", on]], "08:00")
	if a == null or b == null: return {error = "not booked"}
	if with_x:
		var x := Services.service(w, "X", "memu3", [["PGTN", -on], ["POY", -on]], "08:00")
		if x == null: return {error = "X not booked"}
		x.timetable.departure += later
	b.timetable.at_stop = false; b.timetable.index = 1
	w.dispatcher().rules.keep_if_coming = rule
	var st := Frames.by_code(w, "KLGD")
	var free: Array = st.platform_tracks.filter(func(r): return r != a.path[0].edge and float(st.platform_details[r].platform_width) > 0.0)
	return w.dispatcher()._planner.keep_crossing_road(w, b, st, on, free)

func test_a_road_is_kept_off_a_single_line_only_for_a_train_that_can_come():
	var before := _kept(false, false)
	if before.has("error"): return before.error
	if before.is_empty(): return "B may come without the rule: rework this test"
	if not _kept(true, false).is_empty(): return "B is kept out with nobody coming the other way"
	if _kept(true, true).is_empty(): return "no road kept for X, which stands at the other end"
	return true if _kept(true, true, 7200.0).is_empty() else "a road is kept for a train that leaves in two hours"

class Open extends "res://sim/dispatch_planner.gd":
	var refused := {}
	func _receiving_roads(_w, _t: Train, _st: Dictionary, _edge: String, _dir: int, free: Array, _arrive: int = 0) -> Array: return free
	func _admission_checks(_w, _t: Train, _option: Dictionary) -> Dictionary: return refused

func test_no_wait_for_another_road_that_the_train_may_not_have():
	var w: RailWorld = Line._map()
	w.clock_start = 8.0 * 3600.0
	var t := Line._train(w, "T", ["KA_P1", "PA_P1", "NA_P1"], 1)
	var st := Frames.by_code(w, "PA")
	var p := Open.new()
	p._siblings_at = "KA_PA_M2-HS"; p._siblings = w.route_options("KA_PA_M2-HS")
	w.dispatcher().rules.another_open = true
	if not p._another_road_keeps(w, t, st, [], "PA_P1"): return "PA_P2 is free and open to it"
	p.refused = {reason = "a rule"}
	if p._another_road_keeps(w, t, st, [], "PA_P1"): return "it waits for PA_P2, which a rule keeps from it"
	w.dispatcher().rules.another_open = false
	return true if p._another_road_keeps(w, t, st, [], "PA_P1") else "without the rule too: rework this test"

## T runs through Ollur southwards, F, faster, some way behind it; L is still on Ollur's main.
func _gives_way(rule: bool, with_l: bool) -> String:
	var w := _map()
	w.clock_start = 8.0 * 3600.0
	w.dispatcher().predictive.enabled = false
	var trains := {}
	for row: Array in [["T", "TCR_OLR_D2", 75], ["F", "TCR_P1", 95]] + ([["L", "OLR_P1", 75]] if with_l else []):
		var t := Services.service(w, row[0], "vb16" if row[0] == "F" else "lhb", [["PNQ", 1], ["IJK", 1]], "08:00")
		if t == null: return "not booked"
		t.dispatch_priority = row[2]
		w.place_train(t, row[1], float(w.graph.edges[row[1]].length) * .8, 1)
		t.timetable.index = 1; t.timetable.at_stop = false; t.speed = 20.0
	w.dispatcher().rules.loop_for_hold = rule
	return Policy.giving_way(w, w.trains.T, Frames.by_code(w, "OLR")).get("other", "")

func test_the_loop_is_for_a_train_that_will_be_held_there():
	if _gives_way(false, true) != "F": return "T gives way to %s without the rule: rework this test" % _gives_way(false, true)
	if _gives_way(true, true) != "": return "T is sent into the loop although F has no road to pass by"
	return true if _gives_way(true, false) == "F" else "T does not give way with the main free"
