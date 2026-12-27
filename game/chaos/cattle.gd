extends Node3D
## Cattle on the line (docs/chaos-view.md): cows and buffaloes that walk up from beside the line, stand about
## on the track, amble a few steps, and are driven off by a man with a stick; then they graze beside it.
## The simulation says when they are on the line and when they leave (docs/chaos-contract.md). Whatever it
## says, none is on the track when a train is upon it: they get out of its way in time.
##
## Each animal is told one walk at a time (game/shaders/chaos_animal.gdshader does it).
const LineLife := preload("res://game/line_life.gd")
const Models := preload("res://game/line_life_models.gd")
const SHADER := "res://game/shaders/chaos_animal.gdshader"
const KINDS := ["ll_cow", "ll_buffalo"]
const FAR := 1300.0
const CLEAR := 3.6              # metres from any track's middle for an animal's own: the gauge and half its length
const WALK := 1.05              # m/s to the track and about on it
const LEAVES := 1.7             # when they are driven off
const RUNS := 2.6               # with a train upon them
const FLEE := 9.0               # seconds before a train is there
const SPREAD := 17.0            # metres each way along the track
const LAMP_BEFORE := 13.0        # metres before the middle of them: his lantern at night
const BODY := 2.7               # no two nearer than this

static var _animals := {}
var view
var kit
var anchor := Vector3.ZERO
var herd: Array = []            # {nodes, seed, size, off: spot, on: [spots], at, from, to, start, takes, k}
var man = null
var _lanterns: Array = []        # his, set up beside them at night: a driver who stops 100 m short sees what he waits for
var _row := {}
var _taken: Array = []
var _started := false
var _made := false
var _on := false
var _fled := -1.0               # `since` of the stage they left before their time
var _coming := {}
var _soon := INF                # seconds until a train is there

static func animal(name: String) -> Dictionary:
	if _animals.has(name): return _animals[name]
	var part: Dictionary = LineLife._load_models().get(name, {}) if _loaded.is_empty() else _loaded.get(name, {})
	return part

static var _loaded := {}
static func _load() -> void:
	if not _animals.is_empty(): return
	_loaded = LineLife._load_models()
	for name: String in KINDS:
		if not _loaded.has(name): continue
		var from: ShaderMaterial = _loaded[name].material
		var m := ShaderMaterial.new(); m.shader = load(SHADER)
		for uniform in from.shader.get_shader_uniform_list():
			var value = from.get_shader_parameter(uniform.name)
			if value != null: m.set_shader_parameter(uniform.name, value)
		_animals[name] = {mesh = _loaded[name].mesh, material = m, pose = _loaded[name].pose}
	_loaded = {}

static func warm(kit) -> Array:
	_load()
	var out := []
	for name: String in _animals:
		var node := MeshInstance3D.new(); node.mesh = _animals[name].mesh; node.material_override = _animals[name].material; out.append(node)
	var holder := Node3D.new(); out.append(holder)
	kit.man(holder, {pose = "drive", person = "elder_mundu", vest = false, helmet = false, cape = false, lamp = false, at = Transform3D.IDENTITY})
	kit.lantern(holder, Vector3.ZERO); kit.thing(holder, _stake_mesh(), Transform3D.IDENTITY)
	return out

func setup(v, row: Dictionary) -> void:
	view = v; kit = v.kit; anchor = get_meta("anchor"); _row = row
	_taken = view.taken(int(row.number))
	_load()

func _start() -> void:
	_started = true
	view.later(self, func look_round(): _taken.append_array(kit.masts(_row.edge, _row.s, 40.0) + kit.standing(anchor, 40.0)))
	for i in mini(9, int(_row.get("count", 5))): view.later(self, _make.bind(i))
	view.later(self, _make_man)
	# On a stake, on the side trains come from: it lights the flanks the driver sees. (On both, on a double line.)
	for way in ([-1, 1] if int(_row.get("dir", 0)) == 0 else [-int(_row.dir)]): view.later(self, _make_lantern.bind(way))
	view.later(self, func done(): _made = true; _on = _wanted(_row))

static func _r(seed: float, k: float) -> float: return fposmod(sin(seed * 91.3 + k * 37.7) * 4375.85, 1.0)

## {place (this part's own space), across, ...} beside the track (`grass`) or on it.
func _spot(edge: String, s: float, across: float) -> Vector3:
	var p: Vector3 = kit.track(edge, s, anchor) + kit.forward(edge, s).cross(Vector3.UP) * across
	p.y += kit.ground(edge, s, across)
	return p

func _make(i: int) -> void:
	var seed := fposmod(float(int(_row.seed) % 997) * .173 + i * .3819, 1.0)
	var name: String = KINDS[1] if _r(seed, 1.0) < .3 and _animals.has(KINDS[1]) else KINDS[0]
	if not _animals.has(name): return
	var u := ((i + .5) / float(_row.get("count", 5)) - .5) * 2.0 * SPREAD
	var one := {seed = seed, size = lerpf(.82, 1.08, _r(seed, 2.0)), on = [], nodes = []}
	# Where it grazes: clear of every track by its own length.
	var at: Dictionary = kit.along(_row.edge, _row.s, u + _r(seed, 3.0) * 4.0)
	var grass: Dictionary = kit.clear_place(at.edge, at.s, int(_row.side) * int(at.way), 5.0 + 3.6 * _r(seed, 4.0), 30.0, CLEAR, _taken, 1.7)
	if grass.is_empty(): grass = kit.clear_place(at.edge, at.s, int(_row.side) * int(at.way), 4.3, 40.0, CLEAR, _taken, 1.7)
	if grass.is_empty(): return
	one.off = _spot(grass.edge, grass.s, grass.side * grass.metres)
	_taken.append([one.off + anchor, 2.3])
	one.side = grass.side; one.edge = grass.edge
	# Where it stands on the line: three places in turn, not in another's way. On a double line some go over to the other track.
	var over := 0.0
	if int(_row.get("dir", 0)) == 0 and _r(seed, 5.0) < .35: over = -4.7 * int(_row.side)
	for k in 3:
		var spot := Vector3.ZERO
		for try in 6:
			var there: Dictionary = kit.along(_row.edge, _row.s, u + (_r(seed, 6.0 + k + try * 2.7) - .5) * 3.4)
			spot = _spot(there.edge, there.s, (over + (_r(seed, 9.0 + k + try * 1.9) - .5) * 1.5) * int(there.way))
			if herd.all(func(other): return other.on.all(func(p): return p.distance_to(spot) > BODY)): break
		one.on.append(spot)
	var node := MeshInstance3D.new()
	node.mesh = _animals[name].mesh; node.material_override = _animals[name].material
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	node.visibility_range_end = FAR
	node.custom_aabb = AABB(Vector3(-40, -4, -40), Vector3(80, 9, 80))
	add_child(node)
	one.node = node
	herd.append(one)
	var begun := float(_row.clock) - float(_row.since)
	one.k = 0
	if _wanted(_row):
		if begun < 25.0: _stand(one, one.off, 0.0); _walk(one, one.on[0], WALK, _r(seed, 12.0) * 8.0 - begun, 1.0)
		else: _stand(one, one.on[0], 1.0)
	else: _stand(one, one.off, 0.0)

func _heading(one: Dictionary, k: int, on: bool) -> float:
	var f: Vector3 = kit.forward(_row.edge, _row.s)
	var along_ := atan2(-f.x, -f.z)
	# (On the line most stand across it or askew; at the grass any way.)
	return along_ + ((_r(one.seed, 20.0 + k) - .5) * 2.4 + (PI if _r(one.seed, 30.0 + k) < .5 else 0.0) + PI * .5 if on else _r(one.seed, 40.0 + k) * TAU)

func _tell(one: Dictionary) -> void:
	var node: MeshInstance3D = one.node
	node.set_instance_shader_parameter(&"who", Vector4(one.seed, one.size, one.start, one.takes))
	node.set_instance_shader_parameter(&"from_at", Vector4(one.from.x, one.from.y, one.from.z, one.faced))
	node.set_instance_shader_parameter(&"to_at", Vector4(one.to.x, one.to.y, one.to.z, one.faces))
	node.set_instance_shader_parameter(&"bank", one.bank)
	node.set_instance_shader_parameter(&"doing", Vector4(one.did, one.does, 0, 0))

func _stand(one: Dictionary, place: Vector3, up: float) -> void:
	one.merge({from = place, to = place, start = fposmod(kit.clock() - 500.0, kit.WRAP), takes = .1, faced = _heading(one, one.k, up > .5), bank = Vector4(.3, place.y, .7, place.y), did = up, does = up, until = _row.clock, busy = 0.0}, true)
	one.faces = one.faced
	_tell(one)

## Where it is now, in this part's space, as the shader has it.
func place_of(one: Dictionary) -> Vector3:
	var since: float = fposmod(kit.clock() - one.start + 64.0, kit.WRAP) - 64.0
	var q := clampf(since / maxf(one.takes, .1), 0.0, 1.0)
	q = lerpf(q, smoothstep(0.0, 1.0, q), .25)
	return (one.from as Vector3).lerp(one.to, q)

func _walk(one: Dictionary, to: Vector3, pace: float, after: float, up: float) -> void:
	var from := place_of(one)
	var way := Vector2(to.x - from.x, to.z - from.z).length()
	if way < .4: return
	one.faced = one.faces if from.distance_to(one.to) < .3 or one.takes <= .11 else atan2(-(one.to.x - one.from.x), -(one.to.z - one.from.z))
	one.from = from; one.to = to; one.takes = way / pace + .6
	one.start = fposmod(kit.clock() + after, kit.WRAP)
	one.did = one.does; one.does = up; one.k += 1
	one.faces = _heading(one, one.k, up > .5)
	# Over the shoulder of the bed: where the way crosses 1.95 m and 2.9 m from the outermost track.
	var f: Vector3 = kit.forward(_row.edge, _row.s); var out := f.cross(Vector3.UP) * int(_row.side)
	var a := from.dot(out); var b := to.dot(out)
	var bed: float = kit.ground(_row.edge, _row.s, 1.9)
	one.bank = Vector4(.3, lerpf(from.y, to.y, .3), .7, lerpf(from.y, to.y, .7))
	if (a - 2.4) * (b - 2.4) < 0.0:
		var q1 := clampf((1.95 - a) / (b - a), .02, .98); var q2 := clampf((2.9 - a) / (b - a), .02, .98)
		var rail: float = kit.track(_row.edge, _row.s, anchor).y
		one.bank = Vector4(q1, rail + bed, q2, rail - .11) if q1 < q2 else Vector4(q2, rail - .11, q1, rail + bed)
	one.until = float(_row.clock) + after + one.takes
	_tell(one)

## On the line, by its row: unless a train is so near that they are off in the time that is left.
func _wanted(row: Dictionary) -> bool:
	if row.stage != "on": _fled = -1.0; return false
	if _fled == float(row.since): return false
	var near := float(row.near)
	if row.on or near < 15.0 or _soon < FLEE + 1.5:
		_fled = float(row.since); return false
	# (Driven off so that the last is clear when the simulation has them gone.)
	return float(row.get("leaves_at", -1.0)) < 0.0 or float(row.clock) < float(row.leaves_at) - 7.0

func show_row(row: Dictionary) -> void:
	_row = row
	_soon = kit.coming(_coming, row)
	if not _started and kit.settled(anchor, get_meta("far", INF)): _start()
	if not _made: return
	var on := _wanted(row)
	var hurry: bool = _fled >= 0.0
	if on != _on:
		_on = on
		for one in herd:
			if on: _walk(one, one.on[0], WALK, _r(one.seed, 12.0) * 8.0, 1.0)
			else: _walk(one, one.off, RUNS if hurry else LEAVES, _r(one.seed, 13.0) * (.6 if hurry else 2.0), 0.0)
	elif on:
		for one in herd:
			# A few steps to another place now and then.
			if float(row.clock) > one.until + 14.0 + 40.0 * _r(one.seed, 50.0 + one.k): _walk(one, one.on[one.k % 3], WALK * .8, 0.0, 1.0)
	else:
		for one in herd:
			if place_of(one).distance_to(one.off) > .6 and float(row.clock) > one.until + 1.0: _walk(one, one.off, LEAVES, 0.0, 0.0)
	for lantern: Node3D in _lanterns: lantern.visible = kit.dark() and row.stage == "on"
	if man != null:
		# He is on the line behind them only while it is his to be there: no train near.
		var drives: bool = row.stage == "on" and (not on or not (row.get("whistling", []) as Array).is_empty() or float(row.clock) - float(row.since) > 60.0) and not row.on and float(row.near) > 120.0 and _soon > FLEE + 3.0
		man.stand_clear(not drives)
		man.keep()
	for one in herd:
		# (The people's clock comes round: an old walk is moved up so that it stays past.)
		if fposmod(kit.clock() - one.start + 64.0, kit.WRAP) - 64.0 > 1500.0: one.start = fposmod(kit.clock() - 500.0, kit.WRAP); one.takes = .1; _tell(one)

func _make_lantern(way: int) -> void:
	var from: Dictionary = kit.along(_row.edge, _row.s, LAMP_BEFORE * way)
	var at: Dictionary = kit.clear_place(from.edge, from.s, int(_row.side) * int(from.way), 3.3, 12.0, kit.CLEAR_THINGS, _taken, 1.5)
	if at.is_empty(): return
	var place: Transform3D = kit.on_track(at.edge, at.s, at.side * at.metres, anchor)
	_taken.append([place.origin + anchor, .4])
	var lantern: Node3D = kit.lantern(self, place.origin + Vector3.UP * 1.75, 40.0, 32.0); lantern.visible = false; _lanterns.append(lantern)
	kit.thing(lantern, _stake_mesh(), Transform3D(Basis.IDENTITY, Vector3(0, -1.75, 0)), 300.0)
	for light: OmniLight3D in lantern.find_children("*", "OmniLight3D", true, false):
		light.position.y = .5; light.distance_fade_begin = 500.0; light.distance_fade_length = 150.0; light.omni_attenuation = 1.0

static var _stake: ArrayMesh = null
static func _stake_mesh() -> ArrayMesh:
	if _stake == null:
		var p := preload("res://game/chaos/piece.gd").new()
		p.rod(Vector3(0, -.3, 0), Vector3(0, 1.85, 0), .02, p.INK.wood, 5)
		_stake = p.mesh()
	return _stake

func _make_man() -> void:
	var u := -SPREAD - 2.5
	var at: Dictionary = kit.along(_row.edge, _row.s, u)
	var aside: Dictionary = kit.clear_place(at.edge, at.s, int(_row.side) * int(at.way), 3.6, 24.0, kit.CLEAR_PEOPLE, _taken, 1.5)
	if aside.is_empty(): return
	var home: Transform3D = kit.on_track(at.edge, at.s, 0.0, anchor)
	if int(at.way) < 0: home.basis = home.basis * Basis(Vector3.UP, PI)
	var there: Transform3D = kit.beside(aside.edge, aside.s, aside.side, aside.metres, anchor)
	_taken.append([there.origin + anchor, .8])
	man = kit.man(self, {pose = "drive", person = "elder_mundu", at = home, aside = there, seed = fposmod(float(int(_row.seed) % 89) * .29, 1.0), vest = false, helmet = false, cape = false, lamp = false, delay = 0.0})
	man.stand_clear(true, true)
