extends RefCounted
## game/sealed_glass.gd: which coaches have it, that it knows the near side from the far one, and that nothing changes from inside.
const Sealed := preload("res://game/sealed_glass.gd")
const View := preload("res://game/ported_train_view.gd")
const Portals := preload("res://game/passenger_portals.gd")

static func _coach(key: String) -> Node3D:
	var spec: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/models/ported/manifest.json"))[key]
	var model: Node3D = (load("res://assets/models/ported/%s.glb" % key) as PackedScene).instantiate()
	View.apply_materials(model, key, spec); Portals.new(model, key, spec, [])
	return model

static func _panes(model: Node3D) -> Array:
	var out := []
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh == null: continue
		for s in mesh.mesh.get_surface_count():
			var material := mesh.get_active_material(s) as ShaderMaterial
			if material != null and material.get_shader_parameter("sealed_across") != null: out.append([mesh, s, material])
	return out

func test_the_air_conditioned_have_it_and_open_windows_do_not():
	for key: String in ["lhb_3a", "lhb_cc", "icf_2a", "vb_mc", "vb_dtc"]:
		var model := _coach(key); var n := _panes(model).size(); model.free()
		if n == 0: return key + " has no sealed glass"
	for key: String in ["lhb_sl", "lhb_gs", "icf_sl"]:
		var model := _coach(key); var n := _panes(model).size(); model.free()
		if n > 0: return key + " has sealed glass"
	return true

## The place the shader works out for a corner of a pane is the one it has across the coach: half a coach's width, by its side.
func test_a_pane_knows_its_side_after_the_doorways_are_cut():
	for key: String in ["lhb_3a", "vb_mc"]:
		var model := _coach(key); var sides := {}
		for pane: Array in _panes(model):
			var place: Transform3D = preload("res://game/cab_glass.gd").to_root(model, pane[0])
			var author = pane[2].get_shader_parameter("author_from_mesh")
			if author == null: model.free(); return key + ": the pane's transform is lost"
			var across: Vector4 = pane[2].get_shader_parameter("sealed_across")
			for v: Vector3 in (pane[0].mesh.surface_get_arrays(pane[1])[Mesh.ARRAY_VERTEX] as PackedVector3Array).slice(0, 400):
				var p: Vector3 = (author as Transform3D) * v; var said := across.x * p.x + across.y * p.y + across.z * p.z + across.w
				if absf(said - (place * v).x) > .002: model.free(); return "%s: %.3f across, it is at %.3f" % [key, said, (place * v).x]
				if absf(said) > 1.3: sides[signf(said)] = true
		model.free()
		if sides.size() != 2: return key + ": panes on one side only"
	return true

func test_its_shader_compiles():
	var model := _coach("lhb_3a"); var panes := _panes(model); var said = true
	for pane: Array in panes:
		if "sealed_share" not in pane[2].shader.get_shader_uniform_list().map(func(u): return u.name): said = "a line the compiler refuses in " + pane[2].resource_name
	model.free()
	return said
