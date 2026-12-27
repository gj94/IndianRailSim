extends Node3D
## Brake-block sparks at the wheel treads of tread-braked stock, and the hot drops a
## pantograph arc throws (docs/night-effects.md). Presentation only: it reads a train's
## speed, brake handle and drawn pose and writes nothing the simulation reads.
##
## Which stock sparks: cast-iron blocks on the tread. ICF coaches (clasp brakes, a block
## each side of every wheel) and the older locomotives (WAP-4, WDM-3A/3D, WDP-4 family)
## when the train brake is applied. Not LHB coaches and their kin (disc brakes: Tejas,
## Humsafar, Garib Rath, Antyodaya, double-deckers, EOG and pantry cars, Amrit Bharat),
## not Vande Bharat or MEMU/EMU/DEMU units (disc brakes, regenerative braking), not the
## three-phase WAP-7, WAP-5, WAG-9 and WAG-12 (they brake regeneratively).
##
## One MultiMesh at the world origin; each instance is a burst of SPARKS_PER_BURST sparks
## from one block (game/shaders/brake_spark.gdshader works out each spark's own spray, life
## and flight from the burst's launch). The main thread writes a burst once, into a ring,
## when it is thrown (two RenderingServer calls); nothing is made or freed while it runs;
## hidden when nothing burns.
##
## Density: a wheel near the camera throws up to BURST_RATE bursts a second at full braking,
## so a heavy stop keeps a shower of a few dozen streaks at each wheel in view; further off
## the rate falls with distance (beyond NEAR), where a wheel is a few pixels and the shower
## reads as a flicker. Temporal anti-aliasing averages a spark over the frames it crosses:
## sparse thin streaks vanish under it (seen 7 Dec 2026), a dense shower survives.
const POOL := 640
const SPARKS_PER_BURST := 8
const SparkShader := preload("res://game/shaders/brake_spark.gdshader")
const TREAD_BRAKED_LOCOMOTIVES := ["ir_wap4", "ir_wdm3a", "ir_wdm3d", "ir_wdp4", "ir_wdp4b", "ir_wdp4d"]
## The outer edge of the wheel tread, where the sparks come out from under the block (broad
## gauge 1,676 mm between rail centres).
const TREAD_X := .86
## Bursts a second from one wheel near the camera at full braking.
const BURST_RATE := 12.0
## Wheels nearer than this throw at the full rate; further off, NEAR / distance of it.
const NEAR := 35.0
## Bursts thrown in one frame at most (all trains).
const MAX_BURSTS := 24
## Night brightness of a spark (HDR, the shader dims it by day); the bloom threshold is 2.6.
const BRIGHTNESS := 8.0

var multimesh: MultiMesh
var node: MultiMeshInstance3D
var material: ShaderMaterial
## Seconds of railway time (paused: stands still; fast-forward: runs as fast).
var now := 0.0
## Particles thrown since start (checks, the log).
var thrown := 0
var _frame_bursts := 0
## Cosine of the angle off the camera's axis that is still in view, with a margin (set by
## game/train_effects.gd from the camera's field of view).
var view_cos := .5
var _next := 0
var _alive_until := -1.0
var _blank := PackedFloat32Array()
var _rng := RandomNumberGenerator.new()

func _ready() -> void:
	name = "BrakeSparks"
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = burst_mesh()
	multimesh.instance_count = POOL
	_blank.resize(POOL * 16)
	preload("res://game/instance_buffer.gd").blank(multimesh, _blank)
	material = ShaderMaterial.new()
	material.shader = SparkShader
	node = MultiMeshInstance3D.new()
	node.name = "Sparks"
	node.multimesh = multimesh
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	# The instances hold flight data, not poses: the box is the whole map near the camera.
	node.custom_aabb = AABB(Vector3(-1e5, -1e4, -1e5), Vector3(2e5, 2e4, 2e5))
	node.top_level = true
	node.visible = false
	add_child(node)
	_rng.randomize()

## SPARKS_PER_BURST quads in one mesh: corners in x and y (-.5..5), the spark's number in z
## (the shader places each one).
static func burst_mesh() -> ArrayMesh:
	var vertices := PackedVector3Array(); var uvs := PackedVector2Array(); var indices := PackedInt32Array()
	for k in SPARKS_PER_BURST:
		var base := vertices.size()
		for corner in [Vector2(-.5, .5), Vector2(.5, .5), Vector2(.5, -.5), Vector2(-.5, -.5)]:
			vertices.append(Vector3(corner.x, corner.y, float(k)))
			uvs.append(Vector2(corner.x + .5, .5 - corner.y))
		indices.append_array([base, base + 1, base + 2, base, base + 2, base + 3])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices; arrays[Mesh.ARRAY_TEX_UV] = uvs; arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

## Whether a vehicle's brake blocks bear on the wheel tread (the ones that spark).
static func tread_braked(model: String) -> bool:
	return model.begins_with("icf_") or model in TREAD_BRAKED_LOCOMOTIVES

## How hard the blocks work, 0..1: the brake handle (or the emergency brake) and the speed.
## The AI brings a train into a station at about .45 of the handle (0.38 m/s2) and seldom
## goes past .7 (tools/find_night_effects.gd --step): that ordinary stop gives a fair
## shower at speed (.5), harder braking a heavy one, the emergency brake the most. The
## blocks work harder the faster the wheel turns: two thirds as many at 30 km/h as at 80;
## they thin out below about 15 km/h and are gone at a walking pace.
static func intensity(brake: float, speed: float) -> float:
	return smoothstep(.2, .7, brake) * smoothstep(1.0, 5.0, speed) * lerpf(.6, 1.0, smoothstep(5.0, 20.0, speed))

## How hard a train's brake works: what has really built up on a train driven by hand
## (game/cab_brake.gd); else the emergency brake, or how far the handle is in the brake half.
static func demand(t: Train) -> float:
	return preload("res://game/cab_brake.gd").effort(t)

## Moves the clock on; hides the batch when nothing burns.
func advance(dt: float) -> void:
	now += dt
	_frame_bursts = 0
	if node.visible and now > _alive_until:
		node.visible = false
		node.position = Vector3.ZERO
		# A long-running clock loses precision as a 32-bit float in the instance data:
		# start again from zero while nothing burns (and clear the old particles first).
		if now > 3000.0:
			multimesh.buffer = _blank
			now = 0.0; _alive_until = -1.0
	if node.visible: material.set_shader_parameter("now", now)

## The map's coordinate origin moved by `shift` (main.gd rebases near the camera):
## particles in flight stay where they are on the ground.
func shift_origin(shift: Vector3) -> void:
	if node.visible: node.position -= shift

## A burst of sparks: thrown from `at` (scene coordinates) with `velocity` on average and
## `spray` m/s either way about it, landing `drop` below, slowed by the air with time
## constant `tau`, burning about `life` seconds. `copper`: drops off a pantograph arc
## (paler, greener) rather than iron off a brake block. Two RenderingServer calls.
func throw(at: Vector3, velocity: Vector3, spray: float, drop: float, tau: float, gravity: float, life: float, brightness: float, width: float, exposure: float, copper: bool = false) -> void:
	var i := _next
	_next = (_next + 1) % POOL
	multimesh.set_instance_transform(i, Transform3D(Basis(velocity, Vector3(drop, tau, gravity), Vector3(exposure, width, spray)), at - node.position))
	multimesh.set_instance_custom_data(i, Color(now, life, _rng.randf(), -brightness if copper else brightness))
	_alive_until = maxf(_alive_until, now + life * 1.2 + .08)
	if not node.visible:
		node.visible = true
		material.set_shader_parameter("now", now)
	thrown += 1

## Sparks from one train this frame: its tread-braked cars near the camera, `dt` seconds
## of railway time. `rig` (game/train_effects.gd) lists them; `size` 1 full, .5 low.
func emit(rig, eye: Vector3, forward: Vector3, reach: float, dt: float, size: float, boost: float = 0.0) -> void:
	var view = rig.view
	var t: Train = view.train
	var k := maxf(intensity(demand(t), t.speed), boost)
	rig.near_count = 0
	if k <= 0.0 or rig.spark_cars.is_empty(): return
	for n in rig.spark_cars.size():
		var car: Node3D = view.cars[rig.spark_cars[n]]
		var to: Vector3 = car.global_position - eye
		var d2 := to.length_squared()
		# Near enough to see, and not well behind the camera.
		if d2 > reach * reach or to.dot(forward) < -30.0: continue
		# Off to the side of the view (behind the camera's shoulder) a car throws a few.
		var seen: float = 1.0 if to.dot(forward) > sqrt(d2) * view_cos else .15
		rig.near[rig.near_count] = n
		rig.near_count += 1
		# Some cars' blocks bear harder than others (wear, adjustment): they spark more.
		var lod := minf(1.0, NEAR / maxf(sqrt(d2), 1.0)) * seen
		var expected: float = k * BURST_RATE * 8.0 * lod * size * float(rig.spark_bias[n]) * dt
		var bursts := int(expected)
		if _rng.randf() < expected - bursts: bursts += 1
		for b in bursts:
			if _frame_bursts >= MAX_BURSTS: return
			_frame_bursts += 1
			_burst(rig, n, k)

func _burst(rig, n: int, k: float) -> void:
	var view = rig.view
	var c: int = rig.spark_cars[n]
	var car: Node3D = view.cars[c]
	var axles: PackedVector3Array = rig.axles[n]
	var radius: float = rig.radius[n]
	var pose: Transform3D = car.global_transform
	var travel: Vector3 = (-pose.basis.z * float(view._direction(c))).normalized()
	var right: Vector3 = pose.basis.x.normalized()
	var up: Vector3 = pose.basis.y.normalized()
	var speed: float = view.train.speed
	var centre: Vector3 = pose * axles[_rng.randi() % axles.size()]
	var side := -1.0 if _rng.randf() < .5 else 1.0
	# The block ahead of the wheel (its tread runs down past it: sparks down onto the rail)
	# or behind it (running up: sparks up into the bogie).
	var ahead := _rng.randf() < .6
	var block: Vector3 = centre + right * (side * TREAD_X) + travel * ((1.0 if ahead else -1.0) * radius * .97)
	throw(block, launch(travel, up, right * side, speed, ahead), speed * .25, (block - pose.origin).dot(up) + .02, .09, 1.0,
		.26, BRIGHTNESS * lerpf(.6, 1.0, k), .015, .035)

## A burst's mean velocity as it leaves the block (world): the wheel's way and speed, plus
## the tread's own speed past the block (down ahead of the wheel, up behind it), and a
## little outwards. `outward`: the side of the train the wheel is on. The shader adds each
## spark's own spray about it (spark_velocity).
static func launch(travel: Vector3, up: Vector3, outward: Vector3, speed: float, ahead: bool) -> Vector3:
	return travel * speed * .9 + up * (-speed * .45 if ahead else speed * .35) + outward * speed * .3

## One spark's velocity in a burst (the shader's): the mean plus `spray` times `r`, a random
## vector in the unit cube.
static func spark_velocity(mean: Vector3, spray: float, r: Vector3) -> Vector3:
	return mean + r * spray

## Where a particle is `t` seconds after it was thrown: the shader's own flight
## (game/shaders/brake_spark.gdshader), for checks. On the ground it glances off with a
## third of its speed along it (the shader also kicks it aside a little).
static func flight(p0: Vector3, v0: Vector3, tau: float, gravity: float, drop: float, t: float) -> Vector3:
	var ground := p0.y - drop
	var p := _fly(p0, v0, tau, gravity, t)
	if p.y >= ground: return p
	var tc := t
	for i in 5:
		var above := _fly(p0, v0, tau, gravity, tc).y - ground
		var vy := _speed_at(v0, tau, gravity, tc).y
		tc = clampf(tc - above / minf(vy, -.01), 0.0, t)
	var at := _fly(p0, v0, tau, gravity, tc)
	at.y = ground
	var v := _speed_at(v0, tau, gravity, tc)
	var slide := Vector3(v.x, 0.0, v.z) * .35
	var tb := tau * .6
	return at + slide * tb * (1.0 - exp(-(t - tc) / tb))

static func _fly(p0: Vector3, v0: Vector3, tau: float, gravity: float, t: float) -> Vector3:
	var vt := Vector3(0.0, -9.81 * gravity * tau, 0.0)
	return p0 + vt * t + (v0 - vt) * tau * (1.0 - exp(-t / tau))

static func _speed_at(v0: Vector3, tau: float, gravity: float, t: float) -> Vector3:
	var vt := Vector3(0.0, -9.81 * gravity * tau, 0.0)
	return vt + (v0 - vt) * exp(-t / tau)
