extends RefCounted
## Rakes that end at a station with a mapped yard go to that yard, changing ends
## at their platform first when it lies behind them (docs/ernakulam-chord.md, "The
## yard"). Ernakulam Jn's yard is entered from its north end: a rake that came in
## from the north or off the Kottayam leg changes ends (a multiple unit's driver
## walks to the other cab, a locomotive runs round: Reversal.default_minutes) and
## runs back out to the yard, as real rakes are drawn back to the yard there.
##
## Only stations listed in w.scenery.turn_yards (kerala_coast.gd _yard, with the
## Ernakulam chord on) are concerned; elsewhere nothing here runs.
const Berth := preload("res://sim/berth_clearance.gd")
const Policy := preload("res://sim/priority_dispatch.gd")

## The yard road `t` reaches after changing ends where it stands, when `choice`
## (depot_workings.choose, the way it faces) is not already one of its station's
## yard roads: {road, name, direction, s, distance} or {}.
static func offer(w, t: Train, choice: Dictionary) -> Dictionary:
	var yards: Dictionary = w.scenery.get("turn_yards", {})
	if yards.is_empty() or t.depot.get("turned", false) or t.speed > .01: return {}
	var here: String = Policy.station(w, t.path[0].edge).get("code", "")
	if not yards.has(here): return {}
	# (`turn_from`: at this station only rakes standing on these roads turn, kerala_coast.gd `turn_depots`.)
	var from: Array = w.scenery.get("turn_from", {}).get(here, [])
	if not from.is_empty() and not t.path[0].edge in from: return {}
	if not choice.is_empty() and str(choice.road) in yards[here]: return {}
	var tail: Dictionary = t.locate_behind(w.graph, t.length)
	if tail.is_empty(): return {}
	var occ: Dictionary = w.occupancy()
	var best := {}
	var shortest := INF
	for road: String in yards[here]:
		if w.depot_reservations.has(road) or occ.has(road): continue
		var entry: Dictionary = w.depots[road]
		if Berth.capacity(w, road, false) < t.length: continue
		var stop := {block = road, direction = entry.direction, s = Berth.marker(w, t, road, entry.direction, false)}
		var distance: float = w._stop_distance(tail.edge, -int(tail.dir), float(tail.s), stop, [])
		if distance < shortest and not w._only_round(tail.edge, -int(tail.dir), stop):
			shortest = distance
			best = {road = road, name = entry.name, direction = entry.direction, s = stop.s, distance = distance}
	return best

## Changes ends where the rake stands; the empty working starts after the change
## (depot_workings.update looks again once `release` has passed).
static func start(w, t: Train, turn: Dictionary) -> void:
	if not preload("res://sim/fouling.gd").may_turn(w, t) or not t.turn_back(w.graph, t.can_change_ends): return
	w.reversed_train(t)
	t.lookahead_cache = {}
	t.station_approach = {}
	t.eta_calls = {}
	t.forecast_calls = {}
	t.depot.turned = true
	# The yard road is kept for the rake while it changes ends (a quarter of an hour for a
	# run-round): another rake took the only road long enough meanwhile, and the turned
	# rake, the yard now ahead of it and full, ran empty to Thrissur's depot (6 Dec 2026;
	# every platform reaches the yard since the mapped north throat). depot_workings.choose
	# passes over other rakes' reservations only.
	w.depot_reservations[str(turn.road)] = t.id
	t.depot.release = w.clock_seconds() + preload("res://sim/reversal.gd").default_minutes(t) * 60.0
	t.status = "Service complete · changing ends for " + str(turn.name)
