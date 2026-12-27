extends SceneTree
## What goes wrong, in the real game scene (docs/disruptions/screens.md): a service of the southern
## corridor driven by hand, first with nothing chosen, then with a signal that fails ahead of it: shown,
## answered by key, looked at on the desk, saved and loaded in the middle, over, and in the journey
## report. Then the same service with chaos (docs/chaos-screens.md). Headless:
##   $env:APPDATA=<a scratch folder>
##   <godot> --headless --path . --script res://tools/check_disruption_screens.gd [-- --only=chaos]
## It writes saves, a logbook and settings: never run it on the player's own user folder.
const Pack := preload("res://sim/service_pack.gd")
const Choice := preload("res://game/disruption_choice.gd")
const Facts := preload("res://game/disruption_facts.gd")
const Chaos := preload("res://game/disruption_chaos.gd")
var game
var screens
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

func press(code: int) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code; event.physical_keycode = code; event.pressed = pressed
		root.push_input(event)
		await frames()

func tap(button: int) -> void:
	for pressed in [true, false]:
		var event := InputEventJoypadButton.new()
		event.device = 13; event.button_index = button; event.pressed = pressed
		game.controller._input(event)
		await frames()

func focused() -> String:
	var owner := root.gui_get_focus_owner()
	return str(owner.get_meta("action", "")) if owner != null else ""

func bind_game() -> void:
	game = current_scene
	game.set_physics_process(false) # the check steps the railway itself
	for sound in game.train_audio.values(): sound.set_process(false)
	screens = game.journey_tools.trouble

## The railway for `seconds`, or until `done`; the player's train through its handle.
func drive(seconds: float, done: Callable = func(): return false) -> bool:
	game._set_paused(false); game.hud.show_modal("")
	var t: Train = game.train
	t.automatic = false; game.world.dispatcher().manual_service = t.id
	for i in roundi(seconds * 10):
		if done.call(): return true
		game.journey_tools.cab.equipment.acknowledge(t)
		var tt = t.timetable
		if tt != null and not t.service_complete:
			if tt.at_stop:
				var ahead: Dictionary = game.world.next_signal(t)
				var go: bool = game.world.clock_seconds() > tt.release_time() + 1.0 and (ahead.is_empty() or not game.world.is_red(ahead.id))
				t.controller = 1.0 if go else -1.0
			else: game.world._drive_automatic(t, .1)
		game.world.step(.1)
		game.journey_tools.book.look()
		if i % 10 == 0: screens.refresh()
		if i % 600 == 0: await process_frame
	return false

func said() -> String:
	return "" if screens.card == null or not screens.card.visible else " | ".join(screens.card.find_children("*", "Label", true, false).map(func(l): return l.text))

func run() -> void:
	if "--only=chaos" not in OS.get_cmdline_user_args(): await everyday()
	await chaos()
	print("Disruption screens checks: %d, failures: %d" % [checks, failures])
	Choice.remember("none")
	quit(1 if failures > 0 else 0)

## Everything the player can read on the driver's screen now, in small letters.
func on_screen() -> String:
	return " | ".join(game.hud.find_children("*", "Label", true, false).filter(func(l): return l.is_visible_in_tree()).map(func(l): return l.text)).to_lower()

func settings_page() -> void:
	game._ui_action("pause") if game.hud.modal != "pause" else null; await frames()
	game.hud.focus_action("trouble:open"); await frames()

func chaos() -> void:
	# As the start page hands it on. What is chosen under "Things that go wrong" rests.
	Choice.remember("few")
	set_meta(Chaos.META, "full"); set_meta(Chaos.NOW, "works@2500")
	change_scene_to_file("res://game/main.tscn"); await frames(8); bind_game()
	var w: RailWorld = game.world
	check(w.disruptions != null and w.disruptions.mode == "chaos" and Chaos.level_of(w) == "full" and w.disruptions.chaos.service == "T1", "the level chosen with the service is the journey's")
	check(not has_meta(Chaos.META) and not has_meta(Chaos.NOW) and Choice.chosen() == "few", "handed on once, the other choice untouched")
	if w.disruptions == null or w.disruptions.chaos == null: return
	var events: Array = w.disruptions.chaos.account().events
	check(events.size() == 1 and events[0].kind == "chaos_works", "one is put ahead at once: %s" % [events])
	if events.is_empty(): return
	var number: int = events[0].run

	# The pause menu: it can only be ended, and that is not the first button.
	await settings_page()
	var entry := root.gui_get_focus_owner()
	check(entry is Button and "Chaos: Full, for this journey" in entry.text, "the pause menu says so: " + (entry.text if entry is Button else "nothing"))
	await press(KEY_ENTER)
	check(game.hud.modal == "saved_games" and focused() == "pad_return:trouble", "leaving it comes first: " + focused())
	await press(KEY_ENTER)
	check(game.hud.modal == "pause" and w.disruptions.chaos != null, "back, and nothing ended: " + game.hud.modal)

	# On the way to it.
	check(await drive(1500, func(): return not screens.on_the_line().is_empty()), "the mark on the line ahead")
	screens.refresh(); await frames(2)
	print("AHEAD    ", said(), "  MARK ", screens.on_the_line())
	check(not on_screen().contains("chaos"), "nothing in the cab says chaos: " + on_screen())
	if await drive(1500, func(): return game.train.speed < .1 and "T1" in w.disruptions.chaos.holds(number)):
		await drive(3); await frames(2)
		print("STANDS   ", said())
		var rows := Facts.desk(w).filter(func(r): return r.run == number)
		check(rows.size() == 1 and "T1" in rows[0].holds, "the desk names whom it holds")
		await press(KEY_D); await frames(4); screens.refresh(); await frames(2)
		print("DESK     ", " | ".join(screens.board.find_children("*", "Label", true, false).map(func(l): return l.text)))
		await press(KEY_ESCAPE)
		print("PLATFORM ", Facts.platform(w, ["T1"]))
	else: check(false, "the train is held: " + said())

	# A save keeps its own, whatever was handed on.
	check(game.save_load.save("1").ok, "saved")
	var restored: Dictionary = preload("res://sim/world_snapshot.gd").restore(game.save_load.store.read_slot("1").data.checkpoint)
	check(restored.ok, "the save is valid: " + str(restored.get("reason", "")))
	set_meta("resume_session", restored); set_meta(Chaos.META, "light")
	reload_current_scene(); await frames(8); bind_game(); w = game.world
	check(Chaos.level_of(w) == "full" and not has_meta(Chaos.META), "loaded with its own level")

	# Under it, past it, and the horn.
	check(await drive(2400, func(): return screens.rows.any(func(r): return r.run == number and r.kmh > 0 and r.metres > 0.0 and r.where_to == "more") or w.disruptions.run(number) == null), "it goes on")
	screens.refresh(); print("UNDER IT ", said())
	screens.whistled()
	check(await drive(2400, func(): return w.disruptions.run(number) == null), "it is over")
	await drive(9000, func(): return not game.journey_tools.book.records.has("T1"))
	await frames(4)
	var report: Dictionary = game.journey_tools.book.latest.get("report", {})
	check(game.hud.modal == "journey_report" and report.get("chaos", {}).get("level", "") == "full", "the report has it: %s" % [report.get("chaos", {})])
	var account := preload("res://game/disruption_account.gd")
	if report.has("chaos"):
		print("REPORT   ", report.assessment.headline, " | ", account.chaos_words(report.chaos))
		for row: Dictionary in report.get("troubles", []): print("         ", account.words(row), "  ", row.get("handled", {}))
		print("         lost: ", report.lost, "  ", report.assessment.areas[0])
		check(report.troubles.any(func(r): return int(r.run) == number and r.has("handled")), "how he handled it")
		check(report.assessment.areas.all(func(a): return a.grade != "poor") and report.assessment.areas[0].grade == "good", "not charged for the delay")

	# Ended by hand; and the level goes with a restart.
	set_meta(Chaos.META, "steady"); set_meta(Chaos.NOW, "works@2500")
	change_scene_to_file("res://game/main.tscn"); await frames(8); bind_game()
	await drive(5)
	await settings_page(); await press(KEY_ENTER)
	game.hud.focus_action("trouble:end"); await frames(); await press(KEY_ENTER)
	check(game.world.disruptions == null and game.hud.modal == "saved_games", "ended at once")
	check(focused().begins_with("trouble:choose:"), "and the ordinary page is back: " + focused())
	check(game.journey_tools.book.records.T1.data.get("chaos", {}).has("stopped"), "the report will know")
	await press(KEY_ESCAPE)
	set_meta(Chaos.META, "steady")
	change_scene_to_file("res://game/main.tscn"); await frames(8); bind_game()
	check(Chaos.level_of(game.world) == "steady", "steady")

func everyday() -> void:
	# Nothing chosen: nothing there.
	Choice.remember("none")
	change_scene_to_file("res://game/main.tscn"); await frames(8)
	bind_game()
	check(game.world.disruptions == null and not screens.is_processing() and not screens.is_processing_unhandled_key_input() and screens.card == null and screens.board == null, "nothing chosen: nothing made, nothing runs")
	await press(KEY_Y)
	check(screens.card == null and game.hud.modal == "pause" or game.hud.modal == "", "Y does nothing then")

	# Chosen for the next journey, it is there; and a page in the pause menu changes it.
	Choice.remember("few")
	reload_current_scene(); await frames(8); bind_game()
	check(game.world.disruptions != null and game.world.disruptions.mode == "few" and screens.is_processing(), "a new journey takes what was chosen")
	game._ui_action("pause") if game.hud.modal != "pause" else null; await frames()
	game.hud.focus_action("trouble:open"); await frames()
	check(focused() == "trouble:open", "the pause menu has it: " + focused())
	await press(KEY_ENTER)
	check(game.hud.modal == "saved_games" and focused() == "trouble:choose:none", "its page opens on the first choice: " + focused())
	await press(KEY_ENTER)
	check(game.world.disruptions == null and not screens.is_processing() and Choice.chosen() == "none", "None ends it at once and is remembered")
	await press(KEY_ESCAPE)
	check(game.hud.modal == "pause", "Esc goes back to the pause menu: " + game.hud.modal)

	# A signal fails ahead of the player's train.
	await drive(400, func(): return game.train.timetable.actual_departures[0] >= 0 and game.train.speed > 5.0)
	# One of a station: there the driver asks for leave to pass it (at an automatic one he goes on by himself).
	var made: Dictionary
	for seed_ in 30:
		made = preload("res://disruptions/control.gd").choose(game.world, {mode = "one", kind = "signal_failed", train = "T1", minutes = 20, seed = seed_})
		if made.ok and not game.world.is_automatic(made.run.place.signal_id): break
	check(made.ok, "a signal fails: " + str(made.reason)); screens.wake()
	var sid: String = made.run.place.signal_id
	check(await drive(900, func(): return said().contains("Stop before signal")), "the card comes up")
	print("AHEAD    ", said())
	check(await drive(900, func(): return said().contains("Ask control")), "standing there, it can ask")
	print("STANDS   ", said())

	# Looked at on the desk, by key and by controller.
	await press(KEY_D); await frames(4); screens.refresh(); await frames(2)
	check(game.dispatcher._root.visible and screens.board != null and game.dispatcher._tabs.get_current_tab_control() == screens.board, "the desk opens on what is wrong")
	print("DESK     ", " | ".join(screens.board.find_children("*", "Label", true, false).map(func(l): return l.text)))
	check(screens.board.buttons().size() >= 3 and screens.marks.rows.size() == 1 and screens.marks.rows[0].signals == [sid] and "T1" in screens.marks.rows[0].holds, "yes, no, and the place marked")
	check(not said().contains("Ask"), "the card is not over the desk")
	game.controller._adopt(13); game.controller.window_focus(true); game.controller._set_mode(true); await frames(2)
	await tap(JOY_BUTTON_LEFT_SHOULDER)
	check(focused().begins_with("yes:"), "LB goes to the answers: " + focused())
	await tap(JOY_BUTTON_B)
	check(not game.dispatcher._root.visible, "B closes the desk")

	# Saved while it waits, and loaded.
	check(game.save_load.save("1").ok, "saved")
	var restored: Dictionary = preload("res://sim/world_snapshot.gd").restore(game.save_load.store.read_slot("1").data.checkpoint)
	check(restored.ok, "the save is valid: " + str(restored.get("reason", "")))
	set_meta("resume_session", restored)
	reload_current_scene(); await frames(8); bind_game()
	check(game.world.disruptions != null and screens.is_processing(), "it goes on after a load")
	game._set_paused(false); game.hud.show_modal(""); game.train.automatic = false; screens.refresh(); await frames(2)
	check(said().contains("Ask control"), "the card is back: " + said())

	# Answered by key.
	await press(KEY_Y)
	var asked: Array = game.world.disruptions.authority.requests.filter(func(r): return r.train == "T1")
	check(asked.size() == 1 and asked[0].answer == "given" and asked[0].by == "player", "Y asked control, and leave came")
	print("ASKED    ", said())
	check(await drive(600, func(): return game.world.disruptions.caution.has("T1") and game.train.speed > 2.0), "the train goes on")
	screens.refresh()
	print("PAST IT  ", said())
	check(said().contains("15 km/h"), "with the speed to keep to")
	await press(KEY_Y)
	check(not said().contains("Now") and said().contains("15 km/h"), "Y folds the card: " + said())
	game.controller._adopt(13); game.controller.window_focus(true); game.controller._set_mode(true); await frames(4)
	screens.refresh()
	await tap(JOY_BUTTON_A)
	check(said().contains("Now"), "A on the controller opens it again: " + said())
	game.controller._set_mode(false)
	check(await drive(900, func(): return not game.world.disruptions.caution.has("T1")), "the caution ends")
	check(await drive(1800, func(): return game.world.disruptions.runs.is_empty()), "the failure ends")
	print("AFTER    ", said())

	# The report.
	await drive(7200, func(): return not game.journey_tools.book.records.has("T1"))
	await frames(4)
	var report: Dictionary = game.journey_tools.book.latest.get("report", {})
	check(game.hud.modal == "journey_report" and report.get("troubles", []).size() == 1, "the journey ends and its report has it")
	if report.get("troubles", []).size() == 1:
		print("REPORT   ", report.assessment.headline, " | ", preload("res://game/disruption_account.gd").words(report.troubles[0]))
		print("         lost: ", report.lost, "  ", report.assessment.areas[0])
		check(" ".join(report.troubles[0].did).contains("You asked control"), "with what the player did")
		check(report.assessment.areas[0].grade == "good" and report.assessment.areas[3].grade == "good", "and nothing of it counted against him")
		var page = game.journey_tools.book.page
		check(page.find_children("*", "Label", true, false).any(func(l): return l.text == "WHAT WENT WRONG"), "the page shows it")
