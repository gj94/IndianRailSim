extends SceneTree
## Makes assets/weather/spray_noise.res, the tileable noise of the train spray (ours, computed here):
## r broad billows, g finer billows, b sparse flecks (drops). Headless:
##   <godot> --headless --path . --script res://tools/make_spray_noise.gd
const N := 256
func _initialize() -> void:
	var channels := []
	for spec: Array in [[.012, 4, 11], [.034, 4, 23], [.16, 1, 37]]:
		var f := FastNoiseLite.new()
		f.seed = spec[2]; f.frequency = spec[0]; f.fractal_octaves = spec[1]
		f.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		f.fractal_type = FastNoiseLite.FRACTAL_FBM if spec[1] > 1 else FastNoiseLite.FRACTAL_NONE
		channels.append(f.get_seamless_image(N, N, false, false, .25, true))
	var out := Image.create_empty(N, N, false, Image.FORMAT_RGB8)
	for y in N:
		for x in N:
			var fleck: float = channels[2].get_pixel(x, y).r
			out.set_pixel(x, y, Color(channels[0].get_pixel(x, y).r, channels[1].get_pixel(x, y).r, smoothstep(.74, .92, fleck)))
	out.generate_mipmaps()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://assets/weather"))
	print("NOISE ", ResourceSaver.save(ImageTexture.create_from_image(out), "res://assets/weather/spray_noise.res", ResourceSaver.FLAG_COMPRESS))
	quit()
