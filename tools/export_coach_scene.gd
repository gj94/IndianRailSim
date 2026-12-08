extends SceneTree
## Exports a vehicle's model as the game dresses it (materials, textures, shaders, door and
## gangway cut-outs, shut ends) into one scene file for the train water lab (a separate project,
## E:/ClaudeWS/train-water-lab), so the lab shows the game's own coach without the game's code.
## As tools/export_cab_scene.gd, for any vehicle (a coach has no cab). Everything the model uses
## is bundled; imported textures become plain image textures. The shaders' includes and the
## project's global shader uniforms are the lab's to have (its tools/bring-coaches.ps1 copies
## the includes). Needs a window (textures have no pixels headless):
##   godot --path . --script res://tools/export_coach_scene.gd -- --out=E:/ClaudeWS/train-water-lab/fixtures/coaches [--model=vb_tc_cc,vb_dtc]
const View := preload("res://game/ported_train_view.gd")
const Stock := preload("res://sim/stock/ported_stock.gd")

var _made := {}

func _init() -> void:
	var out := "E:/ClaudeWS/train-water-lab/fixtures/coaches"
	var only := ["vb_tc_cc", "vb_dtc"]
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
		if a.begins_with("--model="): only = Array(a.trim_prefix("--model=").split(",", false))
	DirAccess.make_dir_recursive_absolute(out)
	var catalog: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/models/ported/manifest.json"))
	for key: String in only:
		var spec: Dictionary = catalog.get(key, {})
		if spec.is_empty():
			print("SKIP %s: not in the manifest" % key); continue
		var model: Node3D = (load("res://assets/models/ported/%s.glb" % key) as PackedScene).instantiate()
		model.name = key
		View.apply_materials(model, key, spec)
		if Stock.gj94(key): preload("res://game/stone_guards.gd").apply(model)
		# A car on its own: doors shut, no neighbour at either gangway.
		var formation := [{model = key, pitch = float(spec.pitch), reverse = false}]
		var portals = preload("res://game/passenger_portals.gd").new(model, key, spec, [])
		preload("res://game/coach_ends.gd").dress(model, key, formation, 0)
		var textures := 0
		for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
			if mesh.mesh == null: continue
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
		for node in model.find_children("*", "", true, false): node.owner = model
		model.set_meta("pitch", float(spec.pitch))
		model.set_meta("bounds", spec.bounds)
		var packed := PackedScene.new()
		var err := packed.pack(model)
		var path := out.path_join("%s.scn" % key)
		if err == OK: err = ResourceSaver.save(packed, path, ResourceSaver.FLAG_BUNDLE_RESOURCES | ResourceSaver.FLAG_COMPRESS)
		print("COACH %s: %s, %d textures made plain, %.1f MB -> %s" % [key, "saved" if err == OK else "FAILED %d" % err, textures,
			FileAccess.get_file_as_bytes(path).size() / 1048576.0 if err == OK else 0.0, path])
		portals = null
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
