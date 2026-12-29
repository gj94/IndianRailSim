extends SceneTree
## Compiles every surface shader of the game and the trains, wet and dry, and prints WETSHADER lines.
## Windowed (shaders compile only with a renderer):
##   <godot> --path . --resolution 640x360 --script res://tools/check_wet_shaders.gd
## Look for "SHADER ERROR" in the output; a clean run ends with WETSHADER done.
const SHADERS := [
	"res://game/shaders/geographic_ground.gdshader",
	"res://game/shaders/geographic_ground_regional.gdshader",
	"res://game/shaders/ground.gdshader",
	"res://game/shaders/scenery_road.gdshader",
	"res://game/shaders/station_surface.gdshader",
	"res://game/shaders/station_boundary.gdshader",
	"res://game/shaders/station_furniture.gdshader",
	"res://game/shaders/kerala_station_building.gdshader",
	"res://game/shaders/track_ballast.gdshader",
	"res://game/shaders/track_concrete.gdshader",
	"res://game/shaders/track_rail.gdshader",
	"res://game/shaders/track_shoulder.gdshader",
	"res://game/shaders/fleet_surface.gdshader",
	"res://game/shaders/road_vehicle.gdshader",
	"res://game/shaders/weather_drip.gdshader",
	"res://game/shaders/geographic_water.gdshader",
	"res://game/shaders/water_mat.gdshader",
	"res://game/shaders/water_leaf.gdshader",
	"res://game/shaders/paddy_water.gdshader",
	"res://game/shaders/kerala_paddy.gdshader",
	"res://game/shaders/windshield_film.gdshader",
	"res://game/shaders/glass_water.gdshader",
	"res://game/shaders/weather_beam.gdshader",
	"res://game/signal_lens.gdshader",
	"res://game/signal_lens_halo.gdshader",
]

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var stage := Node3D.new(); root.add_child(stage)
	var cam := Camera3D.new(); stage.add_child(cam); cam.position = Vector3(0, 2, 6); cam.make_current()
	var light := OmniLight3D.new(); light.position = Vector3(0, 4, 2); light.omni_range = 20; stage.add_child(light)
	var shaders: Array = SHADERS.duplicate()
	# Every surface shader of the game: the headless tests do not compile any (28 December 2026: a name
	# that clashed turned every leaf white, and all tests passed).
	for folder in ["res://game/shaders", "res://game", "res://game/cab"]:
		for file in DirAccess.get_files_at(folder):
			var path: String = folder + "/" + file
			if file.ends_with(".gdshader") and not shaders.has(path) and "shader_type spatial" in FileAccess.get_file_as_string(path):
				shaders.append(path)
	# Every train shader includes train_occlusion.gdshaderinc (and so the wet hook): one of each text.
	var seen := {}
	for folder in DirAccess.get_directories_at("res://assets/models/ported"):
		var dir := "res://assets/models/ported/%s/shaders" % folder
		if not DirAccess.dir_exists_absolute(dir): continue
		for file in DirAccess.get_files_at(dir):
			if not file.ends_with(".gdshader"): continue
			var text := FileAccess.get_file_as_string(dir + "/" + file)
			if not "train_occlusion" in text or seen.has(text): continue
			seen[text] = true; shaders.append(dir + "/" + file)
	var x := -10.0
	for path: String in shaders:
		var shader: Shader = load(path)
		var m := ShaderMaterial.new(); m.shader = shader
		var mesh := MeshInstance3D.new(); mesh.mesh = BoxMesh.new(); mesh.material_override = m
		mesh.position = Vector3(x, 0, 0); x += .2
		stage.add_child(mesh)
		print("WETSHADER ", path)
	for wet in [0.0, 1.0]:
		RenderingServer.global_shader_parameter_set("weather_wetness", wet)
		RenderingServer.global_shader_parameter_set("weather_water", Vector4(wet, wet, 1024.0, -2048.0))
		for i in 8: await process_frame
	print("WETSHADER done %d shaders" % shaders.size())
	quit()
