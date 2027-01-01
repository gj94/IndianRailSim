extends SceneTree
## The window sheets of the gj94 stock that face inwards, turned round (game/turned_panes.gd), into
## assets/models/ported/panes/<model>.res. No window needed; run it again when a model of that stock changes:
##   <godot console> --headless --path . --script res://tools/bake_turned_panes.gd [-- --only=ir_memu_dmc,ir_pantry]
const Turned := preload("res://game/turned_panes.gd")
const Fleet := preload("res://game/fleet_surface.gd")
const Stock := preload("res://sim/stock/ported_stock.gd")

func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(Turned.ROOT))
	var catalog: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/models/ported/manifest.json"))
	var only := []
	for a: String in OS.get_cmdline_user_args(): if a.begins_with("--only="): only = Array(a.trim_prefix("--only=").split(","))
	for key: String in catalog:
		if not only.is_empty() and key not in only: continue
		if not Stock.gj94(key) or key in Stock.LOCOMOTIVES: continue
		var model: Node3D = (load("res://assets/models/ported/%s.glb" % key) as PackedScene).instantiate()
		for mesh: MeshInstance3D in model.find_children("Visual_BODY_PIVOT*", "MeshInstance3D", true, false):
			var out := ArrayMesh.new(); var from := PackedInt32Array(); var turned := 0.0
			for s in mesh.mesh.get_surface_count():
				var m := mesh.mesh.surface_get_material(s)
				var name := m.resource_name.to_lower() if m != null else ""
				if not "_ab_glass" in name or "cab" in name: continue
				# (The inner sheet behind the outer one is not worth a second layer to draw.)
				if key in Fleet.TWIN_PANES and name.ends_with("_ab_glass"): continue
				var arrays: Array = mesh.mesh.surface_get_arrays(s)
				var at := _to(model, mesh); var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]; var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
				# A sheet that has one facing out in the same place (the double-decker's) is whole already.
				var outward := {}; var inward := []
				for t in range(0, index.size(), 3):
					var a := at * points[index[t]]; var b := at * points[index[t + 1]]; var c := at * points[index[t + 2]]
					var way := (c - a).cross(b - a); var middle := (a + b + c) / 3.0
					if absf(way.x) < .8 * way.length(): continue
					if signf(way.x) == signf(middle.x): outward[_place(a, b, c)] = true
					else: inward.append([t, _place(a, b, c), way.length() * .5])
				var kept := PackedInt32Array()
				for one: Array in inward:
					if outward.has(one[1]): continue
					kept.append_array([index[one[0]], index[one[0] + 2], index[one[0] + 1]]); turned += one[2]
				if kept.is_empty(): continue
				var places := {}; var now := PackedInt32Array(); var used := PackedInt32Array()
				for i in kept:
					if not places.has(i): places[i] = used.size(); used.append(i)
					now.append(places[i])
				var made := []; made.resize(Mesh.ARRAY_MAX)
				for k in Mesh.ARRAY_MAX:
					if arrays[k] == null or k == Mesh.ARRAY_INDEX: continue
					var each: int = arrays[k].size() / points.size(); var some = arrays[k].duplicate(); some.resize(used.size() * each)
					for i in used.size():
						for e in each: some[i * each + e] = arrays[k][used[i] * each + e]
					if k == Mesh.ARRAY_NORMAL:
						for i in some.size(): some[i] = -some[i]
					made[k] = some
				made[Mesh.ARRAY_INDEX] = now
				out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, made, [], {}, mesh.mesh.surface_get_format(s) & Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
				if out.surface_get_format(out.get_surface_count() - 1) != mesh.mesh.surface_get_format(s): print("TURNED ERROR: another vertex format, ", key, " ", name)
				from.append(s)
			if from.is_empty(): continue
			out.set_meta("body", str(mesh.name)); out.set_meta("surfaces", from)
			var error := ResourceSaver.save(out, Turned.ROOT + key + ".res", ResourceSaver.FLAG_COMPRESS)
			print("TURNED %s %s: %d surfaces, %.1f m2, error %d" % [key, mesh.name, from.size(), turned, error])
		model.free()
	quit()

func _place(a: Vector3, b: Vector3, c: Vector3) -> String:
	var all := [_near(a), _near(b), _near(c)]
	all.sort(); return str(all)
func _near(p: Vector3) -> Vector3i:
	return Vector3i((p * 100.0).round())

func _to(model: Node3D, node: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY; var at: Node = node
	while at != null and at != model:
		if at is Node3D: t = (at as Node3D).transform * t
		at = at.get_parent()
	return t
