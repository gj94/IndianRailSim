extends "res://game/cab/wag12b_drive.gd"
## The WAG-12B driver's right display: the locomotive with its two sections, this cab's own first. The pull is shared equally between them, as
## the game has one for the whole locomotive. What the game does not have is "--", and no fault is made up.
const NAMES := ["LEADING SECTION", "TRAILING SECTION"]     # this cab's own at the left

func shown(v) -> Array:
	return [v.service, int(v.clock) % 86400 / 60, roundi(v.pull * 100.0), roundi(v.pull_kn), roundi(v.panto), roundi(v.brake * 100.0), v.emergency > .5, roundi(v.reverser)]

func paint(on: Control, now: Array) -> void:
	on.draw_rect(Rect2(Vector2.ZERO, on.size), BACK)
	on.draw_rect(Rect2(0, 0, 1024, 46), PANEL)
	_words(on, Rect2(20, 0, 400, 46), "LOCOMOTIVE  60027", 24, WORDS, 700, HORIZONTAL_ALIGNMENT_LEFT)
	_words(on, Rect2(700, 0, 304, 46), "%02d:%02d" % [now[1] / 60, now[1] % 60], 26, WHITE, 600, HORIZONTAL_ALIGNMENT_RIGHT)
	# Both sections from the side, under the wire.
	on.draw_rect(Rect2(20, 62, 984, 262), PANEL); on.draw_rect(Rect2(20, 62, 984, 262), EDGE, false, 2.0)
	on.draw_line(Vector2(40, 104), Vector2(984, 104), GREEN if now[4] > 0 else SOFT, 4.0)
	_words(on, Rect2(40, 72, 300, 28), "25 kV", 19, SOFT, 600, HORIZONTAL_ALIGNMENT_LEFT)
	_words(on, Rect2(684, 72, 300, 28), "PANTOGRAPHS UP  %d OF 2" % now[4], 19, GREEN if now[4] > 0 else SOFT, 600, HORIZONTAL_ALIGNMENT_RIGHT)
	for i in 2:
		var way := 1.0 if i == 0 else -1.0
		var to := func(x: float, y: float) -> Vector2: return Vector2(512.0 - way * x, y)
		var body := PackedVector2Array([to.call(8, 178), to.call(420, 178), to.call(446, 196), to.call(456, 258), to.call(8, 258)])
		on.draw_colored_polygon(body, Color("1e4f86")); body.append(body[0]); on.draw_polyline(body, WORDS, 2.5, true)
		on.draw_colored_polygon(PackedVector2Array([to.call(410, 188), to.call(436, 200), to.call(442, 220), to.call(410, 220)]), BACK)
		for k in 2:
			for x: float in [92.0, 142.0]: on.draw_circle(to.call(x + 224.0 * k, 270), 17.0, SOFT, false, 5.0, true)
		# With one up it is the trailing section's (game/ported_train_view.gd raises that one).
		var up: bool = now[4] > 1 or (now[4] == 1 and i == 1)
		var top := 106.0 if up else 160.0
		on.draw_polyline(PackedVector2Array([to.call(170, 176), to.call(226, lerpf(176.0, top, .5)), to.call(176, top)]), GREEN if up else SOFT, 4.0, true)
		on.draw_line(to.call(146, top), to.call(206, top), GREEN if up else SOFT, 5.0)
		_words(on, Rect2(to.call(232, 0).x - 100, 226, 200, 26), NAMES[i], 19, WHITE, 700)
		_words(on, Rect2(to.call(232, 0).x - 120, 292, 240, 26), "%d kN" % roundi(now[3] * .5), 21, GREEN if now[3] > 0 else SOFT, 700)
	# What each section reports.
	for i in 2:
		var x := 20.0 + 498.0 * i
		_panel(on, Rect2(x, 338, 486, 300), NAMES[i])
		var y := 378.0
		for row: Array in [["TRACTION", "%d %%" % now[2], GREEN if now[2] > 0 else WORDS], ["MAIN BREAKER", NONE, SOFT], ["LINE VOLTAGE   kV", NONE, SOFT], ["LINE CURRENT   A", NONE, SOFT], ["TRANSFORMER OIL   °C", NONE, SOFT], ["BATTERY   V", NONE, SOFT]]:
			on.draw_line(Vector2(x + 14, y + 40), Vector2(x + 472, y + 40), EDGE, 1.5)
			_words(on, Rect2(x + 20, y, 320, 40), row[0], 21, WORDS, 600, HORIZONTAL_ALIGNMENT_LEFT); _words(on, Rect2(x + 330, y, 136, 40), row[1], 24, row[2], 700, HORIZONTAL_ALIGNMENT_RIGHT)
			y += 42.0
	on.draw_rect(Rect2(20, 652, 984, 98), PANEL); on.draw_rect(Rect2(20, 652, 984, 98), EDGE, false, 2.0)
	_words(on, Rect2(40, 658, 300, 28), "MESSAGES", 18, SOFT, 600, HORIZONTAL_ALIGNMENT_LEFT)
	_words(on, Rect2(40, 692, 944, 44), "EMERGENCY BRAKE APPLIED" if now[6] else NONE, 26, RED if now[6] else SOFT, 700, HORIZONTAL_ALIGNMENT_LEFT)
