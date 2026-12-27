extends RefCounted
## Runs a railway with a disruption on it and says whether it came through: the disruption
## ended, every train got on its way, no safety rule was broken, and the run repeats exactly.
## For the tests of every kind (docs/disruptions/base.md "Testing a kind"):
##
##   const Trial := preload("res://tests/disruption_trial.gd")
##   func test_x():
##       return Trial.passes(Trial.small_line, {mode = "one", kind = "x", after = 60}, {minutes = 60})
##
## passes() gives true or a text that names the trains that stand and what each waits for.
## tools/disruption_window.gd does the same with a window of the shipped day.
const Disruptions := preload("res://disruptions/control.gd")
const Places := preload("res://disruptions/places.gd")
const Snapshot := preload("res://sim/world_snapshot.gd")
const HZ := 20
## Events of RailWorld that mean a train went where it should not, or nearly.
const UNSAFE := ["spad", "safety", "warning"]

## Six trains on the made-up double line of three stations with four roads each
## (sim/layouts/southern_corridor.gd), all ready at once, dispatched automatically.
static func small_line() -> RailWorld:
	var w := preload("res://sim/layouts/traffic_service.gd").build()
	w.dispatcher().enabled = true
	return w

## Six trains both ways on a made-up single line of five stations with two roads each
## (tests/test_crossing_plan_way_out.gd): every train has to cross others, so a disruption that
## can lock a railway up is most likely to do it here. They reach their last calls in about
## 65 minutes without one. It is no railway the game can load: passes() repeats it without a save.
static func single_line() -> RailWorld:
	var w: RailWorld = preload("res://tests/test_crossing_plan_way_out.gd")._crossing(true)
	w.dispatcher().future_clearances.enabled = true
	w.dispatcher().enabled = true
	w.set_meta("made_up", true)
	return w

## The shipped day from a recorded five-minute state, forecasts computed in step so that a
## run repeats. Slow: a minute to load, 5 s a simulated minute. Not for the test suite.
static func day(clock: String) -> RailWorld:
	var Times := preload("res://persistence/railway_times.gd")
	preload("res://sim/receiving_berths.gd")._arrivals.clear() # (static: it outlives a railway, and last digits come from who asked first)
	preload("res://sim/layouts/kerala_coast.gd").todays_railway(false)
	var at := roundi(preload("res://sim/world_clock.gd").parse_time(clock))
	var catalogue := Times.catalogue()
	assert(catalogue.ok, catalogue.reason)
	var rows: Array = catalogue.data.states.filter(func(r): return r.id == "T%06d" % at)
	assert(rows.size() == 1, "no recorded state at " + clock)
	var loaded := Times.load_state(rows[0])
	assert(loaded.ok, loaded.reason)
	steady(loaded.world)
	return loaded.world

static func steady(w: RailWorld) -> void:
	w.simulation_workers = 0
	w.dispatcher().predictive.asynchronous = false
	w.dispatcher().predictive.offline_workers = 4

static func world_hash(w: RailWorld) -> String:
	var context := HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	context.update(var_to_bytes(Snapshot.capture(w)))
	return context.finish().hex_encode()

## One run. `options`: as for Disruptions.choose() ({} or mode "none": none). `how`:
##   minutes    simulated minutes in all (60)
##   patience   a train that ought to move and stands this many minutes at the end is stuck (15)
##   finish     every train must have ended its service (small lines: true asks it)
##   save_at    save and load the railway after this many minutes and go on from the save
##   watch      Callable(w, report), asked once a simulated second
##   print      say how it goes, every five simulated minutes
## The report: {ok, text, hash, world, notices, over, stuck, unsafe, late}.
static func run(w: RailWorld, options: Dictionary, how: Dictionary = {}) -> Dictionary:
	var report := {ok = false, text = "", hash = "", world = w, notices = [], over = [], stuck = [], unsafe = [], late = 0.0}
	var chosen := Disruptions.choose(w, options)
	if not chosen.ok:
		report.text = chosen.reason
		return report
	var minutes := float(how.get("minutes", 60))
	var watch: Callable = how.get("watch", Callable())
	var seen := w._event_seq
	var moved := {} # train -> [odometer, the clock when it last changed]
	for second in int(minutes * 60):
		if how.has("save_at") and second == int(how.save_at * 60):
			var loaded := Snapshot.restore(bytes_to_var(var_to_bytes(Snapshot.capture(w))))
			if not loaded.ok:
				report.text = "the save made after %s minutes does not load: %s" % [how.save_at, loaded.reason]
				return report
			w = loaded.world
			steady(w)
			report.world = w
		for i in HZ: w.step(1.0 / HZ)
		if w.has_meta("made_up"):
			# No depot there: a train that has finished leaves the railway.
			for t: Train in w.active_trains():
				if t.service_complete and t.speed < .01: t.lifecycle = "stored"; t.path = []
		var used := {}
		for t: Train in w.active_trains():
			if not moved.has(t.id) or absf(moved[t.id][0] - t.odometer) > .5: moved[t.id] = [t.odometer, w.clock_seconds()]
			for seg: Dictionary in t.path:
				if used.has(seg.edge) and used[seg.edge] != t.id: report.unsafe.append("%s: %s and %s are both on %s" % [w.clock_text(), used[seg.edge], t.id, seg.edge])
				used[seg.edge] = t.id
		for e: Dictionary in w.events:
			if e.seq > seen and e.kind in UNSAFE: report.unsafe.append("%s: %s" % [w.clock_text(), e.text])
		seen = w._event_seq
		if w.disruptions != null:
			for id: String in w.disruptions.caution:
				if w.trains[id].speed > w.disruptions.caution[id].speed + .5: report.unsafe.append("%s: %s runs at %d km/h past a signal at danger" % [w.clock_text(), id, roundi(w.trains[id].speed * 3.6)])
		if watch.is_valid(): watch.call(w, report)
		# All are home and nothing goes on: the rest of the time would show nothing more.
		if how.get("finish", false) and second > float(how.get("save_at", 0)) * 60.0 and (w.disruptions == null or w.disruptions.runs.is_empty()) and w.trains.values().all(func(t): return t.service_complete and t.speed < .01): break
		if how.get("print", false) and second % 300 == 299:
			print(w.clock_text(), "  trains ", w.active_trains().size(), "  going on: ", [] if w.disruptions == null else w.disruptions.active_runs().map(func(r): return r.state.kind + " " + str(r.place)),
				"  standing 5 min: ", waiting(w, moved, 5.0).map(func(row): return row.train))
	report.hash = world_hash(w)
	report.stuck = waiting(w, moved, float(how.get("patience", 15)))
	for t: Train in w.trains.values():
		var tt = t.completed_timetable if t.completed_timetable != null else t.timetable
		if tt == null or t.lifecycle == "scheduled": continue
		var last := -1
		for i in tt.stops.size():
			if tt.actual_arrivals[i] >= 0.0: last = i
		if last > 0: report.late += maxf(0.0, tt.actual_arrivals[last] - tt.planned_arrival(last)) / 60.0
	var wrong := []
	if w.disruptions != null:
		report.notices = w.disruptions.feed.rows
		report.over = w.disruptions.over
		if options.get("mode", "none") == "one" and not w.disruptions.runs.is_empty():
			var r = w.disruptions.runs[0]
			wrong.append("%s has not ended (%s, %s)" % [r.state.kind, r.phase, r.stage])
	if not report.unsafe.is_empty(): wrong.append("safety: " + "; ".join(report.unsafe.slice(0, 5)))
	if not report.stuck.is_empty(): wrong.append("trains stand:\n" + told(report.stuck))
	if how.get("finish", false):
		var left := w.trains.values().filter(func(t): return not t.service_complete)
		if not left.is_empty(): wrong.append("not at their last call: " + ", ".join(left.map(func(t): return t.id)) + "\n" + told(waiting(w, moved, 0.0)))
	report.ok = wrong.is_empty()
	report.text = "\n".join(wrong)
	return report

## true, or what went wrong. The railway is built twice by `build` and run twice, the second
## time through a save in the middle of it (how.save_at, else half way): both runs must end in
## the same state to the last bit.
static func passes(build: Callable, options: Dictionary, how: Dictionary = {}):
	var first := run(build.call(), options, how.merged({save_at = -1}, true))
	if not first.ok: return first.text
	var again := how.duplicate()
	if first.world.has_meta("made_up"): again.save_at = -1
	elif not again.has("save_at"): again.save_at = float(how.get("minutes", 60)) / 2.0
	var saved := ", saved and loaded after %s min," % again.save_at if again.save_at >= 0 else ""
	var second := run(build.call(), options, again)
	if not second.ok: return "the second run%s: %s" % [saved, second.text]
	if first.hash != second.hash: return "two runs differ (the second%s)" % saved
	return true

## The trains that ought to move and have stood for `minutes`, the longest first: [{train, name, where,
## minutes, status, reason, signal_id, waits_for: [trains]}]. `moved`: train -> [odometer, clock].
static func waiting(w: RailWorld, moved: Dictionary, minutes: float) -> Array:
	var rows := []
	var states: Dictionary = w.dispatcher().states
	for t: Train in w.active_trains():
		if t.timetable == null or not moved.has(t.id): continue
		if t.service_complete and t.depot.get("phase", "") != "working": continue
		var since: float = moved[t.id][1]
		if t.timetable.at_stop: since = maxf(since, t.timetable.release_time())
		var stood := (w.clock_seconds() - since) / 60.0
		if t.speed > .1 or stood < minutes: continue
		var state: Dictionary = states.get(t.id, {})
		var ids := []
		for b: Dictionary in state.get("blockers", []):
			if not str(b.train).is_empty() and b.train != t.id and b.train not in ids: ids.append(b.train)
		rows.append({train = t.id, name = t.service_name, where = "%s (%s)" % [Places.words(w, t.path[0].edge), t.path[0].edge], minutes = stood,
			status = state.get("status", ""), reason = state.get("reason", t.status), signal_id = w.next_signal(t).get("id", ""), waits_for = ids})
	rows.sort_custom(func(a, b): return a.minutes > b.minutes if a.minutes != b.minutes else a.train < b.train)
	return rows

static func told(rows: Array) -> String:
	return "\n".join(rows.map(func(r): return "  %s %s, %d min at signal %s: %s%s [%s]" % [r.train, r.where, roundi(r.minutes), r.signal_id, r.reason, (" -> waits for " + ", ".join(r.waits_for)) if not r.waits_for.is_empty() else "", r.status]))
