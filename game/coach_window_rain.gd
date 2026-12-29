extends Node
## Rain on the side windows of the coach you sit or walk in, and of the cab you drive from
## (presentation only; docs/windshield-rain.md). Overlays the coach's side glass from inside with
## game/shaders/coach_window_rain.gdshader: beading at a stand, runners and long streams driven back
## along the glass on the move. The glass soaks over half a minute of rain and dries over a few minutes.
const PortedView := preload("res://game/ported_train_view.gd")
const NightLights := preload("res://game/train_night_lights.gd")
const WeatherState := preload("res://game/weather_state.gd")
const Mirror := preload("res://game/night_mirror.gd")
const Panes := preload("res://game/window_panes.gd")
const Bars := preload("res://game/window_bars_rain.gd")
const SHADER := preload("res://game/shaders/coach_window_rain.gdshader")
const MARK := preload("res://game/shaders/coach_window_mark.gdshader")

var game
var wet := 0.0
## Not drawn (the GPU A/B of --glass-gpu).
var hidden := false
var _overlay: MeshInstance3D
var _doors := []           # the sheets on the glass in the doors
var _leaves := []          # [a door cut out of the body (passenger_portals.gd), its sheet]
var _material: ShaderMaterial
var _mark: ShaderMaterial
var _key := ""
var water := Flow.new()
## The bars of the open windows (sleeper and general coaches, units).
var bars := Bars.new()
var _fresh := true

## What moves on the glass, counted up as it goes. The shader gets how far the water has run, never a speed times a time:
## a change of speed would then have thrown every drop across the window.
class Flow:
	const WRAP := 1024.0        # (coach_window_common.gdshaderinc starts again with the same drops there)
	const RUN_GAP := 0.34       # m, as in the shader
	const STREAM_GAP := 1.7
	var dir := Vector2(0.0, -1.0)
	var gone := Vector3.ZERO
	var moving := 0.0
	var flow := 0.0
	var pour := 0.0             # 0 up to medium rain, 1 in a storm: more and thicker streams
	var tremble := 0.0
	var _begun := false

	## `back` +1: the rear of the coach is +x on the glass. The air pushes the water back, gravity pulls it down.
	func step(delta: float, rain: float, speed: float, back: float) -> void:
		dir = Vector2(back * speed / 9.0, -1.0).normalized()
		moving = smoothstep(1.0, 10.0, speed)
		# The streams come some seconds after the rain, and end some seconds after it.
		var fresh := smoothstep(0.0, 0.75, rain)
		flow = move_toward(flow, fresh, delta / 6.0) if _begun else fresh
		var hard := smoothstep(0.5, 0.9, rain)
		pour = move_toward(pour, hard, delta / 6.0) if _begun else hard
		_begun = true
		var run := lerpf(0.05, 0.35 + speed * 0.018, moving)
		var hits := lerpf(0.05, 0.75, moving) * (0.3 + rain) * minf(rain * 20.0, 1.0)
		gone.x = fposmod(gone.x + run / RUN_GAP * delta, WRAP)
		gone.y = fposmod(gone.y + run * 1.25 / STREAM_GAP * delta, WRAP)
		gone.z = fposmod(gone.z + hits * delta, WRAP)
		tremble = fposmod(tremble + delta * 2.0, TAU)

func update(delta: float, rain: float, speed: float) -> void:
	# Soaks in ~30 s of rain; dries over a few minutes once it stops. A journey that starts in
	# the rain starts with the glass already wet.
	if _fresh and rain > 0.02: wet = clampf(0.35 + rain, 0.0, 1.0)
	_fresh = false
	if rain > 0.02: wet = move_toward(wet, clampf(0.35 + rain, 0.0, 1.0), delta / 30.0)
	else: wet = move_toward(wet, 0.0, delta / lerpf(240.0, 90.0, water.moving))
	var coach := _coach()
	if coach < 0 or wet <= 0.001 or hidden:
		_clear(); return
	var tv = game.tv
	var model: Node3D = tv.models[coach]
	var key := "%s|%d" % [tv.formation[coach].model, model.get_instance_id()]
	if key != _key:
		_clear()
		_key = key
		if game.cam.mode != 1: bars.put(model, str(tv.formation[coach].model), preload("res://game/windshield_view.gd").taa_marks)
		var leaves: Array = tv.passenger_portals[coach].leaves if coach < tv.passenger_portals.size() else []
		var panes := Panes.of(model, str(tv.formation[coach].model), leaves)
		if panes.side == null: return
		if _material == null:
			_material = ShaderMaterial.new()
			_material.shader = SHADER
			_material.render_priority = 20
			if preload("res://game/windshield_view.gd").taa_marks:
				_mark = ShaderMaterial.new()
				_mark.shader = MARK
				_mark.render_priority = 22
				_material.next_pass = _mark
		_overlay = _lay(model, panes.side)
		for door: Array in panes.doors:
			var on := model.find_child(door[0], true, false) as Node3D
			if on != null: _doors.append(_lay(on, door[1]))
		for leaf: Dictionary in leaves:
			var sheet: ArrayMesh = panes.leaves.get(Panes.leaf_id(leaf))
			if sheet == null: continue
			_doors.append(_lay(model, sheet)); _leaves.append([leaf, _doors[-1]])
	for l: Array in _leaves:
		l[1].transform = l[0].node.transform * (l[0].rest as Transform3D).affine_inverse()
		l[1].visible = l[0].amount < .98 or l[0].kind != "pocket"
	var back := float(tv._direction(coach))
	water.step(delta, rain, speed, back)
	bars.update(delta, model.global_transform.affine_inverse() * get_viewport().get_camera_3d().global_position, water, wet, speed, back, PortedView.saloon_lamps(maxf(NightLights._night, WeatherState.shelter), WeatherState.darkness))
	if _overlay == null: return
	_material.set_shader_parameter("night", NightLights._night)
	_material.set_shader_parameter("inside", Mirror.lamp_level(tv) if game.cam.mode != 1 else 0.0)
	for m: ShaderMaterial in [_material, _mark]:
		if m == null: continue
		m.set_shader_parameter("dir", water.dir)
		m.set_shader_parameter("gone", water.gone)
		m.set_shader_parameter("wet", wet)
		m.set_shader_parameter("flow", water.flow)
		m.set_shader_parameter("pour", water.pour)
		m.set_shader_parameter("moving", water.moving)
		m.set_shader_parameter("tremble", water.tremble)

## The coach whose windows you look through: your seat's or the one you walk in; -1 otherwise.
func _coach() -> int:
	if game == null or game.get("tv") == null or game.cam == null: return -1
	var tv = game.tv
	# The imported fleet only (the old LHB and MEMU views have their own glass).
	if not (tv is PortedView) or tv.cars.is_empty(): return -1
	if game.walker != null and game.walker.active:
		var car: int = tv.walk_car
		return car if car >= 0 and not game.walker.platform.outside else -1
	if game.cam.mode == 2: return int(tv.passenger_coach)
	# In the cab, the cab's own side windows (the driver's and the assistant's) stream too.
	if game.cam.mode == 1: return tv.cars.size() - 1 if game.train.cab_end == 2 else 0
	return -1

func _lay(on: Node3D, sheet: ArrayMesh) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = "WindowRain"; node.mesh = sheet; node.material_override = _material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	on.add_child(node)
	return node

func _clear() -> void:
	for node: Node in _doors + [_overlay]:
		if node != null and is_instance_valid(node): node.queue_free()
	_overlay = null; _doors = []; _leaves = []
	bars.drop()
	_key = ""
