extends "res://game/cab/screen.gd"
## What the displays of the MEMU (memu_screen.gd) and the DEMU (demu_screen.gd, demu_table.gd) have in common.
const MenuTheme := preload("res://game/menu_theme.gd")
const NONE := "--"        # a value the game does not have

func _words(on: Control, box: Rect2, words: String, size_: int, colour: Color, weight: int = 600, align := HORIZONTAL_ALIGNMENT_CENTER) -> void:
	var font := MenuTheme.figures(weight)
	var lines := words.split("\n")
	var y := box.get_center().y - size_ * (lines.size() - 1) * .5 + size_ * .36
	for line in lines:
		on.draw_string(font, Vector2(box.position.x, y), line, align, box.size.x, size_, colour)
		y += size_
