extends RefCounted
## The rain strip along a unit's cantrail (game/train_body_units.gd `strip`): what it does with
## the roof's water (presentation only; drawn by game/train_body_water.gd with the falling-water
## shader, game/shaders/train_body_fall.gdshader). Metres and seconds, the model's frame.
##
## The strip takes the roof's water to where it is shed: its ends at the car ends, and the ends of
## the drip mouldings over the doors (`spouts`, [[z, share], ...]); there it falls as strings of
## drops, a few in steady rain and a broken string in a downpour (never one unbroken rod). In a
## cloudburst (rain above BRIM) it brims over as well, here and there along the car and never
## evenly: single drops and short strings from the strip's edge. At speed the air takes it back
## along the side (the shader) and nothing lands in a splash.

## Rain over which the strip brims over along its length.
const BRIM := 0.85
const Pack := preload("res://game/train_body_pack.gd")
## Water in flight and splashes at once.
const FALLS := 360
const SPLASHES := 80
const GRAVITY := 9.81
const SPLASH_LIFE := 0.22
## Drawn a little wider and lighter than the drops leaving the lower edge (the fall shader's
## stream_width, stream_light; as a spout's): from 5 m they read as water.
const DRAWN_WIDTH := 1.35
const DRAWN_LIGHT := 0.22

## Where the strip's edge is: height over the rail, half-width; the ground under it.
var height := 3.23
var out := 1.65
var ground := -0.19
var rain := 0.0
var air_along := 0.0
var time := 0.0
var rng := RandomNumberGenerator.new()
## Shedding points: z, share of the roof's water (spouts) or a weight (brimming), when next.
var point_z := PackedFloat32Array()
var point_share := PackedFloat32Array()
var point_brim := PackedByteArray()
var point_next := PackedFloat32Array()
## In flight (a ring): z, when it let go, radius, seed. Splashes likewise.
var fall_z := PackedFloat32Array()
var fall_at := PackedFloat32Array()
var fall_r := PackedFloat32Array()
var fall_seed := PackedFloat32Array()
var _fall_next := 0
var splash_z := PackedFloat32Array()
var splash_at := PackedFloat32Array()
var splash_r := PackedFloat32Array()
var splash_seed := PackedFloat32Array()
var _splash_next := 0
var stats := {spouted = 0, brimmed = 0}

## entry: the model's `strip` ({height, out, spouts}); z0, z1: the length of the strip.
func _init(entry: Dictionary, z0: float, z1: float, ground_y: float, seed_value: int = 3) -> void:
	rng.seed = seed_value
	height = float(entry.height)
	out = float(entry.out)
	ground = ground_y
	for s: Array in entry.spouts:
		point_z.append(float(s[0])); point_share.append(float(s[1])); point_brim.append(0)
	# Where it brims over: points 0.3 to 1.5 m apart, each its own weight (a strip is never
	# level, and dirt dams it here and there).
	var z := z0 + rng.randf() * 0.5
	while z < z1:
		point_z.append(z); point_share.append(pow(rng.randf(), 2.0)); point_brim.append(1)
		z += rng.randf_range(0.3, 1.5)
	point_next.resize(point_z.size()); point_next.fill(0.0)
	for a in [fall_z, fall_at, fall_r, fall_seed]: a.resize(FALLS)
	fall_at.fill(-100.0)
	for a in [splash_z, splash_at, splash_r, splash_seed]: a.resize(SPLASHES)
	splash_at.fill(-100.0)

func fall() -> float:
	return height - ground

func flight() -> float:
	return sqrt(2.0 * fall() / GRAVITY)

## How many drops a second a point sheds now.
func rate(p: int) -> float:
	if rain <= 0.0: return 0.0
	if point_brim[p] == 0:
		# A spout: the strip's share of the roof's water, from steady rain up.
		return point_share[p] * 55.0 * pow(smoothstep(0.15, 1.0, rain), 1.5)
	return point_share[p] * 18.0 * clampf((rain - BRIM) / (1.0 - BRIM), 0.0, 1.0)

func step(dt: float) -> void:
	time += dt
	for p in point_z.size():
		var r := rate(p)
		if r <= 0.01: continue
		while point_next[p] <= time:
			# Strings of drops: a few hundredths of a second apart in a run, then a pause.
			var gap := rng.randf_range(0.015, 0.06) if rng.randf() < clampf(r / 30.0, 0.0, 0.85) else rng.randf_range(0.5, 1.5) / r
			point_next[p] = maxf(point_next[p], time - dt) + gap
			fall_z[_fall_next] = point_z[p] + rng.randf_range(-0.01, 0.01)
			fall_at[_fall_next] = point_next[p] - gap
			fall_r[_fall_next] = rng.randf_range(0.0020, 0.0038)
			fall_seed[_fall_next] = rng.randf()
			_fall_next = (_fall_next + 1) % FALLS
			if point_brim[p] == 0: stats.spouted += 1
			else: stats.brimmed += 1
	var t := flight()
	for k in FALLS:
		if fall_at[k] < -50.0 or time - fall_at[k] < t: continue
		if absf(air_along) < 6.0:
			splash_z[_splash_next] = fall_z[k]; splash_at[_splash_next] = time
			splash_r[_splash_next] = fall_r[k]; splash_seed[_splash_next] = fall_seed[k]
			_splash_next = (_splash_next + 1) % SPLASHES
		fall_at[k] = -100.0

func clear() -> void:
	fall_at.fill(-100.0); splash_at.fill(-100.0); point_next.fill(0.0)

## The falling-water shader's layout (game/train_body_water.gd fill_falls), in the model's
## frame on the +x side (the far side is the same, mirrored). Returns how many.
func fill(out_buffer: PackedFloat32Array) -> int:
	var count := 0
	var limit := out_buffer.size() / 20
	var t := flight()
	for k in FALLS:
		var age := time - fall_at[k]
		if fall_at[k] < -50.0 or age > t or count >= limit: continue
		_entry(out_buffer, count, Vector3(out + 0.006, height, fall_z[k]), age, fall_r[k], fall(), 0.0, fall_seed[k])
		count += 1
	for k in SPLASHES:
		var age := time - splash_at[k]
		if age > SPLASH_LIFE or count >= limit: continue
		_entry(out_buffer, count, Vector3(out + 0.006, ground, splash_z[k]), age, splash_r[k], 0.0, 2.0, splash_seed[k])
		count += 1
	return count

static func _entry(b: PackedFloat32Array, index: int, o: Vector3, age: float, r: float, left: float, kind: float, s: float) -> void:
	var i := index * 20
	b[i] = 1.0; b[i + 1] = 0.0; b[i + 2] = 0.0; b[i + 3] = o.x
	b[i + 4] = 0.0; b[i + 5] = 1.0; b[i + 6] = 0.0; b[i + 7] = o.y
	b[i + 8] = 0.0; b[i + 9] = 0.0; b[i + 10] = 1.0; b[i + 11] = o.z
	b[i + 12] = age; b[i + 13] = 0.0; b[i + 14] = r; b[i + 15] = left
	# (Its local position packed in: game/train_body_pack.gd.)
	b[i + 16] = Pack.fall_custom_x(kind, o.x); b[i + 17] = Pack.fall_custom_y(o.y, s); b[i + 18] = 0.0; b[i + 19] = o.z
