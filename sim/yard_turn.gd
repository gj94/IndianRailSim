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
##
## Coming out (try_start, docs/chennai/map.md "Yards"): a yard with exit signals
## (w.scenery.turn_starts) also sends rakes to services that leave towards it. The
## rake runs out to a free platform on a working of its own, yard road -> platform,
## while its service's timetable waits in `depot.service` as in sim/shunt.gd, changes
## ends there (the same minutes as above) and is the service again (Shunt.arrived).
const Berth := preload("res://sim/berth_clearance.gd")
const Policy := preload("res://sim/priority_dispatch.gd")

## Seconds before departure, besides the minutes to change ends: from LEAD a rake comes
## out, from EARLY_LEAD where platforms are to spare, and not later than LATEST (its run
## and a minute or two in hand), when the service appears at its platform as before.
const LEAD := 720.0
const EARLY_LEAD := 1200.0
const LATEST := 300.0

## Whether a stabling road is for this rake (`stock` of a mapped yard: "hauled",
## "units" or "any"; a depot without it takes every rake, as before). Finer: "emu", suburban trains alone,
## and "sets", every other multiple unit; several joined by "+".
static func takes(entry: Dictionary, t: Train) -> bool:
	return suits(str(entry.get("stock", "any")), kind(t))

static func kind(t: Train) -> String:
	if not t.can_change_ends: return "hauled"
	var name: String = t.stock_kind.trim_prefix("ported:").trim_prefix("ir_")
	return "emu" if name.get_slice("_", 0) == "emu" else "sets"

static func suits(stock: String, of: String) -> bool:
	return stock == "any" or of in stock.split("+") or (stock == "units" and of != "hauled")

## Puts a service whose departure is near on a yard road, to come out to a platform
## and change ends there, if it can now. `dir`: the way it leaves, towards the yard.
static func try_start(w, t: Train, st: Dictionary, dir: int, seen: Dictionary) -> bool:
	var roads: Array = w.scenery.get("turn_starts", {}).get(st.code, []).filter(func(r): return int(w.depots[r].direction) == dir and takes(w.depots[r], t))
	# (Not while the day is being assembled, as in Shunt.try_start.)
	if roads.is_empty() or w.time <= 0.0: return false
	var ahead: float = t.timetable.departure - w.clock_seconds() - preload("res://sim/reversal.gd").default_minutes(t) * 60.0
	if ahead > EARLY_LEAD or ahead < LATEST: return false
	var Life := preload("res://sim/service_lifecycle.gd")
	var DepotStarts := preload("res://sim/depot_starts.gd")
	var occupied: Dictionary = Life.seen_occupancy(w, seen)
	var future = w.dispatcher().future_clearances
	roads = roads.filter(func(r): return not occupied.has(r) and not w.depot_reservations.has(r) and future.owner(r).is_empty() and Berth.capacity(w, r, false) >= t.length and not Life.reserved(w, seen, r))
	if roads.is_empty(): return false
	var needed: int = DepotStarts.SPARE_PLATFORMS + 1 if ahead > LEAD else 1
	var free: Array = DepotStarts._free_platforms(w, st, t, seen, needed)
	if free.size() < needed: return false
	var booked: String = str(t.timetable.stops[0].block)
	free.sort_custom(func(a, b): return (a == booked) if (a == booked) != (b == booked) else DepotStarts._number(a) > DepotStarts._number(b))
	# The shortest road that holds it: the long ones are for the long rakes.
	roads.sort_custom(func(a, b): return Berth.capacity(w, a, false) < Berth.capacity(w, b, false))
	for platform: String in free:
		var s: float = Berth.marker(w, t, platform, -dir)
		if not Berth.fits(w, t, platform, s, -dir) or not w.graph.allows(platform, dir): continue
		if not w._reaches(platform, dir, w.graph.entry_s(platform, dir), t.timetable.stops[1]): continue
		for road: String in roads:
			var sig: Dictionary = w.signals[road + "-X"]
			var at: float = float(sig.s) - int(sig.dir) * Berth.SIGNAL_MARGIN
			var call := {block = platform, direction = -dir, s = s}
			var distance: float = w._stop_distance(road, int(sig.dir), at, call, [])
			if is_inf(distance) or w._only_round(road, int(sig.dir), call): continue
			if not w.dispatcher()._planner.way_out.shut_in(w, w.dispatcher()._planner, t, platform).is_empty(): break
			preload("res://sim/shunt.gd").begin_out(w, t, {road = road, at = at, dir = int(sig.dir), calls = [], platform = platform, s = s, run = distance, direction = -dir, turn = true}, " to change ends at " + platform)
			return true
	return false

## Does a rake that ends on `road` running `dir` reach a road of the station's yards once it has
## changed ends? One that does is preferred for it (priority_dispatch._highest_platform).
static func leads_in(w, t: Train, st: Dictionary, road: String, dir: int) -> bool:
	return leads_back(w, st, road, dir, kind(t))

## The same for either kind of stock, or for one.
static func leads_back(w, st: Dictionary, road: String, dir: int, stock: String = "any") -> bool:
	if not w.scenery.has("yard_reach"): w.scenery.yard_reach = {}
	var known: Dictionary = w.scenery.yard_reach
	var key := "%s|%d|%s" % [road, dir, stock]
	if not known.has(key):
		known[key] = w.graph.allows(road, -dir) and w.scenery.get("turn_starts", {}).get(st.get("code", ""), []).any(func(r):
			return (stock == "any" or suits(str(w.depots[r].get("stock", "any")), stock)) and w._reaches(road, -dir, w.graph.entry_s(road, -dir), {block = r, direction = int(w.depots[r].direction), s = w.graph.edges[r].length * .5}))
	return known[key]

## The yard road kept for a rake while it changed ends, which it then takes: the one the fewest others can use, then the shortest (offer). The nearest
## (depot_workings.choose) is as a rule a longer one, which a long rake may need: a MEMU stood in the only short road a Humsafar fits.
static func kept(w, t: Train, choice: Dictionary) -> Dictionary:
	if choice.is_empty() or not t.depot.get("turned", false): return choice
	for road: String in w.scenery.turn_starts.get(str(w.depots[choice.road].get("station", "")), []):
		if w.depot_reservations.get(road, "") != t.id or road == choice.road or not _holds(w, t, road): continue
		var entry: Dictionary = w.depots[road]
		var stop := {block = road, direction = entry.direction, s = Berth.marker(w, t, road, entry.direction, false)}
		var distance: float = w._stop_distance(t.path[0].edge, t.path[0].dir, t.head_s, stop, [])
		if is_finite(distance) and not w.occupancy().has(road) and not w._only_round(t.path[0].edge, t.path[0].dir, stop):
			return {road = road, name = entry.name, direction = entry.direction, s = stop.s, distance = distance}
	return choice

## The longest a rake stands at its platform for the headshunt of the yard here, before it runs to another's
## (longer than Shunt.MAX_WAIT: behind a rake coming out too, whose move takes some 10 to 15 minutes).
const NECK_WAIT := 900.0

## The nearest mapped yard at another station for a rake that has ended where none takes it, when that is
## nearer than `choice` (depot_workings.choose: the way it faces, up to the whole map), or `wait`: {road, name,
## direction, s, distance}; `turn` when it changes ends here first; `calls`: the platforms where it changes
## ends on the way, [{block, direction, s, first: the metres to it}]. {} when there is none.
static func elsewhere(w, t: Train, choice: Dictionary) -> Dictionary:
	if t.speed > .01 or t.path.size() != 1: return {}
	var here: String = Policy.station(w, t.path[0].edge).get("code", "")
	if here.is_empty() or (not choice.is_empty() and str(w.depots[choice.road].get("station", "")) == here): return {}
	# A road of the yard here is free and only its headshunt taken: a few minutes are nothing against such a run.
	const Shunt := preload("res://sim/shunt.gd")
	var occ: Dictionary = w.occupancy()
	var now: float = w.clock_seconds()
	if now - float(t.depot.get("neck_since", now)) < NECK_WAIT and Shunt.leads_in(w, t, Policy.station(w, t.path[0].edge), t.path[0].edge, int(t.path[0].dir)):
		if Shunt.yard_of(w, here).roads.any(func(r): return not occ.has(r) and not w.depot_reservations.has(r) and Berth.capacity(w, r, false) >= t.length):
			if not t.depot.has("neck_since"): t.depot.neck_since = now
			return {wait = true}
	var best := {}
	var shortest: float = INF if choice.is_empty() else float(choice.distance)
	for code: String in w.scenery.turn_starts:
		# The shortest free road that holds the rake, of each yard there (two yards of a station are reached by different ways).
		var free := {}
		for r: String in w.scenery.turn_starts[code]:
			if occ.has(r) or w.depot_reservations.get(r, t.id) != t.id or not takes(w.depots[r], t) or Berth.capacity(w, r, false) < t.length: continue
			var yard := yard_of(r)
			if not free.has(yard) or Berth.capacity(w, r, false) < Berth.capacity(w, free[yard], false): free[yard] = r
		for road: String in free.values():
			for turn in [false, true]:
				if turn and t.depot.get("turned", false): continue
				var way: Dictionary = _way_to(w, t, here, code, yard_of(road), turn)
				if way.is_empty() or way.cost >= shortest: continue
				shortest = way.cost
				best = {road = road, name = str(w.depots[road].name), direction = int(w.depots[road].direction), s = Berth.marker(w, t, road, int(w.depots[road].direction), false), distance = way.distance, turn = turn}
				if not way.calls.is_empty(): best.calls = way.calls.duplicate(true)
	return best

## A rake is not sent past the full yards of its own area to a depot far off (`choice`): when a mapped yard for
## its stock and length is nearer than that depot, but no road of it is free, the rake stands in its platform
## road, asking again, until a yard road is free or ROAD_NEEDED seconds before the next train booked onto its
## road; when none is booked, until the day ends. Then it goes to the nearest platform road no train is booked
## on for ASIDE seconds (`aside`); only when there is none, to the depot far off. Without mapped yards nothing changes.
## The same when a road is free, but more than REACH metres away (a MEMU that had ended at Villupuram ran 160 km to
## Egmore's yard), as long as two other platform roads of its station are free.
const REACH := 100000.0
const LOOK_AGAIN_FAR := 3600.0
const ROAD_NEEDED := 1200.0
const ASIDE := 5400.0
const LOOK_FAR := 600.0
static func stands_by(w, t: Train, choice: Dictionary, free: bool = false) -> bool:
	t.depot.erase("stands")
	if t.speed > .01 or t.path.size() != 1: return false
	var here: Dictionary = Policy.station(w, t.path[0].edge)
	if here.is_empty() or not t.path[0].edge in here.get("platform_tracks", []): return false
	var far: bool = not choice.is_empty() and float(choice.distance) > REACH
	if not choice.is_empty() and str(w.depots[choice.road].get("station", "")) == str(here.code): return false
	if not far and (free or (not choice.is_empty() and not _yard_nearer(w, t, str(here.code), float(choice.distance)))): return false
	if choice.is_empty() and not w.scenery.turn_starts.keys().any(func(code): return w.scenery.turn_starts[code].any(func(r): return _holds(w, t, r))): return false
	if _road_unwanted(w, t) and (not far or _spare(w, t, here)):
		t.depot.stands = w.clock_seconds() + (LOOK_AGAIN_FAR if far else LOOK_FAR)
		t.depot.far = far
		for kept in w.depot_reservations.keys():
			if w.depot_reservations[kept] == t.id: w.depot_reservations.erase(kept)
		return true
	return _aside(w, t, REACH if choice.is_empty() else minf(REACH, float(choice.distance)))

## Two platform roads of its station free besides its own.
static func _spare(w, t: Train, st: Dictionary) -> bool:
	var occ: Dictionary = w.occupancy()
	return st.platform_tracks.filter(func(r): return r != t.path[0].edge and not occ.has(r)).size() >= 2

static func _yard_nearer(w, t: Train, here: String, than: float) -> bool:
	for code: String in w.scenery.turn_starts:
		var seen := {}
		for r: String in w.scenery.turn_starts[code]:
			var yard := yard_of(r)
			if seen.has(yard): continue
			seen[yard] = true
			# (Its own station's yard, reached by changing ends or not at all from this road, is near enough.)
			if code == here and _holds(w, t, r): return true
			for turn in [false, true]:
				var way: Dictionary = _way_to(w, t, here, code, yard, turn)
				if not way.is_empty() and float(way.cost) < than: return true
	return false

## Asked instead of the search over the whole map while it stands (that search is made again when `stands` has passed).
static func still_stands(w, t: Train) -> bool:
	if w.clock_seconds() >= float(t.depot.stands): return false
	var occ: Dictionary = w.occupancy()
	var here: Dictionary = Policy.station(w, t.path[0].edge)
	for code: String in w.scenery.get("turn_starts", {}):
		for r: String in w.scenery.turn_starts[code]:
			if not occ.has(r) and w.depot_reservations.get(r, t.id) == t.id and _holds(w, t, r) and _within_reach(w, t, str(here.code), code, yard_of(r)): return false
	return _road_unwanted(w, t) and (not t.depot.get("far", false) or _spare(w, t, here))

static func _within_reach(w, t: Train, here: String, code: String, yard: String) -> bool:
	return code == here or [false, true].any(func(turn): return float(_way_to(w, t, here, code, yard, turn).get("cost", INF)) <= REACH)

static func _holds(w, t: Train, r: String) -> bool:
	return takes(w.depots[r], t) and Berth.capacity(w, r, false) >= t.length

static func _road_unwanted(w, t: Train) -> bool:
	var next := next_booked(w, t, t.path[0].edge)
	if not next.is_empty() and float(next.at) - w.clock_seconds() < ROAD_NEEDED: return false
	t.status = "Service complete · stands here, no yard road is free" + ("" if next.is_empty() else " · %s needs the road at %s" % [next.id, preload("res://sim/world_clock.gd").format_time(float(next.at)).left(5)])
	return true

## The train booked next onto `road`: {id, at: when it comes, or makes ready there to start}, or {}.
static func next_booked(w, t: Train, road: String) -> Dictionary:
	return next_on(w, t, {road: true}).get(road, {})

## The same for several roads (keys of `roads`) in one walk over the trains: road -> {id, at}.
static func next_on(w, t: Train, roads: Dictionary) -> Dictionary:
	var next := {}
	for other: Train in w.trains.values():
		if other == t or other.service_complete or other.timetable == null or other.lifecycle not in ["scheduled", "active"]: continue
		var tt = other.timetable
		# (A train that takes over a rake stands where that rake does, whatever is booked.)
		for i in range(maxi(0, tt.index), tt.stops.size()):
			var road: String = tt.stops[i].block
			if not roads.has(road): continue
			var at: float = tt.departure if i == 0 else float(tt.planned_arrival(i))
			if not next.has(road) or at < float(next[road].at): next[road] = {id = other.id, at = at}
	return next

## Its road is needed and no yard road free: runs, or changes ends to run, to a platform road where no train is booked
## for ASIDE seconds and two others are free besides, at the nearest station that has one (of stations with yards, and
## of those with four roads or more; there only onto a loop: a train that runs through is not booked onto the main it
## takes). Nearer than `than` metres, and among at most ASIDE_LOOKS stations. Only a road the dispatcher lets it end on
## (_may_end): sent to the free loop of the other line's side, its own side's taken, a rake stood at that station's home
## signal for good, and the trains behind it with it (Mundiyampakkam, evening of plan hG).
## `here`: its station; for a rake under way the one it cannot have (aside_held), and then it does not change ends.
const ASIDE_LOOKS := 10
static func _aside(w, t: Train, than: float, here: Dictionary = Policy.station(w, t.path[0].edge), may_turn: bool = true) -> bool:
	var occ: Dictionary = w.occupancy()
	var change: float = preload("res://sim/reversal.gd").default_minutes(t) * 600.0
	var near := _stations_near(w, here).filter(func(q): return q[0] < than)
	var all := {}
	for q: Array in near:
		for r: String in q[1].platform_tracks: all[r] = true
	var booked := next_on(w, t, all)
	var looks := 0
	for q: Array in near:
		var st: Dictionary = q[1]
		var yard: bool = w.scenery.turn_starts.has(st.code)
		var free: Array = st.platform_tracks.filter(func(r): return not occ.has(r) and not w.trains.values().any(func(o): return o.depot.get("aside", false) and str(o.depot.get("road", "")) == r))
		# (Never the last two free roads of a station.)
		if free.size() < 3: continue
		var best := {}
		var least: float = than
		for road: String in free:
			if booked.has(road) and float(booked[road].at) - w.clock_seconds() < ASIDE: continue
			if not yard and str(st.get("platform_details", {}).get(road, {}).get("service", "")) != "loop": continue
			for turn in [false, true]:
				if turn and (not may_turn or t.depot.get("turned", false)): continue
				var dir: int = int(t.path[0].dir) * (-1 if turn else 1)
				if not w.graph.allows(t.path[0].edge, dir) or not w.graph.allows(road, dir) or not w.graph.allows(road, -dir): continue
				var call := {block = road, direction = dir, s = Berth.marker(w, t, road, dir)}
				# (Asked before the distances, which take the time; where the way in decides, after them.)
				if not st.has("fan_leads") and not _may_end(w, t, st, call, []): continue
				var from: float = t.head_s - (int(t.path[0].dir) * t.length if turn else 0.0)
				var far: float = w._stop_distance(t.path[0].edge, dir, from, call, [])
				if is_inf(far) or far + (change if turn else 0.0) >= least or w._only_round(t.path[0].edge, dir, call): continue
				if st.has("fan_leads") and not _may_end(w, t, st, call, _way_in(w, t.path[0].edge, dir, from, call)): continue
				least = far + (change if turn else 0.0)
				best = {road = road, name = str(st.name), direction = dir, s = call.s, distance = far, turn = turn}
		if not best.is_empty(): return _stand_aside(w, t, best)
		looks += 1
		if looks >= ASIDE_LOOKS: break
	return false

static func _stand_aside(w, t: Train, best: Dictionary) -> bool:
	if best.turn:
		start(w, t, best)
		if str(w.depot_reservations.get(best.road, "")) == t.id: w.depot_reservations.erase(best.road)
		return true
	best.erase("turn"); best.calls = []
	start_by_platforms(w, t, best)
	w.depot_reservations.erase(best.road)
	t.depot.aside = true
	t.status = "Empty stock to stand at " + str(best.name)
	return true

## Whether the dispatcher lets a rake end its run at `call` {block, direction, s}, coming in by `via`: its own two questions
## (dispatch_planner.candidates), the room there and the way out again (Turnround.ends_on).
static func _may_end(w, t: Train, st: Dictionary, call: Dictionary, via: Array) -> bool:
	return Berth.fits(w, t, call.block, call.s, call.direction) and preload("res://sim/turnround.gd").ends_on(w, t, st, call.block, call.direction, via)

## The route by which a rake comes in to `call`: from the last signal before it on the shortest way. Asked only at a
## station where it decides (`fan_leads`). The signals before a road are of the tracks alone, and kept.
static func _way_in(w, edge: String, dir: int, from: float, call: Dictionary) -> Array:
	if not w.scenery.has("aside_ways_in"): w.scenery.aside_ways_in = {}
	var known: Dictionary = w.scenery.aside_ways_in
	var key := "%s|%d" % [call.block, call.direction]
	if not known.has(key): known[key] = _routes_to(w, call.block, call.direction)
	var best := []
	var least := INF
	for row: Array in known[key]:
		var sig: Dictionary = w.signals[row[0]]
		var stop := {block = sig.edge, direction = int(sig.dir), s = float(sig.s)}
		var far: float = w._stop_distance(edge, dir, from, stop, []) + w._stop_distance(sig.edge, int(sig.dir), float(sig.s), call, [])
		if far < least:
			least = far; best = row[1]
	return best

static func _routes_to(w, road: String, dir: int) -> Array:
	var rows := []
	for id: String in _signals_before(w, road, dir):
		for option: Dictionary in w.route_options(id):
			var last: Dictionary = option.edges[-1]
			if last.edge == road and int(last.dir) == dir: rows.append([id, option.edges])
	return rows

## What rakes for the yards ask of the tracks the first time, worked out before play (dispatch_planner.warm): the way back into
## the yard from the platforms of the stations that have one, and the ways in where they decide. The same answers whenever made.
static func warm(w) -> void:
	if not w.scenery.has("turn_starts"): return
	if not w.scenery.has("aside_ways_in"): w.scenery.aside_ways_in = {}
	# (The kept distances are left as they were found, as in dispatch_planner.warm.)
	var distances: Dictionary = {} if w._route_distances == null else w._route_distances.cache.duplicate()
	for st: Dictionary in w.stations:
		var yard: bool = w.scenery.turn_starts.has(st.code)
		if not yard and not st.has("fan_leads"): continue
		for road: String in st.platform_tracks:
			for dir: int in [1, -1]:
				if yard: leads_back(w, st, road, dir)
				if st.has("fan_leads") and w.graph.allows(road, dir): w.scenery.aside_ways_in["%s|%d" % [road, dir]] = _routes_to(w, road, dir)
	if w._route_distances != null: w._route_distances.cache = distances

## The signals whose routes can end on `road`, taken `dir`: back from it along the tracks, as far as the first signals on each
## way (rail_world._walk_routes the other way round). In the order of w.signals. Asked of every signal of the map instead,
## the first question about a road took 40 ms and more, and longer the larger the map.
static func _signals_before(w, road: String, dir: int) -> Array:
	var g = w.graph
	var found := {}
	var seen := {"%s|%d" % [road, dir]: true}
	var open := [[road, dir]]
	while not open.is_empty():
		var at: Array = open.pop_back()
		var node: String = g.entry_node(at[0], at[1])
		var points: Dictionary = g.switches.get(node, {})
		for e: String in g.nodes[node].edges:
			# (Over points only between the trunk and a leg.)
			if e == at[0] or (not points.is_empty() and (e == points.trunk) == (at[0] == points.trunk)): continue
			var way: int = 1 if g.edges[e].b == node else -1
			var key := "%s|%d" % [e, way]
			if seen.has(key): continue
			seen[key] = true
			var here: Array = w._signals_on.get(w._key(e, way), [])
			for id: String in here: found[id] = true
			if here.is_empty() and g.allows(e, way): open.append([e, way])
	if found.size() < 2: return found.keys()
	var result := []
	for id: String in w.signals:
		if found.has(id): result.append(id)
	return result

## Under way to stand aside, and held at the home signal of the station it was sent to: after REFUSED seconds, when no
## road there that it may end on is free, or after HELD in any case, it is sent to another station ahead, or, when there
## is none, to a depot (depot_workings.choose). It does not wait on the running line for a road that may stay taken.
## Asked once a second (service_lifecycle.update).
const REFUSED := 120.0
const HELD := 600.0
static func aside_held(w, t: Train) -> void:
	var st: Dictionary = Policy.station(w, t.timetable.stops[-1].block)
	var home: Dictionary = {} if t.speed > .01 else w.next_signal(t)
	var options: Array = [] if home.is_empty() or float(home.distance) > 50.0 or str(w.signals[home.id].owner) == t.id else w.route_options(home.id)
	if options.is_empty() or Policy.station_ahead(w, options).get("code", "") != st.code:
		t.depot.erase("held")
		return
	var now: float = w.clock_seconds()
	if not t.depot.has("held"): t.depot.held = now
	var waited: float = now - float(t.depot.held)
	if waited < REFUSED or now < float(t.depot.get("held_look", 0.0)): return
	var occ: Dictionary = w.occupancy()
	if waited < HELD:
		for option: Dictionary in options:
			var last: Dictionary = option.edges[-1]
			var call := {block = last.edge, direction = int(last.dir), s = Berth.marker(w, t, last.edge, int(last.dir))}
			if last.edge in st.platform_tracks and not occ.has(last.edge) and _may_end(w, t, st, call, option.edges): return
	t.depot.held_look = now + REFUSED
	if not _aside(w, t, REACH, st, false):
		var choice: Dictionary = preload("res://sim/depot_workings.gd").choose(w, t)
		if choice.is_empty(): return
		choice.calls = []
		start_by_platforms(w, t, choice)
		t.depot.erase("aside")
	t.depot.erase("held"); t.depot.erase("held_look")

## The other stations where a rake can stand aside, by their distance from `here` in a straight line: [[metres, station]].
static func _stations_near(w, here: Dictionary) -> Array:
	if not w.scenery.has("aside_near"): w.scenery.aside_near = {}
	var known: Dictionary = w.scenery.aside_near
	if not known.has(here.code):
		var at := func(st: Dictionary) -> Vector3: return w.graph.nodes[w.graph.edges[st.platform_tracks[0]].a].pos
		var from: Vector3 = at.call(here)
		var rows := []
		for st: Dictionary in w.stations:
			if str(st.code) == str(here.code) or st.platform_tracks.is_empty(): continue
			if w.scenery.turn_starts.has(st.code) or st.platform_tracks.size() >= 4: rows.append([from.distance_to(at.call(st)), st])
		rows.sort_custom(func(a, b): return a[0] < b[0])
		known[here.code] = rows
	return known[here.code]

## Its way by a platform is timed at 36 km/h; a rake that ran faster stood there until that time had come, on a
## platform and up to an hour. No one waits for it: it leaves as soon as it has changed ends.
static func no_waiting(w, t: Train) -> void:
	var tt = t.timetable
	if not tt.at_stop or tt.index < 1 or tt.index >= tt.stops.size() - 1: return
	var here: float = (float(tt.actual_arrivals[tt.index]) - tt.departure) / 60.0
	if tt.actual_arrivals[tt.index] < 0.0 or float(tt.stops[tt.index].minutes_from_origin) <= here: return
	tt.stops[tt.index].minutes_from_origin = here
	w.native_invalidate()

## It stands at the platform it was sent to: from there it asks for a yard road again, as after any service.
static func aside_reached(w, t: Train) -> void:
	if t.path.size() != 1 or t.speed > .01: return
	t.depot.erase("aside"); t.depot.erase("held"); t.depot.erase("held_look"); t.depot.erase("road"); t.depot.erase("turned"); t.depot.erase("stands")
	t.depot.phase = "unloading"; t.depot.release = w.clock_seconds() + 30.0
	t.controller = -1.0

## The yard a stabling road belongs to ("TBM_DEPOT_ES").
static func yard_of(road: String) -> String:
	return road.get_slice("_ROAD", 0)

## The way from where `t` stands to the yard `yard` at `code`, by at most MOST_CHANGES changes of ends at platforms of
## stations with yards: {cost, distance, calls} or {}. It is kept for the very place the rake stands and for whether it
## changes ends first. (Without that, a rake that had turned was told the cost with the turn still to come, 3,000 m too
## many, and the railway loaded from a save in between was not: Chennai Beach, 17:05, 31 Dec 2026.) (Egmore's
## EMUs have it by Beach's road 1 and Tambaram's roads 10 and 11: no nearer way on the map.)
const MOST_CHANGES := 2
static func _way_to(w, t: Train, here: String, code: String, yard: String, turn: bool) -> Dictionary:
	if not w.scenery.has("yard_ways"): w.scenery.yard_ways = {}
	var known: Dictionary = w.scenery.yard_ways
	var edge: String = t.path[0].edge; var dir: int = int(t.path[0].dir); var s: float = t.head_s
	if turn: dir = -dir; s += dir * t.length
	var key := [edge, dir, s, turn, t.length, kind(t), t.can_change_ends, yard]
	if known.has(key): return known[key]
	if known.size() > 4096: known.clear()
	known[key] = {}
	var roads: Array = w.scenery.turn_starts[code].filter(func(r): return yard_of(r) == yard and takes(w.depots[r], t) and Berth.capacity(w, r, false) >= t.length)
	if roads.is_empty() or not w.graph.allows(edge, dir): return {}
	const Frames := preload("res://sim/line_frames.gd")
	# (A change of ends counts as the way it would run meanwhile, at depot_workings' 600 m a minute.)
	var change: float = preload("res://sim/reversal.gd").default_minutes(t) * 600.0
	var stop := {block = roads[0], direction = int(w.depots[roads[0]].direction)}
	stop.s = Berth.marker(w, t, stop.block, stop.direction, false)
	var platforms := []
	for other: String in w.scenery.turn_starts:
		if other == here: continue
		for platform: String in Frames.by_code(w, other).platform_tracks:
			for way: int in [1, -1]:
				if not w.graph.allows(platform, way) or not w.graph.allows(platform, -way): continue
				var call := {block = platform, direction = way, s = Berth.marker(w, t, platform, way)}
				if Berth.fits(w, t, platform, call.s, way): platforms.append(call)
	var best := {}
	var reached := {}
	var from := [{edge = edge, dir = dir, s = s, cost = change if turn else 0.0, distance = 0.0, calls = []}]
	for changes in MOST_CHANGES + 1:
		var next := []
		for at: Dictionary in from:
			var last: float = w._stop_distance(at.edge, at.dir, at.s, stop, [])
			if (best.is_empty() or at.cost + last < best.cost) and is_finite(last) and not w._only_round(at.edge, at.dir, stop):
				best = {cost = at.cost + last, distance = at.distance + last, calls = at.calls}
			if changes == MOST_CHANGES: continue
			for call: Dictionary in platforms:
				var first: float = w._stop_distance(at.edge, at.dir, at.s, call, [])
				var cost: float = at.cost + first + change
				var name := "%s|%d" % [call.block, call.direction]
				if is_inf(first) or (not best.is_empty() and cost >= best.cost) or cost >= reached.get(name, INF) or w._only_round(at.edge, at.dir, call): continue
				reached[name] = cost
				var by: Dictionary = call.duplicate(); by.first = first
				next.append({edge = call.block, dir = -int(call.direction), s = float(call.s) - int(call.direction) * t.length, cost = cost, distance = at.distance + first, calls = at.calls + [by]})
		from = next
	known[key] = best
	return best

## The empty working to `plan.road` with its changes of ends at platforms on the way (elsewhere).
static func start_by_platforms(w, t: Train, plan: Dictionary) -> void:
	const PER_MINUTE := 600.0
	const Reversal := preload("res://sim/reversal.gd")
	var now: float = w.clock_seconds()
	var minutes: float = Reversal.default_minutes(t)
	var ahead: float = float(plan.distance)
	var at := 2.0
	for kept in w.depot_reservations.keys():
		if w.depot_reservations[kept] == t.id: w.depot_reservations.erase(kept)
	w.depot_reservations[plan.road] = t.id
	var tt := preload("res://sim/timetable.gd").new()
	tt.departure = now
	tt.stops = [{block = t.path[0].edge, name = "Terminal unloading", direction = t.path[0].dir, s = t.head_s, minutes_from_origin = 0.0, dwell_minutes = 0.0}]
	for by: Dictionary in plan.calls:
		at += float(by.first) / PER_MINUTE; ahead -= float(by.first)
		var call := {block = by.block, name = str(Policy.station(w, by.block).name), direction = int(by.direction), s = float(by.s), minutes_from_origin = at, dwell_minutes = minutes}
		Reversal.mark(call, t, minutes)
		tt.stops.append(call)
		at += minutes + 2.0
	tt.stops.append({block = plan.road, name = plan.name, direction = int(plan.direction), s = float(plan.s), minutes_from_origin = at + ahead / PER_MINUTE, dwell_minutes = 0.0})
	tt.actual_arrivals.assign([now]); tt.actual_departures.assign([-1.0])
	for i in tt.stops.size() - 1:
		tt.actual_arrivals.append(-1.0); tt.actual_departures.append(-1.0)
	t.timetable = tt
	t.depot.merge({road = plan.road, name = plan.name, direction = int(plan.direction), s = float(plan.s), distance = float(plan.distance)}, true)
	t.depot.by_platforms = true
	t.depot.phase = "working"
	t.depot.was_automatic = t.automatic; t.automatic = true; t.dispatch_priority = preload("res://sim/depot_starts.gd").EMPTY_PRIORITY
	t.status = "Empty stock to " + str(plan.name)
	w.dispatch_holds.erase(t.id)
	w.dispatcher().platform_preferences.erase(t.id)

## From how many platform roads of its station, and for how many kinds of stock each, a yard road is reached. Of the tracks alone, and kept.
static func users(w, road: String) -> int:
	if not w.scenery.has("yard_users"): w.scenery.yard_users = {}
	var known: Dictionary = w.scenery.yard_users
	if known.has(road): return known[road]
	var entry: Dictionary = w.depots[road]
	var kinds: int = ["hauled", "sets", "emu"].filter(func(k): return suits(str(entry.get("stock", "any")), k)).size()
	var stop := {block = road, direction = int(entry.direction), s = w.graph.edges[road].length * .5}
	var platforms: Array = preload("res://sim/line_frames.gd").by_code(w, str(entry.station)).platform_tracks
	known[road] = kinds * platforms.filter(func(p): return [1, -1].any(func(dir): return w.graph.allows(p, dir) and w._reaches(p, dir, w.graph.entry_s(p, dir), stop))).size()
	return known[road]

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
		if not takes(entry, t) or Berth.capacity(w, road, false) < t.length: continue
		var stop := {block = road, direction = entry.direction, s = Berth.marker(w, t, road, entry.direction, false)}
		var distance: float = w._stop_distance(tail.edge, -int(tail.dir), float(tail.s), stop, [])
		# (In a yard for one kind of stock the road the fewest others can use, and of those the shortest that holds it: the long
		# ones are for the long rakes. An EMU on Beach's road 9 took the one siding road 7 leads to, and the next ran to Tambaram.)
		var rank: float = users(w, road) * 100000.0 + Berth.capacity(w, road, false) if entry.has("stock") and not is_inf(distance) else distance
		if rank < shortest and not w._only_round(tail.edge, -int(tail.dir), stop):
			shortest = rank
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
