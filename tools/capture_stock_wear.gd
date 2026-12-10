extends SceneTree
## Stock weathering pictures (docs/stock-weathering.md): one train of each family on a
## plain straight, from fixed cameras, by day, in heavy rain and at night. Run it before
## and after a change to compare (the same cameras every run).
## Native rendering (windowed):
##   <godot> --path . --resolution 1600x900 --script res://tools/capture_stock_wear.gd -- [--only=lhb,icf] [--tag=after] [--out=<abs dir>]
## Set TRAIN_GAME_NO_STOCK_WEAR=1 for the clean finish, TRAIN_GAME_STOCK_WEAR=<0..1.5> for strength.
const Stock := preload("res://sim/stock/ported_stock.gd")
var out := "res://.local/night/stock/"

func _initialize() -> void: call_deferred("capture")

## [name, car index (negative from the end), eye in car space, target in car space]
## Car space: x across, y up from the rail, z along (the car's own frame).
const VIEWS := [
	["side", 1, Vector3(-4.6, 2.0, 10.0), Vector3(0, 2.0, -2.0)],
	["bogie", 1, Vector3(-3.0, 1.0, -2.0), Vector3(0, .8, -7.6)],
	["roof", 1, Vector3(-5.5, 8.0, 9.0), Vector3(0, 3.8, -3.0)],
	["loco", 0, Vector3(-4.2, 2.2, -14.0), Vector3(0, 2.3, -3.0)],
	["locoroof", 0, Vector3(-4.5, 8.5, 6.0), Vector3(0, 4.0, -2.0)],
]

func capture() -> void:
	var choices: Array = ["lhb", "icf", "memu3", "vb8", "lhb_wdp4d"]
	var tag := "before"
	var debug := 0
	var conditions: Array = ["day", "rain", "night"]
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--only="): choices = Array(arg.trim_prefix("--only=").split(","))
		if arg.begins_with("--tag="): tag = arg.trim_prefix("--tag=")
		if arg.begins_with("--debug="): debug = int(arg.trim_prefix("--debug="))
		if arg.begins_with("--out="): out = arg.trim_prefix("--out=").trim_suffix("/") + "/"
		if arg.begins_with("--conditions="): conditions = Array(arg.trim_prefix("--conditions=").split(","))
	var world := RailWorld.new()
	world.graph.add_node("a", Vector3.ZERO)
	world.graph.add_node("b", Vector3(2000, 0, 0))
	world.graph.add_edge("main", "a", "b")
	world.scenery = {x_min=0, x_max=2000}
	var scene := Node3D.new()
	root.add_child(scene)
	var wv = preload("res://game/world_view.gd").new()
	wv.build(world, scene)
	var camera := Camera3D.new()
	camera.near = .05; camera.far = 3000; camera.fov = 55
	scene.add_child(camera)
	camera.make_current()
	DirAccess.make_dir_recursive_absolute(out)
	for choice: String in choices:
		var parent := Node3D.new()
		scene.add_child(parent)
		var train := Train.new("T1", 100.0)
		Stock.configure(train, choice)
		world.place_train(train, "main", 1200, 1)
		var view = preload("res://game/ported_train_view.gd").new()
		view.build(train, world.graph, parent, wv)
		if debug > 0:
			for mesh: MeshInstance3D in parent.find_children("*", "MeshInstance3D", true, false):
				for i in mesh.get_surface_override_material_count():
					var m := mesh.get_surface_override_material(i)
					if m is ShaderMaterial: (m as ShaderMaterial).set_shader_parameter("stock_debug", debug)
		for i in 10: await process_frame
		for condition: String in conditions:
			var clock := 9.5 * 3600.0
			if condition == "night": clock = 22.0 * 3600.0
			wv.day_night.update(clock, true)
			var wet := 1.0 if condition == "rain" else 0.0
			RenderingServer.global_shader_parameter_set("weather_wetness", wet)
			RenderingServer.global_shader_parameter_set("weather_water", Vector4(.3 * wet, wet, 0, 0))
			for v: Array in VIEWS:
				var index: int = v[1]
				if index < 0: index += view.cars.size()
				if index >= view.cars.size(): continue
				var pose: Transform3D = view.cars[index].global_transform
				camera.global_position = pose * (v[2] as Vector3)
				camera.look_at(pose * (v[3] as Vector3))
				for i in 6: await process_frame
				await RenderingServer.frame_post_draw
				var name := "%s_%s_%s_%s.png" % [choice, v[0], condition, tag]
				root.get_texture().get_image().save_png(out + name)
				print("STOCKWEAR ", name, " ", view.formation[index].model,
					" draws=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
					" prims=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
		parent.queue_free(); world.trains.erase("T1")
		for i in 3: await process_frame
	RenderingServer.global_shader_parameter_set("weather_wetness", 0.0)
	quit()
