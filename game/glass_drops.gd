extends RefCounted
## Raindrops on a windscreen: a small particle simulation in the glass frame (presentation only).
##
## Metres and seconds; x across the glass as the driver sees it, y up the glass. Each drop has
## a radius and a velocity. Rain lands at a rate set by the rain, the speed and the wind; a
## drop stays pinned to the glass (contact-line adhesion, proportional to its radius) until the
## pull on it beats that: gravity along the glass (with its volume, r^3) at a stand, the air
## pushed up and out over the cab front at speed (drag on its face, r^2, weaker for small drops
## sitting low in the boundary layer). Moving drops leave a trail of tiny residue, meander
## over the dirt on the glass, merge with what they meet and grow, run off the edges; at high
## speed small drops are torn off. Wiper blades clear what they sweep and dump the water they
## carry at the ends of each stroke. game/windshield_view.gd runs a step on a worker thread and
## draws the drops (game/shaders/glass_drop.gdshader); docs/windshield-rain.md explains the model.

## Adhesion per metre of contact radius (the unit of force here).
const K_PIN := 1.0
## Gravity on a drop of radius r: K_G r^3. Chosen so a drop of 1.8 mm radius just slides on
## vertical glass (beads of ~1-2 mm hang, bigger ones run).
const K_G := K_PIN / (0.0018 * 0.0018)
## Air drag on a drop: K_D r^2 U^2 (U the air speed at the glass, m/s).
const K_D := 10.0
## Sliding speed per unit of net force over r^2, metres a second.
const K_V := 1.5e-4
const MAX_SPEED := 1.6
## Static adhesion is this much stronger than sliding friction (contact-angle hysteresis).
const KINETIC := 0.6
## Smallest drop drawn.
const R_MIN := 0.00025
## Merge-grid cell, metres.
const CELL := 0.010
## Drops are drawn this much larger than they are: at a driver's distance a real 2 mm bead
## covers two or three pixels of the screen, yet the eye, focused on the line ahead, sees each
## as a soft blob. They merge when the drawn drops touch, so none overlap.
const VISUAL := 2.4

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
var moving := PackedByteArray()

## Outputs of the last step: trail splats (x, y, radius, strength), the water each wiper
## carries, and counters for tests.
var trails_out := PackedFloat32Array()
var carried := PackedFloat32Array()
var stats := {spawned = 0, merged = 0, wiped = 0, flung = 0, ran_off = 0, deposited = 0}
var rng := RandomNumberGenerator.new()
var time := 0.0

var _head := PackedInt32Array()
var _next := PackedInt32Array()
var _gw := 0
var _gh := 0
var _last_dir := PackedFloat32Array()

func _init(w: float = 2.4, h: float = 0.9, cap: int = 1500, seed_value: int = 1) -> void:
	width = w; height = h; capacity = cap
	rng.seed = seed_value
	for a in [px, py, pr, vx, vy, trail, seed]: a.resize(cap)
	moving.resize(cap)
	_gw = maxi(1, ceili(width / CELL)); _gh = maxi(1, ceili(height / CELL))
	_head.resize(_gw * _gh)
	_next.resize(cap)

func set_wipers(list: Array) -> void:
	wipers = list
	carried.resize(list.size()); carried.fill(0.0)
	_last_dir.resize(list.size()); _last_dir.fill(0.0)
	wiper_from.resize(list.size()); wiper_to.resize(list.size())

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

## Drops landing per square metre per second.
func impact_rate() -> float:
	if rain <= 0.0: return 0.0
	# Light rain stays light; a monsoon downpour beads a screen again within a wipe or two.
	var fall := 900.0 * pow(rain, 1.6) * (0.15 + 0.85 * sin(maxf(rake, 0.0)))
	var driven := rain * maxf(0.0, speed + headwind) * 12.0 + rain * absf(crosswind) * 8.0
	return fall + driven

func area() -> float:
	if mask.is_empty(): return width * height
	var covered := 0
	for v in mask: covered += v
	return covered * mask_cell * mask_cell

func add_drop(x: float, y: float, r: float) -> int:
	if n >= capacity or not on_glass(x, y): return -1
	px[n] = x; py[n] = y; pr[n] = r; vx[n] = 0.0; vy[n] = 0.0
	trail[n] = 0.0; seed[n] = rng.randf(); moving[n] = 0
	n += 1
	return n - 1

func step(dt: float) -> void:
	time += dt
	trails_out.resize(0)
	_spawn(dt)
	_move(dt)
	_wipe()
	_merge()
	_compact()

func _spawn(dt: float) -> void:
	var rate := impact_rate() * area()
	if rate <= 0.0: return
	# A full glass takes fewer new drops: the rest only wets the film (windshield_view).
	var room := 1.0 - float(n) / capacity
	var expected := rate * dt * room * room
	var count := int(expected)
	if rng.randf() < expected - count: count += 1
	var travel := clampf(maxf(0.0, speed + headwind) / 30.0, 0.0, 1.0)
	var r_max := (0.0012 + 0.0012 * rain) * (1.0 - 0.45 * travel)
	for i in count:
		var r := 0.0004 + (r_max - 0.0004) * pow(rng.randf(), 1.5)
		if add_drop(rng.randf() * width, rng.randf() * height, r) >= 0: stats.spawned += 1

func _move(dt: float) -> void:
	var g_along := cos(rake)
	var relax := 1.0 - exp(-dt * 12.0)
	for i in n:
		var r := pr[i]
		if r <= 0.0: continue
		var x := px[i]
		var y := py[i]
		var air := air_at(x, y)
		var fx := 0.0
		var fy := -K_G * r * r * r * g_along
		if air.z > 0.0:
			# Small drops sit low in the slow air of the boundary layer.
			var shelter := minf(1.0, pow(r / 0.0015, 0.35))
			var u := air.z * shelter
			var drag := K_D * r * r * u * u
			fx += air.x / air.z * drag
			fy += air.y / air.z * drag
		var f := sqrt(fx * fx + fy * fy)
		var pin := K_PIN * r * dirt(x, y)
		var hold := pin * KINETIC if moving[i] != 0 else pin
		var tx := 0.0
		var ty := 0.0
		if f > hold:
			moving[i] = 1
			var s := minf(MAX_SPEED, K_V * (f - pin * KINETIC) / (r * r))
			# Meander: running water picks its way over the dirt, more so when it is slow.
			var wobble := (dirt(x * 1.7 + 0.3, y * 1.7) - 1.0) * 2.2 * (1.0 - minf(1.0, s / 0.6))
			var c := cos(wobble)
			var sn := sin(wobble)
			var dx := fx / f
			var dy := fy / f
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
			pr[i] = 0.0; stats.ran_off += 1
			continue
		px[i] = x; py[i] = y
		# Residue left behind: a splat for the film, now and then a tiny real drop.
		trail[i] += sqrt(step_x * step_x + step_y * step_y)
		var every := maxf(0.002, 1.6 * r)
		while trail[i] >= every and pr[i] > R_MIN:
			trail[i] -= every
			trails_out.append_array([x, y, r * 0.55, minf(1.0, r / 0.002)])
			var left := r * 0.3
			if left >= R_MIN and rng.randf() < 0.12 and n < capacity:
				add_drop(x - step_x * 0.5, y - step_y * 0.5, left)
				r = pow(maxf(r * r * r - left * left * left, R_MIN * R_MIN * R_MIN), 1.0 / 3.0)
			else:
				r *= 0.995
			pr[i] = r
		# Torn off by the air at speed.
		if air.z > 24.0 and r < 0.0012 and rng.randf() < dt * 0.6 * (air.z - 24.0) / 10.0:
			trails_out.append_array([x, y, r * 0.8, 0.6])
			pr[i] = 0.0; stats.flung += 1

## Drops in the sector each blade swept this step go; the water rides on the blade and is
## left at the end of the stroke, just outside the swept arc.
func _wipe() -> void:
	for w in wipers.size():
		var a0 := wiper_from[w]
		var a1 := wiper_to[w]
		var moved := a1 - a0
		var wiper: Dictionary = wipers[w]
		var pivot: Vector2 = wiper.pivot
		var r0: float = wiper.r0
		var r1: float = wiper.r1
		var phi: float = wiper.get("phi", 0.0)
		if absf(moved) > 1e-5:
			var lo := minf(a0, a1)
			var span := absf(moved)
			for i in n:
				var r := pr[i]
				if r <= 0.0: continue
				var dx := px[i] - pivot.x
				var dy := py[i] - pivot.y
				var dist := sqrt(dx * dx + dy * dy)
				if dist < r0 - r or dist > r1 + r: continue
				var bend := phi * clampf((r1 - dist) / maxf(r1 - r0, 0.01), 0.0, 1.0)
				var rel := wrapf(atan2(dy, dx) - bend - lo, -PI, PI)
				var pad := r / maxf(dist, 0.01) + 0.004
				if rel < -pad or rel > span + pad: continue
				carried[w] += r * r * r
				pr[i] = 0.0
				stats.wiped += 1
		# Stroke ends (direction reversed, or parked): leave what the blade carried just
		# beyond where it turned, in the way it was going.
		var dir := signf(moved)
		if carried[w] > 0.0 and _last_dir[w] != 0.0 and dir != _last_dir[w]:
			_deposit(w, a0 if dir != 0.0 else a1, _last_dir[w])
		if dir != 0.0: _last_dir[w] = dir

func _deposit(w: int, angle: float, motion: float) -> void:
	var wiper: Dictionary = wipers[w]
	var pivot: Vector2 = wiper.pivot
	var r0: float = wiper.r0
	var r1: float = wiper.r1
	var phi: float = wiper.get("phi", 0.0)
	# Most of it runs down or is flung off; a line of drops stays along the blade's edge.
	var volume := carried[w] * 0.45
	carried[w] = 0.0
	var count := clampi(int(volume / pow(0.0016, 3.0)), 1, 14)
	var each := pow(volume / count, 1.0 / 3.0)
	for k in count:
		var along := lerpf(r0, r1, (k + rng.randf()) / count)
		var off := (0.010 + rng.randf() * 0.006) / maxf(along, 0.05)
		var a := angle + motion * off + phi * clampf((r1 - along) / maxf(r1 - r0, 0.01), 0.0, 1.0)
		var x := pivot.x + cos(a) * along
		var y := pivot.y + sin(a) * along
		if add_drop(x, y, clampf(each * lerpf(0.7, 1.3, rng.randf()), R_MIN, 0.0035)) >= 0: stats.deposited += 1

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
	pr[i] = pow(total, 1.0 / 3.0)
	pr[j] = 0.0
	stats.merged += 1

func _compact() -> void:
	var k := 0
	for i in n:
		if pr[i] < R_MIN * 0.5: continue
		if k != i:
			px[k] = px[i]; py[k] = py[i]; pr[k] = pr[i]; vx[k] = vx[i]; vy[k] = vy[i]
			trail[k] = trail[i]; seed[k] = seed[i]; moving[k] = moving[i]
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
