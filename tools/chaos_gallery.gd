extends SceneTree
## The people of game/chaos/kit.gd at work on a bare floor, to judge their poses and movement without
## building the railway (a few seconds, windowed):
##
##   <godot> --path . --resolution 1600x900 --script res://tools/chaos_gallery.gd -- [options]
##     --set=gang|others|<pose>,<pose>   which people (default gang); see kit.gd POSES
##     --shots=<n> --dt=<s>       pictures, that far apart (default 6, .35)
##     --clear=<s>                a train comes after so long: they stand clear; back <s> later
##     --shows=red|green          what the flagmen show
##     --night --rain --yaw=<deg> --dist=<m> --height=<m> --fov=<deg>
##     --out=<folder> --name=<prefix>
const LineLife := preload("res://game/line_life.gd")
const SETS := {gang = ["bar", "bar", "bar", "shovel", "beater", "beater", "tamper", "spanner", "squat", "supervise"], others = ["flagman", "ladder", "saw", "stones", "staff", "drive", "stand", "pan", "crank"]}
var args := {}

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var parts := a.trim_prefix("--").split("=", true, 1)
		args[parts[0]] = parts[1] if parts.size() > 1 else "1"
	_run.call_deferred()

func _run() -> void:
	var night := args.has("night")
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(.02, .025, .04) if night else Color(.62, .74, .86)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(.3, .34, .42) if night else Color(.75, .8, .86)
	env.ambient_light_energy = .1 if night else .55
	env.glow_enabled = true; env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new(); we.environment = env; root.add_child(we)
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-48, 35, 0); sun.light_energy = .03 if night else 1.25; sun.shadow_enabled = true
	root.add_child(sun)
	var ground := MeshInstance3D.new(); var plane := PlaneMesh.new(); plane.size = Vector2(80, 80)
	var soil := StandardMaterial3D.new(); soil.albedo_color = Color(.36, .33, .28); plane.material = soil; ground.mesh = plane; root.add_child(ground)
	LineLife.prepare(root)
	await process_frame
	RenderingServer.global_shader_parameter_set(&"train_night_glow", 1.8 if night else 0.0)
	if args.has("rain"):
		RenderingServer.global_shader_parameter_set(&"weather_ground_here", Vector4(.8, .5, .3, .9))
		RenderingServer.global_shader_parameter_set(&"weather_ground_frame", Vector4(0, 0, 0, 1))
		RenderingServer.global_shader_parameter_set(&"weather_ground_far_frame", Vector4(0, 0, 0, 1))
	var began := Time.get_ticks_msec()
	var kit = load("res://game/chaos/kit.gd").new(null)
	var stage := Node3D.new(); root.add_child(stage)
	var poses: Array = SETS.get(args.get("set", "gang"), Array(str(args.get("set", "gang")).split(",")))
	var men := []
	var spread := float(args.get("spread", "1.7"))
	for i in poses.size():
		# (They face the camera, turned a little.)
		var at := Transform3D(Basis(Vector3.UP, PI + .7), Vector3((i - (poses.size() - 1) * .5) * spread, 0, 0))
		var aside := Transform3D(Basis(Vector3.UP, PI), at.origin + Vector3(0, 0, -3.5))
		men.append(kit.man(stage, {pose = poses[i], at = at, seed = fposmod(.137 + i * .2718, 1.0), aside = aside, work = kit.WORK.get(poses[i], Vector4.ZERO)}))
		if args.has("shows"): men[-1].show_flag(args.shows, true)
	print("CHAOSGALLERY %d men in %d ms" % [men.size(), Time.get_ticks_msec() - began])
	var cam := Camera3D.new(); cam.fov = float(args.get("fov", "38")); root.add_child(cam)
	var dist := float(args.get("dist", "15")); var yaw := deg_to_rad(float(args.get("yaw", "0")))
	cam.position = Vector3(sin(yaw) * dist, float(args.get("height", "1.6")), cos(yaw) * dist); cam.look_at(Vector3(0, .85, 0)); cam.make_current()
	if night:
		var lamp := SpotLight3D.new(); lamp.spot_range = 60; lamp.light_energy = 6; lamp.spot_angle = 40; cam.add_child(lamp)
	var out: String = args.get("out", "res://.local/chaos/gallery")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	var start := Time.get_ticks_msec() + 1500
	var clear_at := float(args.get("clear", "-1")); var told := 0
	for i in int(args.get("shots", "6")):
		var due := start + int(i * float(args.get("dt", ".35")) * 1000.0)
		while Time.get_ticks_msec() < due:
			var gone := (Time.get_ticks_msec() - start) * .001
			if clear_at >= 0.0 and told == 0 and gone > .2: told = 1; for m in men: m.stand_clear(true)
			if clear_at >= 0.0 and told == 1 and gone > clear_at: told = 2; for m in men: m.stand_clear(false)
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/%s-%02d.png" % [out, args.get("name", args.get("set", "gang")), i])
	quit()
