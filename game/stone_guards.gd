extends RefCounted
## Thinner windscreen stone guards on the gj94 locomotives.
##
## The models' guards are 12 mm square bars (22 mm frames). From the driver's
## seat, 0.7-1 m behind them, each bar hides about a degree of the view and the
## grid reads as a cage. Every bar is kept, at a third of its thickness, which is
## closer to the rod and mesh guards of the real locomotives. The source models
## are not changed: the body mesh's guard surface is hidden and a thinned copy
## drawn in its place, built once per model.
const KEEP := 0.34
const MATERIAL_SUFFIX := "_AB_Mesh"
static var _thin := {}
static var _hidden: ShaderMaterial

static func apply(model: Node3D) -> void:
	for body: MeshInstance3D in model.find_children("Visual_BODY_PIVOT*", "MeshInstance3D", true, false):
		if body.mesh == null: continue
		for surface in body.mesh.get_surface_count():
			var source := body.mesh.surface_get_material(surface)
			if source == null or not source.resource_name.ends_with(MATERIAL_SUFFIX): continue
			var key := "%s:%d" % [body.mesh.resource_path if not body.mesh.resource_path.is_empty() else str(body.mesh.get_instance_id()), surface]
			if not _thin.has(key): _thin[key] = thinned(body.mesh, surface)
			if _thin[key] == null: continue
			var guard := MeshInstance3D.new()
			guard.name = "StoneGuards"
			guard.mesh = _thin[key]
			guard.material_override = body.get_active_material(surface)
			guard.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			guard.layers = body.layers
			body.add_child(guard)
			body.set_surface_override_material(surface, _hide())

## The surface's bars, each shrunk about its own axis. Null if the surface is
## not a set of separate bars (then it is left as it is).
static func thinned(mesh: Mesh, surface: int) -> ArrayMesh:
	var arrays := mesh.surface_get_arrays(surface)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	if vertices.is_empty() or indices.is_empty(): return null
	# Faces do not share vertices (flat shading), so join them by position first.
	var welded := {}
	var canonical := PackedInt32Array(); canonical.resize(vertices.size())
	for i in vertices.size():
		var cell := Vector3i(roundi(vertices[i].x * 2000.0), roundi(vertices[i].y * 2000.0), roundi(vertices[i].z * 2000.0))
		if not welded.has(cell): welded[cell] = welded.size()
		canonical[i] = welded[cell]
	var parent := PackedInt32Array(); parent.resize(welded.size())
	for i in parent.size(): parent[i] = i
	for t in range(0, indices.size() - 2, 3):
		var a := _root(parent, canonical[indices[t]])
		parent[_root(parent, canonical[indices[t + 1]])] = a
		parent[_root(parent, canonical[indices[t + 2]])] = a
	var bars := {}
	for i in vertices.size():
		var bar := _root(parent, canonical[i])
		if not bars.has(bar): bars[bar] = PackedInt32Array()
		bars[bar].append(i)
	var moved := vertices.duplicate()
	for bar: int in bars:
		var members: PackedInt32Array = bars[bar]
		if members.size() > 64: return null # one welded lattice, not separate bars
		var centre := Vector3.ZERO
		for i in members: centre += vertices[i]
		centre /= members.size()
		# The bar's axis: the direction between its two most distant corners.
		var axis := Vector3.ZERO; var longest := 0.0
		for i in members:
			for j in members:
				var span := vertices[i].distance_squared_to(vertices[j])
				if span > longest:
					longest = span; axis = vertices[j] - vertices[i]
		if longest < .000001: continue
		axis = axis.normalized()
		for i in members:
			var offset := vertices[i] - centre
			var along := axis * offset.dot(axis)
			moved[i] = centre + along + (offset - along) * KEEP
	arrays[Mesh.ARRAY_VERTEX] = moved
	var result := ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return result

static func _root(parent: PackedInt32Array, index: int) -> int:
	while parent[index] != index:
		parent[index] = parent[parent[index]]
		index = parent[index]
	return index

static func _hide() -> ShaderMaterial:
	if _hidden == null:
		var shader := Shader.new()
		shader.code = "shader_type spatial;\nrender_mode unshaded, shadows_disabled;\nvoid vertex() { POSITION = vec4(2.0, 2.0, 2.0, 1.0); }\nvoid fragment() { discard; }\n"
		_hidden = ShaderMaterial.new()
		_hidden.shader = shader
	return _hidden
