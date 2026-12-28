extends SceneTree
## Tries to lock a railway up with several disruptions at once: on the two made-up lines, from
## many seeds, kinds, places and moments by chance; every train must reach its last call and no
## safety rule be broken (tests/disruption_trial.gd). docs/disruptions/README.md.
##   <godot> --headless --path . --script res://tools/disruption_lockup.gd --
##     [--line=single|small] [--from=0] [--to=40] [--most=4] [--kinds=a,b] [--limit=300] [--say] [--screens]
## --screens also asks for everything the cards, the desk and the account show, every ten seconds, and
## prints each set of cards a driver has at once, the first time (a script error in the log is a fault).
## A line for each seed that fails, with everything needed to run it again (--from=<seed> --to=<seed+1> --say).
const Trial := preload("res://tests/disruption_trial.gd")
const Disruptions := preload("res://disruptions/control.gd")
const Registry := preload("res://disruptions/registry.gd")
const Stock := preload("res://sim/stock/ported_stock.gd")
## The example is the same as signal_failed; these want a sky or a map the made-up lines have not.
const NOT_HERE := ["signal_held"]
const Facts := preload("res://game/disruption_facts.gd")
const Account := preload("res://game/disruption_account.gd")
const Overhead := preload("res://disruptions/overhead.gd")
static var _shown := {}

func _initialize() -> void: call_deferred("run")

func _arg(name: String, otherwise: String = "") -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--" + name + "="): return arg.trim_prefix("--" + name + "=")
	return otherwise

func run() -> void:
	var line := _arg("line", "single")
	var failed := 0; var done := 0; var by_kind := {}; var worst := 0.0
	for seed_value in range(int(_arg("from", "0")), int(_arg("to", "40"))):
		var report := once(line, seed_value, int(_arg("most", "4")), Array(_arg("kinds").split(",", false)), float(_arg("limit", "300")))
		done += 1
		worst = maxf(worst, report.minutes)
		for id in report.began: by_kind[id] = by_kind.get(id, 0) + 1
		if report.ok and not "--say" in OS.get_cmdline_user_args(): continue
		if not report.ok: failed += 1
		print("%s %s %d: %s\n  %s" % ["ok  " if report.ok else "FAIL", line, seed_value, report.text, "\n  ".join(report.plan)])
	print("LOCKUP %s: %d railways, %d failed; the longest took %d min; %s" % [line, done, failed, roundi(worst), by_kind])
	quit(1 if failed > 0 else 0)

static func once(line: String, seed_value: int, most: int, only: Array, limit: float) -> Dictionary:
	var rng := RandomNumberGenerator.new(); rng.seed = hash("lockup %s %d" % [line, seed_value])
	var w: RailWorld = Trial.single_line() if line == "single" else Trial.small_line()
	Trial.steady(w)
	for t: Train in w.trains.values(): # diesels among them
		if rng.randf() < .3: Stock.configure(t, "lhb_wdp4d", "express")
	for st: Dictionary in w.stations: # a side for the doors, which a made-up platform may lack
		for road in st.get("platform_details", {}): st.platform_details[road].merge({platform_side = 1})
	Disruptions.choose(w, {mode = "one", seed = seed_value})
	var c = w.disruptions
	var kinds := Registry.kinds().keys().filter(func(id): return id not in NOT_HERE and (only.is_empty() or id in only))
	var starts := []
	for i in rng.randi_range(2, most): starts.append([rng.randf_range(10.0, 3000.0), kinds[rng.randi_range(0, kinds.size() - 1)]])
	starts.sort_custom(func(a, b): return a[0] < b[0])
	var report := {ok = false, text = "", plan = [], began = [], minutes = 0.0}
	var moved := {}; var unsafe := []; var seen: int = w._event_seq; var fed := 0
	var talk: bool = "--say" in OS.get_cmdline_user_args()
	while w.time < limit * 60.0:
		while not starts.is_empty() and w.time >= starts[0][0]:
			var next: Array = starts.pop_front()
			var made: Dictionary = c.start(next[1], {})
			report.plan.append("%s %s %s" % [w.clock_text(), next[1], made.run.place if made.ok else made.reason])
			if made.ok: report.began.append(next[1])
		for i in Trial.HZ: w.step(1.0 / Trial.HZ)
		if "--screens" in OS.get_cmdline_user_args() and int(w.time) % 10 == 0: _look(w)
		if talk:
			for row in c.feed.since(fed):
				fed = row.seq
				if "desk" in row.to or "driver" in row.to: print("   %s %s" % [w.clock_text(), row.text])
		var used := {}
		for t: Train in w.active_trains():
			if t.service_complete and t.speed < .01 and w.has_meta("made_up"): t.lifecycle = "stored"; t.path = []; continue
			if not moved.has(t.id) or absf(moved[t.id][0] - t.odometer) > .5: moved[t.id] = [t.odometer, w.clock_seconds()]
			for seg: Dictionary in t.path:
				if used.has(seg.edge) and used[seg.edge] != t.id: unsafe.append("%s and %s on %s" % [used[seg.edge], t.id, seg.edge])
				used[seg.edge] = t.id
		for e: Dictionary in w.events:
			if e.seq > seen and e.kind in Trial.UNSAFE: unsafe.append(e.text)
		seen = w._event_seq
		if starts.is_empty() and w.trains.values().all(func(t): return t.service_complete): break
	report.minutes = w.time / 60.0
	var left := w.trains.values().filter(func(t): return not t.service_complete)
	if not unsafe.is_empty(): report.text = "safety: " + "; ".join(unsafe.slice(0, 3))
	elif not left.is_empty(): report.text = "%d trains never arrived; going on: %s\n%s" % [left.size(), c.active_runs().map(func(r): return "%s (%s)" % [r.state.kind, r.stage]), Trial.told(Trial.waiting(w, moved, 0.0))]
	else: report.ok = true; report.text = "all arrived after %d min" % roundi(report.minutes)
	return report

static func _look(w: RailWorld) -> void:
	var ids := w.active_trains().map(func(t): return t.id)
	Facts.desk(w); Facts.requests(w); Facts.platform(w, ids); Overhead.dead_now(w)
	for t: Train in w.active_trains():
		if t.path.is_empty(): continue
		Account._free(w, w.disruptions, t, Account.touching(w, t)); Facts.aboard(w, t.id, 0)
		var cards := Facts.driver(w, t.id)
		var set_of := " + ".join(cards.map(func(c): return "%s %s" % [c.title, c.state]))
		if cards.size() < 2 or _shown.has(set_of): continue
		_shown[set_of] = true
		print("CARDS %s %s %d km/h: %s" % [w.clock_text(), t.id, roundi(t.speed * 3.6), " || ".join(cards.map(func(c): return "[%s] %s NOW %s" % [c.title, c.text, c.now]))])
