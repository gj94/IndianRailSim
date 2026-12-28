extends RefCounted
## Rule loop_between (sim/priority_dispatch.gd between_mains): Tanur's one loop lies between the
## mains and leads into both. A stopping train that an express is about to pass goes there, from
## either side and whatever road it is booked on, and leaves its main to the express.
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const Services := preload("res://sim/trial_services.gd")
const Policy := preload("res://sim/priority_dispatch.gd")
const Frames := preload("res://sim/line_frames.gd")
static var _built: RailWorld
const HOME := {1: "PGI_TA_D6-H", -1: "TA_TIR_U0-H"}
const BEHIND := {1: "PGI_TA_D1", -1: "TA_TIR_U5"}

## The road S, coming to Tanur's home in direction `dir`, may have and is given first.
func _road(dir: int, rule: bool, booked: bool, with_f: bool, on_loop: bool = false) -> String:
	if _built == null:
		Kerala.todays_railway(false)
		_built = Kerala.build(true)
		Kerala.todays_railway(true)
	var w := _built
	w.trains.clear(); w.dispatch_holds.clear()
	w.clock_start = 10.0 * 3600.0
	w.dispatcher().predictive.enabled = false
	w.dispatcher().rules.loop_between = rule
	var ends := ["CLT", "SRR"] if w.stations.find(Frames.by_code(w, "CLT")) * dir < w.stations.find(Frames.by_code(w, "SRR")) * dir else ["SRR", "CLT"]
	var main := 1 if dir == 1 else 2
	var rows := [["S", "memu3", 30, w.signals[HOME[dir]].edge, [[ends[0], dir], ["TA", dir, "", [main]] if booked else ["TA", dir], [ends[1], dir]]]]
	if with_f: rows.append(["F", "vb16", 95, BEHIND[dir], [[ends[0], dir], [ends[1], dir]]])
	if on_loop: rows.append(["O", "memu3", 30, "TA_P3", [[ends[1], -dir], [ends[0], -dir]]])
	for row: Array in rows:
		var t := Services.service(w, row[0], row[1], row[4], "10:00", 60.0, true)
		if t == null: return "not booked"
		w.place_train(t, row[3], float(w.graph.edges[row[3]].length) * .5, dir if row[0] != "O" else -dir)
		t.lifecycle = "active"; t.dispatch_priority = row[2]
		t.timetable.index = 1; t.timetable.at_stop = false; t.speed = 0.0 if row[0] == "O" else 20.0
	for c: Dictionary in w.dispatcher()._planner.candidates(w, w.trains.S, HOME[dir]):
		if c.available: return c.option.edges[-1].edge
	return "none"

func test_a_train_to_be_passed_goes_to_the_loop_between_the_mains():
	for dir in [1, -1]:
		for booked in [false, true]:
			var got := _road(dir, true, booked, true)
			if got != "TA_P3": return "direction %d, booked on its main %s: to %s" % [dir, booked, got]
			got = _road(dir, true, booked, false)
			if got != ("TA_P1" if dir == 1 else "TA_P2"): return "direction %d, nobody behind: to %s, not its main" % [dir, got]
	var before := _road(-1, false, false, true)
	return true if before != "TA_P3" else "the Up train goes to the loop without the rule too: rework this test"

func test_the_loop_is_not_given_to_both_directions():
	for dir in [1, -1]:
		var got := _road(dir, true, false, true, true)
		if got == "TA_P3": return "direction %d: sent to the loop where a train the other way stands" % dir
	return true

## Aluva's third road is reached from the Up line only over the Down main: it stays a road of
## the other side. A road of the train's own side is none "between" from either.
func test_a_loop_over_the_other_main_is_not_between():
	_road(1, true, false, false)
	var w := _built
	for row: Array in [["TA", "TA_TIR_U0-H", "TA_P3", true], ["TIR", "TIR_TUA_U0-H", "TIR_P3", true], ["TA", "TA_TIR_U0-H", "TA_P1", false], ["AWY", "AWY_KLMR_U0-H", "AWY_P3", false], ["OLR", "OLR_PUK_U0-H", "OLR_P4", false]]:
		for option: Dictionary in w.route_options(row[1]):
			if option.edges[-1].edge == row[2] and Policy.between_mains(w, Frames.by_code(w, row[0]), option) != row[3]: return "%s from %s: %s" % [row[2], row[1], not row[3]]
	return true
