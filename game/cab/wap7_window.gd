extends "res://game/cab/screen.gd"
## The small window in the face of the WAP7's speedometer: the time. On a dial of this kind it showed the time and
## the energy used, not the speed (seen on one, docs/cabs/wap7.md); the game does not know the energy.
const Display := preload("res://game/cab/wap7_screen.gd")

func shown(v) -> Array: return [int(v.clock) / 60 % 1440]

func paint(on: Control, now: Array) -> void:
	on.draw_rect(Rect2(Vector2.ZERO, on.size), Color("060a08"))
	Display.seven(on, "%02d:%02d" % [now[0] / 60, now[0] % 60], on.size * .5, on.size.y * .66, Color("7dffa0"))
