extends RefCounted
## Luggage beside the waiting crowd (agent bags, 10 Dec 2026; docs/people.md "Luggage").
## The waiting-crowd plan (game/platform_crowd_plan.gd) gives every bag a place and a box,
## {s, across, size, colour}; the walker's navigation blocks exactly that box, so the plan is
## left as it is and only the look changes: inside each box stands one piece of real Indian
## railway luggage, chosen and tinted from the bag's own numbers (the same bag is always the
## same): a hard trolley case with its handle up, a jute shopping bag, a woven rice sack, a
## cloth bundle tied at the top, a plastic bucket with a steel tiffin carrier in it (upright
## boxes); a soft "airbag" duffel, a VIP-style case lying flat (some with a tiffin on top), a
## carton tied with coir rope, a painted steel trunk (low boxes).
##
## The models are made here in code (40-300 triangles each, vertex colours, no texture), once,
## on the main thread before the station builders start (prepare(), geographic_world.gd);
## builders only read the finished arrays. A station's bags are baked into one mesh per 24 m
## cell (one draw each, no shadow), with a shadow-only twin drawn within about 30 m.
## The shader (game/shaders/platform_luggage.gdshader) wets the bags that stand in the open.
## TRAIN_GAME_PLAIN_BAGS=1 draws the old boxes (station_furniture.gd luggage()).

const KINDS := ["trolley", "jute_bag", "rice_sack", "bundle", "bucket_tiffin", "airbag", "vip_flat", "carton", "trunk"]
## The two boxes the plan makes (x along the platform, y up, z across).
const UPRIGHT_BOX := Vector3(.42, .58, .24)
const FLAT_BOX := Vector3(.55, .30, .30)
## Kind index and weight, for each box.
const UPRIGHT_KINDS := [[0, 34], [1, 14], [2, 18], [3, 18], [4, 16]]
const FLAT_KINDS := [[5, 32], [6, 30], [7, 24], [8, 14]]
const TIFFIN := 9   # the template of a two-tier tiffin carrier set on a flat case
const CELL := 24.0
const DRAW_END := 110.0
const SHADOW_END := 30.0

const SUITCASE := [Color(.03,.05,.14), Color(.02,.02,.025), Color(.20,.03,.035), Color(.12,.12,.13), Color(.02,.09,.05), Color(.40,.04,.03), Color(.08,.03,.12), Color(.02,.12,.14)]
const DUFFEL := [Color(.42,.04,.04), Color(.03,.08,.35), Color(.02,.02,.025), Color(.10,.11,.04), Color(.20,.03,.04), Color(.55,.18,.02), Color(.05,.05,.07)]
const PRINT := [Color(.45,.04,.03), Color(.04,.25,.05), Color(.04,.08,.40), Color(.55,.35,.02)]
const CLOTH := [Color(.45,.10,.12), Color(.10,.20,.40), Color(.50,.40,.08), Color(.12,.28,.12), Color(.55,.45,.35), Color(.35,.06,.25), Color(.60,.58,.55)]
const PLASTIC := [Color(.03,.15,.55), Color(.55,.04,.03), Color(.06,.35,.08), Color(.70,.25,.02), Color(.70,.55,.03)]
const JUTE_TRIM := [Color(.04,.25,.08), Color(.40,.04,.04), Color(.03,.03,.03), Color(.05,.10,.35)]
const PAINT := [Color(.20,.21,.22), Color(.06,.12,.28), Color(.12,.13,.07), Color(.03,.03,.03), Color(.22,.04,.04)]
const CARDBOARD := [Color(.36,.24,.12), Color(.40,.28,.15), Color(.31,.21,.10)]

static var _templates: Array = []   # per kind: {v, n, c, u, box: AABB}
static var _material: ShaderMaterial
static var _lock := Mutex.new()

static func plain() -> bool:
	return OS.get_environment("TRAIN_GAME_PLAIN_BAGS") == "1"

## Main thread, before the tile builders start: the models and the material, made once.
static func prepare() -> void:
	templates()
	material()

static func material() -> ShaderMaterial:
	_lock.lock()
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = load("res://game/shaders/platform_luggage.gdshader")
	var m := _material
	_lock.unlock()
	return m

static func templates() -> Array:
	_lock.lock()
	if _templates.is_empty():
		var made := []
		for k in KINDS.size(): made.append(_make(k))
		made.append(_make(TIFFIN))
		_templates = made
	var t := _templates
	_lock.unlock()
	return t

## Which piece stands in this bag's box: {kind, tint: Color, topper: bool, flip: bool, scale}.
## Only from the bag's own numbers, so the same bag is always the same piece.
static func choose(bag: Dictionary) -> Dictionary:
	var size: Vector3 = bag.size
	var key := "%.3f|%.3f|%.3f|%.3f|%.3f|%.3f" % [bag.s, bag.across, size.x, size.y, size.z, Color(bag.colour).r]
	var h := hash(key)
	var upright := size.y >= maxf(size.x, size.z) * .9
	var table: Array = UPRIGHT_KINDS if upright else FLAT_KINDS
	var total := 0
	for e: Array in table: total += int(e[1])
	var pick := _r(h, 1) * total
	var kind: int = table[-1][0]
	for e: Array in table:
		pick -= int(e[1])
		if pick < 0: kind = int(e[0]); break
	var palette: Array = SUITCASE
	match kind:
		1: palette = JUTE_TRIM
		2: palette = PRINT
		3: palette = CLOTH
		4: palette = PLASTIC
		5: palette = DUFFEL
		7: palette = CARDBOARD
		8: palette = PAINT
	var tint: Color = palette[int(_r(h, 2) * palette.size()) % palette.size()]
	# A planned dark case keeps the plan's own colour half the time.
	if (kind == 0 or kind == 6) and _r(h, 3) < .5:
		var plan: Color = bag.colour
		tint = Color(plan.r * .55, plan.g * .55, plan.b * .55)
	var box: Vector3 = UPRIGHT_BOX if upright else FLAT_BOX
	var fit := minf(minf(size.x / box.x, size.y / box.y), size.z / box.z)
	return {kind = kind, tint = tint, topper = kind == 6 and _r(h, 4) < .4, flip = _r(h, 5) < .5,
		scale = fit * lerpf(.88, 1.0, _r(h, 6))}

static func _r(h: int, salt: int) -> float:
	return float(posmod(hash(str(h) + ":" + str(salt)), 100000)) / 100000.0

## The bounds of the piece chosen for `bag`, in the bag's frame (x along, y up from the floor,
## z across, centred on the planned box); for tests.
static func bounds(bag: Dictionary) -> AABB:
	var c := choose(bag)
	var t: Array = templates()
	var box: AABB = t[c.kind].box
	if c.topper: box = box.merge(t[TIFFIN].box)
	return AABB(box.position * c.scale, box.size * c.scale)

## Bake the bags of one station: `items` [[Transform3D (bottom centre, x along, z across),
## bag, open: bool]]. Adds one MeshInstance3D per 24 m cell (and its shadow twin) to `root`.
static func build(root: Node3D, items: Array) -> int:
	if items.is_empty(): return 0
	var t: Array = templates()
	var cells := {}
	for item: Array in items:
		var xf: Transform3D = item[0]
		var key := Vector2i(floori(xf.origin.x / CELL), floori(xf.origin.z / CELL))
		if not cells.has(key): cells[key] = []
		cells[key].append(item)
	var mat := material()
	var nodes := 0
	for key: Vector2i in cells:
		var centre := Vector3((key.x + .5) * CELL, 0, (key.y + .5) * CELL)
		var list: Array = cells[key]
		centre.y = (list[0][0] as Transform3D).origin.y
		var v := PackedVector3Array(); var n := PackedVector3Array(); var c := PackedColorArray(); var u := PackedVector2Array(); var u2 := PackedVector2Array()
		for item: Array in list:
			var bag: Dictionary = item[1]
			var pick := choose(bag)
			var xf: Transform3D = item[0]
			var basis := xf.basis * Basis.from_scale(Vector3.ONE * float(pick.scale))
			if pick.flip: basis = basis * Basis(Vector3.UP, PI)
			var at := Transform3D(basis, xf.origin - centre)
			_append(t[pick.kind], at, pick.tint, item[2], v, n, c, u, u2)
			if pick.topper: _append(t[TIFFIN], at, pick.tint, item[2], v, n, c, u, u2)
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = v; arrays[Mesh.ARRAY_NORMAL] = n; arrays[Mesh.ARRAY_COLOR] = c
		arrays[Mesh.ARRAY_TEX_UV] = u; arrays[Mesh.ARRAY_TEX_UV2] = u2
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(0, mat)
		for shadow in [false, true]:
			var node := MeshInstance3D.new()
			node.name = "Luggage" + ("Shadow" if shadow else "")
			node.mesh = mesh
			node.position = centre
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.visibility_range_end = SHADOW_END if shadow else DRAW_END
			root.add_child(node)
			nodes += 1
	return nodes

static func _append(tpl: Dictionary, at: Transform3D, tint: Color, open: bool, v: PackedVector3Array, n: PackedVector3Array, c: PackedColorArray, u: PackedVector2Array, u2: PackedVector2Array) -> void:
	var tv: PackedVector3Array = tpl.v; var tn: PackedVector3Array = tpl.n; var tc: PackedColorArray = tpl.c; var tu: PackedVector2Array = tpl.u
	var nb := at.basis.inverse().transposed()
	var wet := Vector2(1.0 if open else 0.0, 0.0)
	for i in tv.size():
		v.append(at * tv[i])
		n.append((nb * tn[i]).normalized())
		var col: Color = tc[i]
		c.append(Color(tint.r * col.r, tint.g * col.g, tint.b * col.b, 1.0) if col.a > .5 else Color(col.r, col.g, col.b, 1.0))
		u.append(tu[i])
		u2.append(wet)

# --- the models: x along the platform, y up from the floor, z across; centred on the box ---

static func _new() -> Dictionary:
	return {v = PackedVector3Array(), n = PackedVector3Array(), c = PackedColorArray(), u = PackedVector2Array()}

## Colour spec: a Color whose alpha 1 means "the bag's tint times rgb", 0 a fixed colour.
static func _tinted(shade: float) -> Color: return Color(shade, shade, shade, 1.0)
static func _fixed(col: Color) -> Color: return Color(col.r, col.g, col.b, 0.0)

## One triangle with its outward normal(s); wound as Godot draws a front face.
static func _tri(t: Dictionary, a: Vector3, b: Vector3, c: Vector3, na: Vector3, nb: Vector3, nc: Vector3, col: Color, rough: float, metal: float) -> void:
	var face := (na + nb + nc)
	if (b - a).cross(c - a).dot(face) > 0.0:
		var s := b; b = c; c = s
		var sn := nb; nb = nc; nc = sn
	t.v.append(a); t.v.append(b); t.v.append(c)
	t.n.append(na); t.n.append(nb); t.n.append(nc)
	for i in 3: t.c.append(col); t.u.append(Vector2(rough, metal))

static func _quad(t: Dictionary, p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, nrm: Vector3, col: Color, rough: float, metal: float = 0.0) -> void:
	_tri(t, p0, p1, p2, nrm, nrm, nrm, col, rough, metal)
	_tri(t, p0, p2, p3, nrm, nrm, nrm, col, rough, metal)

static func _box(t: Dictionary, centre: Vector3, size: Vector3, col: Color, rough: float, metal: float = 0.0, bottom: bool = false) -> void:
	var h := size * .5
	for axis in 3:
		for sgn in [-1.0, 1.0]:
			var nrm := Vector3.ZERO; nrm[axis] = sgn
			if axis == 1 and sgn < 0 and not bottom: continue
			var a := (axis + 1) % 3; var b := (axis + 2) % 3
			var corners := []
			for k in [[-1, -1], [1, -1], [1, 1], [-1, 1]]:
				var p := Vector3.ZERO
				p[axis] = sgn * h[axis]; p[a] = k[0] * h[a]; p[b] = k[1] * h[b]
				corners.append(centre + p)
			_quad(t, corners[0], corners[1], corners[2], corners[3], nrm, col, rough, metal)

## A rod (square section) from a to b.
static func _rod(t: Dictionary, a: Vector3, b: Vector3, thick: float, col: Color, rough: float, metal: float = 0.0) -> void:
	var d := (b - a).normalized()
	var side := d.cross(Vector3.UP if absf(d.y) < .9 else Vector3.RIGHT).normalized() * thick * .5
	var up := side.cross(d).normalized() * thick * .5
	var ring := [side + up, -side + up, -side - up, side - up]
	for i in 4:
		var p: Vector3 = ring[i]; var q: Vector3 = ring[(i + 1) % 4]
		_quad(t, a + p, b + p, b + q, a + q, ((p + q) * .5).normalized(), col, rough, metal)

## An octagon (a w x h rectangle with its corners cut by `bevel`) in the plane of `u`, `v`,
## extruded `depth` along `w`: a hard case with rounded edges.
static func _prism(t: Dictionary, centre: Vector3, u: Vector3, v: Vector3, w: Vector3, width: float, height: float, depth: float, bevel: float, col: Color, rough: float, metal: float = 0.0) -> void:
	var hw := width * .5; var hh := height * .5; var hd := depth * .5
	var pts := [Vector2(-hw + bevel, -hh), Vector2(hw - bevel, -hh), Vector2(hw, -hh + bevel), Vector2(hw, hh - bevel),
		Vector2(hw - bevel, hh), Vector2(-hw + bevel, hh), Vector2(-hw, hh - bevel), Vector2(-hw, -hh + bevel)]
	var at := func(p: Vector2, z: float) -> Vector3: return centre + u * p.x + v * p.y + w * z
	for i in 8:
		var p: Vector2 = pts[i]; var q: Vector2 = pts[(i + 1) % 8]
		var e := q - p
		var out2 := Vector2(e.y, -e.x).normalized()
		var nrm := (u * out2.x + v * out2.y).normalized()
		_quad(t, at.call(p, -hd), at.call(q, -hd), at.call(q, hd), at.call(p, hd), nrm, col, rough, metal)
	for z in [-hd, hd]:
		var nrm := w * signf(z)
		for i in range(1, 7):
			_tri(t, at.call(pts[0], z), at.call(pts[i], z), at.call(pts[i + 1], z), nrm, nrm, nrm, col, rough, metal)

## A body of revolution about `axis` (through `base`), `profile` [Vector2(height, radius)]
## in order with the outside on the right going up; `colours[i]` for the band from point i
## to i+1; radii scaled by `su` along `u` and `sv` along `v`.
static func _lathe(t: Dictionary, base: Vector3, axis: Vector3, u: Vector3, v: Vector3, profile: Array, colours: Array, segs: int, su: float, sv: float, rough: float, metal: float = 0.0) -> void:
	var count := profile.size()
	var normals2 := []
	for i in count:
		var a: Vector2 = profile[maxi(i - 1, 0)]; var b: Vector2 = profile[mini(i + 1, count - 1)]
		var d := b - a
		normals2.append(Vector2(-d.y, d.x).normalized() if d.length() > 0.0 else Vector2(0, 1))   # (along axis, radial)
	for i in count - 1:
		var p0: Vector2 = profile[i]; var p1: Vector2 = profile[i + 1]
		if p0.y <= 0.0 and p1.y <= 0.0: continue
		var col: Color = colours[mini(i, colours.size() - 1)]
		for s in segs:
			var a0 := TAU * s / segs; var a1 := TAU * (s + 1) / segs
			var pts := []; var nrms := []
			for e in [[p0, normals2[i], a0], [p0, normals2[i], a1], [p1, normals2[i + 1], a1], [p1, normals2[i + 1], a0]]:
				var pr: Vector2 = e[0]; var nr: Vector2 = e[1]; var ang: float = e[2]
				pts.append(base + axis * pr.x + u * (cos(ang) * pr.y * su) + v * (sin(ang) * pr.y * sv))
				nrms.append((axis * nr.x + (u * (cos(ang) / su) + v * (sin(ang) / sv)).normalized() * nr.y).normalized())
			if p0.y > 0.0: _tri(t, pts[0], pts[1], pts[2], nrms[0], nrms[1], nrms[2], col, rough, metal)
			if p1.y > 0.0: _tri(t, pts[0], pts[2], pts[3], nrms[0], nrms[2], nrms[3], col, rough, metal)

static func _make(kind: int) -> Dictionary:
	var t := _new()
	var X := Vector3.RIGHT; var Y := Vector3.UP; var Z := Vector3.BACK
	var black := _fixed(Color(.025, .025, .028))
	var steel := _fixed(Color(.50, .50, .52))
	var coir := _fixed(Color(.22, .13, .05))
	match kind:
		0: # hard trolley case standing, telescopic handle up
			for x in [-.15, .15]:
				for z in [-.08, .08]: _box(t, Vector3(x, .0225, z), Vector3(.04, .045, .04), black, .6, 0.0, true)
			_prism(t, Vector3(0, .27, 0), X, Y, Z, .38, .45, .21, .045, _tinted(1.0), .32)
			_prism(t, Vector3(0, .27, 0), X, Y, Z, .388, .458, .014, .048, _tinted(.4), .5)
			for x in [-.08, .08]:
				for z in [-.106, .106]: _box(t, Vector3(x, .27, z), Vector3(.035, .36, .01), _tinted(.82), .3)
			for x in [-.085, .085]: _box(t, Vector3(x, .535, -.07), Vector3(.018, .08, .018), _fixed(Color(.10, .10, .11)), .4, .5)
			_box(t, Vector3(0, .566, -.07), Vector3(.22, .02, .03), black, .55, 0.0, true)
			_box(t, Vector3(0, .505, .02), Vector3(.12, .02, .025), black, .55)
		1: # jute shopping bag, handles up, things showing at the top
			var jute := _fixed(Color(.30, .22, .11))
			var b0 := Vector2(.17, .08); var b1 := Vector2(.19, .10); var top := .34
			var corner := func(sx: float, sz: float, y: float) -> Vector3:
				var hb: Vector2 = b0.lerp(b1, y / top)
				return Vector3(sx * hb.x, y, sz * hb.y)
			for f in [[1.0, 0.0], [-1.0, 0.0], [0.0, 1.0], [0.0, -1.0]]:
				var fx: float = f[0]; var fz: float = f[1]
				var p := []
				if fz != 0.0: p = [corner.call(-1, fz, 0), corner.call(1, fz, 0), corner.call(1, fz, top), corner.call(-1, fz, top)]
				else: p = [corner.call(fx, -1, 0), corner.call(fx, 1, 0), corner.call(fx, 1, top), corner.call(fx, -1, top)]
				var nrm := Vector3(fx, .06, fz).normalized()
				_quad(t, p[0], p[1], p[2], p[3], nrm, jute, .95)
				if fz != 0.0:   # the printed panel on the broad faces
					var q := []
					for k in [[.25, .3], [.75, .3], [.75, .75], [.25, .75]]:
						var lo: Vector3 = p[0].lerp(p[1], k[0]); var hi: Vector3 = p[3].lerp(p[2], k[0])
						q.append(lo.lerp(hi, k[1]) + nrm * .004)
					_quad(t, q[0], q[1], q[2], q[3], nrm, _tinted(1.0), .9)
			_quad(t, corner.call(-1, -1, 0), corner.call(1, -1, 0), corner.call(1, 1, 0), corner.call(-1, 1, 0), -Y, jute, .95)
			_lathe(t, Vector3(0, .30, 0), Y, X, Z, [Vector2(0, .17), Vector2(.06, .16), Vector2(.11, .10), Vector2(.13, 0)], [_fixed(Color(.45, .42, .36))], 8, 1.05, .55, .9)
			for z in [-.095, .095]:
				var pts := [Vector3(-.09, top, z), Vector3(-.07, .44, z), Vector3(.07, .44, z), Vector3(.09, top, z)]
				for i in 3: _rod(t, pts[i], pts[i + 1], .022, _tinted(1.0), .8)
		2: # woven rice sack standing, printed band, tied at the neck
			var woven := _fixed(Color(.55, .53, .46))
			var prof := [Vector2(0, 0), Vector2(0, .16), Vector2(.025, .19), Vector2(.17, .20), Vector2(.36, .195), Vector2(.47, .17), Vector2(.52, .09), Vector2(.535, .045), Vector2(.55, .045), Vector2(.555, .06), Vector2(.57, .065), Vector2(.578, 0)]
			_lathe(t, Vector3.ZERO, Y, X, Z, prof, [woven, woven, woven, _tinted(1.0), woven, woven, woven, coir, coir, woven, woven], 10, 1.05, .6, .9)
		3: # cloth bundle, knotted at the top
			var cloth := _tinted(1.0)
			var prof := [Vector2(0, 0), Vector2(0, .15), Vector2(.04, .19), Vector2(.12, .20), Vector2(.17, .20), Vector2(.28, .17), Vector2(.36, .10), Vector2(.40, .04), Vector2(.42, .05), Vector2(.45, .03), Vector2(.46, 0)]
			_lathe(t, Vector3.ZERO, Y, X, Z, prof, [cloth, cloth, cloth, _tinted(.55), cloth, cloth, cloth, _tinted(.8), cloth, cloth], 10, 1.0, .58, .95)
			for x in [-1.0, 1.0]: _rod(t, Vector3(0, .42, 0), Vector3(.09 * x, .50, .02 * x), .035, _tinted(.85), .95)
		4: # plastic bucket, a steel tiffin carrier standing in it
			var plastic := _tinted(1.0)
			var bucket := [Vector2(0, 0), Vector2(0, .095), Vector2(.01, .098), Vector2(.235, .112), Vector2(.245, .118), Vector2(.245, .108), Vector2(.20, .104), Vector2(.20, 0)]
			_lathe(t, Vector3.ZERO, Y, X, Z, bucket, [plastic], 10, 1.0, 1.0, .45)
			var tiffin := [Vector2(.205, 0), Vector2(.205, .072), Vector2(.215, .075), Vector2(.28, .075), Vector2(.285, .071), Vector2(.29, .075), Vector2(.355, .075), Vector2(.36, .071), Vector2(.365, .075), Vector2(.43, .075), Vector2(.44, .06), Vector2(.445, 0)]
			_lathe(t, Vector3.ZERO, Y, X, Z, tiffin, [steel], 8, 1.0, 1.0, .25, .9)
			for x in [-.082, .082]: _rod(t, Vector3(x, .22, 0), Vector3(x, .485, 0), .012, steel, .3, .9)
			_rod(t, Vector3(-.088, .485, 0), Vector3(.088, .485, 0), .014, steel, .3, .9)
		5: # soft duffel ("airbag") lying down, handles over the top
			var body := _tinted(1.0); var ends := _tinted(.35)
			var prof := [Vector2(-.26, 0), Vector2(-.26, .10), Vector2(-.24, .125), Vector2(-.15, .14), Vector2(0, .142), Vector2(.15, .14), Vector2(.24, .125), Vector2(.26, .10), Vector2(.26, 0)]
			_lathe(t, Vector3(0, .135, 0), X, Y, Z, prof, [ends, ends, body, body, body, body, ends, ends], 10, .95, 1.0, .75)
			_rod(t, Vector3(-.22, .272, 0), Vector3(.22, .272, 0), .01, black, .5)
			for x in [-.07, .07]:
				var pts := [Vector3(x, .25, -.075), Vector3(x, .288, -.03), Vector3(x, .288, .03), Vector3(x, .25, .075)]
				for i in 3: _rod(t, pts[i], pts[i + 1], .02, black, .7)
			_box(t, Vector3(0, .12, .14), Vector3(.18, .09, .01), _tinted(.6), .7)
		6: # VIP-style case lying flat
			for x in [-.2, .2]:
				for z in [-.09, .09]: _box(t, Vector3(x, .006, z), Vector3(.03, .012, .03), black, .6, 0.0, true)
			_prism(t, Vector3(0, .102, 0), X, Z, Y, .52, .26, .18, .045, _tinted(1.0), .42)
			_prism(t, Vector3(0, .11, 0), X, Z, Y, .528, .268, .014, .048, _tinted(.4), .5)
			for z in [-.07, 0.0, .07]: _box(t, Vector3(0, .193, z), Vector3(.42, .006, .02), _tinted(.75), .4)
			_box(t, Vector3(0, .10, .1425), Vector3(.14, .022, .015), black, .5)
			for x in [-.15, .15]: _box(t, Vector3(x, .125, .1345), Vector3(.03, .03, .01), steel, .3, .8)
		7: # carton tied with coir rope
			var board := _tinted(1.0)
			_box(t, Vector3(0, .13, 0), Vector3(.50, .26, .27), board, .9)
			_box(t, Vector3(0, .262, 0), Vector3(.50, .004, .06), _fixed(Color(.42, .30, .14)), .5)
			for x in [-.13, .13]:
				_box(t, Vector3(x, .263, 0), Vector3(.018, .006, .274), coir, .95)
				for z in [-.138, .138]: _box(t, Vector3(x, .13, z), Vector3(.018, .26, .006), coir, .95)
			_box(t, Vector3(0, .263, 0), Vector3(.504, .006, .018), coir, .95)
			for x in [-.253, .253]: _box(t, Vector3(x, .13, 0), Vector3(.006, .26, .018), coir, .95)
			_box(t, Vector3(.06, .17, .1365), Vector3(.16, .05, .003), _fixed(Color(.04, .04, .05)), .8)
		8: # painted steel trunk
			var paint := _tinted(1.0)
			_box(t, Vector3(0, .10, 0), Vector3(.52, .20, .27), paint, .5, .3)
			_box(t, Vector3(0, .23, 0), Vector3(.53, .06, .28), _tinted(.85), .5, .3)
			for x in [-.268, .268]: _box(t, Vector3(x, .16, 0), Vector3(.012, .03, .12), steel, .35, .8)
			_box(t, Vector3(0, .205, .143), Vector3(.05, .06, .012), steel, .35, .8)
			_box(t, Vector3(0, .17, .144), Vector3(.03, .035, .01), _fixed(Color(.30, .25, .10)), .35, .8)
		TIFFIN: # a two-tier tiffin carrier set on a flat case
			var prof := [Vector2(.192, 0), Vector2(.192, .066), Vector2(.197, .069), Vector2(.235, .069), Vector2(.24, .065), Vector2(.245, .069), Vector2(.27, .069), Vector2(.276, .05), Vector2(.28, 0)]
			_lathe(t, Vector3(.13, 0, 0), Y, X, Z, prof, [steel], 10, 1.0, 1.0, .25, .9)
			for z in [-.072, .072]: _rod(t, Vector3(.13, .195, z), Vector3(.13, .29, z), .01, steel, .3, .9)
			_rod(t, Vector3(.13, .29, -.075), Vector3(.13, .29, .075), .012, steel, .3, .9)
	var box := AABB()
	if not t.v.is_empty():
		box = AABB(t.v[0], Vector3.ZERO)
		for p: Vector3 in t.v: box = box.expand(p)
	t.box = box
	return t
