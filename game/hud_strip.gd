extends Control
## The driver's strip: speed against its limit, the handle, and the next signal,
## read at a glance. Drawn directly so that the figures stay crisp and never
## reflow as they change. Presentation only: it is handed the same dictionary the
## HUD has always been given. Each section shows only as far as the player's
## assists allow (game/assists.gd); the strip closes up round the ones hidden.
const Look := preload("res://game/menu_theme.gd")
const Assists := preload("res://game/assists.gd")
const WIDTH := 596.0
const HEIGHT := 92.0
const NOTE_HEIGHT := 28.0
const FIT_HEIGHT := 30.0
const DOORS_HEIGHT := 30.0
var state := {}
var note := ""            # the line about the route ahead: gradient, next limit, platform side
var _pulse := 0.0

func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	size = Vector2(WIDTH, HEIGHT)

var _mark := ""

func show_state(s: Dictionary, route_note: String) -> void:
	state = s
	note = route_note
	# It is handed the state every frame; it is redrawn only when what it shows changes.
	var next: Dictionary = s.get("next_signal", {})
	var far: float = float(next.get("distance", -1.0))
	var mark := "%d|%d|%d|%s|%s|%s|%s|%d|%d|%s|%d|%s" % [roundi(float(s.speed) * 3.6), roundi(float(s.limit) * 3.6), roundi(float(s.controller) * 100),
		s.get("emergency", false), s.train_id, s.automatic, s.get("protection", true), int(s.get("next_aspect", 0)),
		roundi(far) if far < 2000.0 else roundi(far / 100.0) * 100, s.get("boundary_exit", false),
		roundi(float(s.get("buffer", INF))) if float(s.get("buffer", INF)) < 500.0 else -1, note]
	var fit: Dictionary = s.get("platform_fit", {})
	if not fit.is_empty(): mark += "|%d|%d|%s" % [roundi(float(fit.head) * 400), roundi(float(fit.tail) * 400), fit.all_on]
	var doors: Dictionary = s.get("doors", {})
	if not doors.is_empty(): mark += "|%s|%d|%s|%s|%d|%d|%s" % [doors.state, floori(float(doors.open_total)), doors.served, doors.can_open, int(doors.remaining), int(doors.left_behind), doors.key]
	mark += "|" + Assists.signature()
	if mark == _mark: return
	_mark = mark
	size = Vector2(_layout().width, HEIGHT + (FIT_HEIGHT if _fit_shown() else 0.0) + (DOORS_HEIGHT if _doors_shown() else 0.0) + (NOTE_HEIGHT if not note.is_empty() else 0.0))
	queue_redraw()

func _process(delta: float) -> void:
	# Only an overspeed alarm or an emergency animates; otherwise nothing is redrawn.
	if state.is_empty(): return
	if state.get("emergency", false) or (Assists.on("overspeed") and float(state.get("speed", 0)) > float(state.get("limit", INF)) + 3.0 / 3.6):
		_pulse = fmod(_pulse + delta * 2.2, 1.0)
		queue_redraw()

func _text(position: Vector2, text: String, font: Font, font_size: int, color: Color) -> float:
	draw_string(font, position, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
	return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x

func _centred(centre: Vector2, text: String, font: Font, font_size: int, color: Color) -> void:
	var extent := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	draw_string(font, centre + Vector2(-extent.x * .5, font.get_ascent(font_size) * .5 - font.get_descent(font_size) * .5), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)

func _pill(rect: Rect2, color: Color) -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = color; box.set_corner_radius_all(int(rect.size.y * .5)); box.anti_aliasing = true
	draw_style_box(box, rect)

func _chip(position: Vector2, text: String, color: Color) -> float:
	var font := Look.font(600, 100, false, 1)
	var extent := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12)
	var rect := Rect2(position, Vector2(extent.x + 18, 20))
	_pill(rect, Color(color.r, color.g, color.b, .17))
	draw_string(font, position + Vector2(9, 14.5), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, color)
	return rect.size.x

func _fit_shown() -> bool:
	return Assists.on("platform_fit") and not state.get("platform_fit", {}).is_empty()

func _doors_shown() -> bool:
	return not state.get("doors", {}).is_empty()

func _signal_shown() -> bool:
	return Assists.on("signal_aspect") or Assists.on("signal_distance") or (Assists.on("buffer") and float(state.get("buffer", INF)) < 500.0)

## Where each section starts, closing up round those the player's assists hide.
func _layout() -> Dictionary:
	var column := Look.figures(600).get_string_size("000", HORIZONTAL_ALIGNMENT_LEFT, -1, 56).x
	var x := 22.0
	var out := {column = column}
	if Assists.on("speed"): out.speed = x; x += column + 54
	if Assists.on("limit"): out.board = x + 24; x += 66
	if x > 22.0: out.rule_after_speed = x; x += 18
	out.handle = x; x += 168 + 18
	if _signal_shown(): out.rule_before_signal = x; out.signal = x + 18; x += 18 + 150
	# Wide enough for the chips under the handle and the platform-fit row.
	out.width = maxf(x, 600.0 if _doors_shown() else (520.0 if _fit_shown() else 240.0))
	return out

func _draw() -> void:
	if state.is_empty(): return
	draw_style_box(Look.glass(0, .86), Rect2(Vector2.ZERO, size))
	var figures := Look.figures(600)
	var caption := Look.font(600, 100, false, 2)
	var kmh := roundi(float(state.speed) * 3.6)
	var limit := roundi(float(state.limit) * 3.6)
	var over: bool = Assists.on("overspeed") and float(state.speed) > float(state.limit) + 3.0 / 3.6
	var emergency: bool = state.get("emergency", false)
	var alarm := Look.DANGER.lerp(Color.WHITE, .25 * (1.0 - absf(_pulse * 2.0 - 1.0)))
	var layout := _layout()

	# Speed, right-aligned in a three-figure column so 9 -> 10 -> 100 does not shift.
	var column: float = layout.column
	if layout.has("speed"):
		var speed_text := str(kmh)
		var speed_width := figures.get_string_size(speed_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 56).x
		draw_string(figures, Vector2(layout.speed + column - speed_width, 64), speed_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 56, alarm if over else Look.TEXT)
		_text(Vector2(layout.speed + column + 8, 64), "km/h", Look.font(500), 14, Look.MUTED)

	# The limit, as the board beside the line: black on yellow.
	if layout.has("board"):
		var board := Vector2(layout.board, 44)
		if over: draw_arc(board, 29, 0, TAU, 48, alarm, 3.0, true)
		draw_circle(board, 24, Look.NAMEBOARD)
		draw_arc(board, 24, 0, TAU, 48, Color(0, 0, 0, .35), 1.5, true)
		_centred(board, str(limit), figures, 21 if limit < 100 else 18, Look.NAMEBOARD_INK)
	if layout.has("rule_after_speed"):
		draw_line(Vector2(layout.rule_after_speed, 20), Vector2(layout.rule_after_speed, 72), Color(1, 1, 1, .08), 1.0)

	# The handle: brake to the left of centre, power to the right.
	var x: float = layout.handle
	var controller := float(state.controller)
	var handle := "COAST"
	var handle_color := Look.MUTED
	if emergency: handle = "EMERGENCY BRAKE"; handle_color = alarm
	elif controller > .001: handle = "POWER  %d%%" % roundi(controller * 100); handle_color = Look.ACCENT
	elif controller < -.001: handle = "BRAKE  %d%%" % roundi(-controller * 100); handle_color = Look.GOLD
	_text(Vector2(x, 32), handle, caption, 12, handle_color)
	var bar := Rect2(x, 42, 168, 8)
	_pill(bar, Color(1, 1, 1, .10))
	var centre := bar.position.x + bar.size.x * .5
	if emergency: _pill(bar, alarm)
	elif controller > .001: _pill(Rect2(centre, bar.position.y, bar.size.x * .5 * clampf(controller, 0, 1), bar.size.y), Look.ACCENT)
	elif controller < -.001:
		var width := bar.size.x * .5 * clampf(-controller, 0, 1)
		_pill(Rect2(centre - width, bar.position.y, width, bar.size.y), Look.GOLD)
	draw_line(Vector2(centre, bar.position.y - 3), Vector2(centre, bar.end.y + 3), Color(1, 1, 1, .45), 1.5)
	var chip_x := x
	chip_x += _chip(Vector2(chip_x, 58), str(state.train_id), Look.TEXT) + 6
	chip_x += _chip(Vector2(chip_x, 58), "AI DRIVING" if state.automatic else "MANUAL", Look.MUTED if state.automatic else Look.ACCENT) + 6
	if not state.get("protection", true): _chip(Vector2(chip_x, 58), "PROTECTION OFF", Look.GOLD)

	# The next signal: its lamp, and how far, as far as the assists allow.
	if layout.has("signal"):
		draw_line(Vector2(layout.rule_before_signal, 20), Vector2(layout.rule_before_signal, 72), Color(1, 1, 1, .08), 1.0)
		x = layout.signal
		var next: Dictionary = state.get("next_signal", {})
		var aspect: bool = Assists.on("signal_aspect")
		var far: bool = Assists.on("signal_distance")
		if aspect or far:
			_text(Vector2(x, 32), "NEXT SIGNAL", caption, 12, Look.MUTED)
			if next.is_empty():
				var beyond: bool = state.get("boundary_exit", false)
				_text(Vector2(x, 60), "Beyond the map" if beyond else "None ahead", Look.font(500), 16, Look.MUTED)
			else:
				var text_x := x
				if aspect:
					var lamp := Vector2(x + 9, 54)
					var colours := [Look.DANGER, Look.GOLD, Look.PROCEED]
					var lit: Color = colours[clampi(int(state.get("next_aspect", 0)), 0, 2)]
					draw_circle(lamp, 14, Color(lit.r, lit.g, lit.b, .16))
					draw_circle(lamp, 8, lit)
					draw_arc(lamp, 8, 0, TAU, 32, Color(0, 0, 0, .3), 1.0, true)
					text_x = x + 28
				if far:
					var distance := roundi(float(next.distance))
					var shown := "%d m" % distance if distance < 2000 else "%.1f km" % (distance / 1000.0)
					_text(Vector2(text_x, 62), shown, figures, 24, Look.TEXT)
		if Assists.on("buffer") and float(state.get("buffer", INF)) < 500.0:
			_text(Vector2(x, 80 if aspect or far else 50), "Buffer %d m" % roundi(float(state.buffer)), Look.font(600), 12, Look.GOLD)

	var y := HEIGHT
	if _fit_shown():
		_draw_fit(y, state.platform_fit)
		y += FIT_HEIGHT
	if _doors_shown():
		_draw_doors(y, state.doors)
		y += DOORS_HEIGHT
	if not note.is_empty():
		draw_line(Vector2(16, y), Vector2(size.x - 16, y), Color(1, 1, 1, .07), 1.0)
		draw_string(Look.font(400), Vector2(22, y + 19), note, HORIZONTAL_ALIGNMENT_LEFT, size.x - 44, 14, Look.MUTED)

## The platform-fit row: the usable platform as a lighter band on the line, the train
## as a bar on it (moving left to right), green once a stop there would count.
func _draw_fit(y: float, fit: Dictionary) -> void:
	draw_line(Vector2(16, y), Vector2(size.x - 16, y), Color(1, 1, 1, .07), 1.0)
	_text(Vector2(22, y + 20), "PLATFORM", Look.font(600, 100, false, 2), 12, Look.MUTED)
	var all_on: bool = fit.all_on
	var verdict := "Whole train on" if all_on else ("Longer than platform" if not fit.get("fits", true) else "Not all on")
	var verdict_font := Look.font(600)
	var verdict_width := verdict_font.get_string_size(verdict, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
	var left := 104.0
	var right := size.x - 34.0 - verdict_width
	# A little of the line either side, so a train short of or past the platform shows.
	var to_x := func(f: float) -> float: return left + (clampf(f, -.25, 1.25) + .25) / 1.5 * (right - left)
	_pill(Rect2(left, y + 13, right - left, 4), Color(1, 1, 1, .08))
	var start: float = to_x.call(0.0)
	_pill(Rect2(start, y + 10, float(to_x.call(1.0)) - start, 10), Color(1, 1, 1, .18))
	var colour: Color = Look.PROCEED if all_on else Look.GOLD
	var a: float = to_x.call(float(fit.tail))
	var b: float = to_x.call(float(fit.head))
	_pill(Rect2(a, y + 8, maxf(b - a, 6.0), 14), colour)
	draw_string(verdict_font, Vector2(size.x - 22 - verdict_width, y + 20), verdict, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, colour)

## The doors row, while the player works the doors (game/door_control.gd): their
## state, the time open against the minimum for the stop to count, the exchange,
## and the key that works them.
func _draw_doors(y: float, doors: Dictionary) -> void:
	draw_line(Vector2(16, y), Vector2(size.x - 16, y), Color(1, 1, 1, .07), 1.0)
	_text(Vector2(22, y + 20), "DOORS", Look.font(600, 100, false, 2), 12, Look.MUTED)
	var shown_state := str(doors.state)
	var colours := {closed = Look.MUTED, opening = Look.GOLD, open = Look.PROCEED, closing = Look.GOLD}
	var word := shown_state.to_upper()
	if shown_state == "open": word += " · " + str(doors.side).to_upper()
	var x := 104.0 + _chip(Vector2(104, y + 5), word, colours.get(shown_state, Look.MUTED)) + 12
	# Time open against the minimum: gold while it fills, green once the stop counts.
	var minimum := float(doors.minimum)
	var fraction := clampf(float(doors.open_total) / maxf(minimum, .001), 0, 1)
	var served: bool = doors.served
	_pill(Rect2(x, y + 12, 96, 6), Color(1, 1, 1, .10))
	if fraction > 0: _pill(Rect2(x, y + 12, maxf(96 * fraction, 6), 6), Look.PROCEED if served else Look.GOLD)
	x += 96 + 12
	var text := ""
	var colour := Look.TEXT
	if served:
		text = "Stop counted" if shown_state not in ["opening", "open"] else "Counted"; colour = Look.PROCEED
		if shown_state in ["opening", "open"]: text += " · " + ("exchange done" if int(doors.remaining) == 0 else "%d still moving" % int(doors.remaining))
	elif shown_state in ["opening", "open"]:
		text = "Counts in %d s" % ceili(maxf(0, minimum - float(doors.open_total)))
	elif shown_state == "closing":
		text = "Closed early: stop not counted"; colour = Look.GOLD
	elif not doors.can_open:
		text = str(doors.reason); colour = Look.GOLD
	elif float(doors.open_total) > 0:
		text = "Closed early · %d of %d s" % [floori(float(doors.open_total)), roundi(minimum)]; colour = Look.GOLD
	else:
		text = "Open them to serve the stop"
	if int(doors.left_behind) > 0 and shown_state in ["closing", "closed"]: text += " · %d left behind" % int(doors.left_behind)
	# The key, as a key cap, at the right: what it does now.
	var action := "" if doors.get("by_itself", false) else "close" if shown_state in ["opening", "open"] else ("open" if doors.can_open else "")
	var hint_width := 0.0
	if not action.is_empty():
		var font := Look.font(600)
		var key := str(doors.key)
		var cap := font.get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 14
		var label := font.get_string_size(action, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
		hint_width = cap + 6 + label + 22
		var left := size.x - hint_width
		draw_style_box(Look.keycap_box(), Rect2(left, y + 6, cap, 19))
		draw_string(font, Vector2(left + 7, y + 20), key, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Look.TEXT)
		draw_string(font, Vector2(left + cap + 6, y + 20), action, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Look.MUTED)
	draw_string(Look.font(500), Vector2(x, y + 20), text, HORIZONTAL_ALIGNMENT_LEFT, size.x - x - hint_width - 8, 13, colour)
