extends SceneTree
## Times the passenger door set-up of a coach model, first and later times (the first is done on a
## worker thread in play: train_build_queue.gd; later ones on the main thread, a coach a frame).
##   <godot> --headless --path . --script res://tools/time_portals.gd [-- lhb_sl lhb_gs]
const View := preload("res://game/ported_train_view.gd")
const Portals := preload("res://game/passenger_portals.gd")
func _initialize() -> void:
	var catalog: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/models/ported/manifest.json"))
	var models := Array(OS.get_cmdline_user_args())
	if models.is_empty(): models = ["lhb_gs", "lhb_sl", "lhb_3a", "icf_sl", "vb_tc"]
	for name: String in models:
		if not catalog.has(name): print(name, ": not in the manifest"); continue
		var scene: PackedScene = load("res://assets/models/ported/%s.glb" % name)
		var began := Time.get_ticks_usec()
		View.prepare_materials(scene, name, catalog[name])
		var line := "%s: prepare %.1f ms; then" % [name, (Time.get_ticks_usec() - began) * .001]
		for k in 3:
			var model: Node3D = scene.instantiate()
			get_root().add_child(model)
			View.apply_materials(model, name, catalog[name])
			began = Time.get_ticks_usec()
			Portals.new(model, name, catalog[name], [])
			line += " %.1f" % ((Time.get_ticks_usec() - began) * .001)
			model.free()
		print(line, " ms")
	quit()
