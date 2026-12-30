extends SceneTree
## How people sit in the coaches, from the side with the car's near wall taken away: every seat mark of a car as the crowd draws it
## (game/passenger_motion.gd seat(), sits_as(), what they hold). A plain light: for contact with seat, back and floor only.
##   <godot> --path . --resolution 1600x500 --script res://tools/look_seats.gd -- --people=<folder> --piece=<outfit seated>,<head> --out=<png>
##     --coach=ir_memu_dmc[,..] --z=-2 (or most: where the most seats are) --wide=4 (what part of the car, metres) --cut=1.2 (the car, never the people, is cut away beyond that) [--as=sit_with_bag] [--marks: at the marks themselves, as before]
const Motion := preload("res://game/passenger_motion.gd")
const Things := preload("res://game/passenger_things.gd")
var args := {}
var poses: RefCounted

func _initialize() -> void: run.call_deferred()
func run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--"): args[a.trim_prefix("--").get_slice("=", 0)] = a.get_slice("=", 1) if a.contains("=") else "1"
	var all: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/models/ported/manifest.json"))
	var stage := Node3D.new(); root.add_child(stage)
	var env := WorldEnvironment.new(); env.environment = Environment.new(); env.environment.background_mode = Environment.BG_COLOR; env.environment.background_color = Color(.55, .57, .6)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; env.environment.ambient_light_color = Color.WHITE; env.environment.ambient_light_energy = .75; stage.add_child(env)
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-35, 60, 0); sun.light_energy = .8; stage.add_child(sun)
	var cam := Camera3D.new(); cam.projection = Camera3D.PROJECTION_ORTHOGONAL; stage.add_child(cam); cam.current = true
	var sign_ := Label.new(); sign_.add_theme_font_size_override("font_size", 34); sign_.position = Vector2(16, 8); root.add_child(sign_)
	var pieces := PackedStringArray(String(args.piece).split(","))
	for id: String in String(args.coach).split(","):
		var car: Node3D = (load("res://assets/models/ported/%s.glb" % id) as PackedScene).instantiate(); stage.add_child(car); open(car, float(args.get("cut", "1.2")))
		var people := Node3D.new(); stage.add_child(people); var P: Array = all[id].passengers; var floor_y: float = P[0].position[1]
		for i in P.size():
			var s: Dictionary = P[i]; var at := Motion.seat(id, i); var sex: String = args.get("sex", "w")
			if at.has("none"): continue
			var way: String = args.get("as", Motion.sits_as(i * 97 + 5, sex, at))
			var mark := Transform3D(Basis.looking_at(Vector3(s.forward[0], 0, s.forward[2]).normalized()), Vector3(s.position[0], s.position[1], s.position[2]))
			var pose := mark if args.has("marks") else mark * (at.place as Transform3D)
			var data := Color(fposmod(i * .618 + .13, 1.0), Motion.told(way, 0.0 if args.has("marks") else at.feet), .3, 1.0)
			for piece in pieces: draw(people, load_piece(piece), pose, data, false)
			if Things.held(way) > 0: draw(people, {mesh = Things.mesh(Things.held(way), sex), info = {sex = sex}}, pose, data, true)
		var wide := float(args.get("wide", "5")); cam.size = wide * root.size.y / root.size.x
		# From their right-hand side (+x), through the near wall that open() took away.
		var z := float(args.get("z", "0"))
		if args.get("z", "") == "most":
			# (The part of the car with the most seats in it.)
			var most := -1
			for s: Dictionary in P:
				var there := P.filter(func(o): return absf(float(o.position[2]) - float(s.position[2])) < wide * .5 - .4).size()
				if there > most: most = there; z = s.position[2]
			sign_.text = "%s   %d seats, %d without a place, z %.1f" % [id, P.size(), P.filter(func(o): return Motion.seat(id, P.find(o)).has("none")).size(), z]
		cam.position = Vector3(6.2, floor_y + cam.size * .5 - .1, z); cam.rotation = Vector3(0, PI / 2, 0); cam.near = 1.0; cam.far = 9.0
		for k in 4: await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s_%s.png" % [args.out, id]); print("SEATS ", id)
		car.free(); people.free()
	quit()

## The near wall and what stands before it, taken away from the car alone: cut by the camera, an arm at the window was cut too and
## looked like a hole in the sleeve.
func open(car: Node3D, cut: float) -> void:
	var shader := Shader.new(); shader.code = "shader_type spatial; render_mode cull_disabled; uniform vec4 colour : source_color = vec4(1.0); uniform sampler2D map : source_color, hint_default_white; uniform float cut; varying float x; varying vec4 paint; uniform bool painted; void vertex() { x = (MODEL_MATRIX * vec4(VERTEX, 1.0)).x; paint = painted ? COLOR : vec4(1.0); } void fragment() { if (x > cut) { discard; } ALBEDO = (colour * texture(map, UV) * paint).rgb; ROUGHNESS = 0.8; }"
	for n: MeshInstance3D in car.find_children("*", "MeshInstance3D", true, false):
		for k in n.mesh.get_surface_count():
			var was := n.get_active_material(k) as BaseMaterial3D; var m := ShaderMaterial.new(); m.shader = shader; m.set_shader_parameter("cut", cut)
			if was: m.set_shader_parameter("colour", was.albedo_color); m.set_shader_parameter("map", was.albedo_texture); m.set_shader_parameter("painted", was.vertex_color_use_as_albedo)
			n.set_surface_override_material(k, m)

var _pieces := {}
func load_piece(name: String) -> Dictionary:
	if not _pieces.has(name):
		var doc := GLTFDocument.new(); var state := GLTFState.new(); doc.append_from_file("%s/%s.glb" % [args.people, name], state); var scene := doc.generate_scene(state)
		var found := scene.find_children("*", "MeshInstance3D", true, false).filter(func(n): return not String(n.name).contains("_lod"))
		_pieces[name] = {mesh = (found[0] as MeshInstance3D).mesh, info = JSON.parse_string(FileAccess.get_file_as_string("%s/%s.json" % [args.people, name]))}; scene.free()
	return _pieces[name]
var _materials := {}
func cloth(info: Dictionary) -> ShaderMaterial:
	var m := ShaderMaterial.new(); m.shader = Shader.new(); m.shader.code = preload("res://tools/look_poses.gd").CODE; Motion.configure(m, info, true); return m
func draw(parent: Node3D, piece: Dictionary, pose: Transform3D, data: Color, thing: bool) -> void:
	var key: int = piece.mesh.get_instance_id()
	if not _materials.has(key):
		var m: ShaderMaterial = cloth(piece.info); m.set_shader_parameter("dressed", not thing); m.set_shader_parameter("thing", thing); m.set_shader_parameter("simulation_time", 26.0); _materials[key] = m
	var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.use_custom_data = true; mm.mesh = piece.mesh; mm.instance_count = 1
	mm.set_instance_transform(0, pose); mm.set_instance_custom_data(0, data); mm.custom_aabb = AABB(Vector3(-20, -2, -20), Vector3(40, 6, 40))
	var node := MultiMeshInstance3D.new(); node.multimesh = mm; node.material_override = _materials[key]; parent.add_child(node)
