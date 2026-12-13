extends SceneTree
## The people and animals of game/line_life.gd on a bare floor, to judge their poses and
## movement without building the railway (a few seconds, windowed):
##
##   <godot> --path . --resolution 1600x900 --script res://tools/line_life_gallery.gd -- [options]
##     --out=<folder>      where the pictures go (default res://.local/life/linelife/gallery)
##     --set=people|gang|animals|walk|yard   which row of figures (default people)
##     --eye=near|mid|far  where the traveller's eye is said to be: at the camera, 200 m off, nowhere
##     --shots=<n>         pictures, --dt=<s> apart (default 6, 0.35 s)
##     --night             a dark sky and a lamp; --rain says it rains (umbrellas)
##     --hour=<0-24>       the hour of the day (schoolchildren are out 7:30-9:30 and 15:30-17:00)
##     --dist=<m>          how far the camera stands back (default 7)
##     --yaw=<degrees>     the camera goes round the row by this much (0 = in front); --height=<m>
##     --only=<a>,<b>      of the people row, only these places (0-based)
##     --name=<prefix>     file name prefix
## Each picture is <prefix>-<set>-<eye>-NN.png.
const LineLife := preload("res://game/line_life.gd")

var args := {}
var cam: Camera3D
var holder := {root = null, origin = Vector3.ZERO}

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--"):
			var parts := a.trim_prefix("--").split("=", true, 1)
			args[parts[0]] = parts[1] if parts.size() > 1 else "1"
	_run.call_deferred()

func _person(placed: Array, group: int, figure: String, x: float, z: float, pose: int, flags: float = 0.0, props: Array = [], path: float = 0.0, scale: float = 1.0, facing: Vector3 = Vector3(0, 0, 1)) -> void:
	var at := Vector3(x, 0, z)
	placed.append({what = "gallery", group = group, figure = figure, at = at, yaw = atan2(-facing.x, -facing.z), scale = scale,
		custom = Color(LineLife.h01(roundi(x * 8.0), roundi(z * 8.0) + pose * 31, 77), path, float(pose), 1.0 + flags), props = props, path = path, far = 300.0})

func _run() -> void:
	var night: bool = args.has("night")
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(.02, .025, .04) if night else Color(.62, .74, .86)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(.3, .34, .42) if night else Color(.75, .8, .86)
	env.ambient_light_energy = .08 if night else .55
	env.glow_enabled = true
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new(); we.environment = env
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, 35, 0)
	sun.light_energy = .03 if night else 1.25
	sun.shadow_enabled = true
	root.add_child(sun)
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new(); plane.size = Vector2(80, 80)
	var floor_material := StandardMaterial3D.new(); floor_material.albedo_color = Color(.36, .4, .28)
	plane.material = floor_material
	floor_mesh.mesh = plane
	root.add_child(floor_mesh)
	RenderingServer.global_shader_parameter_set(&"train_night_glow", 1.8 if night else 0.0)
	if args.has("rain"):
		RenderingServer.global_shader_parameter_set(&"weather_ground_here", Vector4(.8, .5, .3, .9))
		RenderingServer.global_shader_parameter_set(&"weather_ground_frame", Vector4(0, 0, 0, 1))
		RenderingServer.global_shader_parameter_set(&"weather_ground_far_frame", Vector4(0, 0, 0, 1))
	LineLife.prepare(root)
	holder.root = Node3D.new()
	root.add_child(holder.root)
	var placed := []
	var which: String = args.get("set", "people")
	var L := LineLife
	match which:
		"people":
			var row := [["man_mundu", L.STAND, 0.0, []], ["woman_sari", L.WAVE, 0.0, []], ["school_boy", L.WAVE, 0.0, []], ["woman_churidar", L.FIELD, 0.0, []], ["man_mundu", L.FIELD, 0.0, []],
				["woman_sari", L.SWEEP, 0.0, ["broom"]], ["woman_churidar", L.WASH, 0.0, []], ["woman_sari", L.LOAD, 0.0, ["basket"]], ["man_mundu", L.LOAD, 0.0, ["sack"]], ["school_boy", L.PLAY, 0.0, []],
				["man_trousers", L.CAST, 0.0, ["rod"]], ["elder_mundu", L.STAND, L.RAIN, ["umbrella"]], ["woman_sari", L.LOAD, 0.0, ["pot"]], ["man_mundu", L.LOAD, 0.0, ["bundle"]]]
			if args.has("only"):
				var kept := []
				for index in str(args.only).split(","): kept.append(row[int(index)])
				row = kept
			for i in row.size():
				_person(placed, i, row[i][0], (i - row.size() * .5 + .5) * 1.25, 0, row[i][1], row[i][2], row[i][3], 0.0, .8 if row[i][0] == "school_boy" else 1.0)
		"gang":
			var figures := L.TRACKMEN
			for i in 6: _person(placed, i, figures[i % figures.size()], (i - 3.5) * 1.5, 0, L.GANG if i < 5 else L.STAND, L.HIVIS, ["bar"] if i < 5 else [])
			_person(placed, 7, "man_trousers", 4.0, 0, L.LOOKOUT, L.HIVIS, ["flag"])
			_person(placed, 8, "man_mundu", 5.5, 0, L.STAND, L.HIVIS + L.NIGHT + L.RAIN, ["hammer", "lamp", "umbrella"])
		"walk":
			_person(placed, 0, "man_trousers", 0, 0, L.STAND, L.HIVIS + L.NIGHT + L.RAIN, ["hammer", "lamp", "umbrella"], 10.0, 1.0, Vector3(1, 0, 0))
			_person(placed, 1, "woman_sari", 0, 1.2, L.LOAD, 0.0, ["basket"], 10.0, 1.0, Vector3(-1, 0, 0))
			_person(placed, 2, "man_mundu", 0, 2.4, L.LOAD, 0.0, ["sack"], 10.0, 1.0, Vector3(1, 0, 0))
			_person(placed, 3, "school_boy", 0, 3.4, L.STAND, 0.0, [], 10.0, .8, Vector3(-1, 0, 0))
			_person(placed, 7, "elder_mundu", 0, -1.4, L.STAND, L.ALOOF, ["stick"], 10.0, 1.0, Vector3(1, 0, 0))
			var walker: Dictionary = placed[-1]
			for i in 2:
				placed.append({what = "led", group = 7, animal = "ll_cow", figure = "", at = Vector3(2.4 + 2.5 * i, 0, -1.4 - .25 * i), yaw = walker.yaw, scale = .95,
					custom = Color(walker.custom.r, 10.0, 1.0 + .3 * i, 1.0 + L.LED), props = [], path = 10.0, far = 300.0})
			_person(placed, 5, "school_boy", 0, 6.0, L.STAND, L.SCHOOL + L.ALOOF, [], 10.0, .86, Vector3(1, 0, 0))
			_person(placed, 6, "woman_churidar", 0, 6.8, L.STAND, L.SCHOOL + L.ALOOF, [], 10.0, .78, Vector3(1, 0, 0))
			_person(placed, 4, "seated:man_mundu", 0, 4.6, L.STAND, L.RIDES + L.ALOOF, [], 14.0, 1.0, Vector3(1, 0, 0))
			var rider: Dictionary = placed[-1]
			rider.at = Vector3(-.24, .5, 4.6)   # (the saddle is behind the bicycle's middle)
			placed.append({what = "thing", group = 4, animal = L.RIDDEN, figure = "", at = Vector3(0, 0, 4.6), yaw = rider.yaw, scale = 1.0, custom = rider.custom, props = [], path = 14.0, far = 300.0})
	if which == "yard":
		placed.append({what = "thing", group = 0, animal = "ll_bench", figure = "", at = Vector3(-2, 0, 0), yaw = 0.0, scale = 1.0, custom = Color(0, 0, 0, 1), props = [], path = 0.0, far = 300.0})
		_person(placed, 0, "seated:man_mundu", -2.32, 0, L.STAND)
		_person(placed, 0, "seated:woman_sari", -1.68, 0, L.WAVE)
		_person(placed, 1, "man_trousers", .3, 0, L.STAND, L.RAIN, ["umbrella"])
		placed.append({what = "thing", group = 1, animal = "ll_bicycle", figure = "", at = Vector3(1.1, 0, 0), yaw = PI * .5, scale = 1.0, custom = Color(0, 0, 0, 1), props = [], path = 0.0, far = 300.0})
		_person(placed, 2, "man_mundu", 3.0, 0, L.CAST, L.ALOOF, ["rod"], 0.0, 1.0, Vector3(1, 0, .3))
		_person(placed, 3, "elder_mundu", -4.0, 0, L.STAND, 0.0, ["stick"])
		for i in 4:
			placed.append({what = "gallery", group = 4, animal = "ll_hen", figure = "", at = Vector3(-4.5 + i * .5, 0, 1.2 + .3 * (i % 2)), yaw = i * 1.7, scale = 1.25 if i == 0 else 1.0,
				custom = Color(LineLife.h01(i * 7, 3, 5), 0.0, 2.0, 1.0), props = [], path = 0.0, far = 300.0})
	if which == "animals":
		var row := [["ll_cow", L.GRAZE, 1.0], ["ll_cow", L.GRAZE, .6], ["ll_buffalo", L.GRAZE, 1.0], ["ll_goat", L.GRAZE, 1.0], ["ll_goat", L.ALERT, .7], ["ll_dog", L.ALERT, 1.0], ["ll_hen", L.PECK, 1.0], ["ll_hen", L.PECK, 1.25], ["ll_cow", L.ALERT, 1.0]]
		var x := -6.0
		for i in row.size():
			var facing := Vector3(1, 0, .35).normalized()
			placed.append({what = "gallery", group = i, animal = row[i][0], figure = "", at = Vector3(x, 0, 0), yaw = atan2(-facing.x, -facing.z), scale = row[i][2],
				custom = Color(LineLife.h01(i * 7, 3, 5), 0.0, float(row[i][1]), 1.0), props = [], path = 0.0, far = 300.0})
			x += 2.3 if str(row[i][0]) in ["ll_cow", "ll_buffalo"] else 1.1
		placed.append({what = "thing", group = 20, animal = "ll_bicycle", figure = "", at = Vector3(x + .5, 0, 0), yaw = 1.2, scale = 1.0, custom = Color(0, 0, 0, 1), props = [], path = 0.0, far = 300.0})
		placed.append({what = "thing", group = 21, animal = "ll_bench", figure = "", at = Vector3(x + 2.2, 0, 0), yaw = .2, scale = 1.0, custom = Color(0, 0, 0, 1), props = [], path = 0.0, far = 300.0})
		placed.append({what = "thing", group = 22, animal = "ll_stake", figure = "", at = Vector3(x + 3.4, 0, 0), yaw = .2, scale = 1.0, custom = Color(0, 0, 0, 1), props = [], path = 0.0, far = 300.0})
		placed.append({what = "gallery", group = 23, animal = "ll_dog", figure = "", at = Vector3(0, 0, 2.5), yaw = PI * .5, scale = 1.0, custom = Color(.37, 8.0, 1.0, 1.0), props = [], path = 8.0, far = 300.0})
		placed.append({what = "gallery", group = 24, animal = "ll_cow", figure = "", at = Vector3(0, 0, 4.0), yaw = -PI * .5, scale = 1.0, custom = Color(.71, 8.0, 1.0, 1.0), props = [], path = 8.0, far = 300.0})
	var nodes: int = LineLife._build_nodes(holder, placed)
	var eye_mode: String = args.get("eye", "near")
	var dist := float(args.get("dist", "7"))
	cam = Camera3D.new()
	cam.fov = 38
	root.add_child(cam)
	var yaw := deg_to_rad(float(args.get("yaw", "0")))
	cam.position = Vector3(sin(yaw) * dist, float(args.get("height", "1.5")), cos(yaw) * dist + (1.5 if which == "walk" else 0.0))
	cam.look_at(Vector3(0, .95, 0))
	cam.current = true
	var eye := cam.position
	if eye_mode == "mid": eye = Vector3(0, 1.5, 200)
	for node in root.get_children():
		if node is LineLife.Manager:
			node.fixed_eye = Vector4(eye.x, eye.y, eye.z, 0.0 if eye_mode == "far" else 1.0)
			node.fixed_hour = float(args.get("hour", "12"))
	var out: String = args.get("out", "res://.local/life/linelife/gallery")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	var prefix: String = args.get("name", "g")
	for i in 20: await process_frame
	var shots := int(args.get("shots", "6"))
	var dt := float(args.get("dt", ".35"))
	for shot in shots:
		await create_timer(dt).timeout
		await RenderingServer.frame_post_draw
		var path := "%s/%s-%s-%s-%02d.png" % [out, prefix, which, eye_mode, shot]
		root.get_viewport().get_texture().get_image().save_png(path)
		print("GALLERY ", ProjectSettings.globalize_path(path), " nodes ", nodes)
	quit()
