extends RefCounted
## The people of the railway (docs/people.md): MPFB figures at three levels of detail, one
## shared material per figure, garment palettes, and the walking rules both crowds use
## (game/passenger_crowd.gd on and around trains, game/platform_crowd_view.gd waiting on
## platforms). No skeletons: game/shaders/passenger_real.gdshader moves every vertex.

## Standing figures. The first six also exist seated and ride the trains; the rest only
## wait on platforms.
const PEOPLE := ["man_mundu", "man_trousers", "man_phone", "woman_sari", "woman_churidar", "elder_mundu", "school_boy", "woman_bag", "man_office"]
const RIDERS := 6
## Passenger id -> rider; an even mix of men and women.
const STYLE := [0, 3, 1, 4, 2, 3, 5, 4]
## Full mesh to LOD_NEAR metres, about 2800 triangles to LOD_MID, about 700 beyond, nothing past LOD_END.
const LOD_NEAR := 25.0
const LOD_MID := 70.0
const LOD_END := 240.0
## A person changes level a little later than they changed the other way, so nobody flickers.
const LOD_SLACK := 1.08
const SHADER := preload("res://game/shaders/passenger_real.gdshader")

const SHIRTS := ["a9c4de", "ecece6", "e6dcc0", "c4c6c8", "b5cdb0", "e2bec0", "8fb3d9", "cdb999", "5e7fa8", "8e9c78", "7a3038", "c9a04a"]
const ELDER_SHIRTS := ["eeede6", "eeede6", "e8dfc8", "eeede6", "dfe6ee", "e8dfc8", "d8d8d4", "e9e0b0", "eeede6", "e8dfc8", "d5cdb4", "eeede6"]
const OFFICE_SHIRTS := ["dfe4ec", "ecece6", "c9d8e8", "e6dcc0", "d6d8da", "cfe0cc", "e8d4d4", "ecece6", "b8cce2", "e3dcc6", "dfe4ec", "c4c6c8"]
const TEES := ["24365a", "6e2630", "3a3c40", "e8e8e4", "1f5a44", "a83232", "c79a3a", "6f9ccb", "1c1c1e", "8a8c90", "2b6f78", "5e6b3a"]
const TROUSERS := ["34363c", "232c44", "1e1e22", "3e3228", "8c7a5a", "5c5e64", "3a4030", "46505c"]
const JEANS := ["3a4a68", "2a3550", "4e6488", "1e2230", "5a6e8e", "33405a", "252830", "6a7a94"]
const MUNDUS := ["efede4", "efede4", "e9e1cc", "efede4", "c9772e", "efede4", "e9e1cc", "7f9fbe"]
const ELDER_MUNDUS := ["efede4", "efede4", "e9e1cc", "efede4", "efede4", "e9e1cc", "efede4", "efede4"]
const SARIS := ["80162f", "1e5b3c", "c9952b", "27408b", "b02a6b", "5b2a7a", "d0662a", "1f7377", "eae0c4", "b32025", "1a6e8e", "b8437a"]
const KURTAS := ["1e7678", "d0a02e", "d4628c", "2f5fa8", "2e7d4a", "7e2238", "6a3f96", "d9702e", "edebe4", "232326", "b83a52", "35a0a0"]
const LEGGINGS := ["e2d6be", "eceae2", "26262a", "e2d6be", "283458", "6a2030", "c8982e", "1f6a6c"]
const UNIFORM_SHIRTS := ["e8ecf0", "e8ecf0", "bcd0e4", "e8ecf0", "eae6d0", "bcd0e4", "e8ecf0", "e8ecf0", "c8d8c8", "e8ecf0", "bcd0e4", "e8ecf0"]
const UNIFORM_TROUSERS := ["222c54", "222c54", "6e6248", "1f3c30", "222c54", "5a2028", "3a3c44", "222c54"]
## [upper garment colours (12), lower garment colours (8)] for each figure; sRGB.
const PALETTES := {
	man_mundu = [SHIRTS, MUNDUS], man_trousers = [SHIRTS, TROUSERS], man_phone = [TEES, JEANS],
	woman_sari = [SARIS, LEGGINGS], woman_churidar = [KURTAS, LEGGINGS], elder_mundu = [ELDER_SHIRTS, ELDER_MUNDUS],
	school_boy = [UNIFORM_SHIRTS, UNIFORM_TROUSERS], woman_bag = [KURTAS, LEGGINGS], man_office = [OFFICE_SHIRTS, TROUSERS]}

static var _figures := {}
static var _manifest := {}
static var _lock := Mutex.new()
## Scales the level-of-detail distances (the graphics option for passengers).
static var detail := 1.0
## True once a running game keeps the people's clock (simulation time); otherwise the first
## crowd that draws keeps it from the wall clock (tools/look.gd).
static var game_clock := false
static var _clock_frame := -1

static func kind(person: String, is_seated: bool) -> String:
	return ("pax_seated_" if is_seated else "pax_") + person

static func manifest() -> Dictionary:
	if _manifest.is_empty():
		_manifest = JSON.parse_string(FileAccess.get_file_as_string("res://assets/models/people/manifest.json"))
	return _manifest

## {meshes: [full, mid, low], material, pose: Transform3D, info} of "pax_..." (main thread).
static func figure(kind_name: String) -> Dictionary:
	_lock.lock()
	var found: Dictionary = _figures.get(kind_name, {})
	_lock.unlock()
	if not found.is_empty(): return found
	var info: Dictionary = manifest().get(kind_name, {})
	var scene: Node = (load("res://assets/models/people/" + kind_name + ".glb") as PackedScene).instantiate()
	var parts := {}
	_collect(scene, Transform3D.IDENTITY, parts)
	scene.free()
	var full: Dictionary = parts.get(kind_name, parts.values()[0])
	var material := ShaderMaterial.new()
	material.shader = SHADER
	var imported: Material = (full.mesh as Mesh).surface_get_material(0)
	if imported is BaseMaterial3D: material.set_shader_parameter("albedo_tex", (imported as BaseMaterial3D).albedo_texture)
	_configure(material, kind_name, info, full.transform.affine_inverse())
	var meshes := []
	for suffix in ["", "_lod1", "_lod2"]:
		var part: Dictionary = parts.get(kind_name + suffix, full)
		var mesh: Mesh = (part.mesh as Mesh).duplicate()
		for surface in mesh.get_surface_count(): mesh.surface_set_material(surface, material)
		meshes.append(mesh)
	found = {meshes = meshes, material = material, pose = full.transform, info = info}
	_lock.lock()
	_figures[kind_name] = found
	_lock.unlock()
	return found

static func _collect(node: Node, parent: Transform3D, out: Dictionary) -> void:
	var pose: Transform3D = parent * node.transform if node is Node3D else parent
	if node is MeshInstance3D: out[String(node.name)] = {mesh = node.mesh, transform = pose}
	for child in node.get_children(): _collect(child, pose, out)

static func _configure(material: ShaderMaterial, kind_name: String, info: Dictionary, to_mesh: Transform3D) -> void:
	var is_seated: bool = info.get("seated", false)
	material.set_shader_parameter("seated", is_seated)
	var pivots: Dictionary = info.get("pivots", {})
	var at := func(key: String, fallback: Vector3) -> Vector3:
		if not pivots.has(key): return fallback
		var v: Array = pivots[key]
		return to_mesh * Vector3(v[0], v[1], v[2])
	var hip_l: Vector3 = at.call("hip_L", Vector3(-.1, .9, 0))
	var hip_r: Vector3 = at.call("hip_R", Vector3(.1, .9, 0))
	material.set_shader_parameter("hip", Vector2((hip_l.y + hip_r.y) * .5, (hip_l.z + hip_r.z) * .5))
	if not is_seated:
		material.set_shader_parameter("knee_y", (at.call("knee_L", Vector3(0, .5, 0)).y + at.call("knee_R", Vector3(0, .5, 0)).y) * .5)
		material.set_shader_parameter("ankle_y", (at.call("ankle_L", Vector3(0, .08, 0)).y + at.call("ankle_R", Vector3(0, .08, 0)).y) * .5)
	var shoulder_l: Vector3 = at.call("shoulder_L", Vector3(-.18, 1.4, 0))
	var chest: Vector3 = at.call("chest", Vector3(0, shoulder_l.y - .12, 0))
	material.set_shader_parameter("chest_y", maxf(chest.y, hip_l.y + .25))
	var neck: Vector3 = at.call("neck", Vector3(0, shoulder_l.y + .07, 0))
	var head: Vector3 = at.call("head", neck + Vector3(0, .09, 0))
	material.set_shader_parameter("neck", (neck + head) * .5)
	material.set_shader_parameter("neck_span", Vector2(neck.y, neck.y + .045))
	for key in ["shoulder_L", "shoulder_R", "elbow_L", "elbow_R"]:
		if pivots.has(key): material.set_shader_parameter(key.to_lower(), at.call(key, Vector3.ZERO))
	var carry: String = info.get("carry", "")
	material.set_shader_parameter("arm_free", Vector2(0.0 if carry == "office_bag" else 1.0, 0.0 if info.get("arm_r_held", false) else 1.0))
	material.set_shader_parameter("head_down", .3 if info.get("arm_r_held", false) else 0.0)
	var person: String = kind_name.trim_prefix("pax_seated_").trim_prefix("pax_")
	var palettes: Array = PALETTES.get(person, [SHIRTS, TROUSERS])
	var reference: Array = info.get("reference", [])
	material.set_shader_parameter("upper_palette", tints(palettes[0], reference))
	material.set_shader_parameter("lower_palette", tints(palettes[1], reference))

## What the baked light-neutral garment is multiplied by to become each palette colour (linear).
static func tints(colours: Array, reference: Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	var base := Color(1, 1, 1)
	if reference.size() == 3: base = Color(pow(reference[0], 2.2), pow(reference[1], 2.2), pow(reference[2], 2.2))
	for hex: String in colours:
		var c := Color(hex).srgb_to_linear()
		out.append(Vector3(c.r / base.r, c.g / base.g, c.b / base.b))
	return out

## 0 full mesh, 1 mid, 2 low, 3 not drawn. `previous` (-1 none) gives hysteresis.
static func lod_for(distance: float, previous: int = -1) -> int:
	var d := distance / maxf(detail, .25)
	var bounds := [LOD_NEAR, LOD_MID, LOD_END]
	for level in 3:
		var limit: float = bounds[level]
		# Staying at a finer level is allowed a little further out than entering it.
		if previous >= 0 and previous <= level: limit *= LOD_SLACK
		if d <= limit: return level
	return 3

## Per-person seed 0..1 from an id: everything that differs between people hangs on it.
static func seed_of(id: int) -> float:
	return fposmod(float(id) * .6180339887, 1.0)

## How long a step this person takes at `speed` m/s: short at a shuffle, long at a stride;
## shorter in a sari or mundu.
static func step_length(speed: float, person_seed: float, skirt: bool) -> float:
	return clampf(.30 + .30 * speed, .30, .74) * (.92 + .16 * fposmod(person_seed * 7.31, 1.0)) * (.72 if skirt else 1.0)

## Gait cycles covered by walking `distance` metres with that step: a cycle is two steps, so
## a foot on the ground goes back under the body exactly as fast as the body moves.
static func gait_cycles(distance: float, step: float) -> float:
	return distance / (2.0 * maxf(step, .05))

## Instance data for the shader: seed, step length (0 standing; `walk` 0..1 eases it in and
## out), gait phase in cycles, fade and whether the person attends to something.
static func custom(person_seed: float, step: float, walk: float, cycles: float, fade: float = 1.0, attends: bool = false) -> Color:
	return Color(person_seed, step * clampf(walk, 0, 1), fposmod(cycles + person_seed, 1.0), clampf(fade, 0, 1) + (2.0 if attends else 0.0))

## The figure a passenger id rides and walks as.
static func rider(id: int) -> String:
	return PEOPLE[STYLE[posmod(id, STYLE.size())]]

static func wears_skirt(person: String) -> bool:
	return person in ["man_mundu", "woman_sari", "elder_mundu"]

## Sets every loaded figure's clock. The game passes simulation time; without a game
## (tools/look.gd) the crowds call tick() and the wall clock runs the idle movement.
static func set_time(time: float) -> void:
	for key in _figures: (_figures[key].material as ShaderMaterial).set_shader_parameter("simulation_time", time)

static func tick() -> void:
	if game_clock: return
	var frame := Engine.get_process_frames()
	if frame == _clock_frame: return
	_clock_frame = frame
	set_time(Time.get_ticks_msec() * .001)
