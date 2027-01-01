extends "res://tools/prepare_timetable_variant.gd"
## A day, or a piece of one, for checking: the same railway, dispatcher and two-second step as
## tools/prepare_timetable_variant.gd, and the same audit.json, with four things more.
##   --until=HH:MM[+24 as 26:30]  stop there (a piece), whatever is still running
##   --from-state=<file.bin>      go on from a saved state (tools' --save-at / --snapshots, or a prepared day's)
##   --resume                     go on from the last state this run itself saved, with all it had noted until then
##   --plan=<file.json>           what goes wrong (tools/whole_map/disturbed_days.py writes it):
##       {"holds": [{"train": "K1", "call": 0, "minutes": 10}],      kept that long past its time at that call
##        "slow": [{"between": ["OLR", "PUK"], "kmh": 45, "from": 420, "to": 660}]}  neighbouring stations, minutes of the day
##   --cleared=<seconds>          for a railway whose yards are not laid yet: a rake that ends where there is no yard and goes on as
##                                no other train is taken away that long after it came in (never for a day that is to be kept)
##   --cut=<service>,<service>    for a piece of a day: these are taken away a minute after they came in, because the piece has cut off
##                                the rest of their journey or the next train of their rake
##   --ring-guard                 the rule of tools/ring_guard.gd, on code whose dispatcher has none of its own
## and --save-at=, --disable-rule=, --enable-rule=, --stall-floor= as there. Never --snapshots: it makes no day.
## An empty file "save-now" put into the output folder saves the running day within half a simulated minute.
##   <godot> --headless --path . --script res://tools/whole_map/day_run.gd -- --pack=<pack> --output=<folder> [...]
## tools/whole_map/day_pieces.py runs a day in pieces with it.
const Prepared := preload("res://persistence/prepared_state.gd")
const Clock := preload("res://sim/world_clock.gd")
const Turnround := preload("res://sim/turnround.gd")
var until := INF
var from_state := ""
var plan := {}
var guard := false
var resume := false
var cleared := INF
var cut := {} # services whose rake is away once they have arrived: a piece of the day has cut off what it did next

func run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--pack="): pack_path = arg.trim_prefix("--pack=")
		elif arg.begins_with("--output="): output = arg.trim_prefix("--output=")
		elif arg.begins_with("--until="): until = parse_clock(arg.trim_prefix("--until="))
		elif arg.begins_with("--from-state="): from_state = arg.trim_prefix("--from-state=")
		elif arg == "--resume": resume = true
		elif arg.begins_with("--plan="): plan = JSON.parse_string(FileAccess.get_file_as_string(arg.trim_prefix("--plan=")))
		elif arg.begins_with("--cut="):
			for id in arg.trim_prefix("--cut=").split(",", false): cut[id] = true
		elif arg.begins_with("--cleared="): cleared = float(arg.trim_prefix("--cleared="))
		elif arg == "--ring-guard": guard = true
		elif arg.begins_with("--stall-floor="): stall_floor = maxf(2700.0, float(arg.trim_prefix("--stall-floor=")))
		elif arg.begins_with("--disable-rule="): disabled_rules.append_array(arg.trim_prefix("--disable-rule=").split(","))
		elif arg.begins_with("--enable-rule="): enabled_rules.append_array(arg.trim_prefix("--enable-rule=").split(","))
		elif arg.begins_with("--save-at="):
			for clock in arg.trim_prefix("--save-at=").split(","): save_at.append(parse_clock(clock))
	lively = true; network = true; predictive = true
	var record := {}
	if resume:
		from_state = last_saved(output + "/at")
		if from_state.is_empty(): printerr("Nothing saved to resume from in " + output); quit(1); return
		record = bytes_to_var(FileAccess.get_file_as_bytes(from_state.trim_suffix(".bin") + ".record"))
		plan = record.plan # before the slow sections are laid, or they are missing when --plan is not given again
	var w: RailWorld
	if from_state.is_empty():
		var decoded: Dictionary = Pack.decode(FileAccess.get_file_as_string(pack_path))
		if not decoded.ok: printerr("Pack: " + decoded.reason); quit(1); return
		w = decoded.world
		w.dispatcher().predictive.configure(true, false)
	else:
		preload("res://sim/layouts/kerala_coast.gd").todays_railway(false)
		var read := Prepared.read(from_state)
		if not read.ok: printerr("State: " + str(read.reason)); quit(1); return
		var restored: Dictionary = Snapshot.restore(read.data)
		if not restored.ok: printerr("State: " + restored.reason); quit(1); return
		w = restored.world
		w.dispatcher().predictive.asynchronous = false
	w.dispatcher().predictive.offline_workers = 4
	if guard: w.dispatcher()._planner = preload("res://tools/ring_guard.gd").new()
	for rule in disabled_rules + enabled_rules:
		if not w.dispatcher().rules.has(rule): printerr("Unknown rule " + rule); quit(1); return
		w.dispatcher().rules[rule] = rule in enabled_rules
	for t: Train in w.trains.values(): t.automatic = true
	w.dispatcher().manual_service = ""
	# Every station road a train's head comes onto, in order: who passed whom, and where (trial_board.py).
	var station_of := {}
	for st: Dictionary in w.stations:
		for r: String in st.platform_tracks: station_of[r] = str(st.code)
	var holds: Array = plan.get("holds", [])
	for h: Dictionary in holds:
		if not w.trains.has(h.train): printerr("No train " + str(h.train)); quit(1); return
	for i in plan.get("slow", []).size():
		var s: Dictionary = plan.slow[i]
		var edges := []
		for id: String in track_between(w, station_of, str(s.between[0]), str(s.between[1])):
			w.graph.edges[id].base_limit = float(w.graph.edges[id].get("base_limit", w.graph.edges[id].speed_limit)); edges.append(id)
		w.timed_limits.append({id = "slow-%d" % i, edges = edges, variants = [{from = float(s.from), to = float(s.to), limit = float(s.kmh) / 3.6, variant = "slow"}]})
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output))
	var began := Time.get_ticks_msec()
	var began_at := w.clock_seconds()
	for t: Train in w.trains.values():
		var tt = t.timetable
		metrics[t.id] = {name = t.service_name, priority = t.dispatch_priority, departure = tt.departure, booked_stops = tt.stops.duplicate(true), wait_seconds = 0.0, max_wait_seconds = 0.0, current_wait = 0.0}
	var trial := preload("res://sim/service_trial.gd").new(w)
	var steps := 0
	var slowest := 0
	var minutes := []
	var on_road := {}
	var passages := {}
	var resumed := []
	if resume:
		metrics = record.metrics; call_waits = record.call_waits; signal_waits = record.signal_waits; minutes = record.minutes; on_road = record.on_road; passages = record.passages
		maximum_wait = record.maximum_wait; peak = record.peak; began_at = record.began_at; steps = record.steps; began -= roundi(record.wall * 1000)
		resumed = record.get("resumed", []) + [w.clock_text()]
		while not save_at.is_empty() and float(save_at[0]) <= w.clock_seconds() + .001: save_at.pop_front()
		print("RESUMED at %s from %s" % [w.clock_text(), from_state])
	while not trial.done and w.clock_seconds() < until - .001:
		var held := {}
		for h: Dictionary in holds:
			var t: Train = w.trains[h.train]
			var on: bool = t.lifecycle == "active" and t.timetable != null and t.depot.get("phase", "") != "positioning" and t.timetable.at_stop and t.timetable.index == int(h.call) \
				and not t.service_complete and w.clock_seconds() < t.timetable.planned_departure(int(h.call)) + float(h.minutes) * 60.0
			if on:
				held[t.id] = true
				t.automatic = false; t.controller = -1
				if not h.has("held"): h.held = w.clock_seconds(); print("HELD %s %s at call %d for %.0f min" % [w.clock_text(), t.id, int(h.call), float(h.minutes)])
			elif h.has("held") and not h.has("let") and not held.has(t.id):
				h.let = w.clock_seconds(); t.automatic = true
		var before := Time.get_ticks_usec()
		trial.step()
		if cleared < INF or not cut.is_empty(): take_away(w)
		slowest = maxi(slowest, Time.get_ticks_usec() - before)
		steps += 1
		observe_waits(w, held)
		observe_starts_and_shunts(w)
		var active: Array = w.active_trains()
		peak = maxi(peak, active.size())
		for t: Train in active:
			var m: Dictionary = metrics[t.id]
			# An ended train that no yard road can take: how long, where, and which it was (day_facts.py tells them).
			if t.service_complete and t.depot.get("waiting", false) and t.depot.get("phase", "") == "unloading":
				if not m.has("no_yard"): m.no_yard = {road = t.path[0].edge, since = w.clock_seconds(), seconds = 0.0}
				m.no_yard.seconds += 2
			var edge: String = t.path[0].edge if not t.service_complete and t.depot.get("phase", "") != "positioning" else ""
			if on_road.get(t.id, "") != edge:
				if station_of.has(on_road.get(t.id, "")): passages[t.id][-1].append(roundi(w.clock_seconds()))
				if station_of.has(edge):
					if not passages.has(t.id): passages[t.id] = []
					passages[t.id].append([edge, roundi(w.clock_seconds())])
				on_road[t.id] = edge
			var waiting: bool = not t.service_complete and t.speed < .1 and (not t.timetable.at_stop or w.clock_seconds() > t.timetable.release_time() + 2) and not held.has(t.id) and not before_service(w, t)
			m.current_wait = m.current_wait + 2 if waiting else 0.0
			if waiting: m.wait_seconds += 2
			m.max_wait_seconds = maxf(m.max_wait_seconds, m.current_wait); maximum_wait = maxf(maximum_wait, m.current_wait)
			if m.current_wait > stall_seconds(t): trial.done = true; trial.ok = false; trial.report = "Wait exceeded %d minutes: %s" % [roundi(stall_seconds(t) / 60), t.id]
		if steps % 300 == 0:
			minutes.append([roundi(w.clock_seconds()), active.size(), snappedf((Time.get_ticks_msec() - began) * .001, .1), roundi(slowest / 1000.0),
				active.filter(func(t): return t.depot.get("phase", "") == "positioning").size(), active.filter(func(t): return t.service_complete).size()]) # rakes on their way to a start; ended trains
			slowest = 0
			print("%s complete=%d/%d running=%d max_wait=%.1fm wall=%.1fs" % [w.clock_text(), w.trains.values().filter(func(t): return Depot.finished(w, t)).size(), w.trains.size(), active.size(), maximum_wait / 60, (Time.get_ticks_msec() - began) * .001])
			var waiting := active.filter(func(t): return metrics[t.id].current_wait > 180).map(func(t): return {id = t.id, road = t.path[0].edge, wait = metrics[t.id].current_wait, reason = w.dispatcher().states.get(t.id, {}).get("reason", t.status)})
			if not waiting.is_empty(): print("WAITS " + JSON.stringify(waiting))
		# Last in the step, so that the record saved beside the railway has this step in it.
		var asked: bool = steps % 15 == 0 and FileAccess.file_exists(output + "/save-now")
		if asked: DirAccess.remove_absolute(ProjectSettings.globalize_path(output + "/save-now"))
		var due := false
		while not save_at.is_empty() and w.clock_seconds() >= float(save_at[0]) - .001:
			save_at.pop_front(); due = true
		if (asked or due) and not trial.done:
			DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output.path_join("at")))
			var file := output + "/at/T%06d.bin" % roundi(w.clock_seconds())
			save_state(file, whole_state(w))
			save_record(file, {metrics = metrics, call_waits = call_waits, signal_waits = signal_waits, minutes = minutes, on_road = on_road, passages = passages,
				maximum_wait = maximum_wait, peak = peak, plan = plan, began_at = began_at, steps = steps, resumed = resumed, wall = (Time.get_ticks_msec() - began) * .001})
			print("SAVED " + file)
	var stopped: bool = trial.done and not trial.ok
	for t: Train in w.trains.values():
		var tt = t.completed_timetable if t.completed_timetable != null else t.timetable
		var m: Dictionary = metrics[t.id]
		m.actual_arrivals = tt.actual_arrivals; m.actual_departures = tt.actual_departures
		m.stabled = Depot.finished(w, t)
		m.yard = str(t.depot.get("road", "")) if t.depot.get("phase", "") in ["stabled", "working"] else "" # the yard road it went to, so that a rake put away far off is seen
		m.lifecycle = t.lifecycle
		m.arrival_delay = maxf(0, tt.actual_arrivals[-1] - tt.planned_arrival(tt.stops.size() - 1)) if t.service_complete else -1
	var finished: int = w.trains.values().filter(func(t): return Depot.finished(w, t)).size()
	var audit := {ok = not stopped and w.events.is_empty(), report = trial.report if trial.done else "Stopped at " + w.clock_text() + " as asked", maximum_wait = maximum_wait, wall_seconds = (Time.get_ticks_msec() - began) * .001,
		from_clock = began_at, clock = w.clock_seconds(), events = w.events, finished = finished, total = w.trains.size(), peak_active = peak, pack_sha256 = FileAccess.get_sha256(pack_path), wait_policy = "lively",
		dispatcher = "predictive", delay = 0.0, delay_service = "", delay_at = 0.0, plan = plan, ring_guard = guard, minutes = minutes, resumed = resumed}
	json_file(output + "/audit.json", {audit = audit, services = metrics, passages = passages, stations = w.stations.map(func(s): return {code = s.code, name = s.name, s = s.s, half = s.yard_half}), history = w.dispatch_history, station_waits = call_waits.values(), signal_waits = signal_waits.values()})
	if stopped or not w.events.is_empty():
		var f := FileAccess.open_compressed(output + "/failure.bin", FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD)
		f.store_var(Snapshot.capture(w)); f.close()
	print("AUDIT ok=%s finished=%d/%d events=%d longest=%.1fm wall=%.0fs %s" % [audit.ok, finished, w.trains.size(), w.events.size(), maximum_wait / 60, audit.wall_seconds, audit.report])
	quit(0 if audit.ok else 1)

## The railway with two clocks that Snapshot.capture() keeps only in a player's save, and leaves out of a trial's:
## when services next enter, and since when a train gives way to a Vande Bharat.
func whole_state(w: RailWorld) -> Dictionary:
	var state := capture(w)
	state.service_entry = w._next_service_entry
	if not w.dispatcher()._vb_yield.is_empty(): state.vb_yield = w.dispatcher()._vb_yield.duplicate(true)
	return state

func take_away(w: RailWorld) -> void:
	for t: Train in w.active_trains():
		if not t.service_complete or t.speed > .01 or t.depot.get("phase", "") not in ["", "unloading"] or Turnround.forms(w, t) != null: continue
		var limit := 60.0 if cut.has(t.id) else cleared
		if limit == INF or (not cut.has(t.id) and has_yard(w, t.path[0].edge)): continue
		var tt = t.completed_timetable if t.completed_timetable != null else t.timetable
		if w.clock_seconds() - tt.actual_arrivals[-1] > limit: t.lifecycle = "stored"; t.depot.phase = "stabled"; t.depot.stabled_at = w.clock_seconds()
		elif not t.depot.is_empty(): t.depot.release = w.clock_seconds() + 60.0 # it would set out for a yard far away

func has_yard(w: RailWorld, road: String) -> bool:
	for st: Dictionary in w.stations:
		if road in st.platform_tracks: return w.depots.values().any(func(d): return str(d.get("station", "")) == str(st.code))
	return false

## What the run has noted so far, beside the saved railway: with both, --resume goes on as if there had been no break.
## Written last and renamed when whole: a state without one was cut off and is not used.
func save_record(state_file: String, record: Dictionary) -> void:
	var file := state_file.trim_suffix(".bin") + ".record"
	var f := FileAccess.open(file + ".part", FileAccess.WRITE)
	f.store_buffer(var_to_bytes(record)); f.close()
	DirAccess.rename_absolute(ProjectSettings.globalize_path(file + ".part"), ProjectSettings.globalize_path(file))

func last_saved(folder: String) -> String:
	var names := Array(DirAccess.get_files_at(folder)).filter(func(n): return n.ends_with(".record") and FileAccess.file_exists(folder + "/" + n.trim_suffix(".record") + ".bin"))
	names.sort()
	return "" if names.is_empty() else folder + "/" + str(names[-1]).trim_suffix(".record") + ".bin"

## Every piece of track between two neighbouring stations, either way, their own roads left out.
func track_between(w: RailWorld, station_of: Dictionary, a: String, b: String) -> Array:
	var out := {}
	for ends in [[a, b], [b, a]]:
		for road: String in station_of:
			if station_of[road] != ends[0]: continue
			for d in [1, -1]:
				if not w.graph.allows(road, d): continue
				for link: Array in preload("res://tools/tt_builder/check/network.gd")._explore(w, road, d, station_of):
					if station_of[link[0]] != ends[1]: continue
					for id: String in link[2]:
						if not station_of.has(id): out[id] = true
	if out.is_empty(): push_error("No track straight from %s to %s" % [a, b])
	return out.keys()

## observe_station_waits() with any number of trains kept back on purpose.
func observe_waits(w: RailWorld, held: Dictionary) -> void:
	if held.is_empty():
		observe_station_waits(w, "")
		return
	var before := {}
	for id: String in held: before[id] = float(call_waits.get("%s:call:%d" % [id, w.trains[id].timetable.index], {seconds = 0.0}).seconds)
	observe_station_waits(w, "")
	for id: String in held:
		var key := "%s:call:%d" % [id, w.trains[id].timetable.index]
		if not call_waits.has(key) or call_waits[key].seconds == before[id]: continue
		if before[id] == 0.0: call_waits.erase(key)
		else: call_waits[key].seconds = before[id]
