extends SceneTree
## What a disruption costs the shipped day: one window without, then with each one asked for, the
## same trains side by side.
##   <godot> --headless --path . --script res://tools/disruption_compare.gd --
##     --clock=08:00 --minutes=120 --runs=weak_engine:K1,engine_failed:,engine_failed:M014:900
##     [--seed=1] [--place='{"cause":"cut_out"}'] [--patience=20]
##     --list      only names the trains under way then: what they are, where, on single line or not
## Each of --runs is kind:train:after:window:for: seconds till it begins (60), minutes of this run
## (--minutes), minutes the disruption lasts (the kind's own). No train given: the kind draws one.
## Prints for each run: every train on its way and nothing unsafe (OK), the lateness of all trains at
## the end against the run without, the longest any train stood while it wanted to go (of the failed one
## itself apart), and when the railway was back to normal: from then on no other
## train stood ten minutes that did not stand so in the run without. A minute to load
## each, then 5 s a simulated minute.
const Trial := preload("res://tests/disruption_trial.gd")
const Engines := preload("res://disruptions/engines.gd")
const Places := preload("res://disruptions/places.gd")

func _initialize() -> void: call_deferred("run")

func _argument(name: String, otherwise: String = "") -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--" + name + "="): return arg.trim_prefix("--" + name + "=")
	return otherwise

func run() -> void:
	var clock := _argument("clock", "08:00")
	if "--list" in OS.get_cmdline_user_args():
		_list(Trial.day(clock)); quit(); return
	var minutes := float(_argument("minutes", "120"))
	var plain := _one(clock, minutes, {})
	print("PLAIN %s  %s  late %.0f min, longest wait %.0f min (%s)" % [clock, "ok" if plain.ok else "WRONG " + plain.text, _total(plain.rows[-1].late), plain.longest, plain.who])
	var all_well := true
	for asked in _argument("runs").split(",", false):
		var parts := asked.split(":")
		var options := {mode = "one", kind = parts[0], train = parts[1] if parts.size() > 1 else "", after = float(parts[2]) if parts.size() > 2 else 60.0, minutes = float(parts[4]) if parts.size() > 4 else 0.0, seed = int(_argument("seed", "1"))}
		if not _argument("place").is_empty():
			options.place = JSON.parse_string(_argument("place")); options.place.train = options.train
		var made := _one(clock, minutes if parts.size() < 4 else float(parts[3]), options)
		all_well = all_well and made.ok
		_compare(clock, asked, plain, made)
	quit(0 if all_well else 1)

func _one(clock: String, minutes: float, options: Dictionary) -> Dictionary:
	var w := Trial.day(clock)
	var rows := []
	var stood := {} # train -> [odometer, since]
	var worst := {longest = 0.0, who = "", failed = ""}
	var watch := func(world: RailWorld, _report) -> void:
		var now := world.clock_seconds()
		if fposmod(now, 60.0) >= 1.0: return
		if world.disruptions != null and not world.disruptions.runs.is_empty(): worst.failed = str(world.disruptions.runs[0].place.get("train", ""))
		var late := {}; var waits := []
		for t: Train in world.trains.values():
			var tt = t.completed_timetable if t.completed_timetable != null else t.timetable
			if tt == null or t.lifecycle == "scheduled": continue
			var last := 0.0
			for i in tt.stops.size():
				if i > 0 and tt.actual_arrivals[i] >= 0.0: last = tt.actual_arrivals[i] - tt.planned_arrival(i)
			# One that stands is later than its last call says.
			if not t.service_complete and tt.index < tt.stops.size(): last = maxf(last, now - tt.planned_arrival(tt.index) if not tt.at_stop else now - tt.planned_departure(tt.index))
			late[t.id] = maxf(0.0, last) / 60.0
			if t.lifecycle != "active" or t.service_complete: continue
			if not stood.has(t.id) or absf(stood[t.id][0] - t.odometer) > .5: stood[t.id] = [t.odometer, now]
			var since: float = stood[t.id][1]
			if tt.at_stop: since = maxf(since, tt.release_time())
			var wait := (now - since) / 60.0
			if wait >= 10.0 and t.id != worst.failed: waits.append(t.id)
			if wait > worst.longest and t.id != worst.failed: worst.longest = wait; worst.who = "%s %s" % [t.id, Places.words(world, t.path[0].edge)]
		rows.append({clock = now, late = late, waits = waits})
	var report := Trial.run(w, options, {minutes = minutes, patience = float(_argument("patience", "20")), watch = watch, print = true})
	return {ok = report.ok, text = report.text, rows = rows, longest = worst.longest, who = worst.who, failed = worst.failed, notices = report.notices, over = report.over}

func _total(late: Dictionary) -> float:
	return late.values().reduce(func(a, b): return a + b, 0.0)

func _compare(clock: String, asked: String, plain: Dictionary, made: Dictionary) -> void:
	for row: Dictionary in made.notices:
		if "desk" in row.to: print("    %s  %s" % [preload("res://sim/world_clock.gd").format_time(row.clock), row.text])
	var began := float(made.over[0].began) if not made.over.is_empty() else -1.0
	var ended := float(made.over[0].ended) if not made.over.is_empty() else -1.0
	var more := []
	for i in mini(plain.rows.size(), made.rows.size()):
		var sum := 0.0
		for id in made.rows[i].late:
			if id != made.failed: sum += made.rows[i].late[id] - plain.rows[i].late.get(id, 0.0)
		more.append(sum)
	var normal := began
	for i in more.size():
		if made.rows[i].waits.any(func(id): return id not in plain.rows[i].waits): normal = made.rows[i].clock
	var there: Dictionary = plain.rows[mini(made.rows.size(), plain.rows.size()) - 1].late
	var own: float = made.rows[-1].late.get(made.failed, 0.0) - there.get(made.failed, 0.0)
	var hurt := []
	for id in made.rows[-1].late:
		var d: float = made.rows[-1].late[id] - there.get(id, 0.0)
		if id != made.failed and d > 3.0: hurt.append([d, id])
	hurt.sort_custom(func(a, b): return a[0] > b[0])
	print("RUN %s %s  %s  lasted %.0f min; %s itself +%.0f min; the others +%.0f min (%d trains by more than 3: %s); longest wait %.0f min (%s), without it %.0f; normal again %.0f min after it began" % [clock, asked,
		"OK" if made.ok else "WRONG " + made.text, (ended - began) / 60.0, made.failed, own, more[-1], hurt.size(), ", ".join(hurt.slice(0, 5).map(func(h): return "%s %d" % [h[1], roundi(h[0])])),
		made.longest, made.who, plain.longest, (normal - began) / 60.0])

func _list(w: RailWorld) -> void:
	for t: Train in Places.running(w):
		print("%s\t%s\t%s\tpriority %d\t%d km/h\t%s\t%s\tcall %d of %d" % [t.id, t.stock_kind, Engines.sort(t), t.dispatch_priority, roundi(t.speed * 3.6), "single" if w.single_line_sections.has(t.path[0].edge) else "double", Places.words(w, t.path[0].edge), t.timetable.index, t.timetable.stops.size()])
