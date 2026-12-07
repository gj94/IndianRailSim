extends RefCounted
## Frame pacing for fast-forward (game/step_pacer.gd): a frame advances the railway only
## as far as its step budget allows, so a busy railway slows the clock, not the picture.
const StepPacer := preload("res://game/step_pacer.gd")
const FirstLine := preload("res://sim/layouts/first_line.gd")
const Card := preload("res://game/line_ahead_card.gd")
const Benchmark := preload("res://game/performance_benchmark.gd")
const HZ := 30.0
const T0 := 1000000   # the virtual clock's reading when a modelled step begins (usec)

## A railway whose step costs `base` ms per simulated second plus `lump` ms in the slice
## that crosses each whole second (the dispatcher's cycle and service entry, as on the
## shipped day), stepped as game/main.gd steps it during the draw, on a virtual clock:
## 30 Hz ticks with the engine's catch-up, a frame's ticks granted by the pacer, the
## step in world.step calls chosen by StepPacer.next_chunk and sliced at 0.05 s inside,
## stopping after the call that reaches the pacer's deadline, and a frame lasting
## max(draw, step). `change` (frame -> [base, lump]) makes the railway dearer or
## cheaper on the way.
func _model(pacer, speed: int, frames: int, base: float, lump: float, change := {}) -> Dictionary:
	var accumulated := 0.0
	var previous := 1000.0 / HZ
	var railway := 0.0
	var wall := 0.0
	var advanced_total := 0.0
	var steps := []
	var allowances := []
	var calls := 0
	for frame in frames:
		if change.has(frame):
			base = change[frame][0];lump = change[frame][1]
		accumulated += previous / 1000.0
		var ticks := floori(accumulated * HZ + .000001)
		accumulated -= ticks / HZ
		ticks = mini(ticks, pacer.ticks_per_frame(speed, 8))
		var amounts := []
		for i in ticks:
			var amount: float = pacer.grant(speed / HZ, speed, frame)
			if amount > 0.0:amounts.append(amount)
		allowances.append(pacer._allowance)
		var ms := 0.0
		if not amounts.is_empty():
			var stop := StepPacer.stop_usec(T0, pacer.step_ms_left())
			var advanced := 0.0
			var stopped := false
			for amount: float in amounts:
				var remaining := amount
				while remaining > .000001 and not stopped:
					var chunk := StepPacer.next_chunk(remaining, stop, T0, T0 + roundi(ms * 1000.0), advanced)
					remaining -= chunk;calls += 1
					var inside := chunk   # world.step slices what it is given
					while inside > .000001:
						var slice := minf(inside, StepPacer.SLICE)
						inside -= slice
						ms += base * slice + (lump if floorf(railway + slice + .000001) > floorf(railway + .000001) else 0.0)
						railway += slice
					advanced += chunk
					stopped = stop > 0 and T0 + roundi(ms * 1000.0) >= stop
			pacer.measured(ms, advanced)
			steps.append(ms);advanced_total += advanced
		var length := maxf(16.7, ms)
		wall += length / 1000.0
		previous = length
		pacer.observe(roundi(wall * 1000000.0), speed)
	return {steps = steps, allowances = allowances, achieved = advanced_total / wall, wall = wall, calls = calls, railway = advanced_total}

func test_normal_time_is_never_cut():
	var p := StepPacer.new()
	for frame in 200:
		var given := p.grant(1.0 / HZ, 1, frame)
		if not is_equal_approx(given, 1.0 / HZ):return "frame %d given %f" % [frame, given]
		if p.step_ms_left() != INF:return "normal time has a deadline"
		p.measured(500.0, given)   # however slow, normal time is not measured or cut
	if p.cost_ms_per_s != 0.0:return "normal time was measured: %f" % p.cost_ms_per_s
	if p.ticks_per_frame(1, 8) != 8:return "normal time keeps the engine's catch-up"
	return true

func test_off_cuts_nothing_but_still_measures():
	var p := StepPacer.new()
	p.enabled = false
	var given := p.grant(16.0 / HZ, 16, 1) + p.grant(16.0 / HZ, 16, 1) + p.grant(16.0 / HZ, 16, 1)
	if not is_equal_approx(given, 3 * 16.0 / HZ):return "given %f" % given
	if p.step_ms_left() != INF or p.ticks_per_frame(16, 8) != 8:return "an unpaced step must not be limited"
	p.measured(80.0, given)
	return true if is_equal_approx(p.cost_ms_per_s, 80.0 / given) else "cost %f" % p.cost_ms_per_s

func test_the_first_fast_frame_is_short_before_anything_is_measured():
	var p := StepPacer.new()
	var first := p.grant(16.0 / HZ, 16, 1)
	var cold := StepPacer.STEP_BUDGET_MS * StepPacer.HEADROOM / StepPacer.COLD_COST_MS_PER_S
	if not is_equal_approx(first, cold):return "first frame given %f, expected %f" % [first, cold]
	if first >= 16.0 / HZ:return "a cold start must not step a whole x16 tick"
	return true

func test_the_ticks_of_one_frame_share_its_allowance():
	var p := StepPacer.new()
	p.cost_ms_per_s = 75.0;p.last_seconds = 1.0
	var allowance := p.allowance()
	var total := 0.0
	for i in 3:total += p.grant(16.0 / HZ, 16, 7)
	if absf(total - allowance) > .000001:return "three ticks got %f of %f" % [total, allowance]
	var next := p.grant(16.0 / HZ, 16, 8)
	return true if next > 0.0 else "a new frame must get a new allowance"

func test_the_cost_is_the_step_time_over_the_railway_time_lately():
	var p := StepPacer.new()
	var frame := [0]
	var step := func(ms: float, seconds: float):
		frame[0] += 1
		p.grant(16.0 / HZ, 16, frame[0]);p.measured(ms, seconds)
	step.call(30.0, .4)   # 75 ms a simulated second
	if not is_equal_approx(p.cost_ms_per_s, 75.0):return "first measurement %f" % p.cost_ms_per_s
	p.last_seconds = 10.0
	if not is_equal_approx(p.allowance(), StepPacer.STEP_BUDGET_MS * StepPacer.HEADROOM / 75.0):return "allowance %f" % p.allowance()
	for i in 15:step.call(20.0, .4)   # six simulated seconds at 50 ms each
	if absf(p.cost_ms_per_s - 50.0) > 2.0:return "after six simulated seconds at 50 ms: %f" % p.cost_ms_per_s
	# A step that stopped inside the dispatcher's cycle: 30 ms for 0.1 s, 300 ms a
	# second. Averaged frame by frame it would have more than doubled the cost.
	step.call(30.0, .1)
	if p.cost_ms_per_s > 65.0:return "one dear call swung the cost to %f" % p.cost_ms_per_s
	for i in 8:step.call(40.0, .4)   # the railway twice as dear: 100 ms a simulated second
	return true if p.cost_ms_per_s > 85.0 else "after 3.2 simulated seconds at 100 ms: %f" % p.cost_ms_per_s

func test_after_normal_time_fast_forward_starts_in_short_frames():
	var p := StepPacer.new()
	p.cost_ms_per_s = 10.0   # measured long ago, on a quiet railway
	for frame in 30:p.grant(1.0 / HZ, 1, frame)
	var given := []
	for frame in range(30, 35):
		given.append(p.grant(16.0 / HZ, 16, frame))
		p.measured(1.0, given[-1])
	if given[0] > StepPacer.GROWTH / HZ + .000001:return "first fast frame given %f after normal time" % given[0]
	for i in range(1, given.size()):
		if given[i] > given[i - 1] * StepPacer.GROWTH + .000001:return "frame %d grew from %f to %f" % [i, given[i - 1], given[i]]
	return true

func test_a_step_stops_at_the_budget_and_a_frame_shares_it():
	var p := StepPacer.new()
	p.grant(16.0 / HZ, 16, 1)
	if not is_equal_approx(p.step_ms_left(), StepPacer.STEP_BUDGET_MS):return "left %f" % p.step_ms_left()
	p.measured(20.0, .2)
	if not is_equal_approx(p.step_ms_left(), StepPacer.STEP_BUDGET_MS - 20.0):return "left after a step %f" % p.step_ms_left()
	p.measured(40.0, .2)
	if p.step_ms_left() != 0.0:return "an overrun frame has nothing left"
	if StepPacer.stop_usec(1000, INF) != 0:return "no deadline must read 0"
	if StepPacer.stop_usec(1000, 30.0) != 31000:return "deadline %d" % StepPacer.stop_usec(1000, 30.0)
	return true if StepPacer.stop_usec(1000, -5.0) == 1000 else "a spent budget stops at once"

func test_a_call_is_given_the_slices_the_time_left_pays_for():
	if StepPacer.next_chunk(.5333, 0, 0, 0, 0.0) != StepPacer.STEP_CHUNK:return "no deadline: a whole chunk"
	if not is_equal_approx(StepPacer.next_chunk(.0333, 0, 0, 0, 0.0), .0333):return "never more than what is left"
	if StepPacer.next_chunk(.5333, 50000, 0, 0, 0.0) != StepPacer.SLICE:return "with a deadline the first call is one slice"
	# 5 slices took 10 ms: 2 ms a slice.
	if StepPacer.next_chunk(.5333, 30000, 0, 10000, .25) != StepPacer.STEP_CHUNK:return "20 ms left pays for more than a chunk"
	if not is_equal_approx(StepPacer.next_chunk(.5333, 16000, 0, 10000, .25), .15):return "6 ms left pays for three slices"
	if StepPacer.next_chunk(.5333, 11000, 0, 10000, .25) != StepPacer.SLICE:return "1 ms left: one slice"
	if StepPacer.next_chunk(.5333, 9000, 0, 10000, .25) != StepPacer.SLICE:return "past the deadline: still one slice"
	return true if StepPacer.next_chunk(.5333, 0, 0, 0, 0.0, StepPacer.SLICE) == StepPacer.SLICE else "a call a slice, as before"

func test_unpaced_the_step_spirals_and_paced_it_stays_near_the_budget():
	# 50 ms a simulated second plus a 25 ms lump each second: 75, about 22:00 on the
	# shipped day. At x16 the step of a frame is longer than the frame.
	var off := StepPacer.new();off.enabled = false
	var spiral := _model(off, 16, 120, 50.0, 25.0)
	var worst: float = spiral.steps.max()
	if worst < 200.0:return "the model should show the spiral without pacing (worst step %.0f ms)" % worst
	var on := StepPacer.new()
	var paced := _model(on, 16, 600, 50.0, 25.0)
	var limit: float = StepPacer.STEP_BUDGET_MS + 25.0 + 50.0 * StepPacer.SLICE
	for ms: float in paced.steps:
		if ms > limit + .001:return "paced step %.1f ms over budget plus one slice (%.1f)" % [ms, limit]
	var mean: float = paced.steps.reduce(func(a, b):return a + b, 0.0) / paced.steps.size()
	if mean < StepPacer.STEP_BUDGET_MS * .7:return "the budget is wasted: mean step %.1f ms" % mean
	if paced.achieved < 8.0 or paced.achieved > 16.0:return "achieved x%.1f" % paced.achieved
	# A call is given several slices: far fewer calls than the slices stepped.
	var slices: float = paced.railway / StepPacer.SLICE
	if paced.calls > slices / 2.0:return "%d calls for %.0f slices" % [paced.calls, slices]
	return true if on.shown_rate() > 0 and on.shown_rate() < 16 else "the speed reached is not shown (%d)" % on.shown_rate()

func test_x8_on_a_railway_that_keeps_up_is_left_alone():
	var p := StepPacer.new()
	var run := _model(p, 8, 600, 30.0, 10.0)   # 40 ms a simulated second: x8 needs 11 ms a tick
	if run.achieved < 7.9:return "x8 reached only x%.2f" % run.achieved
	return true if p.shown_rate() == 0 else "a railway keeping up must not show a lower speed"

func test_a_busier_railway_is_met_within_a_few_frames():
	var p := StepPacer.new()
	var run := _model(p, 16, 400, 40.0, 10.0, {200: [100.0, 40.0]})
	var limit: float = StepPacer.STEP_BUDGET_MS + 40.0 + 100.0 * StepPacer.SLICE
	for i in range(200, run.steps.size()):
		if run.steps[i] > limit + .001:return "step %d took %.1f ms after the railway got busier" % [i, run.steps[i]]
	# Up front, a frame is soon given about what the budget buys at the new cost.
	var target: float = StepPacer.STEP_BUDGET_MS * StepPacer.HEADROOM / 140.0
	for i in range(208, 400):
		if run.allowances[i] > target * 2.0:return "frame %d still given %.2f s (about %.2f buys the budget)" % [i, run.allowances[i], target]
	return true

func test_the_speed_reached_is_averaged_and_shown_only_when_behind():
	var p := StepPacer.new()
	var now := [0]
	var feed := func(frames: int, seconds: float, speed: int):
		for i in frames:
			var frame: int = now[0] / 30000
			p.grant(speed / HZ, speed, frame)
			p.measured(30.0, seconds)
			now[0] += 30000
			p.observe(now[0], speed)
	feed.call(300, .3, 16)   # 0.3 s every 30 ms: x10
	if absf(p.achieved() - 10.0) > .1:return "reached x%.2f" % p.achieved()
	if p.shown_rate() != 10:return "shown x%d" % p.shown_rate()
	feed.call(300, .459, 16)   # x15.3: above FALLS_BEHIND but not KEEPS_UP, so still shown
	if p.shown_rate() != 15:return "x15.3 after x10 should stay shown, got %d" % p.shown_rate()
	feed.call(300, .477, 16)   # x15.9: keeps up again
	if p.shown_rate() != 0:return "x15.9 at x16 should not be shown"
	feed.call(300, .459, 16)   # x15.3 coming from above: not shown yet
	if p.shown_rate() != 0:return "x15.3 coming from x15.9 should not be shown"
	feed.call(300, .054, 2)   # x1.8 of x2 is behind, but would read as ×2 (×2)
	return true if p.achieved() < 1.9 and p.shown_rate() == 0 else "x%.2f at x2 shown as x%d" % [p.achieved(), p.shown_rate()]

func test_the_speed_reached_starts_again_after_a_pause_or_another_speed():
	var p := StepPacer.new()
	var now := 0
	for frame in 100:
		p.grant(16 / HZ, 16, frame);p.measured(30.0, .3);now += 30000;p.observe(now, 16)
	if p.shown_rate() == 0:return "x10 at x16 should show"
	p.observe(now + 30000, 0)   # paused
	if p.achieved() != 0.0 or p.shown_rate() != 0:return "a pause must start the average again"
	for frame in range(100, 200):
		p.grant(16 / HZ, 16, frame);p.measured(30.0, .3);now += 30000;p.observe(now, 16)
	p.observe(now + 30000, 8)   # another speed asked for
	return true if p.achieved() == 0.0 and p.shown_rate() == 0 else "a new speed must start the average again"

func test_while_fast_forwarding_a_frame_runs_few_catch_up_ticks():
	var p := StepPacer.new()
	if p.ticks_per_frame(16, 8) != StepPacer.MAX_TICKS or p.ticks_per_frame(2, 8) != StepPacer.MAX_TICKS:return "fast-forward"
	return true if p.ticks_per_frame(1, 8) == 8 and p.ticks_per_frame(16, 2) == 2 else "normal time or a lower project limit"

func test_stats_count_the_frames_that_were_cut():
	var p := StepPacer.new()
	p.cost_ms_per_s = 75.0;p.last_seconds = 1.0
	p.grant(16.0 / HZ, 16, 1);p.grant(16.0 / HZ, 16, 1);p.measured(30.0, .45)   # cut up front
	p.grant(16.0 / HZ, 16, 2);p.measured(10.0, 16.0 / HZ)                    # whole
	p.grant(1.0 / HZ, 1, 3)                                                    # normal time, not counted
	p.grant(0.0, 1, 4)
	var s := p.stats()
	if s.frames != 2 or s.cut_frames != 1:return str(s)
	return true if absf(s.cut_seconds - (2 * 16.0 / HZ - .45)) < .01 else "cut %f" % s.cut_seconds

func test_the_game_steps_a_few_slices_a_call_and_stops_between_calls():
	var game = load("res://game/main.gd").new()
	game.world = FirstLine.build_dispatch()
	game.train = game.world.trains.T1
	var reference := FirstLine.build_dispatch()
	var began: float = game.world.time
	var whole: float = game._run_steps([.5, .3])
	var cut: float = game._run_steps([.5], Time.get_ticks_usec() - 1)   # the deadline has passed
	var ended: float = game.world.time
	var head: float = game.train.head_s
	game.free()
	if not is_equal_approx(whole, .8) or not is_equal_approx(cut, StepPacer.SLICE):return "stepped %f then %f" % [whole, cut]
	if not is_equal_approx(ended - began, .85):return "railway advanced %f" % (ended - began)
	# The same calls: at most STEP_CHUNK each, then one slice, the deadline being past.
	for amount in [.5, .3]:
		var remaining: float = amount
		while remaining > .000001:
			var chunk := StepPacer.next_chunk(remaining, 0, 0, 0, 0.0)
			remaining -= chunk;reference.step(chunk)
	reference.step(StepPacer.SLICE)
	return true if reference.time == ended and reference.trains.T1.head_s == head else "the step differs from the same calls"

func test_the_clock_card_shows_the_speed_reached_beside_the_one_asked():
	if Card.rate_text(16, 11) != "×16 (×11)":return Card.rate_text(16, 11)
	if Card.rate_text(16) != "×16" or Card.rate_text(8, 8) != "×8":return "a speed that keeps up shows alone"
	return true

func test_the_benchmark_says_whether_fast_forward_was_paced():
	var forward := {view = "day_fast_forward_x16", frames = 600, metrics = {frame_ms = {median = 32.0, p99 = 40.0}},
		fast_forward = {requested = 16, achieved = 10.5, paced = true, pacing = {cut_share = .9}}}
	var summary := Benchmark.summary({cases = [forward]})
	if summary.fast_forward.size() != 1:return str(summary)
	var row: Dictionary = summary.fast_forward[0]
	if not row.paced or not is_equal_approx(row.reached, 10.5) or roundi(row.fps) != 31:return str(row)
	forward.fast_forward.erase("paced")
	return true if Benchmark.summary({cases = [forward]}).fast_forward[0].paced == false else "an old report reads as unpaced"
