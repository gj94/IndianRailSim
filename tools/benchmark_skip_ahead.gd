extends SceneTree
## Skip ahead as the pause menu runs it (sim/time_skip_worker.gd), from a prepared time of
## the shipped day: an Advance stepped in 0.2 s calls with the predictive dispatcher planning
## inline (asynchronous off, 4 offline workers), for a fixed wall time. Prints SKIP lines:
## simulated seconds per wall second ("x real time", what the skip page shows).
##   --clock=08:00 --seconds=60 [--mode=skip|async] [--profile]
##   [--times=res://data/timetables/round_the_clock/times]
## --mode=async plans as fast-forward does (asynchronous, no offline workers), for comparison.
const Times := preload("res://persistence/railway_times.gd")
const Clock := preload("res://sim/world_clock.gd")
const Advance := preload("res://sim/time_skip.gd")
func _initialize() -> void:call_deferred("run")
func run() -> void:
	var directory := "res://data/timetables/round_the_clock/times"
	var text := "08:00"; var seconds := 60.0; var mode := "skip"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--times="):directory = arg.trim_prefix("--times=")
		if arg.begins_with("--clock="):text = arg.trim_prefix("--clock=")
		if arg.begins_with("--seconds="):seconds = float(arg.trim_prefix("--seconds="))
		if arg.begins_with("--mode="):mode = arg.trim_prefix("--mode=")
	var clock := Clock.parse_time(text)
	var id := "T%06d" % roundi(clock)
	var restored: Dictionary = Times.load_state({id=id, file=id + ".bin", clock=clock, sha256=FileAccess.get_sha256(directory.path_join(id + ".bin"))}, directory)
	if not restored.ok:print("SKIP LOAD FAILED ", restored.get("reason", "")); quit(); return
	var w: RailWorld = restored.world
	if "--profile" in OS.get_cmdline_user_args():w.profile_enabled = true
	var advance := Advance.new(w)
	var result: Dictionary = advance.to_time(w.clock_seconds() + 6 * 3600)
	if not result.ok:print("SKIP CANNOT ADVANCE ", result.get("reason", "")); quit(); return
	var predictive = w.dispatcher().predictive
	if predictive.enabled:
		if mode == "async":predictive.execution(true, 0)
		else:predictive.execution(false, 4)
	var start_clock := w.clock_seconds()
	var began := Time.get_ticks_usec()
	var until := began + int(seconds * 1000000.0)
	var steps := 0; var slowest := 0
	while Time.get_ticks_usec() < until and not advance.done:
		var t0 := Time.get_ticks_usec()
		advance.step()
		slowest = maxi(slowest, Time.get_ticks_usec() - t0)
		steps += 1
	var wall := (Time.get_ticks_usec() - began) / 1000000.0
	var simulated := w.clock_seconds() - start_clock
	print("SKIP mode=%s from %s: %.0f s simulated in %.1f s wall = x%.1f real time; %d steps, %.1f ms per simulated second, slowest 0.2 s step %.0f ms; %d trains at the end%s" % [
		mode, text, simulated, wall, simulated / wall, steps, wall * 1000.0 / maxf(simulated, .001), slowest / 1000.0,
		w.active_trains().size(), "" if not advance.done else " (stopped: " + str(advance.report) + ")"])
	if w.profile_enabled:
		var rows := []
		for phase: String in w.profile_usec:
			if not phase.begins_with("share."):rows.append([w.profile_usec[phase] / 1000.0 / maxf(simulated, .001), phase])
		rows.sort();rows.reverse()
		for row in rows.slice(0, 12):print("SKIP PHASE %-28s %.2f ms per simulated second" % [row[1], row[0]])
	quit()
