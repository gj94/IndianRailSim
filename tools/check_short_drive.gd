extends SceneTree
## A short drive in the real game, headless (docs/disruptions/drives.md): from Home by
## controller, the railway loaded, the journey scene, the briefing, driven to its end, the
## report, and on to the next one with one press.
##   $env:APPDATA=<a scratch folder>   (it writes a logbook: never the player's own folder)
##   <godot> --headless --path . --script res://tools/check_short_drive.gd [-- --drive=<id>]
const Drives := preload("res://persistence/short_drives.gd")
var checks := 0
var failures := 0

func _initialize() -> void: call_deferred("run")

func check(value: bool, label: String) -> void:
	checks += 1
	print("ok    " if value else "FAIL  ", label)
	if not value: failures += 1

func frames(count: int = 3) -> void:
	for i in count: await process_frame

func tap(button: int) -> void:
	for pressed in [true, false]:
		var event := InputEventJoypadButton.new()
		event.device = 13; event.button_index = button; event.pressed = pressed
		root.push_input(event)
		await frames()

func run() -> void:
	var folder := ProjectSettings.globalize_path("user://logbook")
	if DirAccess.dir_exists_absolute(folder):
		for name in DirAccess.get_files_at(folder): DirAccess.remove_absolute(folder.path_join(name))
	change_scene_to_file("res://game/launch.tscn"); await frames(8)
	var home = current_scene.home
	home.buttons.drives.grab_focus()
	await tap(JOY_BUTTON_A)
	check(home.drives_open(), "A on Home opens the short drives")
	while home.drives.busy(): await process_frame
	await frames()
	var page = home.drives
	check(page.list.size() >= 30, "%d drives listed" % page.list.size())
	await tap(JOY_BUTTON_RIGHT_SHOULDER)
	check(page.kind == page.kinds()[1], "RB turns to the next kind: " + page.kind)
	await tap(JOY_BUTTON_LEFT_SHOULDER)
	var before := str(root.gui_get_focus_owner().get_meta("id", ""))
	await tap(JOY_BUTTON_DPAD_DOWN)
	check(str(root.gui_get_focus_owner().get_meta("id", "")) != before, "down goes to the next drive")
	var id := ""
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--drive="): id = argument.trim_prefix("--drive=")
	if id.is_empty():
		var shortest: Dictionary = page.list[0]
		for d: Dictionary in page.list:
			if d.minutes < shortest.minutes: shortest = d
		id = shortest.id
	page._chosen = id; page.focus_chosen(); await frames()
	var began := Time.get_ticks_msec()
	await tap(JOY_BUTTON_A)
	check(page.starting.get("id", "") == id and page.busy(), "A starts it: " + id)
	var drive: Dictionary = page.starting
	while current_scene == null or not "train" in current_scene or current_scene.get("time_skip") == null: await process_frame
	var game = current_scene
	print("      %.0f s to the journey" % ((Time.get_ticks_msec() - began) * .001))
	game.set_physics_process(false) # the check steps the railway itself
	for sound in game.train_audio.values(): sound.set_process(false)
	var book = game.journey_tools.book
	check(game.train.id == drive.service and not game.train.automatic and absf(game.world.clock_seconds() - drive.clock) < 1.0, "%s in the player's hands at %s" % [game.train.id, game.world.clock_text()])
	check(book.drive != null and not root.has_meta(Drives.KEY) and not has_meta(Drives.KEY), "the journey knows its drive")
	var waited := Time.get_ticks_msec()
	while game.hud.modal != "journey_report" and Time.get_ticks_msec() - waited < 240000: await process_frame
	check(game.hud.modal == "journey_report" and book.page.visible, "what is asked is on the screen first")
	game.controller._adopt(13); game.controller.window_focus(true); game.controller._set_mode(true)
	book.action("report:resume"); await frames()
	check(not game.paused and game.hud.modal == "", "and away")
	await frames(20)
	var cards: Array = game.hud.get_children().filter(func(c): return c.get_script() == load("res://game/drive_card.gd"))
	waited = Time.get_ticks_msec() # (it looks four times a second, and twenty frames can be less here)
	while not cards.is_empty() and not cards[0].visible and Time.get_ticks_msec() - waited < 2000: await process_frame
	check(cards.size() == 1 and cards[0].visible, "the card: " + (cards[0]._goal.text + ", " + cards[0]._left.text if not cards.is_empty() else "none"))
	# With the real brake and the protection as the player finds them; the driver acknowledges the warnings.
	game.journey_tools.cab.equipment.level = "standard"; game.world.cab = game.journey_tools.cab.equipment
	if not drive.disruption.is_empty(): check(game.world.disruptions != null and game.world.disruptions.runs.size() == 1, "the trouble is on its railway: " + str(drive.disruption.title))
	var hand: RefCounted = preload("res://tests/journey_drive.gd").Hand.new(game.world, game.train)
	game.world.dispatcher().predictive.asynchronous = false
	var steps := 0
	while not book.drive.ended and game.world.clock_seconds() < drive.arrives + 1500.0:
		hand.drive(.2); game.world.step(.2); book.look(); steps += 1
		if steps % 600 == 0: await process_frame
	await frames(6)
	check(book.drive.ended and book.latest.report.has("drive"), "it ends at %s" % game.world.clock_text())
	if book.latest.has("report"):
		print("      ", book.latest.report.drive.headline)
		for goal in book.latest.report.drive.goals: print("      ", goal)
		print("      ", book.latest.report.drive.happened)
		check(book.latest.report.drive.goals.all(func(g): return g.met), "every goal is met")
	check(game.hud.modal == "journey_report" and game.paused, "the report opens by itself")
	var first := root.gui_get_focus_owner()
	check(first != null and first.get_meta("action", "") == "drive:next", "the next drive is its first choice: " + (first.text if first != null else "nothing"))
	var next: Dictionary = book._next_drive()
	if first != null: first.pressed.emit()
	waited = Time.get_ticks_msec()
	while (current_scene == null or not "home" in current_scene) and Time.get_ticks_msec() - waited < 180000: await process_frame
	await frames(12)
	page = current_scene.home.drives if current_scene != null and "home" in current_scene else null
	waited = Time.get_ticks_msec()
	while page != null and page.starting.is_empty() and Time.get_ticks_msec() - waited < 30000: await process_frame
	check(page != null and page.starting.get("id", "") == next.id, "one press, and the next is loading: " + str(next.id))
	if page != null:
		page.back()
		while page.busy(): await process_frame
		await frames()
		check(page.visible and not page._busy.visible, "B gives it up, back at the list")
		var results: Dictionary = page.results
		check(results.get(Drives.key(drive), {}).get("tries", 0) == 1, "the list knows the result")
	print("Short drive checks: %d, failures: %d" % [checks, failures])
	quit(1 if failures > 0 else 0)
