extends Node3D
## The water a train throws up (docs/wet-weather.md "A train goes past in the rain"), for the trains
## near the camera: those passing a platform, and your own from head out. Presentation only.
##
## Two MultiMeshes; everything moves in their vertex shaders from the moments things happened, so
## the main thread only writes an instance when a train reaches a new place:
## - PLUME (game/shaders/weather_spray_plume.gdshader): slots, one every SPACING metres of track,
##   left on the ground by the nose as it goes by (where, which way, when, on a platform's side or
##   not) and closed by the tail. In a slot: the water pushed off the bed at the nose, the mist that
##   rolls between the train and the platform's wall, thickens towards the tail and spills over the
##   coping, and what hangs behind the last coach for ten to twenty seconds, spreads on the wind and
##   settles. A slot belongs to the place, not the train: turn away and back and it is still there.
## - DROPS (weather_spray_drops.gdshader): the same slots again, the drops you can pick out in it.
## - WHEELS (weather_spray_wheels.gdshader): at each bogie near the eye, the water off its wheels:
##   low, dense, fast, trailing a few metres.
## How much: speed squared x the water there is (rain first, then what stands in the bed).
## - SHED (weather_shed.gdshader): on a bridge, a slot of its own for what the train shakes off the
##   deck: it falls to the river or the ground for as long as the train is on it and some seconds more.
## A slot on a level crossing throws the road's film low and wide, and wets the road beside it.
## Where the crossings and bridges are: game/structure_field.gd, as the sound has them.
## This node also steps the shared field (game/weather_passing.gd) and throws the wash the floors keep.
## Lit by the scene's lamps, headlights and the sky. Under TAA the near spray carries a mark
## (game/weather_rain_taa.gd), or it would smear into a grey veil.
const PoolJob := preload("res://game/pool_job.gd")
const WeatherState := preload("res://game/weather_state.gd")
const WeatherGround := preload("res://game/weather_ground.gd")
const Passing := preload("res://game/weather_passing.gd")
const SLOTS := 420
const SPACING := 1.25
## How far ahead of the eye slots are laid beside a train whose nose is further off.
const AHEAD := 88.0
## Slots laid or closed for a train in one frame at most (a train met whole takes a few frames).
const A_FRAME := 14
const REACH := 95.0          # metres from the eye: slots are laid within this
const BOGIES := 48
const BOGIE_REACH := 75.0
const LINGER := 22.0         # seconds after the tail a slot is over
const NEVER := 1.0e9
const Field := preload("res://game/structure_field.gd")
const SHEDS := 200
const SHED_QUADS := 10
## What a slot stands on or against, a side (weather_spray_common.gdshaderinc sp_is).
enum {BED, WALL, ROAD, STEEL, CONCRETE}
const CODE := {Field.GIRDER: STEEL, Field.TRUSS: STEEL, Field.CONCRETE: CONCRETE, Field.PANELS: ROAD}
var rain
var plume: MultiMesh
var drops: MultiMesh
var wheels: MultiMesh
var plume_node: MultiMeshInstance3D
var drops_node: MultiMeshInstance3D
var wheels_node: MultiMeshInstance3D
var plume_material: ShaderMaterial
var drops_material: ShaderMaterial
var wheels_material: ShaderMaterial
var shed: MultiMesh
var shed_node: MultiMeshInstance3D
var shed_material: ShaderMaterial
var structures                # game/structure_field.gd
var _sheds: Array = []        # as _slots: [slot it goes with, transform (map), custom, colour]
var _shed := 0
var _last_shed := -1.0e9
var _slot := 0
## Slot -> [train id, metres it has been laid at (the train's way), time laid, tail time, transform
## (map), custom, colour].
var _slots: Array = []
## Train id -> {way, laid, open: [slots the tail has not reached], number, at}
var _laying := {}
var _origin := Vector3.INF
var _last_tail := -1.0e9
var _warm := 4
var _faces := {}             # edge id -> [[from, to, side], ...]
var _faces_of
var _faces_task := -1
var _numbers := [null, null, null]
## Main-thread cost of the last frame (us), for --weather-ab.
var cost_us := 0
var worst_us := 0
var _sort_from := Vector3.ZERO
var _stats := OS.has_environment("TRAIN_GAME_PASSING_LOG")
var _log_at := 0.0

func _ready() -> void:
	top_level = true
	Passing.prepare()
	plume_material = ShaderMaterial.new()
	plume_material.shader = preload("res://game/shaders/weather_spray_plume.gdshader")
	drops_material = ShaderMaterial.new()
	drops_material.shader = preload("res://game/shaders/weather_spray_drops.gdshader")
	wheels_material = ShaderMaterial.new()
	wheels_material.shader = preload("res://game/shaders/weather_spray_wheels.gdshader")
	shed_material = ShaderMaterial.new()
	shed_material.shader = preload("res://game/shaders/weather_shed.gdshader")
	var noise: Texture2D = preload("res://assets/weather/spray_noise.res")
	for m in [plume_material, drops_material, wheels_material, shed_material]: m.set_shader_parameter("noise_map", noise)
	for m in [plume_material, drops_material, wheels_material, shed_material]: m.set_shader_parameter("drops_map", preload("res://assets/weather/spray_drops.res"))
	plume = _multimesh(_mesh(PLUME_QUADS), SLOTS); drops = _multimesh(_mesh(DROP_QUADS), SLOTS); wheels = _multimesh(_mesh(WHEEL_QUADS), BOGIES)
	plume_node = _node("SprayPlume", plume, plume_material)
	drops_node = _node("SprayDrops", drops, drops_material)
	wheels_node = _node("SprayWheels", wheels, wheels_material)
	shed = _multimesh(_mesh(SHED_QUADS), SHEDS)
	shed_node = _node("BridgeShed", shed, shed_material)
	for i in SLOTS: _slots.append(null)
	for i in SHEDS: _sheds.append(null)

## Quads a slot: 0-1 mist beside the train, 2-4 the wake, 5-6 the bow; drops: 0-1 off the wheels, 2-3
## higher throws, 4-5 the bow.
const PLUME_QUADS := 7
const DROP_QUADS := 6
const WHEEL_QUADS := 20
static func _mesh(quads: int) -> ArrayMesh:
	var verts := PackedVector3Array(); var uv := PackedVector2Array(); var uv2 := PackedVector2Array(); var index := PackedInt32Array()
	for q in quads:
		var base := verts.size()
		for c: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			verts.append(Vector3(c.x, c.y, q) * .01); uv.append(c); uv2.append(Vector2(q, 0))
		index.append_array([base, base + 1, base + 2, base, base + 2, base + 3])
	var arrays := []; arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts; arrays[Mesh.ARRAY_TEX_UV] = uv; arrays[Mesh.ARRAY_TEX_UV2] = uv2; arrays[Mesh.ARRAY_INDEX] = index
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

func _multimesh(mesh: Mesh, count: int) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true; mm.use_custom_data = true
	mm.mesh = mesh; mm.instance_count = count
	for i in count:
		mm.set_instance_transform(i, Transform3D(Basis(), Vector3(0, -1e4, 0)))
		mm.set_instance_custom_data(i, Color(0, 0, 0, 0)); mm.set_instance_color(i, Color(0, 0, 0, 0))
	return mm

func _node(title: String, mm: MultiMesh, material: ShaderMaterial) -> MultiMeshInstance3D:
	var node := MultiMeshInstance3D.new()
	node.name = title; node.multimesh = mm; node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	node.custom_aabb = AABB(Vector3(-1e5, -1e4, -1e5), Vector3(2e5, 2e4, 2e5))
	add_child(node)
	return node

func _exit_tree() -> void:
	if _faces_task >= 0: PoolJob.wait_for_task_completion(_faces_task); _faces_task = -1

func _process(delta: float) -> void:
	var began := Time.get_ticks_usec()
	_frame(delta)
	cost_us = Time.get_ticks_usec() - began
	worst_us = maxi(worst_us, cost_us)
	if _stats and Passing.clock - _log_at > 2.0:
		_log_at = Passing.clock
		print("PASSING cost %d us worst %d, trains %s, hot %s, water %.2f" % [cost_us, worst_us, Passing.trains.map(func(t): return "%s %.0f m/s nose %.0f tail %.0f k %.2f bend %.4f" % [t.id, t.speed, t.nose_s, t.tail_s, t.strength, t.bend]), _hot.values(), Passing.water])
		worst_us = 0

func _frame(delta: float) -> void:
	var t0 := Time.get_ticks_usec()
	var game = rain.game if rain != null else null
	var cam := get_viewport().get_camera_3d()
	if game == null or cam == null: return
	if game.get(&"paused") == true: delta = 0.0
	var wv = game.get(&"wv")
	var origin: Vector3 = wv.coordinate_origin if wv != null and wv.get(&"coordinate_origin") != null else Vector3.ZERO
	var world = game.get(&"world")
	if _faces_of != world and _faces_task < 0 and world != null:
		_faces_of = world
		_faces_task = PoolJob.add_task(_find_faces.bind(world), false, "platform walls for the spray")
		var geo = wv.get(&"geo") if wv != null else null
		structures = Field.of(world, geo.bridges) if geo != null else null
	if _faces_task >= 0 and PoolJob.is_task_completed(_faces_task):
		PoolJob.wait_for_task_completion(_faces_task); _faces_task = -1
	var shown: bool = rain.parts.spray and not Passing.off
	var lift := Passing.water_now(WeatherState.rain, WeatherState.wetness, WeatherState.puddles) * (1.0 - WeatherState.shelter) if shown else 0.0
	Passing.step(delta, game.get(&"train_views"), cam.global_position, origin, lift)
	var t1 := Time.get_ticks_usec()
	var now := Passing.clock
	if _origin != origin:
		_origin = origin
		_replace()
	for t: Dictionary in Passing.trains: _lay(t, cam.global_position, now)
	var t2 := Time.get_ticks_usec()
	_close_left(now)
	_warm_brakes(delta)
	if not _landing.is_empty(): _land(cam.global_position)
	Passing.send_wash()
	var t3 := Time.get_ticks_usec()
	_draw(cam, now, shown)
	if _stats:
		var t4 := Time.get_ticks_usec()
		if t4 - t0 > 900: print("PASSING slow frame: field %d lay %d close %d draw %d us" % [t1 - t0, t2 - t1, t3 - t2, t4 - t3])

## Lays slots behind the nose as it moves on and closes those the tail has passed.
func _lay(t: Dictionary, eye: Vector3, now: float) -> void:
	var key = t.id
	var l: Dictionary = _laying.get(key, {})
	if l.is_empty():
		var number := _numbers.find(null)
		if number < 0: return
		_numbers[number] = key
		l = {way = 0.0, laid = -1.0, open = [], number = number, seen = now, nose = t.nose + _origin, tail_way = 0.0}
		_laying[key] = l
		_fill(t, l)
		return
	l.seen = now
	l.speed = t.speed; l.strength = t.strength; l.tail = t.tail
	var nose: Vector3 = t.nose + _origin
	var moved: Vector3 = nose - l.nose; moved.y = 0.0
	var step := moved.length()
	if step > 60.0:              # moved in the timetable (a jump), not along the track
		l.nose = nose; l.laid = l.way - maxf(t.nose_s - AHEAD, 0.0); return
	l.nose = nose; l.way += step
	if step > .001:
		var right := Vector3(-t.dir.z, 0, t.dir.x)
		# Where the next is laid: at the nose, or, with the nose long gone by (from a coach far down the
		# train), as far ahead of the eye as they are drawn.
		var front: float = l.way - maxf(t.nose_s - AHEAD, 0.0)
		if front - l.laid > REACH * 2.0: l.laid = front - REACH * 2.0
		var across := Vector3(-t.along.z, 0, t.along.x)
		var laid := 0
		while front - l.laid >= SPACING and laid < A_FRAME:
			laid += 1
			l.laid += SPACING
			var back: float = l.way - l.laid
			var at: Vector3 = nose - t.dir * back
			var dir: Vector3 = t.dir
			if back > 20.0:
				var s: float = t.nose_s - back
				at = t.at + _origin + t.along * s + across * (t.bend * s * s * .5)
				dir = (t.along + across * t.bend * s).normalized()
				right = Vector3(-dir.z, 0, dir.x)
			var walls := _walls(t.view, back)
			if t.strength > .02 and Vector2(at.x - eye.x - _origin.x, at.z - eye.z - _origin.z).length() < REACH:
				var slot := _put(l, at, dir, l.laid, now - back / maxf(t.speed, 3.0), t.speed, t.strength, walls)
				if walls[0] >= STEEL: _shed_at(slot, at, dir, now - back / maxf(t.speed, 3.0), t.strength)
				_wash_at(at, right, walls, t.strength, eye, 1.0)
	# The tail: a train's length behind the nose along the slots it left.
	var tail_way: float = l.way - (t.nose_s - t.tail_s)
	var right2 := Vector3(-t.dir.z, 0, t.dir.x)
	while not l.open.is_empty():
		var i: int = l.open[0]
		var s = _slots[i]
		if s == null or s[0] != key: l.open.pop_front(); continue
		if s[1] > tail_way: break
		l.open.pop_front()
		s[3] = now - (tail_way - s[1]) / maxf(t.speed, 3.0)
		s[5].g = s[3]
		# What the tail leaves is by its own speed (a train may pull away or brake as it goes by).
		s[5].b = t.strength; s[6].r = t.speed / 40.0
		_colour(i, s[6])
		_custom(i, s[5])
		_last_tail = now
		_wash_at(s[4].origin, right2, [roundi(s[6].g), roundi(s[6].b)], t.strength, eye, .7)
		if s.size() > 7 and _sheds[s[7]] != null and _sheds[s[7]][0] == i:
			_sheds[s[7]][2].g = s[3]; shed.set_instance_custom_data(s[7], _sheds[s[7]][2]); _last_shed = now

## A train first seen with its side already by the camera (boarding, a jump, rain beginning): the
## slots its nose would have left, laid by _lay() a few a frame from the tail forward.
func _fill(t: Dictionary, l: Dictionary) -> void:
	l.way = t.nose_s - t.tail_s
	l.speed = t.speed; l.strength = t.strength; l.tail = t.tail
	l.laid = l.way - t.nose_s + maxf(t.tail_s, -REACH)

func _put(l: Dictionary, at: Vector3, dir: Vector3, way: float, when: float, speed: float, strength: float, walls: Array) -> int:
	var i := _slot
	_slot = (_slot + 1) % SLOTS
	var right := Vector3(-dir.z, 0, dir.x)
	var custom := Color(when, NEVER, strength, fmod(absf(at.x * 1.37 + at.z * 3.11) + way * .618, 61.0))
	var colour := Color(speed / 40.0, float(walls[0]), float(walls[1]), float(l.number) / 3.0 + .1)
	var place := Transform3D(Basis(dir, Vector3.UP, right), at)
	_slots[i] = [_key_of(l), way, when, NEVER, place, custom, colour]
	l.open.append(i)
	_place(i, Transform3D(place.basis, at - _origin))
	_custom(i, custom)
	_colour(i, colour)
	return i

## The water this place of a bridge will let go of (`_deck`: what _walls() found there).
func _shed_at(slot: int, at: Vector3, dir: Vector3, when: float, strength: float) -> void:
	var geo = rain.game.wv.get(&"geo") if rain != null else null
	if geo != null: structures.fit(_deck, _deck_edge, _faces_of, geo)
	var bottom: float = _deck.water
	if is_nan(bottom):
		bottom = float(geo.height_at(at.x, at.z)) if geo != null else at.y - float(_deck.under) - 3.0
	var height: float = at.y - float(_deck.under) - bottom
	if height < .8: return             # a culvert's slab on the bank
	var i := _shed
	_shed = (_shed + 1) % SHEDS
	var right := Vector3(-dir.z, 0, dir.x)
	var place := Transform3D(Basis(dir, Vector3.UP, right), at)
	var custom := Color(when, NEVER, strength, _slots[slot][5].a)
	var only: float = float(_deck.sides) * _deck_way      # its open side, right of the train's way
	var colour := Color(height, _deck.under, float(_deck.edge) + only * 100.0, float(CODE[_deck.kind]) + (0.0 if is_nan(_deck.water) else 10.0))
	_sheds[i] = [slot, place, custom, colour]
	_slots[slot].append(i)
	shed.set_instance_transform(i, Transform3D(place.basis, at - _origin))
	shed.set_instance_custom_data(i, custom)
	shed.set_instance_color(i, colour)
	_last_shed = Passing.clock

## A slot is drawn twice: its mist and its drops.
func _place(i: int, at: Transform3D) -> void: plume.set_instance_transform(i, at); drops.set_instance_transform(i, at)
func _custom(i: int, c: Color) -> void: plume.set_instance_custom_data(i, c); drops.set_instance_custom_data(i, c)
func _colour(i: int, c: Color) -> void: plume.set_instance_color(i, c); drops.set_instance_color(i, c)

func _key_of(l: Dictionary): return _numbers[l.number]

## Trains gone from the field: their open slots end now, their number is free for the next.
func _close_left(now: float) -> void:
	for key in _laying.keys():
		var l: Dictionary = _laying[key]
		if now - l.seen < .25: continue
		for k in mini(l.open.size(), A_FRAME * 2):
			var i: int = l.open.pop_back()
			var s = _slots[i]
			if s != null and s[0] == key and s[3] >= NEVER:
				s[3] = now; s[5].g = now; s[5].b = 0.0; _custom(i, s[5]); _last_tail = now
				if s.size() > 7 and _sheds[s[7]] != null and _sheds[s[7]][0] == i: _sheds[s[7]][2].g = now; shed.set_instance_custom_data(s[7], _sheds[s[7]][2])
		if not l.open.is_empty(): continue
		_numbers[l.number] = null
		_laying.erase(key)

## The floating origin moved: every slot keeps its place on the map.
func _replace() -> void:
	for i in SLOTS:
		var s = _slots[i]
		if s != null: _place(i, Transform3D(s[4].basis, s[4].origin - _origin))
	for i in SHEDS:
		var s = _sheds[i]
		if s != null: shed.set_instance_transform(i, Transform3D(s[1].basis, s[1].origin - _origin))

func _wash_at(at: Vector3, right: Vector3, walls: Array, strength: float, eye: Vector3, share: float) -> void:
	for side in 2:
		# It is in the air for a moment first (a third of a second from the nose to the floor).
		if walls[side] == WALL: _landing.append([Passing.clock + .34, at, right, -1.0 if side == 0 else 1.0, 1.0 + 2.6 * minf(strength, 1.2), clampf(strength * share, 0.0, 1.0)])
		# A crossing's road is flush with the rails: the film goes farther, in a sheet.
		elif walls[side] == ROAD: _landing.append([Passing.clock + .28, at, right, -1.0 if side == 0 else 1.0, 1.5 + 4.0 * minf(strength, 1.2), clampf(strength * share * 1.2, 0.0, 1.0)])

## What was thrown a moment ago reaches the floor.
var _landing := []
func _land(eye: Vector3) -> void:
	var n := 0
	while n < _landing.size() and n < A_FRAME * 2 and _landing[n][0] <= Passing.clock:
		var w: Array = _landing[n]
		Passing.throw_wash(w[1], w[2], w[3], w[4], w[5], eye + _origin)
		n += 1
	if n > 0: _landing = _landing.slice(n)

## What is on the left and on the right of the track `back` metres behind the nose: a platform's
## wall, a crossing's road, or (both sides) the bridge it is on, kept in `_deck`.
var _deck := {}
var _deck_edge := ""
var _deck_way := 1.0       # the train's way along the edge there
func _walls(view, back: float) -> Array:
	var train = view.get("train")
	if train == null or train.path.is_empty(): return [BED, BED]
	var loc: Dictionary = train.locate_behind(_faces_of.graph, back)
	var out := [BED, BED]
	if structures != null and structures.ready:
		_deck = structures.deck_at(loc.edge, loc.s); _deck_way = float(loc.dir); _deck_edge = loc.edge
		if not _deck.is_empty(): out = [CODE[_deck.kind], CODE[_deck.kind]]
	for f: Array in _faces.get(loc.edge, []):
		if loc.s < f[0] or loc.s > f[1]: continue
		out[1 if f[2] * loc.dir > 0.0 else 0] = WALL
	return out

func _find_faces(world) -> void:
	var found := {}
	for station in world.stations:
		for f: Dictionary in preload("res://game/station_platform_bands.gd").faces(station):
			var span: Vector2 = preload("res://sim/berth_clearance.gd").platform_span(world, f.edge)
			if not found.has(f.edge): found[f.edge] = []
			found[f.edge].append([span.x, span.y, float(f.platform_side)])
	_faces = found

func _draw(cam: Camera3D, now: float, shown: bool) -> void:
	if _warm > 0:
		# One instance of each, folded away, for the first frames: the pipelines are made at load.
		_warm -= 1
		return
	var on := shown and (not Passing.trains.is_empty() or now - _last_tail < LINGER)
	plume_node.visible = on and WeatherGround.detail >= .25
	drops_node.visible = on         # (small and few: at the Performance preset it is these alone)
	var falling := shown and now - _last_shed < LINGER
	shed_node.visible = falling
	var n := 0
	if on and not Passing.trains.is_empty(): n = _bogies(cam.global_position, now)
	if not _hot.is_empty(): n = _steam(cam.global_position, n)
	wheels.visible_instance_count = n
	wheels_node.visible = n > 0
	if not on and n == 0 and not falling: return
	var speeds := PackedVector4Array([Vector4.ZERO, Vector4.ZERO, Vector4.ZERO, Vector4.ZERO])
	for key in _laying:
		var l: Dictionary = _laying[key]
		speeds[l.number] = Vector4(float(l.get("speed", 0.0)), float(l.get("strength", 0.0)), 0, 0)
	var sky: Vector3 = rain._sky_light()
	var day: float = rain._daylight()
	var wind := Vector3(WeatherState.wind.x, 0, WeatherState.wind.y)
	for m: ShaderMaterial in [plume_material, drops_material, wheels_material, shed_material]:
		m.set_shader_parameter("now", now)
		m.set_shader_parameter("sky_light", sky)
		m.set_shader_parameter("daylight", day)
	# Drawn in its turn among the other see-through things (panes, leaves, the falling rain): by how
	# far the nearest track with spray is, not by the middle of a box round the whole map.
	var eye := cam.global_position
	if not Passing.trains.is_empty(): _sort_from = Passing.trains[0].at + _origin
	var away := (_sort_from - _origin).distance_to(eye) * .8
	for node: MultiMeshInstance3D in [plume_node, drops_node, wheels_node, shed_node]:
		node.sorting_offset = eye.distance_to(node.custom_aabb.get_center()) - away
	plume_material.set_shader_parameter("trains", speeds)
	drops_material.set_shader_parameter("trains", speeds)
	plume_material.set_shader_parameter("wind", wind)
	plume_material.set_shader_parameter("share", .30 if WeatherGround.detail >= 1.0 else .20)

## Brakes worked hard in the rain steam once the train has slowed: view -> how hot, 0..1.
var _hot := {}
func _warm_brakes(delta: float) -> void:
	var working := {}
	for t: Dictionary in Passing.trains:
		var braking := maxf(-t.accel - .3, 0.0)
		if braking > 0.0:
			working[t.view] = true
			_hot[t.view] = minf(float(_hot.get(t.view, 0.0)) + braking * t.speed * delta * .009, 1.0)
	for view in _hot.keys():
		_hot[view] *= exp(-delta / 28.0)
		if (_hot[view] < .03 and not working.has(view)) or view.cars.is_empty() or not is_instance_valid(view.cars[0]): _hot.erase(view)

## Steam at the bogies near the eye, after the `n` that spray.
func _steam(eye: Vector3, n: int) -> int:
	for view in _hot:
		var speed := 0.0
		for t: Dictionary in Passing.trains: if t.view == view: speed = t.speed
		var much: float = float(_hot[view]) * (1.0 - smoothstep(3.0, 9.0, speed)) * clampf(Passing.water * 1.5, 0.0, 1.0)
		if much < .03 or view.cars.size() < 2: continue
		var pitch: float = view.cars[0].global_position.distance_to(view.cars[1].global_position)
		for c in view.cars.size():
			var car := view.cars[c] as Node3D
			if not is_instance_valid(car): continue
			var xf := car.global_transform
			if Vector2(xf.origin.x - eye.x, xf.origin.z - eye.z).length() > 45.0: continue
			for end: float in [.32, -.32]:
				if n >= BOGIES: return n
				wheels.set_instance_transform(n, Transform3D(Basis(-xf.basis.z, Vector3.UP, xf.basis.x), xf.origin - xf.basis.z * (end * pitch)))
				wheels.set_instance_custom_data(n, Color(fmod(c * 7.31 + end * 11.0 + 20.0, 61.0), much, -1.0, 0.0))
				n += 1
	return n

## The bogies near the eye, nearest first when there are more than the pool holds.
func _bogies(eye: Vector3, _now: float) -> int:
	var n := 0
	for t: Dictionary in Passing.trains:
		if t.strength <= .02: continue
		var cars: Array = t.view.cars
		for c in cars.size():
			if n >= BOGIES: return n
			var car := cars[c] as Node3D
			if not is_instance_valid(car): continue
			var xf := car.global_transform
			if Vector2(xf.origin.x - eye.x, xf.origin.z - eye.z).length() > BOGIE_REACH: continue
			var way := -xf.basis.z; way.y = 0.0; way = way.normalized()
			if way.dot(t.dir) < 0.0: way = -way
			var right := Vector3(-way.z, 0, way.x)
			# How far back along the train: the first wheels meet the water whole, those behind them
			# what is left of it and what the train has already stirred up.
			var from_nose: float = (c if t.leading else cars.size() - 1 - c) * t.pitch
			for end: float in [.32, -.32]:
				if n >= BOGIES: return n
				wheels.set_instance_transform(n, Transform3D(Basis(way, Vector3.UP, right), xf.origin + way * (end * float(t.pitch))))
				wheels.set_instance_custom_data(n, Color(fmod(c * 7.31 + end * 11.0 + 20.0, 61.0), t.strength, t.speed, from_nose))
				n += 1
	return n
