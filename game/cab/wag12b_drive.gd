extends "res://game/cab/mu_screen.gd"
## The WAG-12B driver's left display: speed, pull and what the driver has set. How the real one is laid out is not
## known (docs/cabs/wag12b.md): this is gj94's own drawing. Pressures are not in the game: "--".
const BACK := Color("0a1016")
const PANEL := Color("131c25")
const EDGE := Color("2c3b48")
const WORDS := Color("c9d4dc")
const SOFT := Color("7d8d99")
const WHITE := Color("f3f7f9")
const GREEN := Color("38d06a")
const AMBER := Color("f2ac2c")
const RED := Color("f2452e")
const BLUE := Color("4aa8f0")
const AT := Vector2(376, 372)
const R := 286.0
const FROM := -130.0       # degrees from the top, for 0
const TO := 130.0          # and for TOP km/h
const TOP := 140.0
const LIMIT := 120.0       # the locomotive's own greatest speed

func shown(v) -> Array:
	return [v.service, int(v.clock) % 86400, snappedf(v.speed_kmh, .2), roundi(v.pull * 100.0), roundi(v.pull_kn), roundi(v.power_order * 100.0), roundi(v.brake * 100.0),
		v.emergency > .5, roundi(v.reverser), roundi(v.headlight), v.panto > .5]

static func _way(kmh: float) -> Vector2: return Vector2.UP.rotated(deg_to_rad(FROM + (TO - FROM) * clampf(kmh, 0.0, TOP) / TOP))

func paint(on: Control, now: Array) -> void:
	on.draw_rect(Rect2(Vector2.ZERO, on.size), BACK)
	var clock: int = now[1]
	on.draw_rect(Rect2(0, 0, 1024, 46), PANEL)
	_words(on, Rect2(20, 0, 300, 46), "DRIVING", 24, WORDS, 700, HORIZONTAL_ALIGNMENT_LEFT)
	_words(on, Rect2(360, 0, 304, 46), "TRAIN  " + str(now[0]), 24, WHITE, 600)
	_words(on, Rect2(700, 0, 304, 46), "%02d:%02d:%02d" % [clock / 3600, clock / 60 % 60, clock % 60], 26, WHITE, 600, HORIZONTAL_ALIGNMENT_RIGHT)
	_dial(on, now[2])
	# Pull: what is given, and the mark of what is asked for.
	var box := Rect2(752, 66, 250, 440)
	_panel(on, box, "TRACTION")
	var foot := 470.0; var tall := 330.0
	var bar := Rect2(850, foot - tall, 62, tall)
	on.draw_rect(bar, Color("0d141b")); on.draw_rect(bar, EDGE, false, 2.0)
	on.draw_rect(Rect2(bar.position.x + 3, foot - tall * now[3] / 100.0, bar.size.x - 6, tall * now[3] / 100.0), GREEN)
	for i in 11:
		var y := foot - tall * i / 10.0
		on.draw_line(Vector2(836 if i % 5 == 0 else 842, y), Vector2(849, y), WORDS if i % 5 == 0 else SOFT, 2.0)
		if i % 5 == 0: _words(on, Rect2(766, y - 14, 64, 28), str(i * 10), 21, WORDS, 600, HORIZONTAL_ALIGNMENT_RIGHT)
	var asked: float = foot - tall * now[5] / 100.0
	on.draw_colored_polygon(PackedVector2Array([Vector2(914, asked), Vector2(934, asked - 11), Vector2(934, asked + 11)]), BLUE)
	_words(on, Rect2(934, asked - 14, 60, 28), "%d%%" % now[5], 19, BLUE, 600)
	_words(on, Rect2(752, 474, 250, 30), "%d kN" % now[4], 24, GREEN, 700)
	# Brake.
	box = Rect2(752, 518, 250, 116)
	_panel(on, box, "BRAKE")
	on.draw_rect(Rect2(768, 562, 218, 22), Color("0d141b")); on.draw_rect(Rect2(768, 562, 218, 22), EDGE, false, 2.0)
	on.draw_rect(Rect2(771, 565, 212.0 * now[6] / 100.0, 16), RED if now[7] else AMBER)
	_words(on, Rect2(752, 594, 250, 32), "EMERGENCY" if now[7] else ("APPLIED" if now[6] > 1 else "RELEASED"), 24, RED if now[7] else (AMBER if now[6] > 1 else GREEN), 700)
	# The foot: direction, lamps, pantographs; pressures.
	var x := 20.0
	for cell: Array in [["DIRECTION", ["REVERSE", "NEUTRAL", "FORWARD"][now[8] + 1], GREEN if now[8] != 0 else SOFT], ["HEAD LAMP", ["OFF", "DIM", "FULL"][clampi(now[9], 0, 2)], WHITE if now[9] > 0 else SOFT],
			["PANTOGRAPH", "RAISED" if now[10] else "LOWERED", GREEN if now[10] else SOFT], ["BP kg/cm²", NONE, SOFT], ["BC kg/cm²", NONE, SOFT], ["MR kg/cm²", NONE, SOFT]]:
		var wide := 184.0 if x < 550.0 else 142.0
		on.draw_rect(Rect2(x, 652, wide - 8.0, 98), PANEL); on.draw_rect(Rect2(x, 652, wide - 8.0, 98), EDGE, false, 2.0)
		_words(on, Rect2(x, 658, wide - 8.0, 28), cell[0], 18, SOFT, 600); _words(on, Rect2(x, 692, wide - 8.0, 48), cell[1], 27, cell[2], 700)
		x += wide

func _panel(on: Control, box: Rect2, name_: String) -> void:
	on.draw_rect(box, PANEL); on.draw_rect(box, EDGE, false, 2.0)
	_words(on, Rect2(box.position.x, box.position.y + 6, box.size.x, 30), name_, 21, SOFT, 700)

func _dial(on: Control, kmh: float) -> void:
	on.draw_circle(AT, R + 14.0, PANEL, true, -1.0, true); on.draw_arc(AT, R + 14.0, 0, TAU, 128, EDGE, 3.0, true)
	on.draw_arc(AT, R - 2.0, deg_to_rad(FROM - 90.0), deg_to_rad(FROM - 90.0 + (TO - FROM) * LIMIT / TOP), 96, SOFT, 5.0, true)
	on.draw_arc(AT, R - 2.0, deg_to_rad(FROM - 90.0 + (TO - FROM) * LIMIT / TOP), deg_to_rad(TO - 90.0), 32, RED, 9.0, true)
	for i in 71:
		var at := i * 2.0; var big := i % 10 == 0; var mid := i % 5 == 0
		on.draw_line(AT + _way(at) * (R - (34.0 if big else (24.0 if mid else 14.0))), AT + _way(at) * (R - 5.0), RED if at > LIMIT else WORDS, 5.0 if big else (3.0 if mid else 1.6), true)
		if big: _words(on, Rect2(AT + _way(at) * (R - 66.0) - Vector2(44, 20), Vector2(88, 40)), str(roundi(at)), 33, RED if at > LIMIT else WHITE, 700)
	var way := _way(kmh); var side := way.orthogonal()
	on.draw_colored_polygon(PackedVector2Array([AT + side * 8.0 - way * 30.0, AT + side * 7.0 + way * (R - 90.0), AT + way * (R - 40.0), AT - side * 7.0 + way * (R - 90.0), AT - side * 8.0 - way * 30.0]), AMBER if kmh <= LIMIT + .5 else RED)
	on.draw_circle(AT, 74.0, BACK, true, -1.0, true); on.draw_arc(AT, 74.0, 0, TAU, 72, EDGE, 3.0, true)
	_words(on, Rect2(AT.x - 74, AT.y - 40, 148, 62), str(roundi(kmh)), 62, WHITE if kmh <= LIMIT + .5 else RED, 700)
	_words(on, Rect2(AT.x - 74, AT.y + 22, 148, 28), "km/h", 21, SOFT, 600)
