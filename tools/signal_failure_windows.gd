extends SceneTree
## What the signal failures cost on the shipped day: a window from a recorded state without
## any, then the same window with each kind, compared train by train.
##   <godot> --headless --path . --script res://tools/signal_failure_windows.gd --
##     --clock=08:00 --minutes=60 [--kinds=signal_failed,post_dark] [--at=Kollam,Paravur] [--after=60] [--seed=1] [--say]
## --at: the disruption is put where its words name one of these stations (seeds are tried).
## One line `COST {json}` for each kind:
##   lost_min     minutes lost over all trains, at the last call each made in both runs
##   hit          trains that lost more than two minutes
##   worst        the train that lost most, and how much
##   longest_wait the longest stand of a train that stood longer than it does without: minutes, train, and
##                its longest without
##   normal_after minutes from the disruption's end until the last time a train lost more time
##   ok, unsafe, stuck   as tests/disruption_trial.gd finds them
## --keep=FILE: the run without is written there, and read from there when it is there already.
## A minute to load each run, then about 5 s a simulated minute.
const Trial := preload("res://tests/disruption_trial.gd")
const Registry := preload("res://disruptions/registry.gd")
const Clock := preload("res://sim/world_clock.gd")

func _initialize() -> void: call_deferred("run")

func _argument(name: String, otherwise: String = "") -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--" + name + "="): return arg.trim_prefix("--" + name + "=")
	return otherwise

## Runs the window; {report, calls: train -> {call: arrival}, wait: [minutes, train]}.
func _window(options: Dictionary) -> Dictionary:
	var w := Trial.day(_argument("clock", "08:00"))
	if options.has("kind"):
		var at := Array(_argument("at").split(",", false))
		for seed in 600:
			var rng := RandomNumberGenerator.new()
			rng.seed = int(_argument("seed", "1")) * 1000 + seed
			options.place = Registry.kind(options.kind).pick(w, {rng = rng, train = "", control = null})
			var words: String = options.place.get("where", options.place.get("name", ""))
			if not options.place.is_empty() and (at.is_empty() or at.any(func(name): return words.contains(name))): break
			options.place = {}
		if options.place.is_empty(): return {}
	var stood := {}
	var waits := {}
	var watch := func(world: RailWorld, _report: Dictionary) -> void:
		for t: Train in world.active_trains():
			var held: bool = t.speed < .1 and t.timetable != null and not t.service_complete and not (t.timetable.at_stop and world.clock_seconds() < t.timetable.release_time())
			stood[t.id] = stood.get(t.id, 0.0) + 1.0 if held else 0.0
			waits[t.id] = maxf(waits.get(t.id, 0.0), stood[t.id])
	var report := Trial.run(w, options, {minutes = float(_argument("minutes", "60")), patience = 20.0, watch = watch})
	var calls := {}
	for t: Train in report.world.trains.values():
		var tt = t.completed_timetable if t.completed_timetable != null else t.timetable
		if tt == null or t.lifecycle == "scheduled": continue
		var row := {}
		for i in tt.stops.size():
			if tt.actual_arrivals[i] >= 0.0: row[i] = tt.actual_arrivals[i]
		calls[t.id] = row
	return {report = report, calls = calls, waits = waits, place = options.get("place", {})}

func run() -> void:
	var keep := _argument("keep")
	var plain: Dictionary
	if not keep.is_empty() and FileAccess.file_exists(keep): plain = FileAccess.open(keep, FileAccess.READ).get_var()
	else:
		plain = _window({mode = "none"})
		plain = {calls = plain.calls, waits = plain.waits, ok = plain.report.ok, late = plain.report.late}
		if not keep.is_empty(): FileAccess.open(keep, FileAccess.WRITE).store_var(plain)
	print("PLAIN ", JSON.stringify({clock = _argument("clock", "08:00"), ok = plain.ok, late = snappedf(plain.late, .1), wait = snappedf(plain.waits.values().max() / 60.0, .1), trains = plain.waits.size()}))
	for kind: String in _argument("kinds", "signal_failed,signal_out,section_signals_out,post_dark").split(","):
		var made := _window({mode = "one", kind = kind, after = float(_argument("after", "60")), seed = int(_argument("seed", "1"))})
		if made.is_empty():
			print("COST ", JSON.stringify({kind = kind, place = "none found"}))
			continue
		var over: Dictionary = made.report.over[0] if not made.report.over.is_empty() else {}
		var lost := 0.0; var hit := []; var worst := [0.0, ""]; var last := 0.0; var losses := []
		for id: String in plain.calls:
			var before := 0.0; var after := 0.0
			for i in plain.calls[id]:
				if not made.calls.get(id, {}).has(i): continue
				after = made.calls[id][i] - plain.calls[id][i]
				if after - before > 60.0:
					last = maxf(last, made.calls[id][i])
					losses.append([made.calls[id][i], id, snappedf((after - before) / 60.0, .1)])
				before = after
			lost += after / 60.0
			if after > 120.0: hit.append(id)
			if after / 60.0 > worst[0]: worst = [snappedf(after / 60.0, .1), id]
			# A call it would have made by now, even so much later: it is still losing time at the end.
			for i in plain.calls[id]:
				if made.calls.has(id) and not made.calls[id].has(i) and plain.calls[id][i] + after + 120.0 < made.report.world.clock_seconds(): last = made.report.world.clock_seconds()
		var longest := [0.0, "", 0.0]
		for id: String in made.waits:
			var usual: float = plain.waits.get(id, 0.0)
			if made.waits[id] > usual + 30.0 and made.waits[id] / 60.0 > longest[0]: longest = [snappedf(made.waits[id] / 60.0, .1), id, snappedf(usual / 60.0, .1)]
		print("COST ", JSON.stringify({kind = kind, clock = _argument("clock", "08:00"), place = str(made.place.get("signal_id", made.place.get("name", ""))) + " " + str(made.place.get("where", "")), ok = made.report.ok,
			minutes = snappedf((over.ended - over.began) / 60.0, .1) if not over.is_empty() else -1, lost_min = snappedf(lost, .1), hit = hit.size(), worst = worst, longest_wait = longest,
			normal_after = snappedf(maxf(0.0, last - over.ended) / 60.0, .1) if not over.is_empty() else -1, unsafe = made.report.unsafe, stuck = made.report.stuck.map(func(r): return r.train)}))
		losses.sort()
		print("LOSSES ", ", ".join(losses.map(func(row): return "%s %s +%.1f" % [Clock.format_time(row[0]), row[1], row[2]])))
		if not made.report.ok: print("WRONG ", made.report.text)
		if "--say" in OS.get_cmdline_user_args():
			for row: Dictionary in made.report.notices: print("   %s  %s [%s]: %s" % [Clock.format_time(row.clock), "/".join(row.to), row.train, row.text])
	quit()
