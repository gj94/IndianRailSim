extends RefCounted
## The driver's prompt at a booked reversal (docs/reversing.md). An AI train changes ends
## by itself on arriving; the player's does not: until they press R the call is not made
## and moving off is not a departure. Says so once on arriving, and again when the driver
## asks for power with the turn still to make.
const Reversal := preload("res://sim/reversal.gd")
const REMIND_SECONDS := 8.0
var game
var _told := ""
var _quiet := 0.0

func _init(owner) -> void:
	game = owner

## The text to show now, or "" (pure: tested without a HUD).
static func text(train, asking: bool, told: bool) -> String:
	if train == null or train.automatic: return ""
	var tt = train.timetable
	if not Reversal.pending(tt) or train.speed > .1: return ""
	var station := str(tt.stops[tt.index].get("name", "this station"))
	if not told: return "%s: this train reverses here · change ends (R) before you leave" % station
	if asking: return "Change ends first (R): booked reversal at %s" % station
	return ""

func update(delta: float) -> void:
	_quiet = maxf(0.0, _quiet - delta)
	var train = game.train
	if train == null or train.timetable == null: return
	var key := "%s:%d" % [train.id, train.timetable.index]
	var asking: bool = train.controller > .05 or Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP)
	if game.controller != null and game.controller.drive_input() > 0: asking = true
	var told := key == _told
	if told and _quiet > 0.0: return
	var line := text(train, asking, told)
	if line.is_empty(): return
	_told = key
	_quiet = REMIND_SECONDS
	game.hud.toast(line, true)
