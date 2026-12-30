extends SceneTree
## A studio for the people on trains (docs/train-life.md): two straight tracks, one or two
## trains running past each other, and a camera; saves a sequence of pictures. No railway,
## no timetable: about 15 s to the first picture. Windowed (it renders).
##
##   <godot> --path . --resolution 1600x900 --script res://tools/look_train_life.gd -- [options]
##     --trains=icf,lhb      families (sim/stock/ported_stock.gd CHOICES); the second runs the other way
##     --view=platform|close|far|cab|door|tail|head|node   where the camera stands (default platform)
##     --speed=<m/s>         of both trains (default 12)
##     --shots=<n>           pictures (default 4), --every=<s> apart (default 1.0)
##     --time=HH:MM          the clock (default 12:00); --rain=<0..1>
##     --at=<m>              how far along the first train the camera stands (default 60)
##     --out=<prefix>        res://.local/life/trainlife/<prefix>-NN.png
##     --stats               print draw calls and primitives with each picture
##     --gpu                 after the pictures: GPU and CPU render time with the people shown and hidden in turn
##     --power=<0..1>        the throttle (how hard a diesel smokes)
##     --arriving=<1|-1>     as if drawing into a platform on that side (the first train's right or left)
##     --through             as if the trains were running through a station (flags out)
##     --late=<family>       a further train assembled and shown after the others, as in play: the longest frame after
const Stock := preload("res://sim/stock/ported_stock.gd")
const Figures := preload("res://game/passenger_figures.gd")
const NightLights := preload("res://game/train_night_lights.gd")
const OUT := "res://.local/life/trainlife/"
var camera: Camera3D
var world: RailWorld
var views := []
var trains := []
var args := {}
var speed := 12.0

func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		var text := str(arg).trim_prefix("--")
		args[text.get_slice("=", 0)] = text.substr(text.find("=") + 1) if "=" in text else "1"
	call_deferred("run")

func run() -> void:
	world = RailWorld.new()
	world.graph.add_node("a", Vector3.ZERO)
	world.graph.add_node("b", Vector3(3000, 0, 0))
	world.graph.add_edge("main", "a", "b")
	world.graph.add_node("c", Vector3(0, 0, 5.3))
	world.graph.add_node("d", Vector3(3000, 0, 5.3))
	world.graph.add_edge("loop", "c", "d")
	world.scenery = {x_min = 0, x_max = 3000}
	var clock_text := str(args.get("time", "12:00"))
	var clock := float(clock_text.get_slice(":", 0)) * 3600.0 + float(clock_text.get_slice(":", 1)) * 60.0
	world.clock_start = clock - world.time
	preload("res://game/ported_train_view.gd").world_for_tools = world
	var scene := Node3D.new()
	root.add_child(scene)
	current_scene = scene
	var wv = preload("res://game/world_view.gd").new()
	wv.build(world, scene)
	camera = Camera3D.new()
	camera.near = .05; camera.far = 3000; camera.fov = 62
	scene.add_child(camera)
	camera.make_current()
	DirAccess.make_dir_recursive_absolute(OUT)
	speed = float(args.get("speed", "12"))
	preload("res://game/weather_state.gd").rain = float(args.get("rain", "0"))
	for person in Figures.PEOPLE: Figures.figure(Figures.kind(person, false))
	for n in Figures.RIDERS: Figures.figure(Figures.kind(Figures.PEOPLE[n], true))
	var families: Array = Array(str(args.get("trains", "icf")).split(","))
	for n in families.size():
		var parent := Node3D.new()
		scene.add_child(parent)
		var train := Train.new("T%d" % (n + 1), 100.0)
		Stock.configure(train, families[n])
		if n == 0: world.place_train(train, "main", 1500.0, 1)
		else: world.place_train(train, "loop", 1500.0 - float(args.get("gap", "150")), -1)
		train.speed = speed
		train.controller = float(args.get("power", "0"))
		var view = preload("res://game/ported_train_view.gd").new()
		view.build(train, world.graph, parent, wv)
		views.append(view); trains.append(train)
	for i in 4:
		await process_frame
	if wv.has_method("update"): wv.update()
	var night := 0.0
	if clock < 5.5 * 3600 or clock > 19.0 * 3600: night = 1.0
	NightLights.set_night(night)
	RenderingServer.global_shader_parameter_set("train_night_glow", 1.8 * night)
	preload("res://game/fleet_surface.gd").set_night(night)
	var shots := int(args.get("shots", "4"))
	var every := float(args.get("every", "1.0"))
	var prefix := str(args.get("out", "look"))
	var kind := str(args.get("view", "platform"))
	var at := float(args.get("at", "60"))
	# Let the manager build everybody near before the first picture.
	# (No manager with TRAIN_GAME_NO_TRAIN_LIFE=1: the pictures are of the trains without their people.)
	for i in int(args.get("settle", "150")):
		var made = preload("res://game/train_life.gd")._manager
		if args.has("arriving") and i == 5 and made != null:
			made.force_station = int(args["arriving"])
		if args.has("through") and i == 5 and made != null:
			# As if running through a station: the flags are out.
			for entry: Dictionary in made.views: entry.through_until = Time.get_ticks_msec() + 100000000
		_place(kind, at)
		_interiors()
		Figures.tick()
		await process_frame
	if args.has("dump"):
		var manager = preload("res://game/train_life.gd")._manager
		for entry: Dictionary in (manager.views if manager != null else []):
			for c in entry.rigs.size():
				var rig = entry.rigs[c]
				if rig == null: continue
				var group = rig.group
				print("LIFEPLAN %s car %d %s %s" % [entry.view.train.id, c, entry.view.formation[c].model, "side=%d doors=%s guard=%s steps=%s held=%s" % [group.side, str(group.doors), str(group.guard != null), str(group.steps != null), str(rig.held)] if group != null else "-"])
	if args.has("late"):
		# --late=<family>: another train assembled a coach a frame under a hidden parent and then
		# shown, as game/train_build_queue.gd does; prints the longest frame of the next second.
		var late_parent := Node3D.new()
		scene.add_child(late_parent)
		late_parent.hide()
		var late_train := Train.new("T9", 100.0)
		Stock.configure(late_train, str(args["late"]))
		world.place_train(late_train, "loop", 1500.0 - float(args.get("gap", "150")), -1)
		late_train.speed = speed
		var models := {}
		for entry in Stock.formation(str(args["late"]), late_train.rake_profile): models[entry.model] = true
		var catalog: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/models/ported/manifest.json"))
		for model: String in models:
			preload("res://game/ported_train_view.gd").prepare_materials(load("res://assets/models/ported/%s.glb" % model), model, catalog[model])
			for i in 3:
				_place(kind, at); Figures.tick(); await process_frame
		var late_view = preload("res://game/ported_train_view.gd").new()
		late_view.begin_build(late_train, world.graph, late_parent)
		while not late_view.build_next_car():
			_place(kind, at); Figures.tick(); await process_frame
		for i in 30:
			_place(kind, at); Figures.tick(); await process_frame
		var before: Array = [Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SURFACE), Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_DRAW), Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SPECIALIZATION)]
		var began := Time.get_ticks_usec()
		late_view.finish_build()
		late_parent.show()
		views.append(late_view); trains.append(late_train)
		var finish_ms := (Time.get_ticks_usec() - began) * .001
		var worst := 0.0
		var last := Time.get_ticks_usec()
		var spans := []
		for i in 60:
			_place(kind, at); _interiors(); Figures.tick()
			await process_frame
			var now := Time.get_ticks_usec()
			worst = maxf(worst, (now - last) * .001)
			if i < 6: spans.append(snappedf((now - last) * .001, .1))
			last = now
		print("LATE %s: finish %.1f ms, longest frame of the next 60: %.1f ms, first six %s, pipelines surface/draw/specialization %d/%d/%d" % [str(args["late"]), finish_ms, worst, str(spans),
			Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SURFACE) - before[0], Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_DRAW) - before[1], Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SPECIALIZATION) - before[2]])
	for shot in shots:
		var frames := maxi(1, int(every * 60.0))
		for f in frames:
			for n in trains.size():
				trains[n].advance(world.graph, speed / 60.0)
				trains[n].speed = speed
				views[n].update()
			_place(kind, at)
			_interiors()
			Figures.tick()
			await process_frame
		await RenderingServer.frame_post_draw
		var file := "%s%s-%02d.png" % [OUT, prefix, shot]
		root.get_texture().get_image().save_png(file)
		var line := "LOOKLIFE %s" % file
		if args.has("stats"): line += " draw_calls=%d primitives=%d" % [Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)]
		print(line)
	if args.has("gpu"): await _gpu()
	quit()

## --gpu: the people shown and hidden in turn, four times each, 150 frames a turn, with the
## trains standing where they are: LOOKGPU lines with the median GPU and CPU render times,
## draw calls and primitives. Other programs on the GPU make the milliseconds noisy; the
## turns alternate so a drift shows as one.
func _gpu() -> void:
	var rid := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid, true)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var manager = preload("res://game/train_life.gd")._manager
	for turn in 8:
		var shown := turn % 2 == 0
		if manager != null:
			for entry: Dictionary in manager.views:
				for rig in entry.rigs:
					if rig != null: rig.node.visible = shown
		var gpu := []
		var cpu := []
		for f in 150:
			await process_frame
			if f < 30: continue
			gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
			cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(rid))
		gpu.sort(); cpu.sort()
		print("LOOKGPU people %s: gpu %.2f ms, cpu %.2f ms (medians of 120), draw_calls=%d primitives=%d" % ["on " if shown else "off", gpu[gpu.size() / 2], cpu[cpu.size() / 2],
			Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)])

## As game/train_visibility.gd does in a journey: a coach's interior is drawn only near the camera.
func _interiors() -> void:
	for view in views:
		for car in view.interior_meshes.size():
			var allowed: bool = view.cars[car].global_position.distance_to(camera.global_position) < 32.0
			if view.interior_visible[car] != allowed:
				for mesh in view.interior_meshes[car]: mesh.visible = allowed
				view.interior_visible[car] = allowed

## The camera for this frame. The first train runs towards +x on z = 0; the camera keeps its
## place on the ground (a platform, a field) unless it rides (cab, door).
var _anchor := Vector3.INF
func _place(kind: String, at: float) -> void:
	var view = views[0]
	if _anchor == Vector3.INF:
		_anchor = view.cars[0].global_position - Vector3(at, 0, 0)
	var p := _anchor
	match kind:
		"platform":
			camera.global_position = p + Vector3(0, 2.75, -4.6)
			camera.look_at(p + Vector3(-30, 2.6, -0.6))
		"close":
			camera.global_position = p + Vector3(0, 2.4, -9.0)
			camera.look_at(p + Vector3(3, 2.6, 0))
		"far":
			camera.global_position = p + Vector3(0, 2.2, -45.0)
			camera.look_at(p + Vector3(8, 2.6, 0))
		"mid":
			camera.global_position = p + Vector3(0, 2.0, -22.0)
			camera.look_at(p + Vector3(-25, 2.6, 0))
		"tail":
			var last: Node3D = view.cars[-1]
			camera.global_position = last.global_position + Vector3(-16, 2.4, -6.5)
			camera.look_at(last.global_position + Vector3(-4, 2.6, 0))
		"head":
			var first: Node3D = view.cars[0]
			camera.global_position = first.global_position + Vector3(22, 3.2, -5.0)
			camera.look_at(first.global_position + Vector3(6, 3.2, 0))
		"doorcam":
			# --car=<n> --side=<1|-1> --z=<carriage z> --off=<metres out> : a door from just outside it.
			var dc: Node3D = view.cars[clampi(int(args.get("car", "1")), 0, view.cars.size() - 1)]
			var ds := float(args.get("side", "1"))
			var dz := float(args.get("z", "9.12"))
			var off := float(args.get("off", "5.5"))
			camera.global_position = dc.to_global(Vector3(ds * off, float(args.get("y", "2.5")), dz + float(args.get("dz", "2.5"))))
			camera.look_at(dc.to_global(Vector3(ds * 1.3, 2.25, dz)))
		"cabfront":
			var loco: Node3D = view.cars[0]
			camera.global_position = loco.global_position + Vector3(float(args.get("off", "16")), 3.1, float(args.get("dz", "-2.2")))
			camera.look_at(loco.global_position + Vector3(8.5, 2.9, 0))
		"roof":
			# --car=<n>: a vehicle from above and to one side, for where things are on its roof.
			var rc: Node3D = view.cars[clampi(int(args.get("car", "0")), 0, view.cars.size() - 1)]
			camera.global_position = rc.to_global(Vector3(float(args.get("side", "1")) * float(args.get("off", "7")), float(args.get("y", "9")), float(args.get("dz", "0"))))
			camera.look_at(rc.to_global(Vector3(0, 3.6, float(args.get("z", "0")))))
		"node":
			# --node=<name> (GuardFlag, Crew, RearCab): somebody near by, from --off metres ahead of them and --side metres farther out of the train.
			var who: Node3D = view.root.find_child(str(args.get("node", "GuardFlag")), true, false) if view.get("root") is Node else root.find_child(str(args.get("node", "GuardFlag")), true, false)
			var beside: Node3D = view.cars[-1 if str(args.get("node", "")) in ["GuardFlag", "RearCab"] else 0]
			if who == null:       # (they are made once the camera is near)
				camera.global_position = beside.global_position + Vector3(8, 3, -5); camera.look_at(beside.global_position + Vector3(0, 2.6, 0))
			else:
				var eye := who.global_position + Vector3(float(args.get("off", "2.5")), .15, float(args.get("side", "1.5")) * (-1.0 if who.global_position.z < beside.global_position.z else 1.0))
				camera.global_position = eye; camera.look_at(who.global_position + Vector3(0, float(args.get("y", "0")), 0))
		"door":
			var car: Node3D = view.cars[mini(3, view.cars.size() - 1)]
			camera.global_position = car.global_position + Vector3(4, 2.6, -5.5)
			camera.look_at(car.global_position + Vector3(9, 2.7, 0))
		"cab":
			if views.size() > 1:
				camera.global_transform = views[1].cab_transform()
			else:
				camera.global_position = p + Vector3(40, 3.6, 5.3)
				camera.look_at(p + Vector3(0, 3.0, 2.0))
