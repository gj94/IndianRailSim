extends RefCounted
## Who stands on which platform and when, from the running day as it was made: its last
## five-minute state holds what every train really did. A journey starts from a state of the
## same run, so for the platform it starts at this is what the player will meet.
## Trains that only pass through are not in it; the loader waits for those (start.gd).
const Rules := preload("res://game/custom/rules.gd")
const Times := preload("res://persistence/railway_times.gd")
const State := preload("res://persistence/prepared_state.gd")
## An ended train is taken to keep its platform this long, unless another came to it sooner.
const AFTER_END := 1200.0
## The dispatcher keeps a road for a train some minutes before it comes.
const AFTER_DEPARTURE := 300.0
## How far ahead a free time is looked for (seconds).
const LOOK_AHEAD := 4 * 3600

static var _kept := {}
static var _lock := Mutex.new()

## {ok, reason, held: {road: [[from, to, train], ...]}, clocks: [the states' clocks], ids: {train: true}}. Any thread.
static func of_day(day: Dictionary) -> Dictionary:
	_lock.lock()
	if _kept.get("folder", "") != str(day.times): _kept = _read(day)
	var out := _kept
	_lock.unlock()
	return out

## The railway would not let a train in at `road` for this departure (start.gd): known to the checks from now on.
static func refuse(day: Dictionary, road: String, departure: float, by: String) -> void:
	var now := of_day(day)
	if not now.ok: return
	_lock.lock()
	# A new table: the page may be reading the old one.
	_kept = now.duplicate(); _kept.held = now.held.duplicate()
	var rows: Array = now.held.get(road, []).duplicate()
	rows.append([departure - Rules.EARLIEST_STATE, departure + 60.0, by, false]); rows.sort()
	_kept.held[road] = rows
	_lock.unlock()

static func _read(day: Dictionary) -> Dictionary:
	var found := Times.catalogue(day.times)
	if not found.ok: return {ok = false, reason = found.reason}
	var states: Array = found.data.states
	var last := State.read(str(day.times).path_join(states[-1].file))
	if not last.ok: return {ok = false, reason = last.reason}
	var out := table(last.data.trains)
	out.merge({ok = true, reason = "", folder = str(day.times), clocks = states.map(func(s): return float(s.clock))})
	return out

static func table(trains: Array) -> Dictionary:
	var held := {}; var ids := {}
	for t: Dictionary in trains:
		ids[str(t.id)] = true
		var tt = t.get("completed_timetable")
		if tt == null: tt = t.get("timetable")
		if tt == null: continue
		var end: int = tt.stops.size() - 1
		for i in tt.stops.size():
			var arrived := float(tt.actual_arrivals[i]); var left := float(tt.actual_departures[i])
			if i == 0 and arrived < 0.0: arrived = (left if left >= 0.0 else float(tt.departure)) - Rules.EARLIEST_STATE
			if arrived < 0.0: continue
			if i == end: left = arrived + AFTER_END
			elif left < 0.0: left = INF
			var road := str(tt.stops[i].block)
			if not held.has(road): held[road] = []
			held[road].append([arrived, left, str(t.id), i == end])
	for road: String in held:
		var rows: Array = held[road]
		rows.sort()
		for k in rows.size() - 1:
			if rows[k][3]: rows[k][1] = maxf(rows[k][0], minf(rows[k][1], rows[k + 1][0] - 1.0))
	return {held = held, ids = ids}

## The clock of the state a departure is started from, -1 when the day has none that early.
static func state_before(clocks: Array, departure: float) -> float:
	var found := -1.0
	for c: float in clocks:
		if c > departure - Rules.EARLIEST_STATE: break
		found = c
	return found

## The first train in the way of a departure from `road`: [from, to, train, ended] or [].
static func in_the_way(day: Dictionary, road: String, departure: float) -> Array:
	var from := departure - Rules.EARLIEST_STATE # a train that leaves after the state but before this is waited for
	for row: Array in day.held.get(road, []):
		if row[1] > from and row[0] < departure + AFTER_DEPARTURE: return row
	return []

## The next minute (seconds) at which `road` is free for a departure, -1 when there is none.
static func next_free(day: Dictionary, road: String, departure: float) -> float:
	for s in range(60, LOOK_AHEAD, 60):
		if departure + s >= 86400.0: break
		if in_the_way(day, road, departure + s).is_empty(): return departure + s
	return -1.0

## How long `road` stays free after a departure at that time (the next train's arrival), INF for the rest of the day.
static func free_until(day: Dictionary, road: String, departure: float) -> float:
	for row: Array in day.held.get(road, []):
		if row[0] >= departure: return row[0]
	return INF
