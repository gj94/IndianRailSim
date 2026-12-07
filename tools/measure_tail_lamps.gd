extends SceneTree
## Where each imported vehicle's own red tail-lamp lenses are (surfaces whose material is
## named *RedLamp* or *tail_lens*): one row per model and end, the lenses' centres in model
## metres (x across, y up from the rail top, z along; -z is the model's front).
## game/coach_ends.gd keeps the result as BUILT_IN_TAIL.
##   <godot> --headless --path . --script res://tools/measure_tail_lamps.gd
const WORDS := ["redlamp", "tail_lens", "red_lamp", "taillamp", "tail lamp"]
## --white: the white lamps instead (emissive materials named *lamp* / *light* that are not red).
## --words=a,b: materials whose names hold any of these instead.
static func _wanted(label: String, material: Material) -> bool:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--words="): return Array(arg.trim_prefix("--words=").split(",")).any(func(w): return w in label)
	if not "--white" in OS.get_cmdline_user_args(): return WORDS.any(func(w): return w in label)
	if WORDS.any(func(w): return w in label): return false
	var lit: bool = material is StandardMaterial3D and (material as StandardMaterial3D).emission_enabled
	return lit and ("lamp" in label or "light" in label or "lens" in label)

func _initialize() -> void:
	var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/models/ported/manifest.json"))
	for model: String in manifest:
		var scene: PackedScene = load("res://assets/models/ported/%s.glb" % model)
		if scene == null: continue
		var root: Node3D = scene.instantiate()
		var boxes := {}   # "end:side" -> AABB
		for mesh: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
			if mesh.mesh == null: continue
			var to_model := Transform3D.IDENTITY
			var node: Node = mesh
			while node != null and node != root:
				if node is Node3D: to_model = (node as Node3D).transform * to_model
				node = node.get_parent()
			for surface in mesh.mesh.get_surface_count():
				var material: Material = mesh.mesh.surface_get_material(surface)
				var label := (material.resource_name if material != null else "").to_lower()
				if not _wanted(label, material): continue
				var arrays: Array = mesh.mesh.surface_get_arrays(surface)
				var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
				for p in points:
					var q: Vector3 = to_model * p
					var key := "%d:%d:%s" % [-1 if q.z < 0 else 1, -1 if q.x < 0 else 1, label]
					if not boxes.has(key): boxes[key] = AABB(q, Vector3.ZERO)
					else: boxes[key] = boxes[key].expand(q)
		if not boxes.is_empty():
			var rows := []
			for key in boxes:
				var b: AABB = boxes[key]
				rows.append("%s c=(%.3f, %.3f, %.3f) size=(%.3f, %.3f, %.3f)" % [key, b.get_center().x, b.get_center().y, b.get_center().z, b.size.x, b.size.y, b.size.z])
			rows.sort()
			print("TAIL %s\n  %s" % [model, "\n  ".join(rows)])
		root.free()
	quit()
