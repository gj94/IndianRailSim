extends "res://game/cab/wap7_screen.gd"
## The WAG-9's driver display unit: the WAP7's, of the same maker (docs/cabs/wag9.md). The maker's manual says that
## the display reads the class from the locomotive and turns its ring of speed red from 100 km/h on a WAG-9.
func _init() -> void:
	kind = "WAG9"; number = "31034"; limit = 100
