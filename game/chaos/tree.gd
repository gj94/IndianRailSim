extends Node3D
## A tree has come down across one track (docs/chaos-nature.md): a mango or a coconut palm on the coast, a neem in the dry
## country, the scenery's own trees laid down and cut up beforehand (tools/chaos-trees/). Its boughs are taken off and
## dragged to a heap beside the line, then the stem over the rails is sawn into lengths and rolled aside. Where each
## piece is goes by the row's `done` alone; between two readings the pieces are moved evenly, only while one is on
## its way and somebody is near enough to see it.
const Way := preload("res://game/chaos/way.gd")
const Regions := preload("res://game/scenery_regions.gd")
const TEX := "res://assets/textures/chaos/"
const KINDS := ["mango_tree", "neem_tree", "coconut_palm"]
const ROOT := {mango_tree = 7.7, neem_tree = 7.9, coconut_palm = 11.7}
## The stem's axis over the track's points where it crosses it: it rests on the rails (their tops are at .5).
const LIES := {mango_tree = .74, neem_tree = .70, coconut_palm = .66}
const BARK := {mango_tree = Color(.40, .37, .33), neem_tree = Color(.36, .31, .26), coconut_palm = Color(.60, .56, .49)}
const NEAR := 700.0
const SEEN := 450.0             # pieces are moved from frame to frame only this near
const BOUGHS_BY := .56          # `done` when the last bough is off
const BOUGH_TAKES := .055       # of `done`: on its way
const LOG_TAKES := .05
static var _shared := {}

var view
var kit
var anchor := Vector3.ZERO
var row := {}
var ready_to_show := false
var side := 1
var kind := ""
var pieces: Array = []          # {node, from: Transform3D, to: Transform3D, begins, takes, lift}
var men: Array = []
var _banners: Node3D
var _lamps := {}
var _green = null               # the man who shows green when it is over
var _passed := -1.0
var _gone := false
var _dust: Array = []           # {node, begins}
var _done := -1.0
var _taken: Array = []
var _lie := Transform3D.IDENTITY
var _r := Vector3.RIGHT
var _f := Vector3.FORWARD

static func shared() -> Dictionary:
	if not _shared.is_empty(): return _shared
	_shared = {trees = {}}
	var cut := StandardMaterial3D.new(); cut.albedo_texture = load(TEX + "cut_wood.png"); cut.roughness = .85
	var library = load("res://game/scenery_library.gd").new()
	for name: String in KINDS:
		var own: Array = library.asset(name)
		# (The scenery's bark is drawn by height above the root: lying down it would wind round the stem.)
		var bark := StandardMaterial3D.new(); bark.albedo_texture = load(TEX + "bark.png"); bark.albedo_color = BARK[name]; bark.roughness = .93
		if name == "coconut_palm": bark.uv1_scale = Vector3(.5, 4.0, 1.0)      # (rings, the scars of its leaves)
		bark.normal_enabled = true; bark.normal_texture = load(TEX + "bark_nor.png"); bark.normal_scale = .8
		var leaf: Material = own[0].mesh.surface_get_material(1).duplicate()
		# (Lit as a heap on the ground, not as a crown eight metres up.)
		leaf.set_shader_parameter("crown_height", -.6); leaf.set_shader_parameter("crown_share", .4)
		var parts := {}
		var scene: Node = (load("res://assets/models/chaos/fallen_%s.glb" % name) as PackedScene).instantiate()
		for node: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
			var materials := []
			for s in node.mesh.get_surface_count():
				var called := str(node.mesh.surface_get_material(s).resource_name)
				materials.append(leaf if called.begins_with("leaf") else (cut if called.begins_with("cut") else bark))
			parts[str(node.name)] = {mesh = node.mesh, at = node.position, materials = materials}
		scene.free()
		_shared.trees[name] = parts
	var litter := StandardMaterial3D.new(); litter.vertex_color_use_as_albedo = true; litter.vertex_color_is_srgb = true; litter.roughness = .8; litter.cull_mode = BaseMaterial3D.CULL_DISABLED
	_shared.merge({litter = litter, leaves = _litter_mesh(), mud = load(TEX + "mud.png")})
	return _shared

static func warm(kit) -> Array:
	var s := shared(); var out := []
	for name: String in KINDS:
		for part: String in ["crown_0", "log_0", "stump"]: out.append(_node(s.trees[name][part]))
	out.append(_litter(_flat([[Transform3D.IDENTITY]]))); out.append(_stain(Color.WHITE, 2.0))
	out.append_array(Way.men(kit, ["saw", "bar", "supervise", "stand"]))
	return out

static func _node(part: Dictionary) -> MeshInstance3D:
	var node := MeshInstance3D.new(); node.mesh = part.mesh
	for s in part.materials.size(): node.set_surface_override_material(s, part.materials[s])
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED; node.visibility_range_end = 1600.0; node.extra_cull_margin = .5
	return node

static func _stain(colour: Color, across: float) -> Decal:
	var d := Decal.new(); d.texture_albedo = shared().mud; d.modulate = colour; d.size = Vector3(across, 1.0, across); d.upper_fade = .2; d.lower_fade = .2
	d.cull_mask = 1048575 & ~(1 << 17); d.distance_fade_enabled = true; d.distance_fade_begin = 160.0; d.distance_fade_length = 60.0
	return d

func setup(chaos_view, first: Dictionary) -> void:
	view = chaos_view; kit = view.kit; row = first; anchor = get_meta("anchor")
	set_process(false)
	side = int(row.side) if int(row.side) != 0 else 1
	var dry: Dictionary = Regions.sample(anchor.x, anchor.z)
	kind = "neem_tree" if maxf(float(dry.get("east", 0.0)), float(dry.get("dry", 0.0))) > .5 else ("coconut_palm" if int(row.seed) % 5 < 2 else "mango_tree")
	_f = kit.forward(row.edge, row.s); _r = _f.cross(Vector3.UP) * side
	# Nobody is to stand where it lies, nor where its pieces go.
	_taken = view.taken(first.number)
	for x in [2.6, 4.6, 6.6, 8.6]: _taken.append([_at(x, 0.0) + anchor, 1.9])
	for i in 9: _taken.append([_at(6.3, _heap(i)) + anchor, 1.7])
	view.later(self, _lay_out)
	view.later(self, func(): _banners = Way.banners(self, kit, row))
	view.later(self, func(): _lamps = Way.lights(self, kit, row, -19.0, _taken))

## A place `x` metres from the track's middle towards the tree's side and `z` along, from the anchor; on the track's points.
func _at(x: float, z: float) -> Vector3:
	var at: Dictionary = kit.along(row.edge, row.s, z)
	return kit.track(at.edge, at.s, anchor) + kit.forward(at.edge, at.s).cross(Vector3.UP) * side * int(at.way) * x

func _ground(x: float, z: float) -> float:
	var at: Dictionary = kit.along(row.edge, row.s, z)
	return kit.ground(at.edge, at.s, x * side * int(at.way))

func _heap(i: int) -> float: return (5.6 + 2.3 * float(i >> 1)) * (1.0 if i % 2 else -1.0)

func _lay_out() -> void:
	shared()
	var parts: Dictionary = _shared.trees[kind]
	var root: float = ROOT[kind]; var lies: float = LIES[kind]
	# From the ground where it stood, over the track; it dips no deeper than its boughs let it.
	var foot := clampf(_ground(root, 0.0) + .32, -.7, 3.0)
	var along := Vector3(_r.x * root, foot - lies, _r.z * root).normalized()
	var z := along.cross(Vector3.UP).normalized()
	var turned := Basis(along, z.cross(along), z)
	# A little askew over the track, as trees fall.
	turned = Basis(Vector3.UP, ((int(row.seed) % 17) / 16.0 - .5) * .24) * turned
	_lie = Transform3D(turned, Vector3(0, lies, 0))
	var boughs := 0; var logs := 0
	while parts.has("crown_%d" % boughs): boughs += 1
	while parts.has("log_%d" % logs): logs += 1
	for i in boughs: view.later(self, _bough.bind(parts["crown_%d" % i], i, boughs))
	for i in logs: view.later(self, _log.bind(parts["log_%d" % i], i, logs))
	view.later(self, _stands.bind(parts, root))
	for i in 5: view.later(self, _leaves.bind(i))
	for i in GANG.size(): view.later(self, _man.bind(i))
	view.later(self, func(): _green = null if Way.too_late(row) else Way.flagman(self, kit, row, _taken))
	view.later(self, func(): ready_to_show = true; show_row(row))

func _bough(part: Dictionary, i: int, count: int) -> void:
	var node := _node(part); add_child(node); node.name = "Bough%d" % i
	var rng := RandomNumberGenerator.new(); rng.seed = int(row.seed) + i * 7
	var from := _lie * Transform3D(Basis.IDENTITY, part.at)
	var x := rng.randf_range(5.8, 6.8); var z := _heap(i)
	var to := Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(.85, .72, .85)), _at(x, z) + Vector3(0, _ground(x, z) + .42, 0))
	pieces.append({node = node, from = from, to = to, begins = .03 + (BOUGHS_BY - BOUGH_TAKES - .03) * i / maxf(1.0, count - 1.0), takes = BOUGH_TAKES, lift = .35})

func _log(part: Dictionary, i: int, count: int) -> void:
	var node := _node(part); add_child(node); node.name = "Log%d" % i
	var from := _lie * Transform3D(Basis.IDENTITY, part.at)
	# Cut from the thin end; laid along the track, clear of it.
	var turn := count - 1 - i
	var way := 1.0 if i % 2 else -1.0
	var z := way * (1.7 + .5 * float(i % 3) + (1.5 if i > 1 else 0.0)); var x := 3.45 + .35 * float(i % 3)
	var thick: float = part.mesh.get_aabb().size.y * .42
	var lying := Basis(_f, _r, _f.cross(_r)) * Basis(Vector3.RIGHT, i * 1.3)
	var to := Transform3D(lying, _at(x, z) + Vector3(0, _ground(x, z) + thick, 0))
	var begins := BOUGHS_BY + .05 + (.97 - LOG_TAKES - BOUGHS_BY - .05) * turn / maxf(1.0, count - 1.0)
	pieces.append({node = node, from = from, to = to, begins = begins, takes = LOG_TAKES, lift = .3})
	var dust := _stain(Color(1.7, 1.75, 1.6, .7), 1.05)
	dust.position = _lie * (part.at + Vector3(part.mesh.get_aabb().size.x * .5, 0, .15)) - Vector3(0, float(LIES[kind]) - .3, 0)
	dust.rotation.y = i * 1.9; dust.visible = false
	add_child(dust); _dust.append({node = dust, begins = begins - .02})

## What stays: the butt, the stump it broke from, and the earth torn up about it.
func _stands(parts: Dictionary, root: float) -> void:
	var butt := _node(parts.butt); butt.name = "Butt"; add_child(butt)
	# With the last length off it, its end comes down on the ground.
	var box: AABB = parts.butt.mesh.get_aabb(); var half := box.size.x * .5; var thick := box.size.y * .5
	var from := _lie * Transform3D(Basis.IDENTITY, parts.butt.at)
	var outer := from * Vector3(half, 0, 0); var inner := from * Vector3(-half, 0, 0)
	inner.y = _ground(parts.butt.at.x - half, 0.0) + thick * .62; outer.y = _ground(parts.butt.at.x + half, 0.0) + thick * .8
	var axis := (outer - inner).normalized(); var across := axis.cross(Vector3.UP).normalized()
	pieces.append({node = butt, from = from, to = Transform3D(Basis(axis, across.cross(axis), across), (outer + inner) * .5), begins = .955, takes = .012, lift = 0.0})
	# (The torn earth is not to colour the wood.)
	butt.layers = 1 << 17
	var stump := _node(parts.stump); stump.name = "Stump"; stump.layers = 1 << 17; add_child(stump)
	var foot := _lie * Vector3(root + .42, 0, 0); foot.y = _ground(root + .42, 0.0) + .08
	# (Made lying: its -X is up. It leans the way the tree went.)
	stump.transform = Transform3D(Basis(_f, .16 * side) * Basis(-Vector3.UP, _f.cross(-Vector3.UP), _f), foot)
	for k in 2:
		var torn := _stain(Color(.42, .40, .40, .9), 3.8 - k * 1.2)
		torn.position = foot + Vector3(_r.x * .3 * k, 0, _r.z * .3 * k); torn.rotation.y = k * 2.1; add_child(torn)

## Leaves and twigs all about.
var _fall: RandomNumberGenerator
var _fallen := PackedFloat32Array()
func _leaves(part: int) -> void:      # (in five steps: nothing here takes a millisecond)
	if part == 0: _fall = RandomNumberGenerator.new(); _fall.seed = int(row.seed) + 3
	var rng := _fall
	var lot := []
	for i in 46:
		var x := rng.randf_range(-1.6, 6.5); var z := rng.randfn() * 2.6
		if absf(absf(x) - .874) < .06: continue
		var y := _ground(x, z) + .015
		if absf(x) < 1.35: y = .30 if fposmod(z * 1.66, 1.0) < .6 else .325
		lot.append([Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(.45, .95)), _at(x, z) + Vector3(0, y, 0))])
	_fallen.append_array(_flat(lot))
	if part < 4: return
	var node := _litter(_fallen); node.name = "Leaves"; _fallen = PackedFloat32Array(); node.visibility_range_end = 120.0; add_child(node)

static func _flat(lot: Array) -> PackedFloat32Array:
	var data := PackedFloat32Array()
	for one in lot:
		var t: Transform3D = one[0]; var b := t.basis
		data.append_array(PackedFloat32Array([b.x.x, b.y.x, b.z.x, t.origin.x, b.x.y, b.y.y, b.z.y, t.origin.y, b.x.z, b.y.z, b.z.z, t.origin.z]))
	return data

static func _litter(data: PackedFloat32Array) -> MultiMeshInstance3D:
	var some := MultiMesh.new(); some.transform_format = MultiMesh.TRANSFORM_3D; some.mesh = shared().leaves; some.instance_count = data.size() / 12
	some.buffer = data
	var node := MultiMeshInstance3D.new(); node.multimesh = some; node.material_override = shared().litter
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	return node

## A few leaves and a twig, half a metre about.
static func _litter_mesh() -> ArrayMesh:
	var rng := RandomNumberGenerator.new(); rng.seed = 9
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 15:
		var twig := k > 11
		var at := Vector3(rng.randfn() * .16, rng.randf() * .012, rng.randfn() * .16)
		var d: Vector3 = Basis(Vector3.UP, rng.randf() * TAU) * Vector3(0, rng.randf_range(-.1, .2), 1).normalized() * (rng.randf_range(.08, .2) if twig else rng.randf_range(.045, .085))
		var s: Vector3 = d.cross(Vector3.UP).normalized() * (.004 if twig else rng.randf_range(.014, .024))
		var colour := Color("4a3a26") if twig else Color("3f5c1e").lerp(Color("7a6a2a"), pow(rng.randf(), 2.4))
		var quad := [at - d - s, at - d + s, at + d - s, at + d + s] if twig else [at - d, at - s, at + s, at + d]
		for i in [0, 1, 2, 2, 1, 3]: st.set_normal(Vector3.UP); st.set_color(colour); st.add_vertex(quad[i])
	return st.commit()

# ------------------------------------------------------------------ the men

## Pose, metres from the track's middle (+ to the tree's side), along, which way he faces along the line, from / until `done`.
const GANG := [["saw", 4.1, 1.35, -1.0, 0.0], ["saw", 1.7, -1.15, 1.0, .58], ["bar", .2, 1.5, -1.0, .60], ["stand", 2.3, -4.6, 1.0, 0.0], ["supervise", 3.2, 4.4, -1.0, 0.0]]

func _man(i: int) -> void:
	if Way.too_late(row): return
	var who: Array = GANG[i]
	var home := Transform3D(Basis.looking_at(_f * who[3], Vector3.UP), _at(who[1], who[2]) + Vector3(0, _ground(who[1], who[2]), 0))
	var seed := fposmod(int(row.seed) * .331 + i * .3819, 1.0)
	var at: Dictionary = kit.along(row.edge, row.s, who[2] * 2.0)
	var clear: Dictionary = kit.clear_place(at.edge, at.s, side * int(at.way), 3.3 + .4 * fposmod(seed * 7.7, 1.0), 30.0, kit.CLEAR_PEOPLE, _taken)
	if clear.is_empty(): return
	_taken.append([kit.track(clear.edge, clear.s, Vector3.ZERO) + kit.forward(clear.edge, clear.s).cross(Vector3.UP) * clear.side * clear.metres, .6])
	var what := {pose = who[0], at = home, seed = seed, aside = kit.beside(clear.edge, clear.s, clear.side, clear.metres, anchor)}
	if who[0] == "saw":
		# The cut's top, as high as the stem is before him.
		var top := (_lie * Vector3(who[1], 0, 0)).y + .28 - home.origin.y
		what.work = Vector4(0, clampf(top, .3, 1.1), -absf(who[2]), .5)
	men.append({man = kit.man(self, what), from = who[4], clear = false})

func show_row(now: Dictionary) -> void:
	row = now
	if not ready_to_show: return
	var stage := str(row.stage)
	var done: float = float(row.get("done", 1.0)) if stage == "shut" else 1.0
	_banners.visible = Way.banners_stand(row)
	var first := _done < 0.0
	if first or absf(done - _done) > .02 or float(get_meta("far", 0.0)) > SEEN: _put(done, first)
	elif done != _done: set_process(true)
	for one in _dust: one.node.visible = done > one.begins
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

func _process(delta: float) -> void:
	var done: float = float(row.get("done", 1.0)) if str(row.stage) == "shut" else 1.0
	_put(move_toward(lerpf(_done, done, 1.0 - exp(-delta * 3.0)), done, delta * .00005), false)
	if absf(_done - done) < 1e-6: set_process(false)

func _put(done: float, all: bool) -> void:
	var before := _done
	_done = done
	for piece: Dictionary in pieces:
		var was := clampf((before - piece.begins) / piece.takes, 0.0, 1.0); var t := clampf((done - piece.begins) / piece.takes, 0.0, 1.0)
		if t == was and not all: continue
		t = smoothstep(0.0, 1.0, t)
		var at: Transform3D = (piece.from as Transform3D).interpolate_with(piece.to, t)
		at.origin.y += piece.lift * sin(t * PI)
		piece.node.transform = at
