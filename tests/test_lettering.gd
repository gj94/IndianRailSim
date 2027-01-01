extends RefCounted
## No sign in a coach reads backwards, turns its face to the wall or hangs where one also sees it from behind (docs/coach-detail.md, "Lettering"). The signs are geometry: each letter is a small flat
## piece. Every surface that carries letters is taken apart, each piece is drawn to 10 x 10 cells as somebody sees it who looks at its
## face, and compared with the letters of tools/blender/lettering_glyphs.json, as they are and mirrored. Letters
## in one row make a sign. (The full audit, of every material of every vehicle: tools/blender/lettering.py.)
const GRID := 10
const FITS := .05    # a piece this near to a letter is that letter
const SURE := .03    # by so much one reading must be better than the other
const AIR := .1      # metres free in front of the side a sign is read from
const COACHES := ["lhb_1a", "lhb_2a", "lhb_2s", "lhb_3a", "lhb_cc", "lhb_gs", "lhb_sl", "icf_1a", "icf_2a", "icf_2s", "icf_3a", "icf_cc", "icf_gs", "icf_sl",
	"ab2_gs", "ab2_sl", "ab2_slrd", "ir_antyodaya_gs", "ir_garibrath_3a", "ir_humsafar_3a", "ir_tejas_cc", "ir_vistadome", "ir_ddeck", "ir_pantry", "ir_eog"]
## The materials signs are painted in.
const INKS := ["Rubber_and_equipment", "identification_ink", "Signs_and_diffusers", "Fire_safety_red", "plate_lettering", "Ivory lettering headrest linen",
	"maintenance stencil", "Emergency red", "Underframe graphite", "AB_Black", "AB_White", "AB_LocoPanel", "AB_Orange", "AB_PaintNavy", "AB_PaintYellow", "AB_PaintBlack", "AB_PaintWhite", "AB_LocoRed", "AB_FlagNavy", "AB_PaintMaroon"]
var _letters := []   # [letter, width over height, cells, cells mirrored]

func test_every_sign_in_a_coach_can_be_read():
	var wrong := PackedStringArray(); var read := 0
	for key: String in COACHES:
		var found := _signs(key, Transform3D.IDENTITY)
		read += found.right.size()
		for s in found.wrong: wrong.append("%s %s reads backwards" % [key, s])
		for s in found.away: wrong.append("%s %s faces the wall" % [key, s])
		for s in found.hanging: wrong.append("%s %s is seen from behind" % [key, s])
	if read < 300: return "only %d signs were found at all: this test no longer sees them" % read
	return true if wrong.is_empty() else "%d signs: %s" % [wrong.size(), ", ".join(wrong.slice(0, 8))]

func test_a_backwards_sign_is_seen():
	var found := _signs("lhb_gs", Transform3D(Basis.from_scale(Vector3(-1, 1, 1)), Vector3.ZERO))
	return true if found.wrong.size() >= 30 and found.right.size() <= 2 else "the coach turned over like a glove: %d signs right, %d wrong" % [found.right.size(), found.wrong.size()]

## A font without a letter draws an empty box for it: the noses of the EMU, MEMU and DEMU carried nine of them in a row for "भारतीय रेल" (tools/blender/hindi_lettering.py).
func test_no_letter_is_an_empty_box():
	var wrong := PackedStringArray(); var seen := 0
	for file in DirAccess.get_files_at("res://assets/models/ported"):
		if file.get_extension() != "glb" or not (file.begins_with("ab2_") or file.begins_with("ir_") or file.begins_with("vb_")): continue
		var model := _open(file.get_basename())
		for node: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
			for s in node.mesh.get_surface_count():
				var ink := str(node.mesh.surface_get_material(s).resource_name) if node.mesh.surface_get_material(s) else ""
				if not ("AB_" in ink or INKS.any(func(n: String) -> bool: return n in ink)): continue
				seen += 1
				var boxes := _boxes(node.mesh.surface_get_arrays(s))
				if boxes > 0: wrong.append("%s %s: %d" % [file.get_basename(), ink, boxes])
		model.free()
	if seen < 200: return "only %d surfaces were looked at" % seen
	return true if wrong.is_empty() else "empty boxes for letters: " + ", ".join(wrong)

func test_a_row_of_empty_boxes_is_seen():
	var rows := [[], []]   # [corners, triangles]
	for i in 4:
		var from: int = rows[0].size()
		for p in [Vector2(0, 0), Vector2(.04, 0), Vector2(.04, .07), Vector2(0, .07), Vector2(.005, .005), Vector2(.035, .005), Vector2(.035, .065), Vector2(.005, .065)]: rows[0].append(Vector3(p.x + i * .05, p.y, 0))
		for k in 4: rows[1].append_array([from + k, from + (k + 1) % 4, from + 4 + k, from + (k + 1) % 4, from + 4 + (k + 1) % 4, from + 4 + k])
	var arrays := []; arrays.resize(Mesh.ARRAY_MAX); arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array(rows[0]); arrays[Mesh.ARRAY_INDEX] = PackedInt32Array(rows[1])
	return true if _boxes(arrays) == 4 else "%d of 4 boxes seen" % _boxes(arrays)

## Upright hollow frames of eight corners and eight triangles, three or more of one size on one height.
func _boxes(arrays: Array) -> int:
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]; var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]; var alike := {}
	var t := 0
	while t + 24 <= index.size():   # the triangles of a letter's face lie together in the list
		var used := {}
		for k in 24: used[index[t + k]] = true
		if used.size() != 8: t += 3; continue
		var low := points[index[t]]; var high := low; var area := 0.0
		for i: int in used: low = low.min(points[i]); high = high.max(points[i])
		for k in range(0, 24, 3): area += (points[index[t + k + 1]] - points[index[t + k]]).cross(points[index[t + k + 2]] - points[index[t + k]]).length() * .5
		var size := high - low; var wide := maxf(size.x, size.z)
		if minf(size.x, size.z) > .001 or size.y < .012 or size.y > .3 or wide < .3 * size.y or wide > size.y or area > .5 * wide * size.y: t += 3; continue
		var inside := 0   # the inner corners: nearer than a fifth to the outer ones, on both ways
		for i: int in used:
			var p := points[i] - low; var x := (p.x if size.x > size.z else p.z) / wide; var y := p.y / size.y
			if minf(x, 1.0 - x) < .2 and minf(y, 1.0 - y) < .2: inside += 1
		if inside == 8:
			var row := [(size * 1000.0).round(), roundi(low.y * 500.0)]
			alike[row] = alike.get(row, 0) + 1
			t += 24
		else: t += 3
	var count := 0
	for n: int in alike.values():
		if n >= 3: count += n
	return count

func _open(key: String) -> Node3D:
	return (load("res://assets/models/ported/%s.glb" % key) as PackedScene).instantiate()

func _signs(key: String, turned: Transform3D) -> Dictionary:
	_learn()
	var model := _open(key)
	var rows := {}; var glove := turned.basis.determinant() < 0.0
	var solids := []
	for node: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if str(node.name).begins_with("Shadow_"): continue
		var at := turned * _place(node, model)
		solids.append([node.mesh, at])
		for s in node.mesh.get_surface_count():
			var ink := str(node.mesh.surface_get_material(s).resource_name) if node.mesh.surface_get_material(s) else ""
			if INKS.any(func(n: String) -> bool: return n in ink): _read(node.mesh.surface_get_arrays(s), at, glove, rows, "%s/%d" % [node.name, s])
	model.free()
	var out := {right = [], wrong = [], away = [], hanging = []}; var meshes := {}; var front := []; var covered := []
	for row in rows.values():
		if row.right == row.back: continue
		if row.said.length() < 2:   # one letter tells no more than whether it hangs in the open (the bay numbers of the ICF coaches did)
			if key.begins_with("icf_") and row.said.is_valid_int() and _free(row, 1.0, solids, meshes, .5) and _free(row, -1.0, solids, meshes, .5, .001): out.hanging.append("%s at %s" % [row.said, row.at.snapped(Vector3.ONE * .01)])
			continue
		if not _free(row, 1.0, solids, meshes):        # the face on the wall
			if row.back > row.right: covered.append(row)
			continue
		var behind := _free(row, -1.0, solids, meshes)
		if row.back > row.right and behind: continue   # letters with air on both sides are read from the other
		var name := "%s at %s" % [row.said, row.at.snapped(Vector3.ONE * .01)]
		if row.right > row.back: front.append(row)
		(out.wrong if row.back > row.right else out.right).append(name)
		# These coaches' materials are drawn from both sides: with no wall behind it the sign is also seen from there.
		if behind and row.right > row.back and (key.begins_with("lhb_") or key.begins_with("icf_")) and _free(row, -1.0, solids, meshes, .5, .001): out.hanging.append(name)
	# A letter is a face to the reader, and may have one on the wall behind it. With that one alone nobody can read it.
	for row in covered:
		if front.any(func(f: Dictionary) -> bool: return f.n.dot(row.n) < -.9 and f.at.distance_to(row.at) < maxf(.03, .5 * row.said.length() * .1)): continue
		if _free(row, -1.0, solids, meshes): out.away.append("%s at %s" % [row.said, row.at.snapped(Vector3.ONE * .01)])
	return out

func _place(node: Node3D, top: Node3D) -> Transform3D:
	var t := node.transform; var up := node.get_parent() as Node3D
	while up and up != top: t = up.transform * t; up = up.get_parent() as Node3D
	return top.transform * t

func _free(row: Dictionary, side: float, solids: Array, meshes: Dictionary, reach := AIR, start := .0046) -> bool:
	var from: Vector3 = row.at + row.n * side * (.0006 if side > 0.0 else start); var to: Vector3 = row.at + row.n * side * reach
	for solid in solids:
		var back: Transform3D = solid[1].affine_inverse(); var a := back * from; var b := back * to
		if not (solid[0] as Mesh).get_aabb().grow(.01).intersects_segment(a, b): continue
		if not meshes.has(solid[0]): meshes[solid[0]] = (solid[0] as Mesh).generate_triangle_mesh()
		if meshes[solid[0]] and not (meshes[solid[0]] as TriangleMesh).intersect_segment(a, b).is_empty(): return false
	return true

## Letters among the flat faces of a surface: the triangles that share vertices.
func _read(arrays: Array, at: Transform3D, glove: bool, rows: Dictionary, where: String) -> void:
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]; var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]; var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var parent := PackedInt32Array(); parent.resize(points.size())
	for i in parent.size(): parent[i] = i
	for t in range(0, index.size(), 3):
		var a := index[t]; var b := index[t + 1]; var c := index[t + 2]
		while parent[a] != a: parent[a] = parent[parent[a]]; a = parent[a]
		while parent[b] != b: parent[b] = parent[parent[b]]; b = parent[b]
		if a != b: parent[b] = a
		while parent[c] != c: parent[c] = parent[parent[c]]; c = parent[c]
		if a != c: parent[c] = a
	var faces := {}
	for t in range(0, index.size(), 3):
		var a := index[t]
		while parent[a] != a: a = parent[a]
		if faces.has(a): faces[a].append(t)
		else: faces[a] = PackedInt32Array([t])
	var spin := at.basis.inverse().transposed()
	for face: PackedInt32Array in faces.values():
		if face.size() < 4 or face.size() > 400: continue
		var n := normals[index[face[0]]]; var flat := true
		var low := points[index[face[0]]]; var high := low
		for t in face:
			for k in 3:
				var p := points[index[t + k]]; low = low.min(p); high = high.max(p)
				if normals[index[t + k]].dot(n) < .99: flat = false; break
			if not flat: break
		var size := (high - low).length()
		if not flat or size < .012 or size > .6: continue
		n = (spin * n).normalized()
		if absf(n.y) > .7: continue
		var up := (Vector3.UP - n * n.y).normalized(); var right := up.cross(n)
		var flatland := PackedVector2Array()
		for t in face:
			for k in 3:
				var p := at * points[index[t + k]]; flatland.append(Vector2(p.dot(right), -p.dot(up)))
		var said := _letter(flatland)
		if said.is_empty(): continue
		var middle := at * ((low + high) * .5)
		var tall := absf(high.y - low.y)
		var row := [where, (n * 20.0).round(), roundi(middle.dot(n) / .02), roundi(middle.y / maxf(tall, .01)), roundi(middle.dot(right) / 2.5)]
		if not rows.has(row): rows[row] = {said = "", right = 0, back = 0, at = middle, n = n}
		rows[row].said += said[0]
		rows[row].at += n * maxf(0.0, (middle - rows[row].at).dot(n))   # its outermost face
		if said[1] > 0: rows[row].right += 1
		if said[1] < 0: rows[row].back += 1

## [letter, 1 as it should be / -1 mirrored / 0 looks the same both ways], or nothing.
func _letter(corners: PackedVector2Array) -> Array:
	var low := corners[0]; var high := low
	for c in corners: low = low.min(c); high = high.max(c)
	var size := (high - low).max(Vector2.ONE * 1e-6); var wide := size.x / size.y; var area := 0.0
	for t in range(0, corners.size(), 3): area += absf((corners[t + 1] - corners[t]).cross(corners[t + 2] - corners[t])) * .5
	if area > .8 * size.x * size.y: return []   # a plate
	var cells := PackedFloat32Array()
	for as_is: Array in _letters:
		if absf(log(wide / as_is[1])) > .12: continue
		if cells.is_empty(): cells = _cells(corners, low, size)
		break
	if cells.is_empty(): return []
	var best := [1.0, 1.0]; var name := ["", ""]
	for as_is: Array in _letters:
		if absf(log(wide / as_is[1])) > .12: continue
		for way in 2:
			var far := 0.0; var other: PackedFloat32Array = as_is[2 + way]
			for i in cells.size():
				far += absf(cells[i] - other[i])
				if far > best[way] * 100.0: break
			far /= 100.0
			if far < best[way]: best[way] = far; name[way] = as_is[0]
	if minf(best[0], best[1]) > FITS: return []
	var way := 0 if best[0] <= best[1] else 1
	return [name[way], 0 if absf(best[0] - best[1]) < SURE else (1 if way == 0 else -1)]

func _cells(corners: PackedVector2Array, low: Vector2, size: Vector2) -> PackedFloat32Array:
	var fine := GRID * 3; var hit := PackedByteArray(); hit.resize(fine * fine)
	for t in range(0, corners.size(), 3):
		var a := (corners[t] - low) / size * fine; var b := (corners[t + 1] - low) / size * fine; var c := (corners[t + 2] - low) / size * fine
		var d := (b.y - c.y) * (a.x - c.x) + (c.x - b.x) * (a.y - c.y)
		if absf(d) < 1e-9: continue
		for y in range(maxi(0, int(minf(a.y, minf(b.y, c.y)))), mini(fine, int(maxf(a.y, maxf(b.y, c.y))) + 1)):
			for x in range(maxi(0, int(minf(a.x, minf(b.x, c.x)))), mini(fine, int(maxf(a.x, maxf(b.x, c.x))) + 1)):
				var px := x + .5 - c.x; var py := y + .5 - c.y
				var u := ((b.y - c.y) * px + (c.x - b.x) * py) / d; var v := ((c.y - a.y) * px + (a.x - c.x) * py) / d
				if u >= -1e-6 and v >= -1e-6 and u + v <= 1.000001: hit[y * fine + x] = 1
	var out := PackedFloat32Array(); out.resize(GRID * GRID)
	for y in fine:
		for x in fine: out[(y / 3) * GRID + x / 3] += hit[y * fine + x] / 9.0
	return out

func _learn() -> void:
	if not _letters.is_empty(): return
	for g: Dictionary in JSON.parse_string(FileAccess.get_file_as_string("res://tools/blender/lettering_glyphs.json")):
		if g.font == "bahnschrift" or g.letter in ["/", "-", "I", "l", "i"]: continue
		var cells := PackedFloat32Array(); var back := PackedFloat32Array(); cells.resize(100); back.resize(100)
		for i in 100:
			cells[i] = str(g.cells[i]).hex_to_int() / 15.0
			back[(i / GRID) * GRID + GRID - 1 - i % GRID] = cells[i]
		_letters.append([g.letter, float(g.wide), cells, back])
