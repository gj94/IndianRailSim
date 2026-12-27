extends SceneTree
## Exports a cab's model as the game dresses it (materials, textures, shaders) into one scene
## file for the windscreen lab (a separate project, E:/ClaudeWS/windscreen-lab), so the lab shows
## the game's own cab round the glass without the game's code. Everything the model uses is
## bundled; imported textures become plain image textures (an imported texture is only a path
## into this project's import cache). The shaders' includes and the project's global shader
## uniforms are the lab's to have (its tools/bring-cabs.ps1 copies the includes).
## Needs a window (textures have no pixels headless):
##   godot --path . --script res://tools/export_cab_scene.gd -- --out=E:/ClaudeWS/windscreen-lab/fixtures/cabs [--model=vb_dtc,wap7]
const View := preload("res://game/ported_train_view.gd")
const Stock := preload("res://sim/stock/ported_stock.gd")

var _made := {}

func _init() -> void:
	var out := "E:/ClaudeWS/windscreen-lab/fixtures/cabs"
	var only := ["vb_dtc", "wap7", "ir_memu_dmc"]
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
		if a.begins_with("--model="): only = Array(a.trim_prefix("--model=").split(",", false))
	DirAccess.make_dir_recursive_absolute(out)
	var catalog: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/models/ported/manifest.json"))
	for key: String in only:
		var spec: Dictionary = catalog.get(key, {})
		if spec.is_empty() or spec.eyes.is_empty():
			print("SKIP %s: no cab" % key); continue
		var model: Node3D = (load("res://assets/models/ported/%s.glb" % key) as PackedScene).instantiate()
		model.name = key
		View.apply_materials(model, key, spec)
		if Stock.gj94(key): preload("res://game/stone_guards.gd").apply(model)
		var textures := 0
		for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
			if key == "wap7" and str(mesh.name).begins_with("Visual_CAB_") and ("INTERIOR" in str(mesh.name) or "DESK_REST" in str(mesh.name)):
				mesh.material_overlay = View.cab_wear(mesh, model)
			if not _made.has(mesh.mesh):
				_made[mesh.mesh] = true
				mesh.mesh.resource_path = ""
			var materials := [mesh.material_override, mesh.material_overlay]
			for s in mesh.mesh.get_surface_count():
				materials.append(mesh.get_surface_override_material(s))
				materials.append(mesh.mesh.surface_get_material(s))
			for m in materials:
				var material := m as Material
				while material != null:
					textures += _plain_textures(material)
					material = material.next_pass
		# Every node belongs to the saved scene.
		for node in model.find_children("*", "", true, false): node.owner = model
		var packed := PackedScene.new()
		var err := packed.pack(model)
		var path := out.path_join("%s.scn" % key)
		if err == OK: err = ResourceSaver.save(packed, path, ResourceSaver.FLAG_BUNDLE_RESOURCES | ResourceSaver.FLAG_COMPRESS)
		print("CAB %s: %s, %d textures made plain, %.1f MB -> %s" % [key, "saved" if err == OK else "FAILED %d" % err, textures,
			FileAccess.get_file_as_bytes(path).size() / 1048576.0 if err == OK else 0.0, path])
		model.free()
	quit()

## Imported textures in a material's properties and shader parameters, replaced by image
## textures holding their pixels. Returns how many.
func _plain_textures(material: Material) -> int:
	if _made.has(material): return 0
	_made[material] = true
	var count := 0
	for p in material.get_property_list():
		if p.type != TYPE_OBJECT: continue
		var v = material.get(p.name)
		if v is CompressedTexture2D:
			material.set(p.name, _plain(v))
			count += 1
		elif v is Resource and not (v as Resource).resource_path.is_empty():
			# Anything else it loads from this project (its shader, a noise volume) goes into
			# the file too: without a path it is saved as part of the scene.
			if not _made.has(v):
				_made[v] = true
				(v as Resource).resource_path = ""
	return count

func _plain(texture: CompressedTexture2D) -> Texture2D:
	if _made.has(texture): return _made[texture]
	var image := texture.get_image()
	var made: Texture2D = ImageTexture.create_from_image(image) if image != null and not image.is_empty() else texture
	made.resource_name = texture.resource_path.get_file()
	_made[texture] = made
	return made
