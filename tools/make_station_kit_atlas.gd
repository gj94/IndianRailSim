extends SceneTree
## Draws the platform kit's shared picture from tools/station_kit_atlas.json (made by tools/blender/station_kit_atlas.py)
## into assets/textures/station_kit.png. Everything is drawn here: no photograph, no company's mark.
## Windowed (Malayalam and Tamil need the text server's shaping, and it renders):
##   <godot> --path . --script res://tools/make_station_kit_atlas.gd      then --headless --import
const OUT := "res://assets/textures/station_kit.png"
const SIZE := 2048
const HIGH := 4096

class Board extends Control:
	var cells: Dictionary
	var font: Font
	var r := RandomNumberGenerator.new()
	func c(hex: String) -> Color: return Color(hex)
	func text(t: String, box: Rect2, size: float, col: Color, bold := true) -> void:
		var f := font
		var px := int(size)
		while px > 6 and f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > box.size.x: px -= 1
		var w := f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
		var y := box.position.y + box.size.y * .5 + (f.get_ascent(px) - f.get_descent(px)) * .5
		draw_string(f, Vector2(box.position.x + (box.size.x - w) * .5, y), t, HORIZONTAL_ALIGNMENT_LEFT, -1, px, col)
	func speckle(q: Rect2, n: int, col: Color, spread: float, a := .5, big := 3.0) -> void:
		for i in n:
			var p := q.position + Vector2(r.randf() * q.size.x, r.randf() * q.size.y)
			var k := col.lightened(r.randf() * spread) if r.randf() < .5 else col.darkened(r.randf() * spread)
			k.a = a
			var s := Vector2(r.randf_range(1, big), r.randf_range(1, big))
			draw_rect(Rect2(p, s).intersection(q), k)
	func rows(q: Rect2, step: float, col: Color, thick := 1.0, least := .5) -> void:
		var y := q.position.y
		while y < q.end.y - thick:
			draw_rect(Rect2(q.position.x, y, q.size.x * r.randf_range(least, 1), thick), col); y += step
	func grime(q: Rect2, a: float) -> void:
		for i in int(q.size.x / 6):
			var x := q.position.x + r.randf() * q.size.x
			draw_rect(Rect2(x, q.position.y, 2, q.size.y * r.randf_range(.1, .8)).intersection(q), Color(.12, .10, .06, a * r.randf()))
		speckle(q, int(q.get_area() / 160), Color(.25, .20, .12), .4, a)
	func _draw() -> void:
		draw_rect(Rect2(0, 0, 2048, 4096), Color(.5, .5, .5))
		for name: String in cells:
			var d: Dictionary = cells[name]
			var q := Rect2(d.r[0], d.r[1], d.r[2], d.r[3])
			r.seed = hash(name)
			if d.has("top"): sign_board(q, d); continue
			if not d.has("proc"): draw_rect(q, c(d.bg)); continue
			call(d.proc, q, d)
	func sign_board(q: Rect2, d: Dictionary) -> void:
		draw_rect(q, c(d.bg))
		speckle(q, int(q.get_area() / 90), c(d.bg), .12, .35, 5)
		draw_rect(q.grow(-4), c(d.border), false, 3)
		var b := q.grow(-9)
		text(d.top, Rect2(b.position + Vector2(8, 0), Vector2(b.size.x - 16, b.size.y * .56)), b.size.y * .50, c(d.fg))
		text(d.low, Rect2(b.position + Vector2(8, b.size.y * .58), Vector2(b.size.x - 16, b.size.y * .42)), b.size.y * .36, c(d.fg))
		grime(q, .10)
	func perf(q: Rect2, _d) -> void:
		draw_rect(q, Color(.80, .81, .82))
		for y in 14: for x in 14: draw_circle(q.position + Vector2(4 + x * 8, 4 + y * 8), 2.1, Color(.16, .17, .18))
	func weave(q: Rect2, _d) -> void:
		draw_rect(q, Color(.86, .85, .80))
		for i in 32:
			draw_rect(Rect2(q.position.x + i * 4, q.position.y, 1, q.size.y), Color(.62, .61, .56, .6)); draw_rect(Rect2(q.position.x, q.position.y + i * 4, q.size.x, 1), Color(.70, .69, .64, .6))
		draw_rect(Rect2(q.position + Vector2(18, 34), Vector2(92, 8)), Color(.75, .15, .12)); draw_rect(Rect2(q.position + Vector2(18, 86), Vector2(92, 8)), Color(.12, .35, .62))
		draw_circle(q.get_center(), 17, Color(.12, .45, .25, .8)); grime(q, .25)
	func jute(q: Rect2, _d) -> void:
		draw_rect(q, Color(.62, .50, .34))
		for i in 26:
			for j in 26: draw_rect(Rect2(q.position + Vector2(i * 5, j * 5), Vector2(4, 2) if (i + j) % 2 else Vector2(2, 4)).intersection(q), Color(.50, .39, .25).lightened(r.randf() * .25))
		grime(q, .2)
	func plank(q: Rect2, _d) -> void:
		for i in 4:
			var b := Rect2(q.position + Vector2(0, i * 32), Vector2(q.size.x, 31))
			draw_rect(q, Color(.20, .14, .09)) if i == 0 else null
			var k := Color(.50, .36, .22).darkened(r.randf() * .25); draw_rect(b, k)
			for n in 18: draw_rect(Rect2(b.position + Vector2(r.randf() * 90, r.randf() * 30), Vector2(r.randf_range(12, 60), 1)).intersection(b), k.darkened(.3 * r.randf()))
	func terrazzo(q: Rect2, _d) -> void:
		draw_rect(q, Color(.78, .74, .68)); speckle(q, 900, Color(.45, .38, .32), .6, .9, 4)
	func tiles(q: Rect2, _d) -> void:
		draw_rect(q, Color(.62, .66, .66))
		for y in 4: for x in 4: draw_rect(Rect2(q.position + Vector2(x * 32 + 1, y * 32 + 1), Vector2(30, 30)), Color(.90, .93, .93).darkened(r.randf() * .07))
		grime(q, .12)
	func brick(q: Rect2, _d) -> void:
		draw_rect(q, Color(.55, .50, .44))
		for y in 8: for x in 9:
			draw_rect(Rect2(q.position + Vector2(x * 32 - (16 if y % 2 else 0), y * 16 + 1), Vector2(30, 14)).intersection(q), Color(.62, .27, .18).lightened(r.randf() * .16).darkened(r.randf() * .2))
		grime(q, .2)
	func soil(q: Rect2, _d) -> void:
		draw_rect(q, Color(.30, .19, .12)); speckle(q, 1500, Color(.34, .22, .14), .5, .8, 5)
	func rust(q: Rect2, _d) -> void:
		draw_rect(q, Color(.36, .22, .15)); speckle(q, 900, Color(.42, .22, .12), .5, .5, 9); speckle(q, 500, Color(.20, .15, .13), .3, .6, 6)
	func mesh(q: Rect2, _d) -> void:
		draw_rect(q, Color(.08, .09, .10))
		for i in range(-8, 9):
			draw_line(q.position + Vector2(maxf(0, i * 16), maxf(0, -i * 16)), q.position + Vector2(minf(128, 128 + i * 16), minf(128, 128 - i * 16)), Color(.72, .74, .74), 2.2)
			draw_line(q.position + Vector2(minf(128, i * 16 + 128), maxf(0, i * 16)), q.position + Vector2(maxf(0, i * 16), minf(128, i * 16 + 128)), Color(.66, .68, .68), 2.2)
	func dial(q: Rect2, _d) -> void:
		draw_rect(q, Color(.72, .10, .08)); draw_circle(q.get_center(), 58, Color(.85, .70, .25)); draw_circle(q.get_center(), 53, Color(.95, .94, .88))
		for i in 48:
			var a := TAU * i / 48.0; var o := Vector2.from_angle(a)
			draw_line(q.get_center() + o * (42 if i % 4 else 36), q.get_center() + o * 50, Color(.05, .05, .05), 1.6)
		draw_line(q.get_center(), q.get_center() + Vector2(-.5, -.8) * 44, Color(.75, .05, .05), 3); draw_circle(q.get_center(), 5, Color(.1, .1, .1))
	func louvre(q: Rect2, _d) -> void:
		draw_rect(q, Color(.70, .72, .73))
		for i in 14: draw_rect(Rect2(q.position + Vector2(14, 14 + i * 7.4), Vector2(100, 3)), Color(.22, .24, .25))
	func news(q: Rect2, _d) -> void:
		draw_rect(q, Color(.88, .87, .82)); draw_rect(Rect2(q.position + Vector2(5, 5), Vector2(86, 14)), [Color(.7, .1, .1), Color(.1, .2, .5), Color(.1, .1, .1)][r.randi() % 3])
		draw_rect(Rect2(q.position + Vector2(6, 26), Vector2(48, 34)), Color(.35, .38, .42)); draw_rect(Rect2(q.position + Vector2(10, 40), Vector2(20, 20)), Color(.60, .48, .40))
		rows(Rect2(q.position + Vector2(58, 26), Vector2(32, 96)), 4, Color(.35, .35, .36)); rows(Rect2(q.position + Vector2(6, 66), Vector2(46, 56)), 4, Color(.35, .35, .36))
	func stack(q: Rect2, _d) -> void:
		for y in int(q.size.y / 3): draw_rect(Rect2(q.position + Vector2(0, y * 3), Vector2(q.size.x, 3)), Color(.86, .84, .78).darkened(r.randf() * .4))
	func chips(q: Rect2, d) -> void:
		var a := c(d.a); var b := c(d.b); draw_rect(q, a)
		draw_rect(Rect2(q.position, Vector2(80, 7)), a.lightened(.5)); draw_rect(Rect2(q.position + Vector2(0, 105), Vector2(80, 7)), a.lightened(.5))
		for i in 13: draw_rect(Rect2(q.position + Vector2(i * 6.4, 0), Vector2(1, 7)), a.darkened(.3))
		draw_set_transform(q.position + Vector2(40, 40), -.12, Vector2(1, .55)); draw_circle(Vector2.ZERO, 32, b); draw_circle(Vector2.ZERO, 28, b.lightened(.75)); draw_set_transform(Vector2.ZERO)
		text(["MIXTURE", "CHIPS", "MURUKKU", "BANANA", "CORN", "PEANUT", "RUSK", "SEV"][int(d.n) % 8], Rect2(q.position + Vector2(12, 32), Vector2(56, 16)), 15, a.darkened(.4))
		for i in 7: draw_circle(q.position + Vector2(r.randf_range(12, 68), r.randf_range(68, 96)), r.randf_range(5, 9), Color(.92, .70, .28).darkened(r.randf() * .3))
		draw_rect(Rect2(q.position + Vector2(10, 7), Vector2(6, 98)), Color(1, 1, 1, .22))
	func biscuit(q: Rect2, d) -> void:
		var a := c(d.a); var b := c(d.b); draw_rect(q, a); draw_rect(Rect2(q.position + Vector2(0, 34), Vector2(112, 14)), b)
		text(["GLUCOSE", "CREAM", "MARIE", "MILK", "SALT", "GINGER", "COCOA", "TOFFEE", "CASHEW", "WAFER"][int(d.n)], Rect2(q.position + Vector2(6, 6), Vector2(66, 26)), 20, Color(1, 1, .9))
		draw_circle(q.position + Vector2(90, 26), 15, Color(.80, .56, .26)); draw_circle(q.position + Vector2(90, 26), 11, Color(.70, .46, .20)); draw_rect(Rect2(q.position, Vector2(112, 4)), Color(1, 1, 1, .4))
	func label(q: Rect2, d) -> void:
		var a := c(d.a); draw_rect(q, a); draw_rect(Rect2(q.position + Vector2(0, 38), Vector2(64, 8)), Color(1, 1, 1, .85))
		text(["WATER", "COLA", "ORANGE", "LIME", "GRAPE", "MANGO"][int(d.n)], Rect2(q.position + Vector2(4, 8), Vector2(56, 24)), 18, Color.WHITE)
	func cover(q: Rect2, d) -> void:
		var a := c(d.a); var b := c(d.b); draw_rect(q, a.lerp(Color.WHITE, .15 * (int(d.n) % 4)))
		draw_rect(Rect2(q.position + Vector2(5, 5), Vector2(70, 18)), b); rows(Rect2(q.position + Vector2(9, 9), Vector2(62, 12)), 6, Color(1, 1, 1, .9), 3, .7)
		match int(d.n) % 4:
			0: # a face, much simplified
				draw_circle(q.position + Vector2(40, 60), 17, Color(.62, .42, .30)); draw_circle(q.position + Vector2(40, 48), 16, Color(.08, .06, .05)); draw_circle(q.position + Vector2(40, 62), 14, Color(.66, .46, .33)); draw_rect(Rect2(q.position + Vector2(16, 80), Vector2(48, 28)), b)
			1: draw_circle(q.position + Vector2(40, 66), 24, b); draw_circle(q.position + Vector2(48, 60), 14, a.lightened(.4))
			2: draw_rect(Rect2(q.position + Vector2(8, 34), Vector2(64, 50)), Color(.35, .55, .75)); draw_rect(Rect2(q.position + Vector2(8, 66), Vector2(64, 18)), Color(.20, .45, .20))
			3: rows(Rect2(q.position + Vector2(10, 34), Vector2(60, 60)), 10, b.lightened(.5), 5)
		rows(Rect2(q.position + Vector2(8, 96), Vector2(64, 12)), 6, Color(1, 1, 1, .8), 2)
	func carton(q: Rect2, _d) -> void:
		draw_rect(q, Color(.66, .50, .34)); speckle(q, 300, Color(.62, .46, .30), .15, .5); draw_rect(Rect2(q.position + Vector2(0, 50), Vector2(128, 11)), Color(.74, .62, .42)); 
		rows(Rect2(q.position + Vector2(14, 72), Vector2(60, 26)), 7, Color(.25, .16, .10), 3); draw_rect(Rect2(q.position + Vector2(92, 76), Vector2(20, 22)), Color(.25, .16, .10), false, 2)
	func flex(q: Rect2, d) -> void:
		var a := c(d.a); var b := c(d.b)
		for i in 32: draw_rect(Rect2(q.position + Vector2(i * 16, 0), Vector2(16, 256)), a.lerp(b, .02 * absf(i - 10)))
		var at := q.position + Vector2(400, 110)
		var gold := Color(.93, .74, .30)
		match int(d.n):
			0: # lengths of silk hung side by side, woven borders
				for i in 5:
					var c2: Color = [Color(.55, .05, .12), Color(.80, .52, .10), Color(.05, .35, .25), Color(.60, .12, .40), Color(.12, .14, .45)][i]
					for x in 34: draw_rect(Rect2(at + Vector2(-92 + i * 38 + x, -94), Vector2(1, 196 - (i % 2) * 22)), c2.lightened(.22 * (.5 + .5 * sin(x * .55 + i))))
					for y in 9: draw_rect(Rect2(at + Vector2(-92 + i * 38 + 27, -90 + y * 20), Vector2(5, 12)), gold)
					draw_rect(Rect2(at + Vector2(-92 + i * 38, 80 - (i % 2) * 22), Vector2(34, 14)), gold); draw_rect(Rect2(at + Vector2(-92 + i * 38, 85 - (i % 2) * 22), Vector2(34, 3)), c2.darkened(.3))
			1: # a necklace and bangles on dark velvet
				draw_rect(Rect2(at + Vector2(-96, -96), Vector2(196, 192)), Color(.22, .02, .06))
				for ring in 3:
					for i in 25:
						var t := lerpf(.12, PI - .12, i / 24.0); var o := at + Vector2(cos(t) * (52 + ring * 14), -62 + sin(t) * (58 + ring * 24))
						draw_circle(o, 5.5 - ring, gold.darkened(.35)); draw_circle(o + Vector2(-1, -1), 4.2 - ring, gold.lightened(.2 * (i % 3)))
				draw_circle(at + Vector2(0, 50), 15, gold.darkened(.3)); draw_circle(at + Vector2(0, 50), 11, gold); draw_circle(at + Vector2(0, 50), 5, Color(.65, .05, .10))
				for i in 4: draw_arc(at + Vector2(-66 + i * 9, 66), 22, 0, TAU, 28, gold.darkened(.1 * (i % 2)), 4)
			2: # leaves
				for i in 11:
					var a2 := -PI + PI * i / 10.0; var tip := at + Vector2(0, 80) + Vector2.from_angle(a2) * (120 + 20 * (i % 2)); var foot := at + Vector2(0, 80); var side2 := (tip - foot).orthogonal().normalized() * 15
					draw_colored_polygon(PackedVector2Array([foot, foot.lerp(tip, .45) + side2, tip, foot.lerp(tip, .45) - side2]), Color(.10, .38, .14).lightened(.09 * (i % 4))); draw_line(foot, tip, Color(.75, .88, .60), 1.5)
			3: # a settee and a lamp
				draw_rect(Rect2(at + Vector2(-92, -84), Vector2(188, 176)), Color(.90, .82, .64)); draw_rect(Rect2(at + Vector2(-92, 62), Vector2(188, 30)), Color(.55, .36, .22))
				draw_rect(Rect2(at + Vector2(-74, -6), Vector2(126, 46)), Color(.42, .12, .10)); draw_rect(Rect2(at + Vector2(-82, 12), Vector2(142, 44)), Color(.55, .17, .13)); draw_rect(Rect2(at + Vector2(-70, 24), Vector2(58, 16)), Color(.66, .24, .18)); draw_rect(Rect2(at + Vector2(-10, 24), Vector2(58, 16)), Color(.66, .24, .18))
				for x in [-74, 48]: draw_rect(Rect2(at + Vector2(x, 56), Vector2(6, 16)), Color(.20, .12, .07))
				draw_line(at + Vector2(78, 66), at + Vector2(78, -34), Color(.25, .20, .15), 4); draw_colored_polygon(PackedVector2Array([at + Vector2(66, -58), at + Vector2(90, -58), at + Vector2(96, -30), at + Vector2(60, -30)]), Color(.98, .90, .62))
			4: # the college itself
				draw_rect(Rect2(at + Vector2(-96, -90), Vector2(194, 186)), Color(.62, .76, .90)); draw_rect(Rect2(at + Vector2(-96, 64), Vector2(194, 32)), Color(.30, .48, .22))
				draw_rect(Rect2(at + Vector2(-86, -26), Vector2(174, 92)), Color(.92, .88, .80)); draw_rect(Rect2(at + Vector2(-26, -44), Vector2(54, 110)), Color(.78, .34, .22)); draw_rect(Rect2(at + Vector2(-90, -32), Vector2(182, 8)), Color(.55, .22, .15))
				for y in 3:
					for x in 9:
						if absi(x - 4) > 1: draw_rect(Rect2(at + Vector2(-80 + x * 18.6, -16 + y * 27), Vector2(12, 16)), Color(.22, .32, .42))
				for y in 3: draw_rect(Rect2(at + Vector2(-16, -30 + y * 26), Vector2(34, 14)), Color(.30, .40, .50))
				draw_rect(Rect2(at + Vector2(-10, 42), Vector2(22, 24)), Color(.18, .12, .10))
			5: # bags on a pallet, a house behind
				draw_rect(Rect2(at + Vector2(-96, -90), Vector2(194, 186)), Color(.55, .74, .86)); draw_rect(Rect2(at + Vector2(-30, -40), Vector2(112, 104)), Color(.95, .93, .88)); draw_rect(Rect2(at + Vector2(-38, -50), Vector2(128, 12)), Color(.60, .24, .16)); draw_rect(Rect2(at + Vector2(-38, 8), Vector2(128, 7)), Color(.60, .24, .16))
				for x in [-16, 20, 54]: draw_rect(Rect2(at + Vector2(x, -26), Vector2(20, 24)), Color(.20, .30, .38))
				draw_rect(Rect2(at + Vector2(24, 24), Vector2(20, 40)), Color(.40, .24, .14)); draw_rect(Rect2(at + Vector2(-96, 64), Vector2(194, 32)), Color(.45, .38, .28))
				for y in 4:
					for x in 3 - y / 2:
						var o := at + Vector2(-92 + x * 34 + y * 5, 66 - y * 18); draw_rect(Rect2(o, Vector2(32, 16)), Color(.76, .74, .66).darkened(.05 * ((x + y) % 3))); draw_rect(Rect2(o + Vector2(7, 5), Vector2(18, 5)), Color(.10, .28, .52))
		text(d.words[0], Rect2(q.position + Vector2(16, 40), Vector2(300, 80)), 62, b if a.get_luminance() < .55 else c("#7a1010"))
		text(d.words[1], Rect2(q.position + Vector2(16, 128), Vector2(300, 40)), 26, Color.WHITE)
		draw_rect(Rect2(q.position + Vector2(0, 214), Vector2(512, 42)), b); text("KOCHI · THRISSUR · KOZHIKODE · MADURAI · COIMBATORE" if int(d.n) != 4 else "B.TECH · DIPLOMA · MBA", Rect2(q.position + Vector2(10, 216), Vector2(492, 36)), 20, a.darkened(.3))
		grime(q, .12)
	func poster(q: Rect2, d) -> void:
		var n := int(d.n); var a := c(d.a); var b := c(d.b)
		draw_rect(q, [Color(.95, .94, .90), a, Color(.97, .92, .70), Color(.90, .93, .97), b, Color(.95, .94, .90), Color(.96, .85, .85), Color(.93, .95, .88)][n])
		draw_rect(Rect2(q.position + Vector2(6, 6), Vector2(116, 26)), a if n != 1 else b); rows(Rect2(q.position + Vector2(14, 12), Vector2(100, 16)), 9, Color(1, 1, 1, .9), 5, .75)
		if n % 3 == 0: draw_rect(Rect2(q.position + Vector2(12, 40), Vector2(104, 60)), b.lightened(.3)); draw_rect(Rect2(q.position + Vector2(20, 62), Vector2(42, 38)), a.lightened(.35)); draw_rect(Rect2(q.position + Vector2(68, 48), Vector2(40, 52)), a.darkened(.2))
		elif n % 3 == 1: draw_rect(Rect2(q.position + Vector2(14, 42), Vector2(100, 78)), a.lerp(b, .5)); draw_rect(Rect2(q.position + Vector2(22, 52), Vector2(84, 20)), Color(1, 1, .9)); rows(Rect2(q.position + Vector2(24, 80), Vector2(80, 36)), 11, Color(1, 1, .92), 5, .6)
		else:
			for y in 5: draw_rect(Rect2(q.position + Vector2(10, 40 + y * 13), Vector2(108, 11)), Color(1, 1, 1, .8) if y % 2 else a.lightened(.6)); rows(Rect2(q.position + Vector2(14, 44 + y * 13), Vector2(96, 4)), 5, Color(.2, .2, .2), 2)
		rows(Rect2(q.position + Vector2(10, 126), Vector2(108, 42)), 8, Color(.15, .15, .20), 3); grime(q, .10)
	func table(q: Rect2, _d) -> void:
		draw_rect(q, Color(.35, .22, .13)); draw_rect(q.grow(-7), Color(.05, .06, .07))
		text("TRAIN  SIGNALS  LINE  TIME", Rect2(q.position + Vector2(14, 10), Vector2(228, 22)), 15, Color(.92, .92, .86))
		for y in 13:
			draw_rect(Rect2(q.position + Vector2(12, 36 + y * 15), Vector2(232, 1)), Color(.8, .8, .75, .8))
			for x in 4: if r.randf() < .85: text(str(r.randi_range(10, 99)) + ["", ":" + str(r.randi_range(10, 59)), "", " " + ["UP", "DN", "OK"][r.randi() % 3]][x], Rect2(q.position + Vector2(14 + x * 58, 36 + y * 15), Vector2(52, 15)), 11, Color(.88, .90, .84, .85))
		for x in 3: draw_rect(Rect2(q.position + Vector2(68 + x * 58, 34), Vector2(1, 196)), Color(.8, .8, .75, .8))
	func timetable(q: Rect2, _d) -> void:
		draw_rect(q, Color(.88, .88, .84)); draw_rect(Rect2(q.position + Vector2(6, 6), Vector2(180, 24)), Color(.08, .20, .45)); text("ARRIVAL  ·  DEPARTURE", Rect2(q.position + Vector2(12, 7), Vector2(168, 22)), 14, Color.WHITE)
		for y in 19:
			if y % 2: draw_rect(Rect2(q.position + Vector2(6, 34 + y * 10.5), Vector2(180, 10)), Color(.80, .84, .90))
			for x in [8, 40, 116, 152]: draw_rect(Rect2(q.position + Vector2(x, 38 + y * 10.5), Vector2(r.randf_range(.5, 1) * (66 if x == 40 else 26), 2.6)), Color(.15, .15, .20))
	func safety(q: Rect2, _d) -> void:
		draw_rect(q, Color(.94, .90, .55)); draw_rect(q.grow(-6), Color(.72, .10, .08), false, 5); text("SAFETY", Rect2(q.position + Vector2(16, 14), Vector2(160, 34)), 30, Color(.72, .10, .08))
		for k in 2:
			var o := q.position + Vector2(20 + k * 82, 60); draw_rect(Rect2(o, Vector2(70, 70)), Color(.95, .95, .95)); draw_line(o + Vector2(8, 58), o + Vector2(62, 58), Color(.2, .2, .2), 4); draw_circle(o + Vector2(34, 20), 8, Color(.1, .1, .1)); draw_line(o + Vector2(34, 28), o + Vector2(30, 48), Color(.1, .1, .1), 7); draw_line(o + Vector2(8, 8), o + Vector2(62, 62), Color(.8, .1, .1), 5)
		rows(Rect2(q.position + Vector2(20, 144), Vector2(152, 84)), 12, Color(.10, .10, .12), 5)
	func led(q: Rect2, d) -> void:
		draw_rect(q, Color(.03, .03, .03)); text(d.words[0], q.grow(-6), 36, Color(1, .34, .08))
	func tv(q: Rect2, _d) -> void:
		draw_rect(q, Color(.02, .03, .10))
		for y in 8:
			draw_rect(Rect2(q.position + Vector2(6, 8 + y * 12), Vector2(180, 10)), Color(.10, .16, .42) if y else Color(.65, .12, .10))
			for x in [10, 56, 140]: draw_rect(Rect2(q.position + Vector2(x, 11 + y * 12), Vector2(r.randf_range(.5, 1) * (74 if x == 56 else 34), 4)), Color(1, .92, .4) if x != 56 else Color(.9, .95, 1))
	func plate(q: Rect2, _d) -> void:
		draw_rect(q, Color(.93, .92, .90)); draw_circle(q.get_center(), 26, Color(.80, .10, .14)); draw_circle(q.get_center(), 15, Color(.95, .94, .92)); draw_rect(Rect2(q.position + Vector2(0, 27), Vector2(70, 16)), Color(.12, .16, .50))
	func cross(q: Rect2, _d) -> void:
		draw_rect(q, Color(.95, .95, .93)); draw_rect(Rect2(q.position + Vector2(23, 9), Vector2(14, 42)), Color(.80, .06, .06)); draw_rect(Rect2(q.position + Vector2(9, 23), Vector2(42, 14)), Color(.80, .06, .06))
	func mural(q: Rect2, d) -> void:
		# A painted wall: hills and palms by the water with a boat, or an elephant's procession in flat colours.
		draw_rect(q, Color(.95, .78, .42) if int(d.n) == 0 else Color(.88, .52, .24))
		if int(d.n) == 0:
			draw_circle(q.position + Vector2(380, 62), 26, Color(.95, .45, .15)); draw_rect(Rect2(q.position + Vector2(0, 96), Vector2(512, 64)), Color(.16, .46, .60))
			draw_colored_polygon(PackedVector2Array([q.position + Vector2(0, 96), q.position + Vector2(90, 40), q.position + Vector2(200, 96)]), Color(.25, .45, .35)); draw_colored_polygon(PackedVector2Array([q.position + Vector2(140, 96), q.position + Vector2(240, 54), q.position + Vector2(340, 96)]), Color(.20, .38, .30))
			for x in [40, 70, 430, 470]:
				var o := q.position + Vector2(x, 120); draw_line(o, o + Vector2(12, -76), Color(.30, .18, .10), 5)
				for i in 8: draw_line(o + Vector2(12, -76), o + Vector2(12, -76) + Vector2.from_angle(TAU * i / 8.0) * 24, Color(.08, .36, .14), 5)
			draw_colored_polygon(PackedVector2Array([q.position + Vector2(190, 118), q.position + Vector2(330, 118), q.position + Vector2(312, 136), q.position + Vector2(208, 136)]), Color(.20, .10, .06)); draw_arc(q.position + Vector2(262, 118), 36, PI, TAU, 16, Color(.72, .56, .30), 14)
		else:
			for i in 3:
				var o := q.position + Vector2(110 + i * 150, 96); draw_set_transform(o, 0, Vector2(1.25, .8)); draw_circle(Vector2.ZERO, 38, Color(.16, .14, .16)); draw_set_transform(Vector2.ZERO); draw_circle(o + Vector2(44, -14), 22, Color(.18, .16, .18)); draw_line(o + Vector2(60, -6), o + Vector2(62, 44), Color(.18, .16, .18), 9)
				for l in [-30, -12, 14, 30]: draw_rect(Rect2(o + Vector2(l - 6, 16), Vector2(12, 38)), Color(.16, .14, .16))
				draw_rect(Rect2(o + Vector2(28, -34), Vector2(26, 30)), Color(.92, .72, .16)); draw_line(o + Vector2(0, -28), o + Vector2(0, -72), Color(.5, .3, .1), 3); draw_arc(o + Vector2(0, -56), 22, PI, TAU, 12, Color(.80, .10, .10), 12)
		for i in 32: draw_circle(q.position + Vector2(8 + i * 16, 153), 5, Color(.70, .12, .10) if i % 2 else Color(.96, .92, .80))
		draw_rect(q.grow(-2), Color(.45, .10, .08), false, 4); grime(q, .22)
	func chart(q: Rect2, d) -> void:
		# A reservation chart: a long list off a line printer, bands of pale green, a coach's name at its head.
		draw_rect(q, Color(.93, .93, .88))
		for y in 24: if y % 2: draw_rect(Rect2(q.position + Vector2(0, y * 16), Vector2(q.size.x, 16)), Color(.80, .89, .80))
		for x in 40: draw_circle(q.position + Vector2(5, 5 + x * 10), 2, Color(.6, .6, .6)); draw_circle(q.position + Vector2(q.size.x - 5, 5 + x * 10), 2, Color(.6, .6, .6))
		text("COACH " + ["S1", "B2"][int(d.n)], Rect2(q.position + Vector2(20, 4), Vector2(150, 26)), 22, Color(.12, .12, .16))
		for y in 34:
			var o := q.position + Vector2(16, 38 + y * 10)
			text(str(y + 1), Rect2(o, Vector2(18, 9)), 9, Color(.15, .15, .2)); var x := 26.0
			while x < 120: var l := r.randf_range(6, 14); draw_rect(Rect2(o + Vector2(x, 3), Vector2(l, 4)), Color(.22, .22, .28)); x += l + 2.5
			draw_rect(Rect2(o + Vector2(140, 3), Vector2(12, 4)), Color(.22, .22, .28)); draw_rect(Rect2(o + Vector2(172, 3), Vector2(r.randf_range(22, 40), 4)), Color(.22, .22, .28)); draw_rect(Rect2(o + Vector2(230, 3), Vector2(r.randf_range(22, 50), 4)), Color(.22, .22, .28))
		speckle(q, 120, Color(.7, .68, .6), .2, .4, 5)
	func timings(q: Rect2, _d) -> void:
		# The painted board of trains: white and yellow letters on blue, corrections pasted over in another hand.
		draw_rect(q, Color(.05, .13, .34)); speckle(q, 1400, Color(.07, .16, .38), .3, .4, 6)
		var heads := ["No.", "TRAIN", "ARR.", "DEP.", "DAYS"]; var at := [6, 76, 316, 384, 450]; var wide := [66, 230, 64, 62, 58]
		for i in 5: text(heads[i], Rect2(q.position + Vector2(at[i], 4), Vector2(wide[i], 24)), 19, Color(1, .87, .30))
		for x in [72, 312, 380, 446]: draw_rect(Rect2(q.position + Vector2(x, 4), Vector2(1.5, 504)), Color(1, 1, 1, .55))
		var kinds := ["PASSENGER", "EXPRESS", "MAIL", "MEMU", "FAST PASSENGER", "SUPERFAST"]
		for y in 22:
			var o := q.position + Vector2(0, 32 + y * 21.6); draw_rect(Rect2(o + Vector2(4, 0), Vector2(504, 1)), Color(1, 1, 1, .4)); var ink := Color(.94, .95, .92) if y % 3 else Color(1, .90, .45)
			var x := 10.0
			for k in 5: draw_rect(Rect2(o + Vector2(x, 7), Vector2(8, 9)), Color(ink, .85), false, 1.6); x += 11
			var l := 82.0
			while l < 82 + 60 + r.randf() * 50: var n := r.randf_range(5, 9); draw_rect(Rect2(o + Vector2(l, 7), Vector2(n, 9)), Color(ink, .8)); l += n + 2.5
			text(kinds[r.randi() % 6], Rect2(o + Vector2(l + 4, 1), Vector2(302 - l, 19)), 13, ink)
			for c2: float in [322.0, 389.0]: draw_rect(Rect2(o + Vector2(c2, 7), Vector2(16, 9)), Color(ink, .85)); draw_rect(Rect2(o + Vector2(c2 + 22, 7), Vector2(18, 9)), Color(ink, .85))
			text("DAILY" if r.randf() < .7 else "WEEKLY", Rect2(o + Vector2(450, 1), Vector2(56, 19)), 12, ink)
			if r.randf() < .16: draw_rect(Rect2(o + Vector2(318, 2), Vector2(60, 18)), Color(.90, .89, .82)); draw_rect(Rect2(o + Vector2(326, 7), Vector2(40, 8)), Color(.12, .12, .16))
		grime(q, .16)
	func farelist(q: Rect2, _d) -> void:
		draw_rect(q, Color(.90, .90, .86)); draw_rect(Rect2(q.position, Vector2(q.size.x, 26)), Color(.10, .22, .50))
		var at := [8, 178, 246, 314]; var heads := ["STATION", "KM", "2nd", "SL"]
		for i in 4: text(heads[i], Rect2(q.position + Vector2(at[i], 2), Vector2(160 if i == 0 else 62, 22)), 17, Color.WHITE)
		for y in 22:
			var o := q.position + Vector2(0, 30 + y * 16); if y % 2: draw_rect(Rect2(o, Vector2(q.size.x, 16)), Color(.80, .85, .92))
			var l := 10.0
			while l < 60 + r.randf() * 90: var n := r.randf_range(5, 9); draw_rect(Rect2(o + Vector2(l, 4), Vector2(n, 7)), Color(.10, .12, .24)); l += n + 2
			for c2 in 3: draw_rect(Rect2(o + Vector2(196 + c2 * 68, 4), Vector2(8 + r.randf() * 14, 7)), Color(.10, .12, .24))
		grime(q, .10)
	func linemap(q: Rect2, _d) -> void:
		# The lines hereabouts, much simplified: the coast to the left, dots for the junctions.
		draw_rect(q, Color(.93, .94, .90)); draw_rect(q.grow(-8), Color(.72, .84, .90))
		var land := PackedVector2Array(); for i in 13: land.append(q.position + Vector2(90 + i * 17 + 9 * sin(i * 1.7), 16 + i * 28))
		land.append(q.position + Vector2(500, 352)); land.append(q.position + Vector2(500, 16)); draw_colored_polygon(land, Color(.95, .91, .76))
		var spine := PackedVector2Array(); for i in 12: spine.append(q.position + Vector2(112 + i * 17 + 9 * sin(i * 1.7), 24 + i * 28))
		draw_polyline(spine, Color(.75, .10, .10), 5)
		var east := PackedVector2Array([spine[3], q.position + Vector2(250, 88), q.position + Vector2(330, 70), q.position + Vector2(440, 40)]); draw_polyline(east, Color(.75, .10, .10), 4)
		draw_polyline(PackedVector2Array([q.position + Vector2(330, 70), q.position + Vector2(390, 170), q.position + Vector2(400, 260), spine[11]]), Color(.10, .25, .60), 4); draw_polyline(PackedVector2Array([spine[5], q.position + Vector2(250, 220), spine[8]]), Color(.12, .45, .22), 4)
		for p: Vector2 in spine: draw_circle(p, 5, Color.WHITE); draw_circle(p, 3.4, Color(.1, .1, .1)); rows(Rect2(p + Vector2(10, -4), Vector2(46, 8)), 9, Color(.15, .15, .2), 4)
		text("SYSTEM MAP", Rect2(q.position + Vector2(300, 306), Vector2(180, 40)), 24, Color(.12, .20, .45)); draw_rect(q.grow(-8), Color(.12, .20, .45), false, 3); grime(q, .08)
	func warn(q: Rect2, d) -> void:
		var n := int(d.n); var bg: Color = [Color(.96, .82, .16), Color(.93, .94, .95), Color(.10, .34, .66), Color(.94, .92, .84), Color(.12, .46, .26), Color(.80, .13, .10)][n]
		var ink := Color(.06, .06, .07) if bg.get_luminance() > .5 else Color(.98, .98, .95)
		draw_rect(q, bg); draw_rect(q.grow(-6), ink, false, 3); var o := q.position + Vector2(24, 60)
		text(["DANGER", "CAUTION", "HELP DESK", "NOTICE", "GO GREEN", "NO FIREWORKS"][n], Rect2(q.position + Vector2(14, 14), Vector2(196, 36)), 30, ink if n != 1 else Color(.75, .10, .08))
		draw_rect(Rect2(o, Vector2(176, 150)), Color(.97, .97, .94))
		var black := Color(.07, .07, .08); var red := Color(.80, .09, .08)
		match n:
			0: # someone on the line before an engine
				for x in 7: draw_rect(Rect2(o + Vector2(10 + x * 24, 128), Vector2(12, 8)), Color(.45, .40, .35))
				draw_rect(Rect2(o + Vector2(4, 122), Vector2(168, 4)), black); draw_rect(Rect2(o + Vector2(92, 44), Vector2(76, 74)), Color(.72, .10, .10)); draw_rect(Rect2(o + Vector2(100, 54), Vector2(56, 22)), Color(.20, .30, .36)); draw_circle(o + Vector2(128, 96), 7, Color(1, .95, .6))
				draw_circle(o + Vector2(44, 48), 10, black); draw_line(o + Vector2(44, 58), o + Vector2(40, 92), black, 13); draw_line(o + Vector2(40, 90), o + Vector2(24, 120), black, 7); draw_line(o + Vector2(40, 90), o + Vector2(56, 118), black, 7); draw_line(o + Vector2(42, 66), o + Vector2(66, 78), black, 6)
				draw_line(o + Vector2(6, 6), o + Vector2(170, 144), red, 7)
			1: # hanging out of a coach's door
				draw_rect(Rect2(o + Vector2(80, 10), Vector2(90, 122)), Color(.16, .30, .55)); draw_rect(Rect2(o + Vector2(96, 26), Vector2(36, 96)), Color(.08, .10, .13)); draw_rect(Rect2(o + Vector2(138, 40), Vector2(26, 26)), Color(.75, .82, .88))
				draw_circle(o + Vector2(66, 44), 10, black); draw_line(o + Vector2(70, 54), o + Vector2(98, 94), black, 13); draw_line(o + Vector2(76, 62), o + Vector2(102, 54), black, 6); draw_line(o + Vector2(98, 94), o + Vector2(104, 120), black, 7); draw_circle(o + Vector2(88, 75), 66, red, false, 8); draw_line(o + Vector2(42, 28), o + Vector2(134, 122), red, 8)
			2: draw_circle(o + Vector2(88, 60), 34, bg); draw_rect(Rect2(o + Vector2(80, 54), Vector2(16, 30)), Color.WHITE); draw_circle(o + Vector2(88, 43), 8, Color.WHITE); rows(Rect2(o + Vector2(20, 108), Vector2(136, 34)), 12, black, 5, .7)
			3: rows(Rect2(o + Vector2(12, 12), Vector2(152, 130)), 11, Color(.2, .2, .24), 4, .6); draw_rect(Rect2(o + Vector2(108, 104), Vector2(48, 30)), Color(.35, .22, .55, .8), false, 3)
			4: draw_rect(Rect2(o + Vector2(82, 74), Vector2(12, 58)), Color(.36, .22, .12)); draw_circle(o + Vector2(88, 56), 34, Color(.14, .50, .20)); draw_circle(o + Vector2(66, 70), 22, Color(.18, .56, .24)); draw_circle(o + Vector2(112, 68), 24, Color(.10, .42, .18))
			5: draw_rect(Rect2(o + Vector2(70, 60), Vector2(20, 62)), red); draw_line(o + Vector2(80, 60), o + Vector2(98, 34), black, 3); for k in 9: draw_line(o + Vector2(98, 34), o + Vector2(98, 34) + Vector2.from_angle(TAU * k / 9.0) * 20, Color(1, .65, .1), 4); draw_circle(o + Vector2(88, 75), 66, red, false, 8); draw_line(o + Vector2(42, 28), o + Vector2(134, 122), red, 8)
		rows(Rect2(q.position + Vector2(24, 226), Vector2(176, 78)), 15, ink, 7, .55); grime(q, .14)
	func bill(q: Rect2, d) -> void:
		# A paper pasted on the wall and half torn off again.
		var n := int(d.n); var a := c(d.a); draw_rect(q, [Color(.93, .90, .82), a.lightened(.55), Color(.95, .88, .50), Color(.90, .92, .95)][n])
		text(["TUITION", "ROOMS", "CIRCUS", "LOST"][n], Rect2(q.position + Vector2(10, 8), Vector2(140, 44)), 34, a.darkened(.2) if n != 3 else Color(.75, .1, .1))
		if n == 2: for k in 7: draw_colored_polygon(PackedVector2Array([q.position + Vector2(80, 62), q.position + Vector2(14 + k * 19, 130), q.position + Vector2(33 + k * 19, 130)]), Color(.80, .12, .12) if k % 2 else Color(.96, .95, .88))
		elif n == 3: draw_rect(Rect2(q.position + Vector2(38, 58), Vector2(84, 84)), Color(.55, .55, .56)); draw_circle(q.position + Vector2(80, 92), 20, Color(.62, .46, .36)); draw_rect(Rect2(q.position + Vector2(50, 114), Vector2(60, 28)), Color(.30, .36, .50))
		else: rows(Rect2(q.position + Vector2(14, 60), Vector2(132, 76)), 15, Color(.12, .12, .2), 7, .6)
		rows(Rect2(q.position + Vector2(14, 150), Vector2(132, 60)), 12, Color(.15, .15, .22), 5, .6); grime(q, .30)
	func switch(q: Rect2, _d) -> void:
		draw_rect(q, Color(.56, .58, .58)); draw_rect(q.grow(-5), Color(.42, .44, .45), false, 2); draw_rect(Rect2(q.position + Vector2(14, 14), Vector2(100, 44)), Color(.16, .17, .18))
		for i in 6: draw_rect(Rect2(q.position + Vector2(20 + i * 15, 22), Vector2(11, 28)), Color(.88, .88, .85)); draw_rect(Rect2(q.position + Vector2(23 + i * 15, 24 + (r.randi() % 2) * 12), Vector2(5, 10)), Color(.12, .12, .14))
		draw_colored_polygon(PackedVector2Array([q.position + Vector2(64, 70), q.position + Vector2(88, 112), q.position + Vector2(40, 112)]), Color(.95, .80, .12)); draw_line(q.position + Vector2(68, 80), q.position + Vector2(60, 95), Color(.08, .08, .08), 4); draw_line(q.position + Vector2(60, 95), q.position + Vector2(66, 107), Color(.08, .08, .08), 4); grime(q, .3)
	func grille(q: Rect2, _d) -> void:
		draw_rect(q, Color(.80, .80, .77)); draw_circle(q.position + Vector2(54, 64), 50, Color(.10, .11, .12))
		for k in 5: draw_colored_polygon(PackedVector2Array([q.position + Vector2(54, 64), q.position + Vector2(54, 64) + Vector2.from_angle(TAU * k / 5.0) * 42, q.position + Vector2(54, 64) + Vector2.from_angle(TAU * k / 5.0 + .7) * 40]), Color(.30, .32, .33))
		for k in 7: draw_circle(q.position + Vector2(54, 64), 8 + k * 7, Color(.72, .72, .70), false, 1.6)
		for y in 12: draw_rect(Rect2(q.position + Vector2(108, 12 + y * 9), Vector2(15, 3)), Color(.45, .46, .46))
		grime(q, .35)
	func counter(q: Rect2, _d) -> void:
		draw_rect(q, Color(.07, .09, .11)); draw_rect(Rect2(q.position + Vector2(20, 40), Vector2(40, 60)), Color(.62, .58, .48)); draw_circle(q.position + Vector2(84, 66), 13, Color(.42, .29, .21)); draw_rect(Rect2(q.position + Vector2(66, 80), Vector2(38, 34)), Color(.75, .78, .84))
		for x in 11: draw_rect(Rect2(q.position + Vector2(4 + x * 12, 0), Vector2(2.6, 128)), Color(.70, .72, .73))
		draw_rect(Rect2(q.position + Vector2(38, 96), Vector2(52, 24)), Color(.05, .05, .06)); draw_rect(Rect2(q.position + Vector2(38, 96), Vector2(52, 24)), Color(.70, .72, .73), false, 3)
	func help(q: Rect2, _d) -> void:
		draw_rect(q, Color(.07, .24, .56)); draw_rect(q.grow(-5), Color.WHITE, false, 3); text("HELPLINE", Rect2(q.position + Vector2(14, 10), Vector2(228, 36)), 28, Color.WHITE); text("139", Rect2(q.position + Vector2(14, 44), Vector2(228, 76)), 74, Color(1, .86, .20)); grime(q, .12)
	func ext(q: Rect2, _d) -> void:
		draw_rect(q, Color(.78, .08, .07)); draw_rect(q.grow(-4), Color.WHITE, false, 2); draw_rect(Rect2(q.position + Vector2(38, 44), Vector2(22, 56)), Color.WHITE); draw_rect(Rect2(q.position + Vector2(44, 32), Vector2(10, 12)), Color.WHITE); draw_line(q.position + Vector2(50, 32), q.position + Vector2(26, 52), Color.WHITE, 4); text("FIRE", Rect2(q.position + Vector2(8, 102), Vector2(80, 22)), 18, Color.WHITE)
	func horn(q: Rect2, _d) -> void:
		draw_rect(q, Color(.72, .72, .69)); draw_rect(q.grow(-8), Color(.20, .21, .22)); for y in 11: for x in 11: draw_circle(q.position + Vector2(13 + x * 7, 13 + y * 7), 2, Color(.45, .46, .46))
		grime(q, .25)
	func papers(q: Rect2, _d) -> void:
		draw_rect(q, Color(.10, .26, .20))
		var x := 8.0
		while x < 600: var w := r.randf_range(48, 74); var o := q.position + Vector2(x, r.randf_range(4, 12)); draw_rect(Rect2(o, Vector2(w, 80)), Color(.94, .93, .88) if r.randf() < .75 else Color(.95, .88, .60)); rows(Rect2(o + Vector2(6, 8), Vector2(w - 12, 66)), 7, Color(.2, .2, .25), 2.4, .5); x += w + r.randf_range(3, 12)

func _initialize() -> void:
	var view := SubViewport.new()
	view.size = Vector2i(SIZE, HIGH); view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	var face := SystemFont.new()
	face.font_names = PackedStringArray(["Nirmala UI", "Noto Sans Malayalam", "Noto Sans Tamil", "Arial"]); face.font_weight = 700
	var bold := FontVariation.new(); bold.base_font = face; bold.variation_embolden = .7
	var board := Board.new()
	board.cells = JSON.parse_string(FileAccess.get_file_as_string("res://tools/station_kit_atlas.json"))
	board.font = bold; board.size = Vector2(SIZE, HIGH)
	view.add_child(board)
	for k in 8: await process_frame
	var image := view.get_texture().get_image(); image.convert(Image.FORMAT_RGB8)
	print("KIT_ATLAS ", image.save_png(OS.get_environment("KIT_ATLAS_OUT") if OS.has_environment("KIT_ATLAS_OUT") else OUT), " ", image.get_size())
	quit()
