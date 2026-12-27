extends "res://game/cab/screen.gd"
## The train screen of the Vande Bharat (the maker calls it DDU), on its page Drive/Brake: the page of the
## driver's manual, figure 5.4, drawn anew (docs/cabs/vande-bharat.md, section 4). One upright bar for each
## motor car, two in a unit of four cars. The triangle is what the handle asks, the bar what the train gives:
## blue pulls, orange brakes, electric and air brake together, as the manual says.
## Shown from the train: its number, the time, the mode, the speed, the bars, Zero Force. Line voltage and
## current, both pressures and the vigilance count are not simulated: "--" and an empty bar. No events are
## made up: the two message lines stay empty.
const MenuTheme := preload("res://game/menu_theme.gd")
const BACK := Color.BLACK
const LINE := Color("dfe3e3")
const WORDS := Color("f4f6f6")
const KEY := Color("e8e2ac")
const KEY_WORDS := Color("15150c")
const PULL := Color("1c35ff")
const BRAKE := Color("ff8a00")
const ASKED := Color("67c4f2")
const COUNT := Color("17a02c")
const KEYS := ["EP Brake\nWSP Test", "EP Cock\nISO", "Door TL", "High\nVoltage", "PIS", "IDL\nStop", "ACU", "Train\nCFG", "Air\nSpring", "RAKE", "Loops"]
const NONE := "--"

func shown(v) -> Array:
	var braking: bool = v.brake_order > .001 or v.emergency > .5
	var asked: float = v.brake_order if braking else v.power_order
	var pulling: bool = not braking and v.power > .001
	var given: float = v.power if pulling else v.brake
	return [v.service, int(v.clock) % 86400, "Brake" if braking else ("Drive" if v.power_order > .001 else "Coast"), roundi(v.speed_kmh),
		roundi(clampf(asked, 0.0, 1.0) * 100.0), roundi(clampf(given, 0.0, 1.0) * 100.0), pulling,
		v.emergency > .5 or v.doors_closed < .5, maxi(1, roundi(v.cars / 4.0))]

func paint(on: Control, now: Array) -> void:
	on.draw_rect(Rect2(Vector2.ZERO, on.size), BACK)
	_head(on, now)
	_strip(on, now)
	_bars(on, now)
	# The place of the greatest speed; the signal that traction is locked out takes it.
	on.draw_line(Vector2(0, 676), Vector2(1024, 676), LINE, 3.0)
	on.draw_line(Vector2(0, 704), Vector2(1024, 704), Color(LINE, .45), 2.0)
	if now[7]:
		on.draw_rect(Rect2(796, 706, 226, 56), Color("ffff14"))
		_words(on, Rect2(796, 706, 226, 56), "Zero Force", 36, Color("20207a"), 700)

## A line, or two, of words in the middle of a box (or at its left).
func _words(on: Control, box: Rect2, words: String, size_: int, colour: Color, weight: int = 600, left: bool = false) -> void:
	var font := MenuTheme.figures(weight)
	var lines := words.split("\n")
	var high := size_ * 1.0
	var y := box.position.y + box.size.y * .5 - high * (lines.size() - 1) * .5 + size_ * .36
	for line in lines:
		on.draw_string(font, Vector2(box.position.x, y), line, HORIZONTAL_ALIGNMENT_LEFT if left else HORIZONTAL_ALIGNMENT_CENTER, box.size.x, size_, colour)
		y += high

func _box(on: Control, box: Rect2) -> void: on.draw_rect(box, LINE, false, 3.0)

func _head(on: Control, now: Array) -> void:
	var clock: int = now[1]
	var x := 2.0
	for field: Array in [[250.0, "Train: " + str(now[0])], [480.0, "Drive/Brake"], [136.0, "--/--/--"], [150.0, "%02d:%02d:%02d" % [clock / 3600, clock / 60 % 60, clock % 60]]]:
		var box := Rect2(x, 2, field[0], 42)
		_box(on, box)
		_words(on, box, field[1], 30, WORDS)
		x += field[0] + 1.0
	var wide := 1024.0 / KEYS.size()
	for i in KEYS.size():
		var key := Rect2(i * wide + 1.0, 48, wide - 3.0, 56)
		on.draw_rect(key, KEY)
		on.draw_line(key.position + Vector2(0, key.size.y), key.end, Color("8a8560"), 3.0)
		_words(on, key, KEYS[i], 19, KEY_WORDS, 700)

func _strip(on: Control, now: Array) -> void:
	_meter(on, Vector2(0, 114), "OHE Voltage", "Train", "KV", "30 KV")
	_meter(on, Vector2(0, 188), "", "MR", "Bar", "11 Bar")
	_meter(on, Vector2(330, 114), "OHE Current", "Train", "A", "600 A")
	_meter(on, Vector2(330, 188), "", "BP", "Bar", "6 Bar")
	_box(on, Rect2(2, 112, 326, 146)); _box(on, Rect2(330, 112, 326, 146))
	for field: Array in [[658.0, 104.0, "VCD Count", NONE, 54, COUNT], [764.0, 112.0, "Mode", now[2], 36, WORDS], [878.0, 144.0, "Speed (kmph)", str(now[3]), 78, WORDS]]:
		var box := Rect2(field[0], 112, field[1], 146)
		_box(on, box)
		_words(on, Rect2(field[0], 116, field[1], 28), field[2], 21, WORDS)
		_words(on, Rect2(field[0], 146, field[1], 106), field[3], field[4], field[5], 700)

## A lying bar with its ends in figures. What it measures is not simulated, so it is empty.
func _meter(on: Control, at: Vector2, title: String, name_: String, unit: String, most: String) -> void:
	if title != "": _words(on, Rect2(at.x + 10, at.y, 150, 26), title, 21, WORDS, 600, true)
	var y := at.y + (28 if title != "" else 20)
	_words(on, Rect2(at.x + 10, y, 140, 26), "%s %s %s" % [name_, NONE, unit], 23, WORDS, 600, true)
	var bar := Rect2(at.x + 150, y + 2, 166, 18)
	on.draw_rect(bar, LINE, false, 2.0)
	for i in 7: on.draw_line(Vector2(bar.position.x + bar.size.x * i / 6.0, bar.end.y + 3), Vector2(bar.position.x + bar.size.x * i / 6.0, bar.end.y + 9), LINE, 2.0)
	var line := Rect2(bar.position.x, at.y + 2 if title != "" else bar.end.y + 7, bar.size.x, 20)
	var font := MenuTheme.figures(600)
	on.draw_string(font, Vector2(line.position.x, line.position.y + 17), "0", HORIZONTAL_ALIGNMENT_LEFT, -1, 19, WORDS)
	on.draw_string(font, Vector2(line.position.x, line.position.y + 17), most, HORIZONTAL_ALIGNMENT_RIGHT, line.size.x, 19, WORDS)

func _bars(on: Control, now: Array) -> void:
	const TOP := 316.0
	const FOOT := 570.0
	for i in 11:
		var y := lerpf(FOOT, TOP, i / 10.0)
		on.draw_line(Vector2(66, y), Vector2(98, y), LINE, 2.0)
		_words(on, Rect2(4, y - 12, 56, 24), str(i * 10), 23, WORDS)
	var units: int = now[8]
	var room := 910.0 / units
	var step := minf(room * .5, 150.0)
	for unit in units:
		var middle := 112.0 + room * (unit + .5)
		_words(on, Rect2(middle - 80, 264, 160, 34), "Unit-%d" % (unit + 1), 26, WORDS)
		for k in 2:
			var x := middle + (k - .5) * step
			var bar := Rect2(x - 15, TOP, 30, FOOT - TOP)
			var share: float = now[5] / 100.0
			if share > 0.0: on.draw_rect(Rect2(bar.position.x, lerpf(FOOT, TOP, share), 30, (FOOT - TOP) * share), PULL if now[6] else BRAKE)
			on.draw_rect(bar, LINE, false, 2.5)
			for i in 11:
				var tick := lerpf(FOOT, TOP, i / 10.0)
				on.draw_line(Vector2(x + 20, tick), Vector2(x + (32 if i % 2 == 0 else 27), tick), LINE, 2.0)
			on.draw_line(Vector2(x + 20, TOP), Vector2(x + 20, FOOT), LINE, 2.0)
			var y := lerpf(FOOT, TOP, now[4] / 100.0)
			on.draw_colored_polygon(PackedVector2Array([Vector2(x - 38, y - 13), Vector2(x - 17, y), Vector2(x - 38, y + 13)]), ASKED)
			var figure := Rect2(x - 33, 582, 66, 42)
			on.draw_rect(figure, LINE, false, 3.0)
			_words(on, figure, str(now[5]), 32, WORDS)
			_words(on, Rect2(x - 45, 630, 90, 34), "MC%d" % (k + 1), 25, WORDS)
