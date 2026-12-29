extends RefCounted
## What the three kinds in which a train itself fails have in common (docs/disruptions/loco.md):
## which trains can, what sort of engine a train has and what its driver calls things, where a
## train may be left standing, and what the signaller does about it.
const Places := preload("res://disruptions/places.gd")
const Frames := preload("res://sim/line_frames.gd")
const Berth := preload("res://sim/berth_clearance.gd")
const Precedence := preload("res://sim/precedence.gd")
const Stock := preload("res://sim/stock/ported_stock.gd")
const DEAD_SPEED := .1
## Plain track wanted before the head and behind the tail of a train that is to stand.
const BEFORE_POINTS := 60.0
const LOOK_AHEAD := 400.0 # metres past its stopping place looked over for points

## "electric" (coaches behind an electric engine), "pair" (an electric engine at each end),
## "diesel", "demu", "memu" (every electric multiple unit but) "vande".
static func sort(t: Train) -> String:
	var kind := t.stock_kind.trim_prefix("ported:")
	if kind == "demu": return "demu"
	if kind in ["vb8", "vb16", "vb8o", "vb16o"]: return "vande"
	if kind == "ab2": return "pair"
	if kind in Stock.CHOICES and not Stock.IR_UNITS.has(kind): return "electric" if Places.electric(t) else "diesel"
	return "memu"

static func is_unit(t: Train) -> bool: return sort(t) in ["demu", "memu", "vande"]

## The train at the player's own controls.
static func own(w: RailWorld, t: Train) -> bool: return not t.automatic or t.id == w.dispatcher().manual_service

## A train to fail, for kind.pick(): one that runs at speed on its booked way, drawn by
## ctx.rng; the player's own only when it is named (control.gd _draw_own does). Null: none. `ctx.later`: it begins on the way, so the
## train need not run yet (persistence/drive_troubles.gd).
static func draw(w: RailWorld, ctx: Dictionary, fits: Callable = Callable()) -> Train:
	var named := str(ctx.get("train", ""))
	var trains := Places.running(w, named).filter(func(t): return (ctx.get("later", false) or t.speed > 8.0 and not t.timetable.at_stop) and not t.emergency and t.depot.is_empty() \
		and (not named.is_empty() or not own(w, t)) and not (w.disruptions != null and w.disruptions.runs.any(func(r): return r.place.get("train", "") == t.id)))
	while not trains.is_empty():
		var t: Train = trains.pop_at(ctx.rng.randi_range(0, trains.size() - 1))
		if not fits.is_valid() or fits.call(t): return t
	return null

## The train of a run while it is still under way with its passengers, else null: then the run
## has nothing left to do.
static func under_way(run) -> Train:
	var t: Train = run.train(run.place.train)
	return null if t == null or t.lifecycle != "active" or t.timetable == null or t.service_complete or t.path.is_empty() else t

static func where(w: RailWorld, t: Train) -> String: return Places.words(w, t.path[0].edge)

# --- standing where it does least harm ----------------------------------------------

## May a train that brakes now be left where it comes to a stand: all of it on plain line, or on
## one road of a station, clear of every pair of points?
static func can_stop_here(w: RailWorld, t: Train) -> bool:
	# A train on the road of its next call runs on to its place at the platform: stopped short of
	# it, the last coaches may still hold the points (Changanassery, 25 Dec 2026).
	var call: Dictionary = {} if t.timetable.at_stop else t.timetable.stop_ahead()
	if t.path.any(func(p): return p.edge == call.get("block", "")): return false
	return _clear_ahead(w, t, stopping(t)) and _clear_behind(w, t)

## Metres to keep from points: outside them the signaller can turn them for others.
static func _keep_off(w: RailWorld, node: String) -> float:
	return maxf(BEFORE_POINTS, float(w.graph.switches[node].clearance) + 10.0)

## Metres in which an AI driver told to stand comes to one: a little more than its full service brake needs.
static func stopping(t: Train) -> float:
	return t.speed * t.speed / (2.0 * t.service_decel * .7) + t.speed * 5.0

static func _clear_ahead(w: RailWorld, t: Train, metres: float) -> bool:
	var edge: String = t.path[0].edge
	var dir: int = t.path[0].dir
	var left: float = metres - absf(w.graph.exit_s(edge, dir) - t.head_s)
	for _i in 60:
		var node: String = w.graph.exit_node(edge, dir)
		if w.graph.switches.has(node): return left <= -_keep_off(w, node)
		if left <= -LOOK_AHEAD: return true
		var on := Places.exits(w, edge, dir)
		if on.is_empty(): return left <= 0.0
		edge = on[0].edge; dir = on[0].dir
		left -= w.graph.edges[edge].length
	return false

static func _clear_behind(w: RailWorld, t: Train) -> bool:
	for i in t.path.size() - 1:
		if w.graph.switches.has(w.graph.entry_node(t.path[i].edge, t.path[i].dir)): return false
	var tail := t.locate_behind(w.graph, t.length)
	var node: String = w.graph.entry_node(tail.edge, tail.dir)
	return not w.graph.switches.has(node) or absf(tail.s - w.graph.entry_s(tail.edge, tail.dir)) > _keep_off(w, node)

## The road of a station on which the train could be left with the others going round it, the one
## it is on or the one its next signal is set for: {road, starter: the signal at its end}. {}: none.
static func side_road(w: RailWorld, t: Train) -> Dictionary:
	var at: Dictionary = t.path[0]
	if Places.station(w, at.edge).is_empty():
		var ahead := w.next_signal(t)
		if ahead.is_empty() or w.signals[ahead.id].route.is_empty(): return {}
		at = w.signals[ahead.id].route[-1]
	var signals: Array = w._signals_on.get(w._key(at.edge, at.dir), [])
	if signals.is_empty() or Places.station(w, at.edge).is_empty(): return {}
	if Berth.capacity(w, at.edge, false) < t.length or not Places.keeps_a_way(w, [at.edge]): return {}
	return {road = at.edge, starter = signals[0]}

## Whether it stands on a station's road with another beside it.
static func others_can_pass(w: RailWorld, t: Train) -> bool:
	return not Places.station(w, t.path[0].edge).is_empty() and Places.keeps_a_way(w, [t.path[0].edge])

# --- what the signaller does ----------------------------------------------------------

## The roads set ahead of a train that will stand for long are taken back, so that others can
## have the points and the platforms: each signal is held until its road is gone. Once a second
## while it stands; `run.data.back` remembers them.
static func give_roads_back(run, t: Train) -> void:
	var w: RailWorld = run.world()
	var back: Array = run.data.get_or_add("back", [])
	for sid: String in back.duplicate():
		if not w.signals[sid].route.is_empty(): continue
		run.lift("signals", sid)
		back.erase(sid)
	if t.speed > DEAD_SPEED: return
	var at: String = w.next_signal(t).get("id", "")
	for _i in 12:
		if at.is_empty() or not w.signals.has(at): return
		var sig: Dictionary = w.signals[at]
		if sig.route.is_empty() or not str(sig.owner).is_empty(): return
		if not w.is_automatic(at) and at not in back:
			back.append(at)
			run.hold_signal(at, "%s has failed" % t.id)
		at = sig.destination

static func forget_roads(run) -> void:
	for sid: String in run.data.get("back", []): run.lift("signals", sid)
	run.data.erase("back")

## A train that goes on with part of its power: slower, and one class down in the dispatcher's
## order, so that sound trains of its own class get past it.
static func limp(run, t: Train, share: float) -> void:
	run.reduce_power(t.id, share)
	run.limit_train(t.id, limping_kmh(share))
	var tier := Precedence.tier_index(t.dispatch_priority)
	# (A local has only empty stock below it: last of its own class.)
	run.rank_train(t.id, int(Precedence.TIERS[tier].floor) - (1 if Precedence.TIERS[tier].name != "passenger" else 0))

## Assumed: a driver with motors cut out keeps the speed down so as not to overheat the rest.
static func limping_kmh(share: float) -> float: return 75.0 if share <= .5 else 90.0

## A limping train is put right only while it stands at a station, or when it is there no more.
static func at_a_call(t: Train) -> bool: return t.timetable.at_stop and t.speed < DEAD_SPEED

# --- help ----------------------------------------------------------------------------

## Where a relief engine comes from: the nearest station with a depot, {code, name, km}. On a
## railway without depots, or with none near: {name = "", km = NO_DEPOT_KM}.
const NO_DEPOT_KM := 20.0
static func nearest_depot(w: RailWorld, t: Train) -> Dictionary:
	var here: Vector3 = w.graph.position(t.path[0].edge, t.head_s)
	var best := {name = "", km = NO_DEPOT_KM}
	var least := INF
	var codes := {}
	for road: String in w.depots: codes[str(w.depots[road].station)] = road
	for code: String in codes:
		var st := Frames.by_code(w, code)
		if st.is_empty(): continue
		var at: Vector3 = w.graph.position(st.platform_tracks[0], 0.0)
		var d := here.distance_to(at)
		if d < least:
			least = d
			best = {name = str(st.name), km = d / 1000.0}
	return best
