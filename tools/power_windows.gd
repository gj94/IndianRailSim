extends SceneTree
## What a failure of the overhead line costs on the shipped day (docs/disruptions/power.md): the
## same window of the day without and with it, train by train.
##   <godot> --headless --path . --script res://tools/power_windows.gd --
##     --clock=08:00 --minutes=90 --edge=ERS_P2 --kinds=power_trip,wires_damaged,storm_trips
##     [--for=30] [--trip=9] [--after=300] [--both] [--down] [--seed=1]
## `--edge`: a track of the length that fails; `--wires`: another one for wires_damaged. For each kind one line `POWER {json}`:
##   late        minutes of lateness at the last calls made, of all trains: with, and without
##   extra_most  the most a train is later than without, and which
##   hit         trains that are two minutes later or more
##   wait_most   the longest stand past a booked departure or on the line, with and without
##   normal      minutes after the end until the last train that lost another minute between two calls
## `ok`: it ended, no safety event, and nobody stands who did not without it.
const Trial := preload("res://tests/disruption_trial.gd")
const Overhead := preload("res://disruptions/overhead.gd")
const Clock := preload("res://sim/world_clock.gd")

func _initialize() -> void: call_deferred("run")

func _argument(name: String, otherwise: String = "") -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--" + name + "="): return arg.trim_prefix("--" + name + "=")
	return otherwise

func run() -> void:
	var clock := _argument("clock", "08:00")
	var minutes := float(_argument("minutes", "90"))
	var plain := _window(clock, minutes, {mode = "none"})
	print("without: late %.0f min, longest wait %.1f min %s, stand at the end: %s" % [plain.late, plain.wait[0], plain.wait[1], plain.stuck])
	var bad := false
	for kind: String in _argument("kinds", "power_trip,wires_damaged,storm_trips").split(","):
		var options := {mode = "one", kind = kind, seed = int(_argument("seed", "1")), after = float(_argument("after", "300")), minutes = float(_argument("trip", "0") if kind == "power_trip" else _argument("for", "0")), edge = _argument("wires", _argument("edge")) if kind == "wires_damaged" else _argument("edge")}
		var with := _window(clock, minutes, options)
		var most := [0.0, ""]
		var hit := []
		var lost := -INF
		for id: String in with.calls:
			var before := 0.0
			for i in with.calls[id]:
				if not plain.calls.get(id, {}).has(i): continue
				var extra: float = (with.calls[id][i] - plain.calls[id][i]) / 60.0
				if extra > most[0]: most = [snappedf(extra, .1), id]
				if extra >= 2.0 and id not in hit: hit.append(id)
				if extra >= before + 1.0: lost = maxf(lost, with.calls[id][i])
				before = extra
		var ended: float = with.ended
		var new_stuck: Array = with.stuck.filter(func(id): return id not in plain.stuck)
		var ok: bool = with.unsafe.is_empty() and ended > 0.0 and new_stuck.is_empty()
		bad = bad or not ok
		for row: Dictionary in with.notices:
			if "desk" in row.to or "--all" in OS.get_cmdline_user_args(): print("  %s %s: %s" % [Clock.format_time(row.clock), "/".join(row.to) + (" " + row.train if row.to != ["desk"] else ""), row.text])
		if not ok: print("WRONG ", with.text, " new: ", new_stuck)
		print("POWER ", JSON.stringify({clock = clock, edge = options.edge, kind = kind, ok = ok, lasted = snappedf((ended - with.began) / 60.0, .1), late = [roundi(with.late), roundi(plain.late)], extra_most = most,
			hit = hit.size(), wait_most = [with.wait, plain.wait], normal = 0 if lost < ended else snappedf((lost - ended) / 60.0, .1), unsafe = with.unsafe.size(), stuck = new_stuck, run_s = with.run_s}))
	quit(1 if bad else 0)

func _window(clock: String, minutes: float, options: Dictionary) -> Dictionary:
	var w := Trial.day(clock)
	var from := w.clock_seconds()
	if not options.get("edge", "").is_empty(): options.place = _place(w, options)
	var wait := [0.0, ""]
	var since := {} # train -> [odometer, clock]
	var watch := func(world: RailWorld, _report) -> void:
		var now := world.clock_seconds()
		for t: Train in world.active_trains():
			if t.timetable == null or (t.service_complete and t.depot.get("phase", "") != "working"): continue
			if not since.has(t.id) or absf(since[t.id][0] - t.odometer) > .5: since[t.id] = [t.odometer, now]
			var stood: float = now - maxf(since[t.id][1], t.timetable.release_time() if t.timetable.at_stop else 0.0)
			if stood / 60.0 > wait[0]: wait[0] = snappedf(stood / 60.0, .1); wait[1] = t.id
	var began := Time.get_ticks_msec()
	var report := Trial.run(w, options, {minutes = minutes, patience = 15.0, watch = watch})
	var calls := {}
	for t: Train in report.world.trains.values():
		var tt = t.completed_timetable if t.completed_timetable != null else t.timetable
		if tt == null or t.lifecycle == "scheduled": continue
		var made := {}
		for i in tt.stops.size():
			if tt.actual_arrivals[i] >= from: made[i] = tt.actual_arrivals[i]
		if not made.is_empty(): calls[t.id] = made
	return {late = report.late, wait = wait, calls = calls, unsafe = report.unsafe, stuck = report.stuck.map(func(r): return r.train), text = report.text, notices = report.notices,
		began = report.over[0].began if not report.over.is_empty() else 0.0, ended = report.over[0].ended if not report.over.is_empty() else 0.0, run_s = (Time.get_ticks_msec() - began) / 1000}

func _place(w: RailWorld, options: Dictionary) -> Dictionary:
	if options.kind != "wires_damaged": return Overhead.feed(w, options.edge).merged({edge = options.edge})
	var tracks := [Overhead.track_between(w, options.edge)]
	if "--both" in OS.get_cmdline_user_args(): tracks.append(Overhead.track_beside(w, options.edge))
	var edges := []
	for track in tracks: edges.append_array(track)
	return {edge = options.edge, tracks = tracks, edges = edges, down = "--down" in OS.get_cmdline_user_args(), caught = 0, where = Overhead.ends_in_words(w, tracks[0])}
