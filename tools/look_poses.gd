extends SceneTree
## The poses and movements of the passengers as the game's shader draws them, on plain bodies or on finished
## pieces, without a world: for working on tools/blender/people/poses.py and passenger_motion.gdshaderinc.
## <godot> --path . --script res://tools/look_poses.gd -- --people=<folder of grey_M.glb ..> --out=<file without .png>
##   --sets=sit_quiet,sit_talking_L..   one column a set (default: all)     --sex=M,W
##   --feet=-.08                       the floor that far under the soles of who sits (below nothing: over)
##   --piece=fit_shirt_mundu01         that outfit (and head, with a comma), files beside the grey bodies, in place of a grey body
##   --walk=1.4[,skirt]                 instead: one person walking past, `--frames` moments `--dt` apart, side view
##   --frames=6 --dt=1.0 --from=20      moments (rows)      --eye=x,y,z --at=x,y,z --fov=
##   --gpu=140                          that many people in view, and what they cost
var args := {}
const Motion := preload("res://game/passenger_motion.gd")
const Figures := preload("res://game/passenger_figures.gd")
const Things := preload("res://game/passenger_things.gd")
var materials := []
var stage := Node3D.new()
func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var p := a.trim_prefix("--").split("=", true, 1); args[p[0]] = p[1] if p.size() > 1 else "1"
	call_deferred("run")
func load_body(name: String) -> Dictionary:
	var folder: String = args.people
	var doc := GLTFDocument.new(); var state := GLTFState.new()
	if doc.append_from_file(folder + "/" + name + ".glb", state) != OK: printerr("no " + folder + "/" + name + ".glb"); quit(1); return {}
	var scene := doc.generate_scene(state)
	var meshes := []
	for suffix in ["", "_lod1", "_lod2"]:
		var found := scene.find_children("*" + suffix, "MeshInstance3D", true, false).filter(func(n): return suffix != "" or not String(n.name).contains("_lod"))
		meshes.append((found[0] as MeshInstance3D).mesh)
	scene.free()
	var info: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(folder + "/" + name + ".json"))
	return {meshes = meshes, info = info}
const CODE := """shader_type spatial;
render_mode cull_disabled;
float has_thing(int k, float seed) { return step(fract(seed * 733.1 + 0.137 * float(k)), 0.3); }
#include "res://game/shaders/passenger_motion.gdshaderinc"
uniform bool thing = false;
uniform bool dressed = false;      // (a head or an outfit: what is what stands in the vertex colours, pax/CONTRACT.md A3)
varying vec3 colour;
void vertex() {
	// A plain shirt and trousers, by the bone.
	int bone = int(BONE_INDICES.x); float w = BONE_WEIGHTS.x; for (int i = 1; i < 4; i++) { if (BONE_WEIGHTS[i] > w) { w = BONE_WEIGHTS[i]; bone = int(BONE_INDICES[i]); } }
	bool shirt = (bone >= 1 && bone <= 3) || bone == 11 || bone == 12 || bone == 13 || bone == 32 || bone == 33 || bone == 34, trousers = bone == 0 || bone == 53 || bone == 54 || bone == 57 || bone == 58 || (bone >= 61 && bone <= 84), hair = bone == 5 && VERTEX.y > pose_joint[7].y + 0.045;
	colour = thing ? COLOR.rgb * COLOR.rgb : (shirt ? vec3(0.32, 0.42, 0.50) : (trousers ? vec3(0.07, 0.08, 0.10) : (hair ? vec3(0.02) : vec3(0.27, 0.15, 0.09))));
	if (dressed) {
		float r = COLOR.r * 255.0, g = COLOR.g * 255.0;
		colour = r < 20.0 ? vec3(0.27, 0.15, 0.09) : (r < 60.0 ? vec3(0.55) : (r < 100.0 ? vec3(0.015) : (r < 140.0 ? (g < 120.0 ? vec3(0.10, 0.28, 0.30) : (g < 200.0 ? vec3(0.62, 0.58, 0.48) : vec3(0.55, 0.42, 0.22))) : vec3(0.12, 0.08, 0.06))));
		if (COLOR.b * 255.0 > 8.0) { VERTEX = vec3(0.0, -1.0, 0.0); }
	}
	float f, a, b, c; vec4 h; person_pose(INSTANCE_CUSTOM.r, INSTANCE_CUSTOM, passenger_clock, BONE_INDICES, BONE_WEIGHTS, 0.0, VERTEX, NORMAL, TANGENT, f, a, b, c, h); BINORMAL = cross(NORMAL, TANGENT);
}
void fragment() { ALBEDO = colour; ROUGHNESS = 0.8; if (!FRONT_FACING) { NORMAL = -NORMAL; } }"""
func material(info: Dictionary, seated: bool) -> ShaderMaterial:
	var m := ShaderMaterial.new(); m.shader = Shader.new()
	m.shader.code = CODE
	Motion.configure(m, info, seated); materials.append(m); return m
func batch(mesh: Mesh, m: Material, places: Array) -> void:
	var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.use_custom_data = true; mm.mesh = mesh; mm.instance_count = places.size()
	for i in places.size(): mm.set_instance_transform(i, places[i][0]); mm.set_instance_custom_data(i, places[i][1])
	var node := MultiMeshInstance3D.new(); node.multimesh = mm; node.material_override = m; node.extra_cull_margin = 1.0; stage.add_child(node)
func box(size: Vector3, at: Vector3, colour: Color) -> void:
	var b := MeshInstance3D.new(); var mesh := BoxMesh.new(); mesh.size = size; b.mesh = mesh; b.position = at
	var m := StandardMaterial3D.new(); m.albedo_color = colour; b.material_override = m; stage.add_child(b)
func vec(text: String) -> Vector3: var p := text.split_floats(","); return Vector3(p[0], p[1], p[2])
func run() -> void:
	root.add_child(stage)
	var env := WorldEnvironment.new(); env.environment = Environment.new(); env.environment.background_mode = Environment.BG_COLOR; env.environment.background_color = Color(.35, .4, .45)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; env.environment.ambient_light_color = Color(.55, .6, .7); env.environment.ambient_light_energy = .7; stage.add_child(env)
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-42, -32, 0); sun.shadow_enabled = not args.has("gpu"); sun.light_energy = 1.1; stage.add_child(sun)
	var cam := Camera3D.new(); cam.fov = float(args.get("fov", "26")); stage.add_child(cam); cam.current = true
	root.msaa_3d = Viewport.MSAA_4X
	var sexes: PackedStringArray = args.get("sex", "M,W").split(",")
	var out: String = args.get("out", "res://.local/poses")
	var all: Dictionary = Motion.info(); var names := []
	for s: Dictionary in all.sets: names.append(s.name)
	if args.has("sets"): names = Array(args.sets.split(",")).map(func(w): return names.filter(func(n: String): return n.begins_with(w))).reduce(func(a, b): return a + b, [])
	if args.has("gpu"): await gpu(int(args.gpu), sexes, cam); quit(); return
	var begin := float(args.get("from", "20")); var dt := float(args.get("dt", "1.0")); var frames := int(args.get("frames", "4"))
	if args.has("walk"):
		var how: PackedStringArray = args.walk.split(","); var skirt := how.size() > 1; var speed := float(how[0]); var state := {}; var x := 0.0; var places := {}
		var pieces := []; var seed_ := .37
		for piece: String in String(args.get("piece", "grey_" + sexes[0])).split(","):
			var body := load_body(piece)
			if body.is_empty(): return
			body.info.skirted = skirt; var m := material(body.info, false); m.set_shader_parameter("dressed", args.has("piece")); pieces.append([body.meshes[0], m])
		box(Vector3(60, .02, 6), Vector3(0, -.01, 0), Color(.42, .42, .42))
		for i in 60: box(Vector3(.01, .004, 6), Vector3(i * .25 - 4, .002, 0), Color(.2, .2, .2))
		var sheet: Image
		for i in frames:
			var part := fposmod(float(i) * dt * .35, 1.0) if args.has("ease") else 1.0
			var pace := speed * (smoothstep(0.0, .3, float(i) / frames) * smoothstep(1.0, .7, float(i) / frames) if args.has("ease") else 1.0)
			x += pace * dt; state = Figures.stride(state, pace * dt, pace, dt, seed_, skirt)
			for c in stage.get_children(): if c is MultiMeshInstance3D: c.queue_free()
			for one: Array in pieces:
				batch(one[0], one[1], [[Transform3D(Basis.looking_at(Vector3(1, 0, 0)), Vector3(x, 0, 0)), Figures.custom(seed_, state.step, state.walk, state.cycles)]])
				RenderingServer.global_shader_parameter_set(&"passenger_clock", begin + i * dt)
			var middle := Vector3(x if not args.has("fixed") else .75, .85, 0); cam.look_at_from_position(middle + vec(args.get("eye", "0,.1,5")), middle)
			await process_frame; await process_frame; await RenderingServer.frame_post_draw
			var shot := root.get_texture().get_image(); var w := shot.get_height() * (1.6 if args.has("fixed") else .62)
			shot = shot.get_region(Rect2i(int((shot.get_width() - w) / 2), 0, int(w), shot.get_height())); shot.resize(int(w * .5), shot.get_height() / 2, Image.INTERPOLATE_LANCZOS)
			var per := int(args.get("per", "8"))
			if sheet == null: sheet = Image.create(shot.get_width() * per, shot.get_height() * ceili(float(frames) / per), false, shot.get_format())
			sheet.blit_rect(shot, Rect2i(Vector2i.ZERO, shot.get_size()), Vector2i(shot.get_width() * (i % per), shot.get_height() * (i / per)))
		sheet.save_png(out + ".png"); print("LOOK ", out); quit(); return
	# A sheet a sex: every set in a column of its own, `--per` in a row, one row of rows a moment; seen from `--turn` degrees (90: from the side).
	var per := mini(int(args.get("per", "8")), names.size()); var turn := deg_to_rad(float(args.get("turn", "35")))
	var cell := Vector2i(200, 300); root.size = Vector2i(cell.x * per, cell.y); root.content_scale_size = Vector2i.ZERO
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL; cam.keep_aspect = Camera3D.KEEP_HEIGHT; cam.near = .01
	box(Vector3(400, .02, 60), Vector3(0, -.01, 0), Color(.42, .42, .42))
	for sex in sexes.size():
		var sheet: Image; var rows := ceili(float(names.size()) / per)
		for row in rows:
			for c in stage.get_children(): if c is MultiMeshInstance3D or (c is MeshInstance3D and c.position.y > 0.1): c.free()
			materials.clear(); var tall := 1.85
			for seated in [true, false]:
				var places := []
				for i in range(row * per, mini((row + 1) * per, names.size())):
					if _sits(names[i]) != seated: continue
					var at := Vector3((i % per) * tall * cell.x / cell.y, 0, 0); var basis_ := Basis(Vector3.UP, PI - turn)
					places.append([Transform3D(basis_, at), Color(fposmod(i * .618 + sex * .31, 1.0), Motion.told(names[i], float(args.get("feet", "0"))), .3, 1.0)])
					if not names[i].begins_with("sit"): continue
					var parts := [[Vector3(.52, .06, .50), Vector3(0, .425, -.05)], [Vector3(.52, .66, .05), Vector3(0, .76, .038 + .16 + .025)]]
					if names[i].ends_with("_L"): parts.append([Vector3(.10, .05, .8), Vector3(-.31, .74, -.2)])
					if names[i].ends_with("_R"): parts.append([Vector3(.10, .05, .8), Vector3(.31, .74, -.2)])
					for q in parts: box(q[0], at + basis_ * (q[1] as Vector3), Color(.2, .3, .5)); (stage.get_child(-1) as Node3D).basis = basis_
				if places.is_empty(): continue
				var body := {}
				for piece: String in String(args.get("piece", "grey_" + sexes[sex] + ("_sit" if seated else ""))).split(","):
					body = load_body(piece)
					if body.is_empty(): return
					var pm := material(body.info, seated); pm.set_shader_parameter("dressed", args.has("piece")); batch(body.meshes[0], pm, places)
				# What they hold, a seat with its backrest, and a sill for those at a window.
				for i in range(row * per, mini((row + 1) * per, names.size())):
					var kind := Things.held(names[i])
					if kind == 0 or _sits(names[i]) != seated: continue
					var tm := material({sex = body.info.sex}, seated); tm.set_shader_parameter("thing", true); batch(Things.mesh(kind, body.info.sex), tm, places.filter(func(p): return absf(p[0].origin.x - (i % per) * tall * cell.x / cell.y) < .01))
			var middle := Vector3((per - 1) * .5 * tall * cell.x / cell.y, .88 + float(args.get("up", "0")), 0); cam.size = tall * float(args.get("wide", "1")); cam.look_at_from_position(middle + Vector3(0, .35, 3.5), middle)
			for i in frames:
				RenderingServer.global_shader_parameter_set(&"passenger_clock", begin + i * dt)
				for k in 3: await process_frame
				await RenderingServer.frame_post_draw
				var shot := root.get_texture().get_image()
				if sheet == null: sheet = Image.create(shot.get_width(), shot.get_height() * rows * frames, false, shot.get_format())
				sheet.blit_rect(shot, Rect2i(Vector2i.ZERO, shot.get_size()), Vector2i(0, shot.get_height() * (row * frames + i)))
		sheet.save_png("%s_%s.png" % [out, sexes[sex]])
	print("LOOK ", names)
	print("LOOK ", out); quit()
## So many seated people in view, each level of detail; with the shader, with the mesh as it was modelled, and with nobody.
func gpu(count: int, sexes: PackedStringArray, cam: Camera3D) -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var rid := root.get_viewport_rid(); RenderingServer.viewport_set_measure_render_time(rid, true)
	cam.look_at_from_position(Vector3(0, 2.2, 4), Vector3(0, .5, -6)); cam.fov = 60
	var bodies := []; for s in sexes: bodies.append(load_body("grey_" + s + "_sit"))
	for level in [0, 1, 2]:
		var got := {}
		for how in ["nobody", "still", "posed", "still", "posed", "nobody"]:
			for c in stage.get_children(): if c is MultiMeshInstance3D: c.queue_free()
			materials.clear()
			if how != "nobody":
				for b in bodies.size():
					var m := material(bodies[b].info, true); m.set_shader_parameter("pose_ready", how == "posed"); var places := []
					for i in count / bodies.size(): places.append([Transform3D(Basis(Vector3.UP, PI), Vector3((i % 14 - 6.5) * .6 + b * .3, 0, -float(i / 14) * 1.0 - b * .5)), Color(fposmod(i * .618, 1.0), -1.0 - (i % 13), .3, 1.0)])
					batch(bodies[b].meshes[level], m, places)
			var g := []
			for i in 160:
				RenderingServer.global_shader_parameter_set(&"passenger_clock", 20 + i * .016)
				await RenderingServer.frame_post_draw
				if i > 40: g.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
			g.sort(); got[how] = minf(got.get(how, INF), g[g.size() / 2])
		print("POSEGPU level %d, %d people: nobody %.3f ms, still %.3f, posed %.3f -> bones cost %.3f ms (%d triangles each)" % [level, count, got.nobody, got.still, got.posed, got.posed - got.still, (bodies[0].meshes[level] as Mesh).surface_get_array_index_len(0) / 3])

func _sits(set_name: String) -> bool: return set_name.begins_with("sit") or set_name.begins_with("floor") or set_name.begins_with("door_step")
