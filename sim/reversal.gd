extends RefCounted
## A service that reverses at a call and carries on as the same train
## (docs/reversing.md). The call is written `reverse: true`; its `direction` is
## the direction the train arrives in, and it leaves the other way. At the call
## the train changes ends: a multiple unit or a push-pull rake has its driver
## walk to the other cab (Train.cab_end changes); a locomotive-hauled rake has its
## locomotive run round, so the locomotive leads again at the new front (the cab
## end stays). The change takes at least the stock's reversal time, booked as the
## call's dwell.
##
## What a reversing stop carries (Timetable.configure), all saved with the stop:
##   reverse = true, reverse_minutes,
##   arrive_direction / arrive_s: the arrival direction and stopping marker,
##   depart_direction / depart_s: the way out and where the new head stands
##     (the old tail, a train's length back from the marker),
##   reversed: set when the train has changed ends; `direction` and `s` then
##     become the departure's (the train's head stands there facing that way), so
##     everything that reads the call while the train stands at it sees the way out.

## Minutes to change ends: a multiple unit or push-pull rake (the driver walks to
## the other cab, brake test) and a locomotive run-round (uncouple, run round on
## the next road, couple, brake test). Real Indian Railways practice: about 5 min
## for a MEMU/EMU, 15-20 for a run-round. A service or a call can book its own
## (`reverse_minutes`).
const CHANGE_ENDS_MINUTES := 5.0
const RUN_ROUND_MINUTES := 15.0

static func default_minutes(t: Train) -> float:
	return CHANGE_ENDS_MINUTES if t.can_change_ends else RUN_ROUND_MINUTES

## Marks a configured stop (Timetable.configure) as a reversal of `t`.
static func mark(stop: Dictionary, t: Train, minutes: float) -> void:
	stop.reverse = true
	stop.reverse_minutes = minutes
	stop.reversed = false
	stop.arrive_direction = int(stop.direction)
	stop.arrive_s = float(stop.s)
	stop.depart_direction = -int(stop.direction)
	stop.depart_s = float(stop.s) - int(stop.direction) * t.length

## A reversal still to be made at this call.
static func is_reversal(stop: Dictionary) -> bool:
	return stop.get("reverse", false) and not stop.get("reversed", false)

## The timetable stands at a reversing call whose change of ends is still to come.
static func pending(tt) -> bool:
	return tt != null and tt.at_stop and tt.index < tt.stops.size() and is_reversal(tt.stops[tt.index])

## Where the train leaves a call from: {block, direction, s} (the way out of a
## reversing call, otherwise the call itself).
static func leaving(stop: Dictionary) -> Dictionary:
	if is_reversal(stop):
		return {block = stop.block, direction = int(stop.get("depart_direction", stop.direction)), s = float(stop.get("depart_s", stop.s))}
	return {block = stop.block, direction = int(stop.direction), s = float(stop.s)}

## The way `t` leaves station `st` when it comes in running `direction`: the
## other way when its next call there is a reversal still to be made.
static func out_direction(t: Train, st: Dictionary, direction: int) -> int:
	var tt = t.timetable
	if tt == null or not tt.has_method("reverses") or not tt.reverses(): return direction
	var code: String = str(st.get("code", ""))
	for i in range(tt.index, tt.stops.size()):
		var stop: Dictionary = tt.stops[i]
		if preload("res://sim/line_frames.gd").call_code(stop) == code: return -direction if is_reversal(stop) else direction
	return direction

## A road a train arriving in `dir` can reverse on towards `following` (a stop):
## worked both ways, and the following call reachable from where its new head
## will stand. The dispatcher asks it of every road it offers a reversing train.
static func serves(w, t: Train, road: String, dir: int, following: Dictionary) -> bool:
	if not w.graph.allows(road, -dir): return false
	var marker: float = preload("res://sim/berth_clearance.gd").marker(w, t, road, dir)
	return w._leads(t, road, -dir, marker - dir * t.length, following)

## The dispatcher moved a reversing call to another road (or another marker):
## where the train will stand and leave from move with it.
static func moved(stop: Dictionary, t: Train) -> void:
	if not is_reversal(stop): return
	stop.arrive_s = float(stop.s)
	stop.depart_s = float(stop.s) - int(stop.direction) * t.length

## Changes ends at a reversing call (an AI train on its arrival, the player's on
## the change-ends command). The train stands; its head becomes its tail.
## Returns false when there is nothing to do or the train is moving.
static func change_ends(w, t: Train) -> bool:
	var tt = t.timetable
	if not pending(tt) or t.speed > .01: return false
	var stop: Dictionary = tt.stops[tt.index]
	if t.path[0].edge != stop.block or t.path[0].dir != int(stop.direction): return false
	if not preload("res://sim/fouling.gd").may_turn(w, t): return false
	# In a headshunt the rake is propelled back (`propel`, sim/shunt.gd): the consist
	# stays as it stands, no locomotive runs round.
	if not t.turn_back(w.graph, t.can_change_ends or bool(stop.get("propel", false))): return false
	stop.reversed = true
	stop.direction = t.path[0].dir
	stop.s = t.head_s
	# Kept decisions about the way in are void the other way.
	t.lookahead_cache = {}
	t.station_approach = {}
	t.eta_calls = {}
	t.forecast_calls = {}
	w.reversed_train(t)
	return true
