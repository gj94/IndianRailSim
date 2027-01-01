extends RefCounted
## Whether a start would shut others in (WayOut.shut_in) is asked while services enter, where the railway's
## caches are off. It took 0.45 s, every second for minutes (28 Dec 2026). The trains it needs come from the
## mirror now: the answer must be the one of going through all of them.
# They read the installed day, which was recorded with the line into Chennai (tests/run_tests.gd).
const NEEDS_THE_LINE := ["test_nor_does_the_question_for_a_crossing_road", "test_the_mirror_leaves_out_no_train_that_matters"]
const Evening := preload("res://tests/test_native_questions.gd")

## As RailWorld.step() has it while services enter; `change` is what has happened since the mirror was made.
func _entering(w: RailWorld, change: Callable, ask: Callable) -> Variant:
	w._active_trains = w.active_trains()
	w._cached_occupancy = w.occupancy()
	w._route_signals.clear()
	for sig: Dictionary in w.signals.values():
		if not sig.route.is_empty(): w._route_signals[sig.id] = sig
	w._cache_occupancy = true; w._native_resync = true
	w._native_begin(0, true)
	w._native_live = false; w._cache_occupancy = false
	w._entering = true; w._memo_writes += 1
	change.call()
	var answer = ask.call()
	w._entering = false; w._cached_occupancy.clear(); w._active_trains = []; w._native_resync = true
	return answer

func _rows(w: RailWorld, part: Dictionary, entering: bool) -> Array:
	var planner = w.dispatcher()._planner
	w._entering = entering
	planner.begin_kept(w)
	var rows: Array = planner.way_out._trains(w, planner, part, null, {})
	planner.end_kept(w)
	w._entering = true
	return rows

func test_the_mirror_leaves_out_no_train_that_matters() -> Variant:
	var w: RailWorld = Evening.new()._world()
	if w == null: return "no state"
	var planner = w.dispatcher()._planner
	var count := [0, 0, 0]
	var parts := {} # each connected single line once
	for st: Dictionary in w.stations:
		var part: Dictionary = planner.way_out._part(w, planner, st.code)
		if not part.is_empty(): parts[part.key] = part
	for round in 3:
		for i in 150: w.step(1.0 / 30.0)
		var late := {} # one train of each line comes onto the railway only after the mirror was made
		planner.begin_kept(w)
		for part: Dictionary in parts.values():
			var rows: Array = planner.way_out._trains(w, planner, part, null, {})
			if not rows.is_empty(): late[rows[-1][0]] = true
		planner.end_kept(w)
		for id in late: w.trains[id].lifecycle = "scheduled"
		var bad = _entering(w, func() -> void:
			for id in late: w.trains[id].lifecycle = "active",
			func() -> Variant:
				for part: Dictionary in parts.values():
					var all := _rows(w, part, false); var few := _rows(w, part, true)
					if all != few: return "%s: %s, going through all %s" % [part.key, few.map(func(r): return r[0]), all.map(func(r): return r[0])]
					count[0] += all.size(); count[1] += planner.trains_on_part(w, part.key, part.stations.keys(), part.sections.keys(), null).size(); count[2] += w.active_trains().size()
				return true)
		if bad is String: return bad
	if count[0] == 0: return "no train on any single line: nothing was compared"
	return true if count[1] * 3 < count[2] else "the lists are no shorter: %d of %d" % [count[1], count[2]]

## The same for the question whether a road must be left for trains off a single line (keep_crossing_road).
func test_nor_does_the_question_for_a_crossing_road() -> Variant:
	var w: RailWorld = Evening.new()._world()
	if w == null: return "no state"
	var planner = w.dispatcher()._planner
	var count := [0, 0, 0]
	for round in 3:
		for i in 150: w.step(1.0 / 30.0)
		var late: Train = w.active_trains()[-1 - round]
		late.lifecycle = "scheduled"
		var bad = _entering(w, func() -> void: late.lifecycle = "active", func() -> Variant:
			for st: Dictionary in w.stations:
				if st.platform_tracks.is_empty(): continue
				for dir in [1, -1]:
					var road: String = st.platform_tracks[0]
					var said := []
					for entering in [false, true]:
						w._entering = entering
						planner.begin_kept(w); said.append(planner.keep_crossing_road(w, late, st, dir, [road])); planner.end_kept(w)
					w._entering = true
					if said[0] != said[1]: return "%s: %s, going through all %s" % [st.code, said[1], said[0]]
					count[0] += int(not said[0].is_empty())
				count[1] += planner.trains_near(w, st).size(); count[2] += w.active_trains().size()
				if late.path[0].edge in st.platform_tracks and late not in planner.trains_near(w, st): return "%s: %s came since and is left out" % [st.code, late.id]
			return true)
		if bad is String: return bad
	if count[0] == 0: return "no road was kept anywhere: nothing was compared"
	return true if count[1] * 4 < count[2] else "the lists are no shorter: %d of %d" % [count[1], count[2]]
