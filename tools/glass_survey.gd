extends SceneTree
## Lists every glass surface of each driveable cab and passenger coach as the game finishes it
## (game/ported_train_view.gd apply_materials): mesh, material, triangle counts by facing, and
## its extent in car space; and any wiper meshes. For game/windshield_rain.gd.
##   godot --headless --path . --script res://tools/glass_survey.gd [-- --model=wap7]
const View := preload("res://game/ported_train_view.gd")

func _init() -> void:
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--model="): only = a.trim_prefix("--model=")
	var catalog: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/models/ported/manifest.json"))
	for key: String in catalog:
		if not only.is_empty() and key != only: continue
		var spec: Dictionary = catalog[key]
		if only.is_empty() and spec.eyes.is_empty() and not key in ["icf_3a", "lhb_3a", "vb_tc_cc"]: continue
		var model: Node3D = (load("res://assets/models/ported/%s.glb" % key) as PackedScene).instantiate()
		root.add_child(model)
		View.apply_materials(model, key, spec)
		print("== %s eyes=%s" % [key, str(spec.eyes.map(func(e): return e.position))])
		for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
			if "wiper" in str(mesh.name).to_lower():
				var bb := _to_model(model, mesh) * mesh.get_aabb()
				print("  WIPER %s  %s .. %s" % [mesh.name, bb.position, bb.end])
			for s in mesh.mesh.get_surface_count():
				var m: Material = mesh.get_active_material(s)
				var glassy := false
				if m is ShaderMaterial and m.get_meta("optical_glass", false): glassy = true
				if m is StandardMaterial3D and (m as StandardMaterial3D).transparency != BaseMaterial3D.TRANSPARENCY_DISABLED: glassy = true
				if not glassy: continue
				var arrays := mesh.mesh.surface_get_arrays(s)
				var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
				var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
				var xf := _to_model(model, mesh)
				var counts := {front=0, back=0, left=0, right=0, up=0, down=0}
				var lo := Vector3.INF; var hi := -Vector3.INF
				var tri := idx.size() / 3 if idx.size() > 0 else verts.size() / 3
				for t in tri:
					var a := xf * verts[idx[t*3] if idx.size() > 0 else t*3]
					var b := xf * verts[idx[t*3+1] if idx.size() > 0 else t*3+1]
					var c := xf * verts[idx[t*3+2] if idx.size() > 0 else t*3+2]
					var n := (b - a).cross(c - a)
					if n.length() < 1e-9: continue
					n = n.normalized()
					var k := ""
					if absf(n.z) >= absf(n.x) and absf(n.z) >= absf(n.y): k = "front" if n.z < 0 else "back"
					elif absf(n.x) >= absf(n.y): k = "left" if n.x < 0 else "right"
					else: k = "up" if n.y > 0 else "down"
					counts[k] += 1
					for p in [a, b, c]:
						lo = lo.min(p); hi = hi.max(p)
				var shader_name := ""
				if m is ShaderMaterial and (m as ShaderMaterial).shader != null: shader_name = (m as ShaderMaterial).shader.resource_path.get_file()
				print("  GLASS %s/%d  mat=%s %s tris=%d %s  box %s .. %s" % [mesh.name, s, m.resource_name, shader_name, tri, str(counts), lo.snapped(Vector3.ONE*.01), hi.snapped(Vector3.ONE*.01)])
		model.free()
	quit()

static func _to_model(model: Node3D, node: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var at: Node = node
	while at != null and at != model:
		if at is Node3D: t = (at as Node3D).transform * t
		at = at.get_parent()
	return t
