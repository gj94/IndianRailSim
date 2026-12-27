extends RefCounted
## Raindrops on a windscreen: a small particle simulation in the glass frame (presentation only).
##
## Metres and seconds; x across the glass as the driver sees it, y up the glass. Each drop has
## a radius and a velocity. The water reaching the glass is the rain's own fall on its slope plus
## what the train drives into (wetting(): at 130 km/h four or five times a standing train's, and
## on an upright loco front far more); it lands as new drops and feeds those already there, which
## grow until they run. A drop stays pinned to the glass (contact-line adhesion, proportional to its radius) until the
## pull on it beats that: gravity along the glass (with its volume, r^3) at a stand, the air
## pushed up and out over the cab front at speed (drag on its face, r^2, weaker for small drops
## sitting low in the boundary layer). Moving drops leave a trail of tiny residue, meander
## over the dirt on the glass, take the wet tracks earlier drops left (so the water runs in
## rivulets), merge with what they meet and grow, run off the edges; at high
## speed small drops are torn off. Wiper blades push the water: what they sweep (the drops, and
## the rain the film holds between them) rides ahead of the rubber as a growing bank of beads,
## and is left on the glass where the stroke turns, to run down from there. game/windshield_view.gd
## runs a step on a worker thread and draws the drops (game/shaders/glass_drop.gdshader);
## docs/windshield-rain.md explains the model.

## Adhesion per metre of contact radius (the unit of force here).
const K_PIN := 1.0
## Gravity on a drop of radius r: K_G r^3. Chosen so a drop of 1.8 mm radius just slides on
## vertical glass (beads of ~1-2 mm hang, bigger ones run).
const K_G := K_PIN / (0.0018 * 0.0018)
## Air drag on a drop: K_D r^2 U^2 (U the air speed at the glass, m/s).
const K_D := 10.0
## Sliding speed per unit of net force over r (the viscous drag at the contact line grows with
## its length), metres a second: a 3 mm drop runs down raked glass at 15 cm/s, a 5 mm one at 50.
const K_V := 0.13
const MAX_SPEED := 1.6
## Static adhesion is this much stronger than sliding friction (contact-angle hysteresis).
const KINETIC := 0.6
## How much of the air's speed a drop stands in, each its own: from STAND_LEAST up by
## STAND_SPREAD x (its seed squared), so most sit low in the still layer and a few stand up in
## the stream. With one share for all, a gust moved every drop at the same moment: the screen
## looked like a sheet pulled up and down (the user, 11 December 2026). At a stand, with no air
## over the glass, nothing here changes anything.
const STAND_LEAST := 0.7
const STAND_SPREAD := 0.85
## A drop's own share counts up to STAND_SMALL of radius; from STAND_BIG a drop is big enough
## to stand in all of the stream (metres).
const STAND_SMALL := 0.0020
const STAND_BIG := 0.0029
## How much the air's push on one drop wanders with the eddies at the glass (a share of it).
const EDDY := 0.5
## After catching, a drop sits REST_HOLD times as fast for REST_LEAST to REST_LEAST + REST_SPREAD
## seconds (most of them briefly): the drops go in their own stops and starts.
const REST_HOLD := 4.0
const REST_LEAST := 0.4
const REST_SPREAD := 3.5
## A drop creeping slower than SNAG_BELOW (m/s) catches again about every SNAG_EVERY metres.
const SNAG_BELOW := 0.3
const SNAG_EVERY := 0.012
## Smallest drop drawn.
const R_MIN := 0.00025
## Merge-grid cell, metres.
const CELL := 0.010
## Drops are drawn this much larger than they are: at a driver's distance a real 2 mm bead
## covers a pixel or two of the screen, yet the eye, focused on the line ahead, sees each as a
## soft blob. They merge when the drawn drops touch, so none overlap. (2.4 until 8 Dec 2026:
## the running drops, 5 mm across, were drawn as big as a thumbnail.)
const VISUAL := 1.4
## The rain's water on the glass between the drops simulated (the film), radius-cubed units per
## square metre per second in a downpour (rain 1): what a blade gathers besides the drops.
const FILM_RATE := 6.0e-6
## Rain landing on a drop and draining into it from the film round it: its radius grows this
## fast, metres a second, at wetting 1 (a downpour on level glass).
const ACCRETE := 2.5e-4
## New drops stop multiplying past this catch: more water than that lands on what is there.
const CATCH_BEADS := 2.5
## Wet tracks: cell (metres), how long a track stays wet (seconds) and how much less a drop
## is held on one.
const WET_CELL := 0.005
const WET_HOLD := 5.0
const WET_PIN := 0.5
## A raindrop landing splashes out into a blotch a few times its size, and draws back into a
## bead in this long, seconds.
const SPLASH := 0.32
## Raindrops striking water already on the glass: each a blotch that spreads and is gone
## (nothing new to simulate: the water joins what is there). A monsoon downpour hammers the
## screen with them. How many at once, and how many land per square metre per second at
## wetting 1.
const STRIKES := 900
const STRIKE_RATE := 420.0
## Trail splats handed to the film a step (game/windshield_view.gd draws up to 512).
const TRAIL_MAX := 480
## The film stops thickening after this long unwiped (it runs off by itself), seconds.
const FILM_HOLD := 4.0
## Beads the gathered film joins the bank as, metres.
const BEAD_R := 0.0018
const FILM_BINS := 12
const ANGLE_BINS := 96
## Half the rubber's width, metres: riding water sits just beyond it.
const RUBBER := 0.009
## The bank's beads are never bigger than this: more water runs along the rubber and out past
## its tip, where it is left in a line beyond the outer edge of the sweep.
const RIDE_MAX := 0.0026
## Riding water per metre of rubber that counts as a full bank (the film's ridge, 0..1).
const LOAD_REF := 2.0e-6
## How much water a blade's bank holds per metre of rubber before it runs out past the tip
## (radius-cubed units: about 17 ml a metre), and the drops it is left as where the stroke
## turns: LEFT_SMALL to LEFT_BIG of radius, nothing smaller than LEFT_LEAST (metres).
const BANK_FULL := 4.0e-6
const LEFT_SMALL := 0.0026
const LEFT_BIG := 0.0040
const LEFT_LEAST := 0.0012
## A bank left on the glass breaks up into drops this far apart along it, metres.
const BANK_SPACING := 0.05
## Drops of what runs out past a blade's tip, metres.
const TIP_R := 0.0021
## Where a bank is left, its beads gather into drops no bigger than this: just big enough to
## run. (Unlimited, a stroke's end was a row of drops the size of a thumbnail.)
const BANK_MAX := 0.0024

var width := 2.4
var height := 0.9
## Glass coverage from game/cab_glass.gd (1 cm cells), or empty for a plain rectangle.
var mask := PackedByteArray()
var mask_size := Vector2i.ZERO
var mask_cell := 0.01
## Lean of the glass back from vertical, radians (the Vande Bharat's nose ~0.9).
var rake := 0.0
var capacity := 1500

## Per step inputs (set before step()).
var rain := 0.0
## Train speed, m/s (the cab leads).
var speed := 0.0
## Wind relative to the cab, m/s: against the front (+) and from the driver's right (+).
var headwind := 0.0
var crosswind := 0.0
## Wipers: {pivot: Vector2, r0, r1} and this step's angles (radians in the glass frame).
var wipers: Array = []
var wiper_from := PackedFloat32Array()
var wiper_to := PackedFloat32Array()

## Drops.
var n := 0
var px := PackedFloat32Array()
var py := PackedFloat32Array()
var pr := PackedFloat32Array()
var vx := PackedFloat32Array()
var vy := PackedFloat32Array()
var trail := PackedFloat32Array()
var seed := PackedFloat32Array()
## When rain last landed on the drop (its own landing, or a raindrop falling into it).
var born := PackedFloat32Array()
## Until when a drop that has just caught on the glass sits fast (the model's time).
var rest := PackedFloat32Array()
## Strikes (STRIKES): where, how big (metres), when, a seed; a ring, the oldest overwritten.
var strike_x := PackedFloat32Array()
var strike_y := PackedFloat32Array()
var strike_r := PackedFloat32Array()
var strike_at := PackedFloat32Array()
var strike_seed := PackedFloat32Array()
var _strike_next := 0
var moving := PackedByteArray()
## The blade a drop rides ahead of (-1: none) and the way that blade is turning (+1/-1).
var ride := PackedInt32Array()
var ride_dir := PackedFloat32Array()

## Outputs of the last step: trail splats (x, y, radius, strength), the water riding on each
## blade (radius cubed) and counters for tests.
var trails_out := PackedFloat32Array()
var carried := PackedFloat32Array()
var stats := {spawned = 0, merged = 0, wiped = 0, flung = 0, ran_off = 0, deposited = 0, gathered = 0, pushed_off = 0, edged = 0, left = 0, left_volume = 0.0,
	spilled = 0.0, pushed_off_volume = 0.0, ran_off_volume = 0.0}
var rng := RandomNumberGenerator.new()
var time := 0.0

var _head := PackedInt32Array()
var _next := PackedInt32Array()
var _gw := 0
var _gh := 0
var _last_dir := PackedFloat32Array()
## Per blade: the film gathered towards the next bead, by stretch of rubber, and when the blade
## last passed each angle (how long the film there has had to build).
var _film_acc: Array[PackedFloat32Array] = []
var _last_pass: Array[PackedFloat32Array] = []
## Per blade: water run out past the tip, towards the next bead left there.
var _tip_acc := PackedFloat32Array()
## Per blade: the water piled along the rubber besides the beads drawn riding it (the rope a
## blade pushes in a downpour), radius-cubed units. Left on the glass where the stroke turns.
var _bank := PackedFloat32Array()
## When running water last crossed each WET_CELL of the glass.
var _wet := PackedFloat32Array()
var _ww := 0
var _wh := 0
## Drops that left a trail this step, and the share of them the film is given next step.
var _running := 0
var _trail_share := 1.0

func _init(w: float = 2.4, h: float = 0.9, cap: int = 1500, seed_value: int = 1) -> void:
	width = w; height = h; capacity = cap
	rng.seed = seed_value
	for a in [px, py, pr, vx, vy, trail, seed, ride_dir, born, rest]: a.resize(cap)
	for a in [strike_x, strike_y, strike_r, strike_at, strike_seed]: a.resize(STRIKES)
	strike_at.fill(-100.0)
	moving.resize(cap)
	ride.resize(cap)
	_gw = maxi(1, ceili(width / CELL)); _gh = maxi(1, ceili(height / CELL))
	_head.resize(_gw * _gh)
	_next.resize(cap)
	_ww = maxi(1, ceili(width / WET_CELL)); _wh = maxi(1, ceili(height / WET_CELL))
	_wet.resize(_ww * _wh); _wet.fill(-1000.0)

func set_wipers(list: Array) -> void:
	wipers = list
	carried.resize(list.size()); carried.fill(0.0)
	_last_dir.resize(list.size()); _last_dir.fill(0.0)
	wiper_from.resize(list.size()); wiper_to.resize(list.size())
	_film_acc.clear(); _last_pass.clear()
	_tip_acc.resize(list.size()); _tip_acc.fill(0.0)
	_bank.resize(list.size()); _bank.fill(0.0)
	for w in list.size():
		var acc := PackedFloat32Array(); acc.resize(FILM_BINS); acc.fill(0.0)
		var last := PackedFloat32Array(); last.resize(ANGLE_BINS); last.fill(time - FILM_HOLD)
		_film_acc.append(acc); _last_pass.append(last)

func on_glass(x: float, y: float) -> bool:
	if x < 0.0 or y < 0.0 or x >= width or y >= height: return false
	if mask.is_empty(): return true
	var gx := int(x / mask_cell)
	var gy := int(y / mask_cell)
	if gx >= mask_size.x or gy >= mask_size.y: return false
	return mask[gy * mask_size.x + gx] != 0

## Smooth dirt on the glass, 0.65..1.35: where drops pin harder or let go.
static func dirt(x: float, y: float) -> float:
	var a := sin(x * 173.0 + y * 61.0) * sin(x * 59.0 - y * 211.0)
	var b := sin(x * 431.0 + 1.7) * sin(y * 389.0 + 0.3)
	return 1.0 + 0.22 * a + 0.13 * b

## Air over the glass at (x, y): direction and the share of the train's speed it keeps there.
## The front parts the air at a stagnation point a quarter of the way up the glass (moved to
## windward by a crosswind); above and beside it the air runs up over the roof and out to the sides.
func air_at(x: float, y: float) -> Vector3:
	var through := maxf(0.0, speed + headwind)
	if through < 0.5 and absf(crosswind) < 0.5: return Vector3.ZERO
	var shift := clampf(crosswind / maxf(through, 2.0), -1.0, 1.0) * width * 0.35
	var sx := width * 0.5 + shift
	var sy := height * 0.22
	var d := Vector2((x - sx) * 0.75, (y - sy) + height * 0.55)
	var dist := Vector2((x - sx) / width, (y - sy) / height).length()
	var share := clampf(0.45 + dist * 0.9, 0.45, 1.0) * (1.0 + 0.35 * sin(rake))
	var u := d.normalized() * through * share - Vector2(crosswind * 0.6, 0.0)
	return Vector3(u.x, u.y, u.length())

## How fast the rain's drops fall, m/s: a drizzle's small drops 4, a downpour's big ones 8.
func fall_speed() -> float:
	return 4.0 + 4.0 * clampf(rain, 0.0, 1.0)

## The rain this glass catches, against level ground in the same rain: its own slope under the
## falling rain (never quite nothing: rain does not fall straight), and the rain the train drives
## into, which is the train's speed over the drops' fall speed on glass facing forward. An
## upright loco front at a stand catches a fifth of the rain; at 130 km/h five times it.
func catch() -> float:
	var lean := sin(maxf(rake, 0.0))
	var toward := maxf(0.0, speed + headwind)
	return 0.15 + 0.85 * lean + (toward * cos(rake) + 0.3 * absf(crosswind)) / fall_speed()

## Water reaching the glass, 1 = a downpour on level glass. Everything wet follows it: the
## drops landing, their growth, the film between them and what a blade gathers.
func wetting() -> float:
	if rain <= 0.0: return 0.0
	return pow(rain, 1.5) * catch()

## Drops landing per square metre per second. (More water than CATCH_BEADS brings no more new
## drops: it lands on the ones there.)
func impact_rate() -> float:
	if rain <= 0.0: return 0.0
	# Light rain stays light; a monsoon downpour beads a screen again within a wipe or two.
	return 900.0 * pow(rain, 1.6) * minf(catch(), CATCH_BEADS)

func area() -> float:
	if mask.is_empty(): return width * height
	var covered := 0
	for v in mask: covered += v
	return covered * mask_cell * mask_cell

func add_drop(x: float, y: float, r: float) -> int:
	if n >= capacity or not on_glass(x, y): return -1
	px[n] = x; py[n] = y; pr[n] = r; vx[n] = 0.0; vy[n] = 0.0
	trail[n] = 0.0; seed[n] = rng.randf(); moving[n] = 0
	ride[n] = -1; ride_dir[n] = 0.0
	born[n] = -100.0
	rest[n] = -100.0
	n += 1
	return n - 1

## How far a drop is still splashed out from the rain landing on it: 1 at the moment, 0 a bead.
func splash(i: int) -> float:
	if moving[i] != 0: return 0.0
	return clampf(1.0 - (time - born[i]) / SPLASH, 0.0, 1.0)

## The rain's water between the drops (FILM_RATE): radius cubed per square metre per second.
func film_rate() -> float:
	if rain <= 0.0: return 0.0
	return FILM_RATE * wetting()

## How lately running water crossed (x, y): 1 just now .. 0 dry of it.
func wet_at(x: float, y: float) -> float:
	if x < 0.0 or y < 0.0 or x >= width or y >= height: return 0.0
	return clampf(1.0 - (time - _wet[int(y / WET_CELL) * _ww + int(x / WET_CELL)]) / WET_HOLD, 0.0, 1.0)

## How far ahead of a blade's centre line a riding bead of radius r sits, radians at `along`
## metres from the pivot: clear of the rubber, the drawn bead just touching it.
static func ride_gap(r: float, along: float) -> float:
	return (RUBBER + r * VISUAL * 0.8) / maxf(along, 0.05)

## A blade's bank as the film's ridge sees it, 0..1.
func ride_load(w: int) -> float:
	if w >= wipers.size(): return 0.0
	var length: float = float(wipers[w].r1) - float(wipers[w].r0)
	return clampf((carried[w] + _bank[w]) / maxf(length * LOAD_REF, 1e-12), 0.0, 1.0)

func step(dt: float) -> void:
	time += dt
	trails_out.resize(0)
	_spawn(dt)
	_move(dt)
	_wipe()
	_merge()
	_compact()
	_tally()

## Strikes per square metre per second: few in ordinary rain, a great many in a downpour
## (with the rain's weight, and with what the train drives into).
func strike_rate() -> float:
	if rain <= 0.0: return 0.0
	return STRIKE_RATE * pow(rain, 2.5) * minf(catch(), CATCH_BEADS)

func _strike(dt: float) -> void:
	var expected := strike_rate() * area() * dt
	var count := int(expected)
	if rng.randf() < expected - count: count += 1
	for i in mini(count, 120):
		var x := rng.randf() * width
		var y := rng.randf() * height
		if not on_glass(x, y): continue
		strike_x[_strike_next] = x; strike_y[_strike_next] = y
		strike_r[_strike_next] = rng.randf_range(0.0010, 0.0014 + 0.0016 * rain)
		strike_at[_strike_next] = time
		strike_seed[_strike_next] = rng.randf()
		_strike_next = (_strike_next + 1) % STRIKES

## The cab roof's standing water thrown forward down the glass as the train brakes, 0..1
## (game/train_wetness.gd; 23 December 2026): heavy runs from a few places along the top edge.
var roof_pour := 0.0
const POUR_RATE := 42.0
func _pour(dt: float) -> void:
	if roof_pour <= 0.02: return
	var expected := POUR_RATE * roof_pour * width * dt
	var count := int(expected)
	if rng.randf() < expected - count: count += 1
	for i in count:
		# (Places of their own, more of them the more there is.)
		var place := rng.randi() % maxi(int(4.5 * width * (0.35 + 0.65 * roof_pour)), 1)
		var x := fposmod(float(place) * 0.618 + 0.13, 1.0) * width + rng.randf_range(-0.012, 0.012)
		var y := height - 0.015
		# (The glass's outline may stand lower there.)
		for k in 12:
			if on_glass(x, y): break
			y -= 0.03
		var landed := add_drop(x, y, rng.randf_range(0.0042, 0.0066))
		if landed >= 0:
			moving[landed] = 1
			vy[landed] = -0.45
			born[landed] = time

func _spawn(dt: float) -> void:
	_strike(dt)
	_pour(dt)
	var rate := impact_rate() * area()
	if rate <= 0.0: return
	# A full glass takes fewer new drops: the rest lands on those there (_move grows them).
	var room := 1.0 - float(n) / capacity
	var expected := rate * dt * room
	var count := int(expected)
	if rng.randf() < expected - count: count += 1
	var travel := clampf(maxf(0.0, speed + headwind) / 30.0, 0.0, 1.0)
	var r_max := (0.0012 + 0.0012 * rain) * (1.0 - 0.45 * travel)
	for i in count:
		# (Mostly small drops in light rain; a downpour's are big.)
		var r := 0.0004 + (r_max - 0.0004) * pow(rng.randf(), 1.5 - 0.7 * clampf(rain, 0.0, 1.0))
		# (Somewhere on the glass: the rate already counts only the glass's own area, so a
		# place off its outline is drawn again, not lost.)
		var x := rng.randf() * width
		var y := rng.randf() * height
		for attempt in 6:
			if on_glass(x, y): break
			x = rng.randf() * width
			y = rng.randf() * height
		var landed := add_drop(x, y, r)
		if landed >= 0:
			born[landed] = time
			stats.spawned += 1

func _move(dt: float) -> void:
	var g_along := cos(rake)
	var relax := 1.0 - exp(-dt * 12.0)
	var grow := ACCRETE * wetting() * dt
	_trail_share = minf(1.0, float(TRAIL_MAX) / maxf(_running, 1.0))
	_running = 0
	for i in n:
		var r := pr[i]
		if r <= 0.0: continue
		var x := px[i]
		var y := py[i]
		var air := air_at(x, y)
		if ride[i] >= 0:
			# The blade holds its bank; the air at speed takes some of it off over the rubber.
			if air.z > 12.0 and rng.randf() < dt * (air.z - 12.0) / 8.0:
				ride[i] = -1
			else:
				continue
		# The rain that lands on it, and the film draining into it.
		r += grow
		pr[i] = r
		var fx := 0.0
		var fy := -K_G * r * r * r * g_along
		var own := seed[i]
		var blown := false
		if air.z > 0.0:
			# Small drops sit low in the slow air of the boundary layer.
			var shelter := minf(1.0, pow(r / 0.0015, 0.35))
			# The air at the glass is not one steady stream: eddies a few centimetres across come
			# and go a few times a second, so each drop feels its own push, not its neighbour's.
			var eddy := 1.0 + EDDY * sin(time * (2.3 + 3.1 * own) + x * 53.0 + own * 41.0) * sin(time * (0.9 + 1.3 * own) + y * 37.0 + own * 19.0)
			# And each drop stands in it differently: a flat bead low in the still layer, a tall
			# one up in the stream.
			var u := air.z * shelter * eddy * lerpf(STAND_LEAST + STAND_SPREAD * own * own, 1.0, smoothstep(STAND_SMALL, STAND_BIG, r))
			var drag := K_D * r * r * u * u
			blown = drag > -fy
			fx += air.x / air.z * drag
			fy += air.y / air.z * drag
		var f := sqrt(fx * fx + fy * fy)
		var pin := K_PIN * r * dirt(x, y)
		# A drop that has just caught sits fast for a moment before the air can start it again.
		if blown and time < rest[i]: pin *= REST_HOLD
		var hold := pin * KINETIC if moving[i] != 0 else pin
		var tx := 0.0
		var ty := 0.0
		var dx := 0.0
		var dy := 0.0
		var steer := 0.0
		if f > hold * WET_PIN:
			# Glass still wet from water that ran here holds a drop less: the next one takes
			# the same track, and a rivulet keeps its channel.
			dx = fx / f
			dy = fy / f
			# (Three cells ahead: straight on, to its left and to its right; read in place, this
			# runs for every drop near letting go.)
			var ax := x + dx * 0.008
			var ay := y + dy * 0.008
			var wl := 0.0
			var wr := 0.0
			var wc := 0.0
			if ax > 0.006 and ay > 0.006 and ax < width - 0.006 and ay < height - 0.006:
				var since := time - WET_HOLD
				wc = _wet[int(ay / WET_CELL) * _ww + int(ax / WET_CELL)] - since
				wl = _wet[int((ay + dx * 0.006) / WET_CELL) * _ww + int((ax - dy * 0.006) / WET_CELL)] - since
				wr = _wet[int((ay - dx * 0.006) / WET_CELL) * _ww + int((ax + dy * 0.006) / WET_CELL)] - since
				wc = maxf(wc, 0.0) / WET_HOLD; wl = maxf(wl, 0.0) / WET_HOLD; wr = maxf(wr, 0.0) / WET_HOLD
			var ease := 1.0 - (1.0 - WET_PIN) * maxf(wc, maxf(wl, wr))
			pin *= ease
			hold *= ease
			steer = clampf((wl - wr) * 0.6, -0.5, 0.5)
		if f > hold:
			moving[i] = 1
			var s := minf(MAX_SPEED, K_V * (f - pin * KINETIC) / r)
			# Meander: running water picks its way over the dirt, more so when it is slow.
			var wobble := (dirt(x * 1.7 + 0.3, y * 1.7) - 1.0) * 2.2 * (1.0 - minf(1.0, s / 0.6)) + steer
			var c := cos(wobble)
			var sn := sin(wobble)
			tx = (dx * c - dy * sn) * s
			ty = (dx * sn + dy * c) * s
		else:
			moving[i] = 0
		vx[i] += (tx - vx[i]) * relax
		vy[i] += (ty - vy[i]) * relax
		if moving[i] == 0 and absf(vx[i]) + absf(vy[i]) < 0.002:
			vx[i] = 0.0; vy[i] = 0.0
			continue
		var step_x := vx[i] * dt
		var step_y := vy[i] * dt
		x += step_x; y += step_y
		if not on_glass(x, y):
			# The seal round the glass turns water running down into it down along the edge;
			# off the bottom (or blown off the top at speed) it goes.
			var slid := false
			if step_y < 0.0:
				# (Up to a cell of the coverage grid sideways: a leaning edge steps by cells.)
				for k: float in [0.0, 0.3, -0.3, 0.6, -0.6, 1.0, -1.0, 1.3, -1.3]:
					var off := k * mask_cell
					if on_glass(px[i] + off, y):
						x = px[i] + off
						step_x = off
						vx[i] = 0.0
						slid = true
						break
			if not slid:
				stats.ran_off += 1
				stats.ran_off_volume += r * r * r
				pr[i] = 0.0
				continue
		# Its track stays wet.
		var run := sqrt(step_x * step_x + step_y * step_y)
		# A drop the air is creeping along catches again within a few centimetres, standing
		# differently in the stream from then on (stick and slip); one running fast keeps going,
		# and so does water running down by its own weight.
		var pace := run / maxf(dt, 0.0001)
		if blown and moving[i] != 0 and pace < SNAG_BELOW and rng.randf() < run / SNAG_EVERY * (1.0 - pace / SNAG_BELOW):
			seed[i] = rng.randf()
			rest[i] = time + REST_LEAST + REST_SPREAD * rng.randf() * rng.randf()
			moving[i] = 0
			vx[i] = 0.0; vy[i] = 0.0
		var marks := int(run / WET_CELL) + 1
		for k in marks:
			var t := float(k + 1) / marks
			var wx := px[i] + (x - px[i]) * t
			var wy := py[i] + (y - py[i]) * t
			if wx >= 0.0 and wy >= 0.0 and wx < width and wy < height:
				_wet[int(wy / WET_CELL) * _ww + int(wx / WET_CELL)] = time
		px[i] = x; py[i] = y
		# Residue left behind: a splat for the film, now and then a tiny real drop (in the
		# air at speed the track is a film: droplets left in it are blown along with it).
		trail[i] += run
		var every := maxf(0.002, 1.6 * r)
		var passed := int(trail[i] / every) if r > R_MIN else 0
		if passed > 0:
			trail[i] -= passed * every
			_running += 1
			# The film draws TRAIL_MAX splats a step: of more water running than that, a share.
			if trails_out.size() < TRAIL_MAX * 4 and rng.randf() < _trail_share:
				trails_out.append_array([x, y, r * 0.55, minf(1.0, r / 0.002)])
			var left := r * 0.3
			var residue := clampf(1.0 - air.z / 20.0, 0.0, 1.0) * 0.12 * minf(passed, 3.0)
			if residue > 0.0 and left >= R_MIN and rng.randf() < residue and n < capacity:
				add_drop(x - step_x * 0.5, y - step_y * 0.5, left)
				r = pow(maxf(r * r * r - left * left * left, R_MIN * R_MIN * R_MIN), 1.0 / 3.0)
			else:
				r *= maxf(0.9, 1.0 - 0.005 * passed)
			pr[i] = r
		# Torn off by the air at speed.
		if air.z > 24.0 and r < 0.0012 and rng.randf() < dt * 0.6 * (air.z - 24.0) / 10.0:
			trails_out.append_array([x, y, r * 0.8, 0.6])
			pr[i] = 0.0; stats.flung += 1

## The blades push the water. A drop in the sector a blade swept this step is picked up and rides
## just ahead of the rubber, where it meets and merges with the next, so each blade drives a
## growing bank of beads; the film's water it gathers on the way (film_rate) joins the bank as
## beads too. Where the stroke turns, or the blade parks, the bank is left on the glass just
## beyond the end of the sweep, and its big beads run down from there. Water pushed past the
## glass's edge goes.
func _wipe() -> void:
	for w in wipers.size():
		var a0 := wiper_from[w]
		var a1 := wiper_to[w]
		var moved := a1 - a0
		var dir := signf(moved) if absf(moved) > 1e-5 else 0.0
		if dir != _last_dir[w]: _release(w)
		_last_dir[w] = dir
		if dir == 0.0: continue
		var wiper: Dictionary = wipers[w]
		var pivot: Vector2 = wiper.pivot
		var r0: float = wiper.r0
		var r1: float = wiper.r1
		var phi: float = wiper.get("phi", 0.0)
		var lo := minf(a0, a1)
		var span := absf(moved)
		for i in n:
			var r := pr[i]
			if r <= 0.0 or ride[i] >= 0: continue
			var dx := px[i] - pivot.x
			var dy := py[i] - pivot.y
			var dist := sqrt(dx * dx + dy * dy)
			if dist < r0 - r or dist > r1 + r: continue
			var bend := phi * clampf((r1 - dist) / maxf(r1 - r0, 0.01), 0.0, 1.0)
			var rel := wrapf(atan2(dy, dx) - bend - lo, -PI, PI)
			var pad := r / maxf(dist, 0.01) + 0.004
			if rel < -pad or rel > span + pad: continue
			# Beyond where this stroke began, the blade is moving away from the drop: water left at the
			# end of the stroke before (and whatever lies in the margin there) stays. With the drop's
			# width counted on that side too, a turning blade picked the margin's drops up and carried
			# them back across the glass (the user, 9 Dec 2026: "the water drops on the area outside the
			# wipers is moving towards centre and back out").
			if (dir > 0.0 and rel < 0.0) or (dir < 0.0 and rel > span): continue
			ride[i] = w
			moving[i] = 0
			vx[i] = 0.0; vy[i] = 0.0
			stats.wiped += 1
		_gather(w, a0, a1, dir)
		# The bank goes on just ahead of the rubber where the blade is now.
		for i in n:
			if ride[i] != w or pr[i] <= 0.0: continue
			ride_dir[i] = dir
			var dx := px[i] - pivot.x
			var dy := py[i] - pivot.y
			var along := clampf(sqrt(dx * dx + dy * dy), r0, r1)
			var bend := phi * clampf((r1 - along) / maxf(r1 - r0, 0.01), 0.0, 1.0)
			var a := a1 + bend + dir * ride_gap(pr[i], along)
			var x := pivot.x + cos(a) * along
			var y := pivot.y + sin(a) * along
			if not on_glass(x, y):
				# Pushed to the glass's edge: the seal stops it there, and the blade (reaching on
				# past the glass) leaves it. Water gathers along the edge and runs down it.
				var at := _edge_toward(px[i], py[i], x, y)
				if not on_glass(at.x, at.y):
					stats.pushed_off += 1
					stats.pushed_off_volume += pr[i] * pr[i] * pr[i]
					pr[i] = 0.0
					continue
				x = at.x; y = at.y
				ride[i] = -1
				stats.edged += 1
			px[i] = x; py[i] = y
		# What ran out past the tip stays beyond the outer edge of the sweep.
		var tip_bead := TIP_R * TIP_R * TIP_R
		while _tip_acc[w] >= tip_bead:
			_tip_acc[w] -= tip_bead
			var along := r1 + RUBBER + rng.randf() * 0.012
			var a := lerpf(a0, a1, rng.randf())
			var x := pivot.x + cos(a) * along
			var y := pivot.y + sin(a) * along
			if not on_glass(x, y):
				# The tip is past the glass: what runs off it stays at the edge.
				var at := _edge_toward(pivot.x + cos(a) * r0, pivot.y + sin(a) * r0, x, y)
				x = at.x; y = at.y
			if add_drop(x, y, TIP_R * rng.randf_range(0.8, 1.15)) < 0:
				stats.pushed_off += 1
				stats.pushed_off_volume += tip_bead

## The film's water a blade gathered this step, by stretch of rubber: the rain that fell on the
## glass it swept since it last passed there (up to FILM_HOLD), joining the bank as beads.
func _gather(w: int, a0: float, a1: float, dir: float) -> void:
	var wiper: Dictionary = wipers[w]
	var pivot: Vector2 = wiper.pivot
	var r0: float = wiper.r0
	var r1: float = wiper.r1
	var lo := minf(a0, a1)
	var hi := maxf(a0, a1)
	var last: PackedFloat32Array = _last_pass[w]
	var step_a := TAU / ANGLE_BINS
	var b0 := int(floor((lo + PI) / step_a))
	var b1 := int(floor((hi + PI) / step_a))
	var waited := 0.0
	for b in range(b0, b1 + 1):
		var k := posmod(b, ANGLE_BINS)
		waited += minf(time - last[k], FILM_HOLD)
		last[k] = time
	_last_pass[w] = last
	waited /= float(b1 - b0 + 1)
	var depth := film_rate() * waited
	if depth <= 0.0: return
	var acc: PackedFloat32Array = _film_acc[w]
	var bead := BEAD_R * BEAD_R * BEAD_R
	for k in FILM_BINS:
		var ra := lerpf(r0, r1, float(k) / FILM_BINS)
		var rb := lerpf(r0, r1, float(k + 1) / FILM_BINS)
		var mid := (ra + rb) * 0.5
		if not on_glass(pivot.x + cos(a1) * mid, pivot.y + sin(a1) * mid): continue
		acc[k] += depth * 0.5 * (rb * rb - ra * ra) * (hi - lo)
		while acc[k] >= bead:
			acc[k] -= bead
			var along := rng.randf_range(ra, rb)
			var i := add_drop(pivot.x + cos(a1) * along, pivot.y + sin(a1) * along, BEAD_R * rng.randf_range(0.85, 1.15))
			if i < 0:
				acc[k] = 0.0
				break
			ride[i] = w
			ride_dir[i] = dir
			stats.gathered += 1
	_film_acc[w] = acc

## The last point on the glass going from (x0, y0) (on it) towards (x1, y1), to a millimetre.
func _edge_toward(x0: float, y0: float, x1: float, y1: float) -> Vector2:
	if not on_glass(x0, y0): return Vector2(x0, y0)
	var t0 := 0.0
	var t1 := 1.0
	for k in 8:
		var t := (t0 + t1) * 0.5
		if on_glass(lerpf(x0, x1, t), lerpf(y0, y1, t)): t0 = t
		else: t1 = t
	return Vector2(lerpf(x0, x1, t0), lerpf(y0, y1, t0))

## A blade turned or stopped: its bank stays where it is, on the glass beyond the end of the
## stroke. Left alone, the rope of water along the rubber breaks up into drops a few centimetres
## apart (BANK_SPACING), big enough to run down where the beads it was pushed as would hang.
func _release(w: int) -> void:
	var wiper: Dictionary = wipers[w]
	var pivot: Vector2 = wiper.pivot
	var r0: float = wiper.r0
	# (Nothing regular about it: the stretches that gather into one drop are 2 to 9 cm long,
	# some beads stay as they were, and each is left a little to one side of the line.)
	var edges := PackedFloat32Array()
	var edge := r0 - rng.randf() * BANK_SPACING
	while edge < float(wiper.r1) + BANK_SPACING:
		edge += BANK_SPACING * rng.randf_range(0.4, 1.8)
		edges.append(edge)
	var keep := PackedInt32Array(); keep.resize(edges.size()); keep.fill(-1)
	for i in n:
		if ride[i] != w or pr[i] <= 0.0: continue
		ride[i] = -1
		moving[i] = 0
		vx[i] = 0.0; vy[i] = 0.0
		stats.deposited += 1
		var from := Vector2(px[i] - pivot.x, py[i] - pivot.y)
		var along := from.length()
		var out := from / maxf(along, 0.001)
		# (To the side the blade was going: it must not sweep them up again as it turns back.)
		var aside := rng.randf_range(0.003, 0.014) * _last_dir[w]
		var x := px[i] + out.x * rng.randf_range(-0.012, 0.012) - out.y * aside
		var y := py[i] + out.y * rng.randf_range(-0.012, 0.012) + out.x * aside
		if on_glass(x, y):
			px[i] = x; py[i] = y
		if rng.randf() < 0.3: continue
		var b := 0
		while b < edges.size() - 1 and along > edges[b]: b += 1
		if keep[b] < 0 or pow(pr[keep[b]], 3.0) + pow(pr[i], 3.0) > BANK_MAX * BANK_MAX * BANK_MAX: keep[b] = i
		else: _join(keep[b], i)
	_leave_bank(w)

## The rope of water a blade was pushing stays where the stroke turned: a line of heavy drops
## along the rubber's last place, just beyond it, more of it towards the blade's lower end (it
## drains that way). Heavy enough to run: the glass streams down from the end of every stroke,
## at both ends of the sweep. (The user, 11 December 2026: "the wiper clears the screen, but
## what happens to the water?" It ran out past the tip as small beads nobody saw.)
func _leave_bank(w: int) -> void:
	var volume := _bank[w]
	_bank[w] = 0.0
	if volume <= 0.0: return
	var wiper: Dictionary = wipers[w]
	var pivot: Vector2 = wiper.pivot
	var r0: float = wiper.r0
	var r1: float = wiper.r1
	var phi: float = wiper.get("phi", 0.0)
	var at := wiper_from[w]
	var dir := _last_dir[w]
	# Which end of the rubber is lower: the water has run that way.
	var low_tip := sin(at) < 0.0
	var tries := 0
	while volume > LEFT_LEAST * LEFT_LEAST * LEFT_LEAST and tries < 80:
		tries += 1
		var r := rng.randf_range(LEFT_SMALL, LEFT_BIG)
		if r * r * r > volume: r = pow(volume, 1.0 / 3.0)
		var t := pow(rng.randf(), 1.6)
		var along := lerpf(r0, r1, 1.0 - t if low_tip else t)
		var bend := phi * clampf((r1 - along) / maxf(r1 - r0, 0.01), 0.0, 1.0)
		var a := at + bend + dir * (ride_gap(r, along) + rng.randf_range(0.0, 0.012) / maxf(along, 0.05))
		var x := pivot.x + cos(a) * along
		var y := pivot.y + sin(a) * along
		if not on_glass(x, y):
			var edge := _edge_toward(pivot.x + cos(at) * along, pivot.y + sin(at) * along, x, y)
			x = edge.x; y = edge.y
		volume -= r * r * r
		if add_drop(x, y, r) < 0:
			stats.pushed_off += 1
			stats.pushed_off_volume += r * r * r
		else:
			stats.left += 1
			stats.left_volume += r * r * r

## The water riding on each blade now.
func _tally() -> void:
	carried.fill(0.0)
	for i in n:
		if ride[i] >= 0 and ride[i] < carried.size(): carried[ride[i]] += pr[i] * pr[i] * pr[i]

func _merge() -> void:
	_head.fill(-1)
	for i in n:
		if pr[i] <= 0.0: continue
		var cx := clampi(int(px[i] / CELL), 0, _gw - 1)
		var cy := clampi(int(py[i] / CELL), 0, _gh - 1)
		var c := cy * _gw + cx
		_next[i] = _head[c]
		_head[c] = i
	for i in n:
		var ri := pr[i]
		if ri <= 0.0: continue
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
						if dx * dx + dy * dy < reach * reach:
							_join(i, j)
					j = _next[j]

## Drop j runs into drop i: one drop of their volume at their centre of mass.
func _join(i: int, j: int) -> void:
	var vi := pr[i] * pr[i] * pr[i]
	var vj := pr[j] * pr[j] * pr[j]
	var total := vi + vj
	var wi := vi / total
	px[i] = px[i] * wi + px[j] * (1.0 - wi)
	py[i] = py[i] * wi + py[j] * (1.0 - wi)
	vx[i] = vx[i] * wi + vx[j] * (1.0 - wi)
	vy[i] = vy[i] * wi + vy[j] * (1.0 - wi)
	if moving[j] != 0: moving[i] = 1
	# (A raindrop falling into water already there does not splash it out: only a drop's own
	# landing makes a blotch. Passed on, a big running drop was drawn as a blotch five times
	# its size, tail and all.)
	if vj > vi: born[i] = born[j]
	# Water a blade is pushing stays on that blade (the bigger share decides between two).
	if ride[j] >= 0 and (ride[i] < 0 or vj > vi):
		ride[i] = ride[j]; ride_dir[i] = ride_dir[j]
	var r := pow(total, 1.0 / 3.0)
	if ride[i] >= 0 and r > RIDE_MAX:
		# The beads are as big as they get: the rest piles along the rubber as the blade's bank,
		# and what a full bank cannot hold runs out past the tip.
		var extra := total - RIDE_MAX * RIDE_MAX * RIDE_MAX
		var w: int = ride[i]
		if w < _bank.size():
			var full: float = BANK_FULL * (float(wipers[w].r1) - float(wipers[w].r0))
			var takes := minf(extra, maxf(0.0, full - _bank[w]))
			_bank[w] += takes
			extra -= takes
			if extra > 0.0:
				stats.spilled += extra
				_tip_acc[w] += extra
		r = RIDE_MAX
	pr[i] = r
	pr[j] = 0.0
	stats.merged += 1

func _compact() -> void:
	var k := 0
	for i in n:
		if pr[i] < R_MIN * 0.5: continue
		if k != i:
			px[k] = px[i]; py[k] = py[i]; pr[k] = pr[i]; vx[k] = vx[i]; vy[k] = vy[i]
			trail[k] = trail[i]; seed[k] = seed[i]; moving[k] = moving[i]
			ride[k] = ride[i]; ride_dir[k] = ride_dir[i]; born[k] = born[i]; rest[k] = rest[i]
		k += 1
	n = k

## Water on the glass now, m^3 (tests).
func volume() -> float:
	var v := 0.0
	for i in n: v += pr[i] * pr[i] * pr[i]
	return v * PI * 2.0 / 3.0

## Drops dry slowly when the rain has stopped (a few minutes for a bead).
func dry(dt: float) -> void:
	if rain > 0.02: return
	for i in n:
		pr[i] -= dt * 0.000006
	_compact()
