extends SceneTree
## The railway step's peaks at x1, as the game steps it (5 Dec 2026, hitch hunt).
## Restores a prepared time state of the installed day, runs it at the game's step
## (1/30 s, forecasts on the worker as in the game unless --sync), times every step
## and prints the steps over --over ms with their world clock and the profiled
## phases that made them up, then the phases summed over all slow steps.
##   set TRAIN_GAME_NATIVE_CORE=1
##   <godot console> --headless --path . --script res://tools/step_peaks.gd --
##     [--clock=08:50] [--seconds=200] [--over=8] [--sync] [--no-profile] [--top=12] [--cold] [--on-main] [--priority=2]
## --candidates=N: after the run, ask the dispatcher's planner for every active
## train's route alternatives at its next controlled signal N times each (read
## only: candidates() changes nothing) and print the dearest trains with the
## alternatives' digest, so a change to the planner can be timed and checked alike.
## --train=ID limits it to one train; with profiling on, the profiled parts of the
## pass are printed too (per pass).
const Times := preload("res://persistence/railway_times.gd")
const HZ := 30
func _initialize() -> void:call_deferred("start")
## --on-main: step on the main thread. The game steps on a thread of its own
## (main.gd _step_loop), and what is kept for the main thread alone is not there.
func start() -> void:
	if "--on-main" in OS.get_cmdline_user_args():run();return
	var thread := Thread.new(); thread.start(run)
	while thread.is_alive():await process_frame
	thread.wait_to_finish();quit()

func option(name: String, fallback: String = "") -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--" + name + "="):return arg.trim_prefix("--" + name + "=")
	return fallback

func run() -> void:
	if "--on-main" not in OS.get_cmdline_user_args():preload("res://sim/line_frames.gd").stepping_here()
	var level := int(option("priority", "2"))
	print("thread priority ", level, ": ", preload("res://game/frame_threads.gd").waited_for(level))
	preload("res://sim/layouts/kerala_coast.gd")
	if not RailWorld.native_core:printerr("set TRAIN_GAME_NATIVE_CORE=1");quit(1);return
	var text := option("clock", "08:50")
	var wanted := float(text.get_slice(":", 0)) * 3600.0 + float(text.get_slice(":", 1)) * 60.0
	var catalogue := Times.catalogue()
	if not catalogue.ok:printerr(catalogue.reason);quit(1);return
	var best: Dictionary = catalogue.data.states[0]
	for row: Dictionary in catalogue.data.states:
		if absf(float(row.clock) - wanted) < absf(float(best.clock) - wanted):best = row
	var restored := Times.load_state(best) if option("save").is_empty() and option("file").is_empty() else {}
	# --file=<at/T061200.bin>: a state that a trial kept (prepare_timetable_variant.gd --save-at).
	if not option("file").is_empty():
		restored = preload("res://sim/world_snapshot.gd").restore(Times.State.read(option("file")).data)
		best = {id = option("file").get_file(), clock = restored.world.clock_seconds() if restored.ok else 0.0}
	# --save=<file.tgs>: a saved journey's railway instead (a hitch that only that save shows).
	if not option("save").is_empty():
		var read: Dictionary = preload("res://persistence/save_store.gd").new().read_file(option("save"))
		if not read.ok:printerr(read.reason);quit(1);return
		restored = preload("res://sim/world_snapshot.gd").restore(read.data.checkpoint)
		best = {id = "save", clock = 0.0}
	if not restored.ok:printerr(restored.reason);quit(1);return
	var w: RailWorld = restored.world
	if not option("save").is_empty():best.clock = w.clock_seconds()
	w.simulation_workers = 0
	if "--sync" in OS.get_cmdline_user_args():
		w.dispatcher().predictive.asynchronous = false
	# The game warms the native mirror, the forecast worker and the dispatcher's
	# layout caches behind the loading screen (game/simulation_warmup.gd); --cold
	# leaves them to the first steps.
	if "--cold" not in OS.get_cmdline_user_args():
		print("warmed: ", preload("res://game/simulation_warmup.gd").warm(w))
	var profile := "--no-profile" not in OS.get_cmdline_user_args()
	w.profile_enabled = profile
	var over := float(option("over", "8"))
	var top := int(option("top", "12"))
	var steps := int(float(option("seconds", "200")) * HZ)
	print("state %s clock %.0f trains %d" % [best.id, w.clock_seconds(), w.active_trains().size()])
	var samples := PackedFloat64Array()
	var slow := {}; var slow_steps := 0
	for i in steps:
		var before: Dictionary = w.profile_usec.duplicate() if profile else {}
		var clock := w.clock_seconds()
		var t := Time.get_ticks_usec()
		w.step(1.0 / HZ)
		var ms := (Time.get_ticks_usec() - t) / 1000.0
		samples.append(ms)
		if ms > over:
			slow_steps += 1
			var parts := {}
			for phase in w.profile_usec:
				var d := (int(w.profile_usec[phase]) - int(before.get(phase, 0))) / 1000.0
				if d > 0.3:parts[phase] = d
				slow[phase] = float(slow.get(phase, 0.0)) + d
			var keys := parts.keys(); keys.sort_custom(func(a, b):return parts[a] > parts[b])
			var line := "SLOW t=%.2f (+%.2f) %.1f ms:" % [clock, clock - float(best.clock), ms]
			for k in keys.slice(0, top):line += " %s=%.1f" % [k, parts[k]]
			print(line)
	var repeat := int(option("candidates", "0"))
	if repeat > 0:bench_candidates(w, repeat)
	var sorted := Array(samples); sorted.sort()
	print("STEPS %d max=%.1f p99=%.2f p95=%.2f median=%.3f over %.0f ms: %d" % [sorted.size(), sorted[-1], sorted[int(sorted.size() * .99)], sorted[int(sorted.size() * .95)], sorted[sorted.size() / 2], over, slow_steps])
	var rows := slow.keys(); rows.sort_custom(func(a, b):return slow[a] > slow[b])
	for phase in rows.slice(0, 30):print("  %-28s %8.1f ms in slow steps, %.2f ms each" % [phase, slow[phase], slow[phase] / maxf(1, slow_steps)])
	if "--on-main" in OS.get_cmdline_user_args():quit()

func bench_candidates(w: RailWorld, repeat: int) -> void:
	var engine = w.dispatcher()
	var planner = engine._planner
	var rows := []
	var total := 0.0
	var digest := HashingContext.new(); digest.start(HashingContext.HASH_SHA256)
	var before: Dictionary = w.profile_usec.duplicate()
	var only := option("train")
	for t: Train in w.active_trains():
		if not only.is_empty() and t.id != only:continue
		if t.timetable == null:continue
		var ns: Dictionary = w.next_signal(t)
		if ns.is_empty() or w.is_automatic(ns.id) or not w.signals[ns.id].route.is_empty():continue
		var options: Array = []
		var began := Time.get_ticks_usec()
		for i in repeat:
			enter_step(w)
			w.dispatch_memo(true)
			options = planner.candidates(w, t, ns.id, "")
			w.dispatch_memo(false)
			leave_step(w)
		var ms := (Time.get_ticks_usec() - began) / 1000.0 / repeat
		total += ms
		var text := var_to_str(options.map(func(o):return [o.destination, o.reason, o.available, o.cost, o.blockers, o.stop, o.hold, o.get("gate", {})]))
		digest.update(text.to_utf8_buffer())
		rows.append([ms, t.id, ns.id, options.size()])

	rows.sort_custom(func(a, b):return a[0] > b[0])
	if w.profile_enabled:
		var parts := {}
		for k in w.profile_usec:parts[k] = (int(w.profile_usec[k]) - int(before.get(k, 0))) / 1000.0 / repeat
		var keys := parts.keys().filter(func(k):return parts[k] > 0.2); keys.sort_custom(func(a, b):return parts[a] > parts[b])
		for k in keys:print("  part %-24s %.2f ms" % [k, parts[k]])
	print("CANDIDATES %d calls, %.2f ms for one pass of all, digest %s" % [rows.size(), total, digest.finish().hex_encode().left(16)])
	for r in rows.slice(0, 10):print("  %-6s at %-22s options=%d %.2f ms" % [r[1], r[2], r[3], r[0]])

## The world as the dispatcher sees it inside a step (RailWorld.step's prelude): the
## active list and occupancy cached, the native mirror live. The last step left the
## mirror matching the script, and nothing has moved since.
func enter_step(w: RailWorld) -> void:
	var occ := {}
	w._active_trains = w._core.list_active_sync(w.trains, occ)
	w._cached_occupancy = occ
	w._cache_occupancy = true
	w._native_live = true

func leave_step(w: RailWorld) -> void:
	w._native_live = false
	w._cache_occupancy = false
	w._cached_occupancy = {}
	w._active_trains = []
