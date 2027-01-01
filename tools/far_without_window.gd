extends "res://tools/bake_far_trains.gd"
## The far forms of the Vande Bharat Sleeper without a window. The skin, the layout and the files are
## tools/bake_far_trains.gd's own; only its drawings come from Blender instead of the graphics card:
##
##   <godot console> --headless --path . --script res://tools/far_without_window.gd -- --only=vbs_dtc_3a,... --list=<folder>
##   blender -b --factory-startup --python tools/blender/vb_sleeper/far_pictures.py -- <folder of VBS_*_port.blend> <folder> <key> ...
##   <godot console> --headless --path . --script res://tools/far_without_window.gd -- --only=vbs_dtc_3a,... --from=<folder>
##   <godot console> --headless --path . --import
##
## The first pass writes <key>.json: where each side is drawn from, what is seen, which glass is lit
## at night. Its own results are blank and are overwritten by the second. In the windowed bake the
## light wear of service is in the colours; here it is not (these trains are kept nearly clean).
var _folder := ""
var _listing := false
var _key := ""
var _charts := {}
var _glows := {}
var _shown := {}

func _bake_all() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--list="): _folder = arg.trim_prefix("--list="); _listing = true
		if arg.begins_with("--from="): _folder = arg.trim_prefix("--from=")
	assert(_folder != "", "--list=<folder> or --from=<folder>")
	await super()

func _bake(key: String, spec: Dictionary) -> void:
	_key = key; _charts = {}; _glows = {}; _shown = {}
	await super(key, spec)
	if not _listing: return
	var out := FileAccess.open(_folder.path_join(key + ".json"), FileAccess.WRITE)
	out.store_string(JSON.stringify({charts = _charts.values(), glows = _glows, shown = _shown.keys()}, "\t")); out.close()

func _data_material(source: Material, key: String, spec: Dictionary) -> ShaderMaterial:
	var made := super(source, key, spec)
	if source != null: _glows[source.resource_name.trim_prefix(key + "_")] = made.get_shader_parameter("far_glass")
	return made

func _draw(chart: Dictionary, scale: float) -> Image:
	var rect: Rect2i = chart.rect
	var at: Transform3D = chart.at
	if _listing:
		var v := func(p: Vector3) -> Array: return [p.x, p.y, p.z]
		_charts[rect.position] = {x = rect.position.x, y = rect.position.y, w = rect.size.x, h = rect.size.y, scale = scale,
			right = v.call(at.basis.x), up = v.call(at.basis.y), back = v.call(at.basis.z), at = v.call(at.origin)}
		for mesh: MeshInstance3D in _view.find_children("*", "MeshInstance3D", true, false):
			if mesh.visible: _shown[str(mesh.name).trim_prefix("Visual_")] = true
		return Image.create(rect.size.x, rect.size.y, false, Image.FORMAT_RGBAF)
	var k: int = _materials[0].get_shader_parameter("far_data")
	var raw := FileAccess.get_file_as_bytes(_folder.path_join("%s_%d_%d_%d.raw" % [_key, k, rect.position.x, rect.position.y]))
	assert(raw.size() == rect.size.x * rect.size.y * 16, "no drawing for " + _key)
	return Image.create_from_data(rect.size.x, rect.size.y, false, Image.FORMAT_RGBAF, raw)
