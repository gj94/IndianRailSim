extends RefCounted
const Weather := preload("res://game/weather.gd")
const Options := preload("res://game/graphics_options.gd")

func test_every_weather_has_complete_settings_and_clear_changes_nothing():
	for name in Weather.NAMES:
		var w: Dictionary=Weather.preset(name)
		if name=="changing":continue
		for key in ["cover","overcast","sun","ambient","fog","haze","wet","rain"]:
			if not w.has(key):return name+" lacks "+key
	var clear: Dictionary=Weather.preset("clear")
	if clear.sun!=1.0 or clear.fog!=1.0 or clear.haze!=1.0 or clear.wet!=0.0 or clear.rain!=0.0:return "Clear must leave lighting as before"
	if Options.OPTIONS.weather.default!="clear":return "Weather must default to clear"
	return true

func test_heavy_rain_is_darker_wetter_and_closer_than_overcast_and_hazy():
	# "monsoon" (until 8 Dec 2026) is Heavy rain now; tests/test_weather_levels.gd has the rest.
	var m: Dictionary=Weather.preset("monsoon");var o: Dictionary=Weather.preset("overcast");var h: Dictionary=Weather.preset("hazy")
	if m!=Weather.preset("heavy"):return "monsoon should read as heavy"
	if not (m.sun<o.sun and o.sun<h.sun and h.sun<1.0):return "Sunlight should fall from hazy to overcast to heavy rain"
	if not (m.wet==1.0 and m.rain==.75 and h.rain==0.0 and o.rain==0.0):return "Only the rain levels rain"
	var haze:={begin=300.0,end=2200.0}
	var clear_range:=Weather.haze_range(haze,"clear")
	var heavy_range:=Weather.haze_range(haze,"heavy")
	if clear_range!=Vector2(300,2200):return "Clear haze range changed: %s" % clear_range
	if heavy_range.y>=clear_range.y or heavy_range.x>=clear_range.x:return "Heavy rain haze should close in"
	return true
