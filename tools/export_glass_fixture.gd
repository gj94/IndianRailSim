extends SceneTree
## Exports cabs' windscreens for the windscreen lab (a separate project, E:/ClaudeWS/windscreen-lab):
## each cab's analysed glass (game/cab_glass.gd: outline, panes, coverage and depth grid, frame,
## triangles), the wipers the game finds for it (game/cab_wipers.gd), the driver's eye and the way
## the cab faces, without any reference to the model's nodes, so the lab can run the game's own
## windscreen code on the true glass without the trains.
##   godot --headless --path . --script res://tools/export_glass_fixture.gd -- --out=E:/ClaudeWS/windscreen-lab/fixtures [--model=vb_dtc,wap7]
const View := preload("res://game/ported_train_view.gd")
const CabGlass := preload("res://game/cab_glass.gd")
const CabWipers := preload("res://game/cab_wipers.gd")

func _init() -> void:
	var out := "E:/ClaudeWS/windscreen-lab/fixtures"
	var only := ["vb_dtc", "wap7"]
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
		View.apply_materials(model, key, spec)
		var eye := Vector3(spec.eyes[0].position[0], spec.eyes[0].position[1], spec.eyes[0].position[2])
		var glass: Dictionary = CabGlass.analyse(model, key, eye, -1.0)
		if glass.is_empty():
			print("SKIP %s: no windscreen found" % key); model.free(); continue
		var wipers := []
		for w: Dictionary in CabWipers.find(glass):
			var plain := {}
			for k in w: if k != "parts": plain[k] = w[k]
			plain.model_parts = w.parts.size()
			wipers.append(plain)
		var clean := {}
		for k in glass:
			if k == "outside": continue
			if _plain(glass[k]): clean[k] = glass[k]
		clean.outside = []
		var fixture := {format = "windscreen-lab-glass/1", key = key, eye = eye, forward_sign = -1.0, glass = clean, wipers = wipers,
			source = "train-game tools/export_glass_fixture.gd"}
		var path := out.path_join("%s.glass" % key)
		var f := FileAccess.open(path, FileAccess.WRITE)
		f.store_var(fixture)
		f.close()
		print("FIXTURE %s: %d tris, %.2f x %.2f m, rake %.0f deg, %d panes, %d wipers -> %s" % [key, glass.triangles, glass.size.x, glass.size.y, glass.rake_deg, glass.panes.size(), wipers.size(), path])
		model.free()
	quit()

## Only data a file can hold without objects (no nodes, meshes or materials).
static func _plain(v) -> bool:
	if v is Object: return false
	if v is Array:
		for x in v: if not _plain(x): return false
	if v is Dictionary:
		for k in v: if not _plain(v[k]): return false
	return true
