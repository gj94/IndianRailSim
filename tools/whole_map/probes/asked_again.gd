extends SceneTree
## Read only: the dispatcher's dear questions, asked for every train once a second as inside a step, timed, and compared with the last answer.
const Times := preload("res://persistence/railway_times.gd")
const Policy := preload("res://sim/priority_dispatch.gd")
const Starts := preload("res://sim/depot_starts.gd")
const Life := preload("res://sim/service_lifecycle.gd")
var tally := {}   # question -> [calls, ms, same, ms of the same, {train: ms}]
var last := {}
func note(q: String, id: String, us: int, answer: String) -> void:
	if not tally.has(q): tally[q] = [0, 0.0, 0, 0.0, {}]
	var r: Array = tally[q]; var ms := us / 1000.0
	r[0] += 1; r[1] += ms; r[4][id] = r[4].get(id, 0.0) + ms
	if last.get(q + id, "?") == answer: r[2] += 1; r[3] += ms
	last[q + id] = answer
func digest(options: Array) -> String: return var_to_str(options.map(func(o): return [o.destination, o.reason, o.available, o.cost, o.stop, o.hold, o.get("gate", {})]))
func enter(w: RailWorld) -> void:
	var occ := {}
	w._active_trains = w._core.list_active_sync(w.trains, occ); w._cached_occupancy = occ; w._cache_occupancy = true; w._native_live = true
func leave(w: RailWorld) -> void:
	w._native_live = false; w._cache_occupancy = false; w._cached_occupancy = {}; w._active_trains = []
func _initialize() -> void:
	var args := OS.get_cmdline_user_args(); var seconds := int(args[1])
	var w: RailWorld = preload("res://sim/world_snapshot.gd").restore(Times.State.read(args[0]).data).world
	preload("res://game/simulation_warmup.gd").warm(w)
	for i in 150: w.step(1.0 / 30.0)
	var engine = w.dispatcher(); var planner = engine._planner
	var rounds := 0
	for tick in seconds:
		for i in 30: w.step(1.0 / 30.0)
		rounds += 1
		enter(w)
		for t: Train in w.active_trains():
			if t.timetable == null or t.service_complete: continue
			w.dispatch_memo(true)
			var a := Time.get_ticks_usec()
			var chain = planner.approach_chain(w, t)
			note("approach_chain", t.id, Time.get_ticks_usec() - a, str(chain).md5_text() if chain != null else "none")
			var ns: Dictionary = w.next_signal(t)
			if not ns.is_empty() and not w.is_automatic(ns.id) and w.signals[ns.id].route.is_empty() and not (t.timetable.at_stop and w.clock_seconds() < t.timetable.release_time()):
				a = Time.get_ticks_usec()
				var o: Array = planner.candidates(w, t, ns.id, "")
				var us := Time.get_ticks_usec() - a
				var kind := "at a stand" if t.speed < 0.1 else "running"
				note("candidates, next signal, " + kind, t.id, us, ns.id + digest(o))
			if chain != null and chain.size() >= 4:
				var home: String = w._native_signal_ids[int(chain[chain.size() - 2])]
				if not w.is_automatic(home) and w.signals[home].route.is_empty() and float(chain[chain.size() - 1]) <= clampf(maxf(t.braking_distance() + 500, t.speed * 180), 2500, 6000):
					var call: Dictionary = t.timetable.stop_ahead(); var to_call := INF
					if not call.is_empty():
						a = Time.get_ticks_usec(); to_call = w._stop_distance(t.path[0].edge, t.path[0].dir, t.head_s, call, [])
						note("stop_distance for the home ahead", t.id, Time.get_ticks_usec() - a, "x")
					if to_call >= float(chain[chain.size() - 1]):
						a = Time.get_ticks_usec()
						var o: Array = planner.candidates(w, t, home, "")
						note("candidates, home ahead (prepare_approach)", t.id, Time.get_ticks_usec() - a, home + digest(o))
			w.dispatch_memo(false)
		w.dispatch_memo(true)
		var a := Time.get_ticks_usec(); var table: Dictionary = Policy.arrival_table(w)
		note("scan: arrival_table", "all", Time.get_ticks_usec() - a, "x")
		for t: Train in w.active_trains():
			if t.service_complete or w.dispatch_holds.has(t.id) or t.timetable == null or not t.timetable.at_stop or Starts.standing_start(w, t): continue
			a = Time.get_ticks_usec()
			var d: Dictionary = Policy.conflict(w, t, Policy.station(w, t.path[0].edge), table)
			note("scan: conflict, train at its call", t.id, Time.get_ticks_usec() - a, str([d.get("kind", ""), d.get("other", "")]))
		w.dispatch_memo(false)
		leave(w)
		if true:
			w._cache_occupancy = false
			var now: float = w.clock_seconds(); var seen := {}
			for t: Train in w.trains.values():
				if t.lifecycle != "scheduled" or now < t.timetable.departure - 1800.0: continue
				# asks as service_lifecycle.update does, but starts nobody: only while it is refused by its lead or its plan
				if now >= t.timetable.departure - 120.0:
					var b := Time.get_ticks_usec(); var can: bool = Life.can_enter(w, t, seen)
					note("entry: can_enter", t.id, Time.get_ticks_usec() - b, str(can))
	print("ASKED %s, %d rounds, one a simulated second" % [args[0].get_file(), rounds])
	var keys := tally.keys(); keys.sort_custom(func(p, q): return tally[p][1] > tally[q][1])
	for q in keys:
		var r: Array = tally[q]; var who: Array = r[4].keys(); who.sort_custom(func(p, s): return r[4][p] > r[4][s])
		print("Q %-44s calls a round %.1f, %.2f ms a round, %.2f ms each, same answer %.0f %% of calls, %.0f %% of the time; dearest %s" % [q, float(r[0]) / rounds, r[1] / rounds, r[1] / r[0], 100.0 * r[2] / r[0], 100.0 * r[3] / r[1], " ".join(who.slice(0, 5).map(func(x): return "%s %.2f" % [x, r[4][x] / rounds]))])
	quit()
