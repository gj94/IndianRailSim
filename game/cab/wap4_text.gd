extends "res://game/cab/screen.gd"
## The text window of the WAP4's fault display. The real one shows the date, the time and faults; the game knows
## the time only, so that is all it says.
const UI := preload("res://game/menu_theme.gd")

func shown(v) -> Array: return [int(v.clock) / 60 % 1440]

func paint(on: Control, now: Array) -> void:
	on.draw_rect(Rect2(Vector2.ZERO, on.size), Color("6f8a5e"))
	var font := UI.figures(500)
	on.draw_string(font, Vector2(26, 52), "TIME   %02d:%02d" % [now[0] / 60, now[0] % 60], HORIZONTAL_ALIGNMENT_LEFT, -1, 40, Color("16200f"))
