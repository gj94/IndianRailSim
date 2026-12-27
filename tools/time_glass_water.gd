extends "res://tools/glass_bench.gd"
## What the windscreen's water costs the graphics card, in a cab on its own (docs/windshield-rain.md,
## "An even load"): the GPU's time for it frame by frame, stage by stage, and what making it took.
## Windowed, about 25 s:
##   godot --path . --resolution 1280x720 --disable-vsync --script res://tools/time_glass_water.gd -- \
##     --model=vb_dtc --rain=1 --speed=33 --wipers=fast --quality=high [--fps=120,60,40] [--stages]
## With --events instead: a dry glass, its first rain, then six seconds outside and back in the cab, and
## the longest frame after each.
const Water := preload("res://game/glass_water.gd")
const EACH := 5.0
var paces := []
var stages := OS.get_cmdline_user_args().has("--stages")
var _at := 0
var _since := 0.0
var _rows := []
var _frames := 0

func _initialize() -> void:
	paces = [120, 90, 60, 40]
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--fps="): paces = Array(a.trim_prefix("--fps=").split(",")).map(func(f): return int(f))
	super()
	Water.timing = true
	Engine.max_fps = 120 if _events else paces[0]

var _events := OS.get_cmdline_user_args().has("--events")
const EVENTS := [["settling", 3.0], ["dry", 2.0], ["the first rain", 3.0], ["outside", 6.0], ["back in the cab", 3.0]]

func _happenings(delta: float) -> bool:
	_since += delta
	_rows.append([delta * 1000.0, Water.gpu_ms])
	if _since >= EVENTS[_at][1]:
		var frames := _rows.map(func(r): return r[0]); frames.sort()
		var water := _rows.map(func(r): return r[1])
		print("WATER %-16s longest frames %s ms, median %.2f; the water's own work at most %.2f ms a frame" % [EVENTS[_at][0],
			str(frames.slice(-3).map(func(v): return snappedf(v, 0.1))), frames[frames.size() / 2], water.max()])
		_rows.clear(); _since = 0.0; _at += 1
		if _at >= EVENTS.size():
			print("WATER made: programs %.1f ms, one glass %.1f ms" % [Water.made_ms.x, Water.made_ms.y])
			screen.release(); Water.forget()
			return true
	var raining := _at >= 2
	screen.idle = not raining
	screen.rain = args.rain if raining else 0.0
	wipers.update(delta, screen.rain, args.speed)
	screen.set_cab_visible(_at != 3)
	return false

func _process(delta: float) -> bool:
	if _events:
		if _happenings(delta): return true
		screen.speed = args.speed
		screen.wiper_sweep = Wipers.sweep(wipers.phase)
		screen.update(delta)
		Water.read_timing()
		return false
	if screen.water == null and _frames > 2 and not Water.supported():
		print("no compute here"); return true
	_frames += 1
	wipers.update(delta, args.rain, args.speed)
	screen.rain = args.rain; screen.speed = args.speed
	screen.wiper_sweep = Wipers.sweep(wipers.phase)
	screen.update(delta)
	Water.read_timing()
	_since += delta
	if _since > 1.5: _rows.append([Water.gpu_ms, Water.parts_done, delta * 1000.0])
	if _since < EACH: return false
	var ms := _rows.map(func(r): return r[0]); ms.sort()
	var mean: float = ms.reduce(func(a, b): return a + b, 0.0) / ms.size()
	var jump := 0.0
	for i in range(1, _rows.size()): jump += absf(_rows[i][0] - _rows[i - 1][0]) / (_rows.size() - 1)
	print("WATER %3d frames a second: mean %.2f ms a frame, median %.2f, 95th %.2f, 99th %.2f, most %.2f; from one frame to the next %.2f; a step %.2f" % [
		roundi(_rows.size() / (EACH - 1.5)), mean, ms[ms.size() / 2], ms[int(ms.size() * .95)], ms[int(ms.size() * .99)], ms[-1], jump, mean * _rows.size() / (EACH - 1.5) / 60.0])
	if stages:
		var whole := 0.0
		for k in Water.stage_ms: whole += Water.stage_ms[k]
		for k in Water.stage_ms: print("  %-12s %5.1f %%  %.3f ms a frame" % [k, 100.0 * Water.stage_ms[k] / whole, Water.stage_ms[k] / _rows.size()])
	Water.stage_ms.clear(); _rows.clear(); _since = 0.0; _at += 1
	if _at >= paces.size():
		print("WATER made: programs %.1f ms, one glass %.1f ms; %s cells, %d drops" % [Water.made_ms.x, Water.made_ms.y, screen.water.grid, screen.water.capacity])
		screen.release(); Water.forget()
		return true
	if stages and _at == paces.size() - 1: Water.by_stage = true
	Engine.max_fps = paces[_at]
	return false
