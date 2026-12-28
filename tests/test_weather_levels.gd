extends RefCounted
## The weather levels, the changing monsoon and the WeatherState writer (docs/weather.md).
## Presentation only: nothing here touches the railway.
const Weather := preload("res://game/weather.gd")
const WeatherState := preload("res://game/weather_state.gd")
const Options := preload("res://game/graphics_options.gd")
const Dev := preload("res://game/dev_launch.gd")
const Driver := preload("res://game/weather_driver.gd")
const Lightning := preload("res://game/weather_lightning.gd")

## What the writer reads of a game.
class Stand extends Node:
	var wv = null
	var world = null
	var cam = null
	var tv = null
	var paused := false
	var time_scale := 1

func test_every_level_is_in_the_menu_with_a_complete_preset():
	var keys := ["cover","overcast","sun","ambient","fog","haze","wet","rain","dark","wind","gusty","strikes"]
	for name in Weather.PRESETS:
		for key in keys:
			if not Weather.PRESETS[name].has(key): return "%s lacks %s" % [name, key]
	if Options.OPTIONS.weather.values != Weather.NAMES: return "the menu's values %s are not the levels %s" % [Options.OPTIONS.weather.values, Weather.NAMES]
	if Options.OPTIONS.weather.labels != Weather.LABELS: return "the menu's labels differ from game/weather.gd's"
	for level in WeatherState.LEVELS:
		if level not in Weather.NAMES: return "WeatherState level %s is not a choice" % level
	return true

func test_rain_levels_grow_heavier_darker_and_closer_in_order():
	var order := ["overcast","light","medium","heavy","stormy"]
	for i in range(1, order.size()):
		var a: Dictionary = Weather.PRESETS[order[i - 1]]
		var b: Dictionary = Weather.PRESETS[order[i]]
		if not (b.rain > a.rain and b.dark > a.dark and b.fog < a.fog and b.sun < a.sun and b.wind > a.wind):
			return "%s is not heavier, darker and closer than %s" % [order[i], order[i - 1]]
	for name in ["light","medium","heavy","stormy"]:
		if absf(Weather.PRESETS[name].rain - WeatherState.rain_for(name)) > .001: return "%s rain differs from WeatherState.rain_for" % name
	if Weather.PRESETS.stormy.strikes <= Weather.PRESETS.heavy.strikes or Weather.PRESETS.heavy.strikes <= 0.0: return "lightning: often in a storm, now and then in heavy rain"
	for name in ["clear","hazy","overcast","light","medium"]:
		if Weather.PRESETS[name].strikes != 0.0: return "%s should have no lightning" % name
	return true

func test_clear_weather_changes_nothing():
	var clear: Dictionary = Weather.preset("clear")
	if clear.sun != 1.0 or clear.fog != 1.0 or clear.haze != 1.0 or clear.wet != 0.0 or clear.rain != 0.0 or clear.dark != 0.0: return "Clear must leave lighting as before"
	if Options.OPTIONS.weather.default != "clear": return "Weather must default to clear"
	if Weather.haze_range({begin=300.0, end=2200.0}, "clear") != Vector2(300, 2200): return "Clear haze range changed"
	return true

func test_old_monsoon_preferences_and_flags_mean_heavy_rain():
	if Weather.canonical("monsoon") != "heavy" or Weather.canonical("Monsoon") != "heavy": return "monsoon is not heavy"
	if Weather.canonical("snow") != "clear": return "an unknown level should be clear"
	var path := "user://test_weather_levels_graphics.cfg"
	var config := ConfigFile.new()
	config.set_value("graphics", "weather", "monsoon")
	config.save(path)
	var options := Options.new()
	options.settings_path = path
	options.restore(false)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	if options.values.weather != "heavy": return "a saved monsoon loads as %s" % options.values.weather
	for level in Weather.NAMES + ["monsoon"]:
		var parsed := Dev.parse(["--dev-weather=" + level])
		if not parsed.get("ok", false): return "--dev-weather=%s refused: %s" % [level, parsed]
	var run := Options.new()
	Dev.graphics(run, {graphics = "", weather = "monsoon"})
	if run.values.weather != "heavy": return "--dev-weather=monsoon gave %s" % run.values.weather
	Dev.graphics(run, {graphics = "", weather = "stormy"})
	if run.values.weather != "stormy": return "--dev-weather=stormy gave %s" % run.values.weather
	return true

func test_changing_weather_has_showers_lulls_and_storms_and_is_smooth():
	var wet := 0; var lull := 0; var storm := 0; var samples := 0
	var last := Weather.shower_rain(0.0)
	var steepest := 0.0
	var t := 0.0
	while t < 86400.0 * 2.0:
		var r := Weather.shower_rain(t)
		if r < 0.0 or r > 1.0: return "rain %f out of range at %d s" % [r, t]
		steepest = maxf(steepest, absf(r - last) / 10.0)
		last = r
		samples += 1
		if r > .05: wet += 1
		else: lull += 1
		if r > .87: storm += 1
		t += 10.0
	var share := float(wet) / samples
	if share < .45 or share > .9: return "raining %.0f%% of the time" % (share * 100)
	if storm == 0: return "no storm in two days"
	if float(storm) / samples > .25: return "storm %.0f%% of the time" % (float(storm) / samples * 100)
	# A shower builds over a minute or more: never more than about .02 a second.
	if steepest > .025: return "rain changes %.3f a second at most; too abrupt" % steepest
	if Weather.shower_rain(5000.0) != Weather.shower_rain(5000.0): return "not a pure function of the clock"
	return true

func test_the_level_follows_the_rain_with_hysteresis():
	if Weather.level_for_rain(0.0) != "overcast" or Weather.level_for_rain(1.0) != "stormy" or Weather.level_for_rain(.5) != "medium": return "bands"
	if Weather.level_for_rain(.63, "medium") != "medium": return "a shower hovering on a boundary flipped the level"
	if Weather.level_for_rain(.70, "medium") != "heavy": return "the level did not follow the rain"
	var b := Weather.blend(.75)
	if absf(b.rain - .75) > .001 or absf(b.dark - Weather.PRESETS.heavy.dark) > .001: return "blend(.75) is not heavy"
	return true

func test_the_writer_starts_in_stride_then_eases_and_dries():
	var game := Stand.new()
	Engine.get_main_loop().root.add_child(game)
	Weather.apply(game, "stormy", {begin=300.0, end=2200.0})
	var driver = game.get_node_or_null("Weather")
	if driver == null: game.queue_free(); return "no writer node"
	var failure := ""
	if WeatherState.level != "stormy" or WeatherState.choice != "stormy": failure = "level %s choice %s" % [WeatherState.level, WeatherState.choice]
	elif absf(WeatherState.rain - 1.0) > .001: failure = "a journey should start in the rain at once, rain %f" % WeatherState.rain
	# (Since 23 Dec 2026 a journey starts three minutes into its rain, not at the most water there can be.)
	elif WeatherState.wetness < .95 or WeatherState.puddles < .05 or WeatherState.puddles > .3: failure = "a stormy start should be wet with its first puddles: %f %f" % [WeatherState.wetness, WeatherState.puddles]
	elif WeatherState.darkness < .6: failure = "storm darkness %f" % WeatherState.darkness
	if failure.is_empty():
		# Now clear: the rain eases off over seconds, the ground dries over many minutes.
		Weather.apply(game, "clear", {begin=300.0, end=2200.0})
		var revision := WeatherState.revision
		driver._process(1.0)
		if WeatherState.rain <= .5: failure = "rain stopped at once (%f)" % WeatherState.rain
		elif WeatherState.revision == revision and WeatherState.level != "clear": failure = "level did not follow the choice"
		for i in 600: driver._process(.1)
		if failure.is_empty() and WeatherState.rain > .01: failure = "rain still %f a minute after clearing" % WeatherState.rain
		var wet := WeatherState.wetness
		if failure.is_empty() and wet < .85: failure = "the ground dried in a minute (%f)" % wet
		game.time_scale = 10
		for i in 600: driver._process(.1) # ten minutes of railway time at x10
		if failure.is_empty() and not (WeatherState.wetness < wet and WeatherState.wetness > .2): failure = "after ten minutes wetness %f (from %f)" % [WeatherState.wetness, wet]
		if failure.is_empty() and (WeatherState.puddles <= 0.0 or WeatherState.soil <= WeatherState.puddles): failure = "ten minutes on, puddles %f and soil %f" % [WeatherState.puddles, WeatherState.soil]
		if failure.is_empty() and WeatherState.wind.length() > 4.0: failure = "clear-weather wind %f m/s" % WeatherState.wind.length()
	game.queue_free()
	WeatherState.set_level("clear"); WeatherState.choice = "clear"; WeatherState.rain = 0.0
	WeatherState.wetness = 0.0; WeatherState.soil = 0.0; WeatherState.puddles = 0.0; WeatherState.darkness = 0.0
	RenderingServer.global_shader_parameter_set("weather_wetness", 0.0)
	return true if failure.is_empty() else failure

## 23 Dec 2026 (the user: the weather is not "accumulative"): the ground goes on changing for more
## than an hour of steady heavy rain, each stage clearly past the last, and comes back over hours.
func test_the_ground_builds_up_for_an_hour_and_dries_over_hours():
	const Ground := preload("res://game/weather_ground.gd")
	var s := Vector3.ZERO
	var water := {}; var minute := 0
	for want in [2, 5, 10, 20, 40, 90]:
		while minute < want: s = Ground.step_point(s, .75, 60.0, 0.0); minute += 1
		water[want] = s
	var was := Vector3(0, 0, 0)
	for want in [5, 10, 20, 40, 90]:
		var g: Vector3 = water[want]
		if g.z - was.z < .08 or g.y - was.y < .08: return "minute %d is hardly past the stage before: %s after %s" % [want, g, was]
		was = g
	var line := func(b: float) -> float: return lerpf(1.02, .36, pow(b, .62)) # puddle_line (weather_ground.gdshaderinc)
	if not "return mix(1.02,.36,pow(clamp(amount,0.0,1.0),.62))" in FileAccess.get_file_as_string("res://game/shaders/weather_ground.gdshaderinc"): return "puddle_line changed: change it here too"
	if line.call(water[2].z) < .86 or line.call(water[10].z) > .75 or line.call(water[90].z) > .45: return "the puddles' line does not follow the water: %f %f %f" % [line.call(water[2].z), line.call(water[10].z), line.call(water[90].z)]
	for m in 30: s = Ground.step_point(s, 0.0, 60.0, 0.0)
	if s.z < .35 or s.y < .6: return "half an hour after the rain the water is gone: %s" % s
	for m in 90: s = Ground.step_point(s, 0.0, 60.0, 0.0)
	return true if s.x < .02 and s.z < .2 and s.y > .3 else "two hours after the rain: %s" % s

## A skip through steady rain lands on ground that has had that rain, not on the ground of before.
func test_a_time_skip_through_rain_brings_its_water():
	var game := Stand.new()
	game.world = Clock.new()
	Engine.get_main_loop().root.add_child(game)
	Weather.apply(game, "heavy", {begin=300.0, end=2200.0})
	var driver = game.get_node("Weather")
	driver._process(.1)
	var before := WeatherState.puddles
	game.world.now += 3600.0
	driver._process(.1)
	var after := WeatherState.puddles
	game.queue_free()
	WeatherState.set_level("clear"); WeatherState.choice = "clear"; WeatherState.rain = 0.0
	WeatherState.wetness = 0.0; WeatherState.soil = 0.0; WeatherState.puddles = 0.0; WeatherState.darkness = 0.0
	return true if before < .2 and after > .7 else "puddles %f before the skip, %f an hour on" % [before, after]

## 28 Dec 2026 (the user: the transition between wetness across rain levels): changing the weather
## while the train runs, nothing the world is drawn with moves by more than a hair in one frame.
func test_no_level_change_jumps_between_two_frames():
	var game := Stand.new()
	Engine.get_main_loop().root.add_child(game)
	Weather.apply(game, "clear", {begin=300.0, end=2200.0})
	var driver = game.get_node("Weather")
	for i in 60: driver._process(1.0 / 60.0)
	var now := func() -> Dictionary: return {rain=WeatherState.rain, film=WeatherState.wetness, soil=WeatherState.soil, water=WeatherState.puddles, dark=WeatherState.darkness, cover=WeatherState.cover}
	var worst := {}
	for level in ["stormy", "drizzle", "heavy", "light", "medium", "clear", "stormy", "clear"]:
		var before: Dictionary = now.call()
		Weather.apply(game, level, {begin=300.0, end=2200.0})
		for i in 90 * 60:
			driver._process(1.0 / 60.0)
			var after: Dictionary = now.call()
			for key in after:
				var step := absf(after[key] - before[key])
				if step > float(worst.get(key, [0.0])[0]): worst[key] = [step, level, i]
			before = after
	game.queue_free()
	WeatherState.set_level("clear"); WeatherState.choice = "clear"; WeatherState.rain = 0.0
	WeatherState.wetness = 0.0; WeatherState.soil = 0.0; WeatherState.puddles = 0.0; WeatherState.darkness = 0.0
	if OS.get_environment("SHOW_STEPS") == "1": print("STEPS ", worst)
	for key in worst:
		if worst[key][0] > .01: return "%s moves %.3f in one frame on the way to %s (frame %d)" % [key, worst[key][0], worst[key][1], worst[key][2]]
	return true

func test_a_paused_railway_holds_the_wetness():
	var game := Stand.new()
	game.paused = true
	Engine.get_main_loop().root.add_child(game)
	Weather.apply(game, "heavy", {begin=300.0, end=2200.0})
	var driver = game.get_node("Weather")
	Weather.apply(game, "clear", {begin=300.0, end=2200.0})
	var wet := WeatherState.wetness
	for i in 100: driver._process(.1)
	var held := absf(WeatherState.wetness - wet) < 1e-6
	game.queue_free()
	WeatherState.set_level("clear"); WeatherState.choice = "clear"; WeatherState.rain = 0.0
	WeatherState.wetness = 0.0; WeatherState.soil = 0.0; WeatherState.puddles = 0.0; WeatherState.darkness = 0.0
	return true if held else "wetness moved while paused"

class Clock extends RefCounted:
	var now := 30000.0
	func clock_seconds() -> float: return now

func test_a_time_skip_lands_in_the_weather_of_then():
	var game := Stand.new()
	game.world = Clock.new()
	Engine.get_main_loop().root.add_child(game)
	Weather.apply(game, "heavy", {begin=300.0, end=2200.0})
	var driver = game.get_node("Weather")
	Weather.apply(game, "clear", {begin=300.0, end=2200.0})
	driver._process(.1)
	var before := WeatherState.wetness
	game.world.now += 3 * 3600.0 # three hours on
	driver._process(.1)
	var after := WeatherState.wetness
	game.queue_free()
	WeatherState.set_level("clear"); WeatherState.choice = "clear"; WeatherState.rain = 0.0
	WeatherState.wetness = 0.0; WeatherState.soil = 0.0; WeatherState.puddles = 0.0; WeatherState.darkness = 0.0
	if before < .89: return "still wet before the skip expected, %f" % before
	return true if after < .01 else "three hours after the rain the ground is still %f wet" % after

func test_lightning_flickers_in_strokes_and_fades():
	var pulses := [[0.0, .12, .07], [.06, 1.0, .03], [.15, .7, .04], [.06, .22, .3]]
	var peak := Lightning.envelope(pulses, .065)
	var between := Lightning.envelope(pulses, .14)
	var second := Lightning.envelope(pulses, .155)
	var late := Lightning.envelope(pulses, 1.5)
	if not (peak > .8 and between < peak * .6 and second > between and late < .02): return "envelope %f %f %f %f" % [peak, between, second, late]
	if Lightning.envelope(pulses, -0.1) != 0.0: return "light before the strike"
	return true

## A monsoon downpour is clear close by and a pale wall a few hundred metres off: each rain
## level has a visibility, and the depth haze starts near the eye and ends there.
func test_rain_closes_the_view_with_distance_not_at_the_eye():
	var want := {light = 9000.0, medium = 4000.0, heavy = 1800.0, stormy = 900.0}
	for name in want:
		if absf(float(Weather.PRESETS[name].visibility) - want[name]) > 1.0: return "%s visibility %s" % [name, Weather.PRESETS[name].visibility]
	for name in ["clear", "hazy", "overcast"]:
		if float(Weather.PRESETS[name].visibility) < 45000.0: return "%s should not cap the view" % name
	var hills := {begin = 440.0, end = 41850.0}
	for name in ["clear", "hazy", "overcast"]:
		var old := Vector2(hills.begin * Weather.PRESETS[name].fog, lerpf(hills.begin * Weather.PRESETS[name].fog + 200.0, hills.end, Weather.PRESETS[name].fog))
		if Weather.haze_range(hills, name).distance_to(old) > .01: return "%s haze range changed: %s" % [name, Weather.haze_range(hills, name)]
	for name in want:
		var r := Weather.haze_range(hills, name)
		if absf(r.x - Weather.RAIN_HAZE_BEGIN) > .01 or absf(r.y - want[name]) > 1.0: return "%s haze range %s" % [name, r]
	# Between the levels (changing weather) the range moves smoothly with the rain.
	var last := Weather.haze_range_for(hills, Weather.blend(0.0).fog, Weather.blend(0.0).visibility, 0.0)
	for i in range(1, 101):
		var b := Weather.blend(i / 100.0)
		var r := Weather.haze_range_for(hills, b.fog, b.visibility, b.rain)
		if r.y > last.y + .01 or r.x > last.x + .01: return "the view opened as the rain grew (%d%%)" % i
		if last.y - r.y > 3000.0: return "the view jumped at %d%%: %s -> %s" % [i, last, r]
		last = r
	return true

## Real monsoon: the sky darkens and the wind rises a couple of minutes before the rain.
func test_the_sky_darkens_and_the_wind_rises_before_a_shower():
	var dry := Weather.blend(0.0)
	var before := Weather.changing_look(0.0, .9)
	if before.rain != 0.0 or before.fog != dry.fog or before.visibility != dry.visibility or before.wet != dry.wet: return "rain, haze or wetness came before the shower"
	for key in Weather.LEAD_KEYS:
		var ahead: float = Weather.blend(.9 * Weather.LEAD_SHARE)[key]
		if absf(float(before[key]) - ahead) > .001: return "%s %f before the shower, want %f" % [key, before[key], ahead]
	if not (before.dark > dry.dark + .3 and before.wind > dry.wind * 2.0): return "the storm's front did not darken or blow: %s" % before
	if Weather.changing_look(.6, .2) != Weather.blend(.6): return "a shower dying away should look as the rain now"
	# "changing" (Monsoon (changing)) is the weather over the map now: the writer takes the
	# field's cloud ahead of a shower (tests/test_weather_field.gd); a steady level keeps its preset.
	var game := Stand.new()
	game.world = Clock.new()
	Engine.get_main_loop().root.add_child(game)
	Weather.apply(game, "changing", {begin = 300.0, end = 2200.0})
	var driver = game.get_node("Weather")
	var field = WeatherState.field
	var steady := Weather.PRESETS.heavy.duplicate()
	Weather.apply(game, "heavy", {begin = 300.0, end = 2200.0})
	driver.snap()
	var heavy_look: Dictionary = driver.look.duplicate()
	var after = WeatherState.field
	game.queue_free()
	WeatherState.set_level("clear"); WeatherState.choice = "clear"; WeatherState.rain = 0.0
	WeatherState.wetness = 0.0; WeatherState.soil = 0.0; WeatherState.puddles = 0.0; WeatherState.darkness = 0.0
	if field == null or field.preset != "changing": return "Monsoon (changing) did not make the weather field"
	if after != null: return "a fixed level kept the field"
	if heavy_look != steady: return "a steady level should keep its preset"
	return true

class Line extends Clock:
	var stations := []

## The rain's nodes stand after the first frame, also on a fixed dry level: the first rain the player
## asks for builds none (it was one frame of 69 ms at 4K, 28 Dec 2026).
func test_first_rain_builds_no_node():
	var game := Stand.new()
	game.world = Line.new()
	var root: Window = Engine.get_main_loop().root
	root.add_child(game)
	var camera := Camera3D.new()
	game.add_child(camera)
	camera.make_current()
	Weather.apply(game, "clear", {begin = 300.0, end = 2200.0})
	var driver = game.get_node("Weather")
	driver.snap()
	var step := func() -> void:
		driver._process(.05)
		if driver.rain_view != null:
			for n: Node in [driver.rain_view] + driver.rain_view.get_children():
				if n.has_method("_process"): n._process(.05)
	step.call()
	var fixed: bool = WeatherState.field == null
	var made: bool = driver.rain_view != null
	var dry_shown: bool = made and (driver.rain_view.near.visible or driver.rain_view.far.visible)
	var before := driver.find_children("*", "", true, false).size()
	Weather.apply(game, "heavy", {begin = 300.0, end = 2200.0})
	for i in 400: step.call()
	var rain: float = WeatherState.rain
	var falls: bool = made and driver.rain_view.near.visible
	var after := driver.find_children("*", "", true, false).size()
	game.queue_free()
	WeatherState.set_level("clear"); WeatherState.choice = "clear"; WeatherState.rain = 0.0
	WeatherState.wetness = 0.0; WeatherState.soil = 0.0; WeatherState.puddles = 0.0; WeatherState.darkness = 0.0
	if not fixed: return "a fixed level made the weather field"
	if not made: return "the rain view was not made on the first dry frame"
	if dry_shown: return "rain is drawn in dry weather"
	if rain < .7: return "the heavy level did not come (rain %.2f)" % rain
	if not falls: return "it rains and no drops are drawn"
	if after != before: return "the first rain built nodes: %d before, %d after" % [before, after]
	return true

func test_monsoon_lightning_is_rare_and_veiled_by_the_rain():
	var stormy: float = Weather.PRESETS.stormy.strikes
	if stormy < 1.2 or stormy > 1.5: return "stormy %f strikes a minute; the south-west monsoon has little lightning" % stormy
	if Lightning.through_rain(5000.0, 0.0) != 1.0: return "no rain, no veil"
	if Lightning.through_rain(8000.0, 1.0) > .1: return "a bolt 8 km off shows through a downpour (%f)" % Lightning.through_rain(8000.0, 1.0)
	if Lightning.through_rain(800.0, 1.0) < .6: return "a near bolt is dimmed too much (%f)" % Lightning.through_rain(800.0, 1.0)
	return true

func test_wind_blows_from_the_west_south_west_with_gusts():
	var dir: Vector2 = Driver.WIND_TOWARDS
	if not (dir.x > .5 and dir.y < 0.0): return "the south-west monsoon blows towards the east-north-east (+x, -z): %s" % dir
	var low := 1.0; var high := 0.0
	for i in 2000:
		var n := Driver._noise(i * .37)
		low = minf(low, n); high = maxf(high, n)
	if low < 0.0 or high > 1.0 or high - low < .6: return "gust noise range %f..%f" % [low, high]
	return true
