extends RefCounted
## The windscreen of a cab, found in the model as the game finishes it (presentation only).
##
## analyse() picks the glass triangles in front of a driver's eye, fits the glass frame
## (x across the cab as the driver sees it, y up the glass, out away from the driver),
## rasterises them into a coverage and depth grid, splits the glass into panes and lists
## what lies just outside it (wipers, stone guards, frames). Used by
## game/windshield_rain.gd for the water overlay, the drops and the wipers, and by
## tools/wiper_survey.gd. Results are kept per model and cab end.

## Glass materials that are not windows: lamps, gauges, decals and fittings.
const NOT_WINDOWS := ["headlamp", "optical", "lens", "dirt", "frost", "privacy", "rack", "shelf",
	"tint", "instrument", "inspection", "display", "screen", "tail", "lamp", "led"]
## Grid cell, metres.
const CELL := 0.01

static var _cache := {}

static func is_window_material(material: Material) -> bool:
	if material == null: return false
	var glassy := false
	if material is ShaderMaterial and material.get_meta("optical_glass", false): glassy = true
	# Passenger vehicles' plain materials become door cut-out shaders (game/passenger_portals.gd)
	# that keep the source's name: their glass is known by it.
	if material is ShaderMaterial and not material.has_meta("optical_glass"): glassy = true
	if material is StandardMaterial3D and (material as StandardMaterial3D).transparency != BaseMaterial3D.TRANSPARENCY_DISABLED: glassy = true
	if not glassy: return false
	var label := material.resource_name.to_lower().replace("windscreen", "windshield")
	for word in NOT_WINDOWS:
		# (A light: "led" is also in "sealed", and no ICF coach had rain on its glass for it.)
		if word in (label.replace("sealed", "") if word == "led" else label): return false
	return "glass" in label or "glazing" in label or "windshield" in label

## Transform of `node` relative to `root` (works outside the scene tree).
static func to_root(root: Node3D, node: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var at: Node = node
	while at != null and at != root:
		if at is Node3D: t = (at as Node3D).transform * t
		at = at.get_parent()
	return t

## The windscreen in front of `eye` (model space) looking along z * forward_sign.
## {} when the cab has none. `with_outside` also lists what lies just outside the glass.
static func analyse(model: Node3D, key: String, eye: Vector3, forward_sign: float, with_outside: bool = true) -> Dictionary:
	var cache_key := "%s|%.2f|%.2f|%.2f|%d" % [key, eye.x, eye.y, eye.z, int(forward_sign)]
	if _cache.has(cache_key):
		var known: Dictionary = _cache[cache_key]
		if not with_outside or known.is_empty(): return known
		# What lies outside the glass (the wipers) is this model's own nodes: found again for
		# each model. (Kept with the first, a second cab of the class kept its wipers on the
		# body and got another pair on top.)
		var again := known.duplicate()
		again.outside = _outside(model, known.frame, known.size, known.mask, known.grid.x, known.grid.y)
		return again
	var f := Vector3(0, 0, forward_sign)
	# 1. Window triangles ahead of the eye, facing along the track.
	var toward := PackedVector3Array()   # triangles whose winding faces the eye
	var away := PackedVector3Array()
	var materials := {}
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh == null or str(mesh.name).begins_with("Shadow_"): continue
		var xf := to_root(model, mesh)
		for s in mesh.mesh.get_surface_count():
			var material: Material = mesh.get_active_material(s)
			if not is_window_material(material): continue
			var arrays := mesh.mesh.surface_get_arrays(s)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			var count := idx.size() / 3 if not idx.is_empty() else verts.size() / 3
			var used := 0
			for t in count:
				var a := xf * verts[idx[t * 3] if not idx.is_empty() else t * 3]
				var b := xf * verts[idx[t * 3 + 1] if not idx.is_empty() else t * 3 + 1]
				var c := xf * verts[idx[t * 3 + 2] if not idx.is_empty() else t * 3 + 2]
				var n := (b - a).cross(c - a)
				if n.length_squared() < 1e-12: continue
				n = n.normalized()
				var centre := (a + b + c) / 3.0
				var ahead := (centre - eye).dot(f)
				if ahead < 0.05 or ahead > 3.5: continue
				if absf(n.dot(f)) < 0.45: continue
				if absf(centre.x - eye.x) > 2.2 or centre.y < eye.y - 1.4 or centre.y > eye.y + 1.3: continue
				if n.dot(eye - centre) > 0.0: toward.append_array([a, b, c])
				else: away.append_array([a, b, c])
				used += 1
			if used > 0: materials[material.resource_name] = used
	var tris := toward if toward.size() >= away.size() * 0.5 and not toward.is_empty() else away
	if tris.is_empty():
		_cache[cache_key] = {}
		return {}
	# Only the nearest sheet of glass: a second pane further out (a double-glazed nose,
	# lamp covers) would put drops in the wrong place. A raked screen (the Vande Bharat's)
	# reaches some two metres further forward at its foot than at its head.
	var nearest := INF
	for i in range(0, tris.size(), 3):
		nearest = minf(nearest, ((tris[i] + tris[i + 1] + tris[i + 2]) / 3.0 - eye).dot(f))
	var depth_allowed := 1.2
	if _mean_rake(_within(tris, eye, f, nearest + 1.2), f) > 35.0: depth_allowed = 2.4
	tris = _within(tris, eye, f, nearest + depth_allowed)
	# 2. The glass frame: area-weighted normal pointing out (away from the eye).
	var sum := Vector3.ZERO
	var centroid := Vector3.ZERO
	var area_total := 0.0
	for i in range(0, tris.size(), 3):
		var n := (tris[i + 1] - tris[i]).cross(tris[i + 2] - tris[i])
		var area := n.length() * 0.5
		if area <= 0.0: continue
		var unit := n.normalized()
		if unit.dot(f) < 0.0: unit = -unit
		sum += unit * area
		centroid += (tris[i] + tris[i + 1] + tris[i + 2]) / 3.0 * area
		area_total += area
	var out := sum.normalized()
	centroid /= area_total
	var right := Vector3(-forward_sign, 0, 0)
	right = (right - out * right.dot(out)).normalized()
	var up := right.cross(out).normalized()
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for p in tris:
		var q := p - centroid
		var v := Vector2(q.dot(right), q.dot(up))
		lo = lo.min(v); hi = hi.max(v)
	var origin := centroid + right * lo.x + up * lo.y
	var frame := Transform3D(Basis(right, up, out), origin)
	var size := hi - lo
	# 3. Coverage and depth grid.
	var gw := maxi(8, ceili(size.x / CELL))
	var gh := maxi(8, ceili(size.y / CELL))
	var mask := PackedByteArray(); mask.resize(gw * gh)
	var depth := PackedFloat32Array(); depth.resize(gw * gh)
	var inv := frame.affine_inverse()
	var local := PackedVector3Array(); local.resize(tris.size())
	for i in tris.size(): local[i] = inv * tris[i]
	for i in range(0, local.size(), 3):
		_raster(local[i], local[i + 1], local[i + 2], gw, gh, mask, depth)
	# 4. Panes: runs of columns with glass in them.
	var panes := []
	var run_start := -1
	for x in gw + 1:
		var covered := 0
		if x < gw:
			for y in gh: covered += mask[y * gw + x]
		var on := x < gw and covered > gh * 0.25
		if on and run_start < 0: run_start = x
		if not on and run_start >= 0:
			if (x - run_start) * CELL > 0.25: panes.append(_pane(mask, gw, gh, run_start, x))
			run_start = -1
	# A sliver of glass beside the eye is no windscreen. (The WDM-3A/3D's corner windows were 11 cm wide until
	# tools/cab_corner_windows.py; now they are 33 to 36 cm and count.)
	if panes.is_empty() or size.x < 0.3:
		_cache[cache_key] = {}
		return {}
	var result := {key = key, eye = eye, forward_sign = forward_sign, triangles = tris.size() / 3,
		frame = frame, size = size, rake_deg = rad_to_deg(asin(clampf(out.y, -1, 1))),
		grid = Vector2i(gw, gh), mask = mask, depth = depth, panes = panes,
		local_triangles = local, materials = materials}
	_cache[cache_key] = result
	if not with_outside: return result
	var mine := result.duplicate()
	mine.outside = _outside(model, frame, size, mask, gw, gh)
	return mine

static func _within(tris: PackedVector3Array, eye: Vector3, f: Vector3, limit: float) -> PackedVector3Array:
	var kept := PackedVector3Array()
	for i in range(0, tris.size(), 3):
		if ((tris[i] + tris[i + 1] + tris[i + 2]) / 3.0 - eye).dot(f) < limit:
			kept.append_array([tris[i], tris[i + 1], tris[i + 2]])
	return kept

## Area-weighted lean of the glass back from vertical, degrees.
static func _mean_rake(tris: PackedVector3Array, f: Vector3) -> float:
	var sum := Vector3.ZERO
	for i in range(0, tris.size(), 3):
		var n := (tris[i + 1] - tris[i]).cross(tris[i + 2] - tris[i])
		if n.dot(f) < 0.0: n = -n
		sum += n
	return rad_to_deg(asin(clampf(sum.normalized().y, -1.0, 1.0))) if sum.length() > 0.0 else 0.0

## The rectangle of a pane (metres in the glass frame) and its lowest glass row.
static func _pane(mask: PackedByteArray, gw: int, gh: int, x0: int, x1: int) -> Dictionary:
	var y0 := gh
	var y1 := 0
	for x in range(x0, x1):
		for y in gh:
			if mask[y * gw + x] != 0:
				y0 = mini(y0, y); y1 = maxi(y1, y)
	return {x0 = x0 * CELL, x1 = x1 * CELL, y0 = y0 * CELL, y1 = (y1 + 1) * CELL}

static func _raster(a: Vector3, b: Vector3, c: Vector3, gw: int, gh: int, mask: PackedByteArray, depth: PackedFloat32Array) -> void:
	var x0 := clampi(floori(minf(a.x, minf(b.x, c.x)) / CELL), 0, gw - 1)
	var x1 := clampi(ceili(maxf(a.x, maxf(b.x, c.x)) / CELL), 0, gw - 1)
	var y0 := clampi(floori(minf(a.y, minf(b.y, c.y)) / CELL), 0, gh - 1)
	var y1 := clampi(ceili(maxf(a.y, maxf(b.y, c.y)) / CELL), 0, gh - 1)
	var den := (b.y - c.y) * (a.x - c.x) + (c.x - b.x) * (a.y - c.y)
	if absf(den) < 1e-12: return
	for y in range(y0, y1 + 1):
		var py := (y + 0.5) * CELL
		for x in range(x0, x1 + 1):
			var px := (x + 0.5) * CELL
			var w0 := ((b.y - c.y) * (px - c.x) + (c.x - b.x) * (py - c.y)) / den
			var w1 := ((c.y - a.y) * (px - c.x) + (a.x - c.x) * (py - c.y)) / den
			var w2 := 1.0 - w0 - w1
			if w0 < -0.02 or w1 < -0.02 or w2 < -0.02: continue
			var i := y * gw + x
			var d := a.z * w0 + b.z * w1 + c.z * w2
			if mask[i] == 0 or d > depth[i]: depth[i] = d
			mask[i] = 1

## Depth of the glass (metres along out from the frame plane) at (x, y), and whether
## there is glass there.
static func glass_at(glass: Dictionary, x: float, y: float) -> Vector2:
	var g: Vector2i = glass.grid
	var gx := int(x / CELL)
	var gy := int(y / CELL)
	if gx < 0 or gy < 0 or gx >= g.x or gy >= g.y: return Vector2(0, 0)
	var i := gy * g.x + gx
	return Vector2(glass.depth[i], glass.mask[i])

## Groups of connected triangles from opaque surfaces just outside the glass.
static func _outside(model: Node3D, frame: Transform3D, size: Vector2, mask: PackedByteArray, gw: int, gh: int) -> Array:
	var inv := frame.affine_inverse()
	var found := []
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh == null or str(mesh.name).begins_with("Shadow_"): continue
		var xf := inv * to_root(model, mesh)
		for s in mesh.mesh.get_surface_count():
			var material: Material = mesh.get_active_material(s)
			if is_window_material(material): continue
			var arrays := mesh.mesh.surface_get_arrays(s)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			if idx.is_empty(): continue
			var picked := PackedInt32Array()
			for t in idx.size() / 3:
				var a := xf * verts[idx[t * 3]]
				var b := xf * verts[idx[t * 3 + 1]]
				var c := xf * verts[idx[t * 3 + 2]]
				var m := (a + b + c) / 3.0
				if m.z < -0.02 or m.z > 0.30: continue
				if m.x < 0.02 or m.y < 0.0 or m.x > size.x - 0.02 or m.y > size.y: continue
				var gx := clampi(int(m.x / CELL), 0, gw - 1)
				var gy := clampi(int(m.y / CELL), 0, gh - 1)
				# Over glass (or within 3 cm of it).
				var near := false
				for oy in range(-3, 4, 3):
					for ox in range(-3, 4, 3):
						var x := clampi(gx + ox, 0, gw - 1)
						var y := clampi(gy + oy, 0, gh - 1)
						if mask[y * gw + x] != 0: near = true
				if near: picked.append(t)
			if picked.is_empty(): continue
			for component: PackedInt32Array in _components(verts, idx, picked):
				var lo := Vector3.INF
				var hi := -Vector3.INF
				var points := PackedVector2Array()
				for t in component:
					for k in 3:
						var p := xf * verts[idx[t * 3 + k]]
						lo = lo.min(p); hi = hi.max(p)
						points.append(Vector2(p.x, p.y))
				var axis := _principal(points)
				found.append({mesh = mesh, surface = s, material = material.resource_name if material else "-",
					triangles = component, tris = component.size(), lo = lo, hi = hi,
					length = axis.length, angle = axis.angle, width = axis.width, centre = axis.centre,
					dir = Vector2(cos(deg_to_rad(axis.angle)), sin(deg_to_rad(axis.angle))),
					wiper = axis.length > 0.3 and axis.width < 0.09 and absf(absf(axis.angle) - 90.0) > 4.0})
	return found

## Connected groups of the picked triangles (vertices joined by position).
static func _components(verts: PackedVector3Array, idx: PackedInt32Array, picked: PackedInt32Array) -> Array:
	var welded := {}
	var parent := {}
	var tri_root := {}
	var keys := PackedInt32Array()
	for t in picked:
		var ids := []
		for k in 3:
			var v := verts[idx[t * 3 + k]]
			var cell := Vector3i(roundi(v.x * 2000.0), roundi(v.y * 2000.0), roundi(v.z * 2000.0))
			if not welded.has(cell):
				welded[cell] = welded.size(); parent[welded[cell]] = welded[cell]
			ids.append(welded[cell])
		var r := _find(parent, ids[0])
		parent[_find(parent, ids[1])] = r
		parent[_find(parent, ids[2])] = r
		tri_root[t] = ids[0]
	var groups := {}
	for t in picked:
		var r := _find(parent, tri_root[t])
		if not groups.has(r): groups[r] = PackedInt32Array()
		groups[r].append(t)
	return groups.values()

static func _find(parent: Dictionary, i: int) -> int:
	while parent[i] != i:
		parent[i] = parent[parent[i]]
		i = parent[i]
	return i

## Length, width (metres) and angle (degrees from the x axis) of a set of points.
static func _principal(points: PackedVector2Array) -> Dictionary:
	var mean := Vector2.ZERO
	for p in points: mean += p
	mean /= maxf(1, points.size())
	var sxx := 0.0; var syy := 0.0; var sxy := 0.0
	for p in points:
		var d := p - mean
		sxx += d.x * d.x; syy += d.y * d.y; sxy += d.x * d.y
	var angle := 0.5 * atan2(2.0 * sxy, sxx - syy)
	var axis := Vector2(cos(angle), sin(angle))
	var lo := INF; var hi := -INF; var wlo := INF; var whi := -INF
	for p in points:
		var d := p - mean
		var along := d.dot(axis)
		var across := d.dot(Vector2(-axis.y, axis.x))
		lo = minf(lo, along); hi = maxf(hi, along)
		wlo = minf(wlo, across); whi = maxf(whi, across)
	return {length = hi - lo, width = whi - wlo, angle = rad_to_deg(angle), centre = mean}
