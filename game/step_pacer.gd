extends RefCounted
## Frame pacing for fast-forward (game/main.gd). Every physics tick asks to advance
## the railway by delta x speed; the ticks of one frame together may advance it only
## as far as the frame can afford, `budget_ms` of step. On a busy railway the clock
## then runs slower than asked instead of the picture. Before this, at x16 on Kerala
## Round the Clock (70 trains) the step of a frame took longer than the frame, a slow
## frame queued more ticks and so a longer step, and the game settled near 5 fps (R97
## benchmark: 209 ms frames, the frame waiting 162 ms for the step).
##
## Two limits, both only while fast-forwarding:
## - Up front, a frame is given at most `budget_ms` x HEADROOM of railway time at the
##   step's measured cost: the milliseconds it took over the railway seconds it
##   advanced, in the last COST_WINDOW_S simulated seconds. Before anything is measured
##   the cost is taken as COLD_COST_MS_PER_S, and a frame never gets more than GROWTH
##   times what the frame before it got, so fast-forward starts in a few short frames.
## - The step itself stops at the budget (main.gd `_run_steps`, `next_chunk`). The cost
##   of a simulated second is lumpy: the dispatcher's cycle and service entry fall in
##   the first three slices of each second (about 28 of the 76 ms a simulated second
##   costs at 22:00), which an estimate cannot see coming.
## Time a frame cannot afford is not simulated. The railway is still stepped in 0.05 s
## slices (world.step slices what it is given) and a step stops only between calls, so
## the simulation stays exact; only how much railway time a frame advances changes.
## Pure: no scene tree (tests/test_step_pacer.gd). Tuned on a model of the game's frames
## around the real step: tools/benchmark_paced_frames.gd.

## The step one frame may cost, in milliseconds on the step's own thread. The step
## runs while the frame is drawn, so with a 15-20 ms draw a frame stays near 30-45 ms.
const STEP_BUDGET_MS := 30.0
## Railway time given up front, as a share of what the budget buys at the measured
## cost. Above 1, because the step's deadline cuts what does not fit.
const HEADROOM := 1.25
## The cost assumed before anything is measured (ms of step per simulated second):
## above the shipped day's busiest hour in the game (about 100), so the first frame of
## fast-forward is short rather than long.
const COLD_COST_MS_PER_S := 150.0
## Simulated seconds the cost is measured over: two of the dispatcher's once-a-second
## cycles, so one frame that stopped inside a cycle hardly moves it, and a dearer railway
## is met within a few frames. (A frame-by-frame average, tried first, was thrown upward
## by such frames and left about 7% of the budget unused.)
const COST_WINDOW_S := 2.0
## The railway's slice: world.step steps what it is given in slices of this...
const SLICE := .05
## ... and is given at most this much a call, because each call has a setup of its own
## (about 10 ms a simulated second at 22:00 when it was called for every slice).
const STEP_CHUNK := .25
## A frame is given at least one slice of railway time...
const MIN_SECONDS := SLICE
## ... and at most this many times what the frame before it was given.
const GROWTH := 2.0
## Physics ticks one frame may run while fast-forwarding (the engine's default is 8):
## a slow frame is not followed by a pile of catch-up ticks whose time is cut anyway.
const MAX_TICKS := 3
## Wall-clock seconds the speed reached is averaged over.
const RATE_WINDOW := 1.0
## The speed reached is shown beside the one asked for once it falls below this share
## of it, and no longer once it is back above KEEPS_UP.
const FALLS_BEHIND := .94
const KEEPS_UP := .97

## Off: nothing is cut (`--no-step-pacing`); the cost and the speed reached are still
## measured.
var enabled := true
var budget_ms := STEP_BUDGET_MS
var headroom := HEADROOM
## The step stops at the budget (tools can switch it off to compare).
var deadline := true
var cost_window_s := COST_WINDOW_S
## The step's cost, ms per simulated second; 0 until measured.
var cost_ms_per_s := 0.0
## Railway seconds the last frame that stepped was given.
var last_seconds := 0.0
## Since `reset_stats`: fast-forward frames that stepped, those of them that advanced
## less than their ticks asked for, and the railway time not simulated.
var frames := 0
var cut_frames := 0
var cut_seconds := 0.0
## Fast-forward ticks the railway did not step because scenery around the train was still
## loading (main.gd holds the railway then), and the railway time they asked for.
var held_ticks := 0
var held_seconds := 0.0
## Diagnostics (4 Dec 2026, x8 reaching x5.2): fast-forward physics ticks seen, ticks
## skipped while paused, ticks with nothing left to grant, steps dropped before the draw
## (loading began after the tick), and steps cut short because the observed train left.
var ticks := 0
var paused_ticks := 0
var spent_ticks := 0
var dropped_steps := 0
var dropped_seconds := 0.0
var exited_returns := 0
var _cost_ms := 0.0
var _cost_s := 0.0
var _frame := -1
var _fast := false
var _allowance := 0.0
var _wanted := 0.0
var _given := 0.0
var _stepped := 0.0
var _used_ms := 0.0
var _rate_sim := 0.0
var _rate_wall := 0.0
var _rate_pending := 0.0
var _rate_seen := -1
var _rate_scale := 0
var _showing := false

## Railway seconds the next frame may be given at most.
func allowance() -> float:
	var seconds := budget_ms*headroom/(cost_ms_per_s if cost_ms_per_s>0.0 else COLD_COST_MS_PER_S)
	if last_seconds>0.0:seconds=minf(seconds,last_seconds*GROWTH)
	return maxf(seconds,MIN_SECONDS)

## How much of `wanted` (one physics tick's delta x speed) to step, for a tick of
## process frame `frame`. Normal time, and everything when not enabled, is given whole.
func grant(wanted: float, time_scale: int, frame: int) -> float:
	if frame!=_frame:
		_end_frame()
		_frame=frame;_fast=false;_wanted=0.0;_given=0.0;_stepped=0.0;_used_ms=0.0
		_allowance=allowance()
	var given:=maxf(wanted,0.0)
	if time_scale>1:
		_fast=true
		_wanted+=given
		if enabled:given=clampf(_allowance-_given,0.0,given)
	_given+=given
	return given

func _end_frame() -> void:
	if _given<=0.0:return
	last_seconds=_given
	if not _fast:return
	frames+=1
	if _stepped<_wanted-.000001:
		cut_frames+=1;cut_seconds+=_wanted-_stepped

## Milliseconds the step may still run in the current frame (main.gd `_run_steps`
## stops about there). INF when nothing is cut.
func step_ms_left() -> float:
	if not enabled or not deadline or not _fast:return INF
	return maxf(0.0,budget_ms-_used_ms)

## The clock reading (usec) at which a step that began at `began_usec` with `left_ms`
## to run stops: 0, never, when `left_ms` is INF.
static func stop_usec(began_usec: int, left_ms: float) -> int:
	return began_usec+maxi(0,int(left_ms*1000.0)) if is_finite(left_ms) else 0

## How much of `remaining` the next world.step call is given, `now_usec` into a step
## that began at `began_usec` and has advanced `advanced` railway seconds. With no
## deadline (`stop_usec` 0) STEP_CHUNK. With one, the whole slices the time left pays
## for at what this step has cost a slice so far (one slice to begin with), at least
## one: so the step stops about where it stopped slice by slice, after the call that
## reaches the deadline. `most`: tools compare other chunks (SLICE: a call a slice).
static func next_chunk(remaining: float, stop_usec: int, began_usec: int, now_usec: int, advanced: float, most: float = STEP_CHUNK) -> float:
	var chunk:=most
	if stop_usec>0:
		chunk=SLICE
		if advanced>0.0:
			var slice_usec:=maxf(1.0,(now_usec-began_usec)*SLICE/advanced)
			chunk=clampf(floorf((stop_usec-now_usec)/slice_usec)*SLICE,SLICE,maxf(most,SLICE))
	return minf(remaining,chunk)

## A step of the current frame took `ms` on its thread and advanced the railway by
## `seconds`. Only fast-forward frames count: normal time is never cut.
func measured(ms: float, seconds: float) -> void:
	if not _fast or seconds<=0.0 or ms<0.0:return
	_used_ms+=ms;_stepped+=seconds;_rate_pending+=seconds
	# Milliseconds over railway seconds, both fading as the railway advances.
	var keep:=exp(-seconds/cost_window_s)
	_cost_ms=_cost_ms*keep+ms;_cost_s=_cost_s*keep+seconds
	cost_ms_per_s=_cost_ms/_cost_s

## Once a frame, with the wall clock and the speed asked for (0 when paused): the speed
## reached is averaged over the last RATE_WINDOW seconds of fast-forward and starts
## again after a pause, at normal speed and when another speed is asked for.
func observe(now_usec: int, time_scale: int) -> void:
	if time_scale<=1 or time_scale!=_rate_scale:
		_rate_sim=0.0;_rate_wall=0.0;_rate_pending=0.0;_rate_seen=-1;_showing=false
		_rate_scale=time_scale
		if time_scale<=1:return
	if _rate_seen>=0 and now_usec>_rate_seen:
		var dt:=(now_usec-_rate_seen)/1000000.0
		var keep:=exp(-dt/RATE_WINDOW)
		_rate_sim=_rate_sim*keep+_rate_pending
		_rate_wall=_rate_wall*keep+dt
	_rate_pending=0.0
	_rate_seen=now_usec
	var reached:=achieved()
	if reached<=0.0:_showing=false
	elif reached<time_scale*FALLS_BEHIND:_showing=true
	elif reached>=time_scale*KEEPS_UP:_showing=false

## Railway seconds per wall-clock second over the last RATE_WINDOW, 0 until known.
func achieved() -> float:
	return _rate_sim/_rate_wall if _rate_wall>=RATE_WINDOW*.5 else 0.0

## The speed reached, for showing beside the one asked for (×16 (×11)), or 0 while the
## railway keeps up (or when it would read as the speed asked for).
func shown_rate() -> int:
	var reached:=maxi(1,roundi(achieved()))
	return reached if _showing and reached<_rate_scale else 0

## Physics ticks a frame may run: MAX_TICKS while pacing fast-forward, else `normal`.
func ticks_per_frame(time_scale: int, normal: int) -> int:
	return mini(MAX_TICKS,normal) if enabled and time_scale>1 else normal

## A fast-forward tick held while scenery loads (main.gd).
func held(wanted: float, time_scale: int) -> void:
	if time_scale<=1:return
	held_ticks+=1;held_seconds+=maxf(wanted,0.0)

func reset_stats() -> void:
	frames=0;cut_frames=0;cut_seconds=0.0;held_ticks=0;held_seconds=0.0
	ticks=0;paused_ticks=0;spent_ticks=0;dropped_steps=0;dropped_seconds=0.0;exited_returns=0

## What a benchmark report keeps.
func stats() -> Dictionary:
	return {enabled=enabled,budget_ms=budget_ms,cost_ms_per_s=snappedf(cost_ms_per_s,.1),frames=frames,
		cut_frames=cut_frames,cut_share=snappedf(float(cut_frames)/maxi(1,frames),.001),cut_seconds=snappedf(cut_seconds,.01),
		held_ticks=held_ticks,held_seconds=snappedf(held_seconds,.01),
		ticks=ticks,paused_ticks=paused_ticks,spent_ticks=spent_ticks,dropped_steps=dropped_steps,
		dropped_seconds=snappedf(dropped_seconds,.01),exited_returns=exited_returns}
