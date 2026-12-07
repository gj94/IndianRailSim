extends SceneTree
## Where the slow steps go (2 Dec 2026). Restores a saved state, runs it at the
## game's step (1/30 s) with forecasts on worker threads as in the game, and for
## the steps over --over ms (default 7) adds up each profiled phase of the step,
## so the cost at the 99th percentile can be put down to a part of the simulation.
##   --state=res://.local/overtakes/r89_normal/at/T046800.bin --minutes=6 [--over=7]
##   [--disable-rule=depot_starts]
const Snapshot := preload("res://sim/world_snapshot.gd")
func _initialize() -> void:call_deferred("run")

func option(name: String, fallback: String = "") -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--" + name + "="):return arg.trim_prefix("--" + name + "=")
	return fallback

func run() -> void:
	var path := option("state")
	var file := FileAccess.open_compressed(path, FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	if file == null:file = FileAccess.open(path, FileAccess.READ)
	var restored: Dictionary = Snapshot.restore(file.get_var(false))
	if not restored.ok:printerr(restored.reason);quit(1);return
	var w: RailWorld = restored.world
	w.simulation_workers = 0
	for rule in option("disable-rule").split(",", false):w.dispatcher().rules[rule] = false
	w.profile_enabled = true
	var over := float(option("over", "7"))
	var steps := int(float(option("minutes", "6")) * 60 * 30)
	var samples := PackedFloat64Array()
	var slow := {}; var slow_steps := 0
	for i in steps:
		var before: Dictionary = w.profile_usec.duplicate()
		var t := Time.get_ticks_usec()
		w.step(1.0 / 30.0)
		var ms := (Time.get_ticks_usec() - t) / 1000.0
		samples.append(ms)
		if ms > over:
			slow_steps += 1
			for phase in w.profile_usec:
				slow[phase] = float(slow.get(phase, 0.0)) + (int(w.profile_usec[phase]) - int(before.get(phase, 0))) / 1000.0
	var sorted := Array(samples); sorted.sort()
	print("STEPS %d p99=%.2f ms p95=%.2f median=%.3f over %.0f ms: %d" % [sorted.size(), sorted[int(sorted.size() * .99)], sorted[int(sorted.size() * .95)], sorted[sorted.size() / 2], over, slow_steps])
	var rows := slow.keys(); rows.sort_custom(func(a, b):return slow[a] > slow[b])
	for phase in rows.slice(0, 16):print("  %-26s %8.1f ms in slow steps, %.2f ms each" % [phase, slow[phase], slow[phase] / maxf(1, slow_steps)])
	quit()
