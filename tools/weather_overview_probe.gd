extends SceneTree
## What the weather screen costs (docs/weather.md "Choosing the weather"): opens the screen
## at 1600x900, walks every choice and plays each for a while, and prints the worker's time
## for a grid and the main thread's share each frame (pick-up and draw), worst and mean.
##   godot --headless --path . --script res://tools/weather_overview_probe.gd
## With `-- --shots=<folder>` (windowed run) it also saves the screen for each preset.
const Screen := preload("res://game/weather_screen.gd")
const Overview := preload("res://game/weather_overview.gd")

var screen: Control
var frames := 0
var main_ms: Array = []
var work_ms: Array = []
var pickup_ms: Array = []
var draw_ms: Array = []
var move_ms: Array = []
var by_choice := {}
var stage := 0
var opened_at := 0
var shots := ""
var shot_index := 0
var rain_tuning := 0.0

func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shots="): shots = arg.trim_prefix("--shots=")
		# --rain=1: every preset with the Rain slider there (its grid costs most).
		if arg.begins_with("--rain="): rain_tuning = float(arg.get_slice("=", 1))
	root.size = Vector2i(1600, 900)
	var page := PanelContainer.new()
	page.add_theme_stylebox_override("panel", preload("res://game/menu_theme.gd").box(preload("res://game/menu_theme.gd").INK, 40))
	root.add_child(page)
	page.size = Vector2(1600, 900)
	screen = Screen.new()
	page.add_child(screen)
	Overview.warm()

var _began := 0
var _last_pictures := 0

func _process(_delta: float) -> bool:
	frames += 1
	if frames == 3:
		var t := Time.get_ticks_usec()
		if rain_tuning != 0.0: screen.overview.tuning = {rain = rain_tuning}
		screen.open("clear")
		print("OPEN %.3f ms (main thread)" % ((Time.get_ticks_usec() - t) * .001))
		t = Time.get_ticks_usec()
		screen.open("clear")
		print("OPEN AGAIN %.3f ms" % ((Time.get_ticks_usec() - t) * .001))
		opened_at = frames
	if frames < 3: return false
	var ov = screen.overview
	# The main thread's share of the last frame: the overview's pick-up and draw.
	if ov.pictures != _last_pictures:
		_last_pictures = ov.pictures
		work_ms.append(ov.work_ms)
		if not by_choice.has(ov.choice): by_choice[ov.choice] = []
		by_choice[ov.choice].append(ov.work_ms)
		pickup_ms.append(ov.pickup_ms)
		draw_ms.append(ov.draw_ms)
	# Every 90 frames the next choice down the list.
	if (frames - opened_at) % 90 == 89:
		if not shots.is_empty():
			DirAccess.make_dir_recursive_absolute(shots)
			root.get_texture().get_image().save_png("%s/%02d_%s.png" % [shots, shot_index, screen.current().id])
			shot_index += 1
		stage += 1
		if stage >= screen.rows.size() * 2:
			_report()
			return true
		var t := Time.get_ticks_usec()
		screen.navigate(Vector2i.DOWN)
		move_ms.append((Time.get_ticks_usec() - t) * .001)
		if OS.get_cmdline_user_args().has("--each"): print("MOVE %s %.3f ms  %s" % [screen.current().id, move_ms[-1], str(screen.steps) + " add %.3f" % screen.overview.add_ms])
	return false

func _report() -> void:
	work_ms.sort(); main_ms.sort()
	var mean := func(a: Array) -> float:
		var s := 0.0
		for v in a: s += v
		return s / maxf(1.0, a.size())
	print("PICTURES %d   worker grid: median %.2f ms, worst %.2f ms" % [work_ms.size(), work_ms[work_ms.size() / 2] if not work_ms.is_empty() else 0.0, work_ms[-1] if not work_ms.is_empty() else 0.0])
	for pair in [["pick-up", pickup_ms], ["draw", draw_ms], ["next choice", move_ms]]:
		var a: Array = pair[1]
		a.sort()
		print("MAIN %s: mean %.3f ms, worst %.3f ms over %d" % [pair[0], mean.call(a), a[-1] if not a.is_empty() else 0.0, a.size()])
	# The overview plays at x900 with a picture every 120 railway seconds: 133 ms of real time a picture.
	for id in by_choice:
		var a: Array = by_choice[id]
		a.sort()
		print("WORKER %s: median %.1f ms, worst %.1f ms over %d (budget 133 ms a picture)" % [id, a[a.size() / 2], a[-1], a.size()])
	print("FRAMES %d" % frames)
