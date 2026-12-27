extends RefCounted
## What the rain has done to one train's bodies so far (docs/wet-weather.md, "A train's water
## history", 23 December 2026; the user: "I still don't find the weather effects accumulative
## ... especially water physics on train body"). Presentation only: read from the train and the
## weather, never by the railway, adhesion, timetable or a save.
##
## Each vehicle carries how wet its two sides and its roof are, how much water is running down
## each side, what stands on the roof, how far the rain has washed each side and how much dirt
## the wheels have thrown up the lower panels. The amounts move in railway seconds and by sums
## that take any step (a time skip, fast-forward): rain wets the roof in under a minute, the
## windward side next, the lee side last; the running water builds over a minute or two and goes
## on for minutes after the rain; the body then dries by its speed, the sun and the hour.
## The roof's water also has a level that tips: braking throws it forward, starting throws it
## back, and what passes the ends pours off (surge).
## Pure sums, tested in tests/test_train_wetness.gd. game/weather_train_water.gd steps it and
## hands it to the body shaders (game/shaders/train_streams.gdshaderinc).

## One vehicle's numbers, each 0..1 (sides are the model's +x and -x).
enum {FILM_P, FILM_N, ROOF, RUN_P, RUN_N, POOL, WASH_P, WASH_N, BAND, SIZE}

## Seconds to wet in a downpour, square to the rain.
const ROOF_WETS := 14.0
const SIDE_WETS := 30.0
## Seconds to dry, standing, by a cloudy day; the roof's standing water goes slower.
const SIDE_DRIES := 520.0
const ROOF_DRIES := 700.0
const POOL_DRIES := 1500.0
## The running water: how fast it builds, how fast most of it goes, and the long tail (gutters,
## ledges and window rubbers emptying) that keeps a stood train dripping for minutes.
const RUN_BUILDS := 45.0
const RUN_FALLS := 25.0
const RUN_TAIL := 260.0
const TAIL_SHARE := 0.38
## The roof's level: rises in a downpour in a minute or two, sheds to what its hollows keep.
const POOL_FILLS := 75.0
const POOL_SHEDS := 60.0
const POOL_KEEPS := 0.35
## A downpour washes a side in about this long; the wheels dirty it again over a quarter hour.
const WASHES := 1500.0
const BAND_BUILDS := 900.0

## The rain a side takes (1 = as a level roof in a downpour), with the wind blowing `on` to it
## in m/s (negative: it is in the lee) and the train running at `speed`.
static func side_catch(on: float, speed: float) -> float:
	var driven := clampf(0.42 + on * 0.11, 0.12, 1.25)
	# (Running, the rain meets the train at a slant and the air folds it round on to both sides.)
	return driven + 0.25 * smoothstep(5.0, 28.0, speed)

static func fresh() -> PackedFloat32Array:
	var c := PackedFloat32Array(); c.resize(SIZE); return c

## A vehicle as it is after a long while in this weather (the first time a train is seen: where
## it has been is not known, the ground around it is).
static func settled(rain: float, wet: float, pud: float, cover_p := 0.0, cover_n := 0.0) -> PackedFloat32Array:
	var c := fresh()
	c[FILM_P] = wet * (1.0 - 0.3 * cover_p); c[FILM_N] = wet * (1.0 - 0.3 * cover_n); c[ROOF] = wet
	c[RUN_P] = run_goal(rain, 0.42) * (1.0 - cover_p); c[RUN_N] = run_goal(rain, 0.42) * (1.0 - cover_n)
	c[POOL] = maxf(pool_goal(rain), minf(pud, wet) * POOL_KEEPS)
	c[WASH_P] = pud * 0.6; c[WASH_N] = pud * 0.6
	c[BAND] = 0.4 * wet
	return c

## The running water a side comes to in a rain.
static func run_goal(rain: float, catch: float) -> float:
	return clampf(pow(clampf(rain, 0.0, 1.0), 1.2) * (0.55 + 0.75 * catch), 0.0, 1.0)

static func pool_goal(rain: float) -> float:
	return smoothstep(0.02, 0.9, rain)

## How fast a wet body dries against standing on a cloudy day: the air past it, the sun (0..1),
## the night.
static func drying(speed: float, sun: float, night: float) -> float:
	return (1.0 + speed / 9.0) * (1.0 + 1.8 * sun) * lerpf(1.0, 0.55, night)

static func _towards(value: float, goal: float, dt: float, seconds: float) -> float:
	return lerpf(value, goal, 1.0 - exp(-dt / maxf(seconds, 0.01)))

## One vehicle, `dt` railway seconds on. `cover_*`: how far each side is under a platform roof;
## `roofed`: the whole vehicle is out of the rain (a tunnel). `on`: the wind on to its +x side.
static func step(c: PackedFloat32Array, dt: float, rain: float, on: float, speed: float, cover_p: float, cover_n: float, roofed: float, sun: float, night: float, spray: float) -> void:
	if dt <= 0.0: return
	var open := rain * (1.0 - roofed)
	var dries := drying(speed, sun * (1.0 - roofed), night)
	# The roof.
	if open > 0.02:
		c[ROOF] = _towards(c[ROOF], 1.0, dt, ROOF_WETS / pow(open, 0.9))
		c[POOL] = _towards(c[POOL], pool_goal(open), dt, POOL_FILLS / maxf(open, 0.2)) if c[POOL] < pool_goal(open) else _towards(c[POOL], pool_goal(open), dt, POOL_SHEDS)
	else:
		c[ROOF] = maxf(c[ROOF] - dt / ROOF_DRIES * dries, 0.0)
		if c[POOL] > POOL_KEEPS: c[POOL] = _towards(c[POOL], POOL_KEEPS * 0.95, dt, POOL_SHEDS)
		c[POOL] = maxf(c[POOL] - dt / POOL_DRIES * dries, 0.0)
	for side in 2:
		var cover := cover_p if side == 0 else cover_n
		var caught := open * (1.0 - cover)
		var catch := side_catch(on if side == 0 else -on, speed)
		var film := c[FILM_P + side]
		var run := c[RUN_P + side]
		if caught > 0.02:
			film = _towards(film, clampf(0.55 + caught * (0.6 + catch), 0.0, 1.0), dt, SIDE_WETS / (pow(caught, 0.8) * maxf(catch, 0.12) * 1.6))
			c[WASH_P + side] = _towards(c[WASH_P + side], 1.0, dt, WASHES / maxf(caught * catch * 1.6, 0.02))
		else:
			# (Nothing dries while water still runs down over it.)
			film = maxf(film - dt / SIDE_DRIES * dries * (1.0 - smoothstep(0.02, 0.2, run)), 0.0)
		# (No more runs than the wetted side feeds: the first minute is streaks, not sheets.)
		var goal := run_goal(caught, catch) * smoothstep(0.15, 0.85, film)
		if goal > run: run = _towards(run, goal, dt, RUN_BUILDS / maxf(caught, 0.25))
		elif run > TAIL_SHARE: run = maxf(_towards(run, 0.0, dt, RUN_FALLS), maxf(goal, TAIL_SHARE * 0.98)) if dt < RUN_TAIL else goal
		else: run = maxf(_towards(run, 0.0, dt, RUN_TAIL / (1.0 + speed / 25.0)), goal)
		c[FILM_P + side] = film; c[RUN_P + side] = run
	c[BAND] = _towards(c[BAND], 1.0 if spray > 0.0 else 0.0, dt, BAND_BUILDS / maxf(spray, 0.05) if spray > 0.0 else 20000.0)

## ---- the roof's water tipping (one for the train: every vehicle brakes alike) ----
## The level's tilt answers the train's acceleration as a sprung, damped mass: a hard brake
## tips it in under two seconds and it swings back once or twice after the stop.
const TIP_PERIOD := 2.6
const TIP_DAMPING := 0.28
## The acceleration (m/s^2) that tips the water as far as it goes.
const TIP_FULL := 0.75
## Water pours off an end when the tilt passes this.
const POUR_FROM := 0.22
var tilt := 0.0          # -1..1, + towards the rear of the train
var _tilt_v := 0.0
## What pours off the ends now, 0..1: the forward end of each vehicle, the rear end; and over the
## sides, both by the slosh.
var pour_front := 0.0
var pour_rear := 0.0
var shoulder := 0.0
## How much there is left to throw: spent by a pour, given back as the roof refills.
var charge := 1.0

## What your own train's roof throws forward now, for its windscreen (game/windshield_rain.gd).
static var cab_pour := 0.0

func tip(dt: float, acceleration: float, pool: float) -> void:
	var w := TAU / TIP_PERIOD
	var goal := clampf(acceleration / TIP_FULL, -1.0, 1.0)
	var left := minf(dt, 3.0)
	while left > 0.0:
		var h := minf(left, 0.05); left -= h
		_tilt_v += ((goal - tilt) * w * w - 2.0 * TIP_DAMPING * w * _tilt_v) * h
		tilt = clampf(tilt + _tilt_v * h, -1.4, 1.4)
	var water := smoothstep(0.12, 0.8, pool) * charge
	pour_front = clampf((-tilt - POUR_FROM) / 0.6, 0.0, 1.0) * water
	pour_rear = clampf((tilt - POUR_FROM) / 0.6, 0.0, 1.0) * water
	shoulder = clampf(absf(_tilt_v) * 0.35, 0.0, 1.0) * water
	charge = clampf(charge - (pour_front + pour_rear) * dt * 0.09 + dt * 0.02, 0.0, 1.0)

## ---- where a vehicle is sheltered ----
## Platform roofs by the track edge beside them: {edge: [[side of the edge (+1 right), runs], ...]}.
static func sheds(world) -> Dictionary:
	var out := {}
	var Bands := preload("res://game/station_platform_bands.gd")
	var Civil := preload("res://game/station_platform_civil.gd")
	for station: Dictionary in world.stations:
		for face: Dictionary in Bands.faces(station):
			var runs := Civil.shed_runs(world.graph, station, face)
			if runs.is_empty(): continue
			if not out.has(face.edge): out[face.edge] = []
			(out[face.edge] as Array).append([float(face.platform_side), runs])
	return out

## The share of a vehicle's side under a platform roof: its middle at `s` on the edge, `half`
## metres each way. Vector2(right of the edge's own direction, left).
static func shelter(sheds_of: Array, s: float, half: float) -> Vector2:
	var right := 0.0; var left := 0.0
	for entry: Array in sheds_of:
		var under := 0.0
		for run: Array in entry[1]:
			var lo: float = float(run[0]) - 6.0; var hi: float = float(run[-1]) + 6.0
			under += maxf(minf(s + half, hi) - maxf(s - half, lo), 0.0)
		under = clampf(under / maxf(half * 2.0, 0.1), 0.0, 1.0)
		if float(entry[0]) > 0.0: right = maxf(right, under)
		else: left = maxf(left, under)
	return Vector2(right, left)
