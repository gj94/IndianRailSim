extends SceneTree
## The child process of checker.simulate(): runs a ttb/1 document's services on
## the sim (the services alone on the railway, the game's Predictive V2
## dispatcher, as tools/prepare_timetable_variant.gd runs a day) and writes what
## they did. Progress goes to <out>/progress.json, the answer to
## <out>/result.json (sim_job.gd reads both).
##
## <godot> --headless --path . --script res://tools/tt_builder/check/sim_runner.gd -- --doc=<file> --out=<folder> --native-core
const Network := preload("res://tools/tt_builder/check/network.gd")
const Export := preload("res://tools/tt_builder/core/export_game.gd")
const Catalogue := preload("res://tools/tt_builder/core/catalogue.gd")
const Builder := preload("res://tools/tt_builder/core/catalogue_build.gd")
const Pack := preload("res://sim/service_pack.gd")
const Trial := preload("res://sim/service_trial.gd")
const Depot := preload("res://sim/depot_workings.gd")
const Clock := preload("res://sim/world_clock.gd")

## A stand longer than this outside a booked call (or past the booked
## departure at one) is reported as a hold.
const HOLD_SECONDS := 60.0
## Later than this at a call is reported.
const LATE_SECONDS := 120.0
const STEP := 1.0

var out := ""
var began := 0

func _initialize() -> void:call_deferred("run")

func run() -> void:
	began = Time.get_ticks_msec()
	var doc_path := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--doc="):doc_path = arg.trim_prefix("--doc=")
		if arg.begins_with("--out="):out = arg.trim_prefix("--out=")
	if out.is_empty():
		printerr("--out is required")
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(out)
	var doc = JSON.parse_string(FileAccess.get_file_as_string(doc_path))
	if not doc is Dictionary:
		finish({ok = false, error = "The document could not be read"})
		return
	progress(0.0, -1.0, "Reading the railway")
	var m := Network.model(true)
	var cat := Catalogue.load()
	progress(0.0, -1.0, "Building the services")
	# The game's own service file for the document (the core's export), on the
	# shipped railway.
	var exported: Dictionary = Export.to_pack(doc, cat, null, false)
	if not exported.ok:
		finish({ok = false, error = exported.error, findings = exported.get("findings", []).filter(func(f): return f.severity == "error")})
		return
	var built: Dictionary = Builder.on_shipped_railway(func(): return Pack.build(exported.pack))
	if not built.ok:
		finish({ok = false, error = built.reason})
		return
	var stops_by := {}
	for k in doc.services.size():
		var id := str(doc.services[k].id)
		# The export says which stop each call became; else work it out.
		stops_by[id] = Array(exported.calls[id]).map(func(x): return int(x)) if exported.get("calls", {}).has(id) else call_stops(doc.services[k], exported.pack.services[k], m)
	var w: RailWorld = built.world
	w.dispatcher().predictive.configure(true, false)
	w.dispatcher().predictive.offline_workers = 4
	for t: Train in w.trains.values():t.automatic = true
	w.dispatcher().manual_service = ""
	var trial := Trial.new(w)
	# --profile: where the step's time goes (RailWorld.profile_usec), in the result.
	w.profile_enabled = "--profile" in OS.get_cmdline_user_args()
	var stepped_from := Time.get_ticks_msec()
	var first := INF
	var last := -INF
	for t: Train in w.trains.values():
		first = minf(first, t.timetable.departure)
		last = maxf(last, t.timetable.planned_arrival(t.timetable.stops.size() - 1))
	# The passes to time: station code -> call index, by service.
	var passes := {}
	for s: Dictionary in doc.services:
		var calls: Array = s.calls
		for k in calls.size():
			if k > 0 and k < calls.size() - 1 and bool(calls[k].get("pass", false)):
				if not passes.has(s.id):passes[s.id] = {}
				passes[s.id][str(calls[k].station)] = k
	var passed := {}
	var holds := {}
	var standing := {}
	var wall_last := 0
	while not trial.done:
		# Nothing on the railway and nothing coming out for a while: on to then.
		var idle := _idle_until(w)
		if idle > w.clock_seconds() + 60.0:w.time += idle - w.clock_seconds()
		trial.step(STEP)
		var now := w.clock_seconds()
		for t: Train in w.trains.values():
			if t.lifecycle != "active" or t.path.is_empty():continue
			_observe_pass(m, t, now, passes, passed)
			_observe_hold(w, m, t, now, holds, standing)
		if Time.get_ticks_msec() - wall_last > 400:
			wall_last = Time.get_ticks_msec()
			var done_count := w.trains.values().filter(func(t): return Depot.finished(w, t)).size()
			progress(clampf((now - first) / maxf(60.0, last - first), 0.0, 1.0), now, "%s · %d of %d services finished" % [Clock.format_time(now), done_count, w.trains.size()])
			if FileAccess.file_exists(out.path_join("cancel")):
				finish({ok = false, error = "Cancelled"})
				return
	var services := []
	var findings := []
	for s: Dictionary in doc.services:
		var id := str(s.id)
		var t: Train = w.trains.get(id)
		if t == null:continue
		var tt = t.completed_timetable if t.completed_timetable != null else t.timetable
		var stops_of: Array = stops_by[id]
		var rows := []
		# Lateness once where it begins, and at the end.
		var reported_late := false
		for k in s.calls.size():
			var c: Dictionary = s.calls[k]
			var row := {station = str(c.station), sched_arr = float(c.get("arr", -1)), sched_dep = float(c.get("dep", -1)), sim_arr = -1.0, sim_dep = -1.0, late_s = 0.0, platform = ""}
			var stop: int = stops_of[k]
			if stop >= 0:
				row.sim_arr = float(tt.actual_arrivals[stop]) if k > 0 else -1.0
				row.sim_dep = float(tt.actual_departures[stop]) if k < s.calls.size() - 1 else -1.0
				row.platform = str(tt.stops[stop].block)
			else:
				var p: Dictionary = passed.get(id, {}).get(row.station, {})
				row.sim_arr = float(p.get("clock", -1.0))
				row.sim_dep = row.sim_arr
				row.platform = str(p.get("road", ""))
				if row.sched_arr < 0:row.sched_arr = row.sched_dep
				if row.sched_dep < 0:row.sched_dep = row.sched_arr
			if k > 0 and row.sim_arr >= 0 and row.sched_arr >= 0:row.late_s = row.sim_arr - row.sched_arr
			elif k == 0 and row.sim_dep >= 0 and row.sched_dep >= 0:row.late_s = row.sim_dep - row.sched_dep
			if row.sim_dep >= 0 and row.sched_dep >= 0:row.dep_late_s = row.sim_dep - row.sched_dep
			rows.append(row)
			if k > 0 and row.sim_arr < 0 and (stop >= 0 or row.sched_arr >= 0):
				findings.append({service = id, call_index = k, severity = "error", kind = "not_reached", message = "%s did not reach %s in the simulation." % [id, _name(m, row.station)], suggestion = {}, detail = {}})
			elif k > 0 and row.late_s > LATE_SECONDS and (k == s.calls.size() - 1 or not reported_late):
				reported_late = true
				findings.append({service = id, call_index = k, severity = "warn", kind = "late", message = "%s reached %s %s late in the simulation%s." % [id, _name(m, row.station), _duration(row.late_s), _why(holds.get(id, []), k)], suggestion = {}, detail = {late_s = row.late_s}})
		var held: Array = holds.get(id, [])
		# Back from the service file's stops to the document's calls.
		var call_of := {}
		for k in stops_of.size():
			if int(stops_of[k]) >= 0:call_of[int(stops_of[k])] = k
		for h: Dictionary in held:
			h.call = int(call_of.get(h.stop if h.at_stop else h.stop - 1, -1))
			h.erase("reasons")
		for h: Dictionary in held:
			if h.seconds < HOLD_SECONDS:continue
			findings.append({service = id, call_index = h.call, severity = "info" if h.seconds < 300 else "warn", kind = "held",
				message = "%s was held %s %s from %s (%s)." % [id, _duration(h.seconds), h.where, Clock.format_time(h.from).substr(0, 5), h.reason], suggestion = {}, detail = h})
		services.append({id = id, calls = rows, holds = held.filter(func(h): return h.seconds >= HOLD_SECONDS), finished = Depot.finished(w, t)})
	for e: Dictionary in w.events:
		findings.append({service = str(e.get("train", "")), call_index = -1, severity = "error", kind = "safety", message = str(e.get("text", "")), suggestion = {}, detail = {}})
	if not trial.ok:
		findings.append({service = "", call_index = -1, severity = "error", kind = "stalled", message = trial.report, suggestion = {}, detail = {}})
	var timing := {build_s = (stepped_from - began) * .001, step_s = (Time.get_ticks_msec() - stepped_from) * .001}
	if w.profile_enabled:timing.profile_ms = w.profile_usec.keys().map(func(k): return "%s %.0f" % [k, w.profile_usec[k] / 1000.0])
	finish({ok = true, error = "", services = services, findings = findings, report = trial.report, finished = trial.ok, timing = timing,
		clock = w.clock_seconds(), sim_seconds = w.clock_seconds() - w.clock_start, native = RailWorld.native_core and w._core != null})

## While no train is on the railway, the clock time the first one may come out
## (its depot start can be up to SINGLE_LINE_EARLY_LEAD before its departure,
## service entry PREPARATION before); -INF while any train is out.
static func _idle_until(w: RailWorld) -> float:
	var next := INF
	for t: Train in w.trains.values():
		if t.lifecycle == "active":return -INF
		if t.lifecycle == "scheduled" and t.timetable != null:next = minf(next, float(t.timetable.departure))
	if is_inf(next):return -INF
	return next - maxf(preload("res://sim/depot_starts.gd").SINGLE_LINE_EARLY_LEAD, preload("res://sim/service_lifecycle.gd").PREPARATION) - 60.0

## Which stop of the game's service each call of the document became (-1: a
## pass). The export writes a stop for every call that is not a pass, and for a
## pass the shortest way would miss (a technical stop), in order.
static func call_stops(service: Dictionary, made: Dictionary, m: Dictionary) -> Array:
	var calls: Array = service.calls
	var stops: Array = made.stops
	var out := []
	var j := 0
	for k in calls.size():
		var passing: bool = k > 0 and k < calls.size() - 1 and bool(calls[k].get("pass", false))
		var name: String = str(m.stations.get(str(calls[k].station), {}).get("name", ""))
		if not passing or (j < stops.size() and bool(stops[j].get("technical", false)) and str(stops[j].name) == name):
			out.append(j)
			j += 1
		else:out.append(-1)
	return out

func _observe_pass(m: Dictionary, t: Train, now: float, passes: Dictionary, passed: Dictionary) -> void:
	if not passes.has(t.id):return
	var head: Dictionary = t.path[0]
	if not m.roads.has(head.edge):return
	var code: String = m.roads[head.edge].station
	if not passes[t.id].has(code):return
	if passed.get(t.id, {}).has(code):return
	var ahead: float = (t.head_s - Network.centre(m, head.edge)) * head.dir
	if ahead >= 0.0 and t.speed > .1:
		if not passed.has(t.id):passed[t.id] = {}
		passed[t.id][code] = {clock = now - ahead / t.speed, road = head.edge}

## A stand outside a booked call, or past the booked departure at one: where,
## from when, how long and why (the dispatcher's reason).
func _observe_hold(w: RailWorld, m: Dictionary, t: Train, now: float, holds: Dictionary, standing: Dictionary) -> void:
	var tt = t.timetable
	var waiting: bool = tt != null and not t.service_complete and t.speed < .1 and t.depot.get("phase", "") != "positioning"
	if waiting and tt.at_stop and now <= tt.release_time() + 2.0:waiting = false
	if not waiting:
		standing.erase(t.id)
		return
	var key := "%d|%s" % [tt.index if tt.at_stop else -1, t.path[0].edge]
	var reason: String = w.dispatcher().states.get(t.id, {}).get("reason", t.status)
	if not standing.has(t.id) or standing[t.id].key != key:
		var road: String = t.path[0].edge
		var where := ("at " + _name(m, m.roads[road].station)) if m.roads.has(road) else "on the line (%s)" % road
		standing[t.id] = {key = key, entry = {where = where, from = now, seconds = 0.0, reason = reason, stop = int(tt.index), at_stop = bool(tt.at_stop), call = -1, reasons = {}}}
		if not holds.has(t.id):holds[t.id] = []
		holds[t.id].append(standing[t.id].entry)
	var entry: Dictionary = standing[t.id].entry
	entry.seconds += STEP
	entry.reasons[reason] = float(entry.reasons.get(reason, 0.0)) + STEP
	# The reason that held it longest.
	var best := ""
	for r: String in entry.reasons:
		if best.is_empty() or entry.reasons[r] > entry.reasons[best]:best = r
	entry.reason = best

func _why(held: Array, _k: int) -> String:
	var worst := {}
	for h: Dictionary in held:
		if worst.is_empty() or h.seconds > worst.seconds:worst = h
	if worst.is_empty() or worst.seconds < HOLD_SECONDS:return ""
	return "; it was held longest %s (%s, %s)" % [worst.where, worst.reason, _duration(worst.seconds)]

func progress(fraction: float, clock: float, text: String) -> void:
	_write(out.path_join("progress.json"), {fraction = fraction, clock = clock, text = text, wall = (Time.get_ticks_msec() - began) * .001})

func finish(result: Dictionary) -> void:
	result.wall_seconds = (Time.get_ticks_msec() - began) * .001
	_write(out.path_join("result.json"), result)
	quit(0 if result.get("ok", false) else 1)

func _write(path: String, data: Dictionary) -> void:
	var temporary := path + ".tmp"
	var f := FileAccess.open(temporary, FileAccess.WRITE)
	if f == null:return
	f.store_string(JSON.stringify(data))
	f.close()
	DirAccess.rename_absolute(temporary, path)

func _name(m: Dictionary, code: String) -> String:
	return str(m.stations[code].name) if m.stations.has(code) else code

func _duration(seconds: float) -> String:
	var s := roundi(absf(seconds))
	if s < 60:return "%d s" % s
	if s % 60 == 0:return "%d min" % (s / 60)
	return "%d min %d s" % [s / 60, s % 60]
