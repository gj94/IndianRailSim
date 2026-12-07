extends RefCounted
## Dispatcher faults at the south end of the coast (docs/new-line-dispatch.md,
## "The south end of the coast", 7 December 2026): Thiruvananthapuram Central's
## south depot behind the single line to Nemom, the stand-off between
## Thiruvananthapuram South (Nemom) and Balaramapuram, and Murukkampuzha's two
## platform roads. The default railway (every line on), as the day runs.
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const Trial := preload("res://sim/trial_services.gd")
const Policy := preload("res://sim/priority_dispatch.gd")

static func _world(clock: String) -> RailWorld:
	Kerala.palakkad_line = true; Kerala.nilambur_line = true; Kerala.shoranur_chord = true
	Kerala.guruvayur_line = true; Kerala.ernakulam_chord = true
	var w := Kerala.build(false)
	Kerala.palakkad_line = false; Kerala.nilambur_line = false; Kerala.shoranur_chord = false
	Kerala.guruvayur_line = false; Kerala.ernakulam_chord = false
	w.clock_start = (float(clock.get_slice(":", 0)) * 60.0 + float(clock.get_slice(":", 1))) * 60.0
	return w

## Steps on `seconds` and keeps each train's longest stand outside a booked dwell.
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

## Thiruvananthapuram Central's south depot comes out over the first stretch of the
## single line to Nemom, inside the station's limits. A rake's move to its platform
## is a move inside the station: the line's direction lock, set by a train running
## the other way out to Nemom, does not keep it in the depot
## (RailWorld._station_move). Five locals leave for Nemom six minutes apart (each
## about six minutes on the line) while the rake of a train due out northwards at
## 08:12 comes out (at 07:52); before, it stood in the depot for each of them.
func test_depot_rake_is_not_held_by_the_single_lines_direction():
	var w := _world("07:40")
	var rake := Trial.service(w, "R1", "icf", [["TVC", -1], ["QLN", -1]], "08:12", 60.0, true)
	if rake == null: return "R1 not bookable"
	var locals := []
	for k in 5:
		var t := Trial.service(w, "D%d" % (k + 1), "memu3", [["TVC", 1], ["NEM", 1], ["BRAM", 1]], "%02d:%02d" % [7 + (41 + 6 * k) / 60, (41 + 6 * k) % 60], 60.0, true)
		if t == null: return "D%d not bookable" % (k + 1)
		locals.append(t)
	var longest := {}
	var now := {}
	var checked := false
	var out_at := -1.0
	var in_at := -1.0
	for _i in 45 * 60:
		_advance(w, 1.0, longest, now)
		if not w.events.is_empty(): return "events: %s" % [w.events.slice(0, 2)]
		if out_at < 0.0 and rake.depot.get("phase", "") == "positioning": out_at = w.clock_seconds()
		if in_at < 0.0 and rake.timetable.at_stop: in_at = w.clock_seconds()
		# While a local runs to Nemom, the rake's way to a platform is not refused for it.
		var on_line: bool = locals.any(func(t: Train): return t.lifecycle == "active" and t.path.any(func(p): return w.single_line_sections.get(p.edge, "") == "TVC_single" and not w.depots.has(p.edge) and not str(p.edge).begins_with("TVC_DEPOT")))
		if not checked and on_line and rake.depot.get("phase", "") == "positioning" and w.depots.has(rake.path[0].edge) and w.signals[rake.path[0].edge + "-X"].route.is_empty():
			for option in w.route_options(rake.path[0].edge + "-X"):
				var reason: String = w.route_reason(rake.path[0].edge + "-X", option.destination)
				if reason.contains("locked for opposing traffic"): return "the rake's way to %s is refused by the line's direction: %s" % [option.destination, reason]
			checked = true
		if rake.timetable.actual_departures[0] >= 0.0: break
	if not checked: return "the rake was not in the depot while a local ran to Nemom: rework this test"
	if in_at < 0.0: return "R1's rake did not reach its platform: %s" % w.dispatch_notices.get("R1", rake.status)
	if in_at - out_at > 480.0: return "R1's rake took %.0f s from the depot to its platform" % (in_at - out_at)
	if rake.timetable.actual_departures[0] < 0.0: return "R1 has not left: %s" % w.dispatch_notices.get("R1", rake.status)
	var late: float = rake.timetable.actual_departures[0] - rake.timetable.departure
	if late > 90.0: return "R1 left %.0f s late" % late
	return true

## Murukkampuzha has two platform roads, one each way, and a faceless loop on the
## Up side. A northbound local overtaken there stood on road 1, the southbound main
## (priority_dispatch._refuge_wanted). With a southbound train due before the
## express is through, the local keeps its own road and the express takes the loop;
## the southbound train runs through on its own road. With none due the local still
## stands aside on road 1 for the express.
func test_overtaken_train_keeps_off_the_other_lines_road_while_its_trains_are_due():
	for with_south in [true, false]:
		var w := _world("07:59")
		var local := Trial.service(w, "LOC", "memu3", [["KZK", -1], ["KXP", -1], ["MQU", -1], ["PGZ", -1], ["CRY", -1], ["KVU", -1]], "08:00", 60.0, false)
		var express := Trial.service(w, "EXP", "vb8", [["TVC", -1], ["KVU", -1]], "07:58", 100.0, false)
		if local == null or express == null: return "not bookable"
		local.dispatch_priority = 30
		express.dispatch_priority = 95
		var south: Train = null
		if with_south:
			south = Trial.service(w, "SOU", "memu3", [["KVU", 1], ["CRY", 1], ["PGZ", 1], ["MQU", 1], ["KXP", 1], ["KZK", 1]], "08:04", 60.0, false)
			if south == null: return "SOU not bookable"
			south.dispatch_priority = 30
		var roads := {}
		var held := false
		var longest := {}
		var now := {}
		for _i in 50 * 60:
			_advance(w, 1.0, longest, now)
			if not w.events.is_empty(): return "events: %s" % [w.events.slice(0, 2)]
			for t: Train in w.trains.values():
				if t.lifecycle == "active" and str(t.path[0].edge).begins_with("MQU_P"): roads[t.id + "@" + t.path[0].edge] = true
			if w.dispatch_holds.get("LOC", {}).get("station", "") == "MQU": held = true
			if local.service_complete and express.service_complete and (south == null or south.service_complete): break
		if not local.service_complete or not express.service_complete or (south != null and not south.service_complete): return "not finished (%s)" % [roads]
		if with_south:
			if roads.has("LOC@MQU_P1"): return "the local stood on the southbound road with a southbound train due: %s" % [roads]
			if not roads.has("SOU@MQU_P1"): return "the southbound train did not run through on its own road: %s" % [roads]
			if float(longest.get("SOU", 0.0)) > 60.0: return "the southbound train stood %.0f s" % longest["SOU"]
		else:
			if not held or not roads.has("LOC@MQU_P1"): return "with no southbound train due the local should stand aside on road 1 for the express: rework this test (%s)" % [roads]
	return true
## Puts t standing on `edge` at call `index` (or, with `s`, out on the line short of it).
static func _put(w: RailWorld, t: Train, edge: String, dir: int, index: int, at_stop: bool, s: float = -1.0) -> void:
	if s < 0.0: s = preload("res://sim/berth_clearance.gd").marker(w, t, edge, dir)
	w.place_train(t, edge, s, dir)
	t.timetable.index = index
	t.timetable.at_stop = at_stop
	t.lifecycle = "active"
	t.speed = 0.0

## Thiruvananthapuram South (Nemom) and Balaramapuram, two roads each between
## single lines (the retiming pass's trials t1-t3 at 14:13; M020 38.7 min on the
## delayed day): two northbound trains stand at Balaramapuram, a southbound one at
## Nemom waiting for Balaramapuram, and a Vande Bharat stands at Nemom's home. The
## Vande Bharat was held "to preserve a crossing platform for opposing services at
## Balaramapuram" and the two there because "the remaining platforms are reserved
## for approaching services", the Vande Bharat's: each for the other. A train held
## at the home for the very trains that would take that road is not counted
## against them (dispatch_planner._waits_for_us): one of them comes up to Nemom,
## the train there goes on to Balaramapuram, and the Vande Bharat follows.
func test_nemom_and_balaramapuram_do_not_stand_off():
	var w := _world("08:00")
	var n1 := Trial.service(w, "N1", "vb8", [["NYY", -1], ["BRAM", -1], ["NEM", -1], ["TVC", -1]], "07:40", 60.0, false)
	var n2 := Trial.service(w, "N2", "memu3", [["NYY", -1], ["BRAM", -1], ["NEM", -1], ["TVC", -1]], "07:40", 60.0, false)
	var s1 := Trial.service(w, "S1", "memu3", [["TVC", 1], ["NEM", 1], ["BRAM", 1], ["NYY", 1]], "07:40", 60.0, false)
	var s2 := Trial.service(w, "S2", "vb8", [["TVC", 1], ["NYY", 1]], "07:45", 60.0, false)
	if n1 == null or n2 == null or s1 == null or s2 == null: return "not bookable"
	n1.dispatch_priority = 95; s2.dispatch_priority = 95; n2.dispatch_priority = 30; s1.dispatch_priority = 30
	var home: Dictionary = w.signals.get("TVC_NEM_M5-SH", {})
	if home.is_empty() or str(n1.timetable.stops[1].block) != "BRAM_P1": return "the stations changed: rework this test"
	_put(w, n1, "BRAM_P1", -1, 1, true)
	n2.timetable.stops[1].block = "BRAM_P2"
	_put(w, n2, "BRAM_P2", -1, 1, true)
	_put(w, s1, str(s1.timetable.stops[1].block), 1, 1, true)
	_put(w, s2, str(home.edge), 1, 1, false, float(home.s) - 30.0)
	w.step(.5)
	var planner = w.dispatcher()._planner
	var refused := 0
	for t: Train in [n1, n2]:
		var ns: Dictionary = w.next_signal(t)
		for o in w.route_options(ns.id):
			if not planner.admission_reason(w, t, o).is_empty(): refused += 1
	if refused == 2: return "both trains at Balaramapuram are kept from Nemom's last road while the Vande Bharat waits for them"
	var longest := {}
	var now := {}
	_advance(w, 30.0 * 60.0, longest, now)
	if not w.events.is_empty(): return "events: %s" % [w.events.slice(0, 2)]
	for t: Train in [n1, n2, s1, s2]:
		if float(longest.get(t.id, 0.0)) > 15.0 * 60.0: return "%s stood %.0f s: %s" % [t.id, longest[t.id], w.dispatch_notices.get(t.id, t.status)]
	if str(s2.path[0].edge).begins_with("TVC_NEM"): return "the Vande Bharat is still outside Nemom: %s" % w.dispatch_notices.get("S2", s2.status)
	return true
## A station move never turns the single line round under a train already out on it
## (RailWorld._without_station_moves): the state of the normal day's protection stop
## at 15:11 (7 Dec 2026). A local runs out towards Nemom on the line's second block
## while the rake of a northbound train comes out of the south depot over the line's
## first stretch, the depot's access. Counted as the line's direction, the rake's
## move had automatic block control put the signal in front of the local back to
## danger (L071 at TVC_NEM_M3-SA; on the delayed day L002 at TVC_NEM_M2-NA behind an
## ended local going into the depot).
func test_a_depot_move_does_not_turn_the_line_round_under_a_train():
	var w := _world("15:00")
	var out := Trial.service(w, "L1", "memu3", [["TVC", 1], ["NEM", 1], ["BRAM", 1]], "14:55", 60.0, false)
	var rake := Trial.service(w, "R1", "icf", [["TVC", -1], ["QLN", -1]], "15:25", 60.0, false)
	if out == null or rake == null: return "not bookable"
	for e in ["TVC_NEM_M2", "TVC_DEPOT_RM_ACCESS", "TVC_DEPOT_RM_ROAD1"]:
		if not w.graph.edges.has(e): return "the depot or the line changed: rework this test (%s)" % e
	_put(w, out, "TVC_NEM_M2", 1, 1, false, 100.0)
	out.speed = 16.0
	# The rake on the access, coming out: its route from the depot road to platform 5.
	w.place_train(rake, "TVC_DEPOT_RM_ACCESS", 60.0, -1)
	rake.timetable.index = 0
	rake.timetable.at_stop = false
	rake.lifecycle = "active"
	rake.speed = 4.0
	rake.depot = {phase = "positioning", road = "TVC_DEPOT_RM_ROAD1", booked = "TVC_P3", booked_s = 0.0, priority = 55, since = w.clock_seconds()}
	rake.dispatch_priority = 15
	rake.timetable.stops[0].block = "TVC_P5"
	var locks: Dictionary = w.single_line_directions()
	if int(locks.get("TVC_single", 0)) != 1: return "the line is locked %s under the local running out on it" % locks.get("TVC_single", "none")
	var longest := {}
	var now := {}
	_advance(w, 120.0, longest, now)
	if not w.events.is_empty(): return "events: %s" % [w.events.slice(0, 2)]
	# The delayed day's stop at 17:29: a local arriving from Nemom on the line's third
	# block while one that has ended at the Central runs into the depot over the access
	# (its passenger calls kept in completed_timetable, its depot working in timetable).
	var v := _world("17:25")
	var up := Trial.service(v, "UP", "memu3", [["NEM", -1], ["TVC", -1]], "17:15", 60.0, false)
	var ended := Trial.service(v, "EN", "memu3", [["NEM", -1], ["TVC", -1]], "16:50", 60.0, false)
	var working := Trial.service(v, "EW", "memu3", [["TVC", 1], ["NEM", 1]], "17:25", 60.0, false)
	if up == null or ended == null or working == null: return "not bookable"
	_put(v, up, "TVC_NEM_M2", -1, 1, false, 300.0)
	up.speed = 13.0
	v.place_train(ended, "TVC_DEPOT_RM_ACCESS", 60.0, 1)
	ended.lifecycle = "active"
	ended.speed = 8.0
	ended.completed_timetable = ended.timetable
	ended.timetable = working.timetable
	v.trains.erase("EW")
	ended.depot = {phase = "working", road = "TVC_DEPOT_RM_ROAD1", name = "south M1"}
	if not v._in_station_move(ended): return "an ended train going into its station's depot is not a station move"
	var lock := int(v.single_line_directions().get("TVC_single", 0))
	if lock != -1: return "the line is locked %d under the local arriving from Nemom" % lock
	return true

## The case the direction lock was there for, now that a station move neither obeys
## nor sets it: an ended train going from a platform into the south depot runs out
## over the access towards Nemom, facing a train arriving from Nemom. What protects
## each order is the interlocking of the access itself: the home signal's route into
## the station (TVC_NEM_M0-NH to a platform) and the depot move's route both lock
## TVC_DEPOT_RM_ACCESS and TVC_RLEAD_U, so neither can be set while the other is set
## (route conflict) or while a train stands on them (occupancy); the home stays at
## danger, and a train out on the line stops at it on its braking curve. Native core.
static func _arriving(w: RailWorld, s: float, speed: float) -> Train:
	var t := Trial.service(w, "UP", "memu3", [["NEM", -1], ["TVC", -1]], "15:20", 60.0, false)
	_put(w, t, "TVC_NEM_M3", -1, 1, false, s)
	t.speed = speed
	return t

## (1) The arriving train's route into the station is set: the depot move is refused
## (route conflict), and its train waits on its platform; the arrival runs in.
func test_depot_move_is_refused_while_an_arrival_from_nemom_has_its_route():
	var w := _world("15:30")
	w.dispatcher().enabled = false
	var up := _arriving(w, 300.0, 15.0)
	w.step(.5)
	var home := w.set_route("TVC_NEM_M0-NH", "TVC-N2")
	if not home.ok: return "the home route was refused: %s" % home.reason
	var reason: String = w.route_reason("TVC-S1", "BUFFER:TVC_DEPOT_RM_B1")
	if not reason.begins_with("Conflicts with route from TVC_NEM_M0-NH"): return "the depot move was not refused for the arrival's route: '%s'" % reason
	for _i in 240:
		w.step(.5)
		if not w.events.is_empty(): return "events: %s" % [w.events.slice(0, 2)]
	if not str(up.path[0].edge).begins_with("TVC_"): return "the arrival did not run in: %s" % up.path[0].edge
	return true

## (2) The depot move is set (and its train on the access) first: the home cannot be
## cleared (route conflict, then occupancy) and stays at danger; a train arriving
## from Nemom at line speed stops at it with no protection stop, the line staying
## locked its way (a departure for Nemom is still refused).
func test_arrival_from_nemom_stops_at_the_home_while_a_depot_move_runs_out():
	var w := _world("15:30")
	w.dispatcher().enabled = false
	var up := _arriving(w, 900.0, 20.0)
	var into := w.set_route("TVC-S1", "BUFFER:TVC_DEPOT_RM_B1")
	if not into.ok: return "the depot move was refused: %s" % into.reason
	w.step(.5)
	if int(w.single_line_directions().get("TVC_single", 0)) != -1: return "the depot move turned the line round under the arrival"
	var reason: String = w.route_reason("TVC_NEM_M0-NH", "TVC-N2")
	if not reason.begins_with("Conflicts with route from TVC-S1"): return "the home route was not refused for the depot move: '%s'" % reason
	# A train running out of the station the other way is still refused by the line.
	if not w.route_reason("TVC-S3", "TVC_NEM_M0-SA").contains("locked for opposing traffic"): return "a departure for Nemom was not refused while the arrival is on the line: %s" % w.route_reason("TVC-S3", "TVC_NEM_M0-SA")
	var stopped := false
	for _i in 600:
		w.step(.5)
		if not w.events.is_empty(): return "events: %s" % [w.events.slice(0, 2)]
		if up.speed < .05 and str(up.path[0].edge) == "TVC_NEM_M0": stopped = true; break
	if not stopped: return "the arrival did not stop at the home: on %s at %.1f m/s" % [up.path[0].edge, up.speed]
	return true

## (3) A rake coming out of the depot ahead of a train arriving from Nemom is a move
## the same way: its route locks the access and the station's roads (route
## conflict), and as it runs on, the blocks it is on (occupancy) keep the home at
## danger until it is clear.
func test_rake_out_ahead_of_an_arrival_is_protected_by_its_route_and_occupancy():
	var w := _world("15:30")
	w.dispatcher().enabled = false
	var up := _arriving(w, 900.0, 20.0)
	var out := w.set_route("TVC_DEPOT_RM_ROAD1-X", "TVC-N2")
	if not out.ok: return "the rake's route was refused: %s" % out.reason
	w.step(.5)
	var reason: String = w.route_reason("TVC_NEM_M0-NH", "TVC-N2")
	if reason.is_empty(): return "the home could be set into the rake's route"
	for _i in 600:
		w.step(.5)
		if not w.events.is_empty(): return "events: %s" % [w.events.slice(0, 2)]
	if up.speed > .05 or str(up.path[0].edge) != "TVC_NEM_M0": return "the arrival did not stop at the home: %s %.1f" % [up.path[0].edge, up.speed]
	return true

## The automatic signal kept clear for the train that has it next (RailWorld
## _update_automatic_blocks) hides no conflict: its route still locks the block
## beyond it, so a route over that block is refused in the first place.
func test_an_automatic_signal_kept_for_a_train_still_locks_its_block():
	var w := _world("15:30")
	w.dispatcher().enabled = false
	var up := _arriving(w, 900.0, 20.0)
	for _i in 4: w.step(.5)
	var ahead: Dictionary = w.next_signal(up)
	var sig: Dictionary = w.signals.get(str(ahead.get("id", "")), {})
	if sig.is_empty() or not w.is_automatic(sig.id) or sig.route.is_empty(): return "the arrival's next signal is not a set automatic signal: rework this test (%s)" % ahead
	if not w._approached_automatics().has(sig.id): return "the arrival's next signal is not kept for it"
	# Any other route over the block it protects is refused by its claim.
	var block: String = sig.route[0].edge
	for sid: String in w.signals:
		if sid == sig.id: continue
		for option in w.route_options(sid):
			if option.edges.any(func(e): return e.edge == block):
				var r: String = w.route_reason(sid, option.destination)
				if r.is_empty(): return "%s could be set over %s, the block %s keeps for the arrival" % [sid, block, sig.id]
	return true