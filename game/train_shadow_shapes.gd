extends RefCounted
## What a vehicle casts its shadow with, where its model came without shadow meshes of its own
## (authored_vehicle_materials.gd has them for the ICF, LHB, Vande Bharat and WAP-7; all others are here).
##
## Such a car cast with everything it is painted with: 80 to 140 surfaces for each face of each lamp and each step of the
## sun's shadow. And the engine takes a material that cuts holes and knows the time (doorways, and rain running down)
## for one that moves: every lamp with a MEMU in reach drew its shadow anew in every frame, also at a stand. At
## Shoranur three lamps made a third of all draw calls so (29 December 2026; docs/performance.md).
##
## The build joins, for each part of the car, the very triangles that cast before into one mesh (`FILE`). Doorways and gangways are cut out of it as out of the body. Same shadow; without the build's file
## everything casts as before.
const Portals := preload("res://game/passenger_portals.gd")
const CUT := "shader_type spatial;\nrender_mode %s, shadows_disabled;\nvoid vertex() {\n}\nvoid fragment() {\n}\n"
const CULLS := ["cull_back", "cull_front", "cull_disabled"]
const Shapes := preload("res://game/train_shapes.gd")
const FILE := "res://data/prepared/train_shadows.bin"
static var OLD := OS.get_environment("TRAIN_GAME_OLD_TRAIN_SHADOWS") == "1" # for measuring only
static var _lock := Mutex.new()
static var _stamp := ""
static var _meshes := {}       # model -> {mesh name: [ArrayMesh, [[cull, cut] a surface]]}
static var _materials := {}
static var _shaders := {}

## How a material casts: [cull, whether the doorways are cut from it], [] for not at all, null for a pattern of its own.
static func casts(material: Material) -> Variant:
	if material != null and "_Dirt" in material.resource_name: return []   # (a film on the paint, which casts)
	if material is BaseMaterial3D:
		if material.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA: return []
		if material.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS and material.albedo_color.a < .99: return []
		return [material.cull_mode, false] if material.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED else null
	if not material is ShaderMaterial or material.shader == null: return [0, false] if material == null else null
	var shader: Shader = Portals._origin.get(material.shader, material.shader)
	var cut: bool = Portals._variants.has(material.shader)
	if shader == Portals.BODY_ALPHA:
		var albedo = material.get_shader_parameter("albedo")
		return [] if albedo is Color and albedo.a < .99 else null
	var code := shader.code
	if RegEx.create_from_string("\\bALPHA\\s*=").search(code) != null: return [] if not code.contains("depth_prepass_alpha") else null
	if code.contains("discard"): return null
	return [2 if code.contains("cull_disabled") else (1 if code.contains("cull_front") else 0), cut]

## All models' shapes, for the build (tools/prepare_railway.gd) and the test.
static func make_all() -> Dictionary:
	var View = load("res://game/ported_train_view.gd")
	var out := {}
	var catalog: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Shapes.MODELS + "manifest.json"))
	for model: String in catalog:
		var node: Node3D = load(Shapes.MODELS + model + ".glb").instantiate()
		View.apply_materials(node, model, catalog[model])
		Portals.new(node, model, catalog[model], [])
		var made := make(node)
		if not made.is_empty(): out[model] = made
		node.free()
	return out

static func key(stamped: bool) -> String:
	const SELF := "res://game/train_shadow_shapes.gd"
	return Shapes.key(stamped) + ("+%d" % FileAccess.get_modified_time(SELF) if stamped else "")

## One model's part of the file, or {}: the others are stepped over.
static func kept(model: String) -> Dictionary:
	if Shapes.off or not FileAccess.file_exists(FILE): return {}
	if _stamp.is_empty(): _stamp = key(not Shapes.Railway.packaged())
	var file := FileAccess.open(FILE, FileAccess.READ)
	if file == null or not _stamp in file.get_pascal_string().split("|"): return {}
	for i in file.get_32():
		var name := file.get_pascal_string(); var size := file.get_64(); var small := file.get_64()
		if name != model: file.seek(file.get_position() + small); continue
		var out = bytes_to_var(file.get_buffer(small).decompress(size, FileAccess.COMPRESSION_ZSTD))
		return out if out is Dictionary else {}
	return {}

## The meshes of one model; read on the thread that prepares its materials (ported_train_view.gd), once.
static func ready(model: String) -> Dictionary:
	_lock.lock()
	if not _meshes.has(model):
		var parts := kept(model); var made := {}
		for name: String in parts:
			var mesh := ArrayMesh.new(); var hows := []
			for row: Array in parts[name]:
				mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, row[2], [], row[3])
				hows.append([row[0], row[1]])
			made[name] = [mesh, hows]
		_meshes[model] = made
	var out: Dictionary = _meshes[model]
	_lock.unlock()
	return out

## For the build: {mesh name: [[cull, cut, arrays, levels of detail]]} of a model that wears its materials and openings.
static func make(model: Node3D) -> Dictionary:
	var out := {}
	if model.has_meta("detailed_authored_vehicle"): return out
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh == null or not mesh.mesh is ArrayMesh or mesh.owner == null or mesh.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_ON: continue
		var groups := {}
		var own := false
		for s in mesh.mesh.get_surface_count():
			var how = casts(mesh.get_active_material(s))
			if how == null or mesh.mesh.surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES: own = true; break
			if not how.is_empty(): groups.get_or_add(how, []).append(s)
		if own: continue
		var rows := []
		for how: Array in groups: rows.append(how + _joined(mesh.mesh, groups[how]))
		out[str(mesh.name)] = rows
	return out

## Surfaces as one, places alone, each corner once: [arrays, {distance: indices}].
static func _joined(mesh: ArrayMesh, surfaces: Array) -> Array:
	var places := PackedVector3Array(); var index := PackedInt32Array(); var known := {}
	for s: int in surfaces:
		var arrays := mesh.surface_get_arrays(s)
		var from: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var number := PackedInt32Array(); number.resize(from.size())
		for v in from.size():
			var n: int = known.get(from[v], -1)
			if n < 0: n = places.size(); known[from[v]] = n; places.append(from[v])
			number[v] = n
		if arrays[Mesh.ARRAY_INDEX] == null: index.append_array(number)
		else:
			for i: int in arrays[Mesh.ARRAY_INDEX]: index.append(number[i])
	var joined := []; joined.resize(Mesh.ARRAY_MAX)
	joined[Mesh.ARRAY_VERTEX] = places; joined[Mesh.ARRAY_INDEX] = index
	var maker := ImporterMesh.new(); maker.add_surface(Mesh.PRIMITIVE_TRIANGLES, joined)
	maker.generate_lods(60.0, 25.0, [])
	var levels := {}
	for l in maker.get_surface_lod_count(0): levels[maker.get_surface_lod_size(0, l)] = maker.get_surface_lod_indices(0, l)
	return [joined, levels]

## Hands the car's casting over to its shadow meshes. `openings`: its passenger_portals.gd, which keeps their doorways open.
static func dress(model: Node3D, key: String, openings) -> void:
	if OLD: return
	var shapes := ready(key)
	if shapes.is_empty(): return
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if not shapes.has(str(mesh.name)) or mesh.owner == null: continue
		var shape: Array = shapes[str(mesh.name)]
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if shape[1].is_empty(): continue
		var shadow := MeshInstance3D.new(); shadow.name = "Shadow_" + str(mesh.name); shadow.mesh = shape[0]
		shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		shadow.visibility_range_end = mesh.visibility_range_end; shadow.visibility_range_end_margin = mesh.visibility_range_end_margin
		var cut := false
		for s in shape[1].size():
			shadow.set_surface_override_material(s, _material(key, mesh, shape[1][s]))
			cut = cut or shape[1][s][1]
		if cut:
			if mesh.has_meta("passage_connected"): shadow.set_instance_shader_parameter("passage_connected", mesh.get_meta("passage_connected"))  # not from the renderer (turned_panes.gd)
			openings.meshes.append(shadow)
		mesh.add_child(shadow)

static func _material(key: String, mesh: MeshInstance3D, how: Array) -> Material:
	var identity := "%s/%s/%s" % [key, mesh.name, how] if how[1] else str(how)
	if _materials.has(identity): return _materials[identity]
	var out: Material
	if not how[1]:
		out = StandardMaterial3D.new(); out.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; out.cull_mode = how[0]
	else:
		if not _shaders.has(how[0]): var plain := Shader.new(); plain.code = CUT % CULLS[how[0]]; _shaders[how[0]] = Portals.variant(plain)
		out = ShaderMaterial.new(); out.shader = _shaders[how[0]]
		for s in mesh.mesh.get_surface_count():
			var from := mesh.get_active_material(s)
			if not (from is ShaderMaterial and Portals._variants.has(from.shader)): continue
			for name in ["passenger_from_mesh", "passenger_vertical", "passenger_door_half", "passage_low", "passage_high", "passage_count"]:
				out.set_shader_parameter(name, from.get_shader_parameter(name))
			break
	_materials[identity] = out
	return out
