extends "res://game/cab/screen.gd"
## The small window of the WDM-3A's and WDM-3D's electronic speedometer: the speed in whole km/h. (That it shows
## the speed is likely, not confirmed: docs/cabs/wdm3.md.)
const Display := preload("res://game/cab/wap7_screen.gd")

func shown(v) -> Array: return [roundi(v.speed_kmh)]

func paint(on: Control, now: Array) -> void:
	on.draw_rect(Rect2(Vector2.ZERO, on.size), Color("050a07"))
	Display.seven(on, "%d" % now[0], on.size * .5, on.size.y * .68, Color("7dffa0"))
