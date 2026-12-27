extends RefCounted
## Rain water on a coach side seen from outside: a small particle simulation of the drops big
## enough to see (presentation only; docs/wet-weather.md, the train water lab). The same kind of
## model as the windscreen's (game/glass_drops.gd), on a strip of body side.
##
## Metres and seconds. The strip is a stretch of one side, `width` along the coach (x; it
## repeats, so a drop leaving one end comes in at the other, and game/train_body_water.gd draws
## the strip several times along the coach and on both sides) and `height` up the body (y),
## measured along the surface from the lower edge of the body shell (y = 0, the lip) up the side
## and round the shoulder of the roof. Rain lands as beads in proportion to the rain and to how
## the surface faces it (little on the upright side, much on the shoulder), and the roof's own
## water arrives at the top as drops already running. A bead grows in the rain and by what it
## meets until its weight beats the hold of the paint; then it runs, faster the bigger it is,
## takes up the film in its path, keeps to tracks still wet from earlier drops (rivulets),
## leaves small beads behind, and is dragged back along the side by the air at speed (nearly
## level at 130 km/h; small drops are torn off above about 90). At the lip the water gathers at
## drip points a hand's width apart and falls: single drops in light rain, strings of drops
## below a short unbroken neck in a downpour, each drop with its own size and moment, landing
## in a small splash. Nothing here knows about meshes or shaders.

## Adhesion per metre of contact radius (the unit of force, as game/glass_drops.gd).
const K_PIN := 1.0
## A bead of this radius just slides on an upright painted side.
const R_SLIDE := 0.0019
const K_G := K_PIN / (R_SLIDE * R_SLIDE)
## Air drag on a drop: K_D r^2 U^2, U the air at the side (AIR_SHARE of the car's own).
const K_D := 10.0
const AIR_SHARE := 0.5
const K_V := 0.2
const MAX_SPEED := 1.5
const KINETIC := 0.55
const R_MIN := 0.0006
const R_MAX := 0.0048
const CELL := 0.012
## Drawn this much larger than they are; drops merge when the drawn drops touch.
const VISUAL := 1.5
const WET_CELL := 0.01
const WET_HOLD := 8.0
const WET_PIN := 0.45
## Beads landing per square metre per second in a downpour on a surface facing the rain.
const SPAWN := 150.0
## Drops arriving from the roof per metre of side per second in a downpour.
const TOP_RATE := 30.0
## A bead's radius grows this fast in a downpour on a surface facing the rain, m/s.
const ACCRETE := 2.5e-4
## Film a running drop takes up: metres of water over its path, in a downpour.
const FILM := 5.0e-6
## The rain a surface catches against level ground: upright paint (never nothing: rain does not
## fall plumb, and the roof's splashes come down the side).
const SIDE_CATCH := 0.22
## The lip: bins this wide; water runs along it to the nearest drip point.
const LIP_CELL := 0.04
## A hanging drop lets go at this radius; the biggest that falls whole.
const PENDANT := 0.0027
const FALL_MAX := 0.0034
const GRAVITY := 9.81
## Water in flight and splashes at once.
const FALLS := 600
const SPLASHES := 160
## A drip point runs as a stream above this flow (radius cubed a second), with an unbroken neck
## up to NECK metres long.
const STREAM_FLOW := 1.2e-7
const NECK := 0.22
const SPLASH_LIFE := 0.22

var width := 5.6
var height := 2.7
## The fall from the lip to the ground, metres.
var fall := 1.36
var capacity := 2400
## cos of the surface's lean from upright at each 2 cm of height (1 upright .. 0 level).
var upright := PackedFloat32Array()
var rain := 0.0
## Air along the side, m/s (+x), and blowing on to it.
var air_along := 0.0
var air_on := 0.0
## (A locomotive's cab front, 8 Dec 2026: air_up, spread and wrap below, shared with the units'
## fronts.) A drop the air takes up past the top of the strip is gone over it (the locomotives'
## fronts, game/train_body_loco_shapes.gd; off by default).
var over_top := false
## (Locomotives.) The roof's water comes over the edge bunched at these places along the strip
## (between roof equipment, at the ends of hatches), roof_bunch of it; empty: evenly.
var roof_points := PackedFloat32Array()
var roof_bunch := 0.0
## A rain gutter along the top of the strip (an ICF coach's cantrail, game/train_body_profiles.gd
## `gutter`): the roof's water goes to the corner spouts (game/train_body_spouts.gd), not down
## the side; only in a cloudburst (rain above GUTTER_SPILL) does it brim over along its length.
var gutter := false
const GUTTER_SPILL := 0.85
## The share of the roof's water that comes over the top of the strip: with a gutter, of what
## brims over it in a cloudburst (an ICF coach's half; a unit's rain strip, game/train_body_units.gd
## roof_share); without, of all of it (a cab front's top, which takes only part of the roof's).
## Below 0: as measured for the ICF's gutter (a half), or all of it without one.
var roof_share := -1.0
## The rain an upright side catches against level ground (SIDE_CATCH unless the profile says:
## game/train_body_profiles.gd `side_catch`). A monsoon storm does not fall plumb: under an ICF's
## gutter the side takes much of it directly, more the harder it rains.
var side_catch := SIDE_CATCH
## The roof's water swinging over its shoulders as the train jerks (game/train_wetness.gd), 0..1.
var roof_surge := 0.0
## A cab front or nose (game/train_body_profiles.gd front_of): the air running up the face (m/s,
## at the face; + up) and out to its edges (m/s at an edge, less towards the middle); a front's
## strip does not repeat, and what leaves it at the side is gone.
var air_up := 0.0
var spread := 0.0
var wrap := true

var n := 0
var px := PackedFloat32Array()
var py := PackedFloat32Array()
var pr := PackedFloat32Array()
var vx := PackedFloat32Array()
var vy := PackedFloat32Array()
var trail := PackedFloat32Array()
## How far each drop has run in all, metres (the droplets it leaves are drawn along that). It
## starts within a centimetre of nothing (enough to set the droplets' pattern apart, which
## repeats every few millimetres): the drop shader tells a run that came down through an open
## window from one that formed below it by it.
var path := PackedFloat32Array()
var seed := PackedFloat32Array()
var moving := PackedByteArray()
## Water in flight (a ring): where along the lip, when it let go, its radius, how far below
## the lip and how fast it started (the foot of a stream's neck), a seed.
var fall_x := PackedFloat32Array()
var fall_at := PackedFloat32Array()
var fall_r := PackedFloat32Array()
var fall_h := PackedFloat32Array()
var fall_v := PackedFloat32Array()
var fall_seed := PackedFloat32Array()
var _fall_next := 0
## Splashes (a ring): where, when, how big, a seed.
var splash_x := PackedFloat32Array()
var splash_at := PackedFloat32Array()
var splash_r := PackedFloat32Array()
var splash_seed := PackedFloat32Array()
var _splash_next := 0
## Drip points: where along the lip, the water waiting there (radius cubed), its flow (radius
## cubed a second, smoothed), when it may next let a drop go.
var point_x := PackedFloat32Array()
var point_pool := PackedFloat32Array()
var point_flow := PackedFloat32Array()
var point_next := PackedFloat32Array()
var _point_in := PackedFloat32Array()
var _sink := PackedInt32Array()
var stats := {spawned = 0, arrived = 0, merged = 0, flung = 0, ran_off = 0, fell = 0, landed = 0, ran_off_volume = 0.0, fell_volume = 0.0}
## Spray at speed (a ring, SPRAYS long): water the air tears off the car's trailing end, as
## [kind, when, where, radius]: kind 0 a running drop that reached the strip's downwind end (where
## = its height up the strip; the view puts it at the car's trailing end), kind 1 the roof's water
## the air took back along the roof (where = 0..1 across the roof).
const SPRAYS := 240
var spray_kind := PackedByteArray()
var spray_at := PackedFloat32Array()
var spray_where := PackedFloat32Array()
var spray_r := PackedFloat32Array()
var _spray_next := 0
var rng := RandomNumberGenerator.new()
var time := 0.0

var _head := PackedInt32Array()
var _next := PackedInt32Array()
var _gw := 0
var _gh := 0
var _wet := PackedFloat32Array()
var _ww := 0
var _wh := 0

func _init(w: float = 5.6, h: float = 2.7, cap: int = 2400, seed_value: int = 1) -> void:
	width = w; height = h; capacity = cap
	rng.seed = seed_value
	for a in [px, py, pr, vx, vy, trail, seed, path]: a.resize(cap)
	moving.resize(cap)
	_gw = maxi(1, ceili(width / CELL)); _gh = maxi(1, ceili(height / CELL))
	_head.resize(_gw * _gh)
	_next.resize(cap)
	_ww = maxi(1, ceili(width / WET_CELL)); _wh = maxi(1, ceili(height / WET_CELL))
	_wet.resize(_ww * _wh); _wet.fill(-1000.0)
	upright.resize(ceili(height / 0.02) + 1); upright.fill(1.0)
	for a in [fall_x, fall_at, fall_r, fall_h, fall_v, fall_seed]: a.resize(FALLS)
	fall_at.fill(-100.0)
	for a in [splash_x, splash_at, splash_r, splash_seed]: a.resize(SPLASHES)
	splash_at.fill(-100.0)
	spray_kind.resize(SPRAYS)
	for a in [spray_at, spray_where, spray_r]: a.resize(SPRAYS)
	spray_at.fill(-100.0)
	# Drip points: 8 to 26 cm apart, no two gaps alike; every lip bin drains to its nearest.
	var at := rng.randf() * 0.1
	while at < width:
		point_x.append(at)
		at += rng.randf_range(0.08, 0.26)
	for a in [point_pool, point_flow, point_next, _point_in]:
		a.resize(point_x.size()); a.fill(0.0)
	_sink.resize(ceili(width / LIP_CELL))
	for b in _sink.size():
		var x := (b + 0.5) * LIP_CELL
		var best := 0
		for p in point_x.size():
			if absf(point_x[p] - x) < absf(point_x[best] - x): best = p
		_sink[b] = best

## The shape of the side: the surface's lean from upright (radians) at heights up the strip,
## as [[height, lean], ...] in rising order; between them it is joined straight.
func set_lean(points: Array) -> void:
	for i in upright.size():
		var y := i * 0.02
		var lean := float(points[-1][1])
		for k in points.size() - 1:
			if y <= float(points[k + 1][0]):
				lean = lerpf(float(points[k][1]), float(points[k + 1][1]), clampf((y - float(points[k][0])) / maxf(float(points[k + 1][0]) - float(points[k][0]), 0.001), 0.0, 1.0))
				break
		upright[i] = cos(lean)

func upright_at(y: float) -> float:
	return upright[clampi(int(y / 0.02), 0, upright.size() - 1)]

## Smooth dirt on the paint, 0.65..1.35: where drops pin harder or let go.
static func dirt(x: float, y: float) -> float:
	var a := sin(x * 173.0 + y * 61.0) * sin(x * 59.0 - y * 211.0)
	var b := sin(x * 431.0 + 1.7) * sin(y * 389.0 + 0.3)
	return 1.0 + 0.22 * a + 0.13 * b

func fall_speed() -> float:
	return 4.0 + 4.0 * clampf(rain, 0.0, 1.0)

## The rain the surface catches at a height, against level ground: its slope under the falling
## rain, the rain the wind drives on to the side, and SIDE_CATCH.
func catch_at(y: float) -> float:
	var c := upright_at(y)
	return side_catch + (1.0 - side_catch) * sqrt(maxf(0.0, 1.0 - c * c)) + minf(maxf(air_on, 0.0) / fall_speed(), 1.5) * c

## Water reaching the surface there, 1 = a downpour on level ground.
func wetting_at(y: float) -> float:
	if rain <= 0.0: return 0.0
	return pow(rain, 1.5) * catch_at(y)

## The air at the side, m/s along it.
func air() -> float:
	return air_along * AIR_SHARE

## The fastest air over the surface, m/s (along a side; up or across a front).
func gust() -> float:
	return maxf(absf(air()), maxf(absf(air_up), absf(spread)))

## How many drops the strip holds at this rain before new ones land on those there: light rain
## keeps scattered beads, a downpour fills it.
func room() -> float:
	return capacity * clampf(0.12 + 0.88 * rain, 0.0, 1.0)

func add_drop(x: float, y: float, r: float) -> int:
	if n >= capacity: return -1
	px[n] = fposmod(x, width); py[n] = clampf(y, 0.0, height - 0.001); pr[n] = r; vx[n] = 0.0; vy[n] = 0.0
	trail[n] = 0.0; seed[n] = rng.randf(); moving[n] = 0; path[n] = rng.randf() * 0.01
	n += 1
	return n - 1

func step(dt: float) -> void:
	time += dt
	_spawn(dt)
	_move(dt)
	_merge()
	_compact()
	_lip(dt)
	_land()

func _count(expected: float) -> int:
	var count := int(expected)
	if rng.randf() < expected - count: count += 1
	return count

func _spawn(dt: float) -> void:
	if rain <= 0.0: return
	var free := clampf(1.0 - float(n) / maxf(room(), 1.0), 0.0, 1.0)
	# Beads: where the rain lands, most on the shoulder.
	for i in _count(SPAWN * pow(rain, 1.3) * width * height * dt * free):
		var y := rng.randf() * height
		if rng.randf() * 1.6 > catch_at(y): continue
		var r := 0.0007 + (0.0010 + 0.0010 * rain) * pow(rng.randf(), 1.6 - 0.7 * rain)
		if add_drop(rng.randf() * width, y, r) >= 0: stats.spawned += 1
	# The roof's water: over the shoulder as drops already big enough to run. At speed the air
	# takes much of it back along the roof instead.
	var over := 1.0 - 0.6 * smoothstep(12.0, 40.0, absf(air_along))
	# (What the air takes back along the roof leaves the roof's trailing edge as spray: a few
	# of its drops stand for it.)
	if over < 1.0:
		for i in _count(TOP_RATE * pow(rain, 1.5) * width * dt * (1.0 - over) * 0.5):
			_spray(1, rng.randf(), rng.randf_range(0.0008, 0.0016))
	if gutter: over *= maxf(smoothstep(GUTTER_SPILL, 1.0, rain), roof_surge * 0.8)
	over *= roof_share if roof_share >= 0.0 else (0.5 if gutter else 1.0)
	for i in _count(TOP_RATE * (pow(rain, 1.5) * (1.0 + 2.0 * roof_surge) + 0.5 * roof_surge) * width * dt * over):
		var k := add_drop(_roof_x(), height - 0.002 - rng.randf() * 0.03, rng.randf_range(0.0020, 0.0028 + 0.0012 * rain))
		if k >= 0:
			moving[k] = 1
			stats.arrived += 1

## Where along the strip a drop from the roof comes over: anywhere, or (roof_bunch of them) a
## few centimetres from one of roof_points.
func _roof_x() -> float:
	if roof_points.is_empty(): return rng.randf() * width
	if rng.randf() < roof_bunch: return fposmod(roof_points[rng.randi() % roof_points.size()] + rng.randf_range(-0.04, 0.04), width)
	return rng.randf() * width

## Places along the strip where the roof's water comes over: one every 0.5-1.4 m, from its own
## seed (the main sequence of drops is unchanged).
func set_roof(bunch: float, seed_value: int = 3) -> void:
	roof_bunch = bunch
	roof_points = PackedFloat32Array()
	if bunch <= 0.0: return
	var own := RandomNumberGenerator.new()
	own.seed = seed_value
	var at := own.randf() * 0.5
	while at < width:
		roof_points.append(at)
		at += own.randf_range(0.5, 1.4)

func _move(dt: float) -> void:
	var relax := 1.0 - exp(-dt * 12.0)
	var u := air()
	var rain15 := pow(rain, 1.5) if rain > 0.0 else 0.0
	var since := time - WET_HOLD
	for i in n:
		var r := pr[i]
		if r <= 0.0: continue
		var x := px[i]
		var y := py[i]
		var up := upright_at(y)
		# The rain that lands on it.
		r = minf(r + ACCRETE * rain15 * catch_at(y) * dt, R_MAX)
		pr[i] = r
		var fy := -K_G * r * r * r * maxf(up, 0.25)
		var fx := 0.0
		if absf(u) > 0.3:
			# Small drops sit low in the slow air of the boundary layer.
			var shelter := minf(1.0, pow(r / 0.0015, 0.35))
			fx = signf(u) * K_D * r * r * u * u * shelter * shelter
			# In moving air a drop does not hold one slant: the buffeting lets it dip more and less
			# as it goes back (the user, 8 December 2026: "straight down when stationary, at an
			# angle with downward wobble if running"). Only its downward pull varies, each drop
			# in its own time; in still air nothing does.
			fy *= 1.0 + 1.6 * minf(absf(u) / 4.0, 1.0) * (dirt(x * 0.9 + seed[i] * 3.0, time * 0.011 + seed[i]) - 1.0)
		if air_up != 0.0 or spread != 0.0:
			# On a front the air meeting the car runs up the face and out round its edges.
			# (Up a leaning face, as over a windscreen; on an upright face the air meets it nearly
			# head on and runs along it slowly. Out round the edges only near them.)
			var held := minf(1.0, pow(r / 0.0015, 0.35))
			fy += signf(air_up) * K_D * r * r * air_up * air_up * held * held * lerpf(1.0, 0.3, up)
			var off := clampf((x - width * 0.5) / (width * 0.5), -1.0, 1.0)
			fx += signf(off) * K_D * r * r * spread * spread * off * off * off * off * held * held
		var f := sqrt(fx * fx + fy * fy)
		var pin := K_PIN * r * dirt(x, y)
		var hold := pin * KINETIC if moving[i] != 0 else pin
		var tx := 0.0
		var ty := 0.0
		var dx := 0.0
		var dy := 0.0
		if f > hold * WET_PIN:
			dx = fx / f
			dy = fy / f
			# Paint still wet from water that ran here holds a drop less: the next takes the
			# same track.
			var ax := fposmod(x + dx * 0.012, width)
			var ay := y + dy * 0.012
			if ay > 0.012 and ay < height - 0.012:
				var wc := maxf(_wet[int(ay / WET_CELL) * _ww + int(ax / WET_CELL)] - since, 0.0) / WET_HOLD
				var lx := fposmod(ax - dy * 0.01, width)
				var rx := fposmod(ax + dy * 0.01, width)
				var wl := maxf(_wet[int((ay + dx * 0.01) / WET_CELL) * _ww + int(lx / WET_CELL)] - since, 0.0) / WET_HOLD
				var wr := maxf(_wet[int((ay - dx * 0.01) / WET_CELL) * _ww + int(rx / WET_CELL)] - since, 0.0) / WET_HOLD
				var ease := 1.0 - (1.0 - WET_PIN) * maxf(wc, maxf(wl, wr))
				pin *= ease
				hold *= ease
		if f > hold:
			moving[i] = 1
			var s := minf(MAX_SPEED, K_V * (f - pin * KINETIC) / r)
			# Straight the way the pull on it goes: down at a stand, back with the air at speed. It
			# does not wander or weave (the user, 8 December 2026: "the entire droplet should not
			# zig zag either"); wet tracks only make it run more readily.
			tx = dx * s
			ty = dy * s
		else:
			moving[i] = 0
		vx[i] += (tx - vx[i]) * relax
		vy[i] += (ty - vy[i]) * relax
		if moving[i] == 0 and absf(vx[i]) + absf(vy[i]) < 0.002:
			vx[i] = 0.0; vy[i] = 0.0
			continue
		var step_x := vx[i] * dt
		var step_y := vy[i] * dt
		if not wrap and (x + step_x < 0.0 or x + step_x >= width):
			# Off a front's edge, round the corner into the air.
			pr[i] = 0.0
			stats.flung += 1
			continue
		# Over the strip's downwind end: at the car's trailing end that is spray (the strip goes
		# on round, as the side goes on along the car).
		if absf(u) > 6.0 and (x + step_x >= width or x + step_x < 0.0) and signf(step_x) == signf(u):
			_spray(0, y, r)
		x = fposmod(x + step_x, width)
		y += step_y
		if y <= 0.0:
			# Over the lip: it joins the water hanging there.
			_point_in[_sink[clampi(int(x / LIP_CELL), 0, _sink.size() - 1)]] += r * r * r
			stats.ran_off += 1
			stats.ran_off_volume += r * r * r
			pr[i] = 0.0
			continue
		if y >= height and over_top and air_up > 0.0:
			# Blown up over the top of a cab front.
			pr[i] = 0.0
			stats.flung += 1
			continue
		if y >= height:
			y = height - 0.001
			vy[i] = 0.0
		# Its track stays wet, and it takes up the film there.
		var run := sqrt(step_x * step_x + step_y * step_y)
		var marks := int(run / WET_CELL) + 1
		for k in marks:
			var t := float(k + 1) / marks
			var wx := fposmod(x - step_x * (1.0 - t), width)
			var wy := clampf(y - step_y * (1.0 - t), 0.0, height - 0.001)
			_wet[int(wy / WET_CELL) * _ww + int(wx / WET_CELL)] = time
		px[i] = x; py[i] = y
		var gained := r * r * r + 2.0 * r * FILM * rain15 * run / 2.09
		r = minf(pow(gained, 1.0 / 3.0), R_MAX)
		# Small beads left in its track now and then.
		trail[i] += run
		path[i] += run
		var every := maxf(0.02, 9.0 * r)
		if trail[i] > every:
			trail[i] -= every
			var left := r * 0.36
			if left >= R_MIN and rng.randf() < 0.35 * clampf(1.0 - gust() / 14.0, 0.0, 1.0) and n < room():
				add_drop(x - step_x, y - step_y, left)
				r = pow(maxf(r * r * r - left * left * left, R_MIN * R_MIN * R_MIN), 1.0 / 3.0)
		pr[i] = r
		# Torn off by the air at speed.
		if gust() > 11.0 and r < 0.0014 and rng.randf() < dt * 0.8 * (gust() - 11.0) / 5.0:
			pr[i] = 0.0
			stats.flung += 1

func _spray(kind: int, where: float, r: float) -> void:
	spray_kind[_spray_next] = kind
	spray_at[_spray_next] = time
	spray_where[_spray_next] = where
	spray_r[_spray_next] = r
	_spray_next = (_spray_next + 1) % SPRAYS

func _merge() -> void:
	_head.fill(-1)
	for i in n:
		if pr[i] <= 0.0: continue
		var c := clampi(int(py[i] / CELL), 0, _gh - 1) * _gw + clampi(int(px[i] / CELL), 0, _gw - 1)
		_next[i] = _head[c]
		_head[c] = i
	for i in n:
		if pr[i] <= 0.0: continue
		var cx := clampi(int(px[i] / CELL), 0, _gw - 1)
		var cy := clampi(int(py[i] / CELL), 0, _gh - 1)
		for oy in range(maxi(cy - 1, 0), mini(cy + 2, _gh)):
			for ox in range(maxi(cx - 1, 0), mini(cx + 2, _gw)):
				var j := _head[oy * _gw + ox]
				while j >= 0:
					if j != i and pr[j] > 0.0 and pr[i] > 0.0:
						var dx := px[j] - px[i]
						var dy := py[j] - py[i]
						var reach := (pr[i] + pr[j]) * VISUAL * 0.9
						if dx * dx + dy * dy < reach * reach: _join(i, j)
					j = _next[j]

func _join(i: int, j: int) -> void:
	var vi := pr[i] * pr[i] * pr[i]
	var vj := pr[j] * pr[j] * pr[j]
	var total := vi + vj
	var wi := vi / total
	# The bigger drop stays on its line and takes the smaller in (their centre of mass would
	# jog a running drop sideways at every bead it met).
	if vj > vi:
		px[i] = px[j]; py[i] = py[j]
	vx[i] = vx[i] * wi + vx[j] * (1.0 - wi)
	vy[i] = vy[i] * wi + vy[j] * (1.0 - wi)
	if moving[j] != 0: moving[i] = 1
	if vj > vi: path[i] = path[j]
	pr[i] = minf(pow(total, 1.0 / 3.0), R_MAX)
	pr[j] = 0.0
	stats.merged += 1

func _compact() -> void:
	var k := 0
	for i in n:
		if pr[i] < R_MIN * 0.6: continue
		if k != i:
			px[k] = px[i]; py[k] = py[i]; pr[k] = pr[i]; vx[k] = vx[i]; vy[k] = vy[i]
			trail[k] = trail[i]; seed[k] = seed[i]; moving[k] = moving[i]; path[k] = path[i]
		k += 1
	n = k

## The lip: each drip point takes what ran over the lip near it and lets it go as drops. A
## slow flow hangs until it is a pendant drop; a fast one runs as a stream: an unbroken neck
## (its length grows with the flow) whose foot sheds a string of drops, each its own size, a
## few hundredths of a second apart and never evenly.
func _lip(dt: float) -> void:
	var blend := 1.0 - exp(-dt / 0.6)
	var pendant := PENDANT * PENDANT * PENDANT
	for p in point_x.size():
		point_pool[p] += _point_in[p]
		point_flow[p] += (_point_in[p] / dt - point_flow[p]) * blend
		_point_in[p] = 0.0
		if point_pool[p] < pendant * 0.5 or time < point_next[p]: continue
		var stream := neck_of(p)
		if stream <= 0.0 and point_pool[p] < pendant: continue
		var r := rng.randf_range(0.0019, FALL_MAX) if stream > 0.0 else rng.randf_range(PENDANT, FALL_MAX)
		r = minf(r, pow(point_pool[p], 1.0 / 3.0))
		if r < 0.0012: continue
		point_pool[p] -= r * r * r
		# Never more waiting than a few drops' worth: the rest goes with the neck's own water.
		point_pool[p] = minf(point_pool[p], pendant * 6.0)
		fall_x[_fall_next] = point_x[p] + rng.randf_range(-0.004, 0.004)
		fall_at[_fall_next] = time
		fall_r[_fall_next] = r
		fall_h[_fall_next] = stream
		fall_v[_fall_next] = sqrt(2.0 * GRAVITY * stream)
		fall_seed[_fall_next] = rng.randf()
		_fall_next = (_fall_next + 1) % FALLS
		stats.fell += 1
		stats.fell_volume += r * r * r
		# The next: at once in a stream (a broken string), after a pause in a drip.
		point_next[p] = time + (rng.randf_range(0.012, 0.07) if stream > 0.0 else rng.randf_range(0.08, 0.3))

## The unbroken neck under a drip point, metres (0: it only drips).
func neck_of(p: int) -> float:
	return NECK * clampf((point_flow[p] - STREAM_FLOW) / (STREAM_FLOW * 4.0), 0.0, 1.0)

## How long a drop that let go `h` below the lip at `v` takes to reach the ground.
func flight(h: float, v: float) -> float:
	return (-v + sqrt(v * v + 2.0 * GRAVITY * maxf(fall - h, 0.0))) / GRAVITY

func _land() -> void:
	for k in FALLS:
		if fall_at[k] < -50.0: continue
		if time - fall_at[k] < flight(fall_h[k], fall_v[k]): continue
		# (In fast air the water is spray long before the ground: no splash under a running coach.)
		if absf(air_along) > 6.0 or absf(air_up) > 6.0:
			fall_at[k] = -100.0
			continue
		splash_x[_splash_next] = fall_x[k]
		splash_at[_splash_next] = time
		splash_r[_splash_next] = fall_r[k]
		splash_seed[_splash_next] = fall_seed[k]
		_splash_next = (_splash_next + 1) % SPLASHES
		fall_at[k] = -100.0
		stats.landed += 1

## Drops running now, and water on the strip (m^3).
func running() -> int:
	var count := 0
	for i in n: count += moving[i]
	return count

func volume() -> float:
	var v := 0.0
	for i in n: v += pr[i] * pr[i] * pr[i]
	return v * PI * 2.0 / 3.0

func falling() -> int:
	var count := 0
	for k in FALLS:
		if fall_at[k] > -50.0 and time - fall_at[k] < flight(fall_h[k], fall_v[k]) + 0.02: count += 1
	return count

## The body dries when the rain has stopped (beads go in a few minutes).
func dry(dt: float) -> void:
	if rain > 0.02: return
	for i in n: pr[i] -= dt * 0.00001
	_compact()

func clear() -> void:
	n = 0
	fall_at.fill(-100.0); splash_at.fill(-100.0); spray_at.fill(-100.0)
	point_pool.fill(0.0); point_flow.fill(0.0); _point_in.fill(0.0)
	_wet.fill(-1000.0)
