extends "res://game/cab/wap7_screen.gd"
## The Amrit Bharat's WAP5: the WAP5's display (docs/cabs/ab2_wap5.md). The number is the one on the model's
## side; the ring of speed turns red at 130 km/h, the train's greatest speed and the maker's figure for the class.
func _init() -> void:
	kind = "WAP5"; number = "35028"; limit = 130

## The game knows the pull of the whole train; two like locomotives give it, so this one gives half.
func shown(v) -> Array:
	var now: Array = super.shown(v)
	now[1] = roundi(v.power_order * v.pull_full_kn * .5); now[2] = roundi(v.pull_kn * .5)
	return now
