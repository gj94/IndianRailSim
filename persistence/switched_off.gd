extends RefCounted
## A recorded day or a save made with the line into Chennai cannot be read when the line is switched off
## (TRAIN_GAME_CHENNAI_LINE=0). It is refused as any state of another railway is; this says why, in words that help.
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const REASON := "This needs tracks that are not on the map now: the line into Chennai is switched off (TRAIN_GAME_CHENNAI_LINE=0). Take that setting away and start the game again."

## What Snapshot.restore said of `saved`, with a better reason where the state has points that this railway lacks.
static func explained(result: Dictionary, saved) -> Dictionary:
	if result.ok or OS.get_environment("TRAIN_GAME_CHENNAI_LINE") != "0" or not saved is Dictionary: return result
	if saved.get("layout") != "kerala_coast" or not saved.get("switches") is Dictionary: return result
	var here: Dictionary = Kerala.build(saved.get("boundary_network", false) == true).graph.switches
	if saved.switches.keys().all(func(id): return here.has(id)): return result
	return {ok = false, reason = REASON}
