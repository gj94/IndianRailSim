extends SceneTree
## What the first steps after loading a prepared time cost (4 Dec 2026: the first step of
## play took 64 ms in the R101 benchmark). Loads the state, then times the first --steps
## world steps of 1/30 s with the step's phases.
##   --clock=08:00 [--steps=6] [--times=res://data/timetables/round_the_clock/times]
const Times := preload("res://persistence/railway_times.gd")
const Clock := preload("res://sim/world_clock.gd")
func _initialize() -> void:call_deferred("run")
func run() -> void:
	var directory := "res://data/timetables/round_the_clock/times"
	var text := "08:00"; var steps := 6
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--times="):directory = arg.trim_prefix("--times=")
		if arg.begins_with("--clock="):text = arg.trim_prefix("--clock=")
		if arg.begins_with("--steps="):steps = int(arg.trim_prefix("--steps="))
	var clock := Clock.parse_time(text)
	var id := "T%06d" % roundi(clock)
	var restored: Dictionary = Times.load_state({id=id, file=id + ".bin", clock=clock, sha256=FileAccess.get_sha256(directory.path_join(id + ".bin"))}, directory)
	if not restored.ok:print("FIRST LOAD FAILED ", restored.get("reason", "")); quit(); return
	var w: RailWorld = restored.world
	w.profile_enabled = true
	# As the game plans: asynchronous predictive planning (--inline-planning: as tools do).
	if not "--inline-planning" in OS.get_cmdline_user_args() and w.dispatcher().predictive.enabled:w.dispatcher().predictive.execution(true, 0)
	if "--warm" in OS.get_cmdline_user_args():
		var t := Time.get_ticks_usec()
		w._native_begin(0, true)
		print("FIRST warm-up (native mirror) %.1f ms" % ((Time.get_ticks_usec() - t) * .001))
	for i in steps:
		var before: Dictionary = w.profile_usec.duplicate()
		var t0 := Time.get_ticks_usec()
		w.step(1.0 / 30.0)
		var ms := (Time.get_ticks_usec() - t0) * .001
		var rows := []
		for phase: String in w.profile_usec:
			if phase.begins_with("share."):continue
			var d := (int(w.profile_usec[phase]) - int(before.get(phase, 0))) * .001
			if d >= .5:rows.append([d, phase])
		rows.sort();rows.reverse()
		var parts := PackedStringArray()
		for row in rows.slice(0, 8):parts.append("%s %.1f" % [row[1], row[0]])
		print("FIRST step %d at %s: %.1f ms  [%s]" % [i + 1, w.clock_text(), ms, ", ".join(parts)])
	quit()
