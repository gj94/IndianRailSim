extends RefCounted
## The disruptions, the real brake with its protection, the journey report and the short drives
## together (docs/disruptions/join.md): a driver with control's leave passes a failed signal, warned
## but not braked; one without it is stopped; both ask and are answered the same way; and what goes
## wrong is never the driver's loss.
const Places := preload("res://disruptions/places.gd")
const Trial := preload("res://tests/disruption_trial.gd")
const Disruptions := preload("res://disruptions/control.gd")
const Registry := preload("res://disruptions/registry.gd")
const Requests := preload("res://disruptions/requests.gd")
const Snapshot := preload("res://sim/world_snapshot.gd")
const Kit := preload("res://game/cab_protection.gd")
const Drive := preload("res://tests/journey_drive.gd")
const Record := preload("res://game/journey_record.gd")
const Rules := preload("res://game/journey_assessment.gd")
const Facts := preload("res://game/disruption_facts.gd")
const Troubles := preload("res://persistence/drive_troubles.gd")
const SIGNAL := "MRT-HE"

## States whatever its place says for as long as it is told.
class Told extends "res://disruptions/kind.gd":
	func id() -> String: return "told_join"
	func weight(_w: RailWorld) -> float: return 0.0
	func begin(run) -> void:
		for effect in run.place.effects:
			for key in run.place.effects[effect]: run._state(effect, key, run.place.effects[effect][key])

func _init() -> void: Registry.add(Told.new())
func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE: Registry.remove("told_join")

func _state(w: RailWorld, effects: Dictionary, minutes: float, after: float = 0.0) -> void:
	var made := Disruptions.choose(w, {mode = "one", kind = "told_join", place = {effects = effects}, minutes = minutes, after = after})
	assert(made.ok, made.reason)

## One train of the small line in the player's hands, the others by the computer.
class ByHand:
	var w: RailWorld
	var t: Train
	var kit := Kit.new()
	var hand
	var shown := {} # state or tone + title -> the facts the cab showed
	var fastest := 0.0

	func _init(level: String = "standard", id: String = "T1") -> void:
		w = Trial.small_line()
		t = w.trains[id]
		take(level)

	func take(level: String) -> void:
		kit.level = level
		w.cab = kit
		t = w.trains[t.id]
		t.automatic = false; w.dispatcher().manual_service = t.id
		hand = Drive.Hand.new(w, t)

	func step(dt: float = .1) -> void:
		hand.drive(dt); w.step(dt); look()

	func look() -> void:
		var facts := kit.display(w, t)
		if not facts.is_empty(): shown[facts.tone + " " + facts.title] = facts
		var passed := Requests.passed(t)
		if not passed.is_empty(): shown[passed.state] = passed
		for row in Facts.driver(w, t.id):
			if row.key == "signal": shown[row.state] = row
		if w.disruptions != null and w.disruptions.caution.has(t.id): fastest = maxf(fastest, t.speed)

	## Until `done` says so, or `seconds` pass; whether it did.
	func until(done: Callable, seconds: float) -> bool:
		for i in int(seconds * 10):
			if done.call(): return true
			step()
		return done.call()

	func told(kind: String) -> int: return w.events.filter(func(e): return e.kind == kind).size()

func _comes_to_it(d: ByHand) -> bool:
	return d.until(func(): return d.t.speed < .05 and d.t.odometer > 100.0 and d.w.next_signal(d.t).get("id", "") == SIGNAL and not d.t.timetable.at_stop, 900)

func test_a_driver_with_leave_passes_a_failed_signal_neither_warned_nor_braked():
	for level in Kit.LEVELS:
		var d := ByHand.new(level)
		_state(d.w, {signals = {SIGNAL: "test"}}, 40)
		if not _comes_to_it(d): return "%s: it never came to the signal: %s" % [level, d.t.status]
		d.until(func(): return false, 5)
		var open := Requests.open(d.w, "T1")
		if open.size() != 1 or not open[0].yours or not d.shown.has("waiting"): return "%s: not asked: %s" % [level, open]
		if not d.kit.display(d.w, d.t).is_empty(): return "told twice: on the card and on the cab's panel: %s" % d.kit.display(d.w, d.t)
		if not Requests.answer(d.w, open[0].number, true).ok: return "the answer was not taken"
		var from := d.t.odometer
		d.shown.clear()
		if not d.until(func(): return d.t.odometer > from + 500.0, 400): return "%s: it did not go on: %s, %s" % [level, d.t.status, d.t.cab]
		if not d.w.events.is_empty() or d.t.emergency: return "%s: %s" % [level, d.w.events]
		if d.t.cab.tally != Kit.blank().tally: return "%s: the protection acted: %s" % [level, d.t.cab.tally]
		if d.fastest > 15.0 / 3.6 + .3: return "%s: ran at %.0f km/h" % [level, d.fastest * 3.6]
		if d.shown.keys().any(func(k): return k.begins_with("warn") and SIGNAL in k): return "%s: warned of a signal it has leave to pass: %s" % [level, d.shown.keys()]
		if not d.shown.has("road_set") or not d.shown.has("caution"): return "%s: the card: %s" % [level, d.shown.keys()]
		if not d.until(func(): return d.t.speed > 40.0 / 3.6, 300): return "%s: the caution never ended" % level
	return true

## The computer's driver too, in the script and in the native library: past the failed signal with
## leave, slowly, and when the caution is over at the line's speed again, though its platform is near.
func test_a_computer_driver_runs_up_again_after_the_caution():
	var script = load("res://sim/rail_world.gd"); var was: bool = script.native_driver
	var said = true; var took := []
	for native in [false, true]:
		script.native_driver = native
		var w := Trial.small_line(); w.native_core = native
		var t: Train = w.trains.T1
		_state(w, {signals = {SIGNAL: "test"}}, 40)
		var slow := -1.0; var fast := -1.0; var over := -1.0
		for i in 20000:
			w.step(.1)
			var on: bool = w.disruptions.caution.has("T1")
			if on and slow < 0.0: slow = w.time
			if on and t.speed > 15.0 / 3.6 + .3: said = "ran at %.0f km/h" % (t.speed * 3.6)
			if slow > 0.0 and not on and over < 0.0: over = w.time
			if over > 0.0 and t.speed > 30.0 / 3.6: fast = w.time - over; break
			if over > 0.0 and w.time > over + 60.0: break
		took.append(fast)
		if slow < 0.0: said = "it never passed the signal"
		elif fast < 0.0: said = "library %s: still at %.0f km/h a minute after the caution" % [native, t.speed * 3.6]
	script.native_driver = was
	if said is bool and absf(took[0] - took[1]) > .11: return "Script and library differ: %s" % [took]
	return said

func test_a_driver_without_leave_is_stopped_sent_back_and_then_asks_like_any_other():
	var d := ByHand.new("strict")
	_state(d.w, {signals = {SIGNAL: "test"}}, 60)
	# Heedless of the signal: power on until the train is past it.
	if not d.until(func(): return d.w.next_signal(d.t).get("id", "") == SIGNAL and d.t.timetable.stops.size() > 0 and d.w.next_signal(d.t).distance < 600.0, 900): return "the case"
	for i in 3000:
		d.kit.acknowledge(d.t)
		d.t.controller = 1.0 if d.t.speed < 12.0 else 0.0
		d.w.step(.1); d.look()
		if d.t.cab.has("incident") and d.t.speed <= 0.0: break
	if d.told("spad") != 1 or not d.t.cab.has("incident"): return "not stopped: %s" % [d.w.events]
	d.w.step(.1); d.look()
	var open := Requests.open(d.w)
	if open.size() != 1 or open[0].what != Requests.BACK or open[0].train != "T1" or open[0].due <= d.w.clock_seconds(): return "control has nothing to answer: " + str(open)
	if Requests.answer(d.w, open[0].number, true).ok or Facts.requests(d.w)[0].yours: return "the driver answers himself"
	if not d.shown.passed.text.begins_with("Reported to control"): return d.shown.passed.text
	# Handed to the computer it is not let go by the rule for safety stops of AI trains.
	d.t.automatic = true
	for i in 600: d.w.step(.1)
	if not d.t.cab.has("incident") or d.w.disruptions.feed.rows.any(func(r): return "released its brake" in r.text): return "let go before control answered"
	d.t.automatic = false
	if not d.until(func(): return not d.t.cab.has("incident"), 900): return "never sent back: %s" % d.t.cab
	if d.w.next_signal(d.t).get("id", "") != SIGNAL: return "it is not behind the signal"
	if not d.until(func(): return d.shown.has("waiting"), 60): return "it does not ask for leave: %s" % [d.shown.keys()]
	var from := d.t.odometer
	if not d.until(func(): return d.t.odometer > from + 400.0, 500): return "it stands for good: " + d.t.status
	return true if d.told("spad") == 1 and d.t.cab.tally.danger == 1 and d.told("safety") == 0 else str(d.w.events)

func test_the_speed_past_a_failed_signal_is_watched():
	var d := ByHand.new()
	_state(d.w, {signals = {SIGNAL: "test"}}, 40)
	_comes_to_it(d)
	d.until(func(): return d.w.disruptions.caution.has("T1") and d.t.speed > 2.0, 300)
	d.t.speed = 40.0 / 3.6
	d.w.step(.1)
	if d.t.cab.penalty.get("kind", "") != "caution": return "nothing brakes a train that is too fast: %s" % d.t.cab
	if not d.kit.display(d.w, d.t).line.contains("15 km/h"): return d.kit.display(d.w, d.t).line
	d.t.controller = 0.0
	for i in 200: d.w.step(.1); if d.t.cab.penalty.is_empty(): break
	return true if d.t.cab.penalty.is_empty() and d.t.speed <= 15.0 / 3.6 and not d.t.emergency else "the brake stays on: %s" % d.t.cab

func test_a_signal_does_not_fail_in_the_face_of_a_driver_with_the_real_brake():
	# Where a train the computer drives could still stop, this one could not.
	var d := ByHand.new()
	if not d.until(func(): return d.t.speed > 25.0 and d.w.next_signal(d.t).get("id", "") == SIGNAL and not d.w.is_red(SIGNAL) and not d.w._approach_locked(SIGNAL) and d.kit.too_near(d.w, d.t, SIGNAL), 900): return "the case did not come up"
	_state(d.w, {signals = {SIGNAL: "test"}}, 40)
	d.until(func(): return false, 3)
	if d.w.signals[SIGNAL].route.is_empty() and d.w.next_signal(d.t).get("id", "") == SIGNAL: return "it went to danger in front of the train"
	d.until(func(): return d.w.signals[SIGNAL].owner == "T1", 120)
	if d.told("spad") + d.told("protection") > 0: return str(d.w.events)
	return true

func test_saves_with_leave_and_with_a_red_signal_passed_carry_on():
	for heedless in [false, true]:
		var d := ByHand.new("standard")
		_state(d.w, {signals = {SIGNAL: "test"}}, 40)
		_comes_to_it(d)
		if heedless:
			d.w.protection = true; d.kit.level = "strict"
			for i in 900:
				d.kit.acknowledge(d.t); d.t.controller = 1.0; d.w.step(.1)
				if d.t.cab.has("incident") and d.t.speed <= 0.0: break
			if not d.t.cab.has("incident"): return "the case"
		elif not d.until(func(): return d.w.disruptions.caution.has("T1") and d.t.speed > 1.0, 300): return "the case"
		var loaded := Snapshot.restore(bytes_to_var(var_to_bytes(Snapshot.capture(d.w))))
		if not loaded.ok: return loaded.reason
		var again := ByHand.new()
		again.w = loaded.world; Trial.steady(again.w); Trial.steady(d.w)
		again.take(d.kit.level)
		d.hand = Drive.Hand.new(d.w, d.t)
		for i in 4000: d.step(); again.step()
		if d.t.cab.has("incident"): return "never sent back"
		if Trial.world_hash(d.w) != Trial.world_hash(again.w): return "after the load they part (%s)" % heedless
	return true

# --- Whose delay it is -----------------------------------------------------------------------------------

## K1 alone on the coast line, driven well, with these effects from `after` seconds on.
func _journey(effects: Callable, minutes: float, after: float) -> Dictionary:
	var d := Drive.new(3)
	d.w.cab = Kit.new()
	_state(d.w, effects.call(d), minutes, after)
	d.begin()
	d.finish()
	var report := d.report()
	report.ran = d.t.service_complete
	report.events = d.w.events.duplicate()
	return report

func _not_his(what: String, report: Dictionary, least: float):
	if not report.ran: return what + ": it never got there"
	if report.lost.railway < least: return "%s: the railway lost only %.0f s of %.0f" % [what, report.lost.railway, report.end_late]
	if Rules.own_loss(report) > 30.0: return "%s: %.0f s are laid at the driver's door (railway %.0f, late %.0f)" % [what, Rules.own_loss(report), report.lost.railway, report.end_late]
	if report.emergency_brakes > 0 or report.calls.any(func(c): return Rules.stop_feel(c) == "hard"): return what + ": the disruption's brake is counted as his"
	for area in report.assessment.areas:
		if area.grade not in [Rules.GOOD, Rules.NONE]: return "%s: %s is %s" % [what, area.id, area.grade]
	return true

func test_a_failed_signal_is_not_the_drivers_loss():
	var plain := _journey(func(_d): return {}, 1, 0)
	if absf(plain.lost.railway) > 5.0 or Rules.own_loss(plain) > 30.0: return "the plain journey: %s" % plain.lost
	var report := _journey(func(d): return {signals = {_signal_ahead(d): "test"}}, 40, 0)
	var ok = _not_his("signal", report, 60.0)
	if ok is String: return ok
	return true if report.troubles.size() == 1 and report.troubles[0].stood > 30.0 and report.troubles[0].did.any(func(x): return "passed on leave" in x) else str(report.troubles)

func _signal_ahead(d) -> String:
	for row in preload("res://disruptions/places.gd").way_ahead(d.w, d.t, 20000.0):
		if not row.signal_id.is_empty() and row.distance > 2500.0: return row.signal_id
	return ""

func test_a_failure_of_his_own_train_is_not_the_drivers_loss():
	var weak = _not_his("half the power", _journey(func(d): return {train_power = {K1 = .3}, train_speed = {K1 = 12.0}}, 200, 60), 60.0)
	if weak is String: return weak
	var dead := _journey(func(d): return {standing = {K1 = ["the alarm chain was pulled", true]}}, 6, 420)
	var ok = _not_his("chain", dead, 60.0)
	if ok is String: return ok
	return true if dead.troubles.size() == 1 and dead.troubles[0].own and dead.troubles[0].stood > 60.0 else str(dead.troubles)

func test_a_slow_stretch_is_not_the_drivers_loss():
	return _not_his("slow order", _journey(func(d):
		var slow := {}
		for row in preload("res://disruptions/places.gd").way_ahead(d.w, d.t, 9000.0):
			if row.signal_id.is_empty() and row.distance > 2000.0: slow[row.edge] = 8.0
		return {edge_speed = slow}, 200, 0), 60.0)

# --- A drive with a trouble ----------------------------------------------------------------------------------

func _plain_drive(id: String, clock: float) -> Dictionary:
	return {id = id, kind = "stopping", title = "Six stops to C", words = "Six calls.", service = "K1", train = "Test", stock = "wap7", cars = 20, category = "local", from = "A", to = "C", edge = false,
		first = 0, last = 2, state = "T000000", state_clock = clock, clock = clock, leaves = clock + 60.0, arrives = clock + 1500.0, minutes = 26, km = 20.0, stops = 2, weather = {}, promise = {}, disruption = {},
		goals = [{kind = "arrive", call = 2, by = clock + 1620.0}, {kind = "signals"}]}

func test_troubles_are_offered_by_rule_for_every_kind_there_is():
	var day := [_plain_drive("K1-0-2-stopping", 28800.0), _plain_drive("K1-0-2-night", 3600.0), _plain_drive("K1-1-3-loop", 40000.0)]
	day[2].promise = {kind = "overtake", other = "S1", when = 1.0, by_you = false, at = 1}
	var kinds := Registry.kinds().keys()
	var made := Troubles.offer(day, kinds, 1)
	if made.size() != kinds.size(): return "%d of %d kinds" % [made.size(), kinds.size()]
	if made != Troubles.offer(day, kinds, 1): return "another list the second time"
	for d in made:
		if not preload("res://persistence/short_drives.gd").valid(d) or d.kind != Troubles.KIND or "loop" in d.id: return str(d)
	if day[0].disruption != {} or day[0].kind != "stopping": return "the plain drives were changed"
	made[0].disruption.kind = "a kind of another build"
	return not preload("res://persistence/short_drives.gd").valid(made[0]) and Troubles.offer(day, ["nonsense"], 1).is_empty()

func test_a_trouble_lies_on_the_way_and_is_met_at_the_same_place_each_time():
	var places := []
	for turn in 2:
		var d := Drive.new(3)
		var tt = d.t.timetable
		var plain := _plain_drive("K1-0-2-stopping", d.w.clock_seconds())
		plain.leaves = tt.planned_departure(0); plain.arrives = tt.planned_arrival(2)
		plain.km = absf(d.w._stop_distance(d.t.path[0].edge, d.t.path[0].dir, d.t.head_s, tt.stops[2], [])) / 1000.0
		var drive := Troubles.with(plain, Registry.kind("signal_failed"))
		var wrong := Troubles.begin(d.w, drive)
		if not wrong.is_empty(): return wrong
		if d.w.disruptions.mode != "one" or d.w.disruptions.runs.size() != 1: return "not one trouble"
		places.append(var_to_str(d.w.disruptions.runs[0].state))
		if turn == 1: continue
		d.w.cab = Kit.new()
		d.begin()
		var session = preload("res://game/drive_session.gd").begin(drive)
		if session == null: return "the drive is not accepted"
		for i in 60000:
			d.step()
			if session.look(d.record, d.w): break
		var report: Dictionary = session.report(d.record, d.w)
		if report.lost.railway <= 0.0 or not d.w.disruptions.feed.rows.any(func(r): return r.train == "K1" and "may pass signal" in r.text): return "it was not met: %s, %s" % [report.lost, d.w.disruptions.over]
		if not report.drive.done or not report.drive.goals.all(func(g): return g.met): return "%s %s" % [report.drive.goals, report.lost]
		if not report.drive.happened.contains("none of that counts against you") and not report.drive.happened.contains("You lost no time by it"): return report.drive.happened
	return places[0] == places[1]

# --- The mix of a day ----------------------------------------------------------------------------------------

## No kind twice in a round of draws, whatever the seed; and all of them come in a few days.
func test_the_draws_of_a_day_go_through_the_kinds():
	var w := Trial.small_line()
	Disruptions.choose(w, {mode = "bad", seed = 3})
	var c = w.disruptions
	var seen := {}
	for day_seed in 6:
		c.rng_seed = day_seed
		var round_ := []
		for slot in 72:
			if c._rng([day_seed, slot]).randf() >= c.MODES.bad.share: continue
			var first: String = c.turns(w, slot)[0].id()
			if round_.size() == c.ROUND: round_.clear()
			if first in round_: return "seed %d: %s again after %s" % [day_seed, first, round_]
			round_.append(first)
			seen[first] = seen.get(first, 0) + 1
	var never := Registry.kinds().values().filter(func(k): return k.weight(w) > 0.0 and not seen.has(k.id()))
	if not never.is_empty(): return "never drawn: %s" % [never.map(func(k): return k.id())]
	return true if not seen.has("signal_held") and seen.values().max() < 30 else str(seen)

func test_the_players_own_engine_fails_now_and_then():
	for mode in ["few", "bad"]:
		var w := Trial.small_line()
		for i in 2400: w.step(.1)
		var t: Train = w.trains.T1
		Disruptions.choose(w, {mode = mode, seed = 1, own_train = true})
		var c = w.disruptions
		var clock := w.time
		for own in [false, true]:
			t.automatic = not own
			if not own and not c.own_id(w).is_empty(): return "whose train is " + c.own_id(w)
			var drawn := {}; var slots := 0
			for day_seed in 60:
				c.rng_seed = day_seed; c.runs.clear(); c.over.clear(); c._own_slot = 0
				for minute in range(0, 480, 2):
					w.time = minute * 60.0
					var slot := floori(w.clock_seconds() / c.SLOT)
					if slot != c._own_slot: c._draw_own(w, slot, w.clock_seconds())
					for r in c.runs:
						if r.place.train != "T1": return "the wrong train"
						drawn[r.state.kind] = drawn.get(r.state.kind, 0) + 1
					c.runs.clear()
				slots += 24
			w.time = clock
			if not own:
				if not drawn.is_empty(): return "%s: nobody drives, and still: %s" % [mode, drawn]
				continue
			var share: float = float(drawn.values().reduce(func(a, b): return a + b, 0)) / slots
			if absf(share - c.OWN[mode]) > .025: return "%s: %.3f of the slots" % [mode, share]
			if not drawn.has_all(["engine_fault", "weak_engine"]) or drawn.has("engine_failed") != (mode == "bad"): return "%s: %s" % [mode, drawn]
		Disruptions.choose(w, {mode = "none"})
	return true

## Two that can close a line for an hour are never on one single line; on a double line they may.
func test_two_heavy_ones_are_not_on_one_single_line():
	for row in [[Trial.single_line(), false], [Trial.small_line(), true]]:
		var w: RailWorld = row[0]
		Disruptions.choose(w, {mode = "bad", seed = 1, own_train = false})
		var c = w.disruptions
		var plain: Array = w.graph.edges.keys().filter(func(e): return Places.station(w, e).is_empty() and w.graph.edges[e].length > 200.0)
		plain.sort()
		var kind = Registry.kind("slow_order")
		var first := {edges = [plain[0]], kmh = 30.0, why = "a test", work = "joint", where = "x"}
		c._add(kind, first, w.clock_seconds() + 600.0, c._rng([1]))
		var other = null
		for e in plain:
			if Places.clear_of(w, {edges = [e]}, c.runs): other = e
		if other == null: return "no other place on the line"
		if c._fits(w, kind, {edges = [other]}) != row[1]: return "%s beside %s: %s" % [other, plain[0], not row[1]]
		if not c._fits(w, Registry.kind("signal_failed"), {edges = [other]}): return "a light one was kept away"
	return true
