extends RefCounted
## Bounded running-time estimates, in simulation seconds. No rendering or wall clock.

## Typical running speed for estimates: about 85% of the train's own cap, up
## to the 130 km/h line (R62). A Vande Bharat (130) is seen closing on a
## 110 km/h train; before R62 every train was assumed to run at 90.
static func cruise(t: Train) -> float:
	return minf(t.max_speed, 130.0 / 3.6) * .85

static func travel_seconds(distance: float, speed: float, limit: float, accel: float) -> float:
	if not is_finite(distance): return INF
	if distance <= 0: return 0.0
	var v := maxf(1.0, limit)
	var initial := clampf(speed, 0.0, v)
	var a := maxf(.08, accel * .65)
	var ramp := (v * v - initial * initial) / (2 * a)
	if distance <= ramp: return (sqrt(initial * initial + 2 * a * distance) - initial) / a
	return (v - initial) / a + (distance - ramp) / v

static func chainage(w, t: Train) -> float:
	var e: Dictionary = w.graph.edges[t.path[0].edge]
	if e.has("chainage_start"):
		return lerpf(e.chainage_start, e.chainage_end, t.head_s / e.length)
	return w.graph.position(t.path[0].edge, t.head_s).x

static func arrival_seconds(w, t: Train, target: float) -> float:
	var at := chainage(w, t)
	var frames: Array = w.scenery.get("frames", [])
	target = preload("res://sim/line_frames.gd").seen(frames, target, at)
	var direction: int = t.path[0].dir
	var distance := (target - at) * direction
	if distance < -t.length - 500: return INF
	if absf(target - at) < 500: return 0.0
	var limit := cruise(t)
	var seconds := travel_seconds(maxf(0, distance), t.speed, limit, t.max_accel)
	var tt = t.timetable
	if tt == null: return seconds
	if tt.at_stop: seconds += maxf(0, tt.release_time() - w.clock_seconds())
	var slowed: int = w.disruptions.slow.version if w.disruptions != null else 0
	if RailWorld.native_core or slowed > 0:
		# Fast path: the dispatcher asks this for one train against many targets
		# at the same instant (priority_dispatch.conflict, about 400 times a
		# cycle). Where the train's remaining calls lie, and what each adds, does
		# not depend on the target, so it is worked out once per instant.
		var calls := remaining_calls(w, t, at, frames, limit)
		var first: int = tt.index + (1 if tt.at_stop else 0)
		var fast_seconds := seconds
		var places: PackedFloat64Array = calls.places; var adds: PackedFloat64Array = calls.adds
		for k in places.size():
			if (target - places[k]) * direction <= 500: break
			if (places[k] - at) * direction <= 100: continue
			fast_seconds += adds[k]
		if not RailWorld.verify_native or slowed > 0: return fast_seconds
		var scripted := seconds
		var fresh := call_places(w, t, at, frames, first)
		for i in range(first, tt.stops.size()):
			var stop: Dictionary = tt.stops[i]
			var s: float = fresh[i - first]
			if (target - s) * direction <= 500: break
			if (s - at) * direction <= 100: continue
			scripted += INF if stop.get("reverse", false) and not stop.get("reversed", false) else stop.dwell_minutes * 60 + limit / maxf(.1, t.max_accel) * .5 + limit / maxf(.1, t.service_decel) * .5
		if scripted != fast_seconds:
			RailWorld.native_mismatches += 1
			push_error("Fast path differs from the script: arrival estimate for " + t.id)
		return fast_seconds
	# Include intervening passenger calls; a distant fast train which is still
	# serving several stops must not be treated as a non-stop express.
	var from_call: int = tt.index + (1 if tt.at_stop else 0)
	var on_way := call_places(w, t, at, frames, from_call)
	for i in range(from_call, tt.stops.size()):
		var stop: Dictionary = tt.stops[i]
		var s: float = on_way[i - from_call]
		if (target - s) * direction <= 500: break
		if (s - at) * direction <= 100: continue
		# Beyond a reversal still to be made the train is not on its way (sim/reversal.gd).
		seconds += INF if stop.get("reverse", false) and not stop.get("reversed", false) else stop.dwell_minutes * 60 + limit / maxf(.1, t.max_accel) * .5 + limit / maxf(.1, t.service_decel) * .5
	return seconds

## Fast path only: where a timetabled train's remaining calls lie on its own
## axis and what each adds to an arrival estimate (`Train.eta_calls`), kept
## while nothing it is made from changes.
##
## Kept across instants (perf): the calls' places (LineFrames.calls_seen) depend on
## `at` only through which side of its line's junctions it lies (_side) and on the
## train's direction, and what a call adds does not depend on
## the train's position or the time at all. Of the calls themselves only the next
## one is ever changed in place (a platform change, which also empties this
## table), and a call passed, a skipped call or a new timetable changes `first`,
## `count` or the table itself; so everything a table is made from is in the
## check below, and a kept table is the one a fresh walk would make.
static func remaining_calls(w, t: Train, at: float, frames: Array, limit: float) -> Dictionary:
	var tt = t.timetable
	var calls: Dictionary = t.eta_calls
	var first: int = tt.index + (1 if tt.at_stop else 0)
	# The dispatcher can move the next call to another road within the same
	# instant (a platform change), so that call's road and marker are part of
	# what the kept table is checked against.
	var next_road: String = tt.stops[first].block if first < tt.stops.size() else ""
	var next_marker: float = tt.stops[first].s if first < tt.stops.size() else 0.0
	var side: int = _side(frames, at) * 2 + (1 if t.path[0].dir > 0 else 0)
	# Slow stretches on its way (disruptions/slow_table.gd) are part of the table: another number, another table.
	var slowed: int = w.disruptions.slow.version if w.disruptions != null else 0
	if calls.is_empty() or calls.slowed != slowed or calls.side != side or not _same_frames(calls.frames, frames) or calls.first != first or not is_same(calls.table, tt) or calls.limit != limit or calls.count != tt.stops.size() or calls.road != next_road or calls.marker != next_marker or calls.accel != t.max_accel or calls.decel != t.service_decel:
		var places := call_places(w, t, at, frames, first); var adds := PackedFloat64Array()
		for i in range(first, tt.stops.size()):
			var call: Dictionary = tt.stops[i]
			# Beyond a reversal still to be made the train is not on its way (sim/reversal.gd).
			adds.append(INF if call.get("reverse", false) and not call.get("reversed", false) else call.dwell_minutes * 60 + limit / maxf(.1, t.max_accel) * .5 + limit / maxf(.1, t.service_decel) * .5)
		if slowed > 0:
			var with_slow: Array = w.disruptions.slow.into(w, t, first, limit, places, adds)
			places = with_slow[0]; adds = with_slow[1]
		calls = {slowed = slowed, side = side, frames = frames, first = first, table = tt, limit = limit, count = tt.stops.size(), road = next_road, marker = next_marker,
			accel = t.max_accel, decel = t.service_decel, places = places, adds = adds}
		t.eta_calls = calls
	return calls

## Where the calls from number `first` on lie, on the train's axis: each the booked way
## on from the one before (LineFrames.calls_seen).
static func call_places(w, t: Train, at: float, frames: Array, first: int) -> PackedFloat64Array:
	const Reversal := preload("res://sim/reversal.gd")
	var tt = t.timetable
	var calls := []
	for i in range(first, tt.stops.size()):
		var call: Dictionary = tt.stops[i]
		var road: Dictionary = w.graph.edges[call.block]
		var turns: bool = Reversal.is_reversal(call)
		calls.append([lerpf(road.get("chainage_start", 0.0), road.get("chainage_end", 0.0), call.s / road.length),
			int(call.depart_direction) if turns else int(call.direction), turns])
	# Standing at a reversing call before its driver changes ends, it leaves the other way.
	var direction: int = t.path[0].dir
	if Reversal.pending(tt) and t.path[0].edge == tt.stops[tt.index].block: direction = int(tt.stops[tt.index].depart_direction)
	return preload("res://sim/line_frames.gd").calls_seen(frames, at, direction, calls)

## What LineFrames.calls_seen reads of the train's position: which side of its line's
## junction points it lies (LineFrames.side).
static func _side(frames: Array, from: float) -> int:
	return preload("res://sim/line_frames.gd").side(frames, from)

## The same frames: no frames (seen is then the identity), or the very same list.
static func _same_frames(kept: Array, frames: Array) -> bool:
	return is_same(kept, frames) or (kept.is_empty() and frames.is_empty())

static func next_call(w, t: Train) -> Dictionary:
	if t.timetable == null or t.timetable.complete(): return {}
	var tt = t.timetable
	var index: int = mini(tt.index + (1 if tt.at_stop else 0), tt.stops.size() - 1)
	var stop: Dictionary = tt.stops[index]
	var distance: float = w._stop_distance(t.path[0].edge, t.path[0].dir, t.head_s, stop, [])
	var seconds := travel_seconds(distance, t.speed, cruise(t), t.max_accel)
	if w.disruptions != null and w.disruptions.slow.version > 0: seconds += w.disruptions.slow.before_next_call(w, t, cruise(t))
	if tt.at_stop: seconds += maxf(0, tt.release_time() - w.clock_seconds())
	return {name=stop.name, block=stop.block, index=index, distance=distance,
		arrival=w.clock_seconds()+seconds, booked=tt.planned_arrival(index),
		delay=maxf(0, w.clock_seconds()+seconds-tt.planned_arrival(index)),
		qualified=true, missed=tt.missed_stop}
