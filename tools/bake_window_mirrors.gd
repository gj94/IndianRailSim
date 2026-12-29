extends SceneTree
## What the windows mirror at night (docs/window-mirrors.md): for every coach a light copy of its lit inside, one mesh with
## its light painted on its corners, and the panes it is seen in.
##
##   <godot console> --path . --resolution 320x200 --script res://tools/bake_window_mirrors.gd -- [--only=icf_3a,lhb_3a] [--keep]
##   <godot console> --headless --path . --import
##
## (Windowed: it draws.) The coach stands in the dark with its ceiling lamps lit as the game lights them. It is drawn from
## points just inside its own windows, in five directions each: every ray a window can mirror starts there. The colour and
## depth of these drawings, with the triangles of the model, go to tools/blender/window_mirror_mesh.py (Blender's Python
## in the background, for its arithmetic), which keeps what was seen, thins it out and paints it. The result is
## assets/models/ported/mirror/<model>.res: the mesh, with the panes (NightMirror.panes) as its metadata.
## In two steps, the long one without a window: --draw only draws (about 400 MB a coach in .local/mirror), --again (headless too)
## makes the meshes from the drawings and takes these away; --keep leaves them.
## Run it again when a coach's model, its materials or its ceiling lamps change.
const View := preload("res://game/ported_train_view.gd")
const Mirror := preload("res://game/night_mirror.gd")
const NightLights := preload("res://game/train_night_lights.gd")
const Orange := preload("res://game/orange_vande_bharat.gd")
const OUT := "res://assets/models/ported/mirror/"
const WORK := "res://.local/mirror/"
const BLENDER := "C:/Program Files/Blender Foundation/Blender 5.2/blender.exe"
const SIDE := 384
const APART := .7           # metres along the coach between the points it is drawn from
const FACES := [Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1), Vector3(0, 1, 0), Vector3(0, -1, 0)] # (from the right-hand side)

var _view: SubViewport
var _camera: Camera3D
var _depth: MeshInstance3D
var _args := {}

func _initialize() -> void:
	for a in OS.get_cmdline_user_args(): _args[a.get_slice("=", 0).trim_prefix("--")] = a.get_slice("=", 1) if "=" in a else "1"
	_bake_all.call_deferred()

func _bake_all() -> void:
	DirAccess.make_dir_recursive_absolute(OUT); DirAccess.make_dir_recursive_absolute(WORK)
	var catalog: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/models/ported/manifest.json"))
	var only: PackedStringArray = str(_args.get("only", "")).split(",", false)
	_view = SubViewport.new(); _view.size = Vector2i(SIDE, SIDE)
	_view.own_world_3d = true; _view.use_hdr_2d = true
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS; _view.mesh_lod_threshold = 0.0
	# (The ceiling lamps throw their shadows as in the game (graphics_options.gd): under a berth it is darker.)
	_view.positional_shadow_atlas_size = 4096; _view.positional_shadow_atlas_16_bits = false
	_view.positional_shadow_atlas_quad_0 = Viewport.SHADOW_ATLAS_QUADRANT_SUBDIV_1; _view.positional_shadow_atlas_quad_1 = Viewport.SHADOW_ATLAS_QUADRANT_SUBDIV_1
	_view.positional_shadow_atlas_quad_2 = Viewport.SHADOW_ATLAS_QUADRANT_SUBDIV_4; _view.positional_shadow_atlas_quad_3 = Viewport.SHADOW_ATLAS_QUADRANT_SUBDIV_4
	root.add_child(_view)
	_camera = Camera3D.new(); _camera.fov = 92.0; _camera.near = .02; _camera.far = 40.0
	_view.add_child(_camera); _camera.current = true
	var env := Environment.new(); env.background_mode = Environment.BG_COLOR; env.background_color = Color.BLACK
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; env.ambient_light_color = Color(.8, .85, 1.0); env.ambient_light_energy = .02
	_camera.environment = env
	_depth = MeshInstance3D.new(); var quad := QuadMesh.new(); quad.size = Vector2(2, 2); _depth.mesh = quad
	var code := Shader.new()
	code.code = "shader_type spatial;\nrender_mode unshaded, depth_test_disabled, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;\nuniform sampler2D deep : hint_depth_texture, filter_nearest;\nvoid vertex() { POSITION = vec4(VERTEX.xy, .5, 1.0); }\nvoid fragment() {\n\tvec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, texture(deep, SCREEN_UV).r, 1.0);\n\tALBEDO = vec3(-v.z / v.w);\n}\n"
	var material := ShaderMaterial.new(); material.shader = code; material.render_priority = 100
	_depth.material_override = material; _depth.extra_cull_margin = 16384.0; _depth.visible = false
	_camera.add_child(_depth); _depth.position.z = -1.0
	for i in 4: await process_frame
	NightLights.set_night(1.0)
	RenderingServer.global_shader_parameter_set("train_night_glow", 1.8)
	preload("res://game/fleet_surface.gd").set_night(1.0)
	for key: String in catalog:
		if key.begins_with("station_"): continue
		# (A cab is asked for as cab_<vehicle>.)
		if (only.is_empty() or "cab_" + key in only) and not preload("res://game/cab/classes.gd").desk(key).is_empty(): await _bake_cab(key, catalog[key])
		if (catalog[key].get("passengers", []) as Array).is_empty(): continue
		if only.is_empty() or key in only: await _bake(key, catalog[key])
	print("MIRROR done"); quit()

## One coach on its own, assembled and lit by the game's own train view.
func _coach(key: String) -> Array:
	var view = View.new(); var parent := Node3D.new(); _view.add_child(parent)
	var train := Train.new("BAKE", 20.0); train.stock_kind = "ported:icf"
	view.begin_build(train, TrackGraph.new(), parent)
	view.formation = [{model = key, reverse = false, center = 12.0, pitch = float(view._build_catalog[key].get("pitch", 23.5))}]
	view.build_next_car()
	view._interior_setup(parent)
	view.passenger_on = true; view.passenger_coach = 0
	view._apply_glass(); view.tune_interior_lighting()
	return [view, parent]

func _bake(key: String, spec: Dictionary) -> void:
	var began := Time.get_ticks_msec()
	var made := _coach(key); var view = made[0]; var model: Node3D = view.models[0]; var car: Node3D = view.cars[0]
	model.set_meta("unlit", true)
	# The panes first (their glass is in the model), then the glass away: a mirrored window is dark.
	var panes: Dictionary = Mirror.find_panes(model, key, spec)
	if panes.is_empty(): print("MIRROR %s: no glass in its sides" % key); made[1].queue_free(); return
	if _args.has("again"): made[1].queue_free(); _finish(key, panes, 0, began); return
	var triangles := _triangles(car, model, key, spec, key)
	FileAccess.open(WORK + key + ".shade", FileAccess.WRITE).store_var(_shade(model, spec, view._interior_fixtures))
	# Where it is drawn from: along each side, wherever there is glass, by turns low and high in it.
	var shots := []
	for side: Dictionary in panes.sides:
		for i in (side.stops as PackedVector3Array).size(): shots.append([side.stops[i], FACES.map(func(f: Vector3) -> Vector3: return Vector3(f.x * float(side.sign), f.y, f.z))])
	await _draw(key, model, shots, panes.sides.map(func(s: Dictionary) -> float: return s.plane), _dress(model, key))
	made[1].queue_free(); await process_frame
	if _args.has("draw"): print("DRAWN %s" % key); return
	_finish(key, panes, triangles, began)

## The Vande Bharat's cars are painted twice, in the blue dress and in the orange (its seats have other colours): puts the orange
## on and takes it off. Null for the other coaches.
func _dress(model: Node3D, key: String) -> Variant:
	if not Orange.data().cars.has(key): return null
	var blue := []
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh == null: continue
		for s in mesh.mesh.get_surface_count(): blue.append([mesh, s, mesh.get_surface_override_material(s)])
	return func(on: bool) -> void:
		if on: Orange.paint(model, key)
		else: for row: Array in blue: row[0].set_surface_override_material(row[1], row[2])

## How much of the ceiling lamps' light comes to each seat, 1 with nothing between: the mirrored passengers are lit by it.
## [places, shares]. Rays from the lamps to a dozen places on whoever sits there; the shadow as deep as the game has it.
func _shade(model: Node3D, spec: Dictionary, lamps: Array) -> Array:
	var solid := TriangleMesh.new(); solid.create_from_faces(_soup)
	var places := PackedVector3Array(); var shares := PackedFloat32Array(); var back := model.global_transform.affine_inverse()
	for seat: Dictionary in spec.passengers:
		var p := Vector3(seat.position[0], seat.position[1], seat.position[2]); var all := 0.0; var comes := 0.0
		for lamp: OmniLight3D in lamps:
			var from := back * lamp.global_position; var far := from.distance_to(p + Vector3(0, .8, 0)); var reach := far / lamp.omni_range
			var strength := lamp.light_energy * pow(maxf(1.0 - pow(reach, 4.0), 0.0), 2.0) / pow(maxf(far, .3), lamp.omni_attenuation)
			var clear := 0
			for y: float in [.5, .75, 1.0, 1.2]: for x: float in [-.15, 0.0, .15]:
				if solid.intersect_segment(from, p + Vector3(x, y, 0)).is_empty(): clear += 1
			all += strength; comes += strength * (1.0 - (lamp.shadow_opacity if lamp.shadow_enabled else 0.0) * (1.0 - clear / 12.0))
		places.append(p); shares.append(comes / maxf(all, .0001))
	return [places, shares]

var _soup := PackedVector3Array() # (what throws a shadow)
## The triangles of what is drawn, its glass taken away: a mirrored window is dark.
func _triangles(car: Node3D, model: Node3D, key: String, spec: Dictionary, called: String) -> int:
	var file := FileAccess.open(WORK + called + ".tri", FileAccess.WRITE); var triangles := 0; _soup = PackedVector3Array()
	for mesh: MeshInstance3D in car.find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh == null or str(mesh.name).begins_with("Distant") or not mesh.is_visible_in_tree(): mesh.visible = false; continue
		# (What only throws a shadow is not seen, but it must stay: the shadows under the berths come from it.)
		var only_shade := str(mesh.name).begins_with("Shadow_") or mesh.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		mesh.visibility_range_end = 0.0; mesh.visibility_range_begin = 0.0; mesh.lod_bias = 100.0
		var at: Transform3D = model.global_transform.affine_inverse() * mesh.global_transform
		var soup := PackedVector3Array()
		for s in mesh.mesh.get_surface_count():
			var m := mesh.get_active_material(s)
			if View.seen_through(m, key, spec):
				mesh.set_surface_override_material(s, _nothing()); continue
			var arrays := mesh.mesh.surface_get_arrays(s)
			var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			if arrays[Mesh.ARRAY_INDEX] == null or (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).is_empty(): soup.append_array(v)
			else:
				var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
				var one := PackedVector3Array(); one.resize(idx.size())
				for i in idx.size(): one[i] = v[idx[i]]
				soup.append_array(one)
		soup = at * soup
		if mesh.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF: _soup.append_array(soup)
		if only_shade: continue
		file.store_buffer(soup.to_byte_array()); triangles += soup.size() / 3
	file.close()
	return triangles

## Colour and depth from each of these points: [place, [directions]]. `lamp`: switches the cab's ceiling lamp, or changes the
## coach's dress; then there are two colour pictures, without and with it.
func _draw(called: String, model: Node3D, shots: Array, planes: Array, lamp) -> void:
	var sheet := FileAccess.open(WORK + called + ".pic", FileAccess.WRITE); var cameras := []
	for i in 8: await process_frame
	for shot: Array in shots:
		for look: Vector3 in shot[1]:
			_camera.global_transform = model.global_transform * Transform3D(Basis.looking_at(look, Vector3.UP if absf(look.y) < .8 else Vector3.FORWARD), shot[0])
			_depth.visible = false
			for on in ([false, true] if lamp != null else [true]):
				if lamp != null: lamp.call(on); await process_frame
				await process_frame; await RenderingServer.frame_post_draw
				var colour := _view.get_texture().get_image(); colour.convert(Image.FORMAT_RGBAH)
				sheet.store_buffer(colour.get_data())
				if _args.has("keep") and cameras.size() < 10: colour.save_exr(WORK + "%s-%02d%s.exr" % [called, cameras.size(), "" if on else "-dark"])
			_depth.visible = true; await process_frame; await RenderingServer.frame_post_draw
			var depth := _view.get_texture().get_image(); depth.convert(Image.FORMAT_RF)
			sheet.store_buffer(depth.get_data())
			var t: Transform3D = model.global_transform.affine_inverse() * _camera.global_transform
			cameras.append([t.origin.x, t.origin.y, t.origin.z, t.basis.x.x, t.basis.x.y, t.basis.x.z, t.basis.y.x, t.basis.y.y, t.basis.y.z, t.basis.z.x, t.basis.z.y, t.basis.z.z])
	sheet.close()
	FileAccess.open(WORK + called + ".json", FileAccess.WRITE).store_string(JSON.stringify({side = SIDE, fov = _camera.fov, cameras = cameras, planes = planes, lights = 1 if lamp == null else 2, adds = called.begins_with("cab_"),
		cell = float(_args.get("cell", ".02" if called.begins_with("cab_") else ".035")), edge = float(_args.get("edge", ".25"))}))

## A driving cab: its working desk in place, by the desk's own lamps and dials, and by the ceiling lamp.
class Stub extends Node:
	var tv; var train; var world = null; var wv = null; var audio = null; var walker = null
	var cam := {mode = 1}

func _bake_cab(key: String, spec: Dictionary) -> void:
	var began := Time.get_ticks_msec(); var called := "cab_" + key
	var made := _coach(key); var view = made[0]; var model: Node3D = view.models[0]
	view.passenger_on = false; view.set_cab_view(true); view.tune_interior_lighting()
	model.set_meta("unlit", true)
	var eye: Vector3 = preload("res://game/cab/classes.gd").eye(key, view.specs[0].eyes, false)
	var panes: Array = Mirror.find_cab_panes(model, key, spec, eye)
	if panes.is_empty(): print("MIRROR %s: no glass" % called); made[1].queue_free(); return
	for p: Dictionary in panes: print("CABPANE %s: %.2f m2, facing %s, %.3f m out" % [called, p.area, p.normal.snappedf(.01), p.out])
	if _args.has("again"): made[1].queue_free(); _finish(called, {sides = panes}, 0, began); return
	var stub := Stub.new(); stub.tv = view; stub.train = view.train
	var works = preload("res://game/cab/works.gd").new(); works.game = stub; stub.add_child(works); root.add_child(stub)
	for i in 600:
		await process_frame
		if works.desk != null and i > 60: break
	if works.desk == null: print("MIRROR ERROR %s: its desk did not come" % called)
	var triangles := _triangles(view.cars[0], model, key, spec, called)
	var shots := []
	for p: Dictionary in panes:
		var n: Vector3 = p.normal; var up := (Vector3.UP - n * n.y).normalized(); var right := up.cross(n)
		for stop: Vector3 in p.stops: shots.append([stop, [-n, up, -up, right, -right, (up - n).normalized(), (-up - n).normalized()]])
	await _draw(called, model, shots, [1.75], func(on: bool) -> void:
		view.cab_lamp = on; view.tune_interior_lighting())
	works.take_out(); stub.queue_free()
	made[1].queue_free(); await process_frame
	if _args.has("draw"): print("DRAWN %s" % called); return
	_finish(called, {sides = panes}, triangles, began)

## The arithmetic, and the file the game reads.
func _finish(key: String, panes: Dictionary, triangles: int, began: int) -> void:
	var output := []
	var code := OS.execute(BLENDER, ["--background", "--factory-startup", "--python", ProjectSettings.globalize_path("res://tools/blender/window_mirror_mesh.py"), "--", ProjectSettings.globalize_path(WORK + key)], output, true)
	var result := FileAccess.open(WORK + key + ".mesh", FileAccess.READ)
	if code != 0 or result == null or not "MIRRORMESH" in str(output[0]): print("MIRROR ERROR %s: %s" % [key, str(output[0]).right(1500)]); return
	for line in str(output[0]).split("\n"):
		if line.begins_with("MIRRORMESH"): print(line.strip_edges())
	var set_count := result.get_32(); var lights := result.get_32(); var counts := []; var triangles_made := []
	for i in set_count: counts.append(result.get_32())
	var kept := Resource.new()
	for which in set_count:
		var pieces := []; var sum := 0
		for n in counts[which]:
			var nv := result.get_32(); var ni := result.get_32()
			var arrays := []; arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX] = result.get_buffer(nv * 12).to_vector3_array()
			var format := Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES
			for l in lights:
				var bytes := result.get_buffer(nv * 4)
				if l > 0: arrays[Mesh.ARRAY_CUSTOM0] = bytes; format |= Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT; continue
				var colours := PackedColorArray(); colours.resize(nv)
				for i in nv: colours[i] = Color8(bytes[i * 4], bytes[i * 4 + 1], bytes[i * 4 + 2], bytes[i * 4 + 3])
				arrays[Mesh.ARRAY_COLOR] = colours
			arrays[Mesh.ARRAY_INDEX] = result.get_buffer(ni * 4).to_int32_array(); sum += ni / 3
			var mesh := ArrayMesh.new()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, format)
			# (Its true box: the last two corners only stretch the one its numbers are counted in.)
			var corners: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]; var box := AABB(corners[0], Vector3.ZERO)
			for i in nv - 2: box = box.expand(corners[i])
			mesh.custom_aabb = box
			pieces.append(mesh)
		kept.set_meta(["copy", "far"][which], pieces); triangles_made.append(sum)
	for side: Dictionary in panes.sides: side.erase("stops")
	kept.set_meta("sides", panes.sides)
	if FileAccess.file_exists(WORK + key + ".shade"): kept.set_meta("shade", FileAccess.open(WORK + key + ".shade", FileAccess.READ).get_var())
	ResourceSaver.save(kept, OUT + key + ".res", ResourceSaver.FLAG_COMPRESS)
	result.close()
	if not _args.has("keep"):
		for ending in [".tri", ".pic", ".json", ".mesh", ".shade"]: DirAccess.remove_absolute(WORK + key + ending)
	print("MIRROR %s: %s triangles of %d, %d KB, %.0f s" % [key, triangles_made, triangles, FileAccess.get_file_as_bytes(OUT + key + ".res").size() / 1024, (Time.get_ticks_msec() - began) * .001])

var _gone: StandardMaterial3D
func _nothing() -> StandardMaterial3D:
	if _gone == null:
		_gone = StandardMaterial3D.new(); _gone.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; _gone.albedo_color = Color(0, 0, 0, 0); _gone.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return _gone
