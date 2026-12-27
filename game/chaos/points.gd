extends Node3D
## Stuck points (docs/chaos-view.md): a pointsman and a fitter come to the point machine and take its cover off.
## When the points are to be wound over the pointsman turns the crank handle at the machine's end and
## the fitter watches the blades; then he puts a clamp and a padlock on the closed blade, both stand clear and the
## pointsman shows green to the train that crawls past. Afterwards the cover is put on and they walk off.
## The blades and the machine are game/track_view.gd's (_build_points): this only fits to them.
const Piece := preload("res://game/chaos/piece.gd")
const RAIL := .8705            # the rail's middle from the track's (track_view.gd RAIL_CENTRE)
const CRIB := .6               # the sleepers' pitch there: the machine stands in the middle of a crib
const LEAVES := 90.0
const CLOSES := 24.0           # seconds after the end: the clamp is off, the cover on, they go
const CLAMPING := 14.0         # seconds the fitter is at the clamp once they lie wound over

var view
var kit
var anchor := Vector3.ZERO
var slots := {pointsman = {}, fitter = {}}   # by what he does -> kit.gd's man: one of them is seen
var seen := {pointsman = "", fitter = ""}
var clear_at := {}                            # each man's place to stand clear at (Transform3D)
var _row := {}
var _taken: Array = []
var _started := false
var _made := false
var _been := false
var _comes := 0.0
var _away := Transform3D.IDENTITY
var _cover: Node3D = null
var _clamp: Array = []         # the clamp on the blade closed for: [straight, turned]
var _lantern: Node3D = null
var _clamped := -1.0           # the railway's clock when they were found clamped
var _coming := {}
var _clear := -100.0           # ... when a train was last too near
var _lead := 15.0              # seconds before a train that they go
var _step := ""

static func warm(kit) -> Array:
	var out := []
	for pose in ["crank", "squat", "supervise", "flagman"]:
		var holder := Node3D.new(); out.append(holder)
		kit.man(holder, {pose = pose, person = kit.PERSONS[0], at = Transform3D.IDENTITY})
	for mesh in [_open_mesh(1.0), _open_mesh(-1.0), _clamp_mesh(), kit.bag_mesh()]:
		var node := MeshInstance3D.new(); node.mesh = mesh; node.material_override = kit.paint(); out.append(node)
	return out

func setup(v, row: Dictionary) -> void:
	view = v; kit = v.kit; anchor = get_meta("anchor"); _row = row
	_taken = view.taken(int(row.number))

func _from(edge: String, node: String, d: float) -> Dictionary:
	var g: TrackGraph = kit.world.graph
	var way := 1 if g.edges[edge].a == node else -1
	var s := g.entry_s(edge, way) + way * d
	var f := g.tangent(edge, s, way)
	return {pos = g.position(edge, s), fwd = f, right = f.cross(Vector3.UP), s = s, way = way}

func _start() -> void:
	_started = true
	var node: String = _row.get("points", "")
	var g: TrackGraph = kit.world.graph
	if not g.switches.has(node): _made = true; return
	var sw: Dictionary = g.switches[node]
	# Where the tongues' noses are, as track_contacts.gd has it.
	var ways := [1 if g.edges[sw.normal].a == node else -1, 1 if g.edges[sw.reverse].a == node else -1]
	var toe := 1.0
	for i in 80:
		var a: Vector3 = g.position(sw.normal, g.entry_s(sw.normal, ways[0]) + ways[0] * i * .5)
		if a.distance_to(g.position(sw.reverse, g.entry_s(sw.reverse, ways[1]) + ways[1] * i * .5)) >= .065: toe = maxf(1.0, i * .5); break
	var n := _from(sw.normal, node, toe); var r := _from(sw.reverse, node, toe)
	var side := signf((n.pos - r.pos).dot(n.right))
	if side == 0.0: side = -1.0
	var p := _from(sw.normal, node, toe + 1.2)
	var crib: float = roundf(p.s / CRIB) * CRIB
	var machine := Transform3D(Basis.looking_at(g.tangent(sw.normal, crib, p.way), Vector3.UP), g.position(sw.normal, crib) - anchor)
	var own_side := int(side) * int(p.way)                 # in the edge's own direction
	var low: float = kit.ground(sw.normal, crib, 2.1 * own_side)
	# The pointsman at the far end of the machine, his face to the trains that come to the blades; the fitter by the
	# nose of the tongue, outside the rail.
	var crank := machine * Transform3D(Basis(Vector3.UP, PI), Vector3(side * 2.08, low, -.98))
	var blades := machine * Transform3D(Basis(Vector3.UP, PI * .5 * side), Vector3(side * 1.62, kit.ground(sw.normal, crib, 1.62 * own_side), 1.15))
	# (In steps, as the looking for places takes its time: a frame has room for one.)
	var posts := []; var spots := []
	for half in [-30.0, 30.0]: view.later(self, func posts_(): posts.append_array(kit.masts(sw.normal, crib + half, 30.0)))
	for i in 2:
		view.later(self, func spot():
			var at: Dictionary = kit.clear_somewhere(sw.normal, crib, own_side, _taken + posts)
			if at.is_empty(): return
			var stands: Transform3D = kit.beside(at.edge, at.s, at.side, at.metres, anchor)
			spots.append(stands); _taken.append([stands.origin + anchor, .8]))
	view.later(self, func():
		if spots.size() < 2: _made = true
		else: _set_out(sw, node, toe, side, crib, machine, own_side, low, crank, blades, spots, n.fwd))

## The rest, once both have a place clear of every track.
func _set_out(sw: Dictionary, node: String, toe: float, side: float, crib: float, machine: Transform3D, own_side: int, low: float, crank: Transform3D, blades: Transform3D, spots: Array, ahead: Vector3) -> void:
	clear_at = {pointsman = spots[0], fitter = spots[1]}
	var away: Dictionary = kit.along(sw.normal, crib, 45.0)
	var off: Dictionary = kit.clear_somewhere(away.edge, away.s, own_side * int(away.way), _taken)
	_away = kit.beside(off.edge, off.s, off.side, off.metres, anchor) if not off.is_empty() else spots[1]
	_comes = Vector2(_away.origin.x - crank.origin.x, _away.origin.z - crank.origin.z).length() / 1.3 + 2.0
	_taken.append([crank.origin + anchor, .9]); _taken.append([blades.origin + anchor, .9])
	var seed := fposmod(float(int(_row.seed) % 61) * .43 + .17, 1.0)
	# The train comes to the blades the way its row says; both ways: to the noses.
	var comes_from: Vector3 = -kit.forward(_row.edge, _row.s) * int(_row.dir) if int(_row.get("dir", 0)) != 0 else -ahead
	var shows: Transform3D = spots[0]
	shows.basis = Basis.looking_at(Vector3(comes_from.x, 0, comes_from.z).normalized(), Vector3.UP)
	for made in [["pointsman", "squat", crank, spots[0], "driver"], ["pointsman", "crank", crank, spots[0], "crank"], ["pointsman", "flagman", crank, shows, "flags"],
			["fitter", "squat", blades, spots[1], "hammer"], ["fitter", "supervise", blades, spots[1], "board"]]:
		view.later(self, func man_():
			var own := seed if made[0] == "pointsman" else fposmod(seed + .37, 1.0)
			var work := {}
			if made[1] == "crank": work = {work = Vector4(0, .46 - low, -.60, 0)}
			elif made[0] == "pointsman" and made[1] == "squat": work = {work = Vector4(.05, .62 - low, -.60, 0)}
			var man = kit.man(self, {pose = made[1], tool = made[4], at = made[2], aside = made[3], seed = own, person = kit.PERSONS[0], tempo = 1.0}.merged(work))
			man.seconds = Vector2(man.trip.x, man.trip.z).length() / 1.35 + 1.0
			_lead = maxf(_lead, man.seconds + 5.0)
			man.set_visible(false)
			slots[made[0]][made[1]] = man)
	view.later(self, func cover():
		_cover = Node3D.new(); add_child(_cover); _cover.visible = false
		kit.thing(_cover, _open_mesh(side), machine, 500.0)
		var bag := machine * Transform3D(Basis(Vector3.UP, .5), Vector3(side * 2.35, low, 1.45))
		kit.thing(_cover, kit.bag_mesh(), bag, 300.0)
		_lantern = kit.lantern(_cover, machine * Vector3(side * 2.45, low, .95)); _lantern.visible = false)
	view.later(self, func clamps():
		for edge: String in [sw.normal, sw.reverse]:
			var here := _from(edge, node, toe + .3); var other := _from(sw.reverse if edge == sw.normal else sw.normal, node, toe + .3)
			var hand := signf((other.pos - here.pos).dot(here.right))
			var at := Transform3D(Basis.looking_at(here.fwd, Vector3.UP), here.pos + here.right * hand * RAIL - anchor)
			if hand < 0.0: at.basis = at.basis * Basis(Vector3.UP, PI)
			var clamp_: MeshInstance3D = kit.thing(self, _clamp_mesh(), at, 260.0)
			clamp_.visible = false; _clamp.append(clamp_)
		_made = true)

## One of a man's two or three ways to be there is seen, where the last one was.
func _be(who: String, how: String, clear: bool, at_once: bool = false) -> void:
	var all: Dictionary = slots[who]
	if not all.has(how): return
	var before: String = seen[who]
	if before != how:
		if before != "" and not at_once and all[before].moving(): return   # (He gets there first.)
		var was: bool = all[before].clear if before != "" else clear
		if before != "": all[before].set_visible(false)
		all[how].stand_clear(was, true); all[how].set_visible(true)
		seen[who] = how
	all[how].stand_clear(clear, at_once)
	all[how].keep()

func _nobody() -> void:
	for who: String in slots:
		for man in slots[who].values(): man.set_visible(false)
		seen[who] = ""

func show_row(row: Dictionary) -> void:
	_row = row
	if not _started and row.stage != "stuck" and kit.settled(anchor, get_meta("far", INF)): _start()
	if not _made or slots.pointsman.size() < 3 or slots.fitter.size() < 2: return
	var clock := float(row.clock); var over := clock - float(row.since)
	var clamped: bool = row.get("clamped", false)
	if not clamped: _clamped = -1.0
	elif _clamped < 0.0: _clamped = clock if _been else clock - 60.0
	var soon: float = kit.coming(_coming, row)
	if row.on or float(row.near) < 40.0 or soon < _lead: _clear = clock
	var danger := clock - _clear < 6.0
	if _lantern != null: _lantern.visible = kit.dark()
	var step := "nobody"
	if row.stage in ["by_hand", "winding"]: step = "comes" if row.stage == "by_hand" and not _been and not clamped and over < _comes and not danger else "there"
	elif row.stage == "after" and over < LEAVES: step = "closes" if over < CLOSES or (_step == "closes" and (danger or slots.fitter.squat.moving())) else "leaves"
	var changed_from := _step
	var changed := step != _step
	_step = step
	_cover.visible = step == "there" or (step == "closes" and over < CLOSES * .75)
	for i in _clamp.size():
		_clamp[i].visible = step == "there" and clamped and (danger or clock - _clamped > CLAMPING * .5) and bool(i) == bool(kit.world.graph.switches[row.points].reversed)
	match step:
		"nobody": if changed: _nobody()
		"comes", "leaves":
			if not changed: return
			_nobody()
			var i := 0
			for who: String in slots:
				var man = slots[who].squat
				man.set_visible(true); seen[who] = "squat"
				if step == "comes": man.walk(_away, over - i * 1.4, true)
				else:
					# (From where he worked: he put the cover on.)
					man.stand_clear(false, true); man.walk(_away, 1.0 + i * 1.7 - maxf(0.0, over - CLOSES) if changed_from != "closes" else 1.0 + i * 1.7)
				i += 1
		"closes":
			var anew: bool = seen.pointsman == ""
			_be("pointsman", "squat", danger, anew); _be("fitter", "squat", danger, anew)
		"there":
			var first := not _been
			if first: _nobody()
			elif seen.pointsman == "": first = true
			if changed and not first:
				for who: String in slots: slots[who].squat.back_from(clear_at[who])
			_been = true
			if row.stage == "winding":
				_be("pointsman", "crank", row.on, first); _be("fitter", "supervise", row.on, first)
			elif clamped:
				_be("pointsman", "flagman" if (row.get("flags", []) as Array).is_empty() else "squat", true, first)
				var locks: bool = clock - _clamped < CLAMPING and not danger
				_be("fitter", "squat" if locks else "supervise", not locks, first)
				slots.pointsman.flagman.show_flag("green" if float(row.near) < 900.0 or row.on else "none", first)
			else:
				_be("pointsman", "squat", danger, first); _be("fitter", "squat", danger, first)

static var _meshes := {}

## The machine with its cover off, in the frame of its own assembly (track_view.gd _point_machine): what is in it, shown
## over its closed lid, and the lid on the ballast beside it.
static func _open_mesh(side: float) -> ArrayMesh:
	var key := "open%d" % int(side)
	if _meshes.has(key): return _meshes[key]
	var p := Piece.new(); var ink := Piece.INK
	var x := side * 2.08
	p.box(Vector3(x, .652, 0), Vector3(1.0, .02, .42), ink.black)
	for z in [-.215, .215]: p.box(Vector3(x, .665, z), Vector3(1.04, .06, .022), ink.grey)
	for e in [-.51, .51]: p.box(Vector3(x + e, .665, 0), Vector3(.022, .06, .45), ink.grey)
	p.rod(Vector3(x + side * .2, .69, -.02), Vector3(x + side * .44, .69, -.02), .062, ink.grey, 12)
	p.rod(Vector3(x - side * .02, .68, -.02), Vector3(x + side * .05, .68, -.02), .1, ink.steel, 14)
	p.rod(Vector3(x - side * .1, .675, .1), Vector3(x + side * .3, .675, .1), .018, ink.steel, 6)
	p.box(Vector3(x - side * .3, .685, 0), Vector3(.24, .05, .3), ink.white)
	for i in 5: p.box(Vector3(x - side * (.21 + i * .045), .715, 0), Vector3(.02, .02, .24), [ink.steel, ink.red, ink.steel, ink.yellow, ink.steel][i])
	# (The lid, leant on the machine's near end.)
	p.box(Vector3(x, .42, .40), Vector3(1.03, .44, .045), ink.grey, Basis(Vector3.RIGHT, -.42))
	_meshes[key] = p.mesh()
	return _meshes[key]

## A clamp under the stock rail and the tongue closed on it, screwed up and padlocked. +X the outside of the track.
static func _clamp_mesh() -> ArrayMesh:
	if _meshes.has("clamp"): return _meshes.clamp
	var p := Piece.new(); var ink := Piece.INK
	p.box(Vector3(.01, .318, 0), Vector3(.30, .035, .06), ink.red)
	p.box(Vector3(-.13, .38, 0), Vector3(.03, .13, .06), ink.red)
	p.box(Vector3(.15, .39, 0), Vector3(.035, .16, .06), ink.red)
	p.rod(Vector3(.06, .42, 0), Vector3(.30, .42, 0), .014, ink.steel, 6); p.rod(Vector3(.29, .42, -.09), Vector3(.29, .42, .09), .011, ink.steel, 5)
	p.box(Vector3(.21, .345, .045), Vector3(.03, .06, .055), ink.yellow); p.rod(Vector3(.21, .37, .03), Vector3(.21, .40, .045), .006, ink.steel, 4)
	_meshes.clamp = p.mesh()
	return _meshes.clamp
