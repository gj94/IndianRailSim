extends SceneTree
## The real brake and the protection in the real game scene (docs/disruptions/brakes.md): the
## warning acknowledged by key and by controller, a red signal passed, a save with the report to
## control open, the pages with the setting. Headless:
##   $env:APPDATA=<a scratch folder>
##   <godot> --headless --path . --script res://tools/check_cab.gd
## It writes saves and settings: never run it on the player's own user folder.
const Pack := preload("res://sim/service_pack.gd")
const Snapshot := preload("res://sim/world_snapshot.gd")
var game
var cab
var checks := 0
var failures := 0

func _initialize() -> void:
	set_meta("service_pack", Pack.defaults())
	set_meta("player_service", "T1")
	set_meta("route", "southern_corridor")
	set_meta("traffic_drive", true)
	call_deferred("run")

func check(value: bool, label: String) -> void:
	checks += 1
	if not value: failures += 1; printerr("FAIL: ", label)

func frames(count: int = 3) -> void:
	for i in count: await process_frame

func tap(button: int) -> void:
	for pressed in [true, false]:
		var event := InputEventJoypadButton.new()
		event.device = 13; event.button_index = button; event.pressed = pressed
		game.controller._input(event)
		await frames()

func press(code: int) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code; event.physical_keycode = code; event.pressed = pressed
		root.push_input(event)
		await frames()

func bind_game() -> void:
	game = current_scene
	cab = game.journey_tools.cab
	for sound in game.train_audio.values(): sound.set_process(false)

func _until(done: Callable, seconds: float, acknowledge: bool) -> bool:
	for i in roundi(seconds * 20):
		if done.call(): return true
		if acknowledge: cab.equipment.acknowledge(game.train)
		game.world.step(.05)
		if i % 400 == 0: await process_frame
	return done.call()

func run() -> void:
	change_scene_to_file("res://game/main.tscn")
	await frames(6)
	bind_game()
	check(cab != null and game.world.cab == cab.equipment, "the equipment is in the game's railway")
	# The game's own steps drive it: the handle forward, by the clock.
	var t: Train = game.train
	var w: RailWorld = game.world
	game._set_paused(false); game.hud.show_modal("")
	t.automatic = false; w.dispatcher().manual_service = t.id
	for i in 40: await physics_frame
	check(t.cab.has("force"), "the game's own steps work the brake")
	game.set_physics_process(false)
	await frames(2)
	cab.equipment.level = "strict"
	w.dispatcher().enabled = false # every signal stays as it is: the starter red
	if t.timetable.at_stop:
		for i in 40000:
			if w.clock_seconds() >= t.timetable.release_time() + 1.0: break
			w.step(.1)
	t.controller = .4
	await _until(func(): return not t.cab.warn.is_empty(), 600, false)
	await frames(2)
	check(not t.cab.warn.is_empty() and cab.panel != null and cab.panel.visible, "the warning is on the screen")
	print("PANEL ", cab._title.text, " | ", cab._line.text, " | ", cab.panel.get_global_rect(), " in ", root.get_visible_rect())
	await press(KEY_K)
	check(t.cab.warn.is_empty() and not cab.panel.visible, "K acknowledges it")
	# On to the red signal; the controller's A for the next warning, if there is one.
	game.controller._adopt(13); game.controller.window_focus(true); game.controller._set_mode(true)
	t.cab.seen = {}
	await _until(func(): return not t.cab.warn.is_empty(), 60, false)
	await frames(2)
	if not t.cab.warn.is_empty():
		game.controller._armed = true
		await tap(JOY_BUTTON_A)
		check(t.cab.warn.is_empty(), "A acknowledges it")
	var past: bool = await _until(func(): return t.cab.has("incident") and t.speed <= 0.0, 900, true)
	check(past and t.emergency, "past the red signal under the emergency brake")
	await frames(2)
	print("PANEL ", cab._title.text, " | ", cab._line.text)
	check(cab.panel.visible and cab._title.text.contains("PASSED AT DANGER"), "the panel says so")
	await press(KEY_SPACE)
	check(t.emergency, "Space does not release it before control answers")
	print("TOAST ", game.hud._toast.text)

	# Saved and loaded with the report open.
	check(game.save_load.save("3").ok, "saved")
	var read: Dictionary = game.save_load.store.read_slot("3")
	var restored: Dictionary = Snapshot.restore(read.data.checkpoint)
	check(restored.ok and game.save_load.validate_session(restored).is_empty(), "the save is valid")
	set_meta("resume_session", restored)
	reload_current_scene(); await frames(6)
	bind_game(); game.set_physics_process(false)
	t = game.train; w = game.world
	check(t.cab.has("incident") and w.cab == cab.equipment, "the report is still open after the load")
	w.dispatcher().enabled = false
	var back: bool = await _until(func(): return not t.cab.has("incident"), 900, true)
	check(back and not t.emergency and t.speed <= 0.0, "control sends the train back")
	for e in w.events: print("EVENT ", e.kind, " | ", e.text)

	# The setting, in a journey and at Home.
	game.hud.show_modal("")
	preload("res://game/assists_menu.gd").show(game); await frames(2)
	var words := []
	for b in game.hud._buttons.get_children(): if b is Button: words.append(b.text)
	check(words.any(func(x): return x.contains("Train protection")), "the Assists page has the setting")
	var level: String = cab.equipment.level
	preload("res://game/assists_menu.gd").action(game, "assists:protection"); await frames(2)
	check(cab.equipment.level != level, "and changes it")
	print("Cab checks: %d, failures: %d" % [checks, failures])
	quit(1 if failures > 0 else 0)
