extends RefCounted
## The dispatcher's questions the native core answers since 26 December 2026 (docs/smooth-steps.md):
## each against the walk or the calculation it stands for, on the shipped evening peak.
# They read the installed day, which was recorded with the line into Chennai (tests/run_tests.gd).
const NEEDS_THE_LINE := ["test_a_kept_solve_is_a_fresh_one", "test_no_train_a_station_needs_is_left_out", "test_reach_is_a_finite_distance", "test_road_owners_are_those_the_walk_finds"]
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const Times := preload("res://persistence/railway_times.gd")
const Distances := preload("res://sim/route_distances.gd")

static var _kept: RailWorld # one railway for all four: only the first two step it
func _world() -> RailWorld:
	if _kept != null: return _kept
	Kerala.todays_railway(false)
	var folder := "res://data/timetables/round_the_clock/times"
	var row: Dictionary = Times.catalogue(folder).data.states.filter(func(r): return r.id == "T064800")[0]
	var got := Times.load_state(row, folder)
	if not got.ok: return null
	got.world.simulation_workers = 0
	got.world.dispatcher().predictive.asynchronous = false
	_kept = got.world
	return _kept

## Stands inside a step with the slice's memos on, as the dispatcher asks.
func _inside(w: RailWorld, ask: Callable) -> Variant:
	w._active_trains = w.active_trains()
	w._cached_occupancy = w.occupancy()
	w._route_signals.clear()
	for sig: Dictionary in w.signals.values():
		if not sig.route.is_empty(): w._route_signals[sig.id] = sig
	w._cache_occupancy = true
	w._native_resync = true
	w._native_begin(0, true)
	w.dispatch_memo(true)
	var answer = ask.call()
	w.dispatch_memo(false)
	w._native_live = false; w._cache_occupancy = false
	w._cached_occupancy.clear(); w._active_trains = []
	w._native_resync = true
	return answer

func test_no_train_a_station_needs_is_left_out() -> Variant:
	var w := _world()
	if w == null: return "no state"
	var count := [0, 0]
	for round in 4:
		for i in 150: w.step(1.0 / 30.0)
		var bad = _inside(w, func() -> Variant:
			var planner = w.dispatcher()._planner
			var all: Array = w.active_trains()
			for st: Dictionary in w.stations:
				var near: Array = planner.trains_near(w, st)
				count[0] += all.size(); count[1] += near.size()
				var last := -1
				for t: Train in near:
					var at := all.find(t)
					if at <= last: return "%s: the trains are not in their order" % st.code
					last = at
				for t: Train in all:
					if t in near: continue
					for seg: Dictionary in t.path + planner._committed_routes(w, t):
						var section: String = w.single_line_sections.get(seg.edge, "")
						if seg.edge in st.platform_tracks or (not section.is_empty() and planner._exit_station(w, section, seg.dir).get("code", "") == st.code):
							return "%s: %s left out" % [st.code, t.id]
			return true)
		if bad is String: return bad
	return true if count[1] * 4 < count[0] else "the lists are no shorter: %d of %d" % [count[1], count[0]]

func test_road_owners_are_those_the_walk_finds() -> Variant:
	var w := _world()
	if w == null: return "no state"
	var found := [0]
	for round in 4:
		for i in 150: w.step(1.0 / 30.0)
		var bad = _inside(w, func() -> Variant:
			var planner = w.dispatcher()._planner
			for st: Dictionary in w.stations:
				var native: Dictionary = planner._road_owners(w, st)
				w._memo_on = false
				var walked: Dictionary = planner._road_owners(w, st)
				w._memo_on = true
				if native != walked: return "%s: %s, the walk %s" % [st.code, native, walked]
				found[0] += native.size()
			return true)
		if bad is String: return bad
	return true if found[0] > 0 else "no road was owned: nothing was compared"

func test_reach_is_a_finite_distance() -> Variant:
	var w := _world()
	if w == null: return "no state"
	return _inside(w, func() -> Variant:
		var one := Distances.new(w.graph); var other := Distances.new(w.graph)
		for d in [one, other]:
			d.mirror = w._core; d.mirror_live = true
		var edges: Array = w.graph.edges.keys()
		var random := RandomNumberGenerator.new(); random.seed = 7
		var yes := 0
		for i in 6000:
			var from: String = edges[random.randi() % edges.size()]
			var to: String = edges[random.randi() % edges.size()] if i % 9 else from
			var dir := 1 if random.randf() < .5 else -1
			var stop := {block = to, direction = 1 if random.randf() < .5 else -1, s = random.randf() * float(w.graph.edges[to].length)}
			var at := random.randf() * float(w.graph.edges[from].length)
			var reach: bool = one.reaches(from, dir, at, stop)
			# (A way round the map is finite and no way: route_distances.gd, WAY_ROUND.)
			if reach != (is_finite(other.distance(from, dir, at, stop)) and not other.only_round(from, dir, stop)): return "%s to %s" % [from, stop]
			if one.cache.keys() != other.cache.keys(): return "the cache holds other stops"
			# Asked only for the reach first, then for the distance: as if it had been asked for that at once.
			if i % 5 == 0 and one.distance(from, dir, at, stop) != other.distance(from, dir, at, stop): return "distance after reach: %s to %s" % [from, stop]
			yes += int(reach)
		return true if yes > 300 and yes < 5700 else "one-sided sample: %d" % yes)

func test_a_kept_solve_is_a_fresh_one() -> Variant:
	var w := _world()
	if w == null: return "no state"
	return _inside(w, func() -> Variant:
		var fresh = preload("res://sim/native_core.gd").build(w)
		var edges: Array = w.graph.edges.keys()
		for round in 3:
			for i in 500:
				var id: String = edges[(i * 37) % edges.size()]
				var s := float(w.graph.edges[id].length) * (.25 if i % 2 else .5)
				var kept = w._core.solve_stop(id, 1, s)
				if i % 50 == 0: fresh = preload("res://sim/native_core.gd").build(w)
				if kept != fresh.solve_stop(id, 1, s): return "%s at %.1f" % [id, s]
		_kept = null
		return true)
