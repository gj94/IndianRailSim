extends SceneTree
## A whole day of the shipped railway with things going wrong, every train by the computer:
##   <godot> --headless --path . --script res://tools/disruption_day.gd --
##     --mode=none|few|bad [--seed=1] --out=<folder> [--from=00:00] [--until=31:50] [--load=<file.bin>] [--kinds=a,b]
## none also compares the railway with the recorded state every five minutes, to the last bit: the
## proof that a day with nothing chosen is the day as it was made. Writes <out>/<mode>-<seed>.json:
## when each train came to its calls, the longest it stood, and every disruption; a save every two
## hours beside it (to go on from with --load). tools/disruption_day_table.py puts days side by side.
## A step is a second (two without disruptions, as the day was made). Ends when every train has
## finished and is in its depot, or two hours after the last booked arrival. Exit 1: something stood or was unsafe.
const Trial := preload("res://tests/disruption_trial.gd")
const Snapshot := preload("res://sim/world_snapshot.gd")
const Prepared := preload("res://persistence/prepared_state.gd")
const Times := preload("res://persistence/railway_times.gd")
const Depot := preload("res://sim/depot_workings.gd")
const Clock := preload("res://sim/world_clock.gd")
const Disruptions := preload("res://disruptions/control.gd")
const SAVE_EVERY := 7200.0
var last_digit := 0

func _initialize() -> void: call_deferred("run")

func _arg(name: String, otherwise: String = "") -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--" + name + "="): return arg.trim_prefix("--" + name + "=")
	return otherwise

func run() -> void:
	var mode := _arg("mode", "none"); var seed_value := int(_arg("seed", "1"))
	var out := _arg("out", "res://.local/disruption_days").path_join("%s-%d" % [mode, seed_value])
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out.get_base_dir()))
	var w: RailWorld
	if _arg("load").is_empty(): w = Trial.day(_arg("from", "00:00"))
	else:
		preload("res://sim/layouts/kerala_coast.gd").todays_railway(false)
		var read := Prepared.read(_arg("load"))
		var restored := Snapshot.restore(read.data) if read.ok else read
		if not restored.ok: printerr(restored.reason); quit(1); return
		w = restored.world; Trial.steady(w)
	if w.disruptions == null:
		var chosen := Disruptions.choose(w, {mode = mode, seed = seed_value, kinds = Array(_arg("kinds").split(",", false))})
		if not chosen.ok: printerr(chosen.reason); quit(1); return
	var recorded := {}
	if mode == "none":
		for row: Dictionary in Times.catalogue().data.states: recorded[int(row.clock)] = row.sha256
	var dt := 2.0 if mode == "none" else 1.0
	var last_booked := 0.0
	for t: Train in w.trains.values(): last_booked = maxf(last_booked, t.timetable.planned_arrival(t.timetable.stops.size() - 1) if t.timetable != null else 0.0)
	var until := Clock.parse_time(_arg("until")) if not _arg("until").is_empty() else last_booked + 7200.0
	var stood := {}; var unsafe := []; var same := 0; var other := []; var worst := {}; var moved := {}
	var seen := w._event_seq; var slowest := 0; var steps := 0; var drawn := 0
	var next_save := (floorf(w.clock_seconds() / SAVE_EVERY) + 1.0) * SAVE_EVERY
	var began := Time.get_ticks_msec()
	while w.clock_seconds() < until and not w.trains.values().all(func(t): return Depot.finished(w, t)):
		var before := Time.get_ticks_usec()
		w.step(dt); steps += 1
		slowest = maxi(slowest, Time.get_ticks_usec() - before)
		var now := w.clock_seconds()
		var used := {}
		for t: Train in w.active_trains():
			if not moved.has(t.id) or absf(moved[t.id][0] - t.odometer) > .5: moved[t.id] = [t.odometer, now]
			for seg: Dictionary in t.path:
				if used.has(seg.edge) and used[seg.edge] != t.id: unsafe.append("%s: %s and %s are both on %s" % [w.clock_text(), used[seg.edge], t.id, seg.edge])
				used[seg.edge] = t.id
			if t.speed > .1 or t.timetable == null or t.service_complete or t.depot.get("phase", "") == "positioning": continue
			var since: float = moved[t.id][1]
			if t.timetable.at_stop: since = maxf(since, t.timetable.release_time())
			if now - since > worst.get(t.id, [60.0])[0]:
				worst[t.id] = [now - since, now, t.path[0].edge, str(w.dispatcher().states.get(t.id, {}).get("reason", t.status))]
		for e: Dictionary in w.events:
			if e.seq > seen and e.kind in Trial.UNSAFE: unsafe.append("%s: %s" % [w.clock_text(), e.text])
		seen = w._event_seq
		if recorded.has(roundi(now)) and absf(now - roundf(now)) < .001:
			var wrong := _unlike(Prepared.read(Times.DIRECTORY.path_join("T%06d.bin" % roundi(now))).data, Prepared.reduce(Snapshot.capture(w)))
			if wrong.is_empty(): same += 1
			else: other.append(w.clock_text() + " " + ",".join(wrong))
		if fposmod(now, 600.0) < dt:
			var standing := Trial.waiting(w, moved, 20.0)
			print("%s  %d s  trains %d  slowest step %d ms  %s  going on: %s" % [w.clock_text(), (Time.get_ticks_msec() - began) / 1000, w.active_trains().size(), slowest / 1000, "same %d (%d last digits), other %s" % [same, last_digit, other.slice(0, 3)] if mode == "none" else "over %d" % w.disruptions.over.size(),
				[] if w.disruptions == null else w.disruptions.active_runs().filter(func(r): return r.kind().counts()).map(func(r): return "%s (%s)" % [r.state.kind, r.stage])])
			if not standing.is_empty(): print(Trial.told(standing))
			slowest = 0
		if now >= next_save:
			next_save += SAVE_EVERY
			if mode != "none": Prepared.write(out + ".bin", Snapshot.capture(w))
	var calls := {}
	for t: Train in w.trains.values():
		var tt = t.completed_timetable if t.completed_timetable != null else t.timetable
		calls[t.id] = {name = t.service_name, booked = range(tt.stops.size()).map(func(i): return tt.planned_arrival(i)), real = Array(tt.actual_arrivals), finished = Depot.finished(w, t), complete = t.service_complete}
	var left := w.trains.values().filter(func(t): return not Depot.finished(w, t)).map(func(t): return t.id)
	FileAccess.open(out + ".json", FileAccess.WRITE).store_string(JSON.stringify({mode = mode, seed = seed_value, ended = w.clock_text(), unsafe = unsafe, left = left, calls = calls, waits = worst,
		over = [] if w.disruptions == null else w.disruptions.over, runs = [] if w.disruptions == null else w.disruptions.runs.map(func(r): return r.state), same = same, last_digits = last_digit, other = other,
		notices = [] if w.disruptions == null else w.disruptions.feed.rows}))
	print("DAY %s seed %d: ended %s, %d s; unsafe %s; not finished %s; recorded states same %d (%d last digits), other %d %s" % [mode, seed_value, w.clock_text(), (Time.get_ticks_msec() - began) / 1000, unsafe.slice(0, 5), left, same, last_digit, other.size(), other.slice(0, 5)])
	if not left.is_empty(): print(Trial.told(Trial.waiting(w, moved, 0.0)))
	quit(0 if unsafe.is_empty() and left.is_empty() and other.is_empty() else 1)

## Where the recorded state is not the one now, to the last bit; numbers that differ by less than 1e-7 are
## counted, not named: a run in one go has a few in lengths kept for show (at 02:25 and 02:45), and the code
## of before there were disruptions (R128) has the very same ones.
func _unlike(then, now, path: String = "", found: Array = []) -> Array:
	if found.size() > 5: return found
	if typeof(then) != typeof(now): found.append(path)
	elif then is Dictionary:
		if then.keys() != now.keys(): found.append(path + " keys")
		else:
			for key in then: _unlike(then[key], now[key], "%s.%s" % [path, key], found)
	elif then is Array:
		if then.size() != now.size(): found.append(path + " size")
		else:
			for i in then.size(): _unlike(then[i], now[i], "%s[%d]" % [path, i], found)
	elif then is float and then != now and absf(then - now) < 1e-7: last_digit += 1
	elif var_to_bytes(then) != var_to_bytes(now): found.append(path)
	return found
