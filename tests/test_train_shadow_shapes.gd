extends RefCounted
## What a vehicle without shadow meshes of its own casts with (game/train_shadow_shapes.gd): the triangles that cast before,
## in few meshes, and none that the engine takes for moving.
const Shadows := preload("res://game/train_shadow_shapes.gd")
const Portals := preload("res://game/passenger_portals.gd")
const View := preload("res://game/ported_train_view.gd")
const MODELS := "res://assets/models/ported/"

func _car(model: String) -> Array:
	var catalog: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MODELS + "manifest.json"))
	var node: Node3D = load(MODELS + model + ".glb").instantiate()
	View.apply_materials(node, model, catalog[model])
	return [node, Portals.new(node, model, catalog[model], [])]

func test_the_same_triangles_cast() -> Variant:
	for model: String in ["ir_memu_dmc", "wag9"]:
		var car := _car(model); var node: Node3D = car[0]; var made := Shadows.make(node)
		var before := 0; var after := 0; var surfaces := 0
		for mesh: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
			if not made.has(str(mesh.name)):
				if mesh.owner != null and mesh.cast_shadow == 1: node.free(); return "%s: %s is left out" % [model, mesh.name]
				continue
			var box := AABB(); var first := true
			for s in mesh.mesh.get_surface_count():
				var how = Shadows.casts(mesh.get_active_material(s))
				if how == null or how.is_empty(): continue
				before += mesh.mesh.surface_get_array_index_len(s) / 3
				for v in mesh.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:
					box = AABB(v, Vector3.ZERO) if first else box.expand(v); first = false
			var joined := AABB(); first = true
			for row: Array in made[str(mesh.name)]:
				surfaces += 1; after += row[2][Mesh.ARRAY_INDEX].size() / 3
				for v in row[2][Mesh.ARRAY_VERTEX]:
					joined = AABB(v, Vector3.ZERO) if first else joined.expand(v); first = false
			if not joined.is_equal_approx(box): node.free(); return "%s: %s casts from another place" % [model, mesh.name]
		node.free()
		if before != after: return "%s: %d triangles cast, %d before" % [model, after, before]
		if surfaces > 30: return "%s: %d surfaces cast" % [model, surfaces]
	return true

func test_the_car_hands_its_casting_over_and_keeps_its_doorways() -> Variant:
	if Shadows.kept("ir_memu_dmc").is_empty(): return true # not made here: everything casts as before
	var car := _car("ir_memu_dmc"); var node: Node3D = car[0]; var portals = car[1]
	Shadows.dress(node, "ir_memu_dmc", portals); portals.update(1, 1.0)
	var out: Variant = true; var open := 0
	for mesh: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		if mesh.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF: continue
		if not str(mesh.name).begins_with("Shadow_"): out = "%s still casts" % mesh.name; break
		if mesh.get_instance_shader_parameter("passenger_openings") is Vector4: open += 1
		for s in mesh.mesh.get_surface_count():
			var material := mesh.get_active_material(s)
			if material is ShaderMaterial and material.shader.code.contains("TIME"): out = "%s moves with the time" % mesh.name
	node.free()
	if out is String: return out
	return true if open > 0 else "no doorway opens in the shadow"

func test_the_file_is_what_the_models_give() -> Variant:
	var kept := Shadows.kept("ir_demu_dpc")
	if kept.is_empty(): return true
	var car := _car("ir_demu_dpc"); var made := Shadows.make(car[0]); car[0].free()
	return true if var_to_bytes(made) == var_to_bytes(kept) else "the DEMU's shadow meshes are not those of its model"
