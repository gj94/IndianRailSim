extends "res://game/cab/screen.gd"
## The stand-in desk's screen: speed and the emergency brake. An example for the classes' own.
func shown(v) -> Array: return [roundi(v.speed_kmh), v.emergency > .5]

func paint(on: Control, now: Array) -> void:
	on.draw_rect(Rect2(Vector2.ZERO, on.size), Color(.02, .05, .04))
	var font := preload("res://game/menu_theme.gd").figures(600)
	on.draw_string(font, Vector2(20, 100), "%d km/h" % now[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 48, Color.WHITE)
	if now[1]: on.draw_string(font, Vector2(20, 160), "EMERGENCY", HORIZONTAL_ALIGNMENT_LEFT, -1, 30, Color(1, .2, .15))
