extends "res://game/cab/screen.gd"
## The window of the WDP4B's speedometer: whole km/h in lit figures, their right edge fixed, no zeros in front.
const Display := preload("res://game/cab/wap7_screen.gd")

func shown(v) -> Array: return [roundi(v.speed_kmh)]

func paint(on: Control, now: Array) -> void:
	on.draw_rect(Rect2(Vector2.ZERO, on.size), Color("050705"))
	var tall := on.size.y * .62; var text := str(now[0])
	for i in text.length():         # from the right
		Display.seven(on, text[text.length() - 1 - i], Vector2(on.size.x * .82 - tall * .70 * i, on.size.y * .5), tall, Color("c9f21e"))
