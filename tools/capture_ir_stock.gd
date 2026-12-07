extends SceneTree
## Visual check of the gj94 passenger stock (R72): every new formation, in the
## game's own world view, lighting and fleet adapter.
## Native rendering (windowed): <godot> --path . --script res://tools/capture_ir_stock.gd [-- --only=tejas,memu3]
## Captures go to .local/ir-captures/; draw cost prints as PERF lines.
const Stock := preload("res://sim/stock/ported_stock.gd")
const OUT := "res://.local/ir-captures/"
var camera: Camera3D
var world: RailWorld

func _initialize() -> void: call_deferred("capture")

func capture() -> void:
	world = RailWorld.new()
	world.graph.add_node("a",Vector3.ZERO)
	world.graph.add_node("b",Vector3(2000,0,0))
	world.graph.add_edge("main","a","b")
	world.scenery = {x_min=0,x_max=2000}
	var scene := Node3D.new()
	root.add_child(scene)
	var wv := preload("res://game/world_view.gd").new()
	wv.build(world,scene)
	camera = Camera3D.new()
	camera.near = .05;camera.far = 3000;camera.fov = 60
	scene.add_child(camera)
	camera.make_current()
	DirAccess.make_dir_recursive_absolute(OUT)
	root.size = Vector2i(1440,810)
	var choices: Array = Stock.CHOICES.slice(5)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--only="):choices=Array(arg.trim_prefix("--only=").split(","))
	for choice: String in choices:
		var parent := Node3D.new()
		scene.add_child(parent)
		var train := Train.new("T1",100.0)
		Stock.configure(train,choice)
		world.place_train(train,"main",1200,1)
		var view = preload("res://game/ported_train_view.gd").new()
		view.build(train,world.graph,parent,wv)
		var head: Vector3 = view.cars[0].global_position
		var second: Vector3 = view.cars[mini(2,view.cars.size()-1)].global_position
		var tail: Vector3 = view.cars.back().global_position
		await shot(choice+"_front",head+Vector3(18,3.4,-10),head+Vector3(0,2.2,0))
		await shot(choice+"_side",second+Vector3(0,2.6,-24),second+Vector3.UP*2)
		await shot(choice+"_rear",tail+Vector3(-18,3.4,-10),tail+Vector3(0,2.2,0))
		await shot(choice+"_rake",view.cars[view.cars.size()/2].global_position+Vector3(40,22,-120),view.cars[view.cars.size()/2].global_position)
		print("PERF ",choice," vehicles=",view.cars.size()," draw_calls=",Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)," triangles=",Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
		if view.has_method("cab_transform"):
			view.set_cab_view(true);camera.global_transform=view.cab_transform();await save(choice+"_cab")
			view.set_cab_view(false)
		if not view.passenger_coaches().is_empty():
			view.passenger_coach=view.passenger_coaches()[0];view.set_passenger_view(true)
			camera.global_transform=view.passenger_transform();await save(choice+"_saloon")
			view.passenger_seat=true;camera.global_transform=view.passenger_transform();await save(choice+"_seat")
			view.passenger_seat=false;view.set_passenger_view(false)
		parent.queue_free()
		world.trains.erase("T1")
		await process_frame
	print("Stock captures complete")
	quit()

func shot(label: String, position: Vector3, target: Vector3) -> void:
	camera.global_position=position;camera.look_at(target)
	await save(label)

func save(label: String) -> void:
	for i in 12:await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(OUT+label+".png")
