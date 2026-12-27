extends Control
## The line ahead, as the card under the toolbar: the stations coming, the road the
## train takes through each (the numbered badge on the line) among the station's
## other platform roads (the strokes beside it, as seen from the cab), the next stop
## on its yellow nameboard with how far and how long, and the railway's clock.
## Yellow badge: the train stops there. Mint: it runs through. Broken outline: the
## road is booked or expected, the route there is not set yet. The time to the next
## stop and the line leading to it take the colour of the train's lateness.
## Presentation only. `plan` decides what is shown and is tested without drawing.
const Look := preload("res://game/menu_theme.gd")
const Journey := preload("res://game/journey_hud.gd")
const WIDTH := 304.0
const PAD := 14.0
const PITCH := 8.0                    # between the strokes of neighbouring roads
const NEAR := 14.0                    # from the badge's centre to its first neighbour
const BADGE := Vector2(17, 21)
const TRAIN := Color("a5d2ff")
const HEIGHTS := {train = 20.0, feather = 30.0, trouble = 28.0, here = 58.0, run = 34.0, gap = 22.0, stop = 62.0, later = 34.0, note = 28.0}
const FOOT := 46.0
var height := 0.0
var _items: Array = []
var _clock := ""
var _day := 1
var _rate := 1
var _reached := 0
var _seen: Dictionary
var _shown := ""          # what the rows said when last drawn

func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE

# --- What to show ---------------------------------------------------------------

## Green on time or early, amber a few minutes down, red beyond five.
static func tone(late_seconds: float) -> Color:
	if late_seconds > 300.0: return Look.DANGER
	if late_seconds > 60.0: return Look.GOLD
	return Look.PROCEED

static func far(metres: float) -> String:
	if not is_finite(metres): return ""
	if metres < 1000.0: return "%d m" % (roundi(metres / 10.0) * 10)
	return "%.1f km" % (metres / 1000.0) if metres < 20000.0 else "%d km" % roundi(metres / 1000.0)

static func minutes(seconds: float) -> String:
	if not is_finite(seconds): return ""
	return "<1 min" if seconds < 60.0 else "%d min" % ceili(seconds / 60.0)

## The speed chip: the speed asked for, and the one reached when a busy railway holds
## the clock below it.
static func rate_text(rate: int, reached: int = 0) -> String:
	return "×%d (×%d)" % [rate, reached] if reached > 0 and reached < rate else "×%d" % rate

static func countdown(seconds: float) -> String:
	var whole := maxi(0, ceili(seconds))
	return "%d:%02d" % [whole / 60, whole % 60]

## The rows of the card, top to bottom, from the journey's facts and the line ahead
## (`game/line_ahead.gd`). At most two stations run through, then the next stop,
## then the stop after it; anything left out is counted, never silently dropped.
## `line.trouble` = {text, metres, stop}: something the driver has been told of on the way
## (docs/chaos-screens.md), put where it lies among the stations.
## `show` answers whether an assist is on (game/assists.gd, by default): with the
## line-ahead card off only the clock stays; the feather row and the held marks are
## assists of their own.
static func plan(journey: Dictionary, line: Dictionary, show: Callable = Callable()) -> Array:
	if not show.is_valid(): show = preload("res://game/assists.gd").on
	var items: Array = []
	if not show.call("line_card"): return items
	var rows: Array = line.get("rows", [])
	var here: Dictionary = line.get("here", {})
	var live: bool = journey.get("scheduled", false) and not journey.get("complete", false)
	var waiting: bool = show.call("hold_reason") and not str(journey.get("waiting", "")).is_empty()
	if here.is_empty():
		items.append({kind = "train"})
	else:
		var pax: Dictionary = journey.get("passengers", {})
		var status := ""
		var left := -1.0
		var warn := false
		match str(pax.get("phase", "")):
			"opening": status = "Doors opening"
			"exchange": status = "Boarding"; left = float(pax.get("seconds", -1.0))
			"closing": status = "Doors closing"
		if status.is_empty() and live:
			left = float(line.get("dwell_seconds", -1.0))
			status = "Departs" if left > 0.0 else ("Held" if waiting else "Ready")
			warn = left <= 0.0 and waiting
		items.append({kind = "here", row = here, status = status, seconds = left, warn = warn})
	# The next signal shows a junction route indicator: the feather as the driver sees it.
	var feather: Dictionary = line.get("feather", {})
	if not feather.is_empty() and show.call("feather"):
		items.append({kind = "feather", side = str(feather.side), position = int(feather.position), far = far(float(feather.get("distance_m", INF)))})
	var first := -1
	for i in rows.size():
		if rows[i].stop:
			first = i
			break
	if not live:
		for i in mini(rows.size(), 3): items.append({kind = "run", row = rows[i]})
		_put_trouble(items, line)
		items.append({kind = "note", text = str(Journey.parts(journey).detail)})
		return items
	var through := rows.size() if first < 0 else first
	var shown := mini(through, 2)
	for i in shown: items.append({kind = "run", row = rows[i]})
	if through > shown: items.append({kind = "gap", count = through - shown})
	var stop_row: Dictionary = rows[first] if first >= 0 else {code = "", name = str(journey.get("next_name", "Next stop")), stop = true, route_set = false,
		distance_m = journey.get("distance_m", INF), road = 0, face = false, roads = []}
	var distance: float = journey.get("distance_m", stop_row.get("distance_m", INF))
	var seconds: float = journey.get("estimated_seconds", INF)
	var stop := {kind = "stop", row = stop_row, far = far(distance), eta = minutes(seconds), waiting = waiting, note = "", warn = false}
	if journey.get("missed", false):
		stop.note = "Missed · F12"; stop.warn = true; stop.eta = ""; stop.far = ""
	elif not is_finite(distance) or not is_finite(seconds):
		stop.note = "Awaiting route"; stop.eta = ""; stop.far = ""
	elif not str(journey.get("held", "")).is_empty(): # no time that could be told (game/journey_estimate.gd)
		stop.eta = str(journey.held); stop.waiting = false
	elif line.has("late_seconds"):
		var late: float = line.late_seconds
		stop.late = late
		var by := roundi(absf(late) / 60.0)
		stop.delta = "" if by < 1 else ("+%d" % by if late > 0.0 else "−%d" % by)
	items.append(stop)
	if first >= 0:
		for i in range(rows.size() - 1, first, -1):
			if rows[i].stop:
				items.append({kind = "later", row = rows[i], between = i - first - 1})
				break
	_put_trouble(items, line)
	return items

## Before the first station that lies beyond it.
static func _put_trouble(items: Array, line: Dictionary) -> void:
	var trouble: Dictionary = line.get("trouble", {})
	if trouble.is_empty(): return
	var at := items.size()
	for i in items.size():
		if items[i].kind in ["run", "stop", "later"] and float(items[i].row.get("distance_m", INF)) > float(trouble.metres):
			at = i
			break
	items.insert(at, {kind = "trouble", text = str(trouble.text), far = far(trouble.metres), stop = bool(trouble.stop)})

# --- Keeping it current ---------------------------------------------------------

## `reached`: the speed fast-forward really reaches when a busy railway holds it below
## `rate` (game/step_pacer.gd), else 0.
func show_state(journey: Dictionary, line: Dictionary, clock: String, day: int, rate: int, reached: int = 0) -> void:
	# Handed the same facts every frame; they are replaced four times a second, and
	# only then is anything worked out. A frame with nothing new costs four comparisons.
	var changed := clock != _clock or day != _day or rate != _rate or reached != _reached
	if not is_same(journey, _seen):
		_seen = journey
		var items := plan(journey, line)
		var said := str(items)
		if said != _shown:
			_shown = said
			_items = items
			changed = true
	if not changed: return
	_clock = clock; _day = day; _rate = rate; _reached = reached
	var tall := PAD - 2.0
	for item: Dictionary in _items: tall += HEIGHTS[item.kind]
	tall += FOOT
	if not is_equal_approx(tall, height):
		height = tall
		# Hung from the top right corner: it grows to the left and downwards.
		custom_minimum_size = Vector2(WIDTH, height)
		offset_left = offset_right - WIDTH
		offset_bottom = offset_top + height
	queue_redraw()

# --- Drawing --------------------------------------------------------------------

func _fit(text: String, font: Font, font_size: int, width: float) -> String:
	if font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x <= width: return text
	var cut := text
	while cut.length() > 1 and font.get_string_size(cut + "…", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > width:
		cut = cut.substr(0, cut.length() - 1)
	return cut.strip_edges() + "…"

## A station's name in the room there is: in full if it fits, then as the station
## boards shorten it (Jn, Tvm), and cut short only after that.
func _named(text: String, font: Font, font_size: int, width: float, capitals := false) -> String:
	var shown := text
	for shorter: String in [text, text.replace("Junction", "Jn"), text.replace("Junction", "Jn").replace("Thiruvananthapuram", "Tvm")]:
		shown = shorter.to_upper() if capitals else shorter
		if font.get_string_size(shown, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x <= width: return shown
	return _fit(shown, font, font_size, width)

func _left(at: Vector2, text: String, font: Font, font_size: int, color: Color) -> float:
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
	return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x

## Right-aligned at `at.x`; returns the left edge it reached.
func _right(at: Vector2, text: String, font: Font, font_size: int, color: Color) -> float:
	var wide := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	draw_string(font, Vector2(at.x - wide, at.y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
	return at.x - wide

func _centred(centre: Vector2, text: String, font: Font, font_size: int, color: Color) -> void:
	var extent := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	draw_string(font, centre + Vector2(-extent.x * .5, (font.get_ascent(font_size) - font.get_descent(font_size)) * .5), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)

func _box(rect: Rect2, color: Color, radius: int) -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = color; box.set_corner_radius_all(radius); box.anti_aliasing = true
	draw_style_box(box, rect)

## The outline of a rounded box, whole or broken into dashes.
func _outline(rect: Rect2, radius: float, color: Color, broken: bool) -> void:
	var points := PackedVector2Array()
	var corners := [rect.position + Vector2(rect.size.x - radius, radius), rect.end - Vector2(radius, radius),
		rect.position + Vector2(radius, rect.size.y - radius), rect.position + Vector2(radius, radius)]
	for corner in 4:
		for step in 5:
			var angle := -PI * .5 + (corner + step / 4.0) * PI * .5
			points.append(corners[corner] + Vector2(cos(angle), sin(angle)) * radius)
	points.append(points[0])
	if not broken:
		draw_polyline(points, color, 1.6, true)
		return
	var along := 0.0
	for i in points.size() - 1:
		var a := points[i]
		var b := points[i + 1]
		var length := a.distance_to(b)
		var at := 0.0
		while at < length:
			var phase := fmod(along + at, 5.0)
			var run := minf(length - at, (3.0 - phase) if phase < 3.0 else (5.0 - phase))
			if phase < 3.0: draw_line(a.lerp(b, at / length), a.lerp(b, (at + run) / length), color, 1.6, true)
			at += maxf(run, .05)
		along += length

func _name_width(x: float) -> float:
	return WIDTH - PAD - x

## The station's roads across the line at height `y`: strokes for the others, the
## badge for the train's own.
func _roads(row: Dictionary, line_x: float, y: float, kind: String) -> void:
	var stop: bool = row.get("stop", false)
	var laid: bool = row.get("route_set", true)
	var colour := Look.NAMEBOARD if stop else (Look.ACCENT if laid else Look.MUTED)
	var marks: Array = row.get("roads", [])
	if marks.is_empty():
		draw_circle(Vector2(line_x, y), 6.5, Color(Look.INK, 1.0))
		if laid: draw_circle(Vector2(line_x, y), 5.0, colour)
		else: draw_arc(Vector2(line_x, y), 5.0, 0, TAU, 24, colour, 1.6, true)
		return
	var own := 0
	for i in marks.size():
		if marks[i].own: own = i
	var stroke := Look.LINE.lightened(.16)
	for i in marks.size():
		if i == own: continue
		var away := i - own
		var x := line_x + signf(away) * (NEAR + (absi(away) - 1) * PITCH)
		draw_line(Vector2(x, y - 8), Vector2(x, y + 8), stroke, 2.5, true)
		draw_circle(Vector2(x, y - 8), 1.25, stroke)
		draw_circle(Vector2(x, y + 8), 1.25, stroke)
	var badge := Rect2(Vector2(line_x, y) - BADGE * .5, BADGE)
	if kind == "here":
		var ring := badge.grow(3.5)
		_box(ring, Color(Look.INK, 1.0), 7)
		_outline(ring, 7.0, TRAIN, false)
	var filled: bool = kind == "here" or (stop and laid)
	_box(badge, Look.NAMEBOARD if filled else Color(Look.INK, 1.0), 5)
	if not filled: _outline(badge, 5.0, colour, not laid)
	var number := int(row.get("road", 0))
	if number > 0:
		_centred(Vector2(line_x, y - .5), str(number), Look.figures(700), 12 if number < 10 else 10, Look.NAMEBOARD_INK if filled else colour)

## A signal on the line with its lit route indicator: five lamps radiating from above
## the head at 45, 90 or 135 degrees, to the driver's left or right (the card's left
## is the driver's left).
func _feather(at: Vector2, side: String, position: int) -> void:
	var head := Rect2(at - Vector2(5, 6.5), Vector2(10, 13))
	_box(head, Color(Look.INK, 1.0), 2)
	draw_circle(at, 2.4, Look.PROCEED)
	var angle := deg_to_rad(45.0 * clampi(position, 1, 3))
	var towards := Vector2((-1.0 if side == "left" else 1.0) * sin(angle), -cos(angle))
	var origin := at + Vector2(0, -8.5)
	for k in 5:
		draw_circle(origin + towards * (3.6 + k * 3.4), 1.7, Color("fff8e0"))

func _board(at: Vector2, text: String, width: float) -> void:
	var font := Look.font(600, 100, false, 1)
	var font_size := 15
	while font_size > 13 and font.get_string_size(text.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > width - 20.0: font_size -= 1
	var shown := _named(text, font, font_size, width - 20.0, true)
	var wide := font.get_string_size(shown, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var rect := Rect2(at, Vector2(wide + 20.0, 24))
	_box(rect, Look.NAMEBOARD, 4)
	_centred(rect.get_center() + Vector2(0, -.5), shown, font, font_size, Look.NAMEBOARD_INK)

## The clock, the day and the rate, under the rows; all that is left when the
## line-ahead card is switched off in the assists.
func _draw_foot(foot: float) -> void:
	var right := WIDTH - PAD
	var figures := Look.figures(600)
	var plain := Look.font(400)
	draw_line(Vector2(PAD, foot + 4), Vector2(right, foot + 4), Color(1, 1, 1, .08), 1.0)
	var clock_wide := _left(Vector2(PAD + 2.0, foot + 31), _clock, figures, 21, Look.TEXT)
	_left(Vector2(PAD + 2.0 + clock_wide + 10.0, foot + 31), "Day %d" % _day, plain, 13, Look.MUTED)
	if _rate != 1:
		var text := rate_text(_rate, _reached)
		var chip_font := Look.font(600, 100, false, 1)
		var chip_wide := chip_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 16.0
		var chip := Rect2(right - chip_wide, foot + 15, chip_wide, 20)
		_box(chip, Color(Look.GOLD, .17), 10)
		_centred(chip.get_center() + Vector2(0, -.5), text, chip_font, 12, Look.GOLD)

func _draw() -> void:
	if _clock.is_empty(): return
	draw_style_box(Look.glass(0, .86), Rect2(Vector2.ZERO, size))
	if _items.is_empty():
		_draw_foot(PAD - 2.0)
		return
	# Room either side of the line for the widest station on the card.
	var lefts := 2
	var rights := 2
	for item: Dictionary in _items:
		var marks: Array = item.get("row", {}).get("roads", [])
		for i in marks.size():
			if marks[i].own:
				lefts = maxi(lefts, i)
				rights = maxi(rights, marks.size() - 1 - i)
	var line_x := PAD + 3.0 + NEAR + (lefts - 1) * PITCH
	var text_x := line_x + NEAR + (rights - 1) * PITCH + 14.0
	var right := WIDTH - PAD
	var names := Look.font(500)
	var figures := Look.figures(600)
	var plain := Look.font(400)

	# Where each row sits, and the point on the line it hangs from.
	var y := PAD - 2.0
	var anchors: Array = []          # {y, item}
	for item: Dictionary in _items:
		var centre: float = y + {train = 9.0, feather = 17.0, trouble = 14.0, here = 16.0, run = 17.0, gap = 11.0, stop = 16.0, later = 17.0, note = 14.0}[item.kind]
		anchors.append({y = centre, top = y, item = item})
		y += HEIGHTS[item.kind]
	var foot := y

	# The line itself, coloured by lateness as far as the next stop.
	var lateness := Look.LINE.lightened(.3)
	for item: Dictionary in _items:
		if item.kind == "stop" and item.has("late"): lateness = tone(item.late)
	var before_stop := true
	var previous := {}
	var broken := false
	for anchor: Dictionary in anchors:
		var kind: String = anchor.item.kind
		if kind == "note": continue
		if kind == "gap":
			broken = true
			continue
		if not previous.is_empty():
			var colour := Color(lateness, .8) if before_stop else Look.LINE.lightened(.3)
			var dotted: bool = broken or not anchor.item.get("row", {}).get("route_set", true) or int(anchor.item.get("between", 0)) > 0
			var a := Vector2(line_x, previous.y)
			var b := Vector2(line_x, anchor.y)
			if dotted: draw_dashed_line(a, b, colour, 2.0, 3.0, true, true)
			else: draw_line(a, b, colour, 2.0, true)
		previous = anchor
		broken = false
		if kind == "stop": before_stop = false

	for anchor: Dictionary in anchors:
		var item: Dictionary = anchor.item
		var row: Dictionary = item.get("row", {})
		var at: float = anchor.y
		match item.kind:
			"train":
				draw_circle(Vector2(line_x, at), 7.0, Color(TRAIN, .2))
				draw_circle(Vector2(line_x, at), 4.5, TRAIN)
			"feather":
				_feather(Vector2(line_x, at), str(item.side), int(item.position))
				var reach := str(item.far)
				var edge := right
				if not reach.is_empty(): edge = _right(Vector2(right, at + 5), reach, figures, 12, Look.MUTED) - 10.0
				_left(Vector2(text_x, at + 5), _fit("Diverging route", plain, 13, edge - text_x), plain, 13, Look.TEXT.darkened(.14))
			"trouble":
				# A diamond on the line: red where he has to stand, gold where he has to go slowly.
				var tint := Look.DANGER if item.stop else Look.GOLD
				var points := PackedVector2Array([Vector2(line_x, at - 7), Vector2(line_x + 7, at), Vector2(line_x, at + 7), Vector2(line_x - 7, at)])
				draw_colored_polygon(points, Color(Look.INK, 1.0))
				points.append(points[0]); draw_polyline(points, tint, 1.8, true)
				draw_circle(Vector2(line_x, at), 2.0, tint)
				var edge := _right(Vector2(right, at + 5), str(item.far), figures, 12, Look.MUTED) - 10.0
				_left(Vector2(text_x, at + 5), _fit(str(item.text), names, 13, edge - text_x), names, 13, tint)
			"here":
				_roads(row, line_x, at, "here")
				_board(Vector2(text_x, at - 12), str(row.name), right - text_x)
				var tint := Look.GOLD if item.warn else Look.TEXT
				_left(Vector2(text_x, at + 33), str(item.status), names, 14, tint)
				if float(item.seconds) > 0.0: _right(Vector2(right, at + 33), countdown(item.seconds), figures, 14, tint)
			"run", "later":
				_roads(row, line_x, at, item.kind)
				var colour := Look.TEXT.darkened(.14) if item.kind == "run" else Look.MUTED
				var reach := far(float(row.get("distance_m", INF)))
				var edge := right
				if not reach.is_empty(): edge = _right(Vector2(right, at + 5), reach, figures, 12, Look.MUTED) - 10.0
				_left(Vector2(text_x, at + 5), _named(str(row.name), names, 15, edge - text_x), names, 15, colour)
			"gap":
				_left(Vector2(text_x, at + 4), "%d more" % int(item.count), plain, 12, Look.FAINT)
			"stop":
				_roads(row, line_x, at, "stop")
				_board(Vector2(text_x, at - 12), str(row.name), right - text_x)
				var base := at + 34.0
				if not str(item.note).is_empty():
					_left(Vector2(text_x, base), str(item.note), names, 14, Look.GOLD if item.warn else Look.MUTED)
				else:
					_left(Vector2(text_x, base), str(item.far), figures, 13, Look.MUTED)
					var colour := tone(float(item.late)) if item.has("late") else Look.TEXT
					var edge := _right(Vector2(right, base), str(item.eta), figures, 15, colour)
					var delta := str(item.get("delta", ""))
					if not delta.is_empty():
						var wide := figures.get_string_size(delta, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 12.0
						var chip := Rect2(edge - 8.0 - wide, base - 14.0, wide, 18.0)
						_box(chip, Color(colour, .18), 9)
						_centred(chip.get_center() + Vector2(0, -.5), delta, figures, 12, colour)
						edge = chip.position.x
					if item.waiting:
						# Standing at, or waiting for, a signal: the time is not a promise.
						draw_circle(Vector2(edge - 10.0, base - 5.0), 3.5, Look.DANGER)
			"note":
				_left(Vector2(PAD + 2.0, at + 5), _fit(str(item.text), plain, 14, WIDTH - PAD * 2 - 4.0), plain, 14, Look.MUTED)

	_draw_foot(foot)
