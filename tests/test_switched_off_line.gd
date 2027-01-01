extends RefCounted
## With TRAIN_GAME_CHENNAI_LINE=0 a day recorded with the line is refused, and the player reads why (persistence/switched_off.gd).
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const Off := preload("res://persistence/switched_off.gd")
const Starts := preload("res://persistence/service_starts.gd")
const Times := preload("res://persistence/railway_times.gd")
const NAME := "TRAIN_GAME_CHENNAI_LINE"

func _with(value: String, ask: Callable):
	var had := OS.get_environment(NAME)
	OS.set_environment(NAME, value); Kerala.todays_railway(false)
	var said = ask.call()
	OS.set_environment(NAME, had); Kerala.todays_railway()
	return said

func _read() -> Array:
	return [Starts.load_start(Starts.catalogue().data.services[0]), Times.load_state(Times.catalogue().data.states[96])]

func test_the_installed_day_is_refused_with_the_reason() -> Variant:
	for result: Dictionary in _with("0", _read):
		if result.ok or result.reason != Off.REASON: return "with the line off: %s" % result.get("reason", "loaded")
	for result: Dictionary in _with("1", _read):
		if not result.ok: return "with the line on: " + result.reason
	return true

func test_another_failure_keeps_its_own_words() -> Variant:
	var other := {ok = false, reason = "Invalid saved clock"}
	var here: Dictionary = _with("0", func(): return Kerala.build(false).graph.switches)
	var known := {layout = "kerala_coast", switches = {here.keys()[0]: false}}
	if _with("0", func(): return Off.explained(other, known)) != other: return "a state of this railway is blamed on the switch"
	var strange := {layout = "kerala_coast", switches = {"NOT_ON_THE_MAP": false}}
	if _with("1", func(): return Off.explained(other, strange)) != other: return "blamed on the switch with the line on"
	return true if _with("0", func(): return Off.explained(other, strange)).reason == Off.REASON else "not explained"
