extends Node3D
## A signal that has failed (docs/chaos-view.md): the maintainer comes along the line with his helper. He sets a
## ladder to the side of the head, where the driver sees him beside it, and works there; the helper stands on the cess
## a few steps beyond the post and shows red to the train, by night with a lamp; behind him the open case, the tools and by
## night a work lamp. (Beyond it: the train waits a few metres before its signal, and he is to be seen from its cab.) A head that hangs from a gantry, or a post with no room beside it, has no man on a
## ladder: he works at the case. Afterwards he climbs down and they walk off.
const Piece := preload("res://game/chaos/piece.gd")
const RUNG := 4.0               # over the track's height: the rung he stands on, his hands at the head's side
const HELPER := 5.0             # metres beyond the post
const CASE := 9.5
const CLIMB := 6.0
const PACK := 7.0               # seconds after the end: he is down
const LEAVE := 90.0

var view
var kit
var anchor := Vector3.ZERO
var top = null                  # on the ladder
var foot = null                 # the same man before he climbs and after
var helper = null
var _row := {}
var _taken: Array = []
var _started := false
var _made := false
var _foot := Transform3D.IDENTITY
var _ladder := Transform3D.IDENTITY
var _on_post := true
var _away := Transform3D.IDENTITY
var _comes := 0.0               # seconds from the stage's beginning to his being at the foot
var _things: Node3D = null
var _lantern: Node3D = null
var _lamp: Node3D = null         # hung on the ladder at his knees: he would be lost in the dark beside the red light
var _staff: Node3D = null
var _go: Node3D = null           # the same staff with a green flag: the man himself is behind the post for a driver who stopped at it
var _step := ""

static func warm(kit) -> Array:
	var out := []
	for pose in ["ladder", "squat", "stand", "flagman"]:
		var holder := Node3D.new(); out.append(holder)
		kit.man(holder, {pose = pose, person = kit.PERSONS[0], at = Transform3D.IDENTITY})
	for pair in [[_case_mesh(), kit.paint()], [_ladder_mesh(), kit.paint()], [_staff_mesh(), kit.paint()], [_staff_mesh("green"), kit.paint()], [kit.bag_mesh(), kit.paint()], [kit.lantern_mesh(), kit.lit(Color(1.0, .86, .6), 9.0)]]:
		var node := MeshInstance3D.new(); node.mesh = pair[0]; node.material_override = pair[1]; out.append(node)
	return out

func setup(v, row: Dictionary) -> void:
	view = v; kit = v.kit; anchor = get_meta("anchor"); _row = row
	_taken = view.taken(int(row.number))

## The signal's own frame (game/world_view.gd _build_signal): -Z to the train that comes, +X to its driver's left.
func _start() -> void:
	_started = true
	var sig: Dictionary = kit.world.signals.get(_row.get("signal_id", ""), {})
	if sig.is_empty(): _made = true; return
	var place := {head = Vector2(2.9, 0), post = true}
	if kit.wv != null: place = kit.wv._signal_place(_row.signal_id)
	var fwd: Vector3 = kit.world.graph.tangent(sig.edge, sig.s, sig.dir); fwd.y = 0; fwd = fwd.normalized()
	var left := Vector3.UP.cross(fwd).normalized()
	var base: Vector3 = kit.track(sig.edge, sig.s, anchor) + left * place.head.x + fwd * place.head.y
	var frame := Transform3D(Basis.looking_at(-fwd, Vector3.UP), base)
	var outward := -1.0 if place.head.x < 0.0 else 1.0
	var lift := float(place.get("lift", 0.0))
	# The ladder leans on the head's side, away from its road, and he faces the head.
	var turn := Basis(Vector3.UP, PI * .5 * outward)
	_ladder = frame * Transform3D(turn, Vector3(outward * 1.08, RUNG + lift, .12))
	_foot = frame * Transform3D(turn, Vector3(outward * 1.72, 0, .12))
	_on_post = place.get("post", true) and kit.clear_at(_foot.origin + anchor, kit.CLEAR_THINGS)
	var side := int(-outward) * int(sig.dir)               # the post's side in the edge's own direction
	_taken.append([base + anchor, 1.0]); _taken.append([_foot.origin + anchor, .8])
	var things: Array = kit.masts(sig.edge, sig.s, 60.0) + kit.standing(base + anchor, 40.0)
	var stands := _near_side(kit.along(sig.edge, sig.s, HELPER * int(sig.dir)), side, things, [4.6, 5.2, 3.8, 3.2])
	if stands.is_empty(): _made = true; return
	var flagman: Transform3D = kit.on_track(stands.edge, stands.s, stands.side * stands.metres, anchor)
	flagman.basis = Basis.looking_at((-fwd + _inward(stands) * .2).normalized(), Vector3.UP)
	_taken.append([flagman.origin + anchor, 1.2])
	var stood := _near_side(kit.along(sig.edge, sig.s, CASE * int(sig.dir)), side, things, [3.3, 3.8, 4.4])
	if stood.is_empty(): _made = true; return
	# (Its open front to the train and the track.)
	var case_at: Transform3D = kit.on_track(stood.edge, stood.s, stood.side * stood.metres, anchor)
	case_at.basis = Basis.looking_at((-fwd + _inward(stood) * .8).normalized(), Vector3.UP)
	var bench := case_at * Transform3D(Basis(Vector3.UP, PI), Vector3(0, 0, -.95))
	_taken.append([case_at.origin + anchor, 1.3])
	if not _on_post: _foot = bench
	_foot.origin.y = _land(sig, _foot.origin)
	var from: Dictionary = kit.along(sig.edge, sig.s, 50.0 * int(sig.dir))
	_away = kit.beside(from.edge, from.s, side * int(from.way), 4.4, anchor)
	_comes = Vector2(_away.origin.x - flagman.origin.x, _away.origin.z - flagman.origin.z).length() / 1.3 + 2.5
	view.later(self, func things():
		_things = Node3D.new(); add_child(_things); _things.visible = false
		kit.thing(_things, _case_mesh(), case_at, 900.0)
		if _on_post: kit.thing(_things, _ladder_mesh(), frame * Transform3D(turn, Vector3(0, lift, .12)), 900.0)
		# A red flag on a staff over the case, seen from much farther than the one in his hand.
		var staff := case_at * Transform3D(Basis.IDENTITY, Vector3(-.62, 0, -.1)); staff.basis = flagman.basis
		_staff = kit.thing(_things, _staff_mesh(), staff, 1200.0)
		_go = kit.thing(_things, _staff_mesh("green"), staff, 1200.0); _go.visible = false
		var bag := case_at * Transform3D(Basis(Vector3.UP, .4), Vector3(-.75 if case_at.basis.x.dot(_inward(stood)) > 0.0 else .75, 0, -.35)); bag.origin.y = _land(sig, bag.origin)
		kit.thing(_things, kit.bag_mesh(), bag, 300.0)
		_lantern = kit.lantern(_things, case_at.origin + Vector3.UP * 1.4, 7.0, 11.0); _lantern.visible = false
		if _on_post:
			_lamp = kit.lantern(_things, frame * Vector3(outward * (.55 + (6.0 - RUNG - .3) * .13), RUNG + lift + .3, -.22), 2.4, 5.0); _lamp.visible = false)
	view.later(self, func helper_():
		helper = kit.man(self, {pose = "flagman", at = flagman, seed = fposmod(float(int(_row.seed) % 71) * .37 + .2, 1.0), person = kit.PERSONS[0], aside = _away}); helper.set_visible(false))
	view.later(self, func foot_(): foot = _maintainer("stand" if _on_post else "squat", _foot, _away); foot.set_visible(false))
	if _on_post:
		view.later(self, func top_():
			var below := _foot; below.basis = _ladder.basis
			top = _maintainer("ladder", _ladder, below); top.seconds = CLIMB; top.delay = 0.0; top.set_visible(false))
	view.later(self, func done(): _made = true)

func _inward(at: Dictionary) -> Vector3: return -kit.forward(at.edge, at.s).cross(Vector3.UP) * int(at.side)

## A clear place beside the track near `at`, on the post's side, else on the other.
func _near_side(at: Dictionary, side: int, things: Array, out: Array) -> Dictionary:
	for metres: float in out:
		var found: Dictionary = kit.clear_place(at.edge, at.s, side * int(at.way), metres, 9.0, kit.CLEAR_PEOPLE, _taken + things, 1.5)
		if not found.is_empty(): return found
	return kit.clear_somewhere(at.edge, at.s, side * int(at.way), _taken + things)

func _maintainer(pose: String, at: Transform3D, aside: Transform3D):
	return kit.man(self, {pose = pose, at = at, aside = aside, seed = fposmod(float(int(_row.seed) % 53) * .41 + .11, 1.0), person = kit.PERSONS[0], tempo = 1.0})

## The height of the ground at a place (this part's space), as the bed beside that signal has it.
func _land(sig: Dictionary, p: Vector3) -> float:
	var middle: Vector3 = kit.track(sig.edge, sig.s, anchor)
	return middle.y + kit.ground(sig.edge, sig.s, (p - middle).dot(kit.forward(sig.edge, sig.s).cross(Vector3.UP)))

func show_row(row: Dictionary) -> void:
	_row = row
	if not _started and row.stage != "failed" and kit.settled(anchor, get_meta("far", INF)): _start()
	if not _made or helper == null or foot == null: return
	var over := float(row.clock) - float(row.since)
	# Which part of it this is, by the row alone; what it leads to is told once.
	var step := "nobody"
	if row.stage == "mending": step = "comes" if over < _comes else "works"
	elif row.stage == "after" and over < LEAVE: step = "down" if over < PACK and top != null else "leaves"
	if step != _step:
		var before := _step
		_step = step
		_things.visible = step in ["works", "down"]
		match step:
			"nobody":
				for one in [top, foot, helper]:
					if one != null: one.set_visible(false)
			"comes":
				foot.set_visible(true); helper.set_visible(true)
				foot.walk(_away, over, true); helper.walk(_away, over + .8, true)
			"works":
				helper.stand_clear(false, true); helper.set_visible(true)
				if top == null: foot.stand_clear(false, true); foot.set_visible(true)
				else:
					foot.set_visible(false); top.set_visible(true)
					# (Seen to come: he climbs. Else he is up there.)
					top.stand_clear(true, true)
					if before == "comes": top.stand_clear(false)
					else: top.stand_clear(false, true)
			"down":
				helper.set_visible(true); top.set_visible(true)
				top.stand_clear(true)
			"leaves":
				if top != null: top.set_visible(false)
				foot.set_visible(true); helper.set_visible(true)
				var gone := over - (PACK if top != null else 0.0)
				foot.walk(_away, .3 - gone); helper.walk(_away, 1.6 - gone)
	# (A train with leave to pass the red signal is waved on: nothing red is shown to it.)
	# (And none when it works again: the light is what counts then.)
	var leave: bool = row.get("leave", false)
	var red: bool = step == "works" and not leave and not row.on
	helper.show_flag("green" if leave and step == "works" else ("red" if red else "none"))
	if _staff != null: _staff.visible = red
	if _go != null: _go.visible = step == "works" and not red
	if _lantern != null: _lantern.visible = kit.dark()
	if _lamp != null: _lamp.visible = kit.dark() and step in ["works", "down"]

static var _meshes := {}

## The ladder he set up, in a frame at the post's foot whose -Z looks at the head's side from outside: it leans from the
## ground 1.33 m off to the head 0.55 m off.
static func _ladder_mesh() -> ArrayMesh:
	if _meshes.has("ladder"): return _meshes.ladder
	var p := Piece.new(); var ink := Piece.INK
	for x in [-.21, .21]: p.rod(Vector3(x, -.55, 1.40), Vector3(x, 6.15, .53), .022, ink.white, 6)
	for i in 20:
		var y := .2 + i * .305
		p.rod(Vector3(-.21, y, .55 + (6.0 - y) * .13), Vector3(.21, y, .55 + (6.0 - y) * .13), .014, ink.white, 5)
	_meshes.ladder = p.mesh()
	return _meshes.ladder

static func _staff_mesh(colour := "red") -> ArrayMesh:
	if _meshes.has(colour): return _meshes[colour]
	var p := Piece.new(); var ink := Piece.INK
	p.rod(Vector3(0, -.3, 0), Vector3(0, 3.0, 0), .02, ink.wood, 6)
	for i in 6:
		var x := .02 + i * .16; var z := .05 * sin(i * 1.25); var z2 := .05 * sin((i + 1) * 1.25)
		p.box(Vector3(x + .08, 2.6 - i * .012, (z + z2) * .5), Vector3(.17, .74, .008), ink[colour], Basis(Vector3.UP, -atan2(z2 - z, .16)))
	_meshes[colour] = p.mesh()
	return _meshes[colour]

## A grey apparatus case with its door open: shelves of relays, wiring.
static func _case_mesh() -> ArrayMesh:
	if _meshes.has("case"): return _meshes.case
	var p := Piece.new(); var ink := Piece.INK
	p.box(Vector3(0, .06, 0), Vector3(.72, .12, .5), ink.stone)
	for x in [-.33, .33]: p.box(Vector3(x, .74, 0), Vector3(.03, 1.24, .42), ink.grey)
	p.box(Vector3(0, .74, .2), Vector3(.66, 1.24, .02), ink.grey)
	p.box(Vector3(0, 1.38, -.01), Vector3(.76, .05, .52), ink.grey); p.box(Vector3(0, .13, 0), Vector3(.66, .02, .42), ink.grey)
	for y in [.45, .78, 1.1]:
		p.box(Vector3(0, y, .02), Vector3(.63, .015, .36), ink.white)
		for i in 5: p.box(Vector3(-.24 + i * .12, y + .08, .02), Vector3(.085, .14, .2), [ink.black, ink.white, ink.black, ink.blue, ink.black][i])
	for i in 6: p.rod(Vector3(-.26 + i * .1, .2, .1), Vector3(-.22 + i * .09, .44, .12), .008, [ink.red, ink.black, ink.green, ink.yellow, ink.blue, ink.white][i], 4)
	# (The door swung out to one side.)
	p.box(Vector3(.36 + .02, .74, -.21 - .31), Vector3(.025, 1.2, .64), ink.grey)
	_meshes.case = p.mesh()
	return _meshes.case
