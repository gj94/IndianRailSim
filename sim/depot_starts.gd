extends RefCounted
## Services that start on the map come out of a depot (Job C Stage 2, rule
## `depot_starts`). Before departure the empty rake is put on a depot road behind
## its departure direction, one with an exit signal, and runs from there to the
## highest-numbered free passenger platform as an empty move of the lowest
## priority. It is the service's own train: its call 0 moves to that platform and
## the train runs to it like any call (index 0, not yet at the stop), so the
## booked departure, the saved state and the audit stay as they are.
##
## When: LEAD before departure, which leaves several minutes in hand for a move of
## about two kilometres; EARLY_LEAD when the station keeps SPARE_PLATFORMS other
## platforms free anyway. With no depot road or platform by PREPARATION before
## departure (service_lifecycle), the service appears at its booked platform as
## before. Kottayam and Aluva have no depot and portal entries come in from beyond
## the map: both are left as they are.
const Berth := preload("res://sim/berth_clearance.gd")
const Policy := preload("res://sim/priority_dispatch.gd")
const LEAD := 720.0
const EARLY_LEAD := 1200.0
## A depot whose way out crosses a single line (Thiruvananthapuram Central's south
## depot, Alappuzha's): the rake waits there for a gap in the line's traffic at
## the lowest priority, so it comes out earlier (2 Dec 2026: S030's rake waited 30
## minutes for the Nemom line and left 26 minutes late).
const SINGLE_LINE_LEAD := 1200.0
const SINGLE_LINE_EARLY_LEAD := 1800.0

## [lead, early lead] for a rake coming out of one of `roads`.
static func leads(w, roads: Array) -> Array:
	if not w.scenery.has("depot_exit_single"):w.scenery.depot_exit_single = {}
	var known: Dictionary = w.scenery.depot_exit_single
	for road: String in roads:
		if not known.has(road):
			known[road] = w.route_options(road + "-X").any(func(option): return option.edges.any(func(e): return w.single_line_sections.has(e.edge)))
		if known[road]:return [SINGLE_LINE_LEAD, SINGLE_LINE_EARLY_LEAD]
	return [LEAD, EARLY_LEAD]
const SPARE_PLATFORMS := 2
## Rule own_lead (28 Dec 2026): OWN_LEAD more than the lead, a rake comes out also where fewer platforms
## than SPARE_PLATFORMS are spare, to a free road on which no train is booked to call or to start before it
## leaves, its own first. At a full terminus every rake had the short lead and shared one way out: at Kollam
## it took 6 to 20 min (one in ten over 15), and 15 of 53 left late for want of their rake. Asked every
## OWN_ASK seconds (the calls ahead of every train are looked through).
const OWN_LEAD := 360.0
const OWN_ASK := 10
## The lowest priority on the map, as the empty workings into a depot.
const EMPTY_PRIORITY := 15

static func positioning(t: Train) -> bool:
	return t.depot.get("phase", "") == "positioning"

static func enabled(w) -> bool:
	return w.dispatcher().rules.get("depot_starts", false)

## Depot roads at `code` with an exit signal, for a train leaving in `dir`: the
## depot lies behind it, so its trains go in towards the buffer the other way.
static func exits(w, code: String, dir: int) -> Array:
	var result: Array = []
	for road: String in w.depots:
		var entry: Dictionary = w.depots[road]
		if entry.get("shunt", false): continue # a yard behind a headshunt: sim/shunt.gd
		if entry.station == code and int(entry.direction) == -dir and w.signals.has(road + "-X"): result.append(road)
	return result

## Stations with a depot, for the terminal platform choice.
static func depot_station(w, code: String) -> bool:
	if not w.scenery.has("depot_stations"):
		var codes := {}
		for road: String in w.depots: codes[w.depots[road].station] = true
		w.scenery.depot_stations = codes
	return w.scenery.depot_stations.has(code)

## Puts a service whose departure is near on a depot road, if it can start from
## one now. Returns true when it did.
static func try_start(w, t: Train, seen = null) -> bool:
	if seen == null: seen = {}
	if not enabled(w) or t.timetable == null: return false
	var origin: Dictionary = t.timetable.stops[0]
	if origin.has("boundary"): return false
	var st: Dictionary = Policy.station(w, origin.block)
	if st.is_empty() or st.get("through_halt", false): return false
	# Out of a yard through its headshunt, when that move can be made now (sim/shunt.gd).
	if w.scenery.has("shunt_yards") and preload("res://sim/shunt.gd").try_start(w, t, st, int(origin.direction), seen): return true
	# Out of a mapped yard ahead of it, to change ends at the platform (sim/yard_turn.gd).
	if w.scenery.has("turn_starts") and preload("res://sim/yard_turn.gd").try_start(w, t, st, int(origin.direction), seen): return true
	var roads := exits(w, st.code, int(origin.direction)).filter(func(r): return preload("res://sim/yard_turn.gd").takes(w.depots[r], t))
	if roads.is_empty(): return false
	var lead := leads(w, roads)
	if w.clock_seconds() < t.timetable.departure - float(lead[1]): return false
	var early: bool = w.clock_seconds() < t.timetable.departure - float(lead[0])
	var own: bool = early and w.dispatcher().rules.get("own_lead", false) and w.clock_seconds() >= t.timetable.departure - float(lead[0]) - OWN_LEAD and roundi(w.clock_seconds()) % OWN_ASK == 0
	var plan := _plan(w, t, st, roads, int(origin.direction), early, seen, own)
	if plan.is_empty(): return false
	_start(w, t, plan)
	return true

## A platform road nobody is using or about to use, and the free platform roads.
## What it reads of the railway comes from `seen` (service_lifecycle.gd). Fewer
## than `needed` free roads are as good as none to the caller, so the locked
## routes are looked at only once that many roads pass every other test (perf:
## each test is the one made before, and when the list is made it is the same).
static func _free_platforms(w, st: Dictionary, t: Train, seen: Dictionary, needed: int = 1) -> Array:
	var Life := preload("res://sim/service_lifecycle.gd")
	var occupied: Dictionary = Life.seen_occupancy(w, seen)
	var calling: Dictionary = Life.seen_calling(w, seen)
	var future = w.dispatcher().future_clearances
	var unlocked: Array = []
	for road: String in st.platform_tracks:
		if st.platform_details.get(road, {}).get("platform_width", 0) <= 0: continue
		if occupied.has(road) or _called(calling, road, t, w, seen): continue
		if not future.owner(road).is_empty(): continue
		if kept_for_start(w, road, t, seen): continue
		unlocked.append(road)
	if unlocked.size() < needed: return []
	var free: Array = []
	for road: String in unlocked:
		if not Life.reserved(w, seen, road): free.append(road)
	return free

## Whether `road` is kept for a service not yet on the map that leaves from it
## before t, within KEEP_FOR seconds: a rake out of a depot does not take it (here
## and in priority_dispatch._highest_platform). Such a service starts on its booked
## road, out of a depot or in place, and some have no other: at Shoranur the
## Nilambur trains start only from the platform 1 road (SRR_P8), and the rake of
## L203 (17:45 to Coimbatore) came out of the depot onto it at 17:30, so L213 (17:34
## to Nilambur Road) could not appear there until L203 had left: 13 min late (the
## same in the shunting-off day). `seen`: the lifecycle's cache, or null.
const KEEP_FOR := 720.0
static func kept_for_start(w, road: String, t: Train, seen = null) -> bool:
	var rows: Array
	if seen != null and seen.has("kept_starts"):
		rows = seen.kept_starts
	else:
		rows = []
		var now: float = w.clock_seconds()
		for other: Train in w.trains.values():
			if other.lifecycle != "scheduled" or other.timetable == null or other.timetable.stops.is_empty(): continue
			if other.timetable.departure - now > KEEP_FOR: continue
			var origin: Dictionary = other.timetable.stops[0]
			if origin.has("boundary"): continue
			rows.append([other.timetable.departure, str(origin.block), other])
		if seen != null: seen.kept_starts = rows
	if rows.is_empty(): return false
	var mine: float = float(t.depot.service.departure) if t.depot.has("service") else float(t.timetable.departure)
	for row: Array in rows:
		if row[1] == road and row[2] != t and (float(row[0]) < mine or (float(row[0]) == mine and str(row[2].id) < t.id)): return true
	return false

## Whether an active service other than t calls next at `road`. Several lines
## only: one that is near (within CALL_NEAR of the road by the track, or with no
## way found). A train's next call is its booked platform however far off it is: a
## superfast from Kottayam "called" at Ernakulam Jn's platform 2 from 60 km out,
## and so did every train of the Kottayam line in turn, so that platform was
## never free for a rake and the trains for Kottayam, which only platforms 2 and
## 3 take, came out one behind another for platform 3 alone (the new day, 6 Dec
## 2026: S031 out of the depot 6 minutes after its time and M101 24, with
## platform 2 empty and two depot roads free; M101 left 36 to 42 minutes late).
## Rule near_call (28 Dec 2026): the same at every other station for a train that is not booked there
## before t leaves either. At Kollam S118's rake waited 9 min in the depot with platform 3 free, for a
## mail 28 km off that was booked there after S118 had left, and with platform 6 kept for one 52 km off.
const CALL_NEAR := 12000.0
static func _called(calling: Dictionary, road: String, t: Train, w = null, seen = null) -> bool:
	var frames: Array = w.scenery.get("frames", []) if w != null else []
	var several: bool = not frames.is_empty() and frames[0].has("net")
	# And only at a station where one of the new single lines begins (Ernakulam Jn,
	# Shoranur): with it at every depot station the delayed trial's morning changed
	# on the coast and stopped at 08:57 (two stations of its single line full with
	# trains facing each other); the coast's own stations keep their rule.
	if several:
		if not seen.has("near_station"): seen.near_station = {}
		var code: String = road.get_slice("_P", 0)
		if not seen.near_station.has(code):
			var planner = w.dispatcher()._planner
			var st: Dictionary = Policy.station(w, road)
			var new_line := false
			if not st.is_empty():
				for a: Dictionary in planner._adjacent_sections(w, st):
					if not planner.old_coast_section(w, a.section): new_line = true
			seen.near_station[code] = new_line
		several = seen.near_station[code]
	var near_call: bool = not several and w != null and not frames.is_empty() and w.dispatcher().rules.get("near_call", false)
	for other: Train in calling.get(road, []):
		if other == t: continue
		if not several and not near_call: return true
		if near_call and other.timetable.planned_arrival(mini(other.timetable.index + (1 if other.timetable.at_stop else 0), other.timetable.stops.size() - 1)) < t.timetable.departure: return true
		if not seen.has("near"): seen.near = {}
		if not seen.near.has(other.id):
			var away: float = w._stop_distance(other.path[0].edge, other.path[0].dir, other.head_s, other.timetable.stop_ahead(), [])
			seen.near[other.id] = is_inf(away) or away <= CALL_NEAR
		if seen.near[other.id]: return true
	return false

## Rule start_road (27 Dec 2026): the roads of st that trains due to start there within START_AHEAD
## are booked on and have not come onto yet: {road: train}. A train that is not booked on such a
## road takes another while it has a choice: the road costs it START_COST more here and in
## dispatch_planner.candidates. It is never held for this, so nothing can wait for ever by it. On the
## planner's day 14 of 29 late starters found a train booked elsewhere on their road, 176 min in all:
## Shoranur's 09:25 waited 31 min for a mail booked on road 5 that stood on its road 1.
const START_AHEAD := 1200.0
const START_COST := 500.0
static func start_roads(w, st: Dictionary) -> Dictionary:
	var result := {}
	if not w.dispatcher().rules.get("start_road", false) or st.is_empty(): return result
	# Looked for once in ten seconds, by the clock alone, and again when a rake has come out for its
	# service (shunt.gd): a restored railway finds the same.
	var tick := int(w.clock_seconds() / 10.0)
	var kept: Dictionary = w.dispatcher().starting_soon
	if kept.get("tick", -1) != tick or kept.trains != w.trains.size():
		kept.clear(); kept.tick = tick; kept.trains = w.trains.size(); kept.at = {}
		for t: Train in w.trains.values():
			if t.service_complete or t.timetable == null or t.timetable.index > 0 or t.timetable.stops.is_empty() or t.timetable.stops[0].has("boundary") or t.timetable.departure > (tick + 1) * 10.0 + START_AHEAD: continue
			var code: String = preload("res://sim/line_frames.gd").call_code(t.timetable.stops[0])
			if not kept.at.has(code): kept.at[code] = []
			kept.at[code].append(t.id)
	for id: String in kept.at.get(st.code, []):
		var t: Train = w.trains.get(id)
		if t == null or t.timetable == null: continue
		if t.lifecycle == "scheduled": result[str(t.timetable.stops[0].block)] = id
		elif positioning(t) and not t.depot.has("service"): result[str(t.timetable.stops[0].block)] = id # (the platform it runs to)
	return result

static func _number(road: String) -> int:
	return int(road.get_slice("_P", 1))

## The roads of st that trains on the map are booked to call at, or trains due to start here soon are to
## leave from, before t leaves (rule own_lead): {road: true}. Roads elsewhere may be among them.
static func _booked_before(w, t: Train, st: Dictionary, seen: Dictionary) -> Dictionary:
	var result := {}
	var starts := start_roads(w, st)
	for road: String in starts:
		if w.trains[starts[road]].timetable.departure < t.timetable.departure: result[road] = true
	for other: Train in preload("res://sim/service_lifecycle.gd").seen_active(w, seen):
		var tt = other.timetable
		if other == t or tt == null or other.service_complete: continue
		for i in range(tt.index, tt.stops.size()):
			if tt.planned_arrival(i) >= t.timetable.departure: break
			result[str(tt.stops[i].block)] = true
	return result

static func _plan(w, t: Train, st: Dictionary, roads: Array, dir: int, early: bool, seen: Dictionary, own: bool = false) -> Dictionary:
	var free := _free_platforms(w, st, t, seen, SPARE_PLATFORMS + 1 if early and not own else 1)
	if early and free.size() < SPARE_PLATFORMS + 1:
		if not own or free.is_empty(): return {}
		var booked_first := _booked_before(w, t, st, seen)
		free = free.filter(func(r): return not booked_first.has(r))
	if free.is_empty(): return {}
	# This train's own side first (the lane of its departure direction, also towards
	# a single line: crossing the station to leave cost M021 38.7 min at
	# Thiruvananthapuram Central, 2 Dec 2026), then the highest-numbered;
	# so that it does not cross the other main to leave.
	var own_lane: String = "D" if dir == 1 else "U"
	var double := true
	# (Rule own_road: the road it is booked on before all.)
	var booked: String = str(t.timetable.stops[0].block) if w.dispatcher().rules.get("own_road", false) else ""
	free.sort_custom(func(a, b):
		if (a == booked) != (b == booked): return a == booked
		var sa: bool = not double or str(st.platform_details[a].get("lane", own_lane)) == own_lane
		var sb: bool = not double or str(st.platform_details[b].get("lane", own_lane)) == own_lane
		return sa if sa != sb else _number(a) > _number(b))
	var Life := preload("res://sim/service_lifecycle.gd")
	var occupied: Dictionary = Life.seen_occupancy(w, seen)
	var future = w.dispatcher().future_clearances
	var depots: Array = []
	for road: String in roads:
		if occupied.has(road) or w.depot_reservations.has(road) or not future.owner(road).is_empty(): continue
		if Berth.capacity(w, road, false) < t.length: continue
		# In a locked route (was: any routed signal's route has it).
		if Life.reserved(w, seen, road): continue
		depots.append(road)
	if depots.is_empty(): return {}
	var following: Dictionary = t.timetable.stops[1]
	for platform: String in free:
		var s: float = Berth.marker(w, t, platform, dir)
		if not Berth.fits(w, t, platform, s, dir): continue
		var best := {}
		for road: String in depots:
			for option in w.route_options(road + "-X"):
				var last: Dictionary = option.edges[-1]
				if last.edge != platform or last.dir != dir: continue
				if best.is_empty() or option.cost < best.cost: best = {depot = road, platform = platform, s = s, cost = option.cost}
		if best.is_empty(): continue
		if not w._reaches(platform, dir, w.graph.entry_s(platform, dir), following): continue
		if not w.dispatcher()._planner.way_out.shut_in(w, w.dispatcher()._planner, t, platform).is_empty(): continue
		best.early = early
		return best
	return {}

static func _start(w, t: Train, plan: Dictionary) -> void:
	var tt = t.timetable
	var origin: Dictionary = tt.stops[0]
	var booked: String = origin.block
	var booked_s: float = origin.s
	origin.block = plan.platform
	origin.s = plan.s
	var sig: Dictionary = w.signals[plan.depot + "-X"]
	w.place_train(t, plan.depot, sig.s - sig.dir * Berth.SIGNAL_MARGIN, int(sig.dir))
	tt.index = 0
	tt.at_stop = false
	tt.missed_stop = false
	t.speed = 0.0
	t.controller = -1.0
	t.eta_calls = {}
	t.forecast_calls = {}
	t.depot = {phase = "positioning", road = plan.depot, booked = booked, booked_s = booked_s, priority = t.dispatch_priority, since = w.clock_seconds()}
	t.dispatch_priority = EMPTY_PRIORITY
	t.lifecycle = "active"
	t.status = "Empty stock from " + str(w.depots[plan.depot].name) + " to " + plan.platform

## The rake has stopped at its platform: it is the service again.
static func update(w, t: Train) -> void:
	if not positioning(t) or t.timetable == null or not t.timetable.at_stop: return
	# Coming out through a headshunt: its own working ends at the platform (Shunt.arrived).
	if t.depot.has("service"): return
	t.dispatch_priority = int(t.depot.priority)
	t.depot.clear()
	t.status = "Preparing for booked departure"

## A service standing at its origin platform more than PREPARATION before its
## departure. Before Stage 2 it would not have been on the map yet: the hold
## policy and the forecast leave it out until then, as they did, and only its
## platform counts as taken (cost of the dispatcher step, 2 Dec 2026).
static func standing_start(w, t: Train) -> bool:
	var tt = t.timetable
	return tt != null and tt.index == 0 and tt.at_stop and tt.release_time() - w.clock_seconds() > preload("res://sim/service_lifecycle.gd").PREPARATION
