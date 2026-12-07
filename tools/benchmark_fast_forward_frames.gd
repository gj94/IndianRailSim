extends SceneTree
## Fast-forward as the game runs it (Job D, 2 Dec 2026): restore a prepared time of the
## shipped day, then for every frame advance the railway by frame time x speed in
## world.step calls of at most 0.25 s (world.step slices them at 0.05 s), as
## game/main.gd's _run_steps does, and time each frame's steps.
## The step runs beside the draw, so a frame lasts max(draw, step): the achieved
## speed is the simulated time over the sum of those. Dispatcher settings are the
## game's own (asynchronous predictive planning, no simulation workers).
##
##   --clock=08:00 --speed=16 --fps=60 --minutes=10 [--draw-ms=16.7] [--profile]
##   [--times=res://data/timetables/round_the_clock/times] [--follow=<train id>]
##   [--chunk=0.25] (0.05: a call a slice, as the game called it before 4 Dec 2026)
## Prints FFF lines: achieved speed, step per frame (median, p95, p99, max), frames
## over 50 ms, and with --profile the step's phases in ms per simulated second.
const Times := preload("res://persistence/railway_times.gd")
const Clock := preload("res://sim/world_clock.gd")
const StepPacer := preload("res://game/step_pacer.gd")
func _initialize() -> void:call_deferred("run")
func run() -> void:
	var directory := "res://data/timetables/round_the_clock/times"
	var text := "08:00"; var speed := 16.0; var fps := 60.0; var minutes := 10.0; var draw_ms := -1.0
	var most := StepPacer.STEP_CHUNK
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--chunk="):most = float(arg.trim_prefix("--chunk="))
		if arg.begins_with("--times="):directory = arg.trim_prefix("--times=")
		if arg.begins_with("--clock="):text = arg.trim_prefix("--clock=")
		if arg.begins_with("--speed="):speed = float(arg.trim_prefix("--speed="))
		if arg.begins_with("--fps="):fps = float(arg.trim_prefix("--fps="))
		if arg.begins_with("--minutes="):minutes = float(arg.trim_prefix("--minutes="))
		if arg.begins_with("--draw-ms="):draw_ms = float(arg.trim_prefix("--draw-ms="))
	if draw_ms < 0.0:draw_ms = 1000.0 / fps
	var clock := Clock.parse_time(text)
	var id := "T%06d" % roundi(clock)
	var restored: Dictionary = Times.load_state({id=id, file=id + ".bin", clock=clock, sha256=FileAccess.get_sha256(directory.path_join(id + ".bin"))}, directory)
	if not restored.ok:print("FFF LOAD FAILED ", restored.get("reason", "")); quit(); return
	var w: RailWorld = restored.world
	if "--profile" in OS.get_cmdline_user_args():w.profile_enabled = true
	# --verify-trust: read the signals on trusted steps too and count differences.
	# Through the script, so this tool also runs on builds without these switches.
	var world_script = load("res://sim/rail_world.gd")
	var trusting: bool = "signal_trust_steps" in world_script
	if "--verify-trust" in OS.get_cmdline_user_args() and trusting:world_script.verify_signal_trust = true
	if "--no-trust" in OS.get_cmdline_user_args() and trusting:world_script.trust_signal_writes = false
	var events_before := w.events.size()
	var frame_sim := speed / fps
	var frames := int(ceil(minutes * 60.0 / frame_sim))
	# --feedback: as in the game, a frame advances the railway by speed x the
	# previous frame's length (which is max(draw, step)), so a slow frame makes
	# the next one longer.
	var feedback := "--feedback" in OS.get_cmdline_user_args()
	if feedback:frames = 1000000000
	var frame_clock := clock
	var costs := PackedFloat64Array()
	var wall_total := 0.0; var simulated := 0.0
	var began_all := Time.get_ticks_usec()
	var heavy := []
	for f in frames:
		if feedback and simulated >= minutes * 60.0:break
		var before: Dictionary = w.profile_usec.duplicate() if w.profile_enabled else {}
		var began := Time.get_ticks_usec()
		var remaining := frame_sim
		while remaining > .000001:
			var chunk := minf(remaining, most)
			remaining -= chunk
			w.step(chunk)
		var ms := (Time.get_ticks_usec() - began) * .001
		costs.append(ms)
		if w.profile_enabled and ms > 30.0 and f > 0:
			var parts := []
			for phase: String in w.profile_usec:
				var d := (int(w.profile_usec[phase]) - int(before.get(phase, 0))) * .001
				if d >= 2.0 and not phase.begins_with("share."):parts.append([d, phase])
			parts.sort_custom(func(a, b):return a[0] > b[0])
			heavy.append([ms, Clock.format_time(frame_clock + frame_sim) + " %.0fms: " % ms + ", ".join(parts.slice(0, 8).map(func(p):return "%s=%.1f" % [p[1], p[0]]))])
		wall_total += maxf(ms, draw_ms)
		simulated += frame_sim
		frame_clock += frame_sim
		if feedback:frame_sim = speed * maxf(ms, draw_ms) / 1000.0
	var cpu_s := (Time.get_ticks_usec() - began_all) / 1000000.0
	var sorted := costs.duplicate(); sorted.sort()
	var pick := func(q: float) -> float:return sorted[clampi(int(q * (sorted.size() - 1)), 0, sorted.size() - 1)]
	var over := 0; var over100 := 0
	for c in costs:
		if c > 50.0:over += 1
		if c > 100.0:over100 += 1
	var kinds := {}
	for e in w.events.slice(events_before):kinds[e.kind] = int(kinds.get(e.kind, 0)) + 1
	frames = costs.size()
	print("FFF clock=%s feedback=%s speed=x%.0f fps=%.0f draw_ms=%.1f sim_min=%.1f frames=%d achieved=x%.2f step_cpu=%.1f ms/sim_s median=%.2f p95=%.2f p99=%.2f max=%.1f over50=%d over100=%d active=%d events=%s chunk=%.2f" % [text, str(feedback), speed, fps, draw_ms, minutes, frames, simulated / (wall_total / 1000.0), cpu_s * 1000.0 / simulated, pick.call(.5), pick.call(.95), pick.call(.99), sorted[-1], over, over100, w.active_trains().size(), str(kinds), most])
	# The slowest frames, with the clock, to find what made them slow.
	var order := range(costs.size())
	order.sort_custom(func(a, b):return costs[a] > costs[b])
	var worst := []
	for i in order.slice(0, 8):worst.append("%s %.0fms" % [Clock.format_time(clock + (i + 1) * frame_sim), costs[i]])
	print("FFF slowest: ", ", ".join(worst))
	print("FFF world: signals=%d routed=%d trains=%d edges=%d trusted_steps=%d trust_mismatches=%d" % [w.signals.size(), w.signals.values().filter(func(s):return not s.route.is_empty()).size(), w.trains.size(), w.graph.edges.size(), world_script.signal_trust_steps if trusting else -1, world_script.signal_trust_mismatches if trusting else -1])
	if w.profile_enabled:
		var rows := []
		for phase: String in w.profile_usec:
			if not phase.begins_with("share."):rows.append([w.profile_usec[phase] / 1000.0 / simulated, phase])
		rows.sort_custom(func(a, b):return a[0] > b[0])
		print("FFF profile ms per simulated second: ", ", ".join(rows.slice(0, 24).map(func(r):return "%s=%.2f" % [r[1], r[0]])))
		heavy.sort_custom(func(a, b):return a[0] > b[0])
		for h in heavy.slice(0, 6):print("FFF heavy frame ", h[1])
	quit()
