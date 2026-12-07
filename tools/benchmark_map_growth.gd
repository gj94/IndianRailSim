extends SceneTree
## CPU cost of the railway simulation as the map grows (R71, 30 Nov 2026).
## Restores prepared five-minute states of an operating day and times ordinary
## serial simulation from each: the cost of one 1/60 s game step and the
## simulated seconds per wall second. Rendering-free; run nothing else heavy.
##
##   <godot> --headless --path . --script res://tools/benchmark_map_growth.gd -- \
##     --times=res://data/timetables/round_the_clock/times --label=two-lines [--coast-only] \
##     --clocks=08:00,13:00,18:00 --output=res://.local/map-growth-two-lines.json
const Times := preload("res://persistence/railway_times.gd")
const Clock := preload("res://sim/world_clock.gd")
var directory := "res://data/timetables/round_the_clock/times"
var label := "railway"
var clocks := ["03:00", "08:00", "13:00", "18:00"]
var output := "res://.local/map-growth.json"
var steps := 3600 # one simulated minute at 60 Hz

func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--times="): directory = arg.trim_prefix("--times=")
		if arg.begins_with("--label="): label = arg.trim_prefix("--label=")
		if arg.begins_with("--clocks="): clocks = Array(arg.trim_prefix("--clocks=").split(","))
		if arg.begins_with("--output="): output = arg.trim_prefix("--output=")
		if arg.begins_with("--steps="): steps = int(arg.trim_prefix("--steps="))
		if arg == "--coast-only": load("res://sim/layouts/kerala_coast.gd").branch_lines = false
	call_deferred("run")

func run() -> void:
	var began := Time.get_ticks_usec()
	var built: RailWorld = load("res://sim/layouts/kerala_coast.gd").build(true)
	var build_ms := (Time.get_ticks_usec() - began) / 1000.0
	var metres := 0.0
	for e in built.graph.edges.values(): metres += e.length
	var report := {label=label, cpu=OS.get_processor_name(), engine=Engine.get_version_info().string,
		build_ms=snappedf(build_ms, .1), stations=built.stations.size(), edges=built.graph.edges.size(), signals=built.signals.size(),
		track_km=snappedf(metres / 1000.0, .1), steps=steps, runs=[]}
	print("MAP ", JSON.stringify(report))
	for text: String in clocks:
		var clock := Clock.parse_time(text)
		var id := "T%06d" % roundi(clock)
		var restored: Dictionary = Times.load_state({id=id, file=id + ".bin", clock=clock, sha256=FileAccess.get_sha256(directory.path_join(id + ".bin"))}, directory)
		if not restored.ok:
			printerr("Cannot restore ", id, ": ", restored.get("reason", "")); quit(1); return
		var w: RailWorld = restored.world
		w.simulation_workers = 0
		# Unmeasured settling: caches, route options and the first forecasts.
		for i in 600: w.step(1.0 / 60.0)
		var samples := PackedFloat64Array()
		var active := 0
		var total := Time.get_ticks_usec()
		for i in steps:
			var t := Time.get_ticks_usec()
			w.step(1.0 / 60.0)
			samples.append((Time.get_ticks_usec() - t) / 1000.0)
			if i % 600 == 0: active = maxi(active, w.active_trains().size())
		var wall := (Time.get_ticks_usec() - total) / 1000000.0
		var sorted := Array(samples); sorted.sort()
		var mean := 0.0
		for v in sorted: mean += v
		mean /= sorted.size()
		var run := {clock=text, active_trains=active, mean_ms=snappedf(mean, .001), median_ms=snappedf(sorted[sorted.size() / 2], .001),
			p95_ms=snappedf(sorted[int(sorted.size() * .95)], .001), p99_ms=snappedf(sorted[int(sorted.size() * .99)], .001),
			worst_ms=snappedf(sorted[-1], .01), simulated_per_wall_second=snappedf(steps / 60.0 / wall, .1),
			micro_ms_per_train=snappedf(mean * 1000.0 / maxi(1, active), .1), events=w.events.size()}
		# Where the time goes: a second, profiled pass (its own timer calls cost
		# a little, so shares are indicative, not additive with the figures above).
		w.profile_enabled = true; w.profile_usec = {}
		for i in 1200: w.step(1.0 / 60.0)
		var shares := {}
		for phase: String in w.profile_usec: shares[phase] = snappedf(float(w.profile_usec[phase]) / 1000.0 / 1200.0, .001)
		run.profile_ms_per_step = shares
		report.runs.append(run)
		print("RUN ", JSON.stringify(run))
	FileAccess.open(output, FileAccess.WRITE).store_string(JSON.stringify(report, "\t") + "\n")
	quit()
