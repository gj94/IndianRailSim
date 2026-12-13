extends SceneTree
## A close look at the birds of game/sky_water_life.gd without building the world (agent
## skywater): the meshes in both poses and their movement, as contact sheets of frames.
##
##   <godot> --path . --resolution 1600x900 --script res://tools/sky_water_preview.gd -- [--scene=poses|flush|wheel|line] [--out=<folder>]
##
## poses: every bird standing (front row) and flying in place (back row), 12 frames 1/12 s apart.
## flush: a group of egrets put up at the first frame, 12 frames 2 s apart, from 60 m.
## wheel: kites and pigeons wheeling, 12 frames .5 s apart.
## line:  egrets and crows crossing, 12 frames .5 s apart.
const Meshes := preload("res://game/sky_water_meshes.gd")
const SHADER := preload("res://game/shaders/sky_water_bird.gdshader")

var stage: Node3D
var cam: Camera3D
var mats: Array = []

func _initialize() -> void:
	var scene := "poses"; var out := "res://.local/life/skywater"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--scene="): scene = a.trim_prefix("--scene=")
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	stage = Node3D.new(); root.add_child(stage)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(.55, .68, .82)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(.7, .75, .8)
	env.environment.ambient_light_energy = .7
	stage.add_child(env)
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-50, 30, 0); sun.light_energy = 1.6
	stage.add_child(sun)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new(); plane.size = Vector2(600, 600)
	var gm := StandardMaterial3D.new(); gm.albedo_color = Color(.22, .36, .16)
	ground.mesh = plane; ground.material_override = gm
	stage.add_child(ground)
	cam = Camera3D.new(); cam.fov = 40; cam.far = 3000
	stage.add_child(cam); cam.make_current()
	var step := 1.0 / 12.0
	match scene:
		"poses":
			var x := -3.0
			for kind: String in Meshes.BIRDS:
				_birds(kind, {mode = 0, strike = 1.0, stalk = 0.0}, [Transform3D(Basis(Vector3.UP, -1.2), Vector3(x, 0, 0))], [Color(.3, -1, 0, 0)])
				_birds(kind, {mode = 2, speed = 0.0, spread = 0.0, flap_rate = 3.0, line_length = 3000.0, wander = 0.0}, [Transform3D(Basis(), Vector3(x, 0, -1.2))], [Color(.3, .37, .012, .5)])
				x += 1.5
			cam.look_at_from_position(Vector3(0, 1.1, 5.2), Vector3(0, .55, -.5))
		"flush":
			var t := []; var c := []
			for i in 7:
				t.append(Transform3D(Basis(Vector3.UP, i * 1.3), Vector3(sin(i * 2.1) * 6.0, 0, cos(i * 1.7) * 6.0)))
				c.append(Color(fposmod(i * .137 + .05, 1.0), 0.0, .75, 0))
			_birds("egret", {mode = 0, strike = .5, stalk = 1.5, loop_shape = Vector4(75, 45, 11, 23), spread = 9.0, flap_rate = 2.9, flap_amp = .8}, t, c)
			cam.look_at_from_position(Vector3(34, 2.6, 30), Vector3(0, 5, -22)); cam.fov = 62
			step = .55
		"wheel":
			_birds("kite", {mode = 1, glide = .9, speed = 8.5, flap_rate = 2.4, flap_amp = .45, spread = 0.0}, [Transform3D(), Transform3D()], [Color(.2, .22, .2, .3), Color(.7, .15, .14, .8)])
			var t := []; var c := []
			for i in 16:
				t.append(Transform3D(Basis(), Vector3(30, 0, 0))); c.append(Color(fposmod(i * .173 + .02, 1.0), .14, .12, .4))
			_birds("pigeon", {mode = 1, glide = .22, speed = 13.0, flap_rate = 6.5, flap_amp = 1.0, spread = 11.0}, t, c)
			cam.look_at_from_position(Vector3(0, 1.7, 70), Vector3(10, 16, 0)); cam.fov = 50
			step = .5
		"line":
			var t := []; var c := []
			for i in 11:
				t.append(Transform3D()); c.append(Color(fposmod(i * .173 + .02, 1.0), .02, .3, .5))
			_birds("egret", {mode = 2, speed = 10.5, flap_rate = 2.7, flap_amp = .75, spread = 16.0, formation = .8}, t, c)
			t = []; c = []
			for i in 20:
				t.append(Transform3D()); c.append(Color(fposmod(i * .173 + .02, 1.0), .05, .22, .5))
			_birds("crow", {mode = 2, speed = 9.5, flap_rate = 3.6, flap_amp = .85, spread = 55.0, glide = .12}, t, c)
			cam.look_at_from_position(Vector3(0, 1.7, 90), Vector3(0, 24, 0)); cam.fov = 50
			step = .5
	if scene == "boats":
		var x := -18.0
		for kind: String in Meshes.BOATS:
			var spec: Dictionary = Meshes.BOATS[kind]
			for part in ["", "_wake"]:
				if part == "_wake" and not spec.get("wake", true): continue
				var m := ShaderMaterial.new()
				m.shader = load("res://game/shaders/sky_water_boat.gdshader") if part == "" else load("res://game/shaders/sky_water_wake.gdshader")
				m.set_shader_parameter("turn_radius", 0.01); m.set_shader_parameter("stroke", spec.stroke); m.set_shader_parameter("surge", spec.surge)
				mats.append(m)
				var mm := MultiMesh.new()
				mm.transform_format = MultiMesh.TRANSFORM_3D; mm.use_custom_data = true
				mm.mesh = Meshes.boat(kind) if part == "" else Meshes.wake(spec.length, spec.length * .2)
				mm.instance_count = 1
				mm.set_instance_transform(0, Transform3D(Basis(Vector3.UP, -1.1), Vector3(x, .02, 0)))
				mm.set_instance_custom_data(0, Color(.3, .001, float(spec.speed) * .00001 if part == "" else float(spec.speed) * .1, 0.0))
				mm.custom_aabb = AABB(Vector3(-200, -5, -200), Vector3(400, 30, 400))
				var node := MultiMeshInstance3D.new(); node.multimesh = mm; node.material_override = m
				stage.add_child(node)
			x += 6.0 + float(spec.length) * .45
		var water := StandardMaterial3D.new(); water.albedo_color = Color(.16, .22, .20); water.roughness = .25
		ground.material_override = water
		cam.look_at_from_position(Vector3(31, 2.6, 11), Vector3(29, 1.0, 0)); cam.fov = 60
		step = .8
	if scene == "game":
		# The game's own materials and a tile-like node, to check what a tile shows.
		var Life = load("res://game/sky_water_life.gd")
		Life.prepare()
		for name in ["pigeon", "kite"]:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D; mm.use_custom_data = true
			mm.mesh = Life.meshes[Life.KINDS[name].mesh]; mm.instance_count = 8
			for i in 8:
				mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * 1.21), Vector3(218.5, 5.7, 193.3)))
				mm.set_instance_custom_data(i, Color(fposmod(.1259 + i * .137, 1.0), .3952, .2581, .2149))
			mm.custom_aabb = AABB(Vector3(128, 5.7, 103), Vector3(180, 60, 180))
			var node := MultiMeshInstance3D.new(); node.multimesh = mm; node.material_override = Life.materials[name]
			node.position = Vector3(512, 0, 512)
			node.visibility_range_end = 650.0; node.visibility_range_end_margin = 40.0
			stage.add_child(node)
			mats.append(Life.materials[name])
			Life.materials[name].set_shader_parameter("mark", 1.0)
		cam.look_at_from_position(Vector3(512 + 218 + 55, 50, 512 + 193 + 45), Vector3(512 + 218, 30, 512 + 193)); cam.fov = 70
		step = .5
	if scene in ["fireflies", "aircraft", "night-aircraft", "lily"]:
		var Life = load("res://game/sky_water_life.gd")
		Life.prepare()
		if scene == "fireflies":
			env.environment.background_color = Color(.01, .012, .02); env.environment.ambient_light_energy = .02; sun.visible = false
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D; mm.use_custom_data = true
			mm.mesh = Life.meshes["firefly"]; mm.instance_count = 60
			for i in 60:
				var h := fposmod(sin(i * 12.9898) * 43758.5453, 1.0); var k := fposmod(sin(i * 78.233) * 43758.5453, 1.0)
				mm.set_instance_transform(i, Transform3D(Basis(), Vector3((h - .5) * 30.0, .5 + k * 3.0, -8.0 - fposmod(i * 7.3, 40.0))))
				mm.set_instance_custom_data(i, Color(k, floorf(i / 10.0) * .13, 0, 0))
			mm.custom_aabb = AABB(Vector3(-50, 0, -60), Vector3(100, 10, 70))
			var node := MultiMeshInstance3D.new(); node.multimesh = mm; node.material_override = Life.materials["firefly"]
			Life.materials["firefly"].set_shader_parameter("active", 1.0)
			stage.add_child(node); mats.append(Life.materials["firefly"])
			cam.look_at_from_position(Vector3(0, 2.2, 6), Vector3(0, 2, -20)); cam.fov = 60
			step = .12
		elif scene == "lily":
			var node := MeshInstance3D.new(); node.mesh = Life.meshes["lily"]; node.material_override = Life.materials["lily"]
			node.position = Vector3(0, .02, 0); stage.add_child(node)
			var water := StandardMaterial3D.new(); water.albedo_color = Color(.10, .15, .13); water.roughness = .2
			ground.material_override = water
			cam.look_at_from_position(Vector3(3, 2.2, 6), Vector3(0, 0, 0)); cam.fov = 50
		else:
			var node := MeshInstance3D.new(); node.mesh = Life.meshes["aircraft"]; node.material_override = Life.materials["aircraft"]
			node.custom_aabb = AABB(Vector3(-1e7, -1e5, -1e7), Vector3(2e7, 2e5, 2e7)); stage.add_child(node)
			mats.append(Life.materials["aircraft"])
			var dark := scene == "night-aircraft"
			Life.materials["aircraft"].set_shader_parameter("night", 1.0 if dark else 0.0)
			Life.materials["aircraft"].set_shader_parameter("day", 0.0 if dark else 1.0)
			if dark: env.environment.background_color = Color(.01, .012, .03); sun.visible = false
			cam.look_at_from_position(Vector3(0, 2, 0), Vector3(0, 40, -20)); cam.fov = 75
			step = (33.0 if not dark else .13)
	if scene == "flutter":
		var m := ShaderMaterial.new(); m.shader = load("res://game/shaders/sky_water_flutter.gdshader")
		mats.append(m)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D; mm.use_custom_data = true
		mm.mesh = Meshes.flutterer(); mm.instance_count = 16
		for i in 16:
			mm.set_instance_transform(i, Transform3D(Basis(), Vector3((i % 4) * 2.0 - 3.0, 1.0, -(i / 4) * 1.5)))
			mm.set_instance_custom_data(i, Color(fposmod(i * .173 + .05, 1.0), fposmod(i * .31, 1.0), 1.0 if i % 4 == 3 else 0.0, 0))
		mm.custom_aabb = AABB(Vector3(-30, -1, -30), Vector3(60, 8, 60))
		var node := MultiMeshInstance3D.new(); node.multimesh = mm; node.material_override = m
		stage.add_child(node)
		cam.look_at_from_position(Vector3(0, 1.4, 6), Vector3(0, 1.0, -2)); cam.fov = 50
		step = .09
	if scene == "bank":
		# From the middle of a pigeon's and a kite's wheel, level with them: the wing nearer the
		# camera (the inside of the turn) must be the lower one.
		_birds("kite", {mode = 1, glide = 1.0, speed = 8.5, flap_rate = 2.4, flap_amp = .45, spread = 0.0, big = 5.0}, [Transform3D()], [Color(.2, .30, .10, .3)])
		_birds("pigeon", {mode = 1, glide = 1.0, speed = 13.0, flap_rate = 6.5, flap_amp = 1.0, spread = 0.0, big = 5.0}, [Transform3D()], [Color(.6, .22, .10, .3)])
		cam.look_at_from_position(Vector3(0, 10.5, 0), Vector3(30, 10, 0)); cam.fov = 100
		step = .9
	if scene == "rings":
		var m := ShaderMaterial.new(); m.shader = load("res://game/shaders/sky_water_ring.gdshader")
		mats.append(m)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D; mm.use_custom_data = true
		var quad := PlaneMesh.new(); quad.size = Vector2(1, 1)
		mm.mesh = quad; mm.instance_count = 14
		for i in 14:
			mm.set_instance_transform(i, Transform3D(Basis(), Vector3((i % 5) * 9.0 - 18.0, .03, -(i / 5) * 9.0)))
			mm.set_instance_custom_data(i, Color(fposmod(i * .173 + .05, 1.0), 0, 0, 0))
		mm.custom_aabb = AABB(Vector3(-60, -1, -60), Vector3(120, 4, 120))
		var node := MultiMeshInstance3D.new(); node.multimesh = mm; node.material_override = m
		stage.add_child(node)
		var water := StandardMaterial3D.new(); water.albedo_color = Color(.10, .15, .13); water.roughness = .2
		ground.material_override = water
		cam.look_at_from_position(Vector3(0, 4.5, 16), Vector3(0, 0, -6)); cam.fov = 60
		step = .6
	var frames: Array = []
	for i in 12:
		for m: ShaderMaterial in mats: m.set_shader_parameter("clock_shift", (i * step) if scene not in ["wheel", "line", "aircraft", "night-aircraft", "bank"] else (40.0 + i * step if scene in ["wheel", "line", "bank"] else 180.0 + i * step))
		for k in 3: await process_frame
		await RenderingServer.frame_post_draw
		frames.append(root.get_texture().get_image())
	var w: int = frames[0].get_width() / 2; var h: int = frames[0].get_height() / 2
	var sheet := Image.create(w * 4, h * 3, false, Image.FORMAT_RGB8)
	for i in 12:
		var f: Image = frames[i]
		f.convert(Image.FORMAT_RGB8); f.resize(w, h, Image.INTERPOLATE_LANCZOS)
		sheet.blit_rect(f, Rect2i(0, 0, w, h), Vector2i((i % 4) * w, (i / 4) * h))
	var path := out.path_join("preview-%s.png" % scene)
	sheet.save_png(path)
	frames[0].save_png(out.path_join("preview-%s-first.png" % scene))
	print("PREVIEW ", ProjectSettings.globalize_path(path))
	quit()

func _birds(kind: String, settings: Dictionary, transforms: Array, customs: Array) -> void:
	var m := ShaderMaterial.new(); m.shader = SHADER
	for key: String in settings: m.set_shader_parameter(key, settings[key])
	m.set_shader_parameter("neck_pivot", Meshes.neck_pivot(kind))
	mats.append(m)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D; mm.use_custom_data = true
	mm.mesh = Meshes.bird(kind); mm.instance_count = transforms.size()
	for i in transforms.size():
		mm.set_instance_transform(i, transforms[i]); mm.set_instance_custom_data(i, customs[i])
	mm.custom_aabb = AABB(Vector3(-2000, -10, -2000), Vector3(4000, 300, 4000))
	var node := MultiMeshInstance3D.new(); node.multimesh = mm; node.material_override = m
	stage.add_child(node)
