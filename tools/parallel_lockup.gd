extends SceneTree
## Tries to lock up lines side by side (docs/chennai/engine.md): on the made-up three- and four-track
## railway of tests/test_parallel_lines.gd, traffic by chance: suburban trains, main-line trains, trains
## that change to the other pair for a stretch, and trains both ways over the third line, close together.
## Every train must arrive, no safety rule be broken, and no two trains ever stand or run towards
## each other on the third line (checked every step, not only where they meet).
##   <godot> --headless --path . --script res://tools/parallel_lockup.gd -- [--from=0] [--to=20] [--trains=14] [--spread=30]
##     [--only=third] [--say]
const Lines := preload("res://tests/test_parallel_lines.gd")
const Services := preload("res://sim/trial_services.gd")
const Trial := preload("res://tests/disruption_trial.gd")
## [calls, stocks, km/h, priority]: a call is [station, direction].
const S := ["PB1", "PB2", "PB3", "PB4", "PB5", "PB6", "PB9"]
const WAYS := {
	"suburb": [["emu"], 35.0, 40, S],
	"main": [["icf", "lhb", "vb16"], 80.0, 70, ["PA1", "PA2", "PA3"]],
	"fast": [["lhb", "vb16"], 90.0, 80, ["PA1", "PA3"]],
	"over": [["emu", "memu3"], 45.0, 50, ["PA1", "PB3", "PB4", "PA2"]],
	"third": [["emu"], 50.0, 55, ["PA2", "PC3", "PA3"]],
	"past": [["icf", "lhb"], 80.0, 60, ["PA2", "PA3"]]}

func _initialize() -> void: call_deferred("run")
static func option(name: String, fallback: String = "") -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--" + name + "="): return arg.trim_prefix("--" + name + "=")
	return fallback

func run() -> void:
	preload("res://sim/layouts/kerala_coast.gd").todays_railway(true) # (the made-up lines have the slots of the further ones)
	var failed := 0; var sums := {}
	var first := int(option("from", "0")); var last := int(option("to", "20"))
	for seed_value in range(first, last):
		var report := once(seed_value, int(option("trains", "14")), int(option("spread", "30")), option("only"))
		if report.text != "": failed += 1
		for key in report.counts: sums[key] = int(sums.get(key, 0)) + int(report.counts[key])
		if report.text != "" or "--say" in OS.get_cmdline_user_args(): print("%s %d: %s %s" % ["FAIL" if report.text != "" else "ok  ", seed_value, report.text, report.counts])
	print("PARALLEL %d runs, %d failed; %s" % [last - first, failed, sums])
	quit(1 if failed > 0 else 0)

static func once(seed_value: int, trains: int, spread: int, only: String = "") -> Dictionary:
	var rng := RandomNumberGenerator.new(); rng.seed = hash("parallel %d" % seed_value)
	var w := Lines.lay()
	Trial.steady(w)
	w.clock_start = 10.0 * 3600.0
	w.dispatcher().enabled = true
	var counts := {booked = 0, unbooked = 0, followed_on_third = 0, third = 0, express = 0, express_by_suburban = 0}
	for i in trains:
		var kind: String = (only if rng.randf() < .7 or only != "third" else "past") if only != "" else WAYS.keys()[rng.randi_range(0, WAYS.size() - 1)]
		var way: Array = WAYS[kind]
		var dir := 1 if rng.randf() < .5 else -1
		var codes: Array = way[3].duplicate()
		if dir == -1:
			codes = way[4].duplicate() if way.size() > 4 else codes
			if way.size() <= 4: codes.reverse()
		var calls: Array = codes.map(func(c): return [c, dir])
		if codes[0].begins_with("PA"): calls[0] = [codes[0], dir, "", [rng.randi_range(1, 4)]]
		var stock: String = way[0][rng.randi_range(0, way[0].size() - 1)]
		var t := Services.service(w, "%s%d" % [kind.to_upper(), i], stock, calls, "10:%02d" % (5 + rng.randi_range(0, spread)), way[1], true)
		if t == null: counts.unbooked += 1; continue
		t.dispatch_priority = way[2]; counts.booked += 1
		if kind in ["third", "past"]: counts.third += 1
	if counts.booked == 0: return {text = "nothing could be booked", counts = counts}
	var strayed := {}
	counts.express = w.trains.keys().filter(func(id): return id.begins_with("MAIN") or id.begins_with("FAST")).size()
	var third := {}
	for id: String in w.single_line_sections:
		if id.begins_with("PA2_PC3_M") or id.begins_with("PC3_"): third[id] = true
	var seen: int = w._event_seq; var moved := {}
	while w.time < 5.0 * 3600.0:
		w.step(.1)
		for e: Dictionary in w.events:
			if e.seq > seen and e.kind in Trial.UNSAFE: return {text = "%s %s" % [w.clock_text(), e.text], counts = counts}
		seen = w._event_seq
		var ways := {}
		for t: Train in w.active_trains():
			if t.service_complete:
				if t.speed < .01: t.lifecycle = "stored"
				continue
			if not moved.has(t.id) or absf(moved[t.id][0] - t.odometer) > .5: moved[t.id] = [t.odometer, w.clock_seconds()]
			if t.path[0].edge.begins_with("PB") and not strayed.has(t.id) and (t.id.begins_with("MAIN") or t.id.begins_with("FAST")): strayed[t.id] = true; counts.express_by_suburban += 1
			for part in t.path:
				if third.has(part.edge): ways[int(part.dir)] = ways.get(int(part.dir), []) + [t.id]; break
		if ways.size() > 1: return {text = "%s towards each other on the third line: %s" % [w.clock_text(), ways], counts = counts}
		for d in ways:
			if ways[d].size() > 1: counts.followed_on_third = 1
		if w.trains.values().all(func(t): return t.service_complete): break
	var left := w.trains.values().filter(func(t): return not t.service_complete)
	return {text = "" if left.is_empty() else "%d never arrived\n%s" % [left.size(), Trial.told(Trial.waiting(w, moved, 0.0))], counts = counts}
