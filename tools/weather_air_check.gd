extends SceneTree
## Compiles shaders before they are swapped in (docs/weather.md "The air over the land"): each
## spatial shader drawn on a box, each sky shader as the sky, a few frames. Look for
## "SHADER ERROR" / "ERROR" in the output; prints AIRCHECK done at the end. Windowed (shaders
## compile only with a renderer):
##   <godot> --path . --resolution 640x360 --script res://tools/weather_air_check.gd -- --spatial=res://a.gdshader --sky=res://b.gdshader
## Paths may point into .local/ (a working copy).

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var spatial := ""
	var sky := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--spatial="): spatial = a.trim_prefix("--spatial=")
		if a.begins_with("--sky="): sky = a.trim_prefix("--sky=")
	var stage := Node3D.new(); root.add_child(stage)
	var cam := Camera3D.new(); stage.add_child(cam); cam.position = Vector3(0, 2, 6); cam.make_current()
	var light := DirectionalLight3D.new(); light.rotation_degrees = Vector3(-50, 30, 0); stage.add_child(light)
	var x := -1.5
	var cells := Image.create(13, 5, false, Image.FORMAT_RGBAF)
	cells.set_pixel(0, 0, Color(800.0, 2000.0, 3000.0, 2000.0))
	cells.set_pixel(0, 1, Color(1.0, .8, 12000.0, 1.0))
	cells.set_pixel(0, 2, Color(3.0, 500.0, 0.0, 1200.0))
	cells.set_pixel(0, 3, Color(.3, 800.0, 2000.0, 1.3))
	cells.set_pixel(0, 4, Color(.9, 0.0, 0.0, 0.0))
	var tex := ImageTexture.create_from_image(cells)
	for path: String in spatial.split(",", false):
		var shader: Shader = load(path)
		if shader == null:
			print("AIRCHECK missing ", path); continue
		var m := ShaderMaterial.new(); m.shader = shader
		m.set_shader_parameter("storm_cells", tex); m.set_shader_parameter("cell_count", 1)
		var mesh := MeshInstance3D.new(); mesh.mesh = BoxMesh.new(); mesh.material_override = m
		mesh.extra_cull_margin = 16384.0
		mesh.position = Vector3(x, 0, 0); x += .5
		stage.add_child(mesh)
		print("AIRCHECK spatial ", path)
	if sky != "":
		var env := Environment.new(); env.background_mode = Environment.BG_SKY
		env.sky = Sky.new()
		var sm := ShaderMaterial.new(); sm.shader = load(sky)
		sm.set_shader_parameter("storm_cells", tex); sm.set_shader_parameter("cell_count", 1)
		env.sky.sky_material = sm
		var we := WorldEnvironment.new(); we.environment = env; stage.add_child(we)
		print("AIRCHECK sky ", sky)
	for i in 12: await process_frame
	await RenderingServer.frame_post_draw
	print("AIRCHECK done")
	quit()
