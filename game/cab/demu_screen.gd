extends "res://game/cab/mu_screen.gd"
## The DEMU driver's left display on its page DEMU Summary Screen: laid out as on a running train
## (docs/cabs/demu.md, section 3), drawn anew. From the train: its number, the time, the speed and how fast
## it changes, the pull of each two-car unit, the reverser and the notch. Pressures and the engines are not
## simulated: "--". The small signs stay dark; no events are made up, their lines stay empty.
const BACK := Color("050607")
const LINE := Color("dfe4e2")
const WORDS := Color("f2f5f3")
const GOOD := Color("7ee23a")
const COLD := Color("62d4f2")
const DARK := Color("3a4140")
const KEY := Color("d9d2bf")
const INK := Color("171a1b")
const YELLOW := Color("f0d030")
const RED := Color("f04a2c")
const FROM := -122.0        # of the dial, for 0 and 120 km/h
const TO := 122.0
const TOP := 120.0
const KEYS := ["Lead", "Remote 1", "Remote 2", "", "DEMU\nStatus", "Eng.\nSTR/STP", "Driver\nField", "Settings", "Comm\nMsg", "Help", "Main\nMenu"]
const SIGNS := [["", "DCS\nKey", "EXC\nON", "", "EXC\nON", "", "GCS\nKey"], ["", "Eng\nON", "", "Eng\nON", "", "Eng\nON", "EXC\nON"], ["DFL", "", "", "", "", "", ""], ["DFR", "RUN", "BIVS", "RUN", "", "RUN", ""]]

var _was := -1.0
var _was_at := 0.0
var _gain := 0.0

func shown(v) -> Array:
	return _head(v) + [snappedf(v.speed_kmh, .1), _change(v), roundi(v.pull * 100.0), roundi(v.pull_kn / units(v)), units(v),
		"Forward" if v.reverser > .5 else ("Reverse" if v.reverser < -.5 else "Neutral"), roundi(v.notch)]

func _head(v) -> Array: return [v.service, int(v.clock) % 86400]

## Two-car units, each with its place in the three columns of the pull.
static func units(v) -> int: return clampi(ceili(v.cars / 2.0), 1, 3)

## km/h each minute, over the last second or more of the railway's clock.
func _change(v) -> float:
	var past: float = v.clock - _was_at
	if _was < 0.0 or past < 0.0 or past > 10.0: _gain = 0.0; _was = v.speed_kmh; _was_at = v.clock
	elif past >= 1.0: _gain = snappedf((v.speed_kmh - _was) / past * 60.0, .1); _was = v.speed_kmh; _was_at = v.clock
	return _gain

func paint(on: Control, now: Array) -> void:
	_page(on, now)
	for box: Array in [[4.0, 62.0, "BC"], [164.0, 62.0, "BP"], [4.0, 190.0, "MR"], [164.0, 190.0, "Spare"]]:
		_box(on, Rect2(box[0], box[1], 152, 106), box[2])
		_words(on, Rect2(box[0], box[1] + 14, 152, 76), NONE, 62, GOOD, 700)
		_words(on, Rect2(box[0], box[1] + 84, 144, 20), "kg/cm2", 13, WORDS, 500, HORIZONTAL_ALIGNMENT_RIGHT)
	_dial(on, now)
	_pulls(on, now)
	for box: Array in [[62.0, "Reverser", now[7], COLD, 34], [184.0, "NOTCH", "IDLE" if now[8] == 0 else str(now[8]), GOOD, 54 if now[8] == 0 else 72]]:
		_box(on, Rect2(876, box[0], 144, 100), box[1])
		_words(on, Rect2(878, box[0] + 10, 140, 86), box[2], box[4], box[3], 700)
	# Which power car is meant, and the signs of each: all dark.
	for i in 3:
		var field := Rect2(104 + i * 232, 304, 228, 28)
		on.draw_rect(field, LINE, false, 2.0)
		_words(on, field, "%s - %s" % [["L", "R1", "R2"][i], NONE], 19, WORDS, 700)
	for row in SIGNS.size():
		for i in 7: _words(on, Rect2(6 + 118 * i, 344 + 72 * row, 112, 66), SIGNS[row][i], 24, DARK, 700)
	_lines(on, now)

## The black page with its head line, the same on both displays.
func _page(on: Control, now: Array) -> void:
	on.draw_rect(Rect2(Vector2.ZERO, on.size), BACK)
	var clock: int = now[1]
	on.draw_rect(Rect2(1, 1, 1022, 32), LINE, false, 2.0)
	var x := 0.0
	for field: Array in [[150.0, str(now[0])], [116.0, NONE], [474.0, "DEMU Summary Screen"], [140.0, "--/--/--"], [144.0, "%02d:%02d:%02d" % [clock / 3600, clock / 60 % 60, clock % 60]]]:
		_words(on, Rect2(x, 0, field[0], 34), field[1], 22, WORDS, 700)
		x += field[0]
		if x < 1000.0: on.draw_line(Vector2(x, 4), Vector2(x, 30), LINE, 2.0)

## The empty lines for messages and the row of keys at the foot.
func _lines(on: Control, _now_shown: Array) -> void:
	on.draw_rect(Rect2(2, 648, 1020, 62), LINE, false, 4.0)
	on.draw_line(Vector2(84, 650), Vector2(84, 708), LINE, 3.0)
	on.draw_line(Vector2(4, 679), Vector2(84, 679), LINE, 3.0)
	for y: float in [651.0, 681.0]: _words(on, Rect2(8, y, 70, 26), NONE, 20, WORDS)
	var wide := 1024.0 / KEYS.size()
	for i in KEYS.size():
		var key := Rect2(i * wide + 1.0, 720, wide - 2.0, 47)
		on.draw_rect(key, KEY)
		on.draw_line(Vector2(key.position.x, key.end.y - 1), key.end - Vector2(0, 1), Color("8d8874"), 3.0)
		_words(on, key, KEYS[i], 17, INK, 700)

## A frame with its name in the upper line.
func _box(on: Control, box: Rect2, name_: String) -> void:
	on.draw_rect(box, LINE, false, 4.0)
	var wide := MenuTheme.figures(600).get_string_size(name_, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x + 14.0
	on.draw_rect(Rect2(box.get_center().x - wide * .5, box.position.y - 12, wide, 24), BACK)
	_words(on, Rect2(box.position.x, box.position.y - 14, box.size.x, 26), name_, 22, WORDS)

func _dial(on: Control, now: Array) -> void:
	var at := Vector2(478, 186)
	const R := 138.0
	var way := func(kmh: float) -> Vector2: return Vector2.UP.rotated(deg_to_rad(FROM + (TO - FROM) * kmh / TOP))
	var first := deg_to_rad(FROM - 90.0)
	var last := deg_to_rad(TO - 90.0)
	on.draw_arc(at, R, first, last, 72, LINE, 6.0, true)
	for i in 61:
		var kmh := i * 2.0
		var colour := LINE if kmh < 100.0 else (YELLOW if kmh < 110.0 else RED)
		var inner := R - (22.0 if i % 5 == 0 else 12.0)
		on.draw_line(at + way.call(kmh) * inner, at + way.call(kmh) * (R - 4.0), colour, 3.0 if i % 5 == 0 else 1.5, true)
	for kmh in range(0, 121, 20):
		var mark: Vector2 = at + way.call(kmh) * (R - 42.0)
		_words(on, Rect2(mark - Vector2(34, 14), Vector2(68, 28)), str(kmh), 24, WORDS if kmh < 100 else (YELLOW if kmh < 120 else RED), 700)
	_words(on, Rect2(at.x - 60, at.y - 66, 120, 26), "Speed", 22, WORDS, 700)
	_words(on, Rect2(at.x - 60, at.y - 44, 120, 20), "Kmph", 15, WORDS)
	_words(on, Rect2(at.x - 70, at.y + 26, 140, 40), "%.1f" % now[2], 36, GOOD, 700)
	on.draw_rect(Rect2(at.x - 58, at.y + 82, 116, 32), LINE, false, 3.0)
	on.draw_rect(Rect2(at.x - 44, at.y + 74, 88, 14), BACK)
	_words(on, Rect2(at.x - 58, at.y + 70, 116, 18), "kmph/min", 14, WORDS)
	_words(on, Rect2(at.x - 58, at.y + 86, 116, 28), "%.1f" % now[3], 24, GOOD, 700)
	var needle: Vector2 = way.call(minf(now[2], TOP + 2.0))
	var side := needle.orthogonal()
	on.draw_colored_polygon(PackedVector2Array([at + side * 5.0, at + needle * (R - 34.0), at - side * 5.0]), RED)
	on.draw_circle(at, 13.0, Color("8c9290"))

## The pull of the units, 0 to 160 kN, and what part of the greatest it is.
func _pulls(on: Control, now: Array) -> void:
	var box := Rect2(650, 46, 212, 26)
	on.draw_rect(box, LINE, false, 2.0)
	_words(on, box, "Tractive Effort  kN", 18, WORDS, 700)
	for i in 5: _words(on, Rect2(640, 230.0 - 34.0 * i - 14.0, 50, 28), str(i * 40), 20, WORDS, 600, HORIZONTAL_ALIGNMENT_RIGHT)
	for i in 3:
		var x := 716.0 + 54.0 * i
		_words(on, Rect2(x - 24, 74, 48, 22), ["L", "R1", "R2"][i], 19, WORDS, 700)
		var known: bool = i < now[6]
		if known: on.draw_rect(Rect2(x - 9, 230.0 - .85 * minf(now[5], 160.0), 18, .85 * minf(now[5], 160.0)), GOOD)
		for k in 9: on.draw_line(Vector2(x - 16, 230.0 - 17.0 * k), Vector2(x + 16, 230.0 - 17.0 * k), LINE, 3.0 if k % 2 == 0 else 1.5)
		var field := Rect2(x - 25, 246, 50, 28)
		on.draw_rect(field, DARK, false, 2.0)
		_words(on, field, "%d%%" % now[4] if known else NONE, 20, WORDS, 700)
