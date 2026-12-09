extends SceneTree
## Compiles the given shaders (draws each on a box, dry and in a storm) and prints LANDSHADER
## lines; look for "SHADER ERROR" in the output. Windowed (shaders compile only with a renderer):
##   <godot> --path . --resolution 640x360 --script res://tools/land_shader_check.gd -- --shaders=res://a.gdshader,res://b.gdshader
## Paths may point into .local/ (a working copy checked before it is swapped in).

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var list := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shaders="): list = a.trim_prefix("--shaders=")
	var stage := Node3D.new(); root.add_child(stage)
	var cam := Camera3D.new(); stage.add_child(cam); cam.position = Vector3(0, 2, 6); cam.make_current()
	var light := DirectionalLight3D.new(); light.rotation_degrees = Vector3(-50, 30, 0); stage.add_child(light)
	var x := -1.5
	for path: String in list.split(",", false):
		var shader: Shader = load(path)
		if shader == null:
			print("LANDSHADER missing ", path); continue
		var m := ShaderMaterial.new(); m.shader = shader
		var mesh := MeshInstance3D.new(); mesh.mesh = BoxMesh.new(); mesh.material_override = m
		mesh.position = Vector3(x, 0, 0); x += .5
		stage.add_child(mesh)
		print("LANDSHADER ", path)
	for wet in [0.0, 1.0]:
		RenderingServer.global_shader_parameter_set("weather_wetness", wet)
		RenderingServer.global_shader_parameter_set("weather_water", Vector4(wet, wet, 1024.0, -2048.0))
		for i in 6: await process_frame
	print("LANDSHADER done")
	quit(0)
