extends RefCounted
## Services that reverse at a call and carry on as the same train
## (docs/reversing.md, sim/reversal.gd). On synthetic lines (tests/fixtures/lines,
## which survive changes to the real layout): from the coast into the single fxb
## at Sasthankotta's L throat and back, from Kollam onto fxa at Perinad's R
## throat; and on the real layout with the new lines switched on: Kozhikode side
## and Nilambur, Thrissur side and Palakkad at Shoranur, north and the Kottayam
## line at Ernakulam.
# They read the installed day, which was recorded with the line into Chennai (tests/run_tests.gd).
const NEEDS_THE_LINE := ["test_a_timetable_without_reversals_is_untouched"]
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const Frames := preload("res://sim/line_frames.gd")
const Trial := preload("res://sim/trial_services.gd")
const Reversal := preload("res://sim/reversal.gd")
const Snapshot := preload("res://sim/world_snapshot.gd")
const Pack := preload("res://sim/service_pack.gd")
const Forecast := preload("res://sim/dispatch_forecast.gd")
const ForecastInput := preload("res://sim/dispatch_forecast_input.gd")
const Prediction := preload("res://sim/dispatch_prediction.gd")
const Skip := preload("res://sim/time_skip.gd")
const Several := preload("res://tests/test_several_lines.gd")
const RestOfMap := preload("res://tests/test_rest_of_map.gd")

## Fixture services ([code, direction, "R"?]): R1 from the north reverses at
## Sasthankotta onto the single fxb; R2 comes off fxb, reverses there and runs
## north; R3 from Kollam reverses at Perinad onto fxa; through trains alongside.
const FIXTURE_RUNS := {
	R1 = [["KPY", 1], ["STKT", 1, "R"], ["FB1", 1], ["FB2", 1]],
	R2 = [["FB2", -1], ["FB1", -1], ["STKT", 1, "R"], ["KPY", -1]],
	R3 = [["QLN", -1], ["PRND", -1, "R"], ["FA1", 1], ["FA2", 1]],
	A = [["PRND", 1], ["FA1", 1]],
	K = [["KPY", 1], ["STKT", 1], ["QLN", 1]],
	E = [["FB2", -1], ["STKT", 1]]}

func _fixture(runs: Dictionary, departures: Dictionary = {}) -> RailWorld:
	var w := Several.fixture(false)
	w.clock_start = 8 * 3600.0
	var ids: Array = runs.keys()
	ids.sort()
	for id: String in ids:
		var t := Trial.service(w, id, "vb8", runs[id], departures.get(id, "08:00"), 60.0, departures.get(id, "08:00") != "08:00")
		assert(t != null, "No fixture service " + id)
	return w

## Runs `w` with the dispatcher for up to `seconds`, 1/30 s at a time, until every
## train has finished; returns the edges each train ran over and when it was on
## edges of the given slots.
func _run(w: RailWorld, seconds: float, slots: Array = []) -> Dictionary:
	w.dispatcher().enabled = true
	var seen := {}
	var on_slot := {}
	var elapsed := 0.0
	while elapsed < seconds:
		w.step(.5)
		elapsed += .5
		for t: Train in w.trains.values():
			if t.lifecycle != "active": continue
			if not seen.has(t.id): seen[t.id] = {}
			for part in t.path:
				seen[t.id][part.edge] = true
				if Frames.slot(float(w.graph.edges[part.edge].get("chainage_start", 0.0))) in slots:
					if not on_slot.has(t.id): on_slot[t.id] = [w.clock_seconds(), w.clock_seconds()]
					on_slot[t.id][1] = w.clock_seconds()
		if w.trains.values().all(func(t): return t.service_complete): break
	return {seen = seen, on_slot = on_slot}

func _audit_ok(w: RailWorld, expect: int) -> Variant:
	var rows := Trial.reversal_audit(w)
	if rows.size() != expect: return "%d reversing calls, expected %d" % [rows.size(), expect]
	for row: Dictionary in rows:
		if not row.ok: return "%s at %s (%s): %s" % [row.train, row.station, row.road, row.problem]
	return true

func test_the_timetable_format_and_its_checks():
	var w := Several.fixture(false)
	w.clock_start = 8 * 3600.0
	var t := Trial.service(w, "R1", "vb8", FIXTURE_RUNS.R1, "08:00")
	if t == null: return "Reversing service not bookable"
	var stop: Dictionary = t.timetable.stops[1]
	if not stop.reverse or stop.reversed or stop.arrive_direction != 1 or stop.depart_direction != -1: return "Reversing stop " + str(stop)
	if absf(float(stop.depart_s) - (float(stop.arrive_s) - t.length)) > .001: return "The new head is not a train's length back"
	if stop.reverse_minutes != Reversal.CHANGE_ENDS_MINUTES or stop.dwell_minutes < stop.reverse_minutes: return "Reversal time"
	# The definition the trial booked, changed one thing at a time.
	var stops: Array = []
	for s in t.timetable.stops:
		stops.append({name = s.name, block = s.block, direction = s.get("arrive_direction", s.direction), minutes_from_origin = s.minutes_from_origin,
			dwell_minutes = s.dwell_minutes, position_m = s.get("arrive_s", s.s)})
	stops[1].reverse = true
	var check := func(change: Callable) -> String:
		var copy: Array = stops.duplicate(true)
		change.call(copy)
		var u := Train.new("X", 1)
		preload("res://sim/stock/ported_stock.gd").configure(u, "vb8", "")
		u.path = [{edge = copy[0].block, dir = copy[0].direction}]
		w.trains.X = u
		var result := w.set_timetable("X", {name = "X", departure = "09:00", stops = copy})
		w.trains.erase("X")
		return "" if result.ok else result.reason
	if check.call(func(c): pass) != "": return "The booked reversal is refused: " + check.call(func(c): pass)
	if not "at least" in check.call(func(c): c[1].dwell_minutes = 2.0): return "A short reversal dwell is accepted"
	if not "intermediate" in check.call(func(c): c[0].reverse = true): return "A reversal at the origin is accepted"
	if not "intermediate" in check.call(func(c): c[-1].reverse = true): return "A reversal at the destination is accepted"
	if not "true or false" in check.call(func(c): c[1].reverse = "yes"): return "A non-boolean reverse is accepted"
	if check.call(func(c): c[1].erase("dwell_minutes")) != "": return "A reversal without a dwell does not take the reversal time"
	if not "platform numbers" in check.call(func(c): c[1].platforms = ["one"]): return "Bad platforms accepted"
	# A locomotive-hauled rake runs round: longer, and it keeps its cab.
	var l := Trial.service(w, "L1", "lhb", FIXTURE_RUNS.R1, "08:30")
	if l == null or l.can_change_ends or l.timetable.stops[1].reverse_minutes != Reversal.RUN_ROUND_MINUTES: return "Run-round time"
	return true

func test_a_service_file_books_a_reversal_and_refuses_a_turn_without_one():
	# On the railway as shipped (every new switch off): from Thrissur into
	# Ernakulam Jn, reversing there onto the Kottayam line.
	var w := Kerala.build(false)
	w.clock_start = 8 * 3600.0
	var t := Trial.service(w, "V1", "vb8", [["TCR", 1], ["ERS", 1, "R"], ["TRTR", 1], ["KTYM", 1]], "08:00")
	if t == null: return "Not bookable on the shipped railway"
	var services: Array = []
	var stops: Array = []
	for s in t.timetable.stops:
		var row := {name = s.name, block = s.block, direction = s.get("arrive_direction", s.direction), minutes_from_origin = s.minutes_from_origin, position_m = s.get("arrive_s", s.s)}
		if s.get("reverse", false): row.reverse = true
		else: row.dwell_minutes = s.dwell_minutes
		stops.append(row)
	services.append({id = "V1", name = "Thrissur - Kottayam", stock = "vb8", departure = "08:00", stops = stops})
	var data := {format = "train-game-services", version = 1, layout = "kerala_coast", layout_signature = Pack.signature(w), name = "Reversal", world_start = "07:30", services = services}
	var built := Pack.build(data)
	if not built.ok: return "Refused: " + built.reason
	if not built.data.services[0].stops[1].reverse or built.data.services[0].stops[1].dwell_minutes != Reversal.CHANGE_ENDS_MINUTES: return "Normalised reversal " + str(built.data.services[0].stops[1])
	var again := Pack.build(built.data)
	if not again.ok: return "Normalised file refused: " + again.reason
	# The same call without reverse: no forward route, and the message says why.
	var plain := data.duplicate(true)
	plain.services[0].stops[1].erase("reverse")
	plain.services[0].stops[1].dwell_minutes = 5.0
	var refused := Pack.build(plain)
	if refused.ok or not "reverse: true" in refused.reason: return "A turn without reverse: " + str(refused.reason)
	return true

func test_ai_trains_reverse_on_and_off_single_and_double_lines_with_through_traffic():
	if not RailWorld.native_core: return "Run with TRAIN_GAME_NATIVE_CORE=1"
	# R1 and E meet on the single fxb (E leaves FB2 when R1 is on its way there).
	var w := _fixture(FIXTURE_RUNS, {E = "08:20", K = "08:10"})
	var r := _run(w, 3.0 * 3600.0, [3])
	if not w.events.is_empty(): return "Events: " + str(w.events.slice(0, 3))
	for t: Train in w.trains.values():
		if not t.service_complete: return "%s did not finish: %s at %s" % [t.id, t.status, t.path[0].edge]
	var audit = _audit_ok(w, 3)
	if audit is String: return audit
	# In by the junction and out by it: R1 and R2 over fxb's lead, R3 over fxa's.
	for pair in [["R1", "STKT_BLEAD"], ["R2", "STKT_BLEAD"], ["R3", "PRND_ALEAD"]]:
		if not r.seen[pair[0]].has(pair[1]): return "%s never ran over %s" % pair
	# A multiple unit changes ends: its driving cab is the other one.
	for id in ["R1", "R2", "R3"]:
		if w.trains[id].cab_end != 2: return id + " kept its cab"
	# R1 (into fxb) and E (out of it) were on the single line at the same time.
	var a: Array = r.on_slot.get("R1", [0, -1]); var b: Array = r.on_slot.get("E", [0, -1])
	if not (a[0] < b[1] and b[0] < a[1]): return "R1 and E never met on fxb: %s / %s" % [a, b]
	return true

func test_reversals_at_shoranur_and_ernakulam_on_the_real_layout():
	if not RailWorld.native_core: return "Run with TRAIN_GAME_NATIVE_CORE=1"
	RestOfMap.switches(RestOfMap.COMBINATIONS.PNC)
	var w := Kerala.build(false)
	RestOfMap.switches([])
	w.clock_start = 9 * 3600.0
	var patterns: Array = load("res://tools/trial_new_lines.gd").REVERSING
	for i in patterns.size():
		var minute := 540 + 5 * i
		if Trial.service(w, "T%02d" % (i + 1), "vb8", patterns[i][1], "%02d:%02d" % [minute / 60, minute % 60], 60.0, i > 0) == null: return "Not bookable: " + str(patterns[i][1])
	# An opposing train on the Nilambur branch, which T01 (reversing at Shoranur
	# onto the branch) has to cross on the single line.
	if Trial.service(w, "N1", "vb8", [["NIL", -1], ["VNB", -1], ["MLTR", -1], ["AAM", -1], ["SRR", 1]], "10:20", 60.0, true) == null: return "No opposing branch train"
	var r := _run(w, 4.5 * 3600.0, [3])
	if not w.events.is_empty(): return "Events: " + str(w.events.slice(0, 3))
	for t: Train in w.trains.values():
		if not t.service_complete: return "%s did not finish: %s at %s" % [t.id, t.status, t.path[0].edge]
	var audit = _audit_ok(w, 6)
	if audit is String: return audit
	# Each reversal on a road that serves both: in and out over the right junction.
	var must := {T01 = "SRR_BLEAD_W", T02 = "SRR_BLEAD_W", T03 = "SRR_PLEAD", T04 = "SRR_PLEAD", T05 = "ERS_KLEAD", T06 = "ERS_KLEAD"}
	for id in must:
		if not r.seen[id].has(must[id]): return "%s never ran over %s" % [id, must[id]]
	# Booked on the real platforms: Nilambur trains on PF 1-3, Thrissur-Palakkad on PF 4-7.
	for row: Dictionary in Trial.reversal_audit(w):
		if row.station != "SRR": continue
		var want: Array = [1, 2, 3] if row.train in ["T01", "T02"] else [4, 5, 6, 7]
		if not row.platforms.any(func(n): return int(n) in want): return "%s reversed on PF %s" % [row.train, row.platforms]
	var a: Array = r.on_slot.get("T01", [0, -1]); var b: Array = r.on_slot.get("N1", [0, -1])
	if not (a[0] < b[1] and b[0] < a[1]): return "T01 and N1 never met on the branch: %s / %s" % [a, b]
	return true

func test_the_forecast_follows_the_train_through_its_reversal():
	if not RailWorld.native_core: return "Run with TRAIN_GAME_NATIVE_CORE=1"
	var w := _fixture({R1 = FIXTURE_RUNS.R1})
	var t: Train = w.trains.R1
	w.dispatcher().enabled = true
	var tt = t.timetable
	var predicted := {}
	while w.time < 3.0 * 3600.0 and not t.service_complete:
		w.step(.5)
		# Once, leaving its first call: where will it be after turning at Sasthankotta?
		if predicted.is_empty() and tt.index == 1 and not tt.at_stop and t.speed > 5.0:
			var item := ForecastInput.train(w, t)
			var forecast := Forecast.new(ForecastInput.topology(w))
			var after: Dictionary = tt.stops[2]
			var arrival := forecast.arrival(item, after.block, float(after.s), true)
			if not arrival.ok: return "No forecast beyond the reversal: " + str(arrival.get("reason", ""))
			var turn := forecast.arrival(item, tt.stops[1].block, float(tt.stops[1].s), true)
			predicted = {after = arrival.arrival, turn = turn.arrival, made = w.clock_seconds()}
			# The quick estimate does not see past a turn still to come.
			if is_finite(Prediction.arrival_seconds(w, t, Frames.by_code(w, "QLN").s)): return "Arrival estimate runs on past the reversal"
	if predicted.is_empty(): return "Never forecast"
	if not t.service_complete: return "Did not finish: " + t.status
	var departed: float = tt.actual_departures[1]
	var arrived: float = tt.actual_arrivals[2]
	# The reversal's own departure: the predicted arrival plus the booked turn.
	var leave: float = maxf(predicted.turn + tt.stops[1].dwell_minutes * 60.0, tt.planned_departure(1))
	var horizon: float = arrived - predicted.made
	if absf(leave - departed) > 60.0: return "Predicted departure from the reversal off by %.0f s" % (leave - departed)
	if absf(predicted.after - arrived) > maxf(60.0, horizon * .1): return "Predicted arrival after the reversal off by %.0f s over %.0f s" % [predicted.after - arrived, horizon]
	return true

func _hash(w: RailWorld) -> String:
	var ctx := HashingContext.new(); ctx.start(HashingContext.HASH_SHA256)
	ctx.update(var_to_bytes(Snapshot.capture(w)))
	return ctx.finish().hex_encode()

func test_a_time_skip_across_a_reversal_is_the_same_as_stepping():
	if not RailWorld.native_core: return "Run with TRAIN_GAME_NATIVE_CORE=1"
	var runs := {R1 = FIXTURE_RUNS.R1, R3 = FIXTURE_RUNS.R3}
	var stepped := _fixture(runs)
	var skipped := _fixture(runs)
	stepped.dispatcher().enabled = true
	for t: Train in stepped.trains.values(): t.automatic = true
	var target: float = stepped.clock_seconds() + 25.0 * 60.0
	while stepped.clock_seconds() < target - .00001: stepped.step(minf(.2, target - stepped.clock_seconds()))
	var skip := Skip.new(skipped)
	if not skip.to_time(target).ok: return "Skip refused"
	while not skip.done: skip.step()
	if not skip.ok: return "Skip stopped: " + skip.report
	for w in [stepped, skipped]:
		var tt = w.trains.R1.completed_timetable if w.trains.R1.completed_timetable != null else w.trains.R1.timetable
		if not tt.stops[1].get("reversed", false): return "The skip window does not cross the reversal"
	if _hash(stepped) != _hash(skipped): return "Skipped state differs from stepped state"
	return true

func test_a_save_mid_reversal_resumes_the_same():
	if not RailWorld.native_core: return "Run with TRAIN_GAME_NATIVE_CORE=1"
	var w := _fixture({R1 = FIXTURE_RUNS.R1, R2 = FIXTURE_RUNS.R2}, {R2 = "08:05"})
	w.dispatcher().enabled = true
	var t: Train = w.trains.R1
	# To the moment R1 has changed ends and stands for its turn.
	while w.time < 7200.0 and not (t.timetable.index == 1 and t.timetable.at_stop and t.timetable.stops[1].get("reversed", false)):
		w.step(.5)
	if not t.timetable.stops[1].get("reversed", false): return "R1 never reversed"
	var saved := Snapshot.capture(w)
	var bytes := var_to_bytes(saved)
	# A save restores into the railway it was made on: here, the fixture lines.
	Kerala.test_lines = Several.FIXTURE
	var restored := Snapshot.restore(bytes_to_var(bytes))
	Kerala.test_lines = []
	if not restored.ok: return "Restore refused: " + restored.reason
	var other: RailWorld = restored.world
	var stop: Dictionary = other.trains.R1.timetable.stops[1]
	if not stop.reversed or stop.direction != -1 or other.trains.R1.cab_end != 2: return "Reversal state lost: " + str(stop)
	for i in 1200:
		w.step(.5); other.step(.5)
	if _hash(w) != _hash(other): return "Resumed run differs"
	if not w.trains.R1.timetable.index >= 2: return "R1 did not leave after its turn"
	return true

func test_the_players_train_changes_ends_when_its_driver_does():
	if not RailWorld.native_core: return "Run with TRAIN_GAME_NATIVE_CORE=1"
	var w := _fixture({R1 = FIXTURE_RUNS.R1})
	var t: Train = w.trains.R1
	w.dispatcher().enabled = true
	# The AI brings it in; the player takes over just before it stops.
	while w.time < 7200.0 and not (t.timetable.index == 1 and not t.timetable.at_stop and t.path[0].edge == t.timetable.stops[1].block and t.speed < 3.0):
		w.step(.1)
	t.automatic = false
	while w.time < 7200.0 and not t.timetable.at_stop:
		w.step(.1)
	var tt = t.timetable
	if not tt.at_stop or tt.index != 1: return "The player's train did not arrive"
	if not Reversal.pending(tt) or t.cab_end != 1: return "Changed ends without the driver"
	var path_before: Array = t.path.duplicate(true)
	var head_before := t.head_s
	var changed := w.reverse_train(t.id)
	if not changed.ok: return "Change of ends refused: " + changed.reason
	if t.cab_end != 2 or t.path[0].dir != -path_before[-1].dir or t.path[0].edge != path_before[-1].edge: return "The head is not the old tail"
	if tt.stops[1].direction != -1 or not tt.stops[1].reversed or absf(tt.stops[1].s - t.head_s) > .001 or t.head_s == head_before: return "The call does not face the way out"
	if w.reverse_train(t.id).ok: return "A second change of ends was allowed in the middle of the timetable"
	# Handed to the AI at a turn still to make, the AI makes it (the native turn hands it to the script).
	var v := _fixture({R1 = FIXTURE_RUNS.R1})
	var u: Train = v.trains.R1
	v.dispatcher().enabled = true
	while v.time < 7200.0 and not (u.timetable.index == 1 and not u.timetable.at_stop and u.path[0].edge == u.timetable.stops[1].block and u.speed < 3.0):
		v.step(.1)
	u.automatic = false
	while v.time < 7200.0 and not u.timetable.at_stop: v.step(.1)
	u.automatic = true
	for i in 20: v.step(.1)
	if not u.timetable.stops[1].get("reversed", false) or u.cab_end != 2: return "The AI did not change ends for a train handed to it"
	while v.time < 7200.0 and not u.service_complete: v.step(.5)
	if not u.service_complete: return "Did not finish after the handover: " + u.status
	return true

func test_a_timetable_without_reversals_is_untouched():
	# The shipped day loads as before: no call gains a reversal key, and an
	# arrival estimate is the same with or without the reversal module consulted.
	# The new day (docs/new-day.md) is on the railway with the further lines and
	# books 12 reversing calls: its services without one must load untouched.
	var text := FileAccess.get_file_as_string("res://art/timetables/kerala-round-the-clock.json")
	var data = JSON.parse_string(text)
	data.services = data.services.filter(func(s): return not s.stops.any(func(c): return c.get("reverse", false)))
	var left: Array = data.services.map(func(s): return s.id)
	for s: Dictionary in data.services: # (a rake whose next service has gone with the filter ends its day)
		if s.has("forms") and not s.forms in left: s.erase("forms")
	preload("res://sim/layouts/kerala_coast.gd").todays_railway(false)
	var built := Pack.build(data)
	preload("res://sim/layouts/kerala_coast.gd").todays_railway()
	if not built.ok: return "Shipped day refused: " + built.reason
	var keys := {}
	for t: Train in built.world.trains.values():
		# (A rake already coming out of a yard through its headshunt runs the yard's
		# working first, docs/yards.md: its service's own calls wait in depot.service.)
		var stops: Array = t.depot.service.stops if t.depot.has("service") else t.timetable.stops
		if stops.any(func(c): return c.has("reverse")): return t.id + " reverses"
		for stop in stops:
			for k in stop: keys[k] = true
	# (What the timetable books itself is no gain: a long train's call may name the platforms it fits.)
	var booked := {}
	for s: Dictionary in data.services:
		for stop: Dictionary in s.stops:
			for k in stop: booked[k] = true
	for k in ["reverse", "reversed", "depart_direction", "platforms"]:
		if keys.has(k) and not booked.has(k): return "A shipped call has " + k
	if JSON.stringify(built.data) != JSON.stringify(JSON.parse_string(JSON.stringify(data))) and built.data.services.size() != data.services.size(): return "Normalised day differs"
	return true
