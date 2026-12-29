extends RefCounted
## The glass of a vehicle's side windows and doors as sheets for the rain to lie on (game/coach_window_rain.gd): the outer pane of
## every window, a few millimetres in, with where along the coach and how high it is, and the middle of its window.
## The build works them out (game/train_shapes.gd): the game would read the model's meshes back from the graphics card for it, in the
## moment the rain begins. What the build has not made is worked out here.
const CabGlass := preload("res://game/cab_glass.gd")
static var _found := {}

## {side: the sheet of the body, doors: [[the name of a door's mesh, its sheet], ...], leaves: {leaf_id: its sheet}}; meshes, or null.
## A door's sheet is in the door mesh's own frame. A leaf cut out of the body (units) has its sheet in the coach's frame, shut.
static func of(model: Node3D, key: String, leaves: Array) -> Dictionary:
	if not _found.has(key):
		var kept = load("res://game/train_shapes.gd").of("panes").get(key)
		if kept == null: kept = make(model, leaves)
		var leaf := {}
		for id: String in kept.leaves: leaf[id] = _mesh(kept.leaves[id])
		_found[key] = {side = _mesh(kept.side), doors = kept.doors.map(func(d: Array) -> Array: return [d[0], _mesh(d[1])]), leaves = leaf}
	return _found[key]

static func leaf_id(leaf: Dictionary) -> String: return "%d,%d,%d" % [leaf.side, leaf.index, leaf.get("dir", 0)]

## The same as corner lists. `leaves` as passenger_portals.gd has them; a door that stands open is read closed ("closed" on its hinge).
static func make(model: Node3D, leaves: Array) -> Dictionary:
	var sides := [PackedVector3Array(), PackedVector3Array()]; var doors := []; var cut := {}
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		var name := str(mesh.name)
		if mesh.mesh == null or name.begins_with("Shadow_") or name.begins_with("Leaf_"): continue
		if not "DOOR" in name.to_upper(): _side_glass(mesh, CabGlass.to_root(model, mesh), sides); continue
		var xf := _closed_to_root(model, mesh); var own := [PackedVector3Array(), PackedVector3Array()]
		_side_glass(mesh, xf, own)
		var sheet := _sheet(own, xf.affine_inverse())
		if not sheet.is_empty(): doors.append([name, sheet])
	for leaf: Dictionary in leaves:
		if not leaf.has("box"): continue
		var own := [PackedVector3Array(), PackedVector3Array()]
		for k in 2:
			var rest := PackedVector3Array()
			for t in range(0, sides[k].size(), 3):
				var tri: PackedVector3Array = sides[k].slice(t, t + 3)
				(own[k] if (leaf.box as AABB).has_point((tri[0] + tri[1] + tri[2]) / 3.0) else rest).append_array(tri)
			sides[k] = rest
		var sheet := _sheet(own, Transform3D.IDENTITY)
		if not sheet.is_empty(): cut[leaf_id(leaf)] = sheet
	return {side = _sheet(sides, Transform3D.IDENTITY), doors = doors, leaves = cut}

static func _closed_to_root(model: Node3D, mesh: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY; var at: Node = mesh
	while at != null and at != model:
		if at is Node3D: t = Transform3D(at.get_meta("closed", at.transform)) * t
		at = at.get_parent()
	return t

static func _is_door(mesh: Node) -> bool: return "DOOR" in str(mesh.name).to_upper()

## Adds the window glass of `mesh` in a side of the coach to `sides`: [the faces towards the inside, those towards the outside].
static func _side_glass(mesh: MeshInstance3D, xf: Transform3D, sides: Array) -> void:
	for s in mesh.mesh.get_surface_count():
		if not CabGlass.is_window_material(mesh.get_active_material(s)): continue
		var arrays := mesh.mesh.surface_get_arrays(s)
		var vs: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var count := idx.size() / 3 if not idx.is_empty() else vs.size() / 3
		for t in count:
			var a := xf * vs[idx[t * 3] if not idx.is_empty() else t * 3]
			var b := xf * vs[idx[t * 3 + 1] if not idx.is_empty() else t * 3 + 1]
			var c := xf * vs[idx[t * 3 + 2] if not idx.is_empty() else t * 3 + 2]
			var n := (b - a).cross(c - a)
			if n.length_squared() < 1e-12: continue
			n = n.normalized()
			if absf(n.x) < 0.75: continue
			var centre := (a + b + c) / 3.0
			if absf(centre.x) < 0.9: continue
			sides[1 if n.x * centre.x > 0.0 else 0].append_array([a, b, c])

## One sheet: the wet side of every window among `sides`, as [corners, (along, up), the middle of its window]. `into` the frame it is
## drawn in.
static func _sheet(sides: Array, into: Transform3D) -> Array:
	var verts := PackedVector3Array(); var uvs := PackedVector2Array()
	for p in outer_panes(both_sides(sides[0], sides[1])):
		verts.append(p + Vector3(-signf(p.x) * 0.004, 0, 0)); uvs.append(Vector2(p.z, p.y))
	return [] if verts.is_empty() else [into * verts, uvs, _middles(verts)]

static func _mesh(sheet: Array) -> ArrayMesh:
	if sheet.is_empty(): return null
	var arrays := []; arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = sheet[0]; arrays[Mesh.ARRAY_TEX_UV] = sheet[1]; arrays[Mesh.ARRAY_TEX_UV2] = sheet[2]
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

## The faces towards the inside, and of those towards the outside the ones that have none: window by window. (Units and Amrit
## Bharat coaches have the one kind in the saloon and the other in the cab or on one side, and whole sides had no rain.)
static func both_sides(inside: PackedVector3Array, outside: PackedVector3Array) -> PackedVector3Array:
	var at := _places(inside); var all := inside.duplicate()
	for t in range(0, outside.size(), 3):
		if not _covered((outside[t] + outside[t + 1] + outside[t + 2]) / 3.0, inside, at, -0.12, 0.12): all.append_array(outside.slice(t, t + 3))
	return all

## A sealed window has two panes a few centimetres apart, and the rain is on the outer one only: without those triangles
## that have another pane farther out behind their middle. (With both, every drop was seen twice, side by side.)
static func outer_panes(tris: PackedVector3Array) -> PackedVector3Array:
	var at := _places(tris); var kept := PackedVector3Array()
	for t in range(0, tris.size(), 3):
		if not _covered((tris[t] + tris[t + 1] + tris[t + 2]) / 3.0, tris, at, 0.003, 0.12): kept.append_array(tris.slice(t, t + 3))
	return kept

const CELL := 0.25
## The triangles by side and place along the coach.
static func _places(tris: PackedVector3Array) -> Dictionary:
	var at := {}
	for t in range(0, tris.size(), 3):
		var lo := minf(tris[t].z, minf(tris[t + 1].z, tris[t + 2].z)); var hi := maxf(tris[t].z, maxf(tris[t + 1].z, tris[t + 2].z))
		for c in range(floori(lo / CELL), floori(hi / CELL) + 1):
			var k := Vector2i(c, 1 if tris[t].x > 0.0 else -1)
			if not at.has(k): at[k] = PackedInt32Array()
			at[k].append(t)
	return at

## A triangle of `tris` lies over the point, `least` to `most` metres farther out.
static func _covered(m: Vector3, tris: PackedVector3Array, at: Dictionary, least: float, most: float) -> bool:
	for u: int in at.get(Vector2i(floori(m.z / CELL), 1 if m.x > 0.0 else -1), PackedInt32Array()):
		var out := (absf(tris[u].x) + absf(tris[u + 1].x) + absf(tris[u + 2].x)) / 3.0 - absf(m.x)
		if out < least or out > most: continue
		if Geometry2D.point_is_inside_triangle(Vector2(m.z, m.y), Vector2(tris[u].z, tris[u].y), Vector2(tris[u + 1].z, tris[u + 1].y), Vector2(tris[u + 2].z, tris[u + 2].y)): return true
	return false

## The middle of the window each corner belongs to: panes of one side that overlap along the coach are one window.
static func _middles(verts: PackedVector3Array) -> PackedVector2Array:
	var spans := []
	for t in range(0, verts.size(), 3):
		var box := AABB(verts[t], Vector3.ZERO).expand(verts[t + 1]).expand(verts[t + 2])
		spans.append([signf(verts[t].x), box.position.z, box.end.z, box.position.y, box.end.y, t])
	spans.sort_custom(func(a, b): return a[1] < b[1] if a[0] == b[0] else a[0] < b[0])
	var middles := PackedVector2Array()
	middles.resize(verts.size())
	var from := 0
	while from < spans.size():
		var to := from; var w: Array = spans[from].duplicate()
		while to < spans.size() and spans[to][0] == w[0] and spans[to][1] < w[2] + 0.005:
			w[2] = maxf(w[2], spans[to][2]); w[3] = minf(w[3], spans[to][3]); w[4] = maxf(w[4], spans[to][4]); to += 1
		for i in range(from, to):
			for k in 3: middles[spans[i][5] + k] = Vector2((w[1] + w[2]) * 0.5, (w[3] + w[4]) * 0.5)
		from = to
	return middles
