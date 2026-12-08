extends RefCounted
## The player's seat adjustment per class of cab (game/cab_view_preferences.gd).
const Prefs := preload("res://game/cab_view_preferences.gd")
const PATH := "user://test_cab_view.cfg"

func _fresh() -> void:
	if FileAccess.file_exists(PATH): DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	Prefs._loaded = ""

func test_each_class_keeps_its_own_offset_on_three_axes():
	_fresh()
	if Prefs.offset("wap7", PATH) != Vector3.ZERO: return "a class starts at the model's own seat"
	Prefs.nudge("wap7", "y", 1, PATH); Prefs.nudge("wap7", "y", 1, PATH)
	Prefs.nudge("wap7", "x", -1, PATH)
	Prefs.nudge("vb_dtc", "z", 1, PATH)
	var wap := Prefs.offset("wap7", PATH); var vb := Prefs.offset("vb_dtc", PATH)
	if not wap.is_equal_approx(Vector3(-.02, .04, 0)): return "wap7 should be 4 cm up, 2 cm left: %s" % wap
	if not vb.is_equal_approx(Vector3(0, 0, .02)): return "vb_dtc should be 2 cm forward: %s" % vb
	# Read again from the file, as the next start of the game does.
	Prefs._loaded = ""
	if not Prefs.offset("wap7", PATH).is_equal_approx(wap): return "the offset should be saved"
	if Prefs.words(wap) != "4 cm up, 2 cm left": return "words: " + Prefs.words(wap)
	_fresh()
	return true

func test_the_offset_stops_at_the_limit_and_resets():
	_fresh()
	for i in 40: Prefs.nudge("wap7", "y", -1, PATH)
	if absf(Prefs.offset("wap7", PATH).y + Prefs.LIMIT) > .0005: return "should stop %.2f m down" % Prefs.LIMIT
	Prefs.reset("wap7", PATH)
	if Prefs.offset("wap7", PATH) != Vector3.ZERO: return "reset returns to the model's own seat"
	if Prefs.words(Vector3.ZERO) != "the model's own seat": return "words for no offset"
	if Prefs.nudge("wap7", "w", 1, PATH) == OK: return "an unknown axis should be refused"
	_fresh()
	return true
