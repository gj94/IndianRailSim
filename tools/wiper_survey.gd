extends SceneTree
## Finds what lies on the outside of each cab's windscreen (wipers, guards, frames): groups of
## connected triangles from non-glass surfaces just in front of the windscreen, in the glass
## frame (x across, y up the glass, d out from it), with their materials. For game/cab_glass.gd.
##   godot --headless --path . --script res://tools/wiper_survey.gd [-- --model=wap7]
const View := preload("res://game/ported_train_view.gd")
const CabGlass := preload("res://game/cab_glass.gd")
const CabWipers := preload("res://game/cab_wipers.gd")

func _init() -> void:
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--model="): only = a.trim_prefix("--model=")
	var catalog: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/models/ported/manifest.json"))
	for key: String in catalog:
		if not only.is_empty() and key != only: continue
		var spec: Dictionary = catalog[key]
		if spec.eyes.is_empty(): continue
		var model: Node3D = (load("res://assets/models/ported/%s.glb" % key) as PackedScene).instantiate()
		View.apply_materials(model, key, spec)
		var eye := Vector3(spec.eyes[0].position[0], spec.eyes[0].position[1], spec.eyes[0].position[2])
		var glass: Dictionary = CabGlass.analyse(model, key, eye, -1.0)
		print("== %s eye %s" % [key, eye])
		if glass.is_empty():
			print("  no windscreen found"); model.free(); continue
		print("  windscreen: %d tris, size %.2f x %.2f m, rake %.0f deg, panes %s, materials %s" % [glass.triangles, glass.size.x, glass.size.y, glass.rake_deg, str(glass.panes), str(glass.materials)])
		for w: Dictionary in CabWipers.find(glass):
			print("  WIPER %s pivot %s reach %.2f blade from %.2f park %.0f far %.0f model %.0f parts %s" % ["plain" if w.plain else "model", w.pivot, w.r1, w.r0, rad_to_deg(w.park), rad_to_deg(w.far), rad_to_deg(w.model_angle),
				str(w.parts.map(func(p): return "%s len %.2f ang %.0f tris %d" % [p.material.right(18), p.length, p.angle, p.tris]))])
		if OS.get_cmdline_user_args().has("--wipers-only"):
			model.free(); continue
		for c: Dictionary in glass.outside:
			print("  OUT %-34s tris=%4d  x %.2f..%.2f  y %.2f..%.2f  d %.3f..%.3f  len %.2f w %.3f ang %4.0f  %s" % [c.material.left(34), c.tris, c.lo.x, c.hi.x, c.lo.y, c.hi.y, c.lo.z, c.hi.z, c.length, c.width, c.angle, "WIPER?" if c.wiper else ""])
		model.free()
	quit()
