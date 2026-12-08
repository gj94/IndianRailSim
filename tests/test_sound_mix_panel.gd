extends RefCounted
## The sound mixer's screen (game/sound_mix_panel.gd, docs/sound-mixer.md): every sound is
## in a group, a level changes on its own row, a held direction runs, the mix is saved and
## old saved mixes load, and the live preview hands the train to the AI and keeps it running.
const Prefs := preload("res://game/audio_preferences.gd")
const Mix := preload("res://game/audio_menu.gd")
const Screen := preload("res://game/sound_mix_panel.gd")
const PATH := "user://test-sound-mix-panel.cfg"

class FakeHud extends RefCounted:
	var sound_mix
	var modal := ""
	var toasts := []
	func show_modal(kind: String) -> void: modal = kind
	func sound_mix_live(on: bool) -> void: sound_mix.live = on
	func toast(text: String, _critical: bool = false) -> void: toasts.append(text)
class FakeController extends RefCounted:
	var backs := []
	func remember_overlay_entry(_page: String) -> void: pass
	func menu_back(page: String = "") -> void: backs.append(page)
class FakeDispatcher extends RefCounted:
	func set_open(_value: bool) -> void: pass
class FakeTrain extends RefCounted:
	var automatic := false
class FakeGame extends RefCounted:
	var hud := FakeHud.new()
	var controller := FakeController.new()
	var dispatcher := FakeDispatcher.new()
	var train := FakeTrain.new()
	var player_tied := true
	var paused := true
	var audio_options
	var train_audio := {}
	func _set_paused(value: bool) -> void: paused = value

func _screen(path: String = PATH):
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var panel = Screen.new()
	panel.setup(Prefs.new(path))
	return panel

func _done(panel, path: String = PATH) -> void:
	panel.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	Mix.live_wanted = false
	Prefs.new()

func test_every_sound_is_in_exactly_one_group():
	var seen := {}
	for index in Mix.GROUPS.size():
		for key in Mix.group_keys(index):
			if seen.has(key): return key + " is in two groups"
			seen[key] = true
	var prefs := Prefs.new("user://test-nonexistent-audio.cfg")
	for key in prefs.levels:
		if not seen.has(key): return key + " has a level and no row"
	for key in seen:
		if not prefs.levels.has(key): return key + " has a row and no level"
		if not Mix.NAMES.has(key) or not Mix.DETAILS.has(key): return key + " is not named and explained"
	Prefs.new()
	return true

func test_a_level_changes_on_its_own_row_in_few_presses():
	var panel = _screen()
	# Frogs & crickets to -6 dB: three groups along, down to the row, six steps left.
	var presses := 0
	for i in 3: panel.pad_button(JOY_BUTTON_RIGHT_SHOULDER); presses += 1
	if Mix.GROUPS[panel.group].id != "weather": _done(panel); return "RB three times is the weather group"
	if panel.current().key != "rain": _done(panel); return "A group opens on its first sound"
	while panel.current().get("key", "") != "night":
		panel.move(1); presses += 1
		if presses > 40: _done(panel); return "Frogs & crickets cannot be reached"
	for i in 6: panel.adjust(-1); presses += 1
	var ok: bool = panel.prefs.levels.night == -6.0 and presses <= 15
	if ok: ok = AudioServer.get_bus_volume_db(AudioServer.get_bus_index("WeatherNight")) == -6.0
	_done(panel)
	return ok if ok else "Frogs & crickets -6 dB took %d presses" % presses

func test_a_held_direction_runs_faster_and_stops_at_the_limits():
	var panel = _screen()
	panel.show_group(1)
	var key: String = panel.current().key
	# One press is one decibel.
	panel.hold(Vector2i.LEFT, 1.0 / 60.0)
	panel.hold(Vector2i.ZERO, 1.0 / 60.0)
	if panel.prefs.levels[key] != -1.0: _done(panel); return "One press is one decibel, got %s" % panel.prefs.levels[key]
	# Half a second held is a few steps; three seconds reaches the quiet end.
	for i in 30: panel.hold(Vector2i.LEFT, 1.0 / 60.0)
	var early: float = panel.prefs.levels[key]
	for i in 180: panel.hold(Vector2i.LEFT, 1.0 / 60.0)
	panel.hold(Vector2i.ZERO, 1.0 / 60.0)
	var ok: bool = early <= -2.0 and early >= -5.0 and panel.prefs.levels[key] == Mix.MIN_DB
	for i in 600: panel.hold(Vector2i.RIGHT, 1.0 / 60.0)
	ok = ok and panel.prefs.levels[key] == Mix.MAX_DB
	if Mix.repeat_interval(2.0) >= Mix.repeat_interval(.4): ok = false
	_done(panel)
	return ok if ok else "Held level: %s after half a second" % early

func test_up_and_down_walk_the_rows_and_layers_open_under_their_sound():
	var panel = _screen()
	panel.show_group(3)
	var closed: int = panel._rows.size()
	panel.pad_button(JOY_BUTTON_A)
	if panel._rows.size() != closed + 4: _done(panel); return "A opens the four rain layers"
	panel.hold(Vector2i.DOWN, 1.0 / 60.0); panel.hold(Vector2i.ZERO, 1.0 / 60.0)
	if panel.current().key != "rain_hiss" or not panel.current().indent or panel.current().name != "Hiss": _done(panel); return "The layers stand indented under Rain"
	panel.adjust(-1); panel.adjust(-1)
	panel.move(-1); panel.pad_button(JOY_BUTTON_A)
	var ok: bool = panel._rows.size() == closed and panel.prefs.levels.rain_hiss == -2.0 and panel.prefs.levels.rain == 0.0
	# The list goes round.
	panel.row = 0; panel.move(-1)
	ok = ok and panel.row == panel._rows.size() - 1
	_done(panel)
	return ok

func test_mute_standard_and_the_row_that_moves_a_group():
	var panel = _screen()
	panel.show_group(2)
	panel.adjust(-4)
	var key: String = panel.current().key
	panel.pad_button(JOY_BUTTON_X)
	if not panel.prefs.muted[key] or panel.prefs.levels[key] != -4.0: _done(panel); return "X mutes and keeps the level"
	if not AudioServer.is_bus_mute(AudioServer.get_bus_index(Prefs.LAYERS[key])): _done(panel); return "A mute is heard at once"
	panel.pad_button(JOY_BUTTON_Y)
	if panel.prefs.muted[key] or panel.prefs.levels[key] != 0.0: _done(panel); return "Y is the standard level, unmuted"
	panel.adjust(-4)
	panel.row = 0
	if panel.current().type != "all": _done(panel); return "A group's first row moves it together"
	panel.adjust(-1); panel.adjust(-1)
	var ok: bool = panel.prefs.levels[key] == -6.0 and panel.prefs.levels.flats == -2.0 and panel.prefs.levels.traction == 0.0
	panel.mute()
	ok = ok and Mix.group_keys(2).all(func(k): return panel.prefs.muted[k]) and not panel.prefs.muted.traction
	panel.mute()
	ok = ok and not Mix.group_keys(2).any(func(k): return panel.prefs.muted[k])
	panel.reset()
	ok = ok and Mix.group_keys(2).all(func(k): return panel.prefs.levels[k] == 0.0)
	# B is not the mixer's: its owner goes back.
	ok = ok and not panel.pad_button(JOY_BUTTON_B)
	_done(panel)
	return ok

func test_switches_do_not_flicker_and_a_preset_resets_the_mix():
	var panel = _screen()
	panel.show_group(0)
	panel.adjust(-3)
	while panel.current().get("key", "") != "own_auto_horn": panel.move(1)
	for i in 120: panel.hold(Vector2i.LEFT, 1.0 / 60.0)
	if panel.prefs.own_auto_horn: _done(panel); return "Left is off, however long it is held"
	panel.hold(Vector2i.ZERO, .1); panel.hold(Vector2i.RIGHT, .1)
	if not panel.prefs.own_auto_horn: _done(panel); return "Right is on"
	while panel.current().get("key", "") != "quiet" or panel.current().type != "preset": panel.move(1)
	panel.activate()
	var ok: bool = panel.prefs.quiet and panel.prefs.levels.master == 0.0 and panel.prefs.levels.wind == -4.0 and Mix.preset_id(panel.prefs) == "quiet"
	_done(panel)
	return ok

func test_the_mix_is_saved_and_a_mix_saved_before_this_screen_still_loads():
	# A file as the game wrote it before the detail and weather sounds existed.
	var path := "user://test-sound-mix-old.cfg"
	var old := ConfigFile.new()
	old.set_value("levels", "traction", -8.0); old.set_value("levels", "wind", -4.0); old.set_value("levels", "ambience", -10.0)
	old.set_value("muted", "squeal", true); old.set_value("mix", "headphones", true)
	old.save(path)
	var panel = Screen.new()
	panel.setup(Prefs.new(path))
	var prefs = panel.prefs
	if prefs.levels.traction != -8.0 or prefs.levels.wind != -4.0 or prefs.levels.brake_air != -10.0 or not prefs.muted.squeal or not prefs.headphones or prefs.levels.night != 0.0:
		_done(panel, path); return "An old saved mix loads as it was"
	panel.show_group(1)
	if panel.current().key != "traction": _done(panel, path); return "Train opens on traction"
	panel.adjust(1); panel.adjust(1)
	# Not written at every step of a held level: once the hand is off it.
	if Prefs.new(path).levels.traction != -8.0: _done(panel, path); return "A change is not written at every step"
	panel._process(.3)
	if Prefs.new(path).levels.traction != -8.0: _done(panel, path); return "A change waits half a second"
	panel._process(.3)
	var loaded := Prefs.new(path)
	var ok: bool = loaded.levels.traction == -6.0 and loaded.levels.wind == -4.0 and loaded.muted.squeal and loaded.headphones
	# Leaving the screen writes what is pending.
	panel.show_group(3); panel.mute(); panel.adjust(-5)
	panel.flush()
	loaded = Prefs.new(path)
	ok = ok and loaded.muted.rain and loaded.levels.rain == -5.0 and loaded.levels.traction == -6.0
	_done(panel, path)
	return ok

func test_the_live_preview_runs_the_journey_under_the_ai_in_a_corner():
	var game := FakeGame.new()
	var panel = Screen.new()
	game.hud.sound_mix = panel
	game.audio_options = Prefs.new(PATH)
	Mix.live_wanted = false
	Mix.show(game)
	if game.hud.modal != "sound_mix" or not game.paused or panel.live or game.train.automatic: _done(panel); return "The mixer opens full over a paused journey"
	if not panel._rows.any(func(item): return item.type == "level"): _done(panel); return "The mixer opens with its rows"
	panel.pad_button(JOY_BUTTON_BACK)
	if game.paused or not panel.live or not game.train.automatic: _done(panel); return "View starts the live preview: running, the AI driving"
	if Screen.LIVE_SIZE.x * Screen.LIVE_SIZE.y > 1600 * 900 * .13: _done(panel); return "The live preview is a small part of the screen"
	# Leaving it returns to the running journey and says who is driving.
	Mix.back(game)
	if game.hud.modal != "" or game.paused or game.hud.toasts.size() != 1 or not game.controller.backs.is_empty(): _done(panel); return "B leaves the live preview for the running journey"
	# It opens the same way next time; View again is the full mixer over a paused journey.
	Mix.show(game)
	if not panel.live or game.paused or game.hud.toasts.size() != 1: _done(panel); return "The mixer opens as it was last used"
	panel.pad_button(JOY_BUTTON_BACK)
	if panel.live or not game.paused: _done(panel); return "View again is the full mixer, paused"
	Mix.back(game)
	var ok: bool = game.controller.backs == ["audio"]
	# On no train there is nothing to hand over.
	game.player_tied = false; game.train.automatic = false
	Mix.set_live(game, true)
	ok = ok and not game.train.automatic and not game.paused
	_done(panel)
	return ok
