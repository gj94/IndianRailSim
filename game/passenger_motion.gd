extends RefCounted
## What people do, for game/shaders/passenger_motion.gdshaderinc: gives a material the table of poses
## and movements (assets/models/passengers/poses.res and poses.json, made by tools/blender/people/poses.py),
## and answers for the crowds which pose set somebody sits or stands in and where their hands are.
## No skeletons and no nodes: the shader turns the bones.
const FOLDER := "res://assets/models/passengers/"
const ARMS := ["arm_umbrella", "arm_watch", "arm_fan", "arm_talk", "arm_brace", "arm_hunch", "arm_carry"]
const STANDING := ["stand_loose", "stand_loose_R", "stand_behind", "stand_front", "stand_folded", "stand_hip"]   # (next to each other in SETS)

static var _info := {}
static var _texture: Texture2D
static var _sets := {}
static var _lock := Mutex.new()

## Bones, clips, sets and joints as poses.py wrote them. (Read once, before the journey starts.)
static func info() -> Dictionary:
	_lock.lock()
	if _info.is_empty():
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(FOLDER + "poses.json"))
		_info = parsed if parsed is Dictionary else {none = true}
		if not _info.has("none"):
			for i in _info.sets.size(): _sets[_info.sets[i].name] = i
	_lock.unlock()
	return _info

static func texture() -> Texture2D:
	info()
	_lock.lock()
	if _texture == null: _texture = ImageTexture.create_from_image(load(FOLDER + "poses.res") as Image)
	_lock.unlock()
	return _texture

## Sets everything passenger_motion.gdshaderinc needs. `piece`: the head's or outfit's json (sex, sit, skirted, joints);
## `seated`: for people who sit (a seated cut, or a head worn by one).
static func configure(material: ShaderMaterial, piece: Dictionary, seated: bool) -> void:
	var all := info()
	if all.has("none"): return
	var body: Dictionary = all.bodies[piece.get("sex", "m")]
	material.set_shader_parameter("pose_rows", texture())
	material.set_shader_parameter("pose_seated", seated)
	# (A head is modelled once, standing, and worn by the seated too: only the pose differs.)
	var bent: bool = piece.get("sit", false)
	var joints := PackedVector3Array()
	for j: Array in body.sit_joints if bent else body.joints: joints.append(Vector3(j[0], j[1], j[2]))
	var own: Dictionary = piece.get("joints", {})
	for bone: String in own: joints[all.bones.find(bone)] = Vector3(own[bone][0], own[bone][1], own[bone][2])
	material.set_shader_parameter("pose_joint", joints)
	var back := PackedVector4Array()
	for bone in ["thigh_L", "shin_L", "thigh_R", "shin_R"]:
		var q: Array = body.sit_turns[bone]
		back.append(Vector4(-q[0], -q[1], -q[2], q[3]) if bent else Vector4(0, 0, 0, 1))
	material.set_shader_parameter("pose_bind", back)
	var clips := PackedVector4Array(); var number := {}
	for c: Dictionary in body.clips:
		number[c.name] = clips.size()
		clips.append(Vector4(c.row, c.frames, c.seconds, c.eyes + 4 * c.talks + 8 * c.still))
	var sets := PackedVector4Array(); var shares := PackedVector4Array()
	for s: Dictionary in all.sets:
		var four := Vector4.ZERO; var upto := Vector4.ONE; var sum := 0.0; var total := 0.0
		for w in s.share: total += w
		for i in 4:
			four[i] = number[s.clips[mini(i, s.clips.size() - 1)]]
			sum += s.share[i] / total if i < s.share.size() else 0.0; upto[i] = sum
		sets.append(four); shares.append(upto)
	clips.resize(64); sets.resize(40); shares.resize(40)
	material.set_shader_parameter("pose_clip", clips)
	material.set_shader_parameter("pose_set", sets)
	material.set_shader_parameter("pose_share", shares)
	material.set_shader_parameter("pose_stand", Vector4(_sets[STANDING[0]], STANDING.size(), number.sit_umbrella if seated else number.stand_umbrella, 0))
	# Measured on the heads: the upper lid meets the lower after 24 degrees on the men, 27 to 29 on the women; farther, it goes into the cheek.
	material.set_shader_parameter("lid_shut", float(piece.get("lid_shut", .43 if piece.get("sex", "m") == "m" else .495)))
	material.set_shader_parameter("pose_walk", int(body.walk.skirt if piece.get("skirted", false) else body.walk.plain))
	var arms := [Vector4.ZERO, Vector4.ZERO]; var times := [Vector4.ONE, Vector4.ONE]
	for i in ARMS.size():
		var c: Dictionary = body.clips[number[ARMS[i]]]
		arms[i / 4][i % 4] = c.row + c.frames / 64.0; times[i / 4][i % 4] = c.seconds
	material.set_shader_parameter("pose_arms", PackedVector4Array(arms))
	material.set_shader_parameter("pose_arms_time", PackedVector4Array(times))
	material.set_shader_parameter("pose_ready", true)

## The number of a pose set (tools/blender/people/poses.py SETS) as the instance data's g tells it to the shader. `feet`:
## how far under the soles the floor is where they sit (below nothing: over them), metres, at most .1.
static func told(set_name: String, feet := 0.0) -> float:
	info()
	return -1.0 - float(_sets.get(set_name, 0)) - clampf(feet, -.1, .1) * 4.0

## Where the right hand is that holds an umbrella up ({hand, down: before it is raised, head: the top of the head, crown: where that is}), in the
## person's own space: what passenger_figures.gd hold_point() says of the old figures. `piece`: their head's json.
static func hold_point(piece: Dictionary, seated: bool, person_seed: float) -> Dictionary:
	var body: Dictionary = info().bodies[piece.get("sex", "m")]; var at: Dictionary = body.hold["sit" if seated else "stand"]
	# (Height and build as the shader gives them.)
	var build := .97 + .07 * _part(person_seed, 29.9, .3); var tall := .965 + .065 * _part(person_seed, 71.13, .37); var base := .45 if seated else 0.0
	var own := func(v: Array) -> Vector3: return Vector3(v[0] * build, base + (v[1] - base) * tall, v[2] * build)
	var joint: Array = body.joints[info().bones.find("head")]; var top: float = piece.get("max", [0, joint[1] + .15, 0])[1] - joint[1]
	var crown: float = base + (at.head[1] + top - base) * tall
	return {hand = own.call(at.hand), down = own.call(at.down), head = crown, crown = Vector3(at.head[0] * build, crown, at.head[2] * build - .02)}
## Where the hand on the rail is of somebody in one of the door's sets (door_rail_L ...), in their own space.
static func rail_point(sex: String, set_name: String, person_seed: float) -> Vector3:
	return _grown(info().bodies[sex].hold[set_name], person_seed)
## For those who work on a platform (platform_life_figures.gd): their `material`, configured already, with other arms. `hold`: the clip
## the right arm goes to as "holds" rises, in place of the umbrella's; `carry`: the one of the arms that `free` has at 0 (left, right),
## in place of arm_carry; `stand`: the one pose set they stand in ("": as everybody).
static func busy(material: ShaderMaterial, sex: String, hold := "", carry := "", free := Vector2.ONE, stand := "") -> void:
	var all := info()
	if all.has("none"): return
	var rows: PackedVector4Array = material.get_shader_parameter("pose_arms").duplicate(); var times: PackedVector4Array = material.get_shader_parameter("pose_arms_time").duplicate()
	for one: Array in [[hold, "arm_umbrella"], [carry, "arm_carry"]]:
		if one[0] == "": continue
		var i := ARMS.find(one[1])
		for c: Dictionary in all.bodies[sex].clips:
			if c.name == one[0]:
				var row := rows[i / 4]; row[i % 4] = c.row + c.frames / 64.0; rows[i / 4] = row
				var time := times[i / 4]; time[i % 4] = c.seconds; times[i / 4] = time
	material.set_shader_parameter("pose_arms", rows); material.set_shader_parameter("pose_arms_time", times)
	material.set_shader_parameter("arm_free", free)
	if stand != "":
		var now: Vector4 = material.get_shader_parameter("pose_stand")
		material.set_shader_parameter("pose_stand", Vector4(_sets[stand], 1, now.z, 0))
## Where the hand `side` ("L", "R") of one of those clips is, in the person's own space.
static func arm_point(sex: String, arm: String, side: String, person_seed: float) -> Vector3:
	return _grown(info().bodies[sex].hold[arm][side], person_seed)
static func _grown(v: Array, person_seed: float) -> Vector3:
	var build := .97 + .07 * _part(person_seed, 29.9, .3); return Vector3(v[0] * build, v[1] * (.965 + .065 * _part(person_seed, 71.13, .37)), v[2] * build)
## A head's material goes with the steps of the outfit under it.
static func walks(material: ShaderMaterial, sex: String, skirted: bool) -> void:
	var walk: Dictionary = info().bodies[sex].walk
	material.set_shader_parameter("pose_walk", int(walk.skirt if skirted else walk.plain))
## For those beside the line (line_life.gd): a `material`, configured already, whose shader has LINE. The clips of what they do take the
## place of others which nobody of theirs is in.
const LINE_CLIPS := ["work_field", "work_wash", "work_bar", "work_bar_rest", "work_sweep", "work_cast", "work_play", "sit_ride"]
const LINE_ARMS := ["arm_umbrella", "arm_flag", "arm_load", "arm_wave", "work_bar_rest", "arm_carry"]
const LINE_CALM := "stand_ease_L"      # (the body of whoever has something in the right hand)
static func line(material: ShaderMaterial, sex: String, seated: bool) -> void:
	var all := info()
	if all.has("none"): return
	var rows := {}; var at := {}
	for c: Dictionary in all.bodies[sex].clips: rows[c.name] = c; at[c.name] = at.size()
	var clips: PackedVector4Array = material.get_shader_parameter("pose_clip").duplicate()      # (or it is everybody's who wears the same)
	var from := 48 if seated else 0
	for i in LINE_CLIPS.size():
		var c: Dictionary = rows[LINE_CLIPS[i]]
		clips[from + i] = Vector4(c.row, c.frames, c.seconds, c.eyes + 4 * c.talks + 8 * c.still); at[c.name] = from + i
	material.set_shader_parameter("pose_clip", clips)
	var arms := [Vector4.ZERO, Vector4.ZERO]; var times := [Vector4.ONE, Vector4.ONE]
	for i in LINE_ARMS.size(): arms[i / 4][i % 4] = rows[LINE_ARMS[i]].row + rows[LINE_ARMS[i]].frames / 64.0; times[i / 4][i % 4] = rows[LINE_ARMS[i]].seconds
	material.set_shader_parameter("line_arms", PackedVector4Array(arms)); material.set_shader_parameter("line_arms_time", PackedVector4Array(times))
	var calm: float = at[LINE_CALM] if not seated else -1; var none := Vector4(-1, -1, 0, 0)
	var does := PackedVector4Array([none, Vector4(calm, calm, 3, 0), Vector4(at.work_field, at.stand_hip_L, 0, 0), Vector4(at.work_bar, at.work_bar_rest, 0, 0), Vector4(calm, calm, 1, 0), Vector4(at.work_sweep, at.work_sweep, 0, 0),
		Vector4(at.work_wash, at.stand_hip_R, 0, 0), Vector4(calm, calm, 2, 0), Vector4(at.work_play, at.work_play, 0, 0), Vector4(at.work_cast, at.work_cast, 0, 0), Vector4(calm, calm, 4, 0), Vector4(calm, calm, 5, 0), Vector4(at.sit_ride, at.sit_ride, 0, 0)])
	material.set_shader_parameter("line_clip", does)
	material.set_shader_parameter("line_sits", told("sit_bench"))
## Somebody on a two-wheeler (bike_people.gdshaderinc): two clips of their own, riding and waiting.
static func bike(material: ShaderMaterial, sex: String, rides: String, waits: String) -> void:
	var all := info()
	if all.has("none"): return
	var clips: PackedVector4Array = material.get_shader_parameter("pose_clip").duplicate()
	for c: Dictionary in all.bodies[sex].clips:
		if c.name == rides or c.name == waits: clips[48 if c.name == rides else 49] = Vector4(c.row, c.frames, c.seconds, c.eyes + 4 * c.talks + 8 * c.still)
	material.set_shader_parameter("pose_clip", clips)
## How the bone (94 of them, `bones` in poses.json) is turned and where it is in the first moment of `clip`, an arm's on the trunk of `trunk`.
static func bone_in(sex: String, bone: String, clip: String, trunk := "") -> Transform3D:
	var all := info(); var row := {}
	for c: Dictionary in all.bodies[sex].clips: row[c.name] = int(c.row)
	_lock.lock()
	if _rows == null: _rows = load(FOLDER + "poses.res")
	var image: Image = _rows
	_lock.unlock()
	var read := func(name: String, y: int) -> Transform3D:
		var x: int = all.bones.find(name) * 2; var q := image.get_pixel(x, y); var p := image.get_pixel(x + 1, y)
		return Transform3D(Basis(Quaternion(q.r, q.g, q.b, q.a).normalized()), Vector3(p.r, p.g, p.b))
	var own: Transform3D = read.call(bone, row[clip])
	return (read.call("chest", row[clip if trunk == "" else trunk]) as Transform3D) * own if int(all.over_chest[all.bones.find(bone)]) == 1 else own
static var _rows: Image
## Which pose set the person `id` sits in on the floor, as told() gives it, and how far they are moved for it: small and tall
## people grow from the height of a seat in the shader, so on the floor their hips would be in it or over it.
static func on_floor(id: int, person_seed: float, crossed := false) -> Dictionary:
	var tall := .965 + .065 * _part(person_seed, 71.13, .37)
	return {g = told("floor_crossed" if crossed or posmod(hash(id * 7919 + 11), 100) < 70 else "floor_knees"), place = Transform3D(Basis.IDENTITY, Vector3(0, -.45 * (1.0 - tall), 0))}
static func _part(person_seed: float, times: float, plus: float) -> float: return fposmod(person_seed * times + plus, 1.0)

static var _seats := {}

## How the seat `index` of a coach model fits whoever sits on it: {offset: Vector3 in the frame of the seat's mark (facing
## -Z) by which they are drawn elsewhere, so that they rest on the cushion and against the backrest; window: -1 at their
## left, 1 at their right, 0 none (2 and -2: an open one); arms: whether there are armrests; back: a backrest; feet: for
## told(); place: offset and turn together, `mark * place` is where they are drawn}. Measured from the models by
## tools/measure_seats.gd. Where the model has no seat under the mark (EMU, MEMU, DEMU: marks along the walls, benches across)
## the place is a free one near by on a real bench, turned as that stands, rather beside or opposite somebody; tight: somebody may sit opposite, knee to knee;
## `moved`: true there, and for the old figures too, who are otherwise drawn at the mark itself;
## none: the model has no seat left for this mark (Vistadome, 3), nobody is drawn there.
static func seat(model: String, index: int) -> Dictionary:
	_lock.lock()
	if _seats.is_empty():
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(FOLDER + "seats.json")) if FileAccess.file_exists(FOLDER + "seats.json") else null
		_seats = parsed if parsed is Dictionary else {none = []}
	var rows: Array = _seats.get(model, [])
	_lock.unlock()
	if index < 0 or index >= rows.size(): return {offset = Vector3.ZERO, place = Transform3D.IDENTITY, window = 0, arms = false, back = true, feet = 0.0}
	var r: Array = rows[index]
	if r.is_empty(): return {offset = Vector3.ZERO, place = Transform3D.IDENTITY, window = 0, arms = false, back = true, feet = 0.0, none = true}
	var offset := Vector3(r[2], r[0], r[1]); var place := Transform3D(Basis.IDENTITY, offset)
	if r.size() > 8: place = Transform3D(Basis(Vector3.UP, r[6] * PI * .5), Vector3(r[7], 0, r[8])).translated_local(offset); offset = place.origin
	var room: Array = _walls_read().rooms.get(model, [])
	return {room = Vector2(room[index][0], room[index][1]) if index < room.size() else Vector2(9, 9), offset = offset, place = place, window = int(r[3]), arms = int(r[4]) & 1 == 1, tight = int(r[4]) & 2 == 2, back = true, feet = float(r[5]), moved = r.size() > 6}

## The same for the chairs and benches of the platforms (tools/blender/station_kit.py), whose people sit .05 m behind the
## middle of the seat (platform_settled.gd). Only chairs and the steel bench have a back.
const BENCHES := {"chairs": [-.04, .055, true], "bench_steel": [-.005, 0.0, true], "bench_orange": [.025, -.02, false], "bench_granite": [.0, -.02, false]}
static func bench(kind: String) -> Dictionary:
	var r: Array = BENCHES.get(kind, [0.0, 0.0, false])
	return {offset = Vector3(0, r[0], r[1]), place = Transform3D(Basis.IDENTITY, Vector3(0, r[0], r[1])), window = 0, arms = false, back = r[2], feet = r[0]}

## Which pose set somebody sits in all through their journey, as the instance data's g tells the shader. `sex`: m, w or c;
## `at`: what seat() said of their seat, and `beside` = -1 or 1 if they talk with the neighbour at their left or right.
static func sits(id: int, sex: String, at := {}) -> float: return told(sits_as(id, sex, at), at.get("feet", 0.0))
static func sits_as(id: int, sex: String, at := {}) -> String:
	var way := _likes_to_sit(id, sex, at)
	if not at.has("room") or absf(inwards(way, sex, at.room)) <= (.115 if way.begins_with("sit_window") else INWARDS): return way
	# (Beside a wall too near for those elbows: a narrower way, the ones that need the least first if none fits.)
	var narrow := ["sit_with_phone", "sit_with_bag" if sex == "w" else "sit_reading" if sex == "m" else "sit_calling", "sit_folded", "sit_dozing", "sit_calling"]
	var best := "sit_bench_phone"
	for k in narrow.size():
		var other: String = narrow[(k + posmod(hash(id * 6007 + 3), narrow.size())) % narrow.size()]
		if absf(inwards(other, sex, at.room)) <= INWARDS: return other
		if absf(inwards(other, sex, at.room)) < absf(inwards(best, sex, at.room)): best = other
	return best
## How far (metres, to their right) somebody who sits so is moved away from the walls beside them, so that no elbow is in the wall or
## comes out of the coach. `room`: seat()'s.
const INWARDS := .055     # (more only for an elbow on the sill, or where no way of sitting is narrow enough: the neighbour is there)
const ELBOW := .05        # from the joint to the outside of the sleeve
static func inwards(way: String, sex: String, room: Vector2) -> float:
	var reach: Array = _walls_read().get("arms", {}).get(sex, {}).get(way, [0.0, 0.0])
	var left := maxf(0.0, float(reach[0]) * 1.02 + ELBOW - room.x); var right := maxf(0.0, float(reach[1]) * 1.02 + ELBOW - room.y)
	return clampf(left - right, -.12, .12) if left == 0.0 or right == 0.0 else (left - right) * .5
static var _walls := {}
## {arms: {sex: {way of sitting: [left, right] reach from the middle}}, rooms: {coach model: [[left, right] of every seat]}}: tools/measure_elbows.gd --write.
static func _walls_read() -> Dictionary:
	_lock.lock()
	if _walls.is_empty():
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(FOLDER + "seat_walls.json")) if FileAccess.file_exists(FOLDER + "seat_walls.json") else null
		_walls = parsed if parsed is Dictionary else {arms = {}, rooms = {}}
	_lock.unlock()
	return _walls
static func _likes_to_sit(id: int, sex: String, at: Dictionary) -> String:
	var beside: int = at.get("beside", 0)
	if beside != 0: return "sit_talking_L" if beside < 0 else "sit_talking_R"
	# (Two numbers of the same person that know nothing of each other.)
	var a := posmod(hash(id * 7919 + 11), 1000) / 1000.0; var b := posmod(hash(id * 104729 + 5), 1000) / 1000.0
	if not at.get("back", true): return "sit_bench_phone" if b < .3 else "sit_bench"      # (nothing to lean on)
	var window: int = at.get("window", 0); var side := "_L" if window < 0 else "_R"
	if window != 0 and a < .52: return "sit_window" + side if a < .40 else "sit_dozing" + side
	var easy := "sit_easy" if not at.get("tight", false) else "sit_quiet"     # (somebody's knees before theirs: no long legs)
	# The phone before the chest is what one sees most.
	if b < .27: return "sit_with_phone"
	if b < .37: return "sit_dozing"
	if b < .40: return "sit_calling"
	if b < .45: return "sit_reading" if sex == "m" else "sit_curious"
	if b < .60: return "sit_with_bag" if sex == "w" else (easy if b < .52 else "sit_folded")
	if at.get("arms", false) and b < .74: return "sit_armrests"
	if b < .77: return "sit_quiet"
	if b < .86: return easy if sex != "w" else "sit_folded"
	if b < .93: return "sit_curious"
	return "sit_folded"
