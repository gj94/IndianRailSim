extends Node3D
## Brake sparks and pantograph arcs on the trains near the camera (docs/night-effects.md):
## main.gd adds one to the journey. Presentation only: it reads each train's speed, brake
## handle, drawn pose and raised pantographs, and writes nothing the simulation reads, so
## the timetable cannot change. Runs after main.gd has posed the trains this frame.
##
## Graphics -> Trains & passengers -> "Brake sparks & pantograph arcs": Off, Low (half the
## particles, no arc lamp) or Full (graphics_options.gd sets `level`).
##
## Development (after `--`), with the dev launcher (docs/dev-launcher.md):
##   --effects-log             a NIGHTFX line for every arc and, each second, the sparks
##   --effects-capture=<dir>   the game's own pictures when an arc strikes or sparks fly in
##                             view (frame sequences), at most --effects-capture-max=<n> (80)
##   --effects-ab=<seconds>    alternate the effects on and off and print what each costs
##                             (GPU and CPU render ms, draw calls, this node's main-thread us)
##   --effects-stress          brake sparks from every tread-braked car near the camera, and
##                             an arc every 40 m: the worst case, for --effects-ab only
const Sparks := preload("res://game/brake_sparks.gd")
const Arcs := preload("res://game/pantograph_arcs.gd")
const PortedView := preload("res://game/ported_train_view.gd")
const NightLights := preload("res://game/train_night_lights.gd")
## Graphics option: "off", "low" or "full".
static var level := "full"
## Sparks are drawn on cars within this distance of the camera.
const SPARK_RANGE := 240.0
## Arcs are watched for on trains within this distance (at night; by day a third of it).
const ARC_RANGE := 1500.0
## Above this fast-forward nothing is thrown (each spark would last a frame).
const MAX_SCALE := 8
var game
var sparks
var arcs
## Train id -> Rig: what the effects know of each drawn train.
var rigs := {}
## This node's main-thread time last frame (microseconds) and its running total.
var cost_us := 0
var _origin := Vector3.INF
var _purge := 0.0
var _debug := {}
var _capture_dir := ""
var _capture_max := 80
var _captured := 0
var _capture_frames := 0
var _capture_gap := 0
var _capture_tag := ""
var _capture_every := 1
var _capture_index := 0
var _capture_quiet := 0
var _ab_period := 0.0
var _ab_clock := 0.0
var _ab_on := true
var _ab_samples := {true: [], false: []}
var _log_clock := 0.0
var _stress := false
var _temporal := false
## Development: microseconds summed since the last log line (advance, sparks, arcs, frames).
var _prof := PackedInt64Array([0, 0, 0, 0])
var _profiling := false

class Rig:
	var view
	## Tread-braked cars (indices into view.cars), each car's own bias (block wear and
	## adjustment), its axle centres (car space) and wheel radius.
	var spark_cars := PackedInt32Array()
	var spark_bias := PackedFloat32Array()
	var axles: Array = []
	var radius := PackedFloat32Array()
	## Scratch for the cars near the camera this frame (an Array, written in place).
	var near: Array = []
	var near_count := 0
	## Each raised pantograph's contact point last frame (map coordinates) and whether known.
	var prev: Array = []
	var prev_ok: Array = []
	var revision := -1
	var running_due := 0.0

	func _init(v) -> void:
		view = v
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(v.train.id)
		for c in v.formation.size():
			if not Sparks.tread_braked(str(v.formation[c].model)): continue
			var centres := PackedVector3Array()
			for axle: Dictionary in v.specs[c].axles:
				var p: Array = axle.position
				centres.append(Vector3(p[0], p[1], p[2]))
			if centres.is_empty(): continue
			spark_cars.append(c)
			# Locomotive blocks are composition blocks now on most engines: fewer sparks.
			var bias: float = rng.randf_range(.35, 1.0) if str(v.formation[c].model).begins_with("icf_") else rng.randf_range(.2, .5)
			spark_bias.append(bias)
			axles.append(centres)
			radius.append(float(v.specs[c].axles[0].get("radius", .46)))
		near.resize(spark_cars.size())
		var slots := 0
		for c in v.specs.size(): slots += v.specs[c].pantographs.size()
		prev.resize(slots); prev_ok.resize(slots)
		reset_pantographs()
		running_due = rng.randf_range(100.0, Arcs.RUNNING_EVERY)

	func reset_pantographs() -> void:
		for i in prev_ok.size(): prev_ok[i] = false; prev[i] = Vector3.ZERO

func _ready() -> void:
	name = "TrainEffects"
	top_level = true
	sparks = Sparks.new(); add_child(sparks)
	arcs = Arcs.new(); arcs.sparks = sparks; add_child(arcs)
	for argument in OS.get_cmdline_user_args():
		if argument == "--effects-log": _debug.log = true; _profiling = true
		if argument.begins_with("--effects-capture="): _capture_dir = argument.trim_prefix("--effects-capture=")
		if argument.begins_with("--effects-capture-max="): _capture_max = int(argument.trim_prefix("--effects-capture-max="))
		if argument.begins_with("--effects-ab="): _ab_period = float(argument.trim_prefix("--effects-ab="))
		if argument == "--effects-stress": _stress = true
		if argument == "--effects-probe": _debug.probe = true
	if not _capture_dir.is_empty(): DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_capture_dir))
	if _ab_period > 0.0:
		RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	if _debug.get("log", false) or not _capture_dir.is_empty(): arcs.arc_struck.connect(_log_arc)

func _process(delta: float) -> void:
	var began := Time.get_ticks_usec()
	_frame(delta)
	cost_us = Time.get_ticks_usec() - began
	_prof[3] += 1
	if _ab_period > 0.0: _ab(delta)
	if _debug.get("log", false): _log(delta)
	if not _capture_dir.is_empty(): _capture()

func _frame(delta: float) -> void:
	if game == null or game.world == null: return
	if game.wv != null and game.wv.get("ohe_layout") != null and not arcs.spots_ready:
		arcs.index_spots(game.world.graph, game.wv.ohe_layout)
		arcs.poll_index()
	var scale: float = 0.0 if game.paused else float(game.time_scale)
	var dt := delta * scale
	var on := level != "off" and (_ab_period <= 0.0 or _ab_on)
	var full := level == "full"
	var night: float = NightLights._night
	arcs.light_allowed = on and full
	var _t0 := Time.get_ticks_usec() if _profiling else 0
	sparks.advance(dt); arcs.advance(dt)
	if _profiling: _prof[0] += Time.get_ticks_usec() - _t0
	sparks.node.visible = sparks.node.visible and on
	arcs.node.visible = arcs.node.visible and on
	if not on or dt <= 0.0 or scale > MAX_SCALE: return
	var camera := get_viewport().get_camera_3d()
	if camera == null: return
	var origin: Vector3 = game.wv.coordinate_origin if game.get("geographic_drive") and game.wv != null else Vector3.ZERO
	if _origin != Vector3.INF and origin != _origin:
		sparks.shift_origin(origin - _origin); arcs.shift_origin(origin - _origin)
	_origin = origin
	var eye := camera.global_position
	var forward := -camera.global_basis.z
	# The widest angle off the camera's axis still in view (corners), and a margin.
	var half := atan(tan(deg_to_rad(camera.fov) * .5) * sqrt(1.0 + pow(get_viewport().get_visible_rect().size.aspect(), 2.0)))
	sparks.view_cos = cos(minf(half + .2, PI * .5))
	var wet := _wetness()
	var size := 1.0 if full else .5
	var arc_reach: float = ARC_RANGE * lerpf(.35, 1.0, night)
	_purge -= delta
	if _purge <= 0.0:
		_purge = 5.0
		_anti_aliasing()
		for id in rigs.keys():
			if not game.train_views.has(id) or game.train_views[id] != rigs[id].view: rigs.erase(id)
	for id: String in game.train_views:
		var view = game.train_views[id]
		if not (view is PortedView) or view.cars.is_empty() or not view.cars[0].visible: continue
		var t: Train = view.train
		if t.lifecycle != "active": continue
		var rig: Rig = rigs.get(id)
		if rig == null or rig.view != view:
			rig = Rig.new(view)
			rigs[id] = rig
		if t.speed < .3:
			if not rig.prev_ok.is_empty() and rig.prev_ok[0]: rig.reset_pantographs()
			continue
		var distance := reach(view, eye)
		if distance < SPARK_RANGE + 40.0 and not rig.spark_cars.is_empty():
			var _t1 := Time.get_ticks_usec() if _profiling else 0
			sparks.emit(rig, eye, forward, SPARK_RANGE, dt, size, 1.0 if _stress else 0.0)
			if _profiling: _prof[1] += Time.get_ticks_usec() - _t1
		if distance < arc_reach and not rig.prev.is_empty():
			var _t2 := Time.get_ticks_usec() if _profiling else 0
			arcs.watch(rig, origin, eye, night, wet, size, 40.0 if _stress else 0.0)
			if _profiling: _prof[2] += Time.get_ticks_usec() - _t2
		elif not rig.prev_ok.is_empty() and rig.prev_ok[0]:
			rig.reset_pantographs()

## How far the camera is from a drawn train: from the chord between its first and last
## vehicles (on a curve the train bows up to some tens of metres off it; the sparks check
## each car again). Two positions, no walk along the track.
static func reach(view, eye: Vector3) -> float:
	var a: Vector3 = view.cars[0].global_position
	var ab: Vector3 = view.cars[view.cars.size() - 1].global_position - a
	var l2 := ab.length_squared()
	var u := 0.0 if l2 < 1e-6 else clampf((eye - a).dot(ab) / l2, 0.0, 1.0)
	return eye.distance_to(a + ab * u)

## Temporal anti-aliasing (TAA, or FSR 2) averages a thin streak moving across the screen
## with the dark behind it: sparks come out a third as bright or less. With it on, the
## shaders make that up (checked with tools/check_night_effects_render.gd --taa).
const TAA_GAIN := 3.0
func _anti_aliasing() -> void:
	var vp := get_viewport()
	var temporal := vp.use_taa or vp.scaling_3d_mode == Viewport.SCALING_3D_MODE_FSR2
	if temporal == _temporal: return
	_temporal = temporal
	sparks.material.set_shader_parameter("taa_gain", TAA_GAIN if temporal else 1.0)
	arcs.material.set_shader_parameter("taa_gain", 2.0 if temporal else 1.0)

## 0 dry, 1 monsoon rain: a wet wire arcs more often.
func _wetness() -> float:
	# How wet the wire and pantograph are, from the shared weather (game/weather_state.gd):
	# arcs rise with it in any rain level, and fade as things dry after a shower.
	return preload("res://game/weather_state.gd").wetness

# ---- development: log, pictures, cost ------------------------------------------------

func _log_arc(position: Vector3, strength: float, burn: float, kind: String, train: String) -> void:
	var camera := get_viewport().get_camera_3d()
	var seen := ""
	if camera != null:
		var here := position - _origin
		seen = " %.0f m from the camera%s" % [here.distance_to(camera.global_position), ", in view" if camera.is_position_in_frustum(here) else ""]
	if _debug.get("log", false): print("NIGHTFX arc %s %s strength %.2f burn %.0f ms at %s%s · %s" % [train, kind, strength, burn * 1000.0, game.world.clock_text(), seen, "night %.2f" % NightLights._night])
	if not _capture_dir.is_empty() and camera != null and camera.is_position_in_frustum(position - _origin) and (position - _origin).distance_to(camera.global_position) < 400.0:
		_start_capture("arc-%s-%s" % [train, kind], 8, 1)

func _start_capture(tag: String, frames: int, gap: int) -> void:
	if _capture_frames > 0 or _captured >= _capture_max: return
	_capture_tag = "%s-%s" % [game.world.clock_text().replace(":", ""), tag]
	_capture_frames = frames; _capture_every = gap; _capture_gap = 0; _capture_index = 0

## Each second: the trains whose brakes throw sparks, and the running totals.
func _log(delta: float) -> void:
	if game == null or game.world == null: return
	_log_clock -= delta
	if _log_clock > 0.0: return
	_log_clock = 1.0
	for id in rigs:
		var rig: Rig = rigs[id]
		var t: Train = rig.view.train
		var k: float = Sparks.intensity(Sparks.demand(t), t.speed)
		if k > 0.0 and not rig.spark_cars.is_empty():
			print("NIGHTFX sparks %s intensity %.2f handle %.2f %.0f km/h, %d cars near · %s" % [t.id, k, t.controller, t.speed * 3.6, rig.near_count, game.world.clock_text()])
		elif k > 0.0 and reach(rig.view, get_viewport().get_camera_3d().global_position) < SPARK_RANGE:
			print("NIGHTFX no sparks %s (%s, no cast-iron tread brakes): handle %.2f %.0f km/h · %s" % [t.id, t.stock_kind.trim_prefix("ported:"), t.controller, t.speed * 3.6, game.world.clock_text()])
	var camera := get_viewport().get_camera_3d()
	if camera != null and _debug.has("probe"):
		# A still spark 6 m in front of the camera for 1.5 s: does the batch draw here?
		sparks.throw(camera.global_position - camera.global_basis.z * 6.0, Vector3.ZERO, 0.0, 10.0, 1.0, 0.0, 1.5, 12.0, .05, .03)
		var last: int = (sparks._next + Sparks.POOL - 1) % Sparks.POOL
		print("NIGHTFX probe: instance %d %s %s, clock %.2f" % [last, sparks.multimesh.get_instance_transform(last), sparks.multimesh.get_instance_custom_data(last), sparks.now])
	print("NIGHTFX per frame: clocks %.0f us, sparks %.0f us, arcs %.0f us" % [_prof[0] / maxf(_prof[3], 1.0), _prof[1] / maxf(_prof[3], 1.0), _prof[2] / maxf(_prof[3], 1.0)])
	_prof = PackedInt64Array([0, 0, 0, 0])
	print("NIGHTFX second: spark bursts thrown %d, arcs %d, places %s, main thread %d us, night %.2f · %s" % [sparks.thrown, arcs.arcs_struck, str(arcs.spot_count), cost_us, NightLights._night, game.world.clock_text()])

## Sparks in view: a short sequence now and then while they fly; arcs: from _log_arc.
func _capture() -> void:
	if game == null or game.world == null: return
	if _capture_frames == 0 and sparks.node.visible and _captured < _capture_max and Time.get_ticks_msec() > _capture_quiet:
		var camera := get_viewport().get_camera_3d()
		for id in rigs:
			var rig: Rig = rigs[id]
			var t: Train = rig.view.train
			if Sparks.intensity(Sparks.demand(t), t.speed) <= .2 or rig.near_count == 0 or camera == null: continue
			var in_view := false
			for i in rig.near_count:
				var car: Node3D = rig.view.cars[rig.spark_cars[rig.near[i]]]
				if camera.is_position_in_frustum(car.global_position) and car.global_position.distance_to(camera.global_position) < 120.0: in_view = true; break
			if in_view:
				_start_capture("sparks-%s" % t.id, 6, 3)
				# Then a pause, so a long braking gives several sequences, not one long one.
				_capture_quiet = Time.get_ticks_msec() + 4000
				break
	# A train braking with no tread brakes in view: a picture now and then, to show it throws none.
	if _capture_frames == 0 and _captured < _capture_max and Time.get_ticks_msec() > _capture_quiet:
		var camera := get_viewport().get_camera_3d()
		for id in rigs:
			var rig: Rig = rigs[id]
			var t: Train = rig.view.train
			if not rig.spark_cars.is_empty() or Sparks.intensity(Sparks.demand(t), t.speed) <= .2: continue
			if camera != null and camera.is_position_in_frustum(rig.view.cars[rig.view.cars.size() / 2].global_position) and reach(rig.view, camera.global_position) < 60.0:
				_start_capture("nosparks-%s" % t.id, 3, 20)
				_capture_quiet = Time.get_ticks_msec() + 8000
				break
	if _capture_frames <= 0: return
	_capture_gap -= 1
	if _capture_gap > 0: return
	_capture_gap = _capture_every
	_capture_frames -= 1
	_captured += 1
	var file := "%s/%s-%02d.png" % [ProjectSettings.globalize_path(_capture_dir), _capture_tag, _capture_index]
	_capture_index += 1
	_save_after_draw(file)

func _save_after_draw(file: String) -> void:
	await RenderingServer.frame_post_draw
	if preload("res://game/render_thread.gd").separate(): await get_tree().process_frame # back on the main thread (thread audit, 10 Dec 2026)
	var image := get_viewport().get_texture().get_image()
	image.save_png(file)
	print("NIGHTFX picture %s" % file)

func _ab(delta: float) -> void:
	_ab_clock += delta
	var rid := get_viewport().get_viewport_rid()
	var phase_age := fmod(_ab_clock, _ab_period)
	# The first half second of each phase settles; the rest is measured.
	if phase_age > .5:
		_ab_samples[_ab_on].append([RenderingServer.viewport_get_measured_render_time_gpu(rid), RenderingServer.viewport_get_measured_render_time_cpu(rid),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), cost_us, sparks.node.visible, arcs.node.visible])
	var on := int(_ab_clock / _ab_period) % 2 == 0
	if on != _ab_on:
		_ab_on = on
		if not on: _report_ab()

func _report_ab() -> void:
	var line := "NIGHTFX ab"
	for state in [true, false]:
		var rows: Array = _ab_samples[state]
		if rows.is_empty(): continue
		var cols := []
		for k in 4:
			var values := rows.map(func(r): return float(r[k]))
			values.sort()
			cols.append(values[values.size() / 2])
		var shown := rows.filter(func(r): return r[4] or r[5]).size()
		line += "  %s: gpu %.2f ms cpu %.2f ms draws %d main %d us (effects drawn in %d of %d frames)" % ["ON" if state else "OFF", cols[0], cols[1], int(cols[2]), int(cols[3]), shown, rows.size()]
	print(line, " · sparks thrown %d, arcs %d · %s" % [sparks.thrown, arcs.arcs_struck, game.world.clock_text() if game != null and game.world != null else ""])
	_ab_samples = {true: [], false: []}
