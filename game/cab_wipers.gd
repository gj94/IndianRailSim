extends RefCounted
## The wipers of a cab (presentation only): the model's own wiper arms where it has them, else
## plain arms of steel and rubber, one to a pane.
##
## The cab models carry their wipers as part of the body (in a pose halfway up the glass, not
## parked). find() picks them out of what game/cab_glass.gd found just outside the windscreen:
## thin, long, slanting parts lying on the glass, grouped by touching ends, the pivot at the
## lowest end. Each wiper's sweep is the range of angles over which its blade stays on the glass
## (at most 115 degrees), parked at the end nearer the horizontal. attach() takes those parts
## off the body (the body surface is drawn again without them, as game/stone_guards.gd does)
## and puts them on a pivot that turns about the glass normal.
const CabGlass := preload("res://game/cab_glass.gd")
const MAX_SWEEP := deg_to_rad(115.0)
const MARGIN := deg_to_rad(3.0)

static var _hidden: ShaderMaterial
static var _plain_arm: StandardMaterial3D
static var _plain_rubber: StandardMaterial3D

## Wipers for a windscreen analysed by CabGlass.analyse(): an Array of
## {pivot: Vector2, r0, r1, model_angle, park, far, parts: [component dicts], plain: bool}.
static func find(glass: Dictionary) -> Array:
	var parts := []
	for c: Dictionary in glass.get("outside", []):
		var depth := (float(c.lo.z) + float(c.hi.z)) * 0.5
		var slant := absf(float(c.angle))
		if c.tris >= 6 and c.length >= 0.15 and c.width <= 0.07 and depth > 0.0 and depth < 0.085 and slant > 12.0 and slant < 84.0:
			parts.append(c)
	# Group parts that touch (an arm, its blade, the blade's spine).
	var group := range(parts.size())
	for i in parts.size():
		for j in range(i + 1, parts.size()):
			# A blade along its arm may lie a few centimetres off it.
			var parallel: bool = absf(Vector2(parts[i].dir).dot(parts[j].dir)) > 0.97
			if _gap(parts[i], parts[j]) < (0.08 if parallel else 0.03):
				var gi: int = group[i]; var gj: int = group[j]
				for k in group.size(): if group[k] == gj: group[k] = gi
	var wipers := []
	for root in _unique(group):
		var members := []
		for k in parts.size(): if group[k] == root: members.append(parts[k])
		# The pivot: the lowest end of the assembly.
		var pivot := Vector2(INF, INF)
		for m: Dictionary in members:
			for e: Vector2 in _ends(m):
				if e.y < pivot.y: pivot = e
		var reach := 0.0
		for m: Dictionary in members:
			for e: Vector2 in _ends(m): reach = maxf(reach, (e - pivot).length())
		if reach < 0.25: continue
		# The blade: the rubber, else the longest part; its far end is the tip.
		var blade: Dictionary = members[0]
		for m: Dictionary in members:
			var rubber := "rubber" in str(m.material).to_lower() or "epdm" in str(m.material).to_lower()
			var blade_rubber := "rubber" in str(blade.material).to_lower() or "epdm" in str(blade.material).to_lower()
			if (rubber and not blade_rubber) or (rubber == blade_rubber and m.length > blade.length): blade = m
		var ends := _ends(blade)
		var tip: Vector2 = ends[0] if (ends[0] - pivot).length() > (ends[1] - pivot).length() else ends[1]
		var near: Vector2 = ends[1] if tip == ends[0] else ends[0]
		var r1 := (tip - pivot).length()
		var r0 := (near - pivot).length()
		var phi := wrapf((near - pivot).angle() - (tip - pivot).angle(), -PI, PI) if r0 > 0.05 else 0.0
		r0 = maxf(r0, r1 * 0.22)
		# Small fittings at the pivot (spindle nut, cap) turn with it.
		for c: Dictionary in glass.get("outside", []):
			if c in members or c.tris < 4 or c.length > 0.09: continue
			if (Vector2(c.centre) - pivot).length() < 0.045 and (float(c.lo.z) + float(c.hi.z)) * 0.5 > -0.005:
				members.append(c)
		var w := _sweep(glass, pivot, r0, r1, phi, (tip - pivot).angle())
		if w.is_empty(): continue
		w.parts = members
		w.plain = false
		wipers.append(w)
	if wipers.is_empty():
		for pane: Dictionary in glass.panes:
			var width: float = pane.x1 - pane.x0
			var height: float = pane.y1 - pane.y0
			var pivot := Vector2(pane.x0 + width * 0.5, pane.y0 - 0.03)
			var reach := minf(height * 0.92, width * 0.47)
			var w := _sweep(glass, pivot, reach * 0.26, reach, 0.0, PI * 0.5)
			if w.is_empty(): continue
			w.parts = []
			w.plain = true
			wipers.append(w)
	wipers.sort_custom(func(p, q): return p.pivot.x < q.pivot.x)
	return wipers

static func _ends(part: Dictionary) -> Array:
	var c: Vector2 = part.centre
	var d: Vector2 = part.dir
	var half := float(part.length) * 0.5
	return [c - d * half, c + d * half]

static func _unique(values: Array) -> Array:
	var seen := []
	for v in values: if not v in seen: seen.append(v)
	return seen

## Closest distance between two parts, as segments (a blade clipped on halfway along its arm
## touches it).
static func _gap(p: Dictionary, q: Dictionary) -> float:
	var a: Array = _ends(p)
	var b: Array = _ends(q)
	return minf(minf(_to_segment(a[0], b[0], b[1]), _to_segment(a[1], b[0], b[1])),
		minf(_to_segment(b[0], a[0], a[1]), _to_segment(b[1], a[0], a[1])))

static func _to_segment(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 1e-9), 0.0, 1.0)
	return (a + ab * t - p).length()

## Angle of the blade at distance `rho` from the pivot, relative to the tip's: a blade set at
## an angle to its arm trails (or leads) the tip, most at its near end.
static func blade_offset(w: Dictionary, rho: float) -> float:
	var span: float = float(w.r1) - float(w.r0)
	if span <= 0.0: return 0.0
	return float(w.get("phi", 0.0)) * clampf((float(w.r1) - rho) / span, 0.0, 1.0)

## The angles a blade of this reach can sweep from `start` staying on the glass.
static func _sweep(glass: Dictionary, pivot: Vector2, r0: float, r1: float, phi: float, start: float) -> Dictionary:
	var w := {pivot = pivot, r0 = r0, r1 = r1, phi = phi}
	var ok := func(angle: float) -> bool:
		for f: float in [0.0, 0.5, 1.0]:
			var rho := lerpf(r0, r1, f)
			var a := angle + blade_offset(w, rho)
			var p: Vector2 = pivot + Vector2(cos(a), sin(a)) * rho * (0.97 if f == 1.0 else 1.0)
			if CabGlass.glass_at(glass, p.x, p.y).y < 0.5: return false
		return true
	var model_pose := start
	if not ok.call(start):
		# The pose in the model may sit over the frame: look for glass nearby (the arm still
		# turns from where the model has it).
		var found := false
		for k in range(1, 40):
			for s: int in [1, -1]:
				if not found and ok.call(start + s * k * deg_to_rad(2.0)):
					start += s * k * deg_to_rad(2.0); found = true
		if not found: return {}
	# Pivots sit at the bottom: blades sweep the glass above them, never below the horizontal.
	start = clampf(start, deg_to_rad(-4.0), deg_to_rad(184.0))
	var lo := start
	var hi := start
	var step := deg_to_rad(1.0)
	while hi < deg_to_rad(184.0) and ok.call(hi + step): hi += step
	while lo > deg_to_rad(-4.0) and ok.call(lo - step): lo -= step
	lo += MARGIN; hi -= MARGIN
	if hi - lo < deg_to_rad(30.0): return {}
	# Park at the end nearer the horizontal (the bottom of the glass).
	var park := lo if absf(sin(lo)) < absf(sin(hi)) else hi
	var far := hi if park == lo else lo
	if absf(far - park) > MAX_SWEEP: far = park + signf(far - park) * MAX_SWEEP
	w.park = park; w.far = far; w.model_angle = model_pose
	return w

## Puts the wipers on turning pivots under `model`. Returns the nodes to turn, one per wiper,
## and remembers what it changed so release() can put it back.
static func attach(model: Node3D, glass: Dictionary, wipers: Array, holder: Node3D) -> Array:
	var frame: Transform3D = glass.frame
	var pivots := []
	var hidden := []
	# Surfaces to draw again without the wiper triangles.
	var cut := {}
	for w: Dictionary in wipers:
		for part: Dictionary in w.parts:
			var key: String = str(part.mesh.get_instance_id()) + ":" + str(part.surface)
			if not cut.has(key): cut[key] = {mesh = part.mesh, surface = part.surface, triangles = PackedInt32Array()}
			cut[key].triangles.append_array(part.triangles)
	for key: String in cut:
		var entry: Dictionary = cut[key]
		var mesh: MeshInstance3D = entry.mesh
		var s: int = entry.surface
		var material: Material = mesh.get_active_material(s)
		var copy := MeshInstance3D.new()
		copy.name = "WiperlessSurface%d" % s
		copy.mesh = _without(mesh.mesh, s, entry.triangles)
		copy.material_override = material
		copy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		copy.layers = mesh.layers
		mesh.add_child(copy)
		hidden.append({mesh = mesh, surface = s, before = mesh.get_surface_override_material(s), copy = copy})
		mesh.set_surface_override_material(s, _hide())
	for w: Dictionary in wipers:
		var pivot_model := frame * Vector3(w.pivot.x, w.pivot.y, CabGlass.glass_at(glass, w.pivot.x, w.pivot.y).x)
		var node := Node3D.new()
		node.name = "Wiper"
		node.transform = Transform3D(frame.basis, pivot_model)
		holder.add_child(node)
		var turn := Node3D.new()
		turn.name = "Arm"
		node.add_child(turn)
		if w.plain:
			_plain_arm_mesh(turn, w, glass)
		else:
			var to_pivot := node.transform.affine_inverse()
			for part: Dictionary in w.parts:
				var mesh: MeshInstance3D = part.mesh
				var piece := MeshInstance3D.new()
				# The triangles stay in their own mesh's space (the authored shaders work out
				# heights and cut-outs from it: moved, a blade lit up as a ceiling lamp at night);
				# the piece is placed where the mesh is, relative to the pivot.
				piece.mesh = _only(mesh.mesh, part.surface, part.triangles, Transform3D.IDENTITY)
				piece.transform = to_pivot * CabGlass.to_root(model, mesh)
				piece.material_override = mesh.get_active_material(part.surface) if not hidden.any(func(h): return h.mesh == mesh and h.surface == part.surface) else _material_before(hidden, mesh, part.surface)
				piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				turn.add_child(piece)
		pivots.append(turn)
	holder.set_meta("wiper_hidden", hidden)
	return pivots

static func _material_before(hidden: Array, mesh: MeshInstance3D, surface: int) -> Material:
	for h: Dictionary in hidden:
		if h.mesh == mesh and h.surface == surface: return (h.copy as MeshInstance3D).material_override
	return mesh.get_active_material(surface)

## Puts the body back as it was.
static func release(holder: Node3D) -> void:
	for h: Dictionary in holder.get_meta("wiper_hidden", []):
		if is_instance_valid(h.mesh):
			(h.mesh as MeshInstance3D).set_surface_override_material(h.surface, h.before)
		if is_instance_valid(h.copy): (h.copy as Node).queue_free()
	holder.set_meta("wiper_hidden", [])

## The wiper's angle (radians in the glass frame) at sweep 0..1, and the turn from its pose in the model.
static func angle(w: Dictionary, sweep: float) -> float:
	return lerpf(float(w.park), float(w.far), sweep)

static var _without_cache := {}
static func _without(mesh: Mesh, surface: int, triangles: PackedInt32Array) -> ArrayMesh:
	var key := "%d:%d:%d" % [mesh.get_instance_id(), surface, triangles.size()]
	if _without_cache.has(key): return _without_cache[key]
	var arrays := mesh.surface_get_arrays(surface)
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var drop := {}
	for t in triangles: drop[t] = true
	var kept := PackedInt32Array()
	for t in idx.size() / 3:
		if drop.has(t): continue
		kept.append(idx[t * 3]); kept.append(idx[t * 3 + 1]); kept.append(idx[t * 3 + 2])
	arrays[Mesh.ARRAY_INDEX] = kept
	var result := ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, _custom_flags(mesh, surface))
	_without_cache[key] = result
	return result

## The custom-array formats of a surface, which add_surface_from_arrays needs to be told.
static func _custom_flags(mesh: Mesh, surface: int) -> int:
	var format: int = mesh.surface_get_format(surface)
	var mask := 0
	for c in 4:
		mask |= Mesh.ARRAY_FORMAT_CUSTOM_MASK << (Mesh.ARRAY_FORMAT_CUSTOM_BASE + c * Mesh.ARRAY_FORMAT_CUSTOM_BITS)
	return format & mask

## Just these triangles, moved into the pivot's frame (every vertex attribute kept).
static func _only(mesh: Mesh, surface: int, triangles: PackedInt32Array, xf: Transform3D) -> ArrayMesh:
	var arrays := mesh.surface_get_arrays(surface)
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var count := verts.size()
	var remap := {}
	var order := PackedInt32Array()
	var i2 := PackedInt32Array()
	for t in triangles:
		for k in 3:
			var v := idx[t * 3 + k]
			if not remap.has(v):
				remap[v] = order.size()
				order.append(v)
			i2.append(remap[v])
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	for a in Mesh.ARRAY_MAX:
		if a == Mesh.ARRAY_INDEX or arrays[a] == null: continue
		out[a] = _pick(arrays[a], order, count)
	var v2: PackedVector3Array = out[Mesh.ARRAY_VERTEX]
	for i in v2.size(): v2[i] = xf * v2[i]
	out[Mesh.ARRAY_VERTEX] = v2
	if out[Mesh.ARRAY_NORMAL] != null:
		var n2: PackedVector3Array = out[Mesh.ARRAY_NORMAL]
		for i in n2.size(): n2[i] = (xf.basis * n2[i]).normalized()
		out[Mesh.ARRAY_NORMAL] = n2
	if out[Mesh.ARRAY_TANGENT] != null:
		var t2: PackedFloat32Array = out[Mesh.ARRAY_TANGENT]
		for i in t2.size() / 4:
			var tv := (xf.basis * Vector3(t2[i * 4], t2[i * 4 + 1], t2[i * 4 + 2])).normalized()
			t2[i * 4] = tv.x; t2[i * 4 + 1] = tv.y; t2[i * 4 + 2] = tv.z
		out[Mesh.ARRAY_TANGENT] = t2
	out[Mesh.ARRAY_INDEX] = i2
	var result := ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out, [], {}, _custom_flags(mesh, surface))
	return result

## The elements of a per-vertex array for the vertices in `order`.
static func _pick(array, order: PackedInt32Array, count: int):
	var size: int = array.size()
	var per := size / maxi(count, 1)
	var result = array.duplicate()
	result.resize(order.size() * per)
	for i in order.size():
		for k in per:
			result[i * per + k] = array[order[i] * per + k]
	return result

static func _hide() -> ShaderMaterial:
	if _hidden == null:
		var shader := Shader.new()
		shader.code = "shader_type spatial;\nrender_mode unshaded, shadows_disabled;\nvoid vertex() { POSITION = vec4(2.0, 2.0, 2.0, 1.0); }\nvoid fragment() { discard; }\n"
		_hidden = ShaderMaterial.new()
		_hidden.shader = shader
	return _hidden

## A plain wiper where the model has none: a steel arm on a spindle and a rubber blade with
## its spine, lying a centimetre and a half off the glass. Built along +x (angle 0).
static func _plain_arm_mesh(turn: Node3D, w: Dictionary, glass: Dictionary) -> void:
	if _plain_arm == null:
		_plain_arm = StandardMaterial3D.new()
		_plain_arm.albedo_color = Color(0.045, 0.05, 0.055)
		_plain_arm.metallic = 0.55
		_plain_arm.roughness = 0.42
		_plain_rubber = StandardMaterial3D.new()
		_plain_rubber.albedo_color = Color(0.02, 0.02, 0.022)
		_plain_rubber.roughness = 0.75
	var reach: float = w.r1
	var parts := [
		[Vector3(reach * 0.5, 0, 0.022), Vector3(reach, 0.012, 0.008), _plain_arm],
		[Vector3((w.r0 + reach) * 0.5, 0, 0.011), Vector3(reach - w.r0, 0.018, 0.012), _plain_arm],
		[Vector3((w.r0 + reach) * 0.5, 0, 0.004), Vector3(reach - w.r0, 0.006, 0.008), _plain_rubber],
		[Vector3(0, 0, 0.018), Vector3(0.045, 0.045, 0.03), _plain_arm]]
	for p in parts:
		var box := BoxMesh.new()
		box.size = p[1]
		var mi := MeshInstance3D.new()
		mi.mesh = box
		mi.position = p[0]
		mi.material_override = p[2]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		turn.add_child(mi)
