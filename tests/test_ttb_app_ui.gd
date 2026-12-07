extends RefCounted
## The timetable builder app (docs/tt-builder-app.md) driven as a user drives it, headless:
## keys pushed into the window, the grid's cells and the views' nodes read back. No frame
## is drawn; layout is done by hand where a click needs positions.

const MainScene := preload("res://tools/tt_builder/app/main.tscn")
const Ops := preload("res://tools/tt_builder/app/ops.gd")
const Document := preload("res://tools/tt_builder/core/document.gd")
const TEST_DIR := "user://tt_builder_test"

static var _cat = null


func _t(h: int, m: int, s := 0) -> int:
	return h * 3600 + m * 60 + s


func _root() -> Window:
	return Engine.get_main_loop().root


## The app in the test window, the catalogue loaded (once for the file).
func _app():
	var app = MainScene.instantiate()
	app.test_mode = true
	app.settings_path = TEST_DIR.path_join("settings.cfg")
	_root().add_child(app)
	if _cat == null:
		app.backend.load_catalogue_now()
		_cat = app.backend.cat
	else:
		app.backend._set_catalogue(_cat, 0.0)
		app.backend.load_checks_now()
	_layout(app)
	return app


func _done(app, result: Variant) -> Variant:
	if app.get_viewport().gui_get_focus_owner() != null:
		app.get_viewport().gui_release_focus()
	app.free()
	return result


## Lays out every container under `node` (no frame runs in the tests).
func _layout(node: Node) -> void:
	if node is Container:
		node.notification(Container.NOTIFICATION_SORT_CHILDREN)
	for child in node.get_children():
		_layout(child)


func _key(code: Key, mods := "", unicode := 0) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.unicode = unicode
	event.ctrl_pressed = mods.contains("ctrl")
	event.shift_pressed = mods.contains("shift")
	event.alt_pressed = mods.contains("alt")
	event.pressed = true
	_root().push_input(event)
	var up: InputEventKey = event.duplicate()
	up.pressed = false
	_root().push_input(up)


## Types `text` as key presses (each with its key and its character).
func _type(text: String) -> void:
	for ch in text:
		var code := OS.find_keycode_from_string(ch.to_upper())
		match ch:
			":":
				code = KEY_COLON
			"+":
				code = KEY_PLUS
			".":
				code = KEY_PERIOD
			" ":
				code = KEY_SPACE
		_key(code, "", ch.unicode_at(0))


func _focus() -> Control:
	return _root().gui_get_focus_owner()


## A document of two services on the coast line, opened in the app.
func _two_services(app) -> void:
	var doc: Dictionary = Document.new_document("Test")
	var a: Dictionary = Document.new_service("S001", "Down MEMU", "memu3")
	a.calls = [Ops.new_call("ERS", "", -1, _t(6, 0)), Ops.new_call("SRTL", "", _t(6, 40), _t(6, 42)), Ops.new_call("ALLP", "", _t(7, 5), -1)]
	var b: Dictionary = Document.new_service("S002", "Up express", "lhb")
	b.calls = [Ops.new_call("ALLP", "", -1, _t(6, 30)), Ops.new_call("SRTL", "", _t(6, 50), _t(6, 52)), Ops.new_call("ERS", "", _t(7, 30), -1)]
	doc.services = [a, b]
	app.model.reset(doc, "")
	_layout(app)


func test_window_comes_up_with_every_part() -> Variant:
	var started := Time.get_ticks_usec()
	var app = _app()
	var ms := (Time.get_ticks_usec() - started) / 1000.0
	print("tt-builder app: scene and catalogue ready in %.0f ms (headless)" % ms)
	for part in ["services_panel", "editor", "findings_panel", "graph", "platforms", "sim_panel", "notes", "views"]:
		if app.get(part) == null:
			return _done(app, "no " + part)
	if not app.backend.has_catalogue() or app.backend.cat.stations().size() < 50:
		return _done(app, "the catalogue did not load")
	if app.views.get_tab_count() != 5 or app.model.doc.services.size() != 0 or app.model.dirty:
		return _done(app, "a new document with five views")
	return _done(app, true)


func test_type_a_service_from_the_keyboard() -> Variant:
	var app = _app()
	_key(KEY_T, "ctrl")
	if app.model.doc.services.size() != 1 or _focus() != app.editor.name_edit:
		return _done(app, "Ctrl+T should add a service and put the keyboard on its name")
	_type("Kottayam fast")
	_key(KEY_ENTER)
	var grid = app.editor.grid
	if _focus() != grid.add_row.station:
		return _done(app, "Enter on the name goes to the grid's new-call cell, not %s" % str(_focus()))
	_type("ers")
	# LineEdit tells of typing a frame later; no frame runs here, so tell the grid now.
	grid._on_station_text(grid.add_row.station.text, grid.add_row)
	if not grid.picker.is_open_for(grid.add_row.station) or grid.picker.current_code() != "ERS":
		return _done(app, "typing opens the station list with ERS first")
	_key(KEY_ENTER)
	var service: Dictionary = app.model.service()
	if service.calls.size() != 1 or service.calls[0].station != "ERS" or _focus() != grid.rows[0].platform:
		return _done(app, "Enter adds the call and goes to its platform: %s" % str(service.calls))
	_type("2")
	if app.model.service().calls[0].platform != "ERS_P2":
		return _done(app, "typing 2 on the platform chooses Platform 2, got %s" % app.model.service().calls[0].platform)
	_key(KEY_ENTER)
	if _focus() != grid.rows[0].dep:
		return _done(app, "the first call has no arrival: Enter goes on to the departure")
	_type("0600")
	_key(KEY_ENTER)
	if app.model.service().calls[0].dep != _t(6, 0) or _focus() != grid.add_row.station:
		return _done(app, "departure 0600 and on to the next call: %s" % str(app.model.service().calls[0]))
	_type("kott")
	grid._on_station_text(grid.add_row.station.text, grid.add_row)
	if grid.picker.current_code() != "KTYM":
		return _done(app, "kott finds Kottayam first, not %s" % grid.picker.current_code())
	_key(KEY_TAB)
	_key(KEY_TAB)
	_type("+70")
	_key(KEY_ENTER)
	service = app.model.service()
	if service.calls.size() != 2 or service.calls[1].station != "KTYM" or service.calls[1].arr != _t(7, 10):
		return _done(app, "Tab takes KTYM, +70 is 70 minutes after 06:00: %s" % str(service.calls))
	if service.name != "Kottayam fast" or not app.model.dirty:
		return _done(app, "name %s" % service.name)
	# Into the middle: a stop added after KTYM makes KTYM's departure open.
	_type("CGY")
	_key(KEY_ENTER)
	grid.focus_cell(1, "dep")
	_type("+3")
	_key(KEY_ENTER)
	if app.model.service().calls[1].dep != _t(7, 13):
		return _done(app, "+3 in the departure is three minutes after the arrival")
	grid.focus_cell(1, "arr")
	_type("7:09:30")
	_key(KEY_DOWN)
	if app.model.service().calls[1].arr != _t(7, 9, 30) or _focus() != grid.rows[2].arr:
		return _done(app, "Down commits 7:09:30 and goes to the cell below")
	return _done(app, true)


func test_bad_time_and_escape_keep_the_cell() -> Variant:
	var app = _app()
	_two_services(app)
	var grid = app.editor.grid
	grid.focus_cell(1, "arr")
	_type("25:99")
	_key(KEY_ENTER)
	if app.model.service().calls[1].arr != _t(6, 40) or not app.status_left.text.contains("Not a time") or grid.rows[1].arr.text != "06:40":
		return _done(app, "a bad time is refused and the cell shows the old one: %s" % app.status_left.text)
	grid.focus_cell(1, "dep")
	_type("0700")
	_key(KEY_ESCAPE)
	if grid.rows[1].dep.text != "06:42" or app.model.can_undo():
		return _done(app, "Escape undoes the typing: %s" % grid.rows[1].dep.text)
	return _done(app, true)


func test_undo_redo_keys() -> Variant:
	var app = _app()
	_two_services(app)
	var grid = app.editor.grid
	grid.focus_cell(1, "dep")
	_type("0645")
	_key(KEY_ENTER)
	if app.model.service().calls[1].dep != _t(6, 45):
		return _done(app, "edit")
	_key(KEY_Z, "ctrl")
	if app.model.service().calls[1].dep != _t(6, 42) or app.model.dirty or grid.rows[1].dep.text != "06:42":
		return _done(app, "Ctrl+Z undoes the edit and the document is clean again")
	_key(KEY_Y, "ctrl")
	if app.model.service().calls[1].dep != _t(6, 45):
		return _done(app, "Ctrl+Y redoes it")
	_key(KEY_Z, "ctrl+shift")
	_key(KEY_Z, "ctrl+shift")
	if app.model.service().calls[1].dep != _t(6, 45):
		return _done(app, "Ctrl+Shift+Z redoes (nothing more to redo)")
	# Typing not yet committed is the cell's to undo, not the document's.
	grid.focus_cell(1, "arr")
	_type("1")
	_key(KEY_Z, "ctrl")
	if app.model.service().calls[1].dep != _t(6, 45):
		return _done(app, "Ctrl+Z while typing must not undo the document")
	return _done(app, true)


func test_pass_and_stop_and_rows() -> Variant:
	var app = _app()
	_two_services(app)
	var grid = app.editor.grid
	grid.focus_cell(1, "mode")
	_key(KEY_P)
	var call: Dictionary = app.model.service().calls[1]
	if not call.pass or call.dep != -1 or call.arr != _t(6, 40) or grid.rows[1].mode.text != "Pass":
		return _done(app, "P makes the call a pass with one time: %s" % str(call))
	_key(KEY_S)
	if app.model.service().calls[1].pass:
		return _done(app, "S makes it a stop again")
	if not grid.rows[0].mode.disabled or not grid.rows[2].mode.disabled or grid.rows[0].arr.editable or grid.rows[2].dep.editable:
		return _done(app, "the first and last calls stop; the first has no arrival, the last no departure")
	# Ctrl+I inserts a call above, Ctrl+Delete deletes it, Alt+Down moves one.
	grid.focus_cell(1, "station")
	_key(KEY_I, "ctrl")
	if app.model.service().calls.size() != 4 or app.model.service().calls[1].station != "" or _focus() != grid.rows[1].station:
		return _done(app, "Ctrl+I: %s" % str(app.model.service().calls))
	_type("TUVR")
	_key(KEY_ENTER)
	if app.model.service().calls[1].station != "TUVR":
		return _done(app, "the inserted call takes TUVR")
	grid.focus_cell(1, "station")
	_key(KEY_DELETE, "ctrl")
	if app.model.service().calls.size() != 3 or app.model.service().calls[1].station != "SRTL":
		return _done(app, "Ctrl+Delete")
	grid.focus_cell(1, "arr")
	_key(KEY_DOWN, "alt")
	if app.model.service().calls[2].station != "SRTL" or app.model.service().calls[2].dep != -1:
		return _done(app, "Alt+Down moves the call (and it loses its departure as the last)")
	return _done(app, true)


func test_insert_passing_stations() -> Variant:
	var app = _app()
	_two_services(app)
	var expected: Array = app.backend.path("ERS", "SRTL").stations
	app.editor.grid.focus_cell(0, "station")
	_key(KEY_P, "ctrl")
	var calls: Array = app.model.service().calls
	if calls.size() != 3 + expected.size() - 2 or calls[1].station != expected[1] or not calls[1].pass:
		return _done(app, "Ctrl+P inserts %d passing stations: %s" % [expected.size() - 2, str(calls.map(func(c): return c.station))])
	app.insert_all_passing()
	var after: Array = app.model.service().calls
	if after.size() != app.backend.path("ERS", "ALLP").stations.size():
		return _done(app, "the button fills every gap: %d calls" % after.size())
	if app.editor.grid.rows.size() != after.size():
		return _done(app, "the grid shows every call")
	return _done(app, true)


func test_findings_mark_cells_and_apply() -> Variant:
	var app = _app()
	_two_services(app)
	var f := {"service": "S001", "call_index": 1, "severity": "warn", "kind": "short_dwell", "message": "Too short a dwell.", "suggestion": {"dep": _t(6, 43)}}
	var e := {"service": "S001", "call_index": 2, "severity": "error", "kind": "unknown_platform", "message": "No such platform.", "suggestion": {}}
	app.set_findings([f, e])
	app.refresh_views()
	var grid = app.editor.grid
	if grid.cell_mark(1, "dep") != "warn" or grid.cell_mark(2, "platform") != "error" or grid.cell_mark(1, "arr") != "":
		return _done(app, "marks: dep %s, platform %s" % [grid.cell_mark(1, "dep"), grid.cell_mark(2, "platform")])
	if not grid.rows[1].dep.tooltip_text.contains("Too short a dwell.") or not grid.rows[1].fix.visible or grid.rows[2].fix.visible:
		return _done(app, "the message on hover, Fix only where there is a suggestion")
	if app.findings_panel.shown.size() != 2 or app.findings_panel.shown[0].severity != "error":
		return _done(app, "the panel lists both, errors first")
	if app.services_panel.tree.get_root().get_child(0).get_text(4) != "2":
		return _done(app, "the list counts the service's findings")
	grid.rows[1].fix.pressed.emit()
	if app.model.service().calls[1].dep != _t(6, 43):
		return _done(app, "Fix applies the suggestion")
	# Jumping from the panel: the other service's finding puts the keyboard on its cell.
	app.jump_to_finding({"service": "S002", "call_index": 1, "severity": "warn", "kind": "no_run", "message": ""})
	if app.model.selected != 1 or _focus() != grid.rows[1].arr:
		return _done(app, "jump: selected %d" % app.model.selected)
	# And the real checks run on every edit: an impossible run is found on its call.
	grid.focus_cell(1, "arr")
	_type("0631")
	_key(KEY_ENTER)
	var found: Array = app.findings_for("S002").filter(func(x): return int(x.get("call_index", -1)) == 1)
	if found.is_empty() or grid.cell_mark(1, "arr") == "" and grid.cell_mark(1, "dep") == "":
		return _done(app, "a one-minute run from ALLP to SRTL should be found: %s" % str(app.findings_for("S002")))
	return _done(app, true)


func test_services_list_keys() -> Variant:
	var app = _app()
	_two_services(app)
	_key(KEY_D, "ctrl")
	if app.model.doc.services.size() != 3 or app.model.selected != 1 or app.model.service().id != "S003":
		return _done(app, "Ctrl+D duplicates after the original and selects the copy")
	_key(KEY_F, "ctrl")
	if _focus() != app.services_panel.filter:
		return _done(app, "Ctrl+F goes to the filter")
	_type("express")
	app.services_panel.refresh()
	if app.services_panel.tree.get_root().get_child_count() != 1 or app.services_panel.service_at_row(0) != 2:
		return _done(app, "the filter by stock kind leaves S002 alone")
	_key(KEY_ESCAPE)
	if app.services_panel.tree.get_root().get_child_count() != 3:
		return _done(app, "Escape clears the filter")
	# A click in the list selects without rebuilding it (it is the list's own signal).
	var item: TreeItem = app.services_panel.tree.get_root().get_child(2)
	item.select(0)
	if app.model.selected != 2 or not is_instance_valid(item) or app.services_panel.tree.get_selected() != item:
		return _done(app, "selecting in the list keeps its items: selected %d" % app.model.selected)
	app.services_panel.tree.grab_focus()
	app.select_service(0)
	_key(KEY_DOWN, "alt")
	if app.model.doc.services[1].id != "S001" or app.model.selected != 1:
		return _done(app, "Alt+Down in the list moves the service")
	_key(KEY_DELETE)
	if app.model.doc.services.size() != 2 or Ops.index_of(app.model.doc, "S001") != -1:
		return _done(app, "Delete in the list deletes it")
	_key(KEY_PAGEUP, "ctrl")
	if app.model.selected != 0:
		return _done(app, "Ctrl+PgUp selects the service above")
	_key(KEY_Z, "ctrl")
	if Ops.index_of(app.model.doc, "S001") == -1:
		return _done(app, "Ctrl+Z brings the deleted service back")
	return _done(app, true)


func test_repeat_and_return_dialogs() -> Variant:
	var app = _app()
	_two_services(app)
	app.select_service(0)
	app.open_repeat_dialog()
	var d = app.dialogs
	if not d._repeat.visible:
		return _done(app, "Ctrl+R opens the repeat dialog")
	d._fields.every.value = 60
	d._fields.from.text = "0700"
	d._fields.to.text = "0900"
	d._repeat_preview()
	if not d._fields.repeat_note.text.begins_with("3 copies"):
		return _done(app, "preview: %s" % d._fields.repeat_note.text)
	d._repeat.confirmed.emit()
	d._repeat.hide()
	# After the original: 07:00, 08:00, 09:00.
	if app.model.doc.services.size() != 5 or app.model.doc.services[2].calls[0].dep != _t(8, 0) or app.model.doc.services[2].calls[2].arr != _t(9, 5):
		return _done(app, "repeat made %d services" % app.model.doc.services.size())
	app.select_service(0)
	app.open_return_dialog()
	d._fields.layover.value = 20
	d._return.confirmed.emit()
	d._return.hide()
	var back: Dictionary = app.model.service()
	if app.model.selected != 1 or back.calls[0].station != "ALLP" or back.calls[0].dep != _t(7, 25) or back.calls[-1].arr != _t(8, 30):
		return _done(app, "return working: %s" % str(back.calls))
	return _done(app, true)


func test_fill_realistic_times() -> Variant:
	var app = _app()
	_two_services(app)
	# Times that cannot be run: the whole way in four minutes.
	app.edit_selected("squash", func(s):
		s.calls[1].arr = _t(6, 2)
		s.calls[1].dep = _t(6, 3)
		s.calls[2].arr = _t(6, 4))
	app.open_fill_dialog()
	app.dialogs._fields.margin.value = 10
	app.dialogs._fill.confirmed.emit()
	app.dialogs._fill.hide()
	var calls: Array = app.model.service().calls
	var run: Dictionary = app.backend.minimum_run("memu3", ["ERS", "SRTL"], true, true)
	if calls[0].dep != _t(6, 0) or calls[1].arr < _t(6, 0) + int(run.seconds) or calls[1].dep <= calls[1].arr or calls[2].arr <= calls[1].dep:
		return _done(app, "filled: %s (minimum run %s)" % [str(calls), str(run)])
	var too_fast: Array = app.findings_for("S001").filter(func(f): return str(f.get("kind", "")) in ["run_too_fast", "run_too_slow", "dwell_short"])
	if not too_fast.is_empty():
		return _done(app, "after filling, no run is too fast or slow and no dwell short: %s" % str(too_fast))
	_key(KEY_Z, "ctrl")
	if app.model.service().calls[2].arr != _t(6, 4):
		return _done(app, "the fill is one undo step")
	return _done(app, true)


func test_graph_click_selects_a_service() -> Variant:
	var app = _app()
	_two_services(app)
	app.views.current_tab = 1
	_layout(app)
	app.graph.canvas.size = Vector2(1200, 600)
	app.graph.set_corridor_from_service(app.model.doc.services[0])
	app.graph.fit_all()
	app.graph.layout_lines()
	if app.graph.corridor[0] != "ERS" or app.graph.corridor[-1] != "ALLP" or app.graph.drawn.size() != 2:
		return _done(app, "corridor %s, %d lines" % [str(app.graph.corridor), app.graph.drawn.size()])
	var up: Dictionary = app.graph.drawn.filter(func(l): return l.index == 1)[0]
	var at: Vector2 = (up.points[0] + up.points[1]) / 2.0
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.position = at
	press.pressed = true
	app.graph._on_canvas_input(press)
	var release: InputEventMouseButton = press.duplicate()
	release.pressed = false
	app.graph._on_canvas_input(release)
	if app.model.selected != 1:
		return _done(app, "a click on S002's line selects it")
	var t_before: float = app.graph.axis.t0
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.position = Vector2(700, 300)
	wheel.pressed = true
	app.graph._on_canvas_input(wheel)
	if app.graph.axis.t0 <= t_before:
		return _done(app, "the wheel zooms in")
	return _done(app, true)


func test_platform_view_shows_clashes() -> Variant:
	var app = _app()
	_two_services(app)
	# Both trains in SRTL's first platform at once.
	var pf: String = app.backend.station("SRTL").platforms[0].id
	app.model.edit("pf", func(doc):
		doc.services[0].calls[1].platform = pf
		doc.services[1].calls[1].arr = _t(6, 41)
		doc.services[1].calls[1].platform = pf)
	app.views.current_tab = 2
	_layout(app)
	app.platforms.canvas.size = Vector2(1200, 400)
	app.platforms.show_station("SRTL")
	app.platforms.layout_bars()
	var bars: Array = app.platforms.bars
	if bars.size() != 2 or not bars[0].clash or not bars[1].clash or not app.platforms.info.text.contains("overlapping"):
		return _done(app, "two overlapping bars: %s" % app.platforms.info.text)
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	release.position = bars[1].rect.get_center()
	release.pressed = false
	app.platforms._on_canvas_input(release)
	if app.model.selected != bars[1].index or app.model.selected_call != 1:
		return _done(app, "a click on a bar selects its call")
	return _done(app, true)


func test_save_open_and_the_unsaved_guard() -> Variant:
	var app = _app()
	_two_services(app)
	DirAccess.make_dir_recursive_absolute(TEST_DIR)
	var path := ProjectSettings.globalize_path(TEST_DIR.path_join("roundtrip.ttb.json"))
	if not app.save_to(path) or app.model.dirty or app.model.path != path:
		return _done(app, "save: %s" % app.status_left.text)
	app.edit_selected("rename", func(s): s.name = "Changed")
	app.new_document()
	if not app.dialogs._unsaved.visible or app.model.doc.services.size() != 2:
		return _done(app, "New with unsaved changes asks first")
	app.dialogs._unsaved.hide()
	app.unsaved_answer("cancel")
	if app.model.service().name != "Changed":
		return _done(app, "Cancel keeps the document")
	app.new_document()
	app.dialogs._unsaved.hide()
	app.unsaved_answer("discard")
	if not app.model.doc.services.is_empty() or app.model.dirty:
		return _done(app, "Don't save gives the new document")
	if not app.open_path(path) or app.model.doc.services.size() != 2 or app.model.doc.services[0].name != "Down MEMU":
		return _done(app, "open: %s" % app.status_left.text)
	var recent: Array = app.settings.get_value("files", "recent", [])
	if recent.is_empty() or recent[0] != path:
		return _done(app, "the file is first in Recent")
	DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(app.settings_path))
	return _done(app, true)


func test_simulation_results_are_shown() -> Variant:
	var app = _app()
	_two_services(app)
	var result := {"ok": true, "seconds_taken": 12.5, "findings": [{"service": "S002", "call_index": 2, "severity": "warn", "kind": "late", "message": "Arrives 6 min late.", "suggestion": {}}],
		"services": [
			{"id": "S001", "holds": [], "calls": [{"station": "ERS", "sched_arr": -1, "sched_dep": _t(6, 0), "sim_arr": -1, "sim_dep": _t(6, 0), "late_s": 0}, {"station": "SRTL", "sched_arr": _t(6, 40), "sched_dep": _t(6, 42), "sim_arr": _t(6, 40), "sim_dep": _t(6, 42), "late_s": 0}, {"station": "ALLP", "sched_arr": _t(7, 5), "sched_dep": -1, "sim_arr": _t(7, 5, 30), "sim_dep": -1, "late_s": 30}]},
			{"id": "S002", "holds": [{"where": "at Cherthala", "from": _t(6, 52), "seconds": 240, "reason": "crossing S001", "call": 1}], "calls": [{"station": "ALLP", "sched_arr": -1, "sched_dep": _t(6, 30), "sim_arr": -1, "sim_dep": _t(6, 30), "late_s": 0}, {"station": "SRTL", "sched_arr": _t(6, 50), "sched_dep": _t(6, 52), "sim_arr": _t(6, 50), "sim_dep": _t(6, 56), "late_s": 240}, {"station": "ERS", "sched_arr": _t(7, 30), "sched_dep": -1, "sim_arr": _t(7, 36), "sim_dep": -1, "late_s": 360}]}]}
	app.sim_panel._on_done(result)
	var root: TreeItem = app.sim_panel.tree.get_root()
	if root.get_child_count() != 2 or not app.sim_panel.status.text.contains("2 of 6 calls"):
		return _done(app, "results: %s" % app.sim_panel.status.text)
	var up: TreeItem = root.get_child(1)
	if up.get_text(5) != "6:00" or up.get_child_count() != 4 or not up.get_child(3).get_text(0).contains("Held at Cherthala from 06:52 for 4:00: crossing S001"):
		return _done(app, "S002: %s, %d rows" % [up.get_text(5), up.get_child_count()])
	if up.get_child(2).get_custom_color(5) != app.sim_panel.late_color(360) or up.get_child(2).get_text(4) != "":
		return _done(app, "lateness coloured, simulated times shown")
	if app.findings_panel.shown.filter(func(f): return f.get("kind", "") == "late").is_empty():
		return _done(app, "the simulation's findings are listed")
	up.get_child(1).select(0)
	if app.model.selected != 1 or app.model.selected_call != 1:
		return _done(app, "a row selects its call")
	app.edit_selected("change", func(s): s.calls[1].dep = _t(6, 53))
	if not app.sim_stale or not app.sim_panel.status.text.contains("changed since"):
		return _done(app, "an edit makes the results old")
	app.sim_panel.only_late.button_pressed = true
	if app.sim_panel.tree.get_root().get_child_count() != 1:
		return _done(app, "late calls only")
	return _done(app, true)


func test_export_writes_the_game_pack() -> Variant:
	var app = _app()
	_two_services(app)
	app.export_game()
	var d = app.dialogs
	if d._export == null or not d._export.visible or not d._fields.pack.text.ends_with("tt_builder/exports/user_test.pack.json"):
		return _done(app, "Ctrl+E opens the export with a pack path: %s" % (d._fields.pack.text if d._export != null else "no dialog"))
	DirAccess.make_dir_recursive_absolute(TEST_DIR)
	var path := ProjectSettings.globalize_path(TEST_DIR.path_join("export.pack.json"))
	var result: Dictionary = app.backend.export_pack_now(app.model.doc, path)
	d._on_export_done(result)
	if not result.ok or not FileAccess.file_exists(path) or not d.export_status().contains("export.pack.json") or not d.export_status().contains("F5") or d._fields.prepare.disabled:
		return _done(app, "export: %s / %s" % [result.get("error", ""), d.export_status()])
	var pack = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not pack is Dictionary or pack.get("format", "") != "train-game-services" or pack.services.size() != 2:
		return _done(app, "the pack: %s" % str(pack).left(200))
	DirAccess.remove_absolute(path)
	# A timetable with an error is refused, and the dialog says why.
	app.edit_selected("break", func(s): s.calls[1].station = "NOWHERE")
	var refused: Dictionary = app.backend.export_pack_now(app.model.doc, path)
	d._on_export_done(refused)
	if refused.ok or not d.export_status().begins_with("Not exported") or d._fields.results.get_child_count() == 0 or FileAccess.file_exists(path):
		return _done(app, "an error should stop the export: %s" % d.export_status())
	d._export.hide()
	# The background preparation's script (not run here: it runs the whole day).
	var folder := ProjectSettings.globalize_path(TEST_DIR.path_join("prepared"))
	var script: Dictionary = app.backend.prepare_script(app.model.doc, folder)
	var text := FileAccess.get_file_as_string(script.get("script", ""))
	if not script.ok or not text.contains("cli.gd") or not text.contains("--prepare=") or not text.contains("--install-after") or not FileAccess.file_exists(folder.path_join("timetable.ttb.json")):
		return _done(app, "prepare script: %s" % text)
	for file in ["timetable.ttb.json", "prepare-and-install.cmd"]:
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)
	return _done(app, true)


func test_keys_list() -> Variant:
	var app = _app()
	_key(KEY_F1)
	if app.dialogs._keys == null or not app.dialogs._keys.visible:
		return _done(app, "F1 lists the keys")
	app.dialogs._keys.hide()
	return _done(app, true)
