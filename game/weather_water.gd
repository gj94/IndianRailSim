extends Node
## Open water and roads in the weather (9 Dec 2026, docs/wet-weather.md "Rivers, backwaters and
## the sea"). Presentation only. The water's own shader works out the flood, the silt and the
## rain place by place from the ground water map (game/weather_ground.gd); this node only carries
## what a shader cannot know for itself to the materials:
## - TRAIN_GAME_WATER=<standing water>,<soil>[,<rain>] (each 0..1) forces the ground's state
##   that the water answers, here and upstream, for pictures and tests (`water_force`).
## - TRAIN_GAME_WATER_OFF=<bits> turns the water's layers off for finding faults (`water_off`).
## - The bridge piers nearest the camera (game/weather_water_piers.gd), twice a second, for the
##   cushion, foam and eddies round them (`piers`, `pier_axes`, `pier_count`).
## Made by game/geographic_world.gd build(), beside game/weather_wet.gd.
var wv
var force := Vector4(-1, -1, -1, -1)

static func attach(world_view, parent: Node) -> Node:
	var node: Node = load("res://game/weather_water.gd").new()
	node.wv = world_view
	parent.add_child(node)
	return node

func _ready() -> void:
	name = "WeatherWater"
	var forced := OS.get_environment("TRAIN_GAME_WATER")
	if not forced.is_empty():
		var parts := forced.split(",")
		force = Vector4(parts[0].to_float(), parts[mini(1, parts.size() - 1)].to_float(), parts[2].to_float() if parts.size() > 2 else -1.0, 0.0)
	var off := OS.get_environment("TRAIN_GAME_WATER_OFF").to_int()
	for key in ["water", "water_margin"]:
		var m = _material(key)
		if m != null:
			m.set_shader_parameter("water_force", force)
			if off != 0: m.set_shader_parameter("water_off", off)
	# Measuring (development): TRAIN_GAME_WATER_AB=<folder of shaders> draws the water and the
	# roads with the shaders there instead (old_water.gdshader, old_road.gdshader), for A/B costs.
	var ab := OS.get_environment("TRAIN_GAME_WATER_AB")
	# TRAIN_GAME_WATER_AB_LIVE=<seconds>: from then, 16 rounds of 90 frames alternately with the
	# shaders in TRAIN_GAME_WATER_AB and with the game's own, in this one run (other programs on
	# the GPU then load both alike); prints WATERAB lines (median GPU ms of each).
	if OS.has_environment("TRAIN_GAME_WATER_AB_LIVE") and not ab.is_empty():
		_live_start = OS.get_environment("TRAIN_GAME_WATER_AB_LIVE").to_float()
		_live_timing = preload("res://game/render_telemetry.gd").new()
		for pair in [["water", "old_water"], ["water_margin", "old_water"], ["road", "old_road"]]:
			var m = _material(pair[0])
			if m != null:
				_live_new[pair[0]] = m.shader
				_live_old[pair[0]] = load(ab + "/" + pair[1] + ".gdshader")
		ab = ""
	if not ab.is_empty():
		for pair in [["water", "old_water"], ["water_margin", "old_water"], ["road", "old_road"]]:
			var m = _material(pair[0])
			if m != null and ResourceLoader.exists(ab + "/" + pair[1] + ".gdshader"): m.shader = load(ab + "/" + pair[1] + ".gdshader")

## The flood and the silt of a kind of water (game/geographic_water_surface.gd KIND_*) from the
## ground water map's values here and upstream (Color: film, soil, standing water, rain): the same
## sums as water_state() in game/shaders/geographic_water.gdshaderinc (keep them in step). For
## tests and for code that wants to know how high the river is.
static func water_state(here: Color, up: Color, kind: int) -> Vector2:
	up = Color(maxf(up.r, here.r * .8), maxf(up.g, here.g * .8), maxf(up.b, here.b * .8), maxf(up.a, here.a * .8))
	var soaked := maxf(up.g - .4, 0.0) / .6
	var river := clampf(.5 * up.b + .6 * soaked, 0.0, 1.0)
	var river_silt := clampf(1.3 * maxf(up.b, here.b * .5) + .9 * soaked, 0.0, 1.0)
	var stream := clampf(1.15 * here.b + .35 * here.g * here.g, 0.0, 1.0)
	var stream_silt := clampf(1.7 * here.b + .45 * here.g, 0.0, 1.0)
	match kind:
		3, 5: return Vector2(river, river_silt)
		4: return Vector2(stream, stream_silt)
		2, 6: return Vector2(river * .6, river_silt * .75)
		1: return Vector2(river * .35, river_silt * .35)
		7: return Vector2(0.0, up.b * .25)
	return Vector2(here.b * .8, here.b * .3)

const Piers := preload("res://game/weather_water_piers.gd")
const PIERS := 12
var _pier_read := -100000
var _pier_at := Vector2(INF, INF)
var _pier_revision := -1
var _pier_origin := Vector3(INF, INF, INF)

## The culverts' mouths nearest the camera (game/weather_water_culverts.gd), for every shader:
## rows 3 and 4 of the global `weather_lights` (game/shaders/weather_culverts.gdshaderinc).
const Culverts := preload("res://game/weather_water_culverts.gd")
const CULVERTS := 12
const Reflections := preload("res://game/weather_reflections.gd")
var _culvert_at := Vector2(INF, INF)
var _culvert_revision := -1
var _culvert_origin := Vector3(INF, INF, INF)

func _culverts(at: Vector2, origin: Vector3) -> void:
	if at.distance_to(_culvert_at) < 20.0 and Culverts.revision == _culvert_revision and origin == _culvert_origin: return
	_culvert_at = at; _culvert_revision = Culverts.revision; _culvert_origin = origin
	var mouths := PackedColorArray(); var ways := PackedColorArray()
	for m: PackedFloat32Array in Culverts.nearest(at, CULVERTS, 900.0):
		mouths.append(Color(m[0] - origin.x, m[1] - origin.y, m[2] - origin.z, maxf(m[5], .01)))
		ways.append(Color(m[3], m[4], m[6], 1.0))
	# Rows 3 and 4 of weather_lights (game/shaders/weather_culverts.gdshaderinc).
	Reflections.set_row(3, mouths)
	Reflections.set_row(4, ways)

## GDScript: the published list (absolute), as Culverts.nearest() gives it.
static func culverts_near(at: Vector2, count := 12, reach := 900.0) -> Array:
	return Culverts.nearest(at, count, reach)

var _live_start := -1.0
var _live_timing
var _live_new := {}
var _live_old := {}
var _live_frames := 0
var _live := {old = [], new = []}
func _live_ab() -> void:
	if _live_start < 0.0 or Time.get_ticks_msec() * .001 < _live_start: return
	var rid := get_viewport().get_viewport_rid()
	if _live_frames == 0: RenderingServer.viewport_set_measure_render_time(rid, true)
	var round_index := _live_frames / 90
	var old := round_index % 2 == 0
	if _live_frames % 90 == 0:
		for key in _live_new:
			var m = _material(key)
			if m != null: m.shader = _live_old[key] if old else _live_new[key]
	elif _live_frames % 90 >= 25:
		var gpu: float = _live_timing.sample(rid).x
		if gpu > 0.0: (_live.old if old else _live.new).append(gpu)
	_live_frames += 1
	if round_index >= 16:
		for key in _live_new:
			var m = _material(key)
			if m != null: m.shader = _live_new[key]
		var a: Array = _live.old; var b: Array = _live.new
		a.sort(); b.sort()
		if not a.is_empty() and not b.is_empty():
			print("WATERAB gpu old %.2f ms (p90 %.2f)  new %.2f ms (p90 %.2f)  +%.2f ms" % [a[a.size() / 2], a[int(a.size() * .9)], b[b.size() / 2], b[int(b.size() * .9)], float(b[b.size() / 2]) - float(a[a.size() / 2])])
		_live_start = -1.0

func _process(_delta: float) -> void:
	_live_ab()
	var now := Time.get_ticks_msec()
	if now - _pier_read < 500: return
	_pier_read = now
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam != null:
		var o: Vector3 = wv.coordinate_origin if wv != null else Vector3.ZERO
		_culverts(Vector2(cam.global_position.x + o.x, cam.global_position.z + o.z), o)
	var water = _material("water")
	if cam == null or water == null: return
	var origin: Vector3 = wv.coordinate_origin if wv != null else Vector3.ZERO
	var at := Vector2(cam.global_position.x + origin.x, cam.global_position.z + origin.z)
	if at.distance_to(_pier_at) < 20.0 and Piers.revision == _pier_revision and origin == _pier_origin: return
	_pier_at = at; _pier_revision = Piers.revision; _pier_origin = origin
	var found := Piers.nearest(at, PIERS, 700.0)
	var places := PackedVector4Array(); var axes := PackedVector4Array()
	places.resize(PIERS); axes.resize(PIERS)
	for i in found.size():
		var p: PackedFloat32Array = found[i]
		places[i] = Vector4(p[0] - origin.x, p[1] - origin.z, p[2], p[3])
		axes[i] = Vector4(p[4], p[5], 0, 0)
	for key in ["water", "water_margin"]:
		var m = _material(key)
		if m == null: continue
		m.set_shader_parameter("piers", places)
		m.set_shader_parameter("pier_axes", axes)
		m.set_shader_parameter("pier_count", found.size())

func _material(key: String) -> ShaderMaterial:
	if wv == null: return null
	var materials = wv.get("materials")
	if not (materials is Dictionary): return null
	var m = materials.get(key)
	return m if m is ShaderMaterial else null
