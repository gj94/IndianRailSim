extends RefCounted
## Rule overtake_loss (sim/priority_dispatch.gd passing_place, _loss_at): a local
## ahead, an express behind it, and the place the timetable books the overtake
## further on. Chalakudi to Thrissur southbound as on the physics day (trial S1,
## 7 Dec 2026, booked times of L140 and M086): the local calls everywhere and is
## booked 12 minutes at Ollur (two roads) for the express to pass; the next loop
## the dispatcher saw from Chalakudi was Thrissur.
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const Trial := preload("res://sim/trial_services.gd")

static func _world(clock: String) -> RailWorld:
	Kerala.palakkad_line = true; Kerala.nilambur_line = true; Kerala.shoranur_chord = true
	Kerala.guruvayur_line = true; Kerala.ernakulam_chord = true
	var w := Kerala.build(false)
	Kerala.palakkad_line = false; Kerala.nilambur_line = false; Kerala.shoranur_chord = false
	Kerala.guruvayur_line = false; Kerala.ernakulam_chord = false
	w.clock_start = (float(clock.get_slice(":", 0)) * 60.0 + float(clock.get_slice(":", 1))) * 60.0
	return w

static func _sec(hms: String) -> float:
	var p := hms.split(":")
	return float(p[0]) * 3600.0 + float(p[1]) * 60.0 + (float(p[2]) if p.size() > 2 else 0.0)

## A service booked at given times: [[code, "hh:mm:ss" (the first: departure), dwell minutes, platforms?], ...].
static func _booked(w: RailWorld, id: String, stock: String, calls: Array, priority: int) -> Train:
	var codes := []
	for c in calls: codes.append([c[0], -1] if c.size() < 4 else [c[0], -1, "", c[3]])
	var t := Trial.service(w, id, stock, codes, str(calls[0][1]).substr(0, 5), 60.0, true)
	if t == null: return null
	var start := _sec(calls[0][1])
	var stops := []
	for k in calls.size():
		var s: Dictionary = t.timetable.stops[k].duplicate(true)
		s.minutes_from_origin = snappedf((_sec(calls[k][1]) - start) / 60.0, .1)
		s.dwell_minutes = 0.0 if k == 0 else float(calls[k][2])
		stops.append(s)
	if not w.set_timetable(id, {name = id, departure = str(calls[0][1]).substr(0, 5), day = 1, stops = stops}).ok: return null
	t.dispatch_priority = priority
	t.lifecycle = "scheduled"
	return t

## Runs until both have finished: {held = stations LOC was held at, longest = LOC's
## longest stand outside its booked dwells, arrival = EXP's arrival at Thrissur}.
static func _day(local_calls: Array, express_calls: Array, predictive: bool, rule: bool) -> Dictionary:
	var w := _world("17:00")
	w.dispatcher().predictive.configure(predictive, false)
	w.dispatcher().rules.overtake_loss = rule
	var local := _booked(w, "LOC", "memu3", local_calls, 30)
	var express := _booked(w, "EXP", "icf", express_calls, 55)
	if local == null or express == null: return {error = "not bookable"}
	var held := {}
	var longest := 0.0
	var now := 0.0
	var arrival := -1.0
	for _i in 130 * 60 * 2:
		w.dispatcher().enabled = true
		w.step(.5)
		if not w.events.is_empty(): return {error = "events: %s" % [w.events.slice(0, 2)]}
		var h: Dictionary = w.dispatch_holds.get("LOC", {})
		if not h.is_empty(): held[h.station] = true
		if local.lifecycle == "active" and not local.service_complete:
			var standing: bool = local.speed < .05 and not (local.timetable.at_stop and w.clock_seconds() < local.timetable.release_time())
			now = now + .5 if standing else 0.0
			longest = maxf(longest, now)
		var ett = express.completed_timetable if express.completed_timetable != null else express.timetable
		if arrival < 0.0 and ett != null and ett.stops.size() == express_calls.size() and ett.actual_arrivals[-1] >= 0.0:
			arrival = ett.actual_arrivals[-1]
		if local.service_complete and arrival >= 0.0: break
	if not local.service_complete or arrival < 0.0: return {error = "not finished: local %s, express %.0f" % [local.status, arrival]}
	return {held = held, longest = longest, arrival = arrival}

const LOCAL := [["AFK", "17:23:30", 0], ["KUC", "17:27:54", 1], ["KRAN", "17:33:18", 1], ["DINR", "17:38:12", 1], ["CKI", "17:42:12", 1], ["IJK", "17:48:48", 1], ["NYI", "17:55:36", 1], ["PUK", "18:00:36", 1], ["OLR", "18:08:06", 12], ["TCR", "18:26:12", 1]]
const EXPRESS := [["ERS", "17:12:00", 0, [2]], ["ERN", "17:15:42", 1], ["AWY", "17:31:18", 1], ["AFK", "17:40:12", 1], ["CKI", "17:53:48", 1], ["IJK", "18:01:18", 1], ["TCR", "18:22:24", 1]]

## The express nine minutes behind at Chalakudi passes at the local's booked stand
## at Ollur: the local is not held at Chalakudi (it was, 14 min, before the rule),
## and the express is no later for it.
func test_local_goes_on_to_the_booked_stand_where_the_express_passes():
	for predictive in [false, true]:
		var before := _day(LOCAL, EXPRESS, predictive, false)
		var after := _day(LOCAL, EXPRESS, predictive, true)
		if before.has("error") or after.has("error"): return "%s %s" % [before.get("error", ""), after.get("error", "")]
		if after.held.has("CKI"): return "predictive %s: the local was held at Chalakudi (%.0f s)" % [predictive, after.longest]
		if after.longest > 120.0: return "predictive %s: the local stood %.0f s" % [predictive, after.longest]
		if after.arrival > before.arrival + 60.0: return "predictive %s: the express reached Thrissur %.0f s later" % [predictive, after.arrival - before.arrival]
		if not predictive and not before.held.has("CKI"): return "Classic without the rule no longer holds the local at Chalakudi: rework this test"
	return true

const LOCAL_NO_STAND := [["AFK", "17:23:30", 0], ["KUC", "17:27:54", 1], ["KRAN", "17:33:18", 1], ["DINR", "17:38:12", 1], ["CKI", "17:42:12", 1], ["IJK", "17:48:48", 1], ["NYI", "17:55:36", 1], ["PUK", "18:00:36", 1], ["OLR", "18:08:06", 1], ["TCR", "18:15:12", 1]]
const EXPRESS_CLOSE := [["ERS", "17:05:00", 0, [2]], ["ERN", "17:08:42", 1], ["AWY", "17:24:18", 1], ["AFK", "17:33:12", 1], ["CKI", "17:46:48", 1], ["IJK", "17:54:18", 1], ["TCR", "18:15:24", 1]]

## With no booked stand before Thrissur and the express close behind (about four
## minutes at Chalakudi), the express would lose most of the way to Thrissur behind
## the local: the local is still held at Chalakudi (Classic), and the express is no
## later than before the rule.
func test_local_is_still_held_for_an_express_close_behind():
	var before := _day(LOCAL_NO_STAND, EXPRESS_CLOSE, false, false)
	var after := _day(LOCAL_NO_STAND, EXPRESS_CLOSE, false, true)
	if before.has("error") or after.has("error"): return "%s %s" % [before.get("error", ""), after.get("error", "")]
	if not before.held.has("CKI"): return "without the rule the local is not held at Chalakudi: rework this test (%s)" % [before.held]
	if not after.held.has("CKI"): return "the local was not held at Chalakudi for an express close behind (%s)" % [after.held]
	if after.arrival > before.arrival + 60.0: return "the express reached Thrissur %.0f s later" % (after.arrival - before.arrival)
	return true

## passing_place: from Chalakudi southbound the next loop is Thrissur; the local's
## booked 12-minute stand at Ollur (two roads, both worked southbound through the
## station's crossovers) comes first. A 1-minute call there does not count.
func test_passing_place_is_the_booked_stand_before_the_next_loop():
	const Policy := preload("res://sim/priority_dispatch.gd")
	const Frames := preload("res://sim/line_frames.gd")
	for stand in [12, 1]:
		var w := _world("17:40")
		var calls := LOCAL.duplicate(true)
		calls[8][2] = stand
		var local := _booked(w, "LOC", "memu3", calls, 30)
		if local == null: return "not bookable"
		var cki := Frames.by_code(w, "CKI")
		var expected := "OLR" if stand >= 3 else "TCR"
		var place: Dictionary = Policy.passing_place(w, local, cki, -1)
		if place.get("code", "") != expected: return "stand %d min: passing place %s, expected %s" % [stand, place.get("code", ""), expected]
		if Policy.next_loop(w, cki, -1).get("code", "") != "TCR": return "the next loop from Chalakudi is no longer Thrissur: rework this test"
	return true
