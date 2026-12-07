extends VBoxContainer
## The simulation: runs the timetable through the game's simulation (the checks'
## simulate, on a thread) with a progress bar and Cancel, then shows each service's
## scheduled and simulated times per call, the lateness coloured, and where it was held.

const Ops := preload("res://tools/tt_builder/app/ops.gd")
const Style := preload("res://tools/tt_builder/app/style.gd")
const Times := preload("res://tools/tt_builder/app/times.gd")

## Lateness up to this is on time (green), up to LATE amber, beyond it red.
const ON_TIME := 60
const LATE := 300

var app
var run_button: Button
var progress: ProgressBar
var status: Label
var only_late: CheckBox
var tree: Tree
## The last run's result ({} before one).
var result: Dictionary = {}
var _started := 0


func setup(the_app) -> void:
	app = the_app
	var bar := HBoxContainer.new()
	add_child(bar)
	run_button = Button.new()
	run_button.text = "Simulate"
	run_button.tooltip_text = "F5"
	run_button.focus_mode = Control.FOCUS_NONE
	run_button.pressed.connect(func(): app.simulate())
	bar.add_child(run_button)
	progress = ProgressBar.new()
	progress.custom_minimum_size.x = 260
	progress.max_value = 1.0
	progress.step = 0.001
	progress.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	progress.visible = false
	bar.add_child(progress)
	status = Label.new()
	status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status.clip_text = true
	status.text = "Runs the timetable in the game's simulation (F5): the trains, the signals and the dispatcher."
	bar.add_child(status)
	only_late = CheckBox.new()
	only_late.text = "Late calls only"
	only_late.focus_mode = Control.FOCUS_NONE
	only_late.toggled.connect(func(_on): _fill())
	bar.add_child(only_late)
	tree = Tree.new()
	tree.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tree.hide_root = true
	tree.columns = 7
	tree.column_titles_visible = true
	tree.select_mode = Tree.SELECT_ROW
	var columns := [["Service / station", 260, true], ["Arrival", 90, false], ["Simulated", 90, false], ["Departure", 90, false], ["Simulated", 90, false], ["Late", 80, false], ["", 40, true]]
	for c in columns.size():
		tree.set_column_title(c, columns[c][0])
		tree.set_column_custom_minimum_width(c, columns[c][1])
		tree.set_column_expand(c, columns[c][2])
	tree.item_selected.connect(_on_item_selected)
	add_child(tree)
	app.backend.simulate_progress.connect(_on_progress)
	app.backend.simulate_done.connect(_on_done)


func start() -> void:
	if not app.backend.simulate_async(app.model.doc):
		app.flash("The simulation cannot start: the catalogue is still loading, or a run is going.")
		return
	_started = Time.get_ticks_msec()
	app.sim_stale = false
	progress.value = 0.0
	progress.visible = true
	run_button.text = "Cancel"
	run_button.tooltip_text = "Stop the simulation (F5)"
	status.text = "Starting the simulation..."


func _on_progress(fraction: float, text: String) -> void:
	progress.value = clampf(fraction, 0.0, 1.0)
	var elapsed := (Time.get_ticks_msec() - _started) / 1000.0
	status.text = "%s   %d%%, %.0f s" % [text, int(fraction * 100.0), elapsed]


func _on_done(run: Dictionary) -> void:
	progress.visible = false
	run_button.text = "Simulate"
	run_button.tooltip_text = "F5"
	if not run.get("ok", false):
		status.text = "The simulation stopped: %s" % run.get("error", "")
		app.flash(status.text)
		return
	result = run
	app.sim_findings = run.get("findings", [])
	app.sim_stale = false
	var late := 0
	var worst := 0
	var calls := 0
	for s in run.get("services", []):
		for c in s.get("calls", []):
			calls += 1
			var l := int(c.get("late_s", 0))
			worst = maxi(worst, l)
			if l > ON_TIME:
				late += 1
	status.text = "Simulated in %.1f s: %d of %d calls more than a minute late, the worst %s." % [float(run.get("seconds_taken", 0.0)), late, calls, Times.duration_text(worst)]
	_fill()
	app.findings_panel.refresh()
	app.graph.show_sim.button_pressed = true
	app.graph.canvas.queue_redraw()


func clear() -> void:
	result = {}
	tree.clear()
	status.text = "Runs the timetable in the game's simulation (F5): the trains, the signals and the dispatcher."


func refresh() -> void:
	if not result.is_empty() and app.sim_stale and not status.text.ends_with("(the timetable has changed since)"):
		status.text += "   (the timetable has changed since)"


static func late_color(late_s: int) -> Color:
	if late_s < -ON_TIME:
		return Style.INFO
	if late_s <= ON_TIME:
		return Style.OK
	if late_s <= LATE:
		return Style.WARN
	return Style.ERROR


func _fill() -> void:
	tree.clear()
	if result.is_empty():
		return
	var root := tree.create_item()
	for s in result.get("services", []):
		var id := str(s.get("id", ""))
		var index := Ops.index_of(app.model.doc, id)
		var calls: Array = s.get("calls", [])
		var worst := 0
		for c in calls:
			worst = maxi(worst, int(c.get("late_s", 0)))
		if only_late.button_pressed and worst <= ON_TIME:
			continue
		var item := tree.create_item(root)
		var name: String = app.model.doc.services[index].name if index >= 0 else ""
		item.set_text(0, "%s  %s" % [id, name])
		item.set_metadata(0, [id, -1])
		item.set_text(5, Times.duration_text(worst) if worst > 0 else "on time")
		item.set_custom_color(5, late_color(worst))
		item.set_custom_color(0, Style.kind_color(app.backend.stock_kind(app.model.doc.services[index].stock)) if index >= 0 else Color.WHITE)
		item.collapsed = worst <= ON_TIME
		for i in calls.size():
			var c: Dictionary = calls[i]
			var late := int(c.get("late_s", 0))
			if only_late.button_pressed and late <= ON_TIME:
				continue
			var row := tree.create_item(item)
			row.set_text(0, "%s  %s" % [c.get("station", ""), app.backend.station_name(str(c.get("station", "")))])
			row.set_metadata(0, [id, i])
			row.set_text(1, app.backend.time_text(int(c.get("sched_arr", -1))))
			row.set_text(2, app.backend.time_text(int(c.get("sim_arr", -1))))
			row.set_text(3, app.backend.time_text(int(c.get("sched_dep", -1))))
			row.set_text(4, app.backend.time_text(int(c.get("sim_dep", -1))))
			row.set_text(5, ("+" if late > 0 else "") + Times.duration_text(late) if late != 0 else "-")
			row.set_tooltip_text(5, "late" if late > 0 else "early" if late < 0 else "on time")
			row.set_custom_color(5, late_color(late))
			for col in [2, 4]:
				row.set_custom_color(col, late_color(late))
		for h in s.get("holds", []):
			var hold := tree.create_item(item)
			if h is Dictionary:
				# The checks' holds: {where ("at Alappuzha", "on the line (...)"), from, seconds, reason, call}.
				var where := str(h.get("where", "at " + str(h.get("station", "?"))))
				var seconds := int(h.get("seconds", 0))
				var from := int(h.get("from", -1))
				hold.set_text(0, "Held %s%s for %s%s" % [where, " from " + Times.clock_text(from) if from >= 0 else "", Times.duration_text(seconds), ": " + str(h.reason) if not str(h.get("reason", "")).is_empty() else ""])
				hold.set_tooltip_text(0, hold.get_text(0))
				hold.set_metadata(0, [id, int(h.get("call", -1))])
			else:
				hold.set_text(0, "Held: %s" % str(h))
				hold.set_metadata(0, [id, -1])
			hold.set_custom_color(0, Style.WARN)


func _on_item_selected() -> void:
	var item := tree.get_selected()
	if item == null or item.get_metadata(0) == null:
		return
	var where: Array = item.get_metadata(0)
	var index := Ops.index_of(app.model.doc, where[0])
	if index >= 0:
		app.select_service(index, where[1])
