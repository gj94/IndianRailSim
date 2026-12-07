extends SceneTree
## The driver's view from every driving cab, on plain track with two signals ahead
## (at 150 m and 350 m), at the game's cab field of view.
## Native rendering (windowed):
##   <godot> --path . --script res://tools/capture_cab_views.gd [-- --only=memu3,lhb_wap4] [--eyes=res://.local/cab-eyes.json] [--tag=after]
## --eyes overrides eye points by vehicle model: {"ir_memu_dmc": [[x, y, z]], ...}.
## Captures go to .local/cab-views/.
const Stock := preload("res://sim/stock/ported_stock.gd")
const OUT := "res://.local/cab-views/"

func _initialize() -> void: call_deferred("capture")

func capture() -> void:
	var tag := "now"; var only: Array = []; var overrides := {}
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--only="): only = Array(arg.trim_prefix("--only=").split(","))
		if arg.begins_with("--tag="): tag = arg.trim_prefix("--tag=")
		if arg.begins_with("--eyes="): overrides = JSON.parse_string(FileAccess.get_file_as_string(arg.trim_prefix("--eyes=")))
	var world := RailWorld.new()
	world.graph.add_node("a", Vector3.ZERO)
	world.graph.add_node("b", Vector3(2000, 0, 0))
	world.graph.add_edge("main", "a", "b")
	world.add_signal("S1", "main", 1, 650.0)
	world.add_signal("S2", "main", 1, 450.0)
	world.scenery = {x_min=0, x_max=2000}
	var scene := Node3D.new()
	root.add_child(scene)
	var wv := preload("res://game/world_view.gd").new()
	wv.build(world, scene)
	var camera := Camera3D.new()
	camera.near = .05; camera.far = 3000; camera.fov = 70
	scene.add_child(camera)
	camera.make_current()
	DirAccess.make_dir_recursive_absolute(OUT)
	root.size = Vector2i(1280, 720)
	var seen := {}
	for choice: String in Stock.CHOICES:
		if not only.is_empty() and choice not in only: continue
		var train := Train.new("T1", 100.0)
		Stock.configure(train, choice)
		world.place_train(train, "main", 1200, 1)
		var parent := Node3D.new()
		scene.add_child(parent)
		var view = preload("res://game/ported_train_view.gd").new()
		view.build(train, world.graph, parent, wv)
		var lead: String = view.formation[0].model
		if seen.has(lead) and only.is_empty():
			parent.queue_free(); world.trains.erase("T1"); await process_frame; continue
		seen[lead] = true
		if overrides.has(lead):
			var eyes: Array = []
			for position: Array in overrides[lead]: eyes.append({position=position})
			view.specs[0].eyes = eyes
		view.set_cab_view(true)
		for i in 6: await process_frame
		camera.global_transform = view.cab_transform()
		for i in 4: await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(OUT + "%s_%s_%s.png" % [lead, choice, tag])
		print("CABVIEW ", lead, " (", choice, ") eye=", view.specs[0].eyes[0].position)
		view.set_cab_view(false)
		parent.queue_free()
		world.trains.erase("T1")
		await process_frame
	print("Cab captures complete")
	quit()
