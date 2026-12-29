extends SceneTree
## A cab on its own in front of a row of lamps, with the windscreen water and wipers running
## (game/windshield_view.gd), for looking at the glass without a journey. Windowed, ~20 s.
##   godot --path . --resolution 1600x900 --script res://tools/glass_bench.gd -- \
##     --model=wap7 --rain=0.75 --speed=0 --wipers=slow --night --warm=6 --frames=6 \
##     --interval=0.25 --out=E:/somewhere/name   [--view=cab|front|coach] [--fov=70] [--crosswind=0]
## --view=coach with a coach model (icf_3a, lhb_3a, vb_tc_cc): a seat by the window looking out
## and ahead, with the coach window rain (game/coach_window_rain.gd) instead of the windscreen.
## Saves name_00.png ... and prints the cost of the drops' steps.
const View := preload("res://game/ported_train_view.gd")
const Windshield := preload("res://game/windshield_view.gd")
const Wipers := preload("res://game/wipers.gd")

var args := {model = "wap7", rain = 0.75, pour = 0.0, speed = 0.0, wipers = "slow", night = false, warm = 6.0,
	frames = 4, interval = 0.25, out = "user://glass_bench", view = "cab", fov = 70.0, crosswind = 0.0, quality = "high", end = 0, debug = 0}
var screen: Node
var wipers := Wipers.new()
var camera: Camera3D
var t := 0.0
var shot := 0
var next_shot := 0.0

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if not a.begins_with("--"): continue
		var kv := a.substr(2).split("=", true, 1)
		var key := kv[0]
		var value: String = kv[1] if kv.size() > 1 else "true"
		if not args.has(key): continue
		match typeof(args[key]):
			TYPE_FLOAT: args[key] = float(value)
			TYPE_INT: args[key] = int(value)
			TYPE_BOOL: args[key] = value != "false"
			_: args[key] = value
	_build()
	next_shot = args.warm

func _build() -> void:
	var world := Node3D.new()
	root.add_child(world)
	var env := Environment.new()
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	if args.night:
		sky_mat.sky_top_color = Color(0.004, 0.006, 0.012)
		sky_mat.sky_horizon_color = Color(0.02, 0.022, 0.03)
		sky_mat.ground_horizon_color = Color(0.01, 0.01, 0.012)
		sky_mat.ground_bottom_color = Color(0.003, 0.003, 0.004)
		sky_mat.sky_energy_multiplier = 0.6
	else:
		sky_mat.sky_top_color = Color(0.42, 0.46, 0.52)
		sky_mat.sky_horizon_color = Color(0.62, 0.65, 0.68)
		sky_mat.ground_horizon_color = Color(0.4, 0.42, 0.42)
		sky_mat.sky_energy_multiplier = 1.0
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.42
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.glow_enabled = true
	env.glow_intensity = 0.4
	env.glow_strength = 1.0
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 2.6
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	env.set_glow_level(0, 0.0); env.set_glow_level(1, 0.6); env.set_glow_level(2, 0.7); env.set_glow_level(3, 0.35)
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_begin = 60.0
	env.fog_depth_end = 900.0
	env.fog_light_color = Color(0.05, 0.055, 0.06) if args.night else Color(0.55, 0.58, 0.6)
	var we := WorldEnvironment.new()
	we.environment = env
	world.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-40), deg_to_rad(30), 0)
	sun.light_energy = 0.02 if args.night else 0.5
	world.add_child(sun)
	# Ground and a line ahead.
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new(); plane.size = Vector2(400, 1600)
	ground.mesh = plane
	var gm := StandardMaterial3D.new(); gm.albedo_color = Color(0.09, 0.1, 0.08); gm.roughness = 0.35
	ground.material_override = gm
	ground.position = Vector3(0, 0, -780)
	world.add_child(ground)
	for x in [-0.7175, 0.7175]:
		var rail := MeshInstance3D.new()
		var box := BoxMesh.new(); box.size = Vector3(0.07, 0.16, 1500)
		rail.mesh = box
		var rm := StandardMaterial3D.new(); rm.albedo_color = Color(0.5, 0.48, 0.45); rm.metallic = 0.8; rm.roughness = 0.3
		rail.material_override = rm
		rail.position = Vector3(x, 0.5, -760)
		world.add_child(rail)
	# Lamps: signals, platform lamps (sodium and LED), an oncoming headlight, OHE masts.
	var lamps := [
		[Vector3(-3.2, 5.0, -60), Color(1.0, 0.05, 0.02), 6.0, 0.18],
		[Vector3(-3.2, 4.4, -60), Color(0.05, 1.0, 0.4), 0.0, 0.18],
		[Vector3(-3.2, 5.0, -420), Color(0.05, 1.0, 0.35), 8.0, 0.18],
		[Vector3(-3.4, 5.2, -900), Color(1.0, 0.75, 0.05), 8.0, 0.18],
		[Vector3(4.2, 0.9, -180), Color(1.0, 0.95, 0.85), 30.0, 0.22],
		[Vector3(5.0, 0.9, -180), Color(1.0, 0.95, 0.85), 30.0, 0.22]]
	for k in 9:
		lamps.append([Vector3(-7.5, 6.0, -30 - k * 32), Color(1.0, 0.62, 0.22) if k % 2 == 0 else Color(0.9, 0.95, 1.0), 5.0, 0.3])
	for l in lamps:
		if l[2] <= 0.0: continue
		var bulb := MeshInstance3D.new()
		var sphere := SphereMesh.new(); sphere.radius = l[3]; sphere.height = l[3] * 2.0
		bulb.mesh = sphere
		var lm := StandardMaterial3D.new()
		lm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		lm.albedo_color = l[1]
		lm.emission_enabled = true
		lm.emission = l[1]
		lm.emission_energy_multiplier = l[2]
		bulb.material_override = lm
		bulb.position = l[0]
		world.add_child(bulb)
		var omni := OmniLight3D.new()
		omni.light_color = l[1]
		omni.omni_range = 14.0
		omni.light_energy = 1.2 if args.night else 0.2
		omni.position = l[0] + Vector3(0, -0.4, 0)
		world.add_child(omni)
	# The cab.
	var catalog: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/models/ported/manifest.json"))
	var key: String = args.model
	var spec: Dictionary = catalog[key]
	var car := Node3D.new()
	world.add_child(car)
	var model: Node3D = (load("res://assets/models/ported/%s.glb" % key) as PackedScene).instantiate()
	car.add_child(model)
	View.apply_materials(model, key, spec)
	if Stock().gj94(key): preload("res://game/stone_guards.gd").apply(model)
	if args.view == "coach":
		_coach(model, key, world)
		return
	var e: Array = spec.eyes[mini(int(args.end), spec.eyes.size() - 1)].position
	var eye := Vector3(e[0], e[1], e[2])
	var forward := -1.0 if eye.z < 0.0 else 1.0
	if key == "wap7": eye = Vector3(-0.78, 3.10, -8.25)
	# Seen from inside: the glass of this car turns clear, as in the game.
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		for s in mesh.mesh.get_surface_count():
			var material: Material = mesh.get_active_material(s)
			if material is ShaderMaterial and material.get_meta("optical_glass", false):
				var role := material.resource_name.to_lower()
				if (key != "wap7" and spec.get("detailed_materials", false)) or "laminated_cab_glass" in role or "windscreen" in role:
					mesh.set_surface_override_material(s, View.clear_glass(material))
			if material is StandardMaterial3D and material.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
				mesh.set_surface_override_material(s, View.clear_glass(material))
	var cab_light := OmniLight3D.new()
	cab_light.position = eye + Vector3(0.6, 0.45, 0.6 * -forward)
	cab_light.light_energy = 0.5 if args.night else 0.2
	cab_light.omni_range = 3.5
	cab_light.light_color = Color(1.0, 0.92, 0.78)
	model.add_child(cab_light)
	screen = Windshield.new()
	model.add_child(screen)
	var model_eye: Vector3 = model.transform.affine_inverse() * eye
	if not screen.setup(model, key, model_eye, forward, args.quality):
		push_error("no windscreen on " + key)
	print("BENCH %s: glass %s m, rake %.0f, panes %d, wipers %s" % [key, screen.glass.get("size"), screen.glass.get("rake_deg", 0.0), screen.glass.get("panes", []).size(),
		str(screen.wipers.map(func(w): return "%s r%.2f %s park %.0f far %.0f" % ["plain" if w.plain else "model", w.r1, w.pivot, rad_to_deg(w.park), rad_to_deg(w.far)]))])
	screen.set_cab_visible(args.view == "cab")
	wipers.choice = args.wipers
	camera = Camera3D.new()
	camera.fov = args.fov
	camera.near = 0.05
	camera.far = 2000.0
	world.add_child(camera)
	if args.view == "front":
		var glass_frame: Transform3D = screen.glass.frame
		var centre := glass_frame * Vector3(screen.glass.size.x * 0.5, screen.glass.size.y * 0.5, 0.0)
		camera.global_transform = Transform3D(Basis.IDENTITY, Vector3(0.2, centre.y + 0.25, centre.z + forward * 2.6)).looking_at(centre, Vector3.UP)
	else:
		camera.global_transform = Transform3D(Basis.looking_at(Vector3(0, -0.06, forward), Vector3.UP), eye)
	camera.current = true

var coach_material: ShaderMaterial

func _coach(model: Node3D, key: String, world: Node3D) -> void:
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		for s in mesh.mesh.get_surface_count():
			var material: Material = mesh.get_active_material(s)
			if preload("res://game/cab_glass.gd").is_window_material(material):
				mesh.set_surface_override_material(s, View.clear_glass(material))
	var mesh: ArrayMesh = preload("res://game/window_panes.gd").of(model, key, []).side
	coach_material = ShaderMaterial.new()
	coach_material.shader = preload("res://game/shaders/coach_window_rain.gdshader")
	coach_material.render_priority = 20
	var overlay := MeshInstance3D.new()
	overlay.mesh = mesh
	overlay.material_override = coach_material
	model.add_child(overlay)
	var light := OmniLight3D.new()
	light.position = Vector3(0, 3.0, 0); light.omni_range = 6.0; light.light_energy = 0.8 if args.night else 0.3
	model.add_child(light)
	camera = Camera3D.new()
	camera.fov = args.fov
	camera.near = 0.05
	world.add_child(camera)
	# A window seat on the left, looking out and a little ahead (the train runs towards -z).
	camera.global_transform = Transform3D(Basis.looking_at(Vector3(-1.0, -0.05, -0.55), Vector3.UP), Vector3(-0.55, 2.45, 0.3))
	camera.current = true
	print("BENCH %s coach windows: %d vertices" % [key, mesh.get_faces().size() if mesh != null else 0])

func Stock():
	return preload("res://sim/stock/ported_stock.gd")

func _process(delta: float) -> bool:
	t += delta
	if coach_material != null:
		for kv in [["time", t], ["speed", args.speed], ["wet", clampf(0.35 + args.rain, 0.0, 1.0)], ["rain", args.rain], ["back", 1.0], ["night", 1.0 if args.night else 0.0]]:
			coach_material.set_shader_parameter(kv[0], kv[1])
		if t >= next_shot:
			if shot >= int(args.frames): return true
			_capture.call_deferred(shot); shot += 1; next_shot = t + args.interval
		return false
	wipers.update(delta, args.rain, args.speed)
	screen.rain = args.rain
	screen.roof_pour = args.pour
	screen.speed = args.speed
	screen.crosswind = args.crosswind
	screen.night = 1.0 if args.night else 0.0
	screen.spill = 0.6 if args.night else 0.0
	screen.wiper_sweep = Wipers.sweep(wipers.phase)
	screen.update(delta)
	if args.debug == 1 and screen.get("_film") != null: screen._film.set_shader_parameter("debug_state", 1)
	if args.debug == 2 and screen.get("_drop_mat") != null: screen._drop_mat.set_shader_parameter("debug_solid", 1)
	if t >= next_shot:
		if shot >= int(args.frames):
			var d = screen.drops
			if d != null:
				var radii := []
				for i in d.n: radii.append(d.pr[i] * 1000.0)
				radii.sort()
				print("BENCH drops on glass: %d, radius mm median %.2f, p90 %.2f, max %.2f, moving %d; stats %s" % [d.n,
					radii[radii.size() / 2] if not radii.is_empty() else 0.0, radii[int(radii.size() * 0.9)] if not radii.is_empty() else 0.0,
					radii.back() if not radii.is_empty() else 0.0, Array(d.moving).slice(0, d.n).count(1), d.stats])
			return true
		_capture.call_deferred(shot)
		shot += 1
		next_shot = t + args.interval
	return false

func _capture(index: int) -> void:
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var path := "%s_%02d.png" % [args.out, index]
	image.save_png(path)
	print("BENCH saved %s (phase %.2f, mode %s)" % [path, wipers.phase, wipers.mode])
