extends SceneTree
## Whose arms reach through the side of their coach: for every seat mark of every coach model the room to the outer skin and to the inner
## wall at elbow height, against how far each way of sitting (game/passenger_motion.gd sits_as()) reaches to either side.
## `--write` makes assets/models/passengers/seat_walls.json, by which people beside a wall sit narrower and a little further in; again after
## tools/measure_seats.gd --write, for a changed coach model and for changed poses. Without it a table to read.
## <godot> --headless --path . --script res://tools/measure_elbows.gd [-- icf_gs,ir_humsafar_3a]
const Motion := preload("res://game/passenger_motion.gd")
const Seats := preload("res://tools/measure_seats.gd")
func _initialize() -> void:
	var reach := arms(); var only := OS.get_cmdline_user_args()
	if "--write" in only: write(reach); quit(); return
	for sex: String in reach:
		for way: String in reach[sex]: print("ARMS %s %-16s left %.2f at %.2f  right %.2f at %.2f" % [sex, way, reach[sex][way].L, reach[sex][way].L_y, reach[sex][way].R, reach[sex][way].R_y])
	var all: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/models/ported/manifest.json"))
	for id: String in all:
		if not all[id].has("passengers") or (all[id].passengers as Array).is_empty(): continue
		if not only.is_empty() and not id in only[0].split(","): continue
		var parts := solid(id)
		if parts.is_empty(): continue
		var groups := {}
		for i in (all[id].passengers as Array).size():
			var fit := Motion.seat(id, i)
			if fit.has("none"): continue
			var s: Dictionary = all[id].passengers[i]
			var pose := Transform3D(Basis.looking_at(Vector3(s.forward[0], 0, s.forward[2]).normalized()), Vector3(s.position[0], s.position[1], s.position[2])) * (fit.place as Transform3D)
			var r := room(parts, pose)
			for k in 2:
				if r[k].x > .8: continue
				var key := "%s w%d" % ["LR"[k], fit.window]; if not groups.has(key): groups[key] = []
				groups[key].append(r[k])
		for key: String in groups:
			var skin: Array = groups[key].map(func(v): return v.x); var wall: Array = groups[key].map(func(v): return v.y); skin.sort(); wall.sort()
			print("ROOM %-14s %s n %3d  skin %.2f..%.2f  wall %.2f..%.2f" % [id, key, skin.size(), skin[0], skin[-1], wall[0], wall[-1]])
	quit()
func write(reach: Dictionary) -> void:
	var out := {arms = {}, rooms = {}}
	for sex: String in reach:
		out.arms[sex] = {}
		for way: String in reach[sex]: out.arms[sex][way] = [snappedf(reach[sex][way].L, .005), snappedf(reach[sex][way].R, .005)]
	var all: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/models/ported/manifest.json"))
	for id: String in all:
		if not all[id].has("passengers") or (all[id].passengers as Array).is_empty(): continue
		var parts := solid(id); var rows := []
		if parts.is_empty(): continue
		for i in (all[id].passengers as Array).size():
			var fit := Motion.seat(id, i)
			if fit.has("none"): rows.append([9, 9]); continue
			var s: Dictionary = all[id].passengers[i]
			var r := room(parts, Transform3D(Basis.looking_at(Vector3(s.forward[0], 0, s.forward[2]).normalized()), Vector3(s.position[0], s.position[1], s.position[2])) * (fit.place as Transform3D))
			# (An elbow may be pressed into the wall's lining, but never come out. Nearer than .27 m the ray met a pillow or an armrest.)
			rows.append(r.map(func(v: Vector2): return 9 if v.x > .6 else snappedf(minf(v.x - .01, maxf(v.y, .27) + .05), .005)))
		out.rooms[id] = rows; print("WALLS ", id, " ", rows.size())
	var f := FileAccess.open("res://assets/models/passengers/seat_walls.json", FileAccess.WRITE); f.store_string(JSON.stringify(out)); f.close()
## The model's meshes, as cast() wants them.
static func solid(id: String) -> Array:
	var path := "res://assets/models/ported/%s.glb" % id; var parts := []
	if not ResourceLoader.exists(path): return parts
	var scene: Node = (load(path) as PackedScene).instantiate()
	for n: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		var x := Transform3D.IDENTITY; var up: Node = n
		while up is Node3D: x = (up as Node3D).transform * x; up = up.get_parent()
		var tm := n.mesh.generate_triangle_mesh()
		if tm: parts.append([tm, x.affine_inverse(), x * n.mesh.get_aabb()])
	scene.free()
	return parts
## [left, right] of somebody at `pose`: x the outer skin's distance from their middle, y the inner wall's (9: none near).
static func room(parts: Array, pose: Transform3D) -> Array:
	var out := []
	for side in [-1, 1]:
		var skin := 9.0; var wall := 9.0
		for h in [.20, .27, .34]:
			for z in [-.02, -.12]:
				var dir := pose.basis * Vector3(side, 0, 0)
				if absf(dir.x) < .7: continue
				var a := pose * (Vector3(0, .528 + h, .038 + z))
				var from_out := Vector3(signf(dir.x) * 3.0, a.y, a.z)
				var d := hit(parts, from_out, a)
				if d < 9.0: skin = minf(skin, a.distance_to(from_out) - d)
				var w := hit(parts, a + dir * .2, a + dir * 1.2)
				if w < 9.0: wall = minf(wall, w + .2)
		out.append(Vector2(skin, wall))
	return out
static func hit(parts: Array, a: Vector3, b: Vector3) -> float:
	var best := 9.0; var seg := AABB(a, Vector3.ZERO).expand(b)
	for p: Array in parts:
		if not (p[2] as AABB).grow(.01).intersects(seg.grow(.001)): continue
		var found: Dictionary = (p[0] as TriangleMesh).intersect_segment(p[1] * a, p[1] * b)
		if not found.is_empty(): best = minf(best, a.distance_to((p[1] as Transform3D).affine_inverse() * (found.position as Vector3)))
	return best
## {sex: {way of sitting: {L, R: how far an arm reaches from the middle, L_y, R_y: at what height}}} over all clips and moments.
static func arms() -> Dictionary:
	var all := Motion.info(); var image: Image = load("res://assets/models/passengers/poses.res"); var out := {}
	var at := func(b: int, y: int) -> Transform3D:
		var q := image.get_pixel(b * 2, y); var p := image.get_pixel(b * 2 + 1, y)
		return Transform3D(Basis(Quaternion(q.r, q.g, q.b, q.a).normalized()), Vector3(p.r, p.g, p.b))
	var chest: int = all.bones.find("chest")
	for sex: String in all.bodies:
		out[sex] = {}; var clips := {}
		for c: Dictionary in all.bodies[sex].clips: clips[c.name] = c
		for one: Dictionary in all.sets:
			if not str(one.name).begins_with("sit"): continue
			var r := {L = 0.0, R = 0.0, L_y = 0.0, R_y = 0.0}
			for name: String in one.clips:
				if not clips.has(name): continue
				for k in range(0, int(clips[name].frames), 4):
					var y: int = int(clips[name].row) + k; var trunk: Transform3D = at.call(chest, y)
					for side: String in ["L", "R"]:
						for bone: String in ["fore_", "fore2_", "hand_", "arm2_"]:
							var b: int = all.bones.find(bone + side); var x: Transform3D = at.call(b, y)
							if int(all.over_chest[b]) == 1: x = trunk * x
							var p := x.origin     # (a bone's place is where its joint is)
							if absf(p.x) > r[side]: r[side] = absf(p.x); r[side + "_y"] = p.y
			out[sex][one.name] = r
	return out
