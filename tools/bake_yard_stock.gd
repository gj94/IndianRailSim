extends SceneTree
## Bakes the textures of the stabled stock drawn in the yards (game/yard_stock.gd,
## docs/yard-scenery.md): each fleet model is rendered without light (its own
## materials, interiors hidden) from the side, from above and from both ends, with
## orthographic cameras, into one 1024 px atlas per model, and the layout is written
## to a catalogue. Windowed (it renders); about a minute.
##
##   <godot> --path . --resolution 1280x720 --script res://tools/bake_yard_stock.gd [-- --only=icf_gs,...]
##
## Atlas layout (pixels at `scale` px/m; L, H, W the model's length, height, width):
##   side, first half (z from the front to the middle) at (0, 0), L/2 x H
##   side, second half                                  at (0, H), L/2 x H
##   roof (from above)                                  at (0, 2H), L x W at half scale
##   front end and back end                             at (0, 2H + W/2), W x H at half scale
## The side is the +x side as seen from +x (screen right = -z); the roof has +z to the
## right and +x up; the front end is seen from -z, the back end from +z.
const PortedView := preload("res://game/ported_train_view.gd")
const OUT := "res://assets/textures/yard_stock/"
const SIZE := 1024
const SUPER := 2
## The stock the yards stand (game/yard_scenery.gd RAKES).
const MODELS := ["lhb_gs", "lhb_sl", "lhb_3a", "lhb_2a", "icf_gs", "icf_sl", "icf_2s", "ir_memu_dmc", "ir_wdm3d", "wap7", "wag9"]
## Window glass seen without light: dark, a little blue.
const GLASS := Color(.045, .058, .068)

var viewport: SubViewport
var camera: Camera3D
var holder: Node3D

func _initialize() -> void:call_deferred("run")

func run() -> void:
	var only: PackedStringArray = []
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):only=a.trim_prefix("--only=").split(",",false)
	var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/models/ported/manifest.json"))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var catalog_path := OUT + "catalog.json"
	var catalog: Dictionary = {}
	if FileAccess.file_exists(catalog_path):catalog=JSON.parse_string(FileAccess.get_file_as_string(catalog_path))
	viewport = SubViewport.new()
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.debug_draw = Viewport.DEBUG_DRAW_UNSHADED
	viewport.msaa_3d = Viewport.MSAA_4X
	root.add_child(viewport)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = GLASS
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var we := WorldEnvironment.new(); we.environment = env
	viewport.add_child(we)
	camera = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.keep_aspect = Camera3D.KEEP_HEIGHT
	camera.near = .05; camera.far = 200.0
	viewport.add_child(camera)
	camera.make_current()
	for name: String in MODELS:
		if not only.is_empty() and not name in only:continue
		var spec: Dictionary = manifest[name]
		var b: Array = spec.bounds
		var lo := Vector3(b[0][0], 0.0, b[0][2]); var hi := Vector3(b[1][0], b[1][1], b[1][2])
		var length := hi.z - lo.z; var height := hi.y; var width := hi.x - lo.x
		var scale: float = minf(2.0 * SIZE / length, SIZE / (2.5 * height + .5 * width))
		var model: Node3D = (load("res://assets/models/ported/%s.glb" % name) as PackedScene).instantiate()
		PortedView.apply_materials(model, name, spec)
		holder = Node3D.new(); holder.add_child(model)
		viewport.add_child(holder)
		surfaces = []
		for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
			if "INTERIOR" in str(mesh.name) or "DESK_REST" in str(mesh.name) or str(mesh.name).begins_with("Shadow_"):mesh.visible = false
			mesh.visibility_range_end = 0.0
			mesh.lod_bias = 100.0
			for i in mesh.mesh.get_surface_count():
				var material: Material = mesh.get_active_material(i)
				surfaces.append({mesh = mesh, index = i, own = material, glass = _glass(material)})
		var atlas := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
		atlas.fill(Color(GLASS.r, GLASS.g, GLASS.b, 0.0))
		var side_h := roundi(height * scale)
		var half_w := roundi(length * .5 * scale)
		var mid := (lo.z + hi.z) * .5
		# Side, +x, seen from +x: screen right is -z, so the first half on screen is the back half.
		var back_half := await _shot(Vector3(30, height * .5, (mid + hi.z) * .5), Vector3.LEFT, Vector3.UP, Vector2(length * .5, height), Vector2i(half_w, side_h))
		var front_half := await _shot(Vector3(30, height * .5, (lo.z + mid) * .5), Vector3.LEFT, Vector3.UP, Vector2(length * .5, height), Vector2i(half_w, side_h))
		atlas.blit_rect(back_half, Rect2i(Vector2i.ZERO, back_half.get_size()), Vector2i(0, 0))
		atlas.blit_rect(front_half, Rect2i(Vector2i.ZERO, front_half.get_size()), Vector2i(0, side_h))
		var roof_w := roundi(length * scale * .5); var roof_h := roundi(width * scale * .5)
		var roof := await _shot(Vector3(0, 30, mid), Vector3.DOWN, Vector3.RIGHT, Vector2(length, width), Vector2i(roof_w, roof_h))
		atlas.blit_rect(roof, Rect2i(Vector2i.ZERO, roof.get_size()), Vector2i(0, 2 * side_h))
		var end_w := roundi(width * scale * .5); var end_h := roundi(height * scale * .5)
		var front := await _shot(Vector3(0, height * .5, lo.z - 30), Vector3.BACK, Vector3.UP, Vector2(width, height), Vector2i(end_w, end_h))
		var back := await _shot(Vector3(0, height * .5, hi.z + 30), Vector3.FORWARD, Vector3.UP, Vector2(width, height), Vector2i(end_w, end_h))
		var row := 2 * side_h + roof_h
		atlas.blit_rect(front, Rect2i(Vector2i.ZERO, front.get_size()), Vector2i(0, row))
		atlas.blit_rect(back, Rect2i(Vector2i.ZERO, back.get_size()), Vector2i(end_w + 2, row))
		atlas.save_png(ProjectSettings.globalize_path(OUT + name + ".png"))
		catalog[name] = {scale = scale, length = length, height = height, width = width,
			z = [lo.z, hi.z], x = [lo.x, hi.x],
			side_back = [0, 0, half_w, side_h], side_front = [0, side_h, half_w, side_h],
			roof = [0, 2 * side_h, roof_w, roof_h], front = [0, row, end_w, end_h], back = [end_w + 2, row, end_w, end_h],
			profile = _profile(front, back, width, height)}
		print("BAKE %s  %.1f px/m  side %dx%d  roof %dx%d  ends %dx%d  profile %s" % [name, scale, half_w, side_h, roof_w, roof_h, end_w, end_h, str(catalog[name].profile)])
		holder.queue_free()
		await process_frame
	var file := FileAccess.open(catalog_path, FileAccess.WRITE)
	file.store_string(JSON.stringify(catalog, "\t", true))
	file.close()
	print("BAKE catalogue -> ", ProjectSettings.globalize_path(catalog_path))
	quit()

var surfaces: Array = []
var _flat := {}

## Window glass: transparent, or marked as optical glass by the fleet's materials.
static func _glass(material: Material) -> bool:
	if material == null:return false
	if material.get_meta("optical_glass", false):return true
	var name := material.resource_name.to_lower()
	if "glass" in name or "glazing" in name or "window" in name:return true
	return material is BaseMaterial3D and (material as BaseMaterial3D).transparency != BaseMaterial3D.TRANSPARENCY_DISABLED

func _flat_material(colour: Color) -> StandardMaterial3D:
	if not _flat.has(colour):
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = colour
		_flat[colour] = m
	return _flat[colour]

## "colour": the model's own materials with dark glass; "mask": glass white, the rest black.
func _dress(pass_name: String) -> void:
	for s: Dictionary in surfaces:
		var m: Material = s.own
		if pass_name == "mask":m = _flat_material(Color.WHITE if s.glass else Color.BLACK)
		elif s.glass:m = _flat_material(GLASS)
		s.mesh.set_surface_override_material(s.index, m)

## One orthographic picture: colour against the glass colour, cover from a second
## render against nothing, glass from a third; supersampled, then reduced to `pixels`.
## Alpha: 0 nothing, about .7 window glass, 1 the vehicle (yard_stock.gdshader).
func _shot(eye: Vector3, forward: Vector3, up: Vector3, extent: Vector2, pixels: Vector2i) -> Image:
	viewport.size = pixels * SUPER
	camera.size = extent.y
	camera.transform = Transform3D(Basis.looking_at(forward, up), eye)
	_dress("colour")
	viewport.transparent_bg = false
	for i in 4:await RenderingServer.frame_post_draw
	var colour := viewport.get_texture().get_image()
	viewport.transparent_bg = true
	for i in 4:await RenderingServer.frame_post_draw
	var cover := viewport.get_texture().get_image()
	_dress("mask")
	viewport.transparent_bg = false
	for i in 4:await RenderingServer.frame_post_draw
	var mask := viewport.get_texture().get_image()
	_dress("colour")
	colour.convert(Image.FORMAT_RGBA8); cover.convert(Image.FORMAT_RGBA8); mask.convert(Image.FORMAT_RGBA8)
	var data := colour.get_data(); var alpha := cover.get_data(); var glass := mask.get_data()
	for i in range(3, data.size(), 4):
		var a := clampi(int((alpha[i] - 26) * 255 / 77), 0, 255)
		# Glass: alpha 178 (the shader's window band), blended at its edges.
		data[i] = mini(a, 255 - int(glass[i - 3] * 77 / 255))
	colour = Image.create_from_data(colour.get_width(), colour.get_height(), false, Image.FORMAT_RGBA8, data)
	colour.resize(pixels.x, pixels.y, Image.INTERPOLATE_CUBIC)
	return colour

## Half-width of the vehicle at each 0.25 m of height, from both end views
## (widest covered pixel row by row), for checking the hull profiles.
func _profile(front: Image, back: Image, width: float, height: float) -> Array:
	var result := []
	var rows := front.get_height()
	var y := .125
	while y < height:
		var r := clampi(rows - 1 - int(y / height * rows), 0, rows - 1)
		var widest := 0.0
		for img: Image in [front, back]:
			var w := img.get_width()
			for x in w:
				if img.get_pixel(x, r).a > .5:
					widest = maxf(widest, absf((float(x) + .5) / w - .5) * width)
		result.append(snappedf(widest, .01))
		y += .25
	return result
