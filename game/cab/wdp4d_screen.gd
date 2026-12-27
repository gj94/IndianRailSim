extends "res://game/cab/screen.gd"
## The driver's screen of the WDP4D's Siemens desk, drawn anew after what is seen of one at work (docs/cabs/wdp4.md,
## section 5: every box and name, in its place, as on two locomotives in the guide). 1024 x 768, black, thin frames, yellow figures.
## Letters are larger than the real ones and the instruments higher, at the cost of the empty window of messages: so they are
## read from the seat. Frames are thinner and greyer than the letters and stop well before a word that stands in them.
##
## Live: speed, pull, reverser, throttle notch, the time, the acceleration, and PCSopen, which lights when the brake pipe is
## empty: in an emergency. Everything else is not in the game: its figures are "--", its bars and fields empty, and the window
## of messages has none.
const Display := preload("res://game/cab/wap7_screen.gd")
const FIGURE := Color("ffe92e")
const INK := Color("e8e8e8")
const FRAME := Color("85898e")
const DIM := Color("7d7d7d")
const BLUE := Color("2f6fe0")
const TITLE := Color("4a78dc")
const DIAL := Vector2(508, 166)
const ROUND := 146.0
const FROM := -151.0           # degrees from the top, clockwise: 0 km/h
const STEP := 302.0 / 180.0    # for each km/h
const PULL_FROM := 776.0; const PULL_TO := 1000.0; const PULL_TOP := 550.0      # the bar of the pull: place and kN
const WAYS := ["Reverse", "Centered", "Forward"]
const FIELDS := [14, 102, 187, 271, 355, 439, 593, 675, 758, 841, 924, 1010]      # the edges of the small fields
const FOOT := ["Diagn.\nDisplay", "", "Driver\nInput", "Data\nMeters", "Cutout", "Locked\nWheel", "", "", "", ""]

var _ground: Control
var _last := -1.0; var _then := 0.0; var _rate := 0.0

func setup(row: Dictionary) -> void:
	super.setup(row)
	_ground = Control.new()        # what never changes is drawn once, under what does
	_ground.size = Vector2(size); _ground.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ground.draw.connect(_paint_ground)
	add_child(_ground); move_child(_ground, 0)

func shown(v) -> Array:
	var clock := int(v.clock)
	return [roundi(v.speed_kmh), roundi(v.pull_kn), clampi(roundi(v.reverser), -1, 1), int(v.notch), "%02d:%02d:%02d" % [clock / 3600 % 24, clock / 60 % 60, clock % 60], _accelerating(v), v.emergency > .5]

## The change of the speed over about a second, in tenths of a metre per second squared.
func _accelerating(v) -> int:
	var passed: float = v.clock - _then
	if _last < 0.0 or passed < 0.0 or passed > 5.0: _last = v.speed_kmh; _then = v.clock; _rate = 0.0
	elif passed >= 1.0: _rate = (v.speed_kmh - _last) / 3.6 / passed; _last = v.speed_kmh; _then = v.clock
	return roundi(_rate * 10.0)

func paint(on: Control, now: Array) -> void:
	var speed: int = now[0]
	var way := Vector2.from_angle(deg_to_rad(FROM + STEP * clampf(speed, 0.0, 183.0) - 90.0)); var side := way.orthogonal()
	on.draw_colored_polygon(PackedVector2Array([DIAL - way * 50 + side * 7, DIAL + way * 6 + side * 5, DIAL + way * 104, DIAL + way * 6 - side * 5, DIAL - way * 50 - side * 7]), INK)
	on.draw_circle(DIAL, 7, INK, true, -1, true); on.draw_circle(DIAL, 2.5, Color.BLACK, true, -1, true)
	_text(on, str(speed), Vector2(508, 304), 58, FIGURE, 700)
	_text(on, now[4], Vector2(843, 24), 26, FIGURE, 700)
	_text(on, "%s%.1f" % ["-" if now[5] < 0 else "", absf(now[5] / 10.0)], Vector2(738, 91), 36, FIGURE, 700)
	_text(on, WAYS[now[2] + 1], Vector2(918, 92), 34, FIGURE, 700)
	_text(on, str(now[1]), Vector2(720, 190), 38, FIGURE, 700)
	var at := PULL_FROM + (PULL_TO - PULL_FROM) * clampf(now[1] / PULL_TOP, 0.0, 1.0)
	if at > PULL_FROM: on.draw_rect(Rect2(PULL_FROM + 1, 166, at - PULL_FROM - 1, 32), BLUE)
	on.draw_colored_polygon(PackedVector2Array([Vector2(at - 9, 153), Vector2(at + 9, 153), Vector2(at, 175)]), Color("9cc0ff"))
	_text(on, "Idle" if now[3] == 0 else str(now[3]), Vector2(838, 297), 38, FIGURE, 700)
	if now[6]:
		on.draw_rect(Rect2(FIELDS[0] + 1, 357, FIELDS[1] - FIELDS[0] - 2, 46), Color("f4ea1e")); _text(on, "PCSopen", Vector2(58, 380), 21, Color("16181c"), 700)

func _paint_ground() -> void:
	var on := _ground
	on.draw_rect(Rect2(Vector2.ZERO, on.size), Color.BLACK)
	_box(on, Rect2(14, 9, 158, 28)); _text(on, "-- km", Vector2(93, 24), 22, DIM)
	# Pressures: none of them is in the game.
	for i in 3:
		var y := 58.0 + 74 * i
		_named(on, Rect2(14, y, 112, 48), ["ER", "BP", "BC"][i], "kg/cm\u00b2"); _text(on, "--", Vector2(70, y + 24), 32, DIM)
		_box(on, Rect2(126, y, 214, 30))
		for k in range(1, 8): var x := 126 + 214.0 * k / 7; on.draw_line(Vector2(x, y + 30), Vector2(x, y + 36), FRAME, 1.5); _text(on, str(k), Vector2(minf(x, 335), y + 47), 20, INK, 600)
	_named(on, Rect2(14, 280, 150, 50), "Air Flow"); _named(on, Rect2(180, 280, 160, 50), "MR", "kg/cm\u00b2")
	for x in [89, 260]: _text(on, "--", Vector2(x, 305), 32, DIM)
	# The dial.
	for i in 91:
		var km := i * 2; var a := Vector2.from_angle(deg_to_rad(FROM + STEP * km - 90.0)); var big := km % 10 == 0
		on.draw_line(DIAL + a * ROUND, DIAL + a * (ROUND - (20.0 if big else 13.0)), INK if big else FRAME, 3.5 if big else 1.5, true)
	for km: int in range(0, 181, 20):
		var a := Vector2.from_angle(deg_to_rad(FROM + STEP * km - 90.0)); _text(on, str(km), DIAL + Vector2(a.x * (ROUND - (38.0 if km < 100 else 45.0)), a.y * (ROUND - 36.0)), 26, INK, 700)
	_named(on, Rect2(450, 276, 116, 66), "", "kmph")
	# At the right: date, acceleration, pull, engine.
	for box: Array in [[664, 108], [778, 130], [914, 96]]: _box(on, Rect2(box[0], 9, box[1], 28))
	_text(on, "--.--.----", Vector2(718, 24), 20, DIM); _text(on, "Loco", Vector2(962, 24), 24, FIGURE, 600)
	_named(on, Rect2(664, 66, 148, 50), "Accel", "m/s\u00b2"); _named(on, Rect2(826, 66, 184, 50), "Reverser")
	_named(on, Rect2(664, 164, 112, 52), "TE", "kN"); _box(on, Rect2(PULL_FROM, 164, PULL_TO - PULL_FROM, 36))
	for kn: int in range(50, 551, 50):
		var x := PULL_FROM + (PULL_TO - PULL_FROM) * kn / PULL_TOP; on.draw_line(Vector2(x, 200), Vector2(x, 206), FRAME, 1.5)
		if kn % 100 == 50: _text(on, str(kn), Vector2(minf(x, 994), 218), 20, INK, 600)
	for cell: Array in [["Eng RPM", 664, 116], ["Throttle", 786, 104], ["Governor", 896, 114]]: _named(on, Rect2(cell[1], 270, cell[2], 52), cell[0])
	for x in [722, 953]: _text(on, "--", Vector2(x, 296), 32, DIM)
	# Small fields for states: none but the first is known.
	_net(on, FIELDS, [356, 404])
	_net(on, [14, 117, 215], [410, 474, 531, 588, 645, 702])
	_text(on, "VCD", Vector2(166, 423), 20, INK, 600); _text(on, "Count", Vector2(166, 443), 20, INK, 600); _text(on, "--", Vector2(166, 462), 20, DIM, 600)
	# The window of messages.
	_box(on, Rect2(222, 410, 788, 292)); on.draw_rect(Rect2(223, 411, 786, 30), TITLE); _text(on, "Crew message - Overview", Vector2(612, 427), 24, INK, 700)
	on.draw_rect(Rect2(223, 443, 734, 26), Color("e4e6ea"))
	for word: Array in [["Time in", 266], ["A", 439], ["C", 467], ["Code", 516], ["Message", 610]]: _text(on, word[0], Vector2(word[1], 457), 22, Color("16181c"), 600)
	_net(on, [962, 1010], [443, 530, 616, 702])
	_text(on, "\u2191", Vector2(986, 487), 26, INK); _text(on, "\u2193", Vector2(986, 573), 26, INK)
	# The names of the keys below.
	var cells: Array = range(11).map(func(i): return 14 + 99.6 * i)
	_net(on, cells, [712, 762])
	for i in 10:
		var words: PackedStringArray = FOOT[i].split("\n")
		for k in words.size(): _text(on, words[k], Vector2(cells[i] + 49.8, 738 + (k * 22 - 11 if words.size() > 1 else 0)), 23, INK, 700)

## A box with its name let into the upper edge, and the unit into the lower one: the frame stops well before them.
static func _named(on: Control, box: Rect2, above: String, below: String = "") -> void:
	_box(on, box)
	for row: Array in [[above, box.position.y, 22], [below, box.end.y, 19]]:
		if row[0] == "": continue
		var wide: float = Display.UI.font(600, 100, true).get_string_size(row[0], HORIZONTAL_ALIGNMENT_LEFT, -1, row[2]).x + 16.0
		on.draw_rect(Rect2(box.get_center().x - wide * .5, row[1] - 3, wide, 6), Color.BLACK); _text(on, row[0], Vector2(box.get_center().x, row[1]), row[2], INK, 600)

## Fields side by side, each line between two of them drawn once.
static func _net(on: Control, across: Array, down: Array) -> void:
	for x in across: on.draw_line(Vector2(x, down[0]), Vector2(x, down[-1]), FRAME, 1.5)
	for y in down: on.draw_line(Vector2(across[0], y), Vector2(across[-1], y), FRAME, 1.5)

static func _box(on: Control, box: Rect2) -> void: on.draw_rect(box, FRAME, false, 1.5)
static func _text(on: Control, text: String, at: Vector2, tall: int, colour: Color, weight: int = 500) -> void: Display._text(on, text, at, tall, colour, weight)
