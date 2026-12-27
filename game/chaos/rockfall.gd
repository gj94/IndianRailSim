extends Node3D
## A bank has come down on the line (docs/chaos-nature.md): boulders of laterite and gneiss in a tongue of red earth over
## one track, a fresh scar up the bank it came from. Men with bars, hands and shovels take it off, from its ends to its
## middle; what they have moved lies beside the track afterwards. Everything on the ground goes by the row's `done`
## alone, in the shader (game/shaders/chaos_rock.gdshader): nothing here runs from frame to frame.
const Way := preload("res://game/chaos/way.gd")
const TEX := "res://assets/textures/chaos/"
const EARTH := "res://assets/polyhaven/red_laterite_soil_stones/red_laterite_soil_stones_diff_2k.jpg"
const CELL := .36               # metres between the earth's points
const REACH := 7.2              # how far up the bank's foot it lies, from the track's middle
const ROCKS := 6                # shapes
const FREE := 2.45              # nothing left nearer the track than this once it is cleared
const NEAR := 700.0
static var _shared := {}

var view
var kit
var anchor := Vector3.ZERO
var row := {}
var ready_to_show := false
var side := 1
var half := 8.0                 # half its length along the track
var inner := -1.7               # how far over the track it reaches, on the side of the other one
var men: Array = []             # {man, from, clear}: from which `done` on he is at it
var _banners: Node3D
var _lamps := {}
var _green = null               # the man who shows green when it is over
var _passed := -1.0
var _gone := false
var _line: Array = []
var _earth: ShaderMaterial
var _rock: ShaderMaterial
var _noise: FastNoiseLite
var _heap := {}
var _taken: Array = []

static func shared() -> Dictionary:
	if not _shared.is_empty(): return _shared
	var earth := ShaderMaterial.new(); earth.shader = load("res://game/shaders/chaos_rock.gdshader")
	earth.set_shader_parameter("earth_tex", load(EARTH)); earth.set_shader_parameter("noise_tex", load(TEX + "flood_noise.png"))
	var rock: ShaderMaterial = earth.duplicate(); rock.set_shader_parameter("loose", true)
	_shared = {earth = earth, rock = rock, scar = load(TEX + "scar.png"), rocks = []}
	for k in ROCKS: _shared.rocks.append(_boulder(k))
	return _shared

static func warm(kit) -> Array:
	var s := shared(); var out := []
	for mesh: Mesh in s.rocks: out.append(_batch(mesh, s.rock, [[Transform3D.IDENTITY, Color(.5, .5, .5, .3), Color(2, 0, 0, 0)]]))
	var bit := MeshInstance3D.new(); bit.mesh = _earth_mesh([[_point(0, 0, .3), _point(1, 0, .3)], [_point(0, 1, .3), _point(1, 1, .3)]]); bit.material_override = s.earth; out.append(bit)
	out.append(_scar(s.scar))
	out.append_array(Way.men(kit, ["stones", "bar", "shovel", "supervise"]))
	return out

static func _scar(texture: Texture2D) -> Decal:
	var d := Decal.new(); d.texture_albedo = texture; d.size = Vector3(8, 5, 14); d.upper_fade = .1; d.lower_fade = .1; d.normal_fade = .1
	d.cull_mask = 1048575 & ~(1 << 17)
	d.distance_fade_enabled = true; d.distance_fade_begin = 420.0; d.distance_fade_length = 120.0
	return d

## For checks: every rock's metres from the track's middle towards the bank, as it fell and at the end, and its size.
var places: Array = []

func setup(chaos_view, first: Dictionary) -> void:
	view = chaos_view; kit = view.kit; row = first; anchor = get_meta("anchor")
	side = int(row.side) if int(row.side) != 0 else 1
	half = clampf(float(row.metres) * .42, 5.0, 12.0)
	# (Where it lies nobody is to stand: so many round places along it.)
	_taken = view.taken(first.number)
	var g: TrackGraph = view.world.graph
	var f: Vector3 = kit.forward(row.edge, row.s); var r := f.cross(Vector3.UP) * side
	for k in range(-2, 3): _taken.append([g.position(row.edge, row.s) + f * half * .4 * k + r * 3.6, 3.0])
	view.later(self, _lay_out)
	view.later(self, func(): _banners = Way.banners(self, kit, row))
	view.later(self, func(): _lamps = Way.lights(self, kit, row, -half - 7.0, _taken))

func _lay_out() -> void:
	shared()
	var g: TrackGraph = view.world.graph
	_line = Way.rows(g, row.edge, row.s, -half - 6.0, half + 6.0, 1.0)
	var beside := Way.beside(g, _line)
	# Clear of the other track: its trains go on.
	for k in _line.size():
		for o: float in beside[k]:
			if o * side < -1.0: inner = maxf(inner, -(absf(o) - 3.0))
	inner = clampf(inner, -1.7, -.9)
	_noise = FastNoiseLite.new(); _noise.seed = int(row.seed); _noise.frequency = .16; _noise.fractal_octaves = 3
	_earth = _shared.earth.duplicate(); _rock = _shared.rock.duplicate()
	_heap = _earth_of()
	for k in ceili((half * 2.0 + 2.0) / CELL) + 1: view.later(self, _heap_row.bind(k))
	view.later(self, _heap_done)
	for i in 8: view.later(self, _rocks)
	view.later(self, _rocks_made)
	view.later(self, _bank)
	for i in GANG.size(): view.later(self, _man.bind(i))
	view.later(self, func(): _green = null if Way.too_late(row) else Way.flagman(self, kit, row, _taken))
	view.later(self, func(): ready_to_show = true; show_row(row))

# ------------------------------------------------------------------ the earth

## How high it lies at x (from the track's middle towards the bank) and a (along), at first.
func _lies(x: float, a: float) -> float:
	var n := _noise.get_noise_2d(x * 2.2, a * 2.2)
	var broad := _noise.get_noise_2d(a * 1.3 + 40.0, 7.0)
	var reach := inner + .1 + (1.0 - broad) * .7
	# Thick at the bank's foot, thinning over the track, its edge in tongues.
	var over := smoothstep(0.0, 1.0, clampf((x - reach) / 5.2, 0.0, 1.0))
	# It fans out: narrow on the track, wide at the bank; and it did not come down all at once.
	var wide := half * lerpf(.62, .95, over)
	var ends := (1.0 - smoothstep(wide * (.35 + .3 * broad), wide * (1.0 + .12 * broad), absf(a))) * (1.0 + .7 * _noise.get_noise_2d(a * 3.1, x * .9 + 11.0))
	var high := lerpf(.40, 1.15, over) * (1.0 - .3 * smoothstep(5.5, REACH, x))
	return maxf(0.0, high * ends * smoothstep(reach - .15, reach + .8, x) * (1.0 + .55 * n) - .05) * smoothstep(REACH, REACH - 1.6, x)

## And when they are done: off the track, thrown up on the bank's side.
func _stays(x: float, a: float) -> float:
	if x < FREE: return 0.0
	var ridge := exp(-pow((x - 4.1) / 1.0, 2.0)) * .42 * (1.0 - smoothstep(half * .7, half * 1.05, absf(a))) * (1.0 + .8 * _noise.get_noise_2d(x * 3.0 + 20.0, a * 3.0))
	return (_lies(x, a) * .8 + ridge) * smoothstep(FREE, FREE + .9, x)

## The moment, 0 .. 1, at which this place is dug free: from both ends to the middle.
func _moment(x: float, a: float) -> float:
	return clampf(.10 + .74 * (1.0 - absf(a) / half) + .10 * _noise.get_noise_2d(a * 4.0, x * 4.0 + 90.0), .06, .93)

func _ground(r: Dictionary, x: float) -> float:
	var off := absf(x)
	if off < 1.3: return .29                  # (sleepers and ballast)
	var bed := lerpf(.29, -.11, clampf((off - 1.9) / .6, 0.0, 1.0))
	if off < 2.6 or x < 0.0 or view.geo == null: return bed
	var p: Vector3 = r.p + r.r * side * x
	return maxf(view.geo.ground_at(p.x, p.z) - r.p.y, -.11 - maxf(0.0, off - 3.55) * .66)

static func _point(x: float, z: float, high: float) -> Array:
	return [Vector3(x, 0, z), Vector3.UP, Vector2(x, z), Vector2(high, high), PackedFloat32Array([2.0, 0, 1, 0])]

func _heap_row(k: int) -> void:
	var a := -half - 1.0 + k * CELL
	var r: Dictionary = Way.at(_line, a)
	var across := []
	var x := inner - .3
	while x <= REACH + CELL:
		# (The points are put a little off their grid, so that it is not seen.)
		var ax := x + _noise.get_noise_2d(x * 19.0, a * 19.0) * .2
		across.append([ax, _ground(r, ax), _lies(ax, a), _stays(ax, a)]); x += CELL
	var out := []
	const E := .2
	for i in across.size():
		var here: Array = across[i]; var b: Array = across[maxi(0, i - 1)]; var c: Array = across[mini(across.size() - 1, i + 1)]
		var run: float = maxf(.05, c[0] - b[0])
		var n0 := _slope(r, (c[1] + c[2] - b[1] - b[2]) / run, (_lies(here[0], a + E) - _lies(here[0], a - E)) / (2.0 * E))
		var n1 := _slope(r, (c[1] + c[3] - b[1] - b[3]) / run, (_stays(here[0], a + E) - _stays(here[0], a - E)) / (2.0 * E))
		var p: Vector3 = r.p - anchor + r.r * side * here[0] + Vector3(0, here[1] - .03, 0)
		out.append([p, n0, Vector2(here[0], a), Vector2(here[2] + (.03 if here[2] > 0.0 else 0.0), here[3] + (.03 if here[3] > 0.0 else 0.0)), PackedFloat32Array([_moment(here[0], a), n1.x, n1.y, n1.z])])
	_add_row(_heap, out, side < 0)

func _slope(r: Dictionary, gx: float, ga: float) -> Vector3:
	return (Vector3.UP - r.r * side * gx - r.f * ga).normalized()

static func _earth_of() -> Dictionary:
	return {v = PackedVector3Array(), n = PackedVector3Array(), uv = PackedVector2Array(), uv2 = PackedVector2Array(), c = PackedFloat32Array(), index = PackedInt32Array(), rows = 0}

## One row more, knitted to the one before.
static func _add_row(h: Dictionary, line: Array, flipped: bool) -> void:
	for p: Array in line: h.v.append(p[0]); h.n.append(p[1]); h.uv.append(p[2]); h.uv2.append(p[3]); h.c.append_array(p[4])
	h.rows += 1
	if h.rows < 2: return
	var wide := line.size(); var uv2: PackedVector2Array = h.uv2
	for i in wide - 1:
		var q: int = (h.rows - 2) * wide + i
		if uv2[q] + uv2[q + 1] + uv2[q + wide] + uv2[q + wide + 1] == Vector2.ZERO: continue
		h.index.append_array(PackedInt32Array([q, q + 1, q + wide, q + 1, q + wide + 1, q + wide]) if flipped else PackedInt32Array([q, q + wide, q + 1, q + 1, q + wide, q + wide + 1]))

static func _mesh_of(h: Dictionary) -> ArrayMesh:
	var arrays := []; arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = h.v; arrays[Mesh.ARRAY_NORMAL] = h.n; arrays[Mesh.ARRAY_TEX_UV] = h.uv; arrays[Mesh.ARRAY_TEX_UV2] = h.uv2; arrays[Mesh.ARRAY_CUSTOM0] = h.c; arrays[Mesh.ARRAY_INDEX] = h.index
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	return mesh

static func _earth_mesh(rows: Array, flipped: bool = false) -> ArrayMesh:
	var h := _earth_of()
	for line: Array in rows: _add_row(h, line, flipped)
	return _mesh_of(h)

func _heap_done() -> void:
	var node := MeshInstance3D.new(); node.name = "Earth"
	node.mesh = _mesh_of(_heap); node.material_override = _earth
	node.extra_cull_margin = 1.5; node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	node.visibility_range_end = 1400.0
	add_child(node)
	_heap = {}

# ------------------------------------------------------------------ the rocks

## Twelve at a time: {rng, lots, grey, put, rest, next}.
var _lot := {}
func _rocks() -> void:
	if _lot.is_empty():
		_lot = {rng = RandomNumberGenerator.new(), lots = [], put = [], rest = [], next = 0}; _lot.rng.seed = int(row.seed) + 3
		for k in ROCKS: _lot.lots.append([])
		_lot.grey = _lot.rng.randf() < .35      # mostly gneiss, or mostly laterite
	var rng: RandomNumberGenerator = _lot.rng; var lots: Array = _lot.lots; var grey: bool = _lot.grey
	var put: Array = _lot.put              # (x, a, size): they do not stand in one another
	var rest: Array = _lot.rest
	var first: int = _lot.next; _lot.next += 12
	for i in range(first, first + 12):
		var big := i < 13
		var size := rng.randf_range(.38, .82) if big else (rng.randf_range(.16, .38) if i < 48 else rng.randf_range(.05, .15))
		var x := 0.0; var a := 0.0; var found := false
		for attempt in 12:
			x = rng.randf_range(inner + size + .1, 2.6 if big else 5.6)
			a = rng.randfn() * half * .34
			if absf(a) > half * .95: continue
			if _fits(put, x, a, size, .82): found = true; break
		if not found: continue
		put.append(Vector3(x, a, size))
		var r: Dictionary = Way.at(_line, a)
		var sits := _ground(r, x) + _lies(x, a) * (.8 if size > .15 else .98) + size * .40
		var from: Vector3 = r.p - anchor + r.r * side * x + Vector3(0, sits, 0)
		var moment := 2.0; var go := Vector3.ZERO
		if x - size < FREE + .15:
			# Off to the bank's side, where there is room for it.
			moment = clampf(_moment(x, a) - .05, .03, .90)
			var tx := 0.0; var ta := 0.0
			for attempt in 20:
				tx = rng.randf_range(FREE + .35 + size, 4.6 + size + attempt * .12); ta = a + rng.randf_range(-1.6, 1.6)
				if _fits(rest, tx, ta, size, .85): break
			rest.append(Vector3(tx, ta, size))
			var q: Dictionary = Way.at(_line, ta)
			go = q.p - anchor + q.r * side * tx + Vector3(0, _ground(q, tx) + _stays(tx, ta) * .6 + size * .42, 0) - from
		else: rest.append(Vector3(x, a, size))
		places.append([x, rest[-1].x, size])
		var turned := Basis.from_euler(Vector3(rng.randf() * TAU, rng.randf() * TAU, rng.randf() * TAU)).scaled(Vector3.ONE * size)
		var shade := rng.randf_range(.42, .56)
		var kind := rng.randf_range(.63, 1.0) if (rng.randf() < (.75 if grey else .22)) else rng.randf_range(0.0, .61)
		lots[i % ROCKS].append([Transform3D(turned, from), Color(shade, shade * rng.randf_range(.95, 1.03), shade * rng.randf_range(.92, 1.03), kind), Color(moment, go.x, go.y, go.z)])

func _rocks_made() -> void:
	for k in ROCKS:
		if _lot.lots[k].is_empty(): continue
		var node := _batch(_shared.rocks[k], _rock, _lot.lots[k]); node.name = "Rocks%d" % k
		add_child(node)
	_lot = {}

static func _fits(others: Array, x: float, a: float, size: float, close: float) -> bool:
	for o: Vector3 in others:
		if Vector2(o.x - x, o.y - a).length() < (o.z + size) * close: return false
	return true

static func _batch(mesh: Mesh, material: Material, lot: Array) -> MultiMeshInstance3D:
	var some := MultiMesh.new(); some.transform_format = MultiMesh.TRANSFORM_3D; some.use_colors = true; some.use_custom_data = true; some.mesh = mesh; some.instance_count = lot.size()
	var data := PackedFloat32Array(); var box := AABB(lot[0][0].origin, Vector3.ZERO)
	for one: Array in lot:
		var t: Transform3D = one[0]; var c: Color = one[1]; var m: Color = one[2]
		data.append_array(PackedFloat32Array([t.basis.x.x, t.basis.y.x, t.basis.z.x, t.origin.x, t.basis.x.y, t.basis.y.y, t.basis.z.y, t.origin.y, t.basis.x.z, t.basis.y.z, t.basis.z.z, t.origin.z, c.r, c.g, c.b, c.a, m.r, m.g, m.b, m.a]))
		box = box.expand(t.origin).expand(t.origin + Vector3(m.g, m.b, m.a))
	some.buffer = data
	some.custom_aabb = box.grow(1.6)
	var node := MultiMeshInstance3D.new(); node.multimesh = some; node.material_override = material
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED; node.visibility_range_end = 1400.0
	return node

## A broken block about a metre in radius: a ball cut by flat faces, its edges a little worn.
static func _boulder(seed: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new(); rng.seed = 100 + seed
	var cuts := []
	for i in 13: cuts.append([Vector3(rng.randfn(), rng.randfn(), rng.randfn()).normalized(), rng.randf_range(.56, .88)])
	var stretch := Vector3(rng.randf_range(.9, 1.25), rng.randf_range(.7, .95), rng.randf_range(.85, 1.1))
	var noise := FastNoiseLite.new(); noise.seed = seed; noise.frequency = .9
	var v := PackedVector3Array(); var index := PackedInt32Array()
	const N := 9
	# A cube's faces blown up to a ball: even enough, and few points.
	for up: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.UP, Vector3.DOWN, Vector3.BACK, Vector3.FORWARD]:
		var u := Vector3(up.y, up.z, up.x); var w := up.cross(u)
		var base := v.size()
		for i in N:
			for j in N:
				var d := (up + u * tan((i / float(N - 1) - .5) * PI * .5) + w * tan((j / float(N - 1) - .5) * PI * .5)).normalized()
				# (A soft least of the cuts: worn edges.)
				var sum := 1.0
				for cut in cuts:
					var c: float = d.dot(cut[0])
					if c > .05: sum += pow(c / cut[1], 18.0)
				v.append(d / pow(sum, 1.0 / 18.0) * (1.0 + .05 * noise.get_noise_3dv(d * 2.0)) * stretch)
		for i in N - 1:
			for j in N - 1:
				var q := base + i * N + j
				index.append_array(PackedInt32Array([q, q + N, q + 1, q + 1, q + N, q + N + 1]))
	# Its own normals, shared over the seams of the six faces.
	var sums := {}
	var key := func(p: Vector3) -> Vector3i: return Vector3i((p * 500.0).round())
	for t in range(0, index.size(), 3):
		var a := v[index[t]]; var b := v[index[t + 1]]; var c := v[index[t + 2]]
		var n := (c - a).cross(b - a)
		for p in [a, b, c]: sums[key.call(p)] = sums.get(key.call(p), Vector3.ZERO) + n
	var normals := PackedVector3Array()
	for p in v: normals.append((sums[key.call(p)] as Vector3).normalized())
	if normals[0].dot(v[0]) < 0.0:
		# (Seen from outside: the triangles' order is turned about.)
		for i in normals.size(): normals[i] = -normals[i]
		for t in range(0, index.size(), 3): var c := index[t + 1]; index[t + 1] = index[t + 2]; index[t + 2] = c
	var arrays := []; arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v; arrays[Mesh.ARRAY_NORMAL] = normals; arrays[Mesh.ARRAY_INDEX] = index
	var mesh := ArrayMesh.new(); mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

# ------------------------------------------------------------------ the bank

## The scar: from the crest, or as far as the bank goes up, to its foot, laid on whatever the bank is made of.
func _bank() -> void:
	if view.geo == null: return
	var r: Dictionary = Way.at(_line, 0.0)
	var foot := 4.0; var top := 4.0; var low := 0.0; var high := -INF
	var x := 3.6
	while x < 34.0:
		var p: Vector3 = r.p + r.r * side * x
		var h: float = view.geo.ground_at(p.x, p.z) - r.p.y
		if h < .8: foot = x; low = h
		if h > high + .12: high = h; top = x
		elif x > top + 3.0 and high > 1.5: break
		x += .8
	if high < 1.4: return
	var down: Vector3 = r.r * side * (foot - top) + Vector3(0, low - high, 0)
	var long := down.length() + 3.0
	down = down.normalized()
	var over: Vector3 = r.f.cross(down).normalized()
	if over.y < 0.0: over = -over
	var rng := RandomNumberGenerator.new(); rng.seed = int(row.seed) + 5
	for k in 2:
		var d := _scar(_shared.scar)
		d.size = Vector3(clampf(half * (1.35 if k == 0 else .7), 5.0, 15.0), 4.5, long * (1.0 if k == 0 else .72))
		var q: Dictionary = Way.at(_line, 0.0 if k == 0 else half * .45 * (1.0 if rng.randf() < .5 else -1.0))
		var middle: Vector3 = q.p - anchor + r.r * side * (foot + top) * .5 + Vector3(0, (low + high) * .5, 0) + down * long * (0.0 if k == 0 else .14)
		d.transform = Transform3D(Basis(over.cross(down), over, down), middle)
		d.modulate = Color(.62, .55, .55, .95)
		add_child(d)

# ------------------------------------------------------------------ the men

## Who works at it: pose, metres along (of its half length), metres towards the bank, when he comes (`done`).
const GANG := [["bar", -.74, .55, 0.0], ["stones", -.80, -.35, 0.0], ["shovel", .82, .9, 0.0], ["bar", .76, -.2, 0.0],
	["stones", -.30, .3, .48], ["shovel", .34, .5, .52], ["supervise", 1.3, 3.2, 0.0]]

func _man(i: int) -> void:
	if Way.too_late(row): return
	var who: Array = GANG[i]
	var watches: bool = who[0] == "supervise"
	var a: float = (absf(who[1]) * half + (1.5 if absf(who[1]) > .5 and not watches else .6)) * signf(who[1])
	var at: Dictionary = kit.along(row.edge, row.s, a)
	var way: int = int(at.way)
	var across: float = who[2] * side * way
	var home: Transform3D = kit.on_track(at.edge, at.s, across, anchor)
	# Facing the rocks, along the track; he who looks on faces the track.
	home.basis = home.basis * Basis(Vector3.UP, PI * .5 * signf(across) if watches else (0.0 if -signf(who[1]) * way > 0.0 else PI))
	var seed := fposmod(int(row.seed) * .271 + i * .3819, 1.0)
	var clear: Dictionary = kit.clear_place(at.edge, at.s, side * way, 3.3 + .5 * fposmod(seed * 7.7, 1.0), 30.0, kit.CLEAR_PEOPLE, _taken)
	if clear.is_empty(): return
	_taken.append([kit.track(clear.edge, clear.s, Vector3.ZERO) + kit.forward(clear.edge, clear.s).cross(Vector3.UP) * clear.side * clear.metres, .6])
	var aside: Transform3D = kit.beside(clear.edge, clear.s, clear.side, clear.metres, anchor)
	if watches: aside.basis = aside.basis * Basis(Vector3.UP, PI)      # (he keeps his eyes on the bank)
	men.append({man = kit.man(self, {pose = who[0], at = home, seed = seed, aside = aside}), from = who[3], clear = false})

func show_row(now: Dictionary) -> void:
	row = now
	if not ready_to_show: return
	var stage := str(row.stage)
	var done: float = float(row.get("done", 1.0)) if stage == "shut" else 1.0
	_banners.visible = Way.banners_stand(row)
	_earth.set_shader_parameter("done", done); _rock.set_shader_parameter("done", done)
	if stage != "shut" and row.on: _passed = float(row.clock)
	if not _gone and Way.have_gone(row, _passed):
		_gone = true
		for one in men: one.man.free_nodes()
		men.clear()
	if _green != null:
		_green.set_visible(stage == "after" and not _gone); _green.keep()
	Way.show_lights(_lamps, kit, row, not _gone)
	for one: Dictionary in men:
		var clear: bool = row.on or (stage != "shut" and float(row.near) < NEAR) or stage == "after" or done < one.from
		if clear != one.clear or not one.has("told"): one.man.stand_clear(clear, not one.has("told")); one.clear = clear; one.told = true
		one.man.keep()
