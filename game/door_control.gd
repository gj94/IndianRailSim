extends RefCounted
## The player's door control (docs/doors.md). With the Automatic doors assist off,
## the doors of the train the player drives open and close only on O (controller A),
## and a call counts once they have been open Passengers.MIN_DOORS_OPEN seconds.
## The simulation does the rest (sim/passenger_service.gd); every other train,
## and the player's own while AI drives it or they ride as a passenger, keeps
## automatic doors.
const Passengers := preload("res://sim/passenger_service.gd")
const Assists := preload("res://game/assists.gd")
var game
var _warned_power := false
var _served_call := -1
var _checked_calls := -1
var _train_id := ""

func _init(owner) -> void:
	game = owner

## Whether the player's doors are manual now: the assist off, driving the train
## themselves (not AI), not seated as a passenger.
func manual() -> bool:
	if game.train == null or game.train.automatic: return false
	if game.has_method("_passenger_seated") and game._passenger_seated(): return false
	return not Assists.on("auto_doors")

## Each frame, before the world steps: tells the simulation whose doors are manual.
func update() -> void:
	var w = game.world
	if w == null: return
	var wanted: String = game.train.id if manual() else ""
	if w.door_control_train != wanted: w.door_control_train = wanted
	if game.train.id != _train_id:
		_train_id = game.train.id; _served_call = -1; _checked_calls = -1; _warned_power = false
	if wanted.is_empty(): return
	var doors: Dictionary = Passengers.door_state(w, game.train)
	if doors.is_empty(): return
	var tt = game.train.timetable
	# Power with the doors open: traction stays cut (the interlock); say why once.
	# (The interlock puts the handle back to brake every step, so ask for the request.)
	var asking: bool = game.train.controller > .05 or Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP)
	if game.controller != null and game.controller.drive_input() > 0: asking = true
	if doors.state != "closed" and asking:
		if not _warned_power:
			_warned_power = true
			game.hud.toast("Doors open: no traction until they are closed · " + _key() + " closes them")
	elif doors.state == "closed":
		_warned_power = false
	if doors.served and _served_call != int(doors.call):
		_served_call = int(doors.call)
		game.hud.toast("Stop at %s counted · close the doors when you are ready (%s)" % [doors.station, _key()])
	# A call left without its doors open long enough: say so once.
	if tt != null:
		var departed: int = 0
		for i in tt.stops.size():
			if tt.actual_departures[i] >= 0: departed = i + 1
		if _checked_calls < 0: _checked_calls = departed
		while _checked_calls < departed:
			var stop: Dictionary = tt.stops[_checked_calls]
			if stop.get("unserved", false):
				game.hud.toast("Stop at %s not counted: the doors were not open %d s" % [stop.name, roundi(Passengers.MIN_DOORS_OPEN)], true)
			_checked_calls += 1

## O / controller A: open the doors if they are shut, close them if they are open.
func toggle() -> void:
	if game.train == null: return
	if game.train.automatic or (game.has_method("_passenger_seated") and game._passenger_seated()):
		game.hud.toast("The doors are automatic while AI drives")
		return
	if Assists.on("auto_doors"):
		game.hud.toast("Doors are automatic · turn Automatic doors off in Assists to work them yourself")
		return
	var w = game.world
	w.door_control_train = game.train.id
	var doors: Dictionary = Passengers.door_state(w, game.train)
	var result: Dictionary
	if not doors.is_empty() and doors.state in ["opening", "open"]:
		result = Passengers.close_doors(w, game.train)
		if result.ok:
			var left: int = int(Passengers.door_state(w, game.train).get("left_behind", 0))
			game.hud.toast("Doors closing" + (" · %d left on the platform" % left if left > 0 else ""))
	else:
		result = Passengers.open_doors(w, game.train)
		if result.ok: game.hud.toast("Doors opening on the %s" % Passengers.door_state(w, game.train).get("side", "platform side"))
	if not result.ok: game.hud.toast(result.reason)

## What the driver's strip shows (game/hud_strip.gd): empty when nothing to show.
func hud_state() -> Dictionary:
	if game.world == null or game.world.door_control_train.is_empty(): return {}
	var doors: Dictionary = Passengers.door_state(game.world, game.train)
	if doors.is_empty() or not (doors.at_stop or doors.state != "closed"): return {}
	doors.key = _key()
	return as_shown(doors, game.train)

## `doors` as the strip words it. A train taken over at a call AI has served (every short drive begins
## so): the exchange ends by itself and the stop counts, so there is nothing to open or to close.
static func as_shown(doors: Dictionary, t: Train) -> Dictionary:
	var p := t.passengers
	if doors.served or p.get("visit", -1) != doors.call or Passengers.unserved(t, doors.call): return doors
	doors.served = true; doors.by_itself = true
	if doors.state == "closing" and p.phase != "closing": doors.state = "open"
	return doors

func _key() -> String:
	return "A" if game.controller != null and game.controller.controller_mode else "O"
