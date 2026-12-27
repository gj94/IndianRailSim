extends RefCounted
## Chaos on the player's route, as the screens know it (docs/chaos-screens.md): the level chosen
## with a service and remembered on this PC, its words, how a journey takes it, and what the
## journey report keeps of it. What happens, where and when: disruptions/chaos.gd. In the cab
## nothing is called chaos: there it is simply the railway.
const Control_ := preload("res://disruptions/control.gd")
const Core := preload("res://disruptions/chaos.gd")
const Choice := preload("res://game/disruption_choice.gd")
const FILE := "user://disruptions.cfg"   # section "chaos", beside game/disruption_choice.gd's
const META := "chaos_level"              # the start screen hands the level on in the tree (game/launch.gd)
const NOW := "chaos_now"                 # and the developer start a kind to put ahead at once
const RESTART := "launch_chaos"
const ORDER := Core.ORDER
const TITLE := "Chaos on your route"
const HELP := {
	off = "Nothing is put in your way.",
	light = "Now and then the line ahead is blocked or slow, half an hour at most: men at work, rocks, water, a tree, cattle, a red signal, stuck points.",
	steady = "Every few hours the line ahead is blocked or slow, half an hour at most: men at work, rocks, water, a tree, cattle, a red signal, stuck points.",
	full = "Trouble again and again, half an hour each at most, and at least once: men at work, rocks, water, a tree, cattle, a red signal, stuck points."}

## "Full", not "Full chaos": the word stands after "Chaos" wherever it is shown.
static func words(level: String) -> String: return str(Core.LEVELS.get(level, {}).get("words", level.capitalize())).trim_suffix(" chaos")
## The sentence under the choice; "Things that go wrong" (game/disruption_choice.gd) counts only without chaos.
static func sentence(level: String) -> String:
	var other := Choice.chosen()
	if other == "none": return HELP[level]
	return "Only what you chose under \"Things that go wrong\": %s." % Choice.words(other).to_lower() if level == "off" else HELP[level] + " \"Things that go wrong\" then rests."
static func about(minutes: float, level: String) -> String: return Core.about(minutes, level)

## A service's booked running time in minutes, first departure to last arrival.
static func booked(calls: Array) -> float:
	return maxf(0.0, float(calls[-1].arrival) - float(calls[0].departure)) / 60.0 if calls.size() > 1 else 0.0

static func chosen(path: String = FILE) -> String:
	var config := ConfigFile.new()
	config.load(path)
	var level := str(config.get_value("chaos", "level", "off"))
	return level if level in ORDER else "off"

static func remember(level: String, path: String = FILE) -> int:
	var config := ConfigFile.new()
	config.load(path)
	if str(config.get_value("chaos", "level", "off")) == level: return OK
	config.set_value("chaos", "level", level)
	return config.save(path)

## The pause menu's Settings, in a journey that has chaos.
static func journey_words(level: String) -> String: return "Chaos: %s, for this journey" % words(level)
const JOURNEY := "Every trouble is over within half an hour, and time lost to it never counts against you.\n\nEnding it clears the line at once, for all trains, and for good on this journey."

# --- In a journey ---------------------------------------------------------------------

## The chaos of this railway (contract: docs/chaos-contract.md "Core"), or null.
static func of(w):
	return w.disruptions.get("chaos") if w != null and w.disruptions != null else null
## Whether chaos put this run on the railway.
static func ours(run) -> bool: return str(run.kind().id()).begins_with("chaos_")

static func level_of(w) -> String:
	var chaos = of(w)
	return str(chaos.level) if chaos != null else "off"

## `--chaos-seed=N` repeats one journey's chaos; else each start draws anew.
static func seed_value() -> int:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--chaos-seed="): return int(argument.trim_prefix("--chaos-seed="))
	return randi()

## `empty`: nothing drawn, for put().
static func begin(w: RailWorld, level: String, service: String, empty: bool = false) -> Dictionary:
	return Control_.choose(w, {mode = "chaos", level = level, seed = seed_value(), service = service, empty = empty})

## Developer start: `kind[@metres]` ahead of this train at once.
static func put(w: RailWorld, train: String, what: String) -> Dictionary:
	var kind := what.get_slice("@", 0)
	return of(w).put(kind if kind.begins_with("chaos_") else "chaos_" + kind, train, float(what.get_slice("@", 1)) if "@" in what else 3000.0)

static func end(w: RailWorld) -> Dictionary: return Control_.choose(w, {mode = "none"})

## What the start asked for, once.
static func taken(tree: SceneTree, key: String, fallback: String = "") -> String:
	if not tree.has_meta(key): return fallback
	var value := str(tree.get_meta(key))
	tree.remove_meta(key)
	return value

## What was drawn, came and was dropped, and whom it held, for the journey report; {} without chaos,
## or when the train is not the one it was chosen for.
static func account(w, train: String) -> Dictionary:
	var chaos = of(w)
	if chaos == null or str(chaos.service) != train: return {}
	return chaos.account().duplicate(true)
