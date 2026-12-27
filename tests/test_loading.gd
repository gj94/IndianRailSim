extends RefCounted
## Loading-time changes (R78): identical shader texts share one compiled shader,
## passenger coaches get the cut-out shader directly, a detailed model's material
## files are named for background loading, and terrain tiles are started first
## behind the loading screen.
const Shared := preload("res://game/shared_shaders.gd")
const Portals := preload("res://game/passenger_portals.gd")
const Queue := preload("res://game/train_build_queue.gd")
const World := preload("res://game/geographic_world.gd")

const SOURCE := "shader_type spatial;\nuniform float tone=1.0;\nvoid vertex() {\n}\nvoid fragment() {\n ALBEDO=vec3(tone);\n}\n"

func _shader(code: String) -> Shader:
	var shader := Shader.new()
	shader.code = code
	return shader

func test_identical_shader_texts_share_one_shader():
	var first := _shader(SOURCE + "// loading test a\n")
	var copy := _shader(SOURCE + "// loading test a\n")
	var other := _shader(SOURCE + "// loading test b\n")
	if Shared.canonical(first) != first: return "The first shader with a text must be the shared one"
	if Shared.canonical(copy) != first: return "A second shader with the same text must resolve to the first"
	if Shared.canonical(other) != other: return "A different text must keep its own shader"
	return Shared.canonical(null) == null

func test_coach_shader_files_are_mostly_duplicates():
	# The reason for sharing: every coach type and station ships its own copy.
	var texts := {}
	var files := 0
	var folder := "res://assets/models/ported/"
	for entry in DirAccess.get_directories_at(folder):
		if not entry.ends_with("_detail"): continue
		for file in DirAccess.get_files_at(folder + entry + "/shaders"):
			if not file.ends_with(".gdshader"): continue
			files += 1
			texts[FileAccess.get_file_as_string(folder + entry + "/shaders/" + file)] = true
	if files < 100: return "Expected the detailed models' shader files, found %d" % files
	if texts.size() * 3 > files: return "%d files hold %d distinct texts: sharing would no longer pay" % [files, texts.size()]
	return true

func test_the_passenger_cut_out_shader_is_made_once_per_source():
	var source := _shader(SOURCE + "// loading test portal\n")
	var variant: Shader = Portals.variant(source)
	if variant == source: return "A plain shader must get a cut-out variant"
	if "passage_count" not in variant.code or "passenger_openings" not in variant.code: return "The variant lacks the door and gangway cut-outs"
	if Portals.variant(source) != variant: return "The same source must give the same variant"
	if Portals.variant(variant) != variant: return "A variant must not be given cut-outs twice"
	return true

func test_a_detailed_model_names_its_material_files():
	var paths: Array = Queue.detail_paths("lhb_gs")
	if "res://assets/models/ported/lhb_gs_detail/shadows.glb" not in paths: return "The shadow meshes are not listed"
	if not paths.any(func(path): return str(path).ends_with(".gdshader")): return "No shader file is listed"
	for path: String in paths:
		if not ResourceLoader.exists(path): return "Listed file does not exist: " + path
	if not Queue.detail_paths("wap7").any(func(path): return "/textures/" in str(path)): return "The WAP-7's textures are not listed"
	# A model without detailed materials names its far form only (docs/other-trains.md).
	if Queue.detail_paths("ir_wap4") != preload("res://game/far_train.gd").paths("ir_wap4"): return "The WAP-4 names other files than its far form"
	return true

func test_terrain_tiles_are_started_first_behind_the_loading_screen():
	var view = World.new()
	var jobs := [
		{id="track:a", kind="track", priority=10.0},
		{id="ohe:a", kind="ohe", priority=11.0},
		{id="tile:near", kind="tile", priority=20.0},
		{id="tile:ahead", kind="tile", priority=5000000.0}, # look-ahead: not part of the loading screen
	]
	view.queue = jobs.duplicate()
	view.loading = true
	var first: Dictionary = view._next_job()
	view.loading = false
	var second: Dictionary = view._next_job()
	view.loading = true
	var third: Dictionary = view._next_job()
	var last: Dictionary = view._next_job()
	if first.id != "tile:near": return "Behind the loading screen the nearest required tile goes first, not " + str(first.id)
	if second.id != "track:a": return "In play the queue order must be kept, got " + str(second.id)
	if third.id != "ohe:a": return "A look-ahead tile must not jump the queue, got " + str(third.id)
	return last.id == "tile:ahead"
