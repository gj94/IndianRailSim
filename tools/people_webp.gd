extends SceneTree
## Maps of the new passengers as real WebP: <name>_colour.png at quality 94 with its alpha, _normal and _orm without loss
## (also where alpha is 0). Blender saves PNG under the name .webp, and Godot then refuses the file.
##   <godot> --headless --path . --script res://tools/people_webp.gd -- <folder with the PNGs> <folder for the WebPs> [names, by comma]
func _initialize() -> void:
	var a := OS.get_cmdline_user_args(); var only := a[2].split(",") if a.size() > 2 else PackedStringArray()
	for file in DirAccess.get_files_at(a[0]):
		if not file.ends_with(".png"): continue
		var name := file.get_basename(); var piece := name.substr(0, name.rfind("_"))
		if not only.is_empty() and piece not in only: continue
		var picture := Image.load_from_file(a[0].path_join(file)); var out := a[1].path_join(name + ".webp"); var colour := name.ends_with("_colour")
		if not colour and picture.get_format() == Image.FORMAT_RGBA8 and not picture.detect_alpha(): picture.convert(Image.FORMAT_RGB8)
		# Under another name first: a run that is stopped leaves no half file in place.
		var part := out.get_basename() + ".part.webp"
		picture.save_webp(part, colour, .94)
		var back := Image.load_from_file(part)
		if back == null or back.get_size() != picture.get_size(): push_error("not whole: " + part); continue
		DirAccess.rename_absolute(part, out); var same := back.get_data() == picture.get_data()
		print("WEBP ", name, " ", FileAccess.get_file_as_bytes(out).size() / 1024, " KB", "" if colour else (" exact" if same else " NOT EXACT"))
	quit()
