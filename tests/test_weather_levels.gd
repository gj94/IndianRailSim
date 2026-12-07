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
	elif WeatherState.wetness < .99 or WeatherState.puddles < .5: failure = "a stormy start should be wet with puddles: %f %f" % [WeatherState.wetness, WeatherState.puddles]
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
		if failure.is_empty() and WeatherState.puddles > WeatherState.wetness: failure = "puddles above wetness"
		if failure.is_empty() and WeatherState.wind.length() > 4.0: failure = "clear-weather wind %f m/s" % WeatherState.wind.length()
	game.queue_free()
	WeatherState.set_level("clear"); WeatherState.choice = "clear"; WeatherState.rain = 0.0
	WeatherState.wetness = 0.0; WeatherState.puddles = 0.0; WeatherState.darkness = 0.0
	RenderingServer.global_shader_parameter_set("weather_wetness", 0.0)
	return true if failure.is_empty() else failure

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
	WeatherState.wetness = 0.0; WeatherState.puddles = 0.0; WeatherState.darkness = 0.0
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
	WeatherState.wetness = 0.0; WeatherState.puddles = 0.0; WeatherState.darkness = 0.0
	if before < .9: return "still wet before the skip expected, %f" % before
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

func test_wind_blows_from_the_west_south_west_with_gusts():
	var dir: Vector2 = Driver.WIND_TOWARDS
	if not (dir.x > .5 and dir.y < 0.0): return "the south-west monsoon blows towards the east-north-east (+x, -z): %s" % dir
	var low := 1.0; var high := 0.0
	for i in 2000:
		var n := Driver._noise(i * .37)
		low = minf(low, n); high = maxf(high, n)
	if low < 0.0 or high > 1.0 or high - low < .6: return "gust noise range %f..%f" % [low, high]
	return true
