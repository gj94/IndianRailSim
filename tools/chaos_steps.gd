extends SceneTree
## How long the railway's steps take when chaos begins, changes and ends, stepped as the game does (1/30 s, on a thread, warmed):
##   <godot> --headless --path . --script res://tools/chaos_steps.gd -- [--clock=17:25] [--kinds=chaos_works,...] [--each=1]
## Puts one after the other ahead of running trains. For the seconds about each change of stage: the longest step, and how much of
## it the disruptions took; and the same of the whole time, for comparison. Exits 1 when a step at a change is over 15 ms and
## the disruptions' share of it over 5.
const Times := preload("res://persistence/railway_times.gd")
const Disruptions := preload("res://disruptions/control.gd")
const Chaos := preload("res://disruptions/chaos.gd")
const Registry := preload("res://disruptions/registry.gd")
var bad := 0

func _initialize() -> void: call_deferred("start")
func start() -> void:
	var thread := Thread.new(); thread.start(run)
	while thread.is_alive(): await process_frame
	thread.wait_to_finish(); quit(1 if bad > 0 else 0)

func _arg(name: String, otherwise: String = "") -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--" + name + "="): return arg.trim_prefix("--" + name + "=")
	return otherwise

func run() -> void:
	preload("res://sim/line_frames.gd").stepping_here()
	preload("res://game/frame_threads.gd").waited_for(2)
	preload("res://sim/layouts/kerala_coast.gd").todays_railway(false)
	var at := roundi(preload("res://sim/world_clock.gd").parse_time(_arg("clock", "17:25")))
	var w: RailWorld = Times.load_state(Times.catalogue().data.states.filter(func(r): return int(r.clock) == at)[0]).world
	w.simulation_workers = 0
	w.profile_enabled = "--profile" in OS.get_cmdline_user_args()
	Disruptions.choose(w, {mode = "chaos", level = "full", service = "K1", seed = 1, empty = true})
	preload("res://game/simulation_warmup.gd").warm(w)
	for i in 1200: _step(w) # (the lists of all track are read a slice a second; no event of the plan comes that early)
	var trains := w.active_trains().filter(func(t): return t.timetable != null and not t.service_complete and t.speed > 10.0)
	var k := 0; var all := []; var mine := []
	for id: String in [] if "--idle" in OS.get_cmdline_user_args() else _arg("kinds", ",".join(Chaos.KINDS.filter(func(x): return Registry.kind(x) != null))).split(","):
		for turn in int(_arg("each", "1")):
			var put := {ok = false}
			while not put.ok and k < trains.size():
				if trains[k].lifecycle == "active" and not trains[k].service_complete: put = w.disruptions.chaos.put(id, trains[k].id, 3000.0)
				k += 1
			if not put.ok: print("%s: no place" % id); continue
			var run = w.disruptions.run(put.number)
			var stage := "-"; var since := 0; var worst := {}
			var i := 0; var over := 0
			while over < 90:
				var row := _step(w)
				var now: String = run.phase if run.phase == "over" else run.stage
				if now != stage: stage = now; since = i
				if i - since < 90:
					var name := "%s %s" % [stage, "step" if i == since else "after it"]
					if not worst.has(name) or worst[name][0] < row[0]: worst[name] = row
				else:
					all.append(row[0]); mine.append(row[1])
					if row[0] > 15.0: print("     %.1f ms at %s, %s, %d s after its change, disruptions %.1f" % [row[0], row[2], stage, (i - since) / 30, row[1]])
				i += 1
				if run.phase == "over": over += 1
			for name in worst:
				print("  %-9s %-28s longest step %5.1f ms, of it disruptions %5.1f  %s" % [id.trim_prefix("chaos_"), name, worst[name][0], worst[name][1], worst[name][2]])
				if worst[name][0] > 15.0 and worst[name][1] > 5.0: bad += 1
	if "--idle" in OS.get_cmdline_user_args(): # the same railway with nothing going on, for comparison
		for i in 30 * 60 * 15:
			var row := _step(w)
			all.append(row[0]); mine.append(row[1])
			if row[0] > 15.0: print("     %.1f ms at %s" % [row[0], row[2]])
	all.sort(); mine.sort()
	print("STEPS otherwise: median %.2f, 99.9 %% %.1f, longest %.1f ms; disruptions 99.9 %% %.1f, longest %.1f; trains %d; bad %d" % [all[all.size() / 2], all[int(all.size() * .999)], all[-1], mine[int(mine.size() * .999)], mine[-1], w.active_trains().size(), bad])

## [ms, ms of it in the disruptions' own second, what took it].
func _step(w: RailWorld) -> Array:
	var c = w.disruptions
	var parts: Dictionary = w.profile_usec.duplicate()
	var said: int = c.feed.rows[-1].seq if not c.feed.rows.is_empty() else 0
	var before := Time.get_ticks_usec()
	c.advance() # (it does nothing when the step asks again)
	var own := Time.get_ticks_usec() - before
	w.step(1.0 / 30.0)
	var ms := (Time.get_ticks_usec() - before) / 1000.0
	var words := ""
	if ms > 8.0:
		var rows := []
		for key in w.profile_usec:
			var took: float = (w.profile_usec[key] - parts.get(key, 0)) / 1000.0
			if took > 2.0: rows.append([took, key])
		rows.sort_custom(func(a, b): return a[0] > b[0])
		words = "%s %s" % [w.clock_text(), rows.slice(0, 6).map(func(r): return "%s %.1f" % [r[1], r[0]])]
	if own > 7000: print("     %.1f ms in the disruptions at %s; said then: %s" % [own / 1000.0, w.clock_text(), c.feed.since(said).map(func(r): return r.text.left(90))])
	return [ms, own / 1000.0, words]
