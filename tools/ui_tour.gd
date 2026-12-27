extends Node
## Walks the game's screens by itself and saves what each one looks like, so UI work
## can be looked at with nobody at the PC (and with the PC locked: it reads the game's
## own picture, not the screen). Development only: `tools/` is not in the package.
##
##   Godot --path . --resolution 1600x900 -- --ui-tour=.local/ui/tour.txt
##
## The file is one step a line:
##   wait 1.5            seconds of real time
##   key ESCAPE          a key press and release (names as in the Godot key list;
##                       "Ctrl+S" style combinations work)
##   click 800 450       a left click at a point of the 1600x900 layout
##   shot home           saves <folder of the file>/shots/home.png
##   ride                waits until a journey is on screen and has finished loading
##   run <expression>    evaluated with the current scene as `self`
##   until <expression>  waits (up to ten minutes) until it is true
##   call <file.gd>      runs that script's `static func go(game)` with the current scene, and waits for it
##   quit
var steps: PackedStringArray
var folder := ""

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	name = "UiTour"
	_walk.call_deferred()

func _pause(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout

func _key(text: String) -> void:
	var event := InputEventKey.new()
	var parts := text.split("+")
	event.keycode = OS.find_keycode_from_string(parts[-1])
	event.physical_keycode = event.keycode
	event.ctrl_pressed = "Ctrl" in parts
	event.shift_pressed = "Shift" in parts
	event.alt_pressed = "Alt" in parts
	event.pressed = true
	Input.parse_input_event(event)
	await _pause(.08)
	var release: InputEventKey = event.duplicate()
	release.pressed = false
	Input.parse_input_event(release)

func _click(at: Vector2) -> void:
	var move := InputEventMouseMotion.new()
	move.position = at; move.global_position = at
	Input.parse_input_event(move)
	await _pause(.1)
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = at; event.global_position = at
		event.pressed = pressed
		Input.parse_input_event(event)
		await _pause(.06)

func _shot(label: String) -> void:
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(folder.path_join("shots"))
	if image.get_width() > 1600: image.resize(1600, roundi(1600.0 * image.get_height() / image.get_width()), Image.INTERPOLATE_LANCZOS)
	image.save_png(folder.path_join("shots").path_join(label + ".png"))
	print("ui-tour: saved ", label)

func _ride() -> void:
	var began := Time.get_ticks_msec()
	while Time.get_ticks_msec() - began < 240000:
		await _pause(.5)
		var scene := get_tree().current_scene
		if scene == null or not ("wv" in scene) or scene.wv == null: continue
		if scene.wv.loading or scene.wv.has_pending_work(): continue
		if "traffic_presentation" in scene and scene.traffic_presentation != null and not scene.traffic_presentation.builds.pending.is_empty(): continue
		await _pause(1.5)
		print("ui-tour: journey ready after %.1f s" % ((Time.get_ticks_msec() - began) * .001))
		return
	print("ui-tour: journey did not appear")

func _walk() -> void:
	await _pause(1.0)
	for line in steps:
		var step := line.strip_edges()
		if step.is_empty() or step.begins_with("#"): continue
		var word := step.get_slice(" ", 0)
		var rest := step.substr(word.length()).strip_edges()
		match word:
			"wait": await _pause(rest.to_float())
			"key": await _key(rest)
			"click": await _click(Vector2(rest.get_slice(" ", 0).to_float(), rest.get_slice(" ", 1).to_float()))
			"shot": await _shot(rest)
			"ride": await _ride()
			"until":
				var check := Expression.new()
				if check.parse(rest) != OK: print("ui-tour: cannot parse: ", rest); continue
				var waited := 0.0
				while waited < 600.0:
					var met: Variant = check.execute([], get_tree().current_scene, false)
					if met is bool and met: break
					await _pause(.25)
					waited += .25
				print("ui-tour: %s after %.1f s" % [rest, waited])
			"run":
				var expression := Expression.new()
				if expression.parse(rest) != OK: print("ui-tour: cannot parse: ", rest); continue
				var value: Variant = expression.execute([], get_tree().current_scene)
				if expression.has_execute_failed(): print("ui-tour: failed: ", rest, " - ", expression.get_error_text())
				elif value != null: print("ui-tour: ", rest, " = ", value)
			"call": await load(rest).go(get_tree().current_scene)
			"quit":
				get_tree().quit()
				return
			_: print("ui-tour: unknown step: ", step)
	print("ui-tour: finished")

static func start(tree: SceneTree) -> void:
	if tree.root.has_node("UiTour"): return
	for arg in OS.get_cmdline_user_args():
		if not arg.begins_with("--ui-tour="): continue
		var path := arg.trim_prefix("--ui-tour=")
		var file := FileAccess.open(path, FileAccess.READ)
		if file == null: print("ui-tour: cannot read ", path); return
		var tour: Node = load("res://tools/ui_tour.gd").new()
		tour.steps = file.get_as_text().replace("\r", "").split("\n")
		tour.folder = ProjectSettings.globalize_path(path).get_base_dir()
		tree.root.add_child.call_deferred(tour)
		return
