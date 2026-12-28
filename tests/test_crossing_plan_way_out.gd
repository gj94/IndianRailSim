extends RefCounted
## A planned crossing (sim/future_clearance.gd) sends its vacater on to the next crossing
## station: only where that leaves the trains there a way past each other. The ordinary
## admission check (dispatch_planner._escape_capacity) passes over a train that a plan
## assigns a road, so the plan itself has to ask it. Without that: Kulitturai, Palliyadi
## and Eraniel, 22 Dec 2026 (M132 held 10 minutes in the morning): the plan sent L025 into
## Palliyadi's last road beside M054, with Eraniel's two roads holding two trains the other
## way, and the four stood for good.
## A made-up single line of five stations, two roads each, 6 km apart: WA KA PA EA NA.
const Future := preload("res://sim/future_clearance.gd")
const Berth := preload("res://sim/berth_clearance.gd")
const CODES := ["WA", "KA", "PA", "EA", "NA"]
const APART := 6000.0
const ROAD := 1200.0

static func _map() -> RailWorld:
	var w := RailWorld.new()
	var sections := []
	for i in CODES.size():
		var c: String = CODES[i]
		var x := i * (APART + ROAD)
		w.graph.add_node(c + "_a", Vector3(x, 0, 0)); w.graph.add_node(c + "_b", Vector3(x + ROAD, 0, 0))
		var details := {}
		for k in [1, 2]:
			var road := "%s_P%d" % [c, k]
			w.graph.add_edge(road, c + "_a", c + "_b", [] if k == 1 else [Vector3(x + 150, 0, 5), Vector3(x + ROAD - 150, 0, 5)])
			w.graph.edges[road].chainage_start = x; w.graph.edges[road].chainage_end = x + ROAD
			details[road] = {platform_width = 6.0}
			w.add_signal("%s-S%d" % [c, k], road, 1, 40.0); w.add_signal("%s-N%d" % [c, k], road, -1, 40.0)
		w.stations.append({code = c, name = c, through_halt = false, s = x + ROAD * .5, platform_tracks = [c + "_P1", c + "_P2"], platform_details = details,
			adjacent_tracks = {L = 0 if i == 0 else 1, R = 0 if i == CODES.size() - 1 else 1}})
		if i == 0: continue
		# In three pieces: the end ones hold the home and, for the other way, the advance starter.
		var pair := "%s_%s_M" % [CODES[i - 1], c]
		w.graph.add_node(pair + "a", Vector3(x - APART + 1000.0, 0, 0)); w.graph.add_node(pair + "b", Vector3(x - 1000.0, 0, 0))
		var nodes := [CODES[i - 1] + "_b", pair + "a", pair + "b", c + "_a"]
		var at := [x - APART, x - APART + 1000.0, x - 1000.0, x]
		for k in 3:
			w.graph.add_edge(pair + str(k), nodes[k], nodes[k + 1])
			w.graph.edges[pair + str(k)].chainage_start = at[k]; w.graph.edges[pair + str(k)].chainage_end = at[k + 1]
			w.single_line_sections[pair + str(k)] = CODES[i - 1] + "_single"
		w.add_signal(pair + "0-SA", pair + "0", 1, 60.0); w.add_signal(pair + "0-HN", pair + "0", -1, 60.0)
		w.add_signal(pair + "2-HS", pair + "2", 1, 60.0); w.add_signal(pair + "2-NA", pair + "2", -1, 60.0)
		sections.append({tracks = 1})
	for i in CODES.size():
		var c: String = CODES[i]
		if i > 0: w.graph.add_switch(c + "_a", "%s_%s_M2" % [CODES[i - 1], c], c + "_P1", c + "_P2")
		if i < CODES.size() - 1: w.graph.add_switch(c + "_b", "%s_%s_M0" % [c, CODES[i + 1]], c + "_P1", c + "_P2")
	w.scenery = {geographic = true, route = {sections = sections}}
	return w

## A train booked over `calls` (roads), standing at the first.
static func _train(w: RailWorld, id: String, calls: Array, dir: int, departure: String = "08:00") -> Train:
	var t := Train.new(id, 200.0)
	w.place_train(t, calls[0], Berth.marker(w, t, calls[0], dir), dir)
	var stops := []
	for road: String in calls: stops.append({block = road, direction = dir, minutes_from_origin = stops.size() * 6.0, dwell_minutes = 0.0})
	var set_up: Dictionary = w.set_timetable(id, {departure = departure, stops = stops})
	assert(set_up.ok, str(set_up))
	t.automatic = true
	return t

## The moment the plan was made: I is to come into KA, where V stands to go on to PA; O has
## just left PA for KA; X stands at PA the way V is to go, Y (and Z) at EA the other way.
static func _crossing(eraniel_full: bool) -> RailWorld:
	var w := _map()
	w.clock_start = 8.0 * 3600.0
	_train(w, "I", ["WA_P1", "KA_P1", "NA_P1"], 1)
	_train(w, "V", ["KA_P2", "PA_P2", "NA_P2"], 1)
	var o := _train(w, "O", ["PA_P2", "KA_P1", "WA_P2"], -1)
	w.place_train(o, "KA_PA_M2", 600.0, -1)
	o.timetable.index = 1; o.timetable.at_stop = false
	_train(w, "X", ["PA_P1", "NA_P1"], 1)
	_train(w, "Y", ["EA_P1", "PA_P1", "WA_P1"], -1)
	if eraniel_full: _train(w, "Z", ["EA_P2", "WA_P2"], -1)
	return w

func test_no_plan_sends_its_vacater_into_the_last_road_before_a_full_station():
	var w := _crossing(true)
	var p: Dictionary = w.dispatcher().future_clearances.propose(w, w.dispatcher(), w.trains.I)
	return true if p.is_empty() else "V is sent to %s, with X beside it and Y and Z at EA waiting to come the other way" % p.escape_road

func test_the_plan_is_made_while_a_road_is_free_beyond():
	var w := _crossing(false)
	var p: Dictionary = w.dispatcher().future_clearances.propose(w, w.dispatcher(), w.trains.I)
	return true if p.get("vacater", "") == "V" and p.get("escape_road", "") == "PA_P2" else "no plan with a free road at EA: %s" % p

## Once made, the plan's road at PA counts as taken: a train that would fill EA is kept out.
func test_a_plan_made_keeps_the_way_out_free():
	var w := _crossing(false)
	var z := _train(w, "Z", ["NA_P2", "EA_P2", "WA_P2"], -1)
	var engine = w.dispatcher()
	var option: Dictionary = w.route_options("NA-N2")[0]
	var before: Dictionary = engine._planner.admission_reason(w, z, option)
	if not before.is_empty(): return "Z was refused before the plan: " + str(before.reason)
	engine.future_clearances.plans.append(engine.future_clearances.propose(w, engine, w.trains.I))
	return true if not engine._planner.admission_reason(w, z, option).is_empty() else "Z may take EA's last road although V is to take PA's"

func test_the_six_trains_all_get_through():
	var w := _crossing(true)
	w.dispatcher().future_clearances.enabled = true
	w.dispatcher().enabled = true
	for i in 7200:
		w.step(1.0)
		if not w.events.is_empty(): return str(w.events)
		if w.trains.values().all(func(t): return t.service_complete): return true
		# A train that has finished leaves the railway.
		for id in w.trains.keys():
			if w.trains[id].service_complete and w.trains[id].lifecycle == "active": w.trains[id].lifecycle = "stored"; w.trains[id].path = []
	var where := []
	for t: Train in w.trains.values():
		if not t.service_complete: where.append("%s on %s" % [t.id, t.path[0].edge])
	return "They stand for good: " + ", ".join(where)

## Rule crossing_vb_wait: a Vande Bharat is not made to wait at KA for a slower train still
## minutes away; for one about to arrive the crossing is planned as for any other.
func _opponent(priority: int, incoming_speed: float) -> bool:
	var w := _crossing(false)
	w.trains.O.dispatch_priority = priority
	w.trains.I.max_speed = incoming_speed
	return not w.dispatcher().future_clearances.propose(w, w.dispatcher(), w.trains.I).is_empty()

func test_a_vande_bharat_does_not_wait_for_a_slower_train_far_off():
	if not _opponent(55, 14.0): return "no plan for a mail either: rework this test"
	if _opponent(95, 14.0): return "the Vande Bharat waits minutes at KA for a slower train to come in"
	return true if _opponent(95, 25.0) else "no plan with the slower train close"

## Rule crossing_booked: the train the crossing waits for is still running into its own call at
## WA, booked to leave it a quarter of an hour from now.
func _booked(departure: String, rule: bool) -> bool:
	var w := _crossing(false)
	var i: Train = w.trains.I
	var set_up: Dictionary = w.set_timetable("I", {departure = departure, stops = i.timetable.stops.map(func(q): return {block = q.block, direction = q.direction, minutes_from_origin = q.minutes_from_origin, dwell_minutes = q.dwell_minutes})})
	assert(set_up.ok, str(set_up))
	w.place_train(i, "WA_P1", 300.0, 1)
	i.timetable.at_stop = false
	w.dispatcher().rules.crossing_booked = rule
	return not w.dispatcher().future_clearances.propose(w, w.dispatcher(), i).is_empty()

func test_no_plan_waits_for_a_train_booked_to_leave_much_later():
	if not _booked("08:15", false): return "no plan without the rule either: rework this test"
	if _booked("08:15", true): return "O is to wait at KA for a train booked to leave WA in a quarter of an hour"
	return true if _booked("08:00", true) else "no plan for a train due to leave now"

## V is booked on platform 1 at PA, where X still stands when the plan is made, so the plan promises
## it road 2. By the time it comes platform 1 is free: the plan refused it that, the wait for a
## booked platform the promised road, and I came up behind it on the single line (Kulitturai and
## Palliyadi, 27 Dec 2026: seed 221 of tools/loops_lockup.gd). Either rule ends it.
func _promised(platform: bool, stalled: bool) -> String:
	var w := _crossing(false)
	var engine = w.dispatcher()
	engine.rules.plan_platform = platform; engine.rules.plan_stalled = stalled
	w.trains.erase("Y") # (X leaves at once, with nobody coming)
	w.trains.V.timetable.stops[1].platforms = [1]
	var p: Dictionary = engine.future_clearances.propose(w, engine, w.trains.I)
	if p.get("escape_road", "") != "PA_P2": return "no plan with road 2 for V: rework this test (%s)" % p
	engine.future_clearances.plans.append(p)
	engine.enabled = true
	for i in 5400:
		w.step(1.0)
		if not w.events.is_empty(): return str(w.events)
		if w.trains.values().all(func(t): return t.service_complete): return ""
		for id in w.trains.keys():
			if w.trains[id].service_complete and w.trains[id].lifecycle == "active": w.trains[id].lifecycle = "stored"; w.trains[id].path = []
	return "they stand"

func test_a_promised_road_is_not_refused_for_a_booked_platform():
	if _promised(false, false) != "they stand": return "they get through without the rules: rework this test (%s)" % _promised(false, false)
	for rules in [[true, false], [false, true], [true, true]]:
		var said := _promised(rules[0], rules[1])
		if not said.is_empty(): return "plan_platform %s, plan_stalled %s: %s" % [rules[0], rules[1], said]
	return true

## Whoever is kept by a plan is told for whom: a hold that names nobody hides every ring of waits
## it stands in from WayOut._ring. (The same railway without the two rules: they stand for good.)
func test_a_train_kept_by_a_plan_names_the_trains_it_waits_for():
	var w := _crossing(false)
	var engine = w.dispatcher()
	engine.rules.plan_platform = false; engine.rules.plan_stalled = false
	w.trains.erase("Y")
	w.trains.V.timetable.stops[1].platforms = [1]
	engine.future_clearances.plans.append(engine.future_clearances.propose(w, engine, w.trains.I))
	engine.enabled = true
	var told := {}
	for i in 2400:
		w.step(1.0)
		for t: Train in w.active_trains():
			var state: Dictionary = engine.states.get(t.id, {})
			if state.get("status", "") not in ["held", "blocked"]: continue
			if state.blockers.is_empty(): return "%s: %s, and nobody named" % [t.id, state.reason]
			told[state.reason.get_slice(" ", 0)] = true
	return true if told.has("Planned") and told.size() > 1 else "not met: rework this test (%s)" % told
