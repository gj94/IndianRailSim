extends SceneTree
## Candidates for the benchmark's arrival (game/performance_benchmark.gd ARRIVAL): in the
## installed day's prepared five-minute states, a passenger train running at speed a few
## kilometres from its next call at a major station, where other trains already stand.
## The user, 5 Dec 2026: "a train pulling into a station with more trains in it already".
##   <godot> --headless --path . --script res://tools/find_benchmark_arrival.gd [-- --from=07:00 --to=20:00 --near=2500 --far=4500]
## Prints the best candidates: clock, service, station, metres to go, speed, trains standing
## within 600 m of the stopping place and trains within 1,500 m. Only a trial run shows
## whether the train is held on the way in (tools/follow_benchmark_arrival.gd follows candidates
## in headless; or run the benchmark with --benchmark-day and
## --benchmark-observer).
const Times := preload("res://persistence/railway_times.gd")
const Clock := preload("res://sim/world_clock.gd")

func _initialize() -> void:
	var from := Clock.parse_time("07:00"); var to := Clock.parse_time("20:00")
	var near := 2500.0; var far := 4500.0
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--from="): from = Clock.parse_time(arg.get_slice("=", 1))
		if arg.begins_with("--to="): to = Clock.parse_time(arg.get_slice("=", 1))
		if arg.begins_with("--near="): near = float(arg.get_slice("=", 1))
		if arg.begins_with("--far="): far = float(arg.get_slice("=", 1))
	var catalogue := Times.catalogue()
	if not catalogue.ok:
		printerr("no catalogue: ", catalogue.reason); quit(1); return
	var found := candidates(catalogue.data.states, from, to, near, far)
	print("ARRIVALS %d candidates" % found.size())
	for c: Dictionary in found.slice(0, 25):
		print("  %s  %-5s %-28s -> %-30s %5.0f m  %3.0f km/h  standing %d  around %d" % [c.clock, c.service, c.name.left(28), c.station, c.to_go, c.speed, c.standing, c.around])
	quit(0)

## The best first (tools/choose_benchmark_arrival.gd follows them in turn).
static func candidates(states: Array, from: float, to: float, near: float, far: float) -> Array:
	var found := []
	for row: Dictionary in states:
		if row.clock < from or row.clock > to: continue
		var loaded := Times.load_state(row)
		if not loaded.ok: continue
		var w: RailWorld = loaded.world
		var majors := {}
		for st: Dictionary in w.stations:
			if st.get("major", false): majors[st.name] = st
		for t: Train in Times.available(w):
			if t.speed < 15.0 or t.timetable == null or t.path.is_empty(): continue
			var tt = t.timetable
			var call := -1
			for i in range(tt.index + (1 if tt.at_stop else 0), tt.stops.size()):
				if not tt.stops[i].has("boundary"): call = i; break
			if call < 0 or not majors.has(tt.stops[call].name): continue
			var stop: Dictionary = tt.stops[call]
			if not stop.has("block"): continue
			var head: Vector3 = w.graph.position(t.path[0].edge, t.head_s)
			var place: Vector3 = w.graph.position(stop.block, float(stop.s))
			var to_go := head.distance_to(place)
			if to_go < near or to_go > far: continue
			var standing := 0; var around := 0
			for other: Train in w.active_trains():
				if other == t or other.path.is_empty(): continue
				var at: Vector3 = w.graph.position(other.path[0].edge, other.head_s)
				var d := at.distance_to(place)
				if d < 1500.0: around += 1
				if d < 600.0 and other.speed < .5: standing += 1
			if standing < 2: continue
			found.append({clock = w.clock_text(), service = t.id, name = t.service_name, station = stop.name, to_go = to_go, speed = t.speed * 3.6, standing = standing, around = around})
	found.sort_custom(func(a, b): return a.standing * 1000 - absf(a.to_go - 3500.0) > b.standing * 1000 - absf(b.to_go - 3500.0))
	return found
