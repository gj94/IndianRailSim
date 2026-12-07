extends VBoxContainer
## Platform occupancy at one station: a row per platform (and one for calls that leave
## the platform to the dispatcher), time across, a bar from arrival to departure for each
## call stopping there and a tick for each train passing. Bars that overlap on one
## platform are outlined red. Click a bar to select its service and call.

const Ops := preload("res://tools/tt_builder/app/ops.gd")
const Style := preload("res://tools/tt_builder/app/style.gd")
const Times := preload("res://tools/tt_builder/app/times.gd")
const TimeAxis := preload("res://tools/tt_builder/app/time_axis.gd")

const LABEL_WIDTH := 190.0
const TOP := 26.0
const ROW := 34.0
## How long a train is taken to stand at its first or last call when only one time is known.
const END_STAND := 300

var app
var station_edit: LineEdit
var follow: CheckBox
var info: Label
var canvas: Control
var axis := TimeAxis.new()
var station_code := ""
## The bars drawn last: {rect, index, call, clash}.
var bars: Array = []
var _fitted_for := ""
var _dragging := false
var _drag_moved := false
var _hover_text := ""
var _mouse := Vector2.ZERO


func setup(the_app) -> void:
	app = the_app
	var bar := HBoxContainer.new()
	add_child(bar)
	var label := Label.new()
	label.text = "Station"
	label.add_theme_color_override("font_color", Style.DIM)
	bar.add_child(label)
	station_edit = LineEdit.new()
	station_edit.custom_minimum_size.x = 220
	station_edit.placeholder_text = "code or name, then Enter"
	station_edit.select_all_on_focus = true
	station_edit.text_submitted.connect(func(t): show_station(app.editor.grid.resolve_station(t)))
	bar.add_child(station_edit)
	follow = CheckBox.new()
	follow.text = "Follow the selected call"
	follow.button_pressed = true
	follow.focus_mode = Control.FOCUS_NONE
	follow.toggled.connect(func(_on): selection_changed())
	bar.add_child(follow)
	var fit := Button.new()
	fit.text = "Fit"
	fit.focus_mode = Control.FOCUS_NONE
	fit.pressed.connect(fit_all)
	bar.add_child(fit)
	info = Label.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.clip_text = true
	info.add_theme_color_override("font_color", Style.DIM)
	bar.add_child(info)
	canvas = Control.new()
	canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	canvas.clip_contents = true
	canvas.focus_mode = Control.FOCUS_CLICK
	canvas.draw.connect(_draw_canvas)
	canvas.gui_input.connect(_on_canvas_input)
	canvas.resized.connect(func(): canvas.queue_redraw())
	canvas.mouse_exited.connect(func():
		_hover_text = ""
		canvas.queue_redraw())
	add_child(canvas)


func refresh() -> void:
	if station_code.is_empty():
		selection_changed()
	canvas.queue_redraw()


## With "follow" on, the view shows the station of the selected call (or the selected
## service's first call).
func selection_changed() -> void:
	if not follow.button_pressed:
		return
	var service: Dictionary = app.model.service()
	var calls: Array = service.get("calls", [])
	if calls.is_empty():
		return
	var at: int = app.model.selected_call
	var code: String = calls[clampi(at, 0, calls.size() - 1)].station
	if code != station_code and not code.is_empty():
		show_station(code)
	else:
		canvas.queue_redraw()


func show_station(code: String) -> void:
	if code.is_empty() or app.backend.station(code).is_empty():
		app.flash("No such station.")
		return
	station_code = code
	station_edit.text = "%s  %s" % [code, app.backend.station_name(code)]
	if _fitted_for != code:
		fit_all()
	canvas.queue_redraw()


## The calls at the station: [{index, call, platform, from, to, pass}].
func occupancy() -> Array:
	var out := []
	var services: Array = app.model.doc.services
	for index in services.size():
		var calls: Array = services[index].calls
		for i in calls.size():
			var call: Dictionary = calls[i]
			if call.station != station_code:
				continue
			var from: int = call.arr
			var to: int = call.dep
			if call.pass:
				var t := Ops.reach_time(call)
				if t < 0:
					continue
				from = t
				to = t
			elif from < 0 and to < 0:
				continue
			elif from < 0:
				from = to - END_STAND
			elif to < 0:
				to = from + END_STAND
			out.append({"index": index, "call": i, "platform": call.platform, "from": from, "to": to, "pass": call.pass, "open_start": call.arr < 0 and not call.pass, "open_end": call.dep < 0 and not call.pass})
	return out


## Which of `entries` overlap another on the same platform: entry position -> true.
static func clashes(entries: Array) -> Dictionary:
	var out := {}
	for a in entries.size():
		for b in range(a + 1, entries.size()):
			var x: Dictionary = entries[a]
			var y: Dictionary = entries[b]
			if x.platform.is_empty() or x.platform != y.platform:
				continue
			if x.from < y.to and y.from < x.to or x.from == y.from:
				out[a] = true
				out[b] = true
	return out


func fit_all() -> void:
	axis.left = LABEL_WIDTH
	axis.width = maxf(canvas.size.x - LABEL_WIDTH - 10.0, 100.0)
	var t0 := INF
	var t1 := -INF
	for e in occupancy():
		t0 = minf(t0, e.from)
		t1 = maxf(t1, e.to)
	if t0 == INF:
		axis.fit(6 * 3600, 10 * 3600)
	else:
		axis.fit(t0, t1)
	_fitted_for = station_code
	canvas.queue_redraw()


func _rows() -> Array:
	var rows := []
	for p in app.backend.station(station_code).get("platforms", []):
		rows.append({"id": str(p.id), "label": str(p.get("label", p.id)), "length_m": float(p.get("length_m", 0.0))})
	rows.append({"id": "", "label": "any", "length_m": 0.0})
	return rows


## Where each bar goes on the canvas (bars) and the row of each platform; also the
## summary above the view. Drawing uses it, and so do clicks and the tests.
func layout_bars() -> Array:
	axis.left = LABEL_WIDTH
	axis.width = maxf(canvas.size.x - LABEL_WIDTH - 10.0, 100.0)
	bars = []
	var rows := _rows()
	if station_code.is_empty():
		return rows
	var row_of := {}
	for r in rows.size():
		row_of[rows[r].id] = r
	var entries := occupancy()
	var clash := clashes(entries)
	var stops := 0
	var passes := 0
	for n in entries.size():
		var e: Dictionary = entries[n]
		var y := TOP + ROW * int(row_of.get(e.platform, rows.size() - 1)) + 5
		var rect: Rect2
		if e.pass:
			passes += 1
			rect = Rect2(axis.x(e.from) - 2, y, 4, ROW - 10)
		else:
			stops += 1
			var x0 := axis.x(e.from)
			rect = Rect2(x0, y, maxf(axis.x(e.to), x0 + 3) - x0, ROW - 10)
		bars.append({"rect": rect, "index": e.index, "call": e.call, "clash": clash.has(n), "entry": e})
	info.text = "%s: %d stops, %d passing%s" % [station_code, stops, passes, ", %d overlapping on a platform" % clash.size() if not clash.is_empty() else ""]
	return rows


func _draw_canvas() -> void:
	var font := get_theme_default_font()
	var size := get_theme_default_font_size() - 2
	canvas.draw_rect(Rect2(Vector2.ZERO, canvas.size), Color(0.11, 0.12, 0.14))
	var rows := layout_bars()
	if station_code.is_empty():
		canvas.draw_string(font, Vector2(20, 40), "Choose a station above, or select a call.", HORIZONTAL_ALIGNMENT_LEFT, -1, size + 2, Style.DIM)
		return
	axis.draw_grid(canvas, TOP, TOP + ROW * rows.size(), font, size)
	for r in rows.size():
		var y := TOP + ROW * r
		canvas.draw_line(Vector2(0, y + ROW), Vector2(canvas.size.x, y + ROW), Color(1, 1, 1, 0.07))
		var text: String = rows[r].label
		if rows[r].length_m > 0.0:
			text += "  %d m" % int(rows[r].length_m)
		canvas.draw_string(font, Vector2(6, y + ROW * 0.62), text, HORIZONTAL_ALIGNMENT_LEFT, LABEL_WIDTH - 10, size, Color(0.85, 0.86, 0.9))
	var services: Array = app.model.doc.services
	for b in bars:
		var e: Dictionary = b.entry
		var rect: Rect2 = b.rect
		var service: Dictionary = services[e.index]
		var color := Style.kind_color(app.backend.stock_kind(service.stock))
		if e.pass:
			canvas.draw_rect(rect, color)
		else:
			canvas.draw_rect(rect, color.darkened(0.35))
			canvas.draw_rect(Rect2(rect.position, Vector2(rect.size.x, 3)), color)
			if rect.size.x > 30:
				canvas.draw_string(font, rect.position + Vector2(3, ROW * 0.55), service.id, HORIZONTAL_ALIGNMENT_LEFT, rect.size.x - 6, size - 1, Color.WHITE)
		if b.clash:
			canvas.draw_rect(rect.grow(2), Style.ERROR, false, 2.0)
		if e.index == app.model.selected and (app.model.selected_call == e.call or app.model.selected_call < 0):
			canvas.draw_rect(rect.grow(3), Style.SELECTED, false, 2.0)
	if not _hover_text.is_empty():
		var at := _mouse + Vector2(14, -10)
		var w := font.get_string_size(_hover_text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x + 12
		at.x = minf(at.x, canvas.size.x - w - 4)
		canvas.draw_rect(Rect2(at - Vector2(6, size + 4), Vector2(w, size + 10)), Color(0, 0, 0, 0.75))
		canvas.draw_string(font, at, _hover_text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color.WHITE)


func bar_at(at: Vector2) -> Dictionary:
	for b in bars:
		if b.rect.grow(3).has_point(at):
			return b
	return {}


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
			else:
				_dragging = false
				if not _drag_moved:
					var b := bar_at(button.position)
					if not b.is_empty():
						var keep: bool = follow.button_pressed
						follow.set_pressed_no_signal(false)
						app.select_service(b.index, b.call)
						follow.set_pressed_no_signal(keep)
						canvas.queue_redraw()
	elif event is InputEventMouseMotion:
		var motion: InputEventMouseMotion = event
		_mouse = motion.position
		if _dragging and motion.button_mask & MOUSE_BUTTON_MASK_LEFT and absf(motion.relative.x) > 0.0:
			_drag_moved = true
			axis.pan(motion.relative.x)
		var b := bar_at(motion.position)
		if not b.is_empty():
			var service: Dictionary = app.model.doc.services[b.index]
			var e: Dictionary = b.entry
			_hover_text = "%s %s   %s%s" % [service.id, service.name, "passes %s" % app.backend.time_text(e.from) if e.pass else "%s - %s" % [app.backend.time_text(e.from) if not e.open_start else "(starts)", app.backend.time_text(e.to) if not e.open_end else "(ends)"], "   overlaps another train" if b.clash else ""]
		elif motion.position.x > LABEL_WIDTH:
			_hover_text = Times.clock_text(int(axis.time_at(motion.position.x)))
		else:
			_hover_text = ""
		canvas.queue_redraw()
