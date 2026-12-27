extends "res://game/cab/screen.gd"
## The WAP7's driver display unit: the home page of today's colour display, drawn anew after the
## layout in its maker's manual (docs/cabs/wap7.md, section 5). 1024 x 768.
##
## Live: speed, demanded and real pull, the cab in use and its direction, the pantograph, the time, the brake
## cylinders applied or released, and the signs AUTO and EMERGENCY. Everything else is not in the game:
## its figures are "--" and its signs keep their grey resting colour.
const UI := preload("res://game/menu_theme.gd")
const APPLIED := .02               # of a full service brake: the cylinders are on

const GREEN := Color("12a51e")
const HEALTHY := Color("0a5c10")
const AMBER := Color("e8a40c")
const ORANGE := Color("d2660c")
const CYAN := Color("10bcc4")
const BLUE := Color("6a66d8")
const RED := Color("f0281c")
const TEXT := Color("8a8a8a")
const DIM := Color("4a4a4a")
const FAINT := Color("2b2b2b")
const LINE := Color("262626")

const DIAL := Vector2(752, 374)
const RING_FROM := -140.0          # degrees from the top, clockwise: 0 km/h
const RING_STEP := 10.0            # one piece of the ring
const RING_TOP := 180.0            # km/h at +140
const SCALE_TOP := 281.0
const SCALE_LOW := 580.0

# What another class of locomotive with this display has otherwise (wap5_screen.gd).
var kind := "WAP7"
var number := "39002"              # painted on the locomotive's side
var limit := 130                   # km/h, where the ring of speed turns red

var _ground: Control

func setup(row: Dictionary) -> void:
	super.setup(row)
	# What never changes is drawn once, under what does.
	_ground = Control.new()
	_ground.size = Vector2(size); _ground.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ground.draw.connect(_paint_ground)
	add_child(_ground); move_child(_ground, 0)

func shown(v) -> Array:
	var clock := int(v.clock)
	return [roundi(v.speed_kmh), roundi(v.power_order * v.pull_full_kn), roundi(v.pull_kn), roundi(v.reverser), roundi(v.cab),
		v.panto > .5, v.brake > APPLIED, v.emergency > .5, "%02d:%02d:%02d" % [clock / 3600 % 24, clock / 60 % 60, clock % 60]]

func paint(on: Control, now: Array) -> void:
	var speed: int = now[0]
	_ring(on, speed)
	seven(on, str(speed), DIAL + Vector2(0, -1), 74.0, RED if speed > limit else GREEN)
	_text(on, now[8], Vector2(961, 97), 19, CYAN)
	# The locomotive: the cab in use, and the way it is set to go.
	_text(on, str(now[4]), Vector2(24, 145), 18, TEXT)
	if now[3] != 0:
		var tip := Vector2(40, 144) if now[3] > 0 else Vector2(94, 144)
		var back := Vector2(94, 144) if now[3] > 0 else Vector2(40, 144)
		on.draw_line(tip.lerp(back, .3), back, GREEN, 3.0)
		_arrow(on, tip, (back - tip).normalized(), 19, 9, GREEN)
	_pantograph(on, now[5])
	_pointer(on, 28, now[1], 1, GREEN); _pointer(on, 163, now[2], -1, ORANGE)
	_text(on, str(now[1]), Vector2(46, 614), 25, GREEN)
	_text(on, str(now[2]), Vector2(150, 614), 25, ORANGE)
	_text(on, "APPLIED" if now[6] else "RELEASED", Vector2(683, 582), 23, ORANGE if now[6] else GREEN)
	_brake_sign(on, 182, now[6]); _brake_sign(on, 422, now[7])

# --- what never changes ---------------------------------------------------------------

func _paint_ground() -> void:
	var on := _ground
	on.draw_rect(Rect2(Vector2.ZERO, on.size), Color.BLACK)
	# The row of pages.
	for tab: Array in [["HOME", 5, 205], ["MENU", 210, 410], ["PROCESS INFO", 415, 615], ["MAINTENANCE", 620, 820], ["", 825, 1019]]:
		var chosen: bool = tab[0] == "HOME"
		var box := Rect2(tab[1], 7, tab[2] - tab[1], 39)
		on.draw_rect(box, Color("423e3c") if chosen else Color("292524"))
		if chosen: on.draw_rect(box, Color("8a8a8a"), false, 2.0)
		_text(on, tab[0], box.get_center() + Vector2(8 if tab[0] == "MAINTENANCE" else 0, 0), 22, AMBER if chosen else TEXT)
	on.draw_rect(Rect2(632, 25, 13, 11), TEXT)
	on.draw_arc(Vector2(638.5, 24), 4.5, PI, TAU, 12, TEXT, 2.0)
	_text(on, "NEW", Vector2(872, 27), 20, DIM); _text(on, "OLD", Vector2(985, 27), 21, AMBER)
	for way: float in [1.0, -1.0]:
		var y := 26.0 - 4.0 * way
		on.draw_line(Vector2(900, y), Vector2(957, y), TEXT, 2.5)
		on.draw_line(Vector2(928.5 + 28.5 * way, y), Vector2(928.5 + 16 * way, y - 8 * way), TEXT, 2.5)
	for cell: Array in [[2, 52, 121, 115], [122, 52, 241, 115], [242, 52, 361, 115], [362, 52, 481, 115], [482, 52, 902, 115], [903, 52, 1021, 115],
			[2, 117, 121, 227], [122, 117, 241, 227], [242, 117, 361, 227], [362, 117, 481, 227], [482, 117, 1021, 227],
			[2, 229, 190, 633], [192, 229, 335, 633], [337, 229, 481, 633], [482, 229, 1021, 522],
			[482, 523, 616, 633], [617, 523, 751, 633], [752, 523, 886, 633], [887, 523, 1021, 633],
			[2, 635, 121, 765], [122, 635, 241, 765], [242, 635, 361, 765], [362, 635, 481, 765], [482, 635, 1021, 765]]:
		on.draw_rect(Rect2(cell[0], cell[1], cell[2] - cell[0], cell[3] - cell[1]), LINE, false, 1.5)
	# Protective relays, at rest.
	for relay: Array in [["O/C", "PRIMARY", 61], ["E/F", "POWER", 181], ["E/F", "AUXILIARY", 301], ["E/F", "CONTROL", 421]]:
		_text(on, relay[0], Vector2(relay[2], 75), 27, DIM); _text(on, relay[1], Vector2(relay[2], 100), 16, DIM)
	for i in 3:
		for j in 2: _text(on, "%s%d : --" % [["FLG", "SLG", "ALG"][i], j + 1], Vector2(552 + 138 * i, 71 + 26 * j), 17, BLUE)
	_text(on, "--", Vector2(961, 70), 19, CYAN)
	# The locomotive from its side.
	var body := PackedVector2Array([Vector2(11, 192), Vector2(16, 176), Vector2(27, 167), Vector2(95, 167), Vector2(106, 176), Vector2(111, 192)])
	on.draw_colored_polygon(body, GREEN)
	for x: float in [19.0, 94.0]: on.draw_rect(Rect2(x, 172, 9, 8), Color.BLACK)
	on.draw_rect(Rect2(31, 183, 60, 3), Color("e6d80c"))
	for x: float in [24, 34, 44, 78, 88, 98]: on.draw_circle(Vector2(x, 194), 4.0, TEXT, true, -1, true)
	on.draw_line(Vector2(10, 199), Vector2(112, 199), TEXT, 1.5)
	_text(on, kind, Vector2(61, 176), 14, Color.BLACK, 700)
	_text(on, number, Vector2(61, 213), 18, TEXT)
	_text(on, "PANTO", Vector2(181, 212), 19, TEXT); _text(on, "VCB", Vector2(301, 212), 19, TEXT)
	# The main breaker: the game does not know it, so neither open nor green: grey.
	on.draw_line(Vector2(301, 126), Vector2(301, 140), DIM, 3.0); on.draw_line(Vector2(301, 149), Vector2(301, 170), DIM, 3.0); on.draw_line(Vector2(301, 179), Vector2(301, 193), DIM, 3.0)
	for y: float in [144.5, 174.5]: on.draw_arc(Vector2(301, y), 4.5, 0, TAU, 20, DIM, 2.5, true)
	_text(on, "INPUT", Vector2(396, 132), 18, TEXT); _text(on, "kW", Vector2(459, 132), 18, TEXT); _text(on, "--", Vector2(421, 157), 21, DIM)
	_text(on, "FREQ", Vector2(393, 187), 18, TEXT); _text(on, "Hz", Vector2(461, 187), 18, TEXT); _text(on, "--", Vector2(421, 211), 21, DIM)
	# Subsystems 1 to 20: their health is not known, so no green.
	for i in 20:
		var at := Vector2(485 + 53.5 * (i % 10), 120 + 53 * (i / 10))
		on.draw_rect(Rect2(at, Vector2(52.5, 52)), Color("161616"))
		_text(on, "SS%02d" % (i + 1), at + Vector2(26, 26), 17, DIM)
	# Upright scales.
	_text(on, "W", Vector2(38, 248), 21, GREEN); _text(on, "TE/BE", Vector2(98, 249), 22, TEXT); _text(on, "X", Vector2(151, 248), 21, ORANGE)
	for name_: Array in [["V", "CAT", 252], ["I", "PRI", 402]]:
		_text(on, name_[0], Vector2(name_[2], 248), 24, TEXT); _text(on, name_[1], Vector2(name_[2] + 24, 255), 15, TEXT)
	for i in 61:
		var y := lerpf(SCALE_TOP, SCALE_LOW, i / 60.0)
		var big := i % 10 == 0
		var long := 37.0 if big else (21.0 if i % 5 == 0 else 13.0)
		on.draw_line(Vector2(32, y), Vector2(32 + long, y), TEXT if big else DIM, 1.5)
		on.draw_line(Vector2(159 - long, y), Vector2(159, y), TEXT if big else DIM, 1.5)
		on.draw_line(Vector2(296 - long, y), Vector2(296, y), TEXT if big else DIM, 1.5)
		on.draw_line(Vector2(446 - long, y), Vector2(446, y), TEXT if big else DIM, 1.5)
		if big:
			_text(on, str(600 - 20 * i), Vector2(95.5, y), 19, TEXT)
			_text(on, str(30 - i / 2), Vector2(237, y), 19, TEXT); _text(on, str(300 - 5 * i), Vector2(384, y), 19, TEXT)
	_text(on, "kN", Vector2(98, 614), 21, TEXT)
	_text(on, "--", Vector2(214, 614), 24, DIM); _text(on, "kV", Vector2(315, 614), 21, TEXT)
	_text(on, "--", Vector2(356, 614), 24, DIM); _text(on, "A", Vector2(465, 614), 21, TEXT)
	# The round of speed.
	on.draw_arc(DIAL, 127, 0, TAU, 128, Color("303030"), 8.0, true)
	on.draw_arc(DIAL, 127, deg_to_rad(170), deg_to_rad(265), 64, Color("5c5c5c"), 8.0, true)
	_text(on, "km/h", DIAL + Vector2(0, -56), 17, GREEN); _text(on, "SPEED", DIAL + Vector2(0, 78), 16, GREEN)
	on.draw_circle(Vector2(520, 486), 21, Color("1c1c1c"), true, -1, true); on.draw_arc(Vector2(520, 486), 20, 0, TAU, 48, Color("3c3c3c"), 2.5, true)
	on.draw_string(preload("res://game/station_nameboard.gd").font(), Vector2(500, 494), "हि", HORIZONTAL_ALIGNMENT_CENTER, 40, 23, TEXT)
	_text(on, "LSP", Vector2(957, 479), 18, FAINT); _text(on, "BPCS", Vector2(965, 504), 18, FAINT)
	for cell: Array in [["BATTERY", "Volts", 549], ["BC", "", 684], ["MR", "kg/cm2", 819], ["BP", "kg/cm2", 954]]:
		_text(on, cell[0], Vector2(cell[2], 543), 21, TEXT)
		if cell[1] != "": _text(on, "--", Vector2(cell[2], 581), 34, DIM); _text(on, cell[1], Vector2(cell[2], 616), 18, TEXT)
	# The brake signs that nothing in the game sets.
	_text(on, "ANTISPIN", Vector2(61, 651), 17, DIM); _text(on, "VIGILANCE", Vector2(421, 651), 17, DIM)
	for sign_: Array in [["LOCO", 61], ["AUTO", 181], ["PARKING", 301], ["EMERGENCY", 421]]: _text(on, sign_[0], Vector2(sign_[1], 748), 19, TEXT)
	_brake_sign(on, 62, false); _brake_sign(on, 302, false)

# --- pieces ---------------------------------------------------------------------------

## `text` about the middle point `at`; `tall`: the size of the type.
static func _text(on: Control, text: String, at: Vector2, tall: int, colour: Color, weight: int = 400) -> void:
	if text == "": return
	var type := UI.font(weight, 100, true)
	var wide := type.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, tall).x
	on.draw_string(type, (at + Vector2(-wide * .5, tall * .355)).round(), text, HORIZONTAL_ALIGNMENT_LEFT, -1, tall, colour)

static func _arrow(on: Control, tip: Vector2, back: Vector2, long: float, half: float, colour: Color) -> void:
	var side := back.orthogonal() * half
	on.draw_colored_polygon(PackedVector2Array([tip, tip + back * long + side, tip + back * long - side]), colour)

## The pointers at the upright scale of pull: 600 at the top, -600 (electric brake) at the foot.
static func _pointer(on: Control, x: float, kn: int, way: int, colour: Color) -> void:
	var y := remap(clampf(kn, -600.0, 600.0), 600.0, -600.0, SCALE_TOP, SCALE_LOW)
	_arrow(on, Vector2(x, y), Vector2(-way, 0), 16, 8, colour)

func _ring(on: Control, speed: int) -> void:
	var pieces := ceili(clampf(speed, 0.0, RING_TOP) / RING_TOP * -2.0 * RING_FROM / RING_STEP - .001)
	for i in pieces:
		var from := RING_FROM + i * RING_STEP
		var past := (from - RING_FROM) / (-2.0 * RING_FROM) * RING_TOP >= limit
		on.draw_arc(DIAL, 95, deg_to_rad(from + .7 - 90.0), deg_to_rad(from + RING_STEP - .7 - 90.0), 6, RED if past else GREEN, 13.0, true)

static func _pantograph(on: Control, up: bool) -> void:
	var colour := GREEN if up else DIM
	var head := 131.0 if up else 170.0
	on.draw_polyline(PackedVector2Array([Vector2(182, 192), Vector2(151, 172 if up else 184), Vector2(184, head)]), colour, 3.0, true)
	on.draw_polyline(PackedVector2Array([Vector2(148, head + 9), Vector2(157, head), Vector2(207, head), Vector2(216, head + 9)]), colour, 3.0, true)
	if up:
		on.draw_line(Vector2(194, 178), Vector2(194, 156), colour, 2.5)
		_arrow(on, Vector2(194, 146), Vector2(0, 1), 12, 5, colour)
	else:
		on.draw_line(Vector2(194, 126), Vector2(194, 146), colour, 2.5)
		_arrow(on, Vector2(194, 156), Vector2(0, -1), 12, 5, colour)

static func _brake_sign(on: Control, x: float, applied: bool) -> void:
	var colour := RED if applied else DIM
	on.draw_arc(Vector2(x, 698), 25, 0, TAU, 48, colour, 5.0, true)
	for side: float in [0.0, PI]: on.draw_arc(Vector2(x, 698), 34 if applied else 40, side - .72, side + .72, 24, colour, 5.0, true)

## Figures of seven bars, `tall` high, their middle at `at`.
const BARS := {"0": 119, "1": 36, "2": 93, "3": 109, "4": 46, "5": 107, "6": 123, "7": 37, "8": 127, "9": 111}
static func seven(on: Control, text: String, at: Vector2, tall: float, colour: Color) -> void:
	var w := tall * .47; var t := tall * .095; var gap := t * .16; var pitch := w + tall * .21
	var points := text.count(":")      # a colon takes less than half a figure's room
	var x := at.x - (pitch * (text.length() - points - 1) + w + pitch * .45 * points) * .5
	for c in text:
		if c == ":":
			for y: float in [-.18, .18]: on.draw_circle(Vector2(x + pitch * .12, at.y + tall * y), t * .62, colour, true, -1, true)
			x += pitch * .45
			continue
		var lit: int = BARS.get(c, 0)
		var o := Vector2(x, at.y - tall * .5); var h := tall * .5
		# top, upper left, upper right, middle, lower left, lower right, foot
		for i in 7:
			if not lit & (1 << i): continue
			var p := PackedVector2Array()
			match i:
				0: p = [Vector2(gap, 0), Vector2(w - gap, 0), Vector2(w - t - gap, t), Vector2(t + gap, t)]
				1: p = [Vector2(0, gap), Vector2(t, t + gap), Vector2(t, h - t * .5 - gap), Vector2(t * .5, h - gap), Vector2(0, h - t * .5 - gap)]
				2: p = [Vector2(w, gap), Vector2(w - t, t + gap), Vector2(w - t, h - t * .5 - gap), Vector2(w - t * .5, h - gap), Vector2(w, h - t * .5 - gap)]
				3: p = [Vector2(t * .5 + gap, h), Vector2(t + gap, h - t * .5), Vector2(w - t - gap, h - t * .5), Vector2(w - t * .5 - gap, h), Vector2(w - t - gap, h + t * .5), Vector2(t + gap, h + t * .5)]
				4: p = [Vector2(0, tall - gap), Vector2(t, tall - t - gap), Vector2(t, h + t * .5 + gap), Vector2(t * .5, h + gap), Vector2(0, h + t * .5 + gap)]
				5: p = [Vector2(w, tall - gap), Vector2(w - t, tall - t - gap), Vector2(w - t, h + t * .5 + gap), Vector2(w - t * .5, h + gap), Vector2(w, h + t * .5 + gap)]
				6: p = [Vector2(gap, tall), Vector2(w - gap, tall), Vector2(w - t - gap, tall - t), Vector2(t + gap, tall - t)]
			for k in p.size(): p[k] += o
			on.draw_colored_polygon(p, colour)
		x += pitch
