extends Node
## The graphics driver's programs for the journey, asked for from Home on (docs/load-time.md).
## With the driver's own cache empty (a new version, a new driver) a start needs some 1,900
## of them, a thousand processor seconds, and asked for the first only when the scenery came
## in, after twenty seconds with most of the processor idle.
##
## The engine makes a surface's programs when the surface enters a world, seen or not, from
## its vertex layout and its material's shader. data/prepared/pipelines.res holds one
## three-cornered mesh for each such pair met in the starts the build makes
## (`-- --note-pipelines=<file>`, tools/gather-shader-cache.mjs). They enter a small world of
## their own, with the journey's effects and lights in it because the programs depend on those,
## a helping at a time (loading_curtain.gd says why), and are let go when the journey is in view.
const LIST := "res://data/prepared/pipelines.res"
const FRAMES_FIRST := 3 # the effects are drawn before the first mesh comes
static var on: Node
static var off := OS.get_environment("TRAIN_GAME_PIPELINES_AHEAD") == "0"
var curtain = preload("res://game/loading_curtain.gd").new()
var options # graphics_options.gd, for the player's own settings
var _view: SubViewport
var _meshes: Array = [] # each [shape, material, whether it fades]
var _shapes := {}
var _ready_materials: Array[Material] = []
var _fresh := false # the last one had a shader of its own
var _shaders := {} # code -> Shader
var _next := 0
var _frames := 0
var _path_asked := false

static func begin(tree: SceneTree) -> void:
	if off or on != null or DisplayServer.get_name() == "headless" or not ResourceLoader.exists(LIST): return
	on = load("res://game/pipelines_ahead.gd").new()
	on.name = "PipelinesAhead"; on.process_mode = Node.PROCESS_MODE_ALWAYS
	tree.root.add_child.call_deferred(on)

static func end() -> void:
	if on != null and is_instance_valid(on): on.queue_free()
	on = null

## Also from inside the journey's set-up, where no frame is processed (start_screen.gd beat()).
static func step() -> void:
	if on != null and is_instance_valid(on) and on.is_inside_tree(): on._step()

func _ready() -> void:
	ResourceLoader.load_threaded_request(LIST)

func _process(_delta: float) -> void: _step()

func _step() -> void:
	if _view == null:
		if ResourceLoader.load_threaded_get_status(LIST) != ResourceLoader.THREAD_LOAD_LOADED: return
		var list: Resource = ResourceLoader.load_threaded_get(LIST)
		_meshes = list.get_meta("surfaces"); _shapes = list.get_meta("shapes")
		_make_view(list)
		return
	_frames += 1
	if _frames < FRAMES_FIRST: return
	if _frames == 20: _plain()
	# Every shader first: the renderer waits for one while it is made, and waiting takes jobs
	# from the queue. With programs of seconds in it Home stood still for as long.
	if _frames <= 20: return
	if _ready_materials.size() < _meshes.size():
		var began := Time.get_ticks_usec()
		while _ready_materials.size() < _meshes.size() and Time.get_ticks_usec() - began < 4000:
			var material := _material(_meshes[_ready_materials.size()][1])
			material.get_rid(); _ready_materials.append(material)
			if _fresh: _fresh = false; break
		return
	curtain._count()
	if _next >= _meshes.size():
		if _view.render_target_update_mode != SubViewport.UPDATE_DISABLED and curtain._quiet > 3: _view.render_target_update_mode = SubViewport.UPDATE_DISABLED
		return
	# One kind at a time (six to a dozen programs), and only while half the threads are free:
	# the render thread is one of the pool's, takes what is left over, and Home stands still.
	if curtain._helping <= 0: return
	var room := 1
	for i in mini(room, _meshes.size() - _next):
		var node := MeshInstance3D.new()
		node.mesh = _shapes[_meshes[_next][0]]
		node.material_override = _ready_materials[_next]
		if _meshes[_next][2]: # fades with distance: programs for its half-seen state as well
			node.visibility_range_end = 50000.0; node.visibility_range_end_margin = 10.0
			node.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		_next += 1
		node.position = Vector3(0, -5000, 0) # behind the camera: never drawn
		_view.add_child(node)
	curtain._helping = 0

## Kept apart from the shapes in the file: a mesh read with its material on has its programs
## made there and then, one mesh after the other (48 s for the whole list).
func _material(kept: Variant) -> Material:
	if kept is Material: return kept
	var made := ShaderMaterial.new()
	var text: String = kept
	if not _shaders.has(text):
		_fresh = true
		if text.begins_with("res://"): _shaders[text] = load(text)
		else: _shaders[text] = Shader.new(); _shaders[text].code = text
	made.shader = _shaders[text]
	return made

func _make_view(list: Resource) -> void:
	options = preload("res://game/graphics_options.gd").new()
	options.restore(false)
	options.set_shadow_filter(options.values.shadow_filter) # set later, it would undo all of this
	_view = SubViewport.new()
	_view.size = Vector2i(64, 64); _view.own_world_3d = true
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var around := WorldEnvironment.new(); around.environment = list.get_meta("environment")
	_view.add_child(around)
	var camera := Camera3D.new(); camera.far = 1.0; camera.rotation.x = PI * .5
	_view.add_child(camera)
	var sun := DirectionalLight3D.new(); sun.shadow_enabled = true; sun.rotation.x = -1.0; _view.add_child(sun)
	# Lamps' shadows as graphics_options.gd apply() sets them. A view of one's own has no room
	# for them until it is given some, and the renderer asks for every program again when the
	# first lamp with a shadow is drawn.
	_view.positional_shadow_atlas_size = 1024; _view.positional_shadow_atlas_16_bits = false
	RenderingServer.directional_shadow_atlas_set_size(maxi(2048, options.values.shadows), true)
	# (Cube shadows, as every lamp of the game has: the other kind asks for three programs more a surface.)
	var lamp := OmniLight3D.new(); lamp.shadow_enabled = true; lamp.omni_shadow_mode = OmniLight3D.SHADOW_CUBE; lamp.position.y = 2; _view.add_child(lamp)
	var beam := SpotLight3D.new(); beam.shadow_enabled = true; beam.position.y = 2; _view.add_child(beam)
	options.apply_early(_view, _view)
	add_child(_view)
	camera.make_current()

func _exit_tree() -> void:
	if curtain._task >= 0: WorkerThreadPool.wait_for_group_task_completion(curtain._task); curtain._task = -1

# --- writing the list ---------------------------------------------------------

## Adds what is in the tree now to the list at `path`.
static func note(root: Node, path: String) -> void:
	var list: Resource = load(path) if ResourceLoader.exists(path) else Resource.new()
	var meshes: Array = list.get_meta("surfaces", [])
	var shapes: Dictionary = list.get_meta("shapes", {})
	var known := {}
	for key: String in list.get_meta("keys", PackedStringArray()): known[key] = true
	var before := known.size()
	var walk: Array[Node] = [root]
	while not walk.is_empty():
		var node: Node = walk.pop_back()
		walk.append_array(node.get_children(true))
		if node is WorldEnvironment and not list.has_meta("environment"): list.set_meta("environment", node.environment.duplicate(true))
		if not node is GeometryInstance3D: continue
		var shown: Array = []
		if node is MeshInstance3D: shown = [node.mesh]
		elif node is MultiMeshInstance3D and node.multimesh != null: shown = [node.multimesh.mesh]
		elif node is GPUParticles3D:
			for i in node.draw_passes: shown.append(node.get_draw_pass_mesh(i))
		elif node is CPUParticles3D: shown = [node.mesh]
		for mesh: Mesh in shown:
			if mesh == null: continue
			for surface in mesh.get_surface_count():
				var material: Material = node.material_override
				if material == null: material = node.get_active_material(surface) if node is MeshInstance3D else mesh.surface_get_material(surface)
				for used: Material in [material, node.material_overlay]:
					while used != null:
						_add(mesh, surface, used, known, meshes, shapes, node.transparency > 0.0 or (node.visibility_range_fade_mode == GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF and (node.visibility_range_end_margin > 0.0 or node.visibility_range_begin_margin > 0.0)))
						used = used.next_pass
	list.set_meta("surfaces", meshes); list.set_meta("shapes", shapes)
	list.set_meta("keys", PackedStringArray(known.keys()))
	var failed := ResourceSaver.save(list, path, ResourceSaver.FLAG_COMPRESS)
	print("NOTE %d kinds of surface (%d new): %s, %s" % [known.size(), known.size() - before, path, error_string(failed)])

static func _add(mesh: Mesh, surface: int, material: Material, known: Dictionary, meshes: Array, shapes: Dictionary, fades: bool) -> void:
	var format: int = mesh.surface_get_format(surface) if mesh is ArrayMesh else int(RenderingServer.mesh_get_surface(mesh.get_rid(), surface).format)
	var primitive: int = mesh.surface_get_primitive_type(surface) if mesh is ArrayMesh else Mesh.PRIMITIVE_TRIANGLES
	var key := "%d %d %s" % [primitive, format, _shader_of(material)]
	if known.has(key + " fades"): return
	if fades: key += " fades"
	if known.has(key): return
	var shape := "%d %d" % [primitive, format]
	if not shapes.has(shape) and not _shape(mesh, surface, primitive, format, shapes, shape): return
	known[key] = true; meshes.append([shape, _bare(material), fades])

## Three corners of a surface, in its own vertex layout.
static func _shape(mesh: Mesh, surface: int, primitive: int, format: int, shapes: Dictionary, shape: String) -> bool:
	var arrays := mesh.surface_get_arrays(surface)
	if arrays.is_empty() or arrays[Mesh.ARRAY_VERTEX] == null or arrays[Mesh.ARRAY_VERTEX].size() < 3: return false
	var count: int = arrays[Mesh.ARRAY_VERTEX].size()
	for i in arrays.size():
		if arrays[i] == null: continue
		arrays[i] = PackedInt32Array([0, 1, 2]) if i == Mesh.ARRAY_INDEX else arrays[i].slice(0, arrays[i].size() / count * 3)
	var small := ArrayMesh.new()
	const SHAPE := (1 << Mesh.ARRAY_INDEX << 1) - 1 # (which arrays there are: add_surface finds out)
	small.add_surface_from_arrays(primitive, arrays, [], {}, format & ~SHAPE)
	if small.get_surface_count() == 0: return false
	shapes[shape] = small
	return true

static func _shader_of(material: Material) -> String:
	if material is ShaderMaterial:
		if material.shader == null: return "none"
		return material.shader.resource_path if material.shader.resource_path.begins_with("res://") and not "::" in material.shader.resource_path else "code " + material.shader.code.md5_text()
	var out := material.get_class()
	for property in material.get_property_list():
		if property.usage & PROPERTY_USAGE_STORAGE and property.type in [TYPE_BOOL, TYPE_INT] and property.name != "render_priority": out += " " + str(int(material.get(property.name)))
	return out

## The material with its shader and nothing that has to be loaded for it.
static func _bare(material: Material) -> Variant:
	if material is ShaderMaterial:
		var path: String = material.shader.resource_path if material.shader != null else ""
		return path if path.begins_with("res://") and not "::" in path else (material.shader.code if material.shader != null else "shader_type spatial;")
	var copy: Material = material.duplicate()
	copy.next_pass = null
	for property in copy.get_property_list():
		if property.type == TYPE_OBJECT and property.usage & PROPERTY_USAGE_STORAGE and property.name != "script" and copy.get(property.name) is Texture: copy.set(property.name, null)
	return copy

## The effects have been drawn, so the renderer knows what they need of every program from
## now on; with them still on, each draw could wait for something behind the queue. The lamp
## stays: whether its kind of shadow is needed is asked again at every frame.
func _plain() -> void:
	for node in _view.get_children():
		if node is WorldEnvironment or node is DirectionalLight3D: node.queue_free()
