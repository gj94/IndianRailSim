extends SceneTree
## Native feasibility benchmark: the same work in GDScript and in the railcore
## C++ extension, with the results compared for exact equality. See README.md.
const Times := preload("res://persistence/railway_times.gd")
const Clock := preload("res://sim/world_clock.gd")
func _initialize() -> void:call_deferred("run")
func run() -> void:
	var status := GDExtensionManager.load_extension("res://.local/railcore.gdextension")
	if status != GDExtensionManager.LOAD_STATUS_OK and status != GDExtensionManager.LOAD_STATUS_ALREADY_LOADED:
		print("NATIVE load failed: ", status); quit(); return
	var core = ClassDB.instantiate("RailCore")
	var directory := "res://data/timetables/round_the_clock/times"
	var clock := Clock.parse_time("13:00")
	var id := "T%06d" % roundi(clock)
	var restored: Dictionary = Times.load_state({id=id, file=id + ".bin", clock=clock, sha256=FileAccess.get_sha256(directory.path_join(id + ".bin"))}, directory)
	var w: RailWorld = restored.world
	# --- shortest paths: pure number work ---
	# The script side here is sim/route_distances.gd as shipped in R73 (a
	# dictionary solver); the packed script solver on perf/sim-speed is about
	# 3.5 times faster than it, which is where the README's x43 comes from.
	var rd = load("res://sim/route_distances.gd").new(w.graph)
	rd._index()
	var state_of := {}
	for edge: String in w.graph.edges:
		for direction in [-1, 1]:state_of[rd._key(edge, direction)] = state_of.size()
	var offsets := PackedInt32Array([0]); var from := PackedInt32Array(); var lengths := PackedFloat64Array()
	for key: String in state_of:
		for previous: Array in rd.incoming.get(key, []):
			from.append(state_of[previous[0]]); lengths.append(previous[1])
		offsets.append(from.size())
	core.set_graph(offsets, from, lengths)
	var stops: Array = []; var targets := PackedInt32Array(); var initial := PackedFloat64Array()
	for road: String in w.depots:
		var stop := {block=road, direction=w.depots[road].direction, s=37.5}
		stops.append(stop); targets.append(state_of[rd._key(road, stop.direction)])
		initial.append(absf(stop.s - w.graph.entry_s(road, stop.direction)))
	var same := true
	for i in stops.size():
		var scripted: Dictionary = rd._solve(stops[i])
		var native: PackedFloat64Array = core.solve(targets[i], initial[i])
		var reached := 0
		for value in native:reached += int(not is_inf(value))
		if reached != scripted.size():same = false
		for key: String in scripted:
			if native[state_of[key]] != scripted[key]:same = false
	var rounds := 3
	var t0 := Time.get_ticks_usec()
	for r in rounds:
		for i in stops.size():rd._solve(stops[i])
	var t1 := Time.get_ticks_usec()
	for r in rounds:
		for i in targets.size():core.solve(targets[i], initial[i])
	var t2 := Time.get_ticks_usec()
	for r in rounds:core.solve_many(targets, initial)
	var t3 := Time.get_ticks_usec()
	var n := float(rounds * targets.size())
	print("NATIVE solve: states=%d targets=%d identical=%s script=%.1f us native=%.1f us (x%.0f) native_batched=%.1f us (x%.0f)" % [offsets.size() - 1, targets.size(), same, (t1 - t0) / n, (t2 - t1) / n, float(t1 - t0) / maxf(1, t2 - t1), (t3 - t2) / n, float(t1 - t0) / maxf(1, t3 - t2)])
	# --- occupancy: script objects and dictionaries left in place ---
	var trains: Array = w.active_trains()
	var segments := 0
	for t: Train in trains:segments += t.path.size()
	var equal: bool = w.occupancy() == core.occupancy(trains)
	var loops := 3000
	t0 = Time.get_ticks_usec()
	for i in loops:w.occupancy()
	t1 = Time.get_ticks_usec()
	for i in loops:core.occupancy(trains)
	t2 = Time.get_ticks_usec()
	print("NATIVE occupancy: trains=%d segments=%d identical=%s script=%.1f us native=%.1f us (x%.1f)" % [trains.size(), segments, equal, (t1 - t0) / float(loops), (t2 - t1) / float(loops), float(t1 - t0) / maxf(1, t2 - t1)])
	quit()
