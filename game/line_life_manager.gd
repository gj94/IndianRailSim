extends Node
## The one node of the life beside the line (game/line_life.gd, docs/line-life.md): each
## frame it tells the shaders where the traveller's eye is and what time it is (three global
## shader parameters, `line_life_eye`, `line_life_clock` and, now and then, `line_life_hour`). Everything else — who waves,
## who straightens up, who walks — happens in the vertex shaders from those and each
## figure's own data.
## The clock is the people's own (game/passenger_figures.gd: simulation time in a journey,
## so a pause freezes everybody and fast-forward hurries them; the wall clock in the tools),
## wrapped every 4096 s so a shader's float keeps its fine steps late in the day.
## TRAIN_GAME_LIFE_STATS=1 prints what this costs on the main thread.
const Figures := preload("res://game/passenger_figures.gd")
const WRAP := 4096.0
## Set by a tool to say where the eye is (Vector4: x, y, z, 1 known / 0 nowhere) instead of the camera.
var fixed_eye = null
## The RailWorld whose time this keeps (game/line_life.gd gives it); null in a bare tool.
var railway = null
var _stats := OS.get_environment("TRAIN_GAME_LIFE_STATS") == "1"
var _sum := 0
var _worst := 0
var _frames := 0
var _last := Vector4(INF, INF, INF, INF)
var _clock := -1.0
var _hour := -1.0
## Set by a tool to say what hour of the day it is (the wall clock keeps none).
var fixed_hour := 12.0

func _ready() -> void:
	name = "LineLife"
	process_priority = 90

func _process(_delta: float) -> void:
	var began := Time.get_ticks_usec()
	var eye := _last
	if fixed_eye != null: eye = fixed_eye
	else:
		var camera := get_viewport().get_camera_3d()
		if camera != null:
			var at := camera.global_position
			eye = Vector4(at.x, at.y, at.z, 1.0)
	# (Standing at a platform, or paused, nothing changes: no call at all.)
	if not eye.is_equal_approx(_last):
		_last = eye
		RenderingServer.global_shader_parameter_set(&"line_life_eye", eye)
	# The railway's own time: the hour always; the clock the people move by only in a journey
	# (in the tools the railway's clock stands still, and they move by the wall clock).
	var now := Time.get_ticks_msec() * .001
	var hour := fixed_hour
	var world = railway
	if world == null:
		var scene := get_tree().current_scene
		if scene != null and "world" in scene: world = scene.world
	if world != null:
		hour = fposmod(float(world.clock_seconds()) / 3600.0, 24.0)
		if Figures.game_clock: now = float(world.time)
	now = fmod(now, WRAP)
	if now != _clock:
		_clock = now
		RenderingServer.global_shader_parameter_set(&"line_life_clock", now)
	# (The hour: for who is out only at certain times, the schoolchildren. Told every 36 s.)
	if absf(hour - _hour) > .01:
		_hour = hour
		RenderingServer.global_shader_parameter_set(&"line_life_hour", hour)
	if not _stats: return
	var took := Time.get_ticks_usec() - began
	_sum += took; _worst = maxi(_worst, took); _frames += 1
	if _frames >= 600:
		print("LIFESTATS line_life main thread: average %.4f ms a frame, worst %.4f ms (%d frames)" % [_sum / 1000.0 / _frames, _worst / 1000.0, _frames])
		_sum = 0; _worst = 0; _frames = 0
