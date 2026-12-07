extends RefCounted
## The automatic driver's decision and the move of every train in the native
## library (RailTrack.drive_tail / step_train; Kerala Round the Clock
## fast-forward, 4 Dec 2026) must leave the railway exactly as the script does:
## two worlds of the same traffic, one driven each way, compared to the bit
## (var_to_bytes: doubles exactly, dictionaries in order) after every step.
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const NativeCore := preload("res://sim/native_core.gd")

static func digest(value) -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(var_to_bytes(value))
	return ctx.finish().hex_encode()

static func train_row(t: Train) -> Array:
	var tt: Array = []
	if t.timetable != null:tt = [t.timetable.index, t.timetable.at_stop, t.timetable.missed_stop, t.timetable.actual_arrivals, t.timetable.actual_departures]
	return [t.id, t.lifecycle, t.speed, t.head_s, t.odometer, t.controller, t.emergency, t.status, t.path,
		t.lookahead_cache, t.station_approach, t.service_complete, t.depot, t.destination, tt]

static func world_row(w: RailWorld) -> Array:
	var distances: Array = [] if w._route_distances == null else w._route_distances.cache.keys()
	return [w.time, w._point_revision, w.events, w.signals, w.graph.switches, w.occupancy(), w.dispatch_holds,
		w.lookahead_stats, distances]

static func difference(a: RailWorld, b: RailWorld) -> String:
	for id in a.trains:
		var ra := train_row(a.trains[id]); var rb := train_row(b.trains[id])
		if digest(ra) != digest(rb):
			for i in ra.size():
				if digest(ra[i]) != digest(rb[i]):return "train %s field %d: script %s, native %s" % [id, i, var_to_str(ra[i]), var_to_str(rb[i])]
	var wa := world_row(a); var wb := world_row(b)
	for i in wa.size():
		if digest(wa[i]) != digest(wb[i]):return "world field %d differs" % i
	return ""

func test_native_driver_moves_trains_as_the_script_does():
	if not NativeCore.available():return true
	var world_script = load("res://sim/rail_world.gd")
	var was: bool = world_script.native_driver
	var a := Kerala.build_traffic(); var b := Kerala.build_traffic()
	a.native_core = true
	a.dispatcher().set_enabled(true); b.dispatcher().set_enabled(true)
	world_script.native_moves = 0
	var failure := ""
	# Five minutes from 08:00: departures, starts under the station curves,
	# cruising on a kept look-ahead, braking for signals and stops.
	for i in 6000:
		world_script.native_driver = false
		a.step(.05)
		world_script.native_driver = true
		b.step(.05)
		if i % 10 == 9 or i < 40:
			failure = difference(a, b)
			if not failure.is_empty():
				failure = "Step %d (%.2f s): %s" % [i, a.time, failure]
				break
	world_script.native_driver = was
	if not failure.is_empty():return failure
	if world_script.native_moves < 6000:return "The native step moved trains only %d times" % world_script.native_moves
	if a.lookahead_stats.computed == 0 or a.lookahead_stats.reused == 0:return "No automatic driving to compare: " + str(a.lookahead_stats)
	return true
