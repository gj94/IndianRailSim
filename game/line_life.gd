extends RefCounted
## Life beside the line, between stations, as a traveller sees it from a window
## (docs/line-life.md): permanent-way gangs standing clear on the cess with their lookouts'
## flags out, a keyman walking his beat, children and grown-ups who turn and wave, people
## waiting to cross with a load on the head, people bent in the paddy, sweeping a yard,
## at the washing stone, and the animals: cattle and buffalo grazing on a tether, goats
## with their herder, dogs, hens.
##
## People are the MPFB figures of docs/people.md (game/passenger_figures.gd, read only)
## drawn with game/shaders/line_life_figure.gdshader; animals and loose props come from
## tools/blender/scenery_line_life.py and game/shaders/line_life_animal.gdshader.
## Everything is a MultiMesh instance placed by the scenery tile builders (worker
## threads) from hashes of absolute chainage and absolute map position, so a rebuilt tile
## and a rebased origin show the same people in the same places. Nobody has a script:
## the shaders pose each figure from its instance data, the clock and the distance to the
## traveller's eye (one global, set by game/line_life_manager.gd). Nothing stands within
## 3.25 m of a track centre (the structure gauge asks 2.36 m, people 1.75 m).
## Off: TRAIN_GAME_NO_LINE_LIFE=1 (read once). TRAIN_GAME_LINE_LIFE_DEBUG=1 prints places
## for tools/look.gd.
const Figures := preload("res://game/passenger_figures.gd")
const Details := preload("res://game/trackside_details.gd")
const Pway := preload("res://game/pway_scenery.gd")
const GhatData := preload("res://game/ghat_data.gd")
const Verge := preload("res://game/verge_growth.gd")
const Tunnels := preload("res://game/geographic_tunnels.gd")
const Village := preload("res://game/village_scenery.gd")
const Manager := preload("res://game/line_life_manager.gd")
const FIGURE_SHADER_PATH := "res://game/shaders/line_life_figure.gdshader"

## What the figure shader's POSE_* are.
enum {STAND, WAVE, FIELD, GANG, LOOKOUT, SWEEP, WASH, LOAD, PLAY, CAST}
const HIVIS := 2.0
const NIGHT := 4.0
const RAIN := 8.0
const ALOOF := 16.0
const PARASOL := 32.0
const RIDES := 64.0
const SCHOOL := 128.0

## Standing and seated figures used beside the line (a subset of the passengers').
const STANDING := ["man_mundu", "man_trousers", "woman_sari", "woman_churidar", "elder_mundu", "school_boy"]
const SEATED := ["man_mundu", "elder_mundu", "woman_sari"]
const MEN := ["man_mundu", "man_mundu", "man_trousers", "elder_mundu"]
const WOMEN := ["woman_sari", "woman_churidar", "woman_sari"]
const ANYONE := ["man_mundu", "woman_sari", "man_trousers", "woman_churidar", "elder_mundu", "man_mundu", "woman_sari"]
const TRACKMEN := ["man_trousers", "man_mundu", "man_trousers", "elder_mundu"]
## Children out of school: the grown-ups' figures made small (the schoolboy carries his bag).
const CHILDREN := ["man_trousers", "woman_churidar", "man_trousers", "man_mundu"]

## Level-of-detail distances from a group's middle (the full mesh, about 2800 triangles,
## about 700), and how far the last is drawn.
const NEAR := 11.0
const MID := 52.0
const FAR := 270.0
const FAR_GANG := 460.0
const PROP_FAR := 170.0
const FADE := 30.0
## The closest anybody stands to a track centre: the tracks' 3.15 m envelope and this.
const CLEAR := 0.1

const PATROL_BIN := 2600.0
const WATCH_BIN := 150.0
const FIELD_CELL := 96.0

## Animals and loose things (tools/blender/scenery_line_life.py): name -> how far they are
## drawn, whether they cast a shadow.
const ANIMAL_SHADER_PATH := "res://game/shaders/line_life_animal.gdshader"
const RIDE_SHADER_PATH := "res://game/shaders/line_life_ride.gdshader"
## The bicycle again, as the one somebody rides (its own material: it goes along a path).
const RIDDEN := "ll_bicycle_ride"
const MODELS := "res://assets/models/line_life/"
const ANIMALS := {ll_cow = [240.0, true], ll_buffalo = [240.0, true], ll_goat = [170.0, false], ll_dog = [130.0, false], ll_hen = [70.0, false]}
const THINGS := {ll_bicycle = [130.0, false], ll_bicycle_ride = [240.0, false], ll_bench = [110.0, false], ll_stake = [60.0, false]}
enum {GRAZE, ALERT, PECK}
const LED := 16.0
const TETHER_BIN := 210.0

static var off := OS.get_environment("TRAIN_GAME_NO_LINE_LIFE") == "1"
static var debug := OS.get_environment("TRAIN_GAME_LINE_LIFE_DEBUG") == "1"
## A gang in about half of every 4 km of line. TRAIN_GAME_LINE_LIFE_GANG_BIN=<metres> makes
## them closer, to find one to look at.
static var gang_bin := maxf(300.0, float(OS.get_environment("TRAIN_GAME_LINE_LIFE_GANG_BIN"))) if OS.get_environment("TRAIN_GAME_LINE_LIFE_GANG_BIN") != "" else 4000.0
## Read-only once prepare() has run (main thread, before the tile builders start).
static var _figures := {}    # "man_mundu" / "seated:man_mundu" -> {meshes: [3], material, pose: Transform3D, props: {name: Mesh}, prop_material}
static var _models := {}     # "ll_cow" -> {mesh, material, pose: Transform3D, far, shadow}
static var _prepared := false

# --- main thread: figures, props, the one node ---------------------------------------

## Main thread, before the tile builders start (geographic_world.gd build()): loads the
## figures, makes their materials and props, and adds the manager node under `parent`
## (`railway`, the RailWorld, is where it reads the time).
static func prepare(parent: Node = null, railway = null) -> void:
	if off: return
	# (Every world gets its own manager node; the figures are made once for the process.)
	if _prepared:
		_manage(parent, railway)
		return
	var began := Time.get_ticks_msec()
	# (The three globals the shaders read. They are added here, not in project.godot; if they are
	# ever declared there, this is skipped.)
	if not ProjectSettings.has_setting("shader_globals/line_life_eye"):
		RenderingServer.global_shader_parameter_add(&"line_life_eye", RenderingServer.GLOBAL_VAR_TYPE_VEC4, Vector4(0, 0, 0, 0))
	if not ProjectSettings.has_setting("shader_globals/line_life_hour"):
		RenderingServer.global_shader_parameter_add(&"line_life_hour", RenderingServer.GLOBAL_VAR_TYPE_FLOAT, 12.0)
	if not ProjectSettings.has_setting("shader_globals/line_life_clock"):
		RenderingServer.global_shader_parameter_add(&"line_life_clock", RenderingServer.GLOBAL_VAR_TYPE_FLOAT, 0.0)
	var shader: Shader = load(FIGURE_SHADER_PATH)
	var palette := _palette_texture()
	var made := {}; var heads := {}
	for seated in [false, true]:
		for person: String in (SEATED if seated else STANDING):
			var pieces := _look(person, seated, heads)
			if not pieces.is_empty():
				made[("seated:" if seated else "") + person] = _new_person(pieces, seated, palette)
				continue
			var figure: Dictionary = Figures.figure(Figures.kind(person, seated))
			var theirs: ShaderMaterial = figure.material
			var mine := ShaderMaterial.new()
			mine.shader = shader
			var props_material := ShaderMaterial.new()
			props_material.shader = shader
			for uniform in Figures.SHADER.get_shader_uniform_list():
				var value = theirs.get_shader_parameter(uniform.name)
				if value == null: continue
				mine.set_shader_parameter(uniform.name, value)
				if uniform.name != "albedo_tex": props_material.set_shader_parameter(uniform.name, value)
			mine.set_shader_parameter("seated", seated)
			props_material.set_shader_parameter("seated", seated)
			props_material.set_shader_parameter("prop", true)
			props_material.set_shader_parameter("albedo_tex", palette)
			var entry := {meshes = figure.meshes, material = mine, pose = figure.pose, prop_material = props_material, props = {}}
			if not seated:
				for prop: String in PROPS: entry.props[prop] = _prop_mesh(figure, prop)
			made[("seated:" if seated else "") + person] = entry
	made.make_read_only()
	_figures = made
	_models = _load_models()
	_prepared = true
	_manage(parent, railway)
	if debug: print("LINELIFE prepared %d figures in %d ms" % [made.size(), Time.get_ticks_msec() - began])

## The new people (game/passenger_people.gd) for the figure `person`: [head, outfit], a head nobody of `heads` has if there is one; []: none yet.
const People := preload("res://game/passenger_people.gd")
const LINE_SHADER := preload("res://game/shaders/passenger_line.gdshader")
const LINE_PROP_SHADER := preload("res://game/shaders/passenger_line_prop.gdshader")
static func _look(person: String, seated: bool, heads: Dictionary) -> Array:
	var chosen := []
	for n in 300:
		var pieces: Array = People.cast(person, person.hash() % 1009 + n, seated)
		if pieces.is_empty(): break
		if chosen.is_empty(): chosen = pieces
		if not heads.has(pieces[0].trim_suffix("_sit")): chosen = pieces; break
	if not chosen.is_empty(): heads[chosen[0].trim_suffix("_sit")] = true
	return chosen
## What _build_nodes() draws them with: {parts: [{meshes, material, pose}], props, prop_material, pose}.
static func _new_person(pieces: Array, seated: bool, palette: Texture2D) -> Dictionary:
	var parts := []; var fit: Dictionary = People.info(pieces[1]); var sex: String = fit.get("sex", "m")
	var skirted: bool = fit.get("skirted", false)
	for name: String in pieces:
		var piece: Dictionary = People.piece(name)
		var material: ShaderMaterial = piece.material.duplicate(); material.shader = LINE_SHADER
		People.Motion.line(material, sex, seated)
		material.set_shader_parameter("line_short", .72 if skirted else 1.0)
		if name == pieces[0] and not seated: People.Motion.walks(material, sex, skirted)      # (a head goes as its wearer's skirt does)
		parts.append({meshes = piece.meshes, material = material, pose = piece.pose})
	var held := ShaderMaterial.new(); held.shader = LINE_PROP_SHADER
	People.Motion.configure(held, {sex = sex, skirted = skirted}, seated); People.Motion.line(held, sex, seated)
	held.set_shader_parameter("line_short", .72 if skirted else 1.0); held.set_shader_parameter("colour_tex", palette)
	var entry := {wears = pieces, parts = parts, pose = Transform3D.IDENTITY, prop_material = held, props = {}}
	if not seated:
		for prop: String in PROPS: entry.props[prop] = _hung_prop(sex, People.info(pieces[0]), prop)
	return entry

## The one node, under the world's root; `railway` (the RailWorld) gives it the time.
static func _manage(parent: Node, railway) -> void:
	if parent == null or DisplayServer.get_name() == "headless": return
	var manager := Manager.new()
	manager.railway = railway
	parent.add_child(manager)

## The animals (each with its own material: its joints, gait and coats) and the loose things.
static func _load_models() -> Dictionary:
	var out := {}
	var manifest: Dictionary = preload("res://game/line_life_models.gd").MODELS
	var shader: Shader = load(ANIMAL_SHADER_PATH)
	var paint := StandardMaterial3D.new()
	paint.vertex_color_use_as_albedo = true
	paint.vertex_color_is_srgb = true
	paint.roughness = .8
	for name: String in ANIMALS.keys() + THINGS.keys():
		if not ResourceLoader.exists(MODELS + name + ".glb"): continue
		var scene: Node = (load(MODELS + name + ".glb") as PackedScene).instantiate()
		var parts := {}
		Figures._collect(scene, Transform3D.IDENTITY, parts)
		scene.free()
		if parts.is_empty(): continue
		var part: Dictionary = parts.values()[0]
		var entry := {mesh = part.mesh, pose = part.transform, material = paint, far = (ANIMALS.get(name, THINGS.get(name)) as Array)[0], shadow = (ANIMALS.get(name, THINGS.get(name)) as Array)[1]}
		if ANIMALS.has(name):
			var info: Dictionary = manifest.get(name, {})
			var material := ShaderMaterial.new()
			material.shader = shader
			var to_mesh: Transform3D = (part.transform as Transform3D).affine_inverse()
			for joint in ["neck", "tail", "front", "hind"]:
				if info.has(joint): material.set_shader_parameter(joint, to_mesh * Vector3(info[joint][0], info[joint][1], info[joint][2]))
			for key in ["graze", "stride", "speed", "patchy"]:
				if info.has(key): material.set_shader_parameter(key, float(info[key]))
			var coats := PackedVector3Array()
			for coat: Array in info.get("coats", [[.6, .6, .6]]):
				var colour := Color(coat[0], coat[1], coat[2]).srgb_to_linear()
				coats.append(Vector3(colour.r, colour.g, colour.b))
			while coats.size() < 6: coats.append(coats[coats.size() % maxi(1, coats.size())])
			material.set_shader_parameter("coats", coats)
			material.set_shader_parameter("watchful", name == "ll_dog")
			material.set_shader_parameter("tail_rate", 9.0 if name == "ll_dog" else (6.0 if name == "ll_goat" else 3.2))
			material.set_shader_parameter("patch_scale", 2.2 / maxf(.2, float(info.get("godot_max", [0, 1.2, 0])[1]) / 1.4))
			entry.material = material
		out[name] = entry
	if out.has("ll_bicycle"):
		var ride := ShaderMaterial.new()
		ride.shader = load(RIDE_SHADER_PATH)
		# (Its own model, the stand folded up, once it has been built and imported.)
		var ridden: Dictionary = out.get(RIDDEN, out.ll_bicycle)
		out[RIDDEN] = {mesh = ridden.mesh, pose = ridden.pose, material = ride, far = 240.0, shadow = false}
		# (The standing bicycle takes the same material: it goes home at night with its owner.)
		out.ll_bicycle.material = ride
	out.make_read_only()
	return out

# --- props carried in the hand or on the head ------------------------------------------

## name -> [what carries it ("arm" the right arm, "head"), the arm's pose it is drawn in
## (the shader's shoulder flexion, abduction, twist, elbow flexion)].
const PROPS := {
	bar = ["arm", Vector4(0, 0, 0, 0)],
	stick = ["arm", Vector4(0, 0, 0, 0)],
	hammer = ["arm", Vector4(0, 0, 0, 0)],
	flag = ["arm", Vector4(0, 1.45, 0, .06)],
	umbrella = ["arm", Vector4(.3, 0, 0, 1.95)],
	parasol = ["arm", Vector4(.3, 0, 0, 1.95)],
	lamp = ["arm", Vector4(0, 0, 0, 0)],
	broom = ["arm", Vector4(.55, .1, .6, .7)],
	rod = ["arm", Vector4(1.0, .1, 0, .35)],
	sack = ["head", Vector4.ZERO],
	bundle = ["head", Vector4.ZERO],
	basket = ["head", Vector4.ZERO],
	pot = ["head", Vector4.ZERO],
	helmet = ["head", Vector4.ZERO],
	red_flag = ["arm", Vector4(0, 1.45, 0, .06)],
}
## Palette columns (16 across; the rows only repeat them: a prop's UV.y says when it is there).
const INK := {black = 0, green = 1, red = 2, wood = 3, steel = 4, white = 5, jute = 6, lamp = 7, blue = 8, straw = 9, cloth_red = 10, grey = 11, helmet = 12, cloth_green = 13, bamboo = 14, rust = 15}
const INKS := ["101012", "1f7a3a", "b5221c", "6b4a2c", "3a3c40", "d9d6cc", "a58a5c", "fff0b0", "2f5fa8", "8f7a4a", "8e2a2e", "8a8c8a", "f0b81c", "4a6a3a", "9a8a4e", "6a3a26"]
enum {ALWAYS, IN_RAIN, AT_NIGHT, TOOL}

static func _palette_texture() -> ImageTexture:
	var image := Image.create(16, 8, false, Image.FORMAT_RGBA8)
	for x in 16:
		for y in 8: image.set_pixel(x, y, Color(INKS[x]))
	return ImageTexture.create_from_image(image)

## Geometry gathered in the posed figure's space, then taken back to the rest pose.
class Shape:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	func uv(ink: int, when: int, shines: bool = false) -> Vector2:
		return Vector2((ink + .5) / 16.0, (when + (.75 if shines else .25)) / 4.0)
	func box(centre: Vector3, half: Vector3, basis: Basis, ink: int, when: int, shines: bool = false) -> void:
		for face in 6:
			var axis := face >> 1
			var way := 1.0 if face & 1 else -1.0
			var n := Vector3.ZERO; n[axis] = way
			var u := Vector3.ZERO; u[(axis + 1) % 3] = 1.0
			var w := Vector3.ZERO; w[(axis + 2) % 3] = 1.0
			var base := points.size()
			for corner in [[-1, -1], [1, -1], [1, 1], [-1, 1]]:
				var local: Vector3 = (n + u * corner[0] + w * corner[1]) * half
				points.append(centre + basis * local); normals.append(basis * n); uvs.append(uv(ink, when, shines))
			var order := [0, 1, 2, 0, 2, 3] if way > 0 else [0, 2, 1, 0, 3, 2]
			for k in order: indices.append(base + k)
	## A rod of `sides` from a to b.
	func rod(a: Vector3, b: Vector3, radius: float, ink: int, when: int, sides: int = 5, radius_b: float = -1.0) -> void:
		if radius_b < 0: radius_b = radius
		var axis := (b - a).normalized()
		var side := axis.cross(Vector3.UP if absf(axis.y) < .9 else Vector3.RIGHT).normalized()
		var other := axis.cross(side)
		var base := points.size()
		for i in sides + 1:
			var angle := TAU * i / sides
			var out := side * cos(angle) + other * sin(angle)
			points.append(a + out * radius); normals.append(out); uvs.append(uv(ink, when))
			points.append(b + out * radius_b); normals.append(out); uvs.append(uv(ink, when))
		for i in sides:
			var k := base + i * 2
			indices.append_array([k, k + 1, k + 3, k, k + 3, k + 2])
	## A cone or dome of rings about the Y axis: `profile` is [[radius, height], ...] from `foot` up.
	func turned(foot: Vector3, profile: Array, ink: int, when: int, sides: int = 8, basis: Basis = Basis.IDENTITY) -> void:
		var base := points.size()
		for ring in profile.size():
			for i in sides + 1:
				var angle := TAU * i / sides
				var out := Vector3(cos(angle), 0, sin(angle))
				points.append(foot + basis * (out * profile[ring][0] + Vector3(0, profile[ring][1], 0)))
				normals.append(basis * (out + Vector3(0, .6, 0)).normalized()); uvs.append(uv(ink, when))
		for ring in profile.size() - 1:
			for i in sides:
				var k := base + ring * (sides + 1) + i
				indices.append_array([k, k + sides + 1, k + sides + 2, k, k + sides + 2, k + 1])
	func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, ink: int, when: int) -> void:
		var base := points.size()
		var n := (b - a).cross(d - a).normalized()
		for p in [a, b, c, d]:
			points.append(p); normals.append(n); uvs.append(uv(ink, when))
		indices.append_array([base, base + 1, base + 2, base, base + 2, base + 3])

## The shader's arm, for something rigid in the hand: elbow, twist, shoulder flexion, abduction.
static func arm_posed(v: Vector3, shoulder: Vector3, elbow: Vector3, pose: Vector4, side_sign: float) -> Vector3:
	v = Figures._turn_x(v, elbow, pose.w)
	var bone := (elbow - shoulder).normalized()
	v = shoulder + (v - shoulder).rotated(bone, -side_sign * pose.z)
	v = Figures._turn_x(v, shoulder, pose.x)
	var xy := Vector2(v.x - shoulder.x, v.y - shoulder.y).rotated(side_sign * pose.y)
	return Vector3(shoulder.x + xy.x, shoulder.y + xy.y, v.z)

static func arm_rest(v: Vector3, shoulder: Vector3, elbow: Vector3, pose: Vector4, side_sign: float) -> Vector3:
	var xy := Vector2(v.x - shoulder.x, v.y - shoulder.y).rotated(-side_sign * pose.y)
	v = Vector3(shoulder.x + xy.x, shoulder.y + xy.y, v.z)
	v = Figures._turn_x(v, shoulder, -pose.x)
	var bone := (elbow - shoulder).normalized()
	v = shoulder + (v - shoulder).rotated(bone, side_sign * pose.z)
	return Figures._turn_x(v, elbow, -pose.w)

## One prop for one figure, in that figure's mesh space at rest, with the vertex colours of
## what carries it.
static func _prop_mesh(figure: Dictionary, prop: String) -> ArrayMesh:
	var spec: Array = PROPS[prop]
	var shape := Shape.new()
	var on_arm: bool = spec[0] == "arm"
	var pose: Vector4 = spec[1]
	var shoulder: Vector3 = figure.arm[0]; var elbow: Vector3 = figure.arm[1]; var wrist: Vector3 = figure.arm[2]
	var right: bool = not figure.info.get("arm_r_held", false)
	var side_sign := 1.0 if right else -1.0
	var grip_rest: Vector3 = wrist + (wrist - elbow).normalized() * .075
	var grip := arm_posed(grip_rest, shoulder, elbow, pose, side_sign)
	var to_mesh: Transform3D = (figure.pose as Transform3D).affine_inverse()
	var top: float = figure.info.get("godot_max", [0, 1.7, 0])[1]
	var crown: Vector3 = to_mesh * Vector3(0, top - .015, -.03)
	var ground: float = (to_mesh * Vector3.ZERO).y
	_shape_of(shape, prop, grip, crown, ground, side_sign)
	var colours := PackedColorArray()
	var carried := Color(.5, .8 if right else .6, 1, 1) if on_arm else Color(.5, 0, 0, 0)
	for i in shape.points.size():
		colours.append(carried)
		if on_arm:
			var p := shape.points[i]
			var tip := arm_rest(p + shape.normals[i], shoulder, elbow, pose, side_sign)
			shape.points[i] = arm_rest(p, shoulder, elbow, pose, side_sign)
			shape.normals[i] = (tip - shape.points[i]).normalized()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = shape.points
	arrays[Mesh.ARRAY_NORMAL] = shape.normals
	arrays[Mesh.ARRAY_TEX_UV] = shape.uvs
	arrays[Mesh.ARRAY_COLOR] = colours
	arrays[Mesh.ARRAY_INDEX] = shape.indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

## What a prop is made of, round the hand's `grip` or on the `crown` of a head.
static func _shape_of(shape: Shape, prop: String, grip: Vector3, crown: Vector3, ground: float, side_sign: float) -> void:
	match prop:
		"bar":      # a trackman's crowbar, its point on the ballast
			shape.rod(Vector3(grip.x + .02, ground + .02, grip.z - .1), Vector3(grip.x, grip.y + .62, grip.z + .03), .014, INK.steel, TOOL, 5)
		"stick":    # a herder's stick
			shape.rod(Vector3(grip.x + .03, ground + .02, grip.z - .16), Vector3(grip.x, grip.y + .5, grip.z + .05), .012, INK.bamboo, TOOL, 5, .009)
		"hammer":   # a keyman's long-handled hammer, carried head down
			shape.rod(Vector3(grip.x, grip.y + .12, grip.z + .04), Vector3(grip.x + .01, grip.y - .62, grip.z - .2), .013, INK.wood, TOOL, 5)
			shape.box(Vector3(grip.x + .01, grip.y - .63, grip.z - .2), Vector3(.022, .022, .07), Basis(Vector3.RIGHT, .3), INK.steel, TOOL)
		"helmet":
			shape.turned(crown + Vector3(0, -.105, -.01), [[.155, .0], [.128, .012], [.124, .06], [.098, .115], [.05, .145], [.0, .152]], INK.helmet, ALWAYS, 12, Basis.IDENTITY.scaled(Vector3(.92, 1, 1.08)))
		"flag", "red_flag":     # a hand signal flag on a short staff, in line with the arm held out
			var out := Vector3(side_sign, 0, 0)
			shape.rod(grip - out * .08, grip + out * .5, .009, INK.wood, ALWAYS, 4)
			shape.quad(grip + out * .12, grip + out * .5, grip + out * .5 + Vector3(0, -.34, .02), grip + out * .12 + Vector3(0, -.34, -.02), INK.green if prop == "flag" else INK.red, ALWAYS)
		"umbrella", "parasol":   # (a parasol is the same umbrella, up against the sun too)
			var when := IN_RAIN if prop == "umbrella" else ALWAYS
			shape.rod(grip + Vector3(0, -.06, 0), grip + Vector3(0, .62, 0), .007, INK.steel, when, 4)
			shape.turned(grip + Vector3(0, .5, .1), [[.54, 0.0], [.4, .12], [.2, .2], [.0, .23]], INK.black, when, 10, Basis(Vector3.RIGHT, .12))
		"lamp":     # a patrolman's hand lamp: a lantern that shines all round
			shape.rod(grip + Vector3(0, -.08, 0), grip + Vector3(0, 0, 0), .006, INK.steel, AT_NIGHT, 4)
			shape.box(grip + Vector3(0, -.1, 0), Vector3(.05, .012, .05), Basis.IDENTITY, INK.grey, AT_NIGHT)
			shape.box(grip + Vector3(0, -.17, 0), Vector3(.042, .06, .042), Basis.IDENTITY, INK.lamp, AT_NIGHT, true)
			shape.box(grip + Vector3(0, -.24, 0), Vector3(.05, .012, .05), Basis.IDENTITY, INK.grey, AT_NIGHT)
		"broom":    # a long coconut-rib broom, its head on the ground ahead
			var head := Vector3(grip.x - side_sign * .12, ground + .03, grip.z - .62)
			var top_end: Vector3 = grip + (grip - head).normalized() * .25
			var neck_end: Vector3 = head + (grip - head).normalized() * .32
			shape.rod(top_end, neck_end, .009, INK.wood, ALWAYS, 4)
			shape.rod(neck_end, head, .014, INK.bamboo, ALWAYS, 5, .07)
		"rod":      # an angler's bamboo rod, out over the water
			var tip: Vector3 = grip + Vector3(side_sign * .1, 1.25, -2.9)
			shape.rod(grip + Vector3(0, -.1, .22), tip, .011, INK.bamboo, ALWAYS, 4, .004)
			shape.rod(tip, tip + Vector3(0, -2.3, -.25), .003, INK.white, ALWAYS, 3)
		"sack":
			shape.turned(crown, [[.0, 0.0], [.15, .02], [.21, .08], [.22, .19], [.16, .27], [.0, .31]], INK.jute, ALWAYS, 8, Basis(Vector3.UP, .25).scaled(Vector3(1.3, 1, .82)))
		"bundle":   # cut grass or firewood tied in a cloth
			shape.turned(crown, [[.0, 0.0], [.24, .05], [.3, .16], [.22, .3], [.0, .34]], INK.cloth_green, ALWAYS, 8)
		"basket":
			shape.turned(crown, [[.1, 0.0], [.2, .08], [.23, .15], [.235, .17]], INK.straw, ALWAYS, 10)
			shape.turned(crown + Vector3(0, .13, 0), [[.21, 0.0], [.14, .08], [.0, .11]], INK.cloth_green, ALWAYS, 8)
		"pot":      # a steel pot of water
			shape.turned(crown, [[.06, 0.0], [.15, .07], [.17, .16], [.1, .25], [.12, .29]], INK.grey, ALWAYS, 10)

## The same for a new person: hung on the bone that bears it (passenger_line_prop.gdshader), in the pose they have it in.
const HUNG := {bar = "work_bar", stick = "work_bar_rest", hammer = "arm_carry", lamp = "arm_carry", flag = "arm_flag", red_flag = "arm_flag", umbrella = "arm_umbrella", parasol = "arm_umbrella", broom = "work_sweep", rod = "work_cast"}
static func _hung_prop(sex: String, head: Dictionary, prop: String) -> ArrayMesh:
	var Motion := People.Motion; var shape := Shape.new(); var bones: Array = Motion.info().bones; var body: Dictionary = Motion.info().bodies[sex]
	var bone := "prop_R" if HUNG.has(prop) else "head"; var number := bones.find(bone)
	var rest := Vector3(body.joints[number][0], body.joints[number][1], body.joints[number][2]); var from := Transform3D(Basis.IDENTITY, rest)
	if HUNG.has(prop): from = Motion.bone_in(sex, bone, HUNG[prop], Motion.LINE_CALM if HUNG[prop].begins_with("arm_") else "")
	var grip := from.origin; var crown := Vector3(0, head.get("max", [0, rest.y + .16, 0])[1] - .015, rest.z - .01)
	match prop:
		"flag", "red_flag":     # on a staff upright in the fist, the cloth away from them
			var out := Vector3(.62, 0, -.78)
			shape.rod(grip - Vector3(0, .08, 0), grip + Vector3(0, .52, 0), .009, INK.wood, TOOL, 4)
			shape.quad(grip + Vector3(0, .16, 0), grip + out * .38 + Vector3(0, .13, 0), grip + out * .38 + Vector3(0, .47, 0), grip + Vector3(0, .5, 0), INK.green if prop == "flag" else INK.red, TOOL)
		"broom":    # both hands are on it: work_sweep in tools/blender/people/poses.py
			var along := Vector3(0, -.722, -.692); var end := grip + along * ((grip.y - .03) / .722)
			shape.rod(grip - along * .22, end - along * .34, .009, INK.wood, ALWAYS, 4)
			shape.rod(end - along * .34, end, .014, INK.bamboo, ALWAYS, 5, .07)
		"rod":      # as work_cast holds it
			var tip: Vector3 = grip + Vector3(0, .4, -.917) * 3.1
			shape.rod(grip - Vector3(0, .4, -.917) * .25, tip, .011, INK.bamboo, ALWAYS, 4, .004)
			shape.rod(tip, tip + Vector3(0, -2.3, -.25), .003, INK.white, ALWAYS, 3)
		"bar":
			shape.rod(Vector3(grip.x, .02, grip.z), Vector3(grip.x, grip.y + .30, grip.z), .014, INK.steel, TOOL, 5)
		"stick":
			shape.rod(Vector3(grip.x, .02, grip.z), Vector3(grip.x, grip.y + .35, grip.z), .012, INK.bamboo, TOOL, 5, .010)
		_: _shape_of(shape, prop, grip, crown, 0.0, 1.0)
	var back := from.affine_inverse(); var joints := PackedInt32Array(); var weights := PackedFloat32Array()
	for i in shape.points.size():
		shape.points[i] = rest + back * shape.points[i]; shape.normals[i] = (back.basis * shape.normals[i]).normalized()
		joints.append_array([number, 0, 0, 0]); weights.append_array([1.0, 0.0, 0.0, 0.0])
	var arrays := []; arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = shape.points; arrays[Mesh.ARRAY_NORMAL] = shape.normals; arrays[Mesh.ARRAY_TEX_UV] = shape.uvs
	arrays[Mesh.ARRAY_BONES] = joints; arrays[Mesh.ARRAY_WEIGHTS] = weights; arrays[Mesh.ARRAY_INDEX] = shape.indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

# --- hashes of absolute places ---------------------------------------------------------

## A well-mixed 0..1 draw for an integer pair and a salt.
static func h01(a: int, b: int, salt: int) -> float:
	var h: int = ((a * 0x27d4eb2d) ^ (b * 0x165667b1) ^ (salt * 0x9E3779B1)) & 0xFFFFFFFF
	h ^= h >> 15; h = (h * 0x2c1b3c6d) & 0xFFFFFFFF
	h ^= h >> 12; h = (h * 0x297a2d39) & 0xFFFFFFFF
	h ^= h >> 15
	return float(h) / 4294967295.0

static func _pick(list: Array, r: float):
	return list[mini(int(r * list.size()), list.size() - 1)]

# --- the tile builders ------------------------------------------------------------------

## Called from geographic_scenery_chunk.gd build() for a detailed tile, after the village
## scenery (so houses, lanes, yards and the railway's own things are in the tile's occupancy,
## which this only reads) and before the planting (whose rank growth then keeps off the
## places people stand on: _reserve).
static func add(c) -> void:
	var counts := {gangs = 0, trackmen = 0, patrols = 0, wavers = 0, waiting = 0, walkers = 0, field = 0, yard = 0, water = 0, wall = 0, school = 0, cattle = 0, goats = 0, dogs = 0, hens = 0, people = 0, groups = 0, nodes = 0}
	if off:
		c.root.set_meta("line_life", {counts = counts, placed = []}); return
	var began := Time.get_ticks_usec()
	var w := {c = c, geo = c.geo, counts = counts, placed = [], next_group = 0, busy = [], no = {}, taken = []}
	# (A tile of a tool or a test may know no alignment at all.)
	var pieces: Array = Details._alignment(c) if "rail_bins" in c.geo else []
	var lap := began
	if not pieces.is_empty():
		w.busy = Pway._busy(c, pieces)
		for item in c.root.get_meta("pway_placed", []): w.busy.append(Vector2(c.geo.nearest_rail(item.position.x, item.position.z).s, 9.0))
		pieces = Pway._reference(c, pieces)
		lap = _lap(w, "ms_start", lap)
		_wall_sitters(w, pieces)
		lap = _lap(w, "ms_walls", lap)
		for piece in pieces:
			if GhatData.in_ghat(piece.s) or GhatData.in_ghat(piece.e): continue
			_gangs(w, piece)
			_patrols(w, piece)
			_watchers(w, piece)
			_tethered(w, piece)
		lap = _lap(w, "ms_line", lap)
	_fields(w)
	lap = _lap(w, "ms_fields", lap)
	_yards(w)
	lap = _lap(w, "ms_yards", lap)
	_banks(w)
	lap = _lap(w, "ms_banks", lap)
	if not w.taken.is_empty():
		var bare: Array = (c.root.get_meta("pway_placed", []) as Array).duplicate()
		for t: Vector3 in w.taken: bare.append({kind = "line_life", position = Vector3(t.x + c.origin.x, 0, t.y + c.origin.z), angle = 0.0})
		c.root.set_meta("pway_placed", bare)
	counts.people = w.placed.size()
	counts.groups = w.next_group
	if _prepared: counts.nodes = _build_nodes(c, w.placed)
	c.root.set_meta("line_life", {counts = counts, placed = w.placed})
	if debug:
		var seen := {}
		for item in w.placed:
			if seen.has(item.group): continue
			seen[item.group] = true
			print("LINELIFE %s xz:%.0f,%.0f y %.2f rail %.1f m %s x%.2f" % [item.what, item.at.x, item.at.z, item.at.y, c.geo.nearest_rail(item.at.x, item.at.z).distance, item.figure, item.scale])
		print("LINELIFE tile %s %s refused %s built in %.1f ms" % [c.root.name, counts, w.no, (Time.get_ticks_usec() - began) / 1000.0])

## One person: `figure` a STANDING name (or "seated:<name>"), `at` absolute, facing `toward`
## (a horizontal direction), `pose` one of the enum above, `flags` the sum of HIVIS, NIGHT, RAIN, ALOOF.
static func _person(w: Dictionary, what: String, group: int, figure: String, at: Vector3, toward: Vector3, pose: int, flags: float = 0.0, props: Array = [], path: float = 0.0, scale: float = 1.0, far: float = FAR) -> void:
	var own := h01(roundi(at.x * 8.0), roundi(at.z * 8.0), 77)
	w.placed.append({what = what, group = group, figure = figure, at = at, yaw = atan2(-toward.x, -toward.z), scale = scale,
		custom = Color(own, path, float(pose), 1.0 + flags), props = props, path = path, far = far})

## One animal: `animal` an ANIMALS name, `what` GRAZE, ALERT or PECK.
static func _animal(w: Dictionary, label: String, group: int, animal: String, at: Vector3, toward: Vector3, what: int, flags: float = 0.0, path: float = 0.0, scale: float = 1.0) -> void:
	var own := h01(roundi(at.x * 8.0), roundi(at.z * 8.0), 78)
	w.placed.append({what = label, group = group, animal = animal, figure = "", at = at, yaw = atan2(-toward.x, -toward.z), scale = scale,
		custom = Color(own, path, float(what), 1.0 + flags), props = [], path = path, far = FAR})

## A loose thing (a bicycle, a bench, a tether stake) turned by `yaw`.
static func _thing(w: Dictionary, group: int, thing: String, at: Vector3, yaw: float) -> void:
	w.placed.append({what = "thing", group = group, animal = thing, figure = "", at = at, yaw = yaw, scale = 1.0, custom = Color(0, 0, 0, 1), props = [], path = 0.0, far = FAR})

## (Debug: the builder's time for each part, in the tile's line.)
static func _lap(w: Dictionary, key: String, since: int) -> int:
	var now := Time.get_ticks_usec()
	if debug: w.no[key] = snappedf((now - since) / 1000.0, .1)
	return now

static func _group(w: Dictionary) -> int:
	w.next_group += 1
	return w.next_group - 1

static func _is_busy(w: Dictionary, s: float, margin: float) -> bool:
	for b: Vector2 in w.busy:
		if absf(b.x - s) < b.y + margin: return true
	return false

static func _inside(local: Vector2, margin: float) -> bool:
	return local.x >= margin and local.y >= margin and local.x <= 512 - margin and local.y <= 512 - margin

## A place to stand beside the line at chainage s, `beyond` metres outside the tracks'
## envelope on `side`: {} unless it is in this tile, clear of every track, off roads,
## buildings, water and platforms, off bridges and stations, and near rail level.
static func _cess(w: Dictionary, piece: Dictionary, s: float, side: float, beyond: float, level: float = .9, station: float = 110.0) -> Dictionary:
	var c = w.c; var geo = w.geo
	if Details._on_bridge(geo, s, 12): return _no(w, "bridge")
	if not Tunnels.at(s, 25.0).is_empty(): return _no(w, "tunnel")
	var f: Dictionary = Pway._frame(piece, s)
	if _station_within(geo, f.p, station): return _no(w, "station")
	var d0: float = Details._outer(geo, f, side, CLEAR, 9.0)
	if d0 == INF: return _no(w, "tracks")
	var p: Vector3 = f.p + f.right * side * (d0 + beyond)
	if not Details._track_clear(geo, p, CLEAR): return _no(w, "track")
	# (A place asked for beyond the piece's end is on its tangent: where the line curves away
	# from that, the place is not beside the line any more.)
	if absf(float(geo.nearest_rail(p.x, p.z).distance) - (d0 + beyond)) > 1.2: return _no(w, "curve")
	if _between_tracks(geo, p, f.right * side): return _no(w, "between")
	var local := Details._local(c, p)
	if not _inside(local, 1.5): return _no(w, "tile")
	if c._class_at(local.x, local.y) in [4, 5, 8]: return _no(w, "cover")
	if not c.occupancy.clear(local, .45) or not _free(w, local, .45): return _no(w, "occupied")
	var ground: float = Details._h(c, local.x, local.y)
	# (The formation's top is about half a metre under the rail level the alignment carries.)
	if absf(ground - (f.p.y - .55)) > level: return _no(w, "level")
	return {point = Vector3(p.x, ground, p.z), toward = -f.right * side, along = f.along, d = d0 + beyond, local = local, rail = f.p}

## True within `margin` metres of a station's site (its platforms and yard). The site index
## knows a zone only in the tiles it lies in, so the neighbouring tiles are looked at too.
static func _station_within(geo, p: Vector3, margin: float) -> bool:
	var cell := Vector2i(floori(p.x / 512), floori(p.z / 512))
	var reach := ceili(margin / 512.0)
	for x in range(cell.x - reach, cell.x + reach + 1):
		for z in range(cell.y - reach, cell.y + reach + 1):
			for zone in geo.station_sites.get(Vector2i(x, z), []):
				var d: Vector3 = Vector3(p.x, zone.centre.y, p.z) - zone.centre
				if absf(d.dot(zone.basis.x)) <= zone.extent.x * .5 + margin and absf(d.dot(zone.basis.z)) <= zone.extent.y * .5 + margin: return true
	return false

## True if another track (a loop, a siding, the other line of a wide double line) lies
## within 14 m further out: the place is between tracks, not beside the railway.
static func _between_tracks(geo, p: Vector3, outward: Vector3) -> bool:
	for further in [2.5, 5.0, 7.5, 10.0, 12.5]:
		if not Details._track_clear(geo, p + outward * further, -1.8): return true
	return false

## The chainage near s0 where the growth beside the line is most trodden and cut (the
## verge's own fields: its cess path is widest, its ground most cleared): people stand there.
static func _clearing(piece: Dictionary, s0: float, side: float) -> float:
	var best := s0; var most := -1.0
	for j in range(-4, 5):
		var s := s0 + j * 7.0
		if s < piece.s or s >= piece.e: continue
		var f: Dictionary = Pway._frame(piece, s)
		var p: Vector3 = f.p + f.right * side * 4.6
		var open: float = Verge.path_width(p.x, p.z) + 2.0 * Verge.fields(p.x, p.z).z - absf(j) * .04
		if open > most: most = open; best = s
	return best

static func _no(w: Dictionary, why: String) -> Dictionary:
	if debug: w.no[why] = w.no.get(why, 0) + 1
	return {}

## The spot is taken (nobody else of these stands there) and the verge's rank growth keeps
## off it: verge_growth.gd leaves a 2.6 m disc bare round everything in the tile's
## `pway_placed` list, to which add() appends these places. Nothing is added to the tile's
## occupancy: that would change the planting (measured: +0.9 M primitives in one cab view,
## the blade patches coming back where clumps were kept out, and other trees elsewhere).
static func _reserve(w: Dictionary, local: Vector2, half: float = .7) -> void:
	w.taken.append(Vector3(local.x, local.y, half))

## True if nothing of these has taken the ground within `radius` of a tile-local place.
static func _free(w: Dictionary, local: Vector2, radius: float) -> bool:
	for t: Vector3 in w.taken:
		if Vector2(t.x, t.y).distance_squared_to(local) < (t.z + radius) * (t.z + radius): return false
	return true

# --- the permanent way's own people ------------------------------------------------------

## A gang of trackmen on the cess: five to eight men in orange vests with bars, a mate
## standing by, and a lookout with a hand flag some way off each end. They work bent until a
## train is in sight, then stand clear and watch it by.
static func _gangs(w: Dictionary, piece: Dictionary) -> void:
	for k in range(floori(piece.s / gang_bin), floori(piece.e / gang_bin) + 1):
		if h01(k, 1, 301) > .55: continue
		var s := (k + .12 + .76 * h01(k, 2, 302)) * gang_bin
		if s < piece.s or s >= piece.e: continue
		var first := -1.0 if h01(k, 3, 303) < .5 else 1.0
		var done := false
		for shift in [0.0, 45.0, -45.0, 90.0]:
			for side in [first, -first]:
				if not done and _gang(w, piece, s + shift, side, k): done = true

static func _gang(w: Dictionary, piece: Dictionary, s: float, side: float, k: int) -> bool:
	if _is_busy(w, s, 14): return false
	var men := 5 + int(3.99 * h01(k, 4, 304))
	var spots := []
	for i in men:
		var at := s + (i - men * .5) * 2.3 + (h01(k, i, 305) - .5) * .9
		var spot := _cess(w, piece, at, side, .12 + .55 * h01(k, i, 306), .7, 260.0)
		if spot.is_empty(): return false
		spots.append(spot)
	var group := -1
	for i in men:
		# (Groups of three: each is one batch, drawn at its own distance.)
		if i % 3 == 0: group = _group(w)
		var spot: Dictionary = spots[i]
		var mate := i == men - 1
		var toward: Vector3 = (spot.toward as Vector3).rotated(Vector3.UP, (h01(k, i, 307) - .5) * .7)
		_person(w, "gang", group, _pick(TRACKMEN, h01(k, i, 308)), spot.point, toward, STAND if mate else GANG, HIVIS, [] if mate else ["bar"], 0.0, 1.0, FAR_GANG)
		_reserve(w, spot.local)
	w.counts.gangs += 1; w.counts.trackmen += men
	w.busy.append(Vector2(s, 70.0)) # (nobody else stands about among a gang and its lookouts)
	# Lookouts: one each way, flag in hand, facing the way a train would come.
	for end in [-1.0, 1.0]:
		var at: float = s + end * (38.0 + 14.0 * h01(k, int(end) + 5, 309))
		var spot := _cess(w, piece, at, side, .25, .7, 60.0)
		if spot.is_empty(): continue
		var facing: Vector3 = ((spot.along as Vector3) * end + (spot.toward as Vector3) * .35).normalized()
		_person(w, "lookout", _group(w), _pick(TRACKMEN, h01(k, int(end) + 7, 310)), spot.point, facing, LOOKOUT, HIVIS, ["flag"], 0.0, 1.0, FAR_GANG)
		_reserve(w, spot.local)
		w.counts.trackmen += 1
	return true

## A keyman on his beat: walking the cess alone, a hammer in his hand; out in the rain under
## an umbrella, and at night with a lamp.
static func _patrols(w: Dictionary, piece: Dictionary) -> void:
	for k in range(floori(piece.s / PATROL_BIN), floori(piece.e / PATROL_BIN) + 1):
		if h01(k, 1, 401) > .55: continue
		var s := (k + .1 + .8 * h01(k, 2, 402)) * PATROL_BIN
		if s < piece.s or s >= piece.e: continue
		var first := -1.0 if h01(k, 3, 403) < .5 else 1.0
		var done := false
		for side in [first, -first]:
			if not done and _walk(w, piece, s, side, .3 + .35 * h01(k, 4, 404), 44.0, "patrol", _pick(TRACKMEN, h01(k, 5, 405)), STAND, HIVIS + NIGHT + RAIN, ["hammer", "lamp", "umbrella"], 1.0 if h01(k, 6, 406) < .5 else -1.0, FAR_GANG):
				done = true
				w.counts.patrols += 1

## Somebody walking `length` metres along the line, `beyond` outside the envelope: true if
## the whole path is clear ground at rail level (checked every 4 m).
static func _walk(w: Dictionary, piece: Dictionary, s: float, side: float, beyond: float, length: float, what: String, figure: String, pose: int, flags: float, props: Array, way: float, far: float = FAR) -> bool:
	if _is_busy(w, s, length * .5 + 6): return false
	var middle := _cess(w, piece, s, side, beyond, .8)
	if middle.is_empty(): return false
	var steps := int(length / 8.0)
	for i in range(-steps, steps + 1):
		if i == 0: continue
		var spot := _cess(w, piece, s + i * 4.0, side, beyond, .8)
		if spot.is_empty(): return false
		# The path is straight (the shader walks the person's own -Z): the line must not curve into it.
		var straight: Vector3 = middle.point + (middle.along as Vector3) * (i * 4.0)
		if not Details._track_clear(w.geo, straight, CLEAR): return false
		if absf(spot.point.y - middle.point.y) > .35: return false
	_person(w, what, _group(w), figure, middle.point, (middle.along as Vector3) * way, pose, flags, props, length, 1.0, far)
	return true

## Lads (and the odd grown-up) sitting on a compound wall that backs onto the line, legs
## dangling on the railway's side, watching the trains; some lift a hand. The walls are
## trackside_details.gd's, found by its own rule (village_scenery.gd reads them the same way
## for its paint): about one run of wall in seven has one to three sitters on one panel, at
## most three such panels a tile.
static func _wall_sitters(w: Dictionary, pieces: Array) -> void:
	var c = w.c
	var homes: Array = Details._homes(c)
	if homes.is_empty(): return
	var sat := 0
	for piece in pieces:
		if GhatData.in_ghat(piece.s) or GhatData.in_ghat(piece.e): continue
		for side in [-1.0, 1.0]:
			for run: Dictionary in Village._plastered_runs(c, piece, side, homes):
				var id: int = run.run
				var salt := id * 2 + (1 if side > 0 else 0)
				if sat >= 3 or h01(salt, 1, 951) > .14: continue
				sat += 1
				var path: Array = Details._split(run.points, 6.0)
				if path.size() < 2: continue
				var i := 1 + mini(int(h01(salt, 2, 952) * (path.size() - 1)), path.size() - 2)
				var a: Vector3 = path[i - 1]; var b: Vector3 = path[i]
				var along := b - a; along.y = 0
				var length := along.length()
				if length < 3.4: continue
				along /= length
				var la := Details._local(c, a); var lb := Details._local(c, b)
				if not _inside(la, 1.0) or not _inside(lb, 1.0): continue
				# (The panel's top as trackside_details.gd _wall builds it: level, on the higher end, under an 8 cm cap.)
				var top: float = maxf(Details._h(c, la.x, la.y), Details._h(c, lb.x, lb.y)) + 1.3 + .4 * Details._hash01(id, 311) + .08
				var toward: Vector3 = run.toward
				var group := _group(w)
				# Between the end pillar and the middle one (pillars every 3 m).
				var room := length * .5 - .75
				var n := mini(1 + int(2.6 * h01(salt, 3, 953)), 1 + int(room / .55))
				var half := 0.0 if h01(salt, 4, 954) < .5 else length * .5
				for k in n:
					var size := 1.0 if h01(salt, 10 + k, 955) < .25 else .7 + .16 * h01(salt, 10 + k, 956)
					var at: Vector3 = a + along * (half + .45 + k * .55 + .1 * h01(salt, 10 + k, 957)) + toward * .05
					at.y = top - .43 * size
					_person(w, "wall", group, "seated:" + ("man_mundu" if size < 1.0 else _pick(SEATED, h01(salt, 10 + k, 958))), at, toward.rotated(Vector3.UP, (h01(salt, 10 + k, 959) - .5) * .5),
						WAVE if h01(salt, 10 + k, 960) < .6 else STAND, 0.0, [], 0.0, size)
					w.counts.wall += 1

# --- people beside the line ----------------------------------------------------------------

## How settled the land is round an absolute place: 0 open country .. 1 houses all round.
static func _settled(c, p: Vector3, reach: float = 130.0) -> float:
	var local := Details._local(c, p)
	var near := 0
	for residence in c.rendered_buildings:
		if (residence.centre as Vector2).distance_squared_to(local) < reach * reach: near += 1
	return clampf(near / 5.0, 0.0, 1.0)

## Every 150 m and side: perhaps children who wave, somebody waiting to cross with a load,
## somebody walking the path beside the line, a couple standing about.
static func _watchers(w: Dictionary, piece: Dictionary) -> void:
	var c = w.c
	for k in range(floori(piece.s / WATCH_BIN), floori(piece.e / WATCH_BIN) + 1):
		for side_index in 2:
			var side := -1.0 if side_index == 0 else 1.0
			var s := (k + .1 + .8 * h01(k, side_index, 501)) * WATCH_BIN
			if s < piece.s or s >= piece.e: continue
			if _is_busy(w, s, 6):
				_no(w, "busy"); continue
			var f: Dictionary = Pway._frame(piece, s)
			var settled := _settled(c, f.p + f.right * side * 40.0)
			if debug: w.no["settled"] = w.no.get("settled", 0.0) + settled
			# Children on their way to school and home again (out only at those hours: the figure
			# shader's SCHOOL flag), two to five along the path, in settled country.
			if h01(k, side_index, 580) < .2 * settled: _schoolchildren(w, piece, s + 40.0, side, k * 2 + side_index)
			if h01(k, side_index, 502) > .12 + .55 * settled:
				_no(w, "nobody"); continue
			_no(w, "somebody")
			var kind := h01(k, side_index, 503)
			var salt := k * 2 + side_index
			s = _clearing(piece, s, side)
			if kind < .36: _wavers(w, piece, s, side, salt)
			elif kind < .62: _waiting(w, piece, s, side, salt)
			elif kind < .7 and _cyclist(w, piece, s, side, salt): pass
			elif kind < .84:
				var laden := h01(salt, 1, 520) < .45
				var woman := h01(salt, 2, 521) < .5
				var props := [_pick(["sack", "bundle", "basket", "pot"] if woman else ["sack", "bundle", "sack"], h01(salt, 3, 522))] if laden else []
				var rain := RAIN if not laden and h01(salt, 4, 523) < .6 else 0.0
				# (An umbrella against the sun, as half of Kerala carries one.)
				if rain > 0 and h01(salt, 8, 527) < (.5 if woman else .2):
					rain += PARASOL; props.append("parasol")
				elif rain > 0: props.append("umbrella")
				if _walk(w, piece, s, side, .2 + .4 * h01(salt, 5, 524), 36.0, "walker", _pick(WOMEN if woman else MEN, h01(salt, 6, 525)), LOAD if laden else STAND, rain + ALOOF, props, 1.0 if h01(salt, 7, 526) < .5 else -1.0):
					w.counts.walkers += 1
			else: _standing(w, piece, s, side, salt)

## Two to five schoolchildren walking the cess path the same way, strung out along 40 m.
static func _schoolchildren(w: Dictionary, piece: Dictionary, s: float, side: float, salt: int) -> void:
	var way := 1.0 if h01(salt, 1, 581) < .5 else -1.0
	var n := 2 + int(3.99 * h01(salt, 2, 582))
	for i in n:
		var girl := h01(salt, 10 + i, 583) < .45
		if _walk(w, piece, s + (i - n * .5) * 2.2, side, .15 + .5 * h01(salt, 10 + i, 584), 40.0, "school", "woman_churidar" if girl else "school_boy", STAND, SCHOOL + ALOOF + (RAIN if h01(salt, 10 + i, 585) < .5 else 0.0), ["umbrella"] if h01(salt, 10 + i, 585) < .5 else [], way):
			var child: Dictionary = w.placed[-1]
			child.scale = (.74 if girl else .84) + .16 * h01(salt, 10 + i, 586)
			w.counts.school += 1

## A man on a bicycle along the cess path, as people ride it between a house and a road:
## 64 m at a time. The rider is a seated figure; the bicycle under him is moved by the same
## rule from the same instance data (line_life_ride.gdshader).
static func _cyclist(w: Dictionary, piece: Dictionary, s: float, side: float, salt: int) -> bool:
	var length := 64.0
	var beyond := .3 + .3 * h01(salt, 1, 570)
	if _is_busy(w, s, length * .5 + 6): return false
	var middle := _cess(w, piece, s, side, beyond, .8)
	if middle.is_empty(): return false
	for i in range(-8, 9):
		if i == 0: continue
		var spot := _cess(w, piece, s + i * 4.0, side, beyond, .8)
		if spot.is_empty(): return false
		if not Details._track_clear(w.geo, middle.point + (middle.along as Vector3) * (i * 4.0), CLEAR + .2): return false
		if absf(spot.point.y - middle.point.y) > .4: return false
	var way: Vector3 = (middle.along as Vector3) * (1.0 if h01(salt, 2, 571) < .5 else -1.0)
	var group := _group(w)
	# (The saddle is 0.95 m up; a seated figure's seat is 0.43 m over its own origin.)
	_person(w, "cyclist", group, "seated:" + _pick(["man_mundu", "elder_mundu", "man_mundu"], h01(salt, 3, 572)), middle.point + Vector3(0, .5, 0) + way * -.24, way, STAND, RIDES + ALOOF, [], length)
	var rider: Dictionary = w.placed[-1]
	w.placed.append({what = "thing", group = group, animal = RIDDEN, figure = "", at = middle.point, yaw = rider.yaw, scale = 1.0, custom = rider.custom, props = [], path = length, far = FAR})
	w.counts.walkers += 1
	return true

## One to four people, mostly children, a few metres back from the cess, who turn and wave.
static func _wavers(w: Dictionary, piece: Dictionary, s: float, side: float, salt: int) -> void:
	var n := 1 + int(3.6 * h01(salt, 1, 530) * h01(salt, 2, 531) + .9 * h01(salt, 3, 532))
	var beyond := .35 + .5 * h01(salt, 4, 533)
	# Half of them stand back from the line, in a patch of the verge trodden bare (a path's
	# end, a gap in a wall): seen for longer from a window than anybody on the cess.
	var back := h01(salt, 5, 529) < .5
	var out := 4.0 + 6.5 * h01(salt, 6, 528)
	var group := _group(w)
	var placed := 0
	for i in n:
		var at := s + (i - n * .5) * 1.0 + (h01(salt, i, 534) - .5) * .5
		var spot := _verge(w, piece, at, side, out + (h01(salt, i, 535) - .5) * 1.4, .7) if back else _cess(w, piece, at, side, beyond + (h01(salt, i, 535) - .5) * .5, 1.6)
		if spot.is_empty(): continue
		var child := h01(salt, i, 536) < .68
		var figure: String = ("school_boy" if h01(salt, i, 537) < .6 else _pick(CHILDREN, h01(salt, i, 538))) if child else _pick(ANYONE, h01(salt, i, 538))
		var scale := (.74 + .2 * h01(salt, i, 539)) if child else 1.0
		if child and figure != "school_boy": scale = .68 + .14 * h01(salt, i, 539)
		_person(w, "wavers", group, figure, spot.point, spot.toward, WAVE, 0.0, [], 0.0, scale)
		_reserve(w, spot.local, 1.9 if back else 1.2)
		placed += 1
	w.counts.wavers += placed

## People waiting at the edge of the cess to cross once the train has gone: a load on the
## head, a child by the hand.
static func _waiting(w: Dictionary, piece: Dictionary, s: float, side: float, salt: int) -> void:
	var n := 1 + int(2.2 * h01(salt, 1, 540))
	var group := _group(w)
	for i in n:
		var spot := _cess(w, piece, s + i * .85 + (h01(salt, i, 541) - .5) * .3, side, .15 + .6 * h01(salt, i, 542), 1.0)
		if spot.is_empty(): continue
		var woman := h01(salt, i, 543) < .5
		var laden := h01(salt, i, 544) < .5
		var child := not laden and h01(salt, i, 545) < .25
		var toward: Vector3 = (spot.toward as Vector3).rotated(Vector3.UP, (h01(salt, i, 546) - .5) * .6)
		# (Some hold an umbrella up against the sun as they wait, the women more than the men.)
		var shaded := not laden and not child and h01(salt, i, 561) < (.4 if woman else .12)
		_person(w, "waiting", group, "school_boy" if child else _pick(WOMEN if woman else MEN, h01(salt, i, 547)), spot.point, toward, LOAD if laden else STAND, 0.0 if laden else (RAIN + (PARASOL if shaded else 0.0)),
			[_pick(["sack", "bundle", "basket", "pot"] if woman else ["sack", "bundle", "sack"], h01(salt, i, 548))] if laden else (["parasol"] if shaded else ["umbrella"]), 0.0, .8 if child else 1.0)
		_reserve(w, spot.local, 1.1)
		w.counts.waiting += 1
		# A man with his bicycle, wheeled as far as the line.
		if not woman and not laden and not child and h01(salt, i, 549) < .45:
			var beside := _cess(w, piece, s + i * .85 + .75, side, .45 + .6 * h01(salt, i, 542), 1.0)
			if not beside.is_empty():
				var owner: Dictionary = w.placed[-1]
				_thing(w, group, "ll_bicycle", beside.point, atan2((beside.along as Vector3).x, (beside.along as Vector3).z) + (PI if h01(salt, i, 560) < .5 else 0.0))
				w.placed[-1].custom = Color(owner.custom.r, 0, 0, 1) # (its owner's seed: it leaves when he does)
				_reserve(w, beside.local, 1.0)

## Two or three grown-ups standing about near the boundary, who look round at the train.
static func _standing(w: Dictionary, piece: Dictionary, s: float, side: float, salt: int) -> void:
	var n := 2 + int(1.6 * h01(salt, 1, 550))
	var beyond := .3 + .4 * h01(salt, 2, 551)
	var group := _group(w)
	var middle := _cess(w, piece, s, side, beyond, 1.6)
	if middle.is_empty(): return
	for i in n:
		# (In a row along the trodden path, turned to each other.)
		var spot := _cess(w, piece, s + (i - (n - 1) * .5) * .85, side, beyond + (h01(salt, i, 552) - .5) * .5, 1.6)
		if spot.is_empty(): continue
		var facing: Vector3 = (middle.point - spot.point); facing.y = 0
		if facing.length() < .05: facing = spot.toward
		_person(w, "standing", group, _pick(ANYONE, h01(salt, i, 553)), spot.point, (facing.normalized() + (spot.toward as Vector3) * .7).normalized(), STAND if h01(salt, i, 554) < .8 else WAVE, RAIN if h01(salt, i, 555) < .3 else 0.0, ["umbrella"] if h01(salt, i, 555) < .3 else [])
		_reserve(w, spot.local, 1.3)
		w.counts.waiting += 1

## A patch of the railway's own verge, `out` metres beyond the cess: {} unless it is in the
## tile, off roads, buildings, water and the boundary wall's line, and the ground is not far
## below the line.
static func _verge(w: Dictionary, piece: Dictionary, s: float, side: float, out: float, radius: float) -> Dictionary:
	var c = w.c; var geo = w.geo
	if Details._on_bridge(geo, s, 20): return _no(w, "bridge")
	if not Tunnels.at(s, 25.0).is_empty(): return _no(w, "tunnel")
	var f: Dictionary = Pway._frame(piece, s)
	if _station_within(geo, f.p, 110.0): return _no(w, "station")
	var d0: float = Details._outer(geo, f, side, CLEAR, 9.0)
	if d0 == INF: return _no(w, "tracks")
	# (The boundary walls and fences of trackside_details.gd begin 12 m from the alignment.)
	var limit: float = Details.WALL_FROM - .6 - radius * .5
	if d0 + out > limit: out = limit - d0
	if out < 1.8: return _no(w, "narrow")
	var p: Vector3 = f.p + f.right * side * (d0 + out)
	if not Details._track_clear(geo, p, radius + 1.2): return _no(w, "track")
	if _between_tracks(geo, p, f.right * side): return _no(w, "between")
	var local := Details._local(c, p)
	if not _inside(local, radius + 2.0): return _no(w, "tile")
	for q in [local, local + Vector2(radius, 0), local - Vector2(radius, 0), local + Vector2(0, radius), local - Vector2(0, radius)]:
		if c._class_at(q.x, q.y) in [4, 5, 8]: return _no(w, "cover")
	if not c.occupancy.clear(local, minf(radius, 6.0)) or not _free(w, local, radius): return _no(w, "occupied")
	var ground: float = c._ground(local.x, local.y)
	if c.wet_samples.get(local, false): return _no(w, "water")
	if absf(ground - (f.p.y - .55)) > 2.2: return _no(w, "level")
	return {point = Vector3(p.x, ground, p.z), toward = -f.right * side, along = f.along, local = local}

## Animals on the railway's verge, as everywhere in Kerala: a cow or two on a tether in a
## patch they have grazed short, a buffalo in a wet hollow, a few goats with their herder.
static func _tethered(w: Dictionary, piece: Dictionary) -> void:
	var c = w.c
	for k in range(floori(piece.s / TETHER_BIN), floori(piece.e / TETHER_BIN) + 1):
		for side_index in 2:
			var side := -1.0 if side_index == 0 else 1.0
			var s := (k + .1 + .8 * h01(k, side_index, 801)) * TETHER_BIN
			if s < piece.s or s >= piece.e or _is_busy(w, s, 10): continue
			var f: Dictionary = Pway._frame(piece, s)
			var settled := _settled(c, f.p + f.right * side * 40.0)
			if h01(k, side_index, 802) > .16 + .2 * settled: continue
			s = _clearing(piece, s, side)
			var salt := k * 2 + side_index
			var kind := h01(salt, 1, 803)
			var out := 3.6 + 4.2 * h01(salt, 2, 804)
			var spot := _verge(w, piece, s, side, out, 2.0)
			if spot.is_empty(): continue
			var group := _group(w)
			var heading: Vector3 = (spot.along as Vector3).rotated(Vector3.UP, (h01(salt, 3, 805) - .5) * 2.4 + (PI if h01(salt, 4, 806) < .5 else 0.0))
			if kind < .45:
				# One or two cattle, or a cow and her calf, each on a stake.
				var wet: bool = Verge.fields(spot.point.x, spot.point.z).x > .62
				var animal: String = "ll_buffalo" if wet or h01(salt, 5, 807) < .2 else "ll_cow"
				_animal(w, "cattle", group, animal, spot.point, heading, GRAZE, RAIN, 0.0, .92 + .14 * h01(salt, 6, 808))
				_reserve(w, spot.local, 2.3)
				_thing(w, group, "ll_stake", spot.point + heading.rotated(Vector3.UP, 2.2) * 2.4, h01(salt, 7, 809) * TAU)
				w.counts.cattle += 1
				if h01(salt, 8, 810) < .45:
					var second := _verge(w, piece, s + 3.2 + 1.5 * h01(salt, 9, 811), side, out + (h01(salt, 10, 812) - .5) * 1.5, 1.6)
					if not second.is_empty():
						var calf := animal == "ll_cow" and h01(salt, 11, 813) < .5
						_animal(w, "cattle", group, animal, second.point, heading.rotated(Vector3.UP, 1.1 + h01(salt, 12, 814)), GRAZE, RAIN, 0.0, (.55 + .1 * h01(salt, 13, 815)) if calf else (.9 + .14 * h01(salt, 13, 815)))
						_reserve(w, second.local, 2.0)
						w.counts.cattle += 1
			elif kind < .68:
				# Three to six goats browsing, and whoever minds them standing by with a stick.
				var n := 3 + int(3.99 * h01(salt, 5, 820))
				for i in n:
					var at := _verge(w, piece, s + (h01(salt, i, 821) - .5) * 7.0, side, out + (h01(salt, i, 822) - .5) * 3.0, .8)
					if at.is_empty(): continue
					_animal(w, "goats", group, "ll_goat", at.point, heading.rotated(Vector3.UP, h01(salt, i, 823) * TAU), GRAZE if h01(salt, i, 824) < .7 else ALERT, 0.0, 0.0, (.6 if h01(salt, i, 825) < .25 else .9) + .15 * h01(salt, i, 826))
					_reserve(w, at.local, 1.1)
					w.counts.goats += 1
				var herder := _cess(w, piece, s + 4.5, side, .3 + .4 * h01(salt, 6, 827), 1.6)
				if not herder.is_empty():
					_person(w, "herder", _group(w), _pick(["elder_mundu", "woman_sari", "man_mundu", "man_trousers"], h01(salt, 7, 828)), herder.point, (-(herder.toward as Vector3)).rotated(Vector3.UP, (h01(salt, 8, 829) - .5) * 1.2), STAND, 0.0, ["stick"], 0.0, 1.0 if h01(salt, 9, 833) < .6 else .78)
					_reserve(w, herder.local, 1.0)
					w.counts.waiting += 1
			elif kind < .9:
				# (The first of a few nearby places where the path is straight and level enough.)
				var led := false
				for shift in [0.0, 28.0, -28.0, 56.0, -56.0]:
					if not led and _led(w, piece, s + shift, side, salt): led = true
				_no(w, "led" if led else "not led")
			else:
				# A dog trotting the cess path on business of its own.
				if _walk_animal(w, piece, s, side, .25 + .4 * h01(salt, 5, 830), 30.0, "ll_dog", 1.0 if h01(salt, 6, 831) < .5 else -1.0): w.counts.dogs += 1

## Somebody leading a cow or two, or driving a few goats, along the cess path: the animals
## keep the walker's own pace and place (the animal shader's LED flag, the same seed), a few
## metres ahead of them. The whole way, and the animals' start of it, is checked every 4 m.
static func _led(w: Dictionary, piece: Dictionary, s: float, side: float, salt: int) -> bool:
	var length := 32.0
	var beyond := .3 + .3 * h01(salt, 1, 840)
	var way := 1.0 if h01(salt, 2, 841) < .5 else -1.0
	if _is_busy(w, s, length * .5 + 8): return false
	var middle := _cess(w, piece, s, side, beyond, .8)
	if middle.is_empty(): return false
	for i in range(-4, 7):
		if i == 0: continue
		var spot := _cess(w, piece, s + i * 4.0, side, beyond, .8)
		if spot.is_empty(): return false
		if not Details._track_clear(w.geo, middle.point + (middle.along as Vector3) * (i * 4.0), CLEAR + .35): return false
		if absf(spot.point.y - middle.point.y) > .35: return false
	var along: Vector3 = (middle.along as Vector3) * way
	var group := _group(w)
	_person(w, "leading", group, _pick(["elder_mundu", "man_mundu", "woman_sari", "man_mundu"], h01(salt, 3, 842)), middle.point, along, STAND, ALOOF, ["stick"], length)
	var walker: Dictionary = w.placed[-1]
	var goats := h01(salt, 4, 843) < .4
	var n := (2 + int(2.99 * h01(salt, 5, 844))) if goats else (1 + int(1.99 * h01(salt, 5, 844)))
	for i in n:
		var ahead := (1.6 + 1.1 * i) if goats else (2.4 + 2.5 * i)
		var at: Vector3 = middle.point + along * ahead + (middle.toward as Vector3) * (-.25 * (i % 2))
		w.placed.append({what = "led", group = group, animal = "ll_goat" if goats else "ll_cow", figure = "", at = at, yaw = walker.yaw,
			scale = (.85 if goats else .92) + .14 * h01(salt, 10 + i, 846), custom = Color(walker.custom.r, length, float(ALERT) + .4 * h01(salt, 10 + i, 847), 1.0 + LED + RAIN), props = [], path = length, far = FAR})
		if goats: w.counts.goats += 1
		else: w.counts.cattle += 1
	w.counts.walkers += 1
	return true

## An animal going `length` metres along the cess path (the same checks as a person's walk).
static func _walk_animal(w: Dictionary, piece: Dictionary, s: float, side: float, beyond: float, length: float, animal: String, way: float) -> bool:
	if _is_busy(w, s, length * .5 + 6): return false
	var middle := _cess(w, piece, s, side, beyond, .8)
	if middle.is_empty(): return false
	var steps := int(length / 8.0)
	for i in range(-steps, steps + 1):
		if i == 0: continue
		var spot := _cess(w, piece, s + i * 4.0, side, beyond, .8)
		if spot.is_empty(): return false
		if not Details._track_clear(w.geo, middle.point + (middle.along as Vector3) * (i * 4.0), CLEAR): return false
		if absf(spot.point.y - middle.point.y) > .35: return false
	_animal(w, "dog", _group(w), animal, middle.point, (middle.along as Vector3) * way, ALERT, NIGHT + RAIN, length, .9 + .2 * h01(roundi(s), 3, 832))
	return true

## The direction (absolute, horizontal, unit) from an absolute place to the nearest line.
static func _to_rail(geo, x: float, z: float) -> Vector3:
	var gx: float = geo.nearest_rail(x + 2.0, z).distance - geo.nearest_rail(x - 2.0, z).distance
	var gz: float = geo.nearest_rail(x, z + 2.0).distance - geo.nearest_rail(x, z - 2.0).distance
	var away := Vector3(gx, 0, gz)
	return -away.normalized() if away.length() > .01 else Vector3.ZERO

## A place to stand off the railway's land (tile-local): INF unless it is dry, in this tile,
## clear of roads, buildings and each other, and not near a track.
static func _land(c, local: Vector2, radius: float = .5, classes: Array = [4, 5, 8]) -> float:
	if not _inside(local, radius + 1.5): return INF
	if c._class_at(local.x, local.y) in classes: return INF
	if not c.occupancy.clear(local, radius): return INF
	var absolute := Vector3(local.x + c.origin.x, 0, local.y + c.origin.z)
	if not Details._track_clear(c.geo, absolute, 1.0): return INF
	if Details._near_station(c.geo, absolute, 8.0): return INF
	var y: float = c._ground(local.x, local.y)
	return INF if c.wet_samples.get(local, false) else y

## People bent in the paddy: three to seven in a ragged row, transplanting or weeding, on
## an absolute 96 m lattice of the fields 25-170 m from the line.
static func _fields(w: Dictionary) -> void:
	var c = w.c
	var o := Vector2(c.origin.x, c.origin.z)
	for ix in range(floori(o.x / FIELD_CELL), floori((o.x + 512) / FIELD_CELL) + 1):
		for iz in range(floori(o.y / FIELD_CELL), floori((o.y + 512) / FIELD_CELL) + 1):
			var draw := h01(ix, iz, 601)
			if draw > .42: continue
			var centre := Vector2((ix + .15 + .7 * h01(ix, iz, 602)) * FIELD_CELL, (iz + .15 + .7 * h01(ix, iz, 603)) * FIELD_CELL)
			var local := centre - o
			if not _inside(local, 12.0) or c._class_at(local.x, local.y) != 2: continue
			var rail: Dictionary = c.geo.nearest_rail(centre.x, centre.y)
			if rail.distance < 24 or rail.distance > 210: continue
			var row := Vector2.from_angle(h01(ix, iz, 604) * PI)
			if draw > .32:
				# Buffalo (or cattle) turned out on the field: two to four, grazing.
				var herd := _group(w)
				var buffalo := h01(ix, iz, 620) < .6
				for i in 2 + int(2.99 * h01(ix, iz, 621)):
					var q := local + Vector2.from_angle(h01(ix + i, iz, 622) * TAU) * (1.5 + 4.0 * h01(ix + i, iz, 623))
					if c._class_at(q.x, q.y) != 2: continue
					var qy := _land(c, q, 1.2)
					if not is_finite(qy): continue
					_animal(w, "cattle", herd, "ll_buffalo" if buffalo else "ll_cow", Vector3(q.x + o.x, qy - .05, q.y + o.y), Vector3(row.x, 0, row.y).rotated(Vector3.UP, (h01(ix + i, iz, 624) - .5) * 2.0), GRAZE, RAIN, 0.0, .9 + .16 * h01(ix + i, iz, 625))
					w.counts.cattle += 1
				continue
			var n := 3 + int(4.99 * h01(ix, iz, 605))
			var group := -1
			var facing := Vector3(-row.y, 0, row.x) * (1.0 if h01(ix, iz, 606) < .5 else -1.0)
			for i in n:
				var q := local + row * ((i - n * .5) * 1.25) + Vector2(-row.y, row.x) * ((h01(ix * 31 + i, iz, 607) - .5) * 1.1)
				if c._class_at(q.x, q.y) != 2: continue
				var y := _land(c, q, .4)
				if not is_finite(y): continue
				if i % 4 == 0 or group < 0: group = _group(w)
				_person(w, "field", group, _pick(["woman_sari", "woman_churidar", "woman_sari", "man_mundu", "elder_mundu"], h01(ix * 31 + i, iz, 608)), Vector3(q.x + o.x, y - .06, q.y + o.y),
					facing.rotated(Vector3.UP, (h01(ix * 31 + i, iz, 609) - .5) * .5), FIELD, ALOOF if h01(ix * 31 + i, iz, 610) < .5 else 0.0)
				w.counts.field += 1
			# Somebody coming along the bund with a load on the head (the path checked every 4 m).
			if h01(ix, iz, 611) < .45:
				var way := Vector3(row.x, 0, row.y) * (1.0 if h01(ix, iz, 612) < .5 else -1.0)
				var start := local + Vector2(-row.y, row.x) * 3.5
				var clear := true
				for step in range(-4, 5):
					var q := start + row * (step * 4.0)
					if c._class_at(q.x, q.y) != 2 or not is_finite(_land(c, q, .4)): clear = false
				var y0 := _land(c, start, .4)
				if clear and is_finite(y0):
					var woman := h01(ix, iz, 613) < .5
					_person(w, "field", _group(w), _pick(WOMEN if woman else MEN, h01(ix, iz, 614)), Vector3(start.x + o.x, y0, start.y + o.y), way, LOAD, ALOOF,
						[_pick(["bundle", "basket", "pot", "sack"] if woman else ["bundle", "sack"], h01(ix, iz, 615))], 30.0)
					w.counts.field += 1

## Round the houses that back onto the line: somebody sweeping the yard, a child playing,
## somebody who has come out to watch the train.
static func _yards(w: Dictionary) -> void:
	var c = w.c
	var o := Vector2(c.origin.x, c.origin.z)
	for residence in c.rendered_buildings:
		var centre: Vector2 = residence.centre
		var ax := roundi(centre.x + o.x); var az := roundi(centre.y + o.y)
		var draw := h01(ax, az, 701)
		if draw > .27: continue
		var rail: Dictionary = c.geo.nearest_rail(centre.x + o.x, centre.y + o.y)
		if rail.distance < 17 or rail.distance > 120: continue
		var to_rail := _to_rail(c.geo, centre.x + o.x, centre.y + o.y)
		if to_rail == Vector3.ZERO: continue
		var dir := Vector2(to_rail.x, to_rail.z).rotated((h01(ax, az, 702) - .5) * 1.6)
		var reach := 3.0
		for p: Vector2 in residence.get("ring", PackedVector2Array()): reach = maxf(reach, (p - centre).dot(dir))
		var spot := centre + dir * (reach + 1.6 + 2.6 * h01(ax, az, 703))
		var y := _land(c, spot, .6)
		if not is_finite(y): continue
		if c.geo.nearest_rail(spot.x + o.x, spot.y + o.y).distance < 15.5: continue
		var at := Vector3(spot.x + o.x, y, spot.y + o.y)
		var group := _group(w)
		if draw > .15:
			# The yard's own animals: hens scratching about, a dog, a goat or a cow tied by the house.
			var facing := Vector3(dir.x, 0, dir.y).rotated(Vector3.UP, h01(ax, az, 720) * TAU)
			if draw < .2:
				for i in 3 + int(3.99 * h01(ax, az, 721)):
					var q := spot + Vector2.from_angle(h01(ax + i, az, 722) * TAU) * (.4 + 1.5 * h01(ax + i, az, 723))
					var qy := _land(c, q, .3)
					if not is_finite(qy) or c.geo.nearest_rail(q.x + o.x, q.y + o.y).distance < 15.5: continue
					_animal(w, "hens", group, "ll_hen", Vector3(q.x + o.x, qy, q.y + o.y), facing.rotated(Vector3.UP, h01(ax + i, az, 724) * TAU), PECK, 0.0, 0.0, 1.25 if i == 0 else .85 + .2 * h01(ax + i, az, 725))
					w.counts.hens += 1
			elif draw < .235:
				_animal(w, "dog", group, "ll_dog", at, to_rail.rotated(Vector3.UP, (h01(ax, az, 726) - .5) * 1.5), ALERT, NIGHT + RAIN, 0.0, .9 + .2 * h01(ax, az, 727))
				w.counts.dogs += 1
			else:
				var goat := h01(ax, az, 728) < .5
				_animal(w, "goats" if goat else "cattle", group, "ll_goat" if goat else "ll_cow", at, facing, GRAZE, RAIN, 0.0, .9 + .15 * h01(ax, az, 729))
				if goat: w.counts.goats += 1
				else: w.counts.cattle += 1
			_reserve(w, spot, 1.4)
			continue
		if draw < .045:
			_person(w, "sweeping", group, _pick(WOMEN, h01(ax, az, 704)), at, Vector3(dir.x, 0, dir.y).rotated(Vector3.UP, h01(ax, az, 705) * TAU), SWEEP, 0.0, ["broom"])
		elif draw < .085:
			var n := 1 + int(2.5 * h01(ax, az, 706))
			for i in n:
				var q := spot + Vector2.from_angle(h01(ax + i, az, 707) * TAU) * (1.2 * i)
				var qy := _land(c, q, .5)
				if not is_finite(qy) or c.geo.nearest_rail(q.x + o.x, q.y + o.y).distance < 15.5: continue
				# One of them runs up and down a few metres of the yard, if there is the room.
				var heading := Vector3(dir.x, 0, dir.y).rotated(Vector3.UP, h01(ax + i, az, 708) * TAU)
				var run := 0.0
				if i == 0 and h01(ax, az, 714) < .6:
					run = 12.0
					for end in [-6.0, -3.0, 3.0, 6.0]:
						var e: Vector2 = q + Vector2(heading.x, heading.z) * float(end)
						if not is_finite(_land(c, e, .5)) or c.geo.nearest_rail(e.x + o.x, e.y + o.y).distance < 15.5: run = 0.0
				_person(w, "playing", group if run == 0.0 else _group(w), _pick(CHILDREN, h01(ax + i, az, 715)), Vector3(q.x + o.x, qy, q.y + o.y), heading, PLAY if run > 0.0 or h01(ax + i, az, 709) < .6 else WAVE, 0.0, [], run, .56 + .2 * h01(ax + i, az, 710))
				_reserve(w, q, .5)
				w.counts.yard += 1
			continue
		elif draw < .115:
			# A bench in the yard, one or two people sitting out on it.
			var facing := to_rail.rotated(Vector3.UP, (h01(ax, az, 730) - .5) * 1.4)
			var along := facing.rotated(Vector3.UP, PI * .5)
			var fits := true
			for end in [-.8, .8]:
				if not is_finite(_land(c, spot + Vector2(along.x, along.z) * end, .3)): fits = false
			if not fits: continue
			_thing(w, group, "ll_bench", at, atan2(-facing.x, -facing.z))
			var n := 1 + int(1.7 * h01(ax, az, 731))
			for i in n:
				var seat := at + along * ((i - (n - 1) * .5) * .62 + (h01(ax + i, az, 732) - .5) * .12)
				_person(w, "sitting", group, "seated:" + _pick(SEATED, h01(ax + i, az, 733)), seat, facing.rotated(Vector3.UP, (h01(ax + i, az, 734) - .5) * .5), WAVE if h01(ax + i, az, 735) < .3 else STAND, NIGHT if h01(ax, az, 736) < .4 else 0.0)
				w.counts.yard += 1
			_reserve(w, spot, 1.1)
			continue
		else:
			var rain := h01(ax, az, 713) < .25
			_person(w, "watching", group, _pick(ANYONE, h01(ax, az, 711)), at, to_rail, WAVE if h01(ax, az, 712) < .35 else STAND, RAIN if rain else 0.0, ["umbrella"] if rain else [])
		_reserve(w, spot, .6)
		w.counts.yard += 1

## At the water's edge within sight of the line: a woman beating clothes at the bank, an
## angler with a bamboo rod, a child watching the water. A draw for every 14 m of bank.
static func _banks(w: Dictionary) -> void:
	var c = w.c
	var o := Vector2(c.origin.x, c.origin.z)
	var groups := 0
	for water in c.water_levels:
		var geometry: Dictionary = water.geometry
		if not geometry.has("coordinates"): continue
		var polygons: Array = geometry.coordinates if geometry.get("type", "") == "MultiPolygon" else [geometry.coordinates]
		for polygon in polygons:
			if polygon.is_empty(): continue
			var ring: Array = polygon[0]
			for i in range(1, ring.size()):
				var a := Vector2(ring[i - 1][0], ring[i - 1][1]); var b := Vector2(ring[i][0], ring[i][1])
				var length := a.distance_to(b)
				if length < 2.0: continue
				var normal := (b - a).orthogonal().normalized()
				for j in int(length / 14.0) + 1:
					if groups >= 4: return
					var p := a.lerp(b, (j + .5) / (int(length / 14.0) + 1))
					var ax := roundi(p.x + o.x); var az := roundi(p.y + o.y)
					var draw := h01(ax, az, 901)
					if draw > .07 or not _inside(p, 6.0): continue
					var rail: Dictionary = c.geo.nearest_rail(p.x + o.x, p.y + o.y)
					if rail.distance < 14 or rail.distance > 150: continue
					var land := Vector2.ZERO
					for way in [1.0, -1.0]:
						if not c._inside(p + normal * way * 1.2, geometry) and c._inside(p - normal * way * 1.0, geometry): land = normal * way
					if land == Vector2.ZERO: continue
					var spot := p + land * .9
					var y := _land(c, spot, .4)
					if not is_finite(y) or y > float(water.height) + 1.3: continue
					var at := Vector3(spot.x + o.x, y, spot.y + o.y)
					var to_water := Vector3(-land.x, 0, -land.y)
					if draw < .034:
						_person(w, "washing", _group(w), _pick(WOMEN, h01(ax, az, 902)), at, to_water.rotated(Vector3.UP, (h01(ax, az, 903) - .5) * .6), WASH, ALOOF)
					elif draw < .058:
						_person(w, "angling", _group(w), _pick(["man_mundu", "elder_mundu", "man_mundu", "man_trousers"], h01(ax, az, 904)), at, to_water.rotated(Vector3.UP, (h01(ax, az, 905) - .5) * .5), CAST, ALOOF, ["rod"])
					elif draw < .064 and c._inside(p - land * 2.6, geometry):
						# Bathing: one to three, mostly children, waist-deep a little way out, splashing.
						var group := _group(w)
						for k in 1 + int(2.6 * h01(ax, az, 907)):
							var out := p - land * (1.5 + .5 * h01(ax + k, az, 908)) + land.orthogonal() * ((k - 1) * .9)
							if not c._inside(out, geometry): continue
							var child := h01(ax + k, az, 909) < .7
							var size := (.68 + .2 * h01(ax + k, az, 910)) if child else 1.0
							_person(w, "bathing", group, _pick(["man_mundu", "man_trousers", "man_mundu"], h01(ax + k, az, 912)) if child else "man_mundu", Vector3(out.x + o.x, float(water.height) - .78 * size, out.y + o.y),
								to_water.rotated(Vector3.UP, h01(ax + k, az, 911) * TAU), PLAY if child else WASH, 0.0, [], 0.0, size)
					else:
						_person(w, "watching", _group(w), _pick(CHILDREN, h01(ax, az, 913)), at, to_water, STAND, 0.0, [], 0.0, .6 + .2 * h01(ax, az, 906))
					_reserve(w, spot, .8)
					w.counts.water += 1
					groups += 1

# --- nodes --------------------------------------------------------------------------------

## The tile's people as MultiMesh nodes: one per group, figure and level of detail (and
## prop), each at its group's middle so the engine's visibility ranges choose the level.
static func _build_nodes(c, placed: Array) -> int:
	var groups := {}
	var herds := {}
	for item in placed:
		if item.has("animal"):
			if not _models.has(item.animal): continue
			var key := [item.group, item.animal]
			if not herds.has(key): herds[key] = []
			herds[key].append(item)
			continue
		if not _figures.has(item.figure): continue
		if not groups.has(item.group): groups[item.group] = []
		groups[item.group].append(item)
	var nodes := 0
	for id in groups:
		var members: Array = groups[id]
		var middle := Vector3.ZERO
		var reach := 0.0; var far := FAR
		for item in members: middle += item.at
		middle /= members.size()
		for item in members:
			reach = maxf(reach, middle.distance_to(item.at) + item.path * .5)
			far = maxf(far, item.far)
		var box := AABB(Vector3(-reach - 2.2, -1.0, -reach - 2.2), Vector3(reach * 2 + 4.4, 4.2, reach * 2 + 4.4))
		var by_figure := {}
		var by_prop := {}
		for item in members:
			if not by_figure.has(item.figure): by_figure[item.figure] = []
			by_figure[item.figure].append(item)
			if _figures[item.figure].has("parts"): item.custom.b = _with_props(roundi(item.custom.b), item.props)
			for prop: String in item.props:
				var key := [item.figure, prop]
				if not by_prop.has(key): by_prop[key] = []
				by_prop[key].append(item)
		# The eye rides the railway: a group no train comes near needs no nearer level than the
		# one it is seen at from the closest track (fewer nodes in every tile; a free camera
		# that walks up to them sees the coarser figure).
		var first := 0
		var geo = c.get("geo")
		if geo != null:
			var off_line: float = float(geo.nearest_rail(middle.x, middle.z).distance) - reach
			first = 0 if off_line < NEAR + 3.0 else (1 if off_line < MID + 6.0 else 2)
		for figure: String in by_figure:
			var entry: Dictionary = _figures[figure]
			# (A new person is two pieces, outfit and head, with the same instances.)
			for turn in range(first, 3) if not entry.has("parts") else range(first, 6).filter(func(l): return l % 3 >= first):
				var level: int = turn % 3; var part: Dictionary = entry if not entry.has("parts") else entry.parts[turn / 3]
				var node := _batch(part.meshes[level], part.material, part.pose, by_figure[figure], middle, box)
				node.name = "LineLife_%d_%s_%d%s" % [id, figure.replace(":", "_"), level, "" if turn < 3 else "_fit"]
				node.visibility_range_begin = 0.0 if level == first else [0.0, NEAR, MID][level]
				node.visibility_range_end = [NEAR, MID, far][level]
				# (No margins between the levels: with the fade off a margin is a hysteresis band, and a
				# group first seen from inside the band would be drawn at neither level.)
				if level == 2: node.visibility_range_end_margin = FADE
				if level == 2: node.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
				# People near enough to matter cast a shadow; the far mesh never does.
				node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if level == 2 else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
				node.position = middle - c.origin
				c.root.add_child(node)
				nodes += 1
		for key: Array in by_prop:
			var entry: Dictionary = _figures[key[0]]
			if not entry.props.has(key[1]): continue
			var node := _batch(entry.props[key[1]], entry.prop_material, entry.pose, by_prop[key], middle, box)
			node.name = "LineLife_%d_%s_%s" % [id, key[0], key[1]]
			node.visibility_range_end = far if key[1] == "lamp" else minf(PROP_FAR, far) # (a lamp is seen as far as its bearer)
			node.visibility_range_end_margin = 20.0
			node.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.position = middle - c.origin
			c.root.add_child(node)
			nodes += 1
	# Animals and loose things: one mesh each, one batch per group and kind.
	for key: Array in herds:
		var members: Array = herds[key]
		var entry: Dictionary = _models[key[1]]
		var middle := Vector3.ZERO
		var reach := 0.0
		for item in members: middle += item.at
		middle /= members.size()
		for item in members: reach = maxf(reach, middle.distance_to(item.at) + item.path * .5)
		var box := AABB(Vector3(-reach - 2.5, -1.0, -reach - 2.5), Vector3(reach * 2 + 5.0, 3.6, reach * 2 + 5.0))
		var node := _batch(entry.mesh, entry.material, entry.pose, members, middle, box)
		node.name = "LineLife_%d_%s" % [key[0], key[1]]
		node.visibility_range_end = entry.far
		node.visibility_range_end_margin = FADE
		node.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if entry.shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.position = middle - c.origin
		c.root.add_child(node)
		nodes += 1
	return nodes

## One of them by themselves, for others who put people beside the line (work_sites.gd): a node whose -Z they face; null when there are none.
static func somebody(figure: String, pose: int, flags: float, props: Array, person_seed: float, far: float) -> Node3D:
	if off or not _prepared or not _figures.has(figure) or not _figures[figure].has("parts"): return null
	var entry: Dictionary = _figures[figure]; var root := Node3D.new(); var box := AABB(Vector3(-1.2, -.5, -1.2), Vector3(2.4, 3.2, 2.4))
	var alone := [{at = Vector3.ZERO, yaw = 0.0, scale = 1.0, custom = Color(person_seed, 0, _with_props(pose, props), 1.0 + flags)}]
	for part: Dictionary in entry.parts:
		for level in 3:
			var node := _batch(part.meshes[level], part.material, part.pose, alone, Vector3.ZERO, box)
			node.visibility_range_begin = [0.0, NEAR, MID][level]; node.visibility_range_end = [NEAR, MID, far][level]
			if level == 2: node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(node)
	for prop: String in props:
		var node := _batch(entry.props[prop], entry.prop_material, entry.pose, alone, Vector3.ZERO, box)
		node.visibility_range_end = minf(far, 400.0); node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(node)
	return root

## The pose as the new people's shader has it: whoever stands or walks with something in the hand (HOLD, CARRY in line_people.gdshaderinc).
static func _with_props(pose: int, props: Array) -> float:
	if pose == STAND and ("stick" in props or "bar" in props): return 10.0
	if pose == STAND and ("hammer" in props or "lamp" in props): return 11.0
	return float(pose)

static func _batch(mesh: Mesh, material: Material, pose: Transform3D, members: Array, middle: Vector3, box: AABB) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = members.size()
	for i in members.size():
		var item: Dictionary = members[i]
		var at := Transform3D(Basis(Vector3.UP, item.yaw).scaled_local(Vector3.ONE * item.scale), item.at - middle)
		mm.set_instance_transform(i, at * pose)
		mm.set_instance_custom_data(i, item.custom)
	mm.custom_aabb = box
	preload("res://game/draw_pace.gd").mesh(mm.mesh)
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	node.material_override = material
	node.set_meta("scenery_kind", "line_life")
	return node
