extends RefCounted
## Three-train crossing plans (sim/future_clearance.gd) on the real railway: a train
## standing at a crossing station (the vacater) is held until the opposing train (the
## opponent) has come through the single line it is to leave by, so that a third (the
## incoming) can take its road. docs/new-day.md, "Crossing plans".
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const Rest := preload("res://tests/test_rest_of_map.gd")
const Trial := preload("res://sim/trial_services.gd")
const Standoff := preload("res://tests/test_shoranur_standoff.gd")

static func _world(clock: float) -> RailWorld:
	Rest.switches(Rest.COMBINATIONS.PNC)
	var w := Kerala.build(false)
	Rest.switches([])
	w.clock_start = clock * 3600.0
	return w

## Thiruvananthapuram South (t4's normal day, 12:13-12:43): the opponent was a train
## booked to start from the Central 23 minutes after the plan was made, so the vacater
## stood its 30 minutes and the incoming express queued behind it.
func _south(rule: bool, o_dep: String = "12:20", i_dep: String = "11:52", o_held: float = 0.0) -> Dictionary:
	var w := _world(11.7)
	w.dispatcher().rules.crossing_opponent_ready = rule
	var v := Trial.service(w, "V", "memu3", [["NYY", -1], ["BRAM", -1], ["NEM", -1], ["TVC", -1]], "11:47", 60.0, true)
	var o := Trial.service(w, "O", "memu3", [["TVC", 1], ["NEM", 1], ["BRAM", 1]], o_dep, 60.0, false)
	var i := Trial.service(w, "I", "humsafar", [["NYY", -1], ["TVC", -1]], i_dep, 60.0, true)
	if v == null or o == null or i == null: return {error = "not bookable %s %s %s" % [v, o, i]}
	v.dispatch_priority = 30; o.dispatch_priority = 30; i.dispatch_priority = 75
	return _run(w, ["V", "O", "I"], 75.0 * 60.0, {"O": o_held})

## Steps until all have finished: {longest = {id: s}, note = {id: text}, plans = [keys], done}.
static func _run(w: RailWorld, ids: Array, seconds: float, held: Dictionary = {}) -> Dictionary:
	w.dispatcher().enabled = true
	var longest := {}; var now := {}; var note := {}; var plans := []; var started := {}
	var elapsed := 0.0
	while elapsed < seconds:
		for id in held:
			# Held for `held[id]` seconds from when a plan first names it as the opponent.
			if float(held[id]) > 0.0 and not started.has(id) and w.dispatcher().future_clearances.plans.any(func(p): return p.opponent == id): started[id] = w.clock_seconds()
			var stop: bool = started.has(id) and w.clock_seconds() < float(started[id]) + float(held[id])
			w.trains[id].automatic = not stop
			if stop: w.trains[id].controller = -1.0
		w.step(.5); elapsed += .5
		if not w.events.is_empty(): return {error = "events: %s" % [w.events.slice(0, 2)]}
		for p in w.dispatcher().future_clearances.plans:
			var key: String = "%s in, %s out, %s held at %s" % [p.incoming, p.vacater, p.opponent, p.station]
			if key not in plans: plans.append(key)
		var done := true
		for id: String in ids:
			var t: Train = w.trains[id]
			if t.lifecycle == "scheduled": done = false
			if t.lifecycle != "active" or t.service_complete: continue
			done = false
			var standing: bool = absf(t.speed) < .05 and not (t.timetable.at_stop and w.clock_seconds() < t.timetable.release_time())
			now[id] = float(now.get(id, 0.0)) + .5 if standing else 0.0
			if now[id] > float(longest.get(id, 0.0)):
				longest[id] = now[id]
				note[id] = "%s on %s: %s" % [w.clock_text(), t.path[0].edge, w.dispatcher().states.get(id, {}).get("reason", t.status)]
		if done: return {longest = longest, note = note, plans = plans, done = true}
	return {longest = longest, note = note, plans = plans, done = false}

## The opponent booked to start from the Central 13 minutes after the vacater was due
## away: the vacater stood 17 min and the incoming express 15 min behind it. With rule
## crossing_opponent_ready no plan is made (the vacater would stand more than 10 min for
## its opponent) and all three run as the ordinary dispatcher sends them.
func test_no_plan_holds_the_vacater_for_an_opponent_not_yet_leaving():
	if not RailWorld.native_core: return "Run with TRAIN_GAME_NATIVE_CORE=1"
	var before := _south(false, "12:10", "11:55")
	if before.has("error"): return before.error
	if before.plans.is_empty() or float(before.longest.get("V", 0.0)) < 900.0: return "without the rule the vacater no longer stands for the plan: rework this test (%s)" % [before]
	var after := _south(true, "12:10", "11:55")
	if after.has("error"): return after.error
	if not after.done: return "not finished: %s" % [after.note]
	for id in after.longest:
		if after.longest[id] > 400.0: return "%s stood %.0f s: %s" % [id, after.longest[id], after.note[id]]
	return true

## A plan made for an opponent due in time, then held 20 minutes where it stands (as a
## disturbance holds a train): the plan is withdrawn 5 minutes past when the opponent
## was due, and the vacater and the incoming train go on (before: 25 and 23 min).
func test_a_plan_is_withdrawn_when_its_opponent_is_late():
	if not RailWorld.native_core: return "Run with TRAIN_GAME_NATIVE_CORE=1"
	var before := _south(false, "12:00", "11:55", 1200.0)
	var after := _south(true, "12:00", "11:55", 1200.0)
	print("late before ", before)
	print("late after  ", after)
	if before.has("error"): return before.error
	if after.has("error"): return after.error
	if before.plans.is_empty() or after.plans.is_empty(): return "no plan was made: rework this test (%s)" % [after]
	if not after.done: return "not finished: %s" % [after.note]
	for id in ["V", "I"]:
		if float(after.longest.get(id, 0.0)) > 960.0: return "%s stood %.0f s: %s" % [id, after.longest[id], after.note[id]]
	return true

## Rule stock_escape (dispatch_planner._escape_capacity): y1's delayed day stood for good
## at 00:00 with Thiruvananthapuram South's two roads holding two southbound trains, one
## of them an empty rake running on to the Nagercoil depot, and Balaramapuram's two
## roads two northbound trains. The crossing check that keeps a road for the opposing
## train passed over empty-stock workings; now only those whose depot is at that station.
func test_an_empty_rake_running_on_keeps_a_road_for_the_opposing_train():
	for rule in [false, true]:
		var w := _world(23.9)
		w.dispatcher().rules.stock_escape = rule
		var v := Trial.service(w, "V", "memu3", [["NEM", 1, "", [1]], ["BRAM", 1], ["NYY", 1]], "23:59")
		var l := Trial.service(w, "L", "memu3", [["BRAM", -1, "", [1]], ["NEM", -1], ["TVC", -1]], "23:59")
		var l2 := Trial.service(w, "L2", "memu3", [["BRAM", -1, "", [2]], ["NEM", -1], ["TVC", -1]], "23:59")
		var e := Trial.service(w, "E", "memu3", [["TVC", 1], ["NYY", 1]], "23:59")
		if v == null or l == null or l2 == null or e == null: return "not bookable %s %s %s %s" % [v, l, l2, e]
		for t: Train in [v, l, l2, e]: t.lifecycle = "active"
		e.depot = {phase = "working", road = "NCJ_DEPOT_RD_ROAD2"}
		var planner = w.dispatcher()._planner
		var nem: Dictionary = preload("res://sim/line_frames.gd").by_code(w, "NEM")
		var refused: Dictionary = planner._escape_capacity(w, e, nem, 1, ["NEM_P2"])
		if rule and refused.is_empty(): return "with the rule the empty rake may take the last road at Thiruvananthapuram South"
		if not rule and not refused.is_empty(): return "without the rule the empty rake was refused: rework this test (%s)" % [refused]
		# The same check for a train in service is refused either way.
		e.depot = {}
		if planner._escape_capacity(w, e, nem, 1, ["NEM_P2"]).is_empty(): return "a train in service may take the last road: rework this test"
	return true

## Alappuzha (pack t4's morning): a plan sent S002 (the vacater) north first into
## Tumboli's last face, beside K1, and V002, standing at Alappuzha to go the same way,
## waited 35 min. With rule crossing_queue no plan is made while such a train is there.
func _alappuzha(rule: bool) -> Dictionary:
	var w := _world(7.7)
	w.dispatcher().rules.crossing_queue = rule
	var s := Trial.service(w, "S", "lhb_wap5", [["ALLP", -1, "", [3]], ["TMPY", -1], ["KAVR", -1]], "07:50")
	var v := Trial.service(w, "V", "vb16", [["PUPR", -1], ["ALLP", -1], ["TMPY", -1], ["KAVR", -1]], "07:44", 60.0, true)
	var o := Trial.service(w, "O", "lhb_wap5", [["KAVR", 1], ["TMPY", 1], ["ALLP", 1], ["PUPR", 1]], "07:45", 60.0, true)
	var i := Trial.service(w, "I", "lhb_wap5", [["AMPA", -1], ["PUPR", -1], ["ALLP", -1], ["TMPY", -1]], "07:47", 60.0, true)
	var k := Trial.service(w, "K", "memu3", [["KAVR", 1], ["TMPY", 1], ["ALLP", 1]], "07:52", 60.0, true)
	if s == null or v == null or o == null or i == null or k == null: return {error = "not bookable %s %s %s %s %s" % [s, v, o, i, k]}
	s.dispatch_priority = 75; v.dispatch_priority = 95; o.dispatch_priority = 75; i.dispatch_priority = 55; k.dispatch_priority = 30
	return _run(w, ["S", "V", "O", "I", "K"], 90.0 * 60.0)

func test_no_plan_sends_its_vacater_ahead_of_a_train_waiting_to_go_the_same_way():
	if not RailWorld.native_core: return "Run with TRAIN_GAME_NATIVE_CORE=1"
	var before := _alappuzha(false)
	if before.has("error"): return before.error
	if not before.plans.any(func(k): return str(k).contains("S out")) or float(before.longest.get("V", 0.0)) < 700.0: return "without the rule the plan no longer holds V: rework this test (%s)" % [before]
	var after := _alappuzha(true)
	if after.has("error"): return after.error
	if not after.done: return "not finished: %s" % [after.note]
	if after.plans.any(func(k): return str(k).contains("S out")): return "a plan still sends S out ahead of V: %s" % [after.plans]
	for id in after.longest:
		if after.longest[id] > 600.0: return "%s stood %.0f s: %s" % [id, after.longest[id], after.note[id]]
	return true
