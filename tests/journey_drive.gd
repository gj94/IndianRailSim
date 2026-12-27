extends RefCounted
## A driver for headless journeys: the train is driven by hand (`automatic` false) through its
## handle, well or badly, on the coast line. Used by test_journey_record.gd.
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const Record := preload("res://game/journey_record.gd")
const Rules := preload("res://game/journey_assessment.gd")
const STEP := .1

var w: RailWorld
var t: Train
var record := Record.new()
var recording := true
var mode := "driven"
## The first call left at which the driver shuts off nothing and runs through (-1: none).
var run_through := -1
var rough := false
var hand_on: Hand

## K1 of the built-in coast traffic, alone on the line, booked for its first `calls` calls.
func _init(calls: int = 5, minutes_each: float = 0.0) -> void:
	w = Kerala.build_traffic()
	for id in w.trains.keys():
		if id != "K1": w.trains.erase(id)
	t = w.trains.K1
	var stops := []
	for stop: Dictionary in t.timetable.stops.slice(0, calls):
		stops.append({name = stop.name, block = stop.block, direction = stop.direction, position_m = stop.s,
			minutes_from_origin = stop.minutes_from_origin + minutes_each * stops.size(), dwell_minutes = stop.dwell_minutes})
	var set_up := w.set_timetable("K1", {departure = "08:00", stops = stops})
	assert(set_up.ok, set_up.reason)
	w.dispatcher().enabled = true
	hand_on = Hand.new(w, t)
	hand()

## By hand from now on.
func hand() -> void:
	mode = "driven"; t.automatic = false; w.dispatcher().manual_service = t.id

func ai() -> void:
	mode = "auto"; t.automatic = true

func begin(note: String = "") -> void:
	record.begin(w, t.id, note)

func step() -> void:
	if not t.automatic: _drive()
	w.step(STEP)
	if recording: record.observe(w, mode)

func run(seconds: float) -> void:
	for i in roundi(seconds / STEP): step()

## Until the service ends, or `limit` railway seconds pass.
func finish(limit: float = 7200.0) -> bool:
	var until := w.clock_seconds() + limit
	while w.clock_seconds() < until:
		if t.service_complete: return true
		step()
	return false

func report(end: String = "terminus") -> Dictionary:
	var result := record.report(w, end)
	result.finished_at = "2026-12-22 10:00:00"
	result.assessment = Rules.assess(result)
	return result

func _drive() -> void:
	if t.timetable != null and not t.service_complete and rough and not t.emergency and not t.timetable.missed_stop and not t.timetable.at_stop: _roughly(t.timetable)
	else:
		hand_on.w = w; hand_on.t = t # another railway after a load
		hand_on.drive(STEP, rough)

## The good driver on any train of any railway: drives as the AI does, through the same handle.
class Hand:
	var w: RailWorld
	var t: Train
	var acknowledges := true
	var _hold := 0.0

	func _init(world: RailWorld, train: Train) -> void:
		w = world; t = train

	## Before each step of `dt`. `heedless`: away from a stop whatever the signal shows.
	func drive(dt: float, heedless: bool = false) -> void:
		if w.cab != null and acknowledges: w.cab.acknowledge(t) # the warnings of the cab (game/cab_protection.gd)
		var tt = t.timetable
		if tt == null or t.service_complete: t.controller = -1.0; return
		if t.emergency:
			t.controller = -1.0
			if t.speed <= 0.0: w.release_emergency(t.id)
			return
		if tt.missed_stop:
			tt.skip_missed_stop()
			return
		if tt.at_stop:
			t.controller = -1.0
			if w.clock_seconds() < tt.release_time() + 1.0: return
			var ahead := w.next_signal(t)
			if heedless or ahead.is_empty() or not w.is_red(ahead.id): t.controller = 1.0
			return
		# At speed the handle is moved five times a second (the search is dear).
		_hold -= dt
		if _hold > 0.0 and t.speed > 8.0: return
		_hold = .2
		w._drive_automatic(t, dt)

## Over the limit, full brake late, and straight through one call.
func _roughly(tt) -> void:
	var stop: Dictionary = tt.stops[tt.index]
	var distance := w._stop_distance(t.path[0].edge, t.path[0].dir, t.head_s, stop, [])
	var allowed := w.speed_limit_for(t) + 20.0 / 3.6
	if tt.index != run_through and is_finite(distance): allowed = minf(allowed, sqrt(maxf(0.0, 2.0 * t.service_decel * .92 * distance)))
	if t.speed < .3 and distance < 2.0 and tt.index != run_through: t.controller = -1.0
	else: t.controller = -1.0 if t.speed > allowed else (1.0 if t.speed < allowed - 1.0 else 0.0)
