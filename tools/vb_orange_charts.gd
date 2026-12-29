extends SceneTree
## Where tools/bake_far_trains.gd draws each side of the Vande Bharat's cars, for the far form's
## orange colours, which tools/blender/vb_orange_scene.py makes without a window:
##
##   <godot console> --headless --path . --script res://tools/vb_orange_charts.gd -- <charts.json>
##   blender -b --factory-startup -t 4 --python tools/blender/vb_orange_scene.py -- far assets/models/ported/far <charts.json>
##   <godot console> --headless --path . --import
const View := preload("res://game/ported_train_view.gd")
const Far := preload("res://game/far_train.gd")

func _initialize() -> void:
	_write.call_deferred() # (in the tree, so that every part is in its place)

func _write() -> void:
	var out := {}
	var catalog: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/models/ported/manifest.json"))
	for key: String in View.Orange.data().cars:
		var model: Node3D = (load("res://assets/models/ported/%s.glb" % key) as PackedScene).instantiate()
		View.apply_materials(model, key, catalog[key])
		root.add_child(model)
		var bounds := AABB(); var first := true; var hidden := []
		for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
			if str(mesh.name).begins_with("Shadow_") or not Far.outside(mesh): hidden.append(str(mesh.name)); continue
			if Far.coupler(mesh): continue
			var box := mesh.global_transform * mesh.get_aabb()
			bounds = box if first else bounds.merge(box); first = false
		out[key] = {position = [bounds.position.x, bounds.position.y, bounds.position.z], size = [bounds.size.x, bounds.size.y, bounds.size.z],
			hidden = hidden.filter(func(name): return not name.begins_with("Shadow_"))}
		print("CHARTS ", key, " ", bounds)
		model.free()
	var file := FileAccess.open(OS.get_cmdline_user_args()[0], FileAccess.WRITE)
	file.store_string(JSON.stringify(out, "\t")); file.close()
	quit()
