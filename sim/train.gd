class_name Train
extends RefCounted
## One train: physics and where it sits on the track graph.
##
## `path` lists the edges the train occupies, head first: [{edge, dir}, ...].
## `head_s` is the head's distance along path[0].edge. The train always moves
## towards its head; reversing swaps head and tail (driving from the other cab).

## Write tracking (perf, exact). `state_revision` grows with every write of the
## id, lifecycle, service_name or dispatch_priority, and with every change of the
## status while the train is not active: all that DispatchEngine's publish reads
## of a train (_published_idle). `core_revision` grows with every assignment of a
## field the native turn keeps between turns (RailTrack's train cache: identity,
## controls, services, physics; with every change of service_complete). Each is
## bumped by its fields' setters, which GDScript runs for every assignment (but
## the default values at construction, the counters' own start), from scripts and
## from Object.set alike (the native turn's writes); the fields are written
## nowhere else. A Dictionary or Array field changed in place is the same value
## (a reference): only a new one is a change. Not saved; kept with the object
## itself, so a cache must key on the object too (a restore makes new trains).
var state_revision := 0
var core_revision := 0
var id: String:
	set(value):
		id = value
		state_revision += 1
		core_revision += 1
var length: float:
	set(value):
		length = value
		core_revision += 1
var path: Array = []:
	set(value):
		path = value
		core_revision += 1
var head_s := 0.0
var speed := 0.0            # m/s, >= 0, towards the head
var odometer := 0.0         # metres travelled in total (for sound: rail joints, etc.)

## Combined power/brake handle, like an EMU master controller:
## +1 full power, 0 coast, -1 full service brake.
var controller := 0.0
var emergency := false:
	set(value):
		emergency = value
		core_revision += 1
var automatic := false:
	set(value):
		# Input can change ownership while paused, before the next sim tick.
		# Cancel here so a quick hand-back cannot revive half a departure pair.
		if automatic and not value:cancel_departure_horns()
		automatic=value
		core_revision += 1
var service_name := "MEMU local":
	set(value):
		service_name = value
		state_revision += 1
var stock_kind := "memu"       # simulation identity; rendering resolves its own assets
var rake_profile := ""         # shared formation identity for geometry, mass, views and audio
var cab_end := 1               # physical driving end, preserved when the head reverses
var can_change_ends := true    # a single locomotive + coaches needs a run-round instead
var destination := "":
	set(value):
		destination = value
		core_revision += 1
## Rewritten on most timetable turns, mostly with the value it holds: an equal
## bool is no change (perf).
var service_complete := false:
	set(value):
		if value != service_complete:
			service_complete = value
			core_revision += 1
var lifecycle := "active": # scheduled off-network / active physical train / stored in depot
	set(value):
		lifecycle = value
		state_revision += 1
## Rewritten on every turn of a train, mostly with the text it holds: equal text
## is no change (perf). Only the status of a train off the map (not active) is
## in its published state.
var status := "Manual driving":
	set(value):
		if value != status:
			status = value
			if lifecycle != "active":state_revision += 1
var timetable = null:          # optional pure-sim timetable working
	set(value):
		timetable = value
		core_revision += 1
var completed_timetable = null: # passenger result retained during empty-stock working
	set(value):
		completed_timetable = value
		core_revision += 1
var depot: Dictionary = {}:     # unloading / working / stabled, separate from passenger completion
	set(value):
		depot = value
		core_revision += 1
var passengers: Dictionary = {}: # journey destinations and timed platform exchanges
	set(value):
		passengers = value
		core_revision += 1
var journey: Dictionary = {} # optional full off-map identity; not route authority
## The state of the cab of a train driven by hand: how far the brake has built up, the
## warnings, an open report to control (RailWorld.cab, docs/disruptions/brakes.md). Empty on
## every train the computer has always driven. Saved when not empty.
var cab: Dictionary = {}
## Transient look-ahead reuse for a cruising AI train (not saved); see
## RailWorld._drive_automatic. Empty means recompute on the next slice.
var lookahead_cache: Dictionary = {}
## Transient (not saved): where this train's remaining calls lie as seen from its
## present position, kept for one instant of the day; see
## dispatch_prediction.arrival_seconds (fast path).
var eta_calls: Dictionary = {}
var forecast_calls: Dictionary = {} # transient: DispatchForecastInput.train's list of remaining calls (fast path)
## Transient passenger-exchange index (not saved); see passenger_service.gd.
## Each door of each coach is a lane of events in time order, with one cursor
## for events begun and one for events finished.
var passenger_events_seen: Array = []
var passenger_lanes: Array = []
var passenger_begun: Array = []
var passenger_ended: Array = []
var passenger_ordered := false
## The earliest exchange time at which a lane has an event to begin or finish
## (-INF: not known). Before it, a pass over the lanes would change nothing.
var passenger_next_due := -INF
var dispatch_priority := 50:   # larger number gets the earliest available route
	set(value):
		dispatch_priority = value
		state_revision += 1
var station_approach: Dictionary = {} # persistent arrival speed ceiling
var horn_sequence := 0
var horn_pending_at := -1.0
var horn_emitted_at := -1.0
var horn_ready_at := -1.0 # both stationary departure calls have finished

func cancel_departure_horns() -> void:
	if horn_pending_at >= 0:
		horn_sequence += 1 # consume the cancelled second cue's reserved sequence
		horn_emitted_at = -1.0
	horn_pending_at = -1.0
	horn_ready_at = -1.0

# Performance — defaults roughly an 8-car Indian Railways MEMU.
var mass := 400000.0:            # kg
	set(value):
		mass = value
		core_revision += 1
var max_power := 2400000.0:      # W at the wheel
	set(value):
		max_power = value
		core_revision += 1
var max_accel := 0.55:           # m/s², traction limit at low speed
	set(value):
		max_accel = value
		core_revision += 1
var drag_factor := 1.0:          # aerodynamic share of running resistance (streamlined units < 1)
	set(value):
		drag_factor = value
		core_revision += 1
var max_speed := 105.0 / 3.6:    # m/s
	set(value):
		max_speed = value
		core_revision += 1
var service_decel := 0.9:        # m/s² at full service brake
	set(value):
		service_decel = value
		core_revision += 1
var emergency_decel := 1.3:      # m/s²
	set(value):
		emergency_decel = value
		core_revision += 1


func _init(train_id: String, train_length: float) -> void:
	id = train_id
	length = train_length


## Acceleration (m/s²) for the current controls and speed.
func acceleration() -> float:
	var a := 0.0
	if emergency:
		a -= emergency_decel
	elif controller > 0.0:
		if speed < max_speed:
			a += controller * traction_acceleration()
	elif controller < 0.0:
		a += controller * service_decel
	# Running resistance (Davis-style: rolling + aerodynamic).
	a -= running_resistance()
	return a


func traction_acceleration() -> float:
	return minf(mass * max_accel, max_power / maxf(speed, 1.0)) / mass


func running_resistance() -> float:
	return 0.006 + 0.00004 * drag_factor * speed * speed


func update_speed(dt: float) -> void:
	speed = maxf(0.0, speed + acceleration() * dt)


## Metres needed to stop from the current speed at full service brake.
func braking_distance() -> float:
	return speed * speed / (2.0 * service_decel)


## Moves the head `d` metres forward. Returns {} normally, or
## {buffer = true} if the head reached a buffer stop (train is stopped there),
## plus `entered` (edges newly entered, as {edge, dir, switch, against}).
func advance(graph: TrackGraph, d: float) -> Dictionary:
	var result := {entered = []}
	var remaining := d
	odometer += d
	while remaining > 0.0:
		var seg: Dictionary = path[0]
		var end_s := graph.exit_s(seg.edge, seg.dir)
		var to_end := absf(end_s - head_s)
		if remaining <= to_end:
			head_s += seg.dir * remaining
			remaining = 0.0
		else:
			remaining -= to_end
			var nxt := graph.next(seg.edge, seg.dir)
			if nxt.is_empty():
				head_s = end_s
				speed = 0.0
				odometer -= remaining   # didn't actually travel past the buffer
				result.buffer = true
				break
			path.push_front({edge = nxt.edge, dir = nxt.dir})
			head_s = graph.entry_s(nxt.edge, nxt.dir)
			result.entered.append(nxt)
	_trim_tail(graph)
	return result


## Drops edges from the end of `path` that the tail has fully left.
func _trim_tail(graph: TrackGraph) -> void:
	var remaining := length
	for i in path.size():
		var avail := _available_behind(graph, i)
		if remaining <= avail:
			path.resize(i + 1)
			return
		remaining -= avail


## Length of path[i] that lies behind the head point.
func _available_behind(graph: TrackGraph, i: int) -> float:
	var seg: Dictionary = path[i]
	if i == 0:
		return absf(head_s - graph.entry_s(seg.edge, seg.dir))
	return graph.edges[seg.edge].length


## Point `back` metres behind the head, following the occupied path.
## Returns {edge, dir, s}. Clamps to the last path edge if `back` overshoots.
func locate_behind(graph: TrackGraph, back: float) -> Dictionary:
	var remaining := back
	for i in path.size():
		var seg: Dictionary = path[i]
		var avail := _available_behind(graph, i)
		var from_s: float = head_s if i == 0 else graph.exit_s(seg.edge, seg.dir)
		if remaining <= avail or i == path.size() - 1:
			return {edge = seg.edge, dir = seg.dir, s = from_s - seg.dir * minf(remaining, avail)}
		remaining -= avail
	return {}


## Swap ends: the tail becomes the head. Only allowed at a stand.
func reverse(graph: TrackGraph) -> bool:
	if speed > 0.01 or not can_change_ends:
		return false
	var tail := locate_behind(graph, length)
	var new_path := []
	for i in range(path.size() - 1, -1, -1):
		new_path.append({edge = path[i].edge, dir = -path[i].dir})
	path = new_path
	head_s = tail.s
	cab_end = 3 - cab_end
	controller = minf(controller, 0.0)
	return true


## Turn back at a stand for a reversing call (sim/reversal.gd): the tail
## becomes the head. `change_cab`: the driver changes ends (cab_end flips); a
## locomotive run-round keeps the leading cab, the locomotive now at the new front.
func turn_back(graph: TrackGraph, change_cab: bool) -> bool:
	if speed > 0.01:
		return false
	var tail := locate_behind(graph, length)
	var new_path := []
	for i in range(path.size() - 1, -1, -1):
		new_path.append({edge = path[i].edge, dir = -path[i].dir})
	path = new_path
	head_s = tail.s
	if change_cab:
		cab_end = 3 - cab_end
	controller = minf(controller, 0.0)
	return true


func occupies(edge_id: String) -> bool:
	for seg in path:
		if seg.edge == edge_id:
			return true
	return false
