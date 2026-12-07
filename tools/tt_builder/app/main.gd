extends Control
## The timetable builder (docs/tt-builder-app.md): a window of its own, started with
## tools/tt-builder.cmd. It never loads the game or its 3D world. The station catalogue
## loads on a thread while the window comes up; the quick checks run after every edit.
##
## Command line, after --: a .ttb.json file to open; --ttb-probe=<file> writes the time of
## the first frame and of the catalogue, then quits; --ttb-shot=<png> saves the window's
## picture once the catalogue and the checks are in, then quits (first --ttb-view=graph|
## platforms|simulation|notes, --ttb-select=<service id>, --ttb-tour=picker|fill|repeat|
## return|export|keys|simulate to show that); --ttb-fresh opens a new document instead of
## the last one.

const Backend := preload("res://tools/tt_builder/app/backend.gd")
const Model := preload("res://tools/tt_builder/app/model.gd")
const Ops := preload("res://tools/tt_builder/app/ops.gd")
const Times := preload("res://tools/tt_builder/app/times.gd")
const Style := preload("res://tools/tt_builder/app/style.gd")
const Fill := preload("res://tools/tt_builder/app/fill.gd")
const StationPicker := preload("res://tools/tt_builder/app/station_picker.gd")
const ServicesPanel := preload("res://tools/tt_builder/app/services_panel.gd")
const ServiceEditor := preload("res://tools/tt_builder/app/service_editor.gd")
const FindingsPanel := preload("res://tools/tt_builder/app/findings_panel.gd")
const TimeGraph := preload("res://tools/tt_builder/app/time_graph.gd")
const PlatformView := preload("res://tools/tt_builder/app/platform_view.gd")
const SimPanel := preload("res://tools/tt_builder/app/sim_panel.gd")
const Dialogs := preload("res://tools/tt_builder/app/dialogs.gd")

const EXTENSION := ".ttb.json"
const RECENT_LIMIT := 10
const VIEW_NAMES := ["calls", "graph", "platforms", "simulation", "notes"]

## Set before the scene enters the tree: the tests' own settings file, no window changes.
var settings_path := "user://tt_builder/settings.cfg"
var test_mode := false

var backend
var model
var settings := ConfigFile.new()
var picker
var services_panel
var editor
var findings_panel
var graph
var platforms
var sim_panel
var notes: TextEdit
var views: TabContainer
var dialogs
var toolbar := {}
var doc_name: LineEdit
var recent_menu: MenuButton
var status_left: Label
var status_right: Label

## The quick checks' and the document's findings, and the simulation's.
var findings: Array = []
var sim_findings: Array = []
var sim_stale := false
var _by_service := {}
var _flash_until := 0
var _probe_file := ""
var _shot_file := ""
var _shot_view := ""
var _shot_select := ""
var _shot_tour := ""
var _first_frame_ms := -1
var _pending_action := Callable()
var _started_msec := 0
var _ready_msec := 0
var _checks_waiting := false
## The quick checks run on this thread (one run at a time; an edit during a run asks for
## another when it ends). The tests run them on the main thread.
var _check_thread: Thread = null
var _check_again := false


func _ready() -> void:
	_started_msec = Time.get_ticks_msec()
	_read_command_line()
	_load_settings()
	if not test_mode:
		_setup_window()
	theme = Style.make_theme()
	backend = Backend.new()
	backend.catalogue_ready.connect(_on_catalogue_ready)
	backend.checks_loaded.connect(_on_checks_loaded)
	model = Model.new()
	model.changed.connect(_on_model_changed)
	model.selection_changed.connect(_on_selection_changed)
	model.file_changed.connect(_update_title)
	_build()
	dialogs = Dialogs.new()
	dialogs.setup(self)
	if test_mode:
		model.reset(backend.new_document("Untitled"))
	else:
		_open_initial()
		backend.load_catalogue_async()
		RenderingServer.frame_post_draw.connect(_on_first_frame, CONNECT_ONE_SHOT)
		get_tree().auto_accept_quit = false
	_ready_msec = Time.get_ticks_msec()


func _read_command_line() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--ttb-probe="):
			_probe_file = arg.trim_prefix("--ttb-probe=")
		elif arg.begins_with("--ttb-shot="):
			_shot_file = arg.trim_prefix("--ttb-shot=")
		elif arg.begins_with("--ttb-view="):
			_shot_view = arg.trim_prefix("--ttb-view=")
		elif arg.begins_with("--ttb-select="):
			_shot_select = arg.trim_prefix("--ttb-select=")
		elif arg.begins_with("--ttb-tour="):
			_shot_tour = arg.trim_prefix("--ttb-tour=")


func _setup_window() -> void:
	var window := get_window()
	window.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	window.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_IGNORE
	# Text the same size on a high-density screen as on a plain one.
	var dpi := DisplayServer.screen_get_dpi(window.current_screen)
	var scale := clampf(snappedf(dpi / 96.0, 0.25), 1.0, 2.0) if dpi > 0 else 1.0
	window.content_scale_factor = scale
	window.min_size = Vector2i(Vector2(1000, 620) * scale)
	window.title = "Timetable builder"
	var usable := DisplayServer.screen_get_usable_rect(window.current_screen)
	var saved: Rect2i = settings.get_value("window", "rect", Rect2i())
	if saved.size.x >= 800 and usable.encloses(saved):
		window.position = saved.position
		window.size = saved.size
	else:
		var size := Vector2i(Vector2(usable.size) * 0.86)
		window.size = size
		window.position = usable.position + (usable.size - size) / 2
	if settings.get_value("window", "maximized", false):
		window.mode = Window.MODE_MAXIMIZED


# --- Building the window ---------------------------------------------------------------

func _build() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var back := Panel.new()
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(back)
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 6)
	add_child(margin)
	var column := VBoxContainer.new()
	margin.add_child(column)
	column.add_child(_build_toolbar())
	var split := HSplitContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(split)
	picker = StationPicker.new()
	picker.backend = backend
	services_panel = ServicesPanel.new()
	split.add_child(services_panel)
	services_panel.setup(self)
	var right := VSplitContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.add_child(right)
	views = TabContainer.new()
	views.size_flags_vertical = Control.SIZE_EXPAND_FILL
	views.size_flags_stretch_ratio = 3.0
	views.tab_changed.connect(_on_view_changed)
	right.add_child(views)
	editor = ServiceEditor.new()
	editor.name = "Calls"
	views.add_child(editor)
	editor.setup(self, picker)
	graph = TimeGraph.new()
	graph.name = "Graph"
	views.add_child(graph)
	graph.setup(self)
	platforms = PlatformView.new()
	platforms.name = "Platforms"
	views.add_child(platforms)
	platforms.setup(self)
	sim_panel = SimPanel.new()
	sim_panel.name = "Simulation"
	views.add_child(sim_panel)
	sim_panel.setup(self)
	notes = TextEdit.new()
	notes.name = "Notes"
	notes.placeholder_text = "Notes on this timetable (saved in the file)"
	notes.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	notes.focus_exited.connect(_commit_notes)
	views.add_child(notes)
	for i in views.get_tab_count():
		views.set_tab_tooltip(i, "Ctrl+%d" % (i + 1))
	findings_panel = FindingsPanel.new()
	findings_panel.custom_minimum_size.y = 170
	right.add_child(findings_panel)
	findings_panel.setup(self)
	right.split_offset = 0
	column.add_child(_build_status())
	add_child(picker)


func _build_toolbar() -> Control:
	var bar := HBoxContainer.new()
	for b in [["new", "New", "A new timetable (Ctrl+N)"], ["open", "Open...", "Open a timetable (Ctrl+O)"], ["recent", "Recent", ""],
			["save", "Save", "Save (Ctrl+S)"], ["save_as", "Save as...", "Save under a new name (Ctrl+Shift+S)"], ["|", "", ""],
			["undo", "Undo", "Undo (Ctrl+Z)"], ["redo", "Redo", "Redo (Ctrl+Y or Ctrl+Shift+Z)"], ["|", "", ""],
			["simulate", "Simulate", "Run the timetable in the game's simulation (F5)"], ["export", "Export to the game...", "Make this timetable playable in the game (Ctrl+E)"],
			["|", "", ""], ["help", "Keys", "The keyboard (F1)"]]:
		if b[0] == "|":
			bar.add_child(VSeparator.new())
			continue
		var button: Button
		if b[0] == "recent":
			recent_menu = MenuButton.new()
			recent_menu.text = "Recent"
			recent_menu.flat = false
			recent_menu.tooltip_text = "Timetables opened before"
			recent_menu.get_popup().index_pressed.connect(_on_recent_pressed)
			recent_menu.about_to_popup.connect(_fill_recent)
			button = recent_menu
		else:
			button = Button.new()
			button.text = b[1]
			button.tooltip_text = b[2]
		button.focus_mode = Control.FOCUS_NONE
		bar.add_child(button)
		toolbar[b[0]] = button
	toolbar.new.pressed.connect(new_document)
	toolbar.open.pressed.connect(open_dialog)
	toolbar.save.pressed.connect(save)
	toolbar.save_as.pressed.connect(save_as_dialog)
	toolbar.undo.pressed.connect(undo)
	toolbar.redo.pressed.connect(redo)
	toolbar.simulate.pressed.connect(simulate)
	toolbar.export.pressed.connect(export_game)
	toolbar.help.pressed.connect(func(): dialogs.show_keys())
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(spacer)
	var label := Label.new()
	label.text = "Timetable"
	label.add_theme_color_override("font_color", Style.DIM)
	bar.add_child(label)
	doc_name = LineEdit.new()
	doc_name.custom_minimum_size.x = 260
	doc_name.placeholder_text = "The timetable's name"
	doc_name.text_submitted.connect(func(_t): _commit_doc_name(); focus_calls())
	doc_name.focus_exited.connect(_commit_doc_name)
	bar.add_child(doc_name)
	return bar


func _build_status() -> Control:
	var bar := HBoxContainer.new()
	status_left = Label.new()
	status_left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status_left.clip_text = true
	bar.add_child(status_left)
	status_right = Label.new()
	status_right.add_theme_color_override("font_color", Style.DIM)
	bar.add_child(status_right)
	return bar


# --- Startup ---------------------------------------------------------------------------

func _open_initial() -> void:
	var file := ""
	for arg in OS.get_cmdline_user_args() + OS.get_cmdline_args():
		if arg.ends_with(".json") and not arg.begins_with("--") and FileAccess.file_exists(arg):
			file = arg
	if file.is_empty() and not "--ttb-fresh" in OS.get_cmdline_user_args():
		var recent: Array = settings.get_value("files", "recent", [])
		if not recent.is_empty() and FileAccess.file_exists(recent[0]):
			file = recent[0]
	if file.is_empty() or not open_path(file):
		model.reset(backend.new_document("Untitled"))


func _on_first_frame() -> void:
	_first_frame_ms = Time.get_ticks_msec()
	if not _probe_file.is_empty():
		_write_probe()


func _write_probe() -> void:
	if _first_frame_ms < 0 or not backend.has_catalogue() and backend.catalogue_error.is_empty():
		return
	var file := FileAccess.open(_probe_file, FileAccess.WRITE)
	if file != null:
		# Unix time now (the catalogue or the first frame, whichever is later), engine
		# milliseconds at the first frame and at the catalogue, the catalogue's own load time,
		# engine milliseconds when _ready began and ended.
		file.store_string("%.3f %d %d %.3f %d %d" % [Time.get_unix_time_from_system(), _first_frame_ms, Time.get_ticks_msec(), backend.catalogue_seconds, _started_msec, _ready_msec])
		file.close()
	get_tree().quit()


func _on_catalogue_ready(seconds: float, error: String) -> void:
	if not error.is_empty():
		flash(error)
	else:
		status_right.tooltip_text = "Catalogue loaded in %.2f s" % seconds
	_on_model_changed()
	if not _probe_file.is_empty():
		_write_probe()
	if not _shot_file.is_empty():
		_take_shot()


## The checks are in (loaded on the catalogue's thread): check the timetable now.
func _on_checks_loaded(seconds: float) -> void:
	status_right.tooltip_text += "; the checks loaded in %.2f s" % seconds
	run_checks()
	refresh_views()


func _take_shot() -> void:
	var started := Time.get_ticks_msec()
	while (not backend.checks_ready() or checking() or _checks_waiting) and Time.get_ticks_msec() - started < 60000:
		await get_tree().process_frame
	var index := Ops.index_of(model.doc, _shot_select)
	if index >= 0:
		select_service(index)
	var at := VIEW_NAMES.find(_shot_view)
	if at >= 0:
		views.current_tab = at
	await get_tree().process_frame
	match _shot_tour:
		"picker":
			focus_calls()
			var row: Dictionary = editor.grid.rows[mini(2, editor.grid.rows.size() - 1)] if not editor.grid.rows.is_empty() else editor.grid.add_row
			row.station.grab_focus()
			row.station.text = "th"
			editor.grid._on_station_text("th", row)
		"fill":
			open_fill_dialog()
		"repeat":
			open_repeat_dialog()
		"return":
			open_return_dialog()
		"export":
			export_game()
		"keys":
			dialogs.show_keys()
		"simulate":
			simulate()
			while backend.simulating() and Time.get_ticks_msec() - started < 300000:
				await get_tree().process_frame
	for i in 12:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	image.save_png(_shot_file)
	get_tree().quit()


# --- The document changed -------------------------------------------------------------

func _on_model_changed() -> void:
	run_checks()
	if backend.simulating() or not sim_panel.result.is_empty():
		sim_stale = true
	refresh_views()


## The quick checks and the document's own, on the whole document: on the check thread
## (the window keeps going; the marks follow a moment later), or here in the tests.
func run_checks() -> void:
	if test_mode:
		_take_findings(backend.findings(model.doc))
		return
	if not backend.has_catalogue():
		return
	if _check_thread != null or backend.exporting():
		_check_again = true
		return
	var doc: Dictionary = model.doc.duplicate(true)
	_check_thread = Thread.new()
	_check_thread.start(func():
		var found: Array = backend.findings(doc)
		call_deferred("_checks_done")
		return found)
	findings_panel.update_title()


func checking() -> bool:
	return _check_thread != null


func _checks_done() -> void:
	if _check_thread == null:
		return
	var found: Array = _check_thread.wait_to_finish()
	_check_thread = null
	_take_findings(found)
	services_panel.refresh()
	editor.refresh()
	findings_panel.refresh()
	graph.canvas.queue_redraw()
	platforms.canvas.queue_redraw()
	if _check_again:
		_check_again = false
		run_checks()


## Waits for a check run in progress and takes its findings (before something that must
## not run beside the checks: filling times, exporting).
func finish_checks() -> void:
	if _check_thread != null:
		_take_findings(_check_thread.wait_to_finish())
		_check_thread = null


func _take_findings(found: Array) -> void:
	set_findings(found)
	# The checks answer "still reading the railway" until they have it: ask again then.
	_checks_waiting = findings.any(func(f): return str(f.get("kind", "")) == "model_loading")


func _process(_delta: float) -> void:
	if backend == null:
		return
	backend.poll()
	if _checks_waiting and backend.checks_ready():
		_checks_waiting = false
		run_checks()
		refresh_views()


## The findings shown (the checks' own, or the tests'), indexed by service.
func set_findings(list: Array) -> void:
	findings = list
	_by_service.clear()
	for f in findings:
		var id: String = str(f.get("service", ""))
		if not _by_service.has(id):
			_by_service[id] = []
		_by_service[id].append(f)


func refresh_views() -> void:
	services_panel.refresh()
	editor.refresh()
	# A check run under way brings the new findings in a moment; the list waits for them.
	if checking():
		findings_panel.update_title()
	else:
		findings_panel.refresh()
	graph.refresh()
	platforms.refresh()
	sim_panel.refresh()
	if not notes.has_focus():
		notes.text = model.doc.get("notes", "")
	if not doc_name.has_focus():
		doc_name.text = model.doc.get("name", "")
	_update_title()


func _on_selection_changed() -> void:
	# The list only moves its highlight: it may be the list's own click that is being handled.
	services_panel.show_selection()
	editor.refresh()
	graph.canvas.queue_redraw()
	platforms.selection_changed()
	if findings_panel.only_selected.button_pressed:
		findings_panel.refresh()


func findings_for(id: String) -> Array:
	return _by_service.get(id, [])


func _update_title() -> void:
	var file: String = model.path.get_file() if not model.path.is_empty() else "not saved"
	var title := "%s%s - %s - Timetable builder" % ["*" if model.dirty else "", model.title(), file]
	if not test_mode:
		get_window().title = title
	toolbar.undo.disabled = not model.can_undo()
	toolbar.redo.disabled = not model.can_redo()
	toolbar.undo.tooltip_text = "Undo %s (Ctrl+Z)" % model.undo_label() if model.can_undo() else "Nothing to undo"
	toolbar.redo.tooltip_text = "Redo %s (Ctrl+Y)" % model.redo_label() if model.can_redo() else "Nothing to redo"
	toolbar.simulate.disabled = not backend.has_catalogue() or model.doc.services.is_empty()
	var count: int = model.doc.services.size()
	var catalogue := "stations loading..." if not backend.has_catalogue() else "%d stations" % backend.cat.stations().size()
	status_right.text = "%s%d services   %s   %s" % ["unsaved changes   " if model.dirty else "", count, catalogue, model.path if not model.path.is_empty() else ""]
	if Time.get_ticks_msec() > _flash_until and status_left != null:
		status_left.text = ""


## A message in the status bar for a few seconds.
func flash(text: String) -> void:
	status_left.text = text
	status_left.add_theme_color_override("font_color", Style.WARN)
	_flash_until = Time.get_ticks_msec() + 6000
	if not test_mode:
		get_tree().create_timer(6.2).timeout.connect(func():
			if Time.get_ticks_msec() >= _flash_until:
				status_left.text = "")


# --- Edits ------------------------------------------------------------------------------

## One undoable edit of the selected service: fn(service).
func edit_selected(label: String, fn: Callable) -> void:
	var index: int = model.selected
	if index < 0:
		return
	model.edit(label, func(doc): fn.call(doc.services[index]))


func select_service(index: int, call := -1) -> void:
	editor.grid.commit_focused()
	model.select(index, call)


func _default_stock() -> String:
	var current: Dictionary = model.service()
	if not current.is_empty():
		return current.stock
	if backend.has_catalogue() and not backend.cat.stocks().is_empty():
		return backend.cat.stocks()[0].id
	return ""


func add_service() -> void:
	editor.grid.commit_focused()
	var stock := _default_stock()
	var at: int = model.selected + 1 if model.selected >= 0 else model.doc.services.size()
	model.edit("New service", func(doc): return Ops.add_service(doc, Ops.new_service(doc, stock), at), true)
	views.current_tab = 0
	editor.name_edit.grab_focus()
	editor.name_edit.select_all()


func duplicate_service() -> void:
	if model.selected < 0:
		return
	editor.grid.commit_focused()
	var index: int = model.selected
	model.edit("Duplicate %s" % model.service().id, func(doc): return Ops.duplicate_service(doc, index), true)
	flash("Duplicated as %s." % model.service().id)


func delete_service() -> void:
	if model.selected < 0:
		return
	var index: int = model.selected
	var id: String = model.service().id
	model.edit("Delete %s" % id, func(doc): Ops.delete_service(doc, index))
	model.select(mini(index, model.doc.services.size() - 1))
	flash("Deleted %s (Ctrl+Z brings it back)." % id)


func move_service(delta: int) -> void:
	if model.selected < 0:
		return
	var index: int = model.selected
	model.edit("Move %s" % model.service().id, func(doc): return Ops.move_service(doc, index, delta), true)


func insert_all_passing() -> void:
	if model.selected < 0 or not backend.has_catalogue():
		return
	editor.grid.commit_focused()
	var count := [0]
	edit_selected("Insert passing stations", func(s): count[0] = Ops.insert_all_passing(backend.cat, s))
	flash("Inserted %d passing stations." % count[0] if count[0] > 0 else "No stations to insert: every station on the path is already a call.")


func apply_finding(f: Dictionary) -> void:
	var index := Ops.index_of(model.doc, str(f.get("service", "")))
	var suggestion = f.get("suggestion", {})
	if index < 0 or not suggestion is Dictionary or suggestion.is_empty():
		return
	var at := int(f.get("call_index", -1))
	var applied := [false]
	model.edit("Apply: %s" % str(f.get("message", "")).left(40), func(doc): applied[0] = Ops.apply_suggestion(doc.services[index], at, suggestion))
	if applied[0]:
		model.select(index, at)
		flash("Applied the suggestion.")


func finding_place(f: Dictionary) -> String:
	var id := str(f.get("service", ""))
	var at := int(f.get("call_index", -1))
	var index := Ops.index_of(model.doc, id)
	if index < 0 or at < 0:
		return id
	var calls: Array = model.doc.services[index].calls
	return "%s  #%d %s" % [id, at + 1, calls[at].station if at < calls.size() else ""]


## Sorts findings by where they are in the document.
func finding_order(f: Dictionary) -> int:
	return Ops.index_of(model.doc, str(f.get("service", ""))) * 10000 + int(f.get("call_index", -1))


func jump_to_finding(f: Dictionary) -> void:
	var index := Ops.index_of(model.doc, str(f.get("service", "")))
	if index < 0:
		return
	var at := int(f.get("call_index", -1))
	select_service(index, at)
	views.current_tab = 0
	if at >= 0:
		var calls: Array = model.service().calls
		editor.grid.focus_cell(at, editor.grid.finding_cell(f, calls[at] if at < calls.size() else {}))


func call_focused(_index: int) -> void:
	platforms.selection_changed()
	graph.canvas.queue_redraw()


func focus_calls() -> void:
	views.current_tab = 0
	var calls: Array = model.service().get("calls", [])
	editor.grid.focus_cell(clampi(model.selected_call, 0, calls.size()) if model.selected_call >= 0 else calls.size() if calls.is_empty() else 0, "station")


func _commit_doc_name() -> void:
	var text := doc_name.text.strip_edges()
	if text != model.doc.get("name", ""):
		model.edit("Timetable name", func(doc): doc.name = text)


func _commit_notes() -> void:
	if notes.text != model.doc.get("notes", ""):
		var text := notes.text
		model.edit("Notes", func(doc): doc.notes = text)


func undo() -> void:
	editor.grid.commit_focused()
	if model.undo():
		flash("Undid: %s" % model.redo_label())


func redo() -> void:
	editor.grid.commit_focused()
	if model.redo():
		flash("Redid: %s" % model.undo_label())


# --- Whole-service actions ----------------------------------------------------------------

func open_fill_dialog() -> void:
	if model.selected >= 0:
		dialogs.show_fill()


func open_repeat_dialog() -> void:
	if model.selected >= 0:
		dialogs.show_repeat()


func open_return_dialog() -> void:
	if model.selected >= 0:
		dialogs.show_return()


## Realistic times for the selected service (fill.gd): returns {ok, error}.
func fill_times(margin: float, dwell_s: int, keep_longer: bool, round_stops: bool) -> Dictionary:
	if model.selected < 0 or not backend.has_catalogue():
		return {"ok": false, "error": "No service, or the catalogue is still loading."}
	editor.grid.commit_focused()
	finish_checks()
	var service: Dictionary = model.service().duplicate(true)
	var run := Callable(backend, "minimum_run")
	var result := Fill.fill_times(service, run, margin, dwell_s, keep_longer, round_stops)
	if not result.ok:
		flash(result.error)
		return result
	# The dwells the checks find short (the passengers' own time): fill again with those.
	var dwells: Dictionary = backend.short_dwells(service)
	if not dwells.is_empty():
		service = model.service().duplicate(true)
		result = Fill.fill_times(service, run, margin, dwell_s, keep_longer, round_stops, dwells)
	var index: int = model.selected
	model.edit("Fill realistic times for %s" % service.id, func(doc): doc.services[index] = service)
	flash("Filled the times of %s: %s." % [service.id, result.get("summary", "")])
	return result


func repeat_service(every_min: int, from_s: int, to_s: int) -> Array:
	if model.selected < 0:
		return []
	var index: int = model.selected
	var made: Array = model.edit("Repeat %s every %d min" % [model.service().id, every_min], func(doc): return Ops.repeat_service(doc, index, every_min * 60, from_s, to_s, Callable(backend, "time_text")))
	flash("Made %d copies of %s." % [made.size(), model.doc.services[index].id] if not made.is_empty() else "No copies: no departure between those times.")
	return made


func make_return_working(layover_min: int, keep_platforms: bool) -> int:
	if model.selected < 0:
		return -1
	var index: int = model.selected
	var made: int = model.edit("Return working of %s" % model.service().id, func(doc): return Ops.return_working(doc, index, layover_min * 60, keep_platforms), true)
	flash("Made %s, the return working." % model.service().id)
	return made


# --- Simulation and export ---------------------------------------------------------------

func simulate() -> void:
	if backend.simulating():
		backend.cancel_simulation()
		return
	editor.grid.commit_focused()
	views.current_tab = 3
	sim_panel.start()


func export_game() -> void:
	editor.grid.commit_focused()
	if not backend.has_catalogue():
		flash("The station catalogue is still loading.")
		return
	dialogs.show_export()


# --- Files --------------------------------------------------------------------------------

func _load_settings() -> void:
	settings.load(settings_path)


func _save_settings() -> void:
	DirAccess.make_dir_recursive_absolute(settings_path.get_base_dir())
	settings.save(settings_path)


func _remember(file: String) -> void:
	var recent: Array = settings.get_value("files", "recent", [])
	recent.erase(file)
	recent.push_front(file)
	settings.set_value("files", "recent", recent.slice(0, RECENT_LIMIT))
	settings.set_value("files", "folder", file.get_base_dir())
	_save_settings()


## Opens a file (no unsaved-changes question: see guarded()). True if it opened.
func open_path(file: String) -> bool:
	var result: Dictionary = backend.load_file(file)
	if not result.get("ok", false):
		flash("Could not open %s: %s" % [file.get_file(), result.get("error", "")])
		return false
	sim_findings = []
	sim_stale = false
	if sim_panel != null:
		sim_panel.clear()
	model.reset(result.doc, file)
	_remember(file)
	flash("Opened %s." % file)
	return true


## Saves to `file`; true if saved.
func save_to(file: String) -> bool:
	editor.grid.commit_focused()
	_commit_notes()
	if not file.ends_with(".json"):
		file += EXTENSION
	var result: Dictionary = backend.save_file(model.doc, file)
	if not result.get("ok", false):
		flash("Could not save: %s" % result.get("error", ""))
		return false
	model.mark_saved(file)
	_remember(file)
	flash("Saved %s." % file)
	return true


func save() -> bool:
	if model.path.is_empty():
		save_as_dialog()
		return false
	return save_to(model.path)


func save_as_dialog(then := Callable()) -> void:
	dialogs.file_dialog(FileDialog.FILE_MODE_SAVE_FILE, func(file):
		if save_to(file) and then.is_valid():
			then.call())


func open_dialog() -> void:
	guarded(func(): dialogs.file_dialog(FileDialog.FILE_MODE_OPEN_FILE, func(file): open_path(file)))


func new_document() -> void:
	guarded(func():
		sim_findings = []
		sim_panel.clear()
		model.reset(backend.new_document("Untitled"))
		flash("A new timetable."))


## Runs `action` now if there is nothing unsaved, else after asking to save.
func guarded(action: Callable) -> void:
	editor.grid.commit_focused()
	if not model.dirty:
		action.call()
		return
	_pending_action = action
	dialogs.ask_unsaved(model.title())


## The answer to the unsaved-changes question: "save", "discard" or "cancel".
func unsaved_answer(answer: String) -> void:
	var action := _pending_action
	_pending_action = Callable()
	match answer:
		"save":
			if model.path.is_empty():
				save_as_dialog(action)
			elif save_to(model.path):
				action.call()
		"discard":
			action.call()


func default_folder() -> String:
	var folder: String = settings.get_value("files", "folder", "")
	if folder.is_empty() or not DirAccess.dir_exists_absolute(folder):
		folder = OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS)
	return folder


func _fill_recent() -> void:
	var popup := recent_menu.get_popup()
	popup.clear()
	var recent: Array = settings.get_value("files", "recent", [])
	for file in recent:
		popup.add_item(file)
		popup.set_item_disabled(popup.item_count - 1, not FileAccess.file_exists(file))
	if recent.is_empty():
		popup.add_item("No recent timetables")
		popup.set_item_disabled(0, true)


func _on_recent_pressed(index: int) -> void:
	var recent: Array = settings.get_value("files", "recent", [])
	if index < recent.size():
		var file: String = recent[index]
		guarded(func(): open_path(file))


func _quit() -> void:
	if not test_mode:
		var window := get_window()
		settings.set_value("window", "maximized", window.mode == Window.MODE_MAXIMIZED)
		if window.mode == Window.MODE_WINDOWED:
			settings.set_value("window", "rect", Rect2i(window.position, window.size))
		_save_settings()
	finish_checks()
	backend.shutdown()
	get_tree().quit()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		guarded(_quit)
	elif what == NOTIFICATION_PREDELETE and backend != null:
		finish_checks()
		backend.shutdown()


# --- The keyboard -------------------------------------------------------------------------

func _on_view_changed(tab: int) -> void:
	if tab == 1:
		graph.refresh()
	elif tab == 2:
		platforms.refresh()


func _input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo and event.keycode != KEY_Z:
		return
	if dialogs != null and dialogs.is_open():
		return
	var key: InputEventKey = event
	var handled := true
	var ctrl := key.ctrl_pressed or key.meta_pressed
	if ctrl and not key.alt_pressed:
		match key.keycode:
			KEY_Z:
				# Typing in a cell is undone by the cell first.
				if editor.grid.has_pending_typing() or _typing_elsewhere():
					handled = false
				elif key.shift_pressed:
					redo()
				else:
					undo()
			KEY_Y:
				if _typing_elsewhere():
					handled = false
				else:
					redo()
			KEY_S:
				if key.shift_pressed:
					save_as_dialog()
				else:
					save()
			KEY_O:
				open_dialog()
			KEY_N:
				new_document()
			KEY_T:
				add_service()
			KEY_D:
				duplicate_service()
			KEY_F:
				services_panel.filter.grab_focus()
				services_panel.filter.select_all()
			KEY_E:
				export_game()
			KEY_L:
				open_fill_dialog()
			KEY_R:
				open_repeat_dialog()
			KEY_B:
				open_return_dialog()
			KEY_1, KEY_2, KEY_3, KEY_4, KEY_5:
				views.current_tab = key.keycode - KEY_1
			KEY_PAGEUP, KEY_PAGEDOWN:
				var to: int = model.selected + (-1 if key.keycode == KEY_PAGEUP else 1)
				if to >= 0 and to < model.doc.services.size():
					select_service(to)
			_:
				handled = false
	else:
		match key.keycode:
			KEY_F5:
				simulate()
			KEY_F1:
				dialogs.show_keys()
			_:
				handled = false
	if handled:
		get_viewport().set_input_as_handled()


## A text field outside the grid has the keyboard (its own undo is used there).
func _typing_elsewhere() -> bool:
	var focus := get_viewport().gui_get_focus_owner()
	return (focus is LineEdit or focus is TextEdit) and not editor.grid.is_ancestor_of(focus)
