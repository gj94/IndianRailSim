extends RefCounted
## The weather over the whole map (game/weather_field.gd, docs/weather.md "The weather field").
const WeatherField := preload("res://game/weather_field.gd")
const WeatherState := preload("res://game/weather_state.gd")

## Places along the railway (the field's frame): Kozhikode, Shoranur, Palakkad, Ernakulam,
## Alappuzha, Kollam, Trivandrum, Nilambur.
const PLACES := [Vector2(-56880, -141800), Vector2(-3654, -87917), Vector2(36225, -92115), Vector2(-580, -822),
	Vector2(3020, 52787), Vector2(34994, 118944), Vector2(72175, 163182), Vector2(-4707, -144661)]

func test_the_same_preset_seed_and_clock_give_the_same_weather():
	var a := WeatherField.make("changing", 1234)
	var b := WeatherField.make("changing", 1234)
	for t in [0.0, 3600.0, 50000.0, 200000.0]:
		for p in PLACES:
			var x := a.sample(p, t); var y := b.sample(p, t)
			if x.rain != y.rain or x.cover != y.cover or x.wind != y.wind: return "differs at %s %s" % [p, t]
	if a.cells_near(PLACES[3], 40000.0).size() != b.cells_near(PLACES[3], 40000.0).size(): return "cells differ"
	return true

func test_seeds_differ():
	var a := WeatherField.make("changing", 1); var b := WeatherField.make("changing", 2)
	var same := 0
	for t in range(0, 86400, 3600):
		if a.grid(Vector2(-60000, -150000), Vector2(130000, 200000), 20, 35, t) == b.grid(Vector2(-60000, -150000), Vector2(130000, 200000), 20, 35, t): same += 1
	return true if same < 3 else "two seeds gave the same map %d hours of 24" % same

func test_cells_have_real_sizes_and_lives_and_move_with_the_monsoon():
	var f := WeatherField.make("changing", 77)
	var cells := f.cells_near(Vector2(0, 0), 43200.0, 400000.0)
	if cells.size() < 20: return "only %d cells over the map in an active monsoon" % cells.size()
	var showers := 0
	for c in cells:
		# Its size as a disc of the same area (the true shape is drawn out and ragged).
		var across := 2.0 * sqrt(c.length * c.width)
		if across < 2600.0 or across > 40000.0: return "a cell %.0f m across" % across
		if c.radius < c.length or c.radius > c.length * 1.5: return "the bounding radius %.0f does not hold the shape %.0f" % [c.radius, c.length]
		if c.top < 10000.0:
			showers += 1
			if across > 20000.0: return "a shower %.0f km across" % (across * .001)
		var v: Vector2 = c.velocity
		if v.length() < 2.0 or v.length() > 15.0: return "drift %.1f m/s" % v.length()
		if v.x <= 0.0 or v.y >= 0.0: return "a monsoon cell moving %s, not towards the north-east" % v
	if showers < cells.size() / 2: return "more storms than showers"
	# A cell moves: the same id, further on a few minutes later; and it dies within its life.
	var c0: Dictionary = cells[0]
	var later := f.cells_near(c0.centre, 43200.0 + 600.0, 400000.0)
	var found := false
	for c in later:
		if c.id == c0.id:
			found = true
			var moved: float = (c.centre - c0.centre).length()
			if moved < 600.0 * 1.5 or moved > 600.0 * 16.0: return "moved %.0f m in ten minutes" % moved
	if not found and c0.age < .8: return "a young cell vanished"
	var gone := f.cells_near(c0.centre, 43200.0 + WeatherField.MAX_LIFE * 1.3, 400000.0)
	for c in gone:
		if c.id == c0.id: return "a cell outlived the longest life"
	return true

func test_showers_last_twenty_to_sixty_minutes_and_storms_longer():
	var f := WeatherField.make("changing", 5)
	var cells := f._alive(40000.0, 40000.0)
	var n := cells.size() / WeatherField.STRIDE
	if n < 10: return "too few cells"
	for i in n:
		var o := i * WeatherField.STRIDE
		var life := cells[o + WeatherField.C_LIFE]
		var storm := cells[o + WeatherField.C_TOP] >= 10000.0
		if not storm and (life < 1200.0 or life > 3600.0): return "a shower lived %.0f min" % (life / 60.0)
		if storm and (life < 3600.0 or life > WeatherField.MAX_LIFE): return "a storm lived %.0f min" % (life / 60.0)
	return true

func test_more_showers_over_the_ghats_than_on_the_coast():
	var f := WeatherField.make("changing", 9)
	var coast := 0.0; var ghats := 0.0
	for t in range(0, 86400 * 3, 1800):
		coast += f.sample(Vector2(-580, -822), t).rain + f.sample(Vector2(3020, 52787), t).rain
		ghats += f.sample(Vector2(36225, -92115), t).rain + f.sample(Vector2(-4707, -144661), t).rain
	return true if ghats > coast * 1.1 else "ghats %.2f coast %.2f" % [ghats, coast]

func test_a_cell_has_cloud_wind_drops_rain_and_core_in_that_order():
	# Drive at 110 km/h straight through the middle of a mature shower, towards its front.
	var f := WeatherField.make("changing", 31)
	var cell := _mature_cell(f, 43200.0)
	if cell.is_empty(): return "no mature cell"
	var run := _run_through(f, cell, 43200.0)
	var first := {}
	for s in run:
		for key in ["cloud", "gust", "rain", "steady", "core"]:
			if first.has(key): continue
			var hit := false
			match key:
				"cloud": hit = s.cloud > .15
				"gust": hit = s.gust > .25
				"rain": hit = s.rain > .02
				"steady": hit = s.rain > .25 * cell.rain
				"core": hit = s.rain > .9 * cell.rain
			if hit: first[key] = s.t
	for key in ["cloud", "gust", "rain", "steady", "core"]:
		if not first.has(key): return "never reached %s (%s)" % [key, first]
	if not (first.cloud < first.rain and first.gust < first.rain and first.rain < first.steady and first.steady <= first.core):
		return "out of order: %s" % first
	if first.rain - first.cloud < 20.0: return "the cloud came only %.0f s before the drops" % (first.rain - first.cloud)
	return true

func test_no_jumps_driving_into_a_storm_at_110():
	for seed in [31, 32, 33]:
		var f := WeatherField.make("stormy_night", seed)
		var cell := _mature_cell(f, 82800.0)
		if cell.is_empty(): return "no mature cell"
		var run := _run_through(f, cell, 82800.0)
		for i in range(1, run.size()):
			var a: Dictionary = run[i - 1]; var b: Dictionary = run[i]
			var dt: float = b.t - a.t
			for key in ["rain", "cloud", "cover", "darkness", "gust"]:
				if absf(b[key] - a[key]) / dt > .08: return "%s jumped %.3f in %.1f s (seed %d)" % [key, absf(b[key] - a[key]), dt, seed]
			if (b.wind - a.wind).length() / dt > .8: return "wind jumped %.2f m/s in a second" % (b.wind - a.wind).length()
	return true

func test_driving_round_a_ragged_rim_the_rain_comes_and_goes_smoothly():
	var tried := 0
	for seed in [31, 32, 33, 34]:
		var f := WeatherField.make("changing", seed)
		var cell := _mature_cell(f, 43200.0)
		if cell.is_empty(): continue
		tried += 1
		var v: Vector2 = cell.velocity
		var dir := v.normalized(); var side := Vector2(dir.y, -dir.x)
		var rim := 2.0 * PI * sqrt((cell.length * cell.length + cell.width * cell.width) * .5) * .85
		var turn := TAU * (110.0 / 3.6) / rim # radians a second round the cell
		var on := 0; var raining := false; var last := -1.0
		for k in int(TAU / turn):
			var t: float = 43200.0 + k
			var phi := turn * k
			var p: Vector2 = cell.centre + v * k + dir * cos(phi) * cell.length * .85 + side * sin(phi) * cell.width * .85
			var r: float = f.sample(p, t).rain
			if last >= 0.0 and absf(r - last) > .08: return "the rain jumped %.3f in a second round the rim (seed %d)" % [absf(r - last), seed]
			last = r
			if not raining and r > .04: raining = true; on += 1
			elif raining and r < .01: raining = false
		if on < 2: return "round the rim the rain came only %d times (seed %d): the rim is not ragged" % [on, seed]
	return true if tried >= 2 else "no mature cells"

func test_presets_differ_on_the_map():
	var maps := {}
	for p in WeatherField.presets():
		var f := WeatherField.make(p.id, 4)
		var total := PackedFloat32Array(); total.resize(19 * 35)
		for h in range(0, 24, 3):
			var g := f.grid(Vector2(-60000, -150000), Vector2(130000, 200000), 19, 35, h * 3600.0)
			for k in g.size(): total[k] += g[k]
		maps[p.id] = total
	var ids := maps.keys()
	for i in ids.size():
		for j in range(i + 1, ids.size()):
			var a: PackedFloat32Array = maps[ids[i]]; var b: PackedFloat32Array = maps[ids[j]]
			var diff := 0.0; var size := 0.0
			for k in a.size(): diff += absf(a[k] - b[k]); size += a[k] + b[k]
			if diff < .25 * size * .5: return "%s and %s look alike (%.1f of %.1f)" % [ids[i], ids[j], diff, size]
	var wet := 0.0; var dry := 0.0
	for k in (maps.widespread as PackedFloat32Array).size(): wet += maps.widespread[k]; dry += maps["break"][k]
	return true if wet > dry * 4.0 else "widespread %.1f break %.1f" % [wet, dry]

func test_recent_rain_and_ground_follow_the_rain_there():
	var f := WeatherField.make("changing", 31)
	var cell := _mature_cell(f, 43200.0)
	var under: Vector2 = cell.centre
	var r := f.recent_rain(under, 43200.0, 1200.0)
	if r < .1: return "recent rain under a mature shower %.2f" % r
	var g := f.ground(under, 43200.0)
	if g.x < .5: return "the ground under a shower is dry (%s)" % g
	# Far out to sea upwind and long ago: dry.
	if f.recent_rain(under + Vector2(0, 0), 43200.0 - 20 * 86400.0, 600.0) < 0.0: return "negative"
	return true

func test_save_round_trip_and_old_saves():
	var f := WeatherField.make("coast", 98765)
	var data := f.to_save()
	var back := WeatherField.from_save(JSON.parse_string(JSON.stringify(data)))
	if back.preset != "coast" or back.seed != 98765: return "round trip %s" % back.to_save()
	for p in PLACES:
		if back.sample(p, 30000.0).rain != f.sample(p, 30000.0).rain: return "weather changed after a load"
	var old := WeatherField.from_save({})
	if old == null or old.preset != "changing": return "an old save without weather"
	return true

func test_safe_and_quick_from_worker_threads():
	var f := WeatherField.make("widespread", 3)
	var results := PackedFloat64Array(); results.resize(8)
	var task := WorkerThreadPool.add_group_task(func(i: int): results[i] = f.sample(PLACES[i], 50000.0 + i).rain, 8)
	WorkerThreadPool.wait_for_group_task_completion(task)
	for i in 8:
		if absf(results[i] - f.sample(PLACES[i], 50000.0 + i).rain) > 1e-6: return "a worker saw other weather"
	var began := Time.get_ticks_usec()
	for i in 50: f.sample(PLACES[i % 8], 50000.0 + i)
	var each := (Time.get_ticks_usec() - began) / 50.0
	return true if each < 4000.0 else "a sample costs %.0f us" % each

## A mature cell (age .35-.55) near the middle of the map at `clock`, or {}.
func _mature_cell(f, clock: float) -> Dictionary:
	for c in f.cells_near(Vector2(20000, 0), clock, 300000.0):
		if c.age > .35 and c.age < .5 and c.rain > .4 and c.radius > 3000.0: return c
	return {}

## Samples once a second along a straight 110 km/h run through the centre of `cell`, from
## five radii behind it (by its motion) to the centre, the field moving on as we go.
func _run_through(f, cell: Dictionary, start_clock: float) -> Array:
	var v: Vector2 = cell.velocity
	var dir := v.normalized()
	var speed := 110.0 / 3.6
	var out := []
	# Start ahead of the cell (where its front is going) and drive back into it.
	var radius: float = cell.radius
	var total := radius * 4.0 / (speed + v.length())
	for k in int(total):
		var t: float = start_clock - total + k
		var centre: Vector2 = cell.centre + v * (t - start_clock)
		var p: Vector2 = centre + dir * (radius * 4.0 - (speed + v.length()) * k)
		var s: Dictionary = f.sample(p, t)
		s.t = float(k)
		out.append(s)
	return out

# ---------------------------------------------------------------- the writer (game/weather_driver.gd)

const Weather := preload("res://game/weather.gd")

class Stand extends Node:
	var wv = null
	var world = null
	var cam: Camera3D = null
	var tv = null
	var paused := false
	var time_scale := 1
	var _resume := {}

class Clock extends RefCounted:
	var now := 43200.0
	func clock_seconds() -> float: return now

func _stand(clock: float, at: Vector2, resume: Dictionary = {}) -> Stand:
	var game := Stand.new()
	game.world = Clock.new(); game.world.now = clock
	game._resume = resume
	game.cam = Camera3D.new()
	game.add_child(game.cam)
	Engine.get_main_loop().root.add_child(game)
	game.cam.global_position = Vector3(at.x, 10.0, at.y)
	return game

func _reset() -> void:
	WeatherState.field = null; WeatherState.cells = []
	WeatherState.set_level("clear"); WeatherState.choice = "clear"; WeatherState.rain = 0.0
	WeatherState.wetness = 0.0; WeatherState.puddles = 0.0; WeatherState.darkness = 0.0; WeatherState.cover = 0.0

## Steps the writer `frames` frames of `dt`, the railway clock with it, the camera moving at
## `velocity` (m/s, map frame); returns per-frame records and the main-thread cost.
## `sync`: every worker sampling is delivered in the frame it was asked for (deterministic).
func _drive(game: Stand, driver, frames: int, dt: float, velocity: Vector2, sync: bool = false) -> Dictionary:
	var out := []
	var costs := PackedInt64Array()
	for i in frames:
		game.world.now += dt
		game.cam.global_position += Vector3(velocity.x, 0.0, velocity.y) * dt
		driver._process(dt)
		costs.append(driver.cost_us)
		out.append({t = i * dt, rain = WeatherState.rain, darkness = WeatherState.darkness, cover = WeatherState.cover,
			cloud = WeatherState.cloud, wind = WeatherState.wind.length(), gust = WeatherState.gust, wet = WeatherState.wetness})
		if sync: driver._finish_task(true)
		elif i % 8 == 0: OS.delay_usec(1500) # let the worker run, as frames do
	return {frames = out, costs = costs}

func test_the_writer_drives_into_a_shower_without_steps():
	# Deterministic: fixed frame steps, every worker sampling delivered in the frame it was
	# asked for. Several showers, each driven into at 110 km/h from ahead of it.
	var worst := {}
	for seed in [31, 47, 58, 64]:
		var result: Variant = _drive_into(seed, worst)
		if result is String: return result
	print("WEATHER FIELD drive-in, largest change in a second: ", worst)
	return true

func _drive_into(seed: int, worst: Dictionary):
	var field := WeatherField.make("changing", seed)
	var clock := 43200.0
	var cell := _mature_cell(field, clock)
	if cell.is_empty(): return true
	var v: Vector2 = cell.velocity
	var dir := v.normalized()
	var speed := 110.0 / 3.6
	var radius: float = cell.radius
	var seconds := radius * 4.0 / (speed + v.length())
	var start_clock := clock - seconds
	var start: Vector2 = cell.centre + v * (start_clock - clock) + dir * radius * 4.0
	var game := _stand(start_clock, start, {session = {weather = {preset = "changing", seed = seed, version = 1}}})
	Weather.apply(game, "changing", {begin = 300.0, end = 2200.0})
	var driver = game.get_node("Weather")
	driver._finish_task(true) # the first sampling (on a worker; the journey is still loading then)
	var failure := ""
	if driver.first_sample_ms < 0.0: failure = "the first sampling did not come"
	if WeatherState.field == null or WeatherState.field.seed != seed: failure = "the resumed seed was not taken"
	var run := _drive(game, driver, int(seconds * 30.0), 1.0 / 30.0, -dir * speed, true)
	game.queue_free()
	_reset()
	if not failure.is_empty(): return failure
	var frames: Array = run.frames
	var first := {}
	for f in frames:
		if not first.has("dark") and f.darkness > frames[0].darkness + .1: first.dark = f.t
		if not first.has("wind") and f.gust > .2: first.wind = f.t
		if not first.has("drops") and f.rain > .02: first.drops = f.t
		if not first.has("steady") and f.rain > .25: first.steady = f.t
	for key in ["dark", "drops", "steady"]:
		if not first.has(key): return "seed %d: never %s: %s (last %s)" % [seed, key, first, frames[-1]]
	if not (first.dark < first.drops and first.drops < first.steady): return "seed %d: out of order %s" % [seed, first]
	if first.has("wind") and first.wind > first.drops + 5.0: return "seed %d: the wind rose after the drops %s" % [seed, first]
	# No steps: over any second, nothing moves more than a smooth shower moves it.
	for i in range(30, frames.size()):
		var a: Dictionary = frames[i - 30]; var b: Dictionary = frames[i]
		for key in ["rain", "darkness", "cover", "cloud"]:
			var moved := absf(b[key] - a[key])
			worst[key] = maxf(float(worst.get(key, 0.0)), moved)
			if moved > .12: return "seed %d: %s moved %.3f in a second at %.1f s" % [seed, key, moved, b.t]
	return true

func test_a_load_keeps_the_weather_and_new_journeys_differ():
	var place := Vector2(36225, -92115)
	var a := _stand(50000.0, place)
	Weather.apply(a, "scattered", {begin = 300.0, end = 2200.0})
	var saved: Dictionary = WeatherState.field.to_save()
	var first_seed: int = WeatherState.field.seed
	a.queue_free()
	# A new journey: another seed.
	var b := _stand(50000.0, place)
	Weather.apply(b, "scattered", {begin = 300.0, end = 2200.0})
	var second_seed: int = WeatherState.field.seed
	# The first journey loaded (the session's weather, as main.gd resumes it): the same field.
	var c := _stand(50000.0, place, {session = {weather = JSON.parse_string(JSON.stringify(saved))}})
	Weather.apply(c, "scattered", {begin = 300.0, end = 2200.0})
	var loaded_seed: int = WeatherState.field.seed
	var loaded_rain: float = WeatherState.field.sample(place, 50000.0).rain
	# Restored after the writer started (game/save_load.gd restore_view).
	var d_driver = b.get_node("Weather")
	d_driver.restore(saved)
	var restored_seed: int = WeatherState.field.seed
	# An old save without weather: a fresh seed.
	var e := _stand(50000.0, place, {session = {}})
	Weather.apply(e, "scattered", {begin = 300.0, end = 2200.0})
	var old_ok: bool = WeatherState.field != null
	for g in [b, c, e]: g.queue_free()
	_reset()
	if first_seed == second_seed: return "two new journeys had the same seed"
	if loaded_seed != first_seed or restored_seed != first_seed: return "a load changed the weather (%d %d %d)" % [first_seed, loaded_seed, restored_seed]
	if absf(loaded_rain - WeatherField.make("scattered", first_seed).sample(place, 50000.0).rain) > 1e-9: return "different rain after a load"
	return true if old_ok else "an old save had no weather"

func test_fixed_levels_have_no_field():
	var game := _stand(50000.0, Vector2.ZERO)
	Weather.apply(game, "changing", {begin = 300.0, end = 2200.0})
	var had: bool = WeatherState.field != null
	Weather.apply(game, "medium", {begin = 300.0, end = 2200.0})
	var driver = game.get_node("Weather")
	for i in 10: driver._process(.1)
	var gone: bool = WeatherState.field == null and WeatherState.cells.is_empty()
	game.queue_free()
	_reset()
	return true if had and gone else "field %s, after a fixed level %s" % [had, gone]

func test_the_ground_is_as_wet_as_the_rain_there_made_it():
	# Arriving under a shower from a dry place: the wetness eases up over seconds, not at once.
	var field := WeatherField.make("changing", 31)
	var cell := _mature_cell(field, 43200.0)
	var game := _stand(43200.0, cell.centre + Vector2(0, 80000), {session = {weather = {preset = "changing", seed = 31}}})
	Weather.apply(game, "changing", {begin = 300.0, end = 2200.0})
	var driver = game.get_node("Weather")
	var dry := WeatherState.wetness
	driver._f_ground = field.ground(cell.centre, 43200.0) # as the worker would give, arrived
	driver._process(1.0 / 30.0)
	var one_frame := WeatherState.wetness
	for i in 900: driver._f_ground = field.ground(cell.centre, 43200.0); driver._wet(1.0 / 30.0, 0.0)
	var later := WeatherState.wetness
	driver._finish_task(true)
	game.queue_free()
	_reset()
	var want: float = field.ground(cell.centre, 43200.0).x
	if one_frame - dry > .1: return "the wetness snapped (%f -> %f)" % [dry, one_frame]
	return true if absf(later - want) < .05 else "after thirty seconds %f, the place's %f" % [later, want]

func test_showers_pass_over_a_standing_train():
	var f := WeatherField.make("changing", 12)
	var passes := 0; var raining := false
	for m in range(0, 12 * 60, 2):
		var r: float = f.sample(Vector2(36225, -92115), 30000.0 + m * 60.0).rain
		if not raining and r > .3: raining = true; passes += 1
		elif raining and r < .02: raining = false
	return true if passes >= 2 else "only %d showers in twelve hours at Palakkad in an active monsoon" % passes

func test_the_development_launcher_takes_a_preset_and_a_seed():
	var Dev := preload("res://game/dev_launch.gd")
	var Driver := preload("res://game/weather_driver.gd")
	for p in WeatherField.presets():
		var parsed := Dev.parse(["--dev-weather=" + p.id])
		if not parsed.get("ok", false): return "--dev-weather=%s refused: %s" % [p.id, parsed]
	var seeded := Dev.parse(["--dev-weather=coast:777"])
	if not seeded.get("ok", false) or seeded.request.weather != "coast" or seeded.request.weather_seed != 777: return "a preset with a seed: %s" % seeded
	if Dev.parse(["--dev-weather=medium:3"]).get("ok", true): return "a fixed level took a seed"
	if Dev.parse(["--dev-weather=coast:x"]).get("ok", true): return "a seed that is not a number was taken"
	var options := preload("res://game/graphics_options.gd").new()
	Dev.graphics(options, seeded.request)
	var game := _stand(50000.0, Vector2.ZERO)
	Weather.apply(game, options.values.weather, {begin = 300.0, end = 2200.0})
	var field = WeatherState.field
	game.queue_free()
	Driver.dev_seed = -1
	_reset()
	if options.values.weather != "coast": return "the run's weather is %s" % options.values.weather
	return true if field != null and field.preset == "coast" and field.seed == 777 else "the journey's field %s" % (field.to_save() if field != null else null)

func test_the_menu_lists_the_levels_then_the_presets():
	var want: Array = Weather.FIXED.duplicate()
	var labels: Array = ["Clear","Humid haze","Overcast","Light rain","Medium rain","Heavy rain","Stormy"]
	for p in WeatherField.presets(): want.append(p.id); labels.append(p.name)
	if Weather.NAMES != want: return "Weather.NAMES %s, want %s" % [Weather.NAMES, want]
	if Weather.LABELS != labels: return "Weather.LABELS %s, want %s" % [Weather.LABELS, labels]
	if Weather.canonical("changing") != "changing" or not Weather.is_field("changing"): return "changing is not the Active monsoon preset"
	return true

func test_seeds_in_order_dev_save_handed_random():
	var Driver := preload("res://game/weather_driver.gd")
	var place := Vector2.ZERO
	var failure := ""
	# Handed in between journeys: the next journey takes it, the one after draws its own.
	Driver.hand_seed(4242)
	var a := _stand(50000.0, place)
	Weather.apply(a, "scattered", {begin = 300.0, end = 2200.0})
	if WeatherState.field.seed != 4242 or Driver.run_seed() != 4242: failure = "a handed-in seed was not taken (%d)" % WeatherState.field.seed
	a.free()
	var b := _stand(50000.0, place)
	Weather.apply(b, "scattered", {begin = 300.0, end = 2200.0})
	if failure.is_empty() and WeatherState.field.seed == 4242: failure = "a handed-in seed was taken twice"
	# Mid-journey with a field: the run keeps its seed.
	var own: int = WeatherState.field.seed
	Driver.hand_seed(99)
	Weather.apply(b, "coast", {begin = 300.0, end = 2200.0})
	if failure.is_empty() and (WeatherState.field.seed != own or WeatherState.field.preset != "coast"): failure = "a run with a field lost its seed"
	b.free()
	# A run on a fixed level: the previewed seed is handed in, the preset chosen takes it.
	var c := _stand(50000.0, place)
	Weather.apply(c, "medium", {begin = 300.0, end = 2200.0})
	var fixed_seed := Driver.run_seed()
	if failure.is_empty() and fixed_seed < 0: failure = "a fixed-level run has no seed"
	Driver.hand_seed(5151)
	Weather.apply(c, "ghat_storms", {begin = 300.0, end = 2200.0})
	if failure.is_empty() and WeatherState.field.seed != 5151: failure = "the previewed seed was not taken mid-journey (%d)" % WeatherState.field.seed
	c.free()
	# A save's seed beats a handed one; the development launcher's beats both.
	Driver.hand_seed(1)
	var d := _stand(50000.0, place, {session = {weather = {seed = 2}}})
	Weather.apply(d, "changing", {begin = 300.0, end = 2200.0})
	if failure.is_empty() and WeatherState.field.seed != 2: failure = "a save's seed lost to a handed one"
	d.free()
	Driver.dev_seed = 3
	var e := _stand(50000.0, place, {session = {weather = {seed = 2}}})
	Weather.apply(e, "changing", {begin = 300.0, end = 2200.0})
	if failure.is_empty() and WeatherState.field.seed != 3: failure = "the development seed lost"
	e.free()
	Driver.dev_seed = -1
	Driver._handed = -1
	_reset()
	return true if failure.is_empty() else failure

func test_widespread_rain_is_rain_nearly_everywhere_and_lightning_is_rare():
	var f := WeatherField.make("widespread", 7)
	var places := [Vector2(-580, -822), Vector2(3020, 52787), Vector2(34994, 118944), Vector2(72175, 163182), Vector2(-56880, -141800), Vector2(25547, 40739), Vector2(36225, -92115)]
	var wet := 0; var n := 0; var shadow := 0; var m := 0
	for t in range(0, 86400, 1200):
		for p in places:
			n += 1
			if f.sample(p, 86400.0 + t).rain >= .05: wet += 1
		m += 1
		if f.sample(Vector2(73221, -113801), 86400.0 + t).rain >= .05: shadow += 1
	if wet < n * .4: return "widespread rain fell only %d%% of the time along the line" % (wet * 100 / n)
	if shadow * n >= wet * m: return "Coimbatore, in the rain shadow, was as wet as the coast"
	# Lightning: at most a couple of electric cells over the map at once in the monsoon presets.
	for id in ["scattered", "changing", "coast", "widespread"]:
		var g := WeatherField.make(id, 42)
		for h in range(0, 24, 3):
			var count := 0
			for c in g.cells_near(Vector2(30000, 20000), 86400.0 + h * 3600.0, 300000.0):
				if c.storm >= .35: count += 1
			if count > 6: return "%s: %d cells with lightning at %02d:00" % [id, count, h]
	return true

func test_the_fast_grid_and_ground_give_what_sample_gives():
	# grid() works cell by cell over only the reach of each rim; it must equal sample() point by
	# point, and ground() must equal the one-minute steps of the rain sampled there.
	for id in ["widespread", "coast", "changing"]:
		var f := WeatherField.make(id, 7)
		var from := Vector2(-90000, -180000); var to := Vector2(150000, 220000)
		var clock := 86400.0 + 9.5 * 3600.0
		var g := f.grid(from, to, 120, 200, clock)
		var wet := 0
		for k in 240:
			var col := (k * 37) % 120; var row := (k * 53) % 200
			var place := from + Vector2((col + .5) * 2000.0, (row + .5) * 2000.0)
			var want: float = f.sample(place, clock).rain
			if absf(g[row * 120 + col] - want) > 1e-4: return "%s grid %.5f, sample %.5f at %s" % [id, g[row * 120 + col], want, place]
			if want > .05: wet += 1
		if wet < 10: return "%s: too few wet points to compare (%d)" % [id, wet]
		for k in 6:
			var place := Vector2(-60000 + k * 30000, -140000 + k * 60000)
			var got := f.ground(place, clock)
			var windows := PackedFloat64Array()
			var cells := f._touching(place, clock - 10800.0, clock, windows)
			var state := Vector2.ZERO
			var t := clock - 10800.0
			while t < clock - .5:
				state = WeatherField.ground_step(state, WeatherField._rain_at(place, t + 30.0, cells), 60.0, WeatherField._night(t))
				t += 60.0
			if got.distance_to(state) > 1e-5: return "%s ground %s, one-minute steps %s" % [id, got, state]
	return true

func test_the_light_ahead_of_a_shower_fades_moderately_and_rain_looks_as_its_level():
	var Driver := preload("res://game/weather_driver.gd")
	var d = Driver.new()
	WeatherState.field = WeatherField.make("coast", 1)
	var failure := ""
	# (a) Under rain, the fixed level of that rain.
	for name in ["light", "medium", "heavy", "stormy"]:
		var want: Dictionary = Weather.PRESETS[name]
		var got: Dictionary = d._field_look(want.rain, minf(1.0, want.rain * 1.2), 1.0)
		if absf(got.dark - want.dark) > .005 or absf(got.sun - want.sun) > .005: failure = "%s rain looks dark %.2f sun %.2f, the level %.2f %.2f" % [name, got.dark, got.sun, want.dark, want.sun]
	# (b) Full cover alone is Overcast; the cloud of rain on its way fades it, at most to
	# between Light and Medium.
	var still: Dictionary = d._field_look(0.0, 0.0, 1.0)
	if absf(still.dark - Weather.PRESETS.overcast.dark) > .005 or absf(still.sun - Weather.PRESETS.overcast.sun) > .005: failure = "full cover alone %s" % still
	var ahead: Dictionary = d._field_look(0.0, 1.0, 1.0)
	if not (ahead.dark > still.dark + .1 and ahead.dark < Weather.PRESETS.medium.dark and ahead.sun > Weather.PRESETS.medium.sun): failure = "just before a storm's drops dark %.2f sun %.2f" % [ahead.dark, ahead.sun]
	# (c) Continuous into the rain.
	var last := -1.0
	for k in 101:
		var rain := k * .01
		var look: Dictionary = d._field_look(rain, maxf(rain, .9), 1.0)
		if last >= 0.0 and absf(look.dark - last) > .02: failure = "darkness jumped at rain %.2f" % rain
		last = look.dark
	d.free()
	_reset()
	return true if failure.is_empty() else failure

## The darkest storm cell of a severe-thunderstorm afternoon (its gloom at its peak), or {}.
func _peak_storm(f, clock: float) -> Dictionary:
	var best := {}
	for c in f.cells_near(Vector2(20000, -20000), clock, 300000.0):
		if c.gloom > .8 and (best.is_empty() or c.gloom > best.gloom): best = c
	return best

func test_a_peak_storm_darkens_noon_before_its_rain_and_lifts_behind():
	var f := WeatherField.make("severe", 21)
	var clock := 86400.0 + 16.0 * 3600.0
	var cell := _peak_storm(f, clock)
	if cell.is_empty(): return "no peak storm in a severe afternoon"
	# Driving at 110 km/h into it from ahead, through the writer, every sampling in its frame.
	var v: Vector2 = cell.velocity
	var dir := v.normalized()
	var speed := 110.0 / 3.6
	var radius: float = cell.radius
	var seconds := radius * 2.5 / (speed + v.length())
	var start_clock := clock - seconds
	var start: Vector2 = cell.centre + v * (start_clock - clock) + dir * radius * 2.5
	var game := _stand(start_clock, start, {session = {weather = {preset = "severe", seed = 21, version = 1}}})
	Weather.apply(game, "severe", {begin = 300.0, end = 2200.0})
	var driver = game.get_node("Weather")
	driver._finish_task(true)
	var run := _drive(game, driver, int(seconds * 30.0), 1.0 / 30.0, -dir * speed, true)
	game.queue_free()
	_reset()
	var frames: Array = run.frames
	var deepest := 0.0; var dark_at := -1.0; var core_at := -1.0
	var profile := ""
	for i in frames.size():
		var fr: Dictionary = frames[i]
		deepest = maxf(deepest, fr.darkness)
		if dark_at < 0.0 and fr.darkness > .6: dark_at = fr.t
		if core_at < 0.0 and fr.rain > .5: core_at = fr.t
		if i % 1800 == 0 or (i % 300 == 0 and fr.darkness > .3): profile += " %.0fs %.2f/%.2f" % [fr.t, fr.darkness, fr.rain]
		if i >= 30 and absf(fr.darkness - frames[i - 30].darkness) > .12: return "darkness jumped %.3f in a second at %.0f s" % [absf(fr.darkness - frames[i - 30].darkness), fr.t]
	print("WEATHER FIELD peak storm at 110 km/h (s darkness/rain):", profile)
	if deepest < .85: return "the core of a peak storm only %.2f dark" % deepest
	if dark_at < 0.0 or (core_at >= 0.0 and dark_at > core_at - 20.0): return "the dark (%.0f s) did not come before the core's rain (%.0f s)" % [dark_at, core_at]
	# Standing still where it passes: dark comes, deepens, lifts, with no steps.
	var place: Vector2 = cell.centre # its core is over here at `clock`: watch from an hour before
	var last := -1.0; var peak := 0.0; var lifted := false; var standing := ""
	var dark_first := -1; var rain_first := -1
	for k in 1080: # three hours, every 10 s
		var t := clock - 3600.0 + k * 10.0
		var s: Dictionary = f.sample(place, t)
		var d: float = s.darkness
		if last >= 0.0 and absf(d - last) > .1: return "standing, darkness jumped %.3f in 10 s" % absf(d - last)
		last = d; peak = maxf(peak, d)
		if dark_first < 0 and d > .6: dark_first = k
		if rain_first < 0 and s.rain > .5: rain_first = k
		if peak > .8 and d < .5: lifted = true
		if k % 30 == 0: standing += " %dmin %.2f/%.2f" % [k / 6, d, s.rain]
	print("WEATHER FIELD peak storm passing a standing train (min darkness/rain):", standing, "  dark >.6 at %d min, rain >.5 at %d min" % [dark_first / 6, rain_first / 6])
	if rain_first >= 0 and dark_first >= rain_first: return "standing, the rain came before the dark"
	if peak < .8: return "standing, the storm only %.2f dark" % peak
	return true if lifted else "the dark did not lift behind the storm"

func test_storm_gloom_leaves_showers_sheets_and_the_levels_alone():
	for id in ["changing", "coast", "widespread", "scattered"]:
		var f := WeatherField.make(id, 7)
		for c in f.cells_near(Vector2(20000, 0), 86400.0 + 12 * 3600.0, 300000.0):
			if c.top < 10000.0 and c.gloom > 0.0: return "%s: a shower or sheet has gloom" % id
	var d = preload("res://game/weather_driver.gd").new()
	WeatherState.field = WeatherField.make("coast", 1)
	var plain: Dictionary = d._field_look(.5, .6, 1.0)
	var same: Dictionary = d._field_look(.5, .6, 1.0, 0.0)
	var deep: Dictionary = d._field_look(1.0, 1.0, 1.0, 1.0)
	d.free()
	_reset()
	if plain != same: return "no gloom changed the look"
	if absf(deep.dark - WeatherField.GLOOM_DARK) > .001 or absf(deep.sun - WeatherField.GLOOM_SUN) > .001 or absf(deep.ambient - WeatherField.GLOOM_AMBIENT) > .001: return "full gloom %s" % deep
	return true

# ---------------------------------------------------------------- the sliders and the forecast

## A journey down the line: Kozhikode to Thiruvananthapuram, 60 stops over eight hours from 10:00.
func _journey() -> Array:
	var line := [Vector2(-56880, -141800), Vector2(-41545, -105490), Vector2(-3654, -87917), Vector2(-9763, -61275), Vector2(-580, -822), Vector2(3020, 52787), Vector2(24440, 86000), Vector2(34994, 118944), Vector2(72175, 163182)]
	var places := PackedVector2Array(); var clocks := PackedFloat64Array()
	for i in 60:
		var f := float(i) / 59.0 * (line.size() - 1)
		var k := mini(int(f), line.size() - 2)
		places.append((line[k] as Vector2).lerp(line[k + 1], f - k))
		clocks.append(86400.0 + 10.0 * 3600.0 + i * 8.0 * 3600.0 / 59.0)
	return [places, clocks]

func _map(f) -> PackedFloat32Array:
	var total := PackedFloat32Array(); total.resize(24 * 40)
	for h in range(0, 24, 3):
		var g: PackedFloat32Array = f.grid(Vector2(-90000, -180000), Vector2(150000, 220000), 24, 40, 86400.0 + h * 3600.0)
		for k in g.size(): total[k] += g[k]
	return total

func test_sliders_at_zero_are_the_preset_and_each_end_changes_the_map():
	for p in WeatherField.presets():
		var plain := WeatherField.make(p.id, 9)
		var zero := WeatherField.make(p.id, 9, {rain = 0.0, strength = 0, lightning = 0.0, spread = 0.0, variety = 0.0, speed = 0.0})
		if not zero.tuning.is_empty() or zero._p != plain._p: return "%s: sliders at 0 are not the preset" % p.id
		if plain.grid(Vector2(-90000, -180000), Vector2(150000, 220000), 30, 50, 50000.0) != zero.grid(Vector2(-90000, -180000), Vector2(150000, 220000), 30, 50, 50000.0): return "%s: a different map at 0" % p.id
	var base := _sum(_map(WeatherField.make("changing", 9)))
	var wetter := _sum(_map(WeatherField.make("changing", 9, {rain = 1.0})))
	var drier := _sum(_map(WeatherField.make("changing", 9, {rain = -1.0})))
	if not (wetter > base * 1.6 and drier < base * .6): return "rain slider: %.0f / %.0f / %.0f" % [drier, base, wetter]
	# Strength: the rain where it rains is heavier.
	var light := WeatherField.make("changing", 9, {strength = -1.0}); var heavy := WeatherField.make("changing", 9, {strength = 1.0})
	if _sum(_map(heavy)) <= _sum(_map(light)) * 1.2: return "strength slider made no heavier rain"
	# Lightning: none at -1, more at +1.
	var count := func(f) -> int:
		var c := 0
		for h in range(0, 24, 2):
			for cell in f.cells_near(Vector2(30000, 20000), 86400.0 + h * 3600.0, 300000.0):
				if cell.storm >= .35: c += 1
		return c
	var none: int = count.call(WeatherField.make("ghat_storms", 9, {lightning = -1.0}))
	var some: int = count.call(WeatherField.make("ghat_storms", 9))
	var much: int = count.call(WeatherField.make("changing", 9, {lightning = 1.0}))
	var usual: int = count.call(WeatherField.make("changing", 9))
	if none != 0 or some == 0: return "lightning -1 left %d storms with lightning (preset %d)" % [none, some]
	if much < usual * 3 + 3: return "lightning +1 gave %d, the preset %d" % [much, usual]
	# Where: coast against hills.
	var coast_f := WeatherField.make("changing", 9, {spread = -1.0}); var hill_f := WeatherField.make("changing", 9, {spread = 1.0})
	var at_coast := func(f) -> float:
		var r := 0.0
		for t in range(0, 86400, 1800): r += f.sample(Vector2(-580, -822), 86400.0 + t).rain + f.sample(Vector2(3020, 52787), 86400.0 + t).rain
		return r
	var at_hills := func(f) -> float:
		var r := 0.0
		for t in range(0, 86400, 1800): r += f.sample(Vector2(36225, -92115), 86400.0 + t).rain + f.sample(Vector2(-4707, -144661), 86400.0 + t).rain
		return r
	if not (at_coast.call(coast_f) > at_hills.call(coast_f) and at_hills.call(hill_f) > at_coast.call(hill_f) * 2.0): return "the where slider did not move the rain (coast %.1f/%.1f, hills %.1f/%.1f)" % [at_coast.call(coast_f), at_hills.call(coast_f), at_coast.call(hill_f), at_hills.call(hill_f)]
	# Speed.
	var slow: Array = WeatherField.make("changing", 9, {speed = -1.0}).cells_near(Vector2.ZERO, 50000.0, 300000.0)
	var fast: Array = WeatherField.make("changing", 9, {speed = 1.0}).cells_near(Vector2.ZERO, 50000.0, 300000.0)
	if _mean_speed(fast) < _mean_speed(slow) * 3.0: return "speed slider: %.1f against %.1f m/s" % [_mean_speed(fast), _mean_speed(slow)]
	# Variety: uneven means more of the map dry and the rain gathered (larger spread of the map).
	# (The rain over the map 50 km cell by 50 km cell, hour by hour: gathered or spread.)
	var even := _patchiness(WeatherField.make("changing", 9, {variety = -1.0})); var uneven := _patchiness(WeatherField.make("changing", 9, {variety = 1.0}))
	if uneven <= even * 1.3: return "variety slider: patchiness %.2f against %.2f" % [uneven, even]
	return true

## How unevenly the rain lies over the map at one time (coefficient of variation over 50 km
## squares), averaged over a day.
func _patchiness(f) -> float:
	var total := 0.0
	for h in range(0, 24, 3):
		var fine: PackedFloat32Array = f.grid(Vector2(-150000, -200000), Vector2(150000, 250000), 60, 90, 86400.0 + h * 3600.0)
		var squares := PackedFloat32Array(); squares.resize(54)
		for r in 90:
			for c in 60: squares[(r / 10) * 6 + c / 10] += fine[r * 60 + c]
		total += _spread_of(squares)
	return total / 8.0

func _sum(a: PackedFloat32Array) -> float:
	var t := 0.0
	for v in a: t += v
	return t

func _mean_speed(cells: Array) -> float:
	var t := 0.0
	for c in cells: t += (c.velocity as Vector2).length()
	return t / maxf(cells.size(), 1)

## Coefficient of variation of a map.
func _spread_of(a: PackedFloat32Array) -> float:
	var mean := _sum(a) / a.size()
	var v := 0.0
	for x in a: v += (x - mean) * (x - mean)
	return sqrt(v / a.size()) / maxf(mean, 1e-6)

func test_tuning_is_saved_and_old_saves_have_none():
	var f := WeatherField.make("severe", 31, {lightning = .5, rain = -.25, nonsense = 3})
	var back := WeatherField.from_save(JSON.parse_string(JSON.stringify(f.to_save())))
	if back.tuning != {lightning = .5, rain = -.25}: return "tuning after a load %s" % back.tuning
	if back.sample(Vector2(36225, -92115), 60000.0).rain != f.sample(Vector2(36225, -92115), 60000.0).rain: return "other weather after a load"
	if not WeatherField.from_save({preset = "severe", seed = 31}).tuning.is_empty(): return "an old save got tuning"
	return true

func test_a_journey_forecast_and_finding_a_seed():
	var j := _journey()
	var places: PackedVector2Array = j[0]; var clocks: PackedFloat64Array = j[1]
	var f := WeatherField.make("severe", 5)
	f.forecast_run(places, clocks) # cells generated
	var began := Time.get_ticks_usec()
	var stops := f.forecast(places, clocks)
	var stops_ms := (Time.get_ticks_usec() - began) * .001
	began = Time.get_ticks_usec()
	var run := f.forecast_run(places, clocks)
	var run_ms := (Time.get_ticks_usec() - began) * .001
	if stops.size() != 60: return "%d stops forecast" % stops.size()
	for s in stops:
		for key in ["rain", "level", "cover", "cloud", "gloom", "lightning", "wet"]:
			if not s.has(key): return "a stop lacks %s" % key
	for key in ["worst_rain", "worst_gloom", "rain_share", "storm_minutes", "first_storm_clock", "segments"]:
		if not run.has(key): return "the run lacks %s" % key
	var segs: Array = run.segments
	if segs.is_empty() or absf(segs[0].from_clock - clocks[0]) > 1.0 or absf(segs[-1].to_clock - clocks[-1]) > 1.0: return "segments do not cover the journey"
	for i in range(1, segs.size()):
		if absf(segs[i].from_clock - segs[i - 1].to_clock) > 1.0 or segs[i].level == segs[i - 1].level: return "segments not merged spells"
	# The run's worst agrees with the stops' (a stop is on the run).
	var worst := 0.0
	for s in stops: worst = maxf(worst, s.rain)
	if run.worst_rain + 1e-6 < worst * .98: return "the run's worst rain %.2f below a stop's %.2f" % [run.worst_rain, worst]
	print("WEATHER FIELD forecast, 60 stops over 8 h (severe): stops %.1f ms, run %.1f ms" % [stops_ms, run_ms])
	# Finding a seed.
	began = Time.get_ticks_usec()
	var storm := WeatherField.find_seed("severe", {}, places, clocks, "storm", 24, 100)
	var find_ms := (Time.get_ticks_usec() - began) * .001
	var dry := WeatherField.find_seed("break", {}, places, clocks, "dry", 12, 100)
	print("WEATHER FIELD find_seed 24 tries: %.0f ms" % find_ms)
	if not storm.found: return "no storm on the journey in 24 severe seeds (%s)" % storm
	var check := WeatherField.make("severe", storm.seed).forecast_run(places, clocks, 120.0)
	if check.worst_gloom <= .7: return "the storm seed has no storm"
	if not dry.found: return "no dry break-in-the-monsoon journey in 12 seeds"
	return true

func test_a_handed_journey_weather_comes_after_saves_and_before_the_settings():
	var Driver := preload("res://game/weather_driver.gd")
	var failure := ""
	Driver.hand_weather("severe", 777, {lightning = .5})
	var a := _stand(50000.0, Vector2.ZERO)
	Weather.apply(a, "clear", {begin = 300.0, end = 2200.0})
	var f = WeatherState.field
	if f == null or f.preset != "severe" or f.seed != 777 or f.tuning != {lightning = .5}: failure = "the handed weather was not taken: %s" % (f.to_save() if f != null else null)
	# Re-applying the settings unchanged keeps the journey's weather; a new choice replaces it.
	Weather.apply(a, "clear", {begin = 300.0, end = 2200.0})
	if failure.is_empty() and (WeatherState.field == null or WeatherState.field.preset != "severe"): failure = "re-applying the settings dropped the journey's weather"
	Weather.apply(a, "scattered", {begin = 300.0, end = 2200.0})
	if failure.is_empty() and (WeatherState.field.preset != "scattered" or WeatherState.field.seed != 777): failure = "a new choice in the settings did not replace the preset"
	if failure.is_empty() and Driver.run_tuning() != {lightning = .5}: failure = "run_tuning %s" % Driver.run_tuning()
	a.free()
	# Taken once.
	var b := _stand(50000.0, Vector2.ZERO)
	Weather.apply(b, "clear", {begin = 300.0, end = 2200.0})
	if failure.is_empty() and WeatherState.field != null: failure = "the handed weather was taken twice"
	b.free()
	# A save comes first.
	Driver.hand_weather("severe", 777, {})
	var c := _stand(50000.0, Vector2.ZERO, {session = {weather = {preset = "coast", seed = 5, tuning = {rain = .5}}}})
	Weather.apply(c, "clear", {begin = 300.0, end = 2200.0})
	f = WeatherState.field
	if failure.is_empty() and (f == null or f.preset != "coast" or f.seed != 5 or f.tuning != {rain = .5}): failure = "a save lost to the handed weather"
	c.free()
	Driver._handed_weather = {}
	_reset()
	return true if failure.is_empty() else failure

func test_the_weather_changed_mid_journey_eases_in_and_is_the_run_s():
	var Driver := preload("res://game/weather_driver.gd")
	# Under a shower in an active monsoon, wet ground; then a break in the monsoon is chosen.
	var field := WeatherField.make("changing", 31)
	var cell := _mature_cell(field, 43200.0)
	var game := _stand(43200.0, cell.centre, {session = {weather = {preset = "changing", seed = 31}}})
	Weather.apply(game, "changing", {begin = 300.0, end = 2200.0})
	var driver = game.get_node("Weather")
	driver._finish_task(true)
	_drive(game, driver, 300, 1.0 / 30.0, Vector2.ZERO, true) # ten seconds in it
	var wet_before := WeatherState.wetness; var rain_before := WeatherState.rain
	var began := Time.get_ticks_usec()
	Driver.set_run_weather("break", 4321, {rain = -.5})
	var call_us := Time.get_ticks_usec() - began
	var failure := ""
	if WeatherState.field == null or WeatherState.field.preset != "break" or WeatherState.field.seed != 4321: failure = "the new weather was not taken"
	if Driver.run_seed() != 4321 or Driver.run_tuning() != {rain = -.5}: failure = "run seed %d tuning %s" % [Driver.run_seed(), Driver.run_tuning()]
	var run := _drive(game, driver, 30 * 120, 1.0 / 30.0, Vector2.ZERO, true) # two minutes
	var frames: Array = run.frames
	var worst := {}
	for i in range(30, frames.size()):
		for key in ["rain", "darkness", "cover", "wet"]:
			worst[key] = maxf(float(worst.get(key, 0.0)), absf(frames[i][key] - frames[i - 30][key]))
	var wet_after: float = frames[-1].wet
	var rain_after: float = frames[-1].rain
	# Graphics applied again unchanged: the run keeps its new weather; and a save carries it.
	Weather.apply(game, "changing", {begin = 300.0, end = 2200.0})
	var kept: bool = WeatherState.field.preset == "break"
	var saved: Dictionary = WeatherState.field.to_save()
	# A fixed level: that level, the seed kept.
	Driver.set_run_weather("medium", 99, {})
	var fixed_ok: bool = WeatherState.field == null and driver.choice == "medium" and Driver.run_seed() == 99
	game.queue_free()
	_reset()
	print("WEATHER FIELD weather changed mid-journey: call %d us, largest change in a second %s; rain %.2f -> %.2f, wetness %.2f -> %.2f after two minutes" % [call_us, worst, rain_before, rain_after, wet_before, wet_after])
	if not failure.is_empty(): return failure
	for key in worst:
		if worst[key] > .15: return "%s moved %.3f in a second after the change" % [key, worst[key]]
	if rain_before > .2 and rain_after > rain_before * .8 and rain_after > .1: return "the rain did not ease off (%.2f -> %.2f)" % [rain_before, rain_after]
	if wet_after < wet_before - .15: return "the ground dried in two minutes (%.2f -> %.2f)" % [wet_before, wet_after]
	if not kept: return "re-applying the settings dropped the run's weather"
	if saved.get("seed") != 4321 or saved.get("tuning") != {rain = -.5}: return "the save carries %s" % saved
	if not fixed_ok: return "a fixed level was not taken"
	if call_us > 3000: return "set_run_weather took %d us on the main thread" % call_us
	return true
