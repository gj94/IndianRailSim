extends RefCounted
## One scheduled working. Offsets always reference the PLANNED origin time.
## A stop is acknowledged only at a stand in its block at its stopping marker.
const Clock := preload("res://sim/world_clock.gd")
const Reversal := preload("res://sim/reversal.gd")

var departure := 0.0
var stops: Array = []
var index := 0
var at_stop := true
var actual_arrivals: Array[float] = []
var actual_departures: Array[float] = []
var missed_stop := false
var passenger_release := 0.0 # physical exchange/door completion, absolute world seconds

func configure(definition: Dictionary, world, train: Train) -> Dictionary:
	var value = definition.get("departure", "")
	if not value is String:
		return _error("Departure must be a 24-hour HH:MM or HH:MM:SS time")
	var parsed := Clock.parse_time(value)
	var day_value = definition.get("day", 1)
	if parsed < 0 or not _number(day_value) or float(day_value) < 1 or float(day_value) != floorf(float(day_value)):
		return _error("Invalid departure time or day (day 1 is the first world day)")
	departure = (int(day_value) - 1) * Clock.DAY + parsed
	var entries = definition.get("stops", [])
	if not entries is Array or entries.size() < 2:
		return _error("A timetable needs an origin and at least one destination stop")
	var previous_departure := -1.0
	for i in entries.size():
		var raw = entries[i]
		if not raw is Dictionary:
			return _error("Each stop must be an object")
		var block = raw.get("block", "")
		var offset = raw.get("minutes_from_origin", -1)
		# A call with `reverse: true` changes the train's direction there
		# (docs/reversing.md): its dwell is at least the stock's reversal time.
		var reverse = raw.get("reverse", false)
		if not reverse is bool:
			return _error("Stop reverse must be true or false")
		var reverse_minutes = 0.0
		if reverse:
			if i == 0 or i == entries.size() - 1:
				return _error("A train reverses only at an intermediate call: " + str(block))
			reverse_minutes = raw.get("reverse_minutes", definition.get("reverse_minutes", Reversal.default_minutes(train)))
			if not _number(reverse_minutes) or float(reverse_minutes) < 0:
				return _error("Reversal minutes must be a finite non-negative number")
		var dwell = raw.get("dwell_minutes", (maxf(1.0, float(reverse_minutes)) if reverse else 1.0) if i > 0 and i < entries.size() - 1 else 0.0)
		var dir = raw.get("direction", train.path[0].dir)
		if not block is String or not world.graph.edges.has(block):
			return _error("Unknown stop block: " + str(block))
		if world.depots.has(block):return _error("Depot berths are assigned by empty-stock dispatch, not passenger calls: "+block)
		if not _number(offset) or not _number(dwell) or float(offset) < 0 or float(dwell) < 0:
			return _error("Stop and dwell minutes must be finite non-negative numbers")
		if not _number(dir) or float(dir) not in [-1.0, 1.0]:
			return _error("Stop direction must be +1 or -1")
		var boundary_issue: String=preload("res://sim/boundary_services.gd").stop_reason(world,raw,i,entries.size())
		if not boundary_issue.is_empty():return _error(boundary_issue)
		if (i == 0 and float(offset) != 0) or (i > 0 and float(offset) <= stops[-1].minutes_from_origin) or float(offset) < previous_departure:
			return _error("Origin must be +0 min; later stops must follow prior stops and dwell times")
		if i == 0 and (block != train.path[0].edge or int(dir) != train.path[0].dir):
			return _error("Origin block and direction must match the placed train")
		var position: float = world.graph.exit_s(block, dir) - dir * 7.0
		for sig in world.signals.values():
			if sig.edge == block and sig.dir == dir:
				position = sig.s - dir * 6.0
		if world.scenery.get("geographic",false):position=preload("res://sim/berth_clearance.gd").marker(world,train,block,dir)
		if raw.has("position_m"):
			if not _number(raw.position_m):
				return _error("Stopping position must be a finite number")
			position = float(raw.position_m)
		var length: float = world.graph.edges[block].length
		if position < 0 or position > length or absf(position - world.graph.entry_s(block, dir)) < train.length:
			return _error("Stop marker cannot hold the full train in block " + block)
		var clearance: String=preload("res://sim/berth_clearance.gd").reason(world,train,block,position,dir)
		if not clearance.is_empty():return _error(clearance)
		stops.append({block = block, name = str(raw.get("name", block)), direction = int(dir), s = position,
			minutes_from_origin = float(offset), dwell_minutes = float(dwell) if i > 0 else 0.0})
		if raw.has("boundary"):stops[-1].boundary=raw.boundary
		# The platforms the real train uses there (by the station's platform
		# numbers); the dispatcher prefers them when it chooses the road.
		if raw.has("platforms"):
			var platforms = raw.platforms
			if not platforms is Array or platforms.is_empty() or not platforms.all(func(n): return _number(n) and float(n) >= 1 and float(n) == floorf(float(n))):
				return _error("Stop platforms must be a list of platform numbers")
			stops[-1].platforms = platforms.map(func(n): return int(n))
		# The part of the dwell that is a booked hold (rule recover_holds).
		if raw.has("booked_wait_minutes"):
			if not _number(raw.booked_wait_minutes) or float(raw.booked_wait_minutes) < 0.0:
				return _error("Stop booked_wait_minutes must be a number of minutes, zero or more")
			stops[-1].booked_wait_minutes = float(raw.booked_wait_minutes)
		# The trains booked to pass this one at the call (rule booked_passers).
		if raw.has("passers"):
			var passers = raw.passers
			if not passers is Array or not passers.all(func(id): return id is String and not id.is_empty()):
				return _error("Stop passers must be a list of train ids")
			stops[-1].passers = passers.duplicate()
		if reverse:
			if float(dwell) < float(reverse_minutes):
				return _error("The reversal at %s needs a dwell of at least %.1f min" % [stops[-1].name, float(reverse_minutes)])
			if not world.graph.allows(block, -int(dir)):
				return _error("A train cannot reverse on one-way road " + block)
			Reversal.mark(stops[-1], train, float(reverse_minutes))
		previous_departure = float(offset) + stops[-1].dwell_minutes
		actual_arrivals.append(-1.0)
		actual_departures.append(-1.0)
	return {ok = true, reason = ""}

static func _number(value) -> bool:
	return (value is int or value is float) and is_finite(float(value))

func _error(reason: String) -> Dictionary:
	return {ok = false, reason = reason}

## Whether any call reverses (sim/reversal.gd). (No member caches it: a
## timetable's members are what saves and the A/B digest read.)
func reverses() -> bool:
	for stop: Dictionary in stops:
		if stop.has("reverse"): return true
	return false

func planned_arrival(i: int) -> float:
	return departure + stops[i].minutes_from_origin * 60.0

func planned_departure(i: int) -> float:
	return planned_arrival(i) + stops[i].dwell_minutes * 60.0

func release_time() -> float:
	if index == 0:
		return maxf(departure,passenger_release)
	return maxf(passenger_release,maxf(planned_departure(index), actual_arrivals[index] + stand_seconds(index)))

## Rule recover_holds (11 Dec 2026, the user: "a train arriving 5 mins late into a
## 10 min booked stop should only hold for 5 mins. However a minimum of 1 or 2 mins
## stop depending on station size should be there no matter how late"). A late
## train used to stand its whole booked dwell again, a hold booked for an overtake
## or a crossing included (`booked_wait_minutes`, written by the day's planner), so
## it left as late as it came, missed the overtakes booked for it further on and
## stood holds for trains already gone. With this, a train leaves at its booked
## departure if it can, and however late it stands at least MIN_STAND seconds,
## MIN_STAND_MAJOR where the day books two minutes or more of station time (the
## dwell less any hold: the larger stations). The passengers' own time
## (passenger_release) and a reversal's dwell are kept. The dispatcher still holds
## a train for one that is really coming. A train on time is unchanged.
static var recover_holds := true
const MIN_STAND := 60.0
const MIN_STAND_MAJOR := 120.0

## Seconds a train must stand at call i after arriving, whatever the clock.
func stand_seconds(i: int) -> float:
	var dwell: float = stops[i].dwell_minutes * 60.0
	# On single line a booked hold is a crossing: stood in full (trial R2 and R4:
	# late trains leaving their holds early locked the coast line near Cherthala).
	if not recover_holds or stops[i].get("reverse", false) or stops[i].get("single_line", false):return dwell
	var station_time: float = dwell - float(stops[i].get("booked_wait_minutes", 0.0)) * 60.0
	return minf(dwell, MIN_STAND_MAJOR if station_time >= MIN_STAND_MAJOR else MIN_STAND)

func complete() -> bool:
	return at_stop and index == stops.size() - 1

func stop_ahead() -> Dictionary:
	return stops[mini(index + 1, stops.size() - 1)] if at_stop else stops[index]

func skip_missed_stop() -> bool:
	if not missed_stop or at_stop or index>=stops.size()-1:return false
	stops[index].skipped=true
	index+=1
	missed_stop=false
	return true

## `window`, when given, is where the call counts as the range of `ahead` (see
## RailWorld.arrival_window); otherwise within `tolerance` either side of the marker.
func observe(train: Train, now: float, moved: bool, tolerance: float=1.1, window: Vector2=Vector2.INF) -> void:
	if complete():
		return
	if at_stop and moved:
		# A train that has not changed ends at its reversing call has not left it.
		if Reversal.pending(self): return
		actual_departures[index] = now
		# Manual doors (passenger_service.gd): a call left without the doors open
		# long enough is not served; it counts as skipped.
		if preload("res://sim/passenger_service.gd").unserved(train,index):
			stops[index].skipped=true;stops[index].unserved=true
		index += 1
		at_stop = false
		missed_stop = false
	if at_stop:
		return
	var stop: Dictionary = stops[index]
	if train.path[0].edge != stop.block or train.path[0].dir != stop.direction:
		return
	var ahead: float = (stop.s - train.head_s) * stop.direction
	if stop.get("boundary","")=="exit" and ahead<=0 and train.path.size()==1:
		actual_arrivals[index]=now;at_stop=true;missed_stop=false
		return
	if not window.is_finite(): window = Vector2(-tolerance, tolerance)
	if ahead >= window.x and ahead <= window.y and train.speed <= 0.001:
		actual_arrivals[index] = now
		at_stop = true
		missed_stop = false
	elif ahead < window.x:
		missed_stop = true

func row_status(i: int, now: float) -> String:
	if stops[i].get("unserved",false):return "NOT SERVED"
	if stops[i].get("skipped",false):return "SKIPPED"
	if actual_departures[i] >= 0:
		return "Departed " + _deviation(actual_departures[i] - planned_departure(i))
	if actual_arrivals[i] >= 0:
		if i < stops.size() - 1 and now > planned_departure(i) + 1.0:
			return "Held " + _deviation(now - planned_departure(i))
		return ("Arrived " if i == stops.size() - 1 else "At stop ") + _deviation(actual_arrivals[i] - planned_arrival(i))
	if i == index and missed_stop:
		return "MISSED STOP"
	var due := planned_departure(i) if i == 0 else planned_arrival(i)
	return "Overdue " + _deviation(now - due) if now > due + 1.0 else "Scheduled"

func _deviation(seconds: float) -> String:
	if absf(seconds) < 1.0:
		return "on time"
	return "%+.1f min" % (seconds / 60.0)
