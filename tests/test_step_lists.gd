extends RefCounted
## The lists a step no longer makes by reading every signal (27 Dec 2026) must be the ones it made.
# They read the installed day, which was recorded with the line into Chennai (tests/run_tests.gd).
const NEEDS_THE_LINE := ["test_a_route_set_between_steps_is_on_the_list_of_the_next", "test_reserved_roads_are_those_of_every_locked_route", "test_the_mirrors_list_of_routes_is_the_one_read_from_the_signals"]
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const Times := preload("res://persistence/railway_times.gd")
const NativeCore := preload("res://sim/native_core.gd")
const Life := preload("res://sim/service_lifecycle.gd")

static var _kept: RailWorld
func _world() -> RailWorld: # the shipped evening peak (as test_native_questions.gd)
	if _kept != null: return _kept
	Kerala.todays_railway(false)
	var folder := "res://data/timetables/round_the_clock/times"
	var row: Dictionary = Times.catalogue(folder).data.states.filter(func(r): return r.id == "T064800")[0]
	var got := Times.load_state(row, folder)
	if not got.ok: return null
	got.world.dispatcher().predictive.asynchronous = false
	_kept = got.world
	return _kept

## service_lifecycle.reserved and reserved_from against a walk over every signal, for every road.
func test_reserved_roads_are_those_of_every_locked_route():
	var w := _world()
	if w == null: return "no state"
	var asked := 0; var held := 0
	for round in 3:
		for i in 300: w.step(.05)
		var roads := {}; var origins := {}
		for sig in w.signals.values():
			if sig.route.is_empty(): continue
			origins[sig.edge] = true
			for r in sig.route: roads[r.edge] = true
		var seen := {}
		for road: String in w.graph.edges:
			asked += 1; held += int(roads.has(road))
			if Life.reserved(w, seen, road) != roads.has(road): return "%s at %.0f s: reserved is %s" % [road, w.time, not roads.has(road)]
			if Life.reserved_from(w, road) != origins.has(road): return "%s at %.0f s: a route from it is %s" % [road, w.time, not origins.has(road)]
	return true if held > 100 else "Only %d of %d roads were ever in a route" % [held, asked]

## RailTrack.list_from_mirror against reading every signal: the same signals in the same order, the
## world's own dictionaries, the same sum, and the native list the same as after list_routes.
func test_the_mirrors_list_of_routes_is_the_one_read_from_the_signals():
	if not NativeCore.available(): return true
	var w := _world()
	if w == null: return "no state"
	if not w.native_core: return true # nothing of this is asked of the script core
	var kept := 0; var changed := 0
	for i in 1200:
		var before: Array = w._route_signals.keys(); var dirty: bool = w._claims_dirty or not w._route_order_plain
		w.step(.05)
		if not dirty: continue
		var whole := {}; var list := {}
		var sums: PackedInt64Array = w._core.stamp_and_list(w.signals, whole)
		if w._core.list_from_mirror(w.signals, list) != sums[0] + sums[2]: return "The sums differ at %.2f s" % w.time
		if list.keys() != whole.keys(): return "The lists differ at %.2f s" % w.time
		if not list.keys().all(func(id): return typeof(id) == TYPE_STRING and is_same(list[id], w.signals[id])): return "Not the world's own signals at %.2f s" % w.time
		# Asked again with nothing changed it leaves the list as it is.
		if w._core.list_from_mirror(w.signals, list) != sums[0] + sums[2] or list.keys() != whole.keys(): return "An unchanged list was changed"
		kept += int(before == whole.keys()); changed += int(before != whole.keys())
		w._core.list_routes(PackedStringArray(w._route_signals.keys()))
	return true if kept > 5 and changed > 20 else "Too little happened: %d kept, %d changed" % [kept, changed]

## A route set between two steps (the player lets a held signal or service go: the dispatcher answers
## at once) is on the step's list, and claims its roads, like one set in a step.
func test_a_route_set_between_steps_is_on_the_list_of_the_next():
	var w := _world()
	if w == null: return "no state"
	var set_there := 0
	for sid: String in w.signals:
		if set_there == 5: break
		var sig: Dictionary = w.signals[sid]
		if not sig.route.is_empty() or w.is_automatic(sid): continue
		for i in 40:
			if not w._claims_dirty and w._route_order_plain: break
			w.step(1.0 / 30.0)
		if w._claims_dirty or not sig.route.is_empty(): continue
		for option: Dictionary in w.route_options(sid):
			if not w.set_route(sid, option.destination).ok: continue
			w._index_route_claims() # what any question about the claims does first, as the dispatcher asks it
			set_there += 1
			w.step(1.0 / 30.0)
			if not sig.route.is_empty() and not w._route_signals.has(sid): return "%s has a route and is not on the list" % sid
			if not sig.route.is_empty() and w.native_core:
				w._core.rebuild_index(false)
				if w._core.claim_conflict(sig.route[0].edge, "") < 0: return "%s: its road is claimed by nobody" % sid
			break
	return true if set_there > 2 else "Only %d routes could be set" % set_there
