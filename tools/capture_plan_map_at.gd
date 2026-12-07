extends SceneTree
## Pictures of the dispatcher's plan map centred on named track nodes.
##   Godot --path . --resolution 1600x900 --script res://tools/capture_plan_map_at.gd -- --nodes=ERS_KS,SRRB_LO [--span=2300]
## Windowed. Writes .local/ui/shots/at-<node>.png.
const Times := preload("res://persistence/railway_times.gd")
func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var nodes := PackedStringArray(); var span := 2300.0
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--nodes="): nodes = arg.get_slice("=", 1).split(",")
		if arg.begins_with("--span="): span = float(arg.get_slice("=", 1))
	var catalogue := Times.catalogue()
	if not catalogue.ok:
		print("no catalogue: ", catalogue.reason); quit(1); return
	var w: RailWorld = Times.load_state(catalogue.data.states[0]).world
	var map = preload("res://game/dispatch_plan_map.gd").new()
	map.world = w
	root.add_child(map)
	map.position = Vector2.ZERO
	map.size = Vector2(1100, 620)
	await process_frame
	await process_frame
	DirAccess.make_dir_recursive_absolute("res://.local/ui/shots")
	for node in nodes:
		if not w.graph.nodes.has(node):
			print("no node ", node); continue
		var at: Vector3 = w.graph.nodes[node].pos
		map.span = span
		map.centre = Vector2(at.x, at.z)
		map.queue_redraw()
		await process_frame
		await process_frame
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		var scale_by := image.get_width() / 1600.0
		image.get_region(Rect2i(0, 0, roundi(1100 * scale_by), roundi(620 * scale_by))).save_png("res://.local/ui/shots/at-%s.png" % node)
		print("AT ", node)
	quit(0)
