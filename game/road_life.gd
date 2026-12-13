extends RefCounted
## Road life (docs/road-life.md, 13 December 2026): what makes the roads seen from the train
## look in use, on top of the road traffic (docs/road-traffic.md). Everything here is moved
## by the traffic's own worker step (game/road_traffic_sim.gd) and drawn from its buffers
## (game/geographic_road_traffic.gd): no nodes, no scripts per vehicle or person.
##   - the queue that stands at a closed level crossing when the train's camera arrives
##     (as long as the gate would have been closed), two-wheelers squeezed to the front
##     and across the road, people on foot at the gate, cyclists;
##   - the gateman by the gate showing a green flag (a green lamp at night) to the train;
##   - people walking the road's verge, schoolchildren in groups at the hour, cyclists;
##   - buses calling at stops where people wait, autos at a stand, a parked lorry.
## TRAIN_GAME_NO_ROAD_LIFE=1 (read once, here) turns all of it off: the traffic is then
## exactly the traffic of 6 December 2026.
const Vehicles := preload("res://game/road_vehicles.gd")

static var enabled := OS.get_environment("TRAIN_GAME_NO_ROAD_LIFE") == ""

## The people on the roads: game/passenger_figures.gd figures (standing), read only.
const FIGURES := ["man_mundu", "man_trousers", "woman_sari", "woman_churidar", "school_boy", "elder_mundu", "woman_bag", "man_office"]
const SKIRTED := [true, false, true, false, false, true, false, false]
const SCHOOL := 4
## Who walks a road, by weight (FIGURES order), outside school hours.
const WALKERS := [22.0, 16.0, 16.0, 12.0, 4.0, 12.0, 10.0, 8.0]
## Index of the cyclist in Vehicles.ORDER, and of the gateman's figure in FIGURES.
const CYCLE := 10
const PARKED_BIKE := 11
const GATEMAN := 1
## The gateman's seed (his shirt and trousers come from it) and how high his flag arm is.
const GATEMAN_SEED := .115   # khaki shirt and trousers (passenger_real.gdshader picks them by the seed)
const ARM_UP := 7
## People are drawn in the middle detail within this distance and at all within DRAW.
const PEOPLE_NEAR := 42.0
const PEOPLE_DRAW := 210.0

## Schoolchildren walk to school 08:00-09:30 and home 15:30-16:45.
static func school_hour(hour: float) -> bool:
	return (hour >= 8.0 and hour < 9.5) or (hour >= 15.5 and hour < 16.75)

## How many are on foot by the hour, 1 = the day's busiest (nobody much after ten at night).
static func walking(hour: float) -> float:
	if hour < 5.0 or hour >= 22.5: return .04
	if hour < 6.5: return .35
	if hour >= 20.0: return .3
	if school_hour(hour): return 1.0
	if hour >= 11.5 and hour < 15.0: return .45   # the hot hours
	return .7

## A bicycle and its rider (mundu folded up, shirt in the accent colour), the frame in the
## paint colour; a carrier behind with a tied bundle. Front faces -Z, origin on the ground.
static func cycle(s, f) -> void:
	var r := .33
	var front := -.52; var rear := .52
	var dark := Color(.05, .05, .05)
	var steel := Color(.55, .55, .53)
	s.wheel(0, r, front, r, .035, 10, steel)
	s.wheel(0, r, rear, r, .035, 10, steel)
	# Frame: top tube, seat tube, down tube and chain stays as thin boxes; the fork.
	s.box(Vector3(0, .82, -.06), Vector3(.035, .035, .62), Color.WHITE, Vehicles.PAINT)
	s.box(Vector3(0, .62, .22), Vector3(.035, .48, .035), Color.WHITE, Vehicles.PAINT)
	s.at = Transform3D(Basis(Vector3.RIGHT, .78), Vector3(0, .58, -.08))
	s.box(Vector3.ZERO, Vector3(.035, .035, .66), Color.WHITE, Vehicles.PAINT)
	s.at = Transform3D(Basis(Vector3.RIGHT, -.32), Vector3(0, .62, front + .1))
	s.box(Vector3.ZERO, Vector3(.03, .66, .03), steel, Vehicles.CHROME)
	s.at = Transform3D.IDENTITY
	s.box(Vector3(0, .36, .37), Vector3(.03, .03, .32), Color.WHITE, Vehicles.PAINT)
	s.box(Vector3(0, .98, -.36), Vector3(.52, .03, .03), steel, Vehicles.CHROME)
	s.box(Vector3(0, .90, .26), Vector3(.18, .05, .26), dark, Vehicles.FIXED)
	# Mudguards' stays and the carrier with its bundle.
	s.box(Vector3(0, .70, .62), Vector3(.16, .025, .40), steel, Vehicles.CHROME)
	s.box(Vector3(0, .82, .64), Vector3(.30, .20, .34), Color(.60, .52, .36), Vehicles.FIXED)
	# The rider: legs (mundu folded to the knee), shirt, arms to the bars, bare head.
	var seat := .93
	var cloth := Color(.90, .89, .84)
	torso(s, Vector3(0, seat + .04, .24), Vector3(0, seat + .60, .12), Color.WHITE, Vehicles.ACCENT, cloth)
	for side in [-1.0, 1.0]:
		var knee := Vector3(side * .13, seat - .10 + side * .06, -.04)
		limb(s, Vector3(side * .10, seat + .04, .20), knee, .075, cloth, Vehicles.FIXED)
		limb(s, knee, Vector3(side * .11, .40 - side * .10, .04 + side * .10), .048, Vehicles.FLESH, Vehicles.SKIN)
		var elbow := Vector3(side * .24, seat + .34, -.02)
		limb(s, Vector3(side * .20, seat + .55, .11), elbow, .048, Color.WHITE, Vehicles.ACCENT)
		limb(s, elbow, Vector3(side * .22, .99, -.34), .036, Vehicles.FLESH, Vehicles.SKIN)
	limb(s, Vector3(0, seat + .60, .12), Vector3(0, seat + .70, .11), .05, Vehicles.FLESH, Vehicles.SKIN)
	Vehicles.head(s, Vector3(0, seat + .80, .10), .115)
	# Far: the machine and the rider as blocks.
	f.box(Vector3(0, .45, 0), Vector3(.06, .66, 1.70), Color(.12, .12, .12), Vehicles.FIXED)
	f.box(Vector3(0, seat - .2, .1), Vector3(.30, .62, .30), Color(.90, .89, .84), Vehicles.FIXED)
	f.box(Vector3(0, seat + .40, .16), Vector3(.38, .54, .24), Color.WHITE, Vehicles.ACCENT)
	f.box(Vector3(0, seat + .84, .12), Vector3(.22, .24, .22), Color(.10, .07, .05), Vehicles.FIXED)

## The gateman's hand flag: a short stick held upright in the fist (the origin), the cloth
## from its top towards +X. UV.x 0 at the stick .. 1 at the fly, for the shader's flutter.
static func flag_mesh() -> ArrayMesh:
	var v := PackedVector3Array(); var n := PackedVector3Array(); var uv := PackedVector2Array(); var c := PackedColorArray()
	var wood := Color(.42, .30, .18)
	# The stick: two crossed quads, 0.1 m under the fist to 0.62 m over it.
	for axis: Vector3 in [Vector3(.022, 0, 0), Vector3(0, 0, .022)]:
		var a: Vector3 = Vector3(0, -.10, 0) - axis; var b: Vector3 = Vector3(0, -.10, 0) + axis
		var d: Vector3 = Vector3(0, .62, 0) - axis; var e: Vector3 = Vector3(0, .62, 0) + axis
		for p in [a, b, e, a, e, d]:
			v.append(p); n.append(Vector3.UP); uv.append(Vector2.ZERO); c.append(wood)
	# The cloth: 0.42 x 0.30 m in 6 strips.
	var strips := 6
	for i in strips:
		var u0 := float(i) / strips; var u1 := float(i + 1) / strips
		var x0 := .012 + u0 * .42; var x1 := .012 + u1 * .42
		var quad := [[x0, .32, u0], [x1, .32, u1], [x1, .62, u1], [x0, .32, u0], [x1, .62, u1], [x0, .62, u0]]
		for q in quad:
			v.append(Vector3(q[0], q[1], 0)); n.append(Vector3(0, .6, .8)); uv.append(Vector2(q[2], (q[1] - .32) / .30)); c.append(Color(1, 1, 1))
	var arrays := []; arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v; arrays[Mesh.ARRAY_NORMAL] = n; arrays[Mesh.ARRAY_TEX_UV] = uv; arrays[Mesh.ARRAY_COLOR] = c
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

## The people's material for the roads: game/shaders/passenger_real.gdshader (read only, and
## others change it) with three changes made to a copy of its text, so someone walking runs
## on between the traffic's steps (ten a second) instead of moving in jerks: the instance is
## carried forward by its pace times `road_age`, and its gait goes on by the same. The pace is
## read back from the step length the instance data already carries
## (passenger_figures.gd step_length()). null when the shader no longer has the two places
## (the caller then draws with the figure's own material: people move ten times a second).
static var _people_shader: Shader
static var _people_tried := false
static func people_material(original: ShaderMaterial, pose: Transform3D) -> ShaderMaterial:
	if not _people_tried:
		_people_tried = true
		var code: String = original.shader.code
		var entry := "void vertex() {"
		var phase := "float phase = INSTANCE_CUSTOM.b;"
		var clock := "float t = simulation_time;"
		if code.count(entry) == 1 and code.count(phase) == 1 and code.count(clock) == 1 and code.contains("uniform bool skirted") and not code.contains("MODELVIEW_MATRIX"):
			# Their idle movement (a glance, a shift of weight) runs on the renderer's clock, so
			# nobody has to hand these copies the people's clock every frame.
			code = code.replace(clock, "float t = TIME;")
			code = code.replace(entry, "uniform float road_age = 0.0;\nuniform vec3 road_forward = vec3(0.0, 0.0, -1.0);\n" + entry
				+ "\n\tfloat road_k = (0.92 + 0.16 * fract(INSTANCE_CUSTOM.r * 7.31)) * (skirted ? 0.72 : 1.0);"
				+ "\n\tfloat road_pace = max(0.0, (INSTANCE_CUSTOM.g / road_k - 0.30) / 0.30);"
				+ "\n\t{ mat4 road_m = MODEL_MATRIX; road_m[3].xyz += normalize(mat3(MODEL_MATRIX) * road_forward) * road_pace * road_age; MODELVIEW_MATRIX = VIEW_MATRIX * road_m; }")
			code = code.replace(phase, "float phase = INSTANCE_CUSTOM.b + road_pace * road_age / max(2.0 * INSTANCE_CUSTOM.g, 0.1);")
			_people_shader = Shader.new()
			_people_shader.code = code
	if _people_shader == null: return null
	var material: ShaderMaterial = original.duplicate()
	material.shader = _people_shader
	material.set_shader_parameter("road_forward", (pose.basis.inverse() * Vector3(0, 0, -1)).normalized())
	return material

## A rounded limb from `a` to `b`, `r` thick (six sides), for the riders (road_vehicles.gd Shape).
static func limb(s, a: Vector3, b: Vector3, r: float, colour: Color, kind: int) -> void:
	var axis := b - a
	var length := axis.length()
	if length < .001: return
	var z := axis / length
	var x := Vector3.UP.cross(z)
	if x.length_squared() < 1e-6: x = Vector3.RIGHT
	x = x.normalized()
	var keep: Transform3D = s.at
	s.at = keep * Transform3D(Basis(x, z.cross(x), z), a)
	var ring := []
	for i in 6:
		var angle := TAU * (i + .5) / 6.0
		ring.append(Vector2(cos(angle) * r, sin(angle) * r))
	s.loft([[0.0, ring], [length, ring]], [[colour, kind]])
	s.at = keep

## A rider's trunk from the hips to the shoulders (a little forward of upright): narrower at
## the waist, broad at the shoulders; `lower` colours the hips (trousers, a mundu).
static func torso(s, hips: Vector3, shoulders: Vector3, colour: Color, kind: int, lower: Color) -> void:
	var axis := shoulders - hips
	var length := axis.length()
	var z := axis / length
	var x := Vector3.RIGHT
	var keep: Transform3D = s.at
	s.at = keep * Transform3D(Basis(x, z.cross(x), z), hips)
	var rings := []
	# along the trunk, half width, half depth
	for row in [[-.06, .165, .115], [.10, .155, .105], [.24, .15, .10], [.40, .185, .115], [length - .03, .21, .105], [length + .03, .13, .08]]:
		var ring := []
		for i in 8:
			var angle := TAU * (i + .5) / 8.0
			ring.append(Vector2(cos(angle) * row[1], sin(angle) * row[2]))
		rings.append([row[0], ring])
	s.loft(rings.slice(0, 2), [[lower, Vehicles.FIXED]])
	s.loft(rings.slice(1), [[colour, kind]])
	s.at = keep
