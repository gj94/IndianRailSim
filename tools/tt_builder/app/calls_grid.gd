extends VBoxContainer
## The calls of the selected service, one row each: station, platform, arrival,
## departure, stop or pass, and the running and dwell times. The keyboard goes through it
## like a spreadsheet: Tab and Enter to the next cell, Shift for the one before, Up and
## Down to the row above or below, Escape to undo the typing in a cell. The last row adds
## a call: type a station there. Cells with a finding are red (error) or amber (warning),
## the messages on hover; "Fix" applies the row's suggestion (Alt+Enter).

const Ops := preload("res://tools/tt_builder/app/ops.gd")
const Times := preload("res://tools/tt_builder/app/times.gd")
const Style := preload("res://tools/tt_builder/app/style.gd")

## The cells a row's findings can mark, in Tab order.
const CELLS := ["station", "platform", "arr", "dep", "mode"]
const FIELD_LABEL := {"station": "station", "platform": "platform", "arr": "arrival", "dep": "departure", "pass": "stop or pass"}

var app
var picker
var header: HBoxContainer
var scroll: ScrollContainer
var body: VBoxContainer
var rows: Array = []
## The last row, where a station typed adds a call.
var add_row: Dictionary = {}
var context_menu: PopupMenu

var _refreshing := false
var _styles := {}
var _menu_row := -1


func setup(the_app, the_picker) -> void:
	app = the_app
	picker = the_picker
	picker.clicked.connect(_on_picker_clicked)
	add_theme_constant_override("separation", 2)
	header = HBoxContainer.new()
	add_child(header)
	for column in [["#", 40], ["Station", 270], ["Platform", 120], ["Arrival", 96], ["Departure", 96], ["Stop/pass", 76], ["Running and dwell", 0]]:
		var label := Label.new()
		label.text = column[0]
		label.custom_minimum_size.x = column[1]
		label.add_theme_color_override("font_color", Style.DIM)
		if column[1] == 0:
			label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		header.add_child(label)
	scroll = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	add_child(scroll)
	body = VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 2)
	scroll.add_child(body)
	add_row = _make_row(true)
	context_menu = PopupMenu.new()
	context_menu.add_item("Insert a call above  (Ctrl+I)", 0)
	context_menu.add_item("Insert a call below", 1)
	context_menu.add_item("Delete this call  (Ctrl+Delete)", 2)
	context_menu.add_separator()
	context_menu.add_item("Insert the stations passed to the next call  (Ctrl+P)", 3)
	context_menu.add_item("Apply the suggestion  (Alt+Enter)", 4)
	context_menu.add_separator()
	context_menu.add_item("Move up  (Alt+Up)", 5)
	context_menu.add_item("Move down  (Alt+Down)", 6)
	context_menu.id_pressed.connect(_on_menu)
	add_child(context_menu)


# --- Rows ----------------------------------------------------------------------------

func _make_row(placeholder := false) -> Dictionary:
	# `shown`: what the last refresh or commit put in each text cell; a cell whose text
	# differs has typing in it (LineEdit's text_changed comes a frame late, so it is not
	# used for this).
	var row := {"index": -1, "placeholder": placeholder, "plat_station": null, "fixes": [], "shown": {"station": "", "arr": "", "dep": ""}}
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	row.box = box
	var num := Button.new()
	num.flat = true
	num.focus_mode = Control.FOCUS_NONE
	num.custom_minimum_size.x = 40
	num.alignment = HORIZONTAL_ALIGNMENT_RIGHT
	num.gui_input.connect(_on_num_input.bind(row))
	num.pressed.connect(func(): _select_row(row))
	box.add_child(num)
	row.num = num
	var station := LineEdit.new()
	station.custom_minimum_size.x = 270
	station.select_all_on_focus = true
	station.placeholder_text = "Type a station to add a call" if placeholder else "code or name"
	station.text_changed.connect(_on_station_text.bind(row))
	station.gui_input.connect(_on_cell_input.bind(row, "station"))
	station.focus_entered.connect(_on_cell_focus.bind(row))
	station.focus_exited.connect(_on_station_focus_exited.bind(row))
	box.add_child(station)
	row.station = station
	var platform := OptionButton.new()
	platform.custom_minimum_size.x = 120
	platform.fit_to_longest_item = false
	platform.clip_text = true
	platform.item_selected.connect(_on_platform_selected.bind(row))
	platform.gui_input.connect(_on_cell_input.bind(row, "platform"))
	platform.focus_entered.connect(_on_cell_focus.bind(row))
	box.add_child(platform)
	row.platform = platform
	for field in ["arr", "dep"]:
		var cell := LineEdit.new()
		cell.custom_minimum_size.x = 96
		cell.select_all_on_focus = true
		cell.alignment = HORIZONTAL_ALIGNMENT_CENTER
		cell.gui_input.connect(_on_cell_input.bind(row, field))
		cell.focus_entered.connect(_on_cell_focus.bind(row))
		cell.focus_exited.connect(_on_time_focus_exited.bind(row, field))
		box.add_child(cell)
		row[field] = cell
	var mode := Button.new()
	mode.toggle_mode = true
	mode.custom_minimum_size.x = 76
	mode.toggled.connect(_on_mode_toggled.bind(row))
	mode.gui_input.connect(_on_cell_input.bind(row, "mode"))
	mode.focus_entered.connect(_on_cell_focus.bind(row))
	mode.tooltip_text = "Stop or run through (Space, or S / P)"
	box.add_child(mode)
	row.mode = mode
	var info := Label.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_color_override("font_color", Style.DIM)
	info.clip_text = true
	box.add_child(info)
	row.info = info
	var fix := Button.new()
	fix.text = "Fix"
	fix.focus_mode = Control.FOCUS_NONE
	fix.visible = false
	fix.pressed.connect(func(): _apply_fix(row))
	box.add_child(fix)
	row.fix = fix
	var add := Button.new()
	add.text = "+"
	add.flat = true
	add.focus_mode = Control.FOCUS_NONE
	add.tooltip_text = "Insert a call below"
	add.pressed.connect(func(): insert_call(row.index + 1))
	box.add_child(add)
	row.add = add
	var del := Button.new()
	del.text = "×"
	del.flat = true
	del.focus_mode = Control.FOCUS_NONE
	del.tooltip_text = "Delete this call (Ctrl+Delete)"
	# Deferred: deleting the last call removes this button's own row.
	del.pressed.connect(func(): delete_call(row.index), CONNECT_DEFERRED)
	box.add_child(del)
	row.del = del
	if placeholder:
		for key in ["platform", "arr", "dep", "mode", "add", "del", "fix"]:
			row[key].visible = false
		num.text = "+"
	body.add_child(box)
	return row


## Shows the selected service's calls (the rows are kept and refilled).
func refresh() -> void:
	_refreshing = true
	var service: Dictionary = app.model.service()
	var calls: Array = service.get("calls", [])
	while rows.size() < calls.size():
		var row := _make_row()
		rows.append(row)
	while rows.size() > calls.size():
		var row: Dictionary = rows.pop_back()
		row.box.queue_free()
		body.remove_child(row.box)
	body.move_child(add_row.box, -1)
	var marks: Dictionary = _marks(service)
	for i in calls.size():
		_fill_row(rows[i], i, calls, marks.get(i, []))
	add_row.index = calls.size()
	add_row.box.visible = not service.is_empty()
	_show_unless_typing(add_row, "station", "")
	_refreshing = false


func _fill_row(row: Dictionary, i: int, calls: Array, findings: Array) -> void:
	var call: Dictionary = calls[i]
	row.index = i
	row.num.text = str(i + 1)
	_show_unless_typing(row, "station", _station_text(call.station))
	_fill_platforms(row, call)
	var first := i == 0
	var last := i == calls.size() - 1 and i > 0
	_fill_time(row, "arr", call.arr, not first, "arrival" if not call.pass else "passing time")
	_fill_time(row, "dep", call.dep, not last, "departure" if not call.pass else "passing time")
	row.mode.set_pressed_no_signal(call.pass)
	row.mode.text = "Pass" if call.pass else "Stop"
	row.mode.disabled = first or last
	row.mode.focus_mode = Control.FOCUS_NONE if (first or last) else Control.FOCUS_ALL
	row.info.text = _info_text(calls, i)
	var selected: bool = app.model.selected_call == i
	row.num.add_theme_color_override("font_color", Style.SELECTED if selected else Style.DIM)
	_mark_row(row, findings, call)


func _fill_time(row: Dictionary, field: String, value: int, enabled: bool, what: String) -> void:
	var cell: LineEdit = row[field]
	cell.editable = enabled
	cell.focus_mode = Control.FOCUS_ALL if enabled else Control.FOCUS_NONE
	cell.placeholder_text = what if enabled else "—"
	if enabled:
		_show_unless_typing(row, field, app.backend.time_text(value))
	else:
		_show(row, field, "")


func _fill_platforms(row: Dictionary, call: Dictionary) -> void:
	var platform: OptionButton = row.platform
	var station: Dictionary = app.backend.station(call.station)
	var key := "%s|%d" % [call.station, int(app.backend.has_catalogue())]
	if row.plat_station != key:
		row.plat_station = key
		platform.clear()
		platform.add_item("any")
		platform.set_item_metadata(0, "")
		platform.set_item_tooltip(0, "The dispatcher chooses the platform")
		for p in station.get("platforms", []):
			var idx := platform.item_count
			platform.add_item(str(p.get("label", p.id)))
			platform.set_item_metadata(idx, str(p.id))
			platform.set_item_tooltip(idx, "%s: %d m%s" % [p.get("label", p.id), int(p.get("length_m", 0)), ", through line" if p.get("through", false) else ""])
	var want: String = call.get("platform", "")
	var found := -1
	for idx in platform.item_count:
		if str(platform.get_item_metadata(idx)) == want:
			found = idx
			break
	if found < 0:
		# A platform the station does not have (the findings say so): shown as it is.
		platform.add_item("? " + want)
		found = platform.item_count - 1
		platform.set_item_metadata(found, want)
		row.plat_station = null
	platform.select(found)


func _station_text(code: String) -> String:
	if code.is_empty():
		return ""
	var name: String = app.backend.station_name(code)
	return code if name.is_empty() else "%s  %s" % [code, name]


func _info_text(calls: Array, i: int) -> String:
	var call: Dictionary = calls[i]
	var parts := []
	var reach := Ops.reach_time(call)
	if i > 0 and reach >= 0:
		for j in range(i - 1, -1, -1):
			var left := Ops.leave_time(calls[j])
			if left >= 0:
				parts.append("run %s" % Times.duration_text(reach - left))
				break
	if not call.pass and call.arr >= 0 and call.dep >= 0:
		parts.append("dwell %s" % Times.duration_text(call.dep - call.arr))
	return "   ".join(parts)


func _set_text(edit: LineEdit, text: String) -> void:
	if edit.text != text:
		edit.text = text


## Puts `text` in a row's text cell as what it shows.
func _show(row: Dictionary, field: String, text: String) -> void:
	row.shown[field] = text
	_set_text(row[field], text)


## True when a text cell has typing in it (its text is not what was shown).
func typed(row: Dictionary, field: String) -> bool:
	return row[field].text != row.shown.get(field, "")


## The cell being typed in keeps its typing (the catalogue arriving, say, refreshes the rows).
func _show_unless_typing(row: Dictionary, field: String, text: String) -> void:
	if row[field].has_focus() and typed(row, field):
		return
	_show(row, field, text)


# --- Findings on cells ---------------------------------------------------------------

## call index -> the service's findings on that call.
func _marks(service: Dictionary) -> Dictionary:
	var marks := {}
	if service.is_empty():
		return marks
	for f in app.findings_for(service.id):
		var at: int = int(f.get("call_index", -1))
		if at >= 0:
			if not marks.has(at):
				marks[at] = []
			marks[at].append(f)
	return marks


## The cells of the core's finding kinds (docs/tt-builder.md); the times' cells are
## worked out from the call.
## The checks' kinds (docs/tt-builder-check.md) too.
const KIND_CELL := {"unknown_station": "station", "same_station": "station", "start_at_halt": "station",
	"no_passengers": "station", "unknown_platform": "platform", "no_platform": "platform",
	"pass_at_end": "mode", "pass_times": "mode", "no_dwell": "dep", "no_run": "arr", "ignored_time": "station",
	"station_unknown": "station", "platform_unknown": "platform", "no_route": "station", "origin_halt": "station",
	"reverses": "station", "reversal_time": "dep", "origin_boarding": "dep", "dwell_short": "dep",
	"run_too_fast": "arr", "run_no_margin": "arr", "run_too_slow": "arr", "station_full": "platform",
	"platform_unreachable": "platform", "platform_no_face": "platform", "platform_short": "platform",
	"platform_clash": "platform", "platform_tight": "platform", "station_no_platform": "mode",
	"single_line_meet": "dep", "single_line_tight": "dep", "single_line_follow": "dep",
	"headway": "dep", "headway_checked": "dep"}


## The cell a finding belongs on: its suggestion's field, its kind's cell, else a word in
## its kind. `call` (optional) settles which time a time finding is about.
static func finding_cell(f: Dictionary, call: Dictionary = {}) -> String:
	var suggestion = f.get("suggestion", {})
	if suggestion is Dictionary:
		for key in suggestion:
			if key in ["arr", "dep", "station", "platform"]:
				return key
			if key == "pass":
				return "mode"
	var kind: String = str(f.get("kind", "")).to_lower()
	if KIND_CELL.has(kind):
		return KIND_CELL[kind]
	if kind in ["missing_time", "time_order", "bad_time", "time_range"] and not call.is_empty():
		var arr: int = call.get("arr", -1)
		var dep: int = call.get("dep", -1)
		if kind == "missing_time":
			return "arr" if arr < 0 and (dep >= 0 or f.get("message", "").contains("arriv")) else "dep"
		if kind == "time_order" and arr >= 0 and dep >= 0 and dep < arr:
			return "dep"
		return "arr" if arr >= 0 else "dep"
	for pair in [["platform", "platform"], ["dwell", "dep"], ["depart", "dep"], ["arriv", "arr"], ["run", "arr"], ["time", "arr"], ["station", "station"], ["path", "station"], ["route", "station"], ["passing", "mode"]]:
		if kind.contains(pair[0]):
			return pair[1]
	return "station"


func _mark_row(row: Dictionary, findings: Array, call: Dictionary) -> void:
	var by_cell := {}
	row.fixes = []
	for f in findings:
		var cell := finding_cell(f, call)
		if not by_cell.has(cell):
			by_cell[cell] = []
		by_cell[cell].append(f)
		var suggestion = f.get("suggestion", {})
		# Fix takes the suggestion of an error or a warning (a note's is in the findings list).
		if suggestion is Dictionary and not suggestion.is_empty() and f.get("severity", "") in ["error", "warn", "warning"]:
			row.fixes.append(f)
	for cell in CELLS:
		var control: Control = row[cell]
		var list: Array = by_cell.get(cell, [])
		var tip := _base_tooltip(cell)
		if list.is_empty():
			_clear_mark(control)
		else:
			var worst := "info"
			var lines := []
			for f in list:
				if f.get("severity", "") == "error" or (f.get("severity", "") in ["warn", "warning"] and worst == "info"):
					worst = f.severity
				lines.append(("Note: " if f.get("severity", "") == "info" else "") + str(f.get("message", "")) + _suggestion_text(f))
			# Errors red, warnings amber; notes only in the tooltip.
			if worst == "info":
				_clear_mark(control)
			else:
				_mark(control, worst)
			tip = "\n".join(lines)
		control.tooltip_text = tip
	row.fix.visible = not row.fixes.is_empty()
	if not row.fixes.is_empty():
		row.fix.tooltip_text = "Apply (Alt+Enter): " + _suggestion_text(row.fixes[0]).strip_edges().trim_prefix("(suggested: ").trim_suffix(")") + "\n" + str(row.fixes[0].get("message", ""))


func _base_tooltip(cell: String) -> String:
	match cell:
		"arr", "dep":
			return "0615, 6:15, 06:15:30 or +3 (minutes after the time before)"
		"station":
			return "Type a code or a name; Enter or Tab takes the highlighted station"
		"platform":
			return "Up/Down or a number to choose; \"any\" lets the dispatcher choose"
		"mode":
			return "Stop or run through (Space, or S / P)"
	return ""


func _suggestion_text(f: Dictionary) -> String:
	var suggestion = f.get("suggestion", {})
	if not suggestion is Dictionary or suggestion.is_empty():
		return ""
	var parts := []
	for key in suggestion:
		var value = suggestion[key]
		if key in ["arr", "dep"]:
			parts.append("%s %s" % [FIELD_LABEL[key], app.backend.time_text(int(value))])
		elif key == "pass":
			parts.append("pass" if value else "stop")
		elif key == "platform":
			parts.append("platform %s" % ("any" if str(value).is_empty() else str(value)))
		else:
			parts.append("%s %s" % [key, str(value)])
	return "  (suggested: %s)" % ", ".join(parts)


func _mark(control: Control, severity: String) -> void:
	var type := control.get_class()
	var key := "%s:%s" % [type, severity]
	if not _styles.has(key):
		_styles[key] = Style.tinted(control, type, "normal", Style.severity_color(severity))
	control.add_theme_stylebox_override("normal", _styles[key])
	control.set_meta("mark", severity)


func _clear_mark(control: Control) -> void:
	if control.has_meta("mark"):
		control.remove_theme_stylebox_override("normal")
		control.remove_meta("mark")


## The severity marked on a row's cell ("" if none): for the tests.
func cell_mark(index: int, cell: String) -> String:
	var row: Dictionary = add_row if index == rows.size() else rows[index]
	return str(row[cell].get_meta("mark", ""))


# --- Commits -------------------------------------------------------------------------

func _on_station_text(text: String, row: Dictionary) -> void:
	if row.station.has_focus() and typed(row, "station"):
		picker.show_for(row.station, text)


func _on_station_focus_exited(row: Dictionary) -> void:
	if picker.is_open_for(row.station):
		picker.close()
	if not _refreshing:
		commit_station(row)


func _on_time_focus_exited(row: Dictionary, field: String) -> void:
	if not _refreshing:
		commit_time(row, field)


func _on_cell_focus(row: Dictionary) -> void:
	if row.placeholder or _refreshing:
		return
	if app.model.selected_call != row.index:
		var before: int = app.model.selected_call
		app.model.selected_call = row.index
		if before >= 0 and before < rows.size():
			rows[before].num.add_theme_color_override("font_color", Style.DIM)
		row.num.add_theme_color_override("font_color", Style.SELECTED)
		app.call_focused(row.index)


## The station typed in a cell: an exact code, an exact name, "CODE  Name" as the cell
## shows it, else the best match (the one the list highlights). "" if none.
func resolve_station(text: String) -> String:
	var t := text.strip_edges()
	if t.is_empty():
		return ""
	var head := t.split(" ", false)[0].to_upper()
	if not app.backend.station(head).is_empty():
		return head
	var found: Array = app.backend.find_stations(t, 1)
	return found[0].code if not found.is_empty() else ""


func commit_station(row: Dictionary) -> void:
	var edit: LineEdit = row.station
	if not typed(row, "station"):
		return
	var service: Dictionary = app.model.service()
	if service.is_empty():
		return
	var text := edit.text.strip_edges()
	if row.placeholder:
		_show(row, "station", "")
		if text.is_empty():
			return
		var code := resolve_station(text)
		if code.is_empty():
			app.flash("No station matches \"%s\"." % text)
			return
		var at: int = service.calls.size()
		app.edit_selected("Add %s" % code, func(s): Ops.insert_call(s, at, Ops.new_call(code)))
		return
	var i: int = row.index
	if i < 0 or i >= service.calls.size():
		return
	var call: Dictionary = service.calls[i]
	if text.is_empty():
		_show(row, "station", _station_text(call.station))
		if call.station.is_empty():
			app.flash("A call needs a station; delete the call with Ctrl+Delete.")
		return
	var code := resolve_station(text)
	if code.is_empty():
		app.flash("No station matches \"%s\"." % text)
		_show(row, "station", _station_text(call.station))
		return
	_show(row, "station", _station_text(code))
	if code == call.station:
		return
	var keep := false
	for p in app.backend.station(code).get("platforms", []):
		if str(p.id) == call.platform:
			keep = true
	app.edit_selected("Station %d: %s" % [i + 1, code], func(s):
		s.calls[i].station = code
		if not keep:
			s.calls[i].platform = "")


func commit_time(row: Dictionary, field: String) -> void:
	var edit: LineEdit = row[field]
	if row.placeholder or not typed(row, field):
		return
	var service: Dictionary = app.model.service()
	var i: int = row.index
	if service.is_empty() or i < 0 or i >= service.calls.size():
		return
	var call: Dictionary = service.calls[i]
	var previous := Ops.time_before(service, i, field)
	var parsed := Times.parse_cell(edit.text, previous, Callable(app.backend, "parse_time"))
	if not parsed.ok:
		app.flash(parsed.error)
		_show(row, field, app.backend.time_text(call[field]))
		return
	var value: int = parsed.value
	_show(row, field, app.backend.time_text(value))
	if value == call[field]:
		return
	app.edit_selected("%s %d: %s" % [FIELD_LABEL[field].capitalize(), i + 1, app.backend.time_text(value) if value >= 0 else "cleared"], func(s): s.calls[i][field] = value)


func _on_platform_selected(index: int, row: Dictionary) -> void:
	if _refreshing or row.placeholder:
		return
	var service: Dictionary = app.model.service()
	var i: int = row.index
	if service.is_empty() or i >= service.calls.size():
		return
	var id := str(row.platform.get_item_metadata(index))
	if id == service.calls[i].platform:
		return
	app.edit_selected("Platform %d: %s" % [i + 1, id if not id.is_empty() else "any"], func(s): s.calls[i].platform = id)


func _on_mode_toggled(on: bool, row: Dictionary) -> void:
	if _refreshing or row.placeholder:
		return
	set_pass(row.index, on)


func set_pass(i: int, on: bool) -> void:
	var service: Dictionary = app.model.service()
	if service.is_empty() or i <= 0 or i >= service.calls.size() - 1 or service.calls[i].pass == on:
		refresh()
		return
	app.edit_selected("%s at %s" % ["Pass" if on else "Stop", service.calls[i].station], func(s):
		s.calls[i].pass = on
		if on:
			# A train running through has one time: keep the earlier one.
			if s.calls[i].arr >= 0 and s.calls[i].dep >= 0:
				s.calls[i].dep = -1)


## Commits whatever is typed in the focused cell (before a save, an undo or a switch).
func commit_focused() -> void:
	var focus := get_viewport().gui_get_focus_owner()
	for row in rows + [add_row]:
		if focus == row.station:
			commit_station(row)
		elif focus == row.arr:
			commit_time(row, "arr")
		elif focus == row.dep:
			commit_time(row, "dep")


## True when the focused cell has typing not yet committed.
func has_pending_typing() -> bool:
	var focus := get_viewport().gui_get_focus_owner()
	for row in rows + [add_row]:
		for field in ["station", "arr", "dep"]:
			if focus == row[field] and typed(row, field):
				return true
	return false


# --- Keyboard ------------------------------------------------------------------------

func _on_cell_input(event: InputEvent, row: Dictionary, cell: String) -> void:
	if not event is InputEventKey or not event.pressed:
		return
	var key: InputEventKey = event
	var code := key.keycode
	var control: Control = row[cell]
	if cell == "station" and picker.is_open_for(row.station):
		# Keys typed this frame are not in the list yet (text_changed comes a frame late).
		if picker.query != row.station.text and code in [KEY_UP, KEY_DOWN, KEY_TAB, KEY_ENTER, KEY_KP_ENTER]:
			picker.show_for(row.station, row.station.text)
		match code:
			KEY_UP, KEY_DOWN:
				picker.move(-1 if code == KEY_UP else 1)
				accept_event()
				return
			KEY_ESCAPE:
				picker.close()
				accept_event()
				return
			KEY_TAB, KEY_ENTER, KEY_KP_ENTER:
				var picked: String = picker.current_code()
				if not picked.is_empty():
					row.station.text = _station_text(picked)
				picker.close()
	match code:
		KEY_ENTER, KEY_KP_ENTER:
			if key.alt_pressed:
				_apply_fix(row)
				accept_event()
				return
			accept_event()
			_advance(row, cell, -1 if key.shift_pressed else 1)
		KEY_TAB:
			if row.placeholder and not key.shift_pressed:
				accept_event()
				_advance(row, cell, 1)
		KEY_ESCAPE:
			if control is LineEdit:
				_set_text(control, row.shown[cell])
				control.select_all()
				accept_event()
		KEY_UP, KEY_DOWN:
			var delta := -1 if code == KEY_UP else 1
			if key.alt_pressed:
				move_call(row.index, delta)
				accept_event()
			elif cell == "platform":
				_step_platform(row, delta)
				accept_event()
			else:
				_commit_cell(row, cell)
				focus_cell(row.index + delta, cell)
				accept_event()
		KEY_S, KEY_P:
			if cell == "mode" and not key.ctrl_pressed:
				set_pass(row.index, code == KEY_P)
				focus_cell(row.index, "mode")
				accept_event()
		_:
			if cell == "platform" and key.unicode > 32 and not key.ctrl_pressed:
				_type_platform(row, char(key.unicode))
				accept_event()


func _commit_cell(row: Dictionary, cell: String) -> void:
	if cell == "station":
		commit_station(row)
	elif cell in ["arr", "dep"]:
		commit_time(row, cell)


## Enter: commit the cell and go to the next one (Shift: the one before); from the
## last row's station cell, to the new call's platform.
func _advance(row: Dictionary, cell: String, direction: int) -> void:
	var index: int = row.index
	if row.placeholder:
		var before: int = app.model.service().get("calls", []).size()
		commit_station(row)
		if app.model.service().get("calls", []).size() > before:
			focus_cell(before, "platform")
		return
	var control: Control = row[cell]
	_commit_cell(row, cell)
	# The commit may have rebuilt nothing but refilled the rows: find the cell again.
	if index < rows.size():
		control = rows[index][cell]
	var next := control.find_next_valid_focus() if direction > 0 else control.find_prev_valid_focus()
	if next != null and is_ancestor_of(next):
		next.grab_focus()


func _step_platform(row: Dictionary, delta: int) -> void:
	var platform: OptionButton = row.platform
	var to := clampi(platform.selected + delta, 0, platform.item_count - 1)
	if to != platform.selected:
		platform.select(to)
		_on_platform_selected(to, row)
		focus_cell(row.index, "platform")


## A key typed on a platform cell chooses the next platform whose name has it ("2" for PF 2).
func _type_platform(row: Dictionary, typed: String) -> void:
	var platform: OptionButton = row.platform
	var n := platform.item_count
	for step in range(1, n + 1):
		var idx := (platform.selected + step) % n
		var label := platform.get_item_text(idx).to_lower()
		var id := str(platform.get_item_metadata(idx)).to_lower()
		if id.begins_with(typed.to_lower()) or label.begins_with(typed.to_lower()) or label.ends_with(" " + typed.to_lower()):
			platform.select(idx)
			_on_platform_selected(idx, row)
			focus_cell(row.index, "platform")
			return


## Puts the keyboard on a cell (`index` = the number of calls for the add row).
func focus_cell(index: int, cell: String) -> void:
	if index < 0:
		return
	var row: Dictionary
	if index < rows.size():
		row = rows[index]
	elif index == rows.size():
		row = add_row
		cell = "station"
	else:
		return
	var control: Control = row[cell]
	if control.focus_mode == Control.FOCUS_NONE:
		for other in CELLS:
			if row[other].focus_mode != Control.FOCUS_NONE and row[other].visible:
				control = row[other]
				break
	control.grab_focus()


func _on_picker_clicked(code: String) -> void:
	for row in rows + [add_row]:
		if picker.is_open_for(row.station):
			row.station.text = _station_text(code)
			picker.close()
			_advance(row, "station", 1)
			return


# --- Row actions ---------------------------------------------------------------------

func _select_row(row: Dictionary) -> void:
	if row.placeholder:
		focus_cell(row.index, "station")
		return
	focus_cell(row.index, "station")


func _on_num_input(event: InputEvent, row: Dictionary) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT and not row.placeholder:
		_menu_row = row.index
		context_menu.set_item_disabled(context_menu.get_item_index(4), row.fixes.is_empty())
		context_menu.position = Vector2i(get_viewport().get_mouse_position()) + get_window().position
		context_menu.popup()


func _on_menu(id: int) -> void:
	var i := _menu_row
	match id:
		0:
			insert_call(i)
		1:
			insert_call(i + 1)
		2:
			delete_call(i)
		3:
			insert_passing(i)
		4:
			if i < rows.size():
				_apply_fix(rows[i])
		5:
			move_call(i, -1)
		6:
			move_call(i, 1)


## The row the keyboard is in (-1 if none).
func focused_row() -> int:
	var focus := get_viewport().gui_get_focus_owner()
	if focus == null or not is_ancestor_of(focus):
		return app.model.selected_call
	for row in rows:
		if row.box.is_ancestor_of(focus):
			return row.index
	return -1


## A new call before call `at`, with no station yet: its station cell gets the keyboard.
func insert_call(at: int) -> void:
	var service: Dictionary = app.model.service()
	if service.is_empty():
		return
	at = clampi(at, 0, service.calls.size())
	if at == service.calls.size():
		focus_cell(at, "station")
		return
	# The new call has no station until one is typed (the findings say so meanwhile).
	app.edit_selected("Insert a call", func(s): Ops.insert_call(s, at, Ops.new_call("")))
	focus_cell(at, "station")


func delete_call(at: int) -> void:
	var service: Dictionary = app.model.service()
	if service.is_empty() or at < 0 or at >= service.calls.size():
		return
	var station: String = service.calls[at].station
	app.edit_selected("Delete call %s" % station, func(s): Ops.delete_call(s, at))
	focus_cell(mini(at, app.model.service().calls.size()), "station")


func move_call(at: int, delta: int) -> void:
	var service: Dictionary = app.model.service()
	if service.is_empty() or at < 0 or at >= service.calls.size():
		return
	var to := clampi(at + delta, 0, service.calls.size() - 1)
	if to == at:
		return
	app.edit_selected("Move call %s" % service.calls[at].station, func(s): Ops.move_call(s, at, delta))
	focus_cell(to, "station")


func insert_passing(at: int) -> void:
	var service: Dictionary = app.model.service()
	if service.is_empty() or at < 0 or at >= service.calls.size() - 1:
		app.flash("Choose a call that has a call after it.")
		return
	var between: Array = Ops.stations_between(app.backend.cat, service, at)
	if between.is_empty():
		app.flash("No stations between %s and %s." % [service.calls[at].station, service.calls[at + 1].station])
		return
	app.edit_selected("Insert %d passing stations" % between.size(), func(s): Ops.insert_passing(app.backend.cat, s, at))
	app.flash("Inserted %d stations passed between %s and %s." % [between.size(), service.calls[at].station, service.calls[at + between.size() + 1].station])


func _apply_fix(row: Dictionary) -> void:
	if row.fixes.is_empty():
		return
	app.apply_finding(row.fixes[0])


## Grid shortcuts while the keyboard is in it.
func _input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or not is_visible_in_tree():
		return
	var focus := get_viewport().gui_get_focus_owner()
	if focus == null or not is_ancestor_of(focus):
		return
	var key: InputEventKey = event
	var at := focused_row()
	if key.ctrl_pressed and not key.alt_pressed:
		match key.keycode:
			KEY_I:
				_commit_any()
				insert_call(maxi(at, 0) if at >= 0 else app.model.service().get("calls", []).size())
				get_viewport().set_input_as_handled()
			KEY_DELETE:
				if at >= 0:
					delete_call(at)
					get_viewport().set_input_as_handled()
			KEY_P:
				if at >= 0:
					_commit_any()
					insert_passing(at)
					get_viewport().set_input_as_handled()


func _commit_any() -> void:
	commit_focused()
