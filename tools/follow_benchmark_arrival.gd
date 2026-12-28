extends SceneTree
## Does a benchmark arrival (game/performance_benchmark.gd ARRIVAL) run straight in? For each
## clock:service, load the installed day's five-minute state at that clock (as the benchmark
## does), run the day under AI and follow the service to a stand at its next call. Prints its stops on the way (speed under 1 km/h, more
## than 200 m out) with the dispatcher's reason, the run-in time, and the trains standing there.
##   <godot> --headless --path . --script res://tools/follow_benchmark_arrival.gd -- --candidates=16:05:V008,07:50:M133
## Candidates come from tools/find_benchmark_arrival.gd, which looks at one state only: a train
## that meets its conditions there may still be held on the way in (M108 at 09:55, R115).
const Times := preload("res://persistence/railway_times.gd")
const Clock := preload("res://sim/world_clock.gd")

func _init() -> void:
	var list := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--candidates="): list = arg.trim_prefix("--candidates=")
	var catalogue := Times.catalogue()
	if not catalogue.ok: print("no catalogue"); quit(1); return
	for item in list.split(",", false):
		var parts := item.rsplit(":", true, 1)
		probe(catalogue.data.states, parts[0], parts[1])
	quit()

## Prints how it went, and gives it back: {seconds (-1: not in), held, standing} or {}.
static func probe(states: Array, clock_text: String, id: String) -> Dictionary:
	var clock := Clock.parse_time(clock_text)
	var row: Dictionary = {}
	for r: Dictionary in states:
		if absf(r.clock - clock) < .5: row = r
	if row.is_empty(): print("%s %s: no state" % [clock_text, id]); return {}
	var loaded := Times.load_state(row)
	if not loaded.ok: print("%s %s: %s" % [clock_text, id, loaded.reason]); return {}
	var w: RailWorld = loaded.world
	if not w.trains.has(id): print("%s %s: not in the state" % [clock_text, id]); return {}
	var t: Train = w.trains[id]
	var tt = t.timetable
	var call := -1
	for i in range(tt.index + (1 if tt.at_stop else 0), tt.stops.size()):
		if not tt.stops[i].has("boundary"): call = i; break
	if call < 0: print("%s %s: no next call" % [clock_text, id]); return {}
	var stop: Dictionary = tt.stops[call]
	var place: Vector3 = w.graph.position(stop.block, float(stop.s))
	var start_to_go := w.graph.position(t.path[0].edge, t.head_s).distance_to(place)
	var start_speed := t.speed * 3.6
	var elapsed := 0.0
	var stopped_at := -1.0
	var stops := []
	var current := {}
	var trace := []
	while elapsed < 900.0:
		w.step(.5); elapsed += .5
		var to_go := w.graph.position(t.path[0].edge, t.head_s).distance_to(place)
		if int(elapsed * 2) % 20 == 0: trace.append("%.0fs %.0fkm/h %.0fm" % [elapsed, t.speed * 3.6, to_go])
		if tt.index >= call and tt.at_stop:
			stopped_at = elapsed; break
		if t.speed < .28 and to_go > 200.0:
			if current.is_empty(): current = {at = elapsed, to_go = to_go, reason = str(w.dispatcher().states.get(id, {}).get("reason", t.status))}
		elif not current.is_empty():
			current.seconds = elapsed - current.at; stops.append(current); current = {}
	if not current.is_empty(): current.seconds = elapsed - current.at; stops.append(current)
	var standing := 0
	for other: Train in w.active_trains():
		if other != t and not other.path.is_empty() and other.speed < .5 and w.graph.position(other.path[0].edge, other.head_s).distance_to(place) < 600.0: standing += 1
	var held := 0.0
	for s: Dictionary in stops: held += s.seconds
	print("%s %s -> %s: %.0f m out at %.0f km/h; %s; held %.0f s in %d stops; %d standing there at arrival" % [clock_text, id, stop.name, start_to_go, start_speed,
		("stands at the platform after %.0f s" % stopped_at) if stopped_at >= 0 else "NOT at the platform after 900 s", held, stops.size(), standing])
	for s: Dictionary in stops: print("    stop at %.0fs, %.0f m out, %.0f s: %s" % [s.at, s.to_go, s.seconds, s.reason.substr(0, 140)])
	print("    " + ", ".join(trace.slice(0, 12)))
	return {seconds = stopped_at, held = held, standing = standing}
