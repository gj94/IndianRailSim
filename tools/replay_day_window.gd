extends SceneTree
## Replay part of an operating day for dispatcher work (1 December 2026).
## A disturbed rehearsal cannot write saved states, so a dispatcher change to a
## situation late in the delayed day would need the whole day each time. This
## tool runs the day exactly as tools/prepare_timetable_variant.gd does (2 s
## calls, forecasts in step, every train automatic), saves the whole world at a
## chosen clock, and later resumes from that file and watches chosen trains.
##
##   save:   --pack=<pack.json> [--delay=600 --delay-at=27000 --delay-service=K1]
##           --save-at=14:50 --save=res://.local/replay/delayed-1450.bin
##   replay: --load=res://.local/replay/delayed-1450.bin --until=17:30
##           [--watch=M064,L057] [--every=120]
## Replay prints each watched train's place, speed and dispatcher reason every
## --every simulated seconds, then every wait over ten minutes in the window.
const Pack := preload("res://sim/service_pack.gd")
const Snapshot := preload("res://sim/world_snapshot.gd")
const Clock := preload("res://sim/world_clock.gd")
func _initialize() -> void:call_deferred("run")

func option(name: String, fallback: String = "") -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--" + name + "="):return arg.trim_prefix("--" + name + "=")
	return fallback

func prepare(w: RailWorld, fresh: bool) -> void:
	if fresh:w.dispatcher().predictive.configure(true, false)
	else:w.dispatcher().predictive.asynchronous = false
	w.dispatcher().predictive.offline_workers = 4
	w.dispatcher().enabled = true
	# --disable-rule=a,b switches dispatcher rules off, as the rehearsal tool does.
	for rule in option("disable-rule").split(",", false):
		if w.dispatcher().rules.has(rule):w.dispatcher().rules[rule] = false
		else:printerr("Unknown rule " + rule)
	for rule in option("enable-rule").split(",", false):
		if w.dispatcher().rules.has(rule):w.dispatcher().rules[rule] = true
		else:printerr("Unknown rule " + rule)

func run() -> void:
	var load_path := option("load")
	if load_path.is_empty():
		save()
	else:
		replay(load_path)
	quit()

func save() -> void:
	var decoded: Dictionary = Pack.decode(FileAccess.get_file_as_string(option("pack", "res://art/timetables/kerala-coast-overtakes-v2.json")))
	if not decoded.ok:printerr(decoded.reason); return
	var w: RailWorld = decoded.world
	prepare(w, true)
	for t: Train in w.trains.values():t.automatic = true
	w.dispatcher().manual_service = ""
	var delay := float(option("delay", "0")); var delay_at := float(option("delay-at", "0")); var service := option("delay-service", "K1")
	var target := Clock.parse_time(option("save-at", "12:00"))
	var began := Time.get_ticks_msec()
	while w.clock_seconds() < target - .001 and w.events.is_empty():
		var held: bool = delay > 0 and w.time >= delay_at and w.time < delay_at + delay
		w.trains[service].automatic = not held
		if held:w.trains[service].controller = -1
		w.step(2.0)
	var path := option("save", "res://.local/replay/state.bin")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_var(Snapshot.capture(w)); file.close()
	print("REPLAY saved %s at %s events=%d native=%s wall=%.0fs" % [path, w.clock_text(), w.events.size(), RailWorld.native_core, (Time.get_ticks_msec() - began) * .001])

func replay(path: String) -> void:
	if not FileAccess.file_exists(path):printerr("No saved state " + path); return
	# Its own states are plain; the day tool's (--save-at) and a prepared day's are compressed.
	var saved := preload("res://persistence/prepared_state.gd").read(path)
	var restored: Dictionary = Snapshot.restore(saved.data if saved.ok else FileAccess.open(path, FileAccess.READ).get_var(false))
	if not restored.ok:printerr(restored.reason); return
	var w: RailWorld = restored.world
	prepare(w, false)
	var until := Clock.parse_time(option("until", "23:59"))
	var watch: PackedStringArray = option("watch").split(",", false)
	var every := float(option("every", "120"))
	var waits := {}; var longest := {}; var where := {}
	var next_print := w.clock_seconds()
	var told := {}
	print("REPLAY from %s to %s native=%s" % [w.clock_text(), option("until", "23:59"), RailWorld.native_core])
	while w.clock_seconds() < until - .001 and w.events.is_empty():
		if w.clock_seconds() >= next_print - .001:
			next_print += every
			for id in watch:
				if not w.trains.has(id):continue
				var t: Train = w.trains[id]
				if t.lifecycle != "active":continue
				var state: Dictionary = w.dispatcher().states.get(id, {})
				print("  %s %s %-22s %5.1f m/s  %s | %s" % [w.clock_text(), id, t.path[0].edge, t.speed, str(state.get("status", "")), str(state.get("reason", t.status)).left(120)])
		w.step(2.0)
		for id: String in w.dispatch_holds:
			var hold: Dictionary = w.dispatch_holds[id]
			var key := "%s %s %s" % [id, hold.other, hold.station]
			if hold.get("over_follow", false) and not told.has(key):
				told[key] = true; print("  NOT BEHIND %s %s stands at %s for %s" % [w.clock_text(), id, hold.station, hold.other])
		for t: Train in w.active_trains():
			var waiting: bool = not t.service_complete and t.speed < .1 and t.timetable != null and (not t.timetable.at_stop or w.clock_seconds() > t.timetable.release_time() + 2)
			waits[t.id] = float(waits.get(t.id, 0.0)) + 2.0 if waiting else 0.0
			if waits[t.id] > float(longest.get(t.id, 0.0)):
				longest[t.id] = waits[t.id]; where[t.id] = t.path[0].edge
	var rows := []
	for id in longest:
		if longest[id] >= 600.0:rows.append([longest[id], id])
	rows.sort_custom(func(a, b):return a[0] > b[0])
	print("REPLAY ended %s events=%d; waits of ten minutes or more in the window:" % [w.clock_text(), w.events.size()])
	for row in rows:print("  WAIT %s %.1f min at %s" % [row[1], row[0] / 60.0, where[row[1]]])
	if rows.is_empty():print("  none")
	# --late=V: each such train's lateness at the last call it made, for comparing two replays.
	if not option("late").is_empty():
		for id in w.trains:
			var t: Train = w.trains[id]
			var tt = t.completed_timetable if t.completed_timetable != null else t.timetable
			if not str(id).left(1) in option("late").split(",") or tt == null:continue
			for i in range(tt.stops.size() - 1, -1, -1):
				if i < tt.actual_arrivals.size() and float(tt.actual_arrivals[i]) > 0.0:
					print("LATE %s %.1f at %s" % [id, (tt.actual_arrivals[i] - tt.planned_arrival(i)) / 60.0, str(tt.stops[i].block).get_slice("_P", 0)]); break
