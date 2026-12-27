extends SceneTree
## The player's own engine fails, in the real game scene with the real brake (docs/disruptions/README.md):
## chosen in Settings, drawn by itself; looked for and mended by key; nothing done for two and a half
## minutes, and the assistant goes on; and, on a bad day, a complete failure to its end. Headless:
##   $env:APPDATA=<a scratch folder>
##   <godot> --headless --path . --script res://tools/check_own_engine.gd
## It writes a logbook and settings: never run it on the player's own user folder.
const Pack := preload("res://sim/service_pack.gd")
const Choice := preload("res://game/disruption_choice.gd")
const Disruptions := preload("res://disruptions/control.gd")
var game
var screens
var fed := 0
var checks := 0
var failures := 0

func _initialize() -> void:
	set_meta("service_pack", Pack.defaults()); set_meta("player_service", "T1"); set_meta("route", "southern_corridor"); set_meta("traffic_drive", true)
	call_deferred("run")

func check(value: bool, label: String) -> void:
	checks += 1
	if not value: failures += 1; printerr("FAIL: ", label)

func frames(count: int = 3) -> void:
	for i in count: await process_frame

func press(code: int) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code; event.physical_keycode = code; event.pressed = pressed
		root.push_input(event)
		await frames()

func fresh(mode: String) -> void:
	Choice.remember(mode)
	preload("res://game/cab_protection.gd").new().save_level("standard")
	if game == null: change_scene_to_file("res://game/main.tscn")
	else: reload_current_scene()
	await frames(8)
	game = current_scene
	game.set_physics_process(false)
	for sound in game.train_audio.values(): sound.set_process(false)
	screens = game.journey_tools.trouble
	fed = 0

## `seconds`, or until `done`. `handle`: Callable(train) -> what the driver does with it, or as the computer would.
func drive(seconds: float, done: Callable, handle: Callable = Callable()) -> bool:
	game._set_paused(false); game.hud.show_modal("")
	var t: Train = game.train
	t.automatic = false; game.world.dispatcher().manual_service = t.id
	for i in roundi(seconds * 10):
		if done.call(): return true
		game.journey_tools.cab.equipment.acknowledge(t)
		if handle.is_valid(): t.controller = handle.call(t)
		elif t.timetable.at_stop:
			var ahead: Dictionary = game.world.next_signal(t)
			t.controller = 1.0 if t.timetable.index < t.timetable.stops.size() - 1 and game.world.clock_seconds() > t.timetable.release_time() + 1.0 and (ahead.is_empty() or not game.world.is_red(ahead.id)) else -1.0
		else: game.world._drive_automatic(t, .1)
		game.world.step(.1)
		game.journey_tools.book.look()
		if game.world.disruptions != null:
			for row in game.world.disruptions.feed.since(fed, "driver", "T1"):
				fed = row.seq; print("   ", game.world.clock_text(), " ", roundi(t.speed * 3.6), " km/h  ", row.text)
		if i % 10 == 0: screens.refresh()
		if i % 100 == 0: await process_frame
	return false

func said() -> String:
	return "" if screens.card == null or not screens.card.visible else " | ".join(screens.card.find_children("*", "Label", true, false).map(func(l): return l.text) + screens.card.find_children("*", "Button", true, false).map(func(b): return "[" + b.text + "]"))

func fault():
	for r in game.world.disruptions.runs:
		if r.place.get("train", "") == "T1": return r
	return null

## A seed of this choice whose own-engine draw falls in the second slot from now and nothing else in the first two.
func seed_for(mode: String) -> int:
	var c = game.world.disruptions
	var slot := floori(game.world.clock_seconds() / c.SLOT)
	for n in 100000:
		var hit := func(what: Array) -> bool: return c._rng(what).randf() < c.MODES[mode].share
		if not hit.call([n, slot]) and not hit.call([n, slot + 1]) and c._rng([n, "own", slot + 1]).randf() < c.OWN[mode]: return n
	return -1

func run() -> void:
	if "--failure" not in OS.get_cmdline_user_args(): await lighter()
	await failure()
	print("Own engine checks: %d, failures: %d" % [checks, failures])
	Choice.remember("none")
	quit(1 if failures > 0 else 0)

func lighter() -> void:
	# Drawn by itself, because the player chose "A few".
	await fresh("few")
	var c = game.world.disruptions
	check(c != null and c.own_train and c.mode == "few", "chosen in Settings, his own engine may fail")
	check(await drive(900, func(): return game.train.speed > 12.0), "T1 is under way")
	var number := seed_for("few")
	Disruptions.choose(game.world, {mode = "few", seed = number, own_train = true})
	check(await drive(2700, func(): return fault() != null), "his engine fails within the second slot (seed %d)" % number)
	var run = fault()
	if run != null:
		check(run.state.kind in ["engine_fault", "weak_engine"], "a fault he can live with: " + run.state.kind)
		await drive(20, func(): return false)
		print("DRAWN    ", run.state.kind, " ", said())

	for way in ["mended", "nothing done"]:
		await fresh("few")
		await drive(900, func(): return game.train.speed > 14.0)
		var made: Dictionary = Disruptions.choose(game.world, {mode = "one", kind = "engine_fault", place = {train = "T1", cause = "cut_out" if way == "mended" else "breaker"}, seed = 3})
		check(made.ok, "a fault: " + str(made.reason)); screens.wake()
		var began: float = game.world.clock_seconds()
		if way == "mended":
			await drive(30, func(): return false, func(_t): return 1.0)
			check(game.train.max_power == 0.0 and said().contains("instruments"), "no power, and the card says what the instruments show")
			print("FAULT    ", said())
			var cause: String = made.run.place.cause
			var stands: bool = made.run.kind().ACTIONS[cause].stand
			if stands: check(await drive(600, func(): return game.train.speed <= 0.0, func(_t): return -.5), "his own brake stops the train")
			var offers: Array = made.run.kind().offers(made.run)
			var done: Dictionary = preload("res://game/disruption_facts.gd").answer(game.world, "try:%d:%s" % [made.run.number(), cause])
			check(offers.size() >= 2 and done.ok, "he tries it: " + str(done))
			await drive(5, func(): return false, func(_t): return 0.0)
			print("TRIES    ", said())
		else:
			var from: float = game.train.speed
			await drive(140, func(): return false, func(_t): return 0.0)
			check(str(made.run.data.doing).is_empty() and made.run.data.tried.is_empty(), "for 140 s nothing goes on without him")
			check(game.train.speed < from and not game.train.emergency and game.train.cab.get("penalty", {}).is_empty(), "the train coasts, and no brake but his is on")
		var over: bool = await drive(2400, func(): return made.run.phase == "over" or made.run.data.get("limping", false), func(_t): return 0.0)
		print("OVER     %s, after %d s, tried %s" % [way, game.world.clock_seconds() - began, made.run.data.tried])
		check(over and game.train.max_power > 0.0, way + ": the engine works again")
		check(await drive(300, func(): return game.train.speed > 10.0), way + ": and pulls the train away")
		check(game.train.cab.tally.danger == 0 and game.world.events.is_empty(), way + ": nothing unsafe: " + str(game.world.events))

## A complete failure on a bad day (alone with --failure).
func failure() -> void:
	await fresh("bad")
	check(game.world.disruptions.own_train, "a bad day may take his engine too")
	await drive(900, func(): return game.train.speed > 14.0)
	var failed: Dictionary = Disruptions.choose(game.world, {mode = "one", kind = "engine_failed", train = "T1", seed = 3})
	check(failed.ok, "it fails: " + str(failed.reason)); screens.wake()
	check(await drive(900, func(): return game.train.speed <= 0.0 and failed.run.stage == "waiting for an answer", func(_t): return -.4 if failed.run.stage == "stopping" else 0.0), "told to stop, it comes to a stand and help is called: " + failed.run.stage)
	screens.refresh(); print("FAILED   ", said())
	check(await drive(9000, func(): return failed.run.phase == "over"), "it ends: " + failed.run.stage)
	check(await drive(600, func(): return game.train.speed > 12.0 or game.train.service_complete), "and the train goes on")
	check(game.world.events.is_empty(), "nothing unsafe: " + str(game.world.events))
	await drive(9000, func(): return not game.journey_tools.book.records.has("T1"))
	await frames(4)
	var report: Dictionary = game.journey_tools.book.latest.get("report", {})
	if not report.is_empty(): print("REPORT   ", report.assessment.headline, " | ", report.assessment.areas, " | ", report.lost, " | ", report.troubles.map(func(r): return preload("res://game/disruption_account.gd").words(r)))
	check(not report.is_empty() and report.assessment.areas[3].grade == "good", "nor at the signals")
	check(report.get("troubles", []).any(func(r): return r.title == "Train failed on the line") and report.lost.driver < 60.0, "the report says what happened and does not count it against him")
