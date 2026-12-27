extends "res://tools/prepare_timetable_variant.gd"
## A day's trial with the ring rule of tools/ring_guard.gd in the dispatcher: the arguments
## of tools/prepare_timetable_variant.gd. For trials only: the day a player gets is made and
## played with the dispatcher in `sim/`, which does not have the rule.
var _guarded := false

func observe_station_waits(w: RailWorld, held_id: String) -> void:
	if not _guarded:
		_guarded = true
		w.dispatcher()._planner = preload("res://tools/ring_guard.gd").new()
		print("RING GUARD on")
	super(w, held_id)
