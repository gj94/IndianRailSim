extends RefCounted
## The wipers of a cab (presentation only): the model's own wiper arms where it has them, else
## plain arms of steel and rubber, one to a pane.
##
## The cab models carry their wipers as part of the body (in a pose halfway up the glass, not
## parked). find() picks them out of what game/cab_glass.gd found just outside the windscreen:
## thin, long, slanting parts lying on the glass, grouped by touching ends, the pivot at the
## lowest end. Each wiper's sweep is the range of angles over which its blade stays on the glass
## (at most 115 degrees), parked at the end nearer the horizontal, unless the model has the arm
## resting at the other end. Two blades on one glass whose sweeps would meet (the Vande Bharat's)
## turn in tandem, parallel, resting leaning left (_pair_up). attach() takes those parts
## off the body (the body surface is drawn again without them, as game/stone_guards.gd does)
## and puts them on a pivot that turns about the glass normal.
const CabGlass := preload("res://game/cab_glass.gd")
const MAX_SWEEP := deg_to_rad(115.0)
const MARGIN := deg_to_rad(3.0)
## A model pose this close to an end of the sweep is the wiper at rest: it parks there.
const PARK_SNAP := deg_to_rad(10.0)
## Closest two blades on one glass may come (metres).
const CLEAR := 0.05
## Cabs whose own wipers are too short for their glass get new ones: plain steel arms and rubber
## blades sweeping most of the windscreen in tandem (the Vande Bharat's: the model's blades, 0.57 m
## of rubber, wiped only a band through the middle of a 2.2 m tall glass; the user, 7 December 2026:
## "the wiping rubber contact area should encompass the entire windscreen"). The model's own are
## still taken off the body. Pivots at these shares of the pane's width; the reach a share of the
## glass's height; the rubber from `from` of the reach out to the tip.
## (The Vande Bharat's layout, 8 December 2026: blades of 65 % of the glass's height, pivots at
## 45 % and 80 % of the pane, resting nearly flat to the left along the foot of the glass and
## sweeping 115 degrees to the right: 79 % of the glass and 88 % of its lower half, where the
## driver looks out. The blades of 95 % it had before could not lie lower than 124 degrees
## without leaving the glass, so they cleared its top and left the driver's own view wet.)
const LONG_BLADES := {"vb_dtc": {pivots = [.45, .80], reach = .65, from = .08}}

## Cabs whose wiper hangs from a spindle above a tall narrow window: a double arm carries an upright blade
## from side to side (the WDM-3A/3D, docs/cabs/wdm3.md). The model's own is a plain stick at the window's
## outer edge, where the blade rests; it is taken off the body and this one put in its place. The blade is
## turned about a point far above the glass, so that it stays within 5 degrees of upright; the arm goes with it.
## `edge`: the resting blade from the glass's edge; `blade`: its length; `radius`: from that far point to its
## middle; `spindle`: above the glass (metres).
const HUNG := {
	"ir_wdm3a": {edge = .045, blade = .56, radius = 1.5, spindle = .040},
	"ir_wdm3d": {edge = .045, blade = .56, radius = 1.5, spindle = .040},
	# From below: the spindle under the middle of a wide window, the blade at rest at the edge nearer the cab's middle,
	# right of what the driver looks at (the WDP-4s, docs/cabs/wdp4.md). The model's own lies slanting across the glass.
	"ir_wdp4": {edge = .060, blade = .66, radius = 6.0, spindle = .035, below = true},
	"ir_wdp4b": {edge = .060, blade = .66, radius = 6.0, spindle = .035, below = true},
	"ir_wdp4d": {edge = .060, blade = .66, radius = 6.0, spindle = .035, below = true},
}

static var _hidden: ShaderMaterial
static var _plain_arm: StandardMaterial3D
static var _plain_rubber: StandardMaterial3D

## Wipers for a windscreen analysed by CabGlass.analyse(): an Array of
## {pivot: Vector2, r0, r1, model_angle, park, far, parts: [component dicts], plain: bool}.
static func find(glass: Dictionary) -> Array:
	if HUNG.has(str(glass.get("key", ""))): return _hung(glass, HUNG[glass.key])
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
	_long_blades(glass, wipers)
	_pair_up(glass, wipers)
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

## The wiper of a cab listed in HUNG: one to a pane, at rest beside the pane's edge nearer the cab's side.
static func _hung(glass: Dictionary, spec: Dictionary) -> Array:
	var wipers := []
	var frame: Transform3D = glass.frame
	for pane: Dictionary in glass.panes:
		var middle := Vector2((pane.x0 + pane.x1) * .5, (pane.y0 + pane.y1) * .5)
		var most: float = (pane.x1 - pane.x0) * .5 - float(spec.edge)
		var turn := asin(most / float(spec.radius))
		# Which edge is the outer one: the driver's window and the assistant's are mirrored.
		var below: bool = spec.get("below", false)
		if (absf((frame * Vector3(pane.x0, 0, 0)).x) > absf((frame * Vector3(pane.x1, 0, 0)).x)) != below: turn = -turn
		var parts := []
		for c: Dictionary in glass.get("outside", []):
			var depth := (float(c.lo.z) + float(c.hi.z)) * .5
			var at: Vector2 = c.centre
			if below:
				var slant := absf(float(c.angle))
				if c.tris >= 6 and c.length >= .15 and c.width <= .07 and depth > 0.0 and depth < .085 and slant > 12.0 and slant < 84.0 and absf(at.x - middle.x) < most + .1: parts.append(c)
			elif c.width <= .07 and c.length >= .05 and depth > .01 and depth < .085 and absf(at.x - middle.x) > most - .05: parts.append(c)
		var half: float = float(spec.blade) * .5
		wipers.append({pivot = middle + Vector2(0, float(spec.radius)), r0 = float(spec.radius) - half, r1 = float(spec.radius) + half, phi = 0.0,
			park = -PI * .5 + turn, far = -PI * .5 - turn, model_angle = -PI * .5 + turn, parts = parts, plain = true,
			hung = Vector2(middle.x, pane.y0 - float(spec.spindle) if below else pane.y1 + float(spec.spindle))})
	return wipers

## New, longer wipers for a cab listed in LONG_BLADES (two of the model's found): plain arms at
## their own pivots, lifted clear of the curved glass under their sweep.
static func _long_blades(glass: Dictionary, wipers: Array) -> void:
	var spec = LONG_BLADES.get(str(glass.get("key", "")))
	if spec == null or wipers.size() != 2 or glass.panes.is_empty(): return
	var pane: Dictionary = glass.panes[0]
	for p: Dictionary in glass.panes:
		if (p.x1 - p.x0) * (p.y1 - p.y0) > (pane.x1 - pane.x0) * (pane.y1 - pane.y0): pane = p
	var width: float = pane.x1 - pane.x0
	var reach: float = float(glass.size.y) * float(spec.reach)
	for i in 2:
		var w: Dictionary = wipers[i]
		w.pivot = Vector2(pane.x0 + width * float(spec.pivots[i]), float(w.pivot.y))
		w.r1 = reach
		w.r0 = reach * float(spec.from)
		w.phi = 0.0
		w.plain = true
		w.park = PI * 0.5; w.far = PI * 0.5
		# Lift the straight arm clear of the glass wherever it may lie (the glass bulges).
		var base: float = CabGlass.glass_at(glass, w.pivot.x, w.pivot.y).x
		var lift := 0.0
		for k in range(10, 171, 10):
			for f: float in [.25, .5, .75, 1.0]:
				var p: Vector2 = w.pivot + Vector2(cos(deg_to_rad(float(k))), sin(deg_to_rad(float(k)))) * reach * f
				var hit: Vector2 = CabGlass.glass_at(glass, p.x, p.y)
				if hit.y >= 0.5: lift = maxf(lift, hit.x - base)
		w.lift = lift
	# Their sweep: tandem from the start (the long blades always reach across each other's way).
	if not _tandem(glass, wipers[0], wipers[1]):
		for w: Dictionary in wipers:
			var own := _sweep(glass, w.pivot, w.r0, w.r1, 0.0, PI * 0.5)
			if not own.is_empty(): w.park = own.park; w.far = own.far

## Wipers on one glass turn together (one sweep for all). Two whose blades would meet on the way
## (the Vande Bharat's: pivots either side of one wide glass, each reaching past its middle) are a
## tandem pair, as on the real train (the user's photo, 7 December 2026): both parallel at every
## moment, resting leaning left and sweeping to the right, so they never meet. Their tips may run
## out to the edge of the curved glass (the coverage grid holds its flatter middle). If no common
## sweep of 40 degrees is found, both stop short of each other instead (opposed, an unswept wedge
## between them).
static func _pair_up(glass: Dictionary, wipers: Array) -> void:
	for i in wipers.size():
		for j in range(i + 1, wipers.size()):
			var a: Dictionary = wipers[i]
			var b: Dictionary = wipers[j]
			var meet := false
			for k in range(0, 101):
				if blade_gap(a, angle(a, k / 100.0), b, angle(b, k / 100.0)) < CLEAR: meet = true; break
			if not meet or _tandem(glass, a, b): continue
			if blade_gap(a, float(a.park), b, float(b.park)) < CLEAR: continue
			var limit := 1.0
			for k in range(1, 101):
				if blade_gap(a, angle(a, k / 100.0), b, angle(b, k / 100.0)) < CLEAR:
					limit = (k - 1) / 100.0
					break
			for w: Dictionary in [a, b]: w.far = lerpf(float(w.park), float(w.far), limit)

## Makes `a` and `b` a tandem pair if a common sweep of 40 degrees or more keeps both blades on the
## glass (their near half on it, the tip within its outline): parked at the left end, sweeping right.
static func _tandem(glass: Dictionary, a: Dictionary, b: Dictionary) -> bool:
	var size: Vector2 = glass.size
	var on := func(w: Dictionary, at: float) -> bool:
		for f: float in [0.0, 0.5]:
			var rho := lerpf(float(w.r0), float(w.r1), f)
			var turned := at + blade_offset(w, rho)
			var p: Vector2 = w.pivot + Vector2(cos(turned), sin(turned)) * rho
			if CabGlass.glass_at(glass, p.x, p.y).y < 0.5: return false
		var tip: Vector2 = w.pivot + Vector2(cos(at), sin(at)) * float(w.r1)
		return tip.x > -0.02 and tip.x < size.x + 0.02 and tip.y > 0.0 and tip.y < size.y + 0.02
	var lo := INF
	var hi := -INF
	for k in range(0, 181):
		var at := deg_to_rad(float(k))
		if on.call(a, at) and on.call(b, at):
			lo = minf(lo, at); hi = maxf(hi, at)
	if hi - lo - 2.0 * MARGIN < deg_to_rad(40.0): return false
	hi -= MARGIN; lo = maxf(lo + MARGIN, hi - MAX_SWEEP)
	for k in range(0, 101):
		var at := lerpf(hi, lo, k / 100.0)
		var pa := {pivot = a.pivot, r0 = a.r0, r1 = a.r1, park = at, far = at}
		var pb := {pivot = b.pivot, r0 = b.r0, r1 = b.r1, park = at, far = at}
		if blade_gap(pa, at, pb, at) < CLEAR: return false
	for w: Dictionary in [a, b]:
		w.park = hi; w.far = lo; w.tandem = true
	return true

## How far apart two wipers' arms and blades are (metres, 0 where they cross), each at its angle.
static func blade_gap(a: Dictionary, angle_a: float, b: Dictionary, angle_b: float) -> float:
	var pa: Vector2 = a.pivot
	var pb: Vector2 = b.pivot
	var ta: Vector2 = pa + Vector2(cos(angle_a), sin(angle_a)) * float(a.r1)
	var tb: Vector2 = pb + Vector2(cos(angle_b), sin(angle_b)) * float(b.r1)
	if Geometry2D.segment_intersects_segment(pa, ta, pb, tb) != null: return 0.0
	return minf(minf(_to_segment(pa, pb, tb), _to_segment(ta, pb, tb)), minf(_to_segment(pb, pa, ta), _to_segment(tb, pa, ta)))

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
	# Park at the end nearer the horizontal (the bottom of the glass), unless the model has the
	# arm at the other end: then that is where it rests (the Vande Bharat's, nearly upright; parked
	# flat at the bottom its two long blades lay across each other).
	var park := lo if absf(sin(lo)) < absf(sin(hi)) else hi
	if absf(model_pose - lo) < PARK_SNAP: park = lo
	elif absf(model_pose - hi) < PARK_SNAP: park = hi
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
		if w.has("hung"):
			_hung_mesh(node, turn, w)
		elif w.plain:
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

## Stretches a plain blade is built of, each lying on the glass under it (conform).
const BLADE_SEGMENTS := 24

static func _plain_materials() -> void:
	if _plain_arm != null: return
	_plain_arm = StandardMaterial3D.new()
	_plain_arm.albedo_color = Color(0.045, 0.05, 0.055)
	_plain_arm.metallic = 0.55
	_plain_arm.roughness = 0.42
	_plain_rubber = StandardMaterial3D.new()
	_plain_rubber.albedo_color = Color(0.02, 0.02, 0.022)
	_plain_rubber.roughness = 0.75

## A hung wiper (HUNG): the blade turns with `turn`; the spindle and its two arms stand on `node`, and hang()
## points the arms at the blade. The wall stands 2 cm outside the glass: the arms pass over it.
static func _hung_mesh(node: Node3D, turn: Node3D, w: Dictionary) -> void:
	_plain_materials()
	var length: float = float(w.r1) - float(w.r0)
	var middle: float = (float(w.r0) + float(w.r1)) * .5
	turn.add_child(_box(Vector3(middle, 0, .004), Vector3(length, .006, .008), _plain_rubber))
	turn.add_child(_box(Vector3(middle, 0, .012), Vector3(length, .013, .010), _plain_arm))
	turn.add_child(_box(Vector3(middle, 0, .026), Vector3(.075, .022, .022), _plain_arm))
	var spindle: Vector2 = w.hung - w.pivot
	node.add_child(_box(Vector3(spindle.x, spindle.y + .010, .034), Vector3(.060, .040, .028), _plain_arm))
	var arms := []
	for row: Array in [[0.0, .014, .042], [.026, .008, .038]]:
		var arm := Node3D.new()
		arm.name = "Rod%d" % arms.size()
		arm.position = Vector3(spindle.x + row[0], spindle.y, row[2])
		arm.add_child(_box(Vector3(.5, 0, 0), Vector3(1.0, row[1], .007), _plain_arm))
		node.add_child(arm)
		arms.append(arm)
	turn.set_meta("hung_arms", arms)

static func _hang(turn: Node3D, w: Dictionary, angle: float) -> void:
	var held := Vector2.from_angle(angle) * (float(w.r0) + float(w.r1)) * .5
	var from: Vector2 = w.hung - w.pivot
	for arm: Node3D in turn.get_meta("hung_arms", []):
		var way := held - from      # (both rods the same way: they stay parallel)
		arm.rotation.z = way.angle()
		arm.scale.x = way.length()

## A plain wiper where the model has none: a steel arm on a spindle, held clear of the glass
## (lift), and a rubber blade with its spine in stretches that lie on the glass wherever the arm
## has turned it, as a flexible blade does on a curved windscreen. Built along +x (angle 0).
static func _plain_arm_mesh(turn: Node3D, w: Dictionary, glass: Dictionary) -> void:
	_plain_materials()
	var reach: float = w.r1
	var up: float = w.get("lift", 0.0)
	var parts := [
		[Vector3(reach * 0.5, 0, 0.022 + up), Vector3(reach, 0.012, 0.008), _plain_arm],
		[Vector3(0, 0, 0.018 + up * 0.5), Vector3(0.045, 0.045, 0.03 + up), _plain_arm]]
	for p in parts:
		turn.add_child(_box(p[0], p[1], p[2]))
	# The blade: spine and rubber in stretches, each set on the glass by conform().
	var length: float = reach - float(w.r0)
	var each := length / BLADE_SEGMENTS
	var segments := []
	for k in BLADE_SEGMENTS:
		var seg := Node3D.new()
		seg.name = "Blade%d" % k
		seg.position = Vector3(float(w.r0) + each * (k + 0.5), 0.0, up)
		# A hair longer than the stretch, so the joints never open.
		seg.add_child(_box(Vector3(0, 0, 0.011), Vector3(each * 1.04, 0.018, 0.012), _plain_arm))
		seg.add_child(_box(Vector3(0, 0, 0.004), Vector3(each * 1.04, 0.006, 0.008), _plain_rubber))
		turn.add_child(seg)
		segments.append(seg)
	turn.set_meta("blade_segments", segments)
	turn.set_meta("blade_base", CabGlass.glass_at(glass, w.pivot.x, w.pivot.y).x)

static func _box(at: Vector3, size: Vector3, material: Material) -> MeshInstance3D:
	var box := BoxMesh.new()
	box.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = box
	mi.position = at
	mi.material_override = material
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

## Sets each stretch of a plain blade on the glass under it, with the arm turned to `angle`
## (radians in the glass frame): the blade flexes to the curved glass; off the glass it carries
## on at the height of the last stretch that was on it.
static func conform(turn: Node3D, w: Dictionary, glass: Dictionary, angle: float) -> void:
	if w.has("hung"): _hang(turn, w, angle); return
	var segments: Array = turn.get_meta("blade_segments", [])
	if segments.is_empty(): return
	var base: float = turn.get_meta("blade_base", 0.0)
	var pivot: Vector2 = w.pivot
	var dir := Vector2(cos(angle), sin(angle))
	var z: float = w.get("lift", 0.0)
	for seg: Node3D in segments:
		var p := pivot + dir * seg.position.x
		var hit := CabGlass.glass_at(glass, p.x, p.y)
		if hit.y >= 0.5: z = hit.x - base
		seg.position.z = z
