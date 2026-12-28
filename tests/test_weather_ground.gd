extends RefCounted
## The ground water map (game/weather_ground.gd, docs/wet-weather.md "The ground water map").
const Ground := preload("res://game/weather_ground.gd")
const WeatherField := preload("res://game/weather_field.gd")
const WeatherState := preload("res://game/weather_state.gd")

## Runs the water model at one place through (rain, minutes) spans from dry, 10 s steps, by day.
func _run(spans: Array, night := 0.0) -> Vector3:
	var s := Vector3.ZERO
	for span in spans:
		for i in int(float(span[1]) * 6.0):
			s = Ground.step_point(s, float(span[0]), 10.0, night)
	return s

func _within(name: String, v: float, lo: float, hi: float) -> String:
	return "" if v >= lo and v <= hi else "%s %.2f not in %.2f..%.2f; " % [name, v, lo, hi]

func _check(s: Vector3, film: Vector2, soil: Vector2, water: Vector2) -> Variant:
	var out := _within("film", s.x, film.x, film.y) + _within("soil", s.y, soil.x, soil.y) + _within("water", s.z, water.x, water.y)
	return true if out.is_empty() else out

func test_a_short_sharp_shower():
	# Ten minutes of heavy rain on dry ground: soaked surface, soil only damp, puddles in the low
	# spots (much of a heavy shower runs off dry laterite and compacted ground at once).
	var r = _check(_run([[.8, 10]]), Vector2(.9, 1.0), Vector2(.2, .35), Vector2(.2, .4))
	if r is String: return r
	# A quarter of an hour later the surface has mostly dried, the soil hardly.
	return _check(_run([[.8, 10], [0.0, 15]]), Vector2(.15, .5), Vector2(.2, .35), Vector2(.05, .25))

func test_an_hour_of_steady_rain():
	return _check(_run([[.5, 60]]), Vector2(.8, .9), Vector2(.6, .78), Vector2(.5, .72))

func test_three_hours_of_downpour():
	return _check(_run([[.9, 180]]), Vector2(.95, 1.0), Vector2(.97, 1.0), Vector2(.9, 1.0))

func test_the_hour_after():
	# The steady hour, then an hour dry by day: the film nearly gone, the soil still half soaked,
	# water left in the low spots. At night it dries slower.
	var day := _run([[.5, 60], [0.0, 60]])
	var r = _check(day, Vector2(0.0, .2), Vector2(.4, .6), Vector2(.1, .3))
	if r is String: return r
	var night := _run([[.5, 60], [0.0, 60]], 1.0)
	if not (night.x > day.x and night.y > day.y): return "the night dries no slower: %s %s" % [day, night]
	return true

func test_light_rain_wets_but_hardly_stands():
	var s := _run([[.25, 60]])
	return _check(s, Vector2(.8, .9), Vector2(.35, .55), Vector2(0.0, .08))

## 28 Dec 2026 (the user: the transition between wetness across rain levels): each strength of rain
## settles at its own end, reaches it at its own pace, and a second shower fills faster.
func test_each_strength_of_rain_settles_at_its_own_end():
	var end := []
	for rain in [.08, .25, .5, .75, 1.0]: end.append(_run([[rain, 120]]).z)
	if end[0] > .01: return "a drizzle makes pools: %.2f" % end[0]
	if end[1] > .12: return "two hours of light rain stand: %.2f" % end[1]
	for k in range(1, 5):
		if end[k] < end[k - 1] + .02: return "rain level %d settles no wetter than the one below: %s" % [k, end]
	return true

func test_the_first_drops_take_their_time():
	# Share of the film after a minute: spots in a drizzle, patches in light rain, closed in heavy.
	var drizzle := _run([[.08, 1]]).x; var light := _run([[.25, 1]]).x; var heavy := _run([[.75, 1]]).x
	if drizzle > .15 or light > .4 or light < drizzle + .05 or heavy < .8: return "after a minute: drizzle %.2f light %.2f heavy %.2f" % [drizzle, light, heavy]
	return true if _run([[.08, 30]]).x > .4 else "half an hour of drizzle leaves the ground dry"

func test_a_second_shower_fills_faster():
	var first := _run([[.75, 5]]); var second := _run([[.75, 20], [0.0, 40], [.75, 5]])
	return true if second.z > first.z * 1.5 else "first %.2f, second %.2f" % [first.z, second.z]

func test_the_map_and_the_point_share_their_rates():
	# step_region has step_point written out (and its rain factors in a table): the same to a hundredth.
	var level := Ground.Level.new(8, 64.0)
	for rain in [.05, .08, .25, .5, .77, 1.0, 0.0]:
		var there := PackedFloat32Array(); there.resize(64); there.fill(rain)
		var s := Vector3(level.f[9], level.s[9], level.w[9])
		for i in 60:
			Ground.step_region(level, Rect2i(0, 0, 8, 8), there, there, 20.0, Vector2(.2, .3), true)
			s = Ground.step_point(s, rain, 20.0, .2, .3)
		var map := Vector3(level.f[9], level.s[9], level.w[9])
		if maxf(absf(map.x - s.x), maxf(absf(map.y - s.y), absf(map.z - s.z))) > .01: return "rain %.2f: map %s, point %s" % [rain, map, s]
	return true

## A mature shower; the map made round a place at its edge.
func _shower_map() -> Dictionary:
	# One with dry land ahead of it (no rain there in the last three hours, nor in the next ten
	# minutes until the front comes).
	var f: WeatherField
	var clock := 43200.0
	var cell := {}
	for seed in [31, 32, 33, 34, 35, 36]:
		f = WeatherField.make("changing", seed)
		for c in f.cells_near(Vector2(20000, 0), clock, 300000.0):
			if not (c.age > .35 and c.age < .5 and c.rain > .4 and c.radius > 3000.0): continue
			var v0: Vector2 = c.velocity
			var ahead: Vector2 = Vector2(c.centre) + v0 * 600.0 + v0.normalized() * float(c.radius) * 1.6
			if f.recent_rain(ahead, clock + 600.0, 11400.0) <= 0.0: cell = c; break
		if not cell.is_empty(): break
	if cell.is_empty(): return {}
	var job := Ground.Job.new()
	job.field = f
	# Ahead of the shower, half its radius beyond its rain: the front comes towards us.
	var v: Vector2 = cell.velocity
	job.place = Vector2(cell.centre) + v.normalized() * float(cell.radius) * .9
	job.clock = clock
	job.do_far = true
	job.run()
	return {field = f, cell = cell, job = job, clock = clock}

func test_the_map_is_filled_from_the_field():
	var m := _shower_map()
	if m.is_empty(): return "no mature shower"
	var job: Ground.Job = m.job
	var near: Ground.Level = job.near
	if near.n != Ground.NEAR or job.atlas.size() != Ground.GROUND_ATLAS.x * Ground.GROUND_ATLAS.y * 4: return "atlas size"
	# Rain now in the map is the field's rain there.
	var f: WeatherField = m.field
	var raining := 0; var dry := 0
	for k in [0, 1000, 5000, 8191, 9000, 12000, 16383]:
		var col: int = k % near.n; var row: int = k / near.n
		var p := Vector2((near.ix0 + col + .5) * near.texel, (near.iz0 + row + .5) * near.texel)
		var want: float = f.sample(p, m.clock).rain
		if absf(near.a[k] - want) > .01: return "rain now %.3f, field %.3f at %s" % [near.a[k], want, p]
	for k in near.n * near.n:
		if near.a[k] > .2: raining += 1
		elif near.a[k] <= 0.0: dry += 1
	if raining == 0 or dry == 0: return "the map should hold both rain and dry land: %d raining, %d dry" % [raining, dry]
	return true

func test_a_place_on_the_map_has_the_history_it_rained():
	# A texel's state equals the model run at that place over the same replayed steps.
	var m := _shower_map()
	if m.is_empty(): return "no mature shower"
	var near: Ground.Level = m.job.near
	var f: WeatherField = m.field
	var clock: float = m.clock
	var checked := 0
	for k in range(0, near.n * near.n, 997):
		if near.s[k] <= .05: continue
		var col: int = k % near.n; var row: int = k / near.n
		var p := Vector2((near.ix0 + col + .5) * near.texel, (near.iz0 + row + .5) * near.texel)
		var s := Vector3.ZERO
		var t := clock - float(Ground.REPLAY[0][0])
		var before: float = f.sample(p, t).rain
		for i in Ground.REPLAY.size():
			var end := clock - (float(Ground.REPLAY[i + 1][0]) if i + 1 < Ground.REPLAY.size() else 0.0)
			while t < end - .5:
				var dt := minf(float(Ground.REPLAY[i][1]), end - t)
				var last := t + dt >= clock - .5
				var after: float = f.sample(p, clock if last else t + dt).rain
				var rain := (before + after) * .5
				before = after
				var sky := Ground.sky(f, near.centre(), t + dt * .5)
				s = Ground.step_point(s, rain, dt, sky.x, sky.y)
				t += dt
		if absf(s.x - near.f[k]) > .01 or absf(s.y - near.s[k]) > .01 or absf(s.z - near.w[k]) > .01:
			return "texel %d: map %.3f %.3f %.3f, model %.3f %.3f %.3f" % [k, near.f[k], near.s[k], near.w[k], s.x, s.y, s.z]
		checked += 1
	if checked < 3: return "too few wet places to check (%d)" % checked
	return true

func test_a_front_crosses_the_map():
	# Ten minutes on in 20 s steps as the shower comes: ahead of it dry, where it rains now
	# wetting, behind soaked; the map moves on without replaying, and matches a fresh replay.
	var m := _shower_map()
	if m.is_empty(): return "no mature shower"
	var job: Ground.Job = m.job
	var cell: Dictionary = m.cell
	var clock: float = m.clock
	for i in 30:
		clock += 20.0
		job.clock = clock
		job.do_far = i % 8 == 0
		job.run()
	var near: Ground.Level = job.near
	if job.ms_replay > 0.0: return "a step replayed"
	# Along the drift through the cell's centre now.
	var v: Vector2 = cell.velocity
	var dir := v.normalized()
	var centre: Vector2 = Vector2(cell.centre) + v * (clock - m.clock)
	var ahead := near.value(centre + dir * float(cell.radius) * 1.6)
	var core := near.value(centre)
	var behind := near.value(centre - dir * float(cell.radius) * .5)
	if ahead.a > .01 or ahead.r > .05: return "ahead of the front is wet: %s" % ahead
	if core.a < .3 or core.r < .8: return "under the core: %s" % core
	if behind.g < core.g * .9: return "behind is drier than the core: %s %s" % [behind, core]
	# The same place, replayed fresh at this clock, is (nearly) the same.
	var fresh := Ground.Job.new()
	fresh.field = m.field; fresh.place = job.place; fresh.clock = clock; fresh.do_far = true
	fresh.run()
	var p := centre + dir * float(cell.radius) * .3
	var a := job.near.value(p); var b := fresh.near.value(p)
	for ch in 4:
		if absf(a[ch] - b[ch]) > .08: return "stepped %s, replayed %s at the front" % [a, b]
	return true

func test_recentring_keeps_the_same_land_in_the_same_texel():
	var m := _shower_map()
	if m.is_empty(): return "no mature shower"
	var job: Ground.Job = m.job
	var before: Ground.Level = job.near.copy()
	var probe := job.place + Vector2(500, -300)
	var was := before.value(probe)
	job.place += Vector2(2500, 1800) # beyond RECENTRE: the map shifts
	job.run()
	if job.near.ix0 == before.ix0 and job.near.iz0 == before.iz0: return "did not recentre"
	if job.ms_replay <= 0.0: return "the new strips were not replayed"
	var now := job.near.value(probe)
	for ch in 4:
		if absf(was[ch] - now[ch]) > .002: return "the same place changed on recentring: %s -> %s" % [was, now]
	return true

func test_at_matches_the_map_and_falls_back_outside():
	var m := _shower_map()
	if m.is_empty(): return "no mature shower"
	var job: Ground.Job = m.job
	var origin := Vector3(1024.0 * 20, 0, -1024.0 * 7)
	Ground._published = {origin = Vector2(origin.x, origin.z), near = Ground._snapshot(job.near), far = Ground._snapshot(job.far)}
	Ground.here = Color(.1, .2, .3, .4)
	var p := job.place + Vector2(300, 200)
	var a := Ground.at(p - Vector2(origin.x, origin.z))
	var want := job.near.value(p)
	for ch in 4:
		if absf(a[ch] - want[ch]) > 1.0 / 255.0 + .001: return "at() %s, map %s" % [a, want]
	var outside := Ground.at(Vector2(9e6, 9e6))
	Ground._published = {}
	if outside != Ground.here: return "outside both maps: %s" % outside
	return true

func test_a_fixed_level_is_one_value_everywhere():
	Ground._published = {}
	Ground.here = Color(.7, .5, .4, .75)
	if Ground.at(Vector2(123, 456)) != Ground.here: return "not the camera's value"
	Ground.here = Color(0, 0, 0, 0)
	return true

func test_a_jump_of_minutes_is_stepped_through():
	# A tool or a load moving the clock ten minutes: the map equals the history replayed fresh.
	var m := _shower_map()
	if m.is_empty(): return "no mature shower"
	var job: Ground.Job = m.job
	job.clock += 600.0
	job.run()
	var fresh := Ground.Job.new()
	fresh.field = m.field; fresh.place = job.place; fresh.clock = job.clock; fresh.do_far = true
	fresh.run()
	var worst := 0.0
	for k in range(0, Ground.NEAR * Ground.NEAR, 131):
		worst = maxf(worst, maxf(absf(job.near.f[k] - fresh.near.f[k]), maxf(absf(job.near.s[k] - fresh.near.s[k]), absf(job.near.w[k] - fresh.near.w[k]))))
	# (The replay steps five minutes at a time before its last twenty: the stepped map is the finer.)
	if worst > .06: return "after a ten-minute jump the map differs from its history by %.3f" % worst
	return true

func test_a_time_skip_during_a_light_sampling_snaps_to_the_new_clock():
	# 9 Dec 2026 (REVIEW, R119 at Ernakulam): a skip that landed while a light sampling (no ground)
	# of the old clock was running snapped to that one's rain and the ground before the skip.
	var tf = load("res://tests/test_weather_field.gd").new()
	var field := WeatherField.make("changing", 31)
	var t1 := 43200.0
	var cell := {}
	for c in field.cells_near(Vector2(20000, 0), t1, 300000.0):
		if c.age > .35 and c.age < .5 and c.rain > .4 and c.radius > 3000.0: cell = c; break
	if cell.is_empty(): return "no mature shower"
	var place: Vector2 = cell.centre
	var t0 := t1 - 5400.0
	var game = tf._stand(t0, place, {session = {weather = {preset = "changing", seed = 31, version = 1}}})
	preload("res://game/weather.gd").apply(game, "changing", {begin = 300.0, end = 2200.0})
	var driver = game.get_node("Weather")
	driver._finish_task(true)
	for i in 5: driver._process(1.0 / 30.0)
	driver._finish_task(true)
	# A light sampling in flight (the ground not asked for), then the skip.
	driver._ground_wait = 10.0; driver._cells_wait = 10.0
	driver._request(false)
	var light: bool = driver._task >= 0 and not driver._job.want_ground
	game.world.now = t1
	driver.snap()
	driver._finish_task(true) # the light one: not snapped to
	driver._finish_task(true) # the skip's own
	# The writer's ground is the map's own model run for the place (23 Dec 2026), not the quicker one of WeatherField.ground.
	var soak: Vector3 = Ground.point_history(field, place, t1)
	var want_ground := Vector2(soak.x, soak.z)
	var want_rain: float = field.sample(place, t1).rain
	var got := Vector3(WeatherState.rain, WeatherState.wetness, WeatherState.puddles)
	game.queue_free()
	tf._reset()
	if not light: return "could not start a light sampling"
	if absf(got.x - want_rain) > .02 or absf(got.y - want_ground.x) > .02 or absf(got.z - want_ground.y) > .02:
		return "after the skip rain %.2f wetness %.2f puddles %.2f; the field there %.2f %.2f %.2f" % [got.x, got.y, got.z, want_rain, want_ground.x, want_ground.y]
	return true

## The shader's atlas sampling (weather_ground.gdshaderinc wg_tile), worked out on the CPU: tile at
## x0 of n texels, `uv` 0..1 over it, bilinear in the atlas's texels.
func _atlas_sample(bytes: PackedByteArray, w: int, x0: int, n: int, uv: Vector2) -> Color:
	var h := bytes.size() / (w * 4)
	var p := Vector2(clampf(uv.x * n, .5, n - .5) + x0, clampf(uv.y * n, .5, n - .5))
	var u := p.x - .5; var v := p.y - .5
	var c0 := floori(u); var r0 := floori(v)
	var fu := u - c0; var fv := v - r0
	var c1 := mini(c0 + 1, w - 1); var r1 := mini(r0 + 1, h - 1) # the texture's edge clamps
	var out := Color()
	for ch in 4:
		var a := lerpf(bytes[(r0 * w + c0) * 4 + ch], bytes[(r0 * w + c1) * 4 + ch], fu)
		var b := lerpf(bytes[(r1 * w + c0) * 4 + ch], bytes[(r1 * w + c1) * 4 + ch], fu)
		out[ch] = lerpf(a, b, fv) / 255.0
	return out

## The same on a tile's own bytes, clamped to its edge (as the separate maps were sampled).
func _tile_sample(bytes: PackedByteArray, n: int, uv: Vector2) -> Color:
	var u := uv.x * n - .5; var v := uv.y * n - .5
	var out := Color()
	var c0 := clampi(floori(u), 0, n - 1); var r0 := clampi(floori(v), 0, n - 1)
	var c1 := mini(c0 + 1, n - 1); var r1 := mini(r0 + 1, n - 1)
	var fu := clampf(u - c0, 0.0, 1.0); var fv := clampf(v - r0, 0.0, 1.0)
	for ch in 4:
		var a := lerpf(bytes[(r0 * n + c0) * 4 + ch], bytes[(r0 * n + c1) * 4 + ch], fu)
		var b := lerpf(bytes[(r1 * n + c0) * 4 + ch], bytes[(r1 * n + c1) * 4 + ch], fu)
		out[ch] = lerpf(a, b, fv) / 255.0
	return out

func test_the_atlases_sample_as_the_separate_maps():
	var m := _shower_map()
	if m.is_empty(): return "no mature shower"
	var job: Ground.Job = m.job
	var near := job.near.rgba(); var far := job.far.rgba()
	var atlas := job.atlas
	if atlas.size() != Ground.GROUND_ATLAS.x * Ground.GROUND_ATLAS.y * 4: return "ground atlas size %d" % atlas.size()
	var rng := RandomNumberGenerator.new(); rng.seed = 7
	for i in 400:
		# Places over the whole tile, its edges and a little beyond (clamped like the old maps).
		var uv := Vector2(rng.randf_range(-.02, 1.02), rng.randf_range(-.02, 1.02))
		for tile in [[near, Ground.NEAR, 0], [far, Ground.FAR, Ground.NEAR]]:
			var a := _atlas_sample(atlas, Ground.GROUND_ATLAS.x, tile[2], tile[1], uv)
			var b := _tile_sample(tile[0], tile[1], uv)
			for ch in 4:
				if absf(a[ch] - b[ch]) > 1e-4: return "ground atlas %s at %s: %s, map %s" % [tile[2], uv, a, b]
	var Land := preload("res://game/weather_ground_land.gd")
	var geo = preload("res://game/geographic_data.gd").new()
	var seg: Dictionary = geo.segments[1500]
	var lj := Land.Job.new()
	lj.geo = geo; lj.roots = geo.scenery_roots; lj.place = Vector2(seg.a.x, seg.a.z)
	lj.run()
	if lj.atlas.size() != Land.LAND_ATLAS.x * Land.LAND_ATLAS.y * 4: return "land atlas size"
	for i in 400:
		var uv := Vector2(rng.randf_range(-.02, 1.02), rng.randf_range(-.02, 1.02))
		for tile in [[lj.near.bytes, Land.NEAR, 0], [lj.far.bytes, Land.FAR, Land.NEAR]]:
			var a := _atlas_sample(lj.atlas, Land.LAND_ATLAS.x, tile[2], tile[1], uv)
			var b := _tile_sample(tile[0], tile[1], uv)
			for ch in 4:
				if absf(a[ch] - b[ch]) > 1e-4: return "land atlas %s at %s: %s, map %s" % [tile[2], uv, a, b]
	return true

## The writer's own replay of a place (point_history) and the map's (Level) tell the same story, so
## nothing jumps on the ground when the map takes over a few seconds into a journey.
func test_the_writers_ground_is_the_maps():
	var field := WeatherField.make("severe", 31)
	var seen := 0
	for hour in [12.0, 14.0, 16.0, 18.0]:
		for place in [Vector2(20000, 0), Vector2(36225, -92115), Vector2(-24000, -96000)]:
			var level := Ground.Level.new(16, 32.0)
			Ground.advance(level, field, place, hour * 3600.0, true)
			var c := level.n / 2 * level.n + level.n / 2
			var map := Vector3(level.f[c], level.s[c], level.w[c])
			var own := Ground.point_history(field, place, hour * 3600.0)
			if map.z > .1: seen += 1
			if absf(map.x - own.x) > .12 or absf(map.y - own.y) > .1 or absf(map.z - own.z) > .1: return "at %s, %.0f h: map %s, writer %s" % [place, hour, map, own]
	return true if seen > 0 else "no standing water anywhere: nothing was compared"
