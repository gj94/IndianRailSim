extends Node3D
## What is to be seen of chaos mode (docs/chaos-contract.md, docs/chaos-view.md): the men at a
## repair, the boards, the maintainer at a dark signal, cattle, and water, rocks and a tree. It reads
## the plain rows of the simulation (`world.disruptions.chaos.scenes()`) four times a second at most
## and hands each to a part of its kind (game/chaos/<what>.gd); its lookouts and boards are shown for
## every kind alike (game/chaos/guard.gd). A picture is a function of its row.
## `chaos_view` on geographic_world.gd.
##
## With no chaos nothing is made or loaded here and nothing runs: prepare() wakes it.
const REFRESH := .25            # seconds between two readings
const MAKE := 3000.0            # metres from the camera: a part is made
const DROP := 3800.0            # and taken away again
const STEP_USEC := 500          # what a frame may spend on making things: then the rest waits for the next
const LOADING_USEC := 20000     # ... behind the loading screen (after a skip, a jump to another cab)
const SLOW_USEC := 400          # with TRAIN_GAME_CHAOS_STATS=1 whatever takes longer is named (=2: every step is)
const WARM_FRAMES := 4          # drawn this often behind the loading screen before they go
const PARTS := {"works": "res://game/chaos/works.gd", "signal": "res://game/chaos/signal.gd", "cattle": "res://game/chaos/cattle.gd",
	"flood": "res://game/chaos/flood.gd", "rockfall": "res://game/chaos/rockfall.gd", "tree": "res://game/chaos/tree.gd",
	"points": "res://game/chaos/points.gd"}

## The lookouts and the temporary boards of every row, whatever it is, part or no part.
const GUARD := "res://game/chaos/guard.gd"

var world: RailWorld
var origin := Vector3.ZERO
var geo
var wv                          # game/geographic_world.gd (its materials, whether the screen is up)
var kit                         # game/chaos/kit.gd, null until prepare()
var sounds = null               # game/chaos/sounds.gd: what the rows sound like
var _sounding := false
var parts := {}                 # number -> {node (null: no part of that kind), guard, anchor, what, far, taken}
var _steps: Array = []          # [part's node, Callable]: what is still to be made
var _wait := 0.0
var _read_last := false         # the frame before this one read the rows
var _warm: Node3D = null
var _warm_frames := 0
var _scripts := {}              # what -> its script, those there are
var _stats := OS.get_environment("TRAIN_GAME_CHAOS_STATS") in ["1", "2"]
var _every := OS.get_environment("TRAIN_GAME_CHAOS_STATS") == "2"
var _cost := [0, 0, 0]
## Rows to show in place of the simulation's, for tools and tests.
var rows_for_test: Array = []:
	set(value):
		rows_for_test = value
		_wait = 0.0
		if kit != null: set_process(true)

func setup(w: RailWorld, coordinate_origin: Vector3, geography = null, view = null) -> void:
	world = w; origin = coordinate_origin; geo = geography; wv = view
	name = "ChaosView"
	set_process(false)

## Once behind the loading screen, after chaos was chosen or loaded: makes what the kinds need and has
## it drawn, so that nothing is made ready when it first comes into view.
func prepare() -> void:
	if kit == null:
		kit = load("res://game/chaos/kit.gd").new(world, geo, wv)
		if preload("res://game/line_life.gd").off: _own_clock()
		if ResourceLoader.exists("res://game/chaos/sounds.gd"):
			sounds = load("res://game/chaos/sounds.gd").new(); sounds.setup(self); add_child(sounds)
		if DisplayServer.get_name() != "headless": _warm_up()
	set_process(true)

func _warm_up() -> void:
	_warm = Node3D.new(); _warm.name = "Warm"; add_child(_warm)
	var i := 0
	for script: Script in [load(GUARD)] + PARTS.keys().map(_script):
		if script == null: continue
		var began := Time.get_ticks_usec()
		var made: Array = script.warm(kit)
		if _stats: print("CHAOSSTATS warm %s: %d things, %.0f ms" % [script.resource_path.get_file(), made.size(), (Time.get_ticks_usec() - began) * .001])
		for node: Node3D in made:
			var holder := Node3D.new(); holder.position = Vector3((i % 9) - 4, (i / 9) % 5 - 2, 0) * 2.0
			_warm.add_child(holder); holder.add_child(node); i += 1
	# What fades with distance is also asked for half seen, before its distances are taken away: else the picture
	# stands still when the first one comes in (docs/train-hitches.md; 227 ms for the herdsman's lantern).
	preload("res://game/fade_programs.gd").ask(_warm)
	# (Every level of detail is drawn, not only the one for this distance.)
	for node: GeometryInstance3D in _warm.find_children("*", "GeometryInstance3D", true, false):
		node.visibility_range_begin = 0.0; node.visibility_range_end = 0.0

func _script(what: String) -> Script:
	if not _scripts.has(what): _scripts[what] = load(PARTS[what]) if PARTS.has(what) and ResourceLoader.exists(PARTS[what]) else null
	return _scripts[what]

## A part's work in small steps: `step` is called in a later frame, nearest part first.
func later(part: Node3D, step: Callable) -> void:
	_steps.append([part, step])

func rebase(coordinate_origin: Vector3) -> void:
	origin = coordinate_origin
	for number in parts:
		for node in [parts[number].node, parts[number].guard]:
			if node != null: node.position = parts[number].anchor - origin

## Where something of row `number` stands or lies: [[place (absolute), radius], ...]. Its part and its
## lookouts share it: whoever sets something down adds it, and looks here first (kit.gd clear_place()).
func taken(number: int) -> Array:
	return parts[number].taken if parts.has(number) else []

func rows() -> Array:
	if not rows_for_test.is_empty(): return rows_for_test
	var d = world.disruptions if world != null else null
	var chaos = d.get("chaos") if d != null else null
	return chaos.scenes() if chaos != null else []

func _process(delta: float) -> void:
	var began := Time.get_ticks_usec()
	if _warm != null: _keep_warm()
	_wait -= delta
	# (Never both in one frame, and in turn when frames are longer than REFRESH.)
	if _wait <= 0.0 and (_steps.is_empty() or not _read_last):
		_wait = REFRESH; _read_last = true
		_read()
	else:
		_read_last = false
		if not _steps.is_empty(): _work(began)
	if _stats: _count(Time.get_ticks_usec() - began)

func _read() -> void:
	var camera := get_viewport().get_camera_3d()
	var eye := (camera.global_position if camera != null else Vector3.ZERO) + origin
	var here := {}
	var read_began := Time.get_ticks_usec()
	var found := rows()
	if _stats and Time.get_ticks_usec() - read_began > SLOW_USEC: _slow("the rows", Time.get_ticks_usec() - read_began)
	# (And once with none: they fall silent.)
	if sounds != null and (_sounding or not found.is_empty()): sounds.show_rows(found)
	_sounding = not found.is_empty()
	for row: Dictionary in found:
		var number: int = row.number
		here[number] = true
		var held: Dictionary = parts.get(number, {})
		var at: Vector3 = held.anchor if not held.is_empty() else world.graph.position(row.edge, row.s)
		var far := Vector2(at.x - eye.x, at.z - eye.z).length()
		if held.is_empty():
			if far > MAKE + float(row.get("metres", 0.0)): continue
			held = {node = null, guard = null, anchor = at, what = row.what, far = far, taken = []}
			parts[number] = held
			_steps.append([self, _make.bind(held, "node", _script(row.what), row)])
			_steps.append([self, _make.bind(held, "guard", load(GUARD), row)])
			continue
		elif far > DROP + float(row.get("metres", 0.0)):
			_drop(number); continue
		held.far = far
		for node in [held.node, held.guard]:
			if node == null: continue
			var show_began := Time.get_ticks_usec()
			node.set_meta("far", far); node.show_row(row)
			if _stats and Time.get_ticks_usec() - show_began > SLOW_USEC: _slow("show_row of " + node.name, Time.get_ticks_usec() - show_began)
	for number in parts.keys():
		if not here.has(number): _drop(number)
	if found.is_empty() and _warm == null and rows_for_test.is_empty() and (world.disruptions == null or world.disruptions.get("chaos") == null): set_process(false)

func _make(held: Dictionary, which: String, script: Script, row: Dictionary) -> void:
	if script == null or not is_same(parts.get(row.number), held): return
	var began := Time.get_ticks_usec()
	var node: Node3D = script.new()
	node.name = "Chaos_%d_%s" % [row.number, row.what if which == "node" else which]
	node.position = held.anchor - origin
	node.set_meta("anchor", held.anchor); node.set_meta("far", held.far)
	add_child(node)
	held[which] = node
	node.setup(self, row)
	if _stats and Time.get_ticks_usec() - began > SLOW_USEC: _slow("setup of " + node.name, Time.get_ticks_usec() - began)

func _drop(number: int) -> void:
	for node in [parts[number].node, parts[number].guard]:
		if node == null: continue
		_steps = _steps.filter(func(step): return step[0] != node)
		node.queue_free()
	parts.erase(number)

func _work(began: int) -> void:
	if parts.size() > 1:
		var far := {self: 0.0}
		for number in parts:
			for node in [parts[number].node, parts[number].guard]:
				if node != null: far[node] = parts[number].far
		var next := 0
		for i in _steps.size():
			if far.get(_steps[i][0], INF) < far.get(_steps[next][0], INF): next = i
		if next > 0: _steps = _steps.slice(next) + _steps.slice(0, next)
	var room := LOADING_USEC if wv != null and wv.get("loading") else STEP_USEC
	while not _steps.is_empty():
		var step: Array = _steps.pop_front()
		var step_began := Time.get_ticks_usec()
		if is_instance_valid(step[0]): (step[1] as Callable).call()
		if _stats and (_every or Time.get_ticks_usec() - step_began > SLOW_USEC): _slow("step of %s, line %s" % [step[0].name if is_instance_valid(step[0]) else "a part gone", str(step[1])], Time.get_ticks_usec() - step_began)
		if Time.get_ticks_usec() - began > room: return

## What is to be drawn once is held, very small, before the player's camera: it draws a few frames
## behind the loading screen (game/loading_curtain.gd, `revealing`) before the screen lifts.
func _keep_warm() -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null: return
	_warm.global_transform = camera.global_transform * Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * .0006), Vector3(0, 0, -maxf(.6, camera.near * 3.0)))
	var up: bool = wv != null and wv.get("loading") == true
	if up and not wv._curtain.revealing: return
	_warm_frames += 1
	if _warm_frames > WARM_FRAMES: _warm.queue_free(); _warm = null

## Without the people beside the line (TRAIN_GAME_NO_LINE_LIFE=1) their clock is not kept: keep it.
func _own_clock() -> void:
	if not ProjectSettings.has_setting("shader_globals/line_life_clock"):
		RenderingServer.global_shader_parameter_add(&"line_life_clock", RenderingServer.GLOBAL_VAR_TYPE_FLOAT, 0.0)
	get_tree().process_frame.connect(func():
		if kit != null: RenderingServer.global_shader_parameter_set(&"line_life_clock", kit.clock()))

func _slow(what: String, took: int) -> void: print("CHAOSSTATS slow %.2f ms: %s, frame %d" % [took * .001, what, Engine.get_process_frames()])

func _count(took: int) -> void:
	_cost[0] += took; _cost[1] = maxi(_cost[1], took); _cost[2] += 1
	if _cost[2] < 300: return
	print("CHAOSSTATS script: average %.3f ms a frame, worst %.3f ms, %d parts" % [_cost[0] / 1000.0 / _cost[2], _cost[1] / 1000.0, parts.size()])
	_cost = [0, 0, 0]
