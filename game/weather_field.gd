extends RefCounted
## The weather over the whole map (8 Dec 2026): rain cells that form, drift with the
## south-west monsoon, mature and die, at real sizes. Presentation only: never read by the
## simulation. docs/weather.md "The weather field".
##
## Pure and deterministic: everything is a function of (preset, seed, railway clock in
## seconds, place). No nodes, no scene tree. Safe to call from worker threads: the only
## mutable state is a cache of generated cells, behind a Mutex; what it holds is never
## changed after it is stored.
##
## FRAME. Places are `Vector2(x, z)` in metres in the railway graph's frame (the world's
## graph positions before the floating origin is subtracted): x east, z SOUTH, origin near
## Ernakulam South. It is the surveyed alignment, close to an equirectangular projection
## about 9.97 N 76.29 E (x = (lon - 76.29) * 109.7 km, z = (9.969 - lat) * 110.8 km).
## The railway spans x -58 km (Kozhikode) .. +128 km (Nagercoil), z -147 km (Nilambur,
## Kozhikode) .. +200 km (Nagercoil); Coimbatore is near (73, -114) km. With the Dindigul line
## it reaches x +204 km (Madurai), and cells are born over EAST_TO's strip as well. Cells are born over
## BOX_FROM .. BOX_TO, which takes in the sea upwind and the ghats beyond.
##
## SHAPE. A cell is not a disc: an ellipse drawn out along its drift (1-1.9 times, storms
## 1.3-2.6, its area kept), a rim warped by slow 2nd, 3rd and 5th harmonics fixed to the cell
## (it changes slowly over its life), and its heavy core towards the leading side. Driving
## along its edge the rain comes and goes. In `cells_near`, `radius` and `core` are bounding
## values (circles round the centre that hold all its rain and its core); `length`, `width`
## (the ellipse's semi-axes before the warp, m), `heading` (its long axis, atan2(dx, dz)) and
## `core_centre` give the true shape roughly; `sample` and `grid` use the true shape.
##
## The cells near the camera: game/weather_driver.gd samples this field on a worker thread a
## few times a second and publishes the result in WeatherState: `WeatherState.cells` is the
## latest `cells_near(WeatherState.place, clock, CELLS_REACH)` (a fresh Array each time it
## is published, never changed after; read it, do not sample the field again per frame), and
## `WeatherState.cells_clock` the clock it was made for.
const WeatherFieldScript := preload("res://game/weather_field.gd")

const VERSION := 1
## Cells are generated per BUCKET seconds of birth time.
const BUCKET := 900.0
## The longest a cell lives (a storm), seconds.
const MAX_LIFE := 9000.0
## The longest a sheet of steady rain lives (presets with `sheets`), seconds.
const SHEET_LIFE := 21600.0
## Cloud before the first rain and after the last, as shares of a cell's life.
const PRE := .12
const POST := .18
const BOX_FROM := Vector2(-170000.0, -240000.0)
const BOX_TO := Vector2(200000.0, 250000.0)
## The strip east of the box, over the plain beyond Madurai and the Gulf of Mannar: its own
## cells, added to the box's (which stay the same for a seed), with the Dindigul line built.
const EAST_TO := 300000.0
## With the railway into Chennai the strip goes this far east and north, over the plain to the Bay of Bengal.
const CHENNAI_CORNER := Vector2(480000.0, -420000.0)
## How far cells are published round the camera (WeatherState.cells).
const CELLS_REACH := 60000.0
## Rain levels: rain-rate bounds of light, medium, heavy, stormy (as Weather.level_for_rain).
const BOUNDS := [.05, .36, .62, .87]
const RAIN_STEPS := ["overcast", "light", "medium", "heavy", "stormy"]
## Cloud darkening at rain-equivalent 0, .25, .5, .75, 1 (game/weather.gd's levels' `dark`).
const DARK := [.08, .20, .36, .54, .70]
## The south-west monsoon's flow near the ground: from the west-south-west, towards the
## east-north-east (x east, z south), as game/weather_driver.gd's WIND_TOWARDS.
const MONSOON := Vector2(.88, -.47)

## The coast, north to south and round Kanyakumari (lat, lon converted as in the header).
## Land lies to the left of the walk in this frame (cross product < 0).
const COAST := [Vector2(-119600, -224400), Vector2(-57000, -141900), Vector2(-47200, -112000),
	Vector2(-40600, -89900), Vector2(-29600, -64400), Vector2(-12100, -27800), Vector2(-5500, 0),
	Vector2(3300, 53200), Vector2(17600, 88600), Vector2(31800, 120700), Vector2(45000, 137300),
	Vector2(69100, 165000), Vector2(80100, 176000), Vector2(105300, 190500), Vector2(138200, 209300),
	Vector2(187600, 196000)]
## The crest of the Western Ghats, north to south (Wayanad, the Nilgiri edge above Nilambur,
## Silent Valley, the Palakkad gap, Nelliampathy, Anamudi, Idukki, Sabarimala, Agasthyamala,
## Mahendragiri). West of it is the windward slope.
const CREST := [Vector2(-37300, -202900), Vector2(12100, -164000), Vector2(34000, -130800),
	Vector2(60000, -95000), Vector2(50500, -58700), Vector2(77900, -14500), Vector2(94300, 40900),
	Vector2(105300, 96300), Vector2(99800, 151700), Vector2(127200, 179400), Vector2(140000, 205000)]
## Places where showers gather most: the Palakkad gap and the slopes above Nilambur.
const HOTSPOTS := [Vector3(45000, -93000, 26000), Vector3(-2000, -150000, 22000)]

## A cell in the bucket arrays: STRIDE floats.
## C_LEE: the age at which the cell crosses into the rain shadow east of the crest (2 never).
## C_E: elongation along the drift (the ellipse is C_R * sqrt(C_E) long, C_R / sqrt(C_E) wide);
## C_A2..C_P5: the rim's warp (amplitudes and phases of its 2nd, 3rd and 5th harmonics, an 8th from them);
## C_OFF: the core's offset towards the leading side, in radii.
enum {C_ID, C_BORN, C_LIFE, C_X, C_Z, C_VX, C_VZ, C_R, C_CORE, C_PEAK, C_STORM, C_TOP, C_LEE,
	C_E, C_A2, C_P2, C_A3, C_P3, C_A5, C_P5, C_OFF, STRIDE}

var preset: String
var seed: int
## The player's sliders over the preset (tuning_keys()), only those not 0.
var tuning: Dictionary = {}
var _p: Dictionary
var _lock := Mutex.new()
var _cache := {}

## The presets in menu order. Each: id, name, summary, and how its cells form:
##   density   cells alive per 10 000 km^2 where they form most readily (weight 1)
##   cluster   how many more cells a group has on average (lines along the ghats and the
##             coast, squall lines across the flow, merged clumps)
##   storms    share of cells that are storms (bigger, longer)
##   electric  (optional, 1) share of the storms with lightning (storm .6-1; the rest .1-.3):
##             the south-west monsoon has little lightning
##   sheets    (optional) sheets of steady rain alive per 10 000 km^2 (widespread rain): 36-64 km
##             across before drawing out, 3-6 hours, slow, light to medium; showers are their cores
##   peak      rain at a shower's core, lowest .. highest (0..1)
##   size      a shower's radius to where its rain ends, metres, smallest .. largest
##   speed     drift, m/s;  drift  direction it moves towards (x east, z south)
##   sea, coast, land, ghats, lee   where cells form (weights; ghats = windward slopes)
##   diurnal   0 every hour alike .. 1 land cells in the afternoon, sea cells at night
##   night     extra storms by night (stormy night)
##   inland    (optional) metres inland past which cells rain themselves out (an offshore
##             trough: the rain stays on the coastal belt)
##   tops      (optional) a storm's cloud top, metres, lowest .. highest (11-15 km); the
##             higher, the darker under it (STORM GLOOM)
##   hour      (optional) the hour the weather screen shows it at
##   window    (optional) [from, full, fading, gone, floor] hours: its own day of forming
##             cells instead of `diurnal` (past midnight as 24+); `floor` the rest of the day
##   cover_build (optional) [from, full, fading, gone, amount]: cloud building through the day
##   cover     the cloud between cells, 0..1;  wind  mean wind between cells, m/s
##   dry       the level between cells when the cloud is thin
static func presets() -> Array:
	return [
		{id = "break", name = "Break in the monsoon", summary = "Mostly dry and humid; a few afternoon showers and the odd thunderstorm over the ghats",
			density = 6.0, cluster = 0.4, storms = .12, peak = Vector2(.30, .75), size = Vector2(2500, 7000), speed = 3.0, drift = Vector2(-.6, .3),
			sea = .02, coast = .0, land = .08, ghats = 1.0, lee = .05, diurnal = .9, night = 0.0, cover = .30, wind = 1.2, dry = "hazy", electric = 0.4},
		{id = "scattered", name = "Scattered showers", summary = "Showers here and there, sunshine between them, a little more over the hills",
			density = 18.0, cluster = 0.7, storms = .03, peak = Vector2(.25, .75), size = Vector2(2500, 8000), speed = 6.0, drift = MONSOON,
			sea = .55, coast = .25, land = .55, ghats = 1.0, lee = .1, diurnal = .45, night = 0.0, cover = .50, wind = 2.0, dry = "clear", electric = 0.1, tops = Vector2(10500.0, 13000.0)},
		{id = "changing", name = "Active monsoon", summary = "Many showers off the sea and over the ghats, a few storms; dull grey between them",
			density = 22.0, cluster = 2.0, storms = .07, peak = Vector2(.35, .9), size = Vector2(3000, 10000), speed = 9.0, drift = MONSOON,
			sea = .6, coast = .3, land = .5, ghats = 1.3, lee = .1, diurnal = .25, night = 0.0, cover = .82, wind = 3.0, dry = "overcast", electric = 0.05, tops = Vector2(10500.0, 14500.0)},
		{id = "coast", name = "Heavy rain on the coast", summary = "Big, heavy showers crowding in off the sea along the coast; the hills drier",
			density = 26.0, cluster = 2.5, storms = .1, peak = Vector2(.55, 1.0), size = Vector2(5000, 12000), speed = 5.0, drift = MONSOON,
			sea = 1.0, coast = 1.6, land = .06, ghats = .08, lee = .0, diurnal = .15, night = 0.0, cover = .8, wind = 3.5, dry = "overcast", inland = 22000.0, electric = 0.02, tops = Vector2(10500.0, 13000.0)},
		{id = "ghat_storms", name = "Storms over the ghats", summary = "Thunderstorms build over the hills in the afternoon and drift down; the coast mostly dry",
			density = 13.0, cluster = 2.0, storms = .75, peak = Vector2(.45, .9), size = Vector2(3500, 9000), speed = 5.0, drift = Vector2(-.75, .25),
			sea = .0, coast = .0, land = .12, ghats = 1.0, lee = .1, diurnal = .85, night = 0.0, cover = .45, wind = 1.5, dry = "hazy", electric = 0.6, tops = Vector2(13000.0, 16500.0), hour = 16.0,
			cover_build = [10.5, 13.5, 21.0, 27.0, .3]},
		{id = "widespread", name = "Widespread rain", summary = "Rain nearly everywhere: big overlapping areas of steady rain under a low grey sky",
			density = 7.0, cluster = 2.0, storms = .03, peak = Vector2(.45, .85), size = Vector2(4000, 10000), speed = 7.0, drift = MONSOON,
			sea = .9, coast = .6, land = .9, ghats = .8, lee = .1, diurnal = .0, night = 0.0, cover = .97, wind = 3.0, dry = "overcast",
			sheets = 9.0, electric = .1, tops = Vector2(10500.0, 12500.0)},
		{id = "stormy_night", name = "Stormy night", summary = "Storms roll in off the sea after dark and on through the night; calmer by day",
			density = 6.5, cluster = 2.0, storms = .55, peak = Vector2(.45, 1.0), size = Vector2(4000, 10000), speed = 8.0, drift = MONSOON,
			sea = 1.0, coast = .6, land = .5, ghats = .7, lee = .05, diurnal = .2, night = .9, cover = .7, wind = 3.0, dry = "overcast", electric = 0.12, tops = Vector2(12500.0, 16000.0), hour = 23.0},
		{id = "severe", name = "Severe thunderstorms", summary = "Pre-monsoon (April-May): a hot, hazy morning; storms build over the hills from late morning and lines of them cross the line from midday into the night, under a dark threatening sky; much lightning",
			density = 24.0, cluster = 3.0, storms = .8, peak = Vector2(.55, 1.0), size = Vector2(6000, 12000), speed = 7.0, drift = Vector2(-.85, .2),
			sea = .15, coast = .45, land = .9, ghats = 1.0, lee = .15, diurnal = .85, night = 0.0, cover = .45, wind = 2.0, dry = "hazy", electric = .7,
			tops = Vector2(14500.0, 17000.0), hour = 17.0, window = [9.5, 13.0, 21.5, 26.5, .06], cover_build = [9.0, 12.0, 23.0, 30.0, .45]},
	]

static func preset_ids() -> Array:
	var out := []
	for p in presets(): out.append(p.id)
	return out

static func has_preset(id: String) -> bool:
	return id in preset_ids()

static func preset_info(id: String) -> Dictionary:
	for p in presets():
		if p.id == id: return p
	return {}

## A field for one run. `tuning`: the player's sliders over the preset (tuning_keys(), each
## -1..1, 0 or missing the preset as it is).
static func make(preset_id: String, seed_value: int, tuning_values: Dictionary = {}) -> WeatherFieldScript:
	var f: WeatherFieldScript = WeatherFieldScript.new()
	f.preset = preset_id if has_preset(preset_id) else "changing"
	f.seed = seed_value
	f.tuning = clean_tuning(tuning_values)
	f._p = tuned(preset_info(f.preset), f.tuning)
	return f

## The sliders, in order: id, name, hint, and the words at the low and high ends.
static func tuning_keys() -> Array:
	return [
		{id = "rain", name = "Rain", hint = "How much of the map and of the day has rain: fewer or more showers and rain areas", low = "drier", high = "wetter"},
		{id = "strength", name = "Strength", hint = "How heavy the rain in them is", low = "lighter", high = "heavier"},
		{id = "lightning", name = "Lightning", hint = "How many storms there are and how many of them carry lightning (none at the left end)", low = "none", high = "much"},
		{id = "spread", name = "Where", hint = "Where it falls: on the coast and out at sea, or on the hills and in the Palakkad gap", low = "coast", high = "hills"},
		{id = "variety", name = "Variety", hint = "Even and alike, or very uneven: a few big systems with long dry gaps between", low = "even", high = "uneven"},
		{id = "speed", name = "Speed", hint = "How fast the weather drifts across the land", low = "slow", high = "fast"},
	]

## Tuning with only known keys, each clamped to -1..1; zeros dropped.
static func clean_tuning(values: Dictionary) -> Dictionary:
	var out := {}
	for key in tuning_keys():
		var v = values.get(key.id, 0.0)
		if (v is float or v is int) and float(v) != 0.0: out[key.id] = clampf(float(v), -1.0, 1.0)
	return out

## The preset with the sliders applied (the preset itself, untouched, with none).
static func tuned(base: Dictionary, t: Dictionary) -> Dictionary:
	if t.is_empty(): return base
	var p := base.duplicate()
	var rain: float = t.get("rain", 0.0)
	if rain != 0.0:
		var more := pow(2.0, 1.4 * rain)
		p.density = float(p.density) * more
		# (Sheets already cover most of the map: fewer more of them, which also keeps the cost.)
		if p.has("sheets"): p.sheets = float(p.sheets) * pow(2.0, .6 * rain)
		p.cover = clampf(float(p.cover) + .12 * rain, 0.0, 1.0)
	var strength: float = t.get("strength", 0.0)
	if strength != 0.0:
		var pk: Vector2 = p.peak
		p.peak = Vector2(clampf(pk.x + .2 * strength, .12, .95), clampf(pk.y + .2 * strength, .3, 1.0))
		p.sheet_peak = Vector2(clampf(.2 + .1 * strength, .1, .4), clampf(.42 + .18 * strength, .22, .65))
		p.storm_peak = Vector2(clampf(.85 + .1 * strength, .6, .97), 1.0 if strength > -.5 else lerpf(1.0, .85, -strength))
	var lightning: float = t.get("lightning", 0.0)
	if lightning != 0.0:
		p.storms = clampf(float(p.storms) * pow(2.5, lightning), 0.0, .9)
		var e := float(p.get("electric", 1.0))
		p.electric = e * (1.0 + lightning) if lightning < 0.0 else lerpf(e, 1.0, .75 * lightning)
	var spread: float = t.get("spread", 0.0)
	if spread != 0.0:
		var hills := 1.0 + 1.5 * maxf(spread, 0.0) - .8 * maxf(-spread, 0.0)
		var coast := 1.0 + 1.5 * maxf(-spread, 0.0) - .85 * maxf(spread, 0.0)
		p.ghats = float(p.ghats) * hills; p.land = float(p.land) * lerpf(1.0, hills, .5)
		p.sea = float(p.sea) * coast; p.coast = float(p.coast) * coast
		if float(p.coast) == 0.0 and spread < 0.0: p.coast = .4 * -spread
		if float(p.sea) == 0.0 and spread < 0.0: p.sea = .3 * -spread
		p.spread = spread
	var variety: float = t.get("variety", 0.0)
	if variety != 0.0:
		p.cluster = float(p.get("cluster", 1.0)) * pow(2.5, variety) + maxf(variety, 0.0) * 1.5
		var size: Vector2 = p.size
		var mid := (size.x + size.y) * .5
		if variety < 0.0: p.size = Vector2(lerpf(size.x, mid, -variety * .7), lerpf(size.y, mid, -variety * .7))
		else:
			p.size = Vector2(size.x * (1.0 - .3 * variety), size.y * (1.0 + .4 * variety))
			p.uneven = variety
	var speed: float = t.get("speed", 0.0)
	if speed != 0.0: p.speed = float(p.speed) * pow(2.0, speed)
	return p

## A new random seed (a new journey).
static func random_seed() -> int:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	return int(rng.randi() & 0x3fffffff)

func to_save() -> Dictionary:
	var out := {preset = preset, seed = seed, version = VERSION}
	if not tuning.is_empty(): out.tuning = tuning.duplicate()
	return out

## A field from a save; a missing or broken entry gives a fresh random seed.
static func from_save(data: Dictionary) -> WeatherFieldScript:
	var id := str(data.get("preset", "changing"))
	var s = data.get("seed")
	var t = data.get("tuning", {})
	if not (t is Dictionary): t = {}
	if not (s is int or s is float): return make(id, random_seed(), t)
	return make(id, int(s), t)

# ---------------------------------------------------------------- the cells

## The cells born in bucket `b` (birth times b*BUCKET .. (b+1)*BUCKET), generated once.
func _bucket(b: int) -> PackedFloat64Array:
	_lock.lock()
	var hit = _cache.get(b)
	_lock.unlock()
	if hit != null: return hit
	var made := _generate(b)
	_lock.lock()
	if _cache.size() > 160: _cache.clear()
	_cache[b] = made
	_lock.unlock()
	return made

func _mean_life() -> float:
	var st: float = _p.storms
	return (1.0 - st) * 2400.0 + st * 6000.0

## Upper bound of the formation weight, for the rejection draw.
func _fav_max() -> float:
	var base := maxf(maxf(float(_p.sea), float(_p.land)), float(_p.lee))
	var daily := 1.0 if _p.has("window") else 1.0 + float(_p.diurnal) * 5.0 / 3.0
	var bound_now := (base + float(_p.coast) + float(_p.ghats) * 1.8) * daily * (1.0 + float(_p.night) * 1.7)
	var uneven := float(_p.get("uneven", 0.0))
	if uneven > 0.0:
		var k := 2.4 * uneven
		bound_now *= exp(k) / (sinh(k) / k)
	return bound_now

func _generate(b: int) -> PackedFloat64Array:
	var out := PackedFloat64Array()
	_births(out, b, BOX_FROM, BOX_TO, 0)
	const Kerala := preload("res://sim/layouts/kerala_coast.gd")
	if Kerala.branch_lines and Kerala.dindigul_line:
		var chennai: bool = Kerala.chennai_line
		_births(out, b, Vector2(BOX_TO.x, CHENNAI_CORNER.y if chennai else BOX_FROM.y), Vector2(CHENNAI_CORNER.x if chennai else EAST_TO, BOX_TO.y), 3000)
	return out

## The cells and sheets born over one box, numbered from `first` (their own random numbers).
func _births(out: PackedFloat64Array, b: int, box_from: Vector2, box_to: Vector2, first: int) -> void:
	var area := (box_to.x - box_from.x) * (box_to.y - box_from.y) / 1e10 # in 10 000 km^2
	var fmax := _fav_max()
	var group := float(_p.get("cluster", 1.0))
	# Cells come in groups (lines along the ghats and the coast, squall lines across the flow,
	# merged clumps): fewer groups, the same number of cells.
	var expected := float(_p.density) * area * BUCKET / _mean_life() * fmax / (1.0 + group)
	var count := mini(int(floor(expected + _h(seed, b, -1 - first, 0))), 1000 if first > 0 else 1 << 30)
	var drift: Vector2 = (_p.drift as Vector2).normalized()
	for i in range(first, first + count):
		var born := (float(b) + _h(seed, b, i, 1)) * BUCKET
		var at := Vector2(lerpf(box_from.x, box_to.x, _h(seed, b, i, 2)), lerpf(box_from.y, box_to.y, _h(seed, b, i, 3)))
		var w := favour(at, born)
		if _h(seed, b, i, 4) * fmax >= w: continue
		var members := 1 + int(_h(seed, b, i, 20) * 2.0 * group + .5 * _h(seed, b, i, 21))
		# The group's line: along the crest over the ghats, along the shore near the coast,
		# otherwise across the flow (a squall line).
		var line := Vector2(-drift.y, drift.x)
		if ghat_weight(at) > .6: line = _tangent(at, CREST)
		elif absf(coast_distance(at)) < 25000.0: line = _tangent(at, COAST)
		var turn := deg_to_rad(40.0) * (_h(seed, b, i, 10) - .5)
		var flow := drift.rotated(turn) * float(_p.speed) * (.7 + .6 * _h(seed, b, i, 11))
		var spacing := lerpf(.7, 1.8, _h(seed, b, i, 22)) * lerpf(float((_p.size as Vector2).x), float((_p.size as Vector2).y), .5)
		for j in members:
			var k := i * 16 + j
			var along := (float(j) - (members - 1) * .5) * spacing
			var where := at + line * along + Vector2(-line.y, line.x) * spacing * .5 * (_h(seed, b, k, 23) - .5)
			var when := born + (_h(seed, b, k, 24) - .5) * 900.0 * float(j > 0)
			# A member where cells form less readily (over the crest, out to sea) is often missing.
			if j > 0 and _h(seed, b, k, 26) * w > favour(where, when): continue
			_cell(out, b, i, j, when, where, flow * (.9 + .2 * _h(seed, b, k, 25)))
	# Sheets of steady rain (widespread rain): tens of km, hours long, slow, light to medium,
	# lighter over the crest into the rain shadow; the showers above are the heavier cores.
	var sheets := float(_p.get("sheets", 0.0))
	if sheets > 0.0:
		var n := int(floor(sheets * area * BUCKET / 16200.0 + _h(seed, b, -2 - first, 0)))
		for i in range(first, first + mini(n, 4000 if first == 0 else 1000)):
			var k := 200000 + i
			var born := (float(b) + _h(seed, b, k, 1)) * BUCKET
			var at := Vector2(lerpf(box_from.x, box_to.x, _h(seed, b, k, 2)), lerpf(box_from.y, box_to.y, _h(seed, b, k, 3)))
			if _h(seed, b, k, 4) >= 1.0 - .95 * smoothstep(-10000.0, 10000.0, -crest_distance(at)): continue
			var v := drift.rotated(deg_to_rad(30.0) * (_h(seed, b, k, 10) - .5)) * float(_p.speed) * (.35 + .25 * _h(seed, b, k, 11))
			_sheet(out, b, i, born, at, v)

## One sheet of steady rain into `out` (STRIDE floats): core share .5 or more marks it.
func _sheet(out: PackedFloat64Array, b: int, i: int, born: float, at: Vector2, v: Vector2) -> void:
	var k := 200000 + i
	var life := lerpf(10800.0, SHEET_LIFE, _h(seed, b, k, 6))
	var lee := 2.0
	for step in 21:
		if crest_distance(at + v * life * step * .05) < 0.0: lee = step * .05; break
	out.append_array([float(((b * 8192) + 4096 + i) * 16), born, life, at.x, at.y, v.x, v.y, lerpf(18000.0, 32000.0, _h(seed, b, k, 7)),
		.5 + .1 * _h(seed, b, k, 8), lerpf(float((_p.get("sheet_peak", Vector2(.2, .42)) as Vector2).x), float((_p.get("sheet_peak", Vector2(.2, .42)) as Vector2).y), _h(seed, b, k, 9)), 0.0, lerpf(6000.0, 7500.0, _h(seed, b, k, 13)), lee,
		lerpf(1.4, 2.6, _h(seed, b, k, 30)), .14 * _h(seed, b, k, 31), TAU * _h(seed, b, k, 32), .06 + .12 * _h(seed, b, k, 33), TAU * _h(seed, b, k, 34),
		.03 + .07 * _h(seed, b, k, 35), TAU * _h(seed, b, k, 36), .05 * _h(seed, b, k, 37)])

## One cell into `out` (STRIDE floats).
func _cell(out: PackedFloat64Array, b: int, i: int, j: int, born: float, at: Vector2, v: Vector2) -> void:
	var k := i * 16 + j
	var size: Vector2 = _p.size
	var pk: Vector2 = _p.peak
	var storm := _h(seed, b, k, 5) < float(_p.storms)
	# Stormy night: a storm more likely after dark.
	if not storm and float(_p.night) > 0.0 and _h(seed, b, k, 15) < float(_p.night) * .5 * _night(born): storm = true
	var life := lerpf(1200.0, 3600.0, _h(seed, b, k, 6)) if not storm else lerpf(3600.0, MAX_LIFE, _h(seed, b, k, 6))
	var radius := lerpf(size.x, size.y, pow(_h(seed, b, k, 7), 1.3)) if not storm else lerpf(maxf(size.y * .7, 7000.0), maxf(size.y * 1.4, 15000.0), _h(seed, b, k, 7))
	var core := .28 + .17 * _h(seed, b, k, 8)
	var peak := lerpf(pk.x, pk.y, _h(seed, b, k, 9)) * lerpf(1.0, 1.15, ghat_weight(at)) if not storm else _storm_peak(_h(seed, b, k, 9))
	if storm: v *= .8
	# Few monsoon storms carry lightning: an `electric` share of them; the rest are big, long,
	# heavy cells with a flash now and then at most.
	var storminess := .08 * smoothstep(.75, 1.0, peak)
	if storm: storminess = lerpf(.6, 1.0, _h(seed, b, k, 12)) if _h(seed, b, k, 38) < float(_p.get("electric", 1.0)) else lerpf(.1, .3, _h(seed, b, k, 12))
	var tops: Vector2 = _p.get("tops", Vector2(11000.0, 15000.0))
	var top := lerpf(5000.0, 8000.0, _h(seed, b, k, 13)) if not storm else lerpf(tops.x, tops.y, _h(seed, b, k, 13))
	# Over the crest into the rain shadow (Coimbatore, the plains beyond): it rains itself out.
	var lee := 2.0
	var inland := float(_p.get("inland", INF))
	for step in 11:
		var p := at + v * life * step * .1
		if crest_distance(p) < -8000.0 or coast_distance(p) > inland: lee = step * .1; break
	# Its shape: drawn out along the flow, a ragged rim, the core towards the leading side.
	var e := lerpf(1.0, 1.9, _h(seed, b, k, 30)) if not storm else lerpf(1.3, 2.6, _h(seed, b, k, 30))
	out.append_array([float((b * 8192 + i) * 16 + j), born, life, at.x, at.y, v.x, v.y, radius, core, minf(peak, 1.0), storminess, top, lee,
		e, .12 * _h(seed, b, k, 31), TAU * _h(seed, b, k, 32), .05 + .10 * _h(seed, b, k, 33), TAU * _h(seed, b, k, 34),
		.03 + .07 * _h(seed, b, k, 35), TAU * _h(seed, b, k, 36), .08 + .17 * _h(seed, b, k, 37)])

func _storm_peak(h: float) -> float:
	if not _p.has("storm_peak"): return .85 + .15 * h # (as before the sliders, to the last bit)
	var sp: Vector2 = _p.storm_peak
	return lerpf(sp.x, sp.y, h)

## The direction of a polyline (COAST, CREST) nearest `at`, pointing roughly north-west to south-east.
static func _tangent(at: Vector2, line: Array) -> Vector2:
	var best := INF; var dir := Vector2(0, 1)
	for i in line.size() - 1:
		var a: Vector2 = line[i]; var b: Vector2 = line[i + 1]
		var d := Geometry2D.get_closest_point_to_segment(at, a, b).distance_to(at)
		if d < best: best = d; dir = (b - a).normalized()
	return dir

## The buckets whose cells may show at some time in [t0, t1] (shared arrays, never changed).
func _buckets(t0: float, t1: float) -> Array:
	var longest := SHEET_LIFE if float(_p.get("sheets", 0.0)) > 0.0 else MAX_LIFE
	var first := int(floor((t0 - longest * (1.0 + POST)) / BUCKET))
	var last := int(floor((t1 + PRE * longest) / BUCKET))
	var out := []
	for b in range(first, last + 1): out.append(_bucket(b))
	return out

## Every cell whose cloud shows at some time in [t0, t1], in one flat array (STRIDE each).
func _alive(t0: float, t1: float) -> PackedFloat64Array:
	var out := PackedFloat64Array()
	for cells: PackedFloat64Array in _buckets(t0, t1):
		var n := cells.size() / STRIDE
		for i in n:
			var o := i * STRIDE
			var born := cells[o + C_BORN]; var life := cells[o + C_LIFE]
			if born - PRE * life > t1 or born + (1.0 + POST) * life < t0: continue
			out.append_array(cells.slice(o, o + STRIDE))
	return out

## Rain-on envelope through a cell's life (age 0..1): forms over the first fifth, dies
## over the last two-fifths.
static func rain_life(a: float) -> float:
	return smoothstep(0.0, .2, a) * (1.0 - smoothstep(.6, 1.0, a))

## The rain envelope of the cell at offset `o` of `cells`, age `a`: rain_life, and dying
## away within a quarter of its life once over the crest.
static func _rl(cells: PackedFloat64Array, o: int, a: float) -> float:
	return rain_life(a) * (1.0 - .85 * smoothstep(cells[o + C_LEE], cells[o + C_LEE] + .25, a))

static func cloud_life(a: float) -> float:
	return smoothstep(-PRE, .12, a) * (1.0 - smoothstep(.8, 1.0 + POST, a))

## A cell's radius (to where the rain ends) grows as it forms.
static func grown(radius: float, a: float) -> float:
	return radius * (.55 + .45 * smoothstep(-.1, .35, a))

## Rain across a cell at `u` = distance / radius: heavy in the core, thinning, a drizzle
## at the rim, nothing beyond.
static func rain_profile(u: float, core: float) -> float:
	if u <= core: return 1.0
	if u >= 1.0: return 0.0
	return lerpf(.12, 1.0, 1.0 - smoothstep(core, .8, u)) * (1.0 - smoothstep(.8, 1.0, u))

## The direction a cell moves (its long axis).
static func _axis(cells: PackedFloat64Array, o: int) -> Vector2:
	var v := Vector2(cells[o + C_VX], cells[o + C_VZ])
	return v / v.length() if v.length() > .01 else MONSOON

## How far out its rain can reach, in base radii (the bounding circle: the ellipse's long
## semi-axis times the rim's largest warp).
static func bound(cells: PackedFloat64Array, o: int) -> float:
	return sqrt(cells[o + C_E]) * (1.0 + cells[o + C_A2] + cells[o + C_A3] + 1.5 * cells[o + C_A5])

## The rim's reach at angle `th` (in the ellipse's frame) and age `a`, about 1.
static func _warp(cells: PackedFloat64Array, o: int, th: float, a: float) -> float:
	return 1.0 + cells[o + C_A2] * cos(2.0 * th + cells[o + C_P2] + .6 * a) + cells[o + C_A3] * cos(3.0 * th + cells[o + C_P3] - .9 * a) + cells[o + C_A5] * (cos(5.0 * th + cells[o + C_P5] + 1.7 * a) + .5 * cos(8.0 * th + cells[o + C_P3] + 1.7 * cells[o + C_P5] - 2.3 * a))

## `rel` (metres from the centre) in the ellipse's frame, in base radii `r`: x along the flow.
static func _frame(cells: PackedFloat64Array, o: int, rel: Vector2, r: float) -> Vector2:
	var dir := _axis(cells, o)
	var se := sqrt(cells[o + C_E])
	return Vector2(rel.dot(dir) / se, (rel.x * dir.y - rel.y * dir.x) * se) / r

## THE LEADING EDGE (9 Dec 2026, the coordinator: "a convective shower's leading edge is abrupt in
## life: big drops, then a wall of rain within a hundred metres or two, on the side it is
## advancing; the trailing side thins out slowly"). On the leading side (in the cell's frame, the
## direction it moves: the whole forward half, full within about 63 degrees of it) the rain rises from nothing to a third of the core's rate over EDGE_SHOWER
## metres (EDGE_STORM for storms: the edge crossed at 110 km/h into a storm moving towards the
## train still moves the rain no more than .12 a second), then on into the core as before; the
## trailing and lateral rims stay soft, and sheets of steady rain (core share .5 or more) and weak
## showers (peak under .45) soft all round.
const EDGE_SHOWER := 200.0
const EDGE_STORM := 170.0
## The leading edge's width in the units of u (the rim at 1) for the cell at `o` grown to `r`;
## 0: no sharp edge (a sheet).
static func edge_width(cells: PackedFloat64Array, o: int, r: float) -> float:
	if cells[o + C_CORE] >= .5 or cells[o + C_PEAK] < .45: return 0.0 # sheets and weak showers stay soft
	return (EDGE_STORM if cells[o + C_TOP] > 9000.0 else EDGE_SHOWER) / (sqrt(cells[o + C_E]) * r)

## The rim's profile `soft` (0..1 of the peak) made abrupt on the leading side: `u` 0..1 to the rim,
## `along` the cosine of the angle from the direction of travel, `du` edge_width().
static func lead_edge(soft: float, u: float, along: float, du: float) -> float:
	if du <= 0.0 or along <= -.05: return soft
	var lead := smoothstep(-.05, .45, along) # the whole forward half (the gust front spans it), full within 63 degrees
	var wall := clampf((1.0 - u) / du, 0.0, 1.0) * maxf(.33, soft) # linear: the gentlest rise over the width
	return lerpf(soft, wall, lead)

## Rain across the cell's true shape at `rel` metres from its centre (0..1 of its peak): an
## ellipse along the flow with a ragged, slowly changing rim, the heavy core towards the
## leading side, thinning to a drizzle at the rim and nothing beyond.
static func shape_rain(cells: PackedFloat64Array, o: int, rel: Vector2, r: float, a: float) -> float:
	# (_frame and _warp written out: this runs for every cell over every place sampled.)
	var vx := cells[o + C_VX]; var vz := cells[o + C_VZ]
	var vl := sqrt(vx * vx + vz * vz)
	var dx := MONSOON.x; var dz := MONSOON.y
	if vl > .01: dx = vx / vl; dz = vz / vl
	var se := sqrt(cells[o + C_E])
	var qx := (rel.x * dx + rel.y * dz) / (se * r)
	var qy := (rel.x * dz - rel.y * dx) * se / r
	var ql2 := qx * qx + qy * qy
	var spread := cells[o + C_A2] + cells[o + C_A3] + 1.5 * cells[o + C_A5]
	if ql2 >= (1.0 + spread) * (1.0 + spread): return 0.0
	var core := cells[o + C_CORE]
	var ox := qx - cells[o + C_OFF]
	var uc2 := ox * ox + qy * qy
	var wmin := 1.0 - spread
	if ql2 <= .36 * wmin * wmin and uc2 <= core * core * wmin * wmin: return 1.0 # inside the least rim, round the core
	var th := atan2(qy, qx)
	var w := 1.0 + cells[o + C_A2] * cos(2.0 * th + cells[o + C_P2] + .6 * a) + cells[o + C_A3] * cos(3.0 * th + cells[o + C_P3] - .9 * a) + cells[o + C_A5] * (cos(5.0 * th + cells[o + C_P5] + 1.7 * a) + .5 * cos(8.0 * th + cells[o + C_P3] + 1.7 * cells[o + C_P5] - 2.3 * a))
	var u := sqrt(ql2) / w
	if u >= 1.0: return 0.0
	var uc := sqrt(uc2) / w
	var inner := 1.0
	if uc > core:
		var f := 1.0 - smoothstep(core, .95, uc)
		inner = .1 + .9 * f * sqrt(f)
	return lead_edge(inner * (1.0 - smoothstep(.6, 1.0, u)), u, qx / sqrt(ql2), edge_width(cells, o, r))

# ---------------------------------------------------------------- the contract

## Weather at a place and time. Keys: rain 0..1, cover 0..1 (cloud overhead), darkness
## 0..1, wind Vector2 (m/s), gust 0..1, storm 0..1 (lightning likelihood), level (one of
## WeatherState.LEVELS), and cloud 0..1 (the rain the cloud overhead would bring: it
## thickens ahead of a shower before its rain, so the light fades first), and gloom 0..1 (a
## mature storm's deep cloud overhead: STORM GLOOM above).
func sample(place: Vector2, clock: float) -> Dictionary:
	return _sample(place, clock, _alive(clock, clock))

func _sample(place: Vector2, clock: float, cells: PackedFloat64Array) -> Dictionary:
	var dry := 1.0; var cloud := 0.0; var clear := 1.0; var gust := 0.0; var storm := 0.0; var gloom := 0.0
	var wind := Vector2.ZERO
	var n := cells.size() / STRIDE
	for i in n:
		var o := i * STRIDE
		var a := (clock - cells[o + C_BORN]) / cells[o + C_LIFE]
		if a < -PRE or a > 1.0 + POST: continue
		var dt := clock - cells[o + C_BORN]
		var centre := Vector2(cells[o + C_X] + cells[o + C_VX] * dt, cells[o + C_Z] + cells[o + C_VZ] * dt)
		var r := grown(cells[o + C_R], a)
		var rel := place - centre
		var d := rel.length()
		if d > r * 3.0 * bound(cells, o): continue
		var dir := _axis(cells, o)
		var peak := cells[o + C_PEAK]
		var u := _frame(cells, o, rel, r).length()
		var rl := _rl(cells, o, a)
		dry *= 1.0 - peak * rl * shape_rain(cells, o, rel, r, a)
		# The cloud reaches further downwind (where the cell is going): it comes over first.
		var uc := _frame(cells, o, rel - dir * .35 * r, r).length()
		var cl := cloud_life(a)
		cloud = maxf(cloud, peak * cl * (1.0 - smoothstep(.55, 1.9, uc)))
		clear *= 1.0 - cl * (1.0 - smoothstep(1.2, 2.6, uc))
		# The gust front: outflow from the core, strongest on the leading side.
		var along := rel.dot(dir) / d if d > 1.0 else 0.0
		var lead := clampf(.35 + .65 * along, .2, 1.0)
		var st := cells[o + C_STORM]
		var g := smoothstep(.05, .3, a) * (1.0 - smoothstep(.7, 1.0, a)) * peak * (1.0 - smoothstep(.75, 1.8, u)) * lead * (.55 + .45 * st)
		gust += g
		if d > 1.0: wind += rel / d * g * (2.5 + 5.0 * st)
		storm = maxf(storm, st * rl * (1.0 - smoothstep(.3, 1.4, u)))
		# A mature storm's deep cloud: dark under its base, which comes over a few minutes
		# before the core's rain (the cloud's frame, drawn downwind) and lifts behind.
		var deep := storm_gloom(cells, o, a)
		if deep > 0.0: gloom = maxf(gloom, deep * (1.0 - smoothstep(.45, 1.05, uc)))
	var rain := 1.0 - dry
	cloud = maxf(cloud, rain)
	var cover := 1.0 - (1.0 - background_cover(place, clock)) * clear
	wind += (_p.drift as Vector2).normalized().lerp(MONSOON, .5).normalized() * float(_p.wind) * lerpf(1.0, 1.3, cover)
	var darkness := lerpf(DARK[0] * cover, dark_for(lead_rain(rain, cloud)), smoothstep(0.0, .12, cloud))
	darkness = lerpf(darkness, GLOOM_DARK, gloom)
	return {rain = rain, cover = cover, cloud = cloud, darkness = darkness, wind = wind, gloom = gloom,
		gust = clampf(gust + .15 * cover, 0.0, 1.0), storm = clampf(storm, 0.0, 1.0), level = level_for(rain, cover)}

## STORM GLOOM. Under a mature storm's core the day goes darker than the Stormy level: at the
## very strongest (top near 15-16 km, rain near 1, the middle of its life) to deep dusk at noon,
## about 1.5 % of an overcast day's light. `gloom` 0..1 takes the look there:
## darkness -> GLOOM_DARK, sun -> GLOOM_SUN, ambient -> GLOOM_AMBIENT (lerp by gloom), on top
## of the rain's own level. Showers and sheets have none.
const GLOOM_DARK := .94
const GLOOM_SUN := .005
const GLOOM_AMBIENT := .30

## How dark a storm cell's base is at age `a` (0..1, before the place's distance under it): by
## its cloud top and peak rain, through the mature part of its life. 0 for showers and sheets.
static func storm_gloom(cells: PackedFloat64Array, o: int, a: float) -> float:
	var top := cells[o + C_TOP]
	if top < 10000.0: return 0.0
	var strength := smoothstep(11000.0, 15500.0, top) * smoothstep(.8, 1.0, cells[o + C_PEAK])
	var lee := cells[o + C_LEE]
	return strength * smoothstep(.12, .4, a) * (1.0 - smoothstep(.65, .9, a)) * (1.0 - .85 * smoothstep(lee, lee + .25, a))

## How much the light takes after the rain on its way: ahead of a shower the light is the
## light of a rain LEAD times the rain its cloud brings (at most about Light-to-Medium just
## before the first drops), never less than the rain falling (then exactly that rain's level).
## .45 since 9 Dec 2026 (was .4): a shower's leading edge is now a wall of a third of its core's
## rain (THE LEADING EDGE), and the shelf of cloud ahead of it is at least as dark as that wall.
const LEAD := .45
static func lead_rain(rain: float, cloud: float) -> float:
	return maxf(rain, LEAD * cloud)

static func dark_for(cloud: float) -> float:
	var r := clampf(cloud, 0.0, 1.0) * 4.0
	var i := mini(int(r), 3)
	return lerpf(DARK[i], DARK[i + 1], r - i)

func level_for(rain: float, cover: float) -> String:
	if rain >= BOUNDS[0]:
		var index := 0
		for b in BOUNDS: if rain >= b: index += 1
		return RAIN_STEPS[index]
	if cover >= .7: return "overcast"
	return str(_p.get("dry", "clear")) if cover < .55 or str(_p.get("dry", "clear")) == "hazy" else "overcast"

## The cloud between cells: the preset's, varying slowly over tens of km and hours.
func background_cover(place: Vector2, clock: float) -> float:
	var n := _noise2(place / 70000.0 + Vector2(float(seed % 97), clock / 10800.0))
	var base := float(_p.cover)
	if _p.has("cover_build"):
		# Cloud building through the day (severe thunderstorms): towers from late morning, the
		# sky thick and threatening by noon, clearing towards morning.
		var cb: Array = _p.cover_build
		var h := fmod(clock / 3600.0, 24.0)
		if h < 0.0: h += 24.0
		var hw := h if h >= float(cb[0]) - 4.0 else h + 24.0
		base += float(cb[4]) * smoothstep(float(cb[0]), float(cb[1]), hw) * (1.0 - smoothstep(float(cb[2]), float(cb[3]), hw))
	return clampf(base + .22 * (n - .5), 0.0, 1.0)

## Rain cells alive at `clock` whose edge is within `reach` metres of `place`, nearest
## first. Each: {id, centre, radius, core, rain, storm, top, velocity, age, bearing,
## distance} as the brief (radius and core bounding, see SHAPE in the header), plus cloud
## (0..1, how built its cloud is), length, width, heading and core_centre (the true shape).
func cells_near(place: Vector2, clock: float, reach: float = 60000.0) -> Array:
	var cells := _alive(clock, clock)
	var out := []
	var n := cells.size() / STRIDE
	for i in n:
		var o := i * STRIDE
		var dt := clock - cells[o + C_BORN]
		var a := dt / cells[o + C_LIFE]
		if a < -PRE or a > 1.0 + POST: continue
		var centre := Vector2(cells[o + C_X] + cells[o + C_VX] * dt, cells[o + C_Z] + cells[o + C_VZ] * dt)
		var base := grown(cells[o + C_R], a)
		var r := base * bound(cells, o)
		var rel := centre - place
		var edge := maxf(0.0, rel.length() - r)
		if edge > reach: continue
		var rl := _rl(cells, o, a)
		var se := sqrt(cells[o + C_E])
		var axis := _axis(cells, o)
		out.append({id = int(cells[o + C_ID]), centre = centre, radius = r, core = base * (cells[o + C_CORE] + cells[o + C_OFF]) * se,
			length = base * se, width = base / se, heading = atan2(axis.x, axis.y), core_centre = centre + axis * base * se * cells[o + C_OFF],
			rain = cells[o + C_PEAK] * rl, storm = cells[o + C_STORM] * rl, top = cells[o + C_TOP],
			velocity = Vector2(cells[o + C_VX], cells[o + C_VZ]), age = clampf(a, 0.0, 1.0),
			bearing = atan2(rel.x, rel.y), distance = edge, cloud = cloud_life(a), sheet = cells[o + C_CORE] >= .5, gloom = storm_gloom(cells, o, a)})
	out.sort_custom(func(x, y): return x.distance < y.distance)
	return out

## The weather at each stop of a journey: `places` (map places) and `clocks` (the booked
## railway clock there, seconds), one Dictionary a stop: {rain, level, cover, cloud, gloom,
## lightning (a storm with lightning within 15 km), wet (the ground's wetness on arrival, from
## three-minute steps: within about .03 of ground())}.
func forecast(places: PackedVector2Array, clocks: PackedFloat64Array) -> Array:
	var out := []
	for i in mini(places.size(), clocks.size()):
		var cells := _alive(clocks[i], clocks[i])
		var s := _sample(places[i], clocks[i], cells)
		out.append({rain = s.rain, level = s.level, cover = s.cover, cloud = s.cloud, gloom = s.gloom,
			lightning = _lightning_near(places[i], clocks[i], cells, 15000.0), wet = ground(places[i], clocks[i], 180.0).x})
	return out

## The weather along a journey, the train taken to move evenly between consecutive stops in the
## booked time, looked at every `step_seconds`: {worst_rain, worst_gloom, rain_share (of the
## journey's time with rain), storm_minutes (gloom above .5), first_storm_clock (-1 none),
## segments: [{from_clock, to_clock, level}] (spells of one level)}. Dry spells take the level
## of the cloud between cells there (the preset's dry level or overcast).
func forecast_run(places: PackedVector2Array, clocks: PackedFloat64Array, step_seconds := 60.0) -> Dictionary:
	var out := {worst_rain = 0.0, worst_gloom = 0.0, rain_share = 0.0, storm_minutes = 0.0, first_storm_clock = -1.0, segments = []}
	var n := mini(places.size(), clocks.size())
	if n == 0: return out
	var step := maxf(step_seconds, 1.0)
	var total := 0.0; var wet_time := 0.0
	var level := ""; var seg_from := 0.0; var seg_to := 0.0
	var legs := maxi(n - 1, 1)
	for leg in legs:
		var t0 := clocks[leg]; var p0 := places[leg]
		var t1 := clocks[mini(leg + 1, n - 1)]; var p1 := places[mini(leg + 1, n - 1)]
		var span := t1 - t0
		var count := 1 if span <= 0.0 else maxi(1, int(ceil(span / step)))
		var dt := span / count if span > 0.0 else 0.0
		var cells := _along(p0, p1, t0, maxf(t1, t0))
		for k in count:
			var f := (k + .5) / count
			var t := t0 + f * span if span > 0.0 else t0
			var p := p0.lerp(p1, f) if span > 0.0 else p0
			var rg := _rain_gloom(p, t, cells)
			out.worst_rain = maxf(out.worst_rain, rg.x); out.worst_gloom = maxf(out.worst_gloom, rg.y)
			total += dt
			if rg.x >= BOUNDS[0]: wet_time += dt
			if rg.y > .5:
				out.storm_minutes += dt / 60.0
				if out.first_storm_clock < 0.0: out.first_storm_clock = t
			var here := level_for(rg.x, background_cover(p, t))
			var a := t0 + k * dt; var b := a + dt
			if here == level:
				seg_to = b
			else:
				if level != "": out.segments.append({from_clock = seg_from, to_clock = seg_to, level = level})
				level = here; seg_from = a; seg_to = b
	if level != "": out.segments.append({from_clock = seg_from, to_clock = seg_to, level = level})
	out.rain_share = wet_time / total if total > 0.0 else 0.0
	return out

## Scores `tries` seeds from `from_seed` on for a journey and returns the best for `want`:
## "storm" (it passes under a storm's core, gloom above .7), "rain" (rain a good part of it),
## "dry" (none), "mixed" (dry and wet spells): {seed, found, score}. For a worker: each try
## generates a field's cells for the journey's hours (tens of ms).
static func find_seed(preset_id: String, tuning_values: Dictionary, places: PackedVector2Array, clocks: PackedFloat64Array, want: String, tries: int = 24, from_seed: int = 0) -> Dictionary:
	var best := {seed = from_seed, found = false, score = -INF}
	for i in maxi(tries, 1):
		var candidate := from_seed + i
		var run := make(preset_id, candidate, tuning_values).forecast_run(places, clocks, 120.0)
		var score := 0.0; var found := false
		var share: float = run.rain_share
		match want:
			"storm":
				score = float(run.worst_gloom) + .01 * float(run.storm_minutes)
				found = float(run.worst_gloom) > .7
			"rain":
				score = share + .2 * float(run.worst_rain)
				found = share >= .3
			"dry":
				score = 1.0 - share - .5 * float(run.worst_rain)
				found = share == 0.0
			_: # mixed
				var spells := 0; var last_wet := -1
				for seg in run.segments:
					var wet := 1 if str(seg.level) in RAIN_STEPS.slice(1) else 0
					if wet != last_wet: spells += 1; last_wet = wet
				score = minf(share, 1.0 - share) + .02 * spells
				found = share >= .15 and share <= .85 and spells >= 3
		if (found and not best.found) or (found == best.found and score > float(best.score)):
			best = {seed = candidate, found = found, score = score}
	return best

## Cells whose rain or storm gloom can reach a train going evenly from p0 (at t0) to p1 (at t1).
func _along(p0: Vector2, p1: Vector2, t0: float, t1: float) -> PackedFloat64Array:
	var out := PackedFloat64Array()
	var w := (p1 - p0) / (t1 - t0) if t1 > t0 else Vector2.ZERO
	for cells: PackedFloat64Array in _buckets(t0, t1):
		var n := cells.size() / STRIDE
		for i in n:
			var o := i * STRIDE
			var born := cells[o + C_BORN]; var life := cells[o + C_LIFE]
			var a0 := maxf(t0, born); var a1 := minf(t1, born + life)
			if a1 < a0: continue
			var v := Vector2(cells[o + C_VX], cells[o + C_VZ])
			var r0 := p0 + w * (a0 - t0) - (Vector2(cells[o + C_X], cells[o + C_Z]) + v * (a0 - born))
			var rel_v := w - v
			var tm := 0.0
			if rel_v.length_squared() > 1e-9: tm = clampf(-r0.dot(rel_v) / rel_v.length_squared(), 0.0, a1 - a0)
			var se := sqrt(cells[o + C_E])
			var wmax := 1.0 + cells[o + C_A2] + cells[o + C_A3] + 1.5 * cells[o + C_A5]
			var reach := cells[o + C_R] * (se * maxf(wmax, 1.05) + .35) * 1.05
			if (r0 + rel_v * tm).length() > reach: continue
			out.append_array(cells.slice(o, o + STRIDE))
	return out

## Rain and storm gloom at a place (as _sample works them out), Vector2(rain, gloom).
static func _rain_gloom(place: Vector2, clock: float, cells: PackedFloat64Array) -> Vector2:
	var dry := 1.0; var gloom := 0.0
	var n := cells.size() / STRIDE
	for i in n:
		var o := i * STRIDE
		var dt := clock - cells[o + C_BORN]
		var a := dt / cells[o + C_LIFE]
		if a <= 0.0 or a >= 1.0: continue
		var centre := Vector2(cells[o + C_X] + cells[o + C_VX] * dt, cells[o + C_Z] + cells[o + C_VZ] * dt)
		var r := grown(cells[o + C_R], a)
		var rel := place - centre
		var shape := shape_rain(cells, o, rel, r, a)
		if shape > 0.0: dry *= 1.0 - cells[o + C_PEAK] * _rl(cells, o, a) * shape
		var deep := storm_gloom(cells, o, a)
		if deep > 0.0:
			var uc := _frame(cells, o, rel - _axis(cells, o) * .35 * r, r).length()
			gloom = maxf(gloom, deep * (1.0 - smoothstep(.45, 1.05, uc)))
	return Vector2(1.0 - dry, gloom)

## A storm with lightning (storm .35 or more now) whose rim is within `reach` metres.
static func _lightning_near(place: Vector2, clock: float, cells: PackedFloat64Array, reach: float) -> bool:
	var n := cells.size() / STRIDE
	for i in n:
		var o := i * STRIDE
		var dt := clock - cells[o + C_BORN]
		var a := dt / cells[o + C_LIFE]
		if a <= 0.0 or a >= 1.0 or cells[o + C_STORM] * _rl(cells, o, a) < .35: continue
		var centre := Vector2(cells[o + C_X] + cells[o + C_VX] * dt, cells[o + C_Z] + cells[o + C_VZ] * dt)
		if centre.distance_to(place) - grown(cells[o + C_R], a) * bound(cells, o) <= reach: return true
	return false

## The cells that rain on `place` at some time in [t0, t1]. `windows`, when given, gets each
## one's time span over the place (from, to: two floats a cell), when its bounding circle
## covers it and it rains.
func _touching(place: Vector2, t0: float, t1: float, windows = null) -> PackedFloat64Array:
	var out := PackedFloat64Array()
	for cells: PackedFloat64Array in _buckets(t0, t1):
		_touching_in(cells, place, t0, t1, windows, out)
	return out

func _touching_in(cells: PackedFloat64Array, place: Vector2, t0: float, t1: float, windows, out: PackedFloat64Array) -> void:
	var n := cells.size() / STRIDE
	for i in n:
		var o := i * STRIDE
		var born := cells[o + C_BORN]; var life := cells[o + C_LIFE]
		var a0 := maxf(t0, born); var a1 := minf(t1, born + life)
		if a1 < a0: continue
		# When the place is under the rim's largest reach: in the cell's own frame (it moves
		# along its long axis) the place runs along a line, so that is an interval of time. The
		# full-grown radius is used: a younger, smaller cell reaches less far.
		var rel := place - Vector2(cells[o + C_X], cells[o + C_Z])
		var v := Vector2(cells[o + C_VX], cells[o + C_VZ])
		var speed := v.length()
		var axis := v / speed if speed > .01 else MONSOON
		var se := sqrt(cells[o + C_E])
		var r := cells[o + C_R] * 1.001
		var wmax := 1.0 + cells[o + C_A2] + cells[o + C_A3] + 1.5 * cells[o + C_A5]
		var qy := (rel.x * axis.y - rel.y * axis.x) * se / r
		if absf(qy) >= wmax: continue
		var half := sqrt(wmax * wmax - qy * qy) * se * r # metres along the axis
		var along := rel.dot(axis)
		var from_t := a0; var to_t := a1
		if speed <= .01:
			if absf(along) > half: continue
		else:
			from_t = maxf(a0, born + (along - half) / speed); to_t = minf(a1, born + (along + half) / speed)
			if to_t < from_t: continue
		out.append_array(cells.slice(o, o + STRIDE))
		if windows != null: windows.append(from_t); windows.append(to_t)

static func _rain_at(place: Vector2, clock: float, cells: PackedFloat64Array, windows = null) -> float:
	var dry := 1.0
	var n := cells.size() / STRIDE
	for i in n:
		if windows != null and (clock < windows[i * 2] or clock > windows[i * 2 + 1]): continue
		var o := i * STRIDE
		var dt := clock - cells[o + C_BORN]
		var a := dt / cells[o + C_LIFE]
		if a <= 0.0 or a >= 1.0: continue
		var rel := Vector2(place.x - cells[o + C_X] - cells[o + C_VX] * dt, place.y - cells[o + C_Z] - cells[o + C_VZ] * dt)
		var shape := shape_rain(cells, o, rel, grown(cells[o + C_R], a), a)
		if shape > 0.0: dry *= 1.0 - cells[o + C_PEAK] * _rl(cells, o, a) * shape
	return 1.0 - dry

## The rain at `place` at each of `count` times `first`, `first + step`, ...: cell by cell over
## only the times its window covers, the cell's constants worked out once (as shape_rain, the
## same arithmetic).
static func _rain_series(place: Vector2, cells: PackedFloat64Array, windows: PackedFloat64Array, first: float, step: float, count: int) -> PackedFloat64Array:
	var dry := PackedFloat64Array()
	dry.resize(count)
	dry.fill(1.0)
	var n := cells.size() / STRIDE
	for i in n:
		var o := i * STRIDE
		var k0 := maxi(0, int(ceil((windows[i * 2] - first) / step)))
		var k1 := mini(count - 1, int(floor((windows[i * 2 + 1] - first) / step)))
		if k1 < k0: continue
		var born := cells[o + C_BORN]; var life := cells[o + C_LIFE]
		var vx := cells[o + C_VX]; var vz := cells[o + C_VZ]
		var vl := sqrt(vx * vx + vz * vz)
		var dx := MONSOON.x; var dz := MONSOON.y
		if vl > .01: dx = vx / vl; dz = vz / vl
		var se := sqrt(cells[o + C_E])
		var a2 := cells[o + C_A2]; var a3 := cells[o + C_A3]; var a5 := cells[o + C_A5]
		var spread := a2 + a3 + 1.5 * a5
		var wmax2 := (1.0 + spread) * (1.0 + spread); var wmin := 1.0 - spread
		var flat2 := .36 * wmin * wmin
		var core := cells[o + C_CORE]; var off := cells[o + C_OFF]
		var core2 := core * core * wmin * wmin
		var px := place.x - cells[o + C_X]; var pz := place.y - cells[o + C_Z]
		var radius := cells[o + C_R]; var peak := cells[o + C_PEAK]; var lee := cells[o + C_LEE]
		for k in range(k0, k1 + 1):
			var dt := first + k * step - born
			var a := dt / life
			if a <= 0.0 or a >= 1.0: continue
			var r := radius * (.55 + .45 * smoothstep(-.1, .35, a))
			var du := edge_width(cells, o, r)
			var rx := px - vx * dt; var rz := pz - vz * dt
			var qx := (rx * dx + rz * dz) / (se * r)
			var qy := (rx * dz - rz * dx) * se / r
			var ql2 := qx * qx + qy * qy
			if ql2 >= wmax2: continue
			var ox := qx - off
			var uc2 := ox * ox + qy * qy
			var value := 1.0
			if ql2 > flat2 or uc2 > core2:
				var th := atan2(qy, qx)
				var w := 1.0 + a2 * cos(2.0 * th + cells[o + C_P2] + .6 * a) + a3 * cos(3.0 * th + cells[o + C_P3] - .9 * a) + a5 * (cos(5.0 * th + cells[o + C_P5] + 1.7 * a) + .5 * cos(8.0 * th + cells[o + C_P3] + 1.7 * cells[o + C_P5] - 2.3 * a))
				var u := sqrt(ql2) / w
				if u >= 1.0: continue
				var uc := sqrt(uc2) / w
				var inner := 1.0
				if uc > core:
					var f := 1.0 - smoothstep(core, .95, uc)
					inner = .1 + .9 * f * sqrt(f)
				value = lead_edge(inner * (1.0 - smoothstep(.6, 1.0, u)), u, qx / sqrt(ql2), du)
			var rl := smoothstep(0.0, .2, a) * (1.0 - smoothstep(.6, 1.0, a)) * (1.0 - .85 * smoothstep(lee, lee + .25, a))
			dry[k] *= 1.0 - peak * rl * value
	for k in count: dry[k] = 1.0 - dry[k]
	return dry

## Rain fallen at a place over the last `seconds`, as mean rain rate 0..1.
func recent_rain(place: Vector2, clock: float, seconds: float = 3600.0) -> float:
	if seconds <= 0.0: return _rain_at(place, clock, _alive(clock, clock))
	var windows := PackedFloat64Array()
	var cells := _touching(place, clock - seconds, clock, windows)
	if cells.is_empty(): return 0.0
	var steps := clampi(int(seconds / 60.0), 8, 120)
	var series := _rain_series(place, cells, windows, clock - seconds + seconds * .5 / steps, seconds / steps, steps)
	var total := 0.0
	for k in steps: total += series[k]
	return total / steps

## How wet the ground at a place is now, and its standing water: the rain there over the
## last three hours run through game/weather_driver.gd's wetting and drying (one-minute
## steps, or `step_seconds`). Vector2(wetness, puddles), each 0..1.
func ground(place: Vector2, clock: float, step_seconds: float = 60.0) -> Vector2:
	const SPAN := 10800.0
	var STEP := step_seconds
	var windows := PackedFloat64Array()
	var cells := _touching(place, clock - SPAN, clock, windows)
	if cells.is_empty(): return Vector2.ZERO
	# Only the cells over the place at each step are worked out (their time windows); before the
	# first rain the ground is dry and stays so.
	var first := INF
	for k in windows.size() / 2: first = minf(first, windows[k * 2])
	var wet := 0.0; var pud := 0.0
	var t := clock - SPAN
	while t + STEP * .5 < first and t < clock - .5: t += STEP
	var count := int(ceil((clock - .5 - t) / STEP))
	if count <= 0: return Vector2.ZERO
	var series := _rain_series(place, cells, windows, t + STEP * .5, STEP, count)
	for k in count:
		var w := ground_step(Vector2(wet, pud), series[k], STEP, _night(t))
		wet = w.x; pud = w.y
		t += STEP
	return Vector2(wet, pud)

## Standing water a rain rate builds up to on ground that wet (8 December 2026, the user: "the
## wetness on the ground needs higher levels": medium rain gave .38 and heavy rain .80; now about
## .68 and .97, and light rain a little standing water in the hollows, .14).
static func puddle_goal(rain: float, wet: float) -> float:
	return smoothstep(.08, .62, rain) * wet

## One step of the wetting and drying (game/weather_driver.gd's, with the levels' wetness).
static func ground_step(state: Vector2, rain: float, sim: float, night: float) -> Vector2:
	var wet := state.x
	var goal := maxf(lerpf(.15, .85, clampf(rain / .25, 0.0, 1.0)), .6 + .4 * rain) if rain > .03 else 0.0
	if goal > wet: wet = lerpf(wet, goal, 1.0 - exp(-sim / lerpf(80.0, 22.0, clampf(rain * 1.4, 0, 1))))
	else: wet = lerpf(wet, goal, 1.0 - exp(-sim / lerpf(700.0, 1500.0, night)))
	wet = clampf(wet, 0, 1)
	var pud := state.y
	var pgoal := puddle_goal(rain, wet)
	if pgoal > pud: pud = lerpf(pud, pgoal, 1.0 - exp(-sim / lerpf(420.0, 110.0, clampf(rain, 0, 1))))
	else: pud = lerpf(pud, pgoal, 1.0 - exp(-sim / lerpf(1500.0, 2600.0, night)))
	return Vector2(wet, clampf(minf(pud, wet), 0, 1))

## A coarse grid over a rectangle for the overview map: rain 0..1, row by row (rows along
## z from `from.y` to `to.y`, columns along x), each value at its grid cell's centre.
func grid(from: Vector2, to: Vector2, columns: int, rows: int, clock: float) -> PackedFloat32Array:
	if columns <= 0 or rows <= 0: return PackedFloat32Array()
	var out := PackedFloat32Array()
	out.resize(columns * rows)
	out.fill(1.0) # the product of (1 - rain) of the cells over each point
	var sx := (to.x - from.x) / columns; var sz := (to.y - from.y) / rows
	var cells := _alive(clock, clock)
	var n := cells.size() / STRIDE
	# shape_rain worked out cell by cell, row by row, over only the columns its rim can reach
	# (the rim's largest warp, solved on each row); inside the rim's least warp, round the core,
	# the rain is the cell's full rate and the rim is not worked out at all.
	for i in n:
		var o := i * STRIDE
		var dt := clock - cells[o + C_BORN]
		var a := dt / cells[o + C_LIFE]
		var rl := _rl(cells, o, a)
		if rl <= 0.0: continue
		var cx := cells[o + C_X] + cells[o + C_VX] * dt; var cz := cells[o + C_Z] + cells[o + C_VZ] * dt
		var r := grown(cells[o + C_R], a)
		var axis := _axis(cells, o)
		var dx := axis.x; var dz := axis.y
		var se := sqrt(cells[o + C_E])
		var kx := 1.0 / (se * r); var ky := se / r
		var spread := cells[o + C_A2] + cells[o + C_A3] + 1.5 * cells[o + C_A5]
		var wmax := 1.0 + spread; var wmin := 1.0 - spread
		var wmax2 := wmax * wmax
		var flat2 := .36 * wmin * wmin
		var core := cells[o + C_CORE]; var off := cells[o + C_OFF]
		var core2 := core * core * wmin * wmin
		var peak := cells[o + C_PEAK] * rl
		var a2 := cells[o + C_A2]; var p2 := cells[o + C_P2] + .6 * a
		var a3 := cells[o + C_A3]; var p3 := cells[o + C_P3] - .9 * a
		var a5 := cells[o + C_A5]; var p5 := cells[o + C_P5] + 1.7 * a
		var p8 := cells[o + C_P3] + 1.7 * cells[o + C_P5] - 2.3 * a
		var cp2 := cos(p2); var sp2 := sin(p2); var cp3 := cos(p3); var sp3 := sin(p3)
		var cp5 := cos(p5); var sp5 := sin(p5); var cp8 := cos(p8); var sp8 := sin(p8)
		var du := edge_width(cells, o, r)
		var reach := r * se * wmax
		var ra := int(floor((cz - reach - from.y) / sz - .5)); var rb := int(ceil((cz + reach - from.y) / sz - .5))
		if sz < 0.0: var t := ra; ra = rb; rb = t
		ra = maxi(ra, 0); rb = mini(rb, rows - 1)
		var xa2 := dx * kx; var xb2 := dz * ky
		var aq := xa2 * xa2 + xb2 * xb2
		for row in range(ra, rb + 1):
			var z0 := from.y + (row + .5) * sz - cz
			var qx0 := z0 * dz * kx; var qy0 := -z0 * dx * ky
			var bq := 2.0 * (xa2 * qx0 + xb2 * qy0)
			var cq := qx0 * qx0 + qy0 * qy0 - wmax2
			var disc := bq * bq - 4.0 * aq * cq
			if disc <= 0.0: continue
			var root := sqrt(disc)
			var x0 := cx + (-bq - root) / (2.0 * aq); var x1 := cx + (-bq + root) / (2.0 * aq)
			var ca := int(floor((x0 - from.x) / sx - .5)); var cb := int(ceil((x1 - from.x) / sx - .5))
			if sx < 0.0: var t := ca; ca = cb; cb = t
			ca = maxi(ca, 0); cb = mini(cb, columns - 1)
			var base := row * columns
			var rx0 := from.x + .5 * sx - cx
			# Inside the least rim and round the core the rain is the cell's full rate: that span
			# of the row (both conditions are discs in the cell's frame) is filled at once.
			var fa := cb + 1; var fb := cb
			var cf := qx0 * qx0 + qy0 * qy0 - flat2
			var d1 := bq * bq - 4.0 * aq * cf
			var sx0 := qx0 - off
			var b2 := 2.0 * (xa2 * sx0 + xb2 * qy0); var cc := sx0 * sx0 + qy0 * qy0 - core2
			var d2 := b2 * b2 - 4.0 * aq * cc
			if d1 > 0.0 and d2 > 0.0:
				var r1 := sqrt(d1); var r2 := sqrt(d2)
				var lo := maxf((-bq - r1) / (2.0 * aq), (-b2 - r2) / (2.0 * aq))
				var hi := minf((-bq + r1) / (2.0 * aq), (-b2 + r2) / (2.0 * aq))
				if hi > lo:
					var ia := (lo - rx0) / sx; var ib := (hi - rx0) / sx
					if sx < 0.0: var t := ia; ia = ib; ib = t
					fa = maxi(int(ceil(ia)), ca); fb = mini(int(floor(ib)), cb)
					if fb < fa: fa = cb + 1; fb = cb
			var full := 1.0 - peak
			for col in range(fa, fb + 1): out[base + col] *= full
			for part in 2:
				var from_col := ca if part == 0 else fb + 1
				var to_col := mini(fa - 1, cb) if part == 0 else cb
				for col in range(from_col, to_col + 1):
					var rx := rx0 + col * sx
					var qx := rx * xa2 + qx0; var qy := rx * xb2 + qy0
					var ql2 := qx * qx + qy * qy
					if ql2 >= wmax2: continue
					var ox := qx - off
					var uc2 := ox * ox + qy * qy
					var value := 1.0
					if ql2 > flat2 or uc2 > core2:
						# The rim's warp by angle multiples worked out from the direction itself
						# (cos(k th + p) by the angle-sum rule), no trigonometry per point.
						var ql := sqrt(ql2)
						var c1 := qx / ql; var s1 := qy / ql
						var c2 := c1 * c1 - s1 * s1; var s2 := 2.0 * c1 * s1
						var c3 := c2 * c1 - s2 * s1; var s3 := s2 * c1 + c2 * s1
						var c5 := c3 * c2 - s3 * s2; var s5 := s3 * c2 + c3 * s2
						var c8 := c5 * c3 - s5 * s3; var s8 := s5 * c3 + c5 * s3
						var w := 1.0 + a2 * (c2 * cp2 - s2 * sp2) + a3 * (c3 * cp3 - s3 * sp3) + a5 * (c5 * cp5 - s5 * sp5 + .5 * (c8 * cp8 - s8 * sp8))
						var u := ql / w
						if u >= 1.0: continue
						var uc := sqrt(uc2) / w
						var inner := 1.0
						if uc > core:
							var f := 1.0 - smoothstep(core, .95, uc)
							inner = .1 + .9 * f * sqrt(f)
						value = lead_edge(inner * (1.0 - smoothstep(.6, 1.0, u)), u, c1, du)
					out[base + col] *= 1.0 - peak * value
	for k in out.size(): out[k] = 1.0 - out[k]
	return out

# ---------------------------------------------------------------- where cells form

## How readily cells form at a place and time (weights of the preset; 0 none).
func favour(at: Vector2, clock: float) -> float:
	var inland := coast_distance(at)
	var sea := 1.0 - smoothstep(-4000.0, 4000.0, inland)
	var coast := exp(-pow((inland - 2000.0) / 12000.0, 2.0))
	var crest := crest_distance(at)
	var lee := smoothstep(0.0, 15000.0, -crest) * (1.0 - sea)
	var land := (1.0 - sea) * (1.0 - lee)
	var hill := ghat_weight(at)
	var h := fmod(clock / 3600.0, 24.0)
	if h < 0.0: h += 24.0
	var amp := float(_p.diurnal)
	# Peaks: land cells late afternoon, sea and coast cells before dawn (mean 1 over a day).
	var by_day := 1.0 - amp + amp * 8.0 / 3.0 * pow(.5 + .5 * cos((h - 16.0) / 24.0 * TAU), 2.0)
	var by_night := 1.0 - amp + amp * 8.0 / 3.0 * pow(.5 + .5 * cos((h - 4.0) / 24.0 * TAU), 2.0)
	var night_boost := 1.0 + float(_p.night) * (_night(clock) * 2.5 - .8)
	if _p.has("window"):
		# The preset's own day (severe thunderstorms): cells form from `window` [0] to [1]
		# hours rising, hold to [2], die away by [3] (past midnight), a little all night.
		var win: Array = _p.window
		var hw := h if h >= float(win[0]) - 4.0 else h + 24.0
		var day := smoothstep(float(win[0]), float(win[1]), hw) * (1.0 - smoothstep(float(win[2]), float(win[3]), hw))
		by_day = float(win[4]) + (1.0 - float(win[4])) * day
		by_night = by_day
	var w := (float(_p.sea) * sea + float(_p.coast) * coast) * by_night
	w += (float(_p.land) * land + float(_p.lee) * lee + float(_p.ghats) * hill) * by_day
	w *= night_boost
	# Variety above 0: weather gathers into regions over 100-odd km and hours (a few big
	# systems, long dry gaps between), the mean kept.
	var uneven := float(_p.get("uneven", 0.0))
	if uneven > 0.0:
		var k := 2.4 * uneven
		w *= exp(k * (2.0 * _noise2(at / 110000.0 + Vector2(37.0, clock / 18000.0)) - 1.0)) / (sinh(k) / k)
	return maxf(0.0, w)

## 0..~1.8: the windward slopes below the crest, more in the Palakkad gap and above Nilambur.
static func ghat_weight(at: Vector2) -> float:
	var crest := crest_distance(at)
	var w := exp(-pow((crest - 14000.0) / 17000.0, 2.0)) if crest > 0.0 else exp(-pow((crest - 14000.0) / 9000.0, 2.0))
	for spot: Vector3 in HOTSPOTS:
		w += .8 * exp(-Vector2(spot.x, spot.y).distance_squared_to(at) / (spot.z * spot.z))
	return w

## Signed distance from the coast, metres: + inland, - at sea.
static func coast_distance(at: Vector2) -> float:
	return _signed(at, COAST)

## Signed distance from the ghats' crest, metres: + west of it (the windward side).
static func crest_distance(at: Vector2) -> float:
	return -_signed(at, CREST)

static func _signed(at: Vector2, line: Array) -> float:
	var best := INF; var sign := 1.0
	for i in line.size() - 1:
		var a: Vector2 = line[i]; var b: Vector2 = line[i + 1]
		var q := Geometry2D.get_closest_point_to_segment(at, a, b)
		var d := q.distance_to(at)
		if d < best:
			best = d
			var e := b - a; var p := at - a
			sign = 1.0 if e.x * p.y - e.y * p.x < 0.0 else -1.0
	return best * sign

## 0 by day .. 1 by night (railway clock), with an hour's dusk and dawn.
static func _night(clock: float) -> float:
	var h := fmod(clock / 3600.0, 24.0)
	if h < 0.0: h += 24.0
	return 1.0 - smoothstep(5.5, 6.5, h) * (1.0 - smoothstep(18.5, 19.5, h))

# ---------------------------------------------------------------- hashing

## A deterministic 0..1 from four integers (64-bit wrapping arithmetic, same everywhere).
static func _h(a: int, b: int, c: int, d: int) -> float:
	var n := a * -7046029254386353131 + b * -4658895280553007687 + c * 1609587929392839161 + d * 8402432233097131347
	n ^= (n >> 31) & 0x1ffffffff
	n *= -49064778989728563
	n ^= (n >> 29) & 0x7ffffffff
	n *= -4265267296055464877
	n ^= (n >> 32) & 0xffffffff
	return float(n & 0xffffff) / 16777216.0

func _noise2(p: Vector2) -> float:
	var i := Vector2(floorf(p.x), floorf(p.y)); var f := p - i
	f = f * f * (Vector2(3, 3) - 2.0 * f)
	var x := int(i.x); var y := int(i.y)
	var a := _h(seed, x, y, 77); var b := _h(seed, x + 1, y, 77)
	var c := _h(seed, x, y + 1, 77); var d := _h(seed, x + 1, y + 1, 77)
	return lerpf(lerpf(a, b, f.x), lerpf(c, d, f.x), f.y)
