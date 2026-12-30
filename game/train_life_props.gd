extends RefCounted
## What goes with the people on a train (docs/train-life.md, game/train_life.gd): the guard's
## and the assistant's green flag by day and green hand lamp at night, the lit saloon seen
## through the windows at night, the exhaust of a diesel. Original geometry and materials
## made here in code; everything that moves is moved by its shader or by the GPU's particles.
const Figures := preload("res://game/passenger_figures.gd")

## The guard shows his flag while the train starts away and draws in (under FLAG_SPEED m/s).
const FLAG_SPEED := 16.0
## How far the flags and the guard are drawn (game/train_life.gd takes its DOOR_RANGE from
## here: this file cannot preload that one, which preloads this).
const REACH := 200.0
const FLAG_SHADER := "
shader_type spatial;
render_mode cull_disabled;
// A flag on a short stick, held up and waved from the wrist: the whole thing swings about
// its origin (the hand), and the cloth ripples along its length.
uniform vec3 cloth : source_color = vec3(0.05, 0.42, 0.14);
uniform vec3 stick : source_color = vec3(0.45, 0.33, 0.2);
instance uniform float wave = 1.0;
varying float is_cloth;
void vertex() {
	is_cloth = COLOR.r;
	float t = TIME * 5.2;
	vec3 v = VERTEX;
	// The cloth: a ripple that grows away from the stick.
	v.z += is_cloth * COLOR.g * 0.05 * sin(t * 1.9 - COLOR.g * 7.0) * wave;
	// The wave of the arm: side to side about the hand.
	float a = 0.42 * sin(t) * wave;
	v = vec3(v.x * cos(a) - v.y * sin(a), v.x * sin(a) + v.y * cos(a), v.z);
	VERTEX = v;
}
void fragment() {
	ALBEDO = mix(stick, cloth, is_cloth);
	ROUGHNESS = 0.85;
	SPECULAR = 0.2;
}
"
const LAMP_SHADER := "
shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never;
// The glow of a guard's green hand lamp: a soft disc that always faces the camera and is
// swung slowly side to side, as the all-right signal is given at night.
uniform float energy = 1.0;
void vertex() {
	float a = 0.5 * sin(TIME * 3.1);
	vec3 centre = vec3(sin(a) * 0.35, cos(a) * 0.35 - 0.35, 0.0);
	vec4 view_centre = MODELVIEW_MATRIX * vec4(centre, 1.0);
	POSITION = PROJECTION_MATRIX * (view_centre + vec4(VERTEX.xy, 0.0, 0.0));
}
void fragment() {
	float r = length(UV - vec2(0.5)) * 2.0;
	float core = smoothstep(0.22, 0.0, r);
	float halo = pow(max(1.0 - r, 0.0), 2.4);
	ALBEDO = (vec3(0.25, 1.0, 0.45) * halo * 0.9 + vec3(0.85, 1.0, 0.9) * core * 2.0) * energy;
}
"
static var _flag: ArrayMesh
static var _flag_material: ShaderMaterial
static var _lamp: QuadMesh
static var _lamp_material: ShaderMaterial

## The flag: a 0.55 m stick up from the hand, a 0.42 x 0.32 m cloth at its top. Vertex colour
## red marks the cloth, green how far a cloth vertex is from the stick (0..1).
static func flag_mesh() -> ArrayMesh:
	if _flag != null: return _flag
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# The stick: a thin four-sided rod.
	var r := .009
	var top := .58
	var ring := [Vector3(-r, 0, -r), Vector3(r, 0, -r), Vector3(r, 0, r), Vector3(-r, 0, r)]
	st.set_color(Color(0, 0, 0))
	for n in 4:
		var a: Vector3 = ring[n]
		var b: Vector3 = ring[(n + 1) % 4]
		var normal := (a + b).normalized()
		for v: Vector3 in [a + Vector3(0, -.1, 0), b + Vector3(0, -.1, 0), b + Vector3(0, top, 0), a + Vector3(0, -.1, 0), b + Vector3(0, top, 0), a + Vector3(0, top, 0)]:
			st.set_normal(normal)
			st.add_vertex(v)
	# The cloth, in the stick's plane, six columns so it can ripple.
	var cols := 6
	var w := .42
	var h := .32
	for c in cols:
		var u0 := float(c) / cols
		var u1 := float(c + 1) / cols
		var quad := [[u0, 0.0], [u1, 0.0], [u1, 1.0], [u0, 0.0], [u1, 1.0], [u0, 1.0]]
		for q: Array in quad:
			st.set_color(Color(1, q[0], 0))
			st.set_normal(Vector3(0, 0, 1))
			st.add_vertex(Vector3(r + float(q[0]) * w, top - h + float(q[1]) * h, 0))
	_flag = st.commit()
	_flag_material = ShaderMaterial.new()
	var shader := Shader.new()
	shader.code = FLAG_SHADER
	_flag_material.shader = shader
	_flag.surface_set_material(0, _flag_material)
	return _flag

static func lamp_mesh() -> QuadMesh:
	if _lamp != null: return _lamp
	_lamp = QuadMesh.new()
	_lamp.size = Vector2(.5, .5)
	_lamp_material = ShaderMaterial.new()
	var shader := Shader.new()
	shader.code = LAMP_SHADER
	_lamp_material.shader = shader
	_lamp.material = _lamp_material
	return _lamp

## Makes the shared meshes and shaders ahead of the first train that needs them.
static func warm() -> void:
	flag_mesh()
	lamp_mesh()
	# (Materials and primitive meshes are finished the first time something uses them, which
	# took 6 to 8 ms each: used here once, on nodes that are thrown away.)
	for kind: String in SMOKES:
		if _smoke_parts.has(kind): continue
		_smoke_parts[kind] = _smoke(kind)
		var scratch := GPUParticles3D.new()
		scratch.process_material = _smoke_parts[kind][0]
		scratch.draw_pass_1 = _smoke_parts[kind][1]
		scratch.free()
	var once := MeshInstance3D.new()
	for mesh: Mesh in [_flag, _lamp]:
		once.mesh = mesh
	for kind: String in ["open", "ac"]:
		for bay: float in [1.9, 1.0]:
			once.mesh = _saloon_mesh(-1.0, 1.0, 1.3, 1.3, 1.38, bay, kind)
			once.mesh = _partition_mesh(-1.0, 1.0, 1.3, 1.3, 1.38, bay, kind)
	once.free()

## The guard standing at his door (`who`: {pose, seed, kind} from plan_car), with his flag
## and lamp in the hand; returns what update_guard needs. His figure is put in `jobs` (the
## manager's queue of batches) and arrives in `sets` a frame or two later.
static func guard(parent: Node3D, who: Dictionary, jobs: Array) -> Dictionary:
	var kind_name: String = Figures.kind(who.kind, false)
	var sets := []; var hold := {}; var person_seed := float(who.seed)
	var uniform: Dictionary = Figures.People.crew("guard", int(person_seed * 9973.0), false)
	if uniform.is_empty():
		jobs.append([parent, kind_name, [{pose = who.pose, seed = who.seed, rank = 0.0, holds = 0}], REACH, true, sets, 3])
		hold = Figures.hold_point(kind_name, person_seed)
	else:
		person_seed = uniform.seed
		for name: String in uniform.pieces: jobs.append([parent, name, [{pose = who.pose, seed = person_seed, rank = 0.0, holds = 0}], REACH, true, sets, 3])
		hold = Figures.People.Motion.hold_point(Figures.People.info(uniform.pieces[0]), false, person_seed)
	var hand: Transform3D = (who.pose as Transform3D) * Transform3D(Basis.IDENTITY, hold.hand)
	var flag := MeshInstance3D.new()
	flag.name = "GuardFlag"
	flag.mesh = flag_mesh()
	flag.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flag.visibility_range_end = REACH
	# Held out of the door and forward a little, the cloth away from the body.
	flag.transform = hand * Transform3D(Basis(Vector3(1, 0, 0), -.5), Vector3(0, .02, -.05))
	flag.visible = false
	parent.add_child(flag)
	var lamp := MeshInstance3D.new()
	lamp.name = "GuardLamp"
	lamp.mesh = lamp_mesh()
	lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lamp.visibility_range_end = 400.0
	lamp.transform = hand * Transform3D(Basis.IDENTITY, Vector3(0, .05, -.25))
	lamp.visible = false
	lamp.extra_cull_margin = 1.0
	parent.add_child(lamp)
	return {sets = sets, applied = 0, seed = person_seed, flag = flag, lamp = lamp, showing = 0}

## 0 nothing in the hand, 1 the flag, 2 the lamp. `through`: the train is running through a
## station, where the guard and the station staff exchange all-right signals at any speed.
## `starting`: it stands at a platform with its doors shut, and he gives the right away.
static func guard_shows(speed: float, night: float, through: bool = false, starting: bool = false) -> int:
	if not starting and (speed < .15 or (speed > FLAG_SPEED and not through)): return 0
	return 2 if night > .5 else 1

## The assistant loco pilot's flag out of the cab's side window as the train runs through a
## station (a green lamp at night): at `at` (carriage space, outside the body side `side`),
## the train going towards carriage z `facing`.
static func cab_flag(parent: Node3D, at: Vector3, side: float, facing: float) -> Dictionary:
	var flag := MeshInstance3D.new()
	flag.name = "CabFlag"
	flag.mesh = flag_mesh()
	flag.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flag.visibility_range_end = REACH
	# The stick out and up from the window, the cloth streaming back along the train.
	var stick := Vector3(side * .8, .6, 0).normalized()
	var cloth := Vector3(0, 0, -facing)
	flag.transform = Transform3D(Basis(cloth, stick, cloth.cross(stick)), at)
	flag.set_instance_shader_parameter("wave", .3)
	flag.visible = false
	parent.add_child(flag)
	var lamp := MeshInstance3D.new()
	lamp.name = "CabLamp"
	lamp.mesh = lamp_mesh()
	lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lamp.visibility_range_end = 400.0
	lamp.position = at + Vector3(side * .25, .1, 0)
	lamp.extra_cull_margin = 1.0
	lamp.visible = false
	parent.add_child(lamp)
	return {flag = flag, lamp = lamp, showing = 0}

static func update_cab_flag(f: Dictionary, shows: int) -> void:
	if shows == f.showing: return
	f.showing = shows
	(f.flag as MeshInstance3D).visible = shows == 1
	(f.lamp as MeshInstance3D).visible = shows == 2

static func update_guard(g: Dictionary, speed: float, night: float, through: bool = false, starting: bool = false) -> void:
	var shows := guard_shows(speed, night, through, starting)
	if shows == g.showing and g.applied == (g.sets as Array).size(): return
	g.showing = shows
	g.applied = (g.sets as Array).size()
	(g.flag as MeshInstance3D).visible = shows == 1
	(g.lamp as MeshInstance3D).visible = shows == 2
	# The arm comes up with it: his one instance's custom data, sent as the whole (16 float)
	# buffer. (Setting one instance of a MultiMesh that was filled as a buffer makes the
	# renderer read the buffer back first: 5 to 50 ms of waiting.)
	var data := Figures.custom(g.seed, 0.0, 0.0, 0.0, 1.0, false, 7 if shows != 0 else 0)
	for set_: Dictionary in g.sets:
		for mm: MultiMesh in set_.mms:
			var buffer: PackedFloat32Array = set_.buffer
			buffer[12] = data.r; buffer[13] = data.g; buffer[14] = data.b; buffer[15] = data.a
			set_.buffer = buffer      # (kept for a level of detail made later)
			mm.buffer = buffer


## ---- the lit saloon at night ----------------------------------------------------------------
## A coach far from the camera has no interior drawn and no lamps lit, so by night its open
## windows were black holes in a dark side (only glazing glows, game/fleet_surface.gd). This
## is the lit wall seen across the saloon: one panel just inside each body side, facing in,
## so through the near windows the far one shows, and everything between (the people at the
## windows and in the doorways) stands against it as it does against a real lit coach.
## Brightness follows the global train_night_glow; nothing is drawn by day.
const SALOON_SHADER := "
shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled;
global uniform float train_night_glow;
uniform vec3 lamp : source_color = vec3(1.0, 0.93, 0.78);
uniform float bay = 1.9;       // metres between partitions
uniform float level = 1.0;
instance uniform float asleep = 0.0;      // the lights out for the night: a dim blue night lamp
varying vec2 at;
varying float across_wall;
void vertex() {
	at = UV;      // x: metres along the coach, y: 0 at the floor .. 1 at the roof line
	across_wall = COLOR.r;      // 1 on a partition across the coach, 0 on the far body side
}
void fragment() {
	float night = clamp(train_night_glow / 1.8, 0.0, 1.0);
	if (night < 0.04) { discard; }
	// The lamps are on from dusk: a third of their night look in the last daylight, all of it in the dark.
	night = 0.35 + 0.65 * smoothstep(0.2, 0.6, night);
	// Partitions between bays, the far windows (night outside them), the berths' edges.
	float across = abs(fract(at.x / bay) - 0.5) * bay;
	float post = smoothstep(0.07, 0.03, across);
	float pane = step(abs(fract(at.x / (bay * 0.5) + 0.5) - 0.5) * bay * 0.5, 0.27) * step(0.42, at.y) * step(at.y, 0.74);
	float berth = smoothstep(0.03, 0.0, abs(at.y - 0.36)) * 0.35 + smoothstep(0.03, 0.0, abs(at.y - 0.86)) * 0.5;
	// Brighter under the tubes at the top, a little uneven from bay to bay.
	float bay_id = floor(at.x / bay);
	float uneven = 0.82 + 0.18 * fract(sin(bay_id * 12.9898) * 43758.5453);
	float fall = mix(0.55, 1.0, smoothstep(0.1, 0.95, at.y));
	// (A partition is a plain lit wall: no posts, panes or berth edges on it.)
	float side_wall = 1.0 - across_wall;
	post *= side_wall;
	pane *= side_wall;
	vec3 c = lamp * fall * uneven * (1.0 - 0.55 * post) * (1.0 - berth * side_wall) * mix(1.0, 0.8, across_wall);
	c = mix(c, vec3(0.02, 0.03, 0.05), pane * 0.92);
	// Lights out: a few bays keep a reading lamp, the rest are left to the night lamp.
	float reading = step(0.86, fract(sin(bay_id * 78.233 + 3.1) * 43758.5453));
	vec3 dark = vec3(0.10, 0.14, 0.26) * fall * (1.0 - 0.5 * post) * (1.0 - pane * 0.9) + c * 0.45 * reading;
	ALBEDO = mix(c, dark, asleep) * level * night;
}
"
static var _saloon_shader: Shader
static var _saloon_materials := {}

## The two panels for a coach whose seats run from z0 to z1, floor at floor_y, half as wide
## inside as `half`. `kind`: "ac" a cooler, dimmer light behind tinted glass.
static var _saloon_meshes := {}     # model -> [the body sides' panels, the partitions]
## It runs the length of the seats and on past the outside doors (`door_zs`), so an open
## doorway is lit at night and whoever stands in it shows against the light.
## Its one child, "Partitions", is lit walls across the coach a bay apart: looking along a
## train (from a platform, from a camera behind it) the windows are seen at a glancing angle
## and the far side is out of sight; the partitions are what is lit behind them then. They
## are shown only while the coach's own interior is not drawn (they would cut through it).
static func saloon_glow(parent: Node3D, model: String, seats: Array, floor_y: float, kind: String, door_zs: Array = [], half_length: float = 11.0) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = "SaloonGlow"
	if not _saloon_meshes.has(model):
		var z0 := INF; var z1 := -INF
		var lowest := floor_y
		for s: Dictionary in seats:
			z0 = minf(z0, s.position[2]); z1 = maxf(z1, s.position[2])
			lowest = minf(lowest, float(s.position[1]))     # (a double decker's lower saloon)
		z0 -= .7; z1 += .7
		var seats_from := z0
		var seats_to := z1
		for z: float in door_zs:
			z0 = minf(z0, z - .9); z1 = maxf(z1, z + .9)
		z0 = maxf(z0, -half_length + .45); z1 = minf(z1, half_length - .45)
		var suffix := model.get_slice("_", model.get_slice_count("_") - 1)
		var bay := 1.9 if suffix in ["sl", "3a", "2a", "1a"] else 1.0
		_saloon_meshes[model] = [_saloon_mesh(z0, z1, floor_y, lowest, 1.38, bay, kind), _partition_mesh(seats_from, seats_to, floor_y, lowest, 1.38, bay, kind)]
	node.mesh = _saloon_meshes[model][0]
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visible = false
	var cross := MeshInstance3D.new()
	cross.name = "Partitions"
	cross.mesh = _saloon_meshes[model][1]
	cross.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cross.visible = false
	node.add_child(cross)
	parent.add_child(node)
	return node

static func _saloon_material(bay: float, kind: String) -> ShaderMaterial:
	if _saloon_shader == null:
		_saloon_shader = Shader.new()
		_saloon_shader.code = SALOON_SHADER
	var key := "%s:%.2f" % [kind, bay]
	if not _saloon_materials.has(key):
		var material := ShaderMaterial.new()
		material.shader = _saloon_shader
		material.set_shader_parameter("bay", bay)
		material.set_shader_parameter("lamp", Color(.86, .93, 1.0) if kind == "ac" else Color(1.0, .93, .78))
		material.set_shader_parameter("level", .75 if kind == "ac" else 1.0)
		_saloon_materials[key] = material
	return _saloon_materials[key]

static func _saloon_mesh(z0: float, z1: float, floor_y: float, lowest: float, half: float, bay: float, kind: String) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var low := minf(floor_y, lowest) + .25
	var high := floor_y + 2.15
	st.set_color(Color(0, 0, 0))
	for side: float in [-1.0, 1.0]:
		var x := side * half
		# Facing in (towards x = 0): counter-clockwise seen from the middle of the coach.
		var corners := [Vector3(x, low, z0), Vector3(x, low, z1), Vector3(x, high, z1), Vector3(x, high, z0)]
		var uvs := [Vector2(0, 0), Vector2(z1 - z0, 0), Vector2(z1 - z0, 1), Vector2(0, 1)]
		var order := [0, 2, 1, 0, 3, 2] if side > 0 else [0, 1, 2, 0, 2, 3]
		for n: int in order:
			st.set_normal(Vector3(-side, 0, 0))
			st.set_uv(uvs[n])
			st.add_vertex(corners[n])
	var mesh := st.commit()
	mesh.surface_set_material(0, _saloon_material(bay, kind))
	return mesh

## Lit walls across the coach, a bay apart, each seen from both ends (vertex colour red marks
## them for the shader; UV.x puts each in the middle of its own bay, for its own brightness).
static func _partition_mesh(z0: float, z1: float, floor_y: float, lowest: float, half: float, bay: float, kind: String) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var low := minf(floor_y, lowest) + .25
	var high := floor_y + 2.15
	st.set_color(Color(1, 0, 0))
	var count := int(floor((z1 - z0) / bay)) + 1
	for k in count:
		var z := z0 + k * bay
		var corners := [Vector3(-half, low, z), Vector3(half, low, z), Vector3(half, high, z), Vector3(-half, high, z)]
		var u := (k + .5) * bay
		var uvs := [Vector2(u, 0), Vector2(u, 0), Vector2(u, 1), Vector2(u, 1)]
		for order: Array in [[0, 1, 2, 0, 2, 3], [0, 2, 1, 0, 3, 2]]:
			for n: int in order:
				st.set_normal(Vector3(0, 0, 1))
				st.set_uv(uvs[n])
				st.add_vertex(corners[n])
	var mesh := st.commit()
	mesh.surface_set_material(0, _saloon_material(bay, kind))
	return mesh

## ---- diesel exhaust -----------------------------------------------------------------------
## Diesel locomotives, DEMU power cars and the generator vans of LHB rakes had no exhaust:
## an ALCo notching up without smoke is not an ALCo. One GPU particle emitter on the stack
## (its place read off each model's roof), in world space so the smoke is left behind over
## the train; the manager only sets how hard it smokes (amount_ratio) with the throttle.
## [stack in carriage metres, kind]
const EXHAUSTS := {
	"ir_wdm3a": [Vector3(0, 4.22, .27), "alco"], "ir_wdm3d": [Vector3(0, 4.32, .3), "alco"],
	"ir_wdp4": [Vector3(0, 4.42, .9), "emd"], "ir_wdp4b": [Vector3(0, 4.42, .9), "emd"], "ir_wdp4d": [Vector3(0, 4.42, -.36), "emd"],
	"ir_eog": [Vector3(.45, 4.2, -6.4), "genset"], "ir_demu_dpc": [Vector3(.5, 4.05, -6.7), "unit"]}
## [particles, lifetime s, speed up m/s (min, max), grey, opacity, size at the end m]
const SMOKES := {
	"alco": [36, 3.0, 4.0, 6.5, .07, .6, 3.4], "emd": [28, 2.4, 5.0, 7.5, .14, .32, 2.6],
	"unit": [20, 2.0, 3.5, 5.0, .12, .34, 2.0], "genset": [22, 2.0, 2.2, 3.4, .12, .42, 1.8]}
const SMOKE_RANGE := 320.0
static var _smoke_parts := {}

static func exhaust(parent: Node3D, model: String) -> GPUParticles3D:
	if not EXHAUSTS.has(model): return null
	var kind: String = EXHAUSTS[model][1]
	if not _smoke_parts.has(kind): _smoke_parts[kind] = _smoke(kind)
	var parts: Array = _smoke_parts[kind]
	var spec: Array = SMOKES[kind]
	var node := GPUParticles3D.new()
	node.name = "Exhaust"
	node.position = EXHAUSTS[model][0]
	node.amount = int(spec[0])
	node.lifetime = float(spec[1])
	node.local_coords = false
	node.process_material = parts[0]
	node.draw_pass_1 = parts[1]
	node.fixed_fps = 30
	node.randomness = .4
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The smoke trails a train's length behind at speed.
	node.visibility_aabb = AABB(Vector3(-10, -2, -110), Vector3(20, 30, 220))
	node.visibility_range_end = SMOKE_RANGE
	node.amount_ratio = .3
	parent.add_child(node)
	return node

static func _smoke(kind: String) -> Array:
	var spec: Array = SMOKES[kind]
	var grey: float = spec[4]
	var process := ParticleProcessMaterial.new()
	process.direction = Vector3(0, 1, 0)
	process.spread = 9.0
	process.initial_velocity_min = spec[2]
	process.initial_velocity_max = spec[3]
	process.gravity = Vector3(0, .45, 0)     # hot: it keeps rising a little
	process.damping_min = 1.6
	process.damping_max = 2.6
	process.angle_min = -180.0
	process.angle_max = 180.0
	process.scale_min = .8
	process.scale_max = 1.25
	var grow := Curve.new()
	grow.add_point(Vector2(0, .14))
	grow.add_point(Vector2(.35, .55))
	grow.add_point(Vector2(1, 1))
	var grow_texture := CurveTexture.new()
	grow_texture.curve = grow
	process.scale_curve = grow_texture
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, .06, .45, 1.0])
	fade.colors = PackedColorArray([Color(grey, grey, grey, 0.0), Color(grey, grey, grey, float(spec[5])), Color(grey * 1.6, grey * 1.6, grey * 1.65, float(spec[5]) * .5), Color(grey * 2.2, grey * 2.2, grey * 2.3, 0.0)])
	var fade_texture := GradientTexture1D.new()
	fade_texture.gradient = fade
	process.color_ramp = fade_texture
	# A soft round puff.
	var puff := Gradient.new()
	puff.offsets = PackedFloat32Array([0.0, .55, 1.0])
	puff.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, .55), Color(1, 1, 1, 0)])
	var puff_texture := GradientTexture2D.new()
	puff_texture.gradient = puff
	puff_texture.fill = GradientTexture2D.FILL_RADIAL
	puff_texture.fill_from = Vector2(.5, .5)
	puff_texture.fill_to = Vector2(1.0, .5)
	puff_texture.width = 64
	puff_texture.height = 64
	var material := StandardMaterial3D.new()
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	material.billboard_keep_scale = true
	material.vertex_color_use_as_albedo = true
	material.albedo_texture = puff_texture
	material.roughness = 1.0
	material.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	material.disable_receive_shadows = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	var quad := QuadMesh.new()
	quad.size = Vector2(float(spec[6]), float(spec[6]))
	quad.material = material
	return [process, quad]

## How hard it smokes, 0..1: hard under power, a wisp when coasting or standing.
static func smoke_level(kind: String, power: float, speed: float) -> float:
	if kind == "genset": return .8
	if power > .05: return clampf(.55 + .6 * power, 0.0, 1.0)
	return .22 if speed < .5 else .3
