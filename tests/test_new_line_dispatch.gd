extends RefCounted
## The dispatcher on the new single lines (docs/new-line-dispatch.md): the
## junction onto the Guruvayur branch out on plain line (gates), the Nilambur
## branch's crossing stations, alternation, a non-stop train through a crossing
## station, a rake turning round at a terminus. Short versions of the stress
## trials (tools/trial_new_lines.gd --stress); every new line on. With every
## switch off none of these rules exists (no frame network).
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const Trial := preload("res://sim/trial_services.gd")
const Planner := preload("res://sim/dispatch_planner.gd")
const Depot := preload("res://sim/depot_workings.gd")
const ALL := ["palakkad_line", "nilambur_line", "shoranur_chord", "guruvayur_line", "ernakulam_chord"]

static func _switches(names: Array) -> void:
	Kerala.palakkad_line = "palakkad_line" in names
	Kerala.nilambur_line = "nilambur_line" in names
	Kerala.shoranur_chord = "shoranur_chord" in names
	Kerala.guruvayur_line = "guruvayur_line" in names
	Kerala.ernakulam_chord = "ernakulam_chord" in names

## A fresh railway with every new line on (each test books its own services).
static func _world(clock: String = "22:00") -> RailWorld:
	_switches(ALL)
	var w := Kerala.build(false)
	_switches([])
	w.clock_start = (float(clock.get_slice(":", 0)) * 60.0 + float(clock.get_slice(":", 1))) * 60.0
	return w

## Books `count` services each way every `every` minutes from `clock`: up and down
## call lists. Returns the ids booked or a string on failure.
static func _book(w: RailWorld, up: Array, down: Array, count: int, every: int, clock: String = "22:00"):
	var start: float = float(clock.get_slice(":", 0)) * 60.0 + float(clock.get_slice(":", 1))
	var ids := []
	for k in count:
		var minute := start + every * k
		var departure := "%02d:%02d" % [int(fposmod(minute, 1440.0) / 60.0), int(fposmod(minute, 1440.0)) % 60]
		for way in 2:
			var calls: Array = up if way == 0 else down
			if calls.is_empty(): continue
			var id := "%s%02d" % ["U" if way == 0 else "D", k + 1]
			if Trial.service(w, id, "vb8", calls, departure, 60.0, true, 1 + int(minute / 1440.0)) == null: return "%s not bookable" % id
			ids.append(id)
	return ids

## Runs and checks: no event, nobody standing off a station longer than
## `off_limit` s, every train either finished or not standing longer than
## `stand_limit` s at the end. Returns the audit or a failure string.
static func _run(w: RailWorld, hours: float, off_limit: float = 1200.0, stand_limit: float = 3600.0):
	var r: Dictionary = Trial.audit(w, hours * 3600.0, .5)
	if not r.events.is_empty(): return "events: %s" % r.events.slice(0, 3)
	if float(r.off_station.get("seconds", 0.0)) > off_limit: return "stood %.0f s off a station: %s at %s" % [r.off_station.seconds, r.off_station.train, r.off_station.at]
	for t: Train in w.trains.values():
		if t.lifecycle == "active" and not Depot.finished(w, t) and float(r.waits.get(t.id, 0.0)) > stand_limit:
			return "%s stood %.0f s at %s: %s" % [t.id, r.waits[t.id], t.path[0].edge, w.dispatch_notices.get(t.id, t.status)]
	return r

func test_no_gates_without_the_new_lines():
	_switches([])
	var w := Kerala.build(false)
	var planner = w.dispatcher()._planner
	if not planner.gates(w).is_empty(): return "gates on today's railway: %s" % planner.gates(w)
	if Planner._network(w): return "today's railway has a frame network"
	return true

## Punkunnam (the reported jam): the junction home onto the branch stands inside
## the crossover's clearance, so a Guruvayur train waiting there fouled the way
## off the branch while the branch train waited for it. Now the junction route is
## set with Thrissur's starter, or the train waits at Thrissur.
func test_punkunnam_junction_route_is_set_from_thrissur():
	var w := _world()
	var planner = w.dispatcher()._planner
	if planner.gates(w).get("MGK_PNQ_U7-H", "") != "PNQ_single": return "gates %s" % planner.gates(w)
	var ids = _book(w, [["TCR", -1], ["PNQ", -1], ["AMLR", 1], ["GUV", 1]], [["GUV", -1], ["AMLR", -1], ["PNQ", 1], ["TCR", 1]], 2, 20)
	if ids is String: return ids
	var first = _run(w, .6)
	if first is String: return first
	if not w.dispatcher().journal.any(func(j): return j.kind == "junction_route" and j.text.begins_with("Set MGK_PNQ_U7-H")): return "no junction route set ahead"
	var r = _run(w, 1.0)
	if r is String: return r
	for id in ids:
		if id not in r.finished: return "%s did not finish (%s)" % [id, w.trains[id].status]
	return true

## Both ways every 5 minutes for an hour: the branch is worked in turn (both
## directions get trains through), held at Thrissur and Guruvayur, no deadlock.
func test_guruvayur_branch_alternates_at_five_minutes():
	var w := _world("08:00")
	var ids = _book(w, [["TCR", -1], ["GUV", 1]], [["GUV", -1], ["TCR", 1]], 12, 5, "08:00")
	if ids is String: return ids
	var r = _run(w, 2.0)
	if r is String: return r
	var up: int = r.finished.filter(func(id): return id.begins_with("U")).size()
	var down: int = r.finished.filter(func(id): return id.begins_with("D")).size()
	if up < 2 or down < 2: return "finished up %d down %d" % [up, down]
	return true

## The Nilambur branch every 10 minutes both ways (deadlocked before at its
## crossing stations): trains wait at stations with loops, none stalls.
func test_nilambur_ten_minute_headway_does_not_deadlock():
	var w := _world()
	var ids = _book(w, [["SRR", -1], ["VPZ", 1], ["AAM", 1], ["MLTR", 1], ["VNB", 1], ["NIL", 1]], [["NIL", -1], ["VNB", -1], ["MLTR", -1], ["AAM", -1], ["SRR", 1]], 3, 10)
	if ids is String: return ids
	var r = _run(w, 4.0)
	if r is String: return r
	if r.finished.size() < 6: return "finished %d: %s" % [r.finished.size(), r.finished]
	return true

## A train calling at a halt inside a single section and not at the crossing
## station beyond (Vallapuzha, then Nilambur Road) is received there: its way out
## leads on to its next call beyond the station, not back to the halt.
func test_non_stop_train_through_a_crossing_station():
	var w := _world("08:00")
	var t := Trial.service(w, "N1", "vb8", [["SRR", -1], ["VPZ", 1], ["NIL", 1]], "08:00", 60.0, false)
	if t == null: return "not bookable"
	var r = _run(w, 1.6)
	if r is String: return r
	if "N1" not in r.finished: return "N1 did not finish: %s" % w.dispatch_notices.get("N1", t.status)
	return true

## A rake turns round at a terminus and works back (docs/reversing.md): a
## reversing call at Guruvayur.
func test_rake_turns_round_at_guruvayur():
	var w := _world("08:00")
	var t := Trial.service(w, "G1", "vb8", [["TCR", -1], ["PNQ", -1], ["AMLR", 1], ["GUV", 1, "R"], ["AMLR", -1], ["PNQ", 1], ["TCR", 1]], "08:00", 60.0, false)
	if t == null: return "not bookable"
	var r = _run(w, 1.5)
	if r is String: return r
	if "G1" not in r.finished: return "G1 did not finish: %s" % t.status
	var rows := Trial.reversal_audit(w)
	if rows.size() != 1 or not rows[0].ok: return "reversal %s" % [rows]
	return true

## A full-length express (LHB, 548 m) leaves Ernakulam Jn over the single leg into
## D cabin, whose roads have 516 m between both ways' signals but 732 m towards
## each way's own (berth_clearance.room_toward): it was never admitted (5 Dec 2026,
## the new day's first trial: every via-Kottayam express from Ernakulam stood).
func test_full_length_express_over_the_leg_into_d_cabin():
	var w := _world("01:00")
	var room: float = preload("res://sim/berth_clearance.gd").room_toward(w, "ERSD_P1", 1)
	if preload("res://sim/berth_clearance.gd").capacity(w, "ERSD_P1", false) >= 548.0 or room < 548.0: return "D cabin's roads changed: rework this test (room %.0f)" % room
	var t := Trial.service(w, "X1", "lhb", [["ERS", -1], ["TRTR", 1], ["KTYM", 1]], "01:00", 60.0, false)
	if t == null: return "not bookable"
	var r = _run(w, 1.5)
	if r is String: return r
	if "X1" not in r.finished: return "X1 did not reach Kottayam: %s" % w.dispatch_notices.get("X1", w.trains["X1"].status)
	return true

## The coast's own single lines south of Ernakulam keep their rules on the
## railway of several lines (dispatch_planner.old_coast_section); the new single
## lines and Shoranur's legs take the several-lines rules.
func test_coast_single_lines_keep_their_rules():
	var w := _world("08:00")
	var sections := {}
	for e: String in w.single_line_sections: sections[w.single_line_sections[e]] = true
	for name in ["ERS_single", "TVC_single"]:
		if not sections.has(name): return "no section " + name
		if not Planner.old_coast_section(w, name): return name + " should keep the coast's rules"
	for name in ["ERS_ERSD_single", "SRR_single", "SRR_VDKS_single"]:
		if sections.has(name) and Planner.old_coast_section(w, name): return name + " should take the several-lines rules"
	if not Planner.old_coast_station(preload("res://sim/line_frames.gd").by_code(w, "KZK")): return "Kazhakuttam is a coast station"
	if Planner.old_coast_station(preload("res://sim/line_frames.gd").by_code(w, "TRTR")): return "Tripunithura is on the Kottayam line"
	return true

## Steps the railway `seconds` on, as Trial.audit does, and keeps each train's
## longest stand outside a booked dwell in `longest` ({id: seconds}).
static func _advance(w: RailWorld, seconds: float, longest: Dictionary, now: Dictionary) -> void:
	w.dispatcher().enabled = true
	var elapsed := 0.0
	while elapsed < seconds:
		w.step(.5)
		elapsed += .5
		for t: Train in w.trains.values():
			if t.lifecycle != "active": continue
			var standing: bool = t.speed < .05 and not t.service_complete and not (t.timetable != null and t.timetable.at_stop and w.clock_seconds() < t.timetable.release_time())
			now[t.id] = float(now.get(t.id, 0.0)) + .5 if standing else 0.0
			longest[t.id] = maxf(float(longest.get(t.id, 0.0)), now[t.id])

## A stand-off on Shoranur's single Thrissur leg (the new day, S017 and V002, 20
## minutes each): a superfast ready at Shoranur gives precedence to a Vande Bharat
## coming off the leg, and the Vande Bharat, reaching B cabin, was held in turn
## for the superfast because that had waited longer. A train that yields is not
## waiting for the line (dispatch_planner._could_take): the Vande Bharat runs in
## at once and the superfast follows.
func test_shoranur_leg_precedence_and_turn_do_not_stand_off():
	var w := _world("08:00")
	# The Vande Bharat reaches B cabin about 21 minutes after leaving Thrissur: the
	# superfast is ready two minutes before, near enough to give it precedence.
	var vb := Trial.service(w, "V1", "vb8", [["TCR", -1], ["SRR", -1]], "08:01", 60.0, false)
	var sf := Trial.service(w, "S1", "lhb", [["SRR", 1], ["TCR", 1]], "08:20", 60.0, false)
	if vb == null or sf == null: return "not bookable"
	vb.dispatch_priority = 95
	sf.dispatch_priority = 75
	var longest := {}
	var now := {}
	var yielded := false
	for _i in 3600:
		_advance(w, 1.0, longest, now)
		if not w.events.is_empty(): return "events: %s" % [w.events.slice(0, 2)]
		if str(w.dispatcher().states.get("S1", {}).get("reason", "")).contains("has precedence through SRR_single"): yielded = true
		if vb.service_complete and sf.service_complete: break
	if not yielded: return "the superfast never gave precedence: rework this test"
	if not vb.service_complete or not sf.service_complete: return "not finished: V1 %s, S1 %s" % [w.dispatch_notices.get("V1", vb.status), w.dispatch_notices.get("S1", sf.status)]
	if float(longest.get("V1", 0.0)) > 60.0: return "the Vande Bharat stood %.0f s" % longest["V1"]
	if float(longest.get("S1", 0.0)) > 420.0: return "the superfast stood %.0f s" % longest["S1"]
	return true

## A stand-off on Ernakulam's Kottayam leg (the new day's first trials, M062 with
## M077, S045 and L093, 30 minutes): a full-length express at D cabin has no
## platform at Ernakulam Jn while a starter for Kottayam stands on the only free
## one long enough, and the starter was held in turn for the express because that
## had waited longer (shorter roads were free: room for "another" train, not for
## this one). A train with no road at the far end is not waiting for the line: the
## starter leaves at its time and the express takes its platform. (On the mapped
## north throat: the other three long roads are taken, platforms 5 and 6 are free.)
func test_ernakulam_leg_starter_is_not_held_for_a_train_it_blocks():
	var w := _world("08:00")
	var Berth := preload("res://sim/berth_clearance.gd")
	# The leg reaches every road since the mapped north throat (docs/ernakulam-junction.md,
	# "The north throat rebuilt"): ERS_P1, P2, P4 and P5 (platforms 1 to 4) hold 548 m,
	# ERS_P6 and P7 (platforms 5 and 6) do not; ERS_P3 is the through line, no platform.
	for road in ["ERS_P6", "ERS_P7"]:
		if Berth.capacity(w, road) >= 548.0: return "Ernakulam Jn's roads changed: rework this test"
	for road in ["ERS_P1", "ERS_P2", "ERS_P4", "ERS_P5"]:
		if Berth.capacity(w, road) < 548.0: return "Ernakulam Jn's roads changed: rework this test"
	# Platforms 1, 3 and 4 hold trains that leave much later, platform 2 the starter.
	for n in [1, 3, 4]:
		if Trial.service(w, "PK%d" % n, "memu3", [["ERS", -1, "", [n]], ["ERN", -1]], "11:00", 60.0, false) == null: return "PK%d not bookable" % n
	var out := Trial.service(w, "OUT", "memu3", [["ERS", -1, "", [2]], ["TRTR", 1], ["KTYM", 1]], "08:14", 60.0, false)
	var into := Trial.service(w, "IN", "lhb", [["TRTR", -1], ["ERS", 1]], "08:00", 60.0, false)
	if out == null or into == null: return "not bookable"
	var longest := {}
	var now := {}
	_advance(w, 13.5 * 60.0, longest, now)
	if not w.events.is_empty(): return "events: %s" % [w.events.slice(0, 2)]
	if into.service_complete or float(now.get("IN", 0.0)) < 60.0: return "the express is not waiting for a platform: rework this test (%s)" % w.dispatch_notices.get("IN", into.status)
	_advance(w, 12.0 * 60.0, longest, now)
	if not w.events.is_empty(): return "events: %s" % [w.events.slice(0, 2)]
	if float(longest.get("OUT", 0.0)) > 150.0: return "the starter stood %.0f s: %s" % [longest["OUT"], w.dispatch_notices.get("OUT", out.status)]
	if not into.service_complete: return "the express did not reach Ernakulam Jn: %s" % w.dispatch_notices.get("IN", into.status)
	return true

## Depot roads (the new day, 6 Dec 2026). Empty rakes coming out of a depot are
## decided in the order of their trains' booked departures, and a rake still short
## of its platform at the booked departure takes its train's own place in the
## order of service (dispatch_engine._rake_priority). By id, as it was, the rake
## of M092 stood 52 minutes in Thiruvananthapuram Central's south depot while
## three rakes that came out after it went first.
func test_rakes_out_of_a_depot_are_served_in_departure_order():
	var w := _world("08:00")
	var engine = w.dispatcher()
	var rakes := []
	for row in [["Z1", 600.0, 30], ["A1", 1200.0, 55], ["M1", -60.0, 55]]:
		var t := Trial.service(w, row[0], "icf", [["TVC", -1], ["QLN", -1]], "08:00", 60.0, true)
		if t == null: return "%s not bookable" % row[0]
		t.timetable.departure = w.clock_seconds() + float(row[1])
		t.depot = {phase = "positioning", priority = int(row[2])}
		t.dispatch_priority = 15
		rakes.append(t)
	var soon: float = engine._rake_priority(w, rakes[0], 19.0)
	var later: float = engine._rake_priority(w, rakes[1], 19.0)
	var late: float = engine._rake_priority(w, rakes[2], 19.0)
	if not (soon > later): return "the rake due first is not first: %.3f against %.3f" % [soon, later]
	if soon >= 20.0 or later < 19.0: return "a rake not yet due left the empty-stock category: %.3f, %.3f" % [soon, later]
	if late < 55.0: return "a rake past its train's departure is not in the train's place: %.3f" % late
	return true

## A rake that has ended at Ernakulam Jn on a platform a train about to start
## needs runs on to the stabling road ahead instead of changing ends at the
## platform for the yard behind it (depot_workings._platform_wanted). An express
## from the north ends on platform 3; a full-length express for Kottayam is due
## out 16 minutes later and platforms 1, 2 and 4, the other roads that take it
## since the mapped north throat (docs/ernakulam-junction.md), are occupied.
## Without the starter the rake goes to the yard as before.
func test_rake_clears_the_platform_a_starter_needs():
	for with_starter in [true, false]:
		var w := _world("08:00")
		if not w.scenery.get("turn_yards", {}).has("ERS"): return "Ernakulam Jn has no yard to turn to: rework this test"
		for road in ["ERS_P6", "ERS_P7"]:
			if preload("res://sim/berth_clearance.gd").capacity(w, road) >= 548.0: return "Ernakulam Jn's roads changed: rework this test"
		for n in [1, 2, 4]:
			if Trial.service(w, "PK%d" % n, "memu3", [["ERS", -1, "", [n]], ["ERN", -1]], "11:00", 60.0, false) == null: return "PK%d not bookable" % n
		var into := Trial.service(w, "IN", "lhb", [["ERN", 1], ["ERS", 1, "", [3]]], "08:00", 60.0, false)
		if into == null: return "IN not bookable"
		var out: Train = null
		if with_starter:
			out = Trial.service(w, "OUT", "lhb", [["ERS", -1], ["TRTR", 1], ["KTYM", 1]], "08:22", 60.0, true)
			if out == null: return "OUT not bookable"
		var longest := {}
		var now := {}
		for _i in 30 * 60:
			_advance(w, 1.0, longest, now)
			if not w.events.is_empty(): return "events: %s" % [w.events.slice(0, 2)]
			if into.depot.has("road") and (out == null or out.timetable.actual_departures[0] >= 0.0): break
		if not into.depot.has("road"): return "IN was given no stabling road (%s)" % into.status
		var road: String = str(into.depot.road)
		if with_starter:
			if road in w.scenery.turn_yards["ERS"]: return "IN changed ends for the yard (%s) with a starter waiting for its platform" % road
			if out.timetable.actual_departures[0] < 0.0: return "OUT has not left: %s" % w.dispatch_notices.get("OUT", out.status)
			var late: float = out.timetable.actual_departures[0] - out.timetable.departure
			if late > 180.0: return "OUT left %.0f s late" % late
		# (With the shunting move on, the default since 6 Dec 2026, a hauled rake from the north goes
		# into the coaching yard by the headshunt, docs/yards.md; switched off, to the yard at D.)
		elif road not in w.scenery.turn_yards["ERS"] and not (Kerala.shunt_moves and road.begins_with("ERS_DEPOT_CY_ROAD_")): return "with no starter IN should go to a yard, not %s" % road
	return true

## An empty working gives a single line to the rake of a train that is due, when
## the rake's way out of its depot runs over that line the other way and a
## platform is free for it (dispatch_planner._late_rake_first): Thiruvananthapuram
## Central's south depot comes out over the single line to Nemom.
func test_empty_stock_gives_the_line_to_a_late_trains_rake():
	var w := _world("08:00")
	var planner = w.dispatcher()._planner
	var rake := Trial.service(w, "R1", "icf", [["TVC", -1], ["QLN", -1]], "08:03", 60.0, true)
	if rake == null: return "R1 not bookable"
	# The rake is put on a depot road; no route is set for it (dispatcher off).
	w.dispatcher().enabled = false
	for _i in 4: w.step(.5)
	if rake.depot.get("phase", "") != "positioning" or not w.depots.has(rake.path[0].edge): return "the rake did not come out on a depot road: %s at %s" % [rake.status, rake.path[0].edge]
	var over := {}
	for option in w.route_options(rake.path[0].edge + "-X"):
		for e in option.edges:
			if w.single_line_sections.get(e.edge, "") == "TVC_single": over = e
	if over.is_empty(): return "this depot's way out does not run over the single line: rework this test (%s)" % rake.path[0].edge
	var empty := Train.new("E1", 1)
	var against := {edge = over.edge, dir = -int(over.dir)}
	if planner._late_rake_first(w, empty, "TVC_single", against).is_empty(): return "the empty working was not held for the rake"
	if not planner._late_rake_first(w, empty, "TVC_single", over).is_empty(): return "held for a rake running the same way"
	if not planner._late_rake_first(w, empty, "NEM_single", against).is_empty(): return "held on another single line"
	rake.timetable.departure += 3600.0
	if not planner._late_rake_first(w, empty, "TVC_single", against).is_empty(): return "held for a rake whose train is not yet due"
	return true

## A rake keeps its platform from the rakes of later trains, not from an earlier
## train's (priority_dispatch._highest_platform). Two full-length trains for
## Kottayam are due out of Ernakulam Jn six minutes apart; only platforms 2 and 3
## take them. When the earlier one's platform is taken by another train its rake
## takes the platform the later one's rake came out for.
func test_a_rake_takes_the_platform_of_a_later_trains_rake():
	var w := _world("08:00")
	var Policy := preload("res://sim/priority_dispatch.gd")
	var first := Trial.service(w, "A1", "lhb", [["ERS", -1], ["TRTR", 1], ["KTYM", 1]], "08:06", 60.0, true)
	var second := Trial.service(w, "B1", "lhb", [["ERS", -1], ["TRTR", 1], ["KTYM", 1]], "08:12", 60.0, true)
	if first == null or second == null: return "not bookable"
	# Both rakes are put on depot roads; no route is set (dispatcher off).
	w.dispatcher().enabled = false
	for _i in 6: w.step(.5)
	for t: Train in [first, second]:
		if t.depot.get("phase", "") != "positioning" or not w.depots.has(t.path[0].edge): return "%s's rake did not come out on a depot road: %s" % [t.id, t.status]
	var a_road: String = first.timetable.stops[0].block
	var b_road: String = second.timetable.stops[0].block
	if a_road == b_road: return "both rakes came out for %s: rework this test" % a_road
	var exit_b: String = second.path[0].edge + "-X"
	var later: Dictionary = Policy.choose_platform(w, second, w.route_options(exit_b), second.timetable.stop_ahead(), exit_b)
	if not later.is_empty() and later.option.edges[-1].edge == a_road: return "the later train's rake took the earlier one's platform"
	# Another train takes the earlier one's platform.
	var st: Dictionary = preload("res://sim/line_frames.gd").by_code(w, "ERS")
	var number: int = int(st.platform_details[a_road].get("platform_numbers", [int(a_road.get_slice("_P", 1))])[0])
	if Trial.service(w, "PK", "memu3", [["ERS", -1, "", [number]], ["ERN", -1]], "11:00", 60.0, false) == null: return "PK not bookable"
	w.step(.5)
	var exit_a: String = first.path[0].edge + "-X"
	var pick: Dictionary = Policy.choose_platform(w, first, w.route_options(exit_a), first.timetable.stop_ahead(), exit_a)
	if pick.is_empty(): return "the earlier train's rake has no platform while %s is free" % b_road
	if pick.option.edges[-1].edge != b_road: return "the earlier train's rake was given %s, not %s" % [pick.option.edges[-1].edge, b_road]
	return true

## No overtake hold for a train that leaves by another way
## (priority_dispatch._ways_part): at Ernakulam Jn a train for Kottayam goes out
## over the D cabin leg and one for Thrissur by the main line, both the same way
## out of the station.
func test_no_overtake_between_trains_that_leave_by_different_ways():
	var w := _world("08:00")
	var Policy := preload("res://sim/priority_dispatch.gd")
	var st: Dictionary = preload("res://sim/line_frames.gd").by_code(w, "ERS")
	var leg := Trial.service(w, "K1X", "memu3", [["ERS", -1, "", [2]], ["TRTR", 1], ["KTYM", 1]], "08:10", 60.0, false)
	var north := Trial.service(w, "N1X", "vb8", [["ERS", -1, "", [3]], ["ERN", -1], ["TCR", -1]], "08:10", 60.0, false)
	var north2 := Trial.service(w, "N2X", "memu3", [["ERS", -1, "", [4]], ["ERN", -1], ["TCR", -1]], "08:10", 60.0, false)
	if leg == null or north == null or north2 == null: return "not bookable"
	if not Policy._ways_part(w, leg, north, st): return "a Kottayam train and a Thrissur train should part at Ernakulam Jn"
	if Policy._ways_part(w, north2, north, st): return "two Thrissur trains leave the same way"
	_switches([])
	var today := Kerala.build(false)
	if Policy._ways_part(today, leg, north, preload("res://sim/line_frames.gd").by_code(today, "ERS")): return "today's railway has no such rule"
	return true

## A train off the Shoranur chord runs straight through Vallathol Nagar on its own
## (Down) road. Its road there is chosen while it is still on the Palakkad line,
## where it runs the other way on that line's axis: judged by that direction the
## Up road looked like its own side, and it crossed over and back at 30 km/h
## (V016 in the installed day). priority_dispatch.choose_platform judges the
## side by the direction on the road itself.
func test_train_off_the_chord_keeps_its_own_road_through_vallathol_nagar():
	var w := _world("08:00")
	var t := Trial.service(w, "X1", "vb8", [["PGT", -1], ["TCR", 1]], "08:00", 60.0, false)
	if t == null: return "not bookable"
	w.dispatcher().enabled = true
	var roads := {}
	for _i in 2 * 3600:
		w.step(.5)
		if not w.events.is_empty(): return "events: %s" % [w.events.slice(0, 2)]
		for p in t.path:
			if str(p.edge).begins_with("VTK_"): roads[p.edge] = true
		if t.service_complete: break
	if not t.service_complete: return "X1 did not reach Thrissur: %s" % w.dispatch_notices.get("X1", t.status)
	if not roads.has("VTK_P1"): return "X1 did not run through VTK_P1: %s" % [roads.keys()]
	for road: String in roads:
		if road.contains("XOVER") or road == "VTK_P2": return "X1 ran over %s" % road
	return true
