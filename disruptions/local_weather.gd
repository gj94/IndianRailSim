extends RefCounted
## The rain at a place on the railway, for disruptions that come of the weather. It is the weather
## the player sees (docs/weather.md, "The weather field"): showers and storms of real size that
## drift over the map, a pure function of their preset, their seed, the place and the railway's
## clock. What it is made from is written down as a few numbers (`now()`), which a disruption
## keeps in its place and saves, so it repeats exactly.
##
## Kinds of source: {preset, seed, tuning}: a field over the map; {level}: one weather everywhere
## (a fixed level of the Graphics menu); {storm: [begins, builds, holds, fades (seconds), peak]}:
## drawn for a disruption asked for by name on a dry day. The sky does not show that one.
const WeatherField := preload("res://game/weather_field.gd")
const WeatherState := preload("res://game/weather_state.gd")
static var _fields := {}

## The weather the game has now: `chosen` (options.weather of Disruptions.choose) when given,
## else the journey's.
static func now(chosen: Dictionary = {}) -> Dictionary:
	if not chosen.is_empty(): return chosen.duplicate(true)
	if WeatherState.field != null: return {preset = WeatherState.field.preset, seed = WeatherState.field.seed, tuning = WeatherState.field.tuning.duplicate()}
	return {level = WeatherState.choice if WeatherState.choice in WeatherState.LEVELS else "clear"}

## Whether it can rain anywhere under this weather.
static func can_rain(source: Dictionary) -> bool:
	return source.has("preset") or source.has("storm") or WeatherState.rain_for(source.get("level", "clear")) > 0.0

## 0 dry .. .25 light, .5 medium, .75 heavy .. 1 stormy, as WeatherState.rain. `place`: metres in the
## railway graph's frame (x east, z south).
static func rain(source: Dictionary, place: Vector2, clock: float) -> float:
	if source.has("preset"): return field(source).recent_rain(place, clock, 0.0)
	if source.has("storm"):
		var s: Array = source.storm
		var t: float = clock - s[0]
		return s[4] * clampf(t / s[1], 0.0, 1.0) * clampf((s[1] + s[2] + s[3] - t) / s[3], 0.0, 1.0)
	return WeatherState.rain_for(source.get("level", "clear"))

## The field of a source: the journey's own when it is the same one (its showers are made already).
static func field(source: Dictionary) -> WeatherField:
	var own = WeatherState.field
	if own != null and own.preset == source.preset and own.seed == source.seed and own.tuning == source.get("tuning", {}): return own
	var key := str([source.preset, source.seed, source.get("tuning", {})])
	if not _fields.has(key):
		if _fields.size() > 4: _fields.clear()
		_fields[key] = WeatherField.make(source.preset, int(source.seed), source.get("tuning", {}))
	return _fields[key]

static func words(rain_now: float) -> String:
	if rain_now >= .85: return "a cloudburst"
	if rain_now >= .65: return "heavy rain"
	if rain_now >= .4: return "steady rain"
	return "light rain" if rain_now > .05 else "no rain"
