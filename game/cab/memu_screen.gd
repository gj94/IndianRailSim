extends "res://game/cab/mu_screen.gd"
## The driver's display of the three-phase MEMU on its main page, RAKE INFORMATION: laid out as on a running
## train (docs/cabs/memu.md, section 4), drawn anew. From the train: its number, the time, the mode, the speed,
## the pantographs' and the brake's signs. Line voltage and current are not simulated: "--" and an empty bar.
## The other signs show a train in order, as they do in normal running; no events are made up, their lines stay empty.
const BACK := Color.BLACK
const LINE := Color("e4e8e8")
const WORDS := Color("f6f8f8")
const KEY := Color("eceeea")
const INK := Color("101214")
const FIELD := Color("23282b")
const GOOD := Color("8fd0f0")        # in order
const IDLE := Color("eef1f1")
const SPARE := Color("4b5256")
const APPLIED := Color("e79aa8")     # a brake that is on
const OWN := Color("2f7be0")
const EVENT := Color("cfe8c4")
const VMAX := 110                    # the train's own greatest speed (sim/stock/ported_stock.gd)
const KEYS := ["Drive/\nBrake", "Air\nSpring", "Enrgy\nOver", "Brake", "Login", "Events", "Drv\nMsgs", "Maint.\nMode", "Legends", "*"]
const SIGNS := ["Cab", "*panto", "VCB", "Em\nOff", "*coach", "Loop", "*bell", "*gauge", "LCM", "ACM", "M", "MCCR", "", "*lamp", "*fan", "BMC", "TCMS", "PIS", "SIRS", "SPARE", "*brake", "*brake", "*gauge", "SPARE"]

func shown(v) -> Array:
	var braking: bool = v.brake_order > .001 or v.emergency > .5
	return [v.service, int(v.clock) % 86400, "Brake" if braking else ("Drive" if v.power_order > .001 else "Coast"), roundi(v.speed_kmh),
		maxi(1, roundi(v.cars / 4.0)), v.panto >= 1.0, v.holding > .5, v.grip > .5]

func paint(on: Control, now: Array) -> void:
	on.draw_rect(Rect2(Vector2.ZERO, on.size), BACK)
	var clock: int = now[1]
	var x := 0.0
	for field: Array in [[250.0, "Train: " + str(now[0])], [470.0, "RAKE INFORMATION"], [146.0, "--/--/--"], [158.0, "%02d:%02d:%02d" % [clock / 3600, clock / 60 % 60, clock % 60]]]:
		_words(on, Rect2(x, 0, field[0], 38), field[1], 27, WORDS)
		x += field[0]
		if x < 1000.0: on.draw_line(Vector2(x, 5), Vector2(x, 33), LINE, 2.0)
	on.draw_line(Vector2(0, 39), Vector2(1024, 39), LINE, 2.0)
	var wide := 1024.0 / KEYS.size()
	for i in KEYS.size():
		var key := Rect2(i * wide + 2.0, 45, wide - 4.0, 60)
		on.draw_rect(key, KEY)
		on.draw_line(Vector2(key.position.x, key.end.y), key.end, Color("8b8f8c"), 3.0)
		if KEYS[i] == "*": _sun(on, key.get_center() + Vector2(0, -7))
		else: _words(on, key, KEYS[i], 22, INK, 700)
	_meter(on, Rect2(4, 114, 312, 122), "OHE Voltage", "KV", "0.0", "30 KV")
	_meter(on, Rect2(320, 114, 312, 122), "OHE Current", "A", "0", "500 A")
	for field: Array in [[636.0, 176.0, "Mode", now[2], 44], [816.0, 204.0, "Speed (Kmph)", str(now[3]), 82]]:
		var box := Rect2(field[0], 114, field[1], 122)
		on.draw_rect(box, LINE, false, 3.0)
		_words(on, Rect2(box.position.x, 117, box.size.x, 28), field[2], 22, WORDS)
		_words(on, Rect2(box.position.x, 144, box.size.x, 90), field[3], field[4], WORDS, 700)
	_units(on, now)
	# The lines of events, and the greatest speed.
	on.draw_rect(Rect2(0, 672, 1024, 44), EVENT)
	for mark: Array in [[956.0, 1.0], [996.0, -1.0]]:
		on.draw_colored_polygon(PackedVector2Array([Vector2(mark[0] - 11, 694 - 7 * mark[1]), Vector2(mark[0] + 11, 694 - 7 * mark[1]), Vector2(mark[0], 694 + 9 * mark[1])]), INK)
	# (The greatest speed comes up when the grip is turned.)
	_words(on, Rect2(790, 720, 226, 46), "Vmax : %d" % VMAX if now[7] else "Zero Force", 32, WORDS, 700)

func _sun(on: Control, at: Vector2) -> void:
	on.draw_circle(at, 8.0, INK)
	for i in 8:
		var way := Vector2.from_angle(TAU * i / 8.0)
		on.draw_line(at + way * 11.0, at + way * 16.0, INK, 2.5)
	on.draw_rect(Rect2(at.x - 30, at.y + 22, 60, 8), INK, false, 2.0)
	on.draw_rect(Rect2(at.x - 30, at.y + 22, 40, 8), INK)

## A value the game does not have, and its empty bar.
func _meter(on: Control, box: Rect2, title: String, unit: String, least: String, most: String) -> void:
	on.draw_rect(box, LINE, false, 3.0)
	_words(on, Rect2(box.position, Vector2(box.size.x, 34)), title, 22, WORDS)
	_words(on, Rect2(box.position + Vector2(0, 32), Vector2(box.size.x, 34)), "Train  %s %s" % [NONE, unit], 28, WORDS, 700)
	var bar := Rect2(box.position + Vector2(14, 70), Vector2(box.size.x - 28, 20))
	on.draw_rect(bar, LINE, false, 2.0)
	for i in range(1, 6): on.draw_line(Vector2(bar.position.x + bar.size.x * i / 6.0, bar.end.y), Vector2(bar.position.x + bar.size.x * i / 6.0, bar.end.y - 6), LINE, 2.0)
	var foot := Rect2(bar.position.x, bar.end.y + 1, bar.size.x, 26)
	_words(on, foot, least, 19, WORDS, 600, HORIZONTAL_ALIGNMENT_LEFT)
	_words(on, foot, most, 19, WORDS, 600, HORIZONTAL_ALIGNMENT_RIGHT)

func _units(on: Control, now: Array) -> void:
	on.draw_rect(Rect2(0, 244, 1024, 420), FIELD)
	var units: int = now[4]
	var wide := minf(320.0, 1000.0 / units - 12.0)
	for unit in units:
		var box := Rect2(512.0 - (wide + 40.0) * units * .5 + (wide + 40.0) * unit + 20.0, 252, wide, 404)
		on.draw_rect(box, OWN if unit == 0 else LINE, false, 4.0 if unit == 0 else 2.0)
		_words(on, Rect2(box.position, Vector2(wide, 34)), "UNIT%d" % (unit + 1), 26, WORDS, 700)
		for i in SIGNS.size():
			var cell := Vector2((wide - 12.0) / 4.0, 60.0)
			var at := Rect2(box.position + Vector2(8 + cell.x * (i % 4), 38 + cell.y * (i / 4)), cell - Vector2(5, 5))
			_sign(on, at, SIGNS[i], i, unit, now)

func _sign(on: Control, box: Rect2, name_: String, i: int, unit: int, now: Array) -> void:
	if name_ == "": return
	var colour := GOOD
	if name_ == "SPARE": colour = SPARE
	elif i == 0: colour = GOOD if unit == 0 else IDLE               # the cab in use is in this unit
	elif i == 1: colour = GOOD if now[5] else IDLE
	elif name_ == "*lamp" or i in [3, 6]: colour = IDLE
	elif name_ == "*brake": colour = APPLIED if now[6] else IDLE
	on.draw_rect(box, colour)
	var c := box.get_center()
	match name_:
		"*panto":
			on.draw_polyline(PackedVector2Array([c + Vector2(-8, 18), c + Vector2(12, 4), c + Vector2(-6, -12)]), INK, 3.0)
			on.draw_line(c + Vector2(-20, -14), c + Vector2(12, -14), INK, 4.0)
		"*coach":
			on.draw_rect(Rect2(c + Vector2(-26, -12), Vector2(52, 20)), INK, false, 3.0)
			for k in 3: on.draw_rect(Rect2(c + Vector2(-20 + 15 * k, -7), Vector2(9, 7)), INK)
			for k in [-15, 15]: on.draw_circle(c + Vector2(k, 13), 5.0, INK)
		"*bell":
			on.draw_circle(c + Vector2(0, -3), 11.0, INK); on.draw_rect(Rect2(c + Vector2(-11, -3), Vector2(22, 11)), INK); on.draw_rect(Rect2(c + Vector2(-16, 8), Vector2(32, 4)), INK); on.draw_circle(c + Vector2(0, 15), 4.0, INK)
		"*gauge":
			on.draw_arc(c, 17.0, 0, TAU, 28, INK, 3.0, true); on.draw_line(c, c + Vector2(8, -10), INK, 3.0); on.draw_circle(c, 3.0, INK)
		"*lamp":
			on.draw_circle(c + Vector2(0, -5), 11.0, INK); on.draw_circle(c + Vector2(0, -5), 8.0, colour); on.draw_rect(Rect2(c + Vector2(-5, 7), Vector2(10, 9)), INK)
		"*fan":
			for k in 3:
				var way := Vector2.from_angle(TAU * k / 3.0 - .5)
				on.draw_colored_polygon(PackedVector2Array([c, c + way.rotated(-.5) * 17.0, c + way * 20.0, c + way.rotated(.45) * 17.0]), INK)
			on.draw_circle(c, 5.0, INK)
		"*brake":
			on.draw_circle(c, 14.0, INK); on.draw_circle(c, 10.0, colour)
			for side: float in [PI, 0.0]: on.draw_arc(c, 20.0, side - .8, side + .8, 12, INK, 3.5, true)
		_:
			_words(on, box, name_, 21 if name_.length() < 5 else 17, INK if name_ != "SPARE" else Color("a7adaf"), 700)
