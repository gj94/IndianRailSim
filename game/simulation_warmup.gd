extends RefCounted
## Warms the simulation's two cold starts before play, so the first steps of a journey
## don't stutter (4 December 2026: the first frame of play waited 64 ms for the step).
## Both build only from the railway's fixed layout, never from time, so nothing the
## railway does changes (tools/compare_state_hash.gd --warm proves it):
## - the native core's mirror of the railway (NativeCore.build, about 33 ms), which
##   the first step built in `_native_begin`. The first step still copies signals,
##   routes and trains into it, exactly as before (`_native_resync`).
## - the predictive dispatcher's forecast worker with its topology (about 45 ms),
##   which the first dispatcher update built.
## Lives in game/: sim/ is sealed into the prepared day.
const InputData := preload("res://sim/dispatch_forecast_input.gd")
const Worker := preload("res://sim/dispatch_forecast_worker.gd")

static func warm(w: RailWorld) -> Dictionary:
	var done := {native_ms=0.0, planner_ms=0.0}
	if w == null:return done
	var began := Time.get_ticks_usec()
	if RailWorld.native_core:
		w._native_begin(0, true)
		# The first step re-copies everything into the mirror as a first step always has.
		w._native_resync = true
		w._native_live = false
	done.native_ms = (Time.get_ticks_usec() - began) * .001
	began = Time.get_ticks_usec()
	var predictive = w.dispatcher().predictive
	if predictive.enabled and w.scenery.get("geographic", false) and predictive._worker == null:
		predictive._worker = Worker.new(InputData.topology(w))
	done.planner_ms = (Time.get_ticks_usec() - began) * .001
	# The dispatcher's topology caches (5 Dec 2026, hitch hunt): every signal's
	# possible routes (RailWorld.route_options, paths only), the junction gates and
	# each station's adjacent single lines (DispatchPlanner). The first dispatcher
	# cycles built them as trains came to each place: steps of 20-45 ms in the first
	# seconds of the new day's play. Layout only, the same values whenever made.
	began = Time.get_ticks_usec()
	if w.scenery.get("geographic", false):
		const Screen := preload("res://game/start_screen.gd")
		const Prepared := preload("res://sim/prepared_railway.gd")
		Prepared.warm(w)
		for sid: String in w.signals:w.route_options(sid);Screen.beat() # (those a timed speed limit bears on)
		var planner = w.dispatcher()._planner
		planner.gates(w)
		for st: Dictionary in w.stations:planner._adjacent_sections(w, st);Screen.beat()
		planner.warm(w);Screen.beat()
		planner.share_layout(w.dispatcher().future_clearances._planner)
		w._station_move_signals()
	done.topology_ms = (Time.get_ticks_usec() - began) * .001
	return done
