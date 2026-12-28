extends Node3D
## Everything getting wet (docs/wet-weather.md, night of 7-8 Dec 2026). Presentation only:
## reads game/weather_state.gd, never the railway or the timetable.
## - Writes the surface shaders' globals each frame: `weather_wetness` and `weather_water`
##   (standing water, rain rate, the floating origin for world-stable puddles and ripples),
##   read by game/shaders/weather_wet.gdshaderinc and game/shaders/train_wet.gdshaderinc.
## - Drives the drips and runoff near the camera (game/weather_drips.gd).
## - Drives the simulated water on the bodies of the trains near the camera
##   (game/weather_body_water.gd) and the air past their cars (game/weather_train_water.gd).
## Made by game/geographic_world.gd build(), so the game and tools/look.gd both have it.
## TRAIN_GAME_WET=<wetness>,<puddles>,<rain> (each 0..1) overrides the weather for tests and
## pictures, whatever weather_state.gd says.
## TRAIN_GAME_WET_AB=<seconds>: from that many seconds after the start, measure the GPU cost
## of all this in place: 12 rounds of 90 frames with everything here off, then on, printing
## WETAB lines (median GPU ms of each, the last 70 frames of every round).
const WeatherState := preload("res://game/weather_state.gd")
const Drips := preload("res://game/weather_drips.gd")
const Reflections := preload("res://game/weather_reflections.gd")
var wv
var drips
var ground
var reflections
var standing := preload("res://game/weather_standing.gd").new()   # people and trains beside a wet floor
var train_water
var body_water
var override := Vector3(-1, -1, -1)
var _wet := -1.0
var _water := Vector4(-1, -1, -1, -1)
var _written := false
var _materials_wet := 0.0
var _materials_held := 0.0
var _ab_start := -1.0
var _ab_frames := 0
var _ab := {off = [], on = []}
var _ab_timing
var _cpu_usec := []         # main-thread cost of each frame's _process while measuring
var _cpu_on := []           # the same, the frames of the "on" rounds only
var _ab_off := false
## The scenery's plain (StandardMaterial3D) finishes the shaders above do not cover:
## platform copings and bridges (concrete), masonry, painted steel, the overhead line.
## Porosity 0 (paint, steel) .. 1 (raw concrete, gravel), as weather_wet.gdshaderinc.
const STANDARD := {concrete = .65, bridge_masonry = .6, road_shoulder = .75, ballast = .5, station_drain = .5,
	station_white = .35, paint = .3, sign = .1, station_fence = .1, metal = .1, siding_steel = .15,
	bridge_steel = .1, bridge_steel_blue = .1, bridge_steel_dark = .1, ohe_steel = .55, wire = .05}

const WeatherGround := preload("res://game/weather_ground.gd")
const Soak := preload("res://game/weather_soak.gd")

static func attach(world_view, parent: Node) -> Node:
	var node: Node = load("res://game/weather_wet.gd").new()
	node.wv = world_view
	parent.add_child(node)
	return node

func _ready() -> void:
	name = "WeatherWet"
	var forced := OS.get_environment("TRAIN_GAME_WET")
	if not forced.is_empty():
		var parts := forced.split(",")
		override = Vector3(parts[0].to_float(), parts[min(1, parts.size() - 1)].to_float(), parts[min(2, parts.size() - 1)].to_float())
	if OS.has_environment("TRAIN_GAME_WET_AB"):
		_ab_start = OS.get_environment("TRAIN_GAME_WET_AB").to_float()
		_ab_timing = preload("res://game/render_telemetry.gd").new()
	# The ground water map (game/weather_ground.gd): wetness, soil, standing water and rain place by place.
	ground = preload("res://game/weather_ground.gd").new()
	ground.wv = wv
	ground.override = override
	add_child(ground)
	drips = Drips.new()
	drips.wv = wv
	add_child(drips)
	reflections = Reflections.new()
	reflections.wv = wv
	add_child(reflections)
	train_water = preload("res://game/weather_train_water.gd").new()
	add_child(train_water)
	body_water = preload("res://game/weather_body_water.gd").new()
	body_water.wv = wv
	body_water.train_water = train_water
	add_child(body_water)

## The `weather_water` global: standing water, rain rate, the floating origin's x and z.
func water_global() -> Vector4:
	var s := state()
	var origin: Vector3 = wv.coordinate_origin if wv != null else Vector3.ZERO
	return Vector4(s.y, s.z, origin.x, origin.z)

## (wetness, puddles, rain) now.
func state() -> Vector3:
	if override.x >= 0.0: return override
	return Vector3(WeatherState.wetness, WeatherState.puddles, WeatherState.rain)

func _process(delta: float) -> void:
	var began := Time.get_ticks_usec()
	_step(delta)
	if _ab_start >= 0.0 and _ab_frames > 0:
		_cpu_usec.append(Time.get_ticks_usec() - began)
		if not _ab_off: _cpu_on.append(Time.get_ticks_usec() - began)

func _step(delta: float) -> void:
	var s := state()
	if _ab_start >= 0.0: s = _measure(s)
	# Until weather_state.gd is driven, the old weather presets (game/weather.gd) own
	# weather_wetness; this writes it once anything here is wet, and back to dry after.
	if s.x != _wet and (s.x > 0.0 or _written or override.x >= 0.0):
		RenderingServer.global_shader_parameter_set("weather_wetness", s.x)
		_wet = s.x; _written = s.x > 0.0
	var water := water_global()
	if water != _water:
		RenderingServer.global_shader_parameter_set("weather_water", water)
		_water = water
	if drips.game == null: drips.game = _game()
	reflections.game = drips.game
	if drips.game != null: ground.game = drips.game
	drips.update(delta, s.z, s.x, WeatherState.wind)
	reflections.update(delta, s.x)
	standing.wv = wv; standing.game = drips.game
	standing.update(delta, s.x, get_viewport().get_camera_3d())
	train_water.game = drips.game
	# (The body water first: in dry weather it takes its mark off the cars before the air is reset.)
	body_water.game = drips.game
	body_water.update(delta, s.z, s.x)
	train_water.update(delta, s.x)
	# (What the soil holds under the camera stands for what brick, concrete and laterite hold.)
	var held := smoothstep(.40, .95, WeatherGround.here.g) if s.x > 0.0 or _materials_held > 0.0 else 0.0
	if absf(s.x - _materials_wet) > .02 or absf(held - _materials_held) > .02 or (s.x == 0.0 and held == 0.0 and _materials_wet + _materials_held > 0.0):
		_materials_held = held
		_materials_wet = s.x
		wet_standard_materials(wv.get("materials") if wv != null else null, s.x, held)
		Soak.update(s.x, held)

## Wets (or dries back, at 0) the plain scenery materials: darker by their porosity, glossier.
## Their dry values are kept on each material the first time.
static func wet_standard_materials(materials, wet: float, held := 0.0) -> void:
	if not (materials is Dictionary): return
	for key: String in STANDARD:
		var m = materials.get(key)
		if not (m is StandardMaterial3D): continue
		Soak.apply(m, STANDARD[key], wet, held)

## The A/B measurement (TRAIN_GAME_WET_AB): returns the state to show this frame.
func _measure(s: Vector3) -> Vector3:
	if Time.get_ticks_msec() * .001 < _ab_start: return s
	var rid := get_viewport().get_viewport_rid()
	if _ab_frames == 0: RenderingServer.viewport_set_measure_render_time(rid, true)
	var round_index := _ab_frames / 90
	var off := round_index % 2 == 0
	_ab_off = off
	if _ab_frames % 90 >= 20:
		var gpu: float = _ab_timing.sample(rid).x
		if gpu > 0.0: (_ab.off if off else _ab.on).append(gpu)
	_ab_frames += 1
	if round_index >= 24:
		for key in ["off", "on"]: (_ab[key] as Array).sort()
		var a: Array = _ab.off; var b: Array = _ab.on
		_cpu_usec.sort()
		_cpu_on.sort()
		if not _cpu_on.is_empty():
			print("WETAB main thread, wet frames only: median %.3f ms, p99 %.3f ms, max %.3f ms" % [_cpu_on[_cpu_on.size() / 2] * .001, _cpu_on[int(_cpu_on.size() * .99)] * .001, _cpu_on[-1] * .001])
		if not _cpu_usec.is_empty():
			print("WETAB main thread: median %.3f ms, p99 %.3f ms, max %.3f ms a frame; worst parts: drips pick %.2f write %.2f coaches %.2f, reflections pick %.2f write %.2f standing %.2f, body water update %.2f build %.2f (%s)" % [_cpu_usec[_cpu_usec.size() / 2] * .001, _cpu_usec[int(_cpu_usec.size() * .99)] * .001, _cpu_usec[-1] * .001,
				drips.timing.pick, drips.timing.write, drips.timing.coaches, reflections.timing.pick, reflections.timing.write, standing.timing, body_water.timing.update, body_water.timing.build, body_water.report()])
		if not a.is_empty() and not b.is_empty():
			print("WETAB gpu off %.2f ms (p90 %.2f)  on %.2f ms (p90 %.2f)  +%.2f ms  draws %d  primitives %d  drips %d+%d  reflections %d" % [
				a[a.size() / 2], a[int(a.size() * .9)], b[b.size() / 2], b[int(b.size() * .9)], float(b[b.size() / 2]) - float(a[a.size() / 2]),
				RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
				RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
				drips.static_count, drips.coach_count, reflections.shown])
		_ab_start = -1.0
		return s
	return Vector3.ZERO if off else s

func _game() -> Object:
	var scene := get_tree().current_scene if is_inside_tree() else null
	if scene != null and "train_views" in scene and "world" in scene: return scene
	return null
