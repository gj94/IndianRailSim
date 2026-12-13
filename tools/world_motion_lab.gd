extends SceneTree
## A small stage for the world's motion (agent motion, docs/world-motion.md): palms, a washing
## line, flags, bunting, a hanging sari, kitchen smoke and lit windows on a plain ground, with
## a wind you choose. It needs none of the railway, so it starts in a second and shows
## shader errors at once. Windowed (it renders); film it with --write-movie.
##
##   <godot> --path . --resolution 1280x720 [--write-movie x.avi --fixed-fps 30]
##       --script res://tools/world_motion_lab.gd -- [--wind=<m/s>] [--frames=<n>] [--view=all|palm|cloth|smoke|lights]
##       [--night] [--shot=<abs png>]
## The wind is steady with gusts, towards the monsoon's side (TRAIN_GAME_WORLD_MOTION_TEST).
const WorldMotion := preload("res://game/world_motion.gd")
var args := {}
var frames := 150
var done := 0
var cam: Camera3D
var _motion

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=")
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	frames = int(args.get("frames", "150"))
	var wind := float(args.get("wind", "2"))
	OS.set_environment("TRAIN_GAME_WORLD_MOTION_TEST", "wind=%s" % wind)
	var stage := Node3D.new(); stage.name = "Lab"
	root.add_child(stage)
	var night: bool = args.has("night")
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(.02, .03, .06) if night else Color(.62, .74, .88)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(.10, .12, .2) if night else Color(.75, .8, .9)
	env.ambient_light_energy = .25 if night else .8
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new(); we.environment = env; stage.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, 35, 0); sun.light_energy = .04 if night else 1.4; sun.shadow_enabled = true
	stage.add_child(sun)
	RenderingServer.global_shader_parameter_set("train_night_glow", 1.8 if night else 0.0)
	var ground := MeshInstance3D.new(); var plane := PlaneMesh.new(); plane.size = Vector2(600, 200)
	var gm := StandardMaterial3D.new(); gm.albedo_color = Color(.23, .30, .16); gm.roughness = 1.0
	plane.material = gm; ground.mesh = plane; stage.add_child(ground)
	cam = Camera3D.new(); cam.fov = 60; stage.add_child(cam)
	var view: String = args.get("view", "all")
	if view in ["all", "palm"]: _palms(stage)
	if view in ["all", "cloth", "flag", "uv2"]: _cloth(stage)
	for extra in ["smoke", "lights", "spin", "flame", "mist", "slip", "plant", "drape"]:
		if view in ["all", extra] and has_method("_" + extra): call("_" + extra, stage, night)
	if view == "temple": _flame(stage, night)
	match view:
		"palm": _aim(Vector3(0, 6.5, 22), Vector3(0, 8.5, 0) if not args.has("shadowmesh") else Vector3(2, 1.0, 2))
		"cloth": _aim(Vector3(-6.5, 2.2, 9.0), Vector3(3.5, 1.9, 0))
		"uv2": _aim(Vector3(-6.5, 4.75, 4.2), Vector3(0, 4.2, 3.0))
		"flag": _aim(Vector3(7.0, 3.2, 7.5), Vector3(8.0, 3.6, 1.5))
		"smoke": _aim(Vector3(30, 3.0, 16), Vector3(30, 4.5, 0))
		"lights": _aim(Vector3(60, 3.0, 30), Vector3(60, 4.6, 0))
		"spin": _aim(Vector3(90, 2.0, 9), Vector3(90, 2.2, 0))
		"slip": _aim(Vector3(143, 1.7, 7.5), Vector3(156, .9, 2.5))
		"mist": _aim(Vector3(250, 3.4, 60), Vector3(262, 2.0, 0))
		"drape": _aim(Vector3(-401.5, 1.5, 6.2), Vector3(-409, .8, 4.2))
		"plant": _aim(Vector3(300, 3.2, 14), Vector3(302, 3.0, 0))
		"flame": _aim(Vector3(184, 2.2, 11.5), Vector3(184, 1.8, 0))
		"temple": _aim(Vector3(196, 3.0, -2), Vector3(201, 2.5, -22))
		"compile": _aim(Vector3(128, 1.5, 12), Vector3(128, 1.0, 0))
		_: _aim(Vector3(4, 4.5, 30), Vector3(4, 5.0, 0))
	if view == "compile": _compile(stage, night)
	var clock := LabView.new()
	clock.day_night.state.hour = float(args.get("hour", "21" if night else "7"))
	_motion = WorldMotion.attach(stage, clock)
	if view == "wake":
		_slip(stage, night)
		view = "slip"
	# (In "slip" the lab is the train: it stops the node's own feed each frame, see _slip.)

class LabClock:
	var state := {hour = 7.0}
class LabView:
	var day_night := LabClock.new()

func _aim(eye: Vector3, target: Vector3) -> void:
	cam.look_at_from_position(eye, target)

func _process(_delta: float) -> bool:
	done += 1
	if args.has("debug") and done % 30 == 0: print("LAB frame %d wind phase %.2f test '%s' processing %s" % [done, _motion._test_phase, _motion._test, _motion.is_processing()])
	if done == frames - 2 and args.has("shot"):
		root.get_texture().get_image().save_png(args.shot)
	return done >= frames

# --- palms: the game's own models and materials ------------------------------------------
## The library's own tuning (game/scenery_library.gd tune_mesh), done here by hand so the lab
## does not load the whole game (and runs while another agent's script is mid-edit).
const CROWNS := {"Coconut_Tall_A": Vector3(.99, 11.74, 0.0), "Coconut_Leaning_B": Vector3(3.05, 8.70, 0.0), "Coconut_Juvenile_C": Vector3(.11, 2.28, 0.0)}
func _palms(stage: Node3D) -> void:
	var at := [["Coconut_Tall_A", Vector3(-7, 0, 0), .4], ["Coconut_Leaning_B", Vector3(1, 0, -4), 2.1], ["Coconut_Juvenile_C", Vector3(7, 0, 3), 1.0], ["Coconut_Tall_A", Vector3(12, 0, -6), 3.0]]
	var made := {}
	for item in at:
		var mesh: Mesh = made.get(item[0])
		if mesh == null:
			mesh = (load("res://assets/models/trackside/batched/KL_LS_%s.res" % item[0]) as Mesh).duplicate()
			made[item[0]] = mesh
			var crown: Vector3 = CROWNS[item[0]]
			for surface in mesh.get_surface_count():
				var mat := mesh.surface_get_material(surface)
				if mat is ShaderMaterial and mat.shader != null and mat.shader.resource_path.ends_with("scenery_palette.gdshader"):
					var moving: ShaderMaterial = mat.duplicate()
					moving.set_shader_parameter("frond_wind_on", true); moving.set_shader_parameter("frond_crown", crown)
					mesh.surface_set_material(surface, WorldMotion.opt_in(moving))
				elif mat is StandardMaterial3D and (mat.resource_name.ends_with("Coconut_Frond") or mat.resource_name.ends_with("Coconut_Old_Fawn")):
					var frond := ShaderMaterial.new(); frond.shader = load("res://game/shaders/scenery_frond.gdshader")
					frond.set_shader_parameter("frond_crown", crown)
					frond.set_shader_parameter("albedo_texture", mat.albedo_texture); frond.set_shader_parameter("normal_texture", mat.normal_texture)
					if mat.resource_name.ends_with("Coconut_Frond"): frond.set_shader_parameter("albedo_tint", Vector3(.52, .63, .38))
					mesh.surface_set_material(surface, WorldMotion.opt_in(frond))
		var node := MeshInstance3D.new(); node.mesh = mesh
		node.position = item[1] + Vector3(0, 0, -4) if args.get("view", "all") == "all" else item[1]
		node.rotation.y = item[2]
		stage.add_child(node)
		if args.has("shadowmesh"):
			# As the game draws a palm's shadow: the model casts none, a position-only mesh casts it.
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var caster: Mesh = made.get("shadow " + item[0])
			if caster == null:
				caster = (load("res://assets/models/trackside/batched/KL_LS_%s_shadow.res" % item[0]) as Mesh).duplicate()
				made["shadow " + item[0]] = caster
				WorldMotion.dress_shadow("tf3_KL_LS_" + item[0], [{mesh = caster}])
			var shade := MeshInstance3D.new(); shade.mesh = caster; shade.transform = node.transform
			shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
			stage.add_child(shade)

# --- cloth ---------------------------------------------------------------------------------
## A sheet of rows x columns from the held edge `a`-`b` down by `drop`, UV2.x 0 at the held
## edge .. 1 at the free edge, UV2.y the piece's seed.
static func sheet(st: SurfaceTool, a: Vector3, b: Vector3, drop: Vector3, colour: Color, seed: float, rows := 6, cols := 4) -> void:
	var normal := (b - a).cross(drop).normalized()
	for r in rows:
		for c in cols:
			var corners := [[c, r], [c + 1, r], [c + 1, r + 1], [c, r], [c + 1, r + 1], [c, r + 1]]
			for k in corners:
				var u := float(k[0]) / cols; var v := float(k[1]) / rows
				st.set_normal(normal); st.set_color(colour); st.set_uv(Vector2(u, v)); st.set_uv2(Vector2(v, seed))
				st.add_vertex(a.lerp(b, u) + drop * v)

func _cloth(stage: Node3D) -> void:
	# The village's own washing line model, moved by the architecture shader's cloth_line.
	for pair in [["village_yard_wash", Vector3(-3, 0, 0)], ["village_yard_line", Vector3(5, 0, -3)]]:
		var path := "res://assets/models/scenery/%s.glb" % pair[0]
		if not ResourceLoader.exists(path): continue
		var scene: Node3D = (load(path) as PackedScene).instantiate()
		scene.position = pair[1]
		stage.add_child(scene)
		var mat := ShaderMaterial.new(); mat.shader = load("res://game/shaders/scenery_architecture.gdshader")
		mat.set_shader_parameter("instanced_palette", false)
		mat.set_shader_parameter("cloth_line", WorldMotion.WASHING_LINES[pair[0]])
		WorldMotion.opt_in(mat)
		for node in scene.find_children("*", "MeshInstance3D", true, false): (node as MeshInstance3D).material_override = mat
	# A flag on a pole (pin mode), a hanging sari and a row of bunting (UV2 mode).
	var pole := MeshInstance3D.new(); var cyl := CylinderMesh.new(); cyl.top_radius = .025; cyl.bottom_radius = .03; cyl.height = 4.0
	pole.mesh = cyl; pole.position = Vector3(9.5, 2.0, 1.0); stage.add_child(pole)
	var flag := MeshInstance3D.new(); var quad := PlaneMesh.new(); quad.size = Vector2(.9, .6); quad.subdivide_width = 8; quad.subdivide_depth = 3
	quad.orientation = PlaneMesh.FACE_Z
	flag.mesh = quad; flag.position = Vector3(9.5 + .45, 3.65, 1.0)
	var fm := WorldMotion.flag(.9, Vector3(-.45, 0, 0), Vector3(1, 0, 0), Color(.85, .12, .1))
	flag.material_override = fm; stage.add_child(flag)
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	sheet(st, Vector3(-9.0, 1.6, 2), Vector3(-7.8, 1.6, 2), Vector3(0, -1.3, 0), Color(.75, .1, .3), .3, 8, 5)
	var hung := MeshInstance3D.new(); hung.mesh = st.commit(); hung.material_override = WorldMotion.cloth(false, 1.3)
	stage.add_child(hung)
	st = SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var colours := [Color(.85, .12, .10), Color(.98, .80, .12), Color(.12, .35, .75), Color(.95, .95, .92), Color(.10, .55, .25)]
	for i in 22:
		var x := -5.0 + i * .42
		var y := 4.6 - .5 * 4.0 * (i / 22.0) * (1.0 - i / 22.0)
		var p := Vector3(x, y, 3.0); var q := Vector3(x + .36, y, 3.0); var tip := Vector3(x + .18, y - .32, 3.0)
		for corner in [[p, 0.0], [q, 0.0], [tip, 1.0]]:
			st.set_normal(Vector3(0, 0, 1)); st.set_color(colours[i % 5]); st.set_uv2(Vector2(corner[1], fposmod(i * .37, 1.0))); st.add_vertex(corner[0])
	var bunting := MeshInstance3D.new(); bunting.mesh = st.commit(); bunting.material_override = WorldMotion.cloth(true, .34)
	if args.has("gain"): (bunting.material_override as ShaderMaterial).set_shader_parameter("flutter", float(args.gain))
	if args.has("len"): (bunting.material_override as ShaderMaterial).set_shader_parameter("cloth_length", float(args.len))
	var bm := bunting.material_override as ShaderMaterial
	print("LAB bunting flag %s streams %s length %s flutter %s uv2 %s" % [bm.get_shader_parameter("flag"), bm.get_shader_parameter("streams"), bm.get_shader_parameter("cloth_length"), bm.get_shader_parameter("flutter"), bm.get_shader_parameter("use_uv2")])
	stage.add_child(bunting)

# --- smoke: two kitchens and a smouldering heap ---------------------------------------------
func _smoke(stage: Node3D, _night: bool) -> void:
	WorldMotion.smoke_prepare()
	if WorldMotion._smoke_mesh == null: return
	for x in [24.0, 36.0]:
		var house := MeshInstance3D.new(); var box := BoxMesh.new(); box.size = Vector3(7, 3.2, 6)
		var hm := StandardMaterial3D.new(); hm.albedo_color = Color(.8, .72, .55); box.material = hm
		house.mesh = box; house.position = Vector3(x, 1.6, 0); stage.add_child(house)
		var roof := MeshInstance3D.new(); var prism := PrismMesh.new(); prism.size = Vector3(8.4, 1.8, 7.2)
		var rm := StandardMaterial3D.new(); rm.albedo_color = Color(.55, .25, .16); prism.material = rm
		roof.mesh = prism; roof.position = Vector3(x, 4.1, 0); stage.add_child(roof)
	var trees := MeshInstance3D.new(); var wall := BoxMesh.new(); wall.size = Vector3(60, 14, 2)
	var tm := StandardMaterial3D.new(); tm.albedo_color = Color(.08, .16, .06); wall.material = tm
	trees.mesh = wall; trees.position = Vector3(30, 7, -14); stage.add_child(trees)
	var sources := [{at = Vector3(24, 3.5, -1.5), kind = 0, seed = .2, thick = 1.0, size = 1.0}, {at = Vector3(36, 3.5, -1.5), kind = 0, seed = .7, thick = .6, size = .9},
		{at = Vector3(30, .3, 5), kind = 1, seed = .45, thick = 1.0, size = .65}]
	if args.has("steam"):
		# After a shower: a wet road across the front and the two roofs steam in the sun (--hour=11).
		var State = load("res://game/weather_state.gd")
		State.wetness = 1.0; State.rain = 0.0; State.cover = .2
		var road := MeshInstance3D.new(); var strip := PlaneMesh.new(); strip.size = Vector2(60, 5)
		var sm := StandardMaterial3D.new(); sm.albedo_color = Color(.05, .05, .055); sm.roughness = .25; strip.material = sm
		road.mesh = strip; road.position = Vector3(30, .02, 9); stage.add_child(road)
		sources = WorldMotion.smoke_sources([], [{centre = Vector2(24, 0), floor_y = 0.0, detail = {kind = "house"}}, {centre = Vector2(36, 0), floor_y = 0.0, detail = {kind = "house"}}], Vector3(7, 0, 3),
			Callable(), [PackedVector2Array([Vector2(0, 9), Vector2(60, 9)])], func(_x: float, _z: float) -> float: return 0.0)
		print("LAB %d steam places" % sources.size())
	var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.use_custom_data = true
	mm.mesh = WorldMotion._smoke_mesh; mm.instance_count = sources.size()
	for i in sources.size():
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * float(sources[i].size)), sources[i].at))
		mm.set_instance_custom_data(i, Color(sources[i].seed, sources[i].kind, sources[i].thick, 0))
	var node := MultiMeshInstance3D.new(); node.multimesh = mm; stage.add_child(node)

# --- lights: a long wall of windows; the night comes on over the film ------------------------
var _wall_material: ShaderMaterial
func _lights(stage: Node3D, _night: bool) -> void:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Four "houses" side by side, each its own seed in COLOR.r (instanced_palette off), all window (category 4).
	for house in 4:
		var x0 := 60.0 - 26.0 + house * 13.0
		var colour := Color(.13 + house * .21, .3, .3, 4.0 / 15.0)
		for corner in [Vector3(0, 0, 0), Vector3(12.6, 9.4, 0), Vector3(12.6, 0, 0), Vector3(0, 0, 0), Vector3(0, 9.4, 0), Vector3(12.6, 9.4, 0)]:
			st.set_normal(Vector3(0, 0, 1)); st.set_color(colour); st.set_uv(Vector2(corner.x, corner.y)); st.add_vertex(Vector3(x0, 0, 0) + corner)
	var wall := MeshInstance3D.new(); wall.mesh = st.commit()
	_wall_material = ShaderMaterial.new(); _wall_material.shader = load("res://game/shaders/scenery_architecture.gdshader")
	_wall_material.set_shader_parameter("instanced_palette", false)
	WorldMotion.opt_in(_wall_material)
	wall.material_override = _wall_material; stage.add_child(wall)
	process_frame.connect(func():
		# Dusk over the first two thirds of the film, then full night.
		_wall_material.set_shader_parameter("window_night", clampf(float(done) / maxf(frames * .66, 1.0), 0.0, 1.0) if args.has("dusk") else 1.0))

# --- compile: every shader this work touches, on a quad, so a shader error shows at once ----
const TOUCHED := ["scenery_frond", "scenery_palette", "scenery_foliage", "verge_growth", "scenery_scanned_leaf", "scenery_sway", "kerala_paddy", "scenery_architecture",
	"night_window", "scenery_impostor", "world_motion_cloth", "world_motion_smoke", "world_motion_lamps", "world_motion_mist", "world_motion_wake_draw", "world_motion_shadow"]
func _compile(stage: Node3D, _night: bool) -> void:
	var i := 0
	for name in TOUCHED:
		var path := "res://game/shaders/%s.gdshader" % name
		if not ResourceLoader.exists(path): continue
		var quad := MeshInstance3D.new(); quad.mesh = QuadMesh.new()
		var mat := ShaderMaterial.new(); mat.shader = load(path)
		WorldMotion.opt_in(mat)
		quad.material_override = mat; quad.position = Vector3(120.0 + i * 1.5, 1.0, 0); stage.add_child(quad)
		i += 1
	print("LAB compiled %d shaders" % i)

# --- slip: the verge's own clumps beside a "track", and a train (a box) that runs past -----
var _train: MeshInstance3D
func _slip(stage: Node3D, _night: bool) -> void:
	var Verge = load("res://game/verge_growth.gd")
	var clump: ArrayMesh = Verge.mesh()
	var rng := RandomNumberGenerator.new(); rng.seed = 5
	var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.use_custom_data = true; mm.mesh = clump
	mm.instance_count = 420 if args.get("view", "all") != "wake" else 60
	for i in mm.instance_count:
		var variant: int = [0, 1, 3, 5, 7][rng.randi() % 5]
		var width := rng.randf_range(1.5, 2.6); var tall := rng.randf_range(.9, 1.25)
		var at := Vector3(150.0 + rng.randf_range(-45, 45), 0, rng.randf_range(2.6, 11.0))
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(width, width * tall, width)), at))
		mm.set_instance_custom_data(i, Color((variant + .5) / 8.0, rng.randf(), .4, .3))
	var node := MultiMeshInstance3D.new(); node.multimesh = mm; stage.add_child(node)
	# A lookout's flag on its stick in the cess, as game/work_sites.gd makes it.
	for fx in [152.0, 160.0]:
		var stick := MeshInstance3D.new(); var rod := CylinderMesh.new(); rod.top_radius = .012; rod.bottom_radius = .012; rod.height = 1.6
		stick.mesh = rod; stick.position = Vector3(fx, .8, 3.3); stage.add_child(stick)
		var flag := MeshInstance3D.new(); var quad := QuadMesh.new(); quad.size = Vector2(.42, .32); quad.subdivide_width = 5
		flag.mesh = quad; flag.material_override = WorldMotion.lookout_flag(); flag.position = Vector3(fx + .22, 1.42, 3.3); flag.rotation.y = PI * .5 if fx > 155.0 else 0.0
		stage.add_child(flag)
	_train = MeshInstance3D.new(); var box := BoxMesh.new(); box.size = Vector3(200, 3.6, 3.2)
	var bm := StandardMaterial3D.new(); bm.albedo_color = Color(.75, .68, .55); box.material = bm
	_train.mesh = box; stage.add_child(_train)
	var speed := float(args.get("speed", "30"))
	process_frame.connect(func():
		# The head starts 60 m short of the view's middle and runs through; the tail follows 200 m behind.
		var head := 150.0 - 60.0 + speed * done / 30.0
		_train.position = Vector3(head - 100.0, 2.3, 0)
		# "wake": riding at a door 50 m behind the head, leaning out, looking back along the train.
		if args.get("view", "all") == "wake": cam.look_at_from_position(Vector3(head - 50.0, 2.9, 2.3), Vector3(head - 80.0, 1.6, 3.2))
		var a := Vector4(head, 0, head - 66.0, 0)
		var b := Vector4(head - 133.0, 0, head - 200.0 - speed * WorldMotion.WAKE_SECONDS, 0)
		var v := Vector4(1, 0, speed, .5)
		_motion.set_process(false) # each frame: a node's _process is switched on again when it becomes ready
		_motion._test_frame(1.0 / 30.0)
		_motion.wake(Vector3(head - 20.0, 0, 0), Vector3(head - 90.0, 0, 0), Vector3(speed, 0, 0), 1.0 if head > 110.0 else 0.0)
		for m in WorldMotion.slip_materials():
			m.set_shader_parameter("world_motion_train", PackedVector4Array([a, b, v])))

# --- flame: a wayside shrine, a cross chapel and a petty shop with their lamps and bulbs -----
func _flame(stage: Node3D, night: bool) -> void:
	WorldMotion.lamps_prepare()
	var plan := []
	var x := 176.0
	for kind in ["village_shrine", "village_kurishupalli", "village_petty_shop", "village_petty_shop", "village_lottery"]:
		var path := "res://assets/models/scenery/%s.glb" % kind
		if not ResourceLoader.exists(path): continue
		var scene: Node3D = (load(path) as PackedScene).instantiate()
		scene.position = Vector3(x, 0, 0); scene.rotation.y = PI
		stage.add_child(scene)
		var mat := ShaderMaterial.new(); mat.shader = load("res://game/shaders/scenery_architecture.gdshader")
		mat.set_shader_parameter("instanced_palette", false)
		if WorldMotion.WASHING_LINES.has(kind):
			mat.set_shader_parameter("cloth_line", WorldMotion.WASHING_LINES[kind])
			mat.set_shader_parameter("cloth_line_z", WorldMotion.WASHING_LINES_Z.get(kind, Vector2(0, .3)))
		if WorldMotion.UMBRELLAS.has(kind): mat.set_shader_parameter("cloth_rock", WorldMotion.UMBRELLAS[kind])
		WorldMotion.opt_in(mat)
		for node in scene.find_children("*", "MeshInstance3D", true, false): (node as MeshInstance3D).material_override = mat
		plan.append({kind = kind, at = Vector3(x, 0, 0), angle = PI})
		x += 5.0
	# Every one lit, whatever its place's dice say: try places until each kind shows.
	var sources := []
	for shift in 40:
		var moved := []
		for item in plan:
			var copy: Dictionary = item.duplicate(); moved.append(copy)
		sources = WorldMotion.lamp_sources(moved, [], Vector3(shift * 7.3, 0, shift * 3.1), Callable())
		if sources.size() >= 13 + 4 + 13 + 14: break
	# A temple, scaled and turned as a fitted one is, with its lamp tower.
	if ResourceLoader.exists("res://assets/models/scenery/kerala_temple.glb"):
		var temple: Node3D = (load("res://assets/models/scenery/kerala_temple.glb") as PackedScene).instantiate()
		var pose := Transform3D(Basis(Vector3.UP, 2.6).scaled_local(Vector3(1.1, 1.0, .9)), Vector3(200, 0, -22))
		temple.transform = pose
		stage.add_child(temple)
		var tm := ShaderMaterial.new(); tm.shader = load("res://game/shaders/scenery_architecture.gdshader"); tm.set_shader_parameter("instanced_palette", false)
		for node in temple.find_children("*", "MeshInstance3D", true, false): (node as MeshInstance3D).material_override = tm
		sources.append_array(WorldMotion.lamp_sources([], [{centre = Vector2(200, -22), floor_y = 0.0, detail = {kind = "kerala_temple", position = Vector3(200, 0, -22), angle = 2.6, scale = Vector3(1.1, 1.0, .9)}}], Vector3.ZERO, Callable()))
	var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.use_custom_data = true
	mm.mesh = WorldMotion._lamp_mesh; mm.instance_count = sources.size()
	for i in sources.size():
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * float(sources[i].size)), sources[i].at))
		mm.set_instance_custom_data(i, Color(sources[i].seed, sources[i].kind, sources[i].place, sources[i].colour))
	var node := MultiMeshInstance3D.new(); node.multimesh = mm; stage.add_child(node)
	print("LAB %d lamps" % sources.size())

# --- mist: a level field with a few palms, the mist's sheets as a tile would lay them --------
func _mist(stage: Node3D, _night: bool) -> void:
	WorldMotion.mist_prepare(); WorldMotion.smoke_prepare()
	var land := func(_x: float, _z: float) -> Array: return [2, 0.0]
	var ground := func(_x: float, _z: float) -> float: return 0.0
	var sources := WorldMotion.mist_sources(Vector3.ZERO, land, ground, Callable())
	var misty := sources.size()
	if args.has("haze"):
		# The evening's smoke over a hamlet instead (--hour=18): houses close together on the field.
		sources.clear(); misty = 0
		var homes := []
		var hrng := RandomNumberGenerator.new(); hrng.seed = 4
		for i in 26:
			var at := Vector3(hrng.randf_range(200, 330), 0, hrng.randf_range(170, 290))
			homes.append(at)
			var house := MeshInstance3D.new(); var box := BoxMesh.new(); box.size = Vector3(8, 3.4, 7)
			var hm := StandardMaterial3D.new(); hm.albedo_color = Color(.8, .7, .55); box.material = hm
			house.mesh = box; house.position = at + Vector3(0, 1.7, -256); stage.add_child(house)
		sources = WorldMotion.haze_sources(Vector3.ZERO, homes, Callable())
	var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.use_custom_data = true
	mm.mesh = WorldMotion._mist_mesh; mm.instance_count = sources.size()
	for i in sources.size():
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, float(sources[i].seed) * TAU).scaled(Vector3.ONE * WorldMotion.MIST_SIZE), sources[i].at - Vector3(0, 0, 256)))
		mm.set_instance_custom_data(i, Color(sources[i].seed, sources[i].thick, 0.0 if i < misty else 1.0, 0))
	var node := MultiMeshInstance3D.new(); node.multimesh = mm; stage.add_child(node)
	var rng := RandomNumberGenerator.new(); rng.seed = 9
	for i in 40:
		var trunk := MeshInstance3D.new(); var cyl := CylinderMesh.new(); cyl.top_radius = .12; cyl.bottom_radius = .18; cyl.height = rng.randf_range(6, 12)
		var tm := StandardMaterial3D.new(); tm.albedo_color = Color(.2, .17, .12); cyl.material = tm
		trunk.mesh = cyl; trunk.position = Vector3(rng.randf_range(170, 420), cyl.height * .5, rng.randf_range(-200, 30)); stage.add_child(trunk)
		var crown := MeshInstance3D.new(); var ball := SphereMesh.new(); ball.radius = 2.6; ball.height = 3.4
		var cm := StandardMaterial3D.new(); cm.albedo_color = Color(.1, .22, .08); ball.material = cm
		crown.mesh = ball; crown.position = trunk.position + Vector3(0, cyl.height * .5, 0); stage.add_child(crown)
	print("LAB %d mist sheets" % sources.size())

# --- plant: the banana clump and the jackfruit tree, dressed as the library's _sway does ----
func _plant(stage: Node3D, _night: bool) -> void:
	var sway := {true: [4.7, .06, .10, .05], false: [8.4, .07, .12, .03]}
	var made := {}
	var dress := func(mesh: Mesh, banana: bool) -> void:
		for surface in mesh.get_surface_count():
			var source := mesh.surface_get_material(surface)
			var key := [source, banana]
			if not made.has(key):
				var mat: ShaderMaterial
				if source is StandardMaterial3D:
					mat = ShaderMaterial.new(); mat.shader = load("res://game/shaders/scenery_sway.gdshader")
					mat.set_shader_parameter("albedo", source.albedo_color)
					mat.set_shader_parameter("use_albedo_texture", source.albedo_texture != null)
					if source.albedo_texture != null: mat.set_shader_parameter("texture_albedo", source.albedo_texture)
					mat.set_shader_parameter("roughness", source.roughness)
				elif source is ShaderMaterial:
					mat = source.duplicate(); mat.set_shader_parameter("sway_on", true)
				else: continue
				var s: Array = sway[banana]
				mat.set_shader_parameter("sway_height", s[0]); mat.set_shader_parameter("sway_amp", s[1]); mat.set_shader_parameter("sway_lean", s[2]); mat.set_shader_parameter("sway_flap", s[3])
				made[key] = WorldMotion.opt_in(mat)
			mesh.surface_set_material(surface, made[key])
	var tree := MeshInstance3D.new(); tree.mesh = (load("res://assets/models/trackside/batched/KL_LS_Jackfruit_Tree.res") as Mesh).duplicate()
	dress.call(tree.mesh, false); tree.position = Vector3(306, 0, -3); stage.add_child(tree)
	var clump: Node3D = (load("res://assets/models/trackside/KL_LS_Banana_Clump.gltf") as PackedScene).instantiate()
	clump.position = Vector3(298, 0, 2); stage.add_child(clump)
	for node in clump.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		mi.mesh = mi.mesh.duplicate(); dress.call(mi.mesh, true)

# --- drape: a compound wall with washing spread on it, drawn as a tile draws it ---------------
class LabTile:
	var materials := {}
	var root: Node3D
	var origin := Vector3.ZERO
	var batch
	func _ground(_x: float, _z: float) -> float: return 0.0

func _drape(stage: Node3D, _night: bool) -> void:
	var tile := LabTile.new()
	tile.root = Node3D.new(); stage.add_child(tile.root)
	tile.batch = load("res://game/geographic_mesh.gd").new()
	WorldMotion.add_materials(tile.materials)
	var wall_material := StandardMaterial3D.new(); wall_material.albedo_color = Color(.78, .74, .64)
	var drawn := 0
	for i in 40:
		# Walls of 7 m in a row, turned a little, until a few have washing on them.
		var a := Vector2(-400.0 - drawn * 9.0, 4.0 + i * 13.0 * 0.0); var b := a + Vector2(7.0, .6)
		tile.origin = Vector3(i * 31.0, 0, i * 17.0)
		if WorldMotion.drape_on(a + Vector2(tile.origin.x, tile.origin.z), b + Vector2(tile.origin.x, tile.origin.z)).is_empty(): continue
		var wall := MeshInstance3D.new(); var box := BoxMesh.new(); box.size = Vector3(a.distance_to(b), 1.19, .31); box.material = wall_material # with its coping and posts
		wall.mesh = box; wall.position = Vector3((a.x + b.x) * .5, .595, (a.y + b.y) * .5); wall.rotation.y = -(b - a).angle()
		stage.add_child(wall)
		WorldMotion.drape(tile, a, b, 1.05, .2)
		drawn += 1
		if drawn >= 3: break
	tile.batch.finish(tile.root, tile.materials, "Lab")
	var tarp: ShaderMaterial = tile.materials[WorldMotion.TARP]
	print("LAB %d drapes; material flag %s uv2 %s outward %s on %s flutter %s; nodes %s" % [drawn, tarp.get_shader_parameter("flag"), tarp.get_shader_parameter("use_uv2"), tarp.get_shader_parameter("uv_marks_outward"), tarp.get_shader_parameter("world_motion"), tarp.get_shader_parameter("flutter"),
		tile.root.get_children().map(func(n): return [n.name, (n as MeshInstance3D).mesh.surface_get_format(0) & Mesh.ARRAY_FORMAT_TEX_UV2, (n as MeshInstance3D).material_override == tarp])])
