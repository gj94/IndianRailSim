extends RefCounted
## What happened on one train while the player was aboard (docs/journey-report.md).
## Reads the railway between steps and writes only `data`; it never changes the railway and
## keeps no reference to a train, so a time skip or a restored save cannot leave it stale.
##
## `data` is plain values throughout: it is saved with a journey (`data` itself) and, once
## the journey has ended, becomes a report (`report`). Times are clock seconds of the
## railway, speeds m/s, distances metres. -1 is "not yet" or "not known".
const Passengers := preload("res://sim/passenger_service.gd")
const Dispatch := preload("res://sim/priority_dispatch.gd")
const MapState := preload("res://sim/skip_map_state.gd")
const Frames := preload("res://sim/line_frames.gd")
const Trouble := preload("res://game/disruption_account.gd")

const VERSION := 1
## Who was at the controls, second by second.
const DRIVEN := "driven"
const AUTO := "auto"
const SKIPPED := "skipped"

# --- What is measured, and how finely ----------------------------------------------
## A gap between two looks longer than this was not watched: it counts as skipped.
const WATCH_GAP := 20.0
const LOOK_EVERY := 1.0            # signals, waits
const PASSES_EVERY := 4.0          # other trains, each this often
const PASSES_AT_ONCE := 8          # and so many at one look, to keep every look short
## Over the limit by more than this counts, as the HUD's OVERSPEED does (game/hud.gd).
const SPEED_TOLERANCE := 3.0 / 3.6
const LIMIT_CHANGE_GRACE := 30.0   # after a limit changes by the clock under the train
const COARSE_STEP := .7            # looks further apart than this cannot judge a stop
const HANDS_ON := 20.0             # driven this long before a stop for it to be the player's
const DOOR_GRACE := 15.0           # from standing to opening the doors
const START_GRACE := 20.0          # from a clear signal to moving off a call
const CLEAR_GRACE := 45.0          # from a signal clearing to moving, between calls
const RECOVERY := 240.0            # regaining speed after a check is still the check's cost
const RECOVERED := .85             # of the speed the line allows
const WAIT_SHOWN := 30.0           # shorter waits are not listed
const EARLY := 30.0                # leaving this long before the booked time is early
const LIST_LIMIT := 300            # rows of one kind kept in a report

var data := {}

# --- Life of a record ----------------------------------------------------------------

## The timetable of the train's passenger service, or null while it has none yet (coming out
## of a yard on a working of its own, sim/shunt.gd) or runs without one.
static func service_timetable(t: Train):
	if t.depot.has("service"): return null
	return t.completed_timetable if t.completed_timetable != null else t.timetable

## Whether a journey can be recorded from now on this train: a service still running.
static func recordable(w: RailWorld, id: String) -> bool:
	var t: Train = w.trains.get(id)
	if t == null or t.lifecycle != "active" or t.completed_timetable != null or t.service_complete: return false
	var tt = service_timetable(t)
	return tt != null and not tt.complete()

static func blank() -> Dictionary:
	return {
		version = VERSION, uid = "", service = "", name = "", category = "", stock = "", rake = "",
		origin = "", destination = "", started_at = "", start_clock = -1.0, start_call = 0, start_note = "", start_late = 0.0,
		clock = -1.0, odometer = 0.0, index = 0, at = false, base = 0.0,
		time = {driven = 0.0, auto = 0.0, skipped = 0.0},
		metres = {driven = 0.0, auto = 0.0, skipped = 0.0},
		calls = [], waits = [], passes = [], signals = [], incidents = [], troubles = [],
		lost = {railway = 0.0, driver = 0.0, auto = 0.0, station = 0.0},
		won = {driver = 0.0, auto = 0.0, station = 0.0},
		# `gained`: the seconds won by running above the limit, against running at it.
		speed = {over_s = 0.0, worst = 0.0, limit = 0.0, clock = -1.0, place = "", gained = 0.0},
		emergency_brakes = 0, passengers = {},
		# How often the train's protection had to act (game/cab_protection.gd), the player driving:
		# the brake put on for a red signal, the emergency brake, a warning not acknowledged.
		protection = {service = 0, emergency = 0, ignored = 0},
		work = _work(),
	}

## What the recorder needs between two looks. Saved with a journey, left out of a report.
static func _work() -> Dictionary:
	return {events = 0, hands = 0.0, look = 0.0, pass_look = PASSES_EVERY, was_emergency = false, tally = {},
		leg = {rail = 0.0, driven = 0.0, auto = 0.0}, stand = _stand(), wait = {}, clear = 0.0, recover = 0.0,
		older = [], newer = [], peak = 0.0, moving = false, rough = false, emergency_stop = false, stop = {}, lead = {}, queue = [], seen = {}}

static func _stand() -> Dictionary:
	return {rail = 0.0, doors = 0.0, idle = 0.0, auto = 0.0}

## A record of `id` from this moment. `note`: why it does not begin at the origin, when that
## is not simply because the player joined there.
func begin(w: RailWorld, id: String, note: String = "") -> void:
	data = blank()
	var t: Train = w.trains[id]
	var tt = service_timetable(t)
	data.service = id
	data.name = t.service_name
	data.category = str(t.journey.get("category", ""))
	data.stock = t.stock_kind.trim_prefix("ported:")
	data.rake = t.rake_profile
	data.started_at = Time.get_datetime_string_from_system(false, true)
	data.uid = _uid(id)
	data.clock = w.clock_seconds()
	data.start_clock = data.clock
	data.odometer = t.odometer
	data.index = tt.index
	data.at = tt.at_stop
	data.start_call = tt.index
	data.start_note = note if tt.index > 0 or not tt.at_stop else "" # at the origin nothing is missing
	data.work.events = w._event_seq
	data.work.was_emergency = t.emergency
	data.work.tally = t.cab.get("tally", {}).duplicate() if t.cab.get("tally") is Dictionary else {}
	for i in tt.stops.size(): data.calls.append(_call(tt, i))
	data.origin = str(t.journey.get("origin", data.calls[0].name))
	data.destination = str(t.journey.get("destination", data.calls[-1].name))
	# How late the train already was: at this call, or as it left the last one.
	var late := 0.0
	if tt.at_stop:
		if tt.actual_arrivals[tt.index] >= 0: late = maxf(0.0, tt.actual_arrivals[tt.index] - tt.planned_arrival(tt.index))
		# Taken over at its origin after the booked departure.
		elif tt.index == 0: late = maxf(0.0, data.clock - tt.departure)
	else:
		for i in range(tt.index - 1, -1, -1):
			if tt.actual_departures[i] < 0: continue
			late = maxf(0.0, tt.actual_departures[i] - tt.planned_departure(i))
			# The part of this run before the player came aboard was not theirs.
			data.work.leg.auto = maxf(0.0, data.clock - tt.actual_departures[i])
			break
	data.base = late
	data.start_late = late

## Not the game's random numbers: drawing one would change what follows.
static func _uid(id: String) -> String:
	return "%s-%d-%04x" % [id, int(Time.get_unix_time_from_system()), Time.get_ticks_usec() & 0xffff]

static func _call(tt, i: int) -> Dictionary:
	var stop: Dictionary = tt.stops[i]
	var past: bool = i < tt.index or (i == tt.index and tt.at_stop)
	return {name = str(stop.name), kind = "pass" if not str(stop.get("boundary", "")).is_empty() else "stop",
		booked_arr = tt.planned_arrival(i), booked_dep = tt.planned_departure(i),
		arr = float(tt.actual_arrivals[i]), dep = float(tt.actual_departures[i]),
		by = "before" if past else "", left_by = "before" if i < tt.index else "",
		result = "" if not past else ("missed" if stop.get("skipped", false) else "served"),
		offset = 0.0, final = -1.0, peak = -1.0, emergency = false, early = 0.0}

## A record from a saved journey, or false when what was saved cannot be one.
func resume(saved) -> bool:
	if not saved is Dictionary or not saved.get("service") is String or not saved.get("calls") is Array: return false
	if int(saved.get("version", 0)) > VERSION: return false
	var kept: Dictionary = filled(saved, blank())
	if kept.calls.size() < 2 or kept.index < 0 or kept.index >= kept.calls.size(): return false
	for call in kept.calls:
		if not call is Dictionary or not call.get("name") is String: return false
	data = kept
	return true

## `value` with every field `shape` has: missing ones, and ones of another type, take
## the shape's. How a file from an older version, without newer fields, is still read.
static func filled(value: Dictionary, shape: Dictionary) -> Dictionary:
	var result := value.duplicate(true)
	for key in shape:
		var want = shape[key]
		var have = result.get(key)
		if want is Dictionary and have is Dictionary: result[key] = filled(have, want)
		elif (want is float or want is int) and (have is float or have is int):
			result[key] = (float(have) if is_finite(float(have)) else want) if want is float else int(have)
		elif typeof(want) != typeof(have): result[key] = want.duplicate(true) if want is Dictionary or want is Array else want
	return result

# --- Each look ------------------------------------------------------------------------

## Looks at the railway. `mode`: DRIVEN or AUTO now; `skipped`: the time since the last look
## went by in a time skip. Cheap when the clock has not moved.
func observe(w: RailWorld, mode: String, skipped: bool = false) -> void:
	var t: Train = w.trains.get(data.service)
	if t == null: return
	var now := w.clock_seconds()
	var dt: float = now - data.clock
	if dt <= 0.0: return
	if skipped or dt > WATCH_GAP: mode = SKIPPED
	data.clock = now
	var work: Dictionary = data.work
	data.time[mode] += dt
	data.metres[mode] += maxf(0.0, t.odometer - data.odometer)
	data.odometer = t.odometer
	work.hands = work.hands + dt if mode == DRIVEN else 0.0
	if w._event_seq != work.events: _events(w, t, mode)
	_protection(t, mode)
	if mode == DRIVEN: _handling(w, t, dt, now)
	else: _hands_off(t)
	var tt = service_timetable(t)
	if tt == null: return
	work.leg.driven += dt if mode == DRIVEN and not data.at else 0.0
	work.leg.auto += dt if mode != DRIVEN and not data.at else 0.0
	if tt.index != data.index or tt.at_stop != data.at: _calls(w, t, tt, mode)
	if mode == SKIPPED:
		_end_wait(); work.look = 0.0; work.clear = 0.0; work.recover = 0.0
		work.pass_look = 0.0; work.queue = _others(w); work.seen = {}
		_passes(w, t, mode, work.queue.size())
		return
	work.look += dt
	if work.look >= LOOK_EVERY:
		var seconds: float = work.look
		work.look = 0.0
		# Time a disruption takes is never the driver's (docs/disruptions/screens.md); past a red signal
		# it is his all the same, until control has sent the train back.
		if w.disruptions == null or t.cab.has("incident") or not Trouble.look(self, w, t, tt, mode, seconds): _circumstances(w, t, tt, mode, seconds)
	work.pass_look += dt
	if work.pass_look >= PASSES_EVERY:
		work.pass_look = 0.0
		if work.queue.is_empty(): work.queue = _others(w); work.seen = {}
	if not work.queue.is_empty(): _passes(w, t, mode, PASSES_AT_ONCE)

func _events(w: RailWorld, t: Train, mode: String) -> void:
	for e: Dictionary in w.events:
		if e.seq <= data.work.events or e.get("train", "") != t.id: continue
		var row := {clock = float(e.get("clock", data.clock)), place = place(w, t), by = mode, text = str(e.text)}
		if e.kind == "spad":
			# The protection stops a train at the signal; without it the train runs past.
			row.held = str(e.text).contains("attempted")
			# Driven by hand it is stopped beyond it, and control sends it back.
			row.sent_back = t.cab.has("incident")
			_keep(data.signals, row)
		elif e.kind in ["safety", "warning"]:
			row.kind = str(e.kind)
			_keep(data.incidents, row)
	data.work.events = w._event_seq

func _protection(t: Train, mode: String) -> void:
	if not t.cab.get("tally") is Dictionary: return
	for key in data.protection:
		var now := int(t.cab.tally.get(key, 0))
		if mode == DRIVEN: data.protection[key] += maxi(0, now - int(data.work.tally.get(key, 0)))
		data.work.tally[key] = now

static func _keep(list: Array, row: Dictionary) -> void:
	if list.size() < LIST_LIMIT: list.append(row)

# --- Speed and braking ------------------------------------------------------------------

func _handling(w: RailWorld, t: Train, dt: float, now: float) -> void:
	var work: Dictionary = data.work
	var v := t.speed
	if t.emergency and Trouble.braked(w, t): work.rough = true # not the driver's brake: nothing to judge him by
	elif t.emergency:
		work.emergency_stop = true
		if not work.was_emergency: data.emergency_brakes += 1
	work.was_emergency = t.emergency
	var limit := w.speed_limit_for(t)
	var graced: bool = now - w.timed_changed_at <= LIMIT_CHANGE_GRACE
	if w.disruptions != null and w.disruptions.train_limit(t.id) < limit:
		limit = w.disruptions.train_limit(t.id)
		graced = now - w.disruptions.train_limit_since(t.id) <= 60.0 # he has to come down to it from line speed
	var over := v - limit
	if over > SPEED_TOLERANCE and not graced:
		data.speed.over_s += dt
		data.speed.gained += dt * over / maxf(limit, 1.0)
		if over > data.speed.worst:
			# The place costs a walk over the stations: not for every hair's breadth more.
			if over > data.speed.worst + .3 or data.speed.place.is_empty(): data.speed.place = place(w, t)
			data.speed.worst = over; data.speed.limit = limit; data.speed.clock = now
	# How hard it brakes, over a second or two: `older` and `newer` are two earlier looks.
	if dt > COARSE_STEP: work.rough = true
	if v > 0.0:
		if not work.moving:
			work.moving = true; work.rough = dt > COARSE_STEP; work.emergency_stop = t.emergency
			work.peak = 0.0; work.newer = [now, v]; work.older = [now, v]
		if t.controller > 0.0: work.peak = 0.0; work.emergency_stop = false # a new braking begins after power
		if work.newer.is_empty(): work.newer = [now, v]; work.older = [now, v]
		if now - work.newer[0] >= 1.0:
			work.peak = maxf(work.peak, (work.newer[1] - v) / (now - work.newer[0]))
			work.older = work.newer; work.newer = [now, v]
	elif work.moving:
		work.moving = false
		var final := -1.0
		if not work.rough and not work.older.is_empty() and now - work.older[0] > .2: final = work.older[1] / (now - work.older[0])
		work.stop = {final = final, peak = maxf(work.peak, final) if final >= 0.0 else -1.0, emergency = work.emergency_stop}

## The AI, or nobody watched: nothing of its braking is carried into the player's.
func _hands_off(t: Train) -> void:
	var work: Dictionary = data.work
	work.was_emergency = t.emergency
	if work.newer.is_empty() and not work.moving: return
	work.moving = false; work.newer = []; work.older = []; work.peak = 0.0; work.stop = {}

# --- Calls and lateness --------------------------------------------------------------------

func _calls(w: RailWorld, t: Train, tt, mode: String) -> void:
	for guard in data.calls.size() * 2:
		var i: int = data.index
		if i >= tt.stops.size() or i >= data.calls.size(): return
		if data.at:
			if tt.index <= i: return
			_departed(tt, i, mode)
			data.at = false; data.index = i + 1
		elif tt.actual_arrivals[i] >= 0:
			_arrived(w, t, tt, i, mode)
			data.at = true
		elif tt.index > i:
			_missed(tt, i)
			data.index = i + 1
		else: return

func _arrived(w: RailWorld, t: Train, tt, i: int, mode: String) -> void:
	var call: Dictionary = data.calls[i]
	var work: Dictionary = data.work
	var stop: Dictionary = tt.stops[i]
	call.arr = float(tt.actual_arrivals[i])
	call.booked_arr = tt.planned_arrival(i); call.booked_dep = tt.planned_departure(i)
	call.result = "served"
	call.by = mode if mode != DRIVEN or work.hands >= HANDS_ON else AUTO
	if t.path[0].edge == stop.block: call.offset = (t.head_s - float(stop.s)) * int(stop.direction)
	if call.by == DRIVEN and not work.stop.is_empty():
		call.final = work.stop.final; call.peak = work.stop.peak; call.emergency = work.stop.emergency
	work.stop = {}
	_settle_run(maxf(0.0, call.arr - call.booked_arr))
	_end_wait()
	work.stand = _stand(); work.clear = 0.0

func _departed(tt, i: int, mode: String) -> void:
	var call: Dictionary = data.calls[i]
	call.dep = float(tt.actual_departures[i])
	call.left_by = mode
	if tt.stops[i].get("unserved", false): call.result = "unserved"
	elif call.result.is_empty(): call.result = "served"
	if mode == DRIVEN and call.booked_dep - call.dep > EARLY: call.early = call.booked_dep - call.dep
	_settle_stand(maxf(0.0, call.dep - call.booked_dep))
	_end_wait()
	data.work.leg = {rail = 0.0, driven = 0.0, auto = 0.0}
	data.work.recover = 0.0 # getting away from a stop is part of the booking
	data.work.clear = 0.0

## Run through without a stop that counts. The run goes on: its cost shows at the next call.
func _missed(_tt, i: int) -> void:
	var call: Dictionary = data.calls[i]
	call.result = "missed"
	call.by = DRIVEN if _driven_share() > .5 else AUTO

func _driven_share() -> float:
	var leg: Dictionary = data.work.leg
	var total: float = leg.driven + leg.auto
	return leg.driven / total if total > 0.0 else 0.0

## The change in lateness over a run: the signals' cost first, then by who drove.
func _settle_run(late: float) -> void:
	var change: float = late - data.base
	var share := _driven_share()
	data.base = late
	if change <= 0.0:
		data.won.driver -= change * share
		data.won.auto -= change * (1.0 - share)
		return
	var railway := minf(change, data.work.leg.rail)
	data.lost.railway += railway
	data.lost.driver += (change - railway) * share
	data.lost.auto += (change - railway) * (1.0 - share)

## The change over a stand: the signals', then the driver's (doors opened late, or standing
## on with a clear signal), then the AI's; the rest is station work.
func _settle_stand(late: float) -> void:
	var change: float = late - data.base
	var stand: Dictionary = data.work.stand
	data.base = late
	if change <= 0.0:
		data.won.station -= change
		return
	var railway := minf(change, stand.rail)
	var driver := minf(change - railway, maxf(0.0, stand.doors - DOOR_GRACE) + maxf(0.0, stand.idle - START_GRACE))
	var auto := minf(change - railway - driver, stand.auto)
	data.lost.railway += railway
	data.lost.driver += driver
	data.lost.auto += auto
	data.lost.station += change - railway - driver - auto

# --- Waits and checks ---------------------------------------------------------------------

func _circumstances(w: RailWorld, t: Train, tt, mode: String, dt: float) -> void:
	var work: Dictionary = data.work
	if tt.complete() or data.index >= data.calls.size(): return
	if t.cab.has("incident"): # past a red signal: until control has sent it back, the driver's own time
		work.clear = 0.0; work.recover = 0.0
		if mode == DRIVEN: _wait(w, t, "driver", "control", "", mode, dt)
		else: _end_wait()
		return
	if t.speed >= .1:
		_end_wait(); work.clear = 0.0
		_running(w, t, tt, dt)
		return
	var ahead := w.next_signal(t)
	var red: bool = not ahead.is_empty() and w.is_red(ahead.id)
	if data.at:
		var p: Dictionary = t.passengers
		var stand: Dictionary = work.stand
		if mode == DRIVEN and p.get("door_call", -1) == tt.index and p.get("visit", -1) != tt.index:
			stand.doors += dt
			if stand.doors > DOOR_GRACE: _wait(w, t, "driver", "doors", "", mode, dt)
		elif w.clock_seconds() < tt.release_time(): _end_wait() # booked time, or passengers still at the doors
		elif red:
			stand.rail += dt; work.recover = RECOVERY
			_wait_at_signal(w, t, mode, dt)
		elif mode != DRIVEN:
			if not Passengers.departure_blocked(t): stand.auto += dt
			_end_wait()
		elif not Passengers.departure_blocked(t) or p.get("held", false):
			stand.idle += dt
			if stand.idle > START_GRACE: _wait(w, t, "driver", "clear", "", mode, dt)
		return
	if tt.missed_stop: # beyond a call that did not count: the way on waits for the driver's choice
		if mode == DRIVEN: _wait(w, t, "driver", "missed", "", mode, dt)
		return
	if red:
		work.leg.rail += dt; work.clear = 0.0; work.recover = RECOVERY
		_wait_at_signal(w, t, mode, dt)
		return
	work.clear += dt
	if work.recover > 0.0 and work.clear <= CLEAR_GRACE: work.leg.rail += dt
	elif mode == DRIVEN: _wait(w, t, "driver", "clear", "", mode, dt)
	else: _end_wait()

## Slowed by the signals: the time it costs against the speed the line allows, until that
## speed is regained. Not for a signal beyond the next booked stop.
func _running(w: RailWorld, t: Train, tt, dt: float) -> void:
	var work: Dictionary = data.work
	var free := minf(w.speed_limit_for(t), t.max_speed)
	if free <= 0.0 or t.speed >= free * .95:
		work.recover = 0.0
		return
	var ahead := w.next_signal(t)
	if not ahead.is_empty():
		var near := maxf(800.0, t.speed * t.speed / .6)
		if ahead.distance < near:
			var shown := w.aspect(ahead.id)
			if (shown == RailWorld.Aspect.RED or (shown == RailWorld.Aspect.YELLOW and ahead.distance < near * .5)) \
					and w._stop_distance(t.path[0].edge, t.path[0].dir, t.head_s, tt.stops[tt.index], []) > ahead.distance:
				work.recover = RECOVERY
				work.leg.rail += dt * (1.0 - t.speed / free)
				return
	if work.recover <= 0.0: return
	if t.speed >= free * RECOVERED: work.recover = 0.0; return
	work.recover -= dt
	work.leg.rail += dt * (1.0 - t.speed / free)

func _wait_at_signal(w: RailWorld, t: Train, mode: String, dt: float) -> void:
	var hold: Dictionary = w.dispatch_holds.get(t.id, {})
	var other: Train = w.trains.get(str(hold.get("other", "")))
	if other != null:
		_wait(w, t, "railway", str(hold.get("kind", "")), "%s (%s)" % [other.service_name, other.id], mode, dt)
		return
	if w.dispatcher().operator_holds.has(t.id) and not (w.dispatcher().operator_holds[t.id] is String): # (a disruption's own mark is a text)
		_wait(w, t, "desk", "desk", "", mode, dt)
		return
	# "Expect a wait here until <name> (<id>) crosses" or "clears the section".
	var notice: String = str(w.dispatch_notices.get(t.id, ""))
	if " until " in notice:
		var about := notice.get_slice(" until ", 1)
		for ending in [["crosses", "crossing"], ["clears the section", "traffic"]]:
			if about.ends_with(ending[0]):
				_wait(w, t, "railway", ending[1], about.trim_suffix(ending[0]).strip_edges(), mode, dt)
				return
	_wait(w, t, "railway", "signal", "", mode, dt)

## One stand is one wait for each party to it. A reason learnt later (the other train's name)
## replaces a bare red signal.
func _wait(w: RailWorld, t: Train, whose: String, reason: String, about: String, mode: String, dt: float) -> void:
	var wait: Dictionary = data.work.wait
	if wait.is_empty() or wait.whose != whose:
		_end_wait()
		data.work.wait = {clock = data.clock - dt, place = place(w, t), seconds = dt, whose = whose, reason = reason, about = about, by = mode}
		return
	wait.seconds += dt
	if wait.reason == "signal" and reason != "signal": wait.reason = reason; wait.about = about

func _end_wait() -> void:
	var wait: Dictionary = data.work.wait
	if wait.is_empty(): return
	if wait.seconds >= WAIT_SHOWN: _keep(data.waits, wait)
	data.work.wait = {}

# --- Overtakes -----------------------------------------------------------------------------

## A pass is a change of order: a train going the same way on the same line that was wholly
## behind is now wholly ahead, or the reverse. Looks may be far apart (a time skip).
func _passes(w: RailWorld, t: Train, mode: String, count: int) -> void:
	var work: Dictionary = data.work
	var lead: Dictionary = work.lead
	var own := _extent(w, t) if t.lifecycle == "active" and not t.path.is_empty() and not t.service_complete else {}
	if own.is_empty():
		work.lead = {}; work.queue = []; work.seen = {}
		return
	var seen: Dictionary = work.seen
	for n in mini(count, work.queue.size()):
		var other: Train = w.trains.get(work.queue.pop_back())
		if other == null or other.lifecycle != "active" or other.id == t.id or other.service_complete or not other.depot.is_empty(): continue
		var row := _extent(w, other)
		if row.is_empty() or row.way != own.way or row.slot != own.slot: continue
		var side := 0
		if row.back > own.front: side = 1
		elif own.back > row.front: side = -1
		var before: int = lead.get(other.id, 0)
		if side == 0: side = before # alongside: as it was, until one is clear
		elif before == -side:
			# Overtaken while standing at a red signal nobody gave a reason for: that was the reason.
			if side == 1 and work.wait.get("reason", "") == "signal":
				work.wait.reason = "overtake"; work.wait.about = "%s (%s)" % [other.service_name, other.id]
			_keep(data.passes, {clock = data.clock, other = other.id, name = other.service_name,
				kind = "overtaken" if side == 1 else "overtook", place = place(w, t), by = mode})
		if side != 0: seen[other.id] = side
	# All looked at: trains no longer there, or gone another way, are forgotten.
	if work.queue.is_empty(): work.lead = seen; work.seen = {}

static func _others(w: RailWorld) -> Array:
	var ids := []
	for id: String in w.trains:
		if w.trains[id].lifecycle == "active": ids.append(id)
	return ids

## Where a train is on its line's axis, measured the way it is going: {front, back, way, slot}.
## Empty while it lies across two lines.
static func _extent(w: RailWorld, t: Train) -> Dictionary:
	var head := MapState.point(w, t.path[0].edge, t.head_s).x
	var e: Dictionary = w.graph.edges[t.path[0].edge]
	var from: float = e.get("chainage_start", w.graph.nodes[e.a].pos.x)
	var to: float = e.get("chainage_end", w.graph.nodes[e.b].pos.x)
	var way := int(signf(to - from)) * int(t.path[0].dir)
	var slot := Frames.slot(head)
	# The tail by length alone, but across a junction from the track it is on.
	if t.path.size() > 1:
		var last: Dictionary = w.graph.edges[t.path[-1].edge]
		if Frames.slot(float(last.get("chainage_start", head))) != slot: return {}
	return {front = head * way, back = head * way - t.length, way = way, slot = slot}

# --- Places ----------------------------------------------------------------------------------

## Where the train is, in words: "at X", "near X" or "between X and Y".
static func place(w: RailWorld, t: Train) -> String:
	if t.path.is_empty(): return ""
	for st: Dictionary in w.stations:
		if t.path[0].edge in st.get("platform_tracks", []): return "at " + str(st.name)
	var here := MapState.point(w, t.path[0].edge, t.head_s).x
	var slot := Frames.slot(here)
	var below := {}; var above := {}
	for st: Dictionary in w.stations:
		var s: float = st.get("s", st.origin.x)
		if Frames.slot(s) != slot: continue
		if s <= here and (below.is_empty() or s > below.s): below = {s = s, name = str(st.name)}
		if s > here and (above.is_empty() or s < above.s): above = {s = s, name = str(st.name)}
	if below.is_empty() and above.is_empty(): return "on the line"
	var nearest: Dictionary = above if below.is_empty() or (not above.is_empty() and above.s - here < here - below.s) else below
	if absf(nearest.s - here) < 1500.0 or below.is_empty() or above.is_empty(): return "near " + nearest.name
	return "between %s and %s" % [below.name, above.name]

# --- The end -----------------------------------------------------------------------------------

## How the service has ended: "boundary" (the whole train beyond the map), "terminus" (its last
## call made) or "" while it runs.
func ended(w: RailWorld) -> String:
	var t: Train = w.trains.get(data.service)
	if t == null: return "removed"
	if t.lifecycle == "exited": return "boundary"
	if t.lifecycle == "active" and not t.service_complete: return ""
	return "" if data.calls[-1].kind == "pass" else "terminus"

## Passengers still have to leave the train (its doors are the driver's, docs/doors.md): the
## last call is not settled yet.
func unloading(w: RailWorld) -> bool:
	var t: Train = w.trains.get(data.service)
	if t == null or t.passengers.is_empty() or t.lifecycle != "active": return false
	var tt = service_timetable(t)
	if tt == null or t.depot.get("phase", "") in Passengers.DEPOT_PHASES: return false
	return t.passengers.visit != tt.index or Passengers.departure_blocked(t)

## The record as a report: what happened, without the recorder's own working. `end`: how it
## ended, or "" for a journey still running.
func report(w: RailWorld, end: String) -> Dictionary:
	var result := data.duplicate(true)
	var wait: Dictionary = data.work.wait
	if not wait.is_empty() and wait.seconds >= WAIT_SHOWN: _keep(result.waits, wait.duplicate(true))
	result.erase("work")
	if w.disruptions != null: Trouble.into(result, w)
	var t: Train = w.trains.get(data.service)
	result.end = {kind = end, clock = data.clock, place = place(w, t) if t != null and t.lifecycle != "exited" else ""}
	result.end_late = data.base
	if t != null:
		var tt = service_timetable(t)
		if end == "terminus" and tt != null and Passengers.unserved(t, tt.index): result.calls[-1].result = "unserved"
		var p := Passengers.snapshot(t)
		if not p.is_empty():
			result.passengers = {carried = int(t.passengers.get("initial", 0)) + int(p.boarded), boarded = int(p.boarded), alighted = int(p.alighted), aboard = int(p.onboard)}
	return result
