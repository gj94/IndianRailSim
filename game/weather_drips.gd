extends Node3D
## Water running off roofs near the camera (docs/wet-weather.md): drips and broken streams
## from platform shed eaves, station building eaves and hip corners, footbridge decks and
## downpipe outlets (game/weather_drip_edges.gd), and from the rain gutters along a coach's
## roof edges and its corners while it stands or creeps. Presentation only.
##
## Two MultiMeshes of edge segments (at most 8 m each); every drop and splash moves in the
## vertex shader (game/shaders/weather_drip.gdshader), so the main thread only picks the
## segments: the station edges within REACH after the camera has moved 8 m, the coaches'
## edges every frame (they move). Nothing is drawn in dry weather.
const Edges := preload("res://game/weather_drip_edges.gd")
const SHADER := preload("res://game/shaders/weather_drip.gdshader")
const LANES := 48          # drip lanes a segment can carry
const DROPS := 4           # drop quads a lane can have in flight
const SEGMENT := 8.0       # metres, the longest segment
const REACH := 48.0        # metres from the camera: station edges
const MAX_STATIC := 480
const WRITE_SLICE := 96     # station segments written a frame
const COACH_REACH := 45.0
const MAX_COACH := 160
## Spacing of the lanes along an edge (metres), drips a second per lane in steady rain,
## and how readily the kind turns to streams, by Edges kind.
const SPACING := [.18, .21, 1.0, .55, .45]
const RATE := [1.1, 1.3, 3.0, .45, .55]
const POURS := [1.0, 1.15, 1.0, .25, .45]
var wv                     # game/geographic_world.gd (coordinate_origin, station_is_present)
var game                   # the running game (train_views, world), when there is one
var material: ShaderMaterial
var static_mm: MultiMesh
var coach_mm: MultiMesh
var static_count := 0
var coach_count := 0
var _scanned_at := Vector3(INF, 0, INF)
var _scanned_revision := -1
var _scanned_water := -1.0
var _pending: Array = []
var _written_static := 0
## Worst main-thread ms of each part since the last reset (weather_wet.gd's A/B prints it).
var timing := {pick = 0.0, write = 0.0, coaches = 0.0}
var _warm_frames := 0
var _rain := 0.0
var _wet := 0.0

func _ready() -> void:
	name = "WeatherDrips"
	material = ShaderMaterial.new()
	material.shader = SHADER
	var mesh := mesh_of_lanes()
	static_mm = _multimesh(mesh, MAX_STATIC, "StationDrips")
	coach_mm = _multimesh(mesh, MAX_COACH, "CoachDrips")
	# Draw one folded-away instance for the first frames, so the drips' pipeline is compiled
	# at load and not when the first drop falls (a one-off stall of about 60 ms, Ernakulam).
	static_mm.visible_instance_count = 1
	_warm_frames = 4

func _multimesh(mesh: ArrayMesh, count: int, label: String) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = count
	mm.visible_instance_count = 0
	# Touch the instance data now, at load, not on the first rainy frame (its first write
	# made the buffer: a spike of several ms on the main thread).
	for i in count:
		mm.set_instance_transform(i, Transform3D(Basis(), Vector3(0, -1e4, 0)))
		mm.set_instance_custom_data(i, Color(0, 0, 0, 0))
	var node := MultiMeshInstance3D.new()
	node.name = label
	node.multimesh = mm
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	node.custom_aabb = AABB(Vector3(-1e5, -1e4, -1e5), Vector3(2e5, 2e4, 2e5))
	add_child(node)
	return mm

## LANES lanes of DROPS drop quads and a splash quad, two triangles each. UV = (lane,
## which: 0..DROPS-1 a drop, DROPS the splash), UV2 = the corner (x -1..1, y 0..1).
static func mesh_of_lanes() -> ArrayMesh:
	var verts := PackedVector3Array(); var uv := PackedVector2Array(); var uv2 := PackedVector2Array()
	var index := PackedInt32Array()
	for lane in LANES:
		for which in DROPS + 1:
			var base := verts.size()
			for corner: Vector2 in [Vector2(-1, 0), Vector2(1, 0), Vector2(1, 1), Vector2(-1, 1)]:
				verts.append(Vector3(lane * .1, corner.y, which * .1))
				uv.append(Vector2(lane, which)); uv2.append(corner)
			index.append_array([base, base + 1, base + 2, base, base + 2, base + 3])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts; arrays[Mesh.ARRAY_TEX_UV] = uv; arrays[Mesh.ARRAY_TEX_UV2] = uv2
	arrays[Mesh.ARRAY_INDEX] = index
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.custom_aabb = AABB(Vector3(-1e4, -1e4, -1e4), Vector3(2e4, 2e4, 2e4))
	return mesh

## Water coming off roofs and gutters now, 0..1: what falls on them, a few seconds behind the rain
## as it gathers and about a minute behind as it drains (RUNOFF_DRAIN: a sheet roof empties soon
## after a shower; to nothing some two minutes after a storm). Never more than the surfaces are
## wet. (Until 8 December 2026 a third of the ground's wetness, which dries over many minutes: the
## user, "water is flowing well after rain stopped".) The first call takes the rain as it is.
const RUNOFF_GATHER := 4.0
const RUNOFF_DRAIN := 25.0
var _runoff := -1.0
func runoff(delta: float, rain: float, wet: float) -> float:
	if _runoff < 0.0: _runoff = rain
	var tau := RUNOFF_GATHER if rain > _runoff else RUNOFF_DRAIN
	_runoff = lerpf(rain, _runoff, exp(-maxf(delta, 0.0) / tau))
	if rain <= 0.0: _runoff = minf(_runoff, wet)
	return _runoff

## `rain` 0..1 and `wet` 0..1 from game/weather_wet.gd; `wind` world x/z metres a second.
func update(delta: float, rain: float, wet: float, wind: Vector2) -> void:
	_rain = rain; _wet = wet
	if _warm_frames > 0:
		_warm_frames -= 1
		if _warm_frames == 0 and static_count == 0: static_mm.visible_instance_count = 0
	var water := runoff(delta, rain, wet)
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	if water < .02 or camera == null:
		if static_count > 0 or coach_count > 0:
			static_count = 0; coach_count = 0
			static_mm.visible_instance_count = 0; coach_mm.visible_instance_count = 0
			_scanned_at = Vector3(INF, 0, INF); _pending = []; _written_static = 0
		return
	material.set_shader_parameter("wind", wind)
	_passing_trains(camera.global_position)
	# The sky's light on a drop: faint grey by day, nothing at night (lamps light them then).
	var night := 1.0
	if wv != null and wv.get("day_night") != null and wv.day_night.state.has("night"): night = float(wv.day_night.state.night)
	material.set_shader_parameter("sky_glint", Vector3(.30, .32, .35) * (1.0 - night) * .5)
	material.set_shader_parameter("brightness", clampf(water * 2.5, 0.0, 1.0))
	var origin: Vector3 = wv.coordinate_origin if wv != null else Vector3.ZERO
	var eye := camera.global_position
	# Station edges: picked again only after 8 m of camera movement (48 m reach), a new
	# station's edges or a change in the rain; then written out a slice a frame (WRITE_SLICE).
	if eye.distance_to(_scanned_at) > 8.0 or Edges.revision != _scanned_revision or absf(water - _scanned_water) > .04:
		_scanned_at = eye; _scanned_revision = Edges.revision; _scanned_water = water
		var t0 := Time.get_ticks_usec()
		_pending = _static_segments(eye, origin, water)
		_written_static = 0
		timing.pick = maxf(timing.pick, (Time.get_ticks_usec() - t0) * .001)
	if _written_static < _pending.size() or _written_static == 0:
		var t1 := Time.get_ticks_usec()
		_write_static()
		timing.write = maxf(timing.write, (Time.get_ticks_usec() - t1) * .001)
	var t2 := Time.get_ticks_usec()
	_fill_coaches(eye, water)
	timing.coaches = maxf(timing.coaches, (Time.get_ticks_usec() - t2) * .001)

## The station segments near the camera, nearest first: [[transform, custom], ...].
func _static_segments(eye: Vector3, origin: Vector3, water: float) -> Array:
	var found := Edges.near(eye + origin, REACH)
	var at := eye + origin
	# Nearest first only when the pool could overflow (sorting through a callable is slow).
	if found.size() * 2 > MAX_STATIC:
		found.sort_custom(func(p, q): return Edges._distance_xz(at, p[0], p[1]) < Edges._distance_xz(at, q[0], q[1]))
	var out := []
	for edge: Array in found:
		var a: Vector3 = edge[0] - origin; var b: Vector3 = edge[1] - origin
		var pieces := maxi(1, ceili(a.distance_to(b) / SEGMENT))
		for i in pieces:
			if out.size() >= MAX_STATIC: return out
			var p0 := a.lerp(b, float(i) / pieces); var p1 := a.lerp(b, float(i + 1) / pieces)
			var custom := lane_data(p0.distance_to(p1), edge[4], water, 1.0)
			if custom.a < 1.0: continue
			custom.b = fmod(absf(p0.x * 1.37 + p0.z * 3.11), 97.0)
			out.append([Transform3D(Basis(p1 - p0, Vector3(0, edge[3], 0), edge[2]), p0), custom])
	return out

## Writes the next slice of the pending station segments (all of them in a few frames).
func _write_static() -> void:
	var end := mini(_pending.size(), _written_static + WRITE_SLICE)
	for i in range(_written_static, end):
		static_mm.set_instance_transform(i, _pending[i][0])
		static_mm.set_instance_custom_data(i, _pending[i][1])
	_written_static = maxi(end, 1)
	static_count = end
	static_mm.visible_instance_count = end

## The trains running within 120 m of the camera, for the shader's slipstream (the water off a
## platform shed's eave is dragged along as a train rushes through): each one's head, tail and
## velocity, from the movement of its first car (a jump of the floating origin is not movement).
var _train_last := {}
var _train_velocity := {}
func _passing_trains(eye: Vector3) -> void:
	var heads := PackedVector3Array(); var tails := PackedVector3Array(); var speeds := PackedVector3Array()
	var views = game.get("train_views") if game != null else null
	var now := Time.get_ticks_msec() * .001
	if views is Dictionary:
		for id in views:
			var view = views[id]
			if view == null or not ("cars" in view) or view.cars.is_empty(): continue
			var first = view.cars[0]; var last = view.cars[-1]
			if not is_instance_valid(first) or not is_instance_valid(last): continue
			var a: Vector3 = (first as Node3D).global_position; var b: Vector3 = (last as Node3D).global_position
			var key: int = view.get_instance_id()
			var v: Vector3 = _train_velocity.get(key, Vector3.ZERO)
			if _train_last.has(key):
				var dt: float = now - float(_train_last[key][1])
				if dt > .001:
					var step: Vector3 = (a - _train_last[key][0]) / dt
					if step.length() < 120.0: v = v.lerp(step, clampf(dt / .2, 0.0, 1.0))
			_train_last[key] = [a, now]; _train_velocity[key] = v
			if v.length() < 3.0 or heads.size() >= 3: continue
			var t := clampf((eye - a).dot(b - a) / maxf((b - a).length_squared(), .01), 0.0, 1.3)
			if eye.distance_to(a + (b - a) * t) > 120.0: continue
			# Head first: the end the train moves towards.
			if (a - b).dot(v) < 0.0: heads.append(b); tails.append(a)
			else: heads.append(a); tails.append(b)
			speeds.append(v)
	material.set_shader_parameter("train_count", heads.size())
	while heads.size() < 3: heads.append(Vector3.ZERO); tails.append(Vector3.ZERO); speeds.append(Vector3.ZERO)
	material.set_shader_parameter("train_head", heads)
	material.set_shader_parameter("train_tail", tails)
	material.set_shader_parameter("train_velocity", speeds)

## Writes the edge as segments from instance `n`; returns the next free instance.
## `air`: the air past the edge (world, metres a second; a moving coach's), carried in the
## basis' spare y.x and y.z for the shader to blow the falling water back.
func _segments(mm: MultiMesh, n: int, limit: int, a: Vector3, b: Vector3, out: Vector3, fall: float, kind: int, water: float, slow: float, air: Vector3 = Vector3.ZERO) -> int:
	var length := a.distance_to(b)
	var pieces := maxi(1, ceili(length / SEGMENT))
	for i in pieces:
		if n >= limit: break
		var p0 := a.lerp(b, float(i) / pieces); var p1 := a.lerp(b, float(i + 1) / pieces)
		var custom := lane_data(p0.distance_to(p1), kind, water, slow)
		if custom.a < 1.0: continue
		custom.b = fmod(absf(p0.x * 1.37 + p0.z * 3.11), 97.0)
		var basis := Basis(p1 - p0, Vector3(air.x, fall, air.z), out)
		mm.set_instance_transform(n, Transform3D(basis, p0))
		mm.set_instance_custom_data(n, custom)
		n += 1
	return n

## A segment's shader data (weather_drip.gdshader INSTANCE_CUSTOM): drips a second per
## lane, flow (0 drips .. 1 streams), seed (filled in by the caller), lanes.
## Light rain: a few lanes drip, slowly; a downpour: every lane, as broken streams.
static func lane_data(length: float, kind: int, water: float, slow: float) -> Color:
	var density := clampf(.25 + water * 1.1, 0.0, 1.0) * slow
	var flow := clampf((water - .35) * 1.6 * float(POURS[kind]), 0.0, 1.0) * slow
	var rate: float = float(RATE[kind]) * (.35 + water * 1.2)
	if kind == Edges.SPOUT:
		flow = clampf(water * 2.2, .25, 1.0) * slow
	# A coach's gutter carries ordinary rain to its corners; in a cloudburst it overflows
	# along its length (the user, 7 December 2026: "at Storm levels, it should show as streams
	# of water falling of train edges").
	if kind == Edges.CANTRAIL:
		flow = maxf(flow, smoothstep(.78, .98, water) * slow)
	var lanes := 1.0 if kind == Edges.SPOUT else clampf(roundf(length / float(SPACING[kind]) * density), 0.0, LANES)
	return Color(rate, flow, 0.0, lanes)

## The coaches near the camera: their gutter edges, while they stand or creep.
func _fill_coaches(eye: Vector3, water: float) -> void:
	var n := 0
	var views = game.get("train_views") if game != null else null
	var world = game.get("world") if game != null else null
	if views is Dictionary and world != null:
		for id: String in views:
			var view = views[id]
			if view == null or not ("cars" in view): continue
			var t = world.trains.get(id)
			var speed: float = absf(float(t.speed)) if t != null else 0.0
			# Water leaves the gutters at any speed (until 7 December 2026 only while the train
			# stood or crept: a train running through a storm shed nothing). On the move the
			# air takes it back along the side (the shader, by each car's air) and fewer lanes
			# show: a moving gutter throws its water off in fewer, heavier places.
			var slow := lerpf(1.0, .55, smoothstep(1.0, 12.0, speed))
			var formation = view.get("formation")
			var cars: Array = view.cars
			if cars.is_empty(): continue
			# The whole train beyond reach: one look at its middle car.
			var middle = cars[cars.size() / 2]
			if middle is Node3D and (middle as Node3D).is_inside_tree():
				var m: Vector3 = (middle as Node3D).global_position
				if Vector2(m.x - eye.x, m.z - eye.z).length() > COACH_REACH + cars.size() * 12.5: continue
			for i in cars.size():
				var car = cars[i]
				if n >= MAX_COACH: break
				if not (car is Node3D) or not car.is_visible_in_tree(): continue
				var at: Vector3 = car.global_position
				if Vector2(at.x - eye.x, at.z - eye.z).length() > COACH_REACH + 13.0: continue
				var entry = formation[i] if formation is Array and i < formation.size() else null
				if not (entry is Dictionary):
					# A view without a formation (LHB, older views): the pitch from the spacing
					# of the cars either side; no mesh is visited (that was 3-4 ms a model).
					var other = cars[i + 1] if i + 1 < cars.size() else (cars[i - 1] if i > 0 else null)
					var pitch := 23.5
					if other is Node3D and (other as Node3D).is_inside_tree():
						var o: Vector3 = (other as Node3D).global_position
						pitch = clampf(Vector2(o.x - at.x, o.z - at.z).length(), 12.0, 27.0)
					entry = {model = "", pitch = pitch}
				# A model whose water is simulated (game/weather_body_water.gd) sheds it from its own
				# lower edge and its own gutter's spouts: no streams from its roof edge or corners here
				# (a Vande Bharat has no gutter: the user rejected streams hanging off its roof; an
				# ICF's spouts are the layer's, where the gutter really ends), nor over the doors.
				var layer := not keeps_roof_streams(str(entry.get("model", "")), _streams_kept)
				if layer: continue
				var box: Array = _box_of(car, entry)
				if box.is_empty(): continue
				n = _coach(car, box, n, water, slow, layer)
	coach_count = n
	coach_mm.visible_instance_count = n

## False for a model with a measured shape for the simulated body water
## (game/train_body_profiles.gd), unless its profile asks to keep these streams (`roof_streams`
## true). `cache`: model key -> the answer.
static func keeps_roof_streams(model: String, cache: Dictionary) -> bool:
	if model == "": return true
	if not cache.has(model):
		var shape: Dictionary = preload("res://game/train_body_profiles.gd").of(model)
		cache[model] = shape.is_empty() or bool(shape.get("roof_streams", false))
	return cache[model]
var _streams_kept := {}

## Driving cars and locomotives with a sloping nose: metres from the end of the body (at the cab,
## -z in the model) to where the full-height roof and its gutter begin. Measured from the cab
## eyes (game/cab_glass.gd): the roof is at full height about a metre behind the driver's head.
const NOSES := {"vb_dtc": 3.3, "ab2_wap5": 2.6, "ir_wap5": 2.4}

## Gutters along both cantrails and pouring corners.
## `layer`: the car's water is the simulated layer's: nothing from here.
func _coach(car: Node3D, box: Array, n: int, water: float, slow: float, layer: bool = false) -> int:
	var xf := car.global_transform
	var along: Vector3 = box[0]; var half_length: float = box[1]; var half_width: float = box[2]; var gutter: float = box[3]
	var centre: Vector3 = box[4]
	var across := Vector3.UP.cross(along).normalized()
	# A sloping nose (the cab end, -z in the model) has no gutter: the roof falls away there and
	# a gutter at roof height would pour from the air in front of the windscreen.
	var nose: float = box[6] if box.size() > 6 else 0.0
	# Only a coach with a rain gutter (ICF and its kin) carries its roof's water to spouts at the
	# corners. A Vande Bharat, an LHB coach and the locomotives have none, and their ends round
	# off in plan and in the roof: a spout at the corner of the box hung in the air beyond the
	# curve (the user, 8 December 2026: "it still falls from above the curved end of the body").
	# Their water leaves along the straight of the side only, short of the rounded ends.
	var guttered: bool = box.size() > 7 and box[7]
	var reach := .94 if guttered else .86
	var start := -half_length * reach if nose <= 0.0 else -(half_length - maxf(nose, half_length * (1.0 - reach)))
	for side: float in [-1.0, 1.0]:
		var out: Vector3 = xf.basis * (across * side)
		var air: Vector3 = car.get_meta("train_air", Vector3.ZERO)
		var a: Vector3 = xf * (centre + along * start + across * side * half_width + Vector3.UP * gutter)
		var b: Vector3 = xf * (centre + along * half_length * reach + across * side * half_width + Vector3.UP * gutter)
		var fall := gutter + .45
		if not layer: n = _segments(coach_mm, n, MAX_COACH, a, b, out, fall, Edges.CANTRAIL, water, slow, air)
		if guttered and not layer:
			for end: Vector3 in [a, b]:
				n = _segments(coach_mm, n, MAX_COACH, end, end, out, fall, Edges.SPOUT, water * .7, slow, air)
		# (The door mouldings' streams go too where the water is the layer's: its lab says so,
		# the layer's own falling water already leaves the body over the doorways.)
		if box.size() > 5 and box[5] and not layer:
			# The drip mouldings over the doors near each end (ICF, LHB: 1.3 m in from the
			# end, 0.9 m wide, at the top of the doorway): short streams in heavy rain.
			for end in [-1.0, 1.0]:
				if end < 0.0 and nose > 0.0: continue
				var door: Vector3 = centre + along * end * (half_length - 1.3) + across * side * (half_width + .04) + Vector3.UP * 3.05
				n = _segments(coach_mm, n, MAX_COACH, xf * (door - along * .45), xf * (door + along * .45), out, 3.25, Edges.EAVE, water * .8, slow, air)
	return n

## A car's body from its place in the formation (game/ported_train_view.gd: the model and
## its pitch, buffer to buffer), with Indian Railways' standard dimensions: 3.25 m wide,
## the rain gutter 3.36 m over the rail on coaches, 3.8 m on locomotives (rail top .5 in
## a car's frame, length along z). Free: no mesh is visited.
## The sixth entry: how far the sloping nose reaches back from the cab end (NOSES), 0 for none.
func _box_of(_car: Node3D, entry: Dictionary) -> Array:
	if float(entry.get("pitch", 0.0)) <= 8.0: return []
	var model := str(entry.get("model", ""))
	var loco := model in preload("res://sim/stock/ported_stock.gd").LOCOMOTIVES
	var edge: Array = roof_edge(model, loco)
	return [Vector3.BACK, float(entry.pitch) * .5 - .7, float(edge[0]) + .015, float(edge[1]), Vector3.ZERO, not loco and not model.begins_with("vb_"), float(NOSES.get(model, 0.0)), guttered(model, loco)]

## Does the model have a rain gutter (to corner spouts)? A model with a measured shape for the
## simulated water (game/train_body_profiles.gd) has one when its profile says so: the LHB-bodied
## ir_ cars (Tejas to the double-decker) have none, though they were counted as ICF kin. (A Vande
## Bharat's plug doors have no drip moulding either: no door streams on it, above.)
static var _gutters := {}
static func guttered(model: String, loco: bool) -> bool:
	if not _gutters.has(model):
		var shape: Dictionary = preload("res://game/train_body_profiles.gd").of(model) if model != "" else {}
		_gutters[model] = shape.has("gutter") if not shape.is_empty() else (model.begins_with("icf_") or model.begins_with("ab2_") or (model.begins_with("ir_") and not loco and not model.begins_with("ir_emu") and not model.begins_with("ir_memu") and not model.begins_with("ir_demu")))
	return _gutters[model]

## Where the water leaves each model's roof: the half-width of its side and the height where the
## side ends and the roof's curve begins, in the car's frame (measured from the models by
## tools/measure_gutters.gd, 8 December 2026). Until then every coach had its edge 3.86 m up and
## 1.62 m out: over an ICF or a Vande Bharat that is in the air beside the curve of the roof, and
## the streams hung clear of the body (the user: "they are detached from the body").
const GUTTERS := {"wap7": [1.61, 3.70], "vb_dtc": [1.64, 3.40], "wag12b_a": [1.54, 3.80], "wag12b_b": [1.54, 3.80], "wag9": [1.52, 3.80],
	"icf_1a": [1.643, 3.385], "lhb_2s": [1.60, 3.70], "ab2_sl": [1.59, 3.70], "ab2_wap5": [1.60, 3.80], "ir_wap4": [1.48, 4.00], "ir_wap5": [1.60, 3.70],
	"ir_wdm3d": [1.58, 3.40], "ir_wdm3a": [1.58, 3.40], "ir_wdp4": [1.54, 4.10], "ir_tejas_cc": [1.59, 3.70], "ir_ddeck": [1.54, 3.40],
	"ir_emu_dmc": [1.78, 3.50], "ir_memu_dmc": [1.58, 3.50], "ir_demu_dpc": [1.58, 3.50]}
## A model's own entry, else its family's (vb_mc as vb_dtc, lhb_3a as lhb_2s, ir_pantry as ir_tejas_cc).
const GUTTER_FAMILIES := {"vb_": "vb_dtc", "icf_": "icf_1a", "lhb_": "lhb_2s", "ab2_": "ab2_sl", "ir_wdp4": "ir_wdp4", "ir_": "ir_tejas_cc"}
static func roof_edge(model: String, loco: bool) -> Array:
	if GUTTERS.has(model): return GUTTERS[model]
	for prefix: String in GUTTER_FAMILIES:
		if model.begins_with(prefix): return GUTTERS[GUTTER_FAMILIES[prefix]]
	return [1.60, 4.0 if loco else 3.6]

