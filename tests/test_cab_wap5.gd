extends "res://tests/test_cab_wap7.gd"
## The WAP5's working cab (game/cab/wap5.gd). Its desk is the WAP7's, so every test of that one is made here too,
## on a WAP5; and the room is its own.
const Wap5 := preload("res://game/cab/wap5.gd")
const Classes := preload("res://game/cab/classes.gd")

func _init() -> void:
	stock = "lhb_wap5"; key = "ir_wap5"; described = Wap5.DESK; limit = 160

func test_the_tejas_has_it_too():
	stock = "tejas"
	var made := _game(); var works: Works = made[1]
	works._process(LONG)
	var ok: bool = works.desk != null and works.desk.screens[0].kind == "WAP5"
	_end(); stock = "lhb_wap5"
	return ok

## The room is whole: walls to every side of the driver's eye but where the windows are, a floor, a ceiling.
func test_the_room_closes_round_the_driver():
	var desk := Desk.new(); desk.setup(key, described)
	var faces := PackedVector3Array()
	for name: String in ["Room", "Fittings", "Desk"]:
		var node: MeshInstance3D = desk.model.find_child(name, true, false)
		if node == null: desk.free(); return "no " + name
		for s in node.mesh.get_surface_count():
			var arrays := node.mesh.surface_get_arrays(s); var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			for i: int in arrays[Mesh.ARRAY_INDEX]: faces.append(node.transform * v[i])
	desk.free()
	var room := TriangleMesh.new(); room.create_from_faces(faces)
	var eye: Vector3 = Wap5.DESK.eye; var open := PackedStringArray(); var out := 0; var seen := 0
	for i in 72:
		for j in range(-8, 9):
			var a := TAU * i / 72.0; var b := j * PI / 18.0
			var way := Vector3(sin(a) * cos(b), sin(b), -cos(a) * cos(b)); var hit := room.intersect_ray(eye, way); seen += 1
			if not hit.is_empty(): continue
			# Out of a window: where the ray leaves the cab it is between the sill and the head of one.
			var t := INF
			if absf(way.x) > .001: t = minf(t, (1.50 * signf(way.x) - eye.x) / way.x)
			# The front leans back: 8.44 m ahead at 2.55 m above the rail, 0.4 m less at 3.50.
			var lean := .4 / .95; var ahead := -way.z + way.y * lean
			if ahead > .001: t = minf(t, (8.44 - (eye.y - 2.55) * lean + eye.z) / ahead)
			if way.z > .001: t = minf(t, (-6.03 - eye.z) / way.z)
			var p := eye + way * t; out += 1
			if p.y < 2.60 or p.y > 3.48: open.append("%d/%d at %s" % [i * 5, j * 10, p.snapped(Vector3.ONE * .01)])
	if not open.is_empty(): return "open at " + ", ".join(open.slice(0, 6))
	return true if out > seen / 20 and out < seen / 3 else "%d of %d ways lead out" % [out, seen]
