extends Node
## The air over each train near the camera, for the water on its body (docs/wet-weather.md,
## 7 December 2026; the user: "water runs over trains surfaces proportional to the actual rain
## ... cover our trains near camera. Don't bother for AI trains unless the camera is near them").
## Each car of your own train and of any train within RANGE of the camera gets the air moving
## past it (world space, m/s: the wind less the car's own motion) as the instance uniform
## `train_air` of its meshes; the body shaders slant the running water by it and blow the beads
## off. A train out of range goes back to still air once (water running straight down, as
## before). Nothing is written in dry weather. Presentation only.
const WeatherState := preload("res://game/weather_state.gd")
const RANGE := 150.0
## A car's air is written again when it has changed by this much (m/s).
## (1.5 until 8 December 2026: each step moved the slant of the running water, so the pattern on
## the body shifted sideways in jumps as the train gathered speed.)
const STEP := .4
## Cars written a frame at most (each is 20-40 meshes).
const CARS_A_FRAME := 2
var game
var _scan := 0.0
var _near := []            # train views in range
var _last := {}            # view id -> [first car's position, time]
var _velocity := {}        # view id -> Vector3
var _queue := []           # [car, air] to write
var _dressed := {}         # car instance id -> true (has a non-zero air)
## Development: cars written since the start.
var written := 0

func update(delta: float, wetness: float) -> void:
	if game == null: return
	if wetness <= 0.0:
		if not _dressed.is_empty(): _reset_all()
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null: return
	_scan -= delta
	if _scan <= 0.0:
		_scan = .25
		_pick(cam.global_position)
	var now := Time.get_ticks_msec() * .001
	var wind := Vector3(WeatherState.wind.x, 0.0, WeatherState.wind.y)
	for view in _near:
		if not is_instance_valid(view) or view.cars.is_empty(): continue
		var cars: Array = view.cars
		var v := _train_velocity(view, now)
		var speed := v.length()
		for i in cars.size():
			var car = cars[i]
			if not is_instance_valid(car): continue
			# Each car moves along its own length (a train on a curve).
			# The car's own motion only: with the gusting wind added, the water on a standing train's
			# side slid about with every gust (the user: "the texture moves").
			var air := Vector3.ZERO
			if speed > .3:
				var here: Vector3 = (car as Node3D).global_position
				var other: Vector3 = (cars[i + 1] as Node3D).global_position if i + 1 < cars.size() and is_instance_valid(cars[i + 1]) else ((cars[i - 1] as Node3D).global_position if i > 0 else here - v)
				var along := (other - here).normalized() if other.distance_squared_to(here) > .01 else v.normalized()
				air -= along * speed * signf(along.dot(v) if absf(along.dot(v)) > .001 else 1.0)
			var had: Vector3 = (car as Node).get_meta("train_air", Vector3.ZERO)
			if had.distance_to(air) >= STEP or (air.length() < .2 and had.length() >= .2):
				(car as Node).set_meta("train_air", air)
				_queue.append([car, air])
	var budget := CARS_A_FRAME
	while budget > 0 and not _queue.is_empty():
		var entry: Array = _queue.pop_front()
		if is_instance_valid(entry[0]):
			_write(entry[0], entry[1])
			budget -= 1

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
			close = eye.distance_to(a + (b - a) * t) < RANGE
		if close: chosen.append(view)
	for view in _near:
		if is_instance_valid(view) and not chosen.has(view): _still(view)
	_near = chosen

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
			_queue.append([car, Vector3.ZERO])
	_last.erase(view.get_instance_id()); _velocity.erase(view.get_instance_id())

## Writes a car's air again with what it has now (its simulated drops came or went).
func refresh(car) -> void:
	if is_instance_valid(car): _queue.append([car, (car as Node).get_meta("train_air", Vector3.ZERO)])

func _reset_all() -> void:
	_queue.clear()
	for id in _dressed.keys():
		var car = instance_from_id(id)
		if is_instance_valid(car):
			(car as Node).set_meta("train_air", Vector3.ZERO)
			_write(car, Vector3.ZERO)
	_dressed.clear(); _near = []; _last.clear(); _velocity.clear()

func _write(car, air: Vector3) -> void:
	var meshes: Array = (car as Node).get_meta("train_air_meshes", [])
	if meshes.is_empty():
		for node in (car as Node).find_children("*", "GeometryInstance3D", true, false): meshes.append(node)
		(car as Node).set_meta("train_air_meshes", meshes)
	# (Plus 2 on a car that carries the simulated drops, meta `train_body_water` set by
	# game/weather_body_water.gd: the body shader then leaves its own running drops out, at a
	# stand as well.)
	var layer := 2.0 if (car as Node).get_meta("train_body_water", false) else 0.0
	var value := Vector4(air.x, air.y, air.z, (1.0 if air != Vector3.ZERO else 0.0) + layer)
	for mesh in meshes:
		if is_instance_valid(mesh): (mesh as GeometryInstance3D).set_instance_shader_parameter("train_air", value)
	if air == Vector3.ZERO and layer == 0.0: _dressed.erase((car as Node).get_instance_id())
	else: _dressed[(car as Node).get_instance_id()] = true
	written += 1
