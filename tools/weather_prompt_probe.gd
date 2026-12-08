extends SceneTree
## What the weather step before a journey costs (docs/weather.md "The weather for your
## journey"): opens it for a service at 1600x900, walks the weathers, draws new weather maps,
## moves the sliders and looks for a storm, and prints the main thread's time for each step
## and for showing each forecast, and the worker's time a forecast.
##   godot --headless --path . --script res://tools/weather_prompt_probe.gd [-- --service=V001 --shots=<folder>]
const Prompt := preload("res://game/weather_prompt.gd")
const Overview := preload("res://game/weather_overview.gd")
const Starts := preload("res://persistence/service_starts.gd")

var prompt
var frames := 0
var steps: Array = []          # main thread ms of each input step
var shows: Array = []          # main thread ms of each forecast shown
var works: Array = []          # worker ms of each forecast
var service := "V001"
var shots := ""
var _plan: Array = []

func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--service="): service = arg.get_slice("=", 1)
		if arg.begins_with("--shots="): shots = arg.get_slice("=", 1)
	root.size = Vector2i(1600, 900)
	Overview.warm()
	var page := PanelContainer.new()
	page.add_theme_stylebox_override("panel", preload("res://game/menu_theme.gd").box(preload("res://game/menu_theme.gd").INK, 40))
	root.add_child(page)
	page.size = Vector2(1600, 900)
	prompt = Prompt.new()
	page.add_child(prompt)
	for i in 6: _plan.append(["down", 40])
	_plan.append(["choose:severe", 60])
	for i in 3: _plan.append(["y", 60])
	_plan.append(["rb", 20])
	for i in 4: _plan.append(["right", 20])
	_plan.append(["lb", 20])
	_plan.append(["x", 200])
	_plan.append(["choose:heavy", 60])
	_plan.append(["end", 0])

var _wait := 0
var _opened := false

func _process(_delta: float) -> bool:
	frames += 1
	if not _opened:
		if not Overview.railway_ready(): return false
		var row := {}
		var catalogue := Starts.catalogue()
		for r: Dictionary in catalogue.data.services:
			if r.id == service: row = r
		var t := Time.get_ticks_usec()
		prompt.open(row, false, "widespread")
		print("OPEN %.3f ms (main thread): list, stops, show %s" % [(Time.get_ticks_usec() - t) * .001, prompt.open_parts])
		_opened = true
		_wait = 60
		return false
	# How long showing a finished forecast took this frame.
	if prompt._shown_serial >= 0 and prompt.result.has("ms") and prompt.result.get("_seen", false) == false:
		prompt.result["_seen"] = true
		works.append(float(prompt.result.ms))
	if _wait > 0:
		_wait -= 1
		return false
	if _plan.is_empty(): return true
	var step: Array = _plan.pop_front()
	if step[0] == "end":
		_report()
		return true
	if not shots.is_empty():
		DirAccess.make_dir_recursive_absolute(shots)
		root.get_texture().get_image().save_png("%s/prompt-%02d.png" % [shots, frames])
	var t := Time.get_ticks_usec()
	match step[0]:
		"down": prompt.pad_button(JOY_BUTTON_DPAD_DOWN)
		"y": prompt.pad_button(JOY_BUTTON_Y)
		"x": prompt.pad_button(JOY_BUTTON_X)
		"rb": prompt.pad_button(JOY_BUTTON_RIGHT_SHOULDER)
		"lb": prompt.pad_button(JOY_BUTTON_LEFT_SHOULDER)
		"right": prompt.pad_button(JOY_BUTTON_DPAD_RIGHT)
		_:
			if str(step[0]).begins_with("choose:"): prompt.choose(prompt.rows.map(func(r): return r.id).find(str(step[0]).get_slice(":", 1)))
	steps.append([step[0], (Time.get_ticks_usec() - t) * .001])
	_wait = step[1]
	return false

func _report() -> void:
	var worst := 0.0
	var total := 0.0
	for s: Array in steps:
		worst = maxf(worst, s[1]); total += s[1]
		print("STEP %s %.3f ms" % [s[0], s[1]])
	print("STEPS mean %.3f ms, worst %.3f ms over %d" % [total / maxf(1, steps.size()), worst, steps.size()])
	works.sort()
	if not works.is_empty(): print("WORKER forecast median %.1f ms, worst %.1f ms over %d" % [works[works.size() / 2], works[-1], works.size()])
	print("SHOW forecast on the main thread: last %.3f ms, worst %.3f ms; its rows a frame worst %.3f ms" % [prompt.show_ms, prompt.show_worst, prompt.paint_worst])
	print("SENTENCE " + str(prompt.result.get("sentence", "")) + " / " + str(prompt.result.get("detail", "")))
