extends RefCounted
## What the people of game/platform_life.gd hold and carry, and the animals among them: a green
## flag on its stick, a hand signal lamp, a tea seller's steel can, a snack seller's basket, a
## porter's head load, a tea glass, a dog asleep, a crow. Made here in code (40-400
## triangles each, vertex colours, no texture), once, on the main thread, when the first
## station's life is drawn. One material for all of them
## (game/shaders/platform_life_prop.gdshader): colour from the vertex, roughness and metal in
## UV, cloth that flutters and a lens that glows in UV2, and the animals' movement by the
## vertex colour's alpha.
const KINDS := ["flag", "lamp", "can", "basket", "load", "glass", "dog", "crow", "trolley", "hand", "fan", "stall", "sleeper", "moths", "tap", "bucket", "stray", "broom"]
static var _meshes := {}
static var _material: ShaderMaterial

static func material() -> ShaderMaterial:
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = load("res://game/shaders/platform_life_prop.gdshader")
	return _material

static func mesh(kind: String) -> ArrayMesh:
	if not _meshes.has(kind):
		var b := Builder.new()
		match kind:
			"flag": _flag(b)
			"lamp": _lamp(b)
			"can": _can(b)
			"basket": _basket(b)
			"load": _load(b)
			"glass": _glass(b)
			"dog": _dog(b)
			"crow": _crow(b)
			"trolley": _trolley(b)
			"hand": _hand(b)
			"fan": _fan(b)
			"stall": _stall(b)
			"sleeper": _sleeper(b)
			"moths": _moths(b)
			"tap": _tap(b)
			"bucket": _bucket(b)
			"stray": _stray(b)
			"broom": _broom(b)
		var made := b.finish()
		made.surface_set_material(0, material())
		_meshes[kind] = made
	return _meshes[kind]

static func triangles(kind: String) -> int:
	return mesh(kind).surface_get_array_len(0) / 3

## Collects triangles. Colour alpha is the part's code for the shader (1 rigid; the animals'
## parts below 1), UV roughness and metal, UV2 cloth weight and glow.
class Builder:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var rough := .8
	var metal := 0.0
	var part := 1.0
	var glow := 0.0

	## Solid shapes turn every face outwards from `hub`; flat cloth and feathers are two-sided.
	var hub := Vector3.ZERO
	var hubbed := false

	func tri(a: Vector3, b: Vector3, d: Vector3, colour: Color, w := Vector3.ZERO) -> void:
		var normal := (d - a).cross(b - a).normalized()
		if hubbed and normal.dot((a + b + d) / 3.0 - hub) < 0.0:
			var keep := b; b = d; d = keep
			w = Vector3(w.x, w.z, w.y)
			normal = -normal
		for i in 3:
			v.append([a, b, d][i]); n.append(normal)
			c.append(Color(colour.r, colour.g, colour.b, part))
			uv.append(Vector2(rough, metal)); uv2.append(Vector2(w[i], glow))

	## A triangle with a normal of its own at each corner (rounded shapes).
	func round_tri(a: Vector3, b: Vector3, d: Vector3, na: Vector3, nb: Vector3, nd: Vector3, colour: Color) -> void:
		# Wound as tri() winds: the front is the side the normals point to.
		if (d - a).cross(b - a).dot(na + nb + nd) < 0.0:
			var keep := b; b = d; d = keep
			keep = nb; nb = nd; nd = keep
		for i in 3:
			v.append([a, b, d][i]); n.append([na, nb, nd][i])
			c.append(Color(colour.r, colour.g, colour.b, part))
			uv.append(Vector2(rough, metal)); uv2.append(Vector2(0.0, glow))

	func quad(a: Vector3, b: Vector3, d: Vector3, e: Vector3, colour: Color, w := [0.0, 0.0, 0.0, 0.0]) -> void:
		tri(a, b, d, colour, Vector3(w[0], w[1], w[2]))
		tri(a, d, e, colour, Vector3(w[0], w[2], w[3]))

	## A box of `size` centred at `xf`'s origin, in its basis.
	func box(xf: Transform3D, size: Vector3, colour: Color) -> void:
		var h := size * .5
		hub = xf.origin; hubbed = true
		var p := []
		for i in 8: p.append(xf * Vector3(h.x if i & 1 else -h.x, h.y if i & 2 else -h.y, h.z if i & 4 else -h.z))
		quad(p[0], p[2], p[3], p[1], colour)   # -z
		quad(p[5], p[7], p[6], p[4], colour)   # +z
		quad(p[4], p[6], p[2], p[0], colour)   # -x
		quad(p[1], p[3], p[7], p[5], colour)   # +x
		quad(p[2], p[6], p[7], p[3], colour)   # +y
		quad(p[4], p[0], p[1], p[5], colour)   # -y
		hubbed = false

	func at(p: Vector3, size: Vector3, colour: Color, basis := Basis.IDENTITY) -> void:
		box(Transform3D(basis, p), size, colour)

	## A tube or cone from `a` (radius ra) to `b` (radius rb), capped.
	func tube(a: Vector3, b: Vector3, ra: float, rb: float, sides: int, colour: Color, caps := true) -> void:
		var axis := (b - a).normalized()
		var x := axis.cross(Vector3.UP if absf(axis.y) < .9 else Vector3.RIGHT).normalized()
		var y := axis.cross(x)
		hub = (a + b) * .5; hubbed = true
		for i in sides:
			var a0 := TAU * i / sides; var a1 := TAU * (i + 1) / sides
			var d0 := x * cos(a0) + y * sin(a0); var d1 := x * cos(a1) + y * sin(a1)
			quad(a + d0 * ra, b + d0 * rb, b + d1 * rb, a + d1 * ra, colour)
			if caps:
				if rb > .0005: tri(b, b + d1 * rb, b + d0 * rb, colour)
				if ra > .0005: tri(a, a + d0 * ra, a + d1 * ra, colour)
		hubbed = false

	## A rounded lump: an ellipsoid of `radii` about `centre`, `rings` x `sides`, smooth.
	func lump(centre: Vector3, radii: Vector3, colour: Color, rings := 4, sides := 6, basis := Basis.IDENTITY) -> void:
		var inverse := Vector3(1.0 / radii.x, 1.0 / radii.y, 1.0 / radii.z)
		for r in rings:
			var p0 := PI * r / rings - PI * .5; var p1 := PI * (r + 1) / rings - PI * .5
			for s in sides:
				var a0 := TAU * s / sides; var a1 := TAU * (s + 1) / sides
				var q := []; var m := []
				for pa: Array in [[p0, a0], [p1, a0], [p1, a1], [p0, a1]]:
					var unit := Vector3(cos(pa[0]) * cos(pa[1]), sin(pa[0]), cos(pa[0]) * sin(pa[1]))
					q.append(centre + basis * (unit * radii))
					m.append((basis * (unit * inverse)).normalized())
				if r > 0: round_tri(q[0], q[1], q[3], m[0], m[1], m[3], colour)
				if r < rings - 1: round_tri(q[1], q[2], q[3], m[1], m[2], m[3], colour)

	func finish() -> ArrayMesh:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = v; arrays[Mesh.ARRAY_NORMAL] = n; arrays[Mesh.ARRAY_COLOR] = c
		arrays[Mesh.ARRAY_TEX_UV] = uv; arrays[Mesh.ARRAY_TEX_UV2] = uv2
		var made := ArrayMesh.new()
		made.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		return made

static func lin(r: float, g: float, b: float) -> Color:
	return Color(r, g, b).srgb_to_linear()

## The green flag: a turned wooden stick along +Y from the fist (origin), the cloth from the
## stick towards +X. UV2.x is how far a point is from the stick: the shader lets it hang and flutter.
static func _flag(b: Builder) -> void:
	b.rough = .7
	b.tube(Vector3(0, -.09, 0), Vector3(0, .50, 0), .011, .009, 5, lin(.55, .40, .22))
	b.rough = .92
	var green := lin(.10, .66, .24)
	var w := .36; var h := .30; var nx := 6; var ny := 3
	for i in nx:
		for j in ny:
			var x0 := w * i / nx; var x1 := w * (i + 1) / nx
			var y0 := .49 - h * j / ny; var y1 := .49 - h * (j + 1) / ny
			var shade := green * (1.0 if (i + j) % 2 == 0 else .93)
			b.quad(Vector3(x0, y0, 0), Vector3(x1, y0, 0), Vector3(x1, y1, 0), Vector3(x0, y1, 0), shade, [x0 / w, x1 / w, x1 / w, x0 / w])

## A hand signal lamp: a tin body with a bull's-eye lens showing green towards -Z, a chimney and a wire bail; held by the bail (origin).
static func _lamp(b: Builder) -> void:
	b.rough = .5; b.metal = .6
	var tin := lin(.16, .16, .17)
	b.tube(Vector3(0, -.26, 0), Vector3(0, -.11, 0), .055, .055, 8, tin)
	b.tube(Vector3(0, -.11, 0), Vector3(0, -.07, 0), .055, .028, 8, tin)
	b.tube(Vector3(0, -.07, 0), Vector3(0, -.04, 0), .028, .034, 6, tin)
	for x in [-.055, .055]: b.at(Vector3(x, -.05, 0), Vector3(.006, .11, .006), tin)
	b.at(Vector3(0, .003, 0), Vector3(.116, .006, .012), tin)
	b.tube(Vector3(0, -.19, -.05), Vector3(0, -.19, -.075), .045, .04, 8, tin, false)
	b.metal = 0.0; b.rough = .15; b.glow = 1.0
	var lens := lin(.10, 1.0, .35)
	for i in 8:
		var a0 := TAU * i / 8.0; var a1 := TAU * (i + 1) / 8.0
		b.tri(Vector3(0, -.19, -.082), Vector3(cos(a1) * .038, -.19 + sin(a1) * .038, -.074), Vector3(cos(a0) * .038, -.19 + sin(a0) * .038, -.074), lens)
	b.glow = 0.0

## The tea seller's can: a steel drum with a lid, a tap near the foot and a bail handle; hangs from the hand (origin at the top of the bail).
static func _can(b: Builder) -> void:
	b.rough = .34; b.metal = .85
	var steel := lin(.70, .71, .72)
	var dull := lin(.52, .53, .54)
	b.tube(Vector3(0, -.42, 0), Vector3(0, -.14, 0), .105, .105, 10, steel)
	b.tube(Vector3(0, -.14, 0), Vector3(0, -.115, 0), .112, .09, 10, dull)
	b.tube(Vector3(0, -.115, 0), Vector3(0, -.10, 0), .02, .02, 5, dull)
	b.tube(Vector3(0, -.40, 0), Vector3(0, -.385, 0), .109, .109, 10, dull, false)
	b.tube(Vector3(0, -.36, -.10), Vector3(0, -.37, -.155), .012, .010, 5, dull)
	b.at(Vector3(0, -.345, -.14), Vector3(.03, .01, .012), lin(.1, .1, .1))
	for x in [-.105, .105]: b.at(Vector3(x, -.07, 0), Vector3(.007, .15, .012), dull)
	b.at(Vector3(0, .003, 0), Vector3(.217, .007, .014), dull)
	# A stack of paper cups hooked on the side.
	b.metal = 0.0; b.rough = .8
	b.tube(Vector3(.13, -.33, .02), Vector3(.13, -.17, .02), .026, .034, 6, lin(.90, .88, .80))

## The snack seller's basket, carried on the head (origin at the middle of its foot): cane, a
## cloth half over it, fried things and packets heaped inside.
static func _basket(b: Builder) -> void:
	b.rough = .85
	var cane := lin(.62, .46, .24)
	b.tube(Vector3(0, 0, 0), Vector3(0, .12, 0), .19, .29, 12, cane)
	b.tube(Vector3(0, .12, 0), Vector3(0, .135, 0), .30, .30, 12, lin(.50, .36, .18), false)
	b.tube(Vector3(0, .10, 0), Vector3(0, .105, 0), .28, .001, 12, lin(.40, .29, .15), false)
	var golden := [lin(.72, .47, .13), lin(.62, .36, .10), lin(.80, .58, .20)]
	var rng := RandomNumberGenerator.new(); rng.seed = 77
	for i in 16:
		var a := rng.randf() * TAU; var r := sqrt(rng.randf()) * .2
		b.lump(Vector3(cos(a) * r, .12 + rng.randf() * .035, sin(a) * r), Vector3(.045, .022, .03), golden[i % 3], 2, 5, Basis(Vector3.UP, rng.randf() * TAU))
	for i in 5:
		var a := rng.randf() * TAU
		b.at(Vector3(cos(a) * .15, .15, sin(a) * .15), Vector3(.09, .012, .12), [lin(.80, .12, .10), lin(.95, .80, .15), lin(.15, .45, .70)][i % 3], Basis(Vector3.UP, a) * Basis(Vector3.RIGHT, .3))
	b.rough = .95
	var cloth := lin(.88, .86, .80)
	b.quad(Vector3(-.30, .15, .02), Vector3(-.26, .16, .26), Vector3(.10, .17, .30), Vector3(.02, .16, .0), cloth)
	b.quad(Vector3(-.30, .15, .02), Vector3(-.33, .05, .03), Vector3(-.29, .06, .29), Vector3(-.26, .16, .26), cloth * .9)

## A porter's head load (origin at the middle of its foot): a ring of cloth, a suitcase flat on it, a soft bag on top.
static func _load(b: Builder) -> void:
	b.rough = .9
	b.tube(Vector3(0, 0, 0), Vector3(0, .035, 0), .085, .085, 8, lin(.70, .16, .12))
	b.rough = .55
	# (White with UV2.y -1 / -2: the shader gives each porter's case and bag a colour of their own.)
	var shell := Color(1, 1, 1)
	b.glow = -1.0
	b.at(Vector3(0, .135, 0), Vector3(.44, .20, .66), shell)
	b.glow = 0.0
	b.at(Vector3(0, .135, 0), Vector3(.446, .025, .666), lin(.05, .05, .06))
	for z in [-.2, .2]: b.at(Vector3(.223, .135, z), Vector3(.008, .05, .03), lin(.75, .72, .60))
	b.at(Vector3(.235, .135, 0), Vector3(.02, .03, .14), lin(.05, .05, .06))
	b.rough = .9
	var bag := Color(1, 1, 1)
	b.glow = -2.0
	b.lump(Vector3(0, .335, .02), Vector3(.17, .105, .27), bag, 4, 8)
	b.glow = 0.0
	b.at(Vector3(0, .335, .02), Vector3(.345, .012, .545), lin(.10, .10, .10))
	b.tube(Vector3(0, .43, -.10), Vector3(0, .43, .14), .012, .012, 4, lin(.10, .10, .10))

## A glass of tea in the hand (origin at the fist).
static func _glass(b: Builder) -> void:
	b.rough = .2
	b.tube(Vector3(0, -.01, -.03), Vector3(0, .045, -.03), .022, .027, 6, lin(.62, .36, .16))
	b.tube(Vector3(0, .045, -.03), Vector3(0, .075, -.03), .027, .029, 6, lin(.85, .86, .84), false)

## A street dog asleep on its side, curled (origin on the floor under its belly, head towards
## -Z): the shader lifts the ribs with its breath (alpha .8), twitches an ear (.6) and now and
## then the tail (.4). Fawn with a pale belly; the instance's seed picks the coat.
static func _dog(b: Builder) -> void:
	b.rough = .95
	var coat := Color(1, 1, 1)          # tinted by the shader from the seed
	var pale := Color(1.5, 1.45, 1.3)
	var saddle := Color(.72, .68, .64)
	var dark := Color(.25, .22, .2)
	# Lying on its side: the back along -X, the belly and the legs towards +X.
	b.part = .8
	b.lump(Vector3(0, .095, .02), Vector3(.165, .095, .27), coat, 5, 9)
	b.lump(Vector3(-.07, .115, .02), Vector3(.09, .07, .25), saddle, 4, 7)                 # darker along the spine
	b.part = 1.0
	b.lump(Vector3(.0, .095, .27), Vector3(.14, .10, .15), coat, 4, 8)                      # haunch
	b.lump(Vector3(.0, .09, -.22), Vector3(.125, .09, .13), coat, 4, 8)                     # shoulder
	b.lump(Vector3(.11, .05, .03), Vector3(.06, .05, .21), pale, 3, 7)                      # belly
	b.lump(Vector3(.0, .075, -.34), Vector3(.075, .07, .10), coat, 3, 7)                    # neck
	# The head flat on the floor, the muzzle forward and a little towards the legs.
	var head := Basis(Vector3.UP, -.35)
	b.lump(Vector3(.02, .065, -.455), Vector3(.078, .066, .095), coat, 4, 8, head)
	b.lump(Vector3(.055, .045, -.555), Vector3(.042, .036, .075), pale, 3, 7, head)
	b.lump(Vector3(.078, .045, -.625), Vector3(.02, .017, .017), dark, 2, 5, head)          # nose
	b.at(Vector3(.045, .098, -.505), Vector3(.03, .006, .012), dark, head)                  # closed eye
	b.part = .6
	# The upper ear, half pricked.
	b.tri(Vector3(-.045, .115, -.43), Vector3(.0, .125, -.40), Vector3(-.03, .185, -.395), saddle)
	b.tri(Vector3(-.03, .185, -.395), Vector3(.0, .125, -.40), Vector3(-.045, .115, -.43), saddle)
	b.part = 1.0
	# Legs stretched out on the floor: upper leg, lower leg, paw.
	for leg: Array in [[-.25, .02, -.02, -.06], [-.16, .02, .05, .02], [.24, .04, .10, -.05], [.33, .04, .16, .0]]:
		var z: float = leg[0]
		var hipj := Vector3(.07, .06, z)
		var knee := Vector3(.07 + .17, .04, z + float(leg[2]))
		var foot := Vector3(.07 + .34, .025, z + float(leg[2]) + float(leg[3]))
		b.tube(hipj, knee, .042, .028, 5, coat, false)
		b.tube(knee, foot, .028, .02, 5, coat, false)
		b.lump(foot + Vector3(.02, 0, 0), Vector3(.036, .022, .028), pale, 2, 5)
	b.part = .4
	b.tube(Vector3(-.03, .07, .40), Vector3(.06, .035, .52), .03, .022, 5, coat, false)
	b.tube(Vector3(.06, .035, .52), Vector3(.20, .025, .50), .022, .009, 5, pale)
	b.part = 1.0

## A house crow standing (origin between its feet, head towards -Z): grey neck, glossy black
## wings. Alpha: body 1, head and neck .8 (it pecks and looks about), wings .6 left and .5
## right (they open when it flies), tail .4.
static func _crow(b: Builder) -> void:
	b.rough = .45
	var black := lin(.035, .035, .045)
	var grey := lin(.36, .34, .33)
	b.part = 1.0
	b.lump(Vector3(0, .115, .02), Vector3(.05, .05, .105), black, 4, 6, Basis(Vector3.RIGHT, .35))
	b.lump(Vector3(0, .12, -.035), Vector3(.047, .047, .06), grey, 3, 6, Basis(Vector3.RIGHT, .5))
	for x in [-.022, .022]:
		b.tube(Vector3(x, .075, .02), Vector3(x, .0, .01), .006, .005, 4, lin(.08, .08, .08), false)
		b.at(Vector3(x, .004, -.012), Vector3(.022, .006, .05), lin(.08, .08, .08))
	b.part = .8
	b.lump(Vector3(0, .175, -.085), Vector3(.032, .032, .038), black, 3, 6)
	b.lump(Vector3(0, .15, -.06), Vector3(.034, .04, .04), grey, 3, 6)
	b.tube(Vector3(0, .172, -.115), Vector3(0, .163, -.172), .013, .003, 4, lin(.05, .05, .05))
	b.part = .4
	b.quad(Vector3(-.03, .115, .10), Vector3(.03, .115, .10), Vector3(.036, .07, .215), Vector3(-.036, .07, .215), black)
	b.quad(Vector3(-.036, .07, .215), Vector3(.036, .07, .215), Vector3(.03, .115, .10), Vector3(-.03, .115, .10), black)
	# Wings: folded along the body; UV2.x is how far out along the wing a point lies when open.
	for side: float in [-1.0, 1.0]:
		b.part = .6 if side < 0 else .5
		var root0 := Vector3(side * .048, .15, -.045); var root1 := Vector3(side * .05, .125, .075)
		var tip0 := Vector3(side * .058, .125, .03); var tip1 := Vector3(side * .04, .085, .19)
		b.quad(root0, tip0, tip1, root1, black, [0.0, .5, 1.0, .1])
		b.quad(root1, tip1, tip0, root0, black, [.1, 1.0, .5, 0.0])
	b.part = 1.0

## A platform trolley loaded with parcels (origin on the floor under its middle, long along Z):
## a timber deck on four small wheels, tall pipe ends, cartons, sacks and a tied bundle.
static func _trolley(b: Builder) -> void:
	b.rough = .85
	var timber := lin(.36, .27, .17)
	var iron := lin(.13, .22, .30)
	b.at(Vector3(0, .34, 0), Vector3(.86, .05, 1.70), timber)
	for z in [-.55, 0.0, .55]: b.at(Vector3(0, .30, z), Vector3(.80, .05, .08), iron)
	for x in [-.36, .36]:
		for z in [-.62, .62]:
			b.tube(Vector3(x - .03, .15, z), Vector3(x + .03, .15, z), .15, .15, 8, lin(.07, .07, .07))
	for z in [-.83, .83]:
		for x in [-.40, .40]: b.tube(Vector3(x, .34, z), Vector3(x, 1.12, z), .017, .017, 5, iron, false)
		b.tube(Vector3(-.40, 1.12, z), Vector3(.40, 1.12, z), .017, .017, 5, iron, false)
		b.tube(Vector3(-.40, .74, z), Vector3(.40, .74, z), .013, .013, 5, iron, false)
	b.tube(Vector3(0, .34, .83), Vector3(0, .62, 1.45), .016, .016, 5, iron, false)
	b.tube(Vector3(-.14, .62, 1.45), Vector3(.14, .62, 1.45), .016, .016, 5, iron)
	var card := [lin(.62, .47, .30), lin(.56, .42, .27), lin(.68, .53, .35)]
	var rng := RandomNumberGenerator.new(); rng.seed = 4141
	var boxes := [[-.2, .53, -.5, .40, .32, .46], [.22, .50, -.52, .34, .26, .40], [-.18, .55, .0, .44, .36, .5], [.24, .49, .02, .32, .24, .44], [-.05, .86, -.48, .5, .28, .42], [.0, .84, .05, .42, .22, .4]]
	for i in boxes.size():
		var q: Array = boxes[i]
		var turn := Basis(Vector3.UP, rng.randf_range(-.12, .12))
		b.at(Vector3(q[0], q[1], q[2]), Vector3(q[3], q[4], q[5]), card[i % 3], turn)
		b.at(Vector3(q[0], q[1] + q[4] * .5 + .001, q[2]), Vector3(q[3] * 1.005, .003, .05), lin(.72, .62, .40), turn)
		b.at(Vector3(q[0], q[1], q[2]), Vector3(q[3] * 1.01, q[4] * 1.01, .012), lin(.25, .2, .12), turn)
	b.rough = .95
	b.lump(Vector3(-.12, .52, .52), Vector3(.24, .15, .30), lin(.74, .70, .58), 4, 7)
	b.lump(Vector3(.14, .76, .50), Vector3(.22, .13, .28), lin(.66, .60, .46), 4, 7, Basis(Vector3.UP, .4))
	b.lump(Vector3(.02, .96, .52), Vector3(.21, .11, .24), lin(.30, .40, .62), 5, 10)

## A clock hand: from its arbor (origin) up +Y, flat in the XY plane, facing +Z. The minute hand
## as modelled; the hour hand is the same drawn shorter and broader (the instance's scale).
static func _hand(b: Builder) -> void:
	b.rough = .6
	b.at(Vector3(0, .055, 0), Vector3(.014, .14, .003), lin(.05, .05, .05))
	b.tube(Vector3(0, 0, -.002), Vector3(0, 0, .003), .014, .014, 6, lin(.05, .05, .05))

## A ceiling fan's rotor about its motor (origin): three blades and their irons. The shader spins it.
static func _fan(b: Builder) -> void:
	b.rough = .6
	var cream := lin(.82, .80, .74)
	for k in 3:
		var a := TAU * k / 3.0
		var dir := Vector3(cos(a), 0, sin(a))
		b.at(dir * .42, Vector3(.11, .012, .66), cream, Basis.looking_at(dir) * Basis(Vector3.FORWARD, .12))
		b.at(dir * .12, Vector3(.035, .01, .14), lin(.5, .5, .5), Basis.looking_at(dir))
	b.tube(Vector3(0, -.055, 0), Vector3(0, -.03, 0), .05, .08, 8, cream)

## A refreshment trolley (origin on the floor under its middle, long along X, its front towards
## -Z): a steel cabinet on small wheels, a glazed case of shelves with packets, biscuits and
## bottles, a roof with a painted band, a bunch of bananas hung at one end, a tea urn on the
## counter. No lettering.
static func _stall(b: Builder) -> void:
	var steel := lin(.66, .67, .68)
	b.rough = .4; b.metal = .7
	b.at(Vector3(0, .56, 0), Vector3(1.5, .62, .66), steel)
	b.at(Vector3(0, .88, -.05), Vector3(1.56, .03, .80), lin(.74, .75, .76))
	b.metal = 0.0; b.rough = .8
	for x in [-.62, .62]:
		for z in [-.26, .26]: b.tube(Vector3(x - .03, .11, z), Vector3(x + .03, .11, z), .11, .11, 6, lin(.06, .06, .06))
	# The door panels of the cabinet, a little darker, and a push bar.
	for x in [-.37, .37]: b.at(Vector3(x, .56, -.333), Vector3(.68, .5, .006), lin(.52, .53, .55))
	b.tube(Vector3(.78, .80, -.25), Vector3(.78, .80, .25), .014, .014, 5, steel)
	for z in [-.25, .25]: b.tube(Vector3(.75, .70, z), Vector3(.78, .80, z), .012, .012, 4, steel, false)
	# The case: four posts, two shelves, a roof.
	var frame := lin(.80, .80, .78)
	for x in [-.72, .72]:
		for z in [-.30, .30]: b.at(Vector3(x, 1.30, z), Vector3(.03, .82, .03), frame)
	for y in [1.18, 1.44]: b.at(Vector3(0, y, .04), Vector3(1.42, .015, .52), lin(.85, .86, .86))
	b.at(Vector3(0, 1.74, 0), Vector3(1.60, .05, .78), lin(.88, .87, .82))
	# The painted band round the roof: red, yellow, green, as the station's stalls.
	b.at(Vector3(0, 1.84, -.385), Vector3(1.60, .16, .012), lin(.72, .10, .08))
	b.at(Vector3(0, 1.84, -.392), Vector3(1.20, .09, .006), lin(.93, .80, .20))
	for x in [-.805, .805]: b.at(Vector3(x, 1.84, 0), Vector3(.012, .16, .78), lin(.10, .42, .18))
	b.at(Vector3(0, 1.84, .385), Vector3(1.60, .16, .012), lin(.72, .10, .08))
	# Goods: packets in bright colours standing on the shelves, jars and bottles on the counter.
	var rng := RandomNumberGenerator.new(); rng.seed = 2611
	var packet := [lin(.85, .12, .10), lin(.95, .78, .10), lin(.10, .40, .75), lin(.12, .55, .20), lin(.90, .45, .08), lin(.60, .15, .55), lin(.93, .93, .88)]
	for shelf: float in [1.19, 1.45]:
		var x := -.66
		while x < .64:
			var w := rng.randf_range(.11, .19); var h := rng.randf_range(.12, .2)
			b.at(Vector3(x + w * .5, shelf + h * .5, rng.randf_range(-.12, .0)), Vector3(w, h, .035), packet[rng.randi() % packet.size()], Basis(Vector3.RIGHT, rng.randf_range(-.25, .05)))
			x += w + rng.randf_range(.008, .03)
	b.rough = .25
	for i in 7:
		var x := -.6 + i * .11
		b.tube(Vector3(x, .895, -.30), Vector3(x, 1.06, -.30), .032, .032, 5, [lin(.75, .35, .10), lin(.88, .80, .55), lin(.55, .25, .12)][i % 3], false)
		b.tube(Vector3(x, 1.06, -.30), Vector3(x, 1.085, -.30), .034, .001, 5, lin(.75, .10, .08), false)
	for i in 5:
		var x := .15 + i * .075
		b.tube(Vector3(x, .895, -.32), Vector3(x, 1.09, -.32), .027, .012, 5, [lin(.30, .55, .75), lin(.85, .50, .10), lin(.20, .60, .25)][i % 3], false)
	# The tea urn at the keeper's end, with its tap.
	b.rough = .34; b.metal = .85
	b.tube(Vector3(.52, .895, .12), Vector3(.52, 1.20, .12), .12, .12, 10, lin(.70, .71, .72))
	b.tube(Vector3(.52, 1.20, .12), Vector3(.52, 1.25, .12), .125, .04, 10, lin(.55, .56, .57))
	b.tube(Vector3(.52, .96, .0), Vector3(.52, .95, -.07), .012, .01, 5, lin(.5, .5, .5))
	b.metal = 0.0; b.rough = .7
	# A bunch of bananas hanging from the roof at the other end, and a second, greener.
	for bunch: Array in [[-.86, lin(.88, .74, .16), 0.0], [-.86, lin(.55, .66, .18), .24]]:
		var top := Vector3(bunch[0], 1.70, -.12 + float(bunch[2]))
		b.tube(top, top - Vector3(0, .12, 0), .008, .012, 4, lin(.35, .30, .12), false)
		for tier in 3:
			for k in 5:
				var a := TAU * k / 5.0 + tier * .6
				var at := top + Vector3(cos(a) * .055, -.16 - tier * .1, sin(a) * .055)
				b.tube(at, at + Vector3(cos(a) * .035, -.13, sin(a) * .035), .019, .008, 3, bunch[1], false)

## Somebody asleep on the platform at night (origin on the floor under the hips, the head towards
## -Z): on a spread cloth, a sheet pulled up to the neck, the head on a bag. The shader gives the
## sheet a colour from the seed, lifts the chest with the breath (alpha .8) and shows the
## sleeper only in the small hours.
static func _sleeper(b: Builder) -> void:
	b.rough = .95
	b.at(Vector3(0, .006, .05), Vector3(.62, .012, 1.85), lin(.50, .44, .34))                # the cloth underneath
	var sheet := Color(1, 1, 1)
	b.glow = -3.0
	b.part = .8
	b.lump(Vector3(0, .085, -.30), Vector3(.21, .105, .34), sheet, 4, 8)                      # chest and shoulders
	b.part = 1.0
	b.lump(Vector3(.01, .075, .12), Vector3(.19, .09, .30), sheet, 4, 8)                      # hips
	b.lump(Vector3(.03, .06, .55), Vector3(.15, .07, .36), sheet, 4, 7, Basis(Vector3.UP, .12))   # legs, a little bent
	b.lump(Vector3(.05, .055, .86), Vector3(.10, .07, .10), sheet, 3, 6)                      # feet under the sheet
	b.glow = 0.0
	b.lump(Vector3(0, .07, -.78), Vector3(.17, .07, .13), lin(.16, .20, .34), 3, 7)           # the bag under the head
	b.lump(Vector3(0, .145, -.74), Vector3(.085, .08, .10), lin(.33, .21, .13), 4, 7)         # the head
	b.lump(Vector3(0, .165, -.78), Vector3(.088, .07, .09), lin(.03, .03, .03), 3, 7)         # hair
	b.rough = .6
	b.at(Vector3(.26, .012, .92), Vector3(.10, .02, .26), lin(.10, .10, .11), Basis(Vector3.UP, .2))   # chappals beside the feet
	b.at(Vector3(.37, .012, .90), Vector3(.10, .02, .26), lin(.10, .10, .11), Basis(Vector3.UP, -.1))

## Moths round a lamp at night (origin under the lamp head): twenty-two specks, each two crossed
## scraps of pale wing a centimetre and a half across, all at the origin; UV2.x says which moth a
## scrap belongs to and the shader sends each round the lamp on a path of its own.
static func _moths(b: Builder) -> void:
	b.rough = 1.0
	b.glow = 1.0
	var wing := lin(.95, .90, .72)
	var r := .011
	for i in 22:
		var id := (i + .5) / 22.0
		var w := [id, id, id, id]
		b.quad(Vector3(-r, -r * .6, 0), Vector3(r, -r * .6, 0), Vector3(r, r * .6, 0), Vector3(-r, r * .6, 0), wing, w)
		b.quad(Vector3(0, -r * .6, -r), Vector3(0, -r * .6, r), Vector3(0, r * .6, r), Vector3(0, r * .6, -r), wing, w)
	b.glow = 0.0

## The drinking-water tap (origin on the floor under its middle, its front towards -Z, its back
## to the wall): a cement stand with a steel trough on top, two brass taps on a pipe standing
## out of it, a blue enamel plate on the pipe (no lettering), a steel tumbler on a chain, a
## wet patch in front.
static func _tap(b: Builder) -> void:
	b.rough = .9
	var cement := lin(.70, .69, .64)
	b.at(Vector3(0, .40, .05), Vector3(.95, .80, .42), cement)
	b.at(Vector3(0, .05, -.02), Vector3(1.05, .10, .60), lin(.62, .61, .57))
	b.rough = .35; b.metal = .8
	var steel := lin(.72, .73, .74)
	b.at(Vector3(0, .82, .03), Vector3(.90, .04, .40), steel)
	for x in [-.44, .44]: b.at(Vector3(x, .87, .03), Vector3(.02, .10, .40), steel)
	b.at(Vector3(0, .87, -.16), Vector3(.90, .10, .02), steel)
	b.at(Vector3(0, .87, .22), Vector3(.90, .10, .02), steel)
	b.tube(Vector3(-.38, .84, .16), Vector3(-.38, 1.32, .16), .017, .017, 6, lin(.42, .44, .46), false)
	b.tube(Vector3(-.38, 1.32, .16), Vector3(.38, 1.32, .16), .017, .017, 6, lin(.42, .44, .46), false)
	b.tube(Vector3(.38, 1.32, .16), Vector3(.38, .84, .16), .017, .017, 6, lin(.42, .44, .46), false)
	var brass := lin(.72, .55, .20)
	for x in [-.2, .2]:
		b.tube(Vector3(x, 1.32, .16), Vector3(x, 1.30, .03), .014, .012, 5, brass)
		b.tube(Vector3(x, 1.30, .03), Vector3(x, 1.22, .03), .012, .010, 5, brass)
		b.at(Vector3(x, 1.345, .08), Vector3(.07, .012, .02), brass)
	b.tube(Vector3(.30, .845, -.08), Vector3(.30, .95, -.08), .034, .038, 7, steel)   # the tumbler
	b.metal = 0.0; b.rough = .5
	b.at(Vector3(0, 1.50, .17), Vector3(.46, .2, .012), lin(.10, .25, .55))
	b.at(Vector3(0, 1.50, .162), Vector3(.40, .14, .004), lin(.92, .92, .88))
	b.rough = .55
	b.at(Vector3(.05, .004, -.52), Vector3(.9, .004, .5), lin(.20, .20, .19))   # the wet floor in front

## A drinks seller's bucket (hangs from the hand, origin at the top of the bail): blue plastic,
## water bottles and a few coloured drinks standing in it, their caps showing.
## A sweeper's long broom, pushed ahead on the floor (origin at the left fist, forward -Z).
static func _broom(b: Builder) -> void:
	b.rough = .75
	b.tube(Vector3(.10, .34, .30), Vector3(.10, -.735, -.86), .013, .013, 6, lin(.72, .56, .34))
	b.at(Vector3(.10, -.745, -.88), Vector3(.52, .045, .07), lin(.40, .26, .15))
	b.rough = .95
	b.at(Vector3(.10, -.80, -.885), Vector3(.50, .075, .055), lin(.66, .54, .30))

static func _bucket(b: Builder) -> void:
	b.rough = .5
	var blue := lin(.10, .30, .62)
	b.tube(Vector3(0, -.44, 0), Vector3(0, -.17, 0), .105, .14, 10, blue)
	b.tube(Vector3(0, -.17, 0), Vector3(0, -.155, 0), .148, .148, 10, lin(.08, .24, .52), false)
	for x in [-.14, .14]: b.at(Vector3(x, -.085, 0), Vector3(.006, .17, .01), lin(.6, .6, .62))
	b.at(Vector3(0, .002, 0), Vector3(.286, .006, .012), lin(.6, .6, .62))
	b.rough = .2
	var rng := RandomNumberGenerator.new(); rng.seed = 909
	for i in 9:
		var a := TAU * i / 9.0 + .2
		var r := .075 if i < 6 else .025
		var at := Vector3(cos(a) * r, -.2, sin(a) * r)
		var drink: Color = [lin(.80, .88, .92), lin(.80, .88, .92), lin(.85, .45, .10), lin(.80, .88, .92), lin(.20, .55, .25)][i % 5]
		b.tube(at, at + Vector3(0, .13, 0), .03, .028, 5, drink, false)
		b.tube(at + Vector3(0, .13, 0), at + Vector3(0, .16, 0), .028, .012, 5, drink, false)
		b.tube(at + Vector3(0, .16, 0), at + Vector3(0, .178, 0), .013, .013, 5, [lin(.10, .30, .70), lin(.75, .10, .10), lin(.92, .92, .9)][i % 3])

## A street dog on its feet (origin on the floor under its middle, head towards -Z): the shader
## swings the legs (alpha .9 fore left, .8 fore right, .7 hind left, .6 hind right) about the
## shoulders and hips by the distance trotted, nods the head (.5) and carries the tail (.4).
## White here: the shader gives the coat from the seed, as the sleeping dog's.
static func _stray(b: Builder) -> void:
	b.rough = .95
	var coat := Color(1, 1, 1)
	var pale := Color(1.5, 1.45, 1.3)
	var saddle := Color(.72, .68, .64)
	var dark := Color(.25, .22, .2)
	b.part = 1.0
	b.lump(Vector3(0, .41, .02), Vector3(.10, .115, .27), coat, 5, 8)
	b.lump(Vector3(0, .45, .02), Vector3(.07, .08, .23), saddle, 4, 7)                     # the darker back
	b.lump(Vector3(0, .345, .0), Vector3(.06, .05, .20), pale, 3, 7)                       # belly
	b.lump(Vector3(0, .41, -.2), Vector3(.085, .105, .11), coat, 4, 8)                     # chest
	b.lump(Vector3(0, .41, .22), Vector3(.08, .10, .11), coat, 4, 8)                       # haunches
	b.part = .5
	b.tube(Vector3(0, .44, -.26), Vector3(0, .52, -.36), .055, .045, 6, coat, false)          # neck
	b.lump(Vector3(0, .54, -.40), Vector3(.055, .055, .075), coat, 4, 7)
	b.lump(Vector3(0, .52, -.48), Vector3(.03, .028, .06), pale, 3, 6)
	b.lump(Vector3(0, .525, -.535), Vector3(.016, .014, .014), dark, 2, 5)
	for x: float in [-.032, .032]:
		b.at(Vector3(x, .56, -.43), Vector3(.012, .012, .012), dark)
		b.tri(Vector3(x - .018, .585, -.385), Vector3(x + .018, .585, -.385), Vector3(x * 1.5, .64, -.37), saddle)
		b.tri(Vector3(x * 1.5, .64, -.37), Vector3(x + .018, .585, -.385), Vector3(x - .018, .585, -.385), saddle)
	# Legs: upper, lower, paw; each a part of its own.
	for leg: Array in [[.9, -.055, -.19], [.8, .055, -.19], [.7, -.055, .2], [.6, .055, .2]]:
		b.part = leg[0]
		var x: float = leg[1]; var z: float = leg[2]
		b.tube(Vector3(x, .38, z), Vector3(x, .19, z + (.03 if z > 0 else 0.0)), .045, .028, 6, coat, false)
		b.tube(Vector3(x, .19, z + (.03 if z > 0 else 0.0)), Vector3(x, .03, z), .028, .02, 6, coat, false)
		b.lump(Vector3(x, .022, z - .02), Vector3(.03, .022, .042), pale, 2, 6)
	b.part = .4
	b.tube(Vector3(0, .46, .30), Vector3(0, .56, .40), .024, .016, 5, coat, false)
	b.tube(Vector3(0, .56, .40), Vector3(0, .63, .37), .016, .007, 5, pale)
	b.part = 1.0
