extends RefCounted
## Rain on the bars of the open windows (sleeper, general and 2S coaches, MEMU, DEMU, Amrit Bharat) of the coach you sit or
## walk in, near your eye (presentation only; docs/windshield-rain.md "Window bars"). The bars, pane edges and sills are the
## model's own (game/window_bars_data.gd). game/coach_window_rain.gd makes it, tells it the weather and lets it go.
const Data := preload("res://game/window_bars_data.gd")
const DROPS := preload("res://game/shaders/window_bar_drops.gdshader")
const MARK := preload("res://game/shaders/window_bar_mark.gdshader")
const FILM := preload("res://game/shaders/window_bar_film.gdshader")
const NEAR := 2.5           # m from the eye to the nearest of a window: it has drops
const STEP := 0.4           # the eye has gone this far: they are picked again
const PLACES := 48          # quads an edge
const PLACE := 0.0135       # m, as in window_bar_drops.gdshaderinc
const MOST := 160           # edges at once
const WRAP := 1024.0

var _root: Node3D
var _drops: MultiMeshInstance3D
var _film: MultiMeshInstance3D
var _materials: Array[ShaderMaterial] = []
var _windows: Array = []
var _picked := Vector3.INF
var _drips := 0.0
var _speed := -1.0
var _pull := 0.0
static var _quads: ArrayMesh
static var _tube: ArrayMesh

static func has(model: String) -> bool: return Data.WINDOWS.has(model)

func put(model: Node3D, key: String, marks: bool) -> void:
	drop()
	if not has(key): return
	_windows = Data.WINDOWS[key]
	if _quads == null: _make_meshes()
	if _materials.is_empty():
		for shader: Shader in [DROPS, FILM, MARK]:
			var m := ShaderMaterial.new(); m.shader = shader; _materials.append(m)
		_materials[0].render_priority = 19 # before the pane, which stands nearer the eye
		_materials[1].render_priority = 18
		_materials[2].render_priority = 22
		if marks: _materials[0].next_pass = _materials[2]
	_root = Node3D.new(); _root.name = "WindowBarsRain"; model.add_child(_root)
	_film = _batch("Film", _tube, _materials[1]); _drops = _batch("Drops", _quads, _materials[0])
	_picked = Vector3.INF; _speed = -1.0

func _batch(called: String, mesh: Mesh, material: Material) -> MultiMeshInstance3D:
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D; many.use_custom_data = true; many.use_colors = true
	many.mesh = mesh; many.instance_count = MOST; many.visible_instance_count = 0
	var node := MultiMeshInstance3D.new(); node.name = called; node.multimesh = many; node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_root.add_child(node)
	return node

func drop() -> void:
	if _root != null and is_instance_valid(_root): _root.queue_free()
	_root = null; _drops = null; _film = null

## `eye` in the coach's frame; `water` coach_window_rain.gd's Flow; `back` +1: the rear is +z; `lamps` how bright the
## saloon's are (0 .. 1.15).
func update(delta: float, eye: Vector3, water, wet: float, speed: float, back: float, lamps: float) -> void:
	if _root == null: return
	if not _picked.is_finite() or eye.distance_squared_to(_picked) > STEP * STEP: _pick(eye)
	var gained := 0.0 if _speed < 0.0 or delta <= 0.0 else clampf((speed - _speed) / delta, -1.5, 1.5)
	_speed = speed
	_pull = lerpf(_pull, gained, 1.0 - exp(-delta / 0.6))
	var rate := life_rate(water.flow, water.moving, wet)
	_drips = fposmod(_drips + rate * delta, WRAP)
	for m in _materials:
		m.set_shader_parameter("drips", _drips)
		m.set_shader_parameter("wet", wet)
		m.set_shader_parameter("flow", water.flow)
		m.set_shader_parameter("inside", lamps * 0.4)
	for m: ShaderMaterial in [_materials[0], _materials[2]]:
		m.set_shader_parameter("rate", rate)
		m.set_shader_parameter("moving", water.moving)
		m.set_shader_parameter("tremble", water.tremble)
		m.set_shader_parameter("shift", slide(speed, _pull, back))
		m.set_shader_parameter("blown", back * push(speed))

## Drops' lives a second: some four seconds each in heavy rain at a stand, quicker at speed, slow after the rain.
static func life_rate(flow: float, moving: float, wet: float) -> float:
	return 0.03 * wet + flow * lerpf(0.22, 0.50, moving)

## m along the bar while a drop hangs: the wind pushes it back; starting too, braking forwards.
static func slide(speed: float, pull: float, back: float) -> float:
	return clampf(back * (speed * 0.0006 + pull * 0.03), -0.035, 0.035)

## m/s2 on a loose drop: the air by the window goes at about half the train's speed; such a drop falls at 9 m/s at most.
static func push(speed: float) -> float:
	return 9.8 * pow(speed * 0.5 / 9.0, 2.0)

## The edges of the windows near `eye`: [[start, custom, more], ...] for the drops and for the film.
static func edges_near(windows: Array, eye: Vector3) -> Array:
	var out := []
	for w: Array in windows:
		if Vector2(maxf(maxf(w[1] - eye.z, eye.z - w[2]), 0.0), w[0] * w[5] - eye.x).length() > NEAR: continue
		var long: float = w[2] - w[1]; var seed_ := absf(fmod(w[1] * 7.31 + w[0] * 3.7, 50.0))
		for i in w[6].size():
			var e: Array = w[6][i]; var start := Vector3(e[0], e[1], w[1])
			# (48 places are 65 cm; a longer bar has two rows of them, end to end.)
			var parts := ceili(long / (PLACES * PLACE))
			for part in parts:
				var piece := long / parts
				out.append([start + Vector3(0, 0, part * piece), Color(piece, e[2], seed_ + i * 1.37 + part * 5.1, 0.0), Color(e[1] - w[3], 0, 0, 0)])
		if w[5] - w[4] > .03: # the sill, from outside in
			out.append([Vector3(w[0] * w[5], w[3], w[1]), Color(long, 0.0, seed_ + 17.0, 1.0), Color(0.0, w[0] * (w[4] - w[5]), 0, 0)])
	return out

func _pick(eye: Vector3) -> void:
	_picked = eye
	var edges := edges_near(_windows, eye)
	var n := mini(edges.size(), MOST); var box := AABB(edges[0][0], Vector3.ZERO) if n > 0 else AABB()
	for i in n:
		var e: Array = edges[i]
		for many: MultiMesh in [_drops.multimesh, _film.multimesh]:
			many.set_instance_transform(i, Transform3D(Basis.IDENTITY, e[0]))
			many.set_instance_custom_data(i, e[1]); many.set_instance_color(i, e[2])
		box = box.expand(e[0]).expand(e[0] + Vector3(0, 0, e[1].r))
	for node: MultiMeshInstance3D in [_drops, _film]:
		node.multimesh.visible_instance_count = n; node.custom_aabb = box.grow(.15)

static func _make_meshes() -> void:
	var v := PackedVector3Array(); var uv := PackedVector2Array(); var at := PackedInt32Array()
	for i in PLACES:
		for c: Vector3 in [Vector3(-1, -1, 0), Vector3(1, -1, 0), Vector3(1, 1, 0), Vector3(-1, 1, 0)]:
			v.append(c); uv.append(Vector2(i, 0))
		for k: int in [0, 1, 2, 0, 2, 3]: at.append(i * 4 + k)
	_quads = _mesh(v, uv, PackedVector3Array(), at)
	v = PackedVector3Array(); uv = PackedVector2Array(); var n := PackedVector3Array()
	const SIDES := 10
	for i in SIDES:
		var quad := []
		for k in [i, i + 1]:
			var a: float = TAU * float(k) / SIDES; quad.append(Vector3(cos(a), sin(a), 0))
		for c: Array in [[0, 0], [0, 1], [1, 1], [0, 0], [1, 1], [1, 0]]:
			v.append(quad[c[0]] + Vector3(0, 0, c[1])); n.append(quad[c[0]]); uv.append(Vector2(float(i + c[0]) / SIDES, c[1]))
	_tube = _mesh(v, uv, n, PackedInt32Array())

static func _mesh(v: PackedVector3Array, uv: PackedVector2Array, n: PackedVector3Array, at: PackedInt32Array) -> ArrayMesh:
	var arrays := []; arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v; arrays[Mesh.ARRAY_TEX_UV] = uv
	if not n.is_empty(): arrays[Mesh.ARRAY_NORMAL] = n
	if not at.is_empty(): arrays[Mesh.ARRAY_INDEX] = at
	var mesh := ArrayMesh.new(); mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
