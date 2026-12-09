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
## A third MultiMesh draws the water that reads from afar (game/shaders/weather_eave_sheet.gdshader):
## curtains off unguttered eaves in steady rain and a downpour, gutters brimming over, ropes out
## of spouts and downpipe shoes, and where each lands a bed of churned water and spray; station
## edges within SHEET_REACH.
const Edges := preload("res://game/weather_drip_edges.gd")
const WeatherState := preload("res://game/weather_state.gd")
const WeatherGround := preload("res://game/weather_ground.gd")
const SHADER := preload("res://game/shaders/weather_drip.gdshader")
const SHEET_SHADER := preload("res://game/shaders/weather_eave_sheet.gdshader")
const SHEET_REACH := 140.0  # metres from the camera: curtains, ropes and their splashes
const MAX_SHEET := 560
const SHEET_COLUMNS := 8    # the sheet mesh's columns along a segment (a car's roof cuts the fall per column)
const SHEET_ROWS := 12      # its rows down the fall
const MAX_CARS := 24
const LANES := 48          # drip lanes a segment can carry
const DROPS := 4           # drop quads a lane can have in flight
const SEGMENT := 8.0       # metres, the longest segment
const REACH := 48.0        # metres from the camera: station edges
const MAX_STATIC := 480
const WRITE_SLICE := 24     # station segments written a frame (each a renderer call: 96 a frame cost 2.5 ms)
const COACH_REACH := 45.0
const MAX_COACH := 160
## Spacing of the lanes along an edge (metres), drips a second per lane in steady rain,
## and how readily the kind turns to streams, by Edges kind.
const SPACING := [.18, .21, 1.0, .55, .45, .55, 1.0]
const RATE := [1.1, 1.3, 3.0, .45, .55, .45, 3.0]
const POURS := [1.0, 1.15, 1.0, .25, .45, .25, 1.0]
## The roof an edge drains when its builder gave none (square metres a metre of edge; a spout's
## or shoe's in all), by Edges kind.
const CATCHMENT := [2.5, 3.0, 20.0, 1.5, 0.0, 4.0, 100.0]
var wv                     # game/geographic_world.gd (coordinate_origin, station_is_present)
var game                   # the running game (train_views, world), when there is one
var material: ShaderMaterial
var static_mm: MultiMesh
var coach_mm: MultiMesh
var sheet_mm: MultiMesh
var umbrellas              # game/weather_umbrellas.gd: people in the rain
var _sheets_off := false
var _ab_start := -1.0
var _clock_was := -1.0
var _snap_until := 0
var _log := OS.has_environment("TRAIN_GAME_STATION_LOG")   # STATIONLOG lines every 2 s
var _log_at := 0
var _sheet_water := 0.0       # the runoff now: curtains, ropes and splashes follow it (never the tail's drips)
var _sheet_scanned := -1.0
var _scanned_forward := Vector3.ZERO
var _umbrella_us := 0
var _task := -1             # the worker's pick (_pick), -1 when none is running
var _job_result := {}
var _ab_frame := 0
var _ab := {off = [], on = []}
var sheet_material: ShaderMaterial
var sheet_count := 0
var _sheet_pending: Array = []
var _sheet_written := 0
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
	sheet_material = ShaderMaterial.new()
	sheet_material.shader = SHEET_SHADER
	sheet_mm = _multimesh(mesh_of_sheet(), MAX_SHEET, "StationSheets", sheet_material)
	sheet_mm.visible_instance_count = 1
	# TRAIN_GAME_STATION_SHEETS=0: no curtains, ropes or splashes (the drip lanes stay).
	# TRAIN_GAME_STATION_AB=<seconds>: from then, 12 rounds of 90 frames alternately with the
	# sheets, the drip lanes and the umbrellas hidden and shown; prints STATIONAB (GPU median).
	if OS.get_environment("TRAIN_GAME_STATION_SHEETS") == "0": _sheets_off = true
	if OS.has_environment("TRAIN_GAME_STATION_AB"): _ab_start = OS.get_environment("TRAIN_GAME_STATION_AB").to_float()
	umbrellas = preload("res://game/weather_umbrellas.gd").new()
	umbrellas.wv = wv
	add_child(umbrellas)
	# Draw one folded-away instance for the first frames, so the drips' pipeline is compiled
	# at load and not when the first drop falls (a one-off stall of about 60 ms, Ernakulam).
	static_mm.visible_instance_count = 1
	_warm_frames = 4

func _exit_tree() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1

func _multimesh(mesh: ArrayMesh, count: int, label: String, override: Material = null) -> MultiMesh:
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
	node.material_override = override if override != null else material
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

## After the rain: the eaves go on dripping, ever more slowly, for some minutes (water held in
## the corrugations, the tiles' laps and the gutters), never a flow: a few slow drips a lane
## (lane_data at under .12), none once the surfaces have dried. Rises only with real rain.
const TAIL := .12
const TAIL_FADE := 400.0
var _tail := 0.0
func drip_tail(delta: float, rain: float, wet: float) -> float:
	if rain > .2: _tail = TAIL
	else: _tail *= exp(-maxf(delta, 0.0) / TAIL_FADE)
	if wet < .15: _tail = minf(_tail, wet * .5)
	if _tail < .021: _tail = 0.0
	return _tail

## `rain` 0..1 and `wet` 0..1 from game/weather_wet.gd; `wind` world x/z metres a second.
func update(delta: float, rain: float, wet: float, wind: Vector2) -> void:
	var began := Time.get_ticks_usec()
	_update(delta, rain, wet, wind)
	var spent := Time.get_ticks_usec() - began
	# (The 2-second log line after the timing: printing to the console takes milliseconds.)
	if _log and Time.get_ticks_msec() > _log_at:
		_log_at = Time.get_ticks_msec() + 2000
		var cam3 := get_viewport().get_camera_3d() if is_inside_tree() else null
		if cam3 != null: print("STATIONLOG ground at the camera %s" % [WeatherGround.at(Vector2(cam3.global_position.x, cam3.global_position.z))])
		print("STATIONLOG rain %.2f runoff %.2f sheet water %.2f scanned %.2f sheets %d drips %d detail %.2f map %s clock %.0f" % [rain, _runoff, _sheet_water, _sheet_scanned, sheet_count, static_count, WeatherGround.detail, not WeatherGround.published().is_empty(), _clock_was])
	if _log and spent > 1000:
		print("STATIONSLOW %.2f ms (umbrellas %.2f, sheets %d/%d written, lanes %d/%d, pick running %s)" % [spent * .001, _umbrella_us * .001, _sheet_written, _sheet_pending.size(), _written_static, _pending.size(), _task >= 0])
	# Nothing to show: the nodes hidden outright, not only drawing no instances (review: a dry
	# spell still cost something).
	if _ab_start < 0.0:
		for mm_node in get_children():
			if mm_node is MultiMeshInstance3D: mm_node.visible = mm_node.multimesh.visible_instance_count > 0

func _update(delta: float, rain: float, wet: float, wind: Vector2) -> void:
	_rain = rain; _wet = wet
	if _warm_frames > 0:
		_warm_frames -= 1
		if _warm_frames == 0 and static_count == 0: static_mm.visible_instance_count = 0
		if _warm_frames == 0 and sheet_count == 0: sheet_mm.visible_instance_count = 0
	var u0 := Time.get_ticks_usec()
	if umbrellas != null and wv != null and wv.get("world") != null: umbrellas.update(delta, rain)
	_umbrella_us = Time.get_ticks_usec() - u0
	if _ab_start >= 0.0: _measure_ab()
	# The roofs drain in railway time (fast-forward drains them faster), and a
	# jump of the clock (a time skip, a picture tool setting the clock) takes the rain as it is
	# then: water off roofs follows the rain now (review, 9 Dec 2026: ropes and a landing band
	# were still there ten minutes after the rain, the runoff draining in real seconds).
	var step := delta
	var clock: float = wv.world.clock_seconds() if wv != null and wv.get("world") != null and wv.world != null else -1.0
	if clock >= 0.0:
		if _clock_was >= 0.0:
			step = clock - _clock_was
			# (A clock standing still, a paused game or a picture tool, drains in real time.)
			if step == 0.0: step = delta
			elif step < 0.0 or step > 30.0:
				# The weather at the new clock arrives a frame or two later: follow it for 2 s.
				_snap_until = Time.get_ticks_msec() + 2000; step = 0.0
		_clock_was = clock
	if Time.get_ticks_msec() < _snap_until:
		_runoff = rain; _tail = TAIL if rain > .2 else 0.0
	var flowing := runoff(step, rain, wet)
	var water := maxf(flowing, drip_tail(step, rain, wet))
	_sheet_water = flowing
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	if water < .02 or camera == null:
		if static_count > 0 or coach_count > 0 or sheet_count > 0:
			static_count = 0; coach_count = 0; sheet_count = 0
			static_mm.visible_instance_count = 0; coach_mm.visible_instance_count = 0; sheet_mm.visible_instance_count = 0
			_scanned_at = Vector3(INF, 0, INF); _pending = []; _written_static = 0
			_sheet_pending = []; _sheet_written = 0
			pour = {}
		return
	material.set_shader_parameter("wind", wind)
	_passing_trains(camera.global_position)
	# The sky's light on a drop: faint grey by day, nothing at night (lamps light them then).
	var night := 1.0
	if wv != null and wv.get("day_night") != null and wv.day_night.state.has("night"): night = float(wv.day_night.state.night)
	# The sheets by the clock's night: under a storm's gloom the lamps come on (state.night rises)
	# but the falling water is still lit by the grey daylight.
	var clock_night := night
	if wv != null and wv.get("day_night") != null and wv.day_night.state.has("clock_night"): clock_night = float(wv.day_night.state.clock_night)
	material.set_shader_parameter("sky_glint", Vector3(.30, .32, .35) * (1.0 - night) * .5)
	material.set_shader_parameter("brightness", clampf(water * 2.5, 0.0, 1.0))
	sheet_material.set_shader_parameter("wind", wind)
	sheet_material.set_shader_parameter("gust", WeatherState.gust)
	sheet_material.set_shader_parameter("daylight", 1.0 - clock_night)
	# The sheets' amounts were worked out at the last pick: scaled by the runoff now against
	# then, so they thin out between picks, and nothing at all under 2 %.
	sheet_material.set_shader_parameter("brightness", 0.0 if _sheet_water < .02 else clampf(_sheet_water / maxf(_sheet_scanned, .02), 0.0, 1.0))
	var origin: Vector3 = wv.coordinate_origin if wv != null else Vector3.ZERO
	var eye := camera.global_position
	# Station edges: picked again only after 8 m of camera movement (48 m reach), a new
	# station's edges or a change in the rain; then written out a slice a frame (WRITE_SLICE).
	var looking := -camera.global_basis.z
	if eye.distance_to(_scanned_at) > 8.0 or looking.dot(_scanned_forward) < .966 or Edges.revision != _scanned_revision or absf(water - _scanned_water) > .04 or absf(_sheet_water - _sheet_scanned) > maxf(.03, _sheet_scanned * .15):
		if _task < 0:
			# The pick runs on a worker (at 30 m/s it came every quarter second and cost
			# milliseconds on the main thread: review, 9 Dec 2026); its result is written out a
			# slice a frame when it is in.
			_scanned_at = eye; _scanned_revision = Edges.revision; _scanned_water = water; _sheet_scanned = _sheet_water
			_scanned_forward = looking
			var t0 := Time.get_ticks_usec()
			var detail: float = WeatherGround.detail
			var epic := detail >= 1.25
			var reach := SHEET_REACH if epic else (90.0 if detail >= .75 else 60.0)
			sheet_material.set_shader_parameter("reach", reach)
			sheet_material.set_shader_parameter("spray", 1.0 if detail >= .75 else 0.0)
			var half_view := deg_to_rad(camera.fov * .5) * maxf(1.0, get_viewport().get_visible_rect().size.aspect())
			var job := {eye = eye, origin = origin, water = water, sheet_water = _sheet_water, rain = _rain, detail = detail,
				reach = reach, limit = MAX_SHEET if epic else (320 if detail >= .75 else 160), forward = looking,
				view_cos = cos(minf(half_view + deg_to_rad(25.0), PI)), sheets_off = _sheets_off}
			_job_result = {}
			_task = WorkerThreadPool.add_task(_pick.bind(job), false, "eave water pick")
			timing.pick = maxf(timing.pick, (Time.get_ticks_usec() - t0) * .001)
	if _task >= 0 and WorkerThreadPool.is_task_completed(_task):
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		_pending = _job_result.get("lanes", [])
		_sheet_pending = _job_result.get("sheets", [])
		pour = _job_result.get("pour", {})
		_written_static = 0; _sheet_written = 0
	if _written_static < _pending.size() or _written_static == 0:
		var t1 := Time.get_ticks_usec()
		_write_static()
		timing.write = maxf(timing.write, (Time.get_ticks_usec() - t1) * .001)
	if _sheet_written < _sheet_pending.size() or _sheet_written == 0:
		var t3 := Time.get_ticks_usec()
		_write_sheets()
		timing.write = maxf(timing.write, (Time.get_ticks_usec() - t3) * .001)
	var t4 := Time.get_ticks_usec()
	_sheet_cars(eye)
	timing.coaches = maxf(timing.coaches, (Time.get_ticks_usec() - t4) * .001)
	var t2 := Time.get_ticks_usec()
	_fill_coaches(eye, water)
	timing.coaches = maxf(timing.coaches, (Time.get_ticks_usec() - t2) * .001)

## The station segments near the camera, nearest first: [[transform, custom], ...].
## On a worker: both picks from a snapshot of what they need (no node is touched).
func _pick(job: Dictionary) -> void:
	var lanes := _static_segments(job.eye, job.origin, job.water, job.detail, job.sheets_off)
	var sheets := []
	var found_pour := {}
	if not job.sheets_off and job.sheet_water >= .02:
		var r := _sheet_segments(job)
		sheets = r[0]; found_pour = r[1]
	_job_result = {lanes = lanes, sheets = sheets, pour = found_pour}

func _static_segments(eye: Vector3, origin: Vector3, water: float, detail: float, sheets_off: bool) -> Array:
	var found := Edges.near(eye + origin, REACH)
	var at := eye + origin
	# Nearest first only when the pool could overflow (sorting through a callable is slow).
	if found.size() * 2 > MAX_STATIC:
		found.sort_custom(func(p, q): return Edges._distance_xz(at, p[0], p[1]) < Edges._distance_xz(at, q[0], q[1]))
	var out := []
	# Spouts and downpipe shoes pour as the sheets' ropes; their drip lanes only where the sheets
	# are off (their lanes' splashes lay white discs round a shoe, and the drips after the rain
	# kept them pouring: review, 9 Dec 2026).
	var ropes_drawn := not sheets_off and detail >= .25
	for edge: Array in found:
		if ropes_drawn and (edge[4] == Edges.SPOUT or edge[4] == Edges.SHOE): continue
		# Where the edge already pours as a curtain the drip lanes add only white dashes on top
		# (review: thick white bars with hard ends near, rows of dashes far): the curtain alone.
		if ropes_drawn and sheet_data(edge[4], water, float(edge[5]) if edge.size() > 5 else 0.0).r > .2: continue
		var a: Vector3 = edge[0] - origin; var b: Vector3 = edge[1] - origin
		var pieces := maxi(1, ceili(a.distance_to(b) / SEGMENT))
		for i in pieces:
			if out.size() >= MAX_STATIC: return out
			var p0 := a.lerp(b, float(i) / pieces); var p1 := a.lerp(b, float(i + 1) / pieces)
			var custom := lane_data(p0.distance_to(p1), edge[4], water, 1.0)
			if custom.a < 1.0: continue
			custom.b = fmod(absf(p0.x * 1.37 + p0.z * 3.11), 97.0)
			# Over the track bed: no splash where the drops land (the shader's negative seed).
			if edge[4] != Edges.TILES and edge[4] != Edges.SHOE and float(edge[3]) >= 5.5: custom.b = -custom.b - .01
			out.append([Transform3D(Basis(p1 - p0, Vector3(0, edge[3], 0), edge[2]), p0), custom])
	return out

func _measure_ab() -> void:
	if Time.get_ticks_msec() * .001 < _ab_start: return
	var rid := get_viewport().get_viewport_rid()
	if _ab_frame == 0: RenderingServer.viewport_set_measure_render_time(rid, true)
	var round_index := _ab_frame / 90
	var show := round_index % 2 == 1
	for child in get_children():
		if child is MultiMeshInstance3D: child.visible = show
	for child in umbrellas.get_children(): child.visible = show
	if _ab_frame % 90 >= 30:
		var gpu := RenderingServer.viewport_get_measured_render_time_gpu(rid)
		if gpu > 0.0: (_ab.on if show else _ab.off).append(gpu)
	_ab_frame += 1
	if round_index >= 12:
		var a: Array = _ab.off; var b: Array = _ab.on
		a.sort(); b.sort()
		if not a.is_empty() and not b.is_empty():
			print("STATIONAB gpu off %.3f ms on %.3f ms +%.3f ms (sheets %d drips %d umbrellas %d; main thread worst: pick %.2f write %.2f coaches+cars %.2f umbrellas %.2f ms)" % [a[a.size() / 2], b[b.size() / 2], float(b[b.size() / 2]) - float(a[a.size() / 2]), sheet_count, static_count, umbrellas.umbrella_mm.visible_instance_count, timing.pick, timing.write, timing.coaches, umbrellas.timing])
		_ab_start = -1.0
		for child in get_children():
			if child is MultiMeshInstance3D: child.visible = true
		for child in umbrellas.get_children(): child.visible = true

## The station segments for the curtains, ropes and splashes near the camera: [[[transform,
## custom], ...], pour], nearest first when the pool could overflow. On a worker (`job` from update()).
## By the graphics preset (WeatherGround.detail: 0 Performance, .5 Balanced, 1 High, 1.5 Epic):
## none on Performance, the near 60 m without spray on Balanced, 90 m on High, 140 m on Epic.
## (Cost, review 9 Dec 2026: 0.48 ms at Kottayam in a storm at 2560x1440 with 140 m on High.)
## Only what the camera can see, with room to turn (re-picked after a turn of 15 degrees).
func _sheet_segments(job: Dictionary) -> Array:
	var eye: Vector3 = job.eye; var origin: Vector3 = job.origin; var water: float = job.sheet_water
	if float(job.detail) < .25: return [[], {}]
	var limit: int = job.limit
	var forward: Vector3 = job.forward
	var view_cos: float = job.view_cos
	var found := Edges.near(eye + origin, job.reach)
	var at := eye + origin
	if found.size() * 4 > limit:
		found.sort_custom(func(p, q): return Edges._distance_xz(at, p[0], p[1]) < Edges._distance_xz(at, q[0], q[1]))
	var out := []
	var best := INF
	var found_pour := {}
	# The rain over each roof (the ground water map's rain now there), against the camera's: a
	# station beyond a shower's edge pours or stays dry as its own rain says.
	var here_rain: float = job.rain
	for edge: Array in found:
		var kind: int = edge[4]
		var load := water
		if not WeatherGround.published().is_empty():
			var local: float = WeatherGround.at(Vector2(edge[0].x - origin.x, edge[0].z - origin.z)).a
			load = clampf(water + (local - here_rain) * .9, 0.0, 1.0)
		var custom := sheet_data(kind, load, float(edge[5]) if edge.size() > 5 else 0.0)
		if custom.r <= 0.0: continue
		# Water from a shed's track-side eave (or the footbridge) lands on the track bed: there it
		# leaves only a darker wet strip and small splashes while it falls (the shader's kind + 10).
		if kind != Edges.TILES and kind != Edges.SHOE and float(edge[3]) >= 5.5: custom.a += 10.0
		var a: Vector3 = edge[0] - origin; var b: Vector3 = edge[1] - origin
		# Far edges in longer pieces (fewer instances; their threads are drawn as their mean there).
		var piece_m := SEGMENT if Edges._distance_xz(eye, a, b) < 40.0 else SEGMENT * 3.0
		var pieces := 1 if a.distance_to(b) < .01 else maxi(1, ceili(a.distance_to(b) / piece_m))
		for i in pieces:
			if out.size() >= limit: return [out, found_pour]
			var p0 := a.lerp(b, float(i) / pieces); var p1 := a.lerp(b, float(i + 1) / pieces)
			var mid := (p0 + p1) * .5 - Vector3(0, float(edge[3]) * .5, 0)
			var to_mid := mid - eye
			if forward != Vector3.ZERO and to_mid.length() > 10.0 + p0.distance_to(p1) * .5 and to_mid.normalized().dot(forward) < view_cos: continue
			var seg := p1 - p0
			# A rope's strip is turned to the camera in the shader; its basis x only has to be unit.
			if seg.length() < .01: seg = (edge[2] as Vector3).cross(Vector3.UP).normalized() * .1
			custom.b = fmod(absf(p0.x * 1.37 + p0.z * 3.11), 97.0)
			out.append([Transform3D(Basis(seg, Vector3(0, edge[3], 0), edge[2]), p0), custom])
			# The nearest pouring water, for the sound (weather_audio.gd may read `pour`).
			var near_point := p0 if seg.length() < .2 else Geometry3D.get_closest_point_to_segment(eye, p0, p1)
			var d := Vector2(near_point.x - eye.x, near_point.z - eye.z).length() / maxf(custom.r, .05)
			if d < best:
				best = d
				found_pour = {at = near_point - Vector3(0, float(edge[3]) * .5, 0), amount = custom.r, rope = custom.a == 2.0, distance = Vector2(near_point.x - eye.x, near_point.z - eye.z).length()}
	return [out, found_pour]

## The pouring water nearest the camera, weighted by how much pours (for the sound): {at: scene
## position halfway down the fall, amount 0..1, rope: a spout or shoe, distance m}; empty if none.
## Updated with each pick (every 8 m of camera movement or change in the rain).
static var pour := {}

## A segment's sheet data (weather_eave_sheet.gdshader INSTANCE_CUSTOM): amount, the speed the
## water leaves the edge, seed (filled in by the caller), the shader's kind (0 sheet eave, 1 tile
## eave, 2 rope, 3 gutter brimming over). Amount 0: nothing drawn. `water` the runoff 0..1;
## `catchment` the roof that drains there (0: the kind's usual, CATCHMENT).
## Light rain: nothing (the drips are the drips); steady rain: sparse bead threads off an
## unguttered eave; heavy: a bead curtain; a downpour: a broken sheet. Gutters hold until a
## downpour, then brim over in patches; spouts and shoes run from a shower on.
static func sheet_data(kind: int, water: float, catchment: float) -> Color:
	var catch: float = catchment if catchment > 0.0 else float(CATCHMENT[kind])
	var usual: float = maxf(float(CATCHMENT[kind]), .01)
	# A bigger roof brings the same edge to a heavier flow sooner (and a smaller one later).
	var load := water * clampf(pow(catch / usual, .35), .7, 1.4)
	match kind:
		Edges.EAVE, Edges.TILES:
			var amount := smoothstep(.28, .96, load)
			return Color(amount, .35 + amount * .8, 0.0, 0.0 if kind == Edges.EAVE else 1.0)
		Edges.GUTTER:
			# Platform gutters are small for a monsoon and half choked with leaves: they brim
			# over in patches from heavy rain, along most of their length in a downpour.
			# (Review 2: along the big stations' long eaves there must be a line of falling water
			# in steady rain too: the lip beads from a steady shower.)
			return Color(smoothstep(.32, .92, load) * .9, .5, 0.0, 3.0)
		Edges.EDGE:
			return Color(smoothstep(.85, 1.0, load) * .3, .25, 0.0, 0.0)
		Edges.SPOUT:
			return Color(clampf((load - .12) * 1.4, 0.0, 1.0), .6 + load * .8, 0.0, 2.0)
		Edges.SHOE:
			return Color(clampf((load - .06) * 1.6, 0.0, 1.0), .9 + load * 1.3, 0.0, 2.0)
	return Color(0, 0, 0, 0)

## Writes the next slice of the pending sheet segments.
func _write_sheets() -> void:
	var end := mini(_sheet_pending.size(), _sheet_written + WRITE_SLICE)
	for i in range(_sheet_written, end):
		sheet_mm.set_instance_transform(i, _sheet_pending[i][0])
		sheet_mm.set_instance_custom_data(i, _sheet_pending[i][1])
	_sheet_written = maxi(end, 1)
	sheet_count = end
	sheet_mm.visible_instance_count = end

## The cars near the camera, for the sheets' fall: water over a car lands on its roof.
var _car_boxes := PackedVector4Array()
var _car_dirs := PackedVector2Array()
func _sheet_cars(eye: Vector3) -> void:
	_car_boxes.resize(MAX_CARS); _car_dirs.resize(MAX_CARS)
	var n := 0
	var views = game.get("train_views") if game != null else null
	if views is Dictionary:
		for id in views:
			var view = views[id]
			if view == null or not ("cars" in view): continue
			var formation = view.get("formation")
			var cars: Array = view.cars
			for i in cars.size():
				if n >= MAX_CARS: break
				var car = cars[i]
				if not (car is Node3D) or not (car as Node3D).is_visible_in_tree(): continue
				var xf: Transform3D = (car as Node3D).global_transform
				if Vector2(xf.origin.x - eye.x, xf.origin.z - eye.z).length() > SHEET_REACH + 15.0: continue
				var entry = formation[i] if formation is Array and i < formation.size() else null
				var model := str(entry.get("model", "")) if entry is Dictionary else ""
				var pitch: float = float(entry.get("pitch", 23.5)) if entry is Dictionary else 23.5
				var loco := model in preload("res://sim/stock/ported_stock.gd").LOCOMOTIVES
				var roof: Vector3 = xf * Vector3(0, float(roof_edge(model, loco)[1]) + .5, 0)
				var along := Vector3(xf.basis.z.x, 0, xf.basis.z.z).normalized()
				_car_boxes[n] = Vector4(xf.origin.x, roof.y, xf.origin.z, maxf(pitch * .5 - .3, 4.0))
				_car_dirs[n] = Vector2(along.x, along.z)
				n += 1
	sheet_material.set_shader_parameter("car_count", n)
	sheet_material.set_shader_parameter("cars", _car_boxes)
	sheet_material.set_shader_parameter("car_dir", _car_dirs)

## The sheet mesh: part 0 the falling water (SHEET_COLUMNS + 1 columns by SHEET_ROWS + 1 rows),
## part 1 the bed where it lands, part 2 the spray over it. UV = (along 0..1, down / across / up
## 0..1), UV2.x = the part.
static func mesh_of_sheet() -> ArrayMesh:
	var verts := PackedVector3Array(); var uv := PackedVector2Array(); var uv2 := PackedVector2Array()
	var index := PackedInt32Array()
	for part in 3:
		var rows := SHEET_ROWS if part == 0 else 1
		var base := verts.size()
		for r in rows + 1:
			for c in SHEET_COLUMNS + 1:
				var u := float(c) / SHEET_COLUMNS; var v := float(r) / rows
				verts.append(Vector3(u, -v, float(part)))
				uv.append(Vector2(u, v)); uv2.append(Vector2(part, 0))
		for r in rows:
			for c in SHEET_COLUMNS:
				var i := base + r * (SHEET_COLUMNS + 1) + c
				index.append_array([i, i + 1, i + SHEET_COLUMNS + 2, i, i + SHEET_COLUMNS + 2, i + SHEET_COLUMNS + 1])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts; arrays[Mesh.ARRAY_TEX_UV] = uv; arrays[Mesh.ARRAY_TEX_UV2] = uv2
	arrays[Mesh.ARRAY_INDEX] = index
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.custom_aabb = AABB(Vector3(-1e4, -1e4, -1e4), Vector3(2e4, 2e4, 2e4))
	return mesh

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
	if kind == Edges.SPOUT or kind == Edges.SHOE:
		flow = clampf(water * 2.2, .25, 1.0) * slow
	# A coach's gutter carries ordinary rain to its corners; in a cloudburst it overflows
	# along its length (the user, 7 December 2026: "at Storm levels, it should show as streams
	# of water falling of train edges").
	if kind == Edges.CANTRAIL:
		flow = maxf(flow, smoothstep(.78, .98, water) * slow)
	var lanes := 1.0 if kind == Edges.SPOUT or kind == Edges.SHOE else clampf(roundf(length / float(SPACING[kind]) * density), 0.0, LANES)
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

