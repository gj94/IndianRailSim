extends RefCounted
## Render-only railway tunnels (data/terrain/tunnels.json). Terrain stays at
## hill level over the bore; this file also builds the lined tube and portals.
## The simulation never reads tunnels: trains run on the same track.
const PATH := "res://data/terrain/tunnels.json"
const SETBACK := 12.0     # cover ramps up behind the headwall (8 m cells, 11.3 m diagonal)
const COVER := 9.5        # minimum ground over formation above the bore
const HALF_WIDTH := 3.4   # single-line bore, lining face
const SPRING := 4.3       # wall height to the arch springing, above formation
const ROW := 55.0         # overhead-wire hanger spacing, as for masts
const CROWN := SPRING + HALF_WIDTH * .95

## Bore half width: single line by default, wider where the build found two tracks.
static func width(t: Dictionary) -> float:
	return t.get("half_width", HALF_WIDTH)

static func crown(t: Dictionary) -> float:
	return SPRING + width(t) * .95
const SLAB := 12.0        # the portal's roof hides the terrain opening behind the headwall
static var _cache: Array = []
static var _loaded := false
static var _boxes: Array[Rect2] = [] # absolute xz bounds of each bore, set by build()

## The centre line of each bore, set by build(): id -> {box, line: points on the map, half: its half width}.
static var bores := {}

## Where `p` (on the map) is in a bore: metres to the mouth behind it and to the mouth ahead, as `facing`
## goes; (-1, -1) outside. Cheap: a few boxes, and only inside one of them the line.
static func depth(p: Vector3, facing: Vector3) -> Vector2:
	var at := Vector2(p.x, p.z)
	for id in bores:
		var bore: Dictionary = bores[id]
		if not (bore.box as Rect2).has_point(at): continue
		var line: PackedVector3Array = bore.line
		var before := 0.0; var total := 0.0; var best := INF; var forward := 1.0
		for i in line.size() - 1:
			var a := Vector2(line[i].x, line[i].z); var leg := Vector2(line[i + 1].x, line[i + 1].z) - a
			var long := leg.length()
			var t := clampf((at - a).dot(leg) / maxf(long * long, .0001), 0.0, 1.0)
			var off := (a + leg * t).distance_squared_to(at)
			if off < best and absf(p.y - line[i].y) < CROWN + 2.0:
				best = off; before = total + long * t; forward = leg.dot(Vector2(facing.x, facing.z))
			total += long
		# At either end the nearest point is the mouth itself: before it is outside.
		if best > bore.half * bore.half or before <= .01 or before >= total - .01: continue
		return Vector2(before, total - before) if forward >= 0.0 else Vector2(total - before, before)
	return Vector2(-1.0, -1.0)

static var _load_lock := Mutex.new()
## Two start-up lanes call this first at the same moment: under a lock, and the list is in
## place before it counts as loaded (one caller used to get [] and lose the tunnels' cover).
static func all() -> Array:
	_load_lock.lock()
	if not _loaded:
		if FileAccess.file_exists(PATH):
			_cache = JSON.parse_string(FileAccess.get_file_as_string(PATH)).get("tunnels", [])
		_loaded = true
	_load_lock.unlock()
	return _cache

## Tunnel containing chainage s, widened by `margin` at both ends.
static func at(s: float, margin: float = 0.0) -> Dictionary:
	for t in all():
		if s >= t.start - margin and s <= t.end + margin: return t
	return {}

## Ground height over a bore (null-safe: returns `ground` outside tunnels).
static func cover(ground: float, natural: float, formation: float, s: float, distance: float) -> float:
	var t := at(s)
	if t.is_empty() or s < t.start + SETBACK or s > t.end - SETBACK: return ground
	var hw := width(t)
	var roof := maxf(natural, formation + maxf(COVER, crown(t) + 2.0))
	return maxf(ground, lerpf(roof, natural, smoothstep(hw + 4.0, hw + 20.0, distance)))

## True where a terrain cell would cut through the bore: the cell is left out.
## Only the short ramp up to full cover behind each portal is affected.
static func hole(geo, x: float, z: float, lowest: float) -> bool:
	var inside := false
	for box in _boxes:
		if box.has_point(Vector2(x, z)): inside = true; break
	if not inside: return false
	var rail: Dictionary = geo.nearest_rail(x, z)
	var t := at(rail.s)
	if t.is_empty(): return false
	return rail.distance < width(t) + 2.5 and lowest < rail.height - .15 + crown(t) + .6

## Godot treats clockwise winding (seen from the normal side) as front-facing.
static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, normal: Vector3) -> void:
	_tri(st, a, b, c, normal); _tri(st, a, c, d, normal)

static func _tri(st: SurfaceTool, p0: Vector3, p1: Vector3, p2: Vector3, normal: Vector3, uv := [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]) -> void:
	var pts := [p0, p1, p2]; var order := [0, 1, 2]
	if (p1 - p0).cross(p2 - p0).dot(normal) > 0: order = [0, 2, 1]
	for k in order:
		st.set_normal(normal); st.set_uv(uv[k]); st.add_vertex(pts[k])

# --- presentation -------------------------------------------------------------

## Builds every tunnel as Node3D children of `parent`; returns [{node, origin}].
static func build(world, parent: Node3D, coordinate_origin: Vector3, geo = null) -> Array:
	var built := []
	for t in all():
		preload("res://game/start_screen.gd").beat()
		var samples := _centreline(world, t.start, t.end)
		if samples.size() < 2: continue
		var anchor: Vector3 = samples[0].p
		# One bore per line: wider where two running tracks pass through together.
		var mid: Dictionary = samples[samples.size() / 2]
		var spread := 0.0
		for v in mid.tracks: spread = maxf(spread, absf(v))
		t["tracks"] = mid.tracks; t["half_width"] = HALF_WIDTH + spread
		var box := Rect2(Vector2(anchor.x, anchor.z), Vector2.ZERO)
		for sample in samples: box = box.expand(Vector2(sample.p.x, sample.p.z))
		_boxes.append(box.grow(width(t) + 12.0))
		var line := PackedVector3Array()
		for sample in samples: line.append(sample.p)
		bores[str(t.id)] = {box = box.grow(width(t)), line = line, half = width(t)}
		var node := Node3D.new(); node.name = "Tunnel_" + str(t.id)
		node.position = anchor - coordinate_origin
		var lining := StandardMaterial3D.new()
		lining.albedo_color = Color(.42, .40, .37); lining.roughness = .96
		# Reuse the registered CC0 concrete/laterite textures (docs/assets.md).
		lining.albedo_texture = _texture("brushed_concrete", "diff")
		lining.normal_enabled = true; lining.normal_texture = _texture("brushed_concrete", "nor_gl")
		lining.cull_mode = BaseMaterial3D.CULL_DISABLED
		# Coursed laterite-block headwall; dressed grey stone arch ring and pilasters.
		var masonry := _masonry(Color(.80, .50, .36), Vector2(.6, .3), .24)
		var dressing := _masonry(Color(.62, .60, .56), Vector2(.9, .45), .12)
		var overgrown := StandardMaterial3D.new(); overgrown.albedo_color = Color(.33, .36, .20); overgrown.roughness = 1.0
		overgrown.albedo_texture = lining.albedo_texture; overgrown.uv1_triplanar = true; overgrown.uv1_scale = Vector3.ONE * .2
		preload("res://game/weather_soak.gd").add(overgrown, .8)
		var tube := MeshInstance3D.new(); tube.name = "Bore"
		tube.mesh = _bore(samples, anchor, width(t)); tube.material_override = lining
		tube.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
		node.add_child(tube)
		for end in [0, samples.size() - 1]:
			var portal := MeshInstance3D.new(); portal.name = "Portal_%d" % end
			var outward: Vector3 = -samples[0].f if end == 0 else samples[-1].f
			# The headwall closes the whole approach cutting: as wide and tall as the cut.
			var p: Vector3 = samples[end].p
			var depth := COVER
			if geo != null: depth = maxf(maxf(COVER, crown(t) + 2.0), geo.height_at(p.x, p.z) - (p.y - .15) + .5)
			const Earthworks := preload("res://game/geographic_earthworks.gd")
			# Span the cutting that actually exists here; in open ground only the bore.
			var natural: float = geo.height_at(p.x, p.z) if geo != null else p.y
			var cut := natural - (p.y - .15)
			var wide := width(t) + 3.0
			if cut > 1.5: wide = maxf(wide, 14.0 + Earthworks.reach(natural, p.y - .15) + 3.0)
			portal.mesh = _portal(p - anchor, samples[end].r, outward, wide, depth, width(t), natural - p.y)
			portal.set_surface_override_material(0, masonry)
			if portal.mesh.get_surface_count() > 1: portal.set_surface_override_material(1, dressing)
			if portal.mesh.get_surface_count() > 2: portal.set_surface_override_material(2, overgrown)
			node.add_child(portal)
		var hangers := MeshInstance3D.new(); hangers.name = "Hangers"
		hangers.mesh = _hangers(samples, anchor, t)
		var metal := StandardMaterial3D.new(); metal.albedo_color = Color(.25, .26, .27); metal.metallic = .6; metal.roughness = .5
		hangers.material_override = metal
		node.add_child(hangers)
		parent.add_child(node)
		built.append({node = node, origin = anchor})
	return built

static func _masonry(tint: Color, block: Vector2, variation: float) -> ShaderMaterial:
	var m := ShaderMaterial.new(); m.shader = preload("res://game/shaders/tunnel_masonry.gdshader")
	m.set_shader_parameter("detail_albedo", _texture("red_laterite_soil_stones", "diff"))
	m.set_shader_parameter("detail_normal", _texture("red_laterite_soil_stones", "nor_gl"))
	m.set_shader_parameter("tint", Vector3(tint.r, tint.g, tint.b))
	m.set_shader_parameter("block", block); m.set_shader_parameter("variation", variation)
	return m

static func _texture(name: String, map: String) -> Texture2D:
	for ext in ["jpg", "png"]:
		for folder in ["res://assets/polyhaven/%s/" % name, "res://assets/textures/%s/" % name]:
			var path: String = folder + "%s_%s_2k.%s" % [name, map, ext]
			if ResourceLoader.exists(path): return load(path)
			path = folder + "%s_%s_1k.%s" % [name, map, ext]
			if ResourceLoader.exists(path): return load(path)
	return null

static func _centreline(world, start: float, end: float) -> Array:
	var out := []
	var s := start
	while s <= end + .01:
		var id := ""; var lateral := INF
		for eid: String in world.graph.edges:
			if "_DEPOT_" in eid: continue
			var e: Dictionary = world.graph.edges[eid]
			if s < minf(e.chainage_start, e.chainage_end) or s > maxf(e.chainage_start, e.chainage_end): continue
			if absf(e.lateral) < lateral: lateral = absf(e.lateral); id = eid
		if id != "":
			var e: Dictionary = world.graph.edges[id]
			var along: float = (s - e.chainage_start) / (e.chainage_end - e.chainage_start) * e.length
			var p: Vector3 = world.graph.position(id, along)
			# Double line: centre the bore between the running tracks.
			var others: Array[Vector3] = [p]
			for eid: String in world.graph.edges:
				if eid == id or "_DEPOT_" in eid: continue
				var o: Dictionary = world.graph.edges[eid]
				if s < minf(o.chainage_start, o.chainage_end) or s > maxf(o.chainage_start, o.chainage_end): continue
				var q: Vector3 = world.graph.position(eid, (s - o.chainage_start) / (o.chainage_end - o.chainage_start) * o.length)
				if Vector2(q.x - p.x, q.z - p.z).length() < 9.0: others.append(q)
			var centre := Vector3.ZERO
			for q in others: centre += q
			p = centre / others.size()
			var f0: Vector3 = world.graph.tangent(id, along, 1); f0.y = 0; f0 = f0.normalized()
			var r0 := f0.cross(Vector3.UP).normalized()
			var tracks: Array = []
			for q in others: tracks.append((q - p).dot(r0))
			var f: Vector3 = world.graph.tangent(id, along, 1 if e.chainage_end > e.chainage_start else -1)
			f.y = 0; f = f.normalized()
			var r := f.cross(Vector3.UP).normalized()
			if r.dot(r0) < 0: tracks = tracks.map(func(v): return -v)
			out.append({s = s, p = p, f = f, r = r, tracks = tracks})
		s += 4.0
	return out

## Cross-section around the formation (x lateral, y above rail head).
static func _profile(hw: float = HALF_WIDTH) -> PackedVector2Array:
	var pts := PackedVector2Array()
	pts.append(Vector2(-hw, -.7))
	pts.append(Vector2(-hw, SPRING))
	for i in range(1, 12):
		var a := PI - PI * i / 12.0
		pts.append(Vector2(cos(a) * hw, SPRING + sin(a) * hw * .95))
	pts.append(Vector2(hw, SPRING))
	pts.append(Vector2(hw, -.7))
	return pts

static func _inward(v: Vector2, right: Vector3) -> Vector3:
	if v.y <= SPRING: return -right * signf(v.x)
	return (-(right * v.x) + Vector3.UP * (SPRING - v.y)).normalized()

## Distance around the lining from the left foot (texture coordinate).
static func _around(profile: PackedVector2Array, j: int) -> float:
	var d := 0.0
	for i in j: d += profile[i].distance_to(profile[i + 1])
	return d

static func _bore(samples: Array, anchor: Vector3, hw: float = HALF_WIDTH) -> ArrayMesh:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var profile := _profile(hw)
	for i in samples.size() - 1:
		var a: Dictionary = samples[i]; var b: Dictionary = samples[i + 1]
		for j in profile.size() - 1:
			var corners: Array = [a.p + a.r * profile[j].x + Vector3.UP * profile[j].y,
				b.p + b.r * profile[j].x + Vector3.UP * profile[j].y,
				b.p + b.r * profile[j + 1].x + Vector3.UP * profile[j + 1].y,
				a.p + a.r * profile[j + 1].x + Vector3.UP * profile[j + 1].y]
			# Smooth per-vertex normals: walls face across, the arch faces its centre.
			var normals := [_inward(profile[j], a.r), _inward(profile[j], b.r), _inward(profile[j + 1], b.r), _inward(profile[j + 1], a.r)]
			var around := [_around(profile, j), _around(profile, j), _around(profile, j + 1), _around(profile, j + 1)]
			for k in [0, 2, 1, 0, 3, 2]: # clockwise from inside the bore
				st.set_normal(normals[k])
				st.set_uv(Vector2((i + (1 if k in [1, 2] else 0)) * 4.0, around[k]) / 2.5)
				st.add_vertex(corners[k] - anchor)
	return st.commit()

## Laterite-masonry headwall with the bore opening, plus a coping course.
## The opening meets the bottom edge, so the wall is one U-shaped polygon.
static func _portal(at: Vector3, right: Vector3, outward: Vector3, wide: float = 11.0, depth: float = COVER, hw: float = HALF_WIDTH, land: float = COVER) -> ArrayMesh:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var profile := _profile(hw)
	var top := depth + 1.0
	var outline := PackedVector2Array([Vector2(-wide, -.7), Vector2(-wide, top), Vector2(wide, top), Vector2(wide, -.7)])
	for j in range(profile.size() - 1, -1, -1): outline.append(profile[j])
	var tris := Geometry2D.triangulate_polygon(outline)
	var place := func(v: Vector2, depth: float) -> Vector3: return at + right * v.x + Vector3.UP * v.y - outward * depth
	for face in [0.0, 1.2]:
		var normal := outward if face == 0.0 else -outward
		for i in range(0, tris.size(), 3):
			var tri := [outline[tris[i]], outline[tris[i + 1]], outline[tris[i + 2]]]
			_tri(st, place.call(tri[0], face), place.call(tri[1], face), place.call(tri[2], face), normal, [tri[0] / 2.0, tri[1] / 2.0, tri[2] / 2.0])
	# Coping.
	var l: Vector3 = place.call(Vector2(-(wide + .4), top), -.35)
	var r: Vector3 = place.call(Vector2(wide + .4, top), -.35)
	var up := Vector3.UP * .6
	_quad(st, l, r, r + up, l + up, outward)
	var back := -outward * SLAB
	_quad(st, l + up, r + up, r + up + back * .16, l + up + back * .16, Vector3.UP)
	# (Its underside and its back: from the track the sky showed in a slit between it and the wall.)
	_quad(st, l, r, r + back * .16, l + back * .16, Vector3.DOWN)
	_quad(st, l + back * .16, r + back * .16, r + up + back * .16, l + up + back * .16, -outward)
	var mesh := st.commit()
	# Dressed-stone arch ring and pilasters framing the opening (second surface).
	var ring := SurfaceTool.new(); ring.begin(Mesh.PRIMITIVE_TRIANGLES)
	var band := 0.9; var proud := .28
	var outer_profile := _profile(hw + band)
	for j in profile.size() - 1:
		var a: Vector3 = place.call(profile[j], -proud); var b: Vector3 = place.call(profile[j + 1], -proud)
		var c: Vector3 = place.call(outer_profile[j + 1], -proud); var d: Vector3 = place.call(outer_profile[j], -proud)
		_quad(ring, a, b, c, d, outward)
		_quad(ring, place.call(profile[j], 0.0), place.call(profile[j + 1], 0.0), b, a, (Vector3.UP * (profile[j].y - SPRING) + right * profile[j].x).normalized() * -1.0)
	for side in [-1.0, 1.0]:
		var x0: float = side * (wide - 1.2); var x1: float = side * (wide - .2)
		var lo := -.7; var hi := top
		_quad(ring, place.call(Vector2(x0, lo), -proud), place.call(Vector2(x1, lo), -proud), place.call(Vector2(x1, hi), -proud), place.call(Vector2(x0, hi), -proud), outward)
		_quad(ring, place.call(Vector2(x0, lo), 0.0), place.call(Vector2(x0, lo), -proud), place.call(Vector2(x0, hi), -proud), place.call(Vector2(x0, hi), 0.0), right * -side)
	ring.commit(mesh)
	# A roof running back from the wall over the whole cutting, a little under the land: it hides the opening left
	# in the terrain where the hill rises to full cover, and a road over the mouth lies on top of it.
	var roof := SurfaceTool.new(); roof.begin(Mesh.PRIMITIVE_TRIANGLES)
	var high := maxf(land - .35, SPRING + hw * .95 + .6)
	var sl: Vector3 = place.call(Vector2(-(wide - .3), high), 1.2); var sr: Vector3 = place.call(Vector2(wide - .3, high), 1.2)
	back = -outward * (SLAB + 4.0)
	_quad(roof, sl, sr, sr + back, sl + back, Vector3.UP)
	for side in [sl, sr]:
		_quad(roof, side, side + back, side + back - Vector3.UP * 2.5, side - Vector3.UP * 2.5, (side - (sl + sr) * .5).normalized())
	return roof.commit(mesh)


## Drop hangers from the crown to the contact wire, replacing masts.
static func _hangers(samples: Array, anchor: Vector3, t: Dictionary) -> ArrayMesh:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in range(ceili(t.start / ROW), floori(t.end / ROW) + 1):
		var s := k * ROW
		var best: Dictionary = samples[0]
		for sample in samples:
			if absf(sample.s - s) < absf(best.s - s): best = sample
		for offset in t.get("tracks", [0.0]):
			_hanger(st, best.p + best.r * offset, best.p + best.r * offset * .5 + Vector3.UP * (SPRING + width(t) * .9), best.f, anchor)
	return st.commit()

static func _hanger(st: SurfaceTool, contact: Vector3, roof: Vector3, forward: Vector3, anchor: Vector3) -> void:
	var foot: Vector3 = contact + Vector3.UP * 5.6
	for side in [Vector3.RIGHT, Vector3.FORWARD]:
		var w: Vector3 = side * .06
		for q in [[roof - w, foot - w, foot + w, roof + w]]:
			for idx in [0, 1, 2, 0, 2, 3, 0, 2, 1, 0, 3, 2]:
				st.set_normal(forward); st.add_vertex(q[idx] - anchor)
