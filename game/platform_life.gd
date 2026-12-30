extends Node3D
## One station's working life (docs/platform-life.md): the station master and the pointsman who
## come out and show a green flag (a green lamp at night) to a train running through or
## leaving, tea, snack and drinks sellers who walk their beats and work along a train that
## stands, porters who fetch luggage from it on their heads, passengers who stroll or wave a
## train off, a refreshment trolley with its keeper, a water tap, a parcel trolley, dogs asleep
## and on their feet, crows that fly up from a train, pigeons, people asleep at night, moths
## round the lamps, the clock's hands and the shed fans' blades.
##
## game/platform_life_plan.gd says who and where (plain data; the station builder calls
## attach() on its worker thread). Everything else happens on the main thread, and only for the
## station the camera is at: game/platform_life_manager.gd (one node for the whole game) wakes
## this node, tells it four times a second which trains are near (think) and moves whoever is
## walking each frame (step). Nobody here has a _process of their own. The people are the
## railway's figures (game/passenger_figures.gd) in batches; what they carry is one instance
## each in a batch per kind (game/platform_life_props.gd).
##
## TRAIN_GAME_NO_PLATFORM_LIFE=1 leaves all of it out.
const Plan := preload("res://game/platform_life_plan.gd")
const Props := preload("res://game/platform_life_props.gd")
const Figures := preload("res://game/passenger_figures.gd")
const Staff := preload("res://game/platform_life_figures.gd")
const People := preload("res://game/passenger_people.gd")
const Motion := preload("res://game/passenger_motion.gd")
const HIDDEN := Transform3D(Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO), Vector3.ZERO)
## Read once, when the script loads (on the main thread: the station chunk's script preloads it).
static var off := OS.get_environment("TRAIN_GAME_NO_PLATFORM_LIFE") == "1"
## True from 21:30 to 05:30 (the manager keeps it): people are asleep on the platforms.
static var small_hours := false
## For the stats line: time spent writing people to their batches, how many writes, how many people stepped.
static var prof_write_us := 0
static var prof_writes := 0
static var prof_steps := 0
## What happened since the manager's last stats line (printing takes milliseconds: it is done there, outside the timing).
static var noted: Array = []
## TRAIN_GAME_LIFE_STATS=1 also notes when a flag goes up or down, a porter sets off, a seller starts on a train.
static var log_events := OS.get_environment("TRAIN_GAME_LIFE_STATS") == "1"

var plan := {}
var world
var code := ""
var built := false
var night := false
var actors: Array[Actor] = []
var _groups := {}        # "figure#variant", or "piece#variant" of the new people -> {mms: [full, mid, low, shadow], pose, members}
var _prop_batches := {}  # kind -> {mm, count}
var _crows: Array = []   # [index, at, gap, until]
var _crow_mm: MultiMesh
var _frame := 0
var _roads := {}     # platform road -> [a spot beside it, how far that is from its track]
var _on_road := {}   # platform road -> the trains on it at the last think
var _lod_turn := 0
var _sleepers: MultiMeshInstance3D
var _moths: MultiMeshInstance3D
var _crow_turn := 0
## The railway's time as this station last heard it (think), carried on by step.
var clock := 0.0
var _listed := false
var _peopled := false
var _placed := 0
var _to_make: Array = []

class Actor:
	var role := ""
	var kind := 0             # 1 master, 2 walks a beat (sellers, strollers), 3 porter, 4 waver, 0 only stands
	var id := 0
	var person_seed := 0.0
	var skirt := false
	var path: PackedVector3Array
	var cum: PackedFloat32Array
	var length := 0.0
	var d := 0.0
	var target := 0.0
	var speed := 1.0          # the pace walked at
	var pace := 0.0           # the pace now
	var seg := 0
	var pos := Vector3.ZERO
	var fwd := Vector3.FORWARD
	var face := Vector3.ZERO  # which way to turn when standing (zero: stay as arrived)
	var out := Vector3.RIGHT
	var gap := 0.0
	var mid := Vector3.ZERO
	var walk := 0.0
	var cycles := 0.0
	var step := .5
	var hold := 0.0
	var hold_target := 0
	var flags := 0.0
	var pause_until := -1.0   # railway time until which he stands where he is
	var step_pace := -1.0
	var dirs: PackedVector3Array
	var next_pause := 0.0
	var next_face := Vector3.ZERO
	var arrived := true
	var state := 0
	var dir := 1
	var calls := 0
	var timer := 0.0
	var served := ""
	var memo := {}
	var parts: Array = []     # Part: what he is drawn with, one old figure or the pieces of a new person
	var fresh := false        # one of the new people (game/passenger_people.gd)
	var sex := "m"
	var level := 3
	var dirty := true
	var busy := true          # something about this person still changes: step() looks at them
	var props: Array = []     # Prop
	var carry := 0.0          # a porter's load: 0 on the floor by his feet, 1 on his head
	var carry_target := 0.0
	var shown := 1.0          # how much of what is carried is there (0 nothing, 1 all)
	var shown_target := 1.0
	var wind := 0.0
	var bare := false         # no figure: the stray dog
	var every := 1            # moved every so many frames (by distance from the camera)
	var flip := false
	var on: Array             # the trains on this person's platform road just now (the station keeps it)
	var tan := Vector3.FORWARD   # along the platform
	var level_known := false
	var wet := 0.0            # 128: under open sky (the shader wets him in rain)
	var lag := 0.0
	var slot := 0
	var brace := 0.0          # a fast train close by (passenger_real.gdshader)
	var brace_to := 0.0
	var hunch := 0.0          # out in the rain, head drawn in
	var hunch_to := 0.0
	var aside := Vector3.ZERO # a waiting porter's step back from a fast train, and how much of it he has taken
	var aside_k := 0.0
	var aside_to := 0.0
	var aside_until := -1.0

class Part:
	var group: Dictionary
	var index := -1           # where he is in the batch of his level of detail, and in the shadow batch
	var shadow := -1

class Prop:
	var kind := ""
	var mm: MultiMesh
	var index := 0
	var offset := Transform3D.IDENTITY   # in the person's space
	var floor_at := Transform3D.IDENTITY # a porter's load set down (the station's space)
	var custom := Color(0, 0, 0, 0)
	var only := ""                       # "day" / "night": the flag by day, the lamp by night

## The station builder's hook (worker thread): plans the station's life and hangs a node for it
## under the station's root. Nothing is drawn until the camera comes near.
static func attach(root: Node3D, world, station: Dictionary, origin: Vector3) -> void:
	if off: return
	var made: Dictionary = Plan.plan(world, station, origin)
	if made.actors.is_empty() and made.extras.is_empty(): return
	var node: Node3D = new()   # (this script's own class: nothing is loaded on the builder's thread)
	node.name = "PlatformLife"
	node.plan = made
	node.world = world
	node.code = str(station.get("code", ""))
	root.add_child(node)

## (Each time the station's chunk enters the scene, not only the first: main thread.)
func _enter_tree() -> void:
	visible = false
	preload("res://game/platform_life_manager.gd").enrol(self)
	var crowd = _crowd()
	if crowd != null: crowd.meet(self)   # (platform_crowd_view.gd, if they came first)

## (People and their batches refer to each other: undone here, or a freed station would leak them.)
func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for key in _groups: (_groups[key].members as Array).clear()
		for a in actors: a.props.clear(); a.parts.clear()
		actors.clear()

func _exit_tree() -> void:
	preload("res://game/platform_life_manager.gd").strike(self)
	var crowd = _crowd()
	if crowd != null and crowd.life == self: crowd.life = null

## Makes the people and their batches (main thread, once), all at once: tests, and a camera that
## arrives before build_some() has finished.
func build(now: float) -> void:
	while not built: build_some(now)

## One piece of the station's life a call (one batch of figures or of things; the people last),
## so that coming up to a station at line speed never costs a long frame. True once all is made.
func build_some(now: float) -> bool:
	if built: return true
	if not _listed:
		_listed = true
		var counts := {}
		for spec: Dictionary in plan.actors:
			if spec.figure == "": continue   # (the stray dog: no figure, only its own model)
			for key: String in _looks(spec): counts[key] = counts.get(key, 0) + 1
		for key: String in counts: _to_make.append(["figure", key, counts[key]])
		# What is carried, and the animals: how many of each kind.
		var wanted := {}
		for spec: Dictionary in plan.actors:
			for kind: String in _carried(spec.role, spec.get("sips", false)): wanted[kind] = wanted.get(kind, 0) + 1
		for extra: Dictionary in plan.extras: wanted[extra.kind] = wanted.get(extra.kind, 0) + 1
		for kind: String in wanted: _to_make.append(["thing", kind, wanted[kind]])
		return false
	if not _to_make.is_empty():
		var next: Array = _to_make.pop_back()
		if next[0] == "figure": _make_figures(next[1], next[2])
		else: _make_things(next[1], next[2])
		return false
	if not _peopled:
		_peopled = true
		for spec: Dictionary in plan.actors: actors.append(_make(spec, now))
		return false
	# The things and animals, sixty a call.
	var upto := mini(_placed + 60, plan.extras.size())
	for n in range(_placed, upto):
		var extra: Dictionary = plan.extras[n]
		var batch: Dictionary = _prop_batches[extra.kind]
		var mm: MultiMesh = batch.mm
		var index: int = batch.count
		batch.count += 1
		var facing: Vector3 = extra.facing
		mm.set_instance_transform(index, Transform3D(Basis.looking_at(facing), extra.at))
		match extra.kind:
			"dog": mm.set_instance_custom_data(index, Color(extra.seed, 0, 0, 1))
			"crow":
				_crow_mm = mm
				if extra.get("pigeon", false):
					# A pigeon on a tie beam under the shed (seed from 2: the shader greys and plumps it): it stays.
					mm.set_instance_custom_data(index, Color(extra.seed, -1000.0, -30.0, 2))
					continue
				# (On a shed's ridge, the sixth entry true: it looks about, and goes up only from a fast train.)
				var perched: bool = extra.get("perched", false)
				mm.set_instance_custom_data(index, Color(extra.seed, -1000.0, -30.0 if perched else 30.0, 2))
				if not _on_road.has(extra.road): _on_road[extra.road] = []; _roads[extra.road] = [extra.at, extra.gap]
				_crows.append([index, extra.at, extra.gap, -1000.0, extra.seed, perched, _on_road[extra.road]])
			"hand":
				# The hour hand shorter and broader.
				if extra.seed > .5: mm.set_instance_transform(index, Transform3D(Basis.looking_at(-facing).scaled_local(Vector3(1.5, .68, 1.0)), extra.at))
				else: mm.set_instance_transform(index, Transform3D(Basis.looking_at(-facing), extra.at))
				mm.set_instance_custom_data(index, Color(0, 0, extra.seed, 4))
			"sleeper": mm.set_instance_custom_data(index, Color(extra.seed, 0, 0, 5))
			"moths": mm.set_instance_custom_data(index, Color(extra.seed, 0, 0, 6))
			"fan":
				# Most turn, some fast; one in five is switched off.
				var speed := 0.0 if extra.seed < .2 else (7.0 + 9.0 * fposmod(extra.seed * 7.3, 1.0))
				mm.set_instance_transform(index, Transform3D(Basis.IDENTITY, extra.at))
				mm.set_instance_custom_data(index, Color(extra.seed, speed, 0, 3))
			_: mm.set_instance_custom_data(index, Color(extra.seed, 0, 0, 0))
	_placed = upto
	built = _placed >= plan.extras.size()
	return built

## The names of the batches somebody of the plan is drawn in: the pieces of a new person, or one old figure.
static func _looks(spec: Dictionary) -> Array:
	# (Who sees somebody off waves with the arm alone, and what a snack seller's right arm does is its own.)
	var variant: String = "waver" if spec.role == "waver" else (Staff.BASKET if spec.role == "snack" else spec.variant)
	var names: Array = Staff.pieces(spec.figure, variant, spec.id)
	return [spec.figure + "#" + spec.variant] if names.is_empty() else names.map(func(name: String) -> String: return name + "#" + variant)

func _make_figures(key: String, count: int) -> void:
	var name := key.get_slice("#", 0); var variant := key.get_slice("#", 1)
	var fresh := name.begins_with("head_") or name.begins_with("fit_")
	var figure: Dictionary = Staff.piece(name, variant) if fresh else Staff.figure(name, variant)
	var mms := []
	var nodes := []
	for level in 4:
		# (Loose hair is seen from near by only, and casts nothing.)
		if figure.has("last") and level > int(figure.last): mms.append(null); nodes.append(null); continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = figure.meshes[figure.meshes.size() - 1 if level == 3 else level]
		mm.instance_count = count
		mm.visible_instance_count = 0
		var node := MultiMeshInstance3D.new()
		node.multimesh = mm
		node.visible = false
		node.name = "%s_%d" % [key.replace("#", "_"), level]
		node.material_override = figure.get("shadow", figure.material) if level == 3 else figure.material
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if level == 3 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.custom_aabb = AABB(plan.centre - Vector3.ONE * (plan.radius + 3.0), Vector3.ONE * (plan.radius + 3.0) * 2.0)
		add_child(node)
		mms.append(mm)
		nodes.append(node)
	_groups[key] = {name = key, mms = mms, nodes = nodes, pose = figure.pose, figure = figure, members = [], stale = false}

func _make_things(kind: String, count: int) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = Props.mesh(kind)
	mm.instance_count = count
	for i in count: mm.set_instance_transform(i, HIDDEN)
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	node.name = "Life_" + kind
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# (No visibility range: it is measured from the batch's middle, the station's, not from each
	# thing. The whole station sleeps beyond the people's own reach, and these are small.)
	# (Crows fly well away from where they stood.)
	node.custom_aabb = AABB(plan.centre - Vector3.ONE * (plan.radius + 70.0), Vector3.ONE * (plan.radius + 70.0) * 2.0)
	add_child(node)
	_prop_batches[kind] = {mm = mm, count = 0}
	if kind == "sleeper": _sleepers = node
	if kind == "moths": _moths = node

## What somebody of this role has about them.
static func _carried(role: String, sips: bool) -> Array:
	match role:
		"master", "pointsman": return ["flag", "lamp"]
		"tea": return ["can"]
		"drinks": return ["bucket"]
		"stray": return ["stray"]
		"sweeper": return ["broom"]
		"snack": return ["basket"]
		"porter": return ["load"]
		"customer": return ["glass"] if sips else []
	return []

func _make(spec: Dictionary, now: float) -> Actor:
	var a := Actor.new()
	a.role = spec.role
	a.kind = {"master": 1, "tea": 2, "snack": 2, "drinks": 2, "stroller": 2, "sweeper": 2, "porter": 3, "waver": 4}.get(a.role, 0)
	if a.role == "pointsman": a.kind = 1
	a.id = spec.id
	a.person_seed = Figures.seed_of(spec.id)
	a.skirt = Figures.wears_skirt(spec.figure)
	a.path = spec.path
	a.cum = spec.cum
	a.length = a.cum[-1] if a.cum.size() > 0 else 0.0
	a.out = spec.out
	a.gap = spec.gap
	a.aside = spec.get("aside", Vector3.ZERO)
	a.mid = a.path[a.path.size() / 2]
	a.tan = a.out.cross(Vector3.UP).normalized()
	var road: String = spec.road
	if not _on_road.has(road):
		_on_road[road] = []
		_roads[road] = [a.mid, a.gap]
	a.on = _on_road[road]
	for i in a.path.size() - 1:
		var along := a.path[i + 1] - a.path[i]
		along.y = 0.0
		a.dirs.append(along.normalized() if along.length_squared() > .000001 else Vector3.FORWARD)
	a.slot = actors.size()
	if spec.figure == "":
		# The stray dog: a walker with no figure, drawn by its one thing.
		a.bare = true
		a.kind = 2
		a.fwd = spec.face
		a.face = Vector3.ZERO
		a.pos = a.path[0]
		a.speed = 1.25 + .5 * fposmod(a.person_seed * 5.3, 1.0)
		_prop(a, "stray", Transform3D.IDENTITY, Color(a.person_seed, 0, 0, 7))
		_place_on_beat(a, now)
		return a
	for key: String in _looks(spec):
		var part := Part.new(); part.group = _groups[key]; part.group.members.append([a, part]); a.parts.append(part)
	a.fresh = a.parts.size() > 1
	if a.fresh: a.sex = a.parts[1].group.figure.info.get("sex", "m"); a.skirt = a.parts[1].group.figure.info.get("skirted", false)
	a.fwd = spec.face
	a.face = spec.face
	a.wet = 128.0 if spec.get("open", false) and not preload("res://game/platform_crowd_view.gd").dry_people else 65536.0   # (under a roof)
	a.pos = a.path[0]
	var figure: Dictionary = a.parts[0].group.figure
	var hold: Vector4 = Staff.hold_of(spec.variant)
	# Where what they carry is held: in the hand hanging at the left, on the head.
	var low_hand: Vector3 = Motion.arm_point(a.sex, "arm_carry", "L", a.person_seed) if a.fresh else Staff.hand(figure, a.person_seed, Vector4.ZERO, false) + Vector3(-.03, -.01, 0)
	var crown: Vector3 = Motion.hold_point(figure.info, false, a.person_seed).crown if a.fresh else Staff.crown(figure, a.person_seed)
	match a.role:
		"master", "pointsman":
			a.speed = 1.05
			var fist: Vector3 = Motion.arm_point(a.sex, "arm_flag", "R", a.person_seed) if a.fresh else Staff.hand(figure, a.person_seed, hold, true)
			# The stick leans forward and up out of the fist; the cloth hangs below it, outwards.
			var stick := Basis(Vector3.RIGHT, -.95) * Basis(Vector3.UP, PI * .5)
			_prop(a, "flag", Transform3D(stick, fist), Color(a.person_seed, 0, 0, 0), "day")
			_prop(a, "lamp", Transform3D(Basis.IDENTITY, fist + Vector3(0, -.02, -.02)), Color(a.person_seed, 0, 1, 0), "night")
			a.shown = 0.0; a.shown_target = 0.0
		"tea":
			a.speed = .95 + .25 * fposmod(a.person_seed * 5.3, 1.0)
			_prop(a, "can", Transform3D(Basis(Vector3.UP, .3), low_hand), Color(a.person_seed, 0, 0, 0))
			_place_on_beat(a, now)
		"drinks":
			a.speed = .95 + .25 * fposmod(a.person_seed * 5.3, 1.0)
			_prop(a, "bucket", Transform3D(Basis(Vector3.UP, a.person_seed * 5.0), low_hand), Color(a.person_seed, 0, 0, 0))
			_place_on_beat(a, now)
		"snack":
			a.speed = .9 + .25 * fposmod(a.person_seed * 5.3, 1.0)
			a.hold = 7.0; a.hold_target = 7
			_prop(a, "basket", Transform3D(Basis(Vector3.UP, a.person_seed * 6.0), crown), Color(a.person_seed, 0, 0, 0))
			_place_on_beat(a, now)
		"sweeper":
			a.speed = .38 + .12 * fposmod(a.person_seed * 5.3, 1.0)
			# (The pole goes .1 m beside the broom's own middle. A new person has both hands on it, the upper one near its end.)
			var pole := Motion.arm_point(a.sex, "arm_sweep", "R", a.person_seed) + Vector3(-.10, -.26, -.23) if a.fresh else Staff.hand(figure, a.person_seed, Vector4.ZERO, false)
			_prop(a, "broom", Transform3D(Basis.IDENTITY, pole), Color(a.person_seed, 0, 0, 0))
			_place_on_beat(a, now)
		"stroller":
			a.speed = .9 + .3 * fposmod(a.person_seed * 5.3, 1.0)
			_place_on_beat(a, now)
		"porter":
			a.speed = 1.4
			var load := _prop(a, "load", Transform3D(Basis(Vector3.UP, .12), crown), Color(a.person_seed, 0, 0, 0))
			# Set down beside him, on the side away from the track.
			var along := (a.path[mini(1, a.path.size() - 1)] - a.path[0])
			along = Vector3(along.x, 0, along.z).normalized() if along.length_squared() > .0001 else Vector3.FORWARD
			load.floor_at = Transform3D(Basis.looking_at(along), a.path[0] + a.out * .55 - along * .1)
		"customer":
			if spec.get("sips", false):
				a.hold_target = 7 if a.fresh else 5
				a.hold = a.hold_target
				var loose := Vector4(.02, .03, .2, .2)
				var fist: Vector3 = Motion.hold_point(figure.info, false, a.person_seed).hand if a.fresh else Staff.hand(figure, a.person_seed, loose.lerp(Staff.DEFAULT_HOLD, .8), true)
				_prop(a, "glass", Transform3D(Basis.IDENTITY, fist), Color(a.person_seed, 0, 0, 0))
	return a

func _prop(a: Actor, kind: String, offset: Transform3D, custom: Color, only: String = "") -> Prop:
	var p := Prop.new()
	var batch: Dictionary = _prop_batches[kind]
	p.kind = kind
	p.mm = batch.mm
	p.index = batch.count
	batch.count += 1
	p.offset = offset
	p.custom = custom
	p.only = only
	p.mm.set_instance_custom_data(p.index, custom)
	a.props.append(p)
	return p

## A seller is somewhere along the beat when the camera arrives (by the clock, so not always at one end).
func _place_on_beat(a: Actor, now: float) -> void:
	a.d = a.length * fposmod(a.person_seed * 7.7 + floorf(now / 30.0) * .381, 1.0)
	a.target = a.d
	a.dir = 1 if fposmod(a.person_seed * 3.3, 1.0) < .5 else -1
	_locate(a)

## The waiting crowd of this station (game/platform_crowd_moves.gd), or null.
func _crowd(): return preload("res://game/platform_crowd_moves.gd").stations.get(code)

## Four times a second: what the trains near the station (this node's space) ask of everybody.
## `trains` [[head, tail, speed, the station code it will stop at ("" none), id, and optionally
## the vehicles a quarter, half and three quarters of the way along]].
func think(now: float, trains: Array, eye: Vector3, is_night: bool, look: Vector3 = Vector3.ZERO) -> void:
	if night != is_night:
		night = is_night
		for a in actors: a.dirty = true; a.busy = true
	if now < clock - 5.0:
		# The railway's clock went back (another time loaded into the same scene): nobody waits
		# for a moment that is now hours ahead, and the crows forget when they last flew.
		for a in actors:
			a.pause_until = now
			a.timer = now
			a.aside_until = now
			a.memo.clear()
			a.busy = true
		for crow: Array in _crows: crow[3] = -1000.0
	clock = now
	if _sleepers != null and _sleepers.visible != small_hours: _sleepers.visible = small_hours
	if _moths != null and _moths.visible != is_night: _moths.visible = is_night
	# Which trains are on which platform road: by the track edges the game says each train
	# stands on; for a tool's stand-in train (no edges) by measuring from one spot on the road.
	for road: String in _roads:
		var on: Array = _on_road[road]
		on.clear()
		for train: Array in trains:
			if train.size() >= 9:
				if (train[8] as Array).has(road): on.append(train)
			else:
				var ref: Array = _roads[road]
				if absf(_to_train(ref[0], train) - float(ref[1])) < 1.9: on.append(train)
	_lod_turn = (_lod_turn + 1) % 3
	var crowd = _crowd()
	for a in actors:
		if a.kind >= 2: _brace(a)
		# In the rain with no roof over them they draw the head in and fold their arms, as the waiting
		# crowd does: those with nothing in their hands.
		if a.wet == 128.0 and not a.bare:
			a.hunch_to = snappedf(smoothstep(.1, .5, crowd.rain) * (.7 + .3 * a.person_seed), .1) if crowd != null and a.hold_target == 0 and (a.props.is_empty() or a.kind == 3 and a.state == 0) else 0.0
			if a.hunch_to != a.hunch: a.busy = true
		# Somebody of the waiting crowd crosses in front (to the roof, back from the edge): let them.
		if crowd != null and a.pace > .1 and crowd.walking_near(a.pos + a.fwd * .75, .8): a.pause_until = maxf(a.pause_until, clock + .5)
		# Somebody whose wait is over walks on.
		if not a.busy and now >= a.pause_until and absf(a.target - a.d) > .02: a.busy = true
		match a.kind:
			1: _think_master(a, trains)
			2: _think_seller(a, a.on)
			3: _think_porter(a, a.on)
			4: _think_waver(a, a.on, now)
		# Level of detail, with the crowd's own distances and slack (a third of the people at a time).
		if (a.slot + _lod_turn) % 3 != 0 and a.level_known: continue
		a.level_known = true
		var distance := eye.distance_to(a.pos)
		a.every = 5 if distance > 60.0 else (3 if distance > 25.0 else (2 if distance > 10.0 else 1))
		# Behind the camera nobody sees a step: every sixth frame keeps them in place.
		if look != Vector3.ZERO and (a.pos - eye).dot(look) < -2.0: a.every = 6
		var level := Figures.lod_for(distance, a.level if a.level < 3 else -1, a.fresh)
		if level == Figures.FAR: level = 2   # (a dozen people, each dressed for their work)
		if level != a.level:
			a.level = level
			if a.bare: a.dirty = true; a.busy = true
			else:
				for part: Part in a.parts: part.group.stale = true
	for key in _groups:
		var group: Dictionary = _groups[key]
		if group.stale: _regroup(group)
	# Crows go up from a train that moves on their own track, or from somebody walking up to them.
	# (A fifth of them at each think: a crow notices within a second.)
	_crow_turn = (_crow_turn + 1) % 5
	for i in range(_crow_turn, _crows.size(), 5):
		var crow: Array = _crows[i]
		if now < crow[3]: continue
		var at: Vector3 = crow[1]
		var perched: bool = crow[5]
		var startled := not perched and eye.distance_squared_to(at) < 20.0
		if not startled:
			for train: Array in crow[6]:
				if train[2] > (9.0 if perched else 2.0) and _to_train(at, train) < float(crow[2]) + 6.0: startled = true; break
		if startled:
			var away: float = 22.0 + 25.0 * fposmod(crow[4] * 9.1, 1.0)
			crow[3] = now + away + 2.0
			_crow_mm.set_instance_custom_data(crow[0], Color(crow[4], now + (1.5 if perched else .6) * fposmod(crow[4] * 17.0, 1.0), -away if perched else away, 2))

## Somebody of this figure changed level of detail: each of the figure's four batches (full, mid,
## low, shadow) is given exactly the people who are drawn with it now, and draws no more
## instances than that (a batch nobody is in is not drawn at all).
func _regroup(group: Dictionary) -> void:
	group.stale = false
	var counts := [0, 0, 0, 0]
	for member: Array in group.members:
		var a: Actor = member[0]; var part: Part = member[1]
		part.index = -1; part.shadow = -1
		if a.level < 3:
			if group.mms[a.level] != null: part.index = counts[a.level]; counts[a.level] += 1
			if a.level <= 1 and group.mms[3] != null: part.shadow = counts[3]; counts[3] += 1
		a.dirty = true; a.busy = true
	for level in 4:
		if group.mms[level] == null: continue
		(group.mms[level] as MultiMesh).visible_instance_count = counts[level]
		(group.nodes[level] as MultiMeshInstance3D).visible = counts[level] > 0

## The master walks out to the edge for a train, shows the flag to one that runs through or
## pulls out, watches it past, and goes back.
func _think_master(a: Actor, trains: Array) -> void:
	var wanted := false
	var show := false
	var spot: Vector3 = a.path[-1]
	var towards := Vector3.ZERO
	var wind := 0.0
	for train: Array in trains:
		var head: Vector3 = train[0]; var tail: Vector3 = train[1]
		var beside := _to_train(spot, train)
		var near_end := minf(_flat(spot, head), _flat(spot, tail))
		var last: float = a.memo.get(train[4], near_end)
		a.memo[train[4]] = near_end
		if beside > 70.0 and near_end > 650.0: continue
		var moving: bool = train[2] > .5
		if moving and near_end < 650.0: wanted = true
		elif not moving and beside < 30.0: wanted = true
		if not moving or train[3] == code: continue
		if beside < 45.0 or (near_end < 240.0 and near_end < last - .001):
			show = true
			var nearer: Vector3 = head if _flat(spot, head) < _flat(spot, tail) else tail
			towards = nearer - spot
			if beside < 12.0: wind = clampf(train[2] / 20.0, .15, 1.0)
	if a.memo.size() > 24: a.memo.clear()
	a.target = a.length if wanted else 0.0
	a.speed = 1.25 if show else 1.0
	var at_edge := a.d > a.length - .1
	a.hold_target = 7 if show and at_edge else 0
	a.shown_target = 1.0 if show and at_edge else 0.0
	if log_events and (a.state == 1) != show:
		a.state = 1 if show else 0
		noted.append("LIFE %s %s: flag %s (railway time %s)" % [code, a.role, "up" if show else "down", _hms()])
	if a.wind != wind:
		a.wind = wind
		for p: Prop in a.props:
			if p.kind == "flag": p.custom.g = wind; p.mm.set_instance_custom_data(p.index, p.custom)
	# Standing: he faces the track, turned a little towards the train he signals.
	var facing := -a.out
	if show and towards.length_squared() > 1.0:
		towards = Vector3(towards.x, 0, towards.z).normalized()
		facing = (facing + towards * .9).normalized()
	a.next_face = facing
	if a.arrived and a.face.dot(facing) < .995: a.face = facing; a.busy = true
	if absf(a.target - a.d) > .05 or a.hold_target != int(a.hold) or a.shown != a.shown_target: a.busy = true

## A fast train passes close: they lean away from it, hold on to what they wear.
func _brace(a: Actor) -> void:
	var to := 0.0
	if not a.bare and a.gap < 5.5:
		for train: Array in a.on:
			var fast := smoothstep(8.0, 30.0, absf(float(train[2])))
			if fast <= 0.0: continue
			var off := _to_train(a.pos, train) - a.gap
			if off < 8.0: to = maxf(to, fast * (1.0 - smoothstep(2.8, 5.5, a.gap)))
			elif off < 60.0: to = maxf(to, .4 * fast * (1.0 - smoothstep(2.8, 5.5, a.gap)))
	a.brace_to = snappedf(to, .1)
	if a.brace_to != a.brace: a.busy = true

## The porter who waits near the edge steps back before a fast train is there, and comes back to his
## load some seconds after it.
func _stand_back(a: Actor) -> void:
	if a.aside == Vector3.ZERO: return
	for train: Array in a.on:
		var speed := absf(float(train[2]))
		if speed < 8.0: continue
		var id := str(train[4])
		var off := _to_train(a.pos, train)
		var last: float = a.memo.get(id, INF)
		a.memo[id] = off
		if off < a.gap + 6.0 or (off < last and off < speed * (3.2 + 1.6 * a.person_seed) + a.gap): a.aside_until = clock + 1.2 + 2.5 * a.person_seed
	if a.memo.size() > 12: a.memo.clear()
	a.aside_to = 1.0 if clock < a.aside_until else 0.0
	if a.aside_to != a.aside_k: a.busy = true

## A seller walks the beat with long waits at its ends; along a train that stands he goes from
## window to window; when one runs in he stands and watches it.
func _think_seller(a: Actor, trains: Array) -> void:
	var serving := false
	var incoming := false
	var low := 0.0
	var high := a.length
	for train: Array in trains:   # (those on his own platform road)
		var from := _along(a, train[0]); var to := _along(a, train[1])
		var t0 := maxf(0.0, minf(from, to) - 8.0); var t1 := minf(a.length, maxf(from, to) + 8.0)
		if t1 - t0 < 4.0: continue
		if train[2] < .4: serving = not a.role in ["stroller", "sweeper"] and not a.bare; low = t0; high = t1
		elif train[2] > 1.0 and a.d > minf(from, to) - 40.0 and a.d < maxf(from, to) + 40.0: incoming = true
	if incoming and not serving:
		if a.state != 9:
			a.state = 9
			a.target = clampf(a.d + a.dir * minf(1.2, a.pace * a.pace), 0.0, a.length)
			a.next_face = -a.out; a.next_pause = 1.0
			a.busy = true
		elif a.arrived: a.pause_until = maxf(a.pause_until, clock + .6)
		return
	if a.state == 9: a.state = 0
	if not a.arrived or clock < a.pause_until: return
	a.calls += 1
	var r := _chance(a.id, a.calls)
	var r2 := _chance(a.id + 7, a.calls)
	if log_events and serving != (a.served != ""):
		a.served = "x" if serving else ""
		noted.append("LIFE %s %s: %s (railway time %s)" % [code, a.role, "works along a standing train" if serving else "back to the beat", _hms()])
	if serving:
		a.speed = 1.3
		var here := clampf(a.d, low, high)
		if absf(here - a.d) > 1.0:
			a.target = here + (2.0 if here <= low else -2.0)   # get to the train first
		else:
			var to := a.d + a.dir * (5.0 + 6.0 * r)
			if to > high or to < low:
				a.dir = -a.dir
				to = a.d + a.dir * (5.0 + 6.0 * r)
			a.target = clampf(to, low, high)
		a.next_pause = 2.5 + 3.5 * r2
		a.next_face = -a.out
	else:
		a.speed = .85 + .25 * fposmod(a.person_seed * 5.3, 1.0)
		if r < .3 and a.d > 6.0 and a.d < a.length - 6.0:
			# A stop on the way: he turns to the people waiting and calls his wares.
			a.target = clampf(a.d + a.dir * (6.0 + 14.0 * r2), 0.0, a.length)
			a.next_pause = 3.0 + 5.0 * r2
			a.next_face = a.out.rotated(Vector3.UP, (r2 - .5) * 1.6)
		else:
			if (a.dir > 0 and a.d > a.length - 1.0) or (a.dir < 0 and a.d < 1.0): a.dir = -a.dir
			a.target = a.length if a.dir > 0 else 0.0
			a.next_pause = 5.0 + 12.0 * r2
			a.next_face = (-a.out).rotated(Vector3.UP, (r - .5) * 1.2)
		# (A passenger out for a stroll stands about much longer than a seller.)
		if a.role == "stroller": a.next_pause = 12.0 + a.next_pause * 4.0
		if a.role == "sweeper": a.speed = .38 + .12 * fposmod(a.person_seed * 5.3, 1.0); a.next_pause *= .5
		if a.bare:
			a.speed = 1.25 + .5 * fposmod(a.person_seed * 5.3, 1.0)
			a.next_pause = 9.0 + a.next_pause * 2.5   # (it stands about longer than it trots)
			a.next_face = Vector3.ZERO   # (a dog stands as it stopped)
	a.target = clampf(a.target, 0.0, a.length)
	a.arrived = false
	a.busy = true

## A porter waits at his end of the platform with the last load at his feet. When a train stands
## he walks to it, takes a load on his head, carries it back and sets it down.
func _think_porter(a: Actor, trains: Array) -> void:
	match a.state:
		0:
			_stand_back(a)
			for train: Array in trains:
				if a.aside_k > 0.0 or a.aside_to > 0.0 or train[2] > .4 or str(train[4]) == a.served: continue
				var from := _along(a, train[0]); var to := _along(a, train[1])
				var t0 := maxf(0.0, minf(from, to)); var t1 := minf(a.length, maxf(from, to))
				if t1 - t0 < 6.0: continue
				a.served = str(train[4])
				a.state = 1
				a.target = clampf(maxf(t0 + 4.0, a.length * (.55 + .4 * _chance(a.id, a.calls))), 6.0, minf(a.length, t1))
				a.calls += 1
				a.speed = 1.45
				a.next_pause = 5.0; a.next_face = -a.out
				a.shown_target = 0.0   # whoever owned the last load has taken it
				a.arrived = false; a.busy = true
				if log_events: noted.append("LIFE %s porter: goes to train %s (railway time %s)" % [code, a.served, _hms()])
				break
		1:
			if a.arrived:
				# At the door: the load comes down to him.
				a.state = 2
				a.carry = 1.0; a.carry_target = 1.0
				a.shown_target = 1.0
				a.hold_target = 7
				a.busy = true
		2:
			if a.arrived and clock >= a.pause_until and a.shown >= 1.0:
				a.state = 3
				a.target = 0.0
				a.speed = 1.0
				a.next_pause = 1.0; a.next_face = -a.out
				a.arrived = false; a.busy = true
		3:
			if a.arrived:
				a.state = 4
				a.carry_target = 0.0
				a.hold_target = 0
				a.busy = true
		4:
			if a.carry <= 0.0: a.state = 0

## Somebody seeing a passenger off: watches the train that stands at their platform, and waves
## after it for a while when it pulls out.
func _think_waver(a: Actor, trains: Array, now: float) -> void:
	var watching := false
	for train: Array in trains:   # (those on their own platform road)
		# Abreast of them: its ends lie either way along the platform, or one is within a few metres.
		var fore := (train[0] as Vector3 - a.pos).dot(a.tan); var aft := (train[1] as Vector3 - a.pos).dot(a.tan)
		if fore * aft > 0.0 and minf(absf(fore), absf(aft)) > 8.0: continue
		var id := str(train[4])
		var speed: float = train[2]
		var head: Vector3 = train[0]
		if speed < .3:
			a.memo[id] = head
			watching = true
		elif a.memo.has(id):
			# It stood here and now it moves: wave, turning after it, for ten seconds.
			var from: Vector3 = a.memo[id]
			if a.state == 0 and _flat(from, head) > .5:
				a.state = 1
				a.timer = now + 8.0 + 4.0 * _chance(a.id, a.calls)
				a.calls += 1
			if a.state == 1:
				var going := head - from
				going = Vector3(going.x, 0, going.z).normalized()
				a.face = (-a.out + going * 1.2).normalized()
				a.busy = true
	if a.memo.size() > 12: a.memo.clear()
	if a.state == 1:
		if now > a.timer:
			a.state = 0
			a.hold_target = 0
			a.memo.clear()
		else:
			# The hand goes up, and to and fro.
			a.hold_target = 7 if a.hold <= 4.0 else (4 if a.hold >= 7.0 else a.hold_target)
			if a.hold_target == 0 or a.fresh: a.hold_target = 7     # (a new person's hand waves of itself: arm_wave)
		a.busy = true
	var attends := 2.0 if watching and a.state == 0 else 0.0
	if attends != a.flags:
		a.flags = attends
		a.dirty = true; a.busy = true

## Every frame, for whoever is busy: walk on, turn, raise or lower an arm, and write the result.
func step(frame_dt: float) -> void:
	_frame += 1
	clock += frame_dt
	for a in actors:
		if not a.busy: continue
		var dt := frame_dt
		if a.every > 1:
			# Further off a walker is moved every second frame (beyond 10 m), every third (25 m) or
			# every fifth (60 m): a few centimetres at a time, too small to see from there.
			a.lag += frame_dt
			if (_frame + a.slot) % a.every != 0: continue
			dt = a.lag
			a.lag = 0.0
		var changed := a.dirty
		a.dirty = false
		var still := true
		# ---- walking: the pace eases in and out, the stride goes with the distance covered
		var remaining := a.target - a.d
		var away := absf(remaining)
		var moved := 0.0
		var waiting := clock < a.pause_until
		if away > .02 and waiting:
			pass   # waiting where he is
		elif away > .02:
			var wanted := minf(a.speed, sqrt(2.0 * 1.1 * away) + .08)
			a.pace = move_toward(a.pace, wanted, dt * 2.2)
			moved = minf(away, a.pace * dt)
			a.d += moved * signf(remaining)
			_locate(a)
			var heading := a.dirs[a.seg]
			if remaining < 0.0: heading = -heading
			if a.fwd.dot(heading) < .9995: _turn(a, heading, dt * 5.0)
			a.arrived = false
			still = false; changed = true
		elif not a.arrived:
			a.target = a.d   # (within two centimetres: he stops where he is, nothing snaps)
			a.pace = 0.0
			a.arrived = true
			a.pause_until = clock + a.next_pause
			a.face = a.next_face
			still = false; changed = true
		if waiting and a.pace > 0.0:
			a.pace = move_toward(a.pace, 0.0, dt * 2.2)
			still = false
		var walk_to := clampf(a.pace / .5, 0.0, 1.0) if moved > .0003 else move_toward(a.walk, 0.0, dt * 3.0)
		# ---- a porter's step back from a fast train and home again, his eyes on it: two small paces
		if a.aside_k != a.aside_to:
			var far := a.aside.length()
			var was := smoothstep(0.0, 1.0, a.aside_k)
			a.aside_k = move_toward(a.aside_k, a.aside_to, dt * (.8 if a.aside_to > 0.0 else .55) / far)
			_locate(a)
			a.pos += a.aside * smoothstep(0.0, 1.0, a.aside_k)
			var gone := absf(smoothstep(0.0, 1.0, a.aside_k) - was) * far
			walk_to = clampf(maxf(gone / maxf(dt, .001) / .5, .15), 0.0, 1.0)
			a.step = Figures.step_length(maxf(gone / maxf(dt, .001), .3), a.person_seed, a.skirt)
			a.step_pace = -1.0
			a.walk = walk_to
			a.cycles += (gone if a.aside_to <= 0.0 else -gone) / (2.0 * maxf(a.step * a.walk, .04))
			still = false; changed = true
		if walk_to != a.walk or moved > 0.0:
			if absf(a.pace - a.step_pace) > .015:
				a.step_pace = a.pace
				a.step = Figures.step_length(maxf(a.pace, .3), a.person_seed, a.skirt)
			a.walk = walk_to
			a.cycles += moved / (2.0 * maxf(a.step * a.walk, .04))
			still = false; changed = true
		# ---- standing: turn to face what he attends to
		if moved <= 0.0 and a.face != Vector3.ZERO and a.fwd.dot(a.face) < .999:
			_turn(a, a.face, dt * 3.5)
			still = false; changed = true
		# ---- the arm that holds something goes up and down over a second
		if a.hold != float(a.hold_target):
			var before := int(a.hold)
			a.hold = move_toward(a.hold, float(a.hold_target), dt * 7.0)
			if int(a.hold) != before or a.hold == float(a.hold_target): changed = true
			still = false
		if a.brace != a.brace_to:
			a.brace = move_toward(a.brace, a.brace_to, dt * (2.2 if a.brace_to > a.brace else .8))
			still = false; changed = true
		if a.hunch != a.hunch_to:
			a.hunch = move_toward(a.hunch, a.hunch_to, dt * .8)
			still = false; changed = true
		if a.shown != a.shown_target:
			a.shown = move_toward(a.shown, a.shown_target, dt * (1.6 if a.role == "porter" else 2.5))
			still = false; changed = true
		if a.carry != a.carry_target:
			a.carry = move_toward(a.carry, a.carry_target, dt * 1.1)
			still = false; changed = true
		if changed:
			if log_events:
				var t0 := Time.get_ticks_usec()
				_write(a)
				prof_write_us += Time.get_ticks_usec() - t0
				prof_writes += 1
			else: _write(a)
		if still: a.busy = false
		if log_events: prof_steps += 1

func _write(a: Actor) -> void:
	var body := Transform3D(Basis.looking_at(a.fwd), a.pos)
	if a.level < 3 and not a.parts.is_empty():
		var data := Color(a.person_seed, a.step * a.walk, fposmod(a.cycles + a.person_seed, 1.0), 1.0 + 4.0 * float(int(a.hold)) + a.flags + a.wet + 256.0 * roundi(a.hunch * 15.0) + 4096.0 * roundi(a.brace * 15.0))
		# (The shadow keeps step at half the rate: its legs are a few pixels.)
		a.flip = not a.flip
		for part: Part in a.parts:
			var xf: Transform3D = body * part.group.pose
			if part.index >= 0:
				var mm: MultiMesh = part.group.mms[a.level]
				mm.set_instance_transform(part.index, xf)
				mm.set_instance_custom_data(part.index, data)
			if part.shadow >= 0:
				var mm: MultiMesh = part.group.mms[3]
				mm.set_instance_transform(part.shadow, xf)
				if a.flip or a.walk <= 0.0: mm.set_instance_custom_data(part.shadow, data)
	for p: Prop in a.props:
		var amount := a.shown
		if p.only == "day" and night: amount = 0.0
		elif p.only == "night" and not night: amount = 0.0
		if amount <= 0.001 or a.level >= 3:
			p.mm.set_instance_transform(p.index, HIDDEN)
			continue
		var xf := body * p.offset
		if a.bare:
			# The dog's legs go by the distance trotted, as people's do.
			p.custom.g = fposmod(a.cycles * 2.4, 1.0)   # (a dog's stride is a good deal shorter than a man's)
			p.custom.b = a.walk
			p.mm.set_instance_custom_data(p.index, p.custom)
		if p.kind == "load" and a.carry < 1.0:
			# Lowered from the head to the floor beside him (or lifted), in an arc out to the side.
			var k := a.carry * a.carry * (3.0 - 2.0 * a.carry)
			xf = p.floor_at.interpolate_with(xf, k)
			xf.origin += a.out * .25 * sin(k * PI)
		if amount < 1.0: xf.basis = xf.basis.scaled(Vector3.ONE * amount)
		p.mm.set_instance_transform(p.index, xf)

## Where `a.d` is on the path (the segment is remembered: people move a few centimetres a frame).
func _locate(a: Actor) -> void:
	var last := a.path.size() - 2
	if last < 0:
		a.pos = a.path[0]
		return
	var seg := clampi(a.seg, 0, last)
	while seg < last and a.d > a.cum[seg + 1]: seg += 1
	while seg > 0 and a.d < a.cum[seg]: seg -= 1
	a.seg = seg
	var span := a.cum[seg + 1] - a.cum[seg]
	a.pos = a.path[seg].lerp(a.path[seg + 1], clampf((a.d - a.cum[seg]) / maxf(span, .001), 0.0, 1.0))

## Turns the heading towards `to` (level), by at most `share` of the way; about-turns go round, not through.
func _turn(a: Actor, to: Vector3, share: float) -> void:
	to.y = 0.0
	if to.length_squared() < .000001: return
	to = to.normalized()
	var dot := a.fwd.dot(to)
	if dot > .9995:
		a.fwd = to
		return
	var angle := acos(clampf(dot, -1.0, 1.0))
	var turn := minf(angle, maxf(angle * clampf(share, 0.0, 1.0), .012))
	var way := signf(a.fwd.cross(to).y)
	if way == 0.0: way = 1.0
	a.fwd = a.fwd.rotated(Vector3.UP, way * turn).normalized()

## Distance along the actor's path of the point abreast of `p` (the path is nearly straight).
func _along(a: Actor, p: Vector3) -> float:
	var chord := a.path[-1] - a.path[0]
	var span := Vector2(chord.x, chord.z).length()
	if span < .01: return 0.0
	return Vector2(p.x - a.path[0].x, p.z - a.path[0].z).dot(Vector2(chord.x, chord.z) / span) * a.length / span

static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()

## Level distance from `p` to the segment a-b.
static func _to_segment(p: Vector3, a: Vector3, b: Vector3) -> float:
	var q := Vector2(p.x, p.z); var s := Vector2(a.x, a.z); var e := Vector2(b.x, b.z)
	var along := e - s
	var span := along.length_squared()
	var t := clampf((q - s).dot(along) / span, 0.0, 1.0) if span > .0001 else 0.0
	return q.distance_to(s + along * t)

## Level distance from `p` to a train: its two ends and, when the game gives them, three
## vehicles between (a long train on a curved platform is no straight line).
static func _to_train(p: Vector3, train: Array) -> float:
	if train.size() < 8: return _to_segment(p, train[0], train[1])
	return minf(minf(_to_segment(p, train[0], train[5]), _to_segment(p, train[5], train[6])), minf(_to_segment(p, train[6], train[7]), _to_segment(p, train[7], train[1])))

static func _chance(id: int, n: int) -> float:
	return fposmod(float(posmod(id * 7919 + n * 104729, 99991)) * .6180339887, 1.0)

func _hms() -> String:
	if world == null: return "?"
	var clock := int(fposmod(world.clock_start + world.time, 86400.0))
	return "%02d:%02d:%02d" % [clock / 3600, clock / 60 % 60, clock % 60]

## Out of reach: nothing is looked at until the camera comes back.
func sleep() -> void:
	visible = false

func wake(now: float) -> void:
	if not built: build(now)
	visible = true
	for a in actors: a.busy = true; a.dirty = true

## Sends every crow up now (tools/look_platform_life.gd --startle, to watch them go).
func startle(now: float) -> void:
	for crow: Array in _crows:
		var away: float = 22.0 + 25.0 * fposmod(crow[4] * 9.1, 1.0)
		crow[3] = now + away + 2.0
		_crow_mm.set_instance_custom_data(crow[0], Color(crow[4], now + .6 * fposmod(crow[4] * 17.0, 1.0), -away if crow[5] else away, 2))

## For tests and the stats line.
func busy_count() -> int:
	var n := 0
	for a in actors:
		if a.busy: n += 1
	return n
