extends SceneTree
## Windows of the shipped day with and without the people-and-animals disruptions
## (docs/disruptions/lineside.md), side by side: how many minutes later the calls were made, the
## longest wait, when the railway was as it would have been again.
##   <godot> --headless --path . --script res://tools/lineside_windows.gd -- --clock=08:00 --minutes=75
##     --cases=chain_pulled:near=ALLP:worst,crossing_fails:near=KYJ:seed=3,animals_on_line,animals_on_line:elephant
## Each case is a kind with, after colons: near=<station code> (a train on its way there), train=<id>, seed=<n>,
## after=<seconds>, for=<minutes>, worst (the chain: pulled as the train's front leaves that station's last points, so that
## it stands across them), elephant. The window without is run first. A minute to load each, about 5 s a simulated minute.
const Trial := preload("res://tests/disruption_trial.gd")
const Promises := preload("res://tests/test_disruption_lineside.gd")
const Disruptions := preload("res://disruptions/control.gd")
const Registry := preload("res://disruptions/registry.gd")
const Places := preload("res://disruptions/places.gd")
const Clock := preload("res://sim/world_clock.gd")

func _initialize() -> void: call_deferred("run")

func _argument(name: String, otherwise: String = "") -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--" + name + "="): return arg.trim_prefix("--" + name + "=")
	return otherwise

var _stands := {} # train -> [since, longest, where, began]

## Trains standing though they may go: not at a call before its time.
func _watch(w: RailWorld, report: Dictionary) -> void:
	Promises.promises(w, report)
	for t: Train in w.active_trains():
		if t.timetable == null or t.service_complete: continue
		var waits: bool = t.speed < .05 and not (t.timetable.at_stop and w.clock_seconds() < t.timetable.release_time())
		if not waits:
			if _stands.has(t.id): _stands[t.id][0] = -1.0
			continue
		var row: Array = _stands.get_or_add(t.id, [-1.0, 0.0, "", 0.0])
		if row[0] < 0.0: row[0] = w.clock_seconds()
		if w.clock_seconds() - row[0] > row[1]:
			row[1] = w.clock_seconds() - row[0]; row[2] = Places.words(w, t.path[0].edge); row[3] = row[0]

func _calls(w: RailWorld) -> Dictionary:
	var made := {}
	for t: Train in w.trains.values():
		var tt = t.completed_timetable if t.completed_timetable != null else t.timetable
		if tt == null or t.lifecycle == "scheduled": continue
		for i in tt.stops.size():
			if tt.actual_arrivals[i] >= 0.0: made[t.id + "|" + str(i)] = tt.actual_arrivals[i]
	return made

func _place(w: RailWorld, given: Dictionary) -> Dictionary:
	var rng := RandomNumberGenerator.new(); rng.seed = int(given.get("seed", 1)) * 7919; rng.randi()
	var kind = Registry.kind(given.kind)
	if given.has("elephant"): return kind.elephant(w, {rng = rng, train = given.get("train", "")})
	var trains := Places.running(w, given.get("train", ""))
	if given.has("near"):
		var there := {}
		for t: Train in trains:
			var rows := Places.way_ahead(w, t, 15000.0).filter(func(r): return r.signal_id.is_empty())
			for i in rows.size():
				if Places.station(w, rows[i].edge).get("code", "") != given.near or rows[i].distance < 1500.0: continue
				# Beyond the points where it leaves the station.
				var on := i + 1
				while on < rows.size() and (w.graph.switches.has(w.graph.exit_node(rows[on].edge, rows[on].dir)) or w.graph.edges[rows[on].edge].length < 60.0): on += 1
				if on < rows.size(): there[t.id] = rows[on].edge
				break
		if there.is_empty(): return {}
		var ids := there.keys(); ids.sort()
		var id: String = ids[rng.randi_range(0, ids.size() - 1)]
		if given.has("worst"): return {train = id, pull_on = there[id]}
		given.train = id
	for _try in 30:
		var place: Dictionary = kind.pick(w, {rng = rng, train = given.get("train", ""), control = null})
		if not place.is_empty(): return place
	return {}

func run() -> void:
	var clock := _argument("clock", "08:00")
	var minutes := float(_argument("minutes", "75"))
	var cases := [{kind = "none"}]
	for text in _argument("cases").split(",", false):
		var parts := text.split(":")
		var made := {kind = parts[0]}
		for part in parts.slice(1): made[part.get_slice("=", 0)] = part.get_slice("=", 1) if "=" in part else true
		cases.append(made)
	var plain := {}
	var plain_stands := {}
	var plain_late := 0.0
	var wrong := false
	for given: Dictionary in cases:
		var w := Trial.day(clock)
		var options := {mode = "none"}
		if given.kind != "none":
			options = {mode = "one", kind = given.kind, seed = int(given.get("seed", 1)), after = float(given.get("after", 30)), minutes = float(given.get("for", 0)), place = _place(w, given)}
			if options.place.is_empty():
				print("NO PLACE ", given); continue
			print("\n=== ", clock, " ", given, " at ", options.place)
		_stands = {}
		var report := Trial.run(w, options, {minutes = minutes, patience = 20.0, watch = _watch})
		w = report.world
		var calls := _calls(w)
		if given.kind == "none":
			plain = calls; plain_stands = _stands.duplicate(true); plain_late = report.late
			print("without: ok ", report.ok, " ", report.text, " late %.1f" % report.late)
			continue
		for row: Dictionary in report.notices:
			if "desk" in row.to or row.train == str(options.place.get("train", given.get("train", ""))): print("  %s  %s: %s" % [Clock.format_time(row.clock), "/".join(row.to), row.text])
		# Each train's lateness against itself without it, at the last call both runs made; and the last clock at
		# which any call was made more than two minutes later than without.
		var last := {}
		var normal := 0.0
		for key: String in calls:
			if not plain.has(key): continue
			var by: float = calls[key] - plain[key]
			last[key.get_slice("|", 0)] = by / 60.0
			if by > 120.0: normal = maxf(normal, calls[key])
		var hit := last.keys().filter(func(id): return last[id] > 2.0)
		hit.sort_custom(func(a, b): return last[a] > last[b])
		var longest := ["", 0.0, "", 0.0]
		for id: String in _stands:
			var row: Array = _stands[id]
			if row[1] > longest[1] and row[1] > plain_stands.get(id, [0, 0.0])[1] + 30.0: longest = [id, row[1], row[2], row[3]]
		if not report.ok:
			wrong = true
			print("WRONG ", report.text)
		print("CASE ", JSON.stringify({clock = clock, minutes = minutes, case = given, ok = report.ok, late_without = snappedf(plain_late, .1), late_with = snappedf(report.late, .1),
			trains_later_by_2 = hit.map(func(id): return "%s +%.1f" % [id, last[id]]), longest_wait = "%s %.1f min %s from %s" % [longest[0], longest[1] / 60.0, longest[2], Clock.format_time(longest[3])],
			last_late_call = Clock.format_time(normal) if normal > 0.0 else "", over = report.over.map(func(o): return "%s-%s" % [Clock.format_time(o.began), Clock.format_time(o.ended)]), unsafe = report.unsafe.size(), stuck = report.stuck.map(func(r): return r.train)}))
	quit(1 if wrong else 0)
