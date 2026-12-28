extends Node
## The simulated rain water on the bodies of the trains near the camera (game/train_body_water.gd,
## worked out in the train water lab; docs/wet-weather.md). Owned by game/weather_wet.gd, which
## calls update() each frame. Presentation only: reads the train views, never the railway.
##
## Generic over the fleet: a car is dressed when its model has a measured shape
## (game/train_body_profiles.gd); a model without one keeps the body shader's own water and the
## roof-edge streams of game/weather_drips.gd.
##
## One simulation serves every car of a train whose shape simulates the same (same section,
## straight, gutter, front...; cars differing only in what is drawn, holes, doors, glass, lips,
## share it): it runs in a train_body_water.gd node (the leader) under the nearest such car's
## model, handed on to the nearest car as the train or the camera moves. The leader is never seen
## (its nodes are in no camera's layers): every car within NEAR, the leader's own too, draws the
## leader's MultiMeshes with nodes of its own (a "copy": the leader's node names, transforms and
## `body_place`, under the car's model, mirrored along the car when it stands the other way round
## to the leader's car, so its water runs back with the air). The shaders find the body frame
## from each node, so a copy's material is shared by every car with the same model, door state
## and turn (a "source": a train_body_water.gd set up for that model and never run, its per-frame
## uniforms carried over from the leader's). A car's cab front is drawn only on an outer end; the
## trailing end's spray only on the train's last car.
## At most SIMS simulations at once, nearest first, by the "Other train detail distance" setting,
## which also sets the drops a simulation has (low, high, epic). Nodes are made a few a frame,
## and a leader is let go or moved only once its worker step is done.
## A car carrying the layer has meta `train_body_water` (game/weather_train_water.gd then adds 2
## to its `train_air.w`, and the body shader leaves its own running drops out).
## Under TAA or FSR 2 the drops and the falling water draw a mark (game/weather_rain_taa.gd).
const BodyWater := preload("res://game/train_body_water.gd")
const Profiles := preload("res://game/train_body_profiles.gd")
const Wetness := preload("res://game/train_wetness.gd")
## Metres from the camera to a car's middle within which the car is drawn with the water
## (within train_body_water.gd's own reach, REACH + 14 m). (60 m: the drop shader fades its drops
## out between 28 and 45 m from the eye, so a car whose middle is further than 45 m and half a car
## shows nothing.)
const NEAR := 60.0
## A train's group is kept this much further than it is taken up (no flicker at the edge).
const KEEP := 25.0
## A leader is handed on when another car is this much nearer the camera.
const HANDOVER := 12.0
## Copies or sources made a frame.
const BUILDS_A_FRAME := 1
## Seconds of dry weather before everything is let go (hidden at once).
const DRY_HOLD := 10.0
## Simulations at once, and the drops each has, by the train detail setting (0.5 .. 1.5).
const SIMS := {"low": 1, "high": 2, "epic": 3}
## Sources kept for reuse when their train has gone (each holds a few materials and a small
## unused simulation).
const POOL := 24
## Parts of a shape only drawn, per model (left out of the simulation's key).
const DRAWN_ONLY := ["holes", "doors", "glass", "glass_in", "lips", "rails"]
## The per-model uniforms laid out along the car (vec4: z0, z1, ...), mirrored for a turned copy.
const ALONG_UNIFORMS := ["holes", "glass", "lips", "rails"]

var game                       # the running game (train_views, graphics_options, world, tv)
var wv                         # game/geographic_world.gd (day_night), when there is one
var train_water                # game/weather_train_water.gd: rewrites a car's train_air
var _shape_of := {}            # model key -> the simulation's key ("" without a shape)
var _groups := {}              # "<view id>|<signature>" -> Group
var _retiring: Array = []      # leaders let go: freed once their worker step is done
var _scan := 0.0
var _dry := 0.0
var _hidden := false
var _temporal := false
var _pool := {}                # source key -> [Source, ...] no train uses now
var _pooled_count := 0
var _drawn_keys := {}          # model key -> its drawn shape's key
var _symmetry := {}            # "<model>|<door side>" -> its openings are the same both ways along
## Worst main-thread ms of this since the last reset (weather_wet.gd's A/B prints it) and the
## counts now.
var timing := {update = 0.0, build = 0.0, pick = 0.0, step = 0.0, handover = 0.0}
var sims := 0
var dressed := 0
## Development: TRAIN_GAME_BODY_WATER_LOG=1 prints what is dressed every 5 s.
var _log := OS.get_environment("TRAIN_GAME_BODY_WATER_LOG") == "1"
var _log_at := 0.0
var _log_usec := 0
var _sync_usec := 0
var _log_slow := 0
var _log_frames := 0
var _f := {}                   # this frame's parts (ms), for the development log
## Development: TRAIN_GAME_BODY_WATER_DEBUG=solid draws the drops in red (the lab's --debug=solid);
## =spouts draws the ICF corner spouts eight times wider and lit, to see where they are.
var _debug := OS.get_environment("TRAIN_GAME_BODY_WATER_DEBUG") == "solid"
var _warm: Node3D
var _warm_frames := 0
## Development: TRAIN_GAME_BODY_WATER_EYE=car,side,off,up,along,look puts a camera of its own
## beside car `car` of your train (side +1/-1 of its model, `off` m out from the side, `up` m over
## the rail, `along` m from its middle, looking at the side `look` m along), for close pictures;
## a seventh field `notaa` turns temporal anti-aliasing off.
var _eye := OS.get_environment("TRAIN_GAME_BODY_WATER_EYE")
var _eye_camera: Camera3D
var _eye_walk := 0.0
## Development: TRAIN_GAME_BODY_WATER_OFF=all | a comma list of falls, spray, fronts, drops,
## marks: that part not drawn (to find what draws something on a picture); also beams (the
## headlight cones in the rain), drips (game/weather_drips.gd), volfog (the volumetric fog).
static var off: PackedStringArray = OS.get_environment("TRAIN_GAME_BODY_WATER_OFF").split(",", false)
## The sky's light on the water by day: the game's distance haze under the rain deck (its
## overcast grey by day, darker at dusk), scaled to the lab's daylight value.
var _sky := Color(0.72, 0.75, 0.8)

## The materials for the cars of one model, door state and turn: a train_body_water.gd set up for
## the model (never in the tree, never run) whose materials the copies draw with.
class Source:
	var water: Node3D
	var materials := {}        # node name -> ShaderMaterial
	## [the leader's material, this one, names of the uniforms carried over, its TAA mark or
	## null, the values last set]
	var pairs := []
	## The materials still to be looked through ([key, own, the leader's]) while it is being made, one a frame.
	var todo := []
	var making := false        # the water itself is still being set up, a step a frame
	var leader: Node3D
	var door_side := 0
	var turned := false
	var z_middle := 0.0
	var marked := false
	func pending() -> bool: return making or not todo.is_empty()

## A car's nodes drawing the leader's MultiMeshes.
class Copy:
	var holder: Node3D         # under the car's model; mirrored along the car when turned
	var nodes := {}            # node name -> [own node, the leader's node]
	var source_key := ""
	var turned := false
	var placed := false
	var keep_p := 1.0          # the share of the drops its two sides were last given
	var keep_n := 1.0
	var shown_as := -1         # what _show last applied (skipped while nothing changed)

class Group:
	var view
	var signature := ""
	var key := ""              # the model key the leader was set up with
	var leader: Node3D         # train_body_water.gd
	var making: Node3D         # the leader while it is being set up, a step a frame
	var leader_car := -1
	var copies := {}           # car index -> Copy (every car drawn, the leader's own as well)
	var sources := {}          # "<model>|<open door side>|<turned>" -> Source
	var carried := {}          # car index -> true while it has meta train_body_water
	var distance := INF        # the nearest car's, at the last scan
	var seep := 0.0            # the light rain that stands for what the bodies still shed
	var z_middle := 0.0        # the middle of the shape's straight (where a turn mirrors)
	## Looked at 4 times a second, not every frame: the nearest car, the last car, which cab ends
	## are outer ends, the doors.
	var refresh := 0.0
	var share_due := false
	var writes := []           # [copy, side], see _write_shares()
	var sync_clock := 0.0
	var plan := []             # see _plan()
	var leader_nodes := []     # the leader's MultiMeshInstance3D nodes

## At load: one water set up and drawn (folded away) for a few frames, so its shaders and
## pipelines (and the TAA marks') are made now and not when the first train comes near in the
## rain (the first setup took 30-35 ms on the main thread in the game).
func _ready() -> void:
	name = "WeatherBodyWater"
	_temporal = temporal(get_viewport())
	var keys: Array = Profiles.SHAPES.keys()
	if keys.is_empty(): return
	_warm = BodyWater.new()
	if not _warm.setup(str(keys[0]), 24.0, "low"):
		_warm.free(); _warm = null; return
	for child in _warm.get_children():
		var node := child as MultiMeshInstance3D
		if node == null: continue
		node.custom_aabb = AABB(Vector3(-1e5, -1e4, -1e5), Vector3(2e5, 2e4, 2e5))
		# (The layers start empty: one instance, all zeros, folded away.)
		if node.multimesh.instance_count < 1: node.multimesh.instance_count = 1
		node.multimesh.visible_instance_count = 1
		# (The TAA marks too, whether TAA is on now or not: it can be turned on later.)
		_add_mark(node.material_override as ShaderMaterial)
	add_child(_warm)
	_warm_frames = 5

func _process(_delta: float) -> void:
	if _warm_frames > 0:
		_warm_frames -= 1
		if _warm_frames == 0 and is_instance_valid(_warm):
			_warm.queue_free(); _warm = null
	else:
		set_process(false)

func _exit_tree() -> void:
	for key in _groups: _retire(_groups[key])
	_groups.clear()
	for key in _pool:
		for source: Source in _pool[key]:
			if is_instance_valid(source.water): source.water.free()
	_pool.clear(); _pooled_count = 0

static func _debug_spouts(path: String, m: ShaderMaterial) -> void:
	if m == null or OS.get_environment("TRAIN_GAME_BODY_WATER_DEBUG") != "spouts" or not path.get_file().begins_with("Spouts"): return
	m.set_shader_parameter("stream_width", 8.0)
	m.set_shader_parameter("stream_light", 1.0)

## True when a model has a measured shape: its cars get the simulated water.
static func has_shape(model_key: String) -> bool:
	return not Profiles.of(model_key).is_empty()

## The leader for a car: a train_body_water.gd node set up for the model and put under it, or
## null when the model has no measured shape.
static func dress(model: Node3D, model_key: String, level: String = "high") -> Node3D:
	var water := begin_leader(model_key, level)
	if water == null: return null
	while not water.setup_step(): pass
	model.add_child(water)
	return water

## The same in steps: this, then its setup_step() until it is true, then add_child().
static func begin_leader(model_key: String, level: String) -> Node3D:
	# (Development: TRAIN_GAME_BODY_WATER_SCRIPT=res://... a script extending train_body_water.gd,
	# e.g. one that times its parts.)
	var script_path := OS.get_environment("TRAIN_GAME_BODY_WATER_SCRIPT")
	var water: Node3D = (load(script_path) as GDScript).new() if script_path != "" else BodyWater.new()
	if not water.begin_setup(model_key, level):
		water.free()
		return null
	return water

## The materials for one model, door state (the open side, 0 shut) and turn, the per-frame
## uniforms to carry over from the leader's (those the setup left unset: the time since the step,
## night, fade, air, sky...; the ones it set are the model's own: holes, glass, lips, stream
## width) and, under TAA, each material's mark.
static func source_of(leader: Node3D, model_key: String, door_side: int, turned: bool, z_middle: float, marked: bool) -> Source:
	var source := begin_source(leader, model_key, door_side, turned, z_middle, marked)
	while source != null and source.pending(): continue_source(source)
	return source

## The same in small steps (the whole took 4-14 ms in one frame at a busy station): the nodes and materials first,
## then continue_source() for one material at a time until `todo` is empty.
static func begin_source(leader: Node3D, model_key: String, door_side: int, turned: bool, z_middle: float, marked: bool) -> Source:
	var water: Node3D = BodyWater.new()
	if not water.begin_setup(model_key, "low"):
		water.free()
		return null
	var source := Source.new()
	source.water = water
	source.making = true
	source.leader = leader; source.door_side = door_side
	source.turned = turned; source.z_middle = z_middle; source.marked = marked
	return source

static func _collect_source(source: Source) -> void:
	var water := source.water
	if source.door_side != 0: water.set_doors_open(float(source.door_side), true)
	var theirs := {}
	for entry: Array in layer_nodes(source.leader): theirs[entry[0]] = entry[1]
	var paired := {}
	for entry: Array in layer_nodes(water):
		var node: MultiMeshInstance3D = entry[1]
		var own := node.material_override as ShaderMaterial
		if own == null: continue
		source.materials[entry[0]] = own
		_debug_spouts(str(entry[0]), own)
		var from: MultiMeshInstance3D = theirs.get(entry[0])
		if from == null or paired.has(own): continue
		paired[own] = true
		source.todo.append([entry[0], own, from.material_override])

static func continue_source(source: Source) -> void:
	if source.making:
		if source.water.setup_step():
			source.making = false
			_collect_source(source)
		return
	var entry: Array = source.todo.pop_front()
	var own: ShaderMaterial = entry[1]
	if source.turned: _mirror_along(own, source.z_middle)
	var names := []
	for n: String in _uniforms_of(own.shader, true):
		if own.get_shader_parameter(n) == null: names.append(n)
	source.pairs.append([entry[2], own, names, _add_mark(own) if source.marked else null, {}, entry[0]])

## The names of a shader's uniforms, all of them and those that are values (no textures). Looked up once a shader:
## the engine asks the render thread for them and waits until it answers.
static var _names := {}
static func _uniforms_of(shader: Shader, values_only: bool = false) -> Array:
	if not _names.has(shader):
		var names := []
		var values := []
		for u: Dictionary in shader.get_shader_uniform_list():
			names.append(str(u.name))
			if int(u.type) != TYPE_OBJECT: values.append(str(u.name))
		_names[shader] = [names, values]
	return _names[shader][1 if values_only else 0]

## The water's drawing nodes under a train_body_water.gd node, its parts' too (a locomotive's
## cab fronts and hoods are child nodes with their own strips, some turned): [[path from it,
## node, transform relative to it], ...].
static func layer_nodes(root: Node) -> Array:
	var out := []
	_collect_layer(root, root, Transform3D.IDENTITY, out)
	return out

static func _collect_layer(root: Node, at: Node, place: Transform3D, out: Array) -> void:
	for child in at.get_children():
		if child is MultiMeshInstance3D:
			out.append([str(root.get_path_to(child)), child, place * (child as Node3D).transform])
		elif child is Node3D:
			_collect_layer(root, child, place * (child as Node3D).transform, out)

## A turned car's copy is mirrored along the car about its middle: the model's own holes, glass
## and lips are mirrored with it, so they land where they are on the car.
static func _mirror_along(material: ShaderMaterial, z_middle: float) -> void:
	for n: String in ALONG_UNIFORMS:
		var value = material.get_shader_parameter(n)
		if not (value is PackedVector4Array): continue
		var boxes: PackedVector4Array = value
		for i in boxes.size():
			var b := boxes[i]
			if b == Vector4.ZERO: continue
			boxes[i] = Vector4(2.0 * z_middle - b.y, 2.0 * z_middle - b.x, b.z, b.w)
		material.set_shader_parameter(n, boxes)

## A car's copy: the leader's nodes again under the car's model (a cab front's not mirrored: it
## stays at the model's cab end), drawing with the source's materials.
static func copy_of(leader: Node3D, model: Node3D, source: Source) -> Copy:
	var copy := Copy.new()
	copy.holder = Node3D.new()
	copy.holder.name = "BodyWaterCopy"
	model.add_child(copy.holder)
	for entry: Array in layer_nodes(leader):
		var from: MultiMeshInstance3D = entry[1]
		var node := MultiMeshInstance3D.new()
		node.name = str(entry[0]).replace("/", "_")
		node.multimesh = from.multimesh
		node.transform = entry[2]
		node.custom_aabb = from.custom_aabb
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		# (From the node's meta: get_instance_shader_parameter() waits for the render thread. Twenty-two of them made
		# a copy take 4 ms in play until 28 December 2026.)
		if from.has_meta("body_place"): node.set_instance_shader_parameter("body_place", from.get_meta("body_place"))
		node.visible = false
		if str(entry[0]).begins_with("Front"):
			node.name = "%s_%s" % [copy.holder.name, node.name]
			model.add_child(node)
		else:
			copy.holder.add_child(node)
		copy.nodes[entry[0]] = [node, from, float(from.get_meta("side", 0.0))]
	_use_source(copy, source, "")
	return copy

static func _use_source(copy: Copy, source: Source, key: String) -> void:
	copy.source_key = key
	for name in copy.nodes:
		var node: MultiMeshInstance3D = copy.nodes[name][0]
		node.material_override = source.materials.get(name) if source != null else null

## The TAA mark of one of the water's materials (a next pass): see mark_shader().
static func _add_mark(material: ShaderMaterial) -> ShaderMaterial:
	if material == null or material.next_pass != null: return material.next_pass if material != null else null
	var shader := mark_shader(material.shader)
	if shader == null: return null
	var mark := ShaderMaterial.new()
	mark.shader = shader
	mark.render_priority = material.render_priority
	for n: String in _uniforms_of(material.shader):
		var value = material.get_shader_parameter(n)
		if value != null: mark.set_shader_parameter(n, value)
	material.next_pass = mark
	return mark

## The water's mark for temporal anti-aliasing (game/weather_rain_taa.gd), as the rain's streaks
## and the windscreen's drops have: the drop or fall shader itself, made unshaded, black and
## subtractive with an alpha of 1.5 (as the rain streaks), so it drives the colour buffer's alpha below zero where the water is drawn
## and TAA takes this frame's colour there (TAA blended the small drops and the falling water
## away). Made from the shader's own code, so it follows every change to it.
static var _marks := {}
static func mark_shader(source: Shader) -> Shader:
	if source == null or off.has("marks"): return null
	if _marks.has(source): return _marks[source]
	var lines := source.code.split("\n")
	for i in lines.size():
		if lines[i].begins_with("render_mode"):
			var modes := []
			for m in lines[i].trim_prefix("render_mode").trim_suffix(";").split(","):
				var mode := m.strip_edges()
				if mode != "" and not mode.begins_with("blend_") and not mode.begins_with("depth_draw") and mode != "unshaded": modes.append(mode)
			lines[i] = "render_mode unshaded, blend_sub, depth_draw_never, " + ", ".join(modes) + ";"
			break
	var code := "\n".join(lines)
	var start := code.find("void fragment()")
	var end := code.find("\n}", start)
	if start < 0 or end < 0: return null
	code = code.substr(0, end) + "\n\tALBEDO = vec3(0.0);\n\tEMISSION = vec3(0.0);\n\tALPHA = ALPHA > 0.03 ? 1.5 : 0.0;" + code.substr(end)
	var shader := Shader.new()
	shader.code = code
	_marks[source] = shader
	return shader

## True when the picture is made with temporal anti-aliasing (TAA or FSR 2).
static func temporal(viewport: Viewport) -> bool:
	return viewport != null and (viewport.use_taa or viewport.scaling_3d_mode == Viewport.SCALING_3D_MODE_FSR2)

## A source from the pool for this key, its uniforms now carried over from `leader`; null when
## there is none.
func _pooled(key: String, leader: Node3D) -> Source:
	var list: Array = _pool.get(key, [])
	if list.is_empty(): return null
	var source: Source = list.pop_back()
	_pooled_count -= 1
	for pair: Array in source.pairs:
		var node := leader.get_node_or_null(NodePath(str(pair[5]))) as MultiMeshInstance3D
		if node != null: pair[0] = node.material_override
		pair[4] = {}
	return source

## The model's drawn shape (all of it: two models with the same profile share materials).
func _drawn_key(model_key: String) -> String:
	if not _drawn_keys.has(model_key): _drawn_keys[model_key] = str(Profiles.of(model_key).hash())
	return _drawn_keys[model_key]

## Are the model's openings (holes, glass, lips, rails, and the doorways when a side's doors are
## open) laid out the same both ways along the car, about the middle of its straight?
func _symmetric(model_key: String, door_side: int) -> bool:
	var key := "%s|%d" % [model_key, door_side]
	if _symmetry.has(key): return _symmetry[key]
	var shape := Profiles.of(model_key)
	var middle := (float(shape.get("z0", 0.0)) + float(shape.get("z1", 0.0))) * 0.5
	var same := true
	var lists := ["holes", "glass", "lips", "rails"]
	if door_side != 0: lists.append("doors")
	for n: String in lists:
		var boxes: Array = shape.get(n, [])
		var here := {}
		for b: Array in boxes: here["%.2f %.2f %s" % [float(b[0]), float(b[1]), str(b.slice(2))]] = true
		for b: Array in boxes:
			if not here.has("%.2f %.2f %s" % [2.0 * middle - float(b[1]), 2.0 * middle - float(b[0]), str(b.slice(2))]): same = false
	_symmetry[key] = same
	return same

func _signature(model_key: String) -> String:
	if not _shape_of.has(model_key):
		var shape := Profiles.of(model_key)
		if shape.is_empty(): _shape_of[model_key] = ""
		else:
			for k in DRAWN_ONLY:
				# (An ICF sleeper's window hoods throw water off its open windows in the spouts'
				# simulation: there the holes are simulated too.)
				if k == "holes" and shape.get("hoods", false): continue
				shape.erase(k)
			var front: Dictionary = Profiles.front_of(model_key)
			_shape_of[model_key] = str(shape.hash()) + "|" + str(front.hash()) + "|" + str(shape.get("section")) + str(shape.get("z0")) + str(shape.get("z1"))
	return _shape_of[model_key]

func _level() -> String:
	var options = game.get("graphics_options") if game != null else null
	var detail: float = float(options.values.get("train_detail", 1.0)) if options != null else 1.0
	return "low" if detail <= 0.6 else ("epic" if detail >= 1.4 else "high")

var _taken := false          # one of the longer pieces of work was done in this frame

## `rain` and `wet` 0..1 (game/weather_wet.gd's state).
func update(delta: float, rain: float, wet: float) -> void:
	var began := Time.get_ticks_usec()
	_f = {}
	_taken = false
	if _eye != "": _place_eye()
	if not off.is_empty(): _others_off()
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	_free_retired()
	if game == null or camera == null or off.has("all"):
		_set_hidden(true)
		return
	# (A train still wet from a shower it has left behind keeps its water.)
	var still: bool = train_water != null and train_water.get("_any_wet") == true and not _measuring()
	if wet <= 0.0 and rain <= 0.02 and not still:
		_dry += delta
		_set_hidden(true)
		if _dry > DRY_HOLD and not _groups.is_empty():
			for key in _groups.keys(): _retire(_groups[key])
			_groups.clear()
		return
	_dry = 0.0
	_set_hidden(false)
	var eye := camera.global_position
	_scan -= delta
	if _scan <= 0.0:
		_scan = 0.25
		var tp := Time.get_ticks_usec()
		_pick(eye)
		_taken = true
		timing.pick = maxf(timing.pick, (Time.get_ticks_usec() - tp) * .001); _f[&"pick"] = float(_f.get(&"pick", 0.0)) + (Time.get_ticks_usec() - tp) * .001
	var night := 0.0
	if wv != null and wv.get("day_night") != null:
		if wv.day_night.state.has("night"): night = float(wv.day_night.state.night)
		var env = wv.day_night.get("environment")
		if env is Environment:
			var haze: Color = (env as Environment).fog_light_color * 1.16
			_sky = Color(minf(haze.r, 1.0), minf(haze.g, 1.0), minf(haze.b, 1.0))
	var builds := 0 if _taken else BUILDS_A_FRAME
	sims = 0; dressed = 0
	for key in _groups:
		var g: Group = _groups[key]
		if g.leader == null:
			# Made one a frame (setting up is the costly part: a MultiMesh of 1000-3000 drops).
			if builds == BUILDS_A_FRAME: builds = _start(g); _taken = true
			continue
		var tr := Time.get_ticks_usec()
		builds = _run(g, delta, eye, rain, wet, night, builds)
		_f[&"run"] = float(_f.get(&"run", 0.0)) + (Time.get_ticks_usec() - tr) * .001
		sims += 1
	timing.update = maxf(timing.update, (Time.get_ticks_usec() - began) * .001); _f[&"update"] = float(_f.get(&"update", 0.0)) + (Time.get_ticks_usec() - began) * .001
	if _log: _log_frame(began, delta)

func _log_frame(began: int, delta: float) -> void:
	_log_usec += Time.get_ticks_usec() - began
	if Time.get_ticks_usec() - began > 2000:
		_log_slow += 1
		print("BODYWATER SLOW frame %d: %.2f ms, parts %s" % [Engine.get_process_frames(), (Time.get_ticks_usec() - began) * .001, str(_f)])
	_log_frames += 1
	_log_at += delta
	if _log_at <= 5.0: return
	_log_at = 0.0
	var parts := []
	for key in _groups:
		var g: Group = _groups[key]
		parts.append("%s leader car %d copies %s sources %d %s" % [g.key, g.leader_car, str(g.copies.keys()), g.sources.size(), g.leader.report() if is_instance_valid(g.leader) else "-"])
	print("BODYWATER %s; mean update %.3f ms (sources' sync %.3f) over the last %d frames, %d over 2 ms; worst update %.3f ms build %.3f pick %.3f step %.3f handover %.3f ms; %s" % [report(), _log_usec * .001 / maxf(_log_frames, 1), _sync_usec * .001 / maxf(_log_frames, 1), _log_frames, _log_slow, timing.update, timing.build, timing.pick, timing.step, timing.handover, "; ".join(parts)])
	_log_usec = 0; _log_frames = 0; _sync_usec = 0; _log_slow = 0
	print(dump())

## Development (in the TRAIN_GAME_BODY_WATER_LOG lines): the light the water is seen in (the
## environment, camera attributes, sun and moon) and the leaders' and sources' uniforms, for
## matching the lab's bench to the game.
func dump() -> String:
	var out := []
	var viewport := get_viewport()
	var camera := viewport.get_camera_3d()
	var env: Environment = camera.environment if camera != null and camera.environment != null else (viewport.world_3d.environment if viewport.world_3d != null else null)
	if env == null and viewport.world_3d != null: env = viewport.world_3d.fallback_environment
	if env != null:
		out.append("env: background %d energy %.3f; ambient source %d colour %s energy %.3f sky_contribution %.2f; reflected source %d; tonemap %d exposure %.3f white %.2f; fog %s density %.5f light %s energy %.2f sky_affect %.2f aerial %.2f sun_scatter %.2f; vol fog %s density %.5f albedo %s; glow %s; ssr %s ssao %s ssil %s sdfgi %s; adjustment %s b %.2f c %.2f s %.2f" % [
			env.background_mode, env.background_energy_multiplier, env.ambient_light_source, env.ambient_light_color, env.ambient_light_energy, env.ambient_light_sky_contribution,
			env.reflected_light_source, env.tonemap_mode, env.tonemap_exposure, env.tonemap_white, env.fog_enabled, env.fog_density, env.fog_light_color, env.fog_light_energy,
			env.fog_sky_affect, env.fog_aerial_perspective, env.fog_sun_scatter, env.volumetric_fog_enabled, env.volumetric_fog_density, env.volumetric_fog_albedo, env.glow_enabled,
			env.ssr_enabled, env.ssao_enabled, env.ssil_enabled, env.sdfgi_enabled, env.adjustment_enabled, env.adjustment_brightness, env.adjustment_contrast, env.adjustment_saturation])
		if env.sky != null and env.sky.sky_material is ShaderMaterial:
			var sky: ShaderMaterial = env.sky.sky_material
			var parts := []
			for u: Dictionary in sky.shader.get_shader_uniform_list():
				var v = sky.get_shader_parameter(str(u.name))
				if v != null and not (v is Object): parts.append("%s=%s" % [u.name, str(v)])
			out.append("sky shader: " + ", ".join(parts))
	var attrs = camera.attributes if camera != null and camera.attributes != null else (viewport.world_3d.camera_attributes if viewport.world_3d != null else null)
	if attrs is CameraAttributes:
		out.append("camera attributes: %s exposure_multiplier %.3f sensitivity %.1f auto %s" % [attrs.get_class(), attrs.exposure_multiplier, attrs.exposure_sensitivity, attrs.auto_exposure_enabled])
	for light in get_tree().root.find_children("*", "DirectionalLight3D", true, false):
		var l := light as DirectionalLight3D
		if l.visible: out.append("directional %s: energy %.3f colour %s angle %.1f indirect %.2f shadow %s" % [l.name, l.light_energy, l.light_color, rad_to_deg(-l.global_basis.z.angle_to(Vector3.DOWN)), l.light_indirect_energy, l.shadow_enabled])
	out.append("taa %s fsr2 %s msaa %d fxaa %d scale %.2f" % [viewport.use_taa, viewport.scaling_3d_mode == Viewport.SCALING_3D_MODE_FSR2, viewport.msaa_3d, viewport.screen_space_aa, viewport.scaling_3d_scale])
	for key in _groups:
		var g: Group = _groups[key]
		if not is_instance_valid(g.leader): continue
		for child in g.leader.get_children():
			if child is MultiMeshInstance3D and str(child.name) in ["DropsR0", "FallsR0"]:
				out.append("%s %s: %s" % [g.key, child.name, _uniforms((child as MultiMeshInstance3D).material_override as ShaderMaterial)])
		for skey in g.sources:
			var source: Source = g.sources[skey]
			if source != null and source.materials.has("DropsR0"):
				out.append("source %s DropsR0: %s" % [skey, _uniforms(source.materials.DropsR0)])
				break
	return "BODYWATER DUMP" + "".join(out.map(func(line): return "\n  " + str(line)))

static func _uniforms(m: ShaderMaterial) -> String:
	if m == null: return "-"
	var parts := []
	for u: Dictionary in m.shader.get_shader_uniform_list():
		var v = m.get_shader_parameter(str(u.name))
		if v == null or v is Object or v is PackedVector4Array or v is PackedFloat32Array: continue
		parts.append("%s=%s" % [u.name, str(v)])
	return ", ".join(parts)

## The groups to dress: each train's cars with one simulation's shape, nearest first, SIMS of them.
func _pick(eye: Vector3) -> void:
	_temporal = temporal(get_viewport())
	var views = game.get("train_views")
	var found := {}
	if views is Dictionary:
		for id in views:
			var view = views[id]
			if view == null or not ("cars" in view) or view.get("models") == null or view.get("formation") == null: continue
			var cars: Array = view.cars
			var formation: Array = view.formation
			if cars.is_empty(): continue
			# The whole train beyond reach: one look at its middle car.
			var middle = cars[cars.size() / 2]
			if not is_instance_valid(middle) or eye.distance_to((middle as Node3D).global_position) > NEAR + KEEP + cars.size() * 13.5: continue
			for i in cars.size():
				var car = cars[i]
				if i >= formation.size() or i >= view.models.size() or not is_instance_valid(car) or not (car as Node3D).is_visible_in_tree(): continue
				var signature := _signature(str(formation[i].model))
				if signature == "": continue
				var d := eye.distance_to((car as Node3D).global_position)
				var key := "%d|%s" % [view.get_instance_id(), signature]
				var limit := NEAR + (KEEP if _groups.has(key) else 0.0)
				if d > limit: continue
				if not found.has(key) or d < float(found[key][1]): found[key] = [view, d, signature, str(formation[i].model)]
	var order := found.keys()
	order.sort_custom(func(a, b): return float(found[a][1]) < float(found[b][1]))
	var allowed: int = SIMS[_level()]
	for key in _groups.keys():
		if order.find(key) < 0 or order.find(key) >= allowed:
			_retire(_groups[key])
			_groups.erase(key)
	for k in mini(order.size(), allowed):
		var key: String = order[k]
		if _groups.has(key):
			(_groups[key] as Group).distance = float(found[key][1])
			continue
		var g := Group.new()
		g.view = found[key][0]; g.distance = float(found[key][1]); g.signature = found[key][2]; g.key = found[key][3]
		var shape := Profiles.of(g.key)
		g.z_middle = (float(shape.z0) + float(shape.z1)) * 0.5
		_groups[key] = g

## Sets up a group's leader under its nearest car. Returns the builds still allowed this frame.
func _start(g: Group) -> int:
	if not is_instance_valid(g.view): return BUILDS_A_FRAME
	var near := _nearest(g, get_viewport().get_camera_3d().global_position)
	if near < 0: return BUILDS_A_FRAME
	var t0 := Time.get_ticks_usec()
	if g.making == null: g.making = begin_leader(g.key, _level())
	elif g.making.setup_step():
		g.leader = g.making
		g.making = null
		g.view.models[near].add_child(g.leader)
	if g.leader != null:
		# The leader only simulates: what is seen are the cars' copies (the leader's own car too),
		# each with its own model's materials. Its nodes are in no camera's layers.
		for child in g.leader.find_children("*", "VisualInstance3D", true, false):
			(child as VisualInstance3D).layers = 0
			if _debug and child is MultiMeshInstance3D: ((child as MultiMeshInstance3D).material_override as ShaderMaterial).set_shader_parameter("debug_solid", 1)
			if child is MultiMeshInstance3D: _debug_spouts(str(g.leader.get_path_to(child)), (child as MultiMeshInstance3D).material_override as ShaderMaterial)
	g.leader_car = near
	timing.build = maxf(timing.build, (Time.get_ticks_usec() - t0) * .001); _f[&"build"] = float(_f.get(&"build", 0.0)) + (Time.get_ticks_usec() - t0) * .001
	return 0

## The group's car nearest the eye (its index in the train), -1 for none.
func _nearest(g: Group, eye: Vector3) -> int:
	var best := -1
	var best_d := INF
	var cars: Array = g.view.cars
	for i in cars.size():
		if i >= g.view.formation.size() or _signature(str(g.view.formation[i].model)) != g.signature or not is_instance_valid(cars[i]): continue
		var d := eye.distance_to((cars[i] as Node3D).global_position)
		if d < best_d: best_d = d; best = i
	return best

func _run(g: Group, delta: float, eye: Vector3, rain: float, wet: float, night: float, builds: int) -> int:
	if not is_instance_valid(g.view) or not is_instance_valid(g.leader): return builds
	var cars: Array = g.view.cars
	var models: Array = g.view.models
	# The simulation, with the air past the leader's car (game/weather_train_water.gd's).
	var leader_car: Node3D = cars[g.leader_car]
	var lead = g.leader
	# What the bodies still shed after the rain (game/train_wetness.gd): fed as a light rain
	# that dwindles over minutes, so the gutters and ledges drip on.
	lead.rain = maxf(rain, g.seep)
	lead.wetness = maxf(wet, minf(g.seep * 5.0, 1.0))
	var tip = train_water.tip_of(g.view) if train_water != null and train_water.has_method("tip_of") else null
	if tip != null:
		var ahead: bool = train_water.faces_ahead(g.view, g.leader_car)
		lead.pour_plus = tip.pour_front if ahead else tip.pour_rear
		lead.pour_minus = tip.pour_rear if ahead else tip.pour_front
		lead.roof_surge = tip.shoulder
	lead.air = leader_car.get_meta("train_air", Vector3.ZERO)
	lead.night = night
	lead.sky_light = _sky
	var ts := Time.get_ticks_usec()
	lead.update(delta)
	timing.step = maxf(timing.step, (Time.get_ticks_usec() - ts) * .001); _f[&"step"] = float(_f.get(&"step", 0.0)) + (Time.get_ticks_usec() - ts) * .001
	g.refresh -= delta
	# (The look for trains, each group's plan, its shares and the full carrying over of values: one of them a frame.)
	if g.refresh <= 0.0 and not _taken:
		_taken = true
		g.refresh = 0.25
		var tl := Time.get_ticks_usec()
		_plan(g, eye)
		_note(&"plan", tl)
		g.share_due = true
		leader_car = cars[g.leader_car]
	elif g.share_due and g.writes.is_empty() and not _taken:
		# (What it finds to write is written a car's side a frame, below.)
		_taken = true
		g.share_due = false
		var tl := Time.get_ticks_usec()
		_share(g, rain)
		_note(&"share", tl)
	if not g.writes.is_empty(): _write_shares(g)
	if _taken: builds = 0
	# The sources' per-frame uniforms, once for all the cars that draw with them.
	var tq := Time.get_ticks_usec()
	var values := {}
	# (Every frame only the time since the step, which moves the drops on between steps; the rest,
	# which changes slowly or with the steps, ten times a second.)
	g.sync_clock -= delta
	var full := g.sync_clock <= 0.0 and (not _taken or delta > .025)
	if full:
		_taken = true
		g.sync_clock = 0.1
	for key in g.sources: _sync_source(g.sources[key], values, not full)
	_sync_usec += Time.get_ticks_usec() - tq
	_f[&"sync"] = float(_f.get(&"sync", 0.0)) + (Time.get_ticks_usec() - tq) * .001
	# What the leader shows (its nodes' visibility), for the copies.
	var state := 0
	var bit := 1
	for node: Node3D in g.leader_nodes:
		if node.visible: state |= bit
		bit <<= 1
	var drawn: bool = not g.leader_nodes.is_empty() and (g.leader_nodes[0] as Node3D).visible and (g.leader_nodes[0] as MultiMeshInstance3D).multimesh.visible_instance_count > 0
	for entry: Array in g.plan:
		var i: int = entry[0]
		var car = cars[i]
		if not is_instance_valid(car): continue
		var turned: bool = entry[2]
		var source_key: String = entry[3]
		if not g.sources.has(source_key):
			if builds <= 0: continue
			var t0 := Time.get_ticks_usec()
			g.sources[source_key] = _pooled(source_key, lead)
			if g.sources[source_key] == null: g.sources[source_key] = begin_source(lead, entry[6], entry[7], entry[8], g.z_middle, _temporal)
			builds -= 1
			timing.build = maxf(timing.build, (Time.get_ticks_usec() - t0) * .001); _f[&"build"] = float(_f.get(&"build", 0.0)) + (Time.get_ticks_usec() - t0) * .001
			if g.sources[source_key] == null: continue
			if not (g.sources[source_key] as Source).pending(): _sync_source(g.sources[source_key], {})
		var source: Source = g.sources[source_key]
		if source == null: continue
		if source.pending():
			# (Being made: one material a frame, then its values; its cars show it from the next frame on.)
			if builds > 0:
				builds -= 1
				var t2 := Time.get_ticks_usec()
				continue_source(source)
				if not source.pending(): _sync_source(source, {})
				timing.build = maxf(timing.build, (Time.get_ticks_usec() - t2) * .001)
				_note(&"build", t2)
			continue
		if not g.copies.has(i):
			if builds <= 0: continue
			var t1 := Time.get_ticks_usec()
			g.copies[i] = copy_of(lead, models[i], source)
			(g.copies[i] as Copy).source_key = source_key
			builds -= 1
			timing.build = maxf(timing.build, (Time.get_ticks_usec() - t1) * .001); _f[&"build"] = float(_f.get(&"build", 0.0)) + (Time.get_ticks_usec() - t1) * .001
		var copy: Copy = g.copies[i]
		if copy.source_key != source_key: _use_source(copy, source, source_key)
		var as_shown: int = state * 8 + int(turned) * 4 + int(entry[5]) * 2 + int(entry[4])
		if copy.shown_as != as_shown:
			copy.shown_as = as_shown
			var tw := Time.get_ticks_usec()
			_show(copy, turned, g.z_middle, entry[5], entry[4])
			_note(&"show", tw)
		if drawn != g.carried.has(i):
			var tc := Time.get_ticks_usec()
			_carry(g, i, car, drawn)
			_note(&"carry", tc)
		if drawn: dressed += 1
	if builds <= 0: _taken = true
	return builds

## One part's time in this frame, for the development log.
func _note(part: StringName, since: int) -> void:
	_f[part] = float(_f.get(part, 0.0)) + (Time.get_ticks_usec() - since) * .001

func _measuring() -> bool:
	var owner = get_parent()
	return owner != null and owner.get("_ab_off") == true

## Four times a second: how much of the shared water each side of each car has, by its own
## history: little on a side in the lee or under a platform roof, more as the rain goes on; and
## what the train still sheds after the rain.
func _share(g: Group, rain: float) -> void:
	if train_water == null or not train_water.has_method("water_of"): return
	var most := 0.0
	for i in g.copies:
		var c = train_water.water_of(g.view, i)
		if c == null: continue
		var copy: Copy = g.copies[i]
		most = maxf(most, maxf(c[Wetness.RUN_P], c[Wetness.RUN_N]))
		# (One share a side, worked out once: the nodes of a car's side all get the same. Until 28 December 2026 it
		# was worked out again for every node of every car, some 350 at a busy platform: 6-9 ms, four times a second.)
		var falling := maxf(rain, g.seep)
		var keep_p := side_share(c[Wetness.RUN_P], c[Wetness.FILM_P], falling)
		var keep_n := side_share(c[Wetness.RUN_N], c[Wetness.FILM_N], falling)
		if absf(copy.keep_p - keep_p) > .02: copy.keep_p = keep_p; g.writes.append([copy, 1.0])
		if absf(copy.keep_n - keep_n) > .02: copy.keep_n = keep_n; g.writes.append([copy, -1.0])
	g.seep = seep(most)

## The shares _share() found changed, given to their nodes a car's side a frame. All are through before the next look.
func _write_shares(g: Group) -> void:
	var began := Time.get_ticks_usec()
	var entry: Array = g.writes.pop_back()
	var copy: Copy = entry[0]
	var side: float = entry[1]
	var keep := copy.keep_p if side > 0.0 else copy.keep_n
	for name: String in copy.nodes:
		var pair: Array = copy.nodes[name]
		if float(pair[2]) * side > 0.0 and is_instance_valid(pair[0]): (pair[0] as GeometryInstance3D).set_instance_shader_parameter(&"body_keep", keep)
	_note(&"writes", began)

## The rain that stands for what a body sheds with this much still running down it.
static func seep(run: float) -> float:
	return .34 * smoothstep(.03, Wetness.TAIL_SHARE, run)

## The share of the simulated drops a side shows: all of them once it runs as this rain makes a
## side run in the open.
static func side_share(run: float, film: float, rain: float) -> float:
	var full := maxf(Wetness.run_goal(rain, .42), .02)
	return clampf(maxf(run / full, film * .35 if run > .02 else 0.0), 0.0, 1.0)

## Four times a second: the leader handed on to the nearest car (only between worker steps:
## moving the node waits for one), and each car of the group's shape: [index, drawn (within
## NEAR), turned to the leader's car, its source's key, its cab end an outer end, the last car,
## model, open door side].
func _plan(g: Group, eye: Vector3) -> void:
	var cars: Array = g.view.cars
	var models: Array = g.view.models
	var nearest := _nearest(g, eye)
	var lead_car: Node3D = cars[g.leader_car]
	if nearest >= 0 and nearest != g.leader_car and _idle(g.leader) 			and eye.distance_to((cars[nearest] as Node3D).global_position) + HANDOVER < eye.distance_to(lead_car.global_position):
		var th := Time.get_ticks_usec()
		g.leader.reparent(models[nearest], false)
		timing.handover = maxf(timing.handover, (Time.get_ticks_usec() - th) * .001); _f[&"handover"] = float(_f.get(&"handover", 0.0)) + (Time.get_ticks_usec() - th) * .001
		g.leader.transform = Transform3D.IDENTITY
		g.leader_car = nearest
		lead_car = cars[nearest]
	if g.leader_nodes.is_empty():
		var paths := []
		for entry: Array in layer_nodes(g.leader):
			g.leader_nodes.append(entry[1]); paths.append(entry[0])
		# The cars of the leader's own drawn shape, doors shut, not mirrored, draw with the
		# leader's own materials (nothing to carry over; under TAA only the marks follow them).
		var own := Source.new()
		var marked := {}
		for k in g.leader_nodes.size():
			var node: MultiMeshInstance3D = g.leader_nodes[k]
			var m := node.material_override as ShaderMaterial
			if m == null: continue
			own.materials[paths[k]] = m
			if not _temporal or marked.has(m): continue
			marked[m] = true
			var mark := _add_mark(m)
			if mark == null: continue
			own.pairs.append([m, mark, _uniforms_of(m.shader, true), null, {}, paths[k]])
		g.sources["%s|0|0" % _drawn_key(g.key)] = own
	var forward := lead_car.global_basis.z
	var tail := _tail(g.view)
	var doors := _doors(g.view)
	g.plan = []
	for i in cars.size():
		var car = cars[i]
		if i >= g.view.formation.size() or i >= models.size() or not is_instance_valid(car): continue
		var model_key := str(g.view.formation[i].model)
		if _signature(model_key) != g.signature: continue
		var wanted := i == g.leader_car or eye.distance_to((car as Node3D).global_position) < NEAR
		var turned := (car as Node3D).global_basis.z.dot(forward) < 0.0
		var door_side: int = int(doors[i]) if i < doors.size() else 0
		# (A turned car needs its own materials only when its openings are not the same both ways
		# along it; cars of different models with the same drawn shape share them.)
		var mirrored := turned and not _symmetric(model_key, door_side)
		if not wanted:
			# (Out of reach: let go here, four times a second, not looked at every frame.)
			if g.copies.has(i):
				_drop_copy(g.copies[i])
				g.copies.erase(i)
			_carry(g, i, car, false)
			continue
		g.plan.append([i, wanted, turned, "%s|%d|%d" % [_drawn_key(model_key), door_side, int(mirrored)], _outer_front(g.view, i), i == tail, model_key, door_side, mirrored])

## A source's materials take the leader's per-frame uniforms (only what changed).
## `values`: the leader's values read this frame, by material (each read once for all sources).
static func _sync_source(source: Source, values: Dictionary, step_only: bool = false) -> void:
	if source == null: return
	for pair: Array in source.pairs:
		var lead: ShaderMaterial = pair[0]
		var own: ShaderMaterial = pair[1]
		var mark: ShaderMaterial = pair[3]
		var last: Dictionary = pair[4]
		if not values.has(lead): values[lead] = {}
		var theirs: Dictionary = values[lead]
		if step_only:
			# (Only the time since the step: one read for all the sources, one write each.)
			if not (pair[2] as Array).has("since_step"): continue
			if not theirs.has("since_step"): theirs["since_step"] = lead.get_shader_parameter("since_step")
			var step = theirs["since_step"]
			if last.get("since_step") == step: continue
			last["since_step"] = step
			own.set_shader_parameter("since_step", step)
			if mark != null: mark.set_shader_parameter("since_step", step)
			continue
		for n: String in pair[2]:
			if not theirs.has(n): theirs[n] = lead.get_shader_parameter(n)
			var value = theirs[n]
			if last.has(n) and last[n] == value: continue
			last[n] = value
			own.set_shader_parameter(n, value)
			if mark != null: mark.set_shader_parameter(n, value)

## A copy shows what the leader shows (the trailing end's spray only on the train's last car, a
## cab front only on an outer end), mirrored along the car when it stands the other way round.
static func _show(copy: Copy, turned: bool, z_middle: float, last_car: bool, outer_front: bool) -> void:
	if copy.turned != turned or not copy.placed:
		copy.turned = turned
		copy.placed = true
		copy.holder.transform = Transform3D(Basis.from_scale(Vector3(1.0, 1.0, -1.0)), Vector3(0.0, 0.0, 2.0 * z_middle)) if turned else Transform3D.IDENTITY
	for key: String in copy.nodes:
		var pair: Array = copy.nodes[key]
		var from = pair[1]
		var shown: bool = from != null and is_instance_valid(from) and (from as Node3D).visible
		if key == "Spray": shown = shown and last_car
		elif key.begins_with("Front"): shown = shown and outer_front
		if not off.is_empty():
			var leaf := key.get_file()
			if off.has("falls") and (leaf.begins_with("Falls") or leaf.begins_with("Spouts") or leaf.begins_with("Strip") or leaf == "FrontFalls"): shown = false
			if off.has("spray") and leaf == "Spray": shown = false
			if off.has("fronts") and leaf.begins_with("Front"): shown = false
			if off.has("drops") and (leaf.begins_with("Drops") or leaf == "FrontDrops"): shown = false
		if (pair[0] as Node3D).visible != shown: (pair[0] as Node3D).visible = shown

## The train's last car (the end the air leaves by), -1 when it stands or creeps.
static func _tail(view) -> int:
	var cars: Array = view.cars
	if cars.is_empty() or not is_instance_valid(cars[0]) or not is_instance_valid(cars[-1]): return -1
	var air: Vector3 = (cars[0] as Node).get_meta("train_air", Vector3.ZERO)
	if air.length() < 1.0: return -1
	if cars.size() == 1: return 0
	return cars.size() - 1 if ((cars[-1] as Node3D).global_position - (cars[0] as Node3D).global_position).dot(air) > 0.0 else 0

## Is car i's cab end (the model's -z) an outer end of the train (no car coupled beyond it)?
static func _outer_front(view, i: int) -> bool:
	var cars: Array = view.cars
	var here: Vector3 = (cars[i] as Node3D).global_position
	var ahead: Vector3 = -(view.models[i] as Node3D).global_basis.z
	for j in [i - 1, i + 1]:
		if j < 0 or j >= cars.size() or not is_instance_valid(cars[j]): continue
		if ((cars[j] as Node3D).global_position - here).dot(ahead) > 0.0: return false
	return true

## Each car's side of its model whose doors stand open (+1, -1; 0 shut), from the train's
## passengers (sim/passenger_service.gd, as game/passenger_crowd.gd reads them).
func _doors(view) -> Array:
	var out := []
	var t = view.get("train")
	if t == null or not view.has_method("_direction"): return out
	var p = t.get("passengers")
	if not (p is Dictionary) or (p as Dictionary).is_empty() or t.path.is_empty(): return out
	if float(p.get("door_open", 0.0)) <= 0.2: return out
	for car in view.cars.size():
		out.append(roundi(float(p.get("side", 0)) * float(t.path[0].dir) * float(view._direction(car))))
	return out

static func _drop_copy(copy: Copy) -> void:
	if copy == null: return
	for key in copy.nodes:
		var node = copy.nodes[key][0]
		if is_instance_valid(node) and (node as Node).get_parent() != copy.holder: (node as Node).queue_free()
	if is_instance_valid(copy.holder): copy.holder.queue_free()

## True when the leader shows drops (its first node is shown and has some).
static func _leader_drawn(lead: Node3D) -> bool:
	for child in lead.get_children():
		if child is MultiMeshInstance3D:
			return (child as Node3D).visible and (child as MultiMeshInstance3D).multimesh != null and (child as MultiMeshInstance3D).multimesh.visible_instance_count > 0
	return false

## Marks a car as carrying the layer (or not) and has its train_air written again.
func _carry(g: Group, i: int, car, on: bool) -> void:
	if on == g.carried.has(i): return
	if on: g.carried[i] = true
	else: g.carried.erase(i)
	(car as Node).set_meta("train_body_water", on)
	if train_water != null: train_water.refresh(car)

## True when the leader has no worker step in hand (moving or freeing it then waits for nothing).
static func _idle(lead: Node3D) -> bool:
	var task = lead.get("_task")
	return task == null or int(task) < 0 or preload("res://game/pool_job.gd").is_task_completed(int(task))

func _retire(g: Group) -> void:
	for i in g.carried.keys():
		if is_instance_valid(g.view) and i < g.view.cars.size(): _carry(g, i, g.view.cars[i], false)
	for i in g.copies: _drop_copy(g.copies[i])
	g.copies.clear()
	# (The sources are kept for the next train with those models: making one is the costly part.)
	for key in g.sources:
		var source: Source = g.sources[key]
		if source == null or not is_instance_valid(source.water): continue
		if _pooled_count >= POOL or source.pending(): source.water.free(); continue
		if not _pool.has(key): _pool[key] = []
		(_pool[key] as Array).append(source)
		_pooled_count += 1
	g.sources.clear()
	if g.making != null: g.making.free(); g.making = null
	if is_instance_valid(g.leader):
		g.leader.visible = false
		_retiring.append(g.leader)
	g.leader = null

func _free_retired() -> void:
	for k in range(_retiring.size() - 1, -1, -1):
		var lead = _retiring[k]
		if not is_instance_valid(lead): _retiring.remove_at(k)
		elif _idle(lead):
			(lead as Node).queue_free()
			_retiring.remove_at(k)

## Everything hidden (dry weather, the A/B's "off" rounds) without letting it go.
func _set_hidden(hide: bool) -> void:
	if hide == _hidden: return
	_hidden = hide
	for key in _groups:
		var g: Group = _groups[key]
		if is_instance_valid(g.leader): g.leader.visible = not hide
		for i in g.copies:
			var copy: Copy = g.copies[i]
			if is_instance_valid(copy.holder): copy.holder.visible = not hide
			for name in copy.nodes:
				var node = copy.nodes[name][0]
				if is_instance_valid(node) and (node as Node).get_parent() != copy.holder and hide: (node as Node3D).visible = false
		if hide:
			for i in g.carried.keys():
				if is_instance_valid(g.view) and i < g.view.cars.size(): _carry(g, i, g.view.cars[i], false)

func report() -> String:
	return "%d simulations, %d cars dressed" % [sims, dressed]

func _others_off() -> void:
	var root := get_tree().root
	if off.has("beams"):
		for n in root.find_children("RainBeams", "", true, false): (n as Node3D).visible = false
	if off.has("drips"):
		for n in root.find_children("WeatherDrips", "", true, false): (n as Node3D).visible = false
	if off.has("volfog"):
		var camera := get_viewport().get_camera_3d()
		var env: Environment = camera.environment if camera != null and camera.environment != null else get_viewport().world_3d.environment
		if env != null: env.volumetric_fog_enabled = false

func _place_eye() -> void:
	var view = game.get("tv") if game != null else null
	if view == null or not ("models" in view) or view.models.is_empty(): return
	var p := _eye.split(",")
	# (The car: its index, or a model key prefix with an optional "#n" for the n-th such car,
	# e.g. "wap7" or "icf_2a#2".)
	var car := 0
	# (A negative index counts from the end: -1 the last car.)
	if p[0].is_valid_int(): car = clampi(int(p[0]) + (view.models.size() if int(p[0]) < 0 else 0), 0, view.models.size() - 1)
	else:
		var want := p[0].get_slice("#", 0)
		var nth := maxi(int(p[0].get_slice("#", 1)) if p[0].contains("#") else 1, 1)
		for i in mini(view.formation.size(), view.models.size()):
			if str(view.formation[i].model).begins_with(want):
				nth -= 1
				if nth == 0: car = i; break
	var side := signf(float(p[1]) if p.size() > 1 else 1.0)
	var off := float(p[2]) if p.size() > 2 else 2.0
	var up := float(p[3]) if p.size() > 3 else 1.8
	var along := float(p[4]) if p.size() > 4 else 0.0
	var look := float(p[5]) if p.size() > 5 else along + 4.0
	# (A seventh field "walk<m/s>": the eye starts 260 m out from the side and walks in to `off`,
	# to see a train come into range mid-play.)
	if p.size() > 6 and p[6].begins_with("walk"):
		_eye_walk += get_process_delta_time()
		off = maxf(off, 260.0 - p[6].trim_prefix("walk").to_float() * _eye_walk)
	var model: Node3D = view.models[car]
	if _eye_camera == null:
		_eye_camera = Camera3D.new()
		_eye_camera.name = "BodyWaterEye"
		_eye_camera.fov = 60.0
		add_child(_eye_camera)
	var xf := model.global_transform
	var at: Vector3 = xf * Vector3(side * (1.65 + off), up, along)
	var target: Vector3 = xf * Vector3(side * 1.6, 2.1, look)
	_eye_camera.global_transform = Transform3D(Basis.looking_at(target - at, Vector3.UP), at)
	if not _eye_camera.current: _eye_camera.make_current()
	# (A seventh field "notaa": the picture without temporal anti-aliasing, to compare.)
	if p.size() > 6 and p[6] == "notaa" and get_viewport().use_taa: get_viewport().use_taa = false
