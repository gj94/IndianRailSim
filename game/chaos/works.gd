extends Node3D
## Track work (docs/chaos-view.md). A gang at a repair: men who heave the track over with crowbars in
## time, beaters and hand tampers at the sleepers, two with shovels at a heap and two who carry the
## ballast to the track, one at the fastenings, a supervisor in a white helmet; sleepers, rails and
## heaps laid out in the cess; by night a generator and two flood lamps.
## (Lookouts and boards: guard.gd.) When a train is near they stand clear, face it, and go back to work.
## Afterwards they walk off with their tools; the heaps stay.
const Piece := preload("res://game/chaos/piece.gd")
const NEAR := 700.0             # metres of the nearest train: stand clear (docs/chaos-contract.md)
const NEAREST := 60.0          # and in any case
const STANDS := 20.0           # seconds without moving: that train stands
const LEAVE := 150.0            # seconds after the end: everybody has gone
## Who is there: pose, metres along from the middle, metres across the track (+: to the men's side), facing
## ("in" to the track, "out" from it, "up"/"down" along it), work (kit.gd WORK where not given).
const GANG := [
	["bar", -1.7, 2.02, "in", Vector4(0, .16, -1.08, 0)], ["bar", -.85, 2.02, "in", Vector4(0, .16, -1.08, 0)], ["bar", 0.0, 2.02, "in", Vector4(0, .16, -1.08, 0)],
	["bar", .85, 2.02, "in", Vector4(0, .16, -1.08, 0)], ["bar", 1.7, 2.02, "in", Vector4(0, .16, -1.08, 0)],
	["beater", 6.0, 1.95, "in", Vector4(0, .04, -.82, 0)], ["beater", 6.6, -.02, "out", Vector4(0, .02, -.72, 0)],
	["tamper", -6.0, 1.52, "in", Vector4(0, -.02, -.5, 0)], ["tamper", -6.35, .22, "out", Vector4(0, -.02, -.5, 0)],
	["tamper", -8.1, 1.52, "in", Vector4(0, -.02, -.5, 0)], ["tamper", -7.8, .22, "out", Vector4(0, -.02, -.5, 0)],
	["shovel", 11.55, 3.75, "up", Vector4(0, .1, -1.12, 1.35)], ["shovel", 15.6, 3.85, "down", Vector4(0, .1, -1.12, -1.35)],
	["pan", 12.4, 2.75, "in", Vector4.ZERO], ["pan", 14.7, 2.75, "in", Vector4.ZERO],
	["spanner", -11.5, 1.3, "in", Vector4(0, .1, -.42, 0)], ["squat", 3.7, 1.55, "in", Vector4(.05, .16, -.55, 0)],
	["supervise", 3.4, 3.35, "in", Vector4.ZERO], ["stand", -3.6, 3.3, "in", Vector4.ZERO]]

var view
var kit
var anchor := Vector3.ZERO
var men: Array = []             # {man, who, seed, u}
var _row := {}
var _taken: Array = []          # places where something stands: [absolute, radius]
var _started := false
var _made := false              # the gang has been made
var _clear := false
var _near := INF
var _moved := 0.0
var _began := 0.0
var _night := -1
var _lamps: Node3D = null
var _banner: Node3D = null
var _left := false

static func warm(kit) -> Array:
	var out := []
	var tools := {}
	for who in GANG: tools[kit.POSES[who[0]][1]] = who[0]
	for name: String in kit.PERSONS:
		for tool: String in tools:
			if name != kit.PERSONS[0] and tool in ["bar", "beater", "tamper"]: continue
			var holder := Node3D.new(); out.append(holder)
			kit.man(holder, {pose = tools[tool], person = name, at = Transform3D.IDENTITY})
	for pair in [[_heap_mesh(0), _ballast(kit)], [_heap_mesh(1), _ballast(kit)], [_heap_mesh(2), _ballast(kit)], [_sleepers_mesh(), _concrete(kit)], [_rails_mesh(), kit.paint()],
		[_generator_mesh(), kit.paint()], [_mast_mesh(), kit.paint()], [_banner_mesh(), kit.paint()], [_lens_mesh(), kit.lit(LAMP_COLOUR, 22.0)]]:
		var node := MeshInstance3D.new(); node.mesh = pair[0]; node.material_override = pair[1]; out.append(node)
	var glow := Node3D.new(); out.append(glow); kit.glow(glow, Vector3.ZERO, GLOW_COLOUR, 16.0)
	return out

func setup(v, row: Dictionary) -> void:
	view = v; kit = v.kit; anchor = get_meta("anchor"); _row = row
	_taken = view.taken(int(row.number))
	_near = row.near; _moved = row.clock; _began = row.clock
	_clear = _train_near(row)
	if row.stage == "shut" or row.stage == "slow": _banner_up(row)

## The gang and what it has laid out, once the scenery there is known: nothing is put where a person or
## a stack of the lineside stands already.
func _start(row: Dictionary) -> void:
	_started = true
	view.later(self, func look_round(): _taken.append_array(kit.masts(row.edge, row.s, 60.0) + kit.standing(anchor, 64.0)))
	_lay_out()
	if row.stage != "after" or row.clock - row.since < LEAVE:
		for i in GANG.size(): view.later(self, _make.bind(i))
	view.later(self, func done(): _made = true)

## Whether they must stand clear. While the track is shut no train comes: one held at a signal within sight
## is no reason to stop work. When it is open again, any that runs is; one that stands still for a
## while before the place (its driver has stopped) lets them go on until it moves.
func _train_near(row: Dictionary) -> bool:
	if row.on: return true
	var near := float(row.near)
	if absf(near - _near) > .5 or is_inf(near) != is_inf(_near): _near = near; _moved = float(row.clock)
	if near < NEAREST: return true
	if row.stage == "shut": return false
	return near < NEAR and (float(row.clock) - _moved < STANDS or _moved == _began)

## A place of the work: metres along from the middle and across, + to the men's side.
func _spot(u: float, across: float) -> Dictionary:
	var at: Dictionary = kit.along(_row.edge, _row.s, u)
	return {edge = at.edge, s = at.s, across = across * int(_row.side) * int(at.way), way = at.way}

func _place(u: float, across: float, facing: String) -> Transform3D:
	var at := _spot(u, across)
	var home: Transform3D = kit.on_track(at.edge, at.s, at.across, anchor)
	var turn: float = {"up": 0.0, "down": PI, "in": PI * .5 * int(_row.side), "out": -PI * .5 * int(_row.side)}[facing] + (PI if int(at.way) < 0 else 0.0)
	home.basis = home.basis * Basis(Vector3.UP, turn)
	return home

func _make(i: int) -> void:
	var row := _row
	var who: Array = GANG[i]
	var seed := fposmod(float(int(row.seed) % 1000) * .137 + i * .3819 + .05, 1.0)
	var home := _place(who[1], who[2], who[3])
	var work: Vector4 = who[4]
	if who[0] == "pan":
		# (From the heap to where the track was opened, and emptied there, outside the rail.)
		var to := home.affine_inverse() * _place(-2.8 if i % 2 else 4.7, 1.9, "in")
		work = Vector4(to.origin.x, to.origin.y, to.origin.z, 0)
	var what := {pose = who[0], at = home, seed = seed, work = work, began = fposmod(kit.clock() - 20.0 - seed * 30.0, kit.WRAP)}
	if who[0] == "bar": what.began = kit.clock_at(row, row.clock - 30.0)
	if who[0] in ["bar", "beater", "tamper"]: what.person = kit.PERSONS[0]
	if who[0] == "beater": what.began = fposmod(kit.clock() - 20.0 - (.55 if who[3] == "out" else 0.0), kit.WRAP)
	var spot := _spot(who[1], who[2])
	var clear: Dictionary = kit.clear_place(spot.edge, spot.s, int(row.side) * int(spot.way), 3.3 + .5 * fposmod(seed * 7.7, 1.0), 24.0, kit.CLEAR_PEOPLE, _taken, 1.2)
	if clear.is_empty(): return   # (Nowhere to stand clear of the trains: he is not sent here.)
	what.aside = kit.beside(clear.edge, clear.s, clear.side, clear.metres, anchor)
	_taken.append([kit.world.graph.position(clear.edge, clear.s) + kit.forward(clear.edge, clear.s).cross(Vector3.UP) * clear.side * clear.metres, .62])
	var one := {man = kit.man(self, what), who = who, seed = seed, u = who[1]}
	men.append(one)
	if row.stage == "after": _walk_off(one, row)
	elif _clear: one.man.stand_clear(true, true); _watch(one.man, row)
	elif row.stage == "shut" and row.clock - row.since < 45.0: _walk_up(one, row)

## Along the cess, out of sight behind the growth beside the line.
func _away(one: Dictionary) -> Transform3D:
	var far: float = 46.0 + 14.0 * float(one.seed)
	var at := _spot(-far if one.u < 0 else far, 4.3 + one.seed)
	return kit.beside(at.edge, at.s, 1 if at.across > 0 else -1, absf(at.across), anchor)

func _walk_off(one: Dictionary, row: Dictionary) -> void:
	one.man.walk(_away(one), 4.0 + 50.0 * fposmod(one.seed * 5.3, 1.0) - (float(row.clock) - float(row.since)))

func _walk_up(one: Dictionary, row: Dictionary) -> void:
	one.man.walk(_away(one), float(row.clock) - float(row.since) - 6.0 * float(one.seed), true)
	one.came = true

func show_row(row: Dictionary) -> void:
	_row = row
	var dark: bool = kit.dark()
	if _night != int(dark): _show_lamps(dark)
	if _banner != null: _banner.visible = row.stage == "shut" and not row.on and float(row.near) > NEAREST
	if not _started and kit.settled(anchor, get_meta("far", INF)): _start(row)
	if not _made: return
	if row.stage == "after":
		if not _left:
			# (Whoever stands clear of the last train sets off from his work: he is let back to it first.)
			if _clear:
				_clear = false
				for one in men: one.man.stand_clear(false)
			elif float(row.clock) - float(row.since) > kit.LONGEST_WALK + 1.0 or men.is_empty():
				_left = true
				for one in men:
					if not one.man.clear: _walk_off(one, row)
		if float(row.clock) - float(row.since) > LEAVE and not men.is_empty():
			for one in men: one.man.free_nodes()
			men.clear(); _show_lamps(false)
		return
	var near := _train_near(row)
	if near != _clear:
		_clear = near
		for one in men:
			if one.get("came", false): one.came = false; one.man.settle()
			one.man.stand_clear(near)
			if not near: one.man.watch(0.0, 0.0)
	for one in men:
		if near: _watch(one.man, row)
		one.man.keep()

## Standing clear, he looks to where the train comes from, and at it while it passes.
func _watch(man, row: Dictionary) -> void:
	man.watch(0.0 if row.on or int(row.dir) == 0 else 1.15 * int(row.dir) * int(row.side))

# --- what lies there ---------------------------------------------------------------------

func _lay_out() -> void:
	for heap in [[13.55, 4.15, 0], [24.0, 4.0, 1], [31.5, 4.2, 2]]:
		view.later(self, func heap_(): _put(_heap_mesh(heap[2]), heap[0], heap[1], _ballast(kit), 1.5 if heap[0] < 20 else 1.1))
	view.later(self, func sleepers(): _put(_sleepers_mesh(), -19.0, 4.0, _concrete(kit), 1.6))
	view.later(self, func rails(): _put(_rails_mesh(), -36.0, 3.2, kit.paint(), 0.0))

## Red cloth across the track at both ends, while it is shut.
func _banner_up(row: Dictionary) -> void:
	view.later(self, func banner():
		_banner = Node3D.new(); add_child(_banner); _banner.visible = false
		for end in [-1.0, 1.0]: kit.thing(_banner, _banner_mesh(), _place(end * (float(row.metres) * .5 + 12.0), 0.0, "up"), 1500.0))

func _put(mesh: Mesh, u: float, across: float, material: Material, radius: float) -> void:
	# (Where another track, a post or a drop is in the way it lies a little further on, or not at all.)
	for more in [0.0, 1.2, -1.2, 2.4, -2.4, 5.0, -5.0, 8.0, 11.0]:
		var at := _spot(u + more, across)
		if not kit.is_clear(at.edge, at.s, 1 if at.across > 0 else -1, absf(at.across), kit.CLEAR_THINGS + minf(radius, 1.2) * .8, 1.3): continue
		if radius > 0.0:
			var free := true
			for end in [-1.1, 0.0, 1.1]:
				var part := _spot(u + more + end, across)
				free = free and kit.is_free(part.edge, part.s, part.across, _taken)
			if not free: continue
		kit.thing(self, mesh, _place(u + more, across, "up"), 1100.0, material)
		if radius > 0.0: _taken.append([kit.world.graph.position(at.edge, at.s) + kit.forward(at.edge, at.s).cross(Vector3.UP) * at.across, radius])
		return

const LAMP_COLOUR := Color(.92, .96, 1.0)
const GLOW_COLOUR := Color(.86, .93, 1.0)

func _show_lamps(on: bool) -> void:
	_night = int(on)
	if on and _row.stage == "after" and float(_row.clock) - float(_row.since) > LEAVE: on = false
	if not on:
		if _lamps != null: _lamps.queue_free(); _lamps = null
		return
	if _lamps != null: return
	_lamps = Node3D.new(); add_child(_lamps)
	for u in [-10.5, 9.3]: view.later(self, _make_lamp.bind(u, _lamps))
	view.later(self, _make_generator.bind(_lamps))

func _make_lamp(u: float, lamps) -> void:
	if not is_instance_valid(lamps) or lamps != _lamps: return
	var at := _place(u, 4.6, "in")
	kit.thing(_lamps, _mast_mesh(), at, 900.0)
	# The two heads look along the work from both ends, down on it.
	var head := at.origin + Vector3.UP * 3.45
	var aim := _place(signf(u) * 1.5, .6, "in").origin + Vector3.UP * .5
	var light := SpotLight3D.new()
	light.position = head; light.basis = Basis.looking_at(aim - head, Vector3.UP)
	light.light_color = Color(.88, .94, 1.0); light.light_energy = 26.0; light.light_volumetric_fog_energy = .12; light.spot_range = 36.0; light.spot_angle = 60.0
	light.spot_attenuation = .9; light.shadow_enabled = false; light.light_specular = .3
	light.distance_fade_enabled = true; light.distance_fade_begin = 420.0; light.distance_fade_length = 120.0
	_lamps.add_child(light)
	for x in [-.24, .24]:
		var lens: MeshInstance3D = kit.thing(_lamps, _lens_mesh(), Transform3D(light.basis, head + light.basis * Vector3(x, 0, -.09)), 900.0, kit.lit(LAMP_COLOUR, 22.0))
		lens.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	kit.glow(_lamps, head, GLOW_COLOUR, 16.0)

func _make_generator(lamps) -> void:
	if not is_instance_valid(lamps) or lamps != _lamps: return
	kit.thing(_lamps, _generator_mesh(), _place(-16.2, 4.7, "up"), 900.0)

# --- meshes ------------------------------------------------------------------------------

static var _meshes := {}

static func _ballast(kit) -> Material:
	return kit.wv.materials.ballast if kit.wv != null and kit.wv.materials.has("ballast") else kit.paint()

static func _concrete(kit) -> Material:
	return kit.wv.materials.concrete if kit.wv != null and kit.wv.materials.has("concrete") else kit.paint()

static func _lens_mesh() -> Mesh:
	if not _meshes.has("lens"):
		var box := BoxMesh.new(); box.size = Vector3(.3, .2, .02); _meshes.lens = box
	return _meshes.lens

## Ballast tipped in the cess: a long low heap, uneven, loose stones about its foot.
static func _heap_mesh(kind: int) -> ArrayMesh:
	var key := "heap%d" % kind
	if _meshes.has(key): return _meshes[key]
	var p := Piece.new(); p.plain = true; var rng := RandomNumberGenerator.new(); rng.seed = 11 + kind
	var length: float = [1.35, 1.9, 1.6][kind]; var width: float = [1.0, 1.05, .95][kind]; var high: float = [.72, .85, .6][kind]
	var noise := FastNoiseLite.new(); noise.seed = 5 + kind; noise.frequency = .9
	var rings := 9; var sides := 26
	var slope := func(q: float) -> float: return high * (1.0 - smoothstep(0.0, 1.0, minf(q, 1.0)) * .4 - minf(q, 1.0) * .6)
	for ring in rings + 1:
		var q := float(ring) / rings
		for i in sides + 1:
			var a := TAU * i / sides
			var out := Vector3(cos(a) * width, 0, sin(a) * length) * q * (1.0 + .16 * noise.get_noise_2d(cos(a) * 2.0 + 9.0, sin(a) * 2.0))
			out.y = slope.call(q) * (1.0 + .3 * noise.get_noise_2d(out.x * 1.7, out.z * 1.7)) + .05 * noise.get_noise_2d(out.x * 9.0, out.z * 9.0) - .06 * q
			p._put(out, Vector3.UP, Piece.INK.stone)
	for ring in rings:
		for i in sides:
			var k := ring * (sides + 1) + i
			p.indices.append_array([k, k + sides + 2, k + 1, k, k + sides + 1, k + sides + 2])
	p.smooth(0)
	var loose := p.points.size()
	for i in 90:
		var a := rng.randf() * TAU; var q := rng.randf_range(.5, 1.3)
		var size := rng.randf_range(.03, .06)
		var at := Vector3(cos(a) * width * q, maxf(0.0, slope.call(q)) + size * .2, sin(a) * length * q)
		p.box(at, Vector3(size, size * .8, size * 1.2), Piece.INK.stone, Basis.from_euler(Vector3(rng.randf() * 6, rng.randf() * 6, rng.randf() * 6)))
	# (Lit much as the heap they lie on: small stones, not dice.)
	for k in range(loose, p.points.size()): p.normals[k] = (p.normals[k] * .5 + Vector3.UP).normalized()
	_meshes[key] = p.mesh()
	return _meshes[key]

## New concrete sleepers, in three layers on battens, drawn in to the middle as the real ones.
static func _sleepers_mesh() -> ArrayMesh:
	if _meshes.has("sleepers"): return _meshes.sleepers
	var p := Piece.new(); p.plain = true
	for layer in 3:
		for i in 5 - layer:
			var x := (i - 2.0) * .33 + layer * .13; var y := .09 + layer * .3
			for part in [[-.95, .85, .235, .255], [0.0, 1.05, .185, .21], [.95, .85, .235, .255]]:
				p.box(Vector3(x, y + part[2] * .5, part[0]), Vector3(part[3], part[2], part[1]), Piece.INK.grey)
		for z in [-.75, .75]: p.box(Vector3(0, .045 + layer * .3, z), Vector3(1.75, .07, .09), Piece.INK.wood)
	_meshes.sleepers = p.mesh()
	return _meshes.sleepers

## Two rails on packing in the cess, 13 m, along the track.
static func _rails_mesh() -> ArrayMesh:
	if _meshes.has("rails"): return _meshes.rails
	var p := Piece.new(); var ink: int = Piece.INK.rust
	for x in [-.16, .13]:
		p.box(Vector3(x, .085, 0), Vector3(.15, .022, 13.0), ink); p.box(Vector3(x, .15, 0), Vector3(.018, .12, 13.0), ink)
		p.box(Vector3(x, .225, 0), Vector3(.072, .042, 13.0), ink)
	for i in 5: p.box(Vector3(0, .037, -5.6 + i * 2.8), Vector3(.62, .075, .13), Piece.INK.wood)
	_meshes.rails = p.mesh()
	return _meshes.rails

## A generator on its trolley: canopy, louvres, panel, exhaust, a can of diesel.
static func _generator_mesh() -> ArrayMesh:
	if _meshes.has("generator"): return _meshes.generator
	var p := Piece.new(); var ink := Piece.INK
	p.box(Vector3(0, .36, 0), Vector3(.72, .08, 1.35), ink.black)
	p.box(Vector3(0, .74, 0), Vector3(.68, .68, 1.2), ink.yellow); p.box(Vector3(0, 1.1, 0), Vector3(.72, .05, 1.26), ink.yellow)
	for i in 7:
		for x in [-.345, .345]: p.box(Vector3(x, .56 + i * .06, .25), Vector3(.02, .025, .5), ink.black)
	p.box(Vector3(-.345, .78, -.34), Vector3(.02, .34, .36), ink.grey); p.box(Vector3(-.36, .86, -.34), Vector3(.012, .08, .2), ink.black)
	for x in [-.36, .36]:
		for z in [-.42, .42]:
			p.rod(Vector3(x - .05, .2, z), Vector3(x + .05, .2, z), .2, ink.black, 12); p.rod(Vector3(x - .056, .2, z), Vector3(x + .056, .2, z), .09, ink.grey, 8)
	p.rod(Vector3(.2, 1.1, -.4), Vector3(.2, 1.42, -.4), .035, ink.rust, 8)
	p.rod(Vector3(0, .36, -.68), Vector3(0, .22, -1.35), .025, ink.black, 5); p.rod(Vector3(-.18, .22, -1.35), Vector3(.18, .22, -1.35), .025, ink.black, 5)
	p.box(Vector3(.75, .2, .4), Vector3(.2, .38, .3), ink.blue)
	_meshes.generator = p.mesh()
	return _meshes.generator

## A lamp mast on three legs with a bar for two heads.
static func _mast_mesh() -> ArrayMesh:
	if _meshes.has("mast"): return _meshes.mast
	var p := Piece.new(); var ink := Piece.INK
	p.rod(Vector3(0, .5, 0), Vector3(0, 3.35, 0), .028, ink.grey, 8)
	for i in 3:
		var out := Vector3(sin(TAU * i / 3), 0, cos(TAU * i / 3))
		p.rod(Vector3(0, 1.15, 0), out * .72, .02, ink.grey, 6); p.rod(Vector3(0, .5, 0), out * .38 + Vector3(0, .54, 0), .013, ink.grey, 5)
	p.box(Vector3(0, 3.33, 0), Vector3(.8, .045, .045), ink.grey)
	for x in [-.24, .24]: p.box(Vector3(x, 3.45, .03), Vector3(.34, .24, .12), ink.black)
	_meshes.mast = p.mesh()
	return _meshes.mast

## The banner flag: red cloth between two sticks, across the track that is shut.
static func _banner_mesh() -> ArrayMesh:
	if _meshes.has("banner"): return _meshes.banner
	var p := Piece.new(); var ink := Piece.INK
	for x in [-1.25, 1.25]: p.rod(Vector3(x, 0, 0), Vector3(x, 1.32, 0), .018, ink.wood, 6)
	for i in 10:
		for face in 2:
			var base := p.points.size()
			for q in [[0.0, 0.0], [.25, 0.0], [.25, .42], [0.0, .42]]:
				var x: float = -1.25 + i * .25 + q[0]
				p._put(Vector3(x, 1.27 - .09 * (1.0 - x * x / 1.5625) - q[1], .012 * sin(x * 7.0)), Vector3(0, .1, 1.0 if face else -1.0).normalized(), ink.red)
			p.indices.append_array([base, base + 2, base + 1, base, base + 3, base + 2] if face else [base, base + 1, base + 2, base, base + 2, base + 3])
	_meshes.banner = p.mesh()
	return _meshes.banner
