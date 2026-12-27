extends "res://game/cab/wap7_screen.gd"
## The WAP5's driver display unit: the WAP7's, of the same maker (docs/cabs/wap5.md, section 5).
## The ring of speed turns red at the locomotive's own 160 km/h. That is ours: the maker's manual
## says 130 for this class, and the trains of the game run faster with it.
func _init() -> void:
	kind = "WAP5"; number = "30022"; limit = 160
