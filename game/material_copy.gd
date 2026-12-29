extends RefCounted
## A copy of a material with all its settings. Godot's Material.duplicate() drops a Transform3D given to a mat4 of a
## shader: the copy then takes the mesh's own axes for the vehicle's, height for length (found 29 Dec 2026: the orange
## Vande Bharat was half orange and half grey, and the LHB ceiling strips glowed along one part of the coach only).
## Every copy of a vehicle's shader material goes through here. The names are a list, for asking a shader for its
## settings waits for the renderer; tests/test_material_copy.gd compares every setting over the whole fleet, so a
## new transform missing here is found there.
const TRANSFORMS: Array[StringName] = [&"author_from_mesh", &"stock_frame", &"passenger_from_mesh", &"vehicle_from_mesh"]

static func of(source: Material) -> Material:
	var shown := source as ShaderMaterial
	if shown == null: return source.duplicate()
	# Read first and given to both: duplicate() takes them from the source as well.
	var kept := {}
	for name in TRANSFORMS:
		var value = shown.get_shader_parameter(name)
		if value != null: kept[name] = value
	var copy: ShaderMaterial = shown.duplicate()
	for name: StringName in kept:
		shown.set_shader_parameter(name, kept[name]); copy.set_shader_parameter(name, kept[name])
	return copy
