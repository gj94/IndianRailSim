extends VBoxContainer
## The time-distance graph: the stations of a corridor down the side in path order (spaced
## by distance), time across, one line per service coloured by stock kind, so trains that
## meet or clash can be seen. Click a line to select its service, double-click to go to
## its call; the wheel zooms the time, dragging pans it. Calls with a finding are ringed.
## With a simulation run, its times can be drawn dashed over the timetable.

const Ops := preload("res://tools/tt_builder/app/ops.gd")
const Style := preload("res://tools/tt_builder/app/style.gd")
const Times := preload("res://tools/tt_builder/app/times.gd")
const TimeAxis := preload("res://tools/tt_builder/app/time_axis.gd")

const LABEL_WIDTH := 170.0
const TOP := 26.0
const BOTTOM := 12.0
const HIT := 7.0

var app
var from_edit: LineEdit
var to_edit: LineEdit
var corridor_label: Label
var show_sim: CheckBox
var canvas: Control
var axis := TimeAxis.new()

## The corridor: station codes in order, and each one's distance along it (metres).
var corridor: Array = []
var distance := {}
var length_m := 1.0
## What was drawn last: per service, its screen points and the call of each.
var drawn: Array = []
var _hover := -1
var _hover_text := ""
var _mouse := Vector2.ZERO
var _dragging := false
var _drag_moved := false
var _fitted := false
var _auto_corridor := true


func setup(the_app) -> void:
	app = the_app
	var bar := HBoxContainer.new()
	add_child(bar)
	bar.add_child(_dim("Corridor from"))
	from_edit = _station_edit(bar)
	bar.add_child(_dim("to"))
	to_edit = _station_edit(bar)
	var use := Button.new()
	use.text = "Selected service's route"
	use.focus_mode = Control.FOCUS_NONE
	use.pressed.connect(corridor_from_selected)
	bar.add_child(use)
	var fit := Button.new()
	fit.text = "Fit"
	fit.tooltip_text = "Show every service on the corridor"
	fit.focus_mode = Control.FOCUS_NONE
	fit.pressed.connect(fit_all)
	bar.add_child(fit)
	show_sim = CheckBox.new()
	show_sim.text = "Simulated times"
	show_sim.tooltip_text = "The last simulation's times, dashed"
	show_sim.focus_mode = Control.FOCUS_NONE
	show_sim.toggled.connect(func(_on): canvas.queue_redraw())
	bar.add_child(show_sim)
	corridor_label = Label.new()
	corridor_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	corridor_label.add_theme_color_override("font_color", Style.DIM)
	corridor_label.clip_text = true
	bar.add_child(corridor_label)
	canvas = Control.new()
	canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	canvas.clip_contents = true
	canvas.mouse_filter = Control.MOUSE_FILTER_STOP
	canvas.focus_mode = Control.FOCUS_CLICK
	canvas.draw.connect(_draw_canvas)
	canvas.gui_input.connect(_on_canvas_input)
	canvas.resized.connect(func(): canvas.queue_redraw())
	canvas.mouse_exited.connect(func():
		_hover = -1
		_hover_text = ""
		canvas.queue_redraw())
	add_child(canvas)


func _dim(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_color_override("font_color", Style.DIM)
	return label


func _station_edit(bar: HBoxContainer) -> LineEdit:
	var edit := LineEdit.new()
	edit.custom_minimum_size.x = 150
	edit.placeholder_text = "station"
	edit.select_all_on_focus = true
	edit.text_submitted.connect(func(_t): _corridor_from_fields())
	bar.add_child(edit)
	return edit


func refresh() -> void:
	if not is_visible_in_tree() and _fitted:
		return
	if corridor.is_empty() or _auto_corridor:
		_default_corridor()
	canvas.queue_redraw()


## The longest service's route, until a corridor is chosen.
func _default_corridor() -> void:
	if not app.backend.has_catalogue():
		return
	var best := -1
	var most := 0
	var services: Array = app.model.doc.services
	for i in services.size():
		if services[i].calls.size() > most:
			most = services[i].calls.size()
			best = i
	if best >= 0 and most >= 2:
		var before := corridor.duplicate()
		set_corridor_from_service(services[best])
		if corridor != before:
			_fitted = false
	if not _fitted and not corridor.is_empty():
		fit_all()


func corridor_from_selected() -> void:
	var service: Dictionary = app.model.service()
	if service.get("calls", []).size() < 2:
		app.flash("Choose a service with at least two calls.")
		return
	_auto_corridor = false
	set_corridor_from_service(service)
	fit_all()


func _corridor_from_fields() -> void:
	var a: String = app.editor.grid.resolve_station(from_edit.text)
	var b: String = app.editor.grid.resolve_station(to_edit.text)
	if a.is_empty() or b.is_empty():
		app.flash("Type two stations for the corridor.")
		return
	var p: Dictionary = app.backend.path(a, b)
	if not p.get("ok", false):
		app.flash(str(p.get("error", "No path.")))
		return
	_auto_corridor = false
	set_corridor(p.stations)
	fit_all()


## The corridor along a service's calls (the path between each pair of calls).
func set_corridor_from_service(service: Dictionary) -> void:
	var codes := []
	var calls: Array = service.calls
	for i in calls.size() - 1:
		var p: Dictionary = app.backend.path(calls[i].station, calls[i + 1].station)
		var leg: Array = p.stations if p.get("ok", false) else [calls[i].station, calls[i + 1].station]
		for code in leg:
			if codes.is_empty() or codes[-1] != code:
				codes.append(code)
	set_corridor(codes)


func set_corridor(codes: Array) -> void:
	corridor = codes.duplicate()
	distance.clear()
	var along := 0.0
	for i in corridor.size():
		if i > 0:
			var p: Dictionary = app.backend.path(corridor[i - 1], corridor[i])
			along += float(p.length_m) if p.get("ok", false) and float(p.length_m) > 0.0 else 1000.0
		# A station twice on a corridor (a reversal) keeps its first place.
		if not distance.has(corridor[i]):
			distance[corridor[i]] = along
	length_m = maxf(along, 1.0)
	if not corridor.is_empty():
		from_edit.text = corridor[0]
		to_edit.text = corridor[-1]
		corridor_label.text = "%d stations, %.0f km" % [distance.size(), length_m / 1000.0]
	canvas.queue_redraw()


func fit_all() -> void:
	var t0 := INF
	var t1 := -INF
	for service in app.model.doc.services:
		for call in service.calls:
			if not distance.has(call.station):
				continue
			for t in [call.arr, call.dep]:
				if t >= 0:
					t0 = minf(t0, t)
					t1 = maxf(t1, t)
	axis.left = LABEL_WIDTH
	axis.width = maxf(canvas.size.x - LABEL_WIDTH - 10.0, 100.0)
	if t0 == INF:
		axis.fit(6 * 3600, 10 * 3600)
	else:
		axis.fit(t0, t1)
	_fitted = true
	canvas.queue_redraw()


func _y(code: String) -> float:
	var h := canvas.size.y - TOP - BOTTOM
	return TOP + float(distance.get(code, 0.0)) / length_m * h


## Each service's points on the corridor: [{index, points, calls, color}], broken where the
## service leaves the corridor.
func _polylines(sim: bool) -> Array:
	var out := []
	var services: Array = app.model.doc.services
	var sim_by_id := {}
	if sim:
		for s in app.sim_panel.result.get("services", []):
			sim_by_id[s.get("id", "")] = s.get("calls", [])
	for index in services.size():
		var service: Dictionary = services[index]
		var color := Style.kind_color(app.backend.stock_kind(service.stock))
		var points := PackedVector2Array()
		var call_of := []
		var simulated: Array = sim_by_id.get(service.id, [])
		if sim and simulated.is_empty():
			continue
		for i in service.calls.size():
			var call: Dictionary = service.calls[i]
			if not distance.has(call.station):
				if points.size() > 1:
					out.append({"index": index, "points": points, "calls": call_of, "color": color})
				points = PackedVector2Array()
				call_of = []
				continue
			var y := _y(call.station)
			var times := [call.arr, call.dep]
			if sim:
				if i >= simulated.size():
					break
				times = [int(simulated[i].get("sim_arr", -1)), int(simulated[i].get("sim_dep", -1))]
			for t in times:
				if t >= 0:
					points.append(Vector2(axis.x(t), y))
					call_of.append(i)
		if points.size() > 1:
			out.append({"index": index, "points": points, "calls": call_of, "color": color})
	return out


## Where each service's line goes on the canvas (drawn). Drawing uses it, and so do
## clicks and the tests.
func layout_lines() -> void:
	axis.left = LABEL_WIDTH
	axis.width = maxf(canvas.size.x - LABEL_WIDTH - 10.0, 100.0)
	drawn = _polylines(false) if not corridor.is_empty() else []


func _draw_canvas() -> void:
	var font := get_theme_default_font()
	var size := get_theme_default_font_size() - 2
	var rect := Rect2(Vector2.ZERO, canvas.size)
	canvas.draw_rect(rect, Color(0.11, 0.12, 0.14))
	layout_lines()
	if corridor.is_empty():
		canvas.draw_string(font, Vector2(20, 40), "No corridor yet: add a service with two calls, or type two stations above." if app.backend.has_catalogue() else "Loading the stations...", HORIZONTAL_ALIGNMENT_LEFT, -1, size + 2, Style.DIM)
		drawn = []
		return
	axis.draw_grid(canvas, TOP, canvas.size.y - BOTTOM, font, size)
	var labelled := {}
	var last_label := -INF
	for code in corridor:
		if labelled.has(code):
			continue
		labelled[code] = true
		var y := _y(code)
		canvas.draw_line(Vector2(LABEL_WIDTH - 6, y), Vector2(canvas.size.x, y), Color(1, 1, 1, 0.07))
		# Stations too close to the one above keep their line but lose their label.
		if y - last_label < size + 2 and code != corridor[-1]:
			continue
		last_label = y
		var name: String = app.backend.station_name(code)
		canvas.draw_string(font, Vector2(6, y + size * 0.35), "%s %s" % [code, name], HORIZONTAL_ALIGNMENT_LEFT, LABEL_WIDTH - 14, size, Color(0.85, 0.86, 0.9))
	var selected: int = app.model.selected
	for line in drawn:
		if line.index != selected and line.index != _hover:
			canvas.draw_polyline(line.points, line.color.darkened(0.15), 1.5, true)
	if show_sim.button_pressed and not app.sim_panel.result.is_empty():
		for line in _polylines(true):
			_dashed(line.points, line.color.lightened(0.25), 3.0 if line.index == selected else 1.2)
	for line in drawn:
		if line.index == _hover and line.index != selected:
			canvas.draw_polyline(line.points, line.color.lightened(0.3), 2.5, true)
	for line in drawn:
		if line.index == selected:
			canvas.draw_polyline(line.points, Style.SELECTED, 3.0, true)
			var service: Dictionary = app.model.doc.services[selected]
			canvas.draw_string(font, line.points[0] + Vector2(-font.get_string_size(service.id, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x - 6, size * 0.35), service.id, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Style.SELECTED)
			var call: int = app.model.selected_call
			for k in line.calls.size():
				if line.calls[k] == call:
					canvas.draw_circle(line.points[k], 5.0, Style.SELECTED)
	_draw_findings(size)
	_draw_legend(font, size)
	if not _hover_text.is_empty():
		var at := _mouse + Vector2(14, -10)
		var w := font.get_string_size(_hover_text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x + 12
		at.x = minf(at.x, canvas.size.x - w - 4)
		canvas.draw_rect(Rect2(at - Vector2(6, size + 4), Vector2(w, size + 10)), Color(0, 0, 0, 0.75))
		canvas.draw_string(font, at, _hover_text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color.WHITE)


func _dashed(points: PackedVector2Array, color: Color, width: float) -> void:
	for i in points.size() - 1:
		canvas.draw_dashed_line(points[i], points[i + 1], color, width, 6.0)


func _draw_findings(_size: int) -> void:
	var services: Array = app.model.doc.services
	for line in drawn:
		var id: String = services[line.index].id
		var marks := {}
		for f in app.findings_for(id):
			var at := int(f.get("call_index", -1))
			# Errors and warnings, as the grid colours them (notes are not ringed).
			if f.get("severity", "") not in ["error", "warn", "warning"]:
				continue
			if at >= 0 and (not marks.has(at) or f.get("severity", "") == "error"):
				marks[at] = f.get("severity", "")
		if marks.is_empty():
			continue
		for k in line.calls.size():
			# One ring per call, on its first point.
			if marks.has(line.calls[k]) and (k == 0 or line.calls[k - 1] != line.calls[k]):
				canvas.draw_arc(line.points[k], 6.0, 0, TAU, 16, Style.severity_color(marks[line.calls[k]]), 2.0, true)


## The stock kinds' colours, in a box in the bottom right corner.
func _draw_legend(font: Font, size: int) -> void:
	var kinds := {}
	for service in app.model.doc.services:
		kinds[app.backend.stock_kind(service.stock)] = true
	if kinds.is_empty():
		return
	var width := 0.0
	for kind in kinds:
		width = maxf(width, font.get_string_size(str(kind) if not str(kind).is_empty() else "other", HORIZONTAL_ALIGNMENT_LEFT, -1, size).x)
	var line_h := size + 6.0
	var box := Rect2(canvas.size.x - width - 46.0, canvas.size.y - BOTTOM - line_h * kinds.size() - 10.0, width + 36.0, line_h * kinds.size() + 8.0)
	canvas.draw_rect(box, Color(0.08, 0.09, 0.1, 0.88))
	var y := box.position.y + 4.0 + line_h * 0.5
	for kind in kinds:
		var text := str(kind) if not str(kind).is_empty() else "other"
		canvas.draw_line(Vector2(box.position.x + 8, y), Vector2(box.position.x + 24, y), Style.kind_color(kind), 3.0)
		canvas.draw_string(font, Vector2(box.position.x + 30, y + size * 0.35), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(0.85, 0.86, 0.9))
		y += line_h


## The service line nearest `at` within a few pixels: {index, call} or {} if none.
func hit(at: Vector2) -> Dictionary:
	var best := HIT
	var found := {}
	for line in drawn:
		var points: PackedVector2Array = line.points
		for i in points.size() - 1:
			var p := Geometry2D.get_closest_point_to_segment(at, points[i], points[i + 1])
			var d := p.distance_to(at)
			if d < best:
				best = d
				var nearer := i if at.distance_to(points[i]) <= at.distance_to(points[i + 1]) else i + 1
				found = {"index": line.index, "call": line.calls[nearer]}
	return found


func _on_canvas_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var button: InputEventMouseButton = event
		if button.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN] and button.pressed:
			axis.zoom(button.position.x, 1.2 if button.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.2)
			canvas.queue_redraw()
			canvas.accept_event()
		elif button.button_index == MOUSE_BUTTON_LEFT:
			if button.pressed:
				_dragging = true
				_drag_moved = false
				if button.double_click:
					var h := hit(button.position)
					if not h.is_empty():
						app.jump_to_finding({"service": app.model.doc.services[h.index].id, "call_index": h.call})
			else:
				_dragging = false
				if not _drag_moved:
					var h := hit(button.position)
					if not h.is_empty():
						app.select_service(h.index, h.call)
	elif event is InputEventMouseMotion:
		var motion: InputEventMouseMotion = event
		_mouse = motion.position
		if _dragging and motion.button_mask & MOUSE_BUTTON_MASK_LEFT:
			if absf(motion.relative.x) > 0.0:
				_drag_moved = true
				axis.pan(motion.relative.x)
		var h := hit(motion.position)
		var hover: int = h.get("index", -1)
		if hover >= 0:
			var service: Dictionary = app.model.doc.services[hover]
			var call: Dictionary = service.calls[h.call]
			_hover_text = "%s  %s   %s %s" % [service.id, service.name, call.station, app.backend.time_text(Ops.reach_time(call))]
		else:
			_hover_text = "%s" % Times.clock_text(int(axis.time_at(motion.position.x))) if motion.position.x > LABEL_WIDTH else ""
		_hover = hover
		canvas.queue_redraw()
