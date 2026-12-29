extends SceneTree
## The far form of every vehicle (docs/other-trains.md): one closed skin of a few thousand triangles
## with one material, drawn for other trains beyond the range in game/far_train.gd in place
## of the hundred-odd surfaces of the full model.
##
##   <godot console> --path . --resolution 400x300 --script res://tools/bake_far_trains.gd [-- --only=icf_gs,wap7]
##   <godot console> --headless --path . --import
##
## (Windowed: it draws.) The full model, with the materials the game gives it, is drawn from six
## sides without light: its colour and metal into <model>_colour.png, its shade, windows and
## roughness into <model>_finish.png. The skin is shrunk on to it from outside, half a metre a step.
## The pantographs are left out: the real ones stay in view. Run it again when a model, its
## materials or the service wear change.
const View := preload("res://game/ported_train_view.gd")
const Far := preload("res://game/far_train.gd")
const OUT := "res://assets/models/ported/far/"
const ATLAS := Vector2i(512, 384)
const FINER := 4            # drawn this much larger, then averaged
const STEP := .5            # metres between the skin's rings
const SIDE := 7             # points up a side, across the roof, across the bottom
const ROOF := 8
const BOTTOM := 3
const FAR_PIXEL := .15
const SEEDS := [.07, .21, .36, .5, .64, .79, .93]
## What a side drawing sees more than half a metre inside a coach, through its windows, is in the
## shade there: without this the unlit lining came out white, and whole trains turned paler far off.
const INSIDE := "\n\tvec3 far_at = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;\n\tif (far_data == 0 && abs(INV_VIEW_MATRIX[2].x) > .5 && far_at.x * sign(INV_VIEW_MATRIX[2].x) < far_wall && far_at.y > 1.35 && far_at.y < 3.1) ALBEDO *= .2;\n"
const DATA := ["ALBEDO", "vec3(AO, far_glass, ROUGHNESS)", "vec3(METALLIC)", "NORMAL * .5 + .5"]

var _shaders := {}
var _materials: Array[ShaderMaterial] = []
var _view: SubViewport
var _camera: Camera3D

func _initialize() -> void:
	_bake_all.call_deferred()

func _bake_all() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	var catalog: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/models/ported/manifest.json"))
	var only := PackedStringArray()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--only="): only = arg.trim_prefix("--only=").split(",")
	_view = SubViewport.new()
	_view.own_world_3d = true; _view.transparent_bg = true; _view.use_hdr_2d = true
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_view.mesh_lod_threshold = 0.0
	root.add_child(_view)
	_camera = Camera3D.new(); _camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.near = .05; _camera.far = 80.0
	_view.add_child(_camera); _camera.current = true
	for model: String in catalog:
		if model.begins_with("station_") or (not only.is_empty() and model not in only): continue
		if not ResourceLoader.exists("res://assets/models/ported/%s.glb" % model) or not catalog[model].has("bogies"): continue
		await _bake(model, catalog[model])
	print("FAR done"); quit()

func _bake(key: String, spec: Dictionary) -> void:
	var model: Node3D = (load("res://assets/models/ported/%s.glb" % key) as PackedScene).instantiate()
	View.apply_materials(model, key, spec)
	if View.Stock.gj94(key): preload("res://game/stone_guards.gd").apply(model)
	_view.add_child(model)
	_materials.clear()
	var faces := PackedVector3Array(); var bounds := AABB(); var first := true
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if str(mesh.name).begins_with("Shadow_") or not Far.outside(mesh):
			mesh.visible = false # (its shadow mesh hangs on it: a hidden interior takes its own along)
			continue
		mesh.visibility_range_end = 0.0; mesh.lod_bias = 100.0
		for s in mesh.mesh.get_surface_count():
			mesh.set_surface_override_material(s, _data_material(mesh.get_active_material(s), key, spec))
		var at := mesh.global_transform
		if Far.coupler(mesh): continue
		for p in mesh.mesh.get_faces(): faces.append(at * p)
		var box := at * mesh.get_aabb()
		bounds = box if first else bounds.merge(box); first = false
	assert(bounds.size.z > bounds.size.x)
	var mesh_of_all := TriangleMesh.new(); mesh_of_all.create_from_faces(faces)
	# The six drawings: where each is taken from, and its place in the picture.
	var size := bounds.size + Vector3.ONE * .1; var mid := bounds.get_center()
	var scale := minf(ATLAS.x / size.z, (ATLAS.y - 4.0) / (3.0 * size.y + size.x))
	var side := Vector2i(ceili(size.z * scale), ceili(size.y * scale)); var top := Vector2i(side.x, ceili(size.x * scale)); var end := Vector2i(top.y, side.y)
	var charts := [
		{at = Transform3D(Basis(Vector3.UP, PI * .5), mid + Vector3.RIGHT * 30), rect = Rect2i(Vector2i.ZERO, side)},
		{at = Transform3D(Basis(Vector3.UP, -PI * .5), mid + Vector3.LEFT * 30), rect = Rect2i(Vector2i(0, side.y), side)},
		{at = Transform3D(Basis(Vector3.BACK, Vector3.RIGHT, Vector3.UP), mid + Vector3.UP * 30), rect = Rect2i(Vector2i(0, side.y * 2), top)},
		{at = Transform3D(Basis.IDENTITY, mid + Vector3.BACK * 30), rect = Rect2i(Vector2i(0, side.y * 2 + top.y), end)},
		{at = Transform3D(Basis(Vector3.UP, PI), mid + Vector3.FORWARD * 30), rect = Rect2i(Vector2i(end.x, side.y * 2 + top.y), end)}]
	if not spec.passengers.is_empty():
		for material in _materials: material.set_shader_parameter("far_wall", bounds.size.x * .5 - .5)
	var pictures := []
	for k in DATA.size():
		var whole := Image.create(ATLAS.x, ATLAS.y, false, Image.FORMAT_RGBAF)
		for material in _materials: material.set_shader_parameter("far_data", k)
		for chart: Dictionary in charts:
			# Each car wears its own way (game/stock_wear.gd): here the average of a few.
			var drawn: Image
			for seed: float in SEEDS if k == 0 else [.5]:
				for mesh in model.find_children("*", "MeshInstance3D", true, false):
					if mesh.visible: mesh.set_instance_shader_parameter("stock_seed", seed)
				var one: Image = await _draw(chart, scale)
				drawn = one if drawn == null else _sum(drawn, one)
			if k == 3: chart.normals = drawn
			whole.blit_rect(drawn, Rect2i(Vector2i.ZERO, drawn.get_size()), chart.rect.position)
		pictures.append(_filled(whole))
	var colour := Image.create(ATLAS.x, ATLAS.y, false, Image.FORMAT_RGBA8); var finish := Image.create(ATLAS.x, ATLAS.y, false, Image.FORMAT_RGB8)
	for y in ATLAS.y:
		for x in ATLAS.x:
			var c: Color = pictures[0].get_pixel(x, y).linear_to_srgb(); c.a = pictures[2].get_pixel(x, y).r
			colour.set_pixel(x, y, c); finish.set_pixel(x, y, pictures[1].get_pixel(x, y))
	colour.save_png(OUT + key + "_colour.png"); finish.save_png(OUT + key + "_finish.png")
	for what in ["colour", "finish"]: _import_settings(OUT + key + "_" + what + ".png")
	var skin := _skin(mesh_of_all, bounds, charts, scale)
	ResourceSaver.save(skin, OUT + key + ".res", ResourceSaver.FLAG_COMPRESS)
	print("FAR %s: %.1f x %.1f x %.1f m, %.0f pixels a metre, %d triangles of %d" % [key, size.x, size.y, size.z, scale, skin.surface_get_array_index_len(0) / 3, faces.size() / 3])
	model.free()

## The game's own material, unlit, giving one of DATA as its colour.
func _data_material(source: Material, key: String, spec: Dictionary) -> ShaderMaterial:
	var glass: bool = source is ShaderMaterial and source.get_meta("optical_glass", false)
	var made := ShaderMaterial.new()
	if source is ShaderMaterial:
		var shader: Shader = source.shader
		if not _shaders.has(shader):
			# (The wear is drawn as from FAR_PIXEL metres a pixel: its finest streaks are gone by then.)
			var code := _expanded(shader.code)
			for way in ["dFdx", "dFdy"]:
				for at in ["view_pos", "VERTEX"]: code = code.replace("length(%s(%s))" % [way, at], str(FAR_PIXEL))
			var modes := RegEx.create_from_string("render_mode\\s+([^;]*);").search(code)
			if modes != null and "unshaded" in modes.get_string(1): pass
			elif modes == null: code = code.replace("shader_type spatial;", "shader_type spatial;\nrender_mode unshaded;")
			else: code = code.replace(modes.get_string(), "render_mode %s, unshaded;" % modes.get_string(1))
			var from := code.find("void fragment()"); var i := code.find("{", from); var deep := 0
			while true:
				if code[i] == "{": deep += 1
				elif code[i] == "}": deep -= 1
				if deep == 0: break
				i += 1
			# A coach's glass is mostly the dark behind it.
			var shade := "\n\tif (far_data == 0 && far_wall > -50.0) { ALBEDO = mix(vec3(.1), ALBEDO, ALPHA * .4); ALPHA = max(ALPHA, .65); }\n" if code.contains("onboard_glass) { ALPHA") else ""
			# Sealed glass (game/sealed_glass.gd) mirrors, but some of the pale lining behind shows too, least in an LHB coach.
			if code.contains("sealed_share"): shade += "\n\tif (far_data == 2 && far_wall > -50.0) METALLIC *= far_mirror;\n"; code = code.insert(from, "uniform float far_mirror = 1.0;\n"); i += len("uniform float far_mirror = 1.0;\n")
			code = code.insert(i, INSIDE + shade + "\n\tALBEDO = %s;\n\tEMISSION = vec3(0.0);\n" % _choice())
			code = code.insert(from, "uniform int far_data = 0;\nuniform float far_glass = 0.0;\nuniform float far_wall = -100.0;\n")
			var changed := Shader.new(); changed.code = code; _shaders[shader] = changed
		made.shader = _shaders[shader]
		for u: Dictionary in shader.get_shader_uniform_list():
			var value = source.get_shader_parameter(u.name)
			if value != null: made.set_shader_parameter(u.name, value)
		if source.shader.resource_path.ends_with("fleet_surface.gdshader") or not glass: glass = false
	else:
		if not _shaders.has(null):
			var plain := Shader.new()
			plain.code = "shader_type spatial;\nrender_mode unshaded, cull_disabled;\nuniform int far_data = 0;\nuniform float far_glass = 0.0;\nuniform float far_wall = -100.0;\nuniform vec4 paint;\nuniform bool pictured = false;\nuniform sampler2D picture : source_color;\nuniform float rough;\nuniform float metal;\nvoid fragment() {\n\tvec4 c = paint;\n\tif (pictured) c *= texture(picture, UV);\n\tif (c.a < .1) discard;\n\tALBEDO = c.rgb; ROUGHNESS = rough; METALLIC = metal;\n" + INSIDE + "\tALBEDO = %s;\n}\n" % _choice()
			_shaders[null] = plain
		made.shader = _shaders[null]
		var s := source as StandardMaterial3D
		if s != null:
			glass = s.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED or "glass" in s.resource_name.to_lower()
			var paint: Color = s.albedo_color
			# (Behind clear glass: the lining, as the full model without its inside shows it. A coach is
			# deep and dark, and whole trains turned paler with more; a cab has windows all round.)
			if glass: paint = (Color(.6, .6, .6) if spec.passengers.is_empty() else Color(.28, .29, .3)).lerp(paint, paint.a * .6)   # (.6: the sky in the full pane)
			paint.a = 1.0
			made.set_shader_parameter("paint", paint); made.set_shader_parameter("rough", s.roughness); made.set_shader_parameter("metal", s.metallic)
			if s.albedo_texture != null: made.set_shader_parameter("picture", s.albedo_texture); made.set_shader_parameter("pictured", true)
	# Windows that are lit at night: a coach's, never a cab's (as the full models have them).
	var name := source.resource_name.to_lower() if source != null else ""
	var lit: bool = glass and not spec.passengers.is_empty() and preload("res://game/fleet_surface.gd").lit_window(name)
	if source is StandardMaterial3D and not (source as StandardMaterial3D).emission_enabled: lit = false
	if source is ShaderMaterial and glass: lit = source.get_shader_parameter("window_glow") == true
	# Twice the share of train_night_glow that leaves the window: the glass of the authored stock is all
	# but clear (its light counts by its alpha and its mirror, .17), and the gj94 stock's gives the same (game/fleet_surface.gd).
	var glows := .34 if source is ShaderMaterial or source is StandardMaterial3D else 0.0
	made.set_shader_parameter("far_glass", glows if lit else 0.0)
	made.set_shader_parameter("far_mirror", .75 if key.begins_with("lhb_") else .3)
	_materials.append(made)
	return made

func _expanded(code: String) -> String:
	var found := RegEx.create_from_string("#include\\s+\"([^\"]+)\"").search(code)
	while found != null:
		code = code.replace(found.get_string(), FileAccess.get_file_as_string(found.get_string(1)))
		found = RegEx.create_from_string("#include\\s+\"([^\"]+)\"").search(code)
	return code

func _choice() -> String:
	return "far_data == 0 ? %s : (far_data == 1 ? %s : (far_data == 2 ? %s : %s))" % DATA

func _draw(chart: Dictionary, scale: float) -> Image:
	var pixels: Vector2i = chart.rect.size
	_view.size = pixels * FINER
	_camera.global_transform = chart.at
	_camera.keep_aspect = Camera3D.KEEP_HEIGHT; _camera.size = pixels.y / scale
	for i in 3: await process_frame
	await RenderingServer.frame_post_draw
	var image := _view.get_texture().get_image(); image.convert(Image.FORMAT_RGBAF)
	image.resize(pixels.x * 2, pixels.y * 2, Image.INTERPOLATE_BILINEAR); image.resize(pixels.x, pixels.y, Image.INTERPOLATE_BILINEAR)
	return image

func _sum(a: Image, b: Image) -> Image:
	var x := a.get_data().to_float32_array(); var y := b.get_data().to_float32_array()
	for i in x.size(): x[i] += y[i]
	return Image.create_from_data(a.get_width(), a.get_height(), false, Image.FORMAT_RGBAF, x.to_byte_array())

## Colours only where something was drawn, and what lies beside it elsewhere.
func _filled(image: Image) -> Image:
	var levels := [image]
	while levels[-1].get_width() > 4:
		var less: Image = levels[-1].duplicate(); less.resize(maxi(1, less.get_width() / 2), maxi(1, less.get_height() / 2), Image.INTERPOLATE_BILINEAR); levels.append(less)
	var out := Image.create(image.get_width(), image.get_height(), false, Image.FORMAT_RGBAF)
	for y in image.get_height():
		for x in image.get_width():
			for k in levels.size():
				var from: Image = levels[k]
				var c := from.get_pixel(mini(x >> k, from.get_width() - 1), mini(y >> k, from.get_height() - 1))
				if c.a > .02: out.set_pixel(x, y, Color(c.r / c.a, c.g / c.a, c.b / c.a, 1.0)); break
	return out

func _skin(all: TriangleMesh, box: AABB, charts: Array, scale: float) -> ArrayMesh:
	var mid := box.get_center(); var half := box.size * .5
	var aims := []
	for i in SIDE: aims.append(Vector2(1.0, lerpf(-.96, .92, float(i) / (SIDE - 1))))
	for i in ROOF: aims.append(Vector2(lerpf(.94, -.94, float(i) / (ROOF - 1)), 1.0))
	for i in SIDE: aims.append(Vector2(-1.0, lerpf(.92, -.96, float(i) / (SIDE - 1))))
	for i in BOTTOM: aims.append(Vector2(lerpf(-.6, .6, float(i) / (BOTTOM - 1)), -1.0))
	var count := ceili(box.size.z / STEP); var stations := []
	for i in range(1, count): stations.append(box.position.z + box.size.z * i / count)
	var reach := []      # [ring][aim]: how far out the vehicle comes there, 0 where nothing is met
	for z: float in stations:
		var c := Vector3(mid.x, mid.y, z); var row := []
		for aim: Vector2 in aims:
			var hit := all.intersect_segment(c + Vector3(aim.x * half.x, aim.y * half.y, 0) * 1.2, c)
			row.append(c.distance_to(hit.position) if not hit.is_empty() else 0.0)
		reach.append(row)
	# The body between its two ends: from the first ring to the last that is whole.
	var whole := func(row: Array) -> bool:
		var n := 0
		for j in aims.size(): n += int(row[j] > .5 * Vector2(aims[j].x * half.x, aims[j].y * half.y).length())
		return n >= aims.size() * .85
	var from := 0; var to := reach.size() - 1
	while from < 8 and not whole.call(reach[from]): from += 1
	while to > reach.size() - 9 and not whole.call(reach[to]): to -= 1
	reach = reach.slice(from, to + 1); stations = stations.slice(from, to + 1)
	# An open window or a doorway is no dent in the side (it is in the picture): anything
	# shorter than three metres is closed. Low down, only one ring's stray hit goes (a step, a pipe).
	var closed := []
	for i in reach.size():
		var row := []
		for j in aims.size():
			if aims[j].y > -.5:
				var least := INF
				for k in range(-3, 4):
					var most := 0.0
					for m in range(-3, 4): most = maxf(most, reach[clampi(i + k + m, 0, reach.size() - 1)][j])
					least = minf(least, most)
				row.append(least)
			else:
				var three := [reach[maxi(i - 1, 0)][j], reach[i][j], reach[mini(i + 1, reach.size() - 1)][j]]; three.sort(); row.append(three[1])
		closed.append(row)
	for i in closed.size():
		for j in aims.size():
			var k := 0 # nothing met: as the next ring along has it
			while closed[i][j] <= 0.0 and k < closed.size():
				k += 1; closed[i][j] = maxf(reach[mini(i + k, reach.size() - 1)][j], reach[maxi(i - k, 0)][j])
	var steady := []
	for i in closed.size():
		var ring := PackedVector3Array()
		for j in aims.size(): ring.append(Vector3(mid.x, mid.y, stations[i]) + Vector3(aims[j].x * half.x, aims[j].y * half.y, 0).normalized() * closed[i][j])
		steady.append(ring)
	# The ends: the last ring drawn together to its middle, each point as far out as the vehicle is there.
	for e in [-1, 1]:
		var last: PackedVector3Array = steady[0] if e < 0 else steady[-1]; var caps := []
		var c := Vector3(mid.x, mid.y, last[0].z)
		var outs := []
		for share in [.97, .86, .68, .45, .2, .0]:
			var ring := PackedVector3Array(); var deep := []
			for p in last:
				var at := c.lerp(p, share); var found := []
				for off in [Vector3.ZERO, Vector3(.13, .05, 0), Vector3(-.13, -.05, 0), Vector3(.05, -.13, 0), Vector3(-.05, .13, 0)]:
					var hit := all.intersect_segment(Vector3(at.x, at.y, mid.z + e * (half.z + 1.0)) + off, at + off)
					found.append(e * (hit.position.z - at.z) if not hit.is_empty() else 0.0)
				found.sort(); ring.append(at); deep.append(found[2])
			caps.append(ring); outs.append(deep)
		# A flat end is drawn flat: its doorway, buffers and pipes are in the picture. A nose keeps its shape.
		var order := []
		for deep: Array in outs: order.append_array(deep.filter(func(d: float): return d > 0.0))
		order.sort()
		var flat: bool = order[order.size() * 3 / 4] - order[order.size() / 5] < .7
		for r in caps.size():
			for j in aims.size(): caps[r][j] += Vector3(0, 0, e * (order[order.size() * 3 / 4] if flat else outs[r][j]))
		if e < 0: caps.reverse(); steady = caps + steady
		else: steady = steady + caps
	var tool := SurfaceTool.new(); tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var known := {}
	var put := func(p: Vector3, chart: int) -> void:
		var c: Dictionary = charts[chart]; var at: Vector3 = (c.at as Transform3D).affine_inverse() * p
		var pixel := Vector2(at.x, -at.y) * scale + Vector2(c.rect.size) * .5
		tool.set_uv((Vector2(c.rect.position) + pixel.clamp(Vector2.ONE * .5, Vector2(c.rect.size) - Vector2.ONE * .5)) / Vector2(ATLAS))
		var key := [p, chart]
		if not known.has(key): known[key] = _normal(c, pixel, scale)
		tool.set_normal(known[key]); tool.add_vertex(p)
	var quad := func(a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
		var n := (c - a).cross(d - b)
		if n.length() < 1e-5: return
		n = n.normalized()
		var chart := 0 if n.x > 0.0 else 1
		if n.y > .7 and absf(n.y) > absf(n.z): chart = 2
		elif absf(n.z) > .8: chart = 3 if n.z > 0.0 else 4
		for p: Vector3 in [a, c, b, a, d, c]: put.call(p, chart)
	for i in steady.size() - 1:
		for j in aims.size():
			var k := (j + 1) % aims.size()
			quad.call(steady[i][j], steady[i][k], steady[i + 1][k], steady[i + 1][j])
	tool.index()
	# (No coarser levels: the engine's moved the pictures' edges, and a Vande Bharat lost its blue nose.)
	return tool.commit()

## Which way the vehicle's own surface faces there, on average over most of a metre.
func _normal(chart: Dictionary, pixel: Vector2, scale: float) -> Vector3:
	var from: Image = chart.normals; var reach := maxi(2, roundi(scale * .4)); var sum := Vector3.ZERO
	for y in range(-reach, reach + 1, 3):
		for x in range(-reach, reach + 1, 3):
			var at := Vector2i(pixel) + Vector2i(x, y)
			if at.x < 0 or at.y < 0 or at.x >= from.get_width() or at.y >= from.get_height(): continue
			var c := from.get_pixelv(at)
			if c.a > .5: sum += Vector3(c.r / c.a, c.g / c.a, c.b / c.a) * 2.0 - Vector3.ONE
	var n := sum.normalized() if sum.length() > .01 else Vector3.BACK
	if n.z < 0.0: n.z = -n.z
	return ((chart.at as Transform3D).basis * n).normalized()

## Block-compressed with mipmaps, whatever the editor would guess.
func _import_settings(path: String) -> void:
	var c := ConfigFile.new()
	if FileAccess.file_exists(path + ".import"): c.load(path + ".import")
	else: c.set_value("remap", "importer", "texture"); c.set_value("remap", "type", "CompressedTexture2D")
	for pair in [["compress/mode", 2], ["compress/high_quality", true], ["mipmaps/generate", true], ["detect_3d/compress_to", 0], ["process/fix_alpha_border", false]]: c.set_value("params", pair[0], pair[1])
	c.save(path + ".import")
