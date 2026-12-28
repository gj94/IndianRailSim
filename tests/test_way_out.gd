extends RefCounted
## sim/way_out.gd: a train is not let into a road that leaves some set of trains on the single
## line with no order in which they can all get out. docs/new-day.md, "The K1 +15 standstill".
## The made-up single line of tests/test_crossing_plan_way_out.gd, WA KA PA EA NA with two roads
## each, double line between EA and NA.
const Line := preload("res://tests/test_crossing_plan_way_out.gd")

static func _map() -> RailWorld:
	var w := Line._map()
	for part in ["EA_NA_M0", "EA_NA_M1", "EA_NA_M2"]: w.single_line_sections.erase(part)
	for id in ["EA_NA_M0-SA", "EA_NA_M0-HN", "EA_NA_M2-HS", "EA_NA_M2-NA"]:
		w._signals_on[w._key(w.signals[id].edge, w.signals[id].dir)].erase(id)
		w.signals.erase(id)
	var there: Dictionary = w.graph.edges.EA_NA_M1
	w.graph.add_edge("EA_NA_U1", there.a, there.b, [w.graph.nodes[there.a].pos + Vector3(300, 0, 5), w.graph.nodes[there.b].pos + Vector3(-300, 0, 5)])
	w.graph.edges.EA_NA_U1.chainage_start = there.chainage_start; w.graph.edges.EA_NA_U1.chainage_end = there.chainage_end
	there.allowed_dir = 1; w.graph.edges.EA_NA_U1.allowed_dir = -1
	w.graph.add_switch(there.a, "EA_NA_M0", "EA_NA_M1", "EA_NA_U1")
	w.graph.add_switch(there.b, "EA_NA_M2", "EA_NA_M1", "EA_NA_U1")
	w.add_signal("EA_NA_M1-H", "EA_NA_M1", 1, 60.0); w.add_signal("EA_NA_U1-H", "EA_NA_U1", -1, 60.0)
	for st: Dictionary in w.stations:
		if st.code == "EA": st.adjacent_tracks.R = 2
		if st.code == "NA": st.adjacent_tracks.L = 2
	return w

## A and B stand at KA for PA, V at PA for EA; O has left EA for PA's other road, X is at EA
## behind it. EA's one free road is V's way out, and V's going is what lets A or B come on
## and O past them. T, on the double line from NA, asks to come in to EA. `booked`: T's road
## there in the timetable.
static func _railway(booked: String = "EA_P1", with_b: bool = true) -> RailWorld:
	var w := _map()
	w.clock_start = 8.0 * 3600.0
	Line._train(w, "A", ["KA_P1", "PA_P1", "NA_P2"], 1)
	if with_b: Line._train(w, "B", ["KA_P2", "PA_P1", "NA_P2"], 1)
	Line._train(w, "V", ["PA_P1", "NA_P2"], 1)
	var o := Line._train(w, "O", ["EA_P1", "PA_P2", "WA_P1"], -1)
	w.place_train(o, "PA_EA_M2", 600.0, -1)
	o.timetable.index = 1; o.timetable.at_stop = false
	Line._train(w, "X", ["EA_P2", "WA_P1"], -1)
	var t := Line._train(w, "T", ["NA_P1", booked, "WA_P1"], -1)
	w.place_train(t, "EA_NA_U1", 600.0, -1)
	t.timetable.index = 1; t.timetable.at_stop = false
	w.dispatcher().future_clearances.enabled = false
	return w

## Why T may not have EA's free road.
func _asked(w: RailWorld) -> Dictionary:
	for option in w.route_options("EA_NA_U1-H"):
		if option.edges[-1].edge == "EA_P1": return w.dispatcher()._planner.admission_reason(w, w.trains.T, option)
	return {reason = "no route from EA_NA_U1-H to EA_P1", blockers = []}

func test_the_road_two_others_count_on_is_not_given_away():
	for booked in ["EA_P1", "EA_P2"]:
		var w := _railway(booked)
		w.dispatcher().rules.way_out = false
		if not _asked(w).is_empty(): return "refused without the rule (%s): rework this test" % booked
		w.dispatcher().rules.way_out = true
		var refused := _asked(w)
		if refused.is_empty(): return "T (booked on %s) may take EA's last road, V's only way out of PA" % booked
		var ids: Array = refused.blockers.map(func(b): return b.train)
		for id in ["A", "B", "V", "O", "X"]:
			if id not in ids: return "%s is not named among the trains shut in: %s" % [id, ids]
	return true

func test_it_is_given_where_some_order_remains():
	var w := _railway("EA_P1", false)
	var refused := _asked(w)
	return true if refused.is_empty() else "refused although O can pass by KA's free road: " + str(refused.reason)

## Empty stock going into a depot by the lead of the station it stands at needs no road on the
## line (the Central's south depot): it is as good as gone.
func test_empty_stock_for_the_depot_beside_it_is_not_in_the_way():
	var w := _railway()
	var v: Train = w.trains.V
	v.service_complete = true; v.depot = {phase = "working", road = "PA_DEPOT_ROAD1"}
	v.timetable.stops[-1].block = "PA_DEPOT_ROAD1"
	var planner = w.dispatcher()._planner
	var asked: Dictionary = planner.way_out.reason(w, planner, w.trains.T, {edges = [{edge = "EA_P1", dir = -1}]})
	return true if asked.is_empty() else "refused for an empty train that leaves for its depot: " + str(asked.reason)

## Already without a way out before the move: a refusal would mend nothing.
func test_a_standstill_already_there_refuses_nobody():
	var w := _railway()
	Line._train(w, "Y", ["EA_P1", "WA_P1"], -1)
	var planner = w.dispatcher()._planner
	var asked: Dictionary = planner.way_out.reason(w, planner, w.trains.T, {edges = [{edge = "EA_P1", dir = -1}]})
	if not asked.is_empty(): return "refused in a railway that stands already: " + str(asked.reason)
	return true if planner.way_out.stats.searched > 0 else "nothing was asked: rework this test"

## Whether all six get to their ends.
func _run(rule: bool) -> String:
	var w := _railway()
	w.dispatcher().rules.way_out = rule
	w.dispatcher().enabled = true
	for i in 7200:
		w.step(1.0)
		if not w.events.is_empty(): return "events: " + str(w.events)
		# A train that has finished leaves the railway.
		for id in w.trains.keys():
			if w.trains[id].service_complete and w.trains[id].lifecycle == "active": w.trains[id].lifecycle = "stored"; w.trains[id].path = []
		if w.trains.values().all(func(t): return t.service_complete): return ""
	var where := []
	for t: Train in w.trains.values():
		if not t.service_complete: where.append("%s on %s" % [t.id, t.path[0].edge])
	return "they stand for good: " + ", ".join(where)

func test_all_six_get_through():
	if _run(false).is_empty(): return "they get through without the rule too: rework this test"
	var on := _run(true)
	return true if on.is_empty() else on

## Rule open_ring: two trains at Muthalamada and two at Minatchipuram the other way, on the four
## roads with a platform. X does not call at Muthalamada and can pass by its road 3.
func test_a_ring_of_refusals_is_opened_where_an_order_remains():
	const Kerala := preload("res://sim/layouts/kerala_coast.gd")
	const Services := preload("res://sim/trial_services.gd")
	for rule in ["", "open_ring", "roads_agree"]:
		Kerala.todays_railway(false)
		var built := Kerala.build(true)
		Kerala.todays_railway(true)
		var numbers := func(road: String) -> Array: return preload("res://sim/line_frames.gd").platform_station(built, road).platform_details[road].get("platform_numbers", [int(road.get_slice("_P", 1))])
		for row: Array in [["A", 1, "MMDA_P1", ["MMDA", "MXM", "POY"]], ["B", 1, "MMDA_P2", ["MMDA", "MXM", "POY"]], ["X", -1, "MXM_P3", ["MXM", "KLGD", "PGTN"]], ["C", -1, "MXM_P2", ["MXM", "MMDA", "PGTN"]]]:
			var calls: Array = row[3].map(func(c): return [c, row[1], "", numbers.call(row[2]) if c == row[2].get_slice("_P", 0) else [1, 2, 3]])
			var t := Services.service(built, row[0], "lhb", calls, "09:46", 90.0, true)
			if t == null or t.path[0].edge != row[2]: return "%s does not stand at %s: rework this test" % [row[0], row[2]]
			t.lifecycle = "active" # (Not only once its origin is clear: all four have come here.)
		built.clock_start = 9.75 * 3600.0
		built.dispatcher().enabled = true
		for each in ["open_ring", "roads_agree"]: built.dispatcher().rules[each] = each == rule
		var gone := []
		for i in 24000 if rule != "" else 9000:
			built.step(.1)
			if i % 100 != 0: continue
			gone = built.trains.values().filter(func(t): return t.path.is_empty() or t.path[0].edge.get_slice("_P", 0) not in ["MMDA", "MXM"] or t.odometer > 100.0).map(func(t): return t.id)
			if gone.size() == 4: break
		if rule == "" and not gone.is_empty(): return "%s got away without the rule: rework this test" % [gone]
		if rule != "" and gone.size() < 4: return "%s: only %s got away: %s" % [rule, gone, built.trains.values().map(func(t): return "%s %s" % [t.id, built.dispatcher().states.get(t.id, {}).get("reason", "")])]
	return true

## Rule start_way_out: a train that begins its run at a platform asks for no route, so it was put
## on the last road of WA the two at KA could come in by. Z stands on WA's other road.
func test_a_starter_is_not_put_on_the_last_way_out():
	const Life := preload("res://sim/service_lifecycle.gd")
	for rule in [false, true]:
		var w := _map()
		w.clock_start = 8.0 * 3600.0
		Line._train(w, "A", ["KA_P1", "WA_P1"], -1)
		Line._train(w, "B", ["KA_P2", "WA_P2"], -1)
		Line._train(w, "Z", ["WA_P2", "NA_P2"], 1)
		var s := Line._train(w, "S", ["WA_P1", "NA_P2"], 1)
		s.lifecycle = "scheduled"
		s.timetable.departure = w.clock_seconds() + 60.0
		w.dispatcher().rules.start_way_out = rule
		Life.update(w)
		if not rule:
			if s.lifecycle != "active": return "it is not put there without the rule either: rework this test"
			continue
		if s.lifecycle != "scheduled": return "S was put on WA_P1, by which A and B have to come in"
		for id in ["A", "B"]:
			if not id in s.status.get_slice("way out for ", 1): return "it does not say for whom it waits: " + s.status
		w.trains.A.lifecycle = "stored"; w.trains.A.path = []
		Life.update(w)
		if s.lifecycle != "active": return "it still waits when A has gone: " + s.status
	return true

## The same at Shoranur (tools/loops_lockup.gd, seed 540), where another road is free: it starts there.
func test_a_starter_takes_another_road_at_once():
	const Kerala := preload("res://sim/layouts/kerala_coast.gd")
	const Services := preload("res://sim/trial_services.gd")
	Kerala.todays_railway(false)
	var w := Kerala.build(true)
	Kerala.todays_railway(true)
	w.clock_start = 9.75 * 3600.0
	for row: Array in [["A", [["AAM", -1, "", [1]], ["SRR", 1, "", [5]]]], ["B", [["AAM", -1, "", [2]], ["SRR", 1, "", [5]]]], ["S", [["SRR", -1, "", [5]], ["AAM", 1, "", [1, 2]], ["NIL", 1]]]]:
		var t := Services.service(w, row[0], "memu3" if row[0] == "S" else "lhb", row[1], "09:46", 90.0, true)
		if t == null: return "no service %s: rework this test" % row[0]
		if row[0] != "S": t.lifecycle = "active"
	var s: Train = w.trains.S
	if s.path[0].edge != "SRR_P1": return "S is booked on %s: rework this test" % s.path[0].edge
	s.lifecycle = "scheduled"
	preload("res://sim/service_lifecycle.gd").update(w)
	if s.lifecycle != "active": return "S waits though other roads are free: " + s.status
	if s.path[0].edge == "SRR_P1": return "S stands on the only road that takes A and B"
	return true if s.timetable.stops[0].block == s.path[0].edge else "its booked start is still %s, it stands on %s" % [s.timetable.stops[0].block, s.path[0].edge]

## A rake that has come out of a yard for V's service, and one that has turned round or is about
## to, stand in PA for what they do next: counted as V is, not left out.
func test_a_yard_rake_and_a_turning_train_are_counted():
	for kind in ["yard", "turned", "turning"]:
		var w := _railway()
		var v: Train = w.trains.V
		if kind == "yard":
			var working := preload("res://sim/timetable.gd").new()
			working.stops = [v.timetable.stops[0].duplicate()]
			v.depot = {phase = "positioning", service = {departure = v.timetable.departure, stops = v.timetable.stops}}
			v.timetable = working
		else:
			v.timetable.stops[0].reverse = true
			v.timetable.stops[0].reversed = kind == "turned"
		if _asked(w).is_empty(): return "%s: T may take EA's last road, V's only way out of PA" % kind
	return true
