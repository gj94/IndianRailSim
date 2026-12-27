extends SceneTree
## The journey report and logbook in the real game scene (docs/journey-report.md): a service
## of the southern corridor driven by hand, saved and loaded on the way, skipped forward once
## and driven to its last call; the pages by controller and keyboard. Headless:
##   $env:APPDATA=<a scratch folder>
##   <godot> --headless --path . --script res://tools/check_journey_report.gd
## It writes saves and a logbook: never run it on the player's own user folder.
const Pack := preload("res://sim/service_pack.gd")
const Logbook := preload("res://persistence/logbook.gd")
var game
var book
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

func focused() -> String:
	var owner := root.gui_get_focus_owner()
	return str(owner.get_meta("action", "")) if owner != null else ""

func bind_game() -> void:
	game = current_scene
	game.set_physics_process(false) # the check steps the railway itself
	for sound in game.train_audio.values(): sound.set_process(false)
	game.controller._adopt(13); game.controller.window_focus(true); game.controller._set_mode(true)
	book = game.journey_tools.book
	game.journey_tools.cab.equipment.level = "beginner" # nobody here acknowledges warnings

## The railway for `seconds`, or until `done`; the player's train through its handle.
func drive(seconds: float, done: Callable = func(): return false) -> void:
	game._set_paused(false); game.hud.show_modal("")
	var t: Train = game.train
	t.automatic = false; game.world.dispatcher().manual_service = t.id
	for i in roundi(seconds * 10):
		if done.call(): return
		var tt = t.timetable
		if tt != null and not t.service_complete:
			if tt.at_stop:
				var ahead: Dictionary = game.world.next_signal(t)
				var go: bool = game.world.clock_seconds() > tt.release_time() + 1.0 and (ahead.is_empty() or not game.world.is_red(ahead.id))
				t.controller = 1.0 if go else -1.0
			else: game.world._drive_automatic(t, .1)
		game.world.step(.1)
		book.look()
		if i % 600 == 0: await process_frame

func run() -> void:
	var folder := ProjectSettings.globalize_path("user://logbook")
	if DirAccess.dir_exists_absolute(folder):
		for name in DirAccess.get_files_at(folder): DirAccess.remove_absolute(folder.path_join(name))
	change_scene_to_file("res://game/main.tscn")
	await frames(6)
	bind_game()
	check(book != null and book.records.has("T1"), "the player's train is on record from the start")
	await drive(400, func(): return game.train.timetable.actual_departures[0] >= 0 and game.train.speed > 5.0)
	check(book.records.T1.data.time.driven > 5.0 and book.records.T1.data.time.auto == 0.0, "driven time is counted")

	# The report so far, from the pause menu, by controller.
	game._ui_action("pause"); await frames()
	game.hud.focus_action("report:open"); await frames()
	check(focused() == "report:open", "the pause menu has the report")
	await tap(JOY_BUTTON_A)
	check(game.hud.modal == "journey_report" and book.page.visible and not game.hud._dialog.visible, "the report opens")
	check(focused() == "report:resume", "its first choice has the focus: " + focused())
	await tap(JOY_BUTTON_DPAD_DOWN)
	game.controller._process(.02)
	await tap(JOY_BUTTON_B)
	check(game.hud.modal == "pause" and not book.page.visible, "B returns to the pause menu")
	game.hud.focus_action("report:logbook"); await frames(); await tap(JOY_BUTTON_A)
	check(book.page.visible and focused() == "page:back", "an empty logbook opens")
	await press(KEY_ESCAPE)
	check(game.hud.modal == "pause" and not book.page.visible, "Esc returns to the pause menu")

	# Saved and loaded on the way.
	var before: Dictionary = book.records.T1.data.duplicate(true)
	check(game.save_load.save("1").ok, "saved")
	await drive(60)
	var read: Dictionary = game.save_load.store.read_slot("1")
	var restored: Dictionary = preload("res://sim/world_snapshot.gd").restore(read.data.checkpoint)
	check(restored.ok and game.save_load.validate_session(restored).is_empty(), "the save is valid")
	set_meta("resume_session", restored)
	reload_current_scene(); await frames(6)
	bind_game()
	check(book.records.has("T1") and book.records.T1.data.uid == before.uid and absf(book.records.T1.data.time.driven - before.time.driven) < .5, "the record goes on after a load")

	# A save made before journeys were recorded.
	var old := restored.duplicate(); old = preload("res://sim/world_snapshot.gd").restore(read.data.checkpoint)
	old.session.erase("journey_records")
	set_meta("resume_session", old)
	reload_current_scene(); await frames(6)
	bind_game()
	check(book.records.has("T1") and book.records.T1.data.start_note == "old_save", "an old save loads and its record says so")
	set_meta("resume_session", preload("res://sim/world_snapshot.gd").restore(read.data.checkpoint))
	reload_current_scene(); await frames(6)
	bind_game()

	# Skipped to the next stop.
	game._set_paused(false)
	game.time_skip.start(-1, game.train.timetable.index)
	while game.time_skip.running(): await process_frame
	await frames()
	check(book.records.T1.data.time.skipped > 10.0, "the skip is counted as skipped")
	check(book.records.T1.data.calls[book.records.T1.data.index].by == "skipped", "the call reached in it too")

	# To the end.
	await drive(7200, func(): return not book.records.has("T1"))
	check(game.train.service_complete and not book.records.has("T1"), "the journey ended and its record closed")
	await frames(4)
	check(game.hud.modal == "journey_report" and book.page.visible and game.paused, "the report opens by itself")
	var report: Dictionary = book.latest.get("report", {})
	check(str(report.get("end", {}).get("kind", "")) == "terminus" and report.assessment.judged, "a judged report of a finished journey")
	print("REPORT ", report.assessment.headline, " | ", report.assessment.summary)
	for area in report.assessment.areas: print("  ", area.title, ": ", area.grade, " | ", area.line, " | ", area.detail)
	check(Logbook.new().entries().rows.size() == 1, "it is in the logbook")
	game.hud.focus_first(); await frames()
	await tap(JOY_BUTTON_DPAD_DOWN); await frames()
	book.page.focus_first("report:logbook"); await frames(); await tap(JOY_BUTTON_A)
	check(focused().begins_with("page:entry:"), "the logbook's newest journey has the focus: " + focused())
	await tap(JOY_BUTTON_A)
	check(focused() == "page:back", "its report opens: " + focused())
	await tap(JOY_BUTTON_B)
	check(focused().begins_with("page:entry:"), "B returns to the same row: " + focused())
	await tap(JOY_BUTTON_B)
	check(game.hud.modal == "pause" and not book.page.visible, "and then to the pause menu")

	# A save after the end files nothing again, and still shows the report.
	check(game.save_load.save("2").ok, "saved after the end")
	set_meta("resume_session", preload("res://sim/world_snapshot.gd").restore(game.save_load.store.read_slot("2").data.checkpoint))
	reload_current_scene(); await frames(6)
	bind_game()
	check(not book.records.has("T1") and str(book.latest.get("report", {}).get("uid", "")) == before.uid, "loading it brings back the report, not a new record")
	check(Logbook.new().entries().rows.size() == 1, "still one journey in the logbook")
	print("Journey report checks: %d, failures: %d" % [checks, failures])
	quit(1 if failures > 0 else 0)
