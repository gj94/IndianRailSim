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
static func cycle(s, f, rider := true) -> void:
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
	s.box(Vector3(0, .95, -.36), Vector3(.52, .03, .03), steel, Vehicles.CHROME)
	s.box(Vector3(0, .84, .24), Vector3(.18, .05, .26), dark, Vehicles.FIXED)
	# Mudguards' stays and the carrier with its bundle.
	s.box(Vector3(0, .70, .62), Vector3(.16, .025, .40), steel, Vehicles.CHROME)
	s.box(Vector3(0, .82, .64), Vector3(.30, .20, .34), Color(.60, .52, .36), Vehicles.FIXED)
	# The rider: legs (mundu folded to the knee), shirt, arms to the bars, bare head.
	var seat := .87
	var cloth := Color(.90, .89, .84)
	if rider:
		_cyclist(s, seat, cloth)
	# Far: the machine and the rider as blocks.
	f.box(Vector3(0, .45, 0), Vector3(.06, .66, 1.70), Color(.12, .12, .12), Vehicles.FIXED)
	f.box(Vector3(0, seat - .2, .1), Vector3(.30, .62, .30), Color(.90, .89, .84), Vehicles.FIXED)
	f.box(Vector3(0, seat + .40, .16), Vector3(.38, .54, .24), Color.WHITE, Vehicles.ACCENT)
	f.box(Vector3(0, seat + .84, .12), Vector3(.22, .24, .22), Color(.10, .07, .05), Vehicles.FIXED)

static func _cyclist(s, seat: float, cloth: Color) -> void:
	torso(s, Vector3(0, seat + .04, .24), Vector3(0, seat + .60, .12), Color.WHITE, Vehicles.ACCENT, cloth)
	for side in [-1.0, 1.0]:
		var knee := Vector3(side * .13, seat - .10 + side * .06, -.04)
		limb(s, Vector3(side * .10, seat + .04, .20), knee, .075, cloth, Vehicles.FIXED)
		limb(s, knee, Vector3(side * .11, .40 - side * .10, .04 + side * .10), .048, Vehicles.FLESH, Vehicles.SKIN)
		var elbow := Vector3(side * .24, seat + .34, -.02)
		limb(s, Vector3(side * .20, seat + .55, .11), elbow, .048, Color.WHITE, Vehicles.ACCENT)
		limb(s, elbow, Vector3(side * .22, .96, -.34), .036, Vehicles.FLESH, Vehicles.SKIN)
	limb(s, Vector3(0, seat + .60, .12), Vector3(0, seat + .70, .11), .05, Vehicles.FLESH, Vehicles.SKIN)
	Vehicles.head(s, Vector3(0, seat + .80, .10), .115)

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
		var clock := "float t = passenger_clock;"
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

## The same as new people (game/passenger_people.gd): [head, outfit] for each of FIGURES, one couple of pieces each, whose people
## differ by colours and build; [] where there is none yet who walks as SKIRTED says, which the traffic's own thread goes by.
const People := preload("res://game/passenger_people.gd")
static func looks() -> Array:
	var out := []; var heads := {}
	for k in FIGURES.size():
		var chosen := []
		for n in 400:
			var pieces: Array = People.stand_in("worker" if k == GATEMAN else FIGURES[k], k * 131 + n, false)
			if pieces.is_empty(): break
			if bool(People.info(pieces[1]).get("skirted", false)) != SKIRTED[k]: continue
			if chosen.is_empty() or not heads.has(pieces[0]): chosen = pieces
			if not heads.has(pieces[0]): break
		if not chosen.is_empty(): heads[chosen[0]] = true
		out.append(chosen)
	return out

## One of those pieces for the roads. The gateman's khaki is the set his seed picks (passenger_figure.gdshaderinc).
const ROAD_SHADER := preload("res://game/shaders/passenger_road.gdshader")
static func road_piece(name: String, k: int) -> Dictionary:
	var found: Dictionary = People.piece(name).duplicate()
	var material: ShaderMaterial = found.material.duplicate(); material.shader = ROAD_SHADER
	material.set_shader_parameter("road_short", .72 if SKIRTED[k] else 1.0)
	if name.begins_with("head_"): People.Motion.walks(material, found.info.get("sex", "m"), SKIRTED[k])
	if k == GATEMAN and name.begins_with("fit_"):
		var sets: Array = found.info.sets.duplicate()
		sets[int(fposmod(GATEMAN_SEED * 13.37 + .11, 1.0) * mini(sets.size(), 16))] = {a = ["shirt_plain", "a8986a"], b = ["twill", "7f7049"]}
		People._cloth(material, {sets = sets})
	found.material = material
	return found

## Who rides the two-wheelers near by: the new passengers in the seat of road_vehicles.gd's machines, moved by the very buffer of the
## machine they are on (bike_people.gdshaderinc). For a kind: [{mesh, material}...], empty where there are none yet.
## [role, clips riding and waiting, where the floor under their seat is, which part of the riders by their number]
const RIDERS := {
	motorcycle = [["man_trousers", "sit_moto", Vector3(0, .37, .16), Vector2(0, .55)], ["man_phone", "sit_moto", Vector3(0, .37, .16), Vector2(.55, 1.01)]],
	scooter = [["woman_churidar", "sit_scoot", Vector3(0, .35, .06), Vector2(0, .5)], ["man_trousers", "sit_scoot", Vector3(0, .35, .08), Vector2(.5, 1.01)]],
	cycle = [["man_mundu", "sit_ride", Vector3(0, .415, .14), Vector2(0, 1.01)]],
	auto_rickshaw = [["worker", "sit_scoot", Vector3(0, .37, -.17), Vector2(0, 1.01)]],
}
const DRIVERS_KHAKI := [{a = ["shirt_plain", "a8986a"], b = ["twill", "7f7049"]}, {a = ["shirt_plain", "9c8a5c"], b = ["twill", "3a3a40"]}]
const BIKE_SHADER := preload("res://game/shaders/passenger_bike.gdshader")
const HELMET_SHADER := preload("res://game/shaders/passenger_helmet.gdshader")
static func riders(kind: String) -> Array:
	var out := []; var worn := {}
	for one: Array in RIDERS.get(kind, []):
		var pieces := []
		for n in 200:
			var some: Array = People.cast(one[0], n + 17 * kind.length(), true)
			if some.is_empty(): return []
			# (Nobody's scarf or cap goes under a helmet.)
			if str(People.info(some[0]).get("hair", "")) in ["scarf", "cap"] or People.info(some[0]).get("age", "") == "old" or worn.has(some[0]): continue
			pieces = some; worn[some[0]] = true; break
		if pieces.is_empty(): return []
		var sex: String = People.info(pieces[0]).get("sex", "m")
		for name: String in pieces:
			var piece: Dictionary = People.piece(name); var material: ShaderMaterial = piece.material.duplicate(); material.shader = BIKE_SHADER
			_astride(material, sex, one)
			if kind == "auto_rickshaw" and name.begins_with("fit_"): People._cloth(material, {sets = DRIVERS_KHAKI})
			out.append({name = name, mesh = piece.meshes[1], material = material})
		if kind in ["motorcycle", "scooter"]:
			var material: ShaderMaterial = People.piece(pieces[0]).material.duplicate(); material.shader = HELMET_SHADER
			_astride(material, sex, one); out.append({name = "helmet_" + str(pieces[0]), mesh = helmet_mesh(sex, People.info(pieces[0])), material = material})
	return out
static func _astride(material: ShaderMaterial, sex: String, one: Array) -> void:
	People.Motion.bike(material, sex, one[1], one[1] + ("_stop" if one[0] != "worker" else ""))      # (an auto-rickshaw stands by itself)
	material.set_shader_parameter("bike_seat", one[2]); material.set_shader_parameter("bike_share", one[3])

## A helmet open in front, with a short peak, on the bone of the head. UV.x: 0 the shell (the machine's colour or black), 1 its rim, lining and strap.
static func helmet_mesh(sex: String, head: Dictionary) -> ArrayMesh:
	var Motion := People.Motion; var bone: int = Motion.info().bones.find("head"); var j: Array = Motion.info().bodies[sex].joints[bone]
	var top: float = head.get("max", [0, float(j[1]) + .19, 0])[1]
	var size := Vector3(.122, .150, .146); var middle := Vector3(0, top + .022 - size.y, float(j[2]) + .012)
	var v := PackedVector3Array(); var n := PackedVector3Array(); var uv := PackedVector2Array(); var index := PackedInt32Array()
	const ACROSS := 28; const DOWN := 14
	# Each row runs round from one cheek to the other: the opening is where it leaves off.
	var place := func(i: int, k: int) -> Array:
		var high := 1.0 - float(k) / DOWN * 1.62; var up := clampf(high, -1.0, 1.0)
		var ring := sqrt(maxf(0.0, 1.0 - up * up)); var open := 1.02 * smoothstep(.34, .10, up)
		var a := lerpf(open, TAU - open, float(i) / ACROSS); var way := Vector3(sin(a) * ring, up, -cos(a) * ring)
		var out := way * size; out.x *= 1.0 + .05 * smoothstep(0.0, -.6, up)
		return [middle + out, (way / size).normalized()]
	for shell in 2:
		var first := v.size()
		for k in DOWN + 1:
			for i in ACROSS + 1:
				var p: Array = place.call(i, k)
				v.append((p[0] as Vector3) - (p[1] as Vector3) * (.014 * shell)); n.append((p[1] as Vector3) * (1.0 - 2.0 * shell)); uv.append(Vector2(float(shell), 0))
		for k in DOWN:
			for i in ACROSS:
				var a := first + k * (ACROSS + 1) + i; var b := a + ACROSS + 1
				index.append_array([a, b, a + 1, a + 1, b, b + 1] if shell == 0 else [a, a + 1, b, a + 1, b + 1, b])
	# The rim round the opening and the lower edge.
	var edge := []
	for k in DOWN + 1: edge.append(k * (ACROSS + 1))
	for i in range(1, ACROSS + 1): edge.append(DOWN * (ACROSS + 1) + i)
	for k in range(DOWN - 1, -1, -1): edge.append(k * (ACROSS + 1) + ACROSS)
	var inner := (DOWN + 1) * (ACROSS + 1)
	for e in edge.size() - 1:
		var a: int = edge[e]; var b: int = edge[e + 1]; var from := v.size(); var out := (n[a] - (v[a] - middle).normalized() * .2).normalized()
		for q in [a, b, a + inner, b + inner]: v.append(v[q]); n.append(out); uv.append(Vector2(1, 0))
		index.append_array([from, from + 1, from + 2, from + 1, from + 3, from + 2, from, from + 2, from + 1, from + 1, from + 2, from + 3])
	# The peak over the brow.
	var peak := v.size()
	for i in 9:
		var a := lerpf(-.95, .95, i / 8.0); var up := .36; var ring := sqrt(1.0 - up * up)
		var root := middle + Vector3(sin(a) * ring, up, -cos(a) * ring) * size * 1.01
		for tip in 2: v.append(root + Vector3(sin(a) * .012, -.010, -.050 * cos(a) - .004) * tip); n.append(Vector3(0, 1, -.35).normalized()); uv.append(Vector2(1, 0))
		if i > 0:
			var at := peak + i * 2; index.append_array([at - 2, at, at - 1, at, at + 1, at - 1, at - 2, at - 1, at, at, at - 1, at + 1])
	var joints := PackedInt32Array(); var weights := PackedFloat32Array()
	for i in v.size(): joints.append_array([bone, 0, 0, 0]); weights.append_array([1.0, 0.0, 0.0, 0.0])
	var arrays := []; arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v; arrays[Mesh.ARRAY_NORMAL] = n; arrays[Mesh.ARRAY_TEX_UV] = uv; arrays[Mesh.ARRAY_BONES] = joints; arrays[Mesh.ARRAY_WEIGHTS] = weights; arrays[Mesh.ARRAY_INDEX] = index
	var mesh := ArrayMesh.new(); mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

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
