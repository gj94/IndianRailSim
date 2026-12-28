extends Node
## The ground water map (9 Dec 2026, docs/wet-weather.md "The ground water map"). Presentation
## only: reads the weather field (game/weather_field.gd) through WeatherState, never the railway.
##
## On a worker it keeps, round the camera, how wet the land is PLACE BY PLACE from the rain that
## fell there, and publishes it to every shader as global uniforms
## (game/shaders/weather_ground.gdshaderinc reads them: `weather_ground(scene_xz)`):
##   r  surface film 0..1     comes within a minute or two of rain, dries in a quarter of an hour
##   g  soil saturation 0..1  soaks in over tens of minutes of rain, lasts hours
##   b  standing water 0..1   the supply of water to stand or run: needs sustained or heavy rain,
##                            drains at a rate (slower on saturated ground)
##   a  rain now 0..1         at that place
## Two levels: a near map (NEAR x NEAR texels of NEAR_TEXEL m, about 8 km) and a far one (FAR x FAR
## of FAR_TEXEL m, about 65 km), both on a fixed lattice of the field's frame, so a texel is the
## same patch of land however the map moves: when the camera has moved far enough the state shifts
## by whole texels and only the new strip is worked out (its history replayed). The near map is
## stepped from WeatherField.grid() at the camera's clock every UPDATE_EVERY s of play, the far one
## every FAR_EVERY; between updates the values change by a fraction of a per cent, so nothing pops.
## A first map, a time skip or a jump replays the last hours of rain (on the worker, about 1 s);
## till it is in the shaders fall back to `weather_ground_here`, the values at the camera.
##
## With a fixed weather level (no field) there is no map: the frame's z is 0 and every place has
## `weather_ground_here` = (WeatherState.wetness, the soil's saturation at the camera,
## WeatherState.puddles, WeatherState.rain): fixed levels look as they did in R119.
## Clear weather: nothing is written after the ground has dried, and the shaders' uniform test
## `weather_ground_any() > 0` skips everything.
##
## Code that places things (splashes, drips, crowds, sound): `WeatherGround.at(scene_xz)` gives the
## same four values as the shader (a Color), from the last map published; any thread may read it.
const PoolJob := preload("res://game/pool_job.gd")
const WeatherState := preload("res://game/weather_state.gd")
const WeatherField := preload("res://game/weather_field.gd")
const WeatherGroundScript := preload("res://game/weather_ground.gd")

const NEAR := 128
const NEAR_TEXEL := 64.0
const FAR := 64
const FAR_TEXEL := 1024.0
## The near and far maps go to the GPU as one texture (global `weather_ground_atlas`): near at x 0,
## far at x NEAR, each from row 0 (one sampler: every material that reads the map binds it).
const GROUND_ATLAS := Vector2i(NEAR + FAR, NEAR)
## The map recentres when the camera is further than this share of its size from its centre.
const RECENTRE := .18
## Updates (railway time passes between them): the near map, the far map, in seconds of play.
const UPDATE_EVERY := .5
const FAR_EVERY := 4.0
## The railway clock moving further than this between updates (a time skip, a load) replays.
const SKIP := 900.0
## History replayed for a new map or strip: [seconds before now, step] spans, oldest first.
const REPLAY := [[21600.0, 900.0], [10800.0, 300.0], [1200.0, 60.0]]

## The last published map, for at() (read on any thread; replaced whole, never changed after).
static var _published: Dictionary = {}
## Workers read the published maps (the eave water pick, the road traffic's step) while the
## main thread replaces them. Taking a reference to a dictionary another thread is dropping
## at that moment leaves a null one: R120 crashed on it in `_sheet_segments` (9 Dec 2026).
## Every replacement and every reference taken off the main thread goes through this lock.
static var _pub_lock := Mutex.new()
static func _publish(pub: Dictionary) -> void:
	_pub_lock.lock(); _published = pub; _pub_lock.unlock()
static func _publish_land(pub: Dictionary) -> void:
	_pub_lock.lock(); _land_published = pub; _pub_lock.unlock()
## The published ground map, safe to take on any thread (never changed once published).
static func published() -> Dictionary:
	_pub_lock.lock(); var pub := _published; _pub_lock.unlock()
	return pub
static func published_land() -> Dictionary:
	_pub_lock.lock(); var pub := _land_published; _pub_lock.unlock()
	return pub
## The values at the camera (the shaders' fall-back), Color(r, g, b, a).
static var here := Color(0, 0, 0, 0)
## map_ready: true when what the shaders read holds the weather's history at the camera's place and the
## railway clock now (within READY_CLOCK s), and the land maps cover the camera: tools take
## their pictures only then (`WeatherGround.map_ready`). False from a change of weather, a jump of the clock or the camera
## until the worker's map for the new time and place is in (a few seconds at most).
static var map_ready := false
## The railway clock of the map published last (-INF none).
static var ready_clock := -INF
const READY_CLOCK := 5.0

var wv
var game
var override := Vector3(-1, -1, -1)
var _job: Job
var _task := -1
## The job the running task belongs to: held until the task is waited for, so a job dropped
## for another weather is not freed while its task is still queued (thread audit, 10 Dec 2026).
var _task_job: Job
var _wait := 0.0
var _far_wait := 0.0
var _ground_tex: ImageTexture
var _near_frame := Vector4.ZERO
var _far_frame := Vector4.ZERO
var _written_frames := false
var _here_written := Color(-1, -1, -1, -1)
var _point := Vector3.ZERO # the soil's saturation and standing water at the camera with a fixed level
var _field_was = null
var _stale := false
var _field_clock := -INF
## Development: worker milliseconds of the last near and far update and of the last replay,
## and the main thread's microseconds of the last frame.
var timing := {near = 0.0, far = 0.0, replay = 0.0, main_us = 0}

## One level of the map: a square of texels on the lattice of `texel` metres.
class Level extends RefCounted:
	var n := 0
	var texel := 0.0
	var ix0 := 0 # the lattice index of the first column (x) and row (z)
	var iz0 := 0
	var f := PackedFloat32Array() # film
	var s := PackedFloat32Array() # soil
	var w := PackedFloat32Array() # standing water
	var a := PackedFloat32Array() # rain now
	var clock := -INF
	var ready := false
	var wet_any := false
	var rain_any := true
	func _init(size: int, metres: float) -> void:
		n = size; texel = metres
		for arr in [f, s, w, a]: arr.resize(n * n); arr.fill(0.0)
	func copy() -> Level:
		var c := Level.new(n, texel)
		c.ix0 = ix0; c.iz0 = iz0; c.f = f.duplicate(); c.s = s.duplicate(); c.w = w.duplicate(); c.a = a.duplicate()
		c.clock = clock; c.ready = ready; c.wet_any = wet_any; c.rain_any = rain_any
		return c
	## Centre of the map in the field's frame.
	func centre() -> Vector2:
		return Vector2((ix0 + n * .5) * texel, (iz0 + n * .5) * texel)
	func rgba() -> PackedByteArray:
		var out := PackedByteArray()
		out.resize(n * n * 4)
		for k in n * n:
			out[k * 4] = int(clampf(f[k], 0.0, 1.0) * 255.0 + .5)
			out[k * 4 + 1] = int(clampf(s[k], 0.0, 1.0) * 255.0 + .5)
			out[k * 4 + 2] = int(clampf(w[k], 0.0, 1.0) * 255.0 + .5)
			out[k * 4 + 3] = int(clampf(a[k], 0.0, 1.0) * 255.0 + .5)
		return out
	## Bilinear value at a place (field frame), Color(f, s, w, a); `inside` 0 outside .. 1.
	func value(p: Vector2) -> Color:
		var u := p.x / texel - ix0 - .5; var v := p.y / texel - iz0 - .5
		var c0 := clampi(floori(u), 0, n - 1); var r0 := clampi(floori(v), 0, n - 1)
		var c1 := mini(c0 + 1, n - 1); var r1 := mini(r0 + 1, n - 1)
		var fu := clampf(u - c0, 0.0, 1.0); var fv := clampf(v - r0, 0.0, 1.0)
		var out := Color()
		for ch in 4:
			var arr: PackedFloat32Array = [f, s, w, a][ch]
			var top := lerpf(arr[r0 * n + c0], arr[r0 * n + c1], fu)
			var bottom := lerpf(arr[r1 * n + c0], arr[r1 * n + c1], fu)
			out[ch] = lerpf(top, bottom, fv)
		return out

## The worker's job: the main thread writes the inputs only while no task runs and reads the
## outputs only after it has finished.
class Job extends RefCounted:
	var field
	var place := Vector2.ZERO
	var clock := 0.0
	var do_far := false
	var near: Level
	var far: Level
	var atlas := PackedByteArray() # near and far side by side (GROUND_ATLAS), for the GPU
	var _far_rgba := PackedByteArray()
	var here := Color()
	var sun := -1.0
	var ms_near := 0.0
	var ms_far := 0.0
	var ms_replay := 0.0
	func run() -> void:
		var t0 := Time.get_ticks_usec()
		var replayed := 0.0
		if far == null: far = Level.new(FAR, FAR_TEXEL)
		if near == null: near = Level.new(NEAR, NEAR_TEXEL)
		# A time skip, a load or a jump beyond the far map: its history replayed.
		var skip := not far.ready or clock - far.clock > SKIP or clock < far.clock - 1.0 or far.centre().distance_to(place) > far.n * far.texel * .4
		if skip or do_far:
			var t1 := Time.get_ticks_usec()
			replayed += WeatherGroundScript.advance(far, field, place, clock, skip, sun)
			ms_far = (Time.get_ticks_usec() - t1) * .001
			_far_rgba = far.rgba()
		var t2 := Time.get_ticks_usec()
		var near_skip := not near.ready or clock - near.clock > SKIP or clock < near.clock - 1.0 or near.centre().distance_to(place) > near.n * near.texel * .6
		replayed += WeatherGroundScript.advance(near, field, place, clock, near_skip, sun)
		atlas = Land.pack_atlas([[near.rgba(), NEAR, 0], [_far_rgba, FAR, NEAR]], GROUND_ATLAS.x, GROUND_ATLAS.y)
		ms_near = (Time.get_ticks_usec() - t2) * .001
		ms_replay = replayed
		here = near.value(place)

## Moves a level on to `clock` at `place`: recentred if the camera has moved away (new strips
## replayed), stepped by the rain now since its last clock, or (`fresh`) its whole history
## replayed. Returns the milliseconds spent replaying.
## `sun`: the direct sun at the camera now (0..1, weather_sun.w), the film's drying in the live
## steps (-1: the field's cloud cover, as a replay estimates it).
static func advance(level: Level, field, place: Vector2, clock: float, fresh: bool, sun := -1.0) -> float:
	var replay_ms := 0.0
	var want_x := floori(place.x / level.texel) - level.n / 2
	var want_z := floori(place.y / level.texel) - level.n / 2
	if fresh:
		level.ix0 = want_x; level.iz0 = want_z
		var t := Time.get_ticks_usec()
		_replay(level, field, clock, Rect2i(0, 0, level.n, level.n))
		replay_ms += (Time.get_ticks_usec() - t) * .001
		level.clock = clock; level.ready = true
		return replay_ms
	var off := place - level.centre()
	var limit := RECENTRE * level.n * level.texel
	if absf(off.x) > limit or absf(off.y) > limit:
		var dx := want_x - level.ix0; var dz := want_z - level.iz0
		_shift(level, dx, dz)
		var t := Time.get_ticks_usec()
		# The new strips: columns and rows that came in.
		if dx != 0: _replay(level, field, level.clock, Rect2i(0 if dx < 0 else level.n - dx, 0, absi(dx), level.n))
		if dz != 0: _replay(level, field, level.clock, Rect2i(0, 0 if dz < 0 else level.n - dz, level.n, absi(dz)))
		replay_ms += (Time.get_ticks_usec() - t) * .001
	# Steps of at most a minute (a tool jumping the clock ten minutes, fast-forward): the map holds
	# what the rain over that time did, not one long step's guess.
	var whole := Rect2i(0, 0, level.n, level.n)
	var count := ceili((clock - level.clock) / 60.0)
	var t := level.clock
	for i in count:
		var to_t := minf(clock, t + 60.0)
		var rain: PackedFloat32Array = field.grid(_from(level, whole), _to(level, whole), level.n, level.n, to_t)
		var sk := sky(field, level.centre(), to_t)
		if sun >= 0.0: sk.y = sun
		step_region(level, whole, rain, level.a, to_t - t, sk, true)
		t = to_t
	level.clock = clock
	return replay_ms

static func _from(level: Level, r: Rect2i) -> Vector2:
	return Vector2((level.ix0 + r.position.x) * level.texel, (level.iz0 + r.position.y) * level.texel)
static func _to(level: Level, r: Rect2i) -> Vector2:
	return Vector2((level.ix0 + r.end.x) * level.texel, (level.iz0 + r.end.y) * level.texel)

## The history of a region replayed from dry: the rain there over the REPLAY spans, up to `clock`.
static func _replay(level: Level, field, clock: float, r: Rect2i) -> void:
	if r.size.x <= 0 or r.size.y <= 0: return
	for row in range(r.position.y, r.end.y):
		for col in range(r.position.x, r.end.x):
			var k := row * level.n + col
			level.f[k] = 0.0; level.s[k] = 0.0; level.w[k] = 0.0; level.a[k] = 0.0
	var from := _from(level, r); var to := _to(level, r)
	# The rain over each step is the mean of its two ends (a front crossing within a step leaves a
	# ramp, not a terrace).
	var t := clock - float(REPLAY[0][0])
	var before: PackedFloat32Array = field.grid(from, to, r.size.x, r.size.y, t)
	for i in REPLAY.size():
		var end := clock - (float(REPLAY[i + 1][0]) if i + 1 < REPLAY.size() else 0.0)
		var step: float = REPLAY[i][1]
		while t < end - .5:
			var dt := minf(step, end - t)
			var last := t + dt >= clock - .5
			var rain: PackedFloat32Array = field.grid(from, to, r.size.x, r.size.y, clock if last else t + dt)
			step_region(level, r, rain, before, dt, sky(field, level.centre(), t + dt * .5), last)
			before = rain
			t += dt

## One step of the water model over a region, `rain` its grid at the step's end and `before` at
## its start (row by row, the region's shape; the step takes their mean). `now`: the rain is the
## rain now (written to the a channel).
static func step_region(level: Level, r: Rect2i, rain: PackedFloat32Array, before: PackedFloat32Array, dt: float, sky_now: Vector2, now: bool) -> void:
	var cols := r.size.x
	var any_rain := false
	for v in rain:
		if v > .0: any_rain = true; break
	if not any_rain:
		for v in before:
			if v > .0: any_rain = true; break
	if not any_rain and not level.wet_any and not (now and level.rain_any): return
	if now and r.size.x == level.n and r.size.y == level.n: level.rain_any = any_rain
	var wet_any := false
	var night := sky_now.x
	var tf := film_dry_time(night, sky_now.y)
	var dry_film := exp(-dt / tf)
	var dry_soil := exp(-dt / soil_dry_time(night, sky_now.y))
	# (step_point written out over local copies of the arrays: this runs for every place a few
	# times a second, and a thousand times over for a replay.)
	var f := level.f; var s := level.s; var w := level.w; var a := level.a
	var n := level.n
	# What depends on the rain alone, worked out once for the step (in 128ths of the rain) and not at
	# every place: how much of the film's way is left, the rain that fills, its square in mm an hour.
	var film_left := PackedFloat64Array(); var fills := PackedFloat64Array(); var mm2 := PackedFloat64Array()
	if any_rain:
		film_left.resize(130); fills.resize(130); mm2.resize(130)
		for q in 130:
			var x := q / 128.0
			film_left[q] = exp(-dt / film_wet_time(x)); fills[q] = x * sqrt(x) / WATER_FILL; mm2[q] = pow(rain_mm(x), 2.0)
	for row in r.size.y:
		var base := (r.position.y + row) * n + r.position.x
		var rbase := row * cols
		for col in cols:
			var k := base + col
			var R_now := rain[rbase + col]
			var R := (R_now + before[rbase + col]) * .5
			var F := f[k]; var S := s[k]; var W := w[k]
			if R <= 0.0 and F <= 0.0 and S <= 0.0 and W <= 0.0:
				if now: a[k] = 0.0
				continue
			if R > 0.0:
				var goal := maxf(lerpf(.15, .85, clampf(R / .25, 0.0, 1.0)), .6 + .4 * R) * smoothstep(0.0, .1, R)
				if goal > F: F = goal + (F - goal) * film_left[int(minf(R, 1.0) * 128.0 + .5)]
				else: F = lerpf(F, goal, 1.0 - exp(-dt / (tf * (1.0 + .5 * S + W))))
			elif F > 0.0:
				F *= dry_film if S <= 0.0 and W <= 0.0 else exp(-dt / (tf * (1.0 + .5 * S + W)))
				if F < .002: F = 0.0
			if R > .02: S += (1.0 - S) * (1.0 - exp(-dt * R / SOIL_SOAK))
			elif S > 0.0:
				S *= dry_soil
				if S < .002: S = 0.0
			var fill := 0.0
			if R > .02: # (as step_point: runoff_share written out)
				var q := int(minf(R, 1.0) * 128.0 + .5); var soak := SOAK_DRY + (SOAK_WET - SOAK_DRY) * S
				fill = fills[q] * (RUNOFF_DRY + (1.0 - RUNOFF_DRY) * S * S) * mm2[q] / (mm2[q] + soak * soak)
			var k2 := fill + 1.0 / lerpf(WATER_DRAIN_DRY, WATER_DRAIN_WET, S)
			var goal_w := fill / k2
			W = goal_w + (W - goal_w) * exp(-k2 * dt)
			if W < .002 and R <= .02: W = 0.0
			f[k] = clampf(F, 0.0, 1.0); s[k] = clampf(S, 0.0, 1.0); w[k] = clampf(W, 0.0, 1.0)
			if now: a[k] = R_now
			wet_any = wet_any or F > .002 or S > .002 or W > .002
	level.f = f; level.s = s; level.w = w; level.a = a
	level.wet_any = wet_any or (level.wet_any and r.size.x < level.n)

## Soil: saturates at rain 1 over SOIL_SOAK s (e-folding; slower in light rain).
const SOIL_SOAK := 1500.0

## The sky the land dries under: Vector2(night 0..1, clear sky 0..1) at the map's centre.
static func sky(field, place: Vector2, clock: float) -> Vector2:
	return Vector2(WeatherField._night(clock), 1.0 - field.background_cover(place, clock))

## The rain in mm an hour (docs/weather-sounds.md's scale): drizzle (.08) .4, light (.25) 1.8,
## medium (.5) 7.7, heavy (.75) 27, severe (1) 89.
static func rain_mm(rain: float) -> float:
	return .8 * (exp(4.72 * rain) - 1.0)

## How long the film takes to wet (e-folding, s): the time a tenth of a millimetre takes to fall, the
## drops it takes to darken a surface. A drizzle spots the ground for many minutes, light rain needs
## three to five to close it, a shower's heavy drops well under one (28 Dec 2026; before, light rain had
## it three quarters wet in a minute and a drizzle a third). Never under 12 s: the front of a heavy
## shower, moving at 5-9 m/s, leaves a wet line about 100 m wide on the ground.
static func film_wet_time(rain: float) -> float:
	return clampf(360.0 / maxf(rain_mm(rain), .01), 12.0, 480.0)

## How much of the rain the ground cannot take in, by its rate against what soaks in (mm an hour:
## SOAK_DRY into dry ground, SOAK_WET into soaked; FAO's irrigation manual calls under 15 low). Nearly
## all of a heavy shower stands or runs, a third to four fifths of moderate rain, little of light rain
## even on soaked ground, nothing of a drizzle: so each strength of rain settles at its own end.
const SOAK_DRY := 8.0
const SOAK_WET := 3.5
static func runoff_share(rain: float, soil: float) -> float:
	var mm := rain_mm(rain); var soak := lerpf(SOAK_DRY, SOAK_WET, soil)
	return mm * mm / (mm * mm + soak * soak)

## How long the film takes to dry (e-folding, s) on dry soil: a quarter of an hour under an
## overcast day (as R119), under seven minutes in sunshine, twenty-five at night.
static func film_dry_time(night: float, clear: float) -> float:
	return lerpf(lerpf(700.0, 400.0, clear), 1500.0, night)

## How long soaked soil takes to dry (e-folding, s): three and a half hours overcast, two in
## sunshine, eight at night.
static func soil_dry_time(night: float, clear: float) -> float:
	return lerpf(lerpf(12600.0, 7200.0, clear), 28800.0, night)
## Standing water fills from the rain that cannot soak in (all of it on saturated ground,
## RUNOFF_DRY of it on dry) over WATER_FILL s at rain 1, and drains over WATER_DRAIN_DRY .. _WET s.
const WATER_FILL := 240.0
## The share of the rain that cannot soak into dry ground (laterite and the compacted ground of
## platforms, roads and paths shed much of a heavy shower at once: puddles within minutes).
const RUNOFF_DRY := .25
const WATER_DRAIN_DRY := 900.0
const WATER_DRAIN_WET := 4500.0

## One step of the water model at a place: (film, soil, water) after `dt` seconds of rain `rain`.
## `dry_film` and `dry_soil` are exp(-dt / their drying times) (passed in when stepping many places).
static func step_point(state: Vector3, rain: float, dt: float, night: float, clear := 0.0, dry_film := -1.0, dry_soil := -1.0) -> Vector3:
	var tf := film_dry_time(night, clear)
	var F := state.x; var S := state.y; var W := state.z
	# The film: the weather writer's wetness (WeatherField.ground_step), drying slower while the
	# soil under it is soaked and water stands.
	# A drizzle's first drops wet it part way (patches, in the shader), steady rain soaks it.
	if rain > 0.0:
		var goal := maxf(lerpf(.15, .85, clampf(rain / .25, 0.0, 1.0)), .6 + .4 * rain) * smoothstep(0.0, .1, rain)
		if goal > F: F = lerpf(F, goal, 1.0 - exp(-dt / film_wet_time(rain)))
		else: F = lerpf(F, goal, 1.0 - exp(-dt / (tf * (1.0 + .5 * S + W))))
	elif F > 0.0:
		var k := dry_film if dry_film >= 0.0 and S <= 0.0 and W <= 0.0 else exp(-dt / (tf * (1.0 + .5 * S + W)))
		F *= k
		if F < .002: F = 0.0
	# The soil.
	if rain > .02: S += (1.0 - S) * (1.0 - exp(-dt * rain / SOIL_SOAK))
	elif S > 0.0:
		S *= dry_soil if dry_soil >= 0.0 else exp(-dt / soil_dry_time(night, clear))
		if S < .002: S = 0.0
	# Standing water: dW/dt = fill (1 - W) - W / drain, solved exactly over the step.
	var fill := pow(rain, 1.5) * lerpf(RUNOFF_DRY, 1.0, S * S) * runoff_share(rain, S) / WATER_FILL if rain > .02 else 0.0
	var drain := 1.0 / lerpf(WATER_DRAIN_DRY, WATER_DRAIN_WET, S)
	var k2 := fill + drain
	var goal_w := fill / k2
	W = goal_w + (W - goal_w) * exp(-k2 * dt)
	if W < .002 and rain <= .02: W = 0.0
	return Vector3(clampf(F, 0.0, 1.0), clampf(S, 0.0, 1.0), clampf(W, 0.0, 1.0))

## Film, soil and standing water at one place as the rain there over the last hours made them: the
## map's own model for a single point (the writer's ground until the map is in, and with no maps).
static func point_history(field, place: Vector2, clock: float) -> Vector3:
	const SPAN := 21600.0
	const STEP := 60.0
	var windows := PackedFloat64Array()
	var cells: PackedFloat64Array = field._touching(place, clock - SPAN, clock, windows)
	if cells.is_empty(): return Vector3.ZERO
	var count := int(SPAN / STEP)
	var series: PackedFloat64Array = field._rain_series(place, cells, windows, clock - SPAN + STEP * .5, STEP, count)
	var s := Vector3.ZERO
	for k in count:
		if s == Vector3.ZERO and series[k] <= 0.0: continue
		var light := sky(field, place, clock - SPAN + (k + .5) * STEP)
		s = step_point(s, series[k], STEP, light.x, light.y)
	return s

## Shifts a level's state by whole texels (the map recentred); what comes in is zero till replayed.
static func _shift(level: Level, dx: int, dz: int) -> void:
	var n := level.n
	for ch in 4:
		var src: PackedFloat32Array = [level.f, level.s, level.w, level.a][ch]
		var dst := PackedFloat32Array()
		dst.resize(n * n)
		dst.fill(0.0)
		for row in n:
			var sr := row + dz
			if sr < 0 or sr >= n: continue
			var c0 := maxi(0, -dx); var c1 := mini(n, n - dx)
			for col in range(c0, c1): dst[row * n + col] = src[sr * n + col + dx]
		match ch:
			0: level.f = dst
			1: level.s = dst
			2: level.w = dst
			3: level.a = dst
	level.ix0 += dx; level.iz0 += dz

# ---------------------------------------------------------------- the node

static func attach(world_view, parent: Node) -> Node:
	var node: Node = load("res://game/weather_ground.gd").new()
	node.wv = world_view
	parent.add_child(node)
	return node

func _exit_tree() -> void:
	if _task >= 0:
		PoolJob.wait_for_task_completion(_task)
		_task = -1
	if _land_task >= 0:
		PoolJob.wait_for_task_completion(_land_task)
		_land_task = -1
	_publish_land({})
	_publish({})

func _origin() -> Vector3:
	return wv.coordinate_origin if wv != null and wv.get(&"coordinate_origin") != null else Vector3.ZERO

func _clock() -> float:
	if game != null and game.get(&"world") != null: return game.world.clock_seconds()
	return 0.0

## The game, or a picture tool's stand-in for it (anything at the root with a railway `world` and
## a `cam`), for the clock and the camera when the wet node has not handed one over.
var _find_wait := 0.0
func _find_game():
	_find_wait -= 1.0
	if _find_wait > 0.0 or not is_inside_tree(): return null
	_find_wait = 30.0
	for node in [get_tree().current_scene] + get_tree().root.get_children():
		if node != null and "world" in node and node.get(&"world") != null and "cam" in node: return node
	return null

## The camera's place in the field's frame.
func _place() -> Vector2:
	var cam: Camera3D = game.get(&"cam") if game != null else null
	if cam == null and is_inside_tree(): cam = get_viewport().get_camera_3d()
	if cam != null and cam.is_inside_tree():
		var eye := cam.global_position + _origin()
		return Vector2(eye.x, eye.z)
	return WeatherState.place

## TRAIN_GAME_GROUND_LOG=<seconds>: print a GROUNDLOG line that often (costs, values at the camera).
var _log_every := -1.0
static var _upload_log := OS.has_environment("TRAIN_GAME_DRIVER_SPIKES")
static var _idle := OS.get_environment("TRAIN_GAME_GROUND_IDLE") == "1"
var _log_wait := 0.0
var _main_us := []

func _ready() -> void:
	name = "WeatherGround"
	if OS.has_environment("TRAIN_GAME_GROUND_AB"): _ab_start = OS.get_environment("TRAIN_GAME_GROUND_AB").to_float()
	if OS.has_environment("TRAIN_GAME_GROUND_LOG"): _log_every = maxf(1.0, OS.get_environment("TRAIN_GAME_GROUND_LOG").to_float())

func _process(delta: float) -> void:
	var began := Time.get_ticks_usec()
	# The wet node's override (TRAIN_GAME_WET, or a picture tool setting it at any time).
	var parent := get_parent()
	if parent != null and "override" in parent: override = parent.override
	if _idle: return # development: TRAIN_GAME_GROUND_IDLE=1, no map and no worker (for A/B of hitches)
	_detail_wait -= delta
	if _detail_wait <= 0.0:
		_detail_wait = 1.0
		_detail_step()
	# Clear weather with a fixed level: nothing to do once the dry values are written.
	if override.x < 0.0 and WeatherState.field == null and WeatherState.wetness <= 0.0 and WeatherState.rain <= 0.0 and WeatherState.puddles <= 0.0 and _point == Vector3.ZERO and here == Color(0, 0, 0, 0) and _written_frames and _land_task < 0 and _task < 0:
		map_ready = true
		timing.main_us = Time.get_ticks_usec() - began
		return
	_sun_wait -= delta
	if _sun_wait <= 0.0:
		_sun_wait = .25
		_sun_step()
	_step(minf(delta, .1))
	_ready_check()
	timing.main_us = Time.get_ticks_usec() - began
	if _ab_start >= 0.0: _ab_step()
	if _log_every > 0.0:
		_main_us.append(timing.main_us)
		_log_wait -= delta
		if _log_wait <= 0.0:
			_log_wait = _log_every
			_main_us.sort()
			var mean := 0.0
			for u in _main_us: mean += u
			if not _main_us.is_empty(): mean /= _main_us.size()
			print("GROUNDLOG clock %.0f field %s here %s worker near %.1f ms far %.1f ms replay %.0f ms land %.0f ms; main mean %.3f ms max %.3f ms (%d frames) land here %s" % [_clock(), WeatherState.field != null, here, timing.near, timing.far, timing.replay, _land.ms if _land != null else -1.0, mean * .001, (_main_us[-1] if not _main_us.is_empty() else 0) * .001, _main_us.size(), land_at(_place() - Vector2(_origin().x, _origin().z))])
			_main_us.clear()

func _step(real: float) -> void:
	var field = WeatherState.field if override.x < 0.0 else null
	if game == null and field != null: game = _find_game()
	_land_step(real, field != null or here != Color(0, 0, 0, 0))
	if field != _field_was:
		# Another weather: the map is made again from its history (a sampling still running is
		# let finish on its worker and thrown away: never waited for here).
		_stale = _task >= 0
		_job = null
		_field_was = field
		_publish({})
		ready_clock = -INF
		_frames(Vector4.ZERO, Vector4.ZERO)
	if _task >= 0 and PoolJob.is_task_completed(_task):
		PoolJob.wait_for_task_completion(_task)
		_task = -1
		_task_job = null
		if not _stale and _job != null: _take()
		_stale = false
	if field == null or game == null:
		_fixed(real)
		return
	# A time skip or a load the map cannot step: it is dropped until its history is replayed (about
	# 2.5 s on the worker); meanwhile every place shows the camera's own weather as the writer has
	# snapped it (never the old map, never dry).
	var now_clock := _clock()
	if _field_clock > -INF and absf(now_clock - _field_clock) > SKIP and not _published.is_empty():
		_publish({})
		ready_clock = -INF
		_frames(Vector4(0, 0, 0, 1), Vector4(0, 0, 0, 1))
	_field_clock = now_clock
	if _published.is_empty():
		var ws := Color(WeatherState.wetness, maxf(WeatherState.wetness * .8, WeatherState.puddles), WeatherState.puddles, WeatherState.rain)
		if ws != here:
			here = ws
			_write_here(here)
			_frames(Vector4(0, 0, 0, 1.0 if here != Color(0, 0, 0, 0) else 0.0), Vector4(0, 0, 0, 1.0 if here != Color(0, 0, 0, 0) else 0.0))
	_wait -= real; _far_wait -= real
	if _task < 0 and _wait <= 0.0:
		_wait = UPDATE_EVERY
		if _job == null: _job = Job.new()
		_job.field = field
		_job.place = _place()
		_job.clock = _clock()
		_job.sun = _sun.w if _sun_known else -1.0
		_job.do_far = _far_wait <= 0.0 or _job.far == null
		if _job.do_far: _far_wait = FAR_EVERY
		_task_job = _job
		_task = PoolJob.add_task(_job.run, false, "weather ground")
	# The floating origin moves the scene's coordinates: the frames follow it.
	if not _published.is_empty() and _origin() != _frames_origin: _write_frames()

## A finished update: the images to the GPU, the frames, the values at the camera.
func _take() -> void:
	var j := _job
	if absf(j.clock - _clock()) > SKIP: return # made before a time skip: the next one replays
	var origin := _origin()
	var pub := {origin = Vector2(origin.x, origin.z)}
	pub.near = _snapshot(j.near)
	pub.far = _snapshot(j.far)
	if not j.atlas.is_empty():
		var up0 := Time.get_ticks_usec()
		var img := Image.create_from_data(GROUND_ATLAS.x, GROUND_ATLAS.y, false, Image.FORMAT_RGBA8, j.atlas)
		if _ground_tex == null:
			_ground_tex = ImageTexture.create_from_image(img)
			RenderingServer.global_shader_parameter_set("weather_ground_atlas", _ground_tex)
		else: _ground_tex.update(img)
		j.atlas = PackedByteArray()
		if _upload_log: print("GROUNDUPLOAD ground atlas %.2f ms at clock %.0f" % [(Time.get_ticks_usec() - up0) * .001, _clock()])
	timing.near = j.ms_near; timing.far = j.ms_far; timing.replay = j.ms_replay
	here = j.here
	ready_clock = j.clock
	_publish(pub)
	_write_frames()
	_write_here(here)

## What at() needs of a level: its lattice and the bytes as floats (a copy, never changed after).
static func _snapshot(level: Level) -> Dictionary:
	if level == null or not level.ready: return {}
	return {n = level.n, texel = level.texel, ix0 = level.ix0, iz0 = level.iz0,
		f = level.f.duplicate(), s = level.s.duplicate(), w = level.w.duplicate(), a = level.a.duplicate(), any = level.wet_any}

var _frames_origin := Vector3(INF, 0, 0)
func _write_frames() -> void:
	var origin := _origin()
	_frames_origin = origin
	var near: Dictionary = _published.get("near", {})
	var far: Dictionary = _published.get("far", {})
	var any := 1.0 if (bool(near.get("any", false)) or bool(far.get("any", false)) or here != Color(0, 0, 0, 0)) else 0.0
	_frames(_frame_of(near, origin, any), _frame_of(far, origin, any))

static func _frame_of(level: Dictionary, origin: Vector3, any: float) -> Vector4:
	if level.is_empty(): return Vector4(0, 0, 0, any)
	var size: float = float(level.n) * float(level.texel)
	var cx: float = (int(level.ix0) + int(level.n) * .5) * float(level.texel) - origin.x
	var cz: float = (int(level.iz0) + int(level.n) * .5) * float(level.texel) - origin.z
	return Vector4(cx, cz, 1.0 / size, any)

func _frames(near: Vector4, far: Vector4) -> void:
	if _written_frames and near == _near_frame and far == _far_frame: return
	_near_frame = near; _far_frame = far; _written_frames = true
	if _ab_off: near.z = 0.0; far.z = 0.0 # (the GPU measurement's rounds without the maps)
	RenderingServer.global_shader_parameter_set("weather_ground_frame", near)
	RenderingServer.global_shader_parameter_set("weather_ground_far_frame", far)

func _write_here(c: Color) -> void:
	if c == _here_written: return
	_here_written = c
	RenderingServer.global_shader_parameter_set("weather_ground_here", Vector4(c.r, c.g, c.b, c.a))

## A fixed level (or a tool without a railway clock): one value everywhere, the camera's.
func _fixed(real: float) -> void:
	var wet := WeatherState.wetness; var pud := WeatherState.puddles; var rain := WeatherState.rain
	if override.x >= 0.0: wet = override.x; pud = override.y; rain = override.z
	# The soil comes with them from the writer (weather_driver.gd _step_ground); a picture tool's
	# override has none of its own: as if it had long been so.
	_point = Vector3(wet, WeatherState.soil if override.x < 0.0 else wet * .8, pud)
	here = Color(wet, _point.y, pud, rain)
	if wet <= 0.0 and rain <= 0.0 and _point.y <= 0.0 and pud <= 0.0: _point = Vector3.ZERO
	_write_here(here)
	var any := 1.0 if here != Color(0, 0, 0, 0) else 0.0
	_frames(Vector4(0, 0, 0, any), Vector4(0, 0, 0, any))

## The sun for surfaces drying sun-side first, steam and the rainbow: global `weather_sun`, xyz
## the unit direction towards the sun (world, y up), w the direct sun at the camera 0..1 (the
## sun's height and the cloud: 0 at night and under a storm, 1 in the open at midday), from
## game/day_night.gd's sun as it lights the scene. Written when it has moved enough to see.
var _sun := Vector4.ZERO
var _sun_known := false
var _sun_wait := 0.0
func _sun_step() -> void:
	var dn = wv.get(&"day_night") if wv != null else null
	if dn == null or dn.get(&"sun") == null or (dn.state as Dictionary).is_empty(): return
	var light: DirectionalLight3D = dn.sun
	var dir: Vector3 = dn.state.get("sun", Vector3.UP)
	dir = dir.normalized() if dir.length() > .0001 else Vector3.UP
	var strength := clampf(light.light_energy / preload("res://game/day_night.gd").SUN_PEAK, 0.0, 1.0) if light.visible else 0.0
	var v := Vector4(dir.x, dir.y, dir.z, strength)
	_sun_known = true
	if absf(v.w - _sun.w) < .004 and Vector3(v.x, v.y, v.z).dot(Vector3(_sun.x, _sun.y, _sun.z)) > .99999: return
	_sun = v
	RenderingServer.global_shader_parameter_set("weather_sun", v)

## TRAIN_GAME_GROUND_AB=<seconds>: from then, the GPU cost of reading the maps in place: 12
## rounds of 90 frames with the maps' frames off (every place takes the camera's values, land
## neutral: no map samples past the first test), then on; prints GROUNDAB (median GPU ms of the
## last 70 frames of each round).
var _ab_start := -1.0
var _ab_frames := 0
var _ab_off := false
var _ab := {off = [], on = []}
var _ab_timing
func _ab_step() -> void:
	if _ab_timing == null: _ab_timing = preload("res://game/render_telemetry.gd").new()
	if Time.get_ticks_msec() * .001 < _ab_start: return
	var rid := get_viewport().get_viewport_rid()
	if _ab_frames == 0: RenderingServer.viewport_set_measure_render_time(rid, true)
	var off := (_ab_frames / 90) % 2 == 0
	if off != _ab_off:
		_ab_off = off
		_written_frames = false
		_frames(_near_frame, _far_frame)
		var zero := Vector4.ZERO
		RenderingServer.global_shader_parameter_set("weather_land_frame", zero if off else _land_written.get("near", zero))
		RenderingServer.global_shader_parameter_set("weather_land_far_frame", zero if off else _land_written.get("far", zero))
	if _ab_frames % 90 >= 20:
		var gpu: float = _ab_timing.sample(rid).x
		if gpu > 0.0: (_ab.off if off else _ab.on).append(gpu)
	_ab_frames += 1
	if _ab_frames >= 24 * 90:
		var a: Array = _ab.off; var b: Array = _ab.on
		a.sort(); b.sort()
		if not a.is_empty() and not b.is_empty():
			print("GROUNDAB gpu maps off %.3f ms (p90 %.3f)  on %.3f ms (p90 %.3f)  +%.3f ms  here %s" % [a[a.size() / 2], a[int(a.size() * .9)], b[b.size() / 2], b[int(b.size() * .9)], float(b[b.size() / 2]) - float(a[a.size() / 2]), here])
		_ab_start = -1.0; _ab_off = false; _written_frames = false
		_frames(_near_frame, _far_frame)
		_land_written = {}
		if not _land_frames.is_empty(): _land_write_frames()

## How much the weather's dear parts may spend, from the graphics preset (there is no weather key
## of its own): global `weather_detail` and WeatherGround.detail, 0 Performance, .5 Balanced,
## 1 High, 1.5 Epic, read from the options' automatic mesh detail (4, 2, 1, .5), which those
## presets set. Shaders: `if(weather_detail>=1.0)` for what only High and up draw.
static var detail := 1.0
var _detail_wait := 0.0
func _detail_step() -> void:
	var options = game.get(&"graphics_options") if game != null else null
	if options == null or not ("values" in options): return
	var mesh: float = float(options.values.get("mesh_detail", 1.0))
	var level := 1.5 if mesh <= .5 else (1.0 if mesh <= 1.0 else (.5 if mesh <= 2.0 else 0.0))
	if level == detail and _detail_written: return
	detail = level; _detail_written = true
	RenderingServer.global_shader_parameter_set("weather_detail", level)
var _detail_written := false

## Works out `map_ready` (see there) once a frame.
var _ready_logged := false
func _ready_check() -> void:
	var now := false
	var place := _place()
	var land_ok := _land_published.is_empty() == false and _land != null and _land.near != null and _land.near.centre().distance_to(place) < _land.near.n * _land.near.texel * .4
	if here == Color(0, 0, 0, 0) and (WeatherState.field == null or override.x >= 0.0): land_ok = true # dry: no land maps needed
	if WeatherState.field == null or override.x >= 0.0 or game == null:
		now = land_ok
	else:
		var near: Dictionary = _published.get("near", {})
		if not near.is_empty() and absf(_clock() - ready_clock) <= READY_CLOCK:
			var c := Vector2((int(near.ix0) + int(near.n) * .5) * float(near.texel), (int(near.iz0) + int(near.n) * .5) * float(near.texel))
			now = land_ok and c.distance_to(place) < float(near.n) * float(near.texel) * .4
	if now != map_ready and (now or _log_every > 0.0):
		if _log_every > 0.0: print("GROUNDREADY %s clock %.0f place %s here %s" % [now, _clock(), place, here])
		preload("res://game/journey_load_log.gd").mark("ground water map %s for this place (film, soil, standing water, rain now: %s)" % ["ready" if now else "not ready", here])
	map_ready = now

# ---------------------------------------------------------------- the shape of the land

## The land maps (game/weather_ground_land.gd): worked out on a worker while anything is wet,
## checked every LAND_EVERY s (nothing to do until the camera has moved a quarter of a map).
const Land := preload("res://game/weather_ground_land.gd")
const LAND_EVERY := 1.0
var _land: Land.Job
var _land_task := -1
var _land_wait := 0.0
var _land_tex: ImageTexture
var _land_frames := {}
## The last land maps published (for land_at()).
static var _land_published: Dictionary = {}

func _land_step(real: float, wet: bool) -> void:
	if _land_task >= 0 and PoolJob.is_task_completed(_land_task):
		PoolJob.wait_for_task_completion(_land_task)
		_land_task = -1
		if _land.changed: _land_take()
	if not _land_frames.is_empty() and _origin() != _land_origin: _land_write_frames()
	_land_wait -= real
	if not wet or _land_task >= 0 or _land_wait > 0.0 or wv == null or wv.get(&"geo") == null: return
	_land_wait = LAND_EVERY
	if _land == null:
		_land = Land.Job.new()
		_land.geo = wv.geo
		_land.roots = wv.geo.scenery_roots if wv.geo.elevation_roots == null else wv.geo.elevation_roots
	_land.place = _place()
	_land_task = PoolJob.add_task(_land.run, false, "weather land")

func _land_take() -> void:
	var up0 := Time.get_ticks_usec()
	var img := Image.create_from_data(Land.LAND_ATLAS.x, Land.LAND_ATLAS.y, false, Image.FORMAT_RGBA8, _land.atlas)
	if _land_tex == null:
		_land_tex = ImageTexture.create_from_image(img)
		RenderingServer.global_shader_parameter_set("weather_land_atlas", _land_tex)
	else: _land_tex.update(img)
	if _upload_log: print("GROUNDUPLOAD land atlas %.2f ms at clock %.0f" % [(Time.get_ticks_usec() - up0) * .001, _clock()])
	_land_frames = {near = [_land.near.ix0, _land.near.iz0, _land.near.n, _land.near.texel], far = [_land.far.ix0, _land.far.iz0, _land.far.n, _land.far.texel]}
	_publish_land({near = _land.near.bytes.duplicate(), far = _land.far.bytes.duplicate(), frames = _land_frames})
	_land_written = {}
	_land_write_frames()

var _land_written := {}
var _land_origin := Vector3(INF, 0, 0)
func _land_write_frames() -> void:
	var origin := _origin()
	_land_origin = origin
	_published_origin_land = Vector2(origin.x, origin.z)
	for key in ["near", "far"]:
		var f: Array = _land_frames[key]
		var size: float = float(f[2]) * float(f[3])
		var frame := Vector4((int(f[0]) + int(f[2]) * .5) * float(f[3]) - origin.x, (int(f[1]) + int(f[2]) * .5) * float(f[3]) - origin.z, 1.0 / size, 1.0)
		if _land_written.get(key) == frame: continue
		_land_written[key] = frame
		if not _ab_off: RenderingServer.global_shader_parameter_set("weather_land_frame" if key == "near" else "weather_land_far_frame", frame)

# ---------------------------------------------------------------- code that places things

## The four values at a place in the scene's (rebased) coordinates, as the shaders see them:
## Color(film, soil, standing water, rain now). Any thread.
static func at(scene_xz: Vector2) -> Color:
	var pub := published()
	if pub.is_empty(): return here
	var origin: Vector2 = pub.origin
	var p := scene_xz + origin
	var far_value := here
	var far: Dictionary = pub.get("far", {})
	if not far.is_empty():
		far_value = here.lerp(_level_value(far, p), _inside(far, p))
	var near: Dictionary = pub.get("near", {})
	if near.is_empty(): return far_value
	return far_value.lerp(_level_value(near, p), _inside(near, p))

## The shape of the land at a place (scene coordinates), as weather_land_raw() in the shader:
## Vector4(gather -1..1, flow 0..1, downhill x slope in x, z). Neutral beyond the maps. Any thread.
static func land_at(scene_xz: Vector2) -> Vector4:
	var pub := published_land()
	if pub.is_empty() or _published_origin_land == null: return Vector4.ZERO
	var p: Vector2 = scene_xz + _published_origin_land
	var out := Vector4(0, 0, 0, 0)
	for key in ["far", "near"]:
		var f: Array = pub.frames[key]
		var n: int = f[2]; var texel: float = f[3]
		var u: float = p.x / texel - int(f[0]); var v: float = p.y / texel - int(f[1])
		var e := minf(minf(u / n, 1.0 - u / n), minf(v / n, 1.0 - v / n))
		var inside := smoothstep(0.0, .06 if key == "far" else .1, e)
		if inside <= 0.0: continue
		var bytes: PackedByteArray = pub[key]
		var c0 := clampi(floori(u - .5), 0, n - 1); var r0 := clampi(floori(v - .5), 0, n - 1)
		var c1 := mini(c0 + 1, n - 1); var r1 := mini(r0 + 1, n - 1)
		var fu := clampf(u - .5 - c0, 0.0, 1.0); var fv := clampf(v - .5 - r0, 0.0, 1.0)
		var val := Vector4()
		for ch in 4:
			var a := lerpf(bytes[(r0 * n + c0) * 4 + ch], bytes[(r0 * n + c1) * 4 + ch], fu)
			var b := lerpf(bytes[(r1 * n + c0) * 4 + ch], bytes[(r1 * n + c1) * 4 + ch], fu)
			val[ch] = lerpf(a, b, fv) / 255.0
		out = out.lerp(Vector4(val.x * 2.0 - 1.0, val.y, val.z * 2.0 - 1.0, val.w * 2.0 - 1.0), inside)
	# The downhill vector is stored as direction x sqrt(slope).
	var d := Vector2(out.z, out.w)
	return Vector4(out.x, out.y, d.x * d.length(), d.y * d.length())
## The floating origin (x, z) the land maps were last published under (land_at).
static var _published_origin_land = null

## 1 well inside a level, falling to 0 over the outer EDGE share of it (as the shader).
const EDGE := .08
static func _inside(level: Dictionary, p: Vector2) -> float:
	var size: float = float(level.n) * float(level.texel)
	var u: float = (p.x / float(level.texel) - int(level.ix0)) / float(level.n)
	var v: float = (p.y / float(level.texel) - int(level.iz0)) / float(level.n)
	var e := minf(minf(u, 1.0 - u), minf(v, 1.0 - v))
	return smoothstep(0.0, EDGE, e) if size > 0.0 else 0.0

static func _level_value(level: Dictionary, p: Vector2) -> Color:
	var n: int = level.n; var texel: float = level.texel
	var u: float = p.x / texel - int(level.ix0) - .5; var v: float = p.y / texel - int(level.iz0) - .5
	var c0 := clampi(floori(u), 0, n - 1); var r0 := clampi(floori(v), 0, n - 1)
	var c1 := mini(c0 + 1, n - 1); var r1 := mini(r0 + 1, n - 1)
	var fu := clampf(u - c0, 0.0, 1.0); var fv := clampf(v - r0, 0.0, 1.0)
	var out := Color()
	var keys := ["f", "s", "w", "a"]
	for ch in 4:
		var arr: PackedFloat32Array = level[keys[ch]]
		# As the GPU sees it: 8 bits a channel.
		var q00 := roundf(arr[r0 * n + c0] * 255.0) / 255.0; var q01 := roundf(arr[r0 * n + c1] * 255.0) / 255.0
		var q10 := roundf(arr[r1 * n + c0] * 255.0) / 255.0; var q11 := roundf(arr[r1 * n + c1] * 255.0) / 255.0
		out[ch] = lerpf(lerpf(q00, q01, fu), lerpf(q10, q11, fu), fv)
	return out
