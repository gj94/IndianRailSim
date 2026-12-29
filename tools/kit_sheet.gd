extends SceneTree
## One picture of the whole platform kit, each model in even light with a man of 1.70 m beside it, under the game's own
## shader and materials (docs/station-life.md). Windowed:
##   <godot> --path . --resolution 480x400 --script res://tools/kit_sheet.gd -- --out=<file.png> [--lod=1] [--only=a,b] [--tamil] [--look=2] [--columns=8]
const Kit := preload("res://game/station_life_kit.gd")
const Figures := preload("res://game/passenger_figures.gd")
const TILE := Vector2i(480, 400)

func _initialize() -> void:
	var args := {}
	for a: String in OS.get_cmdline_user_args():
		var p := a.trim_prefix("--").split("=", true, 1); args[p[0]] = p[1] if p.size() > 1 else "1"
	Kit.prepare()
	var pack: Resource = Kit._models()
	var kinds: Array = pack.get_meta("meshes").keys(); kinds.sort()
	if args.has("only"): kinds = Array(str(args.only).split(","))
	var view := SubViewport.new(); view.size = TILE; view.render_target_update_mode = SubViewport.UPDATE_ALWAYS; view.msaa_3d = Viewport.MSAA_4X; view.own_world_3d = true
	root.add_child(view)
	var env := WorldEnvironment.new(); env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR; env.environment.background_color = Color(.72, .74, .76)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; env.environment.ambient_light_color = Color(.86, .90, 1.0); env.environment.ambient_light_energy = .62
	env.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	view.add_child(env)
	var sun := DirectionalLight3D.new(); sun.light_energy = .95; sun.shadow_enabled = true; sun.directional_shadow_max_distance = 30; sun.rotation_degrees = Vector3(-50, 150, 0); view.add_child(sun)
	var floor_node := MeshInstance3D.new(); var plane := PlaneMesh.new(); plane.size = Vector2(40, 40); floor_node.mesh = plane
	var grey := StandardMaterial3D.new(); grey.albedo_color = Color(.56, .55, .53); grey.roughness = .95; floor_node.material_override = grey; view.add_child(floor_node)
	var cam := Camera3D.new(); cam.fov = 32; view.add_child(cam); cam.current = true
	var person := MultiMeshInstance3D.new()
	var man: Dictionary = Figures.figure("pax_man_trousers")
	person.multimesh = MultiMesh.new(); person.multimesh.transform_format = MultiMesh.TRANSFORM_3D; person.multimesh.use_custom_data = true
	person.multimesh.mesh = man.meshes[0]; person.multimesh.instance_count = 1
	person.multimesh.set_instance_transform(0, man.pose); person.multimesh.set_instance_custom_data(0, Figures.custom(.42, .5, 0.0, 0.0))
	person.material_override = man.material; view.add_child(person)
	var label := Label.new(); label.position = Vector2(8, 4); label.add_theme_font_size_override("font_size", 20); label.add_theme_color_override("font_color", Color(.1, .1, .1)); view.add_child(label)
	var thing := MeshInstance3D.new(); view.add_child(thing)
	var columns := int(args.get("columns", "8")); var rows := ceili(float(kinds.size()) / columns)
	var sheet := Image.create(TILE.x * columns, TILE.y * rows, false, Image.FORMAT_RGB8)
	for i in 4: await process_frame
	for i in kinds.size():
		var kind: String = kinds[i]
		var lod := int(args.get("lod", "0"))
		thing.mesh = pack.get_meta("meshes")[kind][lod]
		thing.material_override = Kit._materials[1 if args.has("tamil") else 0][0][int(args.get("look", str(i % 4)))]
		var box: AABB = pack.get_meta("box")[kind]
		var hung := kind in ["flex_hang", "tube_light", "tv_pair", "nameplate"]
		thing.position = Vector3(0, 2.7 - box.position.y - box.size.y * .5 if hung else 0.0, 0)
		var side: float = box.end.x + .45     # (seen from -z, +x lies to the left)
		person.transform = Transform3D(Basis(Vector3.UP, PI * .9), Vector3(side, 0, -.1))
		var wide: float = side + .3 - box.position.x; var high: float = maxf(1.8, thing.position.y + box.end.y)
		var mid := Vector3((side + .3 + box.position.x) * .5, high * .5, 0)
		var away: float = maxf(high * 1.12, wide * .92) / (2.0 * tan(deg_to_rad(16.0))) + box.size.z * .5
		cam.position = mid + Vector3(-.42, .30, -1).normalized() * away; cam.look_at(mid)
		label.text = kind.replace("_", " ") + "   %d" % (thing.mesh.surface_get_array_index_len(0) / 3)
		for k in 4: await process_frame
		var shot := view.get_texture().get_image(); shot.convert(Image.FORMAT_RGB8)
		sheet.blit_rect(shot, Rect2i(Vector2i.ZERO, TILE), Vector2i(i % columns, i / columns) * TILE)
	print("KIT_SHEET ", sheet.save_png(args.get("out", "user://kit_sheet.png")), " ", kinds.size())
	quit()
