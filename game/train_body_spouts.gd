extends RefCounted
## The water a coach's rain gutter carries off its roof, poured at the corner spouts
## (presentation only; the train water lab). An ICF coach (game/train_body_profiles.gd `gutter`,
## `spouts`) has a gutter along each cantrail over the windows; the roof's rain runs into it and
## leaves at a spout at each end of it, so a downpour pours from the four corners of the roof as
## real streams while the side below the gutter gets only the rain that falls on it.
##
## Each spout's flow is the rain on the part of the roof it drains (the gutter fills and empties
## over some seconds). It leaves the spout as an unbroken neck, longer the more water there is,
## that breaks into a string of drops of uneven sizes at uneven moments; each drop falls under
## gravity from where the neck broke and splashes on the ballast. At speed the air takes the
## water back and tears it to spray (game/shaders/train_body_fall.gdshader). The drops are drawn
## by the same shader as the water leaving the body's lower edge, in the same layout
## (game/train_body_water.gd fill_falls). Nothing here knows about meshes.
##
## Also the other places water leaves such a coach (each from the profile, on both sides):
##  - `hoods`: over each open window (the shape's holes) the window head throws the water running
##    down from above off a few centimetres clear of the opening, to fall on the sill;
##  - the gutter's lip in a cloudburst (rain above OVERFLOW_FROM): it brims over at a few low
##    points along its length, uneven, and a few drops elsewhere: never a curtain.
## The roof's ends (23 December 2026): a braking or starting train tips the water standing on its
## roofs (game/train_wetness.gd): it pours off the end it is thrown at, in streams from several
## places across it, and the corner spouts of that end run full for as long.
const Pack := preload("res://game/train_body_pack.gd")
const GRAVITY := 9.81
## A downpour (rain 1), millimetres an hour on level ground.
const DOWNPOUR_MM_H := 60.0
## Water in flight per spout, and splashes for them all.
const RING := 240
const SPLASHES := 96
const SPLASH_LIFE := 0.22
## The share of the roof's water that brims over the gutter in a cloudburst instead
## (game/train_body_drops.gd sends it down the side).
const SPILL := 0.15
## A spout's stream carries air and is seen whole: drawn wider than its water and whiter than
## the drops leaving the lower edge (game/shaders/train_body_fall.gdshader stream_*).
## (Clear before bright, the user's supervisor, 8 December 2026: "clear grey with a few bright
## edges; you see the coach through it".) At speed the fall shader tears it to spray a metre or
## two back along the corner.
const DRAWN_WIDTH := 1.6
const DRAWN_LIGHT := 0.05
const DRAWN_EDGE := 0.8
const DRAWN_GLOW := 0.08

## Where the spouts pour, in the vehicle's frame (both sides).
var mouths: Array[Vector3] = []
## Roof drained by each spout, m^2.
var area := 18.0
var ground := -0.19
var rain := 0.0
## The air along the vehicle, m/s (+z): no splashes under a coach running through the rain.
var air_along := 0.0
var time := 0.0
var rng := RandomNumberGenerator.new()
## Per spout: its flow (m^3/s, following the rain as the gutter fills), when the next drop breaks off.
var flow := PackedFloat32Array()
var next_at := PackedFloat32Array()
## Drops in flight (a ring per spout): where they broke off (below the mouth, and off its line),
## when, their size and speed then, a seed.
var drop_at := PackedFloat32Array()
var drop_h := PackedFloat32Array()
var drop_v := PackedFloat32Array()
var drop_r := PackedFloat32Array()
var drop_dx := PackedFloat32Array()
var drop_dz := PackedFloat32Array()
var drop_seed := PackedFloat32Array()
var _next := PackedInt32Array()
var splash_pos := PackedVector3Array()
var splash_at := PackedFloat32Array()
var splash_r := PackedFloat32Array()
var splash_seed := PackedFloat32Array()
var _splash_next := 0
## What is thrown at the +z end and at the -z end now, 0..1 (the owner sets them).
var pour_plus := 0.0
var pour_minus := 0.0
## The first of the roof's end mouths (those before it are the corner spouts).
var first_end := 0
const END_PLACES: Array[float] = [0.52, 0.78, 0.93]
var stats := {poured = 0, landed = 0, dripped = 0}
const OVERFLOW_FROM := 0.85
## Drips in flight from the other sources (a ring): where they let go, how far they fall, when,
## their size, a seed.
const DRIPS := 480
var drip_pos := PackedVector3Array()
var drip_left := PackedFloat32Array()
var drip_at := PackedFloat32Array()
var drip_r := PackedFloat32Array()
var drip_seed := PackedFloat32Array()
var _drip_next := 0
## Sources: [x, y, z0, z1, fall (m), kind (1 a window head, 2 the gutter), weight].
var sources := []
var _due := PackedFloat32Array()

## shape: a measured shape with `spouts` ([[x, y, z], ...] on the +x side; the other side mirrors).
func _init(shape: Dictionary, seed_value: int = 3) -> void:
	rng.seed = seed_value
	for s: Array in shape.get("spouts", []):
		for side: float in [1.0, -1.0]:
			mouths.append(Vector3(float(s[0]) * side, float(s[1]), float(s[2])))
	ground = float(shape.get("ground", -0.19))
	# Half the roof's length (each spout drains one end of one side) by its half-width round the curve.
	if mouths.size() > 0:
		var half := absf(mouths[0].z)
		area = half * absf(mouths[0].x) * 1.08
	first_end = mouths.size()
	for e: Array in shape.get("roof_ends", []):
		# (Uneven across the end, and not the same at both.)
		for place: float in END_PLACES:
			for side: float in [1.0, -1.0]:
				var x := (place + rng.randf_range(-0.06, 0.04)) * float(e[0])
				mouths.append(Vector3(x * side, float(e[1]) - 0.10 * place * place, float(e[2])))
	for a in [flow, next_at]: a.resize(mouths.size()); a.fill(0.0)
	for a in [drop_at, drop_h, drop_v, drop_r, drop_dx, drop_dz, drop_seed]: a.resize(mouths.size() * RING)
	drop_at.fill(-100.0)
	_next.resize(mouths.size()); _next.fill(0)
	splash_pos.resize(SPLASHES)
	for a in [splash_at, splash_r, splash_seed]: a.resize(SPLASHES)
	splash_at.fill(-100.0)
	drip_pos.resize(DRIPS)
	for a in [drip_left, drip_at, drip_r, drip_seed]: a.resize(DRIPS)
	drip_at.fill(-100.0)
	for side: float in [1.0, -1.0]:
		if shape.get("hoods", false):
			for h: Array in shape.get("holes", []):
				if float(h[2]) < 1.5: continue
				if float(h[4]) != 0.0 and signf(float(h[4])) != side: continue
				sources.append([1.662 * side, float(h[3]) + 0.01, float(h[0]) + 0.04, float(h[1]) - 0.04, float(h[3]) - float(h[2]), 1, 1.0])
		if shape.has("gutter"):
			# The gutter sags here and there: most of what brims over leaves at a few low points.
			var g: Dictionary = shape.gutter
			var z0 := -absf(float(shape.get("spouts", [[0, 0, 10.0]])[0][2]))
			for k in 7:
				var z := rng.randf_range(z0 + 0.5, -z0 - 0.5)
				sources.append([(float(g.x) + 0.01) * side, float(g.y), z - 0.03, z + 0.03, float(g.y) - ground, 2, rng.randf_range(0.5, 1.6)])
			sources.append([(float(g.x) + 0.01) * side, float(g.y), z0, -z0, float(g.y) - ground, 2, 1.2])
	_due.resize(sources.size()); _due.fill(0.0)

func capacity() -> int:
	return mouths.size() * (RING + 1) + SPLASHES + DRIPS

## Drops a second from a source in this rain.
func drip_rate(source: Array) -> float:
	var r15 := pow(maxf(rain, 0.0), 1.5)
	match int(source[5]):
		1: return 8.0 * r15 * float(source[6]) if rain > 0.1 else 0.0
	return 35.0 * smoothstep(OVERFLOW_FROM, 1.0, rain) * float(source[6])

## The flow at a spout in this rain once the gutter has filled, m^3/s.
func steady_flow() -> float:
	if rain <= 0.0: return 0.0
	var mm_h := DOWNPOUR_MM_H * pow(rain, 1.5)
	return area * mm_h / 3.6e6 * (1.0 - SPILL * smoothstep(0.85, 1.0, rain))

## The flow against a downpour's, 0..1.
func share(p: int) -> float:
	return clampf(flow[p] / (area * DOWNPOUR_MM_H / 3.6e6), 0.0, 1.2)

## The unbroken neck under a spout, metres (0: it only drips).
func neck_of(p: int) -> float:
	var q := share(p)
	if q < 0.01: return 0.0
	return 0.08 + 0.55 * pow(q, 0.7)

## The stream's radius at the mouth, metres.
func stream_radius(p: int) -> float:
	return 0.0025 + 0.0055 * sqrt(share(p))

func flight(h: float, v: float, mouth_y: float) -> float:
	return (-v + sqrt(v * v + 2.0 * GRAVITY * maxf(mouth_y - h - ground, 0.0))) / GRAVITY

func step(dt: float) -> void:
	time += dt
	var target := steady_flow()
	var fill := 1.0 - exp(-dt / (4.0 if target > 0.0 else 9.0))
	for p in mouths.size():
		var thrown := pour_plus if mouths[p].z > 0.0 else pour_minus
		if p < first_end:
			flow[p] += (target * (1.0 + 0.8 * thrown) - flow[p]) * (maxf(fill, 1.0 - exp(-dt / 0.5)) if thrown > 0.02 else fill)
		else:
			# (Each stream comes and goes in its own time.)
			var most := thrown * (0.35 + 0.5 * absf(sin(float(p) * 2.7))) * area * DOWNPOUR_MM_H / 3.6e6
			flow[p] += (most - flow[p]) * (1.0 - exp(-dt / (0.25 if most > flow[p] else 0.8)))
		if flow[p] < 1e-7 or (p >= first_end and share(p) < 0.004):
			flow[p] = 0.0
			continue
		var q := share(p)
		var neck := neck_of(p)
		# Drops breaking off the neck's foot: many in a downpour, a slow drip in a drizzle (the
		# drawn drops stand for the stream; each is drawn as large as the water it carries).
		# (A broken string, never an even dotted line: now and then a longer gap, as the neck's
		# foot pinches off a clump and then a run of smaller drops.)
		var rate := 5.0 + 90.0 * q
		# In fast air the stream is torn up at once: more, smaller drops.
		var torn := smoothstep(4.0, 20.0, absf(air_along))
		rate *= 1.0 + 1.5 * torn
		while next_at[p] <= time:
			next_at[p] += (rng.randf_range(2.0, 4.0) if rng.randf() < 0.22 else rng.randf_range(0.25, 1.0)) / rate
			if next_at[p] < time - 0.2: next_at[p] = time
			var k := p * RING + _next[p]
			_next[p] = (_next[p] + 1) % RING
			# Where it breaks off: never at quite the same point; the foot of the neck wanders.
			var h := neck * rng.randf_range(0.7, 1.12)
			var exit := 0.35 + 0.5 * q
			drop_at[k] = time - rng.randf() * dt
			drop_h[k] = h
			drop_v[k] = sqrt(exit * exit + 2.0 * GRAVITY * h)
			drop_r[k] = (0.0018 + (0.0015 + 0.0035 * q) * pow(rng.randf(), 1.5)) * (1.0 - 0.35 * torn)
			# (Straight down the line of the spout: a stream does not weave.)
			var spread := 0.001 + 0.002 * q
			drop_dx[k] = rng.randf_range(-spread, spread) + signf(mouths[p].x) * 0.004 * q
			drop_dz[k] = rng.randf_range(-spread, spread)
			drop_seed[k] = rng.randf()
			stats.poured += 1
	for i in sources.size():
		var src: Array = sources[i]
		_due[i] += drip_rate(src) * dt * rng.randf_range(0.4, 1.6)
		while _due[i] >= 1.0:
			_due[i] -= 1.0
			var k := _drip_next
			_drip_next = (_drip_next + 1) % DRIPS
			drip_pos[k] = Vector3(float(src[0]), float(src[1]), rng.randf_range(float(src[2]), float(src[3])))
			drip_left[k] = float(src[4])
			drip_at[k] = time - rng.randf() * dt
			# (Drops that hang from an edge before they let go: pendant-sized, 2-4 mm across the radius.)
			drip_r[k] = rng.randf_range(0.0022, 0.0034 if int(src[5]) == 1 else 0.0040)
			drip_seed[k] = rng.randf()
			stats.dripped += 1
	for k in DRIPS:
		if drip_at[k] < -50.0: continue
		if time - drip_at[k] < sqrt(2.0 * drip_left[k] / GRAVITY): continue
		# (A window head's drops land on the sill: no splash drawn there.)
		if absf(air_along) <= 6.0 and absf(drip_pos[k].y - drip_left[k] - ground) < 0.01:
			splash_pos[_splash_next] = Vector3(drip_pos[k].x, ground, drip_pos[k].z)
			splash_at[_splash_next] = time
			splash_r[_splash_next] = drip_r[k]
			splash_seed[_splash_next] = drip_seed[k]
			_splash_next = (_splash_next + 1) % SPLASHES
		drip_at[k] = -100.0
	# Landing: a splash on the ballast (none under a running coach: it is spray by then).
	for k in drop_at.size():
		if drop_at[k] < -50.0: continue
		var p := k / RING
		if time - drop_at[k] < flight(drop_h[k], drop_v[k], mouths[p].y): continue
		if absf(air_along) <= 6.0:
			splash_pos[_splash_next] = Vector3(mouths[p].x + drop_dx[k], ground, mouths[p].z + drop_dz[k])
			splash_at[_splash_next] = time
			splash_r[_splash_next] = drop_r[k]
			splash_seed[_splash_next] = drop_seed[k]
			_splash_next = (_splash_next + 1) % SPLASHES
			stats.landed += 1
		drop_at[k] = -100.0

func falling() -> int:
	var count := 0
	for k in drop_at.size(): count += int(drop_at[k] > -50.0)
	return count

func clear() -> void:
	flow.fill(0.0)
	drop_at.fill(-100.0)
	drip_at.fill(-100.0)
	splash_at.fill(-100.0)

## MultiMesh layout as game/train_body_water.gd fill_falls (the same shader draws both): the
## transform's origin is where the water let go; colour = age at the step (s), speed then (m/s),
## radius (m), the fall left to the ground (m); custom = kind (0 a drop, 1 a neck, 2 a splash),
## seed, the neck's length (m), 0. Returns how many.
func fill(out: PackedFloat32Array) -> int:
	var count := 0
	var limit := out.size() / 20
	for k in drop_at.size():
		if drop_at[k] < -50.0 or count >= limit: continue
		var m: Vector3 = mouths[k / RING]
		var o := Vector3(m.x + drop_dx[k], m.y - drop_h[k], m.z + drop_dz[k])
		_entry(out, count, o, time - drop_at[k], drop_v[k], drop_r[k], o.y - ground, 0.0, drop_seed[k], 0.0)
		count += 1
	for k in DRIPS:
		if drip_at[k] < -50.0 or count >= limit: continue
		_entry(out, count, drip_pos[k], time - drip_at[k], 0.0, drip_r[k], drip_left[k], 0.0, drip_seed[k], 0.0)
		count += 1
	for p in mouths.size():
		var neck := neck_of(p)
		if neck <= 0.0 or count >= limit: continue
		_entry(out, count, mouths[p], 0.0, 0.0, stream_radius(p), mouths[p].y - ground, 1.0, float(p) * 0.37 + 0.11, neck)
		count += 1
	for k in SPLASHES:
		var age := time - splash_at[k]
		if age > SPLASH_LIFE or count >= limit: continue
		_entry(out, count, splash_pos[k], age, 0.0, splash_r[k], 0.0, 2.0, splash_seed[k], 0.0)
		count += 1
	return count

static func _entry(out: PackedFloat32Array, index: int, o: Vector3, age: float, v0: float, r: float, left: float, kind: float, s: float, neck: float) -> void:
	var b := index * 20
	out[b] = 1.0; out[b + 1] = 0.0; out[b + 2] = 0.0; out[b + 3] = o.x
	out[b + 4] = 0.0; out[b + 5] = 1.0; out[b + 6] = 0.0; out[b + 7] = o.y
	out[b + 8] = 0.0; out[b + 9] = 0.0; out[b + 10] = 1.0; out[b + 11] = o.z
	out[b + 12] = age; out[b + 13] = v0; out[b + 14] = r; out[b + 15] = left
	# (Its local position packed in: game/train_body_pack.gd.)
	out[b + 16] = Pack.fall_custom_x(kind, o.x); out[b + 17] = Pack.fall_custom_y(o.y, s); out[b + 18] = neck; out[b + 19] = o.z
