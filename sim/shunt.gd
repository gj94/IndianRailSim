extends RefCounted
## The headshunt shunting move (docs/yards.md): an empty rake runs out of its
## platform into a yard's headshunt (shunting neck), reverses there and is
## propelled back into a yard road; and the opposite, to come out of the yard to
## the platform its service starts from.
##
## Only stations listed in w.scenery.shunt_yards (kerala_coast.gd _shunt_yard:
## Ernakulam Jn's coaching yard, Shoranur Jn's yard roads) are concerned;
## elsewhere nothing here runs. Each yard: {neck, neck_direction, roads, stock}.
##
## Both moves are ordinary signalled workings built on what was there:
## - **In** (depot_workings.update, after unloading): the empty-stock working gets
##   a call in between, at the neck, written as a reversing call (sim/reversal.gd):
##   terminal platform -> neck (`reverse`, `propel`) -> yard road.
## - **Out** (depot_starts.try_start): the rake stands on a yard road at its exit
##   signal and runs a working of its own, yard road -> neck (`reverse`, `propel`)
##   -> platform, while its service's timetable waits in `depot.service`; at the
##   platform it is the service again (RailWorld._timetable_turn -> arrived()).
## Routes, points and signals are the dispatcher's, as for any train. One move at
## a time has the neck: a rake with `depot.neck` and a working under way owns it,
## from the moment its working is made until it is stabled or at its platform. A
## move is offered only when the neck is free now, the yard road (in) or a platform
## (out) is free now, and every leg can be reached; otherwise the rake does what
## it did before (the other stabling roads, or the ordinary depot start), so no
## train ever waits for the neck on a running line or at a platform.
##
## The change of direction in the neck is time only: the rake is propelled back,
## so no locomotive runs round (the consist stays as it stands: `cab_end` flips).
const Berth := preload("res://sim/berth_clearance.gd")
const Reversal := preload("res://sim/reversal.gd")
const Timetable := preload("res://sim/timetable.gd")
const SNAPSHOT_TIMETABLE := ["departure","stops","index","at_stop","actual_arrivals","actual_departures","missed_stop","passenger_release"]
## Minutes in the neck before setting back: points and shunt signal for a
## propelled rake; a multiple unit's driver walks to the other cab.
const PROPEL_MINUTES := 3.0
## Seconds before its departure a service's rake leaves its yard road (besides
## the time in the neck); from EARLIEST before departure when the station has
## platforms to spare (the earliest any depot start is looked at, so the yard is
## asked before the other stabling roads); later than LATEST before departure
## (besides the time in the neck) the ordinary start is used: the move takes 9
## to 10 minutes of running at Ernakulam Jn, and its service must not leave late
## for it.
const LEAD := 900.0
const EARLIEST := 1800.0
const LATEST := 690.0
## The longest a terminated rake stands at its platform for the neck (wait()),
## looking again every WAIT_STEP seconds.
const MAX_WAIT := 420.0
const WAIT_STEP := 15.0
## keep_side(): until this long before its service's departure: 6 minutes in hand
## and about 5 for the run from the depot road to the platform. (It was 6 minutes in
## all, and a rake held out that long stood at its platform only as its train was
## due: at Ernakulam Jn M063's rake waited at the south fan 10:03-10:09 for its own
## side, shut by a rake coming out of the yard, with platforms 1 and 3 free, and
## reached platform 4 at 10:15, its booked departure; the day's first trial.)
const KEEP_SIDE_UNTIL := 660.0
## Average speed (m/min) a shunt leg is booked at.
const BOOKED_M_PER_MINUTE := 420.0

## The moves made since the program started, for trial audits (not world state):
## [clock seconds, station, "in" | "out", train id, yard road, platform].
static var made: Array = []

static func yard_of(w, code: String) -> Dictionary:
	return w.scenery.get("shunt_yards", {}).get(code, {})

static func neck_minutes(t: Train) -> float:
	return Reversal.CHANGE_ENDS_MINUTES if t.can_change_ends else PROPEL_MINUTES

## Whether the yard is for this rake (`stock`: "hauled" locomotive-hauled rakes,
## "units" multiple units, "any", or as in yard_turn.gd `takes`).
static func takes(yard: Dictionary, t: Train) -> bool:
	return preload("res://sim/yard_turn.gd").takes(yard, t)

## A move under way through this yard's neck (see above), or a train on it.
static func neck_busy(w, yard: Dictionary, active: Array, occupied: Dictionary) -> bool:
	if occupied.has(yard.neck): return true
	for other: Train in active:
		if str(other.depot.get("neck", "")) == str(yard.neck) and str(other.depot.get("phase", "")) in ["working", "positioning"]: return true
	return false

## Whether a rake out of a depot should hold out for a platform on its own side
## just now (priority_dispatch._highest_platform): a shunting move is under way at
## the station, which shuts that side's ladder for a minute or two at a time, and
## the rake's service is not due for KEEP_SIDE_UNTIL seconds yet. Without this the
## rake took the other side's main platform at once, and a through train then had
## to use the yard side, across the Kottayam leg's junction (Ernakulam Jn, M116
## and M002 in the first day trial: 13 minutes).
static func keep_side(w, t: Train, st: Dictionary) -> bool:
	var yard := yard_of(w, str(st.code))
	if yard.is_empty(): return false
	var departure: float = float(t.depot.service.departure) if t.depot.has("service") else float(t.timetable.departure)
	if w.clock_seconds() > departure - KEEP_SIDE_UNTIL: return false
	for other: Train in w.active_trains():
		if other != t and str(other.depot.get("neck", "")) == str(yard.neck) and str(other.depot.get("phase", "")) in ["working", "positioning"]: return true
	return false

## The call in the neck: {block, name, direction, s} with the reversal's marks.
static func neck_stop(w, t: Train, yard: Dictionary) -> Dictionary:
	var dir: int = int(yard.neck_direction)
	var stop := {block = str(yard.neck), name = "Headshunt", direction = dir, s = Berth.marker(w, t, str(yard.neck), dir, false),
		minutes_from_origin = 0.0, dwell_minutes = neck_minutes(t)}
	Reversal.mark(stop, t, neck_minutes(t))
	stop.propel = true
	return stop

## The yard road a terminated rake standing at its platform reaches through the
## neck now: {road, name, direction, s, distance, neck, to_neck} or {}.
static func offer(w, t: Train) -> Dictionary:
	if t.speed > .01 or t.path.size() != 1: return {}
	var here: String = preload("res://sim/priority_dispatch.gd").station(w, t.path[0].edge).get("code", "")
	var yard := yard_of(w, here)
	if yard.is_empty() or not takes(yard, t): return {}
	var neck: String = str(yard.neck)
	if Berth.capacity(w, neck, false) < t.length: return {}
	var occupied: Dictionary = w.occupancy()
	if neck_busy(w, yard, w.active_trains(), occupied): return {}
	var call := neck_stop(w, t, yard)
	var to_neck: float = w._stop_distance(t.path[0].edge, t.path[0].dir, t.head_s, call, [])
	if is_inf(to_neck) or w._only_round(t.path[0].edge, t.path[0].dir, call): return {}
	var best := {}
	for road: String in yard.roads:
		if w.depot_reservations.has(road) or occupied.has(road): continue
		var entry: Dictionary = w.depots[road]
		if Berth.capacity(w, road, false) < t.length: continue
		var stop := {block = road, direction = int(entry.direction), s = Berth.marker(w, t, road, int(entry.direction), false)}
		var distance: float = w._stop_distance(neck, int(call.depart_direction), float(call.depart_s), stop, [])
		if is_inf(distance) or w._only_round(neck, int(call.depart_direction), stop) or (not best.is_empty() and distance >= float(best.distance)): continue
		best = {road = road, name = str(entry.name), direction = int(entry.direction), s = stop.s, distance = distance, neck = neck, to_neck = to_neck}
	return best

## Whether a terminated rake that cannot be offered a move now should stand at
## its platform a little longer for the neck: only behind a move INTO the yard
## (which always ends: its road is reserved), with a yard road free for it, and
## for at most MAX_WAIT seconds in all. Never behind a rake coming out: that one
## may be waiting in the neck for a platform, this one's included.
static func wait(w, t: Train) -> bool:
	if t.speed > .01 or t.path.size() != 1: return false
	var here: String = preload("res://sim/priority_dispatch.gd").station(w, t.path[0].edge).get("code", "")
	var yard := yard_of(w, here)
	if yard.is_empty() or not takes(yard, t): return false
	var now: float = w.clock_seconds()
	if now - float(t.depot.get("neck_since", now)) >= MAX_WAIT: return false
	var neck: String = str(yard.neck)
	if Berth.capacity(w, neck, false) < t.length: return false
	var busy := false
	for other: Train in w.active_trains():
		if other == t or str(other.depot.get("neck", "")) != neck: continue
		var phase: String = str(other.depot.get("phase", ""))
		if phase == "positioning": return false
		if phase == "working": busy = true
	if not busy: return false
	var occupied: Dictionary = w.occupancy()
	var room := false
	for road: String in yard.roads:
		if not w.depot_reservations.has(road) and not occupied.has(road) and Berth.capacity(w, road, false) >= t.length: room = true
	if not room or not w._reaches(t.path[0].edge, t.path[0].dir, t.head_s, neck_stop(w, t, yard)): return false
	if not t.depot.has("neck_since"): t.depot.neck_since = now
	return true

## A platform road from which a terminating rake reaches its yard's neck running on:
## preferred for it (priority_dispatch._highest_platform), the running lines' own
## roads (1 and 2) excepted.
static func prefers(w, t: Train, st: Dictionary, road: String, dir: int) -> bool:
	return int(road.get_slice("_P", 1)) > 2 and leads_in(w, t, st, road, dir)

## Does a rake that ends on `road` running `dir` reach its yard's neck running on?
static func leads_in(w, t: Train, st: Dictionary, road: String, dir: int) -> bool:
	var yard := yard_of(w, str(st.code))
	if yard.is_empty() or dir != int(yard.neck_direction) or not takes(yard, t): return false
	return w._reaches(road, dir, w.graph.entry_s(road, dir), {block = str(yard.neck), direction = dir, s = Berth.marker(w, t, str(yard.neck), dir, false)})

## The same for any rake, at a station whose yard leaves its own points (`any_lane`): such a road is good to
## end on whichever running line it belongs to (depot_workings.terminal_road_compatible).
static func leads_on(w, st: Dictionary, road: String, dir: int) -> bool:
	var yard := yard_of(w, str(st.get("code", "")))
	if not yard.get("any_lane", false) or dir != int(yard.neck_direction): return false
	if not yard.has("led_from"): yard.led_from = {}
	if not yard.led_from.has(road):
		yard.led_from[road] = w._reaches(road, dir, w.graph.entry_s(road, dir), {block = str(yard.neck), direction = dir, s = w.graph.edges[yard.neck].length * .5})
	return yard.led_from[road]

## The empty-stock working into the yard through the neck (as depot_workings
## makes its own, with the call in the neck in between).
static func start(w, t: Train, plan: Dictionary) -> void:
	var yard := yard_of(w, str(w.depots[plan.road].station))
	w.depot_reservations[plan.road] = t.id
	var now: float = w.clock_seconds()
	var tt := Timetable.new()
	tt.departure = now
	var dir: int = t.path[0].dir
	var call := neck_stop(w, t, yard)
	call.minutes_from_origin = float(plan.to_neck) / BOOKED_M_PER_MINUTE + 1.0
	tt.stops = [{block = t.path[0].edge, name = "Terminal unloading", direction = dir, s = t.head_s, minutes_from_origin = 0.0, dwell_minutes = 0.0},
		call,
		{block = plan.road, name = plan.name, direction = int(plan.direction), s = float(plan.s),
			minutes_from_origin = float(call.minutes_from_origin) + float(call.dwell_minutes) + float(plan.distance) / BOOKED_M_PER_MINUTE + 1.0, dwell_minutes = 0.0}]
	tt.actual_arrivals.assign([now, -1.0, -1.0]); tt.actual_departures.assign([-1.0, -1.0, -1.0])
	t.timetable = tt
	t.depot.merge({road = plan.road, name = plan.name, direction = int(plan.direction), s = float(plan.s), distance = float(plan.distance), neck = str(plan.neck), shunt = true}, true)
	t.depot.phase = "working"
	t.depot.was_automatic = t.automatic; t.automatic = true; t.dispatch_priority = preload("res://sim/depot_starts.gd").EMPTY_PRIORITY
	t.status = "Empty stock to " + str(plan.name) + " by the headshunt"
	made.append([now, str(w.depots[plan.road].station), "in", t.id, str(plan.road), str(tt.stops[0].block)])
	w.dispatch_holds.erase(t.id)
	w.dispatcher().platform_preferences.erase(t.id)

## Puts a service whose departure is near on a yard road, to come out to a
## platform through the neck, if it can now. `st`: its origin station; `dir`:
## the direction it leaves in. Returns true when it did.
##
## The rake always comes into its platform from the neck, propelled. A service that
## leaves away from the neck then has its locomotive brought to the front (time only,
## arrived()); one that leaves towards the neck (Ernakulam Jn's southbound trains) is
## a locomotive-hauled rake whose locomotive, at the neck end, already leads that way:
## the rake only turns round where it stands (`depot.turn`). Multiple units do not
## come out that way (their driver would walk through the train twice); they start
## as before. (Before 6 Dec 2026, next/yarduse, only services leaving away from the
## neck came out of the yard; Ernakulam Jn's southbound expresses came from the yard
## at D across the north throat and the rake of M069 found no road there that held it:
## it appeared at platform 1 when that was clear, 20 min late, in the merged day.)
static func try_start(w, t: Train, st: Dictionary, dir: int, seen: Dictionary) -> bool:
	var yard := yard_of(w, str(st.code))
	if yard.is_empty() or not takes(yard, t): return false
	var approach: int = -int(yard.neck_direction)
	var turn: bool = dir != approach
	if turn and t.can_change_ends: return false
	# Not while the day is being assembled (the world has not stepped): whoever
	# builds it reads every service's own timetable first (trial tools, packs).
	if w.time <= 0.0: return false
	var now: float = w.clock_seconds()
	var lead: float = LEAD + neck_minutes(t) * 60.0
	var departure: float = t.timetable.departure
	if now < departure - EARLIEST or now > departure - LATEST - neck_minutes(t) * 60.0: return false
	var early: bool = now < departure - lead
	var Life := preload("res://sim/service_lifecycle.gd")
	var DepotStarts := preload("res://sim/depot_starts.gd")
	var occupied: Dictionary = Life.seen_occupancy(w, seen)
	if neck_busy(w, yard, Life.seen_active(w, seen), occupied): return false
	# Towards the neck only when the station's own depot behind the train has no road for
	# the rake now (_depot_has_room): such a move holds the neck 10-15 minutes, and with every
	# southbound express coming out this way the yard's own moves waited for the neck (the
	# merged day to 15:00: 19 Ernakulam Jn starters over 3 min late against 14, rakes in 9
	# against about 20).
	if turn and _depot_has_room(w, t, st, dir, seen): return false
	var neck: String = str(yard.neck)
	if Berth.capacity(w, neck, false) < t.length or Life.reserved(w, seen, neck): return false
	var needed: int = DepotStarts.SPARE_PLATFORMS + 1 if early else 1
	var free: Array = DepotStarts._free_platforms(w, st, t, seen, needed)
	if free.size() < needed: return false
	# The booked platform when the rake can have it, then the highest-numbered.
	var booked: String = str(t.timetable.stops[0].block)
	free.sort_custom(func(a, b): return (a == booked) if (a == booked) != (b == booked) else DepotStarts._number(a) > DepotStarts._number(b))
	var future = w.dispatcher().future_clearances
	var call := neck_stop(w, t, yard)
	var following: Dictionary = t.timetable.stops[1]
	for platform: String in free:
		var s: float = Berth.marker(w, t, platform, approach)
		if not Berth.fits(w, t, platform, s, approach): continue
		var from_neck: float = w._stop_distance(neck, int(call.depart_direction), float(call.depart_s), {block = platform, direction = approach, s = s}, [])
		if is_inf(from_neck) or w._only_round(neck, int(call.depart_direction), {block = platform, direction = approach, s = s}): continue
		if not w._reaches(platform, dir, w.graph.entry_s(platform, dir), following): continue
		for road: String in yard.roads:
			if occupied.has(road) or w.depot_reservations.has(road) or not future.owner(road).is_empty(): continue
			if Berth.capacity(w, road, false) < t.length or Life.reserved(w, seen, road): continue
			var sig: Dictionary = w.signals[road + "-X"]
			var at: float = float(sig.s) - int(sig.dir) * Berth.SIGNAL_MARGIN
			var to_neck: float = w._stop_distance(road, int(sig.dir), at, call, [])
			if is_inf(to_neck) or w._only_round(road, int(sig.dir), call): continue
			# Asked last, for it is the dear one (28 Dec 2026: asked before the roads, it was made every
			# second for minutes while no road was free). It does not ask which road: the same for all.
			if not w.dispatcher()._planner.way_out.shut_in(w, w.dispatcher()._planner, t, platform).is_empty(): break
			_start_out(w, t, {road = road, at = at, dir = int(sig.dir), neck = neck, call = call, to_neck = to_neck, platform = platform, s = s, from_neck = from_neck, direction = approach, turn = turn})
			return true
	return false

## Whether the ordinary depot start could put this rake out now: a road of the
## station's depot behind it free and holding it, with a way to a free platform that
## holds it and leads to its next call (depot_starts._plan). (A free road alone is not
## enough: at 09:40 in the merged day the yard at D had two roads free for M069's rake
## and no way from them to a platform it could have.)
static func _depot_has_room(w, t: Train, st: Dictionary, dir: int, seen: Dictionary) -> bool:
	const DepotStarts := preload("res://sim/depot_starts.gd")
	var roads: Array = DepotStarts.exits(w, str(st.code), dir)
	return not roads.is_empty() and not DepotStarts._plan(w, t, st, roads, dir, false, seen).is_empty()

static func _start_out(w, t: Train, plan: Dictionary) -> void:
	var call: Dictionary = plan.call
	call.minutes_from_origin = float(plan.to_neck) / BOOKED_M_PER_MINUTE + 1.0
	plan.calls = [call]
	plan.run = plan.from_neck
	begin_out(w, t, plan, " by the headshunt")

## The rake stands on its yard road and runs to its platform, by `calls` on the way (the
## neck, or none for one that changes ends at the platform, sim/yard_turn.gd).
static func begin_out(w, t: Train, plan: Dictionary, how: String) -> void:
	var service = t.timetable
	var origin: Dictionary = service.stops[0]
	var now: float = w.clock_seconds()
	w.place_train(t, plan.road, float(plan.at), int(plan.dir))
	var tt := Timetable.new()
	tt.departure = now
	var left: float = float(plan.calls[-1].minutes_from_origin) + float(plan.calls[-1].dwell_minutes) if not plan.calls.is_empty() else 0.0
	tt.stops = [{block = plan.road, name = str(w.depots[plan.road].name), direction = int(plan.dir), s = float(plan.at), minutes_from_origin = 0.0, dwell_minutes = 0.0}]
	tt.stops.append_array(plan.calls)
	tt.stops.append({block = plan.platform, name = str(origin.name), direction = int(plan.direction), s = float(plan.s),
		minutes_from_origin = left + float(plan.run) / BOOKED_M_PER_MINUTE + 1.0, dwell_minutes = 0.0})
	tt.actual_arrivals.assign([now]); tt.actual_departures.assign([-1.0])
	for i in tt.stops.size() - 1:
		tt.actual_arrivals.append(-1.0); tt.actual_departures.append(-1.0)
	# The service's own timetable waits as plain data (it is saved with the train).
	var kept := {}
	for key in SNAPSHOT_TIMETABLE: kept[key] = service.get(key)
	t.depot = {phase = "positioning", shunt = true, neck = str(plan.get("neck", "")), road = str(plan.road), service = kept.duplicate(true),
		booked = str(origin.block), booked_s = float(origin.s), priority = t.dispatch_priority, since = now}
	if str(plan.get("neck", "")).is_empty(): t.depot.erase("neck"); t.depot.erase("shunt")
	if bool(plan.get("turn", false)): t.depot.turn = true
	t.timetable = tt
	w.dispatcher().starting_soon.clear()
	t.speed = 0.0
	t.controller = -1.0
	t.eta_calls = {}
	t.forecast_calls = {}
	t.lookahead_cache = {}
	t.station_approach = {}
	t.dispatch_priority = preload("res://sim/depot_starts.gd").EMPTY_PRIORITY
	t.lifecycle = "active"
	t.status = "Empty stock from " + str(w.depots[plan.road].name) + how
	made.append([now, str(w.depots[plan.road].station), "out", t.id, str(plan.road), str(plan.platform)])

## What choosing a platform for a train that stops costs when a rake coming out of the
## yard is running to it (priority_dispatch.choose_platform): more than the forecast's
## own road is worth, so it is taken only when no other will do. Arrivals took the
## platforms rakes had come out for: the rake of M093 (Ernakulam Jn, 20:30) stood in
## the headshunt 20:12-20:27 while M013 and L088 took platforms 4 and 2 (the only ones
## that hold it), and with the neck held the rake of M103 could not come out by it and
## left the south fan 19.7 min late (the first day trial).
const TARGET_COST := 500.0
static func targets(w, code: String) -> Dictionary:
	var result := {}
	if yard_of(w, code).is_empty() and not w.scenery.get("turn_starts", {}).has(code): return result
	for other: Train in w.active_trains():
		if coming_out(other) and str(other.depot.get("phase", "")) == "positioning" and other.timetable != null and not other.timetable.stops.is_empty():
			var road := target(other)
			if road.begins_with(code + "_"): result[road] = true
	return result

## A rake coming out through the neck (its service's timetable waits meanwhile).
static func coming_out(t: Train) -> bool:
	return t.depot.has("service")

## The platform a rake coming out through the neck is running to.
static func target(t: Train) -> String:
	return str(t.timetable.stops[-1].block)

## The service's second call, for the platform choice of a rake coming out.
static func following(t: Train) -> Dictionary:
	return t.depot.service.stops[1]

## The rake has stopped at its platform: it is its service again, its origin the
## road it stands on. (Called from RailWorld._timetable_turn, before the working's
## completion could be taken for the service's.)
static func arrived(w, t: Train) -> void:
	if not coming_out(t) or t.timetable == null or not t.timetable.complete(): return
	# Leaving towards the neck: the rake turns round where it stands; its locomotive, at
	# the neck end since it was propelled in, now leads (the cab end flips with the head).
	var turn: bool = bool(t.depot.get("turn", false))
	if turn:
		# Run in from a yard ahead (sim/yard_turn.gd): it changes ends as a train that ends there
		# does, the driver walking to the other cab or the locomotive running round.
		var propelled: bool = t.depot.has("neck")
		if not propelled and w.clock_seconds() < float(t.timetable.actual_arrivals[-1]) + Reversal.default_minutes(t) * 60.0:
			t.status = "Changing ends for booked departure"
			return
		if t.speed > .01 or not preload("res://sim/fouling.gd").may_turn(w, t) or not t.turn_back(w.graph, propelled or t.can_change_ends): return
		w.reversed_train(t)
	var service := Timetable.new()
	for key in SNAPSHOT_TIMETABLE:
		if key in ["actual_arrivals", "actual_departures"]: service.get(key).assign(t.depot.service[key])
		else: service.set(key, t.depot.service[key])
	var origin: Dictionary = service.stops[0]
	origin.block = t.path[0].edge
	origin.s = t.head_s
	origin.direction = t.path[0].dir
	service.index = 0
	service.at_stop = true
	service.missed_stop = false
	service.actual_arrivals[0] = w.clock_seconds()
	t.timetable = service
	w.dispatcher().starting_soon.clear()
	# Propelled in, leaving away from the neck: the train's own locomotive comes onto the front (time only).
	if not t.can_change_ends and not turn: t.cab_end = 3 - t.cab_end
	t.dispatch_priority = int(t.depot.priority)
	t.depot.clear()
	t.eta_calls = {}
	t.forecast_calls = {}
	t.lookahead_cache = {}
	t.station_approach = {}
	t.status = "Preparing for booked departure"
