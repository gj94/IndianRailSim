extends "res://game/cab/screen.gd"
## The red two-figure number on the WAP4's hood: the notch the tap changer stands at, 00 to 32.
const Display := preload("res://game/cab/wap7_screen.gd")

func shown(v) -> Array: return [int(v.notch)]

func paint(on: Control, now: Array) -> void:
	on.draw_rect(Rect2(Vector2.ZERO, on.size), Color("0b0303"))
	Display.seven(on, "%02d" % now[0], on.size * .5, on.size.y * .74, Color("ff2d1a"))
