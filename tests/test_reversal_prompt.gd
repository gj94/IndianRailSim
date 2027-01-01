extends RefCounted
## The driver's prompt at a booked reversal (game/reversal_prompt.gd, docs/reversing.md).
const Prompt := preload("res://game/reversal_prompt.gd")

class Table:
	var at_stop := true
	var index := 0
	var stops := [{name="Shoranur Junction", reverse=true, reversed=false}, {name="Palakkad Junction"}]

class Driven:
	var automatic := false
	var speed := 0.0
	var timetable = Table.new()

func test_says_once_on_arriving_then_only_when_power_is_asked():
	var t := Driven.new()
	var first := Prompt.text(t, false, false)
	if not first.contains("Shoranur Junction") or not first.contains("(R)"): return "No prompt on arriving: '%s'" % first
	if Prompt.text(t, false, true) != "": return "Prompt repeats without the driver asking for power"
	if not Prompt.text(t, true, true).contains("Change ends first"): return "No reminder when power is asked with the turn still to make"
	return true

func test_silent_once_ends_are_changed_or_when_it_does_not_apply():
	var t := Driven.new()
	t.timetable.stops[0].reversed = true
	if Prompt.text(t, true, false) != "": return "Prompt after the change of ends"
	t = Driven.new(); t.automatic = true
	if Prompt.text(t, true, false) != "": return "Prompt while the AI drives (it turns by itself)"
	t = Driven.new(); t.speed = 5.0
	if Prompt.text(t, true, false) != "": return "Prompt while moving"
	t = Driven.new(); t.timetable.index = 1
	if Prompt.text(t, true, false) != "": return "Prompt at an ordinary call"
	t = Driven.new(); t.timetable = null
	if Prompt.text(t, true, false) != "": return "Prompt without a timetable"
	return true

func test_changing_ends_at_a_booked_reversal_keeps_the_destination():
	var source := FileAccess.get_file_as_string("res://game/main.gd")
	return true if source.contains("if train.timetable == null: train.destination = \"Kadalur\"") else "KEY_R still overwrites a timetabled train's destination"
