extends RefCounted
## What goes wrong on the railway: the player's choice, remembered on this PC, and how a new
## journey takes it (docs/disruptions/screens.md). None at first. Chosen on Home (Settings &
## controls) or in a journey (pause menu, Settings), where it counts at once.
const Control_ := preload("res://disruptions/control.gd")
const FILE := "user://disruptions.cfg"
const ORDER := ["none", "few", "bad"]
const TITLE := "Things that go wrong"
const HELP := {
	none = "Every day runs to plan, as before.",
	few = "Now and then something fails, one thing at a time, and the railway has to work round it. Once in a while it is your own engine, and you look for the fault.",
	bad = "About two troubles an hour, up to four at once: a day for patience. Your own engine can fail too, even for good, and you wait for help."}
const MORE := "Signals, points, trains and the line can fail. You are told what is wrong and what to do; the dispatcher gets every train through even if you do nothing, and time lost to a failure never counts against you."

static func words(mode: String) -> String: return str(Control_.CHOICES.get(mode, Control_.CHOICES.none))

static func chosen(path: String = FILE) -> String:
	var config := ConfigFile.new()
	config.load(path)
	var mode := str(config.get_value("disruptions", "mode", "none"))
	return mode if mode in ORDER else "none"

static func remember(mode: String, path: String = FILE) -> int:
	var config := ConfigFile.new()
	config.load(path)
	config.set_value("disruptions", "mode", mode)
	return config.save(path)

## A new journey begins on `w`: what the player chose, with a day of its own. {ok, reason}.
static func begin(w: RailWorld, mode: String) -> Dictionary:
	if w.disruptions != null or mode == "none": return {ok = true, reason = ""}
	return Control_.choose(w, {mode = mode, seed = randi(), own_train = true})

## Chosen in the middle of a journey. More or fewer from now on; "none" ends what goes on.
static func change(w: RailWorld, mode: String) -> Dictionary:
	return Control_.choose(w, {mode = mode, seed = w.disruptions.rng_seed if w.disruptions != null else randi(), own_train = true})

## The page of Home's settings (game/launch_home.gd show_settings).
static func build(home) -> void:
	const Look := preload("res://game/menu_theme.gd")
	home.settings_title.text = TITLE
	home.settings_status.text = "Counts for your next journey. A saved journey keeps what it was begun with.  B / Esc back"
	var now := chosen()
	for mode in ORDER:
		home._setting(words(mode) + (" · selected" if mode == now else ""), func():
			var result := remember(mode)
			home.show_settings("trouble"); home.focus_setting(words(mode)); home.preference_result(result))
		var help := Look.label(home.option_list, HELP[mode], 15, Look.MUTED); help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var more := Look.label(home.option_list, "\n" + MORE, 15, Look.MUTED); more.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
