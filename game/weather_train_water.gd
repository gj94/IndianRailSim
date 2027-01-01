extends Node
## The air over each train near the camera, for the water on its body (docs/wet-weather.md,
## 7 December 2026; the user: "water runs over trains surfaces proportional to the actual rain
## ... cover our trains near camera. Don't bother for AI trains unless the camera is near them").
## Each car of your own train and of any train within RANGE of the camera gets the air moving
## past it (world space, m/s: the wind less the car's own motion) as the instance uniform
## `train_air` of its meshes; the body shaders slant the running water by it and blow the beads
## off. A train out of range goes back to still air once (water running straight down, as
## before). Nothing is written in dry weather. Presentation only.
##
## Since 23 December 2026 it also keeps every near vehicle's water history (game/train_wetness.gd:
## how wet each side and the roof are, what runs and stands on them, what the rain has washed)
## and writes it beside the air as `train_film`, `train_flow` and `train_dirt`, with the global
## `train_sky` (game/shaders/train_streams.gdshaderinc). A train stays wet when the shower or the
## platform roof is behind it, so this runs on until the last vehicle near has dried.
const PoolJob := preload("res://game/pool_job.gd")
const WeatherState := preload("res://game/weather_state.gd")
const RANGE := 150.0
const Wetness := preload("res://game/train_wetness.gd")
## A train's history is kept and shown within this; your own train's always.
const HISTORY_RANGE := 420.0
## The roof's tipping water is written again this near the eye (every frame it moves).
const TIP_RANGE := 90.0
## A train first seen in changing weather is taken back this far along its way, in these steps
## (railway seconds): what fell on it before it came into sight.
const BEFORE := 1200.0
const BEFORE_STEP := 100.0
## The rain bursting on the roofs (game/shaders/train_roof_mist.gdshader) this near the eye.
const MIST_RANGE := 240.0
## Histories kept of trains out of range; the oldest are forgotten.
const KEPT := 24
## A car's air is written again when it has changed by this much (m/s).
## (1.5 until 8 December 2026: each step moved the slant of the running water, so the pattern on
## the body shifted sideways in jumps as the train gathered speed.)
const STEP := .4
## Main-thread time a frame for writing them (microseconds): a car is 20-40 meshes and up to four
## values, so a train coming into range takes some frames, a value of a car at a time.
const WRITE_USEC := 140
## Vehicles looked at a frame, all the trains near together: they take turns (two 24-coach trains
## go round in six frames). With every one each frame, two trains at a station took 4 ms.
const TURNS_A_FRAME := 8
var game
var _scan := 0.0
var _near := []            # train views in range
var _last := {}            # view id -> [first car's position, time]
var _velocity := {}        # view id -> Vector3
var _queue := []           # cars to write, nearest first
var _dressed := {}         # car instance id -> true (has a non-zero air)
## Development: cars written since the start.
var written := 0
## Its longest main-thread frame so far (ms), and this frame's.
var timing := {update = 0.0}
var _histories := {}       # view id -> History
var _queued := {}          # car instance id -> true (already in the queue)
var _any_wet := false
var _sky := Vector4(-1, 0, 0, 0)
var _sheds := {}           # edge -> platform roofs (Wetness.sheds), worked out on a worker
var _sheds_task := -1
var _sheds_world = null
var _frame_count := 0
var _sun := 0.0
var _night := 0.0

## One train's water.
class History extends RefCounted:
	var view
	var cars := []             # PackedFloat32Array each (Wetness)
	var cover := PackedVector2Array() # platform roof over each side: (+x, -x)
	var roofed := PackedFloat32Array()
	var shown := []            # the last [film, flow, dirt] written for each car
	var tip = Wetness.new()
	var clock := -INF
	var at := PackedFloat64Array() # the clock each car's water was last worked out at
	var turn := 0
	var wet := PackedByteArray() # which cars are still wet
	var speed := 0.0
	var acceleration := 0.0
	var way := 1.0             # the way it last ran: +1 its first car leads
	var probe := 0             # the car whose shelter is looked at next
	var before := -1.0         # railway seconds of its past still to run through; < 0 ready
	var rain := 0.0
	var rain_wait := 0.0
	var pool := 0.0
	var seen := 0.0

func update(delta: float, wetness: float) -> void:
	if game == null: return
	var began := Time.get_ticks_usec()
	_step(delta, wetness)
	var spent := (Time.get_ticks_usec() - began) * .001
	timing.update = maxf(timing.update, spent)
	if _measure_from >= 0.0: _measure(spent)

## Development: TRAIN_GAME_TRAIN_WET_AB=<seconds> compares the frame with and without the water
## on the trains' bodies and the haze on their roofs (rounds of 90 frames, one run), and prints it.
var _measure_from := OS.get_environment("TRAIN_GAME_TRAIN_WET_AB").to_float() if OS.has_environment("TRAIN_GAME_TRAIN_WET_AB") else -1.0
var _measure_frames := 0
var _measure_off := false
var _measured := {off = [], on = [], cpu = []}
var _rounds := []

func _measure(spent: float) -> void:
	if Time.get_ticks_msec() * .001 < _measure_from: return
	var rid := get_viewport().get_viewport_rid()
	if _measure_frames == 0: RenderingServer.viewport_set_measure_render_time(rid, true)
	var place := _measure_frames % 90
	if place >= 20:
		var gpu := RenderingServer.viewport_get_measured_render_time_gpu(rid)
		if place == 20: _rounds.append([])
		if gpu > 0.0: _measured["off" if _measure_off else "on"].append(gpu); _rounds[-1].append(gpu)
		if not _measure_off: _measured.cpu.append(spent)
	_measure_frames += 1
	_measure_off = (_measure_frames / 90) % 2 == 1
	if _measure_frames < 90 * 24: return
	_measure_from = -1.0
	_measure_off = false
	for key: String in _measured: (_measured[key] as Array).sort()
	var a: Array = _measured.off; var b: Array = _measured.on; var c: Array = _measured.cpu
	if a.is_empty() or b.is_empty(): return
	# Each round against the two beside it: what else the graphics card is doing changes slowly.
	# (In clear weather on and off are the same picture: what this prints then is its own error.)
	var mids := []; var pairs := []
	for one: Array in _rounds: one.sort(); mids.append(one[one.size() / 2] if not one.is_empty() else 0.0)
	for k in range(1, mids.size() - 1): pairs.append((mids[k] - (mids[k - 1] + mids[k + 1]) * .5) * (1.0 if k % 2 == 0 else -1.0))
	pairs.sort()
	print("TRAINWETAB round by round: +%.2f ms (middle half %.2f to %.2f)" % [pairs[pairs.size() / 2], pairs[pairs.size() / 4], pairs[pairs.size() * 3 / 4]])
	print("TRAINWETAB gpu off %.2f ms  on %.2f ms  +%.2f ms; main thread median %.3f p99 %.3f max %.3f ms; wetness %.2f rain %.2f, %d trains near" % [a[a.size() / 2], b[b.size() / 2],
		b[b.size() / 2] - a[a.size() / 2], c[c.size() / 2], c[int(c.size() * .99)], c[-1], WeatherState.wetness, WeatherState.rain, _near.size()])

func _step(delta: float, wetness: float) -> void:
	# (The A/B of weather_wet.gd: hidden, not dried.)
	var owner = get_parent()
	if (owner != null and owner.get("_ab_off") == true) or _measure_off:
		_write_sky(false)
		for id in _mist_cars:
			if is_instance_valid(_mist_cars[id]): (_mist_cars[id] as Node3D).visible = false
		return
	if wetness <= 0.0 and not _any_wet:
		if _sky.w > 0.0: _reset_all()
		if not _queue.is_empty(): _drain()
		return
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam == null: return
	_scan -= delta
	if _scan <= 0.0:
		_scan = .25
		_pick(cam.global_position)
	var now := Time.get_ticks_msec() * .001
	_light()
	_write_sky(true)
	_any_wet = false
	_frame_count += 1
	var share := maxi(1, TURNS_A_FRAME / maxi(_near.size(), 1))
	var place := -1
	for view in _near:
		place += 1
		# (A train leaving the map frees its cars before the next pick, up to a quarter of a second.)
		if not is_instance_valid(view) or view.cars.is_empty() or not is_instance_valid(view.cars[0]): continue
		var cars: Array = view.cars
		var v := _train_velocity(view, now)
		var speed := v.length()
		var h := _history(view, delta, wetness, v, cam.global_position, share, _frame_count % _near.size() == place)
		for k in mini(share, cars.size()):
			var i: int = (h.turn + k) % cars.size()
			var car = cars[i]
			if not is_instance_valid(car): continue
			# Each car moves along its own length (a train on a curve).
			# The car's own motion only: with the gusting wind added, the water on a standing train's
			# side slid about with every gust (the user: "the texture moves").
			var air := Vector3.ZERO
			if speed > .3:
				var here: Vector3 = (car as Node3D).global_position
				var other: Vector3 = (cars[i + 1] as Node3D).global_position if i + 1 < cars.size() and is_instance_valid(cars[i + 1]) else ((cars[i - 1] as Node3D).global_position if i > 0 and is_instance_valid(cars[i - 1]) else here - v)
				var along := (other - here).normalized() if other.distance_squared_to(here) > .01 else v.normalized()
				air -= along * speed * signf(along.dot(v) if absf(along.dot(v)) > .001 else 1.0)
			var had: Vector3 = (car as Node).get_meta("train_air", Vector3.ZERO)
			if had.distance_to(air) >= STEP or (air.length() < .2 and had.length() >= .2):
				(car as Node).set_meta("train_air", air)
				_put(car, false)
			_mist(h, view, i, car, cam.global_position)
	_drain()

func _drain() -> void:
	var until := Time.get_ticks_usec() + WRITE_USEC
	while not _queue.is_empty():
		var car = _queue[0]
		if not is_instance_valid(car): _queue.pop_front(); continue
		if _write_some(car, (car as Node).get_meta("train_air", Vector3.ZERO)):
			_queue.pop_front()
			_queued.erase((car as Node).get_instance_id())
		if Time.get_ticks_usec() >= until: return

func _put(car, first: bool) -> void:
	var id: int = (car as Node).get_instance_id()
	if _queued.has(id): return
	_queued[id] = true
	# (Behind the one being written.)
	if first and _queue.size() > 1: _queue.insert(1, car)
	else: _queue.append(car)

## ---- the water histories ----

func _clock() -> float:
	if game == null: return 0.0
	var world = game.get("world")
	if world != null and world.has_method("clock_seconds"): return world.clock_seconds()
	return float(game.get("clock")) if game.get("clock") != null else Time.get_ticks_msec() * .001

## The sun and the hour, for drying, and the sky's light for what the water shows of it.
func _light() -> void:
	var owner = get_parent()
	var wv = owner.get("wv") if owner != null else null
	var day = wv.get("day_night") if wv != null else null
	if day == null: return
	_night = float(day.state.get("night", 0.0))
	_sun = clampf(day.sun.light_energy / 2.4, 0.0, 1.0) if day.sun != null and day.sun.visible else 0.0

func _write_sky(on: bool) -> void:
	var value := Vector4.ZERO
	if on:
		var c := Color(.62, .66, .70)
		var owner = get_parent()
		var wv = owner.get("wv") if owner != null else null
		var day = wv.get("day_night") if wv != null else null
		if day != null and day.get("environment") is Environment: c = (day.environment as Environment).fog_light_color * 1.16
		# (A lightning flash is in the water too.)
		var flash: float = WeatherState.flash * .5
		value = Vector4(minf(c.r, 1.0) + flash, minf(c.g, 1.0) + flash, minf(c.b, 1.0) + flash, 1.0)
	if _sky.w == value.w and absf(_sky.x - value.x) + absf(_sky.y - value.y) + absf(_sky.z - value.z) < .004: return
	_sky = value
	RenderingServer.global_shader_parameter_set("train_sky", value)

func _weather_now(wetness: float) -> Vector3:
	var owner = get_parent()
	if owner != null and owner.has_method("state"): return owner.state()
	return Vector3(wetness, WeatherState.puddles, WeatherState.rain)

## `share` of its vehicles this frame; `look`: its turn to see what roof one of them is under.
func _history(view, delta: float, wetness: float, v: Vector3, eye: Vector3, share: int, look: bool) -> History:
	var id: int = view.get_instance_id()
	var h: History = _histories.get(id)
	var clock := _clock()
	var weather := _weather_now(wetness)
	var count: int = view.cars.size()
	if h == null or h.cars.size() != count:
		h = History.new(); h.view = view; h.clock = clock
		_histories[id] = h
		h.cover.resize(count); h.roofed.resize(count); h.at.resize(count); h.at.fill(clock)
		h.wet.resize(count); h.wet.fill(1)
		for i in count:
			h.cars.append(Wetness.settled(weather.z, weather.x, weather.y)); h.shown.append([])
		h.rain = weather.z
		# In changing weather, what the train has been through on its way here.
		if WeatherState.field != null and v.length() > 3.0: h.before = BEFORE; for i in count: h.cars[i] = Wetness.fresh()
		_find_sheds()
		for i in count: _shelter(h, view, i)
	h.seen = clock
	if h.before >= 0.0:
		# (One step a frame: a dozen frames, while it is still far off.)
		_past(h, view, v, clock)
		return h
	var dt := clock - h.clock
	h.clock = clock
	if dt < -1.0:
		for i in count: h.cars[i] = Wetness.settled(weather.z, weather.x, weather.y, h.cover[i].x, h.cover[i].y)
		h.at.fill(clock)
		dt = 0.0
	dt = maxf(dt, 0.0)
	var speed := v.length()
	if view.get("train") != null: speed = absf(float(view.train.speed))
	if dt > 0.0 and dt < 5.0:
		h.acceleration = lerpf(h.acceleration, clampf((speed - h.speed) / dt, -1.5, 1.5), 1.0 - exp(-dt / .35))
	else: h.acceleration = 0.0
	h.speed = speed
	# The rain where it is: the camera's near it, its own place's far off (your own train while you
	# are at the dispatcher's desk).
	h.rain_wait -= delta
	var middle: Vector3 = (view.cars[count / 2] as Node3D).global_position if is_instance_valid(view.cars[count / 2]) else eye
	if WeatherState.field == null or middle.distance_to(eye) < 700.0: h.rain = weather.z
	elif h.rain_wait <= 0.0:
		h.rain_wait = 2.0
		var place := middle + _origin()
		h.rain = float(WeatherState.field.sample(Vector2(place.x, place.z), clock).rain)
	if look:
		h.probe = (h.probe + 1) % count
		_shelter(h, view, h.probe)
	var wind := Vector3(WeatherState.wind.x, 0.0, WeatherState.wind.y)
	var spray := smoothstep(8.0, 28.0, speed) * weather.x
	if speed > .3 and is_instance_valid(view.cars[0]):
		var last = view.cars[-1]
		if is_instance_valid(last) and count > 1: h.way = signf(((view.cars[0] as Node3D).global_position - (last as Node3D).global_position).dot(v) + .0001)
	if dt > 0.0: h.tip.tip(minf(dt, 2.0), h.acceleration, h.pool)
	if view == game.get("tv"): Wetness.cab_pour = h.tip.pour_front
	h.turn = (h.turn + share) % count
	for k in mini(share, count):
		var i := (h.turn + k) % count
		var car = view.cars[i]
		if not is_instance_valid(car): continue
		var c: PackedFloat32Array = h.cars[i]
		if clock > h.at[i]:
			# (Never dried by the clock while the weather itself is held wet around it.)
			Wetness.step(c, clock - h.at[i], h.rain, wind.dot(_across(view, i)), speed, h.cover[i].x, h.cover[i].y, h.roofed[i], _sun, _night, spray)
			h.cars[i] = c
			h.at[i] = clock
		h.wet[i] = 1 if c[Wetness.FILM_P] + c[Wetness.FILM_N] + c[Wetness.ROOF] > 0.0 else 0
		h.pool = maxf(h.pool * .98, c[Wetness.POOL])
		var near: bool = (car as Node3D).global_position.distance_squared_to(eye) < TIP_RANGE * TIP_RANGE
		var lean := _lean(h, view, i)
		if _changed(h.shown[i], c, lean, near):
			h.shown[i] = values(c, lean)
			(car as Node).set_meta("train_water", h.shown[i])
			_put(car, near)
	if h.wet.has(1): _any_wet = true
	return h

## Whether the model's own +z points the way the train runs (or last ran).
func faces_ahead(view, i: int) -> bool:
	var h: History = _histories.get(view.get_instance_id()) if is_instance_valid(view) else null
	var first = view.cars[0]; var last = view.cars[-1]
	if h == null or view.cars.size() < 2 or not is_instance_valid(first) or not is_instance_valid(last): return true
	return _frame(view, i).basis.z.dot(((first as Node3D).global_position - (last as Node3D).global_position) * h.way) > 0.0

## The roof's water tipped along the model's own +z.
func _lean(h: History, view, i: int) -> float:
	return h.tip.tilt * (-1.0 if faces_ahead(view, i) else 1.0)

## The model's own frame (its film sides are its +x and -x).
func _frame(view, i: int) -> Transform3D:
	var models = view.get("models")
	var node = models[i] if models is Array and i < models.size() else view.cars[i]
	return (node as Node3D).global_transform if is_instance_valid(node) else (view.cars[i] as Node3D).global_transform

func _across(view, i: int) -> Vector3:
	return _frame(view, i).basis.x.normalized()

## The three instance uniforms of a vehicle's water.
static func values(c: PackedFloat32Array, lean: float) -> Array:
	return [Vector4(c[Wetness.FILM_P], c[Wetness.FILM_N], c[Wetness.ROOF], 1.0),
		Vector4(c[Wetness.RUN_P], c[Wetness.RUN_N], c[Wetness.POOL], clampf(lean, -1.0, 1.0)),
		Vector4(c[Wetness.WASH_P], c[Wetness.WASH_N], c[Wetness.BAND], 0.0)]

func _changed(shown: Array, c: PackedFloat32Array, lean: float, near: bool) -> bool:
	if shown.is_empty(): return true
	var film: Vector4 = shown[0]; var flow: Vector4 = shown[1]; var dirt: Vector4 = shown[2]
	if absf(film.x - c[Wetness.FILM_P]) > .012 or absf(film.y - c[Wetness.FILM_N]) > .012 or absf(film.z - c[Wetness.ROOF]) > .02: return true
	if absf(flow.x - c[Wetness.RUN_P]) > .015 or absf(flow.y - c[Wetness.RUN_N]) > .015 or absf(flow.z - c[Wetness.POOL]) > .02: return true
	if near and absf(flow.w - clampf(lean, -1.0, 1.0)) > .04: return true
	# (The last trace of a film, so that a dry body is dry.)
	if film.x + film.y + film.z > 0.0 and c[Wetness.FILM_P] + c[Wetness.FILM_N] + c[Wetness.ROOF] <= 0.0: return true
	return absf(dirt.x - c[Wetness.WASH_P]) > .03 or absf(dirt.y - c[Wetness.WASH_N]) > .03 or absf(dirt.z - c[Wetness.BAND]) > .03

## ---- the haze of drops bursting on the roofs ----
static var _mist_mesh: ArrayMesh
static var _mist_material: ShaderMaterial
var _mist_cars := {}       # car id -> its ribbon
var _mist_made := -1

## The ribbon every vehicle shares: its own shape is set in the shader from `roof_size`.
static func mist_mesh() -> ArrayMesh:
	if _mist_mesh != null: return _mist_mesh
	var verts := PackedVector3Array(); var index := PackedInt32Array()
	for k in 13:
		var z := float(k) / 6.0 - 1.0
		verts.append(Vector3(0, 0, z)); verts.append(Vector3(1, 0, z))
		if k < 12: index.append_array([k * 2, k * 2 + 1, k * 2 + 2, k * 2 + 1, k * 2 + 3, k * 2 + 2])
	var arrays := []; arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts; arrays[Mesh.ARRAY_INDEX] = index
	_mist_mesh = ArrayMesh.new()
	_mist_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_mist_material = ShaderMaterial.new()
	_mist_material.shader = preload("res://game/shaders/train_roof_mist.gdshader")
	_mist_material.render_priority = 3
	_mist_mesh.surface_set_material(0, _mist_material)
	return _mist_mesh

func _mist_node() -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = "RoofMist"
	node.mesh = mist_mesh()
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	node.custom_aabb = AABB(Vector3(-2, 2.5, -13), Vector3(4, 3, 26))
	return node

## At load: one drawn for a few frames, so its pipeline is made before the first shower.
func _ready() -> void:
	_warm_node = _mist_node()
	_warm_node.custom_aabb = AABB(Vector3.ONE * -1e5, Vector3.ONE * 2e5)
	_warm_node.set_instance_shader_parameter("roof_size", Vector4(.001, 0, .001, .001))
	add_child(_warm_node)
var _warm_node: MeshInstance3D
var _warm_frames := 0
func _process(_delta: float) -> void:
	_warm_frames += 1
	if _warm_frames < 8: return
	if is_instance_valid(_warm_node): _warm_node.queue_free()
	set_process(false)

## A vehicle's ribbon of haze: made when it comes near in the rain (one a frame), its rain and
## air, hidden when dry. High and Epic draw it (the presets, game/weather_ground.gd).
func _mist(h: History, view, i: int, car, eye: Vector3) -> void:
	var id: int = (car as Node).get_instance_id()
	var node = _mist_cars.get(id)
	var rain: float = h.rain * (1.0 - h.roofed[i])
	var on: bool = rain > .3 and preload("res://game/weather_ground.gd").detail >= 1.0 and (car as Node3D).global_position.distance_squared_to(eye) < MIST_RANGE * MIST_RANGE
	if node == null or not is_instance_valid(node):
		if not on or _mist_made == _frame_count: return
		_mist_made = _frame_count
		node = _mist_node()
		var models = view.get("models")
		var under: Node = models[i] if models is Array and i < models.size() and is_instance_valid(models[i]) else car
		under.add_child(node)
		node.set_instance_shader_parameter("roof_size", roof_of(view, i))
		_mist_cars[id] = node
	if (node as Node3D).visible != on: (node as Node3D).visible = on
	if not on: return
	var air: Vector3 = (car as Node).get_meta("train_air", Vector3.ZERO)
	var value := Vector2(snappedf(smoothstep(.3, 1.0, rain), .02), snappedf(air.dot(_frame(view, i).basis.z.normalized()), .5))
	if (node as Node).get_meta("shown", Vector2(-1, 0)) != value:
		(node as Node).set_meta("shown", value)
		(node as GeometryInstance3D).set_instance_shader_parameter("roof_rain", value)

## The roofs' sections: [half width at the edge, the edge's height, the bare crown's height]
## (measured on the models, the clear lengths between their equipment). By model, else the
## longest prefix.
const ROOFS := {"vb_": [1.62, 3.36, 3.73], "icf_": [1.62, 3.385, 4.05], "lhb_": [1.60, 3.18, 3.61], "ab2_": [1.59, 3.60, 3.98],
	"ir_": [1.59, 3.45, 3.88], "ir_antyodaya_gs": [1.59, 3.60, 3.98], "ir_vistadome": [1.59, 3.60, 4.00], "ir_ddeck": [1.54, 3.30, 3.69],
	"ir_memu": [1.58, 3.40, 3.78], "ir_emu": [1.78, 3.35, 3.75], "ir_chn": [1.78, 3.35, 3.75], "ir_demu": [1.58, 3.40, 3.80], "ir_w": [1.54, 3.75, 4.05],
	"wap7": [1.58, 3.60, 3.90], "wag9": [1.52, 3.70, 3.98], "wag12": [1.54, 3.65, 3.93], "ab2_wap5": [1.56, 3.75, 4.05]}

## A vehicle's roof: half width and height of its edge, its rise, half its length.
static func roof_of(view, i: int) -> Vector4:
	var formation = view.get("formation")
	var key: String = str(formation[i].model) if formation is Array and i < formation.size() else ""
	var best := ""
	for prefix: String in ROOFS:
		if key.begins_with(prefix) and prefix.length() > best.length(): best = prefix
	var roof: Array = ROOFS.get(best, [1.58, 3.5, 3.9])
	var shape: Dictionary = preload("res://game/train_body_profiles.gd").of(key)
	var half := 10.2
	if not shape.is_empty(): half = maxf(absf(float(shape.z0)), absf(float(shape.z1)))
	return Vector4(float(roof[0]), float(roof[1]), float(roof[2]) - float(roof[1]), half)

func _origin() -> Vector3:
	var owner = get_parent()
	var wv = owner.get("wv") if owner != null else null
	return wv.coordinate_origin if wv != null and wv.get("coordinate_origin") != null else Vector3.ZERO

## One step of what a train ran through before it was seen: back along the way it runs.
func _past(h: History, view, v: Vector3, clock: float) -> void:
	var middle = view.cars[view.cars.size() / 2]
	if not is_instance_valid(middle) or WeatherState.field == null: h.before = -1.0; return
	var place: Vector3 = (middle as Node3D).global_position + _origin() - v * h.before * .8
	var s: Dictionary = WeatherState.field.sample(Vector2(place.x, place.z), clock - h.before)
	for i in h.cars.size():
		var c: PackedFloat32Array = h.cars[i]
		Wetness.step(c, BEFORE_STEP, float(s.rain), Vector3(s.wind.x, 0.0, s.wind.y).dot(_across(view, i)), v.length(), 0.0, 0.0, 0.0, _sun, _night, smoothstep(8.0, 28.0, v.length()) * minf(float(s.rain) * 3.0, 1.0))
		h.cars[i] = c
	h.before -= BEFORE_STEP
	if h.before < BEFORE_STEP * .5: h.before = -1.0; h.clock = clock; h.at.fill(clock)
	_any_wet = true

## Platform roofs and tunnels over a vehicle.
func _shelter(h: History, view, i: int) -> void:
	h.cover[i] = Vector2.ZERO; h.roofed[i] = 0.0
	if not is_instance_valid(view.cars[i]): return
	var at: Vector3 = (view.cars[i] as Node3D).global_position + _origin()
	var Tunnels := preload("res://game/geographic_tunnels.gd")
	for box: Rect2 in Tunnels._boxes:
		if not box.grow(4.0).has_point(Vector2(at.x, at.z)): continue
		var owner = get_parent()
		var wv = owner.get("wv") if owner != null else null
		var here: Vector3 = (view.cars[i] as Node3D).global_position
		if wv != null and wv.has_method("terrain_height") and here.y < wv.terrain_height(here.x, here.z) - 3.0: h.roofed[i] = 1.0
		return
	var world = game.get("world")
	if _sheds.is_empty() or h.speed > 12.0 or world == null or view.get("train") == null or not view.has_method("_center"): return
	var loc: Dictionary = view.train.locate_behind(world.graph, view._center(i))
	if loc.is_empty() or not _sheds.has(loc.edge): return
	var under := Wetness.shelter(_sheds[loc.edge], loc.s, 11.0)
	var right: Vector3 = world.graph.tangent(loc.edge, loc.s, 1).cross(Vector3.UP)
	h.cover[i] = under if _across(view, i).dot(right) > 0.0 else Vector2(under.y, under.x)

## Where the platform roofs are, once for a map, on a worker (it only reads the map).
func _find_sheds() -> void:
	var world = game.get("world")
	if world == null or world == _sheds_world or world.get("stations") == null: return
	if _sheds_task >= 0: PoolJob.wait_for_task_completion(_sheds_task)
	_sheds_world = world
	_sheds_task = PoolJob.add_task(func() -> void:
		var found: Dictionary = Wetness.sheds(world)
		_sheds = found, false, "train_sheds")

func _exit_tree() -> void:
	if _sheds_task >= 0: PoolJob.wait_for_task_completion(_sheds_task); _sheds_task = -1

## A vehicle's water (Wetness amounts) for the drops drawn on it, null when not kept.
func water_of(view, i: int):
	var h: History = _histories.get(view.get_instance_id()) if is_instance_valid(view) else null
	return h.cars[i] if h != null and h.before < 0.0 and i < h.cars.size() else null

## The train's tipping roof water (Wetness: tilt, pour_front, pour_rear, shoulder), null without.
func tip_of(view):
	var h: History = _histories.get(view.get_instance_id()) if is_instance_valid(view) else null
	return h.tip if h != null else null

## Your own train, and every train with a car within RANGE of the eye.
func _pick(eye: Vector3) -> void:
	var views: Dictionary = game.get("train_views") if game.get("train_views") != null else {}
	var own = game.get("tv")
	var chosen := []
	for id in views:
		var view = views[id]
		if view == null or not ("cars" in view) or view.cars.is_empty(): continue
		var close: bool = view == own
		if not close:
			var first = view.cars[0]; var last = view.cars[-1]
			if not is_instance_valid(first) or not is_instance_valid(last): continue
			var a: Vector3 = (first as Node3D).global_position; var b: Vector3 = (last as Node3D).global_position
			var t := clampf((eye - a).dot(b - a) / maxf((b - a).length_squared(), .01), 0.0, 1.0)
			close = eye.distance_to(a + (b - a) * t) < HISTORY_RANGE
		if close: chosen.append(view)
	for view in _near:
		if is_instance_valid(view) and not chosen.has(view): _still(view)
	_near = chosen
	if _histories.size() > KEPT + chosen.size():
		var oldest = null
		for id in _histories:
			if not is_instance_valid(_histories[id].view): oldest = id; break
			if chosen.has(_histories[id].view): continue
			if oldest == null or _histories[id].seen < _histories[oldest].seen: oldest = id
		if oldest != null: _histories.erase(oldest)

func _train_velocity(view, now: float) -> Vector3:
	var key: int = view.get_instance_id()
	var first: Vector3 = (view.cars[0] as Node3D).global_position
	var v: Vector3 = _velocity.get(key, Vector3.ZERO)
	if _last.has(key):
		var dt: float = now - float(_last[key][1])
		if dt > .001:
			var step: Vector3 = (first - _last[key][0]) / dt
			# (A jump of the floating origin is not movement.)
			if step.length() < 120.0: v = v.lerp(step, clampf(dt / .2, 0.0, 1.0))
	_last[key] = [first, now]; _velocity[key] = v
	return v

func _still(view) -> void:
	for car in view.cars:
		if is_instance_valid(car) and _dressed.has((car as Node).get_instance_id()):
			(car as Node).set_meta("train_air", Vector3.ZERO)
			_put(car, false)
	_last.erase(view.get_instance_id()); _velocity.erase(view.get_instance_id())

## Writes a car's air again with what it has now (its simulated drops came or went).
func refresh(car) -> void:
	if is_instance_valid(car): _put(car, true)

func _reset_all() -> void:
	_queue.clear(); _queued.clear(); _histories.clear()
	Wetness.cab_pour = 0.0
	for id in _mist_cars:
		if is_instance_valid(_mist_cars[id]): (_mist_cars[id] as Node).queue_free()
	_mist_cars.clear()
	_write_sky(false)
	for id in _dressed.keys():
		var car = instance_from_id(id)
		if is_instance_valid(car):
			(car as Node).set_meta("train_air", Vector3.ZERO)
			(car as Node).remove_meta("train_water")
			_put(car, false)
	_near = []; _last.clear(); _velocity.clear()

const UNIFORMS: Array[StringName] = [&"train_air", &"train_film", &"train_flow", &"train_dirt"]
func _write(car, air: Vector3) -> void:
	while not _write_some(car, air): pass

## One step of writing a car's values: its meshes found, or one value given to all of them.
## True when nothing is left to write.
func _write_some(car, air: Vector3) -> bool:
	if not (car as Node).has_meta("train_air_meshes"):
		var found := []
		for node in (car as Node).find_children("*", "GeometryInstance3D", true, false):
			if _outside(node): found.append(node)
		(car as Node).set_meta("train_air_meshes", found)
		return false
	var meshes: Array = (car as Node).get_meta("train_air_meshes")
	# (Plus 2 on a car that carries the simulated drops, meta `train_body_water` set by
	# game/weather_body_water.gd: the body shader then leaves its own running drops out, at a
	# stand as well.)
	var layer := 2.0 if (car as Node).get_meta("train_body_water", false) else 0.0
	var value := Vector4(air.x, air.y, air.z, (1.0 if air != Vector3.ZERO else 0.0) + layer)
	var water: Array = (car as Node).get_meta("train_water", DRY)
	var had: Array = (car as Node).get_meta("train_water_written", [])
	if had.is_empty():
		had = [Vector4.ZERO, Vector4.ZERO, Vector4.ZERO, Vector4.ZERO]
		(car as Node).set_meta("train_water_written", had)
	for k in 4:
		var now: Vector4 = value if k == 0 else water[k - 1]
		if now == had[k]: continue
		var name: StringName = UNIFORMS[k]
		for mesh in meshes:
			if is_instance_valid(mesh): (mesh as GeometryInstance3D).set_instance_shader_parameter(name, now)
		had[k] = now
		_dressed[(car as Node).get_instance_id()] = true
		return false
	if air == Vector3.ZERO and layer == 0.0 and water[0] == Vector4.ZERO: _dressed.erase((car as Node).get_instance_id())
	else: _dressed[(car as Node).get_instance_id()] = true
	written += 1
	return true
const DRY := [Vector4.ZERO, Vector4.ZERO, Vector4.ZERO]

## Whether any of a mesh's materials can show water (the saloon's own never do).
static func _outside(node: GeometryInstance3D) -> bool:
	var mesh: Mesh = (node as MeshInstance3D).mesh if node is MeshInstance3D else null
	if mesh == null or node.material_override != null: return true
	for k in mesh.get_surface_count():
		var m := (node as MeshInstance3D).get_active_material(k)
		if not (m is ShaderMaterial) or (m as ShaderMaterial).get_shader_parameter("train_wet_outside") != false: return true
	return false
