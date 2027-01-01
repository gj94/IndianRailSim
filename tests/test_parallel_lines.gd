extends RefCounted
## More than two tracks side by side (docs/chennai/engine.md, "Line format"): a suburban pair and a third
## line, each a line of its own beside the main pair, with crossovers between them. Synthetic lines
## in tests/fixtures/lines/ (fpa, fpb, fpc; make_pair_fixture.mjs) hang off Nagercoil Jn.
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const Frames := preload("res://sim/line_frames.gd")
const FIXTURE := ["res://tests/fixtures/lines/fpa.json", "res://tests/fixtures/lines/fpb.json", "res://tests/fixtures/lines/fpc.json"]
static var _world: RailWorld

static func lay() -> RailWorld:
	Kerala.test_lines = FIXTURE
	var w := Kerala.build(true)
	Kerala.test_lines = []
	return w

func world() -> RailWorld:
	if _world == null: _world = lay()
	return _world

func _reach(w: RailWorld, from: String, dir: int, to: String, to_dir: int) -> float:
	return w._stop_distance(from, dir, w.graph.edges[from].length * .5, {block = to, direction = to_dir, s = w.graph.edges[to].length * .5}, [])

func test_the_lines_build_side_by_side():
	var w := world()
	for code in ["PA1", "PA2", "PA3", "PB1", "PB4", "PB9", "PC3"]:
		if Frames.by_code(w, code).is_empty(): return "No station " + code
	for name in ["PBXA", "PBXB", "PBXC", "PBXD"]:
		for node in [name + "_XA", name + "_XB"]:
			var sw: Dictionary = w.graph.switches.get(node, {})
			if sw.get("reverse", "") != name + "_XOVER": return "%s is no turnout for the crossover: %s" % [node, str(sw)]
	# Buffers at both ends of the suburban pair and no portal.
	for node in ["PB1_BUFFER_D", "PB1_BUFFER_U", "PB9_BUFFER_D", "PB9_BUFFER_U"]:
		if not w.graph.nodes.has(node): return "No buffer stop " + node
	if w.graph.nodes.has("PB1_BOUNDARY_D"): return "A portal at the suburban pair's end"
	# Every track of a node is a switch or a joint.
	for id: String in w.graph.nodes:
		if w.graph.nodes[id].edges.size() > 3 or (w.graph.nodes[id].edges.size() == 3 and not w.graph.switches.has(id)): return "Loose track at " + id
	return true

## Running side by side, the pairs keep their distance: no two tracks meet but at a turnout.
func test_the_tracks_lie_beside_each_other():
	var w := world()
	for s in [13000.0, 15000.0, 17000.0]:
		var a := _track_at(w, "PA1_PA2_D", 800000.0 + s)
		var b := _track_at(w, "PB", 1200000.0 + s - 9000.0)
		if a == Vector3.INF or b == Vector3.INF: return "No track at %.0f" % s
		if absf(a.distance_to(b) - 21.2) > .1: return "%.2f m apart at %.0f" % [a.distance_to(b), s]
	return true

func _track_at(w: RailWorld, prefix: String, s: float) -> Vector3:
	for id: String in w.graph.edges:
		var e: Dictionary = w.graph.edges[id]
		if not id.begins_with(prefix) or int(e.allowed_dir) != 1 or not e.has("chainage_start") or e.chainage_start > s or e.chainage_end < s: continue
		return w.graph.position(id, (s - e.chainage_start) / (e.chainage_end - e.chainage_start) * e.length)
	return Vector3.INF

func test_trains_cross_between_the_pairs_only_where_there_is_a_crossover():
	var w := world()
	# [from, direction, to, direction, reachable within 20 km]
	for c in [["PA1_P1", 1, "PB2_P1", 1, true], ["PB6_P1", 1, "PA2_P1", 1, true], ["PA2_P2", -1, "PB6_P2", -1, true], ["PB2_P2", -1, "PA1_P2", -1, true],
			["PA2_P1", 1, "PC3_P1", 1, true], ["PC3_P1", 1, "PA3_P1", 1, true], ["PA3_P2", -1, "PC3_P1", -1, true], ["PC3_P1", -1, "PA2_P2", -1, true],
			["PB1_P1", 1, "PB9_P1", 1, true], ["PA1_P1", 1, "PA2_P1", 1, true]]:
		var way := _reach(w, c[0], c[1], c[2], c[3])
		if (way < 20000.0) != c[4]: return "%s %d to %s: %.0f m" % [c[0], c[1], c[2], way]
	return true

## Every turnout is guarded: the last signal before it, from each way a train can come, is one
## the dispatcher clears, never an automatic one.
func test_no_automatic_signal_leads_over_a_crossover():
	var w := world()
	var guarded := {}
	for sid: String in w.signals:
		for option: Dictionary in w.route_options(sid):
			for part: Dictionary in option.edges:
				if not part.switch.begins_with("PBX"): continue
				if w.is_automatic(sid): return "%s is automatic and leads over %s" % [sid, part.switch]
				guarded[part.switch] = true
	for name in ["PBXA", "PBXB", "PBXC", "PBXD"]:
		for node in [name + "_XA", name + "_XB"]:
			if not guarded.has(node): return "No signal leads over " + node
	return true

func test_blocks_are_as_short_as_the_file_says():
	var w := world()
	for id: String in w.graph.edges:
		# (Between a station and a crossover near it a longer stretch may lie, without a signal.)
		if id.begins_with("PB") and id.get_slice("_", 1).begins_with("PB") and id.get_slice("_", 0) not in ["PB1", "PB6"] and w.graph.edges[id].length > 451.0: return "%s is %.0f m long" % [id, w.graph.edges[id].length]
	# A halt's own road and its starter.
	var road: Dictionary = w.graph.edges["PB3_P1"]
	if absf(road.length - 320.0) > .5: return "PB3's road is %.1f m" % road.length
	if not w.signals.has("PB3-S1A") or not w.is_automatic("PB3-S1A") or not w.signals.has("PB3-N2A"): return "PB3 has no starters"
	# From signal to signal nowhere more than two blocks.
	for sid: String in w.signals:
		if not sid.begins_with("PB") or not w.is_automatic(sid): continue
		for option: Dictionary in w.route_options(sid):
			var metres := 0.0
			for part: Dictionary in option.edges: metres += w.graph.edges[part.edge].length
			if metres > 1100.0: return "%s guards %.0f m" % [sid, metres]
	return true

## The third line is one single line from station to station, its halt with it, and
## has automatic signals both ways: trains follow one another on it, and none is let in towards another.
func test_the_third_line_is_one_section_worked_both_ways():
	var w := world()
	var section: String = w.single_line_sections.get("PC3_P1", "")
	if section.is_empty(): return "The halt is on no single line"
	var both := {1: 0, -1: 0}
	for id: String in w.graph.edges:
		if not (id.begins_with("PA2_PC3_M") or id.begins_with("PC3_PA3_M")): continue
		if w.single_line_sections.get(id, "") != section: return "%s is in section %s, not %s" % [id, w.single_line_sections.get(id, "none"), section]
		if not w.graph.allows(id, 1) or not w.graph.allows(id, -1): return id + " is worked one way"
		for dir in both:
			for sid: String in w._signals_on.get(w._key(id, dir), []): both[dir] += int(w.is_automatic(sid))
	if both[1] < 6 or both[-1] < 6: return "Automatic signals: %s" % both
	return w.is_automatic("PC3-S1A") and w.is_automatic("PC3-N1A")

## Traffic by chance over the third line alone, both ways and close together (tools/parallel_lockup.gd,
## which checks at every step that no two are on it towards each other).
func test_traffic_both_ways_over_the_third_line():
	var Lockup := preload("res://tools/parallel_lockup.gd")
	var followed := 0
	for seed_value in [3, 7]:
		var report: Dictionary = Lockup.once(seed_value, 8, 20, "third")
		if report.text != "": return "%d: %s" % [seed_value, report.text]
		followed += int(report.counts.followed_on_third)
	return true if followed > 0 else "No train ever followed another"

## A fast train behind a slow one goes round it over the third line by itself (sim/side_line.gd), and
## keeps to its own line when nothing is ahead of it, when it is told to, and when a train comes
## towards it on the third line.
func test_a_fast_train_goes_round_a_slow_one_over_the_third_line():
	var passed := _slow_and_fast(true, true, false)
	if passed.wrong != "": return passed.wrong
	if not passed.third.has("FAST") or passed.third.has("SLOW"): return "On the third line: " + str(passed.third)
	if passed.arrived.FAST >= passed.arrived.SLOW: return "The fast train did not get past"
	var behind := _slow_and_fast(false, true, false)
	if behind.wrong != "": return behind.wrong
	if behind.third.has("FAST") or behind.arrived.FAST <= behind.arrived.SLOW: return "It went round without the rule"
	if behind.arrived.FAST - passed.arrived.FAST < 120.0: return "Only %.0f s won" % (behind.arrived.FAST - passed.arrived.FAST)
	var alone := _slow_and_fast(true, false, false)
	if alone.wrong != "" or alone.third.has("FAST"): return "Alone, but over the third line. " + alone.wrong
	var met := _slow_and_fast(true, true, true)
	if met.wrong != "": return met.wrong
	return "It went in against a train" if met.third.has("FAST") or not met.third.has("AGAINST") else true

func _slow_and_fast(rule: bool, slow: bool, against: bool) -> Dictionary:
	var Services := preload("res://sim/trial_services.gd")
	var w := lay()
	preload("res://tests/disruption_trial.gd").steady(w)
	w.clock_start = 10.0 * 3600.0
	w.dispatcher().enabled = true
	w.dispatcher().rules["third_line"] = rule
	if slow: Services.service(w, "SLOW", "icf", [["PA2", 1], ["PA3", 1]], "10:05", 30.0, true).max_speed = 9.0
	Services.service(w, "FAST", "lhb", [["PA2", 1, "", [3]], ["PA3", 1]], "10:12", 80.0, true).dispatch_priority = 70
	if against: Services.service(w, "AGAINST", "memu3", [["PA3", -1, "", [4]], ["PC3", -1], ["PA2", -1]], "10:02", 25.0, true).max_speed = 9.0
	var third := {}; var wrong := ""; var seen := 0
	while w.time < 5400.0 and w.trains.values().any(func(t): return not t.service_complete):
		w.step(.1)
		for t: Train in w.active_trains():
			if w.single_line_sections.has(t.path[0].edge) and "PC3" in t.path[0].edge: third[t.id] = true
		for e in w.events:
			if e.seq > seen and e.kind in preload("res://tests/disruption_trial.gd").UNSAFE: wrong += e.text + "; "
		seen = w._event_seq
	var arrived := {}
	for t: Train in w.trains.values():
		if not t.service_complete: wrong += "%s never arrived: %s; " % [t.id, t.status]; continue
		arrived[t.id] = (t.timetable if t.completed_timetable == null else t.completed_timetable).actual_arrivals[-1]
	return {third = third, wrong = wrong, arrived = arrived}

## Behind a slow train an express keeps to its own pair, although a crossover to the suburban pair and one back
## lie ahead of it (sim/side_line.gd `strays`); a train booked on the other pair does cross.
func test_an_express_is_not_put_on_the_suburban_pair():
	var Services := preload("res://sim/trial_services.gd")
	for rule in [false, true]:
		var w := lay()
		preload("res://tests/disruption_trial.gd").steady(w)
		w.clock_start = 10.0 * 3600.0
		w.dispatcher().enabled = true
		w.dispatcher().rules["third_line"] = rule
		Services.service(w, "SLOW", "icf", [["PA1", 1], ["PA2", 1]], "10:05", 30.0, true).max_speed = 9.0
		Services.service(w, "FAST", "lhb", [["PA1", 1, "", [3]], ["PA2", 1]], "10:07", 80.0, true).dispatch_priority = 70
		Services.service(w, "OVER", "emu", [["PA1", 1], ["PB3", 1], ["PA2", 1]], "10:25", 45.0, true)
		var other := {}
		while w.time < 7200.0 and w.trains.values().any(func(t): return not t.service_complete):
			w.step(.1)
			for t: Train in w.active_trains():
				if t.path[0].edge.begins_with("PB"): other[t.id] = true
				if t.service_complete and t.speed < .01: t.lifecycle = "stored"
		if w.trains.values().any(func(t): return not t.service_complete): return "Not all arrived: " + "; ".join(w.trains.values().filter(func(t): return not t.service_complete).map(func(t): return "%s %s on %s: %s" % [rule, t.id, t.path[0].edge, w.dispatcher().states.get(t.id, {}).get("reason", "")]))
		if not other.has("OVER"): return "The booked train did not cross"
		if other.has("FAST") == rule: return "Rule %s, on the suburban pair: %s" % [rule, other.keys()]
	return true

## A place on the other pair is seen through the crossover a train would take to it.
func test_the_frames_see_the_other_pair_through_the_crossovers():
	var w := world()
	var frames: Array = Frames.of(w)
	for c in [["PA1_P1", 1, "PB3_P1"], ["PB5_P1", 1, "PA2_P1"], ["PA2_P2", -1, "PB3_P2"], ["PB3_P2", -1, "PA1_P2"], ["PA2_P1", 1, "PC3_P1"], ["PC3_P1", 1, "PA3_P1"]]:
		var a: Dictionary = w.graph.edges[c[0]]; var b: Dictionary = w.graph.edges[c[2]]
		var from: float = (a.chainage_start + a.chainage_end) * .5; var to: float = (b.chainage_start + b.chainage_end) * .5
		var seen: float = (Frames.seen(frames, to, from, c[1]) - from) * c[1]
		var track := _reach(w, c[0], c[1], c[2], c[1])
		if absf(seen - track) > 100.0: return "%s from %s: %.0f m by the frames, %.0f by the track" % [c[2], c[0], seen, track]
	return true

## Traffic on all three lines at once, some of it changing from one to another: every train
## arrives and none passes a signal or stands foul of another.
func test_trains_of_all_lines_run_together():
	var Services := preload("res://sim/trial_services.gd")
	var Turnround := preload("res://tests/test_turnround.gd")
	var w := lay()
	preload("res://tests/disruption_trial.gd").steady(w)
	w.clock_start = 10.0 * 3600.0
	w.dispatcher().enabled = true
	for row in [
			["EMU1", "emu", Turnround.calls(1), "10:05", 35.0, 40], ["EMU2", "emu", Turnround.calls(1), "10:09", 35.0, 40],
			["EMU3", "emu", Turnround.calls(-1), "10:05", 35.0, 40], ["EMU4", "emu", Turnround.calls(-1), "10:10", 35.0, 40],
			["MAIN1", "icf", [["PA1", 1], ["PA2", 1], ["PA3", 1]], "10:05", 70.0, 60],
			["MAIN2", "lhb", [["PA3", -1], ["PA2", -1], ["PA1", -1]], "10:06", 70.0, 60],
			# Over to the suburban pair for a stretch and back; by the third line, both ways.
			["OVER1", "emu", [["PA1", 1], ["PB3", 1], ["PA2", 1]], "10:14", 45.0, 50],
			["OVER2", "emu", [["PA2", -1], ["PB4", -1], ["PA1", -1]], "10:14", 45.0, 50],
			["THIRD1", "emu", [["PA2", 1], ["PC3", 1], ["PA3", 1]], "10:20", 45.0, 50],
			["THIRD2", "memu3", [["PA3", -1, "", [4]], ["PC3", -1], ["PA2", -1]], "10:24", 45.0, 50]]:
		var t: Train = Services.service(w, row[0], row[1], row[2], row[3], row[4], true)
		if t == null: return row[0] + " cannot be booked"
		t.dispatch_priority = row[5]
	var wrong := Turnround.run(w, 90.0)
	if wrong != "": return wrong
	var left := w.trains.values().filter(func(t): return not t.service_complete)
	if not left.is_empty(): return "Never arrived: " + "; ".join(left.map(func(t): return "%s on %s: %s / %s" % [t.id, t.path[0].edge, t.status, w.dispatcher().states.get(t.id, {}).get("reason", "")]))
	for t: Train in w.trains.values():
		var late: float = (t.timetable if t.completed_timetable == null else t.completed_timetable).actual_arrivals[-1] - (t.timetable if t.completed_timetable == null else t.completed_timetable).planned_arrival((t.timetable if t.completed_timetable == null else t.completed_timetable).stops.size() - 1)
		if late > 600.0: return "%s %.0f s late" % [t.id, late]
	return true
