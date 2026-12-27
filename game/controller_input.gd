extends Node
## One active standard gamepad. UI receives native actions; simulation stays untouched.
const Shape := preload("res://game/controller_math.gd")
const Camera := preload("res://game/controller_camera.gd")
const TSW := preload("res://game/controller_tsw.gd")
const CameraMotion := preload("res://game/controller_camera_motion.gd")
const Assist := preload("res://game/controller_assist.gd")
const MENU_PAGES := ["game_speed","controller_actions","train_controls","view_controls","sound_controls","points","controllers","passengers","coaches","controller_guide"]
const HELP := TSW.HELP
const LEGACY_HELP := HELP # Old callers/settings migrate to the same scheme.
const KEYS := {
	"pilot":KEY_4, "head_left":KEY_Q, "head_right":KEY_E,
	"ai":KEY_A, "emergency":KEY_SPACE, "coast":KEY_X, "reverse":KEY_R,
	"horn":KEY_H, "view":KEY_TAB, "passenger":KEY_V, "follow":KEY_F,
	"seat":KEY_HOME, "berths":KEY_B, "route":KEY_C, "dispatch":KEY_D,
	"timetable":KEY_M, "station1":KEY_1, "station2":KEY_2, "station3":KEY_3,
	"protection":KEY_P, "time":KEY_T, "history":KEY_F8, "performance":KEY_F10,
	"track_down":KEY_BRACKETLEFT, "track_up":KEY_BRACKETRIGHT,
	"clang_down":KEY_COMMA, "clang_up":KEY_PERIOD, "joints":KEY_J,
	"progress":KEY_F12, "doors":KEY_O,
}
var game
var active_device := -1
var controller_mode := false
var deadzone := .18
var sensitivity := 1.0
var invert_y := false
var vibration := .35
var settings_path := "user://controller.cfg"
var tsw_layout := true
var _dpad_button := -1
var _dpad_time := 0.0
var _dpad_used := false
var _running := false
var _coast_direction := 0.0
var _coast_time := 0.0
var _camera_down := false
var _camera_hold_time := 0.0
# Held R3 = TSW camera shift (see controller_camera_shift.gd).
var _seat_hold_down := false
var last_inside := "pilot"
var last_outside := "follow_close"
var home_fov := -1.0
var _seat_hold_used := false
var _seat_hold_time := 0.0
var _free_train_controls := false

var _operation_down := false
var _operation_used := false
var _operation_time := 0.0
var _view_down := false
var _view_used := false
var _view_time := 0.0
var _axes := PackedFloat32Array([0,0,0,0,0,0])
var _buttons := {}
var _armed := false
var _focused := true
var _context := ""
var _direction := Vector2i.ZERO
var _repeat_time := 0.0
var _assist
var _menu_parents := {}
var _returning_menu := false

func _ready() -> void:
	_load_settings()
	_assist = Assist.new()
	game.hud.add_child(_assist)
	Input.ignore_joypad_on_unfocused_application = true
	# This router owns pad repeat, focus and popup input; keep native keyboard bindings.
	for action in InputMap.get_actions():
		if not str(action).begins_with("ui_"): continue
		for event in InputMap.action_get_events(action):
			if event is InputEventJoypadButton or event is InputEventJoypadMotion:
				InputMap.action_erase_event(action,event)
	Input.joy_connection_changed.connect(_connection_changed)
	for picker in game.dispatcher.pickers():
		picker.get_popup().window_input.connect(_popup_input)
	var devices := Input.get_connected_joypads()
	if not devices.is_empty(): _adopt(devices[0])

func _exit_tree() -> void:
	_stop_vibration()

func _adopt(device: int) -> void:
	active_device = device
	_axes.fill(0)
	_buttons.clear()
	if device in Input.get_connected_joypads():
		for axis in 6: _axes[axis] = Input.get_joy_axis(device,axis)
		for button in 15:
			if Input.is_joy_button_pressed(device,button): _buttons[button] = true
	neutralize()

func _connection_changed(device: int, connected: bool) -> void:
	if connected and active_device < 0:
		_adopt(device)
		game.hud.toast("Controller connected · release controls · Menu/Start opens controls")
	elif not connected and device == active_device:
		_stop_vibration()
		active_device = -1
		_axes.fill(0)
		_buttons.clear()
		neutralize()
		if game.time_skip!=null and game.time_skip.running():
			game.time_skip.cancel()
			game.hud.toast("Controller disconnected · stopping the advance",true)
			return
		game._set_paused(true)
		game.hud.show_modal("pause",game.labels_enabled)
		_set_mode(true)
		game.hud.toast("Controller disconnected · simulation paused · reconnect or use keyboard",true)

func neutralize() -> void:
	TSW.reset(self)
	if _assist != null: _assist.hide()
	_armed = false
	_direction = Vector2i.ZERO
	_repeat_time = 0
	_stop_vibration()

func window_focus(value: bool) -> void:
	_focused = value
	if value and active_device >= 0: _adopt(active_device)
	else: neutralize()

func _neutral() -> bool:
	return Shape.stick(Vector2(_axes[0],_axes[1]),deadzone) == Vector2.ZERO and Shape.stick(Vector2(_axes[2],_axes[3]),deadzone) == Vector2.ZERO and Shape.handle(_axes[5],_axes[4]) == 0 and _buttons.is_empty()

func drive_input() -> float:
	if active_device < 0 or not _armed or not _focused or game.paused or _ui_open() or _context not in ["drive","free"]: return 0
	if CameraMotion.is_free(game.cam)!=(_context=="free"):return 0
	if game.train.automatic or game.walker.active or game._passenger_seated() or game.cam.mode==2 or _dpad_button!=-1 or _operation_down or _view_down or _seat_hold_down: return 0
	if CameraMotion.is_free(game.cam):return 0
	return TSW.direction(self,game.train.controller)

func drive_handle(current: float, travel: float) -> float:
	var direction:=drive_input()
	if direction==0: return current
	return TSW.handle(self,current,travel)

## Throttle or brake asked for with no train to drive (on foot, docs/on-foot.md): main.gd
## then says so now and then.
func drive_wanted() -> bool:
	if active_device<0 or not _armed or not _focused or game.paused or _ui_open() or _context!="drive":return false
	if _dpad_button!=-1 or _operation_down or _view_down or _seat_hold_down:return false
	return TSW.direction(self,0.0)!=0.0

func walk_input() -> Vector2:
	if active_device<0 or not _armed or not _focused or game.paused or _ui_open() or _dpad_button!=-1 or _operation_down or _view_down or _seat_hold_down: return Vector2.ZERO
	return Shape.stick(Vector2(_axes[0],_axes[1]),deadzone)

func walk_running() -> bool:
	# TSW: hold RT to run on foot.
	return walk_input()!=Vector2.ZERO and Shape.trigger(_axes[5])>.35

func trigger(axis: int) -> float:
	return Shape.trigger(_axes[axis])

func _set_mode(value: bool) -> void:
	if value == controller_mode: return
	controller_mode = value
	game.hud.controller_active = value
	game.hud._refresh_visibility()
	if value and _ui_open(): _ensure_focus()
	elif not value:
		var focus := get_viewport().gui_get_focus_owner()
		if focus != null: focus.release_focus()

func _popup_input(event: InputEvent) -> void:
	if not (event is InputEventJoypadButton or event is InputEventJoypadMotion): return
	var popup = _popup()
	if popup != null: popup.set_input_as_handled()
	elif _confirmation() != null: _confirmation().set_input_as_handled()
	_input(event)

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed:
		_set_mode(false)
		return
	if event is InputEventMouseButton or (event is InputEventMouseMotion and event.relative.length() > 2):
		_set_mode(false)
		return
	if not (event is InputEventJoypadButton or event is InputEventJoypadMotion): return
	get_viewport().set_input_as_handled()
	if not _focused: return
	var intentional: bool = event.pressed if event is InputEventJoypadButton else absf(event.axis_value) > .25
	if active_device < 0 and intentional: _adopt(event.device)
	if event.device != active_device: return
	if intentional: _set_mode(true)
	if event is InputEventJoypadMotion:
		if event.axis >= 0 and event.axis < 6: _axes[event.axis] = clampf(event.axis_value,-1,1)
		if Shape.handle(_axes[5],_axes[4])==0:_coast_direction=0
		return
	if game.station_boards!=null and game.station_boards.panel_open():
		if event.pressed:game.station_boards.pad(event.button_index)
		return
	if event.pressed: _buttons[event.button_index] = true
	else: _buttons.erase(event.button_index)
	if not game.paused and not _ui_open() and _armed and Camera.button(self,event): return
	if not event.pressed:
		if _armed and not game.paused and not _ui_open(): TSW.button(self,event)
		return
	if event.button_index == JOY_BUTTON_START:
		_close_popups()
		if game.hud.modal.is_empty(): game._ui_action("pause")
		else: _back()
		return
	if _ui_open():
		_ensure_focus()
		if game.hud.modal=="pause" and event.button_index in [JOY_BUTTON_LEFT_SHOULDER,JOY_BUTTON_RIGHT_SHOULDER]:
			game.hud.pause_menu.set_page(game.hud.pause_menu.page+(-1 if event.button_index==JOY_BUTTON_LEFT_SHOULDER else 1));return
		if game.hud.modal=="controller_guide" and event.button_index in [JOY_BUTTON_LEFT_SHOULDER,JOY_BUTTON_RIGHT_SHOULDER]:
			game.hud.control_guide.open(game.hud.control_guide.page+(-1 if event.button_index==JOY_BUTTON_LEFT_SHOULDER else 1));return
		if game.hud.modal.is_empty() and _popup()==null:
			if game.dispatcher._confirm.visible:
				if event.button_index==JOY_BUTTON_B: game.dispatcher.cancel_handover();return
			elif event.button_index in [JOY_BUTTON_LEFT_SHOULDER,JOY_BUTTON_RIGHT_SHOULDER]:
				game.dispatcher.focus_zone(-1 if event.button_index==JOY_BUTTON_LEFT_SHOULDER else 1);return
			elif event.button_index in [JOY_BUTTON_X,JOY_BUTTON_LEFT_STICK]: game.dispatcher.locate_player();return
			elif event.button_index==JOY_BUTTON_Y: game.dispatcher.toggle_follow();return
		if game.hud.modal=="sound_mix" and game.hud.sound_mix.pad_button(event.button_index):return
		# The journey's weather (game/weather_prompt.gd): Y another map, X find, LB / RB weather or sliders.
		if game.hud.modal=="graphics:weather" and game.hud.weather_prompt.visible and event.button_index in [JOY_BUTTON_X,JOY_BUTTON_Y,JOY_BUTTON_LEFT_SHOULDER,JOY_BUTTON_RIGHT_SHOULDER]:game.hud.weather_prompt.pad_button(event.button_index);return
		match event.button_index:
			JOY_BUTTON_A: _ui_pulse("ui_accept")
			JOY_BUTTON_B: _back()
			JOY_BUTTON_LEFT_STICK:
				if game.hud.modal.is_empty(): _back()
			JOY_BUTTON_LEFT_SHOULDER: _ui_pulse("ui_page_up" if _popup() != null else "ui_focus_prev")
			JOY_BUTTON_RIGHT_SHOULDER: _ui_pulse("ui_page_down" if _popup() != null else "ui_focus_next")
			JOY_BUTTON_BACK:
				if game.hud.modal.is_empty(): game.dispatcher.toggle_timetable()
		return
	if game.paused: return
	if _armed: TSW.button(self,event)



func shortcut(action: String) -> void:
	if action=="ai":TSW.driver(self,game.train.automatic);return
	if action=="free":Camera.free_platform(game);return
	if action=="stand": game.walker.toggle_seat();return
	if action=="crouch": game.walker.toggle_crouch();return
	if not KEYS.has(action): return
	var event := InputEventKey.new()
	event.physical_keycode = KEYS[action]
	event.shift_pressed = action=="head_right"
	event.set_meta("controller_command",true)
	event.pressed = true
	# Reuse the keyboard command path without injecting a held keyboard state.
	game._unhandled_input(event)

func perform(action: String) -> void:
	game.hud.show_modal("")
	game._set_paused(false)
	if action.begins_with("station"): game.cam.set_mode(0)
	shortcut(action)

func remember_menu_entry(page: String) -> void:
	if _returning_menu or page not in MENU_PAGES or game.hud.modal==page:return
	# Store the actual caller, including actions entered directly from gameplay.
	_menu_parents[page]=game.hud.modal

func remember_overlay_entry(page: String) -> void:
	if not _returning_menu and game.hud.modal!="saved_games":_menu_parents[page]=game.hud.modal

func menu_back(page: String="") -> void:
	if page.is_empty():page=game.hud.modal
	var parent: String=_menu_parents.get(page,"pause")
	if parent==page:parent="pause"
	_returning_menu=true
	if parent.is_empty():
		game.hud.show_modal("");game._set_paused(false)
	elif parent=="pause":game.hud.show_modal("pause",game.labels_enabled)
	else:game._ui_action(parent)
	_returning_menu=false

func action_context() -> Dictionary:
	var stations:=[]
	for i in mini(3,game.world.stations.size()):stations.append(game.world.stations[i].name)
	return {untied=game.get("player_tied")==false, automatic=game.train.automatic, passenger_seated=game._passenger_seated(), walking=game.walker.active, emergency=game.train.emergency, stopped=absf(game.train.speed)<.1, quick_from_game=_menu_parents.get("controller_actions","pause")=="", chords=tsw_layout or game.walker.active, station_views=stations}

func _service_ui() -> bool:
	return game.get("service_editor") != null and game.service_editor.visible

func _pickers() -> Array:
	var result: Array = game.dispatcher.pickers()
	if _service_ui(): result.append_array(game.service_editor.pickers)
	return result

func _confirmation():
	return game.service_editor.confirm_play if _service_ui() and game.service_editor.confirm_play.visible else null

func _ui_open() -> bool:
	return not game.hud.modal.is_empty() or game.dispatcher._root.visible

func _popup():
	for picker in _pickers():
		if picker.get_popup().visible: return picker.get_popup()
	return null

func _close_popups() -> void:
	var popup = _popup()
	if popup != null: popup.hide()

func _ensure_focus() -> void:
	if not controller_mode or _popup() != null: return
	if game.hud.modal.is_empty() and game.dispatcher._root.visible and game.dispatcher._confirm.visible:
		var owner:=get_viewport().gui_get_focus_owner()
		if owner==null or not game.dispatcher._confirm.is_ancestor_of(owner):game.dispatcher._confirm_no.grab_focus()
		return
	if _confirmation() != null:
		if _confirmation().gui_get_focus_owner() == null: _confirmation().get_cancel_button().grab_focus()
		return
	if _service_ui():
		var owner := get_viewport().gui_get_focus_owner()
		if owner == null or not game.service_editor.panel.is_ancestor_of(owner):
			game.service_editor.roster.grab_focus()
		return
	var focus := get_viewport().gui_get_focus_owner()
	var container: Control = game.hud.pause_menu if game.hud.modal=="pause" else (game.hud.control_guide if game.hud.modal=="controller_guide" else (game.hud._buttons if not game.hud.modal.is_empty() else game.dispatcher._root))
	if focus == null or not focus.is_visible_in_tree() or not container.is_ancestor_of(focus):
		if not game.hud.modal.is_empty(): game.hud.focus_first()
		else: game.dispatcher.focus_first()

func _ui_pulse(action: String) -> void:
	_ensure_focus()
	if _popup() != null:
		_popup_action(action)
		return
	var target: Viewport = _confirmation() if _confirmation() != null else get_viewport()
	for pressed in [true,false]:
		var event := InputEventAction.new()
		event.action = action
		event.pressed = pressed
		target.push_input(event)

func _popup_action(action: String) -> void:
	# Native popup Windows own their keyboard events, so use their selection API.
	var popup = _popup()
	if popup == null: return
	if action == "ui_cancel":
		popup.hide()
		return
	var picker: OptionButton
	for candidate in _pickers():
		if candidate.get_popup() == popup: picker=candidate; break
	if picker == null: return
	var index: int = popup.get_focused_item()
	if action == "ui_accept":
		if index < 0: index = picker.selected
		if index >= 0 and not picker.is_item_disabled(index):
			picker.select(index)
			popup.hide()
			picker.item_selected.emit(index)
		return
	var step := 0
	if action in ["ui_down","ui_right","ui_page_down"]: step = 8 if action == "ui_page_down" else 1
	elif action in ["ui_up","ui_left","ui_page_up"]: step = -8 if action == "ui_page_up" else -1
	if step != 0 and picker.item_count > 0:
		popup.set_focused_item(clampi((picker.selected if index < 0 else index)+step,0,picker.item_count-1))

func _back() -> void:
	if _confirmation() != null:
		_confirmation().hide()
		return
	if game.dispatcher._root.visible and game.dispatcher._confirm.visible:
		game.dispatcher.cancel_handover()
		return
	if _popup() != null:
		_ui_pulse("ui_cancel")
		return
	if _service_ui():
		game._close_services()
		return
	if game.hud.modal in MENU_PAGES:
		menu_back();return
	if game.hud.modal.begins_with("graphics"):
		game.graphics_options.back();return
	match game.hud.modal:
		"confirm": game._cancel_action()
		"saved_games": game.save_load.back()
		"time_skip": game.time_skip.back()
		"help": game._close_help()
		"progress": game._close_progress()
		"pause": game._ui_action("resume")
		"sound_mix": preload("res://game/audio_menu.gd").back(game)
		"journey_report": game.journey_tools.book.page.back()
		"":
			game.dispatcher.set_open(false)
			neutralize()
		_: game.hud.show_modal("pause",game.labels_enabled)

func _nav_vector() -> Vector2:
	var buttons := Vector2(int(_buttons.has(JOY_BUTTON_DPAD_RIGHT))-int(_buttons.has(JOY_BUTTON_DPAD_LEFT)),int(_buttons.has(JOY_BUTTON_DPAD_DOWN))-int(_buttons.has(JOY_BUTTON_DPAD_UP)))
	return buttons if buttons != Vector2.ZERO else Shape.stick(Vector2(_axes[0],_axes[1]),deadzone)

func _repeat(direction: Vector2i, delta: float, navigate: Callable) -> void:
	if direction == Vector2i.ZERO:
		_direction = direction
		_repeat_time = 0
		return
	if direction != _direction:
		_direction = direction
		_repeat_time = .35
		navigate.call(direction)
	else:
		_repeat_time -= delta
		if _repeat_time <= 0:
			_repeat_time = .12
			navigate.call(direction)

func _process(delta: float) -> void:
	if game == null: return
	var context: String = game.hud.modal if not game.hud.modal.is_empty() else ("desk" if game.dispatcher._root.visible else ("walk" if game.walker.active else ("free" if CameraMotion.is_free(game.cam) else "drive")))
	if context != _context:
		if context=="free":_free_train_controls=false
		_context = context
		neutralize()
	if active_device < 0 or not _focused:
		if _assist!=null:_assist.hide()
		return
	if not _armed and _neutral(): _armed = true
	var right := Shape.stick(Vector2(_axes[2],_axes[3]),deadzone)
	var left := Shape.stick(Vector2(_axes[0],_axes[1]),deadzone)
	if _ui_open():
		if controller_mode: _ensure_focus()
		var desk_active: bool=game.hud.modal.is_empty() and _popup()==null and game.dispatcher._root.visible
		var nav:=_nav_vector()
		if desk_active:
			game.dispatcher.pad_navigation(left,right,_axes[5]-_axes[4],delta)
			if game.dispatcher._map.has_focus():nav=Vector2(int(_buttons.has(JOY_BUTTON_DPAD_RIGHT))-int(_buttons.has(JOY_BUTTON_DPAD_LEFT)),int(_buttons.has(JOY_BUTTON_DPAD_DOWN))-int(_buttons.has(JOY_BUTTON_DPAD_UP)))
		# The mixer takes the held direction itself: a held level runs (game/sound_mix_panel.gd).
		if game.hud.modal=="sound_mix":
			game.hud.sound_mix.hold(Shape.cardinal(nav),delta);return
		_repeat(Shape.cardinal(nav),delta,func(d):
			if desk_active and game.dispatcher._map.has_focus():game.dispatcher._map.navigate_target(Vector2(d))
			else:_ui_pulse("ui_right" if d.x > 0 else ("ui_left" if d.x < 0 else ("ui_down" if d.y > 0 else "ui_up"))))
		if _service_ui():
			_scroll_tree(game.service_editor.panel,right*650*delta)
		elif game.hud.modal=="controller_guide":
			game.hud.control_guide.scroll.scroll_vertical+=roundi(right.y*650*delta)
		elif game.hud.modal=="graphics:weather" and game.hud.weather_prompt.visible:
			game.hud.weather_prompt.scroll(right.y*650*delta)
		elif game.hud.modal=="journey_report":
			game.journey_tools.book.page.scroll(right.y*650*delta)
		elif not game.hud.modal.is_empty():
			game.hud._body.get_v_scroll_bar().value += right.y*650*delta
		elif game.dispatcher.timetable_open:
			_scroll_tree(game.dispatcher._timetable._table,right*650*delta)
	elif not game.paused and _armed:
		TSW.process(self,left,right,delta)
	if _assist!=null:_assist.update_pad(self)
	# Menu navigation must not read train state while the skip worker owns it.
	if _ui_open():
		var menu_hint: String="LS pan · LT/RT zoom · D-pad targets · A inspect · LB/RB areas · X "+("where you are" if game.get("player_tied")==false else "your train")+" · Y follow · B back" if context=="desk" else "D-pad / LS move · A select · B back · LB/RB next control · RS scroll"
		game.hud.set_controller_hint(menu_hint)
		return
	var driving_hint: String=TSW.hint(self)
	if CameraMotion.is_free(game.cam) and game.get("player_tied")!=false:driving_hint="AI driving · LS move · RS look · RT faster / LT slower · hold D-pad Left/Right pilot · Menu controls"
	if Camera.moving_tied(game):driving_hint="Camera tied to the train · LS move · RS look · RT faster / LT slower · L3 hold it here, train controls · A free camera"
	game.hud.set_controller_hint(driving_hint if _armed else "Release controller sticks, triggers and buttons to continue")

func _scroll_tree(node: Node, offset: Vector2) -> void:
	# Tree owns internal scrollbars; it exposes no public scrollbar getter.
	for child in node.get_children(true):
		if child is VScrollBar: child.value += offset.y
		elif child is HScrollBar: child.value += offset.x
		else: _scroll_tree(child,offset)

func _rumble() -> void:
	if vibration > 0 and active_device in Input.get_connected_joypads():
		Input.start_joy_vibration(active_device,vibration*.6,vibration,.15)

func coast_tick() -> void:
	if vibration>0 and active_device in Input.get_connected_joypads():
		Input.start_joy_vibration(active_device,vibration*.22,vibration*.1,.055)

func _stop_vibration() -> void:
	if active_device in Input.get_connected_joypads(): Input.stop_joy_vibration(active_device)

func open_points() -> void:
	game._set_paused(true)
	game.hud.controller_options["points"] = game.world.graph.switches
	game.hud.show_modal("points")

func throw_point(id: String) -> void:
	game._report(game.world.throw_switch(id),"Switch %s thrown" % id)
	open_points()
	call_deferred("_focus_setting","padpoint:"+id)

func open_settings() -> void:
	game._set_paused(true)
	var name := Input.get_joy_name(active_device) if active_device >= 0 else "No controller connected"
	if name.is_empty(): name = "Standard gamepad"
	game.hud.controller_options = {name=name,deadzone=deadzone,sensitivity=sensitivity,invert=invert_y,vibration=vibration,tsw=tsw_layout}
	game.hud.controller_options.merge(action_context(),true)
	game.hud.controller_help = HELP if tsw_layout else LEGACY_HELP
	game.hud.show_modal("controllers")

func change_setting(name: String) -> void:
	var prefs:=preload("res://game/controller_preferences.gd")
	var values: Dictionary={}
	for key in prefs.DEFAULTS:values[key]=get(key)
	prefs.cycle(values,name)
	for key in values:set(key,values[key])
	_save_settings()
	open_settings()
	call_deferred("_focus_setting","pad_setting:"+name)

func _focus_setting(action: String) -> void:
	if not controller_mode: return
	for button in game.hud._buttons.get_children():
		if button.get_meta("action","") == action: button.grab_focus()

func _load_settings() -> void:
	var values:=preload("res://game/controller_preferences.gd").read_settings(settings_path)
	for key in values:set(key,values[key])

func _save_settings() -> void:
	var prefs:=preload("res://game/controller_preferences.gd")
	var values: Dictionary={}
	for key in prefs.DEFAULTS:values[key]=get(key)
	if prefs.write_settings(values,settings_path)!=OK:game.hud.toast("Controller settings could not be saved",true)
