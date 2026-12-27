extends SceneTree
## One journey of the shipped day with chaos on its way (runs B, C and E of docs/chaos-mode-plan.md), every train by the computer:
##   <godot> --headless --path . --script res://tools/chaos_run.gd -- --service=K1 [--level=full] [--seed=1] --out=<file.json>
##     [--after=60] [--driver=plain|heedless|stops] [--save=<minutes>] [--weather=heavy]
## From the recorded state before the service to its last call and `after` minutes more, and never less than an hour after the last
## event. Writes when every train came to its calls, the longest each stood, and what chaos did; says what is wrong.
## --services=A,B,C puts the chaos of several services on one day (run C): each has its own plan, one railway.
## --driver: the service's train ignores cards and limits of chaos as far as the signals let it (heedless), or stands ten
## minutes on the way (stops). --save: saved and loaded in the middle, for comparing two runs' hashes.
const Trial := preload("res://tests/disruption_trial.gd")
const Snapshot := preload("res://sim/world_snapshot.gd")
const Prepared := preload("res://persistence/prepared_state.gd")
const Times := preload("res://persistence/railway_times.gd")
const Depot := preload("res://sim/depot_workings.gd")
const Places := preload("res://disruptions/places.gd")
const Clock := preload("res://sim/world_clock.gd")
const Disruptions := preload("res://disruptions/control.gd")
const Points := preload("res://disruptions/kinds/chaos_points.gd")
const Many := preload("res://tools/chaos_many.gd")
const BASE := "res://.local/chaos/base.json"

func _initialize() -> void: call_deferred("run")

func _arg(name: String, otherwise: String = "") -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--" + name + "="): return arg.trim_prefix("--" + name + "=")
	return otherwise

## When every train came to its calls on the day as it was made: read from its last recorded state, once.
static func base() -> Dictionary:
	if FileAccess.file_exists(BASE): return JSON.parse_string(FileAccess.get_file_as_string(BASE))
	var rows: Array = Times.catalogue().data.states
	var data: Dictionary = Prepared.read(Times.DIRECTORY.path_join(rows[-1].file)).data
	var found := {}
	for t: Dictionary in data.trains:
		var tt = t.completed_timetable if t.completed_timetable != null else t.timetable
		if tt != null: found[t.id] = Array(tt.actual_arrivals)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(BASE.get_base_dir()))
	FileAccess.open(BASE, FileAccess.WRITE).store_string(JSON.stringify(found))
	return found

## The service's train by hand past a limit of chaos: at the track's own speed as if there were no card, as long as no signal at red
## and no stop is near. The computer drives the rest.
static func heedless(w: RailWorld, t: Train) -> void:
	var c = w.disruptions
	var mine := false
	if t.speed > 3.0 and not t.timetable.at_stop and not t.path.is_empty():
		var clear: float = t.speed * t.speed / (2.0 * t.service_decel * .5) + 500.0
		var ahead := w.next_signal(t)
		var stop: float = Places.metres_to(w, t, t.timetable.stops[t.timetable.index])
		var own := INF
		for seg: Dictionary in t.path: own = minf(own, c.own_limit(seg.edge))
		var edge: String = t.path[0].edge; var dir: int = t.path[0].dir
		var far := absf(w.graph.exit_s(edge, dir) - t.head_s)
		var slow: bool = t.path.any(func(seg): return c.own_limit(seg.edge) > w.graph.edges[seg.edge].speed_limit + .1)
		while far < clear:
			var on := w.graph.next(edge, dir)
			if on.is_empty(): break
			edge = on.edge; dir = on.dir
			own = minf(own, c.own_limit(edge))
			slow = slow or c.own_limit(edge) > w.graph.edges[edge].speed_limit + .1
			far += w.graph.edges[edge].length
		mine = slow and stop > clear and (ahead.is_empty() or ahead.distance > clear or not w.signals[ahead.id].route.is_empty())
		if mine: t.controller = clampf((minf(own, t.max_speed) - 1.0 - t.speed) * .5, -.6, 1.0)
	if mine == t.automatic:
		t.automatic = not mine
		if not mine: t.controller = 0.0

func run() -> void:
	if not _arg("list").is_empty(): list(); return
	if not _arg("services").is_empty(): many(); return
	if not _arg("judge").is_empty(): judge(); return
	if not _arg("unrest").is_empty(): unrest(); return
	var id := _arg("service", "K1")
	var plain := base()
	preload("res://sim/layouts/kerala_coast.gd").todays_railway(false)
	var first := departure(id)
	if first < 0.0: printerr("There is no service ", id); quit(1); return
	var w := Trial.day(Clock.format_time(floorf((first - 60.0) / 300.0) * 300.0).left(5) if first < 86400.0 else "%02d:%02d" % [int(first) / 3600, int(first) / 60 % 60 / 5 * 5])
	if "--single-too" in OS.get_cmdline_user_args(): Points.single_too = true
	var weather := {} if _arg("weather").is_empty() else {level = _arg("weather")}
	var made := Disruptions.choose(w, {mode = "chaos", level = _arg("level", "full"), service = id, seed = int(_arg("seed", "1")), weather = weather, empty = not _arg("at").is_empty()})
	if not made.ok: printerr(made.reason); quit(1); return
	var chaos = w.disruptions.chaos
	if not _arg("at").is_empty() and not _only(w, chaos, _arg("kind", "chaos_points"), _arg("at")): printerr("No place for it at ", _arg("at"), " on the way of ", id); quit(1); return
	if "--twin" in OS.get_cmdline_user_args(): chaos.events.clear(); chaos.planned = 0
	print("%s from %s; planned %d: %s" % [id, w.clock_text(), chaos.planned, chaos.events.map(func(e): return "%s %s %s" % [e.kind, Clock.format_time(e.booked).left(5), e.place.get("where", e.why)])])
	var t: Train = w.trains[id]
	var last: float = t.timetable.planned_arrival(t.timetable.stops.size() - 1)
	var after := float(_arg("after", "60")) * 60.0
	var driver := _arg("driver", "plain")
	var short := "--short" in OS.get_cmdline_user_args() # over an hour after the last event, wherever his train is then
	var save_at := float(_arg("save", "-1")) * 60.0
	var started := w.clock_seconds()
	var stood := {}; var moved := {}; var unsafe := []; var seen := w._event_seq; var began := Time.get_ticks_msec(); var home := -1.0; var fed := 0
	var stop_until := -1.0; var stopped := false; var waited := {}; var states := {}; var touched := {}; var slowed := {}; var beyond := 0
	var limit := last + 4.0 * 3600.0
	var to_end := "--to-end" in OS.get_cmdline_user_args() # till every train of the day is home
	if to_end: limit = maxf(limit, 111600.0)
	# A twin without events, whose trains start afresh as they do from chaos' first event on: what the events alone did is told by this one.
	var ease_from: float = -1.0 if _arg("ease").is_empty() else Clock.parse_time(_arg("ease"))
	var trail := {}; var trail_to: float = 0.0 if _arg("trail").is_empty() else Clock.parse_time(_arg("trail-to", "12:00"))
	while w.clock_seconds() < limit:
		if save_at >= 0.0 and w.clock_seconds() - started >= save_at:
			save_at = -1.0
			var loaded := Snapshot.restore(bytes_to_var(var_to_bytes(Snapshot.capture(w))))
			if not loaded.ok: printerr("The save does not load: ", loaded.reason); quit(1); return
			w = loaded.world; Trial.steady(w); chaos = w.disruptions.chaos; t = w.trains[id]
			print("%s saved and loaded" % w.clock_text())
		if ease_from >= 0.0 and w.clock_seconds() >= ease_from and int(w.time) % chaos.LOOK == 0: chaos._roll_on(w)
		if driver == "heedless":
			heedless(w, t)
			if not t.automatic: beyond += 1
			for i in 5: w.step(.2)
		else: w.step(1.0)
		var now := w.clock_seconds()
		if driver == "stops" and not stopped and not t.timetable.at_stop and chaos.been > chaos.calls[-1] * .45 and t.speed > 5.0:
			stopped = true; stop_until = now + 600.0; t.emergency = true
		if stop_until > 0.0:
			if now >= stop_until: stop_until = -1.0; t.emergency = false
			else: t.emergency = true; w.disruptions._stopped.erase(id)
		seen = follow(w, moved, stood, unsafe, seen)
		if t.speed <= .1:
			for event: Dictionary in chaos.events:
				if event.state == "begun" and id in chaos.holds(event.number): waited[event.number] = waited.get(event.number, 0.0) + 1.0
		for event: Dictionary in chaos.events:
			if event.state != "begun": continue
			var slow: Dictionary = slowed.get_or_add(event.part, {})
			for a: Train in w.active_trains():
				if not slow.has(a.id) and (w.disruptions.caution.has(a.id) or a.path.any(func(seg): return w.disruptions.edge_speed.has(seg.edge))): slow[a.id] = true
		for event: Dictionary in chaos.events:
			if event.kind == "chaos_points" and event.state == "begun":
				var what: Array = touched.get_or_add(event.part, [])
				if t.timetable != null and event.place.has("call") and str(t.timetable.stops[event.place.call].block) != event.place.road and "platform" not in what: what.append("platform")
				if event.held.has(id) and "held" not in what: what.append("held")
				if t.path.any(func(seg): return w.disruptions.edge_speed.has(seg.edge)) and "slow" not in what: what.append("slow")
			var stage: String = event.state + (" " + w.disruptions.run(event.number).stage if event.state == "begun" else "")
			if states.get(event.part, "waiting") != stage:
				print("%s  %s %s: %s; %s; the train %.1f km before it, due in %.1f min" % [w.clock_text(), event.part, event.kind, stage, event.why, (event.at - chaos.been) / 1000.0, chaos.due(w, event.at) / 60.0])
				states[event.part] = stage
		if "--say" in OS.get_cmdline_user_args():
			for row in w.disruptions.feed.since(fed):
				fed = row.seq
				print("   %s [%s%s] %s" % [w.clock_text(), "/".join(row.to), " " + row.train if not row.train.is_empty() else "", row.text])
		# (Without --trail-to: from the first event until an hour after the last.)
		if _arg("trail-to").is_empty():
			if not _arg("trail").is_empty() and chaos.events.any(func(e): return e.state == "begun" or (e.state == "over" and now <= e.ended + 3660.0)): _trail(w, trail)
		elif now <= trail_to: _trail(w, trail)
		elif not trail.is_empty():
			FileAccess.open(_arg("trail"), FileAccess.WRITE).store_string(JSON.stringify(trail)); trail.clear()
		if home < 0.0 and t.service_complete: home = now
		if to_end:
			if int(now) % 3600 == 0:
				var owed: Array = w.trains.values().filter(func(a): return a.timetable != null and not a.service_complete and a.completed_timetable == null and not plain.get(a.id, []).is_empty() and plain[a.id][-1] > 0.0 and plain[a.id][-1] + 3600.0 < now).map(func(a): return a.id)
				print("HOUR %s: %d trains on the line; an hour or more past their end on the plain day and not home: %s" % [Clock.format_time(now).left(5), w.active_trains().size(), owed])
			if int(w.time) % 60 == 0 and w.disruptions.runs.is_empty() and home >= 0.0 and chaos.events.all(func(e): return e.state in ["over", "dropped"]) and w.trains.values().all(func(a): return a.timetable == null or a.service_complete or a.completed_timetable != null): break
			continue
		if short and w.disruptions.runs.is_empty() and chaos.events.all(func(e): return e.state == "dropped" or (e.state == "over" and now >= e.ended + 3600.0)): break
		if home >= 0.0:
			var until := home + after
			for event: Dictionary in chaos.events: until = maxf(until, event.ended + 7260.0)
			if now >= until and w.disruptions.runs.is_empty(): break
	var report := {service = id, level = _arg("level", "full"), seed = int(_arg("seed", "1")), driver = driver, seconds_heedless = beyond, short = short, planned = chaos.planned, booked_minutes = (last - first) / 60.0, home = home, unsafe = unsafe, seconds = (Time.get_ticks_msec() - began) / 1000.0,
		simulated = (w.clock_seconds() - started) / 60.0, events = [], hash = Trial.world_hash(w)}
	var real := {}
	for a: Train in w.trains.values():
		var tt = a.completed_timetable if a.completed_timetable != null else a.timetable
		if tt != null: real[a.id] = Array(tt.actual_arrivals)
	report.merge(compare(real, plain, id))
	report.arrivals = real # (for judge())
	report.until = w.clock_seconds()
	for event: Dictionary in chaos.events:
		var row := {part = event.part, kind = event.kind, state = event.state, why = event.why, where = event.place.get("where", ""), edge = event.place.get("edge", ""), began = event.began, ended = event.ended, met = event.met, minutes = (event.ended - event.began) / 60.0, waited = waited.get(event.number, 0.0) / 60.0, held = event.held.keys(), early = event.early}
		row.slowed = slowed.get(event.part, {}).keys()
		if event.state == "over":
			row.missed = event.met < 0.0 or event.met > event.ended
			if event.kind == "chaos_points":
				row.touched = touched.get(event.part, [])
				row.missed = row.touched.is_empty()
			late(row, real, plain, id)
		report.events.append(row)
	report.stood = longest(stood)
	if to_end: report.not_home = left(w, limit)
	report.failed = wrong(report)
	report.strict = strict(report)
	if not trail.is_empty(): FileAccess.open(_arg("trail"), FileAccess.WRITE).store_string(JSON.stringify(trail))
	store(report)
	for row in report.events: print("EVENT ", JSON.stringify(row))
	print("CHAOS %s seed %d %s: %d planned, %d came; own train %.1f min later at its end, waited %s min; others %.2f min later on average, %d trains more than 2 min, the most %s; longest stand %s; %.0f s for %.0f min; %s" % [id, report.seed, driver, chaos.planned, report.events.filter(func(r): return r.began >= 0.0).size(), report.own_later, report.events.map(func(r): return snappedf(r.waited, .1)), report.mean_later, report.later.size(), report.later.slice(0, 5), report.stood.slice(0, 2), report.seconds, report.simulated, "PASSED" if report.failed.is_empty() else "FAILED: " + "; ".join(report.failed)])
	quit(0 if report.failed.is_empty() else 1)

## --twin [--ease=HH:MM:SS]: the journey without its events; with --ease its trains start afresh from then on as chaos lets them
## (Chaos._roll_on), which by itself makes some earlier than on the plain day.
## --at=<station> [--kind=chaos_points]: instead of what was drawn, one of that kind at that station, ten minutes before him.
## --at=any: anywhere from twenty-five minutes after its departure on, in the rush.
static func _only(w: RailWorld, chaos, id: String, code: String) -> bool:
	var goes: float = w.trains[chaos.service].timetable.departure
	var kind = preload("res://disruptions/registry.gd").kind(id); var found := []
	for leg: Dictionary in chaos.way(w, w.trains[chaos.service].timetable):
		if not chaos.fits(w, kind, leg): continue
		if code == "any":
			var hour := fposmod(leg.clock, 86400.0) / 3600.0
			if leg.clock < goes + 1500.0 or not (hour > 6.5 and hour < 10.0 or hour > 16.0 and hour < 20.0): continue
		var place: Dictionary = kind.site(w, leg, chaos._rng(["at", found.size()]), {weather = {}, most = 30.0, train = chaos.service})
		if not place.is_empty() and (code == "any" or place.get("station", code) == code): found.append([leg, place])
	if found.is_empty(): return false
	var one: Array = found[chaos._rng(["which"]).randi_range(0, found.size() - 1)]
	var event: Dictionary = chaos._event(id, one[1])
	chaos._put_at(event, one[0], one[1])
	event.lead = 600.0
	chaos.events.append(event); chaos.planned = 1
	return true

## Every service of the day, for whoever has to choose some (tools/chaos_prove.mjs): --list=<file.json>.
func list() -> void:
	var data: Dictionary = Prepared.read(Times.DIRECTORY.path_join(Times.catalogue().data.states[0].file)).data
	var rows := []
	for t: Dictionary in data.trains:
		if t.timetable == null: continue
		var stops: Array = t.timetable.stops
		var last: float = t.timetable.departure + stops[-1].minutes_from_origin * 60.0
		rows.append({id = t.id, stock = t.stock_kind, from = str(stops[0].get("code", str(stops[0].block).get_slice("_", 0))), to = str(stops[-1].get("code", str(stops[-1].block).get_slice("_", 0))), departs = t.timetable.departure, minutes = (last - t.timetable.departure) / 60.0, calls = stops.map(func(s): return [str(s.block).get_slice("_P", 0), t.timetable.departure + s.minutes_from_origin * 60.0])})
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_arg("list").get_base_dir()))
	FileAccess.open(_arg("list"), FileAccess.WRITE).store_string(JSON.stringify(rows))
	base()
	print("LIST %d services" % rows.size()); quit()

## --judge=<report of a journey> --out=<file>: what its events did to the others, by a twin that has none of them but whose trains
## start afresh from its first event on (Chaos._roll_on). That rule by itself makes many trains earlier than on the plain day and
## some later, so the plain day tells too little. The figures by the plain day are kept in `by_plain`.
## --unrest=<report>: three more such twins, their rule begun at other minutes: how far apart trains get with no event at all.
func judge() -> void:
	var report: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(_arg("judge")))
	var came: Array = report.events.filter(func(e): return e.began >= 0.0)
	report.by_plain = {mean_later = report.mean_later, later = report.later, own_later = report.own_later, events = report.events.map(func(e): return {over_5 = e.get("over_5", 0), over_15 = e.get("over_15", 0), early_5 = e.get("early_5", 0), mean_after = e.get("mean_after", 0.0), worst = e.get("worst", [])})}
	report.explain = []
	if not came.is_empty():
		var twin := twin_of(report, 0.0)
		report.merge(compare(report.arrivals, twin.arrivals, report.service), true)
		report.twin_stood = longest(twin.stood)
		var trail := {}
		if FileAccess.file_exists(_arg("trail")): trail = JSON.parse_string(FileAccess.get_file_as_string(_arg("trail")))
		for event: Dictionary in report.events:
			if event.state != "over": continue
			late(event, report.arrivals, twin.arrivals, report.service)
			for row in event.hour_after:
				if row[1] != report.service and row[0] > 15.0: report.explain.append(why(row[1], row[0], event, report.service, trail, twin.trail))
	report.judged = true
	report.failed = wrong(report)
	report.strict = strict(report)
	store(report)
	print("CHAOS JUDGED %s: others %.2f min later (by the plain day %.2f), over 5 min an hour after %s; %s" % [report.service, report.mean_later, report.by_plain.mean_later, came.map(func(e): return e.get("over_5", 0)), "PASSED" if report.failed.is_empty() else "FAILED: " + "; ".join(report.failed)])
	for row in report.explain: print("EXPLAIN ", row.text)
	quit(0 if report.failed.is_empty() else 1)

## The railway from just before the first event of a journey until two hours after its last, without them.
func twin_of(report: Dictionary, shift: float) -> Dictionary:
	var came: Array = report.events.filter(func(e): return e.began >= 0.0)
	var from: float = came.map(func(e): return e.began).min() + shift
	var until: float = minf(report.until, came.map(func(e): return e.ended).max() + 7260.0)
	preload("res://sim/layouts/kerala_coast.gd").todays_railway(false)
	var w := Trial.day(Clock.format_time(floorf((from - 1.0) / 300.0) * 300.0).left(5) if from < 86400.0 else "%02d:%02d" % [int(from - 1.0) / 3600, int(from - 1.0) / 60 % 60 / 5 * 5])
	Disruptions.choose(w, {mode = "chaos", level = "full", service = report.service, seed = 1, empty = true})
	var chaos = w.disruptions.chaos
	var twin := {arrivals = {}, stood = {}, trail = {}}; var moved := {}; var seen := w._event_seq
	while w.clock_seconds() < until:
		if w.clock_seconds() >= from and int(w.time) % chaos.LOOK == 0: chaos._roll_on(w)
		w.step(1.0)
		seen = follow(w, moved, twin.stood, [], seen)
		_trail(w, twin.trail)
	for a: Train in w.trains.values():
		var tt = a.completed_timetable if a.completed_timetable != null else a.timetable
		if tt != null: twin.arrivals[a.id] = Array(tt.actual_arrivals)
	return twin

func unrest() -> void:
	var report: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(_arg("unrest")))
	var over: Array = report.events.filter(func(e): return e.state == "over")
	var first := twin_of(report, 0.0); var rows := []
	for shift: float in [-1200.0, -600.0, 600.0]:
		var other := twin_of(report, shift)
		for event: Dictionary in over:
			var row := {ended = event.ended, shift = shift, kind = event.kind}
			late(row, other.arrivals, first.arrivals, report.service)
			rows.append(row)
			print("UNREST %s, begun %+d min, an hour after %s: mean %+.2f, over 5 min later %d, over 15 %d, over 5 earlier %d, worst %s" % [report.service, roundi(shift / 60.0), event.kind, row.mean_after, row.over_5, row.over_15, row.early_5, row.worst])
	store({service = report.service, rows = rows, failed = []})
	quit()

## Why a train is later than in the twin: where it lost its time, behind whom, behind whom that one had lost his, and so on: six
## steps at most, or until a train that was not late. Cause "event": a train held or slowed by the event, or the player's, stands at
## the root. "order": one that was not late does, so a crossing or an order has fallen out otherwise. "not known": it cannot be followed.
static func why(id: String, minutes: float, event: Dictionary, own: String, trail: Dictionary, twin: Dictionary) -> Dictionary:
	var touched: Array = event.held + event.get("slowed", []) + [own]
	var chain := []; var words := []; var cause := ""; var at := id; var until: float = event.ended + 3600.0
	while cause.is_empty():
		chain.append(at)
		if at in touched:
			cause = "event"
			words.append("%s was %s" % [at, "held by it" if at in event.held else "slowed by it" if at in event.get("slowed", []) else "the player's train"])
			break
		var step := _lost(at, until, trail, twin)
		if step.is_empty(): cause = "not known"; words.append("%s cannot be followed" % at); break
		if chain.size() > 1 and step.late < 1.0: cause = "order"; words.append("%s was not late" % at); break
		words.append(step.text)
		if step.behind.is_empty() or step.behind in chain or chain.size() > 6: cause = "not known"; break
		at = step.behind; until = step.clock
	return {train = id, minutes = minutes, cause = cause, chain = chain, text = "%s %.1f min later [%s]: %s" % [id, minutes, {event = "because of the event", order = "another crossing or order"}.get(cause, "not known"), "; ".join(words)]}

## Up to a moment: {late: minutes, leg: the call before which it lost most, behind: the train it did so behind ("": nobody), clock: when that was over, text}.
static func _lost(id: String, until: float, trail: Dictionary, twin: Dictionary) -> Dictionary:
	if not trail.has(id) or not twin.has(id): return {}
	# What each leg cost against the twin, and for each what stood in the way while it did.
	var legs := {}; var ways := {}; var ends := {}; var before = null; var early := 0.0
	for row: Array in trail[id]:
		if row[0] > until: break
		var there = _when(twin[id], row[1])
		if there == null: continue
		var by: float = (row[0] - there) / 60.0
		var leg := str(row[7]).get_slice("_P", 0)
		if before == null: early = by
		else:
			legs[leg] = legs.get(leg, 0.0) + by - before
			if by > before:
				var name := ""
				for x in row[6]: if not str(x).is_empty() and x != id: name = str(x); break
				var way := "%s|%s|%s" % [leg, name, str(row[5]).get_slice(" \u00b7", 0).left(70)]
				ways[way] = ways.get(way, 0.0) + by - before
				ends[way] = row[0]
		before = by
	if before == null: return {}
	var result := {late = before, leg = "", behind = "", clock = until, text = "%s was %.1f min late when first seen" % [id, early]}
	if legs.is_empty(): return result
	var worst: String = legs.keys().reduce(func(a, b): return a if legs[a] >= legs[b] else b)
	if early > legs[worst]: return result
	var here: Array = ways.keys().filter(func(k): return k.get_slice("|", 0) == worst)
	here.sort_custom(func(a, b): return ways[a] > ways[b])
	if here.is_empty(): return result
	var known: Array = here.filter(func(k): return not k.get_slice("|", 1).is_empty() and ways[k] > .5)
	var way: String = here[0] if known.is_empty() else known[0]
	result.merge({leg = worst, behind = way.get_slice("|", 1), clock = ends[way]}, true)
	result.text = "%s lost %.1f min before %s behind %s (%s)" % [id, legs[worst], worst, "nobody" if result.behind.is_empty() else result.behind, way.get_slice("|", 2)]
	return result

static func _when(rows: Array, metres: float):
	var low := 0; var high := rows.size() - 1
	if high < 0 or rows[high][1] < metres or rows[0][1] > metres + 50.0: return null
	while low < high:
		var middle := (low + high) / 2
		if rows[middle][1] >= metres: high = middle
		else: low = middle + 1
	return rows[low][0]

static func late(row: Dictionary, real: Dictionary, twin: Dictionary, own: String) -> void:
	row.hour_after = hour_after(real, twin, row.ended)
	var others: Array = row.hour_after.filter(func(r): return r[1] != own)
	row.over_5 = others.size(); row.over_15 = others.filter(func(r): return r[0] > 15.0).size(); row.worst = others.slice(0, 1)
	# (As many as are that much earlier are the railway's own answer to any small change.)
	row.early_5 = hour_after(twin, real, row.ended).filter(func(r): return r[1] != own).size()
	row.mean_after = _mean(real, twin, own, row.ended, row.ended + 3600.0)
	# (By the calls of the second hour; null when the journey or its twin ended before.)
	var last := 0.0
	for id: String in twin: for x in twin[id]: last = maxf(last, x)
	for id: String in real: for x in real[id]: if x > row.ended + 6600.0 and last > row.ended + 6600.0: row.mean_later_on = 0.0; break
	if row.has("mean_later_on"): row.mean_later_on = _mean(real, twin, own, row.ended + 3600.0, row.ended + 7200.0)

static func _mean(real: Dictionary, twin: Dictionary, own: String, from: float, until: float) -> float:
	var sum := 0.0; var count := 0
	for id: String in real:
		if id == own or not twin.has(id): continue
		var last := -1.0
		for x in real[id]: if x <= until: last = maxf(last, x)
		var by = _by(real[id], twin[id], until)
		if by != null and last > from: sum += by; count += 1
	return sum / maxf(1.0, count)

## Run C: the day from its first recorded state (or --from=HH:MM) to its end (or --until=HH:MM, which may be past 24:00).
func many() -> void:
	var plain := base()
	preload("res://sim/layouts/kerala_coast.gd").todays_railway(false)
	var w := Trial.day(_arg("from", "00:00"))
	Disruptions.choose(w, {mode = "chaos", level = "full", service = _arg("services").get_slice(",", 0), seed = int(_arg("seed", "1")), empty = true})
	var chaos := Many.new(w.disruptions)
	w.disruptions.chaos = chaos
	for id: String in _arg("services").split(","):
		var why := chaos.join(w, id, {level = _arg("level", "full"), seed = int(_arg("seed", "1"))})
		if not why.is_empty(): print("left out, ", why)
	var until := _arg("until", "31:00"); var limit := int(until.get_slice(":", 0)) * 3600.0 + int(until.get_slice(":", 1)) * 60.0
	var stood := {}; var moved := {}; var unsafe := []; var seen := w._event_seq; var began := Time.get_ticks_msec(); var started := w.clock_seconds(); var most := 0
	while w.clock_seconds() < limit:
		w.step(1.0)
		most = maxi(most, w.disruptions.runs.size())
		seen = follow(w, moved, stood, unsafe, seen)
		if int(w.time) % 3600 == 0: print("%s  %d trains, %d going on" % [w.clock_text(), w.active_trains().size(), w.disruptions.runs.size()])
		if w.trains.values().all(func(t): return t.timetable == null or t.service_complete or t.completed_timetable != null) and w.disruptions.runs.is_empty(): break
	var report := {service = _arg("services"), level = _arg("level", "full"), seed = int(_arg("seed", "1")), driver = "many", planned = 0, home = 0.0, unsafe = unsafe, seconds = (Time.get_ticks_msec() - began) / 1000.0, simulated = (w.clock_seconds() - started) / 60.0,
		events = [], most_at_once = most, not_home = []}
	var real := {}
	for a: Train in w.trains.values():
		var tt = a.completed_timetable if a.completed_timetable != null else a.timetable
		if tt == null: continue
		real[a.id] = Array(tt.actual_arrivals)
		if a.timetable != null and not a.service_complete and a.completed_timetable == null and tt.planned_arrival(tt.stops.size() - 1) < limit - 3600.0: report.not_home.append(a.id)
	report.merge(compare(real, plain, ""))
	for part in chaos.parts:
		report.planned += part.planned
		for event: Dictionary in part.events:
			report.events.append({service = part.service, kind = event.kind, state = event.state, why = event.why, where = event.place.get("where", ""), edge = event.place.get("edge", ""), began = event.began, ended = event.ended, met = event.met, minutes = (event.ended - event.began) / 60.0 if event.state == "over" else 0.0,
				waited = 0.0, held = event.held.keys(), early = event.early, missed = event.state == "over" and (event.met < 0.0 or event.met > event.ended)})
	report.stood = longest(stood)
	report.failed = wrong(report)
	if not report.not_home.is_empty(): report.failed.append("not home: %s" % [report.not_home])
	store(report)
	print("CHAOS DAY: %d services, %d planned, %d came, %d at once at the most; others %.2f min later on average; longest stand %s; %.0f s for %.0f min; %s" % [chaos.parts.size(), report.planned, report.events.filter(func(e): return e.began >= 0.0).size(), most, report.mean_later, report.stood.slice(0, 2), report.seconds, report.simulated,
		"passes" if report.failed.is_empty() else "FAILS: " + "; ".join(report.failed)])
	quit(0 if report.failed.is_empty() else 1)

func store(report: Dictionary) -> void:
	if _arg("out").is_empty(): return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_arg("out").get_base_dir()))
	FileAccess.open(_arg("out"), FileAccess.WRITE).store_string(JSON.stringify(report, "\t"))

static func longest(stood: Dictionary) -> Array:
	var worst := []
	for a in stood: worst.append([stood[a][0] / 60.0, a] + stood[a].slice(1))
	worst.sort_custom(func(a, b): return a[0] > b[0])
	return worst.slice(0, 8)

## One second of looking on: who stands longest without a reason of his own, two trains on one piece, a signal passed at red.
static func follow(w: RailWorld, moved: Dictionary, stood: Dictionary, unsafe: Array, seen: int) -> int:
	var now := w.clock_seconds()
	var used := {}
	for a: Train in w.active_trains():
		if not moved.has(a.id) or absf(moved[a.id][0] - a.odometer) > .5: moved[a.id] = [a.odometer, now]
		for seg: Dictionary in a.path:
			if used.has(seg.edge) and used[seg.edge] != a.id: unsafe.append("%s: %s and %s are both on %s" % [w.clock_text(), used[seg.edge], a.id, seg.edge])
			used[seg.edge] = a.id
		if a.speed > .1 or a.timetable == null or a.service_complete or a.depot.get("phase", "") == "positioning": continue
		var since: float = moved[a.id][1]
		if a.timetable.at_stop: since = maxf(since, a.timetable.release_time())
		if now - since > stood.get(a.id, [60.0])[0]: stood[a.id] = [now - since, w.clock_text(), a.path[0].edge, str(w.dispatcher().states.get(a.id, {}).get("reason", a.status))]
	for e: Dictionary in w.events:
		if e.seq > seen and e.kind in Trial.UNSAFE: unsafe.append("%s: %s" % [w.clock_text(), e.text])
	return w._event_seq

## The trains that ought to have ended their service well before `limit` and have not.
static func left(w: RailWorld, limit: float) -> Array:
	return w.trains.values().filter(func(a): return a.timetable != null and not a.service_complete and a.completed_timetable == null and a.timetable.planned_arrival(a.timetable.stops.size() - 1) < limit - 3600.0).map(func(a): return a.id)

## What every train does, whenever it changes and twice a minute: [clock, metres run, call, at it, standing, the dispatcher's word,
## whom it waits for, the road of its next call]. Two runs' beside each other show where the first difference came from.
static func _trail(w: RailWorld, trail: Dictionary) -> void:
	var states: Dictionary = w.dispatcher().states
	for a: Train in w.active_trains():
		if a.timetable == null: continue
		var state: Dictionary = states.get(a.id, {})
		var what := [a.timetable.index, a.timetable.at_stop, a.speed < .1, str(state.get("reason", "")), state.get("blockers", []).map(func(b): return b.get("train", "")), str(a.timetable.stop_ahead().block)]
		var rows: Array = trail.get_or_add(a.id, [])
		if rows.is_empty() or rows[-1].slice(2) != what or w.clock_seconds() - rows[-1][0] >= 30.0: rows.append([roundf(w.clock_seconds()), roundf(a.odometer)] + what)

## The booked departure of a service, from the first recorded state.
static func departure(id: String) -> float:
	var data: Dictionary = Prepared.read(Times.DIRECTORY.path_join(Times.catalogue().data.states[0].file)).data
	for t: Dictionary in data.trains:
		if t.id == id and t.timetable != null: return t.timetable.departure
	return -1.0

## Minutes later than on the day as it was made, by the last call each train came to in both.
static func compare(real: Dictionary, plain: Dictionary, own: String) -> Dictionary:
	var later := []; var sum := 0.0; var count := 0; var mine := 0.0
	for id: String in real:
		if not plain.has(id): continue
		var by = _by(real[id], plain[id], INF)
		if by == null: continue
		if id == own: mine = by; continue
		count += 1; sum += by
		if absf(by) > 2.0: later.append([snappedf(by, .1), id])
	later.sort_custom(func(a, b): return a[0] > b[0])
	return {own_later = mine, mean_later = sum / maxf(1.0, count), later = later}

static func _by(real: Array, plain: Array, until: float):
	var found = null
	for i in mini(real.size(), plain.size()):
		if real[i] >= 0.0 and plain[i] >= 0.0 and real[i] <= until: found = (real[i] - plain[i]) / 60.0
	return found

## The trains more than five minutes later than on the plain day, an hour after a moment: by the last call each came to by then.
static func hour_after(real: Dictionary, plain: Dictionary, ended: float) -> Array:
	var rows := []
	for id: String in real:
		if not plain.has(id): continue
		var last := -1.0
		for x in real[id]: if x <= ended + 3600.0: last = maxf(last, x)
		var by = _by(real[id], plain[id], ended + 3600.0)
		if by != null and last > ended and by > 5.0: rows.append([snappedf(by, .1), id])
	rows.sort_custom(func(a, b): return a[0] > b[0])
	return rows

static func strict(report: Dictionary) -> Array:
	var found := wrong(report)
	for event in report.events:
		if event.get("over_15", 0) > 0: found.append("an hour after %s %d trains over 15 min later" % [event.kind, event.over_15])
		if event.get("over_5", 0) > 0: found.append("an hour after %s still over 5 min later: %d, the most %s" % [event.kind, event.over_5, event.worst])
	if report.mean_later > 1.0: found.append("the others are %.1f min later" % report.mean_later)
	return found

## What fails a journey (settled 27 December 2026, before the first result; the user: "it's okay if trains get affected by a decent
## amount because of chaos"): anything unsafe, a train that does not finish, a stand over 45 minutes the twin does not have, delays that
## grow in the second hour after instead of dying away, and a promise to the player that is not kept. Other trains over 15 minutes later
## are to be explained (why()); 5 to 15 minutes is only counted. Growing: the others' mean over half a minute more in the second hour
## than in the first, and over half a minute (without any event it wanders by .3).
static func wrong(report: Dictionary) -> Array:
	var found := []
	if not report.get("not_home", []).is_empty(): found.append("not home: %s" % [report.not_home])
	for event in report.events:
		var on = event.get("mean_later_on")
		if on != null and on > .5 and on > event.mean_after + .5: found.append("after %s the delays grow: the others %.1f min later in the first hour, %.1f in the second" % [event.kind, event.mean_after, on])
	if report.home < 0.0 and not report.get("short", false): found.append("the service never arrived")
	if not report.unsafe.is_empty(): found.append("unsafe: " + str(report.unsafe.slice(0, 3)))
	var too: Array = report.get("twin_stood", []).filter(func(r): return r[0] > 45.0).map(func(r): return r[1])
	for row in report.stood: if row[0] > 45.0 and row[1] not in too: found.append("%s stood %.0f min" % [row[1], row[0]])
	for event in report.events:
		if event.minutes > 30.02: found.append("%s lasted %.1f min" % [event.kind, event.minutes])
		# (One that held him at the signal before it and was cleared before he went on was met well enough.)
		if event.get("missed", false) and report.service not in event.get("held", []): found.append("%s was over before the train came" % event.kind)
		if event.waited > 15.0: found.append("the train waited %.0f min for %s" % [event.waited, event.kind])
	return found
