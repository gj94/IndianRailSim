extends RefCounted
## The chaos kinds that a single line may have.
const Trial := preload("res://tests/disruption_trial.gd")

## On a single line where every train has to cross others, begun at three different moments each: nothing locks up, every train gets
## home, twice the same. (That made-up railway cannot be loaded from a save.)
func _single(kind: String):
	for row in [[1, 4.0], [2, 11.0], [3, 19.0]]:
		var ended = Trial.passes(Trial.single_line, {mode = "one", kind = kind, seed = row[0], after = row[1] * 60.0}, {minutes = 150, finish = true})
		if not ended is bool or not ended: return "seed %d: %s" % [row[0], ended]
	return true

func test_water_on_a_single_line(): return _single("chaos_flood")
func test_a_signal_on_a_single_line(): return _single("chaos_signal")
func test_cattle_on_a_single_line(): return _single("chaos_cattle")
