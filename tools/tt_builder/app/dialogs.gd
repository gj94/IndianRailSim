extends RefCounted
## The app's dialogs: fill realistic times, repeat, return working, the unsaved-changes
## question, open and save, the export's messages and the keyboard list. Each is made the
## first time it is needed, so none of them slows the start.

const Ops := preload("res://tools/tt_builder/app/ops.gd")
const Times := preload("res://tools/tt_builder/app/times.gd")
const Style := preload("res://tools/tt_builder/app/style.gd")

const KEYS := [
	["Ctrl+N / Ctrl+O", "New timetable / open one"],
	["Ctrl+S / Ctrl+Shift+S", "Save / save as"],
	["Ctrl+Z / Ctrl+Y", "Undo / redo (Ctrl+Shift+Z redoes too)"],
	["Ctrl+T", "New service"],
	["Ctrl+D", "Duplicate the service"],
	["Ctrl+PgUp / Ctrl+PgDn", "Previous / next service"],
	["Ctrl+F", "Filter the services"],
	["Delete, Alt+Up/Down", "In the list: delete, move the service"],
	["Tab / Enter", "Next cell (Shift: the one before)"],
	["Up / Down", "The cell above / below (on a platform: the platform before / after)"],
	["Escape", "Undo the typing in a cell"],
	["0615, 6:15, 06:15:30", "Times; +3 is three minutes after the time before"],
	["Space, S, P", "On the stop/pass cell: toggle, stop, pass"],
	["Ctrl+I / Ctrl+Delete", "Insert a call above / delete the call"],
	["Alt+Up / Alt+Down", "In the grid: move the call"],
	["Ctrl+P", "Insert the stations passed between this call and the next"],
	["Alt+Enter", "Apply the row's suggestion"],
	["Ctrl+L / Ctrl+R / Ctrl+B", "Fill realistic times / repeat / return working"],
	["F5", "Simulate (again to cancel)"],
	["Ctrl+E", "Export to the game"],
	["Ctrl+1 ... Ctrl+5", "Calls, graph, platforms, simulation, notes"],
	["F1", "This list"]]

var app
var _fill: ConfirmationDialog
var _repeat: ConfirmationDialog
var _return: ConfirmationDialog
var _unsaved: ConfirmationDialog
var _message: AcceptDialog
var _keys: AcceptDialog
var _export: AcceptDialog
var _file: FileDialog
var _file_then := Callable()
var _fields := {}


func setup(the_app) -> void:
	app = the_app


func is_open() -> bool:
	for d in [_fill, _repeat, _return, _unsaved, _message, _keys, _file, _export]:
		if d != null and d.visible:
			return true
	return false


func _dialog(title: String, ok: String) -> ConfirmationDialog:
	var d := ConfirmationDialog.new()
	d.title = title
	d.ok_button_text = ok
	d.min_size = Vector2i(460, 0)
	app.add_child(d)
	return d


func _grid(d: Window) -> GridContainer:
	var box := VBoxContainer.new()
	d.add_child(box)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	box.add_child(grid)
	return grid


func _spin(grid: GridContainer, label: String, lo: float, hi: float, value: float, suffix: String) -> SpinBox:
	var l := Label.new()
	l.text = label
	grid.add_child(l)
	var spin := SpinBox.new()
	spin.min_value = lo
	spin.max_value = hi
	spin.value = value
	spin.suffix = suffix
	spin.custom_minimum_size.x = 140
	grid.add_child(spin)
	return spin


func _check(grid: GridContainer, label: String, on: bool) -> CheckBox:
	grid.add_child(Control.new())
	var box := CheckBox.new()
	box.text = label
	box.button_pressed = on
	grid.add_child(box)
	return box


func _note(d: Window) -> Label:
	var label := Label.new()
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.x = 420
	label.add_theme_color_override("font_color", Style.DIM)
	d.get_child(0).add_child(label)
	return label


# --- Fill realistic times -----------------------------------------------------------------

func show_fill() -> void:
	if _fill == null:
		_fill = _dialog("Fill realistic times", "Fill")
		var grid := _grid(_fill)
		_fields.margin = _spin(grid, "Recovery margin", 0, 40, 7, "%")
		_fields.dwell = _spin(grid, "Dwell at stops", 15, 1800, 60, "s")
		_fields.keep = _check(grid, "Keep longer dwells already in the timetable", true)
		_fields.round = _check(grid, "Stops on whole minutes", true)
		_fields.fill_note = _note(_fill)
		_fill.confirmed.connect(func(): app.fill_times(_fields.margin.value / 100.0, int(_fields.dwell.value), _fields.keep.button_pressed, _fields.round.button_pressed))
	var service: Dictionary = app.model.service()
	_fields.fill_note.text = "From %s's first departure (%s): each run takes the checks' minimum running time for %s plus the margin; each stop the dwell above, or longer where the checks find it too short for the passengers; passing times follow. Undo with Ctrl+Z." % [service.id, app.backend.time_text(Ops.first_departure(service)), service.stock]
	_fill.popup_centered()


# --- Repeat -------------------------------------------------------------------------------

func show_repeat() -> void:
	if _repeat == null:
		_repeat = _dialog("Repeat the service", "Make the copies")
		var grid := _grid(_repeat)
		_fields.every = _spin(grid, "Every", 1, 720, 30, "min")
		var l := Label.new()
		l.text = "First departures from"
		grid.add_child(l)
		_fields.from = LineEdit.new()
		grid.add_child(_fields.from)
		var l2 := Label.new()
		l2.text = "to"
		grid.add_child(l2)
		_fields.to = LineEdit.new()
		grid.add_child(_fields.to)
		_fields.repeat_note = _note(_repeat)
		_fields.every.value_changed.connect(func(_v): _repeat_preview())
		_fields.from.text_changed.connect(func(_t): _repeat_preview())
		_fields.to.text_changed.connect(func(_t): _repeat_preview())
		_repeat.register_text_enter(_fields.from)
		_repeat.register_text_enter(_fields.to)
		_repeat.confirmed.connect(func():
			var r := _repeat_range()
			if r.ok:
				app.repeat_service(int(_fields.every.value), r.from, r.to))
	var start := Ops.first_departure(app.model.service())
	var every := int(_fields.every.value) * 60
	_fields.from.text = app.backend.time_text(start + every) if start >= 0 else ""
	_fields.to.text = app.backend.time_text(start + 3 * 3600) if start >= 0 else ""
	_repeat_preview()
	_repeat.popup_centered()
	_fields.from.grab_focus()


func _repeat_range() -> Dictionary:
	var start := Ops.first_departure(app.model.service())
	var a := Times.parse_cell(_fields.from.text, start, Callable(app.backend, "parse_time"))
	var b := Times.parse_cell(_fields.to.text, a.value if a.ok else start, Callable(app.backend, "parse_time"))
	return {"ok": a.ok and b.ok and a.value >= 0 and b.value >= a.value, "from": a.value, "to": b.value}


func _repeat_preview() -> void:
	var service: Dictionary = app.model.service()
	var start := Ops.first_departure(service)
	var r := _repeat_range()
	if start < 0:
		_fields.repeat_note.text = "Give the service a departure time first."
	elif not r.ok:
		_fields.repeat_note.text = "Two times, the second not before the first: 0615, 6:15, +90 ..."
	else:
		var times := []
		var t: int = r.from
		while t <= r.to and times.size() < 200:
			if t != start:
				times.append(app.backend.time_text(t))
			t += int(_fields.every.value) * 60
		_fields.repeat_note.text = "%d copies of %s (leaving %s): %s" % [times.size(), service.id, app.backend.time_text(start), ", ".join(times.slice(0, 12)) + (" ..." if times.size() > 12 else "")]
	_repeat.get_ok_button().disabled = start < 0 or not r.ok


# --- Return working -----------------------------------------------------------------------

func show_return() -> void:
	if _return == null:
		_return = _dialog("Return working", "Make it")
		var grid := _grid(_return)
		_fields.layover = _spin(grid, "Turn round in", 0, 600, 15, "min")
		_fields.keep_platforms = _check(grid, "Keep the platforms (else the dispatcher chooses)", false)
		_fields.return_note = _note(_return)
		_fields.layover.value_changed.connect(func(_v): _return_preview())
		_return.confirmed.connect(func(): app.make_return_working(int(_fields.layover.value), _fields.keep_platforms.button_pressed))
	_return_preview()
	_return.popup_centered()


func _return_preview() -> void:
	var service: Dictionary = app.model.service()
	var calls: Array = service.get("calls", [])
	var end := Ops.last_arrival(service)
	if calls.size() < 2 or end < 0:
		_fields.return_note.text = "The service needs its calls and an arrival time first."
		_return.get_ok_button().disabled = true
		return
	_return.get_ok_button().disabled = false
	var leave := end + int(_fields.layover.value) * 60
	var arrive := leave + end - Ops.first_departure(service)
	_fields.return_note.text = "Leaves %s at %s and reaches %s at %s, calling where %s calls, with its running and dwell times." % [calls[-1].station, app.backend.time_text(leave), calls[0].station, app.backend.time_text(arrive), service.id]


# --- Unsaved changes, files, messages ------------------------------------------------------

func ask_unsaved(title: String) -> void:
	if _unsaved == null:
		_unsaved = _dialog("Unsaved changes", "Save")
		_unsaved.add_button("Don't save", true, "discard")
		_unsaved.confirmed.connect(func(): app.unsaved_answer("save"))
		_unsaved.canceled.connect(func(): app.unsaved_answer("cancel"))
		_unsaved.custom_action.connect(func(action):
			_unsaved.hide()
			app.unsaved_answer(action))
	_unsaved.dialog_text = "Save the changes to \"%s\" first?" % title
	_unsaved.popup_centered()


## Open or save (`mode` a FileDialog.FILE_MODE_*); `then(path)` when a file is chosen.
func file_dialog(mode: int, then: Callable) -> void:
	if _file == null:
		_file = FileDialog.new()
		_file.access = FileDialog.ACCESS_FILESYSTEM
		_file.use_native_dialog = true
		_file.filters = PackedStringArray(["*.ttb.json ; Timetables", "*.json ; JSON files"])
		_file.min_size = Vector2i(900, 600)
		_file.file_selected.connect(func(path):
			var then_now := _file_then
			_file_then = Callable()
			if then_now.is_valid():
				then_now.call(path))
		app.add_child(_file)
	_file.file_mode = mode
	_file.title = "Open a timetable" if mode == FileDialog.FILE_MODE_OPEN_FILE else "Save the timetable"
	_file.current_dir = app.default_folder()
	if mode == FileDialog.FILE_MODE_SAVE_FILE:
		var name: String = app.model.path.get_file() if not app.model.path.is_empty() else app.model.title().to_snake_case() + ".ttb.json"
		_file.current_file = name
	_file_then = then
	_file.popup_centered()


func show_message(title: String, text: String) -> void:
	if _message == null:
		_message = AcceptDialog.new()
		_message.min_size = Vector2i(520, 0)
		app.add_child(_message)
		var label := Label.new()
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.custom_minimum_size.x = 500
		_message.add_child(label)
	_message.title = title
	(_message.get_child(_message.get_child_count() - 1) as Label).text = text
	_message.popup_centered()


func message_text() -> String:
	if _message == null:
		return ""
	return (_message.get_child(_message.get_child_count() - 1) as Label).text


# --- Export to the game ------------------------------------------------------------------

func show_export() -> void:
	if _export == null:
		_build_export()
	var places: Dictionary = app.backend.export_places(app.model.doc)
	if not app.backend.exporting() and not places.pack.is_empty():
		_fields.pack.text = places.pack
	_fields.prepare.disabled = true
	_fields.prepare_status.text = ""
	var errors: int = app.findings.filter(func(f): return f.get("severity", "") == "error").size()
	_fields.export_status.text = "The timetable has %d error%s: the export refuses a timetable with errors (the findings list them)." % [errors, "" if errors == 1 else "s"] if errors > 0 else ""
	_fields.export_status.add_theme_color_override("font_color", Style.ERROR if errors > 0 else Style.DIM)
	_clear_results()
	_export.popup_centered()


func _build_export() -> void:
	_export = AcceptDialog.new()
	_export.title = "Export to the game"
	_export.ok_button_text = "Close"
	_export.min_size = Vector2i(760, 0)
	app.add_child(_export)
	var box := VBoxContainer.new()
	_export.add_child(box)
	var intro := Label.new()
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	intro.custom_minimum_size.x = 740
	intro.text = "The game plays a timetable as a service pack: its service designer (F5, then Import) runs the pack as it is. The game's own check of the pack runs too; the first export builds the railway, so it takes a few seconds."
	box.add_child(intro)
	var row := HBoxContainer.new()
	box.add_child(row)
	var label := Label.new()
	label.text = "Service pack"
	row.add_child(label)
	_fields.pack = LineEdit.new()
	_fields.pack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_fields.pack)
	_fields.write = Button.new()
	_fields.write.text = "Write the service pack"
	_fields.write.pressed.connect(_write_pack)
	box.add_child(_fields.write)
	_fields.export_status = _wrapped(box)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(740, 0)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	_fields.results = VBoxContainer.new()
	_fields.results.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_fields.results)
	_fields.results_scroll = scroll
	box.add_child(HSeparator.new())
	var note := _wrapped(box)
	note.text = "To have it in the game's list of days, the game prepares it as it prepares its own day: the whole day is run once, in the background, then installed in the game's user folder (timetables/). It is a long run (the whole day, tens of minutes or more) and goes on if the builder closes. The game lists installed timetables when started with TRAIN_GAME_USER_TIMETABLES=1."
	note.add_theme_color_override("font_color", Style.DIM)
	_fields.prepare = Button.new()
	_fields.prepare.text = "Prepare and install in the background"
	_fields.prepare.disabled = true
	_fields.prepare.pressed.connect(_prepare)
	box.add_child(_fields.prepare)
	_fields.prepare_status = _wrapped(box)
	app.backend.export_done.connect(_on_export_done)
	# Checks asked for during the export run after it.
	app.backend.export_done.connect(func(_r): app.run_checks())


func _wrapped(box: Container) -> Label:
	var label := Label.new()
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.x = 740
	box.add_child(label)
	return label


func _clear_results() -> void:
	for child in _fields.results.get_children():
		_fields.results.remove_child(child)
		child.queue_free()
	_fields.results_scroll.custom_minimum_size.y = 0


func _write_pack() -> void:
	app.editor.grid.commit_focused()
	if not app.backend.checks_ready():
		_fields.export_status.text = "The checks are still reading the railway; try again in a few seconds."
		return
	app.finish_checks()
	var path: String = _fields.pack.text.strip_edges()
	if not path.ends_with(".json"):
		path += ".pack.json"
		_fields.pack.text = path
	if not app.backend.export_pack_async(app.model.doc, path):
		return
	_fields.write.disabled = true
	_fields.prepare.disabled = true
	_clear_results()
	_fields.export_status.text = "Writing the pack: building the railway..."
	_fields.export_status.add_theme_color_override("font_color", Style.DIM)


## The export's result in the dialog: what was written, or why not, and its findings.
func _on_export_done(result: Dictionary) -> void:
	_fields.write.disabled = false
	_clear_results()
	# The core's messages: what was written and how to play it, or why not.
	var messages: Array = result.get("messages", [])
	if result.get("ok", false):
		_fields.export_status.text = "\n".join(messages) if not messages.is_empty() else "Written: %s" % result.get("path", "")
		_fields.export_status.add_theme_color_override("font_color", Style.OK)
		_fields.prepare.disabled = false
		app.flash("Exported the service pack.")
	else:
		_fields.export_status.text = messages[0] if not messages.is_empty() else "Not exported: %s" % result.get("error", "")
		_fields.export_status.add_theme_color_override("font_color", Style.ERROR)
		app.flash("Not exported: see the export window.")
	var shown := 0
	for f in result.get("findings", []):
		# After a success the messages already name the warnings that matter most.
		if f.get("severity", "") == "info" or result.get("ok", false) and str(f.get("message", "")) in messages:
			continue
		var line := Label.new()
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		line.custom_minimum_size.x = 720
		line.text = "%s  %s" % ["Error" if f.severity == "error" else "Warning", f.get("message", "")]
		line.add_theme_color_override("font_color", Style.severity_color(f.severity))
		_fields.results.add_child(line)
		shown += 1
	_fields.results_scroll.custom_minimum_size.y = mini(shown, 8) * 26


func _prepare() -> void:
	var places: Dictionary = app.backend.export_places(app.model.doc)
	var started: Dictionary = app.backend.start_prepare(app.model.doc, places.folder)
	if started.get("ok", false):
		_fields.prepare.disabled = true
		_fields.prepare_status.text = "Started (process %d). Its output: %s\nWhen it ends the timetable is installed; to run it again: %s" % [started.pid, started.log, started.script]
		_fields.prepare_status.add_theme_color_override("font_color", Style.OK)
	else:
		_fields.prepare_status.text = "Could not start: %s" % started.get("error", "")
		_fields.prepare_status.add_theme_color_override("font_color", Style.ERROR)


## The export window's status line (the tests).
func export_status() -> String:
	return _fields.export_status.text if _export != null else ""


func show_keys() -> void:
	if _keys == null:
		_keys = AcceptDialog.new()
		_keys.title = "The keyboard"
		app.add_child(_keys)
		var grid := GridContainer.new()
		grid.columns = 2
		grid.add_theme_constant_override("h_separation", 18)
		for pair in KEYS:
			var k := Label.new()
			k.text = pair[0]
			k.add_theme_color_override("font_color", Style.SELECTED)
			grid.add_child(k)
			var v := Label.new()
			v.text = pair[1]
			grid.add_child(v)
		_keys.add_child(grid)
	_keys.popup_centered()
