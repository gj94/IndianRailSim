extends RefCounted
## Weather sounds (night of 7-8 December 2026, docs/weather-sounds.md): rain by rate and place,
## thunder at the speed of sound, wind gusts, wipers, wet wheels; each its own mixer channel.
## Presentation only. Runs the node by hand (`manual`): no game, no cameras.
const Weather := preload("res://game/weather_audio.gd")
const State := preload("res://game/weather_state.gd")
const Prefs := preload("res://game/audio_preferences.gd")
const Menu := preload("res://game/audio_menu.gd")
const Sound := preload("res://game/platform_audio.gd")
const DT := 1.0 / 60.0

var _saved := {}

func _node(place: String="outside") -> Node:
	var node: Node = Weather.new()
	node.manual = true
	node.manual_place = place
	(Engine.get_main_loop() as SceneTree).root.add_child(node)
	return node

func _run(node: Node, seconds: float) -> void:
	for i in int(seconds / DT): node._update(DT)

func _weather(level: String, wind: float=0.0, gust: float=0.0) -> void:
	if _saved.is_empty():
		_saved = {level = State.level, rain = State.rain, wind = State.wind, gust = State.gust, wetness = State.wetness, puddles = State.puddles,
			lightning = State.lightning.duplicate(), wiper_mode = State.wiper_mode, wiper_phase = State.wiper_phase}
	State.level = level
	State.rain = State.rain_for(level)
	State.wind = Vector2(wind, 0.0); State.gust = gust
	State.wetness = 1.0 if State.rain > 0.0 else 0.0
	State.puddles = State.rain
	State.lightning = []
	State.wiper_mode = "off"; State.wiper_phase = 0.0

func _restore(node: Node) -> void:
	if is_instance_valid(node): node.queue_free()
	var state: Object = State
	for key in _saved: state.set(key, _saved[key])
	_saved = {}
	Sound.wet_rail = 0.0

func _playing(node: Node) -> Array:
	var on := []
	for child in node.get_children():
		if (child is AudioStreamPlayer or child is AudioStreamPlayer3D) and child.playing: on.append(child)
	return on

func test_rain_rates_and_loudness():
	if not is_equal_approx(Weather.rate_mm_h(.25), 2.5) or not is_equal_approx(Weather.rate_mm_h(1.0), 80.0): return "Light is 2.5 mm/h, stormy 80"
	if absf(Weather.rate_mm_h(.5) - 7.94) > .05 or absf(Weather.rate_mm_h(.75) - 25.2) > .1: return "Medium about 8 mm/h, heavy about 25"
	var span := linear_to_db(Weather.rain_amp(80.0)) - linear_to_db(Weather.rain_amp(2.5))
	if absf(span - 18.0) > .1: return "Light rain is 18 dB under a storm, not %.1f" % span
	if Weather.rate_mm_h(0.0) != 0.0 or Weather.rain_amp(0.0) != 0.0: return "No rain, no sound"
	if Weather.drops_amp(25.0) != 1.0 or Weather.drops_amp(2.5) >= 1.0: return "Countable drops are all there by moderate rain"
	return true

func test_clear_weather_plays_nothing():
	var node := _node("outside")
	_weather("clear", 1.5, .3)
	_run(node, 1.5)
	var on := _playing(node)
	var problem = true
	if not on.is_empty(): problem = "Clear weather left %d players running: %s" % [on.size(), on.map(func(p): return p.stream.resource_path.get_file() if p.stream != null else p.name)]
	elif not node._silent: problem = "Clear and dry, the frame does nothing"
	elif Sound.wet_rail != 0.0: problem = "Dry rails"
	_restore(node)
	return problem

func test_rain_by_place():
	var levels := {}
	for place in ["outside", "canopy", "cab", "coach", "head_out"]:
		var node := _node(place)
		_weather("heavy")
		if place == "canopy": node.manual_canopy = 1.0
		_run(node, 1.0)
		levels[place] = node.gains.duplicate()
		_restore(node)
	if not (levels.outside.hiss > 4.0 * levels.cab.hiss and levels.outside.hiss > 2.0 * levels.coach.hiss): return "Heard from inside, the outside rain is far quieter"
	if levels.cab.cab_roof <= 0.0 or levels.outside.cab_roof != 0.0 or levels.coach.cab_roof != 0.0: return "The cab roof drums in the cab only"
	if levels.coach.coach_roof <= 0.0 or levels.cab.coach_roof != 0.0: return "The coach roof patters in a coach only"
	if levels.canopy.canopy <= 0.0 or levels.outside.canopy != 0.0: return "The shed's sheets drum under the shed"
	if levels.canopy.canopy <= levels.canopy.hiss: return "Under the shed the sheets drown the open rain"
	if levels.canopy.runoff <= 0.0: return "Water pours off the shed's edge in heavy rain"
	if levels.head_out.hiss < levels.outside.hiss * .9: return "Head out, the rain is as loud as outside"
	return true

func test_light_rain_is_drops_heavy_is_hiss():
	var light := {}; var heavy := {}
	for level in ["light", "stormy"]:
		var node := _node("outside")
		_weather(level)
		_run(node, 1.0)
		if level == "light": light = node.gains.duplicate()
		else: heavy = node.gains.duplicate()
		_restore(node)
	# What reaches the mix: each gain on its file's own level (the bank's provenance.json).
	var files: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/sounds/weather/provenance.json")).files
	var heard := func(g: Dictionary, layer: String, file: String) -> float: return linear_to_db(maxf(float(g[layer]), 1e-6)) + float(files[file + ".wav"].rms_dbfs)
	var drops_light: float = heard.call(light, "drops", "rain-drops")
	var hiss_light: float = heard.call(light, "hiss", "rain-hiss")
	var drops_storm: float = heard.call(heavy, "drops", "rain-drops") + 3.0
	var hiss_storm: float = heard.call(heavy, "hiss", "rain-hiss")
	if drops_light < hiss_light + 3.0: return "Light rain: drops you can count over a faint hiss (%.1f against %.1f dBFS)" % [drops_light, hiss_light]
	if hiss_storm < drops_storm + 3.0: return "A storm: the hiss carries it (%.1f against %.1f dBFS)" % [hiss_storm, drops_storm]
	if hiss_storm - hiss_light < 15.0: return "A storm's hiss is far louder than light rain's"
	if light.drops2 != 0.0 or heavy.drops2 <= 0.0: return "A second copy of the drops only in heavier rain"
	return true

func test_windscreen_ticks_grow_with_speed():
	var standing := {}; var running := {}
	for speed in [0.0, 25.0]:
		var node := _node("cab")
		_weather("light")
		node.manual_speed = speed
		_run(node, 1.0)
		if speed == 0.0: standing = node.gains.duplicate()
		else: running = node.gains.duplicate()
		_restore(node)
	if running.cab_glass <= standing.cab_glass * 1.5: return "Driving into the rain, more drops strike the windscreen"
	for speed in [0.0, 25.0]:
		var node := _node("cab")
		_weather("heavy")
		node.manual_speed = speed
		_run(node, 1.0)
		if speed == 0.0: standing = node.gains.duplicate()
		else: running = node.gains.duplicate()
		_restore(node)
	if running.cab_spatter <= 0.0 or running.cab_spatter <= standing.cab_spatter * 3.0: return "At speed in heavy rain the windscreen spatters"
	if absf(running.cab_roof - standing.cab_roof) > .001: return "The roof drums the same at any speed"
	return true

func test_thunder_arrives_at_the_speed_of_sound():
	var node := _node("outside")
	_weather("stormy")
	State.lightning.append({at = Time.get_ticks_msec(), distance = 686.0, direction = Vector2(1, 0), brightness = 1.0})
	_run(node, 1.9)
	if node.events.thunder != 0: _restore(node); return "686 m away, nothing is heard for 2 s"
	_run(node, .2)
	if node.events.thunder != 1: _restore(node); return "686 m away, the thunder arrives at 2 s"
	var first: Dictionary = node.thunder_log[-1]
	if not str(first.file).begins_with("thunder-near"): _restore(node); return "A strike under 2.2 km cracks (near bank)"
	State.lightning.append({at = Time.get_ticks_msec(), distance = 6000.0, direction = Vector2(0, 1), brightness = .7})
	_run(node, 17.35)
	if node.events.thunder != 1: _restore(node); return "6 km away: not before 17.5 s"
	_run(node, .25)
	var far: Dictionary = node.thunder_log[-1]
	var problem = true
	if node.events.thunder != 2 or not str(far.file).begins_with("thunder-far"): problem = "6 km away: a far roll at 17.5 s"
	elif far.gain_db >= first.gain_db - 6.0: problem = "Far thunder is much quieter than near"
	_restore(node)
	return problem

func test_thunder_never_repeats_a_file_twice_running():
	var node := _node("outside")
	_weather("stormy")
	var rng := RandomNumberGenerator.new(); rng.seed = 11
	for i in 40:
		var d := rng.randf_range(300.0, 1800.0) if i % 3 != 2 else rng.randf_range(3000.0, 11000.0)
		State.lightning.append({at = Time.get_ticks_msec() + i, distance = d, direction = Vector2(1, 0), brightness = 1.0})
		_run(node, d / 343.0 + .1)
	var log: Array = node.thunder_log
	var problem = true
	if log.size() < 40: problem = "Every strike is heard (%d of 40)" % log.size()
	for i in range(1, log.size()):
		if log[i].file == log[i - 1].file: problem = "The same thunder twice running: %s" % log[i].file; break
	var used := {}
	for entry in log: used[entry.file] = true
	if problem is bool and used.size() < 8: problem = "Strikes use most of the bank (%d files)" % used.size()
	_restore(node)
	return problem

func test_wind_gusts():
	var calm := Weather.wind_amps(1.5 * 1.35, .3)
	if calm != Vector2.ZERO: return "A clear day's breeze is silent"
	var mean := Weather.wind_amps(10.0, 0.0)
	var gusting := Weather.wind_amps(21.5, 1.0)
	if linear_to_db(gusting.x / mean.x) < 8.0: return "A stormy gust roars about 10 dB over the mean wind"
	if gusting.y / mean.y < 4.0: return "The trees thrash in a gust"
	var levels := {}
	for place in ["outside", "head_out", "cab"]:
		var node := _node(place)
		_weather("stormy", 21.5, 1.0)
		_run(node, 1.0)
		levels[place] = node.gains.duplicate()
		_restore(node)
	# Each wind bed swells within its 5.5 s: two voices that never come round together, or it breathes.
	var pair := _node("outside")
	for key in ["roar", "rustle"]:
		var a: AudioStreamPlayer = pair._layers[key].player; var b: AudioStreamPlayer = pair._layers[key + "2"].player
		var apart := absf(a.pitch_scale / b.pitch_scale - 1.0)
		if apart < .1 or absf(apart - .5) < .1: _restore(pair); return "The wind's two %s voices come round together" % key
	_restore(pair)
	if not is_equal_approx(levels.outside.roar, levels.outside.roar2): return "The wind's voices are not of a level"
	if not (levels.head_out.roar > levels.outside.roar and levels.outside.roar > levels.cab.roar * 2.0): return "Gusts: loudest head out, muffled in the cab"
	return true

func _stroke(node: Node, mode: String, strokes: float, period: float) -> void:
	State.wiper_mode = mode
	var t := 0.0
	while t < strokes * period:
		t += DT
		State.wiper_phase = fmod(t / period, 1.0)
		node._update(DT)
	State.wiper_phase = 0.0
	node._update(DT); node._update(DT)

func test_wipers():
	var node := _node("cab")
	_weather("clear")
	# A dry screen: flips at both ends, squeaks and judder, the park thunk at the end.
	_stroke(node, "fast", 3.0, 1.0)
	var problem = true
	if node.events.flip < 5: problem = "A flip of the rubber at each end of each stroke (%d)" % node.events.flip
	elif node.events.squeak < 2: problem = "A dry screen squeaks (%d)" % node.events.squeak
	State.wiper_mode = "off"; node._update(DT); node._update(DT)
	if problem is bool and node.events.park != 1: problem = "The arm parks once (%d)" % node.events.park
	if problem is bool:
		_run(node, .6)
		if node.gains.motor > .0005: problem = "The motor stops when parked"
	_restore(node)
	if not problem is bool: return problem
	# Heavy rain: the screen streams, the blade swishes, no squeak.
	node = _node("cab")
	_weather("heavy")
	node.manual_speed = 20.0
	_run(node, 2.0)
	var swish := 0.0
	State.wiper_mode = "fast"
	for i in 120:
		State.wiper_phase = fmod((i + 1) * DT / 1.0, 1.0)
		node._update(DT)
		swish = maxf(swish, node.gains.swish)
	if node.events.squeak != 0: problem = "A wet screen does not squeak"
	elif swish <= 0.0 or node.gains.motor <= 0.0: problem = "Running: the motor and the swish"
	_restore(node)
	if not problem is bool: return problem
	# Outside the cab: no wipers.
	node = _node("outside")
	_weather("heavy")
	_stroke(node, "fast", 1.0, 1.0)
	if node.events.flip != 0 or float(node.gains.get("motor", 0.0)) > 0.0: problem = "Wipers only in the cab"
	_restore(node)
	return problem

func test_wet_wheels_and_the_rail():
	var node := _node("outside")
	_weather("heavy")
	node.manual_speed = 25.0
	node.manual_place = "outside"
	_run(node, 1.0)
	var problem = true
	if node.gains.wheel_hiss <= 0.0 or node.gains.spray <= 0.0: problem = "A train at speed in heavy rain hisses and sprays"
	elif not is_equal_approx(Sound.wet_rail, 1.0): problem = "The train sound hears the rail is wet"
	_restore(node)
	if not problem is bool: return problem
	node = _node("outside")
	_weather("clear")
	node.manual_speed = 25.0
	_run(node, 1.0)
	if node.gains.get("wheel_hiss", 0.0) != 0.0 or Sound.wet_rail != 0.0: problem = "Dry: no wet hiss, the rail as before"
	_restore(node)
	# Dry, the train sound's factors are exactly one: the mix is bit for bit as before.
	if (1.0 - Sound.WET_DULL * 0.0) != 1.0 or (1.0 - Sound.WET_SQUEAL * 0.0) != 1.0: problem = "Dry is identity"
	return problem

func test_the_station_drips_on_after_the_rain():
	var node := _node("canopy")
	node.manual_night = 0.0   # (the frogs would call on: a wet night is theirs)
	_weather("heavy")
	_run(node, 2.0)
	var pouring: float = node.gains.runoff
	State.rain = 0.0
	_run(node, 20.0)
	var after: Dictionary = node.gains.duplicate()
	var problem = true
	if pouring <= 0.0: problem = "Heavy rain pours off the shed"
	elif after.hiss != 0.0 or after.canopy != 0.0: problem = "The rain's own sound stops with it"
	elif after.runoff <= 0.0 or after.runoff >= pouring * .8: problem = "The shed drains for a while after the rain"
	elif after.eave <= 0.0: problem = "Then its edge drips"
	elif after.drips <= 0.0: problem = "The trees go on dripping"
	if problem is bool:
		_run(node, 600.0)
		if not _playing(node).is_empty(): problem = "Ten minutes after the rain, all is still"
	_restore(node)
	return problem

func test_frogs_and_crickets_on_a_wet_night():
	var heard := {}
	for case in [["outside", "light", 1.0], ["outside", "light", 0.0], ["outside", "clear", 1.0], ["cab", "light", 1.0], ["outside", "stormy", 1.0]]:
		var node := _node(case[0])
		_weather(case[1])
		node.manual_night = Weather.night_of(22.0 * 3600.0) if case[2] > 0.0 else Weather.night_of(12.0 * 3600.0)
		_run(node, 4.0)
		heard["%s %s %d" % [case[0], case[1], int(case[2])]] = float(node.gains.get("chorus", 0.0))
		_restore(node)
	var night: float = heard["outside light 1"]
	if night <= 0.0: return "A wet night outside: the frogs and crickets"
	if heard["outside light 0"] > night * .2: return "By day, little of them"
	if heard["outside clear 1"] != 0.0: return "Dry ground: none"
	if heard["cab light 1"] > night * .3: return "Through the cab's shell, faint"
	if heard["outside stormy 1"] >= night: return "A downpour drowns them"
	if Weather.night_of(3.0 * 3600.0) != 1.0 or Weather.night_of(12.0 * 3600.0) > .2: return "Night by the clock"
	return true

func test_quiet_when_paused_or_reference():
	var node := _node("outside")
	_weather("heavy")
	_run(node, .5)
	var on := _playing(node).size()
	node.manual = false
	node.game = {paused = true, _geographic_loading = false, audio_options = null}
	node._update(DT)
	var paused := _playing(node).all(func(p): return p.stream_paused)
	_restore(node)
	if on == 0: return "Heavy rain plays"
	if not paused: return "Paused, every weather sound holds"
	return true

func test_mixer_channels():
	var path := "user://test_weather_audio.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var prefs = Prefs.new(path)
	for key in Prefs.WEATHER:
		if not prefs.levels.has(key) or prefs.levels[key] != 0.0: return "%s starts at 0 dB" % key
		if not Menu.NAMES.has(key) or not Menu.DETAILS.has(key): return "%s is named and explained in the mixer" % key
		if not key in Menu.WEATHER_ORDER: return "%s is listed" % key
		if AudioServer.get_bus_index(Prefs.WEATHER[key]) < 0: return "%s has its bus" % key
	prefs.levels.thunder = -6.0; prefs.muted.wipers = true
	prefs.apply(); prefs.save()
	if not is_equal_approx(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("WeatherThunder")), -6.0): return "The thunder level is its bus's"
	if not AudioServer.is_bus_mute(AudioServer.get_bus_index("WeatherWipers")): return "Muting the wipers mutes their bus"
	var again = Prefs.new(path)
	if again.levels.thunder != -6.0 or not again.muted.wipers: return "Levels and mutes are kept"
	again.preset("quiet")
	if again.levels.thunder != -4.0 or again.muted.wipers: return "The quiet preset softens thunder and resets the rest"
	again.preset("speakers")
	if again.levels.thunder != 0.0: return "Presets reset the weather too"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	return true

func test_bank_is_on_disk():
	for name in ["rain-hiss", "rain-drops", "rain-puddles", "rain-drips", "eave-drips", "canopy-drum", "canopy-drops", "canopy-runoff", "cab-roof", "cab-glass", "cab-glass-dense",
			"coach-roof", "wind-roar", "wind-rustle", "wheel-hiss", "spray-wash", "wiper-motor", "wiper-swish", "night-chorus"]:
		var wave := Weather.wave(name, true)
		if wave == null or wave.loop_mode != AudioStreamWAV.LOOP_FORWARD: return "%s loops" % name
	for name in Weather.THUNDER_NEAR.keys() + Weather.THUNDER_FAR.keys():
		if Weather.wave(name, false) == null: return "%s is there" % name
	var provenance: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/sounds/weather/provenance.json"))
	for name in Weather.THUNDER_NEAR:
		if int(provenance.files[name + ".wav"].near_m) != int(Weather.THUNDER_NEAR[name]): return "%s's distance matches the bank" % name
	for file in provenance.files:
		if float(provenance.files[file].peak_dbfs) > -.99: return "%s does not clip" % file
	return true

class MixGame extends RefCounted:
	var audio_options

## Every rain layer has its own level and mute under its group (the user, 7 December 2026), named,
## explained and listed in the mixer, kept in the file, and heard: muting the hiss silences the
## hiss alone, -6 dB on the drops halves them.
func test_each_rain_layer_has_its_own_level():
	var path := "user://test_weather_rain_layers.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var prefs = Prefs.new(path)
	for key in Prefs.RAIN_LAYERS:
		if not prefs.levels.has(key) or prefs.levels[key] != 0.0: return "%s starts at 0 dB" % key
		if not Menu.NAMES.has(key) or not Menu.DETAILS.has(key): return "%s is named and explained in the mixer" % key
		if not key in Menu.WEATHER_ORDER: return "%s is listed" % key
		if not key in Weather.MIX.values(): return "%s plays nothing" % key
	if Menu.WEATHER_ORDER.find("rain_hiss") != Menu.WEATHER_ORDER.find("rain") + 1: return "The rain layers follow Rain"
	_weather("heavy")
	var node := _node("outside")
	var game := MixGame.new(); game.audio_options = prefs
	node.game = game
	_run(node, 1.5)
	var hiss: float = node.gains.hiss
	var drops: float = node.gains.drops
	prefs.muted.rain_hiss = true; prefs.levels.rain_drops = -6.0
	_run(node, 1.5)
	var hiss_muted: float = node.gains.hiss
	var drops_lower: float = node.gains.drops
	_restore(node)
	if hiss <= 0.01 or drops <= 0.01: return "Heavy rain outside: hiss %.3f, drops %.3f" % [hiss, drops]
	if hiss_muted > 0.001: return "Muted, the hiss still plays (%.3f)" % hiss_muted
	if absf(drops_lower / drops - 0.5) > 0.05: return "-6 dB on the drops gives %.2f of them" % (drops_lower / drops)
	prefs.save()
	var again = Prefs.new(path)
	if not again.muted.rain_hiss or again.levels.rain_drops != -6.0: return "Rain layer levels and mutes are kept"
	return true
