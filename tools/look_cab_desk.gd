extends SceneTree
## Pictures of a cab with its desk at rest, for comparing two states of the vehicle files (windowed).
##   godot --path . --script res://tools/look_cab_desk.gd -- --out=<folder> [--against=<folder>] [--full]
## Saves the WAP7's two cabs and the Vande Bharat's, from the seat, over the desk and from outside, by day and in
## the dark; with --against it then compares each with the picture of the same name there.
const PortedFleet := preload("res://sim/layouts/ported_fleet.gd")
const View := preload("res://game/ported_train_view.gd")
const VIEWS := {seat = [Vector3(-.78, 3.1, -8.25), Vector3(-.6, 2.5, -9.6)], desk = [Vector3(-.5, 2.95, -8.5), Vector3(-.4, 2.2, -9.4)],
	side = [Vector3(.9, 3.1, -8.0), Vector3(-.6, 2.3, -9.3)], outside = [Vector3(-3.5, 3.0, -14.5), Vector3(-.4, 2.6, -9.3)]}
func _initialize() -> void: call_deferred("run")

func run() -> void:
	var out := ""; var against := ""
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
		if a.begins_with("--against="): against = a.trim_prefix("--against=")
	DirAccess.make_dir_recursive_absolute(out)
	root.size = Vector2i(1280, 720); root.msaa_3d = Viewport.MSAA_4X
	# (Full detail everywhere: a smaller mesh is given its coarser copies sooner, which is not what is compared.)
	if "--full" in OS.get_cmdline_user_args(): root.mesh_lod_threshold = 0.0
	var scene := Node3D.new(); root.add_child(scene)
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-40, 150, 0); sun.shadow_enabled = true; scene.add_child(sun)
	var sky := WorldEnvironment.new(); sky.environment = Environment.new(); sky.environment.background_mode = Environment.BG_COLOR
	sky.environment.background_color = Color(.55, .65, .75); sky.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	sky.environment.ambient_light_color = Color(.8, .85, .9); sky.environment.ambient_light_energy = .5; scene.add_child(sky)
	var camera := Camera3D.new(); camera.fov = 70; camera.near = .05; scene.add_child(camera); camera.make_current()
	var worst := 0.0
	for row: Array in [["icf", [0, 1]], ["vb8", [0]]]:
		var world: RailWorld = PortedFleet.build(row[0])
		var view = View.new()
		view.build(world.trains.values()[0], world.graph, scene, null)
		view.set_cab_view(true)
		var car: Node3D = view.cars[0]
		for back: int in row[1]:
			for shot: String in VIEWS:
				for night: int in [0, 1]:
					sun.light_energy = 1.0 - night; sky.environment.ambient_light_energy = .5 - .48 * night
					var turn := Transform3D(Basis(Vector3.UP, PI * back), Vector3.ZERO)
					camera.global_transform = car.global_transform * turn * Transform3D(Basis.looking_at(VIEWS[shot][1] - VIEWS[shot][0]), VIEWS[shot][0])
					for i in 12: await process_frame
					var file := "%s%s-%s-%s.png" % [row[0], "-back" if back else "", shot, "night" if night else "day"]
					var picture := root.get_texture().get_image()
					picture.save_png(out.path_join(file))
					if against.is_empty(): continue
					var old := Image.load_from_file(against.path_join(file)); old.convert(Image.FORMAT_RGB8); picture.convert(Image.FORMAT_RGB8)
					var got: Dictionary = picture.compute_image_metrics(old, false)
					worst = maxf(worst, got.max)
					print("COMPARED %s: greatest difference %d of 255, mean %.4f" % [file, got.max, got.mean])
		for c: Node3D in view.cars: c.queue_free()
	if not against.is_empty(): print("COMPARED worst %d" % worst)
	quit()
