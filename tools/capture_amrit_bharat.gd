extends SceneTree
## Amrit Bharat visual check and draw-cost comparison against the WAP-7 + LHB
## express, using the game's own world view, lighting and fleet adapter.
## Native rendering (windowed): <godot> --path . --script res://tools/capture_amrit_bharat.gd
## Captures go to .local/ab2-captures/; timings print as PERF lines.
const Stock := preload("res://sim/stock/ported_stock.gd")
const OUT := "res://.local/ab2-captures/"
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
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(),true)
	var only := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--only="):only=arg.trim_prefix("--only=")
	for choice in ["ab2","lhb"]:
		var parent := Node3D.new()
		scene.add_child(parent)
		var train := Train.new("T1",176.261)
		Stock.configure(train,choice)
		world.place_train(train,"main",1200,1)
		var view = preload("res://game/ported_train_view.gd").new()
		view.build(train,world.graph,parent,wv)
		var head: Vector3 = view.cars[0].global_position
		var tail: Vector3 = view.cars.back().global_position
		var middle: Vector3 = view.cars[view.cars.size()/2].global_position
		# Draw cost: the same camera placements for both rakes.
		await perf(choice,"rake_wide",middle+Vector3(-40,30,160),middle)
		await perf(choice,"front_close",head+Vector3(-22,4,13),head+Vector3(0,2,0))
		await perf(choice,"platform_level",head+Vector3(30,1.8,6),head+Vector3(80,1.8,0))
		view.set_cab_view(true);camera.global_transform=view.cab_transform()
		await perf(choice,"cab",Vector3.INF,Vector3.ZERO)
		view.set_cab_view(false)
		var coach: int=view.passenger_coaches()[3]
		view.passenger_coach=coach;view.set_passenger_view(true);camera.global_transform=view.passenger_transform()
		await perf(choice,"saloon",Vector3.INF,Vector3.ZERO)
		view.passenger_seat=true;camera.global_transform=view.passenger_transform()
		await perf(choice,"seat",Vector3.INF,Vector3.ZERO)
		view.passenger_seat=false;view.set_passenger_view(false)
		if choice=="ab2" and only!="perf":
			await shot("ab2_front",head+Vector3(-16,3.2,9),head+Vector3(0,2.2,0))
			await shot("ab2_rear_loco",tail+Vector3(16,3.2,9),tail+Vector3(0,2.2,0))
			await shot("ab2_side",view.cars[3].global_position+Vector3(0,2.5,26),view.cars[3].global_position+Vector3.UP*2)
			await shot("ab2_slrd",view.cars[1].global_position+Vector3(4,2.2,14),view.cars[1].global_position+Vector3(0,2,0))
			await shot("ab2_bogie",head+Vector3(-5.1,1.1,3.6),head+Vector3(-5.1,.8,0))
			await shot("ab2_roof",head+Vector3(-2,8.5,7),head+Vector3(-1,5,0))
			view.set_cab_view(true);camera.global_transform=view.cab_transform();await save("ab2_cab")
			view.set_cab_view(false)
			for i in [1,3,8]:
				view.passenger_coach=view.passenger_coaches()[i];view.set_passenger_view(true)
				camera.global_transform=view.passenger_transform();await save("ab2_saloon_%s" % view.formation[view.passenger_coach].model)
				view.passenger_seat=true;camera.global_transform=view.passenger_transform();await save("ab2_seat_%s" % view.formation[view.passenger_coach].model)
				view.passenger_seat=false
			view.set_passenger_view(false)
			camera.global_transform=view.head_out_transform(-1);await save("ab2_head_out")
		parent.queue_free()
		world.trains.erase("T1")
		await process_frame
	print("Amrit Bharat captures complete")
	quit()

func perf(choice: String, label: String, position: Vector3, target: Vector3) -> void:
	if position.is_finite():
		camera.global_position=position;camera.look_at(target)
	for i in 30: await process_frame
	var cpu := 0.0;var gpu := 0.0;var frames := 120
	var vp := root.get_viewport_rid()
	for i in frames:
		await RenderingServer.frame_post_draw
		cpu += RenderingServer.viewport_get_measured_render_time_cpu(vp)+RenderingServer.get_frame_setup_time_cpu()
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp)
	var draws := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	var prims := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	print("PERF %s %s cpu_ms=%.3f gpu_ms=%.3f draws=%d primitives=%d" % [choice,label,cpu/frames,gpu/frames,draws,prims])

func shot(label: String, position: Vector3, target: Vector3) -> void:
	camera.global_position=position
	camera.look_at(target)
	await save(label)

func save(label: String) -> void:
	for i in 8: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(OUT+label+".png")
	print("CAPTURE ",label)
