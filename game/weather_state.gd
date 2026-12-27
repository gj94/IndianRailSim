extends RefCounted
## The weather every presentation system reads (7 Dec 2026, overnight monsoon work).
## Presentation only: never read by the simulation, never changes the railway or timetable.
## The rain/sky code (game/weather_driver.gd, called "Weather" under the game) writes it
## each frame; surfaces, windshields, drips and sound only read it. Static, so any script
## can use it without a node:
##   const WeatherState := preload("res://game/weather_state.gd")
##   var r: float = WeatherState.rain
## docs/weather.md describes the levels and how each field moves.

## The level the weather reads as now, as game/weather.gd names it. With a fixed choice it
## is the player's choice (Graphics -> Weather); in "Monsoon (changing)" it follows the
## passing showers (overcast in a lull, light .. stormy in a shower).
const LEVELS := ["clear", "hazy", "overcast", "light", "medium", "heavy", "stormy"]
static var level := "clear"
## The player's choice itself: one of LEVELS, or "changing" (added 8 Dec 2026).
static var choice := "clear"

## Rain rate now, 0 (dry) .. 1 (stormy downpour). Light about .25, medium .5, heavy .75.
## Eases between levels and, in changing weather, rises and falls with passing showers.
static var rain := 0.0
## Wind at ground level, metres a second, world x/z; gust 0..1 is the current gust on top.
static var wind := Vector2.ZERO
static var gust := 0.0
## How wet surfaces are, 0..1: rises within a minute or two of rain, dries over many minutes.
static var wetness := 0.0
## Standing water, 0..1: lags wetness (puddles need a while of rain to form, longer to go).
static var puddles := 0.0
## How soaked the soil is, 0..1 (tens of minutes to fill, hours to go): the ground's memory of the rain.
static var soil := 0.0
## Extra darkening of the sky and scene by cloud, 0..1 (on top of the day-night light).
static var darkness := 0.0
## Lightning strikes: producers append {at = Time.get_ticks_msec(), distance = metres,
## direction = Vector2 (unit, world x/z, from the camera), brightness = 0..1}. Consumers keep
## the last `at` they handled; entries older than 30 s are dropped by the producer.
## The writer adds `bolt` (true when a channel to the ground shows, false for sheet
## lightning inside the cloud).
static var lightning := []
## The lightning flash lighting the scene this frame, 0..1 (added 8 Dec 2026): windshield
## drops and wet surfaces may glint with it. Already applied to the sky, the rain and the
## scene's light; readers only add their own reflections.
static var flash := 0.0
## How far the camera is out of the rain, 0 in the open .. 1 inside a tunnel (added 8 Dec
## 2026; eased over about a second). Rain on a windshield and its sound stop in a tunnel.
static var shelter := 0.0
## The cab's wipers (the windshield code writes, sound reads): mode "off" / "intermittent" /
## "slow" / "fast", and phase 0..1 through the current stroke (0 and 1 at rest at the bottom).
static var wiper_mode := "off"
static var wiper_phase := 0.0
## The weather over the whole map (8 Dec 2026, docs/weather.md "The weather field"): the
## run's game/weather_field.gd (a WeatherField), or null with a fixed level (one weather
## everywhere). The fields above are the weather AT THE CAMERA, sampled from it.
static var field = null
## The camera's map place the state was sampled at (the field's frame: metres, x east, z south).
static var place := Vector2.ZERO
## Cloud overhead, 0..1 (with a fixed level, the level's cumulus coverage).
static var cover := 0.0
## The rain the cloud overhead would bring, 0..1: ahead of a shower it rises before `rain`
## does (the light fades first). Equals the level's rain with a fixed level.
static var cloud := 0.0
## Lightning likelihood overhead, 0..1 (the field's `storm`; 0 with a fixed level).
static var storm := 0.0
## A mature storm's deep cloud overhead, 0..1 (added 8 Dec 2026): it takes the light past the
## Stormy level towards deep dusk at noon (WeatherField STORM GLOOM: darkness to .94, sun to
## .005, ambient to .30 at 1; the writer's look already carries it). 0 with a fixed level.
static var gloom := 0.0
## The field's cells near the camera, published by the writer a couple of times a second
## from a worker thread: WeatherField.cells_near(place, cells_clock, CELLS_REACH). A new
## Array each time, never changed after; empty with a fixed level. Read it rather than
## sampling the field again.
static var cells: Array = []
static var cells_clock := 0.0
## Grows whenever level changes, so readers can rebuild what depends on it.
static var revision := 0

static func set_level(name: String) -> void:
	if name == level: return
	level = name if name in LEVELS else "clear"
	revision += 1

## Target rain rate for a level (the producer eases `rain` towards it).
static func rain_for(name: String) -> float:
	return {"light": .25, "medium": .5, "heavy": .75, "stormy": 1.0}.get(name, 0.0)
