extends Node3D
## Pantograph arcing (docs/night-effects.md): brief blue-white arcs and flashes where a
## raised pantograph's collector loses and regains the contact wire. Presentation only: it
## reads the trains' drawn poses, speed and handle, the track's points and the overhead
## layout, and writes nothing the simulation reads.
##
## Where: over points, where the wires of the two roads meet over the switch and the
## pantograph runs from one onto the other (game/geographic_ohe_layout.gd hangs them
## that way: "All diverging/converging wires meet exactly over the shared rail node");
## at the overlap between two tension lengths, where it hands over from the wire that
## rises to its anchor to the one coming down from the next; and now and then anywhere
## at speed (a hard spot, a kink, a wet wire: more in the monsoon). The overhead layout
## has no section insulators or neutral sections, so none arc there.
##
## How cheap: a spatial index of those places, built on a worker thread when the game
## starts; each frame, for each raised pantograph near the camera, one look in a 32 m
## cell for a place passed since the last frame. An arc is two instances of one MultiMesh
## (game/shaders/pantograph_arc.gdshader works out its flicker and how it draws out
## along the wire), a few hot drops into the spark batch, and at night, for the brightest
## arc near the camera only, one short-lived OmniLight3D without a shadow.
##
## For sound (the audio side may listen): the `arc_struck` signal and `arc_events`, the
## last few arcs as {position (map coordinates, coordinate origin added), strength 0..1,
## burn seconds, kind ("points", "overlap", "running"), train id, msec (Time.get_ticks_msec)}.
const PoolJob := preload("res://game/pool_job.gd")
signal arc_struck(position: Vector3, strength: float, burn: float, kind: String, train: String)
const ArcShader := preload("res://game/shaders/pantograph_arc.gdshader")
const POOL := 48
const CELL := 32.0
## Sideways from the spot the pantograph centre may pass (a neighbouring track is 4.3 m or more away).
const ACROSS := 1.6
const POINTS := 0
const OVERLAP := 1
const KINDS := ["points", "overlap", "running"]
## Mean distance between arcs on plain wire at speed, metres (dry, coasting).
const RUNNING_EVERY := 900.0
## The night lamp of an arc (no shadow; one at a time).
const LIGHT_ENERGY := 5.0
const LIGHT_RANGE := 22.0
const LIGHT_REACH := 450.0
const EVENTS_KEPT := 16

var multimesh: MultiMesh
var node: MultiMeshInstance3D
var material: ShaderMaterial
var light: OmniLight3D
## Set by game/train_effects.gd: the batch the hot drops go into.
var sparks
var now := 0.0
## Places, by 32 m cell (Vector2i): PackedVector3Array of (x, kind, z) in map coordinates.
var spots := {}
var spot_count := [0, 0]
var spots_ready := false
var arcs_struck := 0
var arc_events: Array = []
## Whether a short-lived lamp may light the brightest arc (the "full" level, at night).
var light_allowed := true
var _task := -1
var _cells := {}
var _next := 0
var _alive_until := -1.0
var _light_t0 := 0.0
var _light_burn := 0.0
var _light_strength := 0.0
var _light_seed := 0.0
var _light_at := Vector3.ZERO
var _light_velocity := Vector3.ZERO
var _rng := RandomNumberGenerator.new()
var _no_spots := PackedVector3Array()

func _ready() -> void:
	name = "PantographArcs"
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	var quad := QuadMesh.new(); quad.size = Vector2(1, 1)
	multimesh.mesh = quad
	multimesh.instance_count = POOL
	var blank := PackedFloat32Array(); blank.resize(POOL * 16)
	preload("res://game/instance_buffer.gd").blank(multimesh, blank)
	material = ShaderMaterial.new()
	material.shader = ArcShader
	node = MultiMeshInstance3D.new()
	node.name = "Arcs"
	node.multimesh = multimesh
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	node.custom_aabb = AABB(Vector3(-1e5, -1e4, -1e5), Vector3(2e5, 2e4, 2e5))
	node.top_level = true
	node.visible = false
	add_child(node)
	light = OmniLight3D.new()
	light.name = "ArcLight"
	light.light_color = Color(.70, .80, 1.0)
	light.omni_range = LIGHT_RANGE
	light.omni_attenuation = 1.2
	light.shadow_enabled = false
	light.light_specular = .6
	light.light_volumetric_fog_energy = .6
	light.light_bake_mode = Light3D.BAKE_DISABLED
	light.top_level = true
	light.visible = false
	add_child(light)
	_rng.randomize()

func _exit_tree() -> void:
	if _task >= 0:
		PoolJob.wait_for_task_completion(_task)
		_task = -1

## Starts indexing the places where wires meet and hand over, on a worker thread. The
## graph's points and the overhead layout are only read.
func index_spots(graph: TrackGraph, ohe) -> void:
	if _task >= 0 or spots_ready: return
	_task = PoolJob.add_task(_index.bind(graph, ohe), false, "Pantograph arc places")

func _index(graph: TrackGraph, ohe) -> void:
	var cells := {}
	var counts := [0, 0]
	for id: String in graph.switches:
		_add(cells, graph.node_relative(id, Vector3.ZERO), POINTS)
		counts[0] += 1
	if ohe != null:
		for k: int in ohe.overlaps:
			if int(ohe.overlaps[k]) != k or k + 2 >= ohe.rows.size(): continue
			# Mid-way along the overlap's middle span the two wires cross at the same height:
			# the pantograph hands over from one to the other there.
			var chain: float = (ohe.rows[k + 1] + ohe.rows[k + 2]) * .5
			for eid: String in ohe._edges_between(chain - .01, chain + .01):
				_add(cells, ohe.at_chainage(eid, chain, Vector3.ZERO), OVERLAP)
				counts[1] += 1
	_cells = cells
	spot_count = counts

## Called on the main thread once the worker is done (TrainEffects polls it).
func poll_index() -> void:
	if _task < 0 or not PoolJob.is_task_completed(_task): return
	PoolJob.wait_for_task_completion(_task)
	_task = -1
	spots = _cells
	_cells = {}
	spots_ready = true

## A place goes into every cell within ACROSS of it, so one look at a cell finds it.
static func _add(cells: Dictionary, p: Vector3, kind: int) -> void:
	var seen := []
	for dx in [-ACROSS, ACROSS]:
		for dz in [-ACROSS, ACROSS]:
			var cell := Vector2i(floori((p.x + dx) / CELL), floori((p.z + dz) / CELL))
			if cell in seen: continue
			seen.append(cell)
			if not cells.has(cell): cells[cell] = PackedVector3Array()
			var list: PackedVector3Array = cells[cell]
			list.append(Vector3(p.x, float(kind), p.z))
			cells[cell] = list

## The kind of place a pantograph passed going from `a` to `b` (map coordinates), or -1.
func passed(a: Vector3, b: Vector3) -> int:
	var found := _passed_in(Vector2i(floori(b.x / CELL), floori(b.z / CELL)), a, b)
	if found < 0:
		var first := Vector2i(floori(a.x / CELL), floori(a.z / CELL))
		if first != Vector2i(floori(b.x / CELL), floori(b.z / CELL)): found = _passed_in(first, a, b)
	return found

func _passed_in(cell: Vector2i, a: Vector3, b: Vector3) -> int:
	var list: PackedVector3Array = spots.get(cell, _no_spots)
	if list.is_empty(): return -1
	var sx := b.x - a.x
	var sz := b.z - a.z
	var l2 := sx * sx + sz * sz
	if l2 < 1e-8: return -1
	for s in list:
		var px := s.x - a.x
		var pz := s.z - a.z
		var u := (px * sx + pz * sz) / l2
		# Passed this frame: the place lies along the step (not at its very start, so a
		# place exactly on a frame's end is counted once) and close beside its line.
		if u <= 0.0 or u > 1.0: continue
		var cross := absf(px * sz - pz * sx) / sqrt(l2)
		if cross < ACROSS: return int(s.y)
	return -1

## How likely the collector arcs as it passes a place: more at speed and when the
## locomotive draws or returns current (`current` 0..1), more on a wet wire.
static func chance(kind: int, speed: float, current: float, wet: float) -> float:
	var base := .35 + .5 * smoothstep(2.0, 20.0, speed)
	if kind == OVERLAP: base *= .55
	return clampf(base * (.6 + .4 * current) * (1.0 + .3 * wet), 0.0, .95)

## Moves the clock on and the lamp of the brightest arc; hides the batch when nothing burns.
func advance(dt: float) -> void:
	now += dt
	if node.visible and now > _alive_until:
		node.visible = false
		node.position = Vector3.ZERO
		if now > 3000.0:
			var blank := PackedFloat32Array(); blank.resize(POOL * 16)
			multimesh.buffer = blank
			now = 0.0; _alive_until = -1.0
	if node.visible: material.set_shader_parameter("now", now)
	if light.visible:
		var t := now - _light_t0
		if t > _light_burn or not light_allowed:
			light.visible = false
		elif t >= 0.0:
			light.position = _light_at + _light_velocity * t
			light.light_energy = LIGHT_ENERGY * _light_strength * envelope(t, _light_burn) * flicker(t, _light_seed)

func shift_origin(shift: Vector3) -> void:
	if node.visible: node.position -= shift
	if light.visible: _light_at -= shift

## The arc's brightness over its life (as the shader has it): a bright first strike that gutters out.
static func envelope(t: float, burn: float) -> float:
	if t < 0.0 or t > burn: return 0.0
	var k := t / burn
	return (1.0 + 2.0 * exp(-t / .012)) * (1.0 - k * k * k)

## Strikes and gutters every few milliseconds (the shader's own pattern, near enough).
static func flicker(t: float, seed: float) -> float:
	var n := floorf(t * 160.0) + seed * 917.0
	var h := sin(n * 12.9898) * 43758.5453
	return lerpf(.25, 1.0, h - floorf(h))

## How long an arc burns: it draws out along the wire as the pantograph runs on, until it
## is too long to hold (longer for a stronger arc), or a moment at a crawl.
static func burn_time(strength: float, speed: float) -> float:
	return clampf((.15 + .6 * strength) / maxf(speed, .6), .04, .30)

## An arc at `at` (scene coordinates, on the contact wire) of a pantograph moving with
## `velocity`. `eye`: the camera, for the night lamp. Returns its burn time.
func strike(at: Vector3, velocity: Vector3, strength: float, kind: int, eye: Vector3, night: float, drops: float, train_id: String, origin: Vector3) -> float:
	var speed := velocity.length()
	var burn := burn_time(strength, speed)
	var seed := _rng.randf()
	_pair(at, velocity, burn, strength, seed, 0.0)
	# Often it re-strikes a few hundredths of a second later, weaker.
	if _rng.randf() < .35: _pair(at + velocity * .06, velocity, burn * .7, strength * .6, _rng.randf(), _rng.randf_range(.04, .12))
	# Hot drops off the contact strip and the wire, thrown back and down.
	if sparks != null and drops > 0.0:
		# Bursts of eight (game/brake_sparks.gd): one for a weak arc, two for a strong one.
		for i in (2 if strength * drops > .6 else 1):
			sparks.throw(at, velocity * .75 + Vector3(0.0, .5, 0.0), 1.6, 1.3, .35, 1.0, .6, 12.0, .014, .03, true)
	# The night lamp: the brightest arc near the camera has it.
	if light_allowed and night > .3 and at.distance_to(eye) < LIGHT_REACH and (not light.visible or strength >= _light_strength * envelope(now - _light_t0, _light_burn) / 3.0):
		_light_t0 = now; _light_burn = burn; _light_strength = strength * smoothstep(.3, .8, night); _light_seed = seed
		_light_at = at + Vector3.UP * .4; _light_velocity = velocity
		light.position = _light_at
		light.light_energy = LIGHT_ENERGY * _light_strength * 3.0
		light.visible = true
	arcs_struck += 1
	var event := {position = at + origin, strength = strength, burn = burn, kind = KINDS[kind], train = train_id, msec = Time.get_ticks_msec()}
	arc_events.append(event)
	if arc_events.size() > EVENTS_KEPT: arc_events.pop_front()
	arc_struck.emit(event.position, strength, burn, event.kind, train_id)
	return burn

func _pair(at: Vector3, velocity: Vector3, burn: float, strength: float, seed: float, delay: float) -> void:
	var size := lerpf(1.0, 2.4, strength)
	for kind in 2:
		var i := _next
		_next = (_next + 1) % POOL
		multimesh.set_instance_transform(i, Transform3D(Basis(velocity, Vector3(burn, size, float(kind)), Vector3.ZERO), at - node.position))
		multimesh.set_instance_custom_data(i, Color(now + delay, strength * (1.0 if kind == 0 else .8), seed, 0.0))
	_alive_until = maxf(_alive_until, now + delay + burn)
	if not node.visible:
		node.visible = true
		material.set_shader_parameter("now", now)

## Arcs from one train's raised pantographs this frame. `rig` (game/train_effects.gd)
## remembers where each was last frame (map coordinates).
func watch(rig, origin: Vector3, eye: Vector3, night: float, wet: float, drops: float, force_every: float = 0.0) -> void:
	var view = rig.view
	var t: Train = view.train
	if rig.revision != view.panto_revision:
		rig.revision = view.panto_revision
		rig.reset_pantographs()
	var speed: float = t.speed
	var current: float = .35 + .65 * absf(t.controller)
	var slot := 0
	for c in view.panto_contacts.size():
		var contacts: PackedVector3Array = view.panto_contacts[c]
		if contacts.is_empty(): continue
		var car: Node3D = view.cars[c]
		var pose: Transform3D = car.global_transform
		for j in contacts.size():
			if slot >= rig.prev.size(): return
			var here: Vector3 = pose * contacts[j]
			var on_map: Vector3 = here + origin
			var before: Vector3 = rig.prev[slot]
			var known: bool = rig.prev_ok[slot]
			rig.prev[slot] = on_map
			rig.prev_ok[slot] = true
			slot += 1
			if not known or speed < .3: continue
			var step: float = before.distance_to(on_map)
			# A jump (a new place, the view rebuilt) is no step along the wire.
			if step > 25.0: continue
			var kind := -1
			if spots_ready:
				kind = passed(before, on_map)
				if kind >= 0 and _rng.randf() > chance(kind, speed, current, wet): kind = -1
			if kind < 0:
				rig.running_due -= step
				if force_every > 0.0 and rig.running_due > force_every: rig.running_due = force_every
				if rig.running_due <= 0.0:
					rig.running_due = -log(maxf(_rng.randf(), 1e-4)) * RUNNING_EVERY / ((1.0 + 3.0 * wet) * current)
					if force_every > 0.0: rig.running_due = force_every
					if speed > 6.0 or force_every > 0.0: kind = 2
			if kind < 0: continue
			# The way the pantograph moved since the last frame, at the train's speed.
			var velocity: Vector3 = (on_map - before) / step * speed if step > 1e-4 else Vector3.ZERO
			var strength: float
			match kind:
				POINTS: strength = _rng.randf_range(.5, 1.0)
				OVERLAP: strength = _rng.randf_range(.3, .7)
				_: strength = _rng.randf_range(.15, .55) if _rng.randf() < .8 else _rng.randf_range(.5, .9)
			strength *= lerpf(.7, 1.0, current)
			# Somewhere across the collector's contact strip, under the staggered wire.
			var at: Vector3 = here + pose.basis.x.normalized() * _rng.randf_range(-.2, .2)
			strike(at, velocity, strength, kind, eye, night, drops, t.id, origin)
