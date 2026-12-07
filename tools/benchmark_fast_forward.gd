extends SceneTree
## Fast-forward experiment (docs: progress log, 30 Nov 2026): simulated seconds per wall second for a slice length
## and dispatcher interval, with the things that would show harm.
const Times := preload("res://persistence/railway_times.gd")
const Clock := preload("res://sim/world_clock.gd")
func _initialize() -> void:call_deferred("run")
func run() -> void:
	var directory := "res://data/timetables/round_the_clock/times"
	var text := "13:00"; var slice := 0.05; var interval := 1.0; var minutes := 60
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--times="):directory = arg.trim_prefix("--times=")
		if arg.begins_with("--clock="):text = arg.trim_prefix("--clock=")
		if arg.begins_with("--slice="):slice = float(arg.trim_prefix("--slice="))
		if arg.begins_with("--interval="):interval = float(arg.trim_prefix("--interval="))
		if arg.begins_with("--minutes="):minutes = int(arg.trim_prefix("--minutes="))
	var clock := Clock.parse_time(text)
	var id := "T%06d" % roundi(clock)
	var restored: Dictionary = Times.load_state({id=id, file=id + ".bin", clock=clock, sha256=FileAccess.get_sha256(directory.path_join(id + ".bin"))}, directory)
	if not restored.ok:print("FF LOAD FAILED ", restored.get("reason", "")); quit(); return
	var w: RailWorld = restored.world
	w.simulation_workers = 0
	if "--async" not in OS.get_cmdline_user_args():
		w.dispatcher().predictive.asynchronous = false
		w.dispatcher().predictive.offline_workers = 4
	if "--profile" in OS.get_cmdline_user_args():w.profile_enabled = true
	# RailWorld.max_slice exists on the fast-forward branch only; 0.05 s elsewhere.
	if "max_slice" in w:w.max_slice = slice
	elif absf(slice - .05) > .000001:
		print("FF this build has a fixed 0.05 s slice; --slice ignored"); slice = .05
	w.dispatcher().interval = interval
	var events_before := w.events.size()
	var arrivals := {}
	var worst_error := 0.0; var total_error := 0.0; var stops_seen := 0; var missed := {}
	var began := Time.get_ticks_usec()
	for i in minutes * 30:
		w.step(2.0)
		for t: Train in w.active_trains():
			var tt = t.timetable
			if tt == null:continue
			if tt.missed_stop:missed[t.id] = true
			if tt.at_stop and t.speed < .01 and tt.index > 0 and not arrivals.has(t.id + ":" + str(tt.index)) and t.completed_timetable == null:
				var stop: Dictionary = tt.stops[tt.index]
				if stop.get("boundary", "") != "" or t.path[0].edge != stop.block:continue
				arrivals[t.id + ":" + str(tt.index)] = true
				var error := absf(t.head_s - float(stop.s))
				worst_error = maxf(worst_error, error); total_error += error; stops_seen += 1
	var wall := (Time.get_ticks_usec() - began) / 1000000.0
	if w.profile_enabled:
		var rows := []
		for phase: String in w.profile_usec:
			if not phase.begins_with("share."):rows.append([w.profile_usec[phase] / 1000.0 / (minutes * 60.0), phase])
		rows.sort_custom(func(a, b):return a[0] > b[0])
		print("FFPROFILE ms per simulated second: ", ", ".join(rows.slice(0, 16).map(func(r):return "%s=%.1f" % [r[1], r[0]])))
	var kinds := {}
	for e in w.events.slice(events_before):kinds[e.kind] = int(kinds.get(e.kind, 0)) + 1
	var finished := 0
	for t: Train in w.trains.values():
		if t.service_complete:finished += 1
	print("FF clock=%s slice=%.3f interval=%.1f sim_min=%d wall_s=%.1f rate=x%.1f active=%d finished=%d stops=%d stop_error_mean=%.2fm worst=%.2fm missed=%s events=%s" % [text, slice, interval, minutes, wall, minutes * 60.0 / wall, w.active_trains().size(), finished, stops_seen, total_error / maxi(1, stops_seen), worst_error, str(missed.keys()), str(kinds)])
	quit()
