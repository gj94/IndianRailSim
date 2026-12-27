extends SceneTree
## Step 1 of the fallen trees of chaos mode (docs/chaos-nature.md): the scenery's own trees, as plain arrays for fell_trees.py.
##   <godot> --headless --path . --script res://tools/chaos-trees/dump_trees.gd
## Written to .local/chaos-trees/ (kept out of the repository).
func _initialize() -> void: _run.call_deferred()
func _run() -> void:
	var library = load("res://game/scenery_library.gd").new()
	DirAccess.make_dir_recursive_absolute("res://.local/chaos-trees")
	for kind in ["mango_tree", "neem_tree", "coconut_palm"]:
		for part in library.asset(kind):
			for s in part.mesh.get_surface_count():
				var a: Array = part.mesh.surface_get_arrays(s)
				var f := FileAccess.open("res://.local/chaos-trees/%s_%d.bin" % [kind, s], FileAccess.WRITE)
				f.store_32(a[0].size()); f.store_32(a[12].size())
				for i in [0, 1, 3, 4, 12]: f.store_buffer(a[i].to_byte_array())
	print("DUMPED")
	quit()
