extends RefCounted
## A planned overtake is carried out: the slower train waits where it was sent to be passed
## (docs/new-day.md, "Why V008, V010 and V014 ran late"). Rules hold_from_home and
## road_given_ahead (a train that does not call at the station), vb_beside (both
## trains standing at the station).
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const Rest := preload("res://tests/test_rest_of_map.gd")
const Trial := preload("res://sim/trial_services.gd")
const Policy := preload("res://sim/priority_dispatch.gd")
const Departs := preload("res://tests/test_overtake_departs.gd")
const Frames := preload("res://sim/line_frames.gd")

## A slow train out of Thiruvananthapuram Central at 12:00 that calls nowhere before Kollam,
## and a Vande Bharat's priority `minutes` behind it. Where the fast one got past, and the
## stations whose loop the slow one was sent into to be passed.
func _run(minutes: int, rules: Dictionary) -> Dictionary:
	Rest.switches(Rest.COMBINATIONS.PNC)
	var w := Kerala.build(false)
	Rest.switches([])
	w.clock_start = 11.9 * 3600.0
	w.dispatcher().rules.own_road = false # the start road is not the matter here, and it moves the scene by two minutes
	var l := Trial.service(w, "L", "memu3", [["TVC", -1], ["QLN", -1], ["KYJ", -1]], "12:00", 60.0, true)
	var v := Trial.service(w, "V", "humsafar", [["TVC", -1], ["QLN", -1], ["KYJ", -1]], "12:%02d" % minutes, 90.0, true)
	if l == null or v == null: return {error = "not bookable %s %s" % [l, v]}
	l.dispatch_priority = 30; v.dispatch_priority = 95
	var engine = w.dispatcher()
	engine.enabled = true
	for rule in rules: engine.rules[rule] = rules[rule]
	var out := {held = [], passed = "", stood = 0.0}
	var elapsed := 0.0
	while elapsed < 5400.0:
		w.step(.5); elapsed += .5
		if not w.events.is_empty(): return {error = "events: %s" % [w.events.slice(0, 2)]}
		var hold: Dictionary = w.dispatch_holds.get("L", {})
		if not hold.is_empty() and hold.station not in out.held: out.held.append(hold.station)
		if l.lifecycle != "active" or v.lifecycle != "active": continue
		if l.speed < .1 and not l.timetable.at_stop and l.timetable.index > 0: out.stood += .5
		var ahead: float = (Policy.chainage(w, v) - Policy.chainage(w, l)) * -1.0
		if out.passed.is_empty() and ahead > l.length + v.length: out.passed = str(l.path[0].edge).get_slice("_P", 0)
		if v.timetable.index >= 1 and v.timetable.at_stop: break
	out.late = v.timetable.actual_arrivals[1] if v.timetable.actual_arrivals.size() > 1 else -1.0
	return out

func test_a_train_that_does_not_call_waits_in_the_loop_it_was_sent_into():
	var off := _run(4, {hold_from_home = false})
	if off.has("error"): return off.error
	if not off.passed.is_empty() or off.held.size() < 3: return "passed, or not sent into loop after loop, without the rule: rework this test (%s)" % [off]
	var on := _run(4, {})
	if on.has("error"): return on.error
	if on.passed.is_empty(): return "the slow train runs on ahead of its overtaker: %s" % [on]
	if on.stood <= 0.0 or on.stood > 600.0: return "stood %.0f s to be passed (%s)" % [on.stood, on]
	return true if on.late < off.late - 300.0 else "the fast train gains only %.0f s" % (off.late - on.late)

## Nagercoil Town and the bypass junction, two stations a block apart: a fast train at the
## first with its road through the second set already. That road is its own.
func test_a_road_cleared_two_signals_ahead_is_the_overtakers():
	Kerala.todays_railway(false)
	var w := Kerala.build(false)
	Kerala.todays_railway()
	var l := Trial.service(w, "L", "memu3", [["ERL", 1], ["NCJ", 1]], "12:00")
	var v := Trial.service(w, "V", "humsafar", [["ERL", 1], ["NCJ", 1]], "12:00")
	if l == null or v == null: return "not bookable"
	w.place_train(l, "NBPA_P2", 400.0, 1); w.place_train(v, "NJT_P1", 700.0, 1)
	for t in [l, v]: t.timetable.at_stop = false; t.timetable.index = 1
	for pair in [["NJT-S1", "NJT_NBPA_D0-H"], ["NJT_NBPA_D0-H", "NBPA-S1"]]:
		var set_up: Dictionary = w.set_route(pair[0], pair[1])
		if not set_up.ok: return "%s: %s" % [pair, set_up.reason]
	var st := Frames.by_code(w, "NBPA")
	w.dispatcher().rules.road_given_ahead = false
	if Policy.overtaker_has_road(w, v, st, "NBPA_P2"): return "found without the rule: rework this test"
	w.dispatcher().rules.road_given_ahead = true
	return true if Policy.overtaker_has_road(w, v, st, "NBPA_P2") else "its own road counts as another train's"

## Both at their calls at Thiruvananthapuram North, the slower ready first.
func _together(rule: bool, status: String) -> bool:
	var f: Dictionary = Departs.new().fixture(60.0)
	var w: RailWorld = f.w
	w.dispatch_holds.clear()
	f.overtaker.dispatch_priority = 95
	w.dispatcher().rules.vb_beside = rule
	w.dispatcher().states["M062"] = {status = status}
	Policy.scan(w)
	return w.dispatch_holds.get("L042", {}).get("other", "") == "M062"

func test_a_train_waits_for_a_vande_bharat_standing_beside_it():
	if _together(false, "dwell"): return "held without the rule: rework this test"
	if not _together(true, "dwell"): return "let out a minute ahead of the Vande Bharat beside it"
	return true if not _together(true, "held") else "held for a train the dispatcher is itself holding"
