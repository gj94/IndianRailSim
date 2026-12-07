extends SceneTree
## Both sides of a train in the same light: the left and the right side of a
## coach from the front half and one from the (reversed) rear half, then the same
## with the train facing the other way so each side takes the sun once.
## Native rendering (windowed):
##   <godot> --path . --script res://tools/capture_train_sides.gd [-- --stock=vb8 --cars=2,5]
## Captures go to .local/train-sides/.
const Stock := preload("res://sim/stock/ported_stock.gd")
const OUT := "res://.local/train-sides/"

func _initialize() -> void: call_deferred("capture")

func capture() -> void:
	var choice := "vb8"; var cars: Array = [2, 5]
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--stock="): choice = arg.trim_prefix("--stock=")
		if arg.begins_with("--cars="): cars = Array(arg.trim_prefix("--cars=").split(",")).map(func(text): return int(text))
	var world := RailWorld.new()
	world.graph.add_node("a", Vector3.ZERO)
	world.graph.add_node("b", Vector3(2000, 0, 0))
	world.graph.add_edge("main", "a", "b")
	world.scenery = {x_min=0, x_max=2000}
	var scene := Node3D.new()
	root.add_child(scene)
	var wv := preload("res://game/world_view.gd").new()
	wv.build(world, scene)
	var camera := Camera3D.new()
	camera.near = .1; camera.far = 3000; camera.fov = 50
	scene.add_child(camera)
	camera.make_current()
	DirAccess.make_dir_recursive_absolute(OUT)
	root.size = Vector2i(1280, 720)
	for facing: int in [1, -1]:
		var train := Train.new("T1", 100.0)
		Stock.configure(train, choice)
		world.place_train(train, "main", 1000, facing)
		var parent := Node3D.new()
		scene.add_child(parent)
		var view = preload("res://game/ported_train_view.gd").new()
		view.build(train, world.graph, parent, wv)
		for i in 8: await process_frame
		for car: int in cars:
			var pose: Transform3D = view.cars[car].global_transform
			for side: int in [-1, 1]:
				# The coach's own left (-x) and right (+x), whichever way it faces.
				var eye: Vector3 = pose * Vector3(side * 17.0, 3.2, 0)
				camera.global_position = eye
				camera.look_at(pose * Vector3(0, 2.3, 0))
				for i in 4: await process_frame
				await RenderingServer.frame_post_draw
				var name := "%s_car%d_%s_%s_%s.png" % [choice, car, view.formation[car].model, "left" if side < 0 else "right", "facing_east" if facing > 0 else "facing_west"]
				root.get_texture().get_image().save_png(OUT + name)
				print("SIDES captured ", name, " reversed=", view.formation[car].reverse, " camera world z ", snappedf(eye.z, .1))
		parent.queue_free(); world.trains.erase("T1")
		for i in 3: await process_frame
	quit()
