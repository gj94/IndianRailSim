extends SceneTree
## Fast-forward's frames as the game paces them (game/step_pacer.gd), against the
## frames it had before (4 Dec 2026). A prepared time of the shipped day is restored
## as tools/benchmark_fast_forward_frames.gd does it, and the game's frame loop is
## modelled around a real step: physics ticks at 30 Hz with the engine's catch-up (a
## frame runs floor(accumulated time x 30) ticks, at most max_physics_steps_per_frame,
## the time of the others lost), each tick asking for delta x speed, and a frame's
## step running while the frame is drawn (game/main.gd), so a frame lasts
## max(draw, step). Only the frame loop is modelled: the step is world.step itself,
## called as main.gd's _run_steps calls it (at most 0.25 s a call, which world.step
## slices at 0.05 s; near the pacer's deadline only the slices the time left pays for,
## stopping after the call that reaches it), and timed. Pacing on is the game's own
## policy and constants; off is the game before it (every tick stepped whole, 8 ticks a
## frame at most).
##
##   --clocks=08:00,22:00 --speeds=8,16 --modes=off,on --seconds=20 --draw-ms=16.7
##   [--main-ms=0] [--on-main] [--step-factor=1] [--times=res://data/timetables/round_the_clock/times]
## --seconds: modelled wall-clock seconds a run lasts (the game's benchmark runs 20).
## --main-ms: what a frame spends on the main thread besides the draw (ticks, _process).
## --on-main: the step runs before the draw, as main.gd --step-on-main: draw + step.
## --step-factor: the game's step is dearer than a headless one (about 1.36x in R97);
##   each measured step is multiplied by this before the model and the pacer see it.
## --chunk=0.25: the most railway time one world.step call is given (0.05: a call a
##   slice, as the game called it before 4 Dec 2026).
## To compare other settings of the pacer: --budget-ms=30 --headroom=1.25 --no-deadline
##   --cost-window-s=2
## Prints a PACE line per run and a table at the end. Each run restores its state
## afresh, so the runs of a clock start from the same railway.
const Times := preload("res://persistence/railway_times.gd")
const Clock := preload("res://sim/world_clock.gd")
const StepPacer := preload("res://game/step_pacer.gd")
const HZ := 30.0
const ENGINE_MAX_TICKS := 8

func _initialize() -> void:call_deferred("run")

func run() -> void:
	var directory := "res://data/timetables/round_the_clock/times"
	var clocks: Array = ["08:00", "22:00"]; var speeds: Array = [8, 16]; var modes: Array = ["off", "on"]
	var options := {seconds = 20.0, draw_ms = 16.7, main_ms = 0.0, on_main = false, factor = 1.0, chunk = StepPacer.STEP_CHUNK}
	var tuning := {}
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--times="):directory = arg.trim_prefix("--times=")
		if arg.begins_with("--clocks="):clocks = Array(arg.trim_prefix("--clocks=").split(",", false))
		if arg.begins_with("--clock="):clocks = [arg.trim_prefix("--clock=")]
		if arg.begins_with("--speeds="):speeds = Array(arg.trim_prefix("--speeds=").split(",", false)).map(func(s):return int(s))
		if arg.begins_with("--speed="):speeds = [int(arg.trim_prefix("--speed="))]
		if arg.begins_with("--modes="):modes = Array(arg.trim_prefix("--modes=").split(",", false))
		if arg.begins_with("--seconds="):options.seconds = float(arg.trim_prefix("--seconds="))
		if arg.begins_with("--draw-ms="):options.draw_ms = float(arg.trim_prefix("--draw-ms="))
		if arg.begins_with("--main-ms="):options.main_ms = float(arg.trim_prefix("--main-ms="))
		if arg.begins_with("--step-factor="):options.factor = float(arg.trim_prefix("--step-factor="))
		if arg.begins_with("--chunk="):options.chunk = float(arg.trim_prefix("--chunk="))
		if arg == "--on-main":options.on_main = true
		for knob in ["budget_ms", "headroom", "cost_window_s"]:
			var flag: String = "--" + knob.replace("_", "-") + "="
			if arg.begins_with(flag):tuning[knob] = float(arg.trim_prefix(flag))
		if arg == "--no-deadline":tuning.deadline = false
	var sample := StepPacer.new()
	for knob in tuning:sample.set(knob, tuning[knob])
	print("PACE model: draw %.1f ms, main thread %.1f ms, step x%.2f, %s, %.2f s a world.step call at most, %.0f s a run; pacer budget %.0f ms, headroom %.2f, deadline %s, cost over %.1f simulated s, %d ticks a frame (unpaced %d)" % [
		options.draw_ms, options.main_ms, options.factor, "step before the draw" if options.on_main else "step during the draw", options.chunk, options.seconds,
		sample.budget_ms, sample.headroom, "on" if sample.deadline else "off", sample.cost_window_s, StepPacer.MAX_TICKS, ENGINE_MAX_TICKS])
	var rows := []
	for text: String in clocks:
		for speed: int in speeds:
			for mode: String in modes:
				var row := measure(directory, text, speed, mode == "on", options, tuning)
				if row.is_empty():
					quit(1);return
				rows.append(row)
	print("PACE | clock | speed | pacing | fps (median frame) | frame median / p95 / p99 / max ms | achieved | step median / p95 / p99 ms | frames over 50 ms | cost ms/sim s | frames cut | world.step calls/sim s |")
	print("PACE |---|---|---|---|---|---|---|---|---|---|---|---|")
	for row: Dictionary in rows:
		print("PACE | %s | x%d | %s | %.0f | %.1f / %.1f / %.1f / %.0f | x%.1f | %.1f / %.1f / %.1f | %.1f%% | %.0f | %s | %.1f |" % [row.clock, row.speed, "on" if row.paced else "off",
			row.fps, row.frame.median, row.frame.p95, row.frame.p99, row.frame.max, row.achieved, row.step.median, row.step.p95, row.step.p99,
			row.over50 * 100.0, row.cost, ("%.0f%%" % (row.cut_share * 100.0)) if row.paced else "-", row.calls])
	quit()

## The shipped day at `text` (HH:MM), restored from its five-minute state.
static func restore(directory: String, text: String) -> RailWorld:
	var clock := Clock.parse_time(text)
	var id := "T%06d" % roundi(clock)
	var restored: Dictionary = Times.load_state({id = id, file = id + ".bin", clock = clock, sha256 = FileAccess.get_sha256(directory.path_join(id + ".bin"))}, directory)
	if not restored.ok:
		print("PACE LOAD FAILED %s: %s" % [text, restored.get("reason", "")]);return null
	return restored.world

## The railway advanced by each amount in turn, as game/main.gd `_run_steps` does it:
## world.step given at most `most` a call (StepPacer.next_chunk), stopping after the
## call that reaches `deadline_usec` (0: none). Returns the railway seconds stepped.
static var calls := 0   # world.step calls since measure() began

static func run_steps(w: RailWorld, amounts: Array, deadline_usec: int, most: float = StepPacer.STEP_CHUNK) -> float:
	var stepped := 0.0
	var began := Time.get_ticks_usec()
	for amount: float in amounts:
		var remaining := amount
		while remaining > .000001:
			var chunk := StepPacer.next_chunk(remaining, deadline_usec, began, Time.get_ticks_usec(), stepped, most)
			remaining -= chunk
			w.step(chunk)
			calls += 1
			stepped += chunk
			if deadline_usec > 0 and Time.get_ticks_usec() >= deadline_usec:return stepped
	return stepped

static func pick(sorted: PackedFloat64Array, q: float) -> float:
	if sorted.is_empty():return 0.0
	return sorted[clampi(floori((sorted.size() - 1) * q), 0, sorted.size() - 1)]

## One step as main.gd runs it, timed in model milliseconds (real x factor).
static func timed_step(w: RailWorld, pacer, amounts: Array, factor: float, most: float) -> float:
	var left: float = pacer.step_ms_left()
	var began := Time.get_ticks_usec()
	var stepped := run_steps(w, amounts, StepPacer.stop_usec(began, left / factor), most)
	var ms := (Time.get_ticks_usec() - began) * .001 * factor
	pacer.measured(ms, stepped)
	return ms

func measure(directory: String, text: String, speed: int, paced: bool, options: Dictionary, tuning: Dictionary) -> Dictionary:
	var w := restore(directory, text)
	if w == null:return {}
	var pacer := StepPacer.new()
	pacer.enabled = paced
	for knob in tuning:pacer.set(knob, tuning[knob])
	var max_ticks := pacer.ticks_per_frame(speed, ENGINE_MAX_TICKS)
	calls = 0
	var accumulated := 0.0
	var previous := 1000.0 / HZ   # the frame before the first: one tick long
	var frame := 0
	var wall := 0.0; var simulated_before := w.time; var step_total := 0.0; var over50 := 0
	var frames := PackedFloat64Array(); var steps := PackedFloat64Array()
	while wall < options.seconds:
		frame += 1
		# Main::iteration: the ticks the time since the last frame pays for, at most
		# max_physics_steps_per_frame; the time of the others is lost.
		accumulated += previous / 1000.0
		var ticks := floori(accumulated * HZ + .000001)
		accumulated -= ticks / HZ
		ticks = mini(ticks, max_ticks)
		var ms := 0.0
		if options.on_main:
			# --step-on-main: each tick steps at once; the frame's budget is shared.
			for i in ticks:
				var amount := pacer.grant(speed / HZ, speed, frame)
				if amount > 0.0 and pacer.step_ms_left() > 0.0:ms += timed_step(w, pacer, [amount], options.factor, options.chunk)
		else:
			# The ticks queue their time; the frame's step runs during its draw.
			var amounts := []
			for i in ticks:
				var amount := pacer.grant(speed / HZ, speed, frame)
				if amount > 0.0:amounts.append(amount)
			if not amounts.is_empty():ms = timed_step(w, pacer, amounts, options.factor, options.chunk)
		if ms > 0.0:
			steps.append(ms);step_total += ms
		var length: float = (options.draw_ms + ms if options.on_main else maxf(options.draw_ms, ms)) + options.main_ms
		frames.append(length)
		over50 += int(length > 50.0)
		wall += length / 1000.0
		pacer.observe(roundi(wall * 1000000.0), speed)
		previous = length
	var simulated := w.time - simulated_before
	var by_frame := frames.duplicate(); by_frame.sort()
	var by_step := steps.duplicate(); by_step.sort()
	pacer.grant(0.0, speed, frame + 1)   # closes the last frame's count
	var row := {clock = text, speed = speed, paced = paced, frames = frames.size(), fps = 1000.0 / maxf(.001, pick(by_frame, .5)),
		frame = {median = pick(by_frame, .5), p95 = pick(by_frame, .95), p99 = pick(by_frame, .99), max = by_frame[-1]},
		step = {median = pick(by_step, .5), p95 = pick(by_step, .95), p99 = pick(by_step, .99)},
		achieved = simulated / maxf(.001, wall), over50 = float(over50) / maxi(1, frames.size()),
		cost = step_total / maxf(.001, simulated), estimate = pacer.cost_ms_per_s, cut_share = float(pacer.cut_frames) / maxi(1, pacer.frames),
		shown = pacer.shown_rate(), simulated = simulated, active = w.active_trains().size(), calls = calls / maxf(.001, simulated)}
	print("PACE clock=%s speed=x%d pacing=%s frames=%d fps=%.1f frame_ms median=%.1f p95=%.1f p99=%.1f max=%.0f achieved=x%.2f step_ms median=%.1f p95=%.1f p99=%.1f over50=%.1f%% cost=%.1f ms/sim_s estimate=%.1f cut=%.0f%% shown=x%d sim_s=%.0f active=%d calls=%.1f/sim_s" % [
		text, speed, "on" if paced else "off", row.frames, row.fps, row.frame.median, row.frame.p95, row.frame.p99, row.frame.max, row.achieved,
		row.step.median, row.step.p95, row.step.p99, row.over50 * 100.0, row.cost, row.estimate, row.cut_share * 100.0, row.shown, simulated, row.active, row.calls])
	return row
