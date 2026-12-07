extends SceneTree
## Draws brake sparks and a pantograph arc in an empty dark scene and saves the picture:
## a quick check that the shaders draw what game/brake_sparks.gd and game/pantograph_arcs.gd
## throw (docs/night-effects.md). Windowed (it renders):
##   <godot> --path . --resolution 1600x900 --script res://tools/check_night_effects_render.gd -- --out=<png> [--day] [--taa]
## --taa: the game's anti-aliasing (TAA, 2x MSAA, FXAA). --bright=<HDR> --exposure=<s>: try other sparks.
## --gpu: then measure what the effects cost the GPU at their worst (see _measure).
## An ICF coach's wheels 12 m in front of the camera, which runs beside it, on a train going
## left to right at 60 km/h, braking at full strength for a second; an arc 6 m up above it.
const Sparks := preload("res://game/brake_sparks.gd")
const Arcs := preload("res://game/pantograph_arcs.gd")

func _initialize() -> void:
	var out := "user://night_effects_check.png"
	var day := false
	var bright: float = Sparks.BRIGHTNESS
	var exposure := .04
	var gpu := false
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="): out = arg.trim_prefix("--out=")
		if arg == "--day": day = true
		if arg == "--gpu": gpu = true
		if arg.begins_with("--bright="): bright = float(arg.trim_prefix("--bright="))
		if arg.begins_with("--exposure="): exposure = float(arg.trim_prefix("--exposure="))
		if arg == "--taa": root.use_taa = true; root.msaa_3d = Viewport.MSAA_2X; root.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
	RenderingServer.global_shader_parameter_set("train_night_glow", 0.0 if day else 1.8)
	var stage := Node3D.new(); root.add_child(stage)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(.55, .65, .8) if day else Color(.01, .012, .02)
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.glow_enabled = true; env.glow_intensity = .4; env.glow_hdr_threshold = 2.6
	var world_env := WorldEnvironment.new(); world_env.environment = env; stage.add_child(world_env)
	var ground := MeshInstance3D.new(); var plane := PlaneMesh.new(); plane.size = Vector2(200, 200); ground.mesh = plane
	var grey := StandardMaterial3D.new(); grey.albedo_color = Color(.25, .25, .25); ground.material_override = grey
	stage.add_child(ground)
	if day:
		var sun := DirectionalLight3D.new(); sun.rotation = Vector3(-.9, .4, 0); sun.light_energy = 3.0; stage.add_child(sun)
	var cam := Camera3D.new(); cam.fov = 60; stage.add_child(cam)
	cam.look_at_from_position(Vector3(0, 1.6, 12), Vector3(0, 1.2, 0))
	cam.make_current()
	var sparks := Sparks.new(); stage.add_child(sparks)
	var arcs := Arcs.new(); arcs.sparks = sparks; stage.add_child(arcs)
	await process_frame
	if root.use_taa: sparks.material.set_shader_parameter("taa_gain", preload("res://game/train_effects.gd").TAA_GAIN)
	var rng := RandomNumberGenerator.new(); rng.seed = 3
	var speed := 60.0 / 3.6
	var travel := Vector3(1, 0, 0)
	var thrown := 0
	# One ICF coach at full braking, at the game's own rate: eight wheels (four each side, the
	# far side behind the near one), each throwing BURST_RATE bursts a second.
	var axles := [-8.84, -5.94, 5.94, 8.84]
	for frame in 60:
		sparks.advance(1.0 / 60.0); arcs.advance(1.0 / 60.0)
		var centre := Vector3(-6.0 + speed * frame / 60.0, .4575, 0.0)
		# The camera runs with the coach, 12 m off its side (as the chase camera does).
		cam.look_at_from_position(centre + Vector3(0, 1.2, 12), centre + Vector3(0, .3, 0))
		for z in axles:
			for side in [-1.0, 1.0]:
				if rng.randf() >= Sparks.BURST_RATE / 60.0: continue
				var ahead := rng.randf() < .6
				var block := centre + Vector3(z, 0, side * Sparks.TREAD_X) + travel * (.44 if ahead else -.44)
				sparks.throw(block, Sparks.launch(travel, Vector3.UP, Vector3(0, 0, side), speed, ahead), speed * .25, .48, .09, 1.0, .26,
					bright, .015, exposure)
				thrown += Sparks.SPARKS_PER_BURST
		if frame == 58: arcs.strike(centre + Vector3(-4, 5.6, 0), travel * speed, .9, Arcs.POINTS, cam.global_position, 1.0, 1.0, "CHECK", Vector3.ZERO)
		await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	image.save_png(out)
	var found: Dictionary = load("res://tools/night_effects_frames.gd").measure(image)
	print("NIGHTCHECK %s thrown %d, spark pixels %d (brightest %.2f), arc pixels %d (brightest %.2f), light %s energy %.2f" % [out, thrown, found.spark, found.spark_max, found.arc, found.arc_max, arcs.light.visible, arcs.light.light_energy])
	if gpu: await _measure(sparks, arcs, cam, rng, speed, travel)
	quit(0)

## --gpu: the worst case held on screen (every burst of the pool alive within 20 m of the
## camera, an arc striking every frame) against the same frames with the effects hidden.
## Vsync off; GPU and CPU render ms (median, p95) and draw calls of each, in turn, 4 times.
func _measure(sparks, arcs, cam: Camera3D, rng: RandomNumberGenerator, speed: float, travel: Vector3) -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var rid := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid, true)
	var results := {true: [[], [], []], false: [[], [], []]}
	for round in 8:
		var on := round % 2 == 0
		for frame in 90:
			sparks.advance(1.0 / 60.0); arcs.advance(1.0 / 60.0)
			if on:
				for b in 45:
					var block := cam.global_position + Vector3(rng.randf_range(-12, 12), -1.2, -rng.randf_range(6, 20))
					sparks.throw(block, Sparks.launch(travel, Vector3.UP, Vector3(0, 0, 1), speed, rng.randf() < .6), speed * .25, .48, .09, 1.0, .26, Sparks.BRIGHTNESS, .015, .05)
				arcs.strike(cam.global_position + Vector3(rng.randf_range(-8, 8), 3.0, -15.0), travel * speed, 1.0, Arcs.POINTS, cam.global_position, 1.0, 1.0, "GPU", Vector3.ZERO)
			sparks.node.visible = on; arcs.node.visible = on; arcs.light.visible = arcs.light.visible and on
			await RenderingServer.frame_post_draw
			if frame < 20: continue
			results[on][0].append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
			results[on][1].append(RenderingServer.viewport_get_measured_render_time_cpu(rid))
			results[on][2].append(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
	for on in [true, false]:
		var g: Array = results[on][0]; var c: Array = results[on][1]
		g.sort(); c.sort()
		print("NIGHTGPU %s %dx%d  gpu %.3f / p95 %.3f ms  cpu %.3f ms  draws %d  (sparks alive up to %d)" % ["ON " if on else "OFF", root.size.x, root.size.y,
			g[g.size() / 2], g[int(g.size() * .95)], c[c.size() / 2], int(results[on][2].max()), Sparks.POOL * Sparks.SPARKS_PER_BURST])
