extends SceneTree
## poses.bin (tools/blender/people/poses.py) -> assets/models/passengers/poses.res, which the game reads.
## <godot> --headless --path . --script res://tools/bake_passenger_poses.gd [-- --from=<folder>]
func _initialize() -> void:
	var from := "res://tools/blender/people"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--from="): from = arg.trim_prefix("--from=")
	var info: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(from + "/poses.json"))
	var image := Image.create_from_data(info.bones.size() * 2, int(info.rows), false, Image.FORMAT_RGBAF, FileAccess.get_file_as_bytes(from + "/poses.bin"))
	image.convert(Image.FORMAT_RGBAH)      # (half a millimetre at the legs, a quarter on the chest: enough, and half the size)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://assets/models/passengers"))
	print("poses: ", image.get_size(), " ", error_string(ResourceSaver.save(image, "res://assets/models/passengers/poses.res", ResourceSaver.FLAG_COMPRESS)))
	var out := FileAccess.open("res://assets/models/passengers/poses.json", FileAccess.WRITE); out.store_string(FileAccess.get_file_as_string(from + "/poses.json")); out.close()
	quit()
