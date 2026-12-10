extends CanvasLayer
## Development console (presentation only; the user, 8 December 2026: "a console overlay with
## tilde key to show all kinds of debug info such as wetness levels, current rain level ... I
## wanna be able to immediately pause the sim so that I can ask you to take photos without pause
## menu").
##
## `  (the key under Esc)   the overlay: weather as it is now (rain rate, wetness, puddles, roof
##                          runoff, wind), the windscreen and body water, the clock, the train,
##                          the camera and the frame.
## \  or Pause              freeze: the game stops where it is with no menu over the picture; the
##                          camera still moves. The same key (or Esc) lets it run again. A frozen
##                          game stays as it is when its window loses focus.
##
## Pictures on request, in a run from the project folder only: a file `.local/shot-request` (its
## text is the picture's name; `!` in front hides the overlay for the picture, `+` shows it) is taken as the
## game's own picture, HUD and all, to `.local/shots/<name>.png`, whatever covers the window.
const MenuTheme := preload("res://game/menu_theme.gd")
const WeatherState := preload("res://game/weather_state.gd")
const REFRESH := 0.2
const REQUEST := "res://.local/shot-request"
const SHOTS := "res://.local/shots"

var game
var frozen := false
var _panel: PanelContainer
var _text: RichTextLabel
var _since := 0.0
var _poll := 0.0
var _from_source := not OS.has_feature("template")
var _found := {}
var _shot_name := ""
var _shot_wait := 0
var _shot_restore := -1

func _ready() -> void:
	name = "DebugConsole"
	layer = 120
	process_mode = Node.PROCESS_MODE_ALWAYS
	_panel = PanelContainer.new()
	_panel.add_theme_stylebox_override("panel", MenuTheme.glass(14, .86, MenuTheme.RADIUS_SMALL))
	_panel.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_panel.position = Vector2(16, -16)
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.visible = false
	add_child(_panel)
	_text = RichTextLabel.new()
	_text.bbcode_enabled = true
	_text.fit_content = true
	_text.scroll_active = false
	_text.autowrap_mode = TextServer.AUTOWRAP_OFF
	_text.custom_minimum_size = Vector2(560, 0)
	_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_text.add_theme_font_override("normal_font", MenuTheme.font(500, 100, true))
	_text.add_theme_font_override("bold_font", MenuTheme.font(700, 100, true))
	_text.add_theme_font_size_override("normal_font_size", MenuTheme.SMALL)
	_text.add_theme_font_size_override("bold_font_size", MenuTheme.SMALL)
	_text.add_theme_color_override("default_color", MenuTheme.TEXT)
	_panel.add_child(_text)

func _input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo): return
	var focus := get_viewport().gui_get_focus_owner()
	if focus is LineEdit or focus is TextEdit: return
	match event.physical_keycode:
		KEY_QUOTELEFT:
			_panel.visible = not _panel.visible
			_since = REFRESH
			get_viewport().set_input_as_handled()
		KEY_BACKSLASH, KEY_PAUSE:
			if toggle_freeze(): get_viewport().set_input_as_handled()

## Stops the game where it is, or lets it run again. False when it cannot (a menu is up, or the
## game is paused by its own menu).
func toggle_freeze() -> bool:
	if game == null or game.get("hud") == null: return false
	if frozen:
		frozen = false
		if game.paused and str(game.hud.modal).is_empty(): game._set_paused(false)
		return true
	if game.paused or not str(game.hud.modal).is_empty(): return false
	if game.get("benchmarking") == true: return false
	game._set_paused(true)
	frozen = true
	# A frozen picture is there to be looked at: the camera stays free.
	if game.cam != null: game.cam.set_process_unhandled_input(true)
	return true

func _process(delta: float) -> void:
	# The game's own menu or Esc let it run again: no longer frozen.
	if frozen and (game == null or not game.paused or not str(game.hud.modal).is_empty()): frozen = false
	if _from_source: _shots(delta)
	if not _panel.visible: return
	_since += delta
	if _since < REFRESH: return
	_since = 0.0
	_text.text = "\n".join(lines())

## The picture asked for, two frames after the overlay is as it should be in it.
func _shots(delta: float) -> void:
	if _shot_wait > 0:
		_shot_wait -= 1
		if _shot_wait > 0: return
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SHOTS))
		var path := ProjectSettings.globalize_path("%s/%s.png" % [SHOTS, _shot_name])
		var error := get_viewport().get_texture().get_image().save_png(path)
		print("SHOT %s %s" % [path, "saved" if error == OK else "failed (%d)" % error])
		if _shot_restore >= 0: _panel.visible = _shot_restore == 1
		_shot_restore = -1
		return
	_poll += delta
	if _poll < .25: return
	_poll = 0.0
	if not FileAccess.file_exists(REQUEST): return
	var asked := FileAccess.get_file_as_string(REQUEST).strip_edges()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(REQUEST))
	if asked.begins_with("!") or asked.begins_with("+"):
		_shot_restore = 1 if _panel.visible else 0
		_panel.visible = asked.begins_with("+")
		asked = asked.substr(1)
		_text.text = "\n".join(lines())
	_shot_name = asked.validate_filename() if not asked.is_empty() else "shot-%d" % Time.get_ticks_msec()
	_shot_wait = 3

func _node(key: String) -> Node:
	if not is_inside_tree(): return null
	var kept = _found.get(key)
	if kept != null and is_instance_valid(kept): return kept
	var found := get_tree().root.find_child(key, true, false)
	_found[key] = found
	return found

static func _n(value: float, digits: int = 2) -> String:
	return ("%." + str(digits) + "f") % value

func _head(title: String) -> String:
	return "[b][color=#%s]%s[/color][/b]" % [MenuTheme.ACCENT.to_html(false), title]

func _row(label: String, value: String) -> String:
	return "[color=#%s]%s[/color]  %s" % [MenuTheme.MUTED.to_html(false), label.rpad(14), value]

const COMPASS := ["N", "NNE", "NE", "ENE", "E", "ESE", "SE", "SSE", "S", "SSW", "SW", "WSW", "W", "WNW", "NW", "NNW"]

## The compass point of a direction on the map (x east, z south).
static func compass(direction: Vector2) -> String:
	var degrees := fposmod(rad_to_deg(atan2(direction.x, -direction.y)), 360.0)
	return COMPASS[int(round(degrees / 22.5)) % 16]

## How far it is to where it rains, along the bearing of each of the nearest cells: worked out
## on a worker with the field's `sample()` (a cell's `distance` is to its bounding circle,
## which for a long or ragged storm can be kilometres short of its rain).
class RainReach extends RefCounted:
	var field: Object
	var place := Vector2.ZERO
	var clock := 0.0
	var targets := PackedVector2Array()  # cell centres
	var ids := PackedInt64Array()
	var starts := PackedFloat32Array()  # each cell's bounding circle, metres: its rain is no nearer
	var reach := PackedFloat32Array()    # metres to rain along the bearing; -1 none within the cell
	func work() -> void:
		var out := PackedFloat32Array()
		for n in targets.size():
			var centre := targets[n]
			var towards := centre - place
			var far := towards.length() + 20000.0
			var dir := towards.normalized() if towards.length() > 1.0 else Vector2.UP
			var found := -1.0
			# From the cell's bounding circle: the rain of another cell overhead is not this one's.
			var s: float = starts[n] if n < starts.size() else 0.0
			var first := s
			# 500 m steps out to the far side of the cell, then back in 50 m steps.
			while s <= far:
				if float(field.sample(place + dir * s, clock).rain) >= .05:
					found = s
					break
				s += 500.0
			if found > 0.0:
				var back := maxf(first, found - 500.0)
				while back < found and float(field.sample(place + dir * back, clock).rain) < .05: back += 50.0
				found = back
			out.append(found)
		reach = out

var _reach_task := -1
var _reach := RainReach.new()
var _reach_shown := {}               # cell id -> metres to its rain
var _reach_since := 0.0

func _reach_update(cells: Array) -> void:
	if _reach_task >= 0:
		if not WorkerThreadPool.is_task_completed(_reach_task): return
		WorkerThreadPool.wait_for_task_completion(_reach_task)
		_reach_task = -1
		_reach_shown.clear()
		for i in _reach.ids.size(): _reach_shown[_reach.ids[i]] = _reach.reach[i]
	if Time.get_ticks_msec() - _reach_since < 500.0 or cells.is_empty(): return
	_reach_since = Time.get_ticks_msec()
	_reach.field = WeatherState.field
	_reach.place = WeatherState.place
	_reach.clock = WeatherState.cells_clock
	# (Packed arrays are values: filled here, then handed over whole.)
	var targets := PackedVector2Array()
	var ids := PackedInt64Array()
	var starts := PackedFloat32Array()
	for i in mini(3, cells.size()):
		targets.append(cells[i].centre)
		ids.append(int(cells[i].id))
		starts.append(float(cells[i].distance))
	_reach.targets = targets
	_reach.ids = ids
	_reach.starts = starts
	_reach_task = WorkerThreadPool.add_task(_reach.work, false, "Console: distance to rain")

func _exit_tree() -> void:
	if _reach_task >= 0: WorkerThreadPool.wait_for_task_completion(_reach_task)

## The weather over the whole map (docs/weather.md): the field's preset and seed, the gloom at
## the camera, and the three nearest rain cells round it from WeatherState.cells (published by
## the weather's worker): how far to where it actually rains along their bearing (worked out on
## a worker, above), whether they are coming this way, rain, storm, gloom, size and drift.
func field_lines() -> Array:
	var out := []
	var field = WeatherState.field
	if field == null:
		out.append(_row("field", "none (one weather everywhere)"))
		return out
	out.append(_row("field", "%s   seed %d   camera at %s, %s km   gloom here %s" % [field.preset, int(field.seed), _n(WeatherState.place.x / 1000.0, 1), _n(WeatherState.place.y / 1000.0, 1), _n(float(WeatherState.gloom))]))
	var cells: Array = WeatherState.cells
	if is_inside_tree(): _reach_update(cells)
	if cells.is_empty():
		out.append(_row("cells", "none within %d km" % int(preload("res://game/weather_field.gd").CELLS_REACH / 1000.0)))
	for i in mini(3, cells.size()):
		var cell: Dictionary = cells[i]
		var towards: Vector2 = cell.centre - WeatherState.place
		var velocity: Vector2 = cell.get("velocity", Vector2.ZERO)
		var coming := velocity.dot(-towards) > 0.0
		var where := ""
		var to_rain = _reach_shown.get(int(cell.get("id", -1)))
		if to_rain == null: where = "rain ... km %s" % compass(towards)
		elif float(to_rain) == 0.0: where = "raining here"
		elif float(to_rain) < 0.0: where = "no rain on the bearing %s" % compass(towards)
		else: where = "rain %s km %s" % [_n(float(to_rain) / 1000.0, 1), compass(towards)]
		out.append(_row("cell %d" % (i + 1), "%s   %s   rain %s  storm %s  gloom %s   %s km across%s   %s" % [where, "approaching" if coming else "moving away", _n(float(cell.rain)), _n(float(cell.storm)), _n(float(cell.get("gloom", 0.0))), _n(float(cell.radius) * .002, 0), "  (sheet)" if cell.get("sheet", false) else "", "%s at %s m/s" % [compass(velocity), _n(velocity.length(), 1)]]))
	return out
## The overlay's text, a line each (also what a test reads).
func lines() -> Array:
	var out := []
	var state := "running"
	if game != null and game.paused: state = "FROZEN (\\ to run)" if frozen else "paused (menu)"
	out.append("%s   [color=#%s]`  hide    \\  freeze[/color]" % [_head("CONSOLE"), MenuTheme.FAINT.to_html(false)])
	# Weather as it is now.
	out.append(_head("Weather"))
	out.append(_row("rain now", "%s  (0 dry .. 1 storm)   level %s, chosen %s" % [_n(WeatherState.rain), WeatherState.level, WeatherState.choice]))
	out.append(_row("wetness", "%s   puddles %s   cloud darkness %s" % [_n(WeatherState.wetness), _n(WeatherState.puddles), _n(WeatherState.darkness)]))
	var wet := _node("WeatherWet")
	if wet != null and wet.get("drips") != null:
		var drips = wet.drips
		out.append(_row("roof runoff", "%s   streams drawn: %d on roofs, %d on coaches" % [_n(maxf(float(drips.get("_runoff")), 0.0)), int(drips.get("static_count")), int(drips.get("coach_count"))]))
	out.append(_row("wind", "%s m/s   gust %s   shelter %s   flash %s" % [_n(WeatherState.wind.length(), 1), _n(WeatherState.gust), _n(WeatherState.shelter), _n(WeatherState.flash)]))
	out.append_array(field_lines())
	# Glass and bodies.
	var screen := _node("WindshieldRain")
	if screen != null:
		var view = screen.get("view")
		var glass := "no view"
		if view != null and is_instance_valid(view):
			var drops = view.get("drops")
			glass = "%s, %d drops, %d wipers" % ["idle (dry)" if view.idle else "wet", int(drops.n) if drops != null else 0, view.wipers.size()]
		out.append(_row("windscreen", "%s   wipers %s %s" % [glass, WeatherState.wiper_mode, _n(WeatherState.wiper_phase)]))
	var body := _node("WeatherBodyWater")
	if body != null:
		out.append(_row("body water", "%d simulations, %d cars dressed" % [int(body.get("sims")), int(body.get("dressed"))]))
	# The game.
	if game != null and game.get("world") != null:
		out.append(_head("Game"))
		# While a time skip runs its worker steps the railway: nothing of it is read here
		# (thread audit, 10 December 2026).
		var skipping: bool = game.get("time_skip") != null and game.time_skip.running()
		if skipping: out.append(_row("clock", "time skip running"))
		else: out.append(_row("clock", "%s   x%d   %s" % [game.world.clock_text(), int(game.time_scale), state]))
		var train = null if skipping else game.get("train")
		if train != null:
			var edge := str(train.path[0].edge) if not train.path.is_empty() else "?"
			out.append(_row("train", "%s   %s km/h   %s   on %s at %s m" % [train.id, _n(absf(train.speed) * 3.6, 1), "AI" if train.automatic else "manual", edge, _n(train.head_s, 0)]))
		var cam = game.get("cam")
		if cam != null:
			var mode := str(cam.mode)
			var modes = (cam.get_script() as Script).get_script_constant_map().get("Mode", {})
			var names: Array = modes.keys() if modes is Dictionary else []
			if int(cam.mode) >= 0 and int(cam.mode) < names.size(): mode = str(names[int(cam.mode)]).to_lower()
			var eye: Vector3 = cam.global_position
			out.append(_row("camera", "%s   at %s, %s, %s   fov %s" % [mode, _n(eye.x, 1), _n(eye.y, 1), _n(eye.z, 1), _n(cam.fov, 0)]))
	# The frame.
	out.append(_head("Frame"))
	out.append(_row("frame", "%d fps   %s ms   %d draw calls   %s M primitives" % [int(Engine.get_frames_per_second()), _n(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, 1), int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)), _n(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1e6, 2)]))
	out.append(_row("memory", "%d MB video   %d MB static   %d nodes" % [int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0), int(Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0), int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))]))
	return out
