extends Node
## Rain on the side windows of the coach you sit or walk in, and of the cab you drive from
## (presentation only; docs/windshield-rain.md). Overlays the coach's side glass from inside with
## game/shaders/coach_window_rain.gdshader: beading at a stand, streaks driven back along the
## glass on the move. The glass soaks over half a minute of rain and dries over a few minutes.
const CabGlass := preload("res://game/cab_glass.gd")
const PortedView := preload("res://game/ported_train_view.gd")
const NightLights := preload("res://game/train_night_lights.gd")
const SHADER := preload("res://game/shaders/coach_window_rain.gdshader")
const MARK := preload("res://game/shaders/coach_window_mark.gdshader")

var game
var wet := 0.0
## Not drawn (the GPU A/B of --glass-gpu).
var hidden := false
var _overlay: MeshInstance3D
var _material: ShaderMaterial
var _mark: ShaderMaterial
var _key := ""
var _time := 0.0
var _fresh := true
static var _meshes := {}

func update(delta: float, rain: float, speed: float) -> void:
	_time += delta
	# Soaks in ~30 s of rain; dries over a few minutes once it stops. A journey that starts in
	# the rain starts with the glass already wet.
	if _fresh and rain > 0.02: wet = clampf(0.35 + rain, 0.0, 1.0)
	_fresh = false
	if rain > 0.02: wet = move_toward(wet, clampf(0.35 + rain, 0.0, 1.0), delta / 30.0)
	else: wet = move_toward(wet, 0.0, delta / 240.0)
	var coach := _coach()
	if coach < 0 or wet <= 0.001 or hidden:
		_clear(); return
	var tv = game.tv
	var model: Node3D = tv.models[coach]
	var key := "%s|%d" % [tv.formation[coach].model, model.get_instance_id()]
	if key != _key:
		_clear()
		_key = key
		var mesh := side_windows(model, str(tv.formation[coach].model))
		if mesh == null: return
		if _material == null:
			_material = ShaderMaterial.new()
			_material.shader = SHADER
			_material.render_priority = 20
			if preload("res://game/windshield_view.gd").taa_marks:
				_mark = ShaderMaterial.new()
				_mark.shader = MARK
				_mark.render_priority = 22
				_material.next_pass = _mark
		_overlay = MeshInstance3D.new()
		_overlay.name = "WindowRain"
		_overlay.mesh = mesh
		_overlay.material_override = _material
		_overlay.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		model.add_child(_overlay)
	if _overlay == null: return
	_material.set_shader_parameter("time", _time)
	_material.set_shader_parameter("speed", speed)
	_material.set_shader_parameter("wet", wet)
	_material.set_shader_parameter("rain", rain)
	_material.set_shader_parameter("back", float(tv._direction(coach)))
	_material.set_shader_parameter("night", NightLights._night)
	if _mark != null:
		for k in ["time", "speed", "wet", "back"]: _mark.set_shader_parameter(k, _material.get_shader_parameter(k))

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

func _clear() -> void:
	if _overlay != null and is_instance_valid(_overlay): _overlay.queue_free()
	_overlay = null
	_key = ""

## The side windows of a coach model, from inside: triangles facing the coach's centre line, a
## few millimetres in, UV = (along the coach, up) in metres. One mesh per model type.
static func side_windows(model: Node3D, key: String) -> ArrayMesh:
	if _meshes.has(key): return _meshes[key]
	var inside := PackedVector3Array()
	var outside := PackedVector3Array()
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh == null or str(mesh.name).begins_with("Shadow_") or "DOOR" in str(mesh.name).to_upper(): continue
		var xf := CabGlass.to_root(model, mesh)
		for s in mesh.mesh.get_surface_count():
			if not CabGlass.is_window_material(mesh.get_active_material(s)): continue
			var arrays := mesh.mesh.surface_get_arrays(s)
			var vs: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			var count := idx.size() / 3 if not idx.is_empty() else vs.size() / 3
			for t in count:
				var a := xf * vs[idx[t * 3] if not idx.is_empty() else t * 3]
				var b := xf * vs[idx[t * 3 + 1] if not idx.is_empty() else t * 3 + 1]
				var c := xf * vs[idx[t * 3 + 2] if not idx.is_empty() else t * 3 + 2]
				var n := (b - a).cross(c - a)
				if n.length_squared() < 1e-12: continue
				n = n.normalized()
				if absf(n.x) < 0.75: continue
				var centre := (a + b + c) / 3.0
				if absf(centre.x) < 0.9: continue
				# One sheet per window: the faces towards the inside where the glass has both.
				if n.x * centre.x > 0.0: outside.append_array([a, b, c])
				else: inside.append_array([a, b, c])
	var tris := inside if not inside.is_empty() else outside
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	for p in tris:
		verts.append(p + Vector3(-signf(p.x) * 0.004, 0, 0))
		uvs.append(Vector2(p.z, p.y))
	if verts.is_empty():
		_meshes[key] = null
		return null
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	var result := ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_meshes[key] = result
	return result
