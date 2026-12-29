extends Node
## Rain on the glass of your train and its wipers (presentation only; docs/windshield-rain.md).
##
## A child of the game scene. Each frame it finds the cab you drive (its leading cab), keeps a
## game/windshield_view.gd on it while there is rain or the wipers run, shows the water while
## you sit in that cab, and works the wiper switch: Z steps it (auto, off, intermittent, slow,
## fast), Shift+Z back; on a pad hold R3 and press RB / LB (game/controller_tsw.gd). The AI
## driver uses auto (by the rain and speed); your own choice holds until the AI takes over again.
## It writes WeatherState.wiper_mode / wiper_phase for the wiper sound. Coach windows and the
## head-out view get their own water (game/coach_window_rain.gd, game/lens_drops.gd).
##
## Evidence flags (after --): --glass-rain=0.75 sets the rain while nothing else does,
## --glass-wipers=slow sets the switch, --glass-wind=x,z (m/s), --glass-speed=120 (km/h, the glass
## only: a standing train's view with a fast one's water, for measuring), --glass-shots=<prefix>:<count>:
## <interval s>:<first after s> saves a frame series of the game's own picture.
const WeatherState := preload("res://game/weather_state.gd")
const Wipers := preload("res://game/wipers.gd")
const WindshieldView := preload("res://game/windshield_view.gd")
const PortedView := preload("res://game/ported_train_view.gd")
const NightLights := preload("res://game/train_night_lights.gd")

var game
var wipers := Wipers.new()
var view: WindshieldView
var coach_rain
var mirror
var lens
var _lights := preload("res://game/glass_lights.gd").new()
var _cab_key := ""
## The cab you drive has no glass in front of the eye (the WDM-3A/3D): rain reaches the eye.
var _no_screen := false
var _was_automatic := true
var _rain_override := -1.0
var _wind_override := Vector2.INF
var _speed_override := -1.0
var _shots := {}
var _clock := 0.0
## Per frame cost on the main thread, ms (render_telemetry / the bench read it).
var cost_ms := 0.0
## While true the water is not drawn (the GPU A/B of --glass-gpu).
var suppressed := false
## --glass-gpu=<seconds>: alternate the water on and off every 2 s and print the median GPU
## time, draw calls and primitives of each (back to back, so other load cancels out).
var _gpu := {}
var _timing
## With --glass-water=both: the water before 26 December 2026 first, then the new, in the one run.
## --glass-trace=<file.csv>: every frame, what the water and its lamps cost in it.
var _trace: FileAccess
var _lights_ms := 0.0
var _both := OS.get_cmdline_user_args().has("--glass-water=both")
## --glass-debug=state (the film's state as colour), drops (drops solid red), nofilm, nodrops,
## nowipers (the wipers not turned): for finding which layer draws what.
var _debug := ""

func _ready() -> void:
	name = "WindshieldRain"
	if _both: WindshieldView.old_water = true
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--glass-rain="): _rain_override = clampf(float(a.trim_prefix("--glass-rain=")), 0.0, 1.0)
		if a.begins_with("--glass-wipers="):
			var c := a.trim_prefix("--glass-wipers=")
			if c in Wipers.MODES or c == "auto": wipers.choice = c
		if a.begins_with("--glass-wind="):
			var p := a.trim_prefix("--glass-wind=").split(",")
			if p.size() == 2: _wind_override = Vector2(float(p[0]), float(p[1]))
		if a.begins_with("--glass-speed="): _speed_override = float(a.trim_prefix("--glass-speed=")) / 3.6
		if a.begins_with("--glass-debug="): _debug = a.trim_prefix("--glass-debug=")
		if a.begins_with("--glass-gpu="):
			_gpu = {seconds = float(a.trim_prefix("--glass-gpu=")), t = 0.0, on = [], off = [], calls_on = [], calls_off = [], prims_on = [], prims_off = [], main_on = [], main_off = [], frame_on = [], frame_off = [], water_on = [], water_off = [], hand_on = [], hand_off = []}
			preload("res://game/glass_water.gd").timing = true
		if a.begins_with("--glass-trace="):
			_trace = FileAccess.open(a.trim_prefix("--glass-trace="), FileAccess.WRITE)
			if _trace != null:
				_trace.store_line("ticks_us,frame_ms,main_ms,lights_ms,water_gpu_ms,hand_over_ms,parts")
				preload("res://game/glass_water.gd").timing = true
		if a.begins_with("--glass-shots="):
			var p := a.trim_prefix("--glass-shots=").split(":")
			# A Windows path has its own colon: rejoin the drive letter.
			if p.size() >= 5 and p[0].length() == 1: p = PackedStringArray([p[0] + ":" + p[1]]) + p.slice(2)
			_shots = {prefix = p[0], count = int(p[1]) if p.size() > 1 else 8, interval = float(p[2]) if p.size() > 2 else 0.25,
				first = float(p[3]) if p.size() > 3 else 6.0, taken = 0, next = -1.0}
	coach_rain = preload("res://game/coach_window_rain.gd").new()
	coach_rain.game = game
	add_child(coach_rain)
	mirror = preload("res://game/night_mirror.gd").new()
	mirror.game = game
	add_child(mirror)
	lens = preload("res://game/lens_drops.gd").new()
	lens.game = game
	add_child(lens)

func _exit_tree() -> void:
	_drop_view()
	preload("res://game/glass_water.gd").forget()

func rain_now() -> float:
	return _rain_override if _rain_override >= 0.0 else WeatherState.rain

func wind_now() -> Vector2:
	var w: Vector2 = _wind_override if _wind_override != Vector2.INF else WeatherState.wind
	return w * (1.0 + WeatherState.gust * 0.6)

func quality() -> String:
	var options = game.get("graphics_options") if game != null else null
	if options == null: return "high"
	var v: Dictionary = options.values
	if float(v.get("mesh_detail", 1.0)) >= 4.0 or float(v.get("scale", 1.0)) < 1.0: return "low"
	if float(v.get("mesh_detail", 1.0)) <= 0.5: return "epic"
	return "high"

func _process(delta: float) -> void:
	var began := Time.get_ticks_usec()
	_clock += delta
	if game == null or game.get("tv") == null or game.train == null:
		return
	var tv = game.tv
	var train: Train = game.train
	var rain := rain_now()
	var speed := absf(train.speed) if _speed_override < 0.0 else _speed_override
	var paused: bool = game.paused
	var step := 0.0 if paused else delta
	# The AI driver works the wipers by the rain; taking over again resets to auto.
	if train.automatic and not _was_automatic: wipers.choice = "auto"
	_was_automatic = train.automatic
	wipers.update(step, rain, speed)
	WeatherState.wiper_mode = wipers.mode
	WeatherState.wiper_phase = wipers.phase
	var walking: bool = game.walker != null and game.walker.active
	var in_cab: bool = game.cam != null and game.cam.mode == 1 and not walking and not suppressed
	# The view carries the cab's wipers as well as its water, so it stays with the cab in the dry:
	# dropped when the glass dried, the body got its own model wipers back (the Vande Bharat's
	# short ones, halfway up the glass) until the next rain put the long ones on again.
	var wanted: bool = tv is PortedView and not tv.cars.is_empty()
	var water: bool = rain > 0.0 or wipers.mode != "off" or wipers.phase > 0.0 or (view != null and view.built() and view.wet())
	if wanted:
		var lead: int = tv.cars.size() - 1 if train.cab_end == 2 else 0
		var cab := _cab(tv, lead)
		var key := "%s|%d|%s|%s" % [tv.formation[lead].model, int(cab.forward), tv.cars[lead].get_instance_id(), quality()]
		if key != _cab_key:
			_drop_view()
			_cab_key = key
			view = WindshieldView.new()
			tv.models[lead].add_child(view)
			if not view.setup(tv.models[lead], str(tv.formation[lead].model), cab.eye, cab.forward, quality()):
				print("GLASS no windscreen found on %s (eye %s, looking %+d along z, reversed %s)" % [tv.formation[lead].model, cab.eye, int(cab.forward), tv.formation[lead].get("reverse", false)])
				view.queue_free(); view = null
				_no_screen = true
			else:
				_no_screen = false
				preload("res://game/journey_load_log.gd").mark("windscreen glass and wipers made for %s" % tv.formation[lead].model)
				print("GLASS windscreen on %s: %.2f x %.2f m, %d wipers (eye %s, looking %+d along z)" % [tv.formation[lead].model, view.glass.size.x, view.glass.size.y, view.wipers.size(), cab.eye, int(cab.forward)])
		if view != null:
			var fwd: Vector3 = (tv.cars[lead] as Node3D).global_basis * Vector3(0, 0, cab.forward)
			var right := Vector3(-fwd.z, 0.0, fwd.x).normalized()
			var wind := wind_now()
			var w3 := Vector3(wind.x, 0.0, wind.y)
			view.idle = not water
			view.rain = rain
			view.roof_pour = preload("res://game/train_wetness.gd").cab_pour
			view.speed = speed
			view.headwind = -w3.dot(Vector3(fwd.x, 0.0, fwd.z).normalized())
			view.crosswind = -w3.dot(right)
			view.gust = WeatherState.gust
			view.night = NightLights._night
			# The headlight lights the water on the glass from outside (L: off / dim / bright).
			view.spill = NightLights._night * [0.05, 0.2, 0.35][clampi(int(tv.headlight_mode), 0, 2)]
			view.wiper_sweep = Wipers.sweep(wipers.phase)
			# Standing up and walking about the cab, the glass is still in front of you.
			var walking_here: bool = walking and int(tv.get("walk_car")) == lead and not game.walker.platform.outside
			view.set_cab_visible((in_cab or walking_here) and not suppressed)
			var lamps := Time.get_ticks_usec()
			view.lights = _lights.update(delta, game, tv.cars[lead].to_global(Vector3.ZERO) if game.cam == null else game.cam.global_position, fwd, view.night, tv.cars[lead]) if view.cab_visible and water else []
			_lights_ms = (Time.get_ticks_usec() - lamps) * 0.001
			view.update(step)
			if not _debug.is_empty(): _apply_debug()
	elif view != null:
		_drop_view()
	if coach_rain != null:
		coach_rain.hidden = suppressed
		coach_rain.update(step, rain, speed)
		# (On foot in the front vehicle: its cab or, in a unit, the saloon behind it.)
		var in_front: int = tv.cars.size() - 1 if train.cab_end == 2 and wanted else 0
		if wanted and not suppressed and (in_cab or (walking and int(tv.walk_car) == in_front and not game.walker.platform.outside and (tv.specs[in_front].get("passengers", []).is_empty() or tv._in_unit_cab()))):
			mirror.update_cab(in_front, _cab(tv, in_front).forward, coach_rain.wet)
		else: mirror.update(coach_rain._coach() if not in_cab and not suppressed else -1, coach_rain.wet)
	if lens != null:
		lens.exposed = _no_screen and rain > 0.0
		lens.update(step, rain, speed)
	_take_shots()
	cost_ms = (Time.get_ticks_usec() - began) * 0.001
	if _trace != null and not paused:
		const Water := preload("res://game/glass_water.gd")
		if _gpu.is_empty(): Water.read_timing()
		_trace.store_line("%d,%.3f,%.3f,%.3f,%.3f,%.3f,%d" % [began, delta * 1000.0, cost_ms, _lights_ms, Water.gpu_ms, Water.cpu_ms, Water.parts_done])
	if not _gpu.is_empty(): _gpu_ab(delta)

func _gpu_ab(delta: float) -> void:
	game.benchmarking = true # (it goes on when its window is not in front)
	if game.paused or game.wv.loading or (game.wv.has_method("has_pending_work") and game.wv.has_pending_work() and _gpu.t == 0.0 and _clock < 60.0): return
	if _timing == null:
		_timing = preload("res://game/render_telemetry.gd").new()
		RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	_gpu.t += delta
	var phase := int(_gpu.t / 2.0)
	suppressed = phase % 2 == 1
	var into := fmod(_gpu.t, 2.0)
	var ms: Vector2 = _timing.sample(get_viewport().get_viewport_rid())
	preload("res://game/glass_water.gd").read_timing()
	# Skip the first half second of each phase (the water warms up, timings settle).
	if into > 0.6 and ms.x > 0.0:
		var key := "off" if suppressed else "on"
		_gpu[key].append(ms.x)
		_gpu["main_" + key].append(cost_ms)
		_gpu["frame_" + key].append(delta * 1000.0)
		_gpu["hand_" + key].append(preload("res://game/glass_water.gd").cpu_ms)
		_gpu["water_" + key].append(preload("res://game/glass_water.gd").gpu_ms)
		_gpu["calls_" + key].append(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
		_gpu["prims_" + key].append(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
	if _gpu.t >= _gpu.seconds:
		var med := func(a: Array) -> float:
			if a.is_empty(): return 0.0
			var b := a.duplicate(); b.sort(); return float(b[b.size() / 2])
		print("GLASS gpu A/B over %.0f s (%s, rain %.2f, %.0f km/h, wipers %s): water on %.2f ms (%d frames, %d draw calls, %d primitives, main thread %.3f ms) / off %.2f ms (%d frames, %d draw calls, %d primitives, main thread %.3f ms)" % [
			_gpu.seconds, str(WeatherState.level), rain_now(), absf(game.train.speed) * 3.6, wipers.mode,
			med.call(_gpu.on), _gpu.on.size(), med.call(_gpu.calls_on), med.call(_gpu.prims_on), med.call(_gpu.main_on),
			med.call(_gpu.off), _gpu.off.size(), med.call(_gpu.calls_off), med.call(_gpu.prims_off), med.call(_gpu.main_off)])
		var mean := func(a: Array) -> float: return a.reduce(func(x, y): return x + y, 0.0) / maxf(a.size(), 1)
		var worst := func(a: Array) -> float:
			var b := a.duplicate(); b.sort(); return float(b[int(b.size() * .99)]) if not b.is_empty() else 0.0
		print("GLASS %s water, whole frame (run with --disable-vsync): on median %.2f ms, mean %.2f, 99th %.2f / off median %.2f, mean %.2f, 99th %.2f; the water's own GPU work: mean %.3f ms a frame, 99th %.3f; handing it over on the render thread: median %.3f" % [
			"old" if view != null and view.drops != null else "new", med.call(_gpu.frame_on), mean.call(_gpu.frame_on), worst.call(_gpu.frame_on), med.call(_gpu.frame_off), mean.call(_gpu.frame_off), worst.call(_gpu.frame_off),
			mean.call(_gpu.water_on), worst.call(_gpu.water_on), med.call(_gpu.hand_on)])
		if _both:
			_both = false
			WindshieldView.old_water = false
			_drop_view()
			for k in _gpu:
				if _gpu[k] is Array: _gpu[k] = []
			_gpu.t = 0.0
			return
		print("GLASS measured")
		_gpu = {}
		preload("res://game/glass_water.gd").timing = false
		suppressed = false

func _apply_debug() -> void:
	if view == null or view.get("_film") == null: return
	view._film.set_shader_parameter("debug_state", 1 if _debug == "state" else 0)
	view._drop_mat.set_shader_parameter("debug_solid", 1 if _debug == "drops" else 0)
	if _debug == "nofilm": view._overlay.visible = false
	if _debug == "nodrops": view._drop_mi.visible = false
	if _debug == "nowipers":
		for arm in view._arms: (arm as Node3D).visible = false

func _drop_view() -> void:
	if view != null and is_instance_valid(view):
		view.release()
		view.queue_free()
	view = null
	_cab_key = ""
	_no_screen = false

## The driver's eye in the lead car's model and the way it looks (+1 / -1 along z).
static func _cab(tv, lead: int) -> Dictionary:
	var spec: Dictionary = tv.specs[lead]
	var eyes: Array = spec.eyes
	var opposite: bool = tv._direction(lead) < 0
	if eyes.is_empty(): return {eye = Vector3(0, 3, -8), forward = -1.0}
	var eye: Vector3 = preload("res://game/cab/classes.gd").eye(tv.formation[lead].model, eyes, opposite)
	var forward := 1.0 if opposite else -1.0
	var model: Node3D = tv.models[lead]
	return {eye = model.transform.affine_inverse() * eye, forward = forward}

func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo: return
	if event.physical_keycode != KEY_Z or event.ctrl_pressed or event.alt_pressed: return
	if not _can_switch(): return
	switch(-1 if event.shift_pressed else 1)
	get_viewport().set_input_as_handled()

func _can_switch() -> bool:
	if game == null or game.paused or game.get("player_tied") == false: return false
	if game.hud != null and str(game.hud.modal) != "": return false
	if game.service_editor != null and game.service_editor.visible: return false
	if game.walker != null and game.walker.active: return false
	return true

## Steps the wiper switch (Z / Shift+Z, R3 + RB / LB) and says where it is.
func switch(step: int) -> void:
	wipers.choice = Wipers.next_choice(wipers.choice, step)
	if wipers.choice != "auto": wipers.mode = wipers.choice
	if game != null and game.hud != null:
		game.hud.toast("Wipers: %s · Z next · Shift+Z back" % wipers.label())

## For the pad: the game's windscreen node, if any.
static func of(g) -> Node:
	return g.get_node_or_null("WindshieldRain") if g != null else null

func _take_shots() -> void:
	if _shots.is_empty() or _shots.taken >= _shots.count: return
	# Counts from when the journey runs (the dev launcher holds it paused while loading).
	if game.paused:
		if _shots.taken == 0: _shots.next = -1.0
		return
	if _shots.next < 0.0:
		_shots.next = _clock + _shots.first
	if _clock < _shots.next: return
	_shots.next = _clock + _shots.interval
	var path := "%s_%02d.png" % [_shots.prefix, _shots.taken]
	_shots.taken += 1
	_save.call_deferred(path)

func _save(path: String) -> void:
	await RenderingServer.frame_post_draw
	if preload("res://game/render_thread.gd").separate(): await get_tree().process_frame # back on the main thread (thread audit, 10 Dec 2026)
	get_viewport().get_texture().get_image().save_png(path)
	print("GLASS picture saved: %s (rain %.2f, wipers %s %.2f, drops %d, %.0f km/h)" % [path, rain_now(), wipers.mode, wipers.phase,
		view.drop_count() if view != null else 0, absf(game.train.speed) * 3.6])
