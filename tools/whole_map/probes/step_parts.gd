extends SceneTree
## Read only questions timed apart: the walks of every step, L209's rake, the dearest home signals.
const Times := preload("res://persistence/railway_times.gd")
const Life := preload("res://sim/service_lifecycle.gd")
const Starts := preload("res://sim/depot_starts.gd")
const Policy := preload("res://sim/priority_dispatch.gd")
const Berth := preload("res://sim/berth_clearance.gd")
func ms(a: int) -> float: return (Time.get_ticks_usec() - a) / 1000.0
func enter(w: RailWorld) -> void:
	var occ := {}
	w._active_trains = w._core.list_active_sync(w.trains, occ); w._cached_occupancy = occ; w._cache_occupancy = true; w._native_live = true
func leave(w: RailWorld) -> void:
	w._native_live = false; w._cache_occupancy = false; w._cached_occupancy = {}; w._active_trains = []
func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var w: RailWorld = preload("res://sim/world_snapshot.gd").restore(Times.State.read(args[0]).data).world
	preload("res://game/simulation_warmup.gd").warm(w)
	for i in 150: w.step(1.0 / 30.0)
	var a := Time.get_ticks_usec(); var active := []
	for k in 200: var occ := {}; active = w._core.list_active_sync(w.trains, occ)
	print("STEP list_active_sync %.3f ms a call: %d trains in all, %d active" % [ms(a) / 200, w.trains.size(), active.size()])
	var few := {}
	for t: Train in active: few[t.id] = t
	a = Time.get_ticks_usec()
	for k in 200: var occ := {}; w._core.list_active_sync(few, occ)
	print("STEP the same over the active trains alone %.3f ms" % (ms(a) / 200))
	a = Time.get_ticks_usec()
	for k in 200: var occ := {}; w._core.list_active(w.trains, occ)
	print("STEP list_active (no copy to the mirror) %.3f ms" % (ms(a) / 200))
	a = Time.get_ticks_usec()
	for k in 200: w._core.script_route_stamp(w.signals)
	print("STEP script_route_stamp %.3f ms: %d signals" % [ms(a) / 200, w.signals.size()])
	if w._core.has_method("relist_routed"):
		a = Time.get_ticks_usec()
		for k in 200: var d := {}; w._core.relist_routed(w.signals, d)
		print("STEP relist_routed %.3f ms" % (ms(a) / 200))
	var trusted0: int = w.signal_trust_steps; var kept0: int = w.route_index_kept; var dirty := 0
	var dt := [0.0, 0.0]; var n := [0, 0]
	for i in 900:
		var d: bool = w._claims_dirty or not w._route_order_plain
		dirty += int(d); a = Time.get_ticks_usec(); w.step(1.0 / 30.0); dt[int(d)] += ms(a); n[int(d)] += 1
	print("STEP of 900 steps: %d trusted, index kept %d, begun with a dirty index %d; a step begun clean %.2f ms, dirty %.2f ms" % [w.signal_trust_steps - trusted0, w.route_index_kept - kept0, dirty, dt[0] / maxi(1, n[0]), dt[1] / maxi(1, n[1])])
	a = Time.get_ticks_usec()
	for k in 200: w.apply_timed_limits()
	print("STEP apply_timed_limits %.3f ms" % (ms(a) / 200))
	# what a step frees: the dictionaries of the one before
	var hold := {}
	a = Time.get_ticks_usec()
	for k in 200: hold = {}; w._active_trains = w._core.list_active_sync(w.trains, hold); w._cached_occupancy = hold
	print("STEP list_active_sync with the old lists let go %.3f ms" % (ms(a) / 200))
	w._cached_occupancy = {}; w._active_trains = []
	# every step, the walk right after a step (caches cold)
	var chill := 0.0
	for k in 150:
		w.step(1.0 / 30.0); var occ := {}
		a = Time.get_ticks_usec(); w._core.list_active_sync(w.trains, occ); chill += ms(a)
	print("STEP list_active_sync straight after a step %.3f ms" % (chill / 150))
	enter(w); w.dispatch_memo(true)
	a = Time.get_ticks_usec()
	for k in 20: Policy.arrival_table(w)
	print("SCAN arrival_table %.2f ms" % (ms(a) / 20))
	w.dispatch_memo(false); leave(w)
	var wo = w.dispatcher()._planner.way_out; var u0: int = wo.stats.usec; var n0: int = wo.stats.asked; var p0: Dictionary = w.profile_usec.duplicate(); w.profile_enabled = true
	for k in 1800: w.step(1.0 / 30.0)
	w.profile_enabled = false
	print("WAYOUT in 60 s: asked %d times, %.1f ms in all, %.2f ms each; slowest so far %.1f ms; prepare_approach %.1f, e.candidates %.1f ms in the same time" % [wo.stats.asked - n0, (wo.stats.usec - u0) / 1000.0, (wo.stats.usec - u0) / 1000.0 / maxi(1, wo.stats.asked - n0), wo.stats.slowest / 1000.0, (w.profile_usec["d.prepare_approach"] - p0.get("d.prepare_approach", 0)) / 1000.0, (w.profile_usec["e.candidates"] - p0.get("e.candidates", 0)) / 1000.0])
	# the dearest home signal, its parts
	enter(w)
	for t: Train in w.active_trains():
		if t.timetable == null or t.service_complete: continue
		w.dispatch_memo(true)
		var chain = w.dispatcher()._planner.approach_chain(w, t)
		if chain != null and chain.size() >= 4:
			var home: String = w._native_signal_ids[int(chain[chain.size() - 2])]
			if not w.is_automatic(home) and w.signals[home].route.is_empty() and float(chain[chain.size() - 1]) <= 6000.0:
				var stop: Dictionary = t.timetable.stop_ahead(); var options: Array = w.route_options(home); var parts := {reason = 0.0, distance = 0.0, leads = 0.0, admission = 0.0}
				var pl = w.dispatcher()._planner
				for o in options:
					var last: Dictionary = o.edges[-1]; var at: float = w.graph.entry_s(last.edge, last.dir)
					a = Time.get_ticks_usec(); w._stop_distance(last.edge, last.dir, at, stop, []); parts.distance += ms(a)
					a = Time.get_ticks_usec(); w._leads(t, last.edge, last.dir, at, stop); parts.leads += ms(a)
					a = Time.get_ticks_usec(); w.dispatcher().future_clearances.section_reason(w, t, o); parts.section = parts.get("section", 0.0) + ms(a)
					pl._evaluating = true; a = Time.get_ticks_usec(); pl._admission_checks(w, t, o); parts.admission += ms(a); a = Time.get_ticks_usec(); pl.way_out.reason(w, pl, t, o); parts.way_out = parts.get("way_out", 0.0) + ms(a)
					a = Time.get_ticks_usec(); pl.gate_ahead(w, t, o); parts.gate = parts.get("gate", 0.0) + ms(a); pl._evaluating = false
					a = Time.get_ticks_usec(); w.route_reason(home, o.destination); parts.reason += ms(a)
				a = Time.get_ticks_usec(); Policy.choose_platform(w, t, options, stop, home); parts.choose = ms(a)
				a = Time.get_ticks_usec(); pl.candidates(w, t, home, ""); var whole := ms(a)
				w.dispatch_memo(false); w.dispatch_memo(true)
				a = Time.get_ticks_usec(); pl.candidates(w, t, home, ""); var cold := ms(a)
				print("HOME %s at %s, %d options: %.2f ms cold, %.2f after its parts were asked; parts %s" % [t.id, home, options.size(), cold, whole, str(parts.keys().map(func(k): return "%s %.2f" % [k, parts[k]]))])
		w.dispatch_memo(false)
	leave(w)
	quit()
