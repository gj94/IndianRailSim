extends RefCounted
## What the parts of chaos mode share (docs/chaos-view.md): people at work, their gear, the boards
## and lamps, and where things may stand beside a line. One kit for the view; what it makes is kept
## for the process. Nothing here is made before chaos_view.gd prepare().
##
## Places are given as the simulation gives them: an edge, metres along it, `side` (1: right-hand of
## the edge's own direction, -1 left) and metres from the middle of the track. Transforms come out
## relative to `anchor`, the absolute place the part's node stands at (chaos_view.gd).
const Figures := preload("res://game/passenger_figures.gd")
const Clearance := preload("res://game/scenery_clearance.gd")
const TrackView := preload("res://game/track_view.gd")
const Piece := preload("res://game/chaos/piece.gd")
const Man := preload("res://game/chaos/man.gd")
const Boards := preload("res://game/track_speed_board_view.gd")
const FIGURE_SHADER := "res://game/shaders/chaos_figure.gdshader"

const WRAP := 4096.0            # the people's clock (game/line_life_manager.gd)
const LONGEST_WALK := 7.0       # seconds for the last of a gang to be back
const RAIL_TOP := .5            # over the height the track's own points carry
const SLEEPER_TOP := .29
const CESS := -.11
## Metres from the middle of a track: nobody nearer while a train passes (the gauge asks 1.75 of
## people, docs/lineside-clearance.md); gear stays outside the structure gauge (2.36).
const CLEAR_PEOPLE := 2.9
const CLEAR_THINGS := 2.6
const CLEAR_BOARD := 2.95        # its plate reaches .65 to either side: 2.2 m and more from the middle of every track

## What somebody does -> [the shader's pose, the tool in his hands].
const POSES := {
	stand = [0, ""], bar = [1, "bar"], shovel = [2, "shovel"], beater = [3, "beater"], tamper = [4, "tamper"], pan = [5, "pan"],
	spanner = [6, "spanner"], squat = [7, "hammer"], supervise = [8, "board"], flagman = [9, "flags"], ladder = [10, "driver"],
	saw = [11, "saw"], stones = [12, "stone"], staff = [13, "staff"], drive = [14, "stick"],
	crank = [15, "crank"]}
const PERSONS := ["man_trousers", "man_mundu", "elder_mundu"]
const VEST := 1.0
const CAPE := 2.0
const HELMET := 4.0
const LAMP := 8.0
## Level-of-detail distances, and how far a worker is drawn: a gang is seen from the cab long before it is met.
const NEAR := 12.0
const MID := 58.0
const FAR := 1500.0
const GEAR_FAR := 700.0

const WORK_SHIRTS := ["8fa3b5", "c9c2ae", "6f8294", "a7a08a", "5b6f8a", "b9b4a6", "7c6a55", "9aa58a", "55606c", "c4b48e", "84909a", "a08a72"]
const WORK_TROUSERS := ["5a5444", "2c3448", "6b6250", "3a3c40", "4a4a3a", "26282c", "7a6e56", "3b4658"]

var world: RailWorld
var geo
var wv
var clearance
static var _people := {}
static var _things := {}
static var _gears := {}
static var _boards
static var _plates := {}         # kind of board -> [[mesh, material], ...]
static var _paint := {}

func _init(w: RailWorld, geography = null, view = null) -> void:
	world = w; geo = geography; wv = view
	if w != null: clearance = Clearance.of(w.graph)

# --- the clock ---------------------------------------------------------------------------

## Seconds of the people's clock, as the shaders have it (game/line_life_manager.gd).
func clock() -> float:
	return fmod(float(world.time) if Figures.game_clock else Time.get_ticks_msec() * .001, WRAP)

## The people's clock at a moment of the railway's clock, for something that began then.
func clock_at(row: Dictionary, moment: float) -> float:
	return fposmod(clock() - (float(row.clock) - moment), WRAP)

# --- places ------------------------------------------------------------------------------

## {edge, s, way} of a point `metres` along the track from edge, s (its own direction positive), over the
## ends of edges; `way` is 1 where that edge runs the same way, -1 where it runs against.
func along(edge: String, s: float, metres: float) -> Dictionary:
	var g := world.graph
	var way := 1 if metres >= 0 else -1
	var dir := way
	var left := absf(metres)
	for i in 32:
		var room := absf(g.exit_s(edge, dir) - s)
		if left <= room: return {edge = edge, s = s + dir * left, way = dir * way}
		left -= room
		var next: Dictionary = g.next(edge, dir)
		if next.is_empty(): return {edge = edge, s = g.exit_s(edge, dir), way = dir * way}
		edge = next.edge; dir = next.dir; s = g.entry_s(edge, dir)
	return {edge = edge, s = s, way = dir * way}

## The middle of the track at edge, s (as the track's points carry it: RAIL_TOP under the rails' top).
func track(edge: String, s: float, anchor: Vector3) -> Vector3:
	return world.graph.position_relative(edge, s, anchor)

## The horizontal direction of the edge there, and to its right-hand side.
func forward(edge: String, s: float) -> Vector3:
	var f: Vector3 = world.graph.tangent(edge, s, 1); f.y = 0
	return f.normalized()

## The height of what one stands on, over track(): sleepers and ballast, the bed's shoulder, the cess,
## and beyond it the land.
func ground(edge: String, s: float, across: float) -> float:
	var off := absf(across)
	if off < 1.3: return SLEEPER_TOP
	var bed: float = TrackView.bed_height(off)
	if off < 2.4: return bed
	var land := CESS
	if off > 3.55: land = maxf(-.70, CESS - (off - 3.55) * .66)
	if geo != null:
		var p: Vector3 = world.graph.position(edge, s)
		var q := p + forward(edge, s).cross(Vector3.UP) * across
		land = maxf(land if off < 4.45 else -INF, float(geo.ground_at(q.x, q.z)) - p.y)
	return maxf(bed, land) if off < 2.66 else land

## Where something stands `metres` from the middle of the track on `side`, facing the track (its -Z),
## on the ground.
func beside(edge: String, s: float, side: int, metres: float, anchor: Vector3) -> Transform3D:
	var right := forward(edge, s).cross(Vector3.UP) * side
	var at := track(edge, s, anchor) + right * metres
	at.y += ground(edge, s, metres * side)
	return Transform3D(Basis.looking_at(-right, Vector3.UP), at)

## The same, `across` metres from the middle (right-hand positive), facing along the edge's own direction.
func on_track(edge: String, s: float, across: float, anchor: Vector3) -> Transform3D:
	var f := forward(edge, s)
	var at := track(edge, s, anchor) + f.cross(Vector3.UP) * across
	at.y += ground(edge, s, across)
	return Transform3D(Basis.looking_at(f, Vector3.UP), at)

## Whether a place is clear of every track by `margin` (a train may pass), and near rail level.
func is_clear(edge: String, s: float, side: int, metres: float, margin: float = CLEAR_PEOPLE, drop: float = 1.6) -> bool:
	var p: Vector3 = world.graph.position(edge, s)
	var q := p + forward(edge, s).cross(Vector3.UP) * side * metres
	if not clearance.clear_point(q, minf(margin, metres - .02)): return false
	return absf(ground(edge, s, metres * side)) < drop

## The nearest place to edge, s where somebody may stand clear, from `metres` out: {} or {edge, s, side, metres}.
## `taken`: [[place (absolute), radius], ...] where something stands already.
func clear_place(edge: String, s: float, side: int, metres: float = 3.35, reach: float = 24.0, margin: float = CLEAR_PEOPLE, taken: Array = [], step_metres: float = 3.0) -> Dictionary:
	for step in range(0, int(reach / step_metres) + 1):
		for way in ([1] if step == 0 else [1, -1]):
			var at := along(edge, s, way * step * step_metres)
			for out in [0.0, .4, .9]:
				if is_clear(at.edge, at.s, side * int(at.way), metres + out, margin) and is_free(at.edge, at.s, side * int(at.way) * (metres + out), taken): return {edge = at.edge, s = at.s, side = side * int(at.way), metres = metres + out}
	return {}

## The nearest place clear of every track, however many lie beside each other: first beside the track itself, then
## further out, on either side.
func clear_somewhere(edge: String, s: float, side: int, taken: Array) -> Dictionary:
	for try in [[3.3, 24.0], [6.0, 18.0], [8.5, 18.0], [3.3, 48.0], [11.0, 30.0], [15.0, 40.0], [20.0, 60.0]]:
		for way in [side, -side]:
			var at := clear_place(edge, s, way, try[0], try[1], CLEAR_PEOPLE, taken)
			if not at.is_empty(): return at
	return {}

## Seconds until the nearest train is there, as `near` of the row falls (INF: none, or it stands). `memo` is the caller's.
func coming(memo: Dictionary, row: Dictionary) -> float:
	var near := float(row.near)
	var dt: float = float(row.clock) - memo.get("clock", -INF)
	if dt > .05:
		memo.speed = maxf(0.0, (memo.near - near) / dt) if near < INF and memo.get("near", INF) < INF else 0.0
		memo.near = near; memo.clock = float(row.clock)
	return near / memo.speed if near < INF and memo.get("speed", 0.0) > .3 else INF

## Whether a place on the map is `margin` or more from the middle of every track.
func clear_at(p: Vector3, margin: float) -> bool: return preload("res://game/scenery_clearance.gd").of(world.graph).clear_point(p, margin)

## Whether nothing of `taken` stands there.
func is_free(edge: String, s: float, across: float, taken: Array) -> bool:
	if taken.is_empty(): return true
	var q: Vector3 = world.graph.position(edge, s) + forward(edge, s).cross(Vector3.UP) * across
	for one in taken:
		if Vector2(q.x - one[0].x, q.z - one[0].z).length() < one[1]: return false
	return true

## The posts of the overhead line within `reach` metres of edge, s, as clear_place() wants them.
func masts(edge: String, s: float, reach: float) -> Array:
	var out := []
	var ohe = wv.get("ohe_layout") if wv != null else null
	if ohe == null or ohe.rows.is_empty(): return out
	var e: Dictionary = world.graph.edges[edge]
	if not e.has("chainage_start"): return out
	var chain: float = e.chainage_start + s / maxf(1.0, e.length) * (e.chainage_end - e.chainage_start)
	for k in range(maxi(0, ohe.rows.bsearch(chain - reach)), ohe.rows.size()):
		if ohe.rows[k] > chain + reach: break
		for near: String in ohe.bins.get(floori(ohe.rows[k] / 250), []):
			var road: Dictionary = world.graph.edges[near]
			if ohe.rows[k] < road.chainage_start or ohe.rows[k] >= road.chainage_end: continue
			for post: Vector3 in ohe._support(near, ohe.rows[k], Vector3.ZERO, true).get("posts", []): out.append([post, .75])
	return out

## The scenery's tile at a place (absolute) is there, so that what stands in it is known (standing());
## or the camera is near and there is no more waiting.
func settled(place: Vector3, far: float) -> bool:
	if wv == null or far < 600.0: return true
	return _tile(place) != null

func _tile(place: Vector3):
	var id := "tile:" + str(Vector2i(floori(place.x / 512), floori(place.z / 512)))
	return wv.loaded[id].node if wv.loaded.has(id) else null

## What the scenery has set down beside the line within `reach` of a place (absolute): people, stacks,
## boards of the permanent way (game/pway_scenery.gd, game/line_life.gd), as clear_place() wants them.
func standing(place: Vector3, reach: float) -> Array:
	var out := []
	if wv == null: return out
	var seen := {}
	for corner in [Vector3(-reach, 0, -reach), Vector3(reach, 0, -reach), Vector3(-reach, 0, reach), Vector3(reach, 0, reach)]:
		var node = _tile(place + corner)
		if node == null or seen.has(node): continue
		seen[node] = true
		for item: Dictionary in node.get_meta("pway_placed", []):
			var at: Vector3 = item.position
			if Vector2(at.x - place.x, at.z - place.z).length() < reach + 5.0: out.append([at, .8 if item.kind == "line_life" else 1.3])
	return out

# --- people ------------------------------------------------------------------------------

## {meshes, material, gear_material, top, neck} of one of PERSONS, on the shader of people at work.
static func person(name: String) -> Dictionary:
	if _people.has(name): return _people[name]
	var figure: Dictionary = Figures.figure("pax_" + name)
	var info: Dictionary = figure.info
	var theirs: ShaderMaterial = figure.material
	var mine := ShaderMaterial.new(); mine.shader = load(FIGURE_SHADER)
	var gear := ShaderMaterial.new(); gear.shader = mine.shader
	for uniform in Figures.SHADER.get_shader_uniform_list():
		var value = theirs.get_shader_parameter(uniform.name)
		if value == null or uniform.name == "simulation_time": continue
		mine.set_shader_parameter(uniform.name, value)
		if uniform.name != "albedo_tex": gear.set_shader_parameter(uniform.name, value)
	var reference: Array = info.get("reference", [])
	mine.set_shader_parameter("upper_palette", Figures.tints(WORK_SHIRTS, reference))
	if name == "man_trousers": mine.set_shader_parameter("lower_palette", Figures.tints(WORK_TROUSERS, reference))
	var pivots: Dictionary = info.get("pivots", {})
	for side: String in ["L", "R"]:
		var e: Array = pivots.get("elbow_" + side, [.22, 1.1, 0]); var w: Array = pivots.get("wrist_" + side, [.23, .87, -.06])
		var elbow := Vector3(e[0], e[1], e[2]); var wrist := Vector3(w[0], w[1], w[2])
		for m in [mine, gear]: (m as ShaderMaterial).set_shader_parameter("grip_" + side.to_lower(), wrist + (wrist - elbow).normalized() * .075)
	gear.set_shader_parameter("prop", true)
	gear.set_shader_parameter("albedo_tex", Piece.palette())
	_people[name] = {meshes = figure.meshes, material = mine, gear_material = gear, top = float(info.get("godot_max", [0, 1.7, 0])[1]), neck = mine.get_shader_parameter("neck")}
	return _people[name]

## The gear of one figure with one tool: what is on the head, the cape, and the tool in its own space.
static func gear_mesh(name: String, tool: String) -> ArrayMesh:
	var key := name + ":" + tool
	if _gears.has(key): return _gears[key]
	var who := person(name)
	var ink := Piece.INK
	var p := Piece.new()
	var top: float = who.top
	var brow := Vector3(0, top - .105, -.045)
	p.by(Piece.HEAD, Piece.HAT)
	p.turned(brow, [[.128, .008, -.014], [.108, .018, -.004], [.107, .045], [.098, .08], [.072, .11], [.03, .125], [.001, .127]], ink.white if tool == "board" else ink.yellow, 14, 1.24)
	p.by(Piece.HEAD, Piece.HAT_LAMP)
	p.turned(brow + Vector3(0, .05, -.158), [[.0, -.028], [.024, -.018], [.032, .0], [.024, .018], [.0, .028]], ink.warm, 8)
	p.by(Piece.HEAD, Piece.WRAP)
	p.turned(brow + Vector3(0, -.03, 0), [[.092, .02], [.112, .03], [.12, .06], [.112, .10], [.08, .135], [.001, .15]], ink.cloth, 12, 1.2)
	# The raincoat: a sheet from the shoulders to the thighs, in folds, and its hood, open in front.
	p.by(Piece.TRUNK, Piece.IN_RAIN)
	var neck: Vector3 = who.neck
	p.cloak(Vector3(0, 0, neck.z * .5), [[.07, neck.y + .01], [.13, neck.y - .035], [.205, neck.y - .085], [.232, neck.y - .16], [.238, neck.y - .27], [.24, neck.y - .32], [.248, neck.y - .46], [.25, neck.y - .51], [.264, neck.y - .78]], ink.blue, 20, .74, .03, 0.0, [4, 6])
	p.by(Piece.HEAD, Piece.HOOD)
	p.cloak(brow + Vector3(0, -.06, .02), [[.10, -.14], [.112, -.07], [.128, .0], [.134, .06], [.122, .115], [.085, .155], [.001, .172]], ink.blue, 16, 1.18, .004, .62)
	p.by(Piece.TOOL)
	_tool(p, tool)
	_gears[key] = p.mesh()
	return _gears[key]

static func _tool(p: Piece, tool: String) -> void:
	var ink := Piece.INK
	match tool:
		"bar":
			p.rod(Vector3(0, .06, 0), Vector3(0, 1.58, 0), .017, ink.steel, 6)
			p.box(Vector3(0, .04, 0), Vector3(.05, .1, .018), ink.steel)
		"shovel":
			p.box(Vector3(0, .14, .012), Vector3(.25, .29, .012), ink.steel)
			for x in [-.12, .12]: p.box(Vector3(x, .15, -.012), Vector3(.012, .27, .045), ink.steel)
			p.rod(Vector3(0, .26, 0), Vector3(0, 1.2, 0), .017, ink.wood, 6)
			p.rod(Vector3(-.07, 1.21, 0), Vector3(.07, 1.21, 0), .016, ink.wood, 5)
			p.by(Piece.TOOL, Piece.LOAD); p.stones(Vector3(0, .15, -.02), Vector3(.1, .11, .1), 12, .055, ink.stone, 5); p.by(Piece.TOOL)
		"beater":
			p.rod(Vector3(0, -.02, 0), Vector3(0, .98, 0), .019, ink.wood, 6, .022)
			p.rod(Vector3(0, 0, -.27), Vector3(0, .02, 0), .012, ink.steel, 5, .026)
			p.rod(Vector3(0, .02, 0), Vector3(0, 0, .25), .026, ink.steel, 5, .02)
			p.box(Vector3(0, 0, .26), Vector3(.075, .05, .03), ink.steel)
		"tamper":
			p.box(Vector3(0, .02, 0), Vector3(.09, .1, .035), ink.steel)
			p.rod(Vector3(0, .05, 0), Vector3(0, .52, 0), .024, ink.steel, 6)
			p.turned(Vector3(0, .48, 0), [[.0, 0.0], [.085, .01], [.10, .05], [.10, .25], [.075, .29], [.0, .30]], ink.orange, 10)
			p.box(Vector3(0, .63, .1), Vector3(.1, .12, .06), ink.black)
			p.rod(Vector3(-.13, .78, 0), Vector3(-.17, 1.0, 0), .014, ink.black, 5); p.rod(Vector3(.13, .78, 0), Vector3(.17, 1.0, 0), .014, ink.black, 5)
			p.rod(Vector3(-.15, .76, 0), Vector3(.15, .76, 0), .014, ink.black, 5)
			p.rod(Vector3(-.32, 1.0, 0), Vector3(-.15, 1.0, 0), .019, ink.black, 6); p.rod(Vector3(.15, 1.0, 0), Vector3(.32, 1.0, 0), .019, ink.black, 6)
		"pan":
			p.turned(Vector3.ZERO, [[.0, .0], [.15, .0], [.235, .075], [.262, .085], [.232, .082], [.14, .012], [.0, .012]], ink.steel, 14)
			p.by(Piece.TOOL, Piece.LOAD); p.stones(Vector3(0, .05, 0), Vector3(.2, .1, .2), 26, .065, ink.stone, 9); p.by(Piece.TOOL)
		"spanner":
			p.rod(Vector3(0, .0, 0), Vector3(0, .98, 0), .014, ink.steel, 6)
			p.rod(Vector3(0, .0, 0), Vector3(0, .09, 0), .03, ink.steel, 6)
			p.rod(Vector3(-.34, .98, 0), Vector3(.34, .98, 0), .015, ink.steel, 6)
		"hammer":
			p.rod(Vector3(0, .0, 0), Vector3(0, .34, 0), .013, ink.wood, 5)
			p.box(Vector3(0, .0, 0), Vector3(.045, .045, .12), ink.steel)
		"board":
			p.box(Vector3(0, .0, 0), Vector3(.22, .012, .3), ink.wood, Basis(Vector3.RIGHT, PI * .5))
			p.box(Vector3(0, -.005, -.01), Vector3(.2, .006, .27), ink.white, Basis(Vector3.RIGHT, PI * .5))
		"flags":
			p.by(Piece.TOOL, Piece.BY_DAY)
			p.rod(Vector3(0, -.12, 0), Vector3(0, .62, 0), .011, ink.wood, 5); p.flag(.61, Vector2(.52, .46), ink.red)
			p.by(Piece.LEFT, Piece.BY_DAY)
			p.rod(Vector3(0, -.12, 0), Vector3(0, .62, 0), .011, ink.wood, 5); p.flag(.61, Vector2(.52, .46), ink.green)
			p.by(Piece.TOOL, Piece.AT_NIGHT)
			p.rod(Vector3(-.05, .05, 0), Vector3(.05, .05, 0), .008, ink.black, 4)
			p.box(Vector3(0, -.05, 0), Vector3(.10, .13, .10), ink.black)
			for shows in [[Piece.SHOWS_RED, ink.red], [Piece.SHOWS_GREEN, ink.green]]:
				p.by(Piece.TOOL, shows[0])
				p.turned(Vector3(0, -.05, 0), [[.0, -.05], [.05, -.03], [.068, .0], [.05, .03], [.0, .05]], shows[1], 10)
			p.by(Piece.TOOL)
		"driver":
			p.rod(Vector3(0, .02, 0), Vector3(0, .13, 0), .013, ink.red, 5); p.rod(Vector3(0, -.14, 0), Vector3(0, .02, 0), .005, ink.steel, 4)
		"saw":
			p.box(Vector3(0, .26, 0), Vector3(.012, .5, .075), ink.steel)
			p.box(Vector3(0, .62, .02), Vector3(.19, .26, .17), ink.orange)
			p.box(Vector3(0, .50, .02), Vector3(.2, .03, .18), ink.black)
			p.rod(Vector3(0, .74, .03), Vector3(0, .92, .02), .018, ink.black, 6)
			p.rod(Vector3(-.11, .56, .05), Vector3(-.03, .56, .20), .014, ink.black, 5); p.rod(Vector3(-.03, .56, .20), Vector3(.10, .56, .18), .014, ink.black, 5)
		"stone":
			p.by(Piece.TOOL, Piece.LOAD); p.stones(Vector3(0, -.02, 0), Vector3(.03, .03, .03), 4, .21, ink.stone, 3); p.by(Piece.TOOL)
		"staff":
			p.rod(Vector3(0, 0, 0), Vector3(0, 1.95, 0), .017, ink.wood, 6)
		"crank":
			# (Its axle from the machine to the arm, the arm, the grip both hands are on.)
			p.rod(Vector3(0, -.06, 0), Vector3(0, .24, 0), .014, ink.steel, 6); p.rod(Vector3(0, .24, 0), Vector3(.19, .24, 0), .015, ink.steel, 6)
			p.rod(Vector3(.19, .22, 0), Vector3(.19, .46, 0), .017, ink.wood, 6)
		"stick":
			p.rod(Vector3(0, -.12, 0), Vector3(0, .95, 0), .013, ink.wood, 5, .009)

## Somebody at work, as children of `parent`. `what`:
##   pose      one of POSES                    at      Transform3D: his feet, facing his work (-Z)
##   seed      0..1, everything he has of his own
##   person    one of PERSONS (by the seed)    tool    another one than the pose's
##   work      Vector4: where the work is in his own frame, see each pose in the shader (WORK by default)
##   aside     Transform3D he stands clear at when a train comes, facing it (none: he stays)
##   tempo, began (people's clock)             delay   seconds he is slower than the first
##   vest, cape, helmet, lamp                  bools, true by default
func man(parent: Node3D, what: Dictionary) -> Man:
	var seed: float = what.get("seed", .5)
	var pose: Array = POSES[what.get("pose", "stand")]
	var name: String = what.get("person", PERSONS[0] if fposmod(seed * 91.7, 1.0) < .84 else PERSONS[1 + int(fposmod(seed * 37.1, 1.0) * 1.99)])
	var tool: String = what.get("tool", pose[1])
	var who := person(name)
	var m := Man.new()
	m.kit = self
	m.home = what.at
	m.person = Vector4(seed, pose[0], what.get("tempo", 1.0), what.get("began", 0.0))
	m.signs.w = (VEST if what.get("vest", true) else 0.0) + (CAPE if what.get("cape", true) else 0.0) + (HELMET if what.get("helmet", true) else 0.0) + (LAMP if what.get("lamp", true) else 0.0)
	m.delay = what.get("delay", fposmod(seed * 17.3, 1.0) * 1.1)
	var reach := 2.2
	if what.has("aside"):
		var own: Transform3D = m.home.affine_inverse() * (what.aside as Transform3D)
		m.trip = Vector4(own.origin.x, own.origin.y, own.origin.z, atan2(own.basis.z.x, own.basis.z.z))
		var way := Vector2(own.origin.x, own.origin.z).length()
		m.seconds = minf(way / 1.35 + 1.0, LONGEST_WALK - 1.2)
		reach += way
	var work: Vector4 = what.get("work", WORK.get(what.get("pose", "stand"), Vector4.ZERO))
	if pose[0] == 5: reach += Vector2(work.x, work.z).length()
	var box := AABB(Vector3(-reach, -1.5, -reach), Vector3(reach * 2, 5.0, reach * 2))
	for level in 3:
		var body := MeshInstance3D.new()
		body.mesh = who.meshes[level]; body.material_override = who.material
		body.visibility_range_begin = [0.0, NEAR, MID][level]; body.visibility_range_end = [NEAR, MID, FAR][level]
		body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if level < 2 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.nodes.append(body)
	var gear := MeshInstance3D.new()
	gear.mesh = gear_mesh(name, tool); gear.material_override = who.gear_material
	gear.visibility_range_end = FAR if tool == "flags" else GEAR_FAR
	m.nodes.append(gear)
	for node in m.nodes:
		node.transform = m.home; node.custom_aabb = box
		node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED   # (Bounced light took his lamp, unlit too, for a floodlight.)
		node.set_instance_shader_parameter(&"person", m.person)
		node.set_instance_shader_parameter(&"work", work)
		node.set_instance_shader_parameter(&"trip", m.trip)
		node.set_instance_shader_parameter(&"gate", m.gate)
		node.set_instance_shader_parameter(&"look", m.look)
		node.set_instance_shader_parameter(&"signs", m.signs)
		parent.add_child(node)
	return m

## Where the work is by default, in the man's own frame (-Z ahead, Y up from his feet).
const WORK := {
	bar = Vector4(0, .06, -1.15, 0), shovel = Vector4(0, .05, -1.12, 1.35), beater = Vector4(0, .2, -.95, 0), tamper = Vector4(0, .0, -.56, 0), pan = Vector4(4, 0, -4, 0),
	spanner = Vector4(0, .1, -.42, 0), squat = Vector4(.08, .16, -.52, 0), ladder = Vector4(.05, 1.52, -.42, 0), saw = Vector4(0, .62, -1.05, .5), stones = Vector4(0, .12, -.48, 1.5), staff = Vector4(.1, 0, -.75, 0), crank = Vector4(0, .3, -.60, 0)}

# --- things ------------------------------------------------------------------------------

## A plain finish for things made with Piece on the ground.
static func paint() -> StandardMaterial3D:
	if not _paint.has("plain"):
		var m := StandardMaterial3D.new()
		m.albedo_texture = Piece.palette(); m.roughness = .82; m.cull_mode = BaseMaterial3D.CULL_DISABLED
		_paint.plain = m
	return _paint.plain

func thing(parent: Node3D, mesh: Mesh, at: Transform3D, far: float = 900.0, material: Material = null) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh; node.material_override = material if material != null else paint()
	node.transform = at
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	node.visibility_range_end = far; node.visibility_range_end_margin = 40.0
	node.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	parent.add_child(node)
	return node

## Where a temporary board for trains running `dir` at edge, s stands: on the driver's left, on the right where
## another track is there: {side, metres}, {} if there is no room for it (between two tracks too close together).
func board_place(row: Dictionary) -> Dictionary:
	for way in [-int(row.dir), int(row.dir)]:
		for out in [3.0, 3.3, 3.7, 4.2]:
			if is_clear(row.edge, row.s, way, out, CLEAR_BOARD, 2.2): return {side = way, metres = out}
	return {}

## The board of a slow order: "caution" (the yellow fishtail), "speed" (the triangle with the figure) or
## "end" (the T/P disc). Only set up here: plate and post are ready (board_parts()).
func board(parent: Node3D, row: Dictionary, anchor: Vector3, place: Dictionary = board_place(row)) -> Node3D:
	if place.is_empty(): return null
	var node := Node3D.new()
	node.position = track(row.edge, row.s, anchor) + forward(row.edge, row.s).cross(Vector3.UP) * int(place.side) * float(place.metres)
	# (Local +Z faces the driver who comes, as the permanent boards.)
	node.basis = Basis.looking_at(forward(row.edge, row.s) * int(row.dir), Vector3.UP)
	for part: Array in board_parts(row.board):
		var piece := MeshInstance3D.new()
		piece.mesh = part[0]; piece.material_override = part[1]; piece.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		node.add_child(piece)
	if row.board == "speed": _figures(node, str(int(row.kmh)))
	elif row.board == "end": _figures(node, "T/P")
	parent.add_child(node)
	return node

const BOARD_HEIGHT := RAIL_TOP + 1.95
const POST_FOOT := -1.0         # under the lowest ground a board stands on: one post does for every place

func _figures(node: Node3D, text: String) -> void:
	_boards._text(node, text, Vector3(0, BOARD_HEIGHT - (.055 if text != "T/P" else 0.0), .067), .0046 if text != "T/P" else .0043, 72)
	node.get_child(-1).gi_mode = GeometryInstance3D.GI_MODE_DISABLED

## [[mesh, material], ...] of a kind of board with its post, made once behind the loading screen (guard.gd warm()):
## building one takes 6 to 19 ms.
func board_parts(kind: String) -> Array:
	if _plates.has(kind): return _plates[kind]
	if _boards == null: _boards = Boards.new(world, null, [])
	var batch := preload("res://game/geographic_mesh.gd").new()
	var y := BOARD_HEIGHT; var i := 0
	while y > POST_FOOT:
		batch.box("white" if i % 2 else "black", Vector3(0, y - .15, 0), Vector3(.07, .3, .07)); y -= .3; i += 1
	# A stay to the ground: it was put up this morning and comes down tonight.
	batch.beam("steel", Vector3(0, BOARD_HEIGHT - .5, -.03), Vector3(0, POST_FOOT, -.93), .03)
	_boards._face(batch, "termination" if kind == "end" else kind, BOARD_HEIGHT)
	var made := Node3D.new()
	batch.finish(made, _boards.materials, "ChaosBoard")
	_plates[kind] = made.get_children().map(func(part): return [part.mesh, part.material_override])
	made.free()
	return _plates[kind]

## Lamps are lit: by the clock, or by the gloom of a storm (game/day_night.gd).
func dark() -> bool:
	return wv != null and wv.get("day_night") != null and float(wv.day_night.state.get("night", 0.0)) > .3

static func lit(colour: Color, energy: float) -> StandardMaterial3D:
	var key := "lit%s%.1f" % [colour.to_html(), energy]
	if not _paint.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = colour; m.emission_enabled = true; m.emission = colour; m.emission_energy_multiplier = energy
		_paint[key] = m
	return _paint[key]

## The glow of a lamp far away (game/shaders/lamp_glow.gdshader).
func glow(parent: Node3D, at: Vector3, colour: Color, energy: float, far: float = 2600.0) -> MeshInstance3D:
	var key := "glow%s%.1f" % [colour.to_html(), energy]
	if not _paint.has(key):
		var m := ShaderMaterial.new(); m.shader = load("res://game/shaders/lamp_glow.gdshader")
		m.set_shader_parameter("tint", colour); m.set_shader_parameter("energy", energy)
		_paint[key] = m
	if not _paint.has("sprite"):
		var q := QuadMesh.new(); q.size = Vector2.ONE; _paint.sprite = q
	var node := MeshInstance3D.new()
	node.mesh = _paint.sprite; node.material_override = _paint[key]; node.position = at
	node.visibility_range_end = far; node.extra_cull_margin = 4.0
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node

## A canvas tool bag, open, and tools beside it.
static func bag_mesh() -> ArrayMesh:
	if _things.has("bag"): return _things.bag
	var p := Piece.new(); var ink := Piece.INK
	p.box(Vector3(0, .11, 0), Vector3(.42, .22, .2), ink.jute); p.box(Vector3(0, .222, 0), Vector3(.36, .012, .14), ink.black)
	p.rod(Vector3(-.12, .22, 0), Vector3(-.1, .36, .02), .012, ink.red, 5); p.rod(Vector3(.05, .22, 0), Vector3(.08, .33, -.02), .012, ink.yellow, 5)
	p.rod(Vector3(-.1, .015, -.2), Vector3(.2, .015, -.24), .012, ink.steel, 5); p.rod(Vector3(-.05, .015, -.28), Vector3(.12, .015, -.33), .014, ink.red, 5)
	_things.bag = p.mesh()
	return _things.bag

static func lantern_mesh() -> ArrayMesh:
	if _things.has("lantern"): return _things.lantern
	var p := Piece.new()
	p.turned(Vector3.ZERO, [[.05, .0], [.06, .03], [.06, .16], [.04, .2], [.001, .21]], Piece.INK.warm, 8)
	_things.lantern = p.mesh()
	return _things.lantern

## A hand lamp on the ground that lights the work about it (one real light, no shadow).
func lantern(parent: Node3D, at: Vector3, energy: float = 2.2, far: float = 7.0) -> Node3D:
	var node := Node3D.new(); node.position = at; parent.add_child(node)
	thing(node, lantern_mesh(), Transform3D.IDENTITY, 900.0, lit(Color(1.0, .86, .6), 9.0))
	glow(node, Vector3.UP * .2, Color(1.0, .86, .6), 5.0)
	var light := OmniLight3D.new(); light.position = Vector3.UP * .9; light.light_color = Color(1.0, .88, .66); light.light_energy = energy; light.omni_range = far
	light.shadow_enabled = false; light.light_volumetric_fog_energy = .1; light.distance_fade_enabled = true; light.distance_fade_begin = 220.0; light.distance_fade_length = 60.0
	node.add_child(light)
	return node
