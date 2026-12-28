extends Node3D
## Rain water on one vehicle's body seen from outside (presentation only; docs/wet-weather.md,
## worked out in the train water lab, E:/ClaudeWS/train-water-lab).
##
## Lives under the vehicle's model (rail top y = 0, length along z). Two layers, both from one
## simulation of a strip of body side (game/train_body_drops.gd, 30 steps a second on a worker
## thread):
##  - the drops on the paint and windows: a MultiMesh of small quads lying on the side, each
##    drawn as a clear lens (game/shaders/train_body_drop.gdshader);
##  - the water leaving the lower edge of the body: drops in flight, the unbroken neck of a
##    stream and the splashes where they land (game/shaders/train_body_fall.gdshader).
## The strip is drawn TILES times along the straight of each side (the same MultiMesh under
## several MultiMeshInstance3D nodes, the far side mirrored), so one simulation covers a coach.
## Nothing is simulated or drawn in dry weather, or with the camera beyond REACH.
const PoolJob := preload("res://game/pool_job.gd")
const Drops := preload("res://game/train_body_drops.gd")
const Profiles := preload("res://game/train_body_profiles.gd")
const DROP_SHADER := preload("res://game/shaders/train_body_drop.gdshader")
const FALL_SHADER := preload("res://game/shaders/train_body_fall.gdshader")
const Spouts := preload("res://game/train_body_spouts.gd")
## (Each instance carries its local position: game/train_body_pack.gd.)
const Pack := preload("res://game/train_body_pack.gd")
const SIM_DT := 1.0 / 30.0
const TILES := 4
const REACH := 70.0
## Drops on the strip by quality.
const QUALITY := {"low": 1000, "high": 2000, "epic": 3000}
## How far off the measured surface a drop is drawn, metres (the shader keeps it to the body
## by the depth behind it).
const PROUD := 0.004
## The share of running drops that leave a streak of water in heavy rain (the user, 9 December
## 2026: "streaks of water over the windows ... just a few, not many"). The drop shader holds the same.
const STREAK_SHARE := 0.16
## At speed (fully from about 110 km/h): the share of running drops left undrawn, how much
## shorter their strings are, and how faint they are on paint (glass keeps them clearer).
const FAST_THIN := 0.3
const FAST_TAIL := 0.7
const FAST_PAINT := 0.6
## Spray off the trailing end: how long a puff is seen (s), how far beyond the straight of the
## side the end is (m).
const SPRAY_LIFE := 0.45
const SPRAY_OVERHANG := 0.3

## How far the water is into its look at speed, 0 slow air .. 1 from about 90 km/h.
static func fast_of(air_along: float) -> float:
	return smoothstep(5.0, 25.0, absf(air_along))

## Inputs, set each frame by the owner: the rain 0..1, how wet surfaces are 0..1, the air past
## the vehicle in the world (m/s: the wind less its own motion), night 0..1.
var rain := 0.0
var wetness := 0.0
## The roof's water thrown at its +z end, its -z end and over its shoulders, 0..1.
var pour_plus := 0.0
var pour_minus := 0.0
var roof_surge := 0.0
var air := Vector3.ZERO
var night := 0.0
## The overcast sky's colour by day (the game: the sky the weather draws).
var sky_light := Color(0.72, 0.75, 0.8)

var shape: Dictionary
var drops: Drops
var quality := "high"
var _drop_mm: MultiMesh
var _fall_mm: MultiMesh
var _drop_mat: ShaderMaterial
var _fall_mat: ShaderMaterial
var _nodes: Array[MultiMeshInstance3D] = []
var _task := -1
var _clock := 0.0
var _since_step := 0.0
## The drops' layers are sent in the frame their step is collected, the falling water's in the
## next (so no frame carries both uploads); each kind's materials count their own time since.
var _since_falls := 0.0
var _falls_pending := false
var _drop_layers: Array = []
var _fall_layers: Array = []
var _sim_time := 0.0
## Uniforms are set only when their value changes (material -> {name: value}).
var _put_cache := {}
## Which nodes are a front's (cached at setup), and the visibility last set.
var _node_front: Array[bool] = []
var _vis_state := -1
var _warm := 0.0
var _buffer := PackedFloat32Array()
var _buffer_count := 0
var _fall_buffer := PackedFloat32Array()
var _fall_count := 0
var _fall_capacity := 0
var _running := 0
var _falling := 0
## The profile's `side_catch`: [[rain, catch], ...] (game/train_body_drops.gd side_catch), or [].
var _side_catch: Array = []
## A guttered roof's corner spouts (game/train_body_spouts.gd; an ICF coach), else null.
var spouts: Spouts
var _spout_mm: MultiMesh
var _spout_mat: ShaderMaterial
var _spout_buffer := PackedFloat32Array()
var _spout_count := 0
var _open_sides: Array = []
## The air running up a cab front and out round its edges, as shares of the car's speed.
const FRONT_UP := 0.45
const FRONT_SPREAD := 0.35
## A cab front or nose (Profiles.front_of): a strip of its own, drawn once, turned to face ahead.
var front_shape: Dictionary
var front_drops: Drops
var _front_drop_mm: MultiMesh
var _front_fall_mm: MultiMesh
var _front_drop_mat: ShaderMaterial
var _front_fall_mat: ShaderMaterial
var _front_buffer := PackedFloat32Array()
var _front_count := 0
var _front_fall_buffer := PackedFloat32Array()
var _front_fall_count := 0
## Whether the cab front is drawn (set_front).
var front_shown := true
## A unit's rain strip (game/train_body_gutter.gd, the profile's `strip`): where it sheds the
## roof's water, and its brimming over in a cloudburst.
const Strip := preload("res://game/train_body_gutter.gd")
var strip: Strip
var _strip_mm: MultiMesh
var _strip_mat: ShaderMaterial
var _strip_buffer := PackedFloat32Array()
var _strip_count := 0
var _spray_mm: MultiMesh
var _spray_buffer := PackedFloat32Array()
var _spray_count := 0
## How much spray the trailing end throws (the owner: 1 at the train's tail, less between cars,
## where the next car's end takes much of it).
var trailing_spray := 1.0
## True once the body is as it is after a while in this weather (the warm-up has run and been
## shown): pictures and measurements wait for it.
var settled := false
## The warm-up's coarse step and the fine seconds at its end; the layer fades in over FADE_IN s
## once settled (nothing pops in).
const WARM_COARSE := 0.2
const WARM_FINE := 2.0
const FADE_IN := 1.0
var _fade := 0.0
var _warm_done := false
var _shown := [0, 0, 0]

## Builds the water for a vehicle model (its key in the manifest). False when the model's shape
## is not measured (game/train_body_profiles.gd).
func setup(model_key: String, _pitch: float = 24.0, level: String = "high") -> bool:
	if not begin_setup(model_key, level): return false
	while not setup_step(): pass
	return true

## The same in steps for the game, one a frame: begin_setup(), then setup_step() until it is true.
var _steps := []
func begin_setup(model_key: String, level: String) -> bool:
	var s: Dictionary = Profiles.of(model_key)
	if s.is_empty(): return false
	_steps = [_begin_shape.bind(s, level, 7), _finish_shape, _setup_rest.bind(model_key, level)]
	return true

func setup_step() -> bool:
	if not _steps.is_empty(): (_steps.pop_front() as Callable).call()
	return _steps.is_empty()

func _setup_rest(model_key: String, level: String) -> void:
	name = "BodyWater"
	# (A unit's cab front, game/train_body_units.gd: the model's `front`.)
	var quad := QuadMesh.new()
	quad.size = Vector2(2, 2)
	_setup_front(model_key, quad)
	# A vehicle of several strips (a locomotive's cab fronts, a diesel's hoods): a node each,
	# under this one, fed from it.
	var part_shapes: Array = Profiles.parts_of(shape)
	for part: Dictionary in part_shapes:
		var node = (get_script() as GDScript).new()
		node.name = "Part%d" % _parts.size()
		node.rotation.y = deg_to_rad(float(part.get("turn", 0.0)))
		add_child(node)
		node.setup_shape(part, level, 11 + _parts.size())
		# (Spray off the trailing end is the main strip's: a part's ends are not the car's.)
		node.trailing_spray = 0.0
		# (Each part steps a fraction of a step after the last, so their uploads land on different frames.)
		node._clock = -SIM_DT * float(_parts.size() + 1) / float(part_shapes.size() + 1)
		_parts.append(node)
	# (Again, with the front's layers and nodes.)
	_build_layers()

## The parts of a vehicle (train_body_profiles.gd `parts`), each a node like this one.
var _parts: Array = []

## Builds the water for one strip of a shape (Profiles.of / parts_of). False when there is none.
func setup_shape(s: Dictionary, level: String = "high", seed_value: int = 7) -> bool:
	if s.is_empty(): return false
	_begin_shape(s, level, seed_value)
	_finish_shape()
	return true

func _begin_shape(s: Dictionary, level: String, seed_value: int) -> void:
	shape = s
	quality = level if QUALITY.has(level) else "high"
	var tiles := int(shape.get("tiles", TILES))
	var width: float = (float(shape.z1) - float(shape.z0)) / tiles
	drops = Drops.new(width, float(shape.height), maxi(100, int(float(QUALITY[quality]) * float(shape.get("share", 1.0)))), seed_value)
	drops.set_lean(shape.lean)
	drops.fall = float(shape.fall)
	drops.wrap = not bool(shape.get("open_ends", false))
	drops.over_top = bool(shape.get("open_ends", false)) and float(shape.get("head_on", 0.0)) > 0.0
	drops.set_roof(float(shape.get("roof_bunch", 0.0)))
	drops.gutter = shape.has("gutter") or shape.has("strip")
	drops.roof_share = float(shape.get("roof_share", -1.0))
	_side_catch = shape.get("side_catch", [])
	_buffer.resize(drops.capacity * 20)
	_fall_capacity = Drops.FALLS + drops.point_x.size() + Drops.SPLASHES
	_fall_buffer.resize(_fall_capacity * 20)
	var quad := QuadMesh.new()
	quad.size = Vector2(2, 2)
	_drop_mm = _multimesh(quad, drops.capacity)
	_fall_mm = _multimesh(quad, _fall_capacity)
	_drop_mat = ShaderMaterial.new()
	_drop_mat.shader = DROP_SHADER
	_drop_mat.render_priority = 4
	_fall_mat = ShaderMaterial.new()
	_fall_mat.shader = FALL_SHADER
	_fall_mat.render_priority = 5
	_set_openings()
	var top: Array = Profiles.at(shape, float(shape.height))
	var box := AABB(Vector3(0.0, float(shape.ground) - 0.1, -0.3), Vector3((top[0] as Vector2).x + 2.0, (top[0] as Vector2).y - float(shape.ground) + 0.4, width + 0.6))
	_sides = shape.get("sides", [1.0, -1.0])
	for side: float in _sides:
		for tile in tiles:
			var place := Transform3D(Basis.from_scale(Vector3(side, 1.0, 1.0)), Vector3(0.0, 0.0, float(shape.z0) + tile * width))
			for layer in 2:
				var node := MultiMeshInstance3D.new()
				node.name = "%s%s%d" % ["Drops" if layer == 0 else "Falls", "R" if side > 0.0 else "L", tile]
				node.multimesh = _drop_mm if layer == 0 else _fall_mm
				node.material_override = _drop_mat if layer == 0 else _fall_mat
				node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
				node.custom_aabb = box
				node.transform = place
				node.set_meta("side", side)
				# (Where the node sits on the model: the shaders work out the body frame from the node.)
				node.set_instance_shader_parameter("body_place", Vector2(side, place.origin.z))
				node.set_meta("body_place", Vector2(side, place.origin.z))
				add_child(node)
				_nodes.append(node)

func _finish_shape() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(2, 2)
	var top: Array = Profiles.at(shape, float(shape.height))
	# Spray off the trailing end at speed: one node for the whole vehicle (not tiled), drawn by
	# the fall shader (kind 3).
	_spray_buffer.resize(Drops.SPRAYS * 2 * 20)
	_spray_mm = _multimesh(quad, Drops.SPRAYS * 2)
	var spray := MultiMeshInstance3D.new()
	spray.name = "Spray"
	spray.multimesh = _spray_mm
	spray.material_override = _fall_mat
	spray.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	spray.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	spray.custom_aabb = AABB(Vector3(-3.0, float(shape.ground) - 0.1, float(shape.z0) - 4.0), Vector3(6.0, (top[0] as Vector2).y - float(shape.ground) + 0.8, float(shape.z1) - float(shape.z0) + 8.0))
	add_child(spray)
	_nodes.append(spray)
	# (A coach's whole body: what its roof throws off its ends when the train brakes or starts.)
	var roofed := float(shape.z0) < -8.0 and float(shape.z1) > 8.0 and _sides.size() == 2
	if roofed: shape = shape.merged({roof_ends = [[(top[0] as Vector2).x, (top[0] as Vector2).y + 0.08, float(shape.z1) + SPRAY_OVERHANG + 0.03], [(top[0] as Vector2).x, (top[0] as Vector2).y + 0.08, float(shape.z0) - SPRAY_OVERHANG - 0.03]]}, true)
	if shape.has("spouts") or roofed:
		spouts = Spouts.new(shape, 11)
		_spout_buffer.resize(spouts.capacity() * 20)
		_spout_mm = _multimesh(quad, spouts.capacity())
		_spout_mat = ShaderMaterial.new()
		_spout_mat.shader = FALL_SHADER
		_spout_mat.render_priority = 5
		_spout_mat.set_shader_parameter("stream_width", Spouts.DRAWN_WIDTH)
		_spout_mat.set_shader_parameter("stream_light", Spouts.DRAWN_LIGHT)
		_spout_mat.set_shader_parameter("stream_edge", Spouts.DRAWN_EDGE)
		_spout_mat.set_shader_parameter("stream_glow", Spouts.DRAWN_GLOW)
		var node := MultiMeshInstance3D.new()
		node.name = "Spouts"
		node.multimesh = _spout_mm
		node.material_override = _spout_mat
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		node.custom_aabb = AABB(Vector3(-2.5, float(shape.ground) - 0.2, float(shape.z0) - 3.0), Vector3(5.0, 4.5, float(shape.z1) - float(shape.z0) + 6.0))
		add_child(node)
		_nodes.append(node)
	_setup_strip(quad)
	_warm = 12.0
	_warm_done = false
	settled = false
	if shape.has("behind"): _drop_mat.set_shader_parameter("far_behind", float(shape.behind))
	_set_holes()
	_build_layers()

func _build_layers() -> void:
	_drop_layers = [Layer.new(_drop_mm, 256)]
	if front_drops != null: _drop_layers.append(Layer.new(_front_drop_mm, 128))
	_fall_layers = [Layer.new(_fall_mm, 64), Layer.new(_spray_mm, 32)]
	if spouts != null: _fall_layers.append(Layer.new(_spout_mm, 64))
	if strip != null: _fall_layers.append(Layer.new(_strip_mm, 64))
	if front_drops != null: _fall_layers.append(Layer.new(_front_fall_mm, 64))
	_node_front.clear()
	for node in _nodes: _node_front.append(str(node.name).begins_with("Front"))
	_vis_state = -1

## A uniform, only when its value changed (and on a turned car's copy of the material too).
func _put(m: ShaderMaterial, uniform: StringName, value: Variant) -> void:
	var cache: Dictionary = _put_cache.get(m, {})
	if cache.has(uniform) and cache[uniform] == value: return
	cache[uniform] = value
	_put_cache[m] = cache
	m.set_shader_parameter(uniform, value)
	if _turned.has(m): (_turned[m] as ShaderMaterial).set_shader_parameter(uniform, value)

var _sides: Array = [1.0, -1.0]

## The front's own simulation and the two nodes that draw it: the strip's x (out from the
## surface) is the model's -z, its z (along) the model's +x.
func _setup_front(model_key: String, quad: QuadMesh) -> void:
	front_shape = Profiles.front_of(model_key)
	if front_shape.is_empty(): return
	var widest := 0.0
	for row: Array in front_shape.plan: widest = maxf(widest, float(row[1]))
	var width := widest * 2.0
	front_drops = Drops.new(width, float(front_shape.height), int(QUALITY[quality]) / 2, 11)
	front_drops.set_lean(front_shape.lean)
	front_drops.fall = float(front_shape.fall)
	front_drops.wrap = false
	front_drops.roof_share = float(front_shape.get("roof_share", 1.0))
	var falls := Drops.FALLS + front_drops.point_x.size() + Drops.SPLASHES
	_front_buffer.resize(front_drops.capacity * 20)
	_front_fall_buffer.resize(falls * 20)
	_front_drop_mm = _multimesh(quad, front_drops.capacity)
	_front_fall_mm = _multimesh(quad, falls)
	_front_drop_mat = ShaderMaterial.new()
	_front_drop_mat.shader = DROP_SHADER
	_front_drop_mat.render_priority = 4
	_front_fall_mat = ShaderMaterial.new()
	_front_fall_mat.shader = FALL_SHADER
	_front_fall_mat.render_priority = 5
	# (On neither side: not hidden under the body as a side's far water is.)
	_front_fall_mat.set_shader_parameter("side_fade", 0.0)
	var turn := Basis(Vector3(0, 0, -1), Vector3(0, 1, 0), Vector3(1, 0, 0))
	var out := 0.0
	for row: Array in front_shape.section: out = maxf(out, float(row[1]))
	var box := AABB(Vector3(-0.4, float(front_shape.ground) - 0.1, -0.3), Vector3(out + 1.0, 4.5, width + 0.6))
	for layer in 2:
		var node := MultiMeshInstance3D.new()
		node.name = "FrontDrops" if layer == 0 else "FrontFalls"
		node.multimesh = _front_drop_mm if layer == 0 else _front_fall_mm
		node.material_override = _front_drop_mat if layer == 0 else _front_fall_mat
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		node.custom_aabb = box
		node.transform = Transform3D(turn, Vector3(-width * 0.5, 0.0, 0.0))
		node.set_meta("side", 0.0)
		# (The front's body frame is its own strip's: x out of the front, z across it.)
		node.set_instance_shader_parameter("body_place", Vector2(1.0, 0.0))
		node.set_meta("body_place", Vector2(1.0, 0.0))
		add_child(node)
		_nodes.append(node)

## Whether this car's cab front is drawn: in a unit every car has the driving car's model, so the
## game says which cab ends are outer ends of the train (a cab coupled to the next car is under
## the gangway's cover). Default true.
func set_front(shown: bool) -> void:
	front_shown = shown
	_vis_state = -1
	for node in _nodes:
		if str(node.name).begins_with("Front"): node.visible = shown and node.visible

## The rain strip's shedding, drawn on both sides in the model's frame.
func _setup_strip(quad: QuadMesh) -> void:
	if not shape.has("strip"): return
	strip = Strip.new(shape.strip, float(shape.z0), float(shape.z1), float(shape.ground), 13)
	_strip_buffer.resize((Strip.FALLS + Strip.SPLASHES) * 20)
	_strip_mm = _multimesh(quad, Strip.FALLS + Strip.SPLASHES)
	_strip_mat = ShaderMaterial.new()
	_strip_mat.shader = FALL_SHADER
	_strip_mat.render_priority = 5
	_strip_mat.set_shader_parameter("stream_width", Strip.DRAWN_WIDTH)
	_strip_mat.set_shader_parameter("stream_light", Strip.DRAWN_LIGHT)
	var box := AABB(Vector3(0.0, float(shape.ground) - 0.1, float(shape.z0) - 1.0), Vector3(strip.out + 1.5, strip.height - float(shape.ground) + 0.3, float(shape.z1) - float(shape.z0) + 2.0))
	for side: float in [1.0, -1.0]:
		var node := MultiMeshInstance3D.new()
		node.name = "StripFalls" + ("R" if side > 0.0 else "L")
		node.multimesh = _strip_mm
		node.material_override = _strip_mat
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		node.custom_aabb = box
		node.transform = Transform3D(Basis.from_scale(Vector3(side, 1.0, 1.0)), Vector3.ZERO)
		node.set_meta("side", side)
		node.set_instance_shader_parameter("body_place", Vector2(side, 0.0))
		node.set_meta("body_place", Vector2(side, 0.0))
		add_child(node)
		_nodes.append(node)

## The doors of a side (+1 the +x side, -1 the -x side) stand open or are shut: an open
## doorway (the profile's `doors`) carries no water.
func set_doors_open(side: float, open: bool) -> void:
	var s := signf(side)
	if open == _open_sides.has(s): return
	if open: _open_sides.append(s)
	else: _open_sides.erase(s)
	_set_holes()

func _set_holes() -> void:
	if _drop_mat == null: return
	_fall_mat.set_shader_parameter("lip_height", (Profiles.at(shape, 0.0)[0] as Vector2).y)
	var u: Array = Profiles.hole_uniforms(shape, _open_sides)
	for m in [_drop_mat, _fall_mat]:
		m.set_shader_parameter("holes", u[0])
		m.set_shader_parameter("hole_side", u[1])
		m.set_shader_parameter("hole_count", u[2])
	# A turned car's copies: its doors on the train's platform side are on its model's other side.
	var turned: Array = Profiles.hole_uniforms(shape, _open_sides.map(func(x: float) -> float: return -x))
	for m: ShaderMaterial in _turned.values():
		m.set_shader_parameter("holes", turned[0])
		m.set_shader_parameter("hole_side", turned[1])
		m.set_shader_parameter("hole_count", turned[2])

## The material for the copies of one of this view's nodes drawn under a car that is turned
## round in the train (in a unit every other car): the same as the node's own, kept in step each
## update, except that set_doors_open(side) opens that car's doors on its model's other side
## (the train's side). Null for a node not of this view.
var _turned := {}
func turned_material(node: MultiMeshInstance3D) -> ShaderMaterial:
	var own := node.material_override as ShaderMaterial
	if own == null or not _nodes.has(node): return null
	if not _turned.has(own):
		_turned[own] = own.duplicate()
		_set_holes()
	return _turned[own]

## The turned copies take every value of their originals but the holes (each update).
func _sync_turned() -> void:
	for own: ShaderMaterial in _turned:
		var copy: ShaderMaterial = _turned[own]
		for u: Dictionary in own.shader.get_shader_uniform_list():
			var n: String = u.name
			if n in ["holes", "hole_side", "hole_count"]: continue
			copy.set_shader_parameter(n, own.get_shader_parameter(n))

## Where the side's window glass lies in from it (drops on it are drawn on the glass) and where
## the water leaves the body lower or higher than the lip, from the profile's `glass` and `lips`
## (none: nothing changes).
func _set_openings() -> void:
	var glass := PackedVector4Array()
	var glass_side := PackedFloat32Array()
	# (A pane may lie its own depth in: a sixth number; else glass_in.)
	var glass_deep := PackedFloat32Array()
	for g: Array in shape.get("glass", []):
		glass.append(Vector4(g[0], g[1], g[2], g[3]))
		glass_side.append(float(g[4]) if g.size() > 4 else 0.0)
		glass_deep.append(float(g[5]) if g.size() > 5 else 0.0)
	_drop_mat.set_shader_parameter("glass_count", mini(glass.size(), 48))
	if not glass.is_empty():
		glass.resize(48)
		glass_side.resize(48)
		_drop_mat.set_shader_parameter("glass", glass)
		_drop_mat.set_shader_parameter("glass_side", glass_side)
		_drop_mat.set_shader_parameter("glass_in", float(shape.get("glass_in", 0.0)))
		glass_deep.resize(48)
		_drop_mat.set_shader_parameter("glass_deep", glass_deep)
	var lips := PackedVector4Array()
	for l: Array in shape.get("lips", []): lips.append(Vector4(l[0], l[1], l[2], l[3]))
	_fall_mat.set_shader_parameter("lip_count", mini(lips.size(), 8))
	if not lips.is_empty():
		lips.resize(8)
		_fall_mat.set_shader_parameter("lips", lips)
		var at: Vector2 = Profiles.at(shape, 0.0)[0]
		_fall_mat.set_shader_parameter("lip", Vector2(at.y, at.x))
	var rails := PackedVector4Array()
	for r: Array in shape.get("rails", []): rails.append(Vector4(r[0], r[1], r[2], r[3]))
	for m in [_drop_mat, _fall_mat]: m.set_shader_parameter("rail_count", mini(rails.size(), 8))
	if not rails.is_empty():
		rails.resize(8)
		for m in [_drop_mat, _fall_mat]: m.set_shader_parameter("rails", rails)

## (A MultiMesh starts with no instances: Layer sizes it to what is used.)
func _multimesh(mesh: Mesh, _count: int) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = 0
	mm.visible_instance_count = 0
	return mm

## One MultiMesh's uploads (the main thread's cost of the layer: assigning MultiMesh.buffer copies
## the whole array to the GPU, so only what is used is sent). The worker fills its buffer and calls
## prepare(): the instance count is the used count rounded up to `step`, grown at once and shrunk
## only after SHRINK_AFTER seconds well under it (each change reallocates); an empty layer that was
## empty is not sent again. The main thread calls apply().
class Layer:
	const SHRINK_AFTER := 3.0
	var mm: MultiMesh
	var step := 64
	var want := 0
	var count := 0
	var sent_count := -1
	var upload := PackedFloat32Array()
	var dirty := false
	var _low_since := -1.0
	func _init(multimesh: MultiMesh, round_to: int) -> void:
		mm = multimesh
		step = round_to
	## On the worker, after the buffer is filled with `used` instances.
	func prepare(buffer: PackedFloat32Array, used: int, now: float) -> void:
		count = used
		if used == 0 and sent_count == 0:
			dirty = false
			return
		# (Never past the buffer: MultiMesh.buffer must be exactly instance_count * 20 long.)
		var need := mini(ceili(float(used) / step) * step, buffer.size() / 20)
		if need > want:
			want = need
			_low_since = -1.0
		elif need < want / 2:
			if _low_since < 0.0: _low_since = now
			elif now - _low_since > SHRINK_AFTER:
				want = maxi(need, step)
				_low_since = -1.0
		else:
			_low_since = -1.0
		upload = buffer.slice(0, want * 20) if used > 0 else PackedFloat32Array()
		dirty = true
	## On the main thread.
	func apply() -> void:
		if not dirty: return
		dirty = false
		if count > 0:
			if mm.instance_count != want: mm.instance_count = want
			mm.buffer = upload
		mm.visible_instance_count = count
		sent_count = count
	func clear() -> void:
		count = 0
		sent_count = 0
		dirty = false
		mm.visible_instance_count = 0

func release() -> void:
	_finish_task()
	for part in _parts: part.release()

func _exit_tree() -> void:
	_finish_task()

func _finish_task() -> void:
	if _task >= 0:
		PoolJob.wait_for_task_completion(_task)
		_task = -1

## A dry body now (the lab's R key).
func dry() -> void:
	if drops == null: return
	for part in _parts: part.dry()
	_finish_task()
	drops.clear()
	if spouts != null:
		spouts.clear()
		_spout_mm.visible_instance_count = 0
	if strip != null: strip.clear()
	if front_drops != null:
		front_drops.clear()
		_front_drop_mm.visible_instance_count = 0
		_front_fall_mm.visible_instance_count = 0
	_drop_mm.visible_instance_count = 0
	_fall_mm.visible_instance_count = 0
	_spray_mm.visible_instance_count = 0
	for layer: Layer in _drop_layers + _fall_layers: layer.clear()
	_falls_pending = false
	_warm = 0.0
	_warm_done = true

## The side's catch in this rain from a profile's [[rain, catch], ...] (joined straight), or
## the simulation's own SIDE_CATCH when there is none.
static func side_catch_at(table: Array, rain_now: float) -> float:
	if table.is_empty(): return Drops.SIDE_CATCH
	if rain_now <= float(table[0][0]): return float(table[0][1])
	for k in table.size() - 1:
		if rain_now <= float(table[k + 1][0]):
			return lerpf(float(table[k][1]), float(table[k + 1][1]), (rain_now - float(table[k][0])) / maxf(float(table[k + 1][0]) - float(table[k][0]), 0.001))
	return float(table[-1][1])

func update(delta: float) -> void:
	if drops == null: return
	for part in _parts:
		part.rain = rain; part.wetness = wetness; part.air = air; part.night = night; part.sky_light = sky_light
		part.visible = visible
		part._put(part._drop_mat, &"debug_solid", _drop_mat.get_shader_parameter("debug_solid"))
		part.update(delta)
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	var near := camera != null and camera.global_position.distance_to(global_position) < REACH + 14.0
	var wet: bool = (rain > 0.02 or drops.n > 0) and near and visible
	var state := (1 if wet else 0) + (2 if front_shown else 0)
	if state != _vis_state:
		_vis_state = state
		for k in _nodes.size(): _nodes[k].visible = wet and (front_shown or not _node_front[k])
	_clock += delta
	_since_step += delta
	_since_falls += delta
	_collect()
	if not wet: return
	_fade = minf(_fade + delta / FADE_IN, 1.0) if settled else 0.0
	# The air in the vehicle's own frame: along the side (+z) and across it.
	var local := global_transform.basis.inverse() * air
	if _task < 0 and not _falls_pending and _clock >= SIM_DT:
		_clock = minf(_clock - SIM_DT, SIM_DT * 2.0)
		drops.rain = rain
		drops.roof_surge = roof_surge
		drops.air_along = local.z
		drops.air_on = absf(local.x) * 0.5
		drops.side_catch = side_catch_at(_side_catch, rain)
		if _sides.size() == 1:
			# One face only (a cab front): the air meets it, or it is in the lee.
			var meets := maxf(-local.x * float(_sides[0]), 0.0)
			drops.air_on = meets * 0.5
			drops.air_up = meets * float(shape.get("head_on", 0.0))
			drops.spread = meets * float(shape.get("spread", 0.0))
		if spouts != null:
			spouts.rain = rain
			spouts.pour_plus = pour_plus
			spouts.pour_minus = pour_minus
			spouts.air_along = local.z
		if strip != null:
			strip.rain = rain
			strip.air_along = local.z
		if front_drops != null:
			# The air meeting the front (the car's own motion, cab first): it beats the rain on
			# to the face, runs up it and out round its edges.
			var head := maxf(local.z, 0.0)
			front_drops.rain = rain
			front_drops.air_on = head + absf(local.x) * 0.2
			front_drops.air_up = head * FRONT_UP
			front_drops.spread = head * FRONT_SPREAD
		_task = PoolJob.add_task(_work, false, "train body water")
	# (Each only when it changed: _put. since_step changes each frame for the layers with water.)
	var since_drops := minf(_since_step, SIM_DT * 3.0)
	var since_falls := minf(_since_falls, SIM_DT * 3.0)
	for m in [_drop_mat, _front_drop_mat]:
		if m == null: continue
		_put(m, &"since_step", since_drops)
		_put(m, &"night", night)
		_put(m, &"layer_fade", _fade)
	for m in [_fall_mat, _spout_mat, _front_fall_mat, _strip_mat]:
		if m == null: continue
		_put(m, &"since_step", since_falls)
		_put(m, &"night", night)
		_put(m, &"layer_fade", _fade)
	var along := snappedf(local.z, 0.05)
	_put(_fall_mat, &"air_along", along)
	if spouts != null: _put(_spout_mat, &"air_along", along)
	var flow := pow(clampf(rain, 0.0, 1.0), 1.5)
	var streaks := STREAK_SHARE * (1.0 - smoothstep(3.0, 9.0, absf(local.z)))
	_put(_drop_mat, &"flow", flow)
	_put(_drop_mat, &"streak_share", streaks)
	_put(_drop_mat, &"paint_keep", 1.0 - FAST_PAINT * fast_of(local.z))
	var sky := Color(sky_light.r, sky_light.g, sky_light.b) * (1.0 - night)
	_put(_fall_mat, &"sky_light", sky * 0.85)
	if spouts != null: _put(_spout_mat, &"sky_light", sky * 0.85)
	_put(_drop_mat, &"sky_light", sky)
	if _strip_mat != null:
		_put(_strip_mat, &"air_along", along)
		_put(_strip_mat, &"sky_light", sky * 0.85)
	if _front_drop_mat != null:
		_put(_front_drop_mat, &"flow", flow)
		_put(_front_drop_mat, &"streak_share", streaks)
		_put(_front_drop_mat, &"sky_light", sky)
		_put(_front_fall_mat, &"sky_light", sky * 0.85)
		# (Its falling water is not taken along a side by the air.)
		_put(_front_fall_mat, &"air_along", 0.0)

## On the worker: run the drops on, then lay out what the MultiMeshes draw.
func _work() -> void:
	if _warm > 0.0:
		# The body as it is after a while in this weather, in the first task, so the first frame
		# drawn is settled: most of it in coarse steps (WARM_COARSE), the last WARM_FINE s at the
		# simulation's own (a third of the work of running it all fine; under load all of it at
		# full steps took longer than a picture waits, and a train in range showed a dry body).
		var t := _warm
		while t > WARM_FINE + 0.001:
			drops.step(WARM_COARSE)
			if spouts != null: spouts.step(WARM_COARSE)
			if strip != null: strip.step(WARM_COARSE)
			if front_drops != null and front_shown: front_drops.step(WARM_COARSE)
			t -= WARM_COARSE
		for k in int(ceilf(t / SIM_DT)):
			drops.step(SIM_DT)
			if spouts != null: spouts.step(SIM_DT)
			if strip != null: strip.step(SIM_DT)
			if front_drops != null and front_shown: front_drops.step(SIM_DT)
		_warm = 0.0
		_warm_done = true
	drops.step(SIM_DT)
	if rain <= 0.02: drops.dry(SIM_DT)
	_buffer_count = fill_drops(drops, shape, _buffer)
	_fall_count = fill_falls(drops, shape, _fall_buffer)
	_spray_count = fill_spray(drops, shape, _spray_buffer, trailing_spray)
	if spouts != null:
		spouts.step(SIM_DT)
		_spout_count = spouts.fill(_spout_buffer)
	if strip != null:
		strip.step(SIM_DT)
		_strip_count = strip.fill(_strip_buffer)
	if front_drops != null and front_shown:
		front_drops.step(SIM_DT)
		if rain <= 0.02: front_drops.dry(SIM_DT)
		_front_count = fill_drops(front_drops, front_shape, _front_buffer)
		# (Running, the air meets the front head on: what leaves its lower edge is spray at once.)
		_front_fall_count = fill_falls(front_drops, front_shape, _front_fall_buffer) if absf(front_drops.air_up) < 3.0 else 0
	_running = drops.running()
	_falling = drops.falling()
	# (The uploads, cut to what is used: Layer.)
	_sim_time += SIM_DT
	(_drop_layers[0] as Layer).prepare(_buffer, _buffer_count, _sim_time)
	if front_drops != null: (_drop_layers[1] as Layer).prepare(_front_buffer, _front_count if front_shown else 0, _sim_time)
	(_fall_layers[0] as Layer).prepare(_fall_buffer, _fall_count, _sim_time)
	(_fall_layers[1] as Layer).prepare(_spray_buffer, _spray_count, _sim_time)
	var k := 2
	if spouts != null:
		(_fall_layers[k] as Layer).prepare(_spout_buffer, _spout_count, _sim_time); k += 1
	if strip != null:
		(_fall_layers[k] as Layer).prepare(_strip_buffer, _strip_count, _sim_time); k += 1
	if front_drops != null:
		(_fall_layers[k] as Layer).prepare(_front_fall_buffer, _front_fall_count if front_shown else 0, _sim_time)

func _collect() -> void:
	if _falls_pending:
		# The falling water of the step collected last frame.
		_falls_pending = false
		for layer: Layer in _fall_layers: layer.apply()
		_since_falls = _since_step
	if _task < 0 or not PoolJob.is_task_completed(_task): return
	PoolJob.wait_for_task_completion(_task)
	_task = -1
	for layer: Layer in _drop_layers: layer.apply()
	_falls_pending = true
	_since_step = 0.0
	_shown = [drops.n, _running, _falling]
	# (A vehicle of several strips is settled once every strip is.)
	if _warm_done and _parts.all(func(part) -> bool: return part.settled): settled = true

func report() -> String:
	if drops == null: return "no water"
	# (What was last handed to the GPU: the worker may be stepping the drops meanwhile.)
	var shown: Array = _shown.duplicate()
	for part in _parts:
		for j in 3: shown[j] += int(part._shown[j])
	var strips := (" (%d strips)" % (1 + _parts.size())) if not _parts.is_empty() else ""
	return "%d drops, %d running, %d falling%s%s" % [shown[0], shown[1], shown[2], strips, "" if settled else ", warming"] + ((", front %d" % front_drops.n) if front_drops != null else "") + ((", strip %d+%d shed" % [strip.stats.spouted, strip.stats.brimmed]) if strip != null else "") + ((", %d from the spouts" % spouts.falling()) if spouts != null else "")

## MultiMesh layout for the drops, in the strip's frame (x out from the centre line, y up from
## the rail, z along the strip): transform (12: the quad's x axis along the drop's motion, its
## length the drop's drawn half-length; y across; z the surface's normal), colour = speed (m/s),
## the x axis' length (m), and which way is up the side in the quad's axes (2); custom = radius
## (mm), stretch, the seed (256 of them) with the side's normal's upward part packed in its
## fraction (floor(seed * 256) + (normal.y / 2 + 0.5) * 0.99: the shader works out the body
## frame from it), how far it has run in all (m). Returns how many.
static func fill_drops(d: Drops, shape: Dictionary, out: PackedFloat32Array) -> int:
	# (In heavy rain a few of the running drops, STREAK_SHARE of them, leave a streak up to 70 cm long.)
	# (Only in slow air: at speed a streak was a long line lying across the others.)
	var heavy := smoothstep(0.4, 0.8, d.rain) * (1.0 - smoothstep(3.0, 9.0, absf(d.air_along)))
	# (A cab front at speed: the air tears the droplets off behind a running drop, so its track is short.)
	var tear := (1.0 - 0.75 * smoothstep(3.0, 9.0, absf(d.air_up))) if shape.has("head_on") else 1.0
	# (At speed fine drops crawl back with short tails, sparse: the user, 9 December 2026, the
	# side at 130 km/h read as scratches. Fewer running drops are drawn and their strings are
	# shorter; the shader keeps them fainter on paint than on glass.)
	var fast := fast_of(d.air_along)
	var count := 0
	var limit := out.size() / 20
	for i in d.n:
		if count >= limit: break
		if fast > 0.0 and d.moving[i] != 0 and d.seed[i] > 1.0 - FAST_THIN * fast: continue
		var r: float = d.pr[i]
		var vx: float = d.vx[i]
		var vy: float = d.vy[i]
		var sp := sqrt(vx * vx + vy * vy)
		var dir := Vector2(0.0, -1.0)
		var stretch := 1.0
		if sp > 0.01:
			dir = Vector2(vx, vy) / sp
			# A running drop leaves a short neck and a string of droplets behind it: its track of
			# the last half second or so, up to 35 cm.
			var streak := heavy if d.seed[i] < STREAK_SHARE else 0.0
			stretch = 1.0 + minf(sp * (0.4 + 0.9 * streak), 0.25 + 0.45 * streak) * (1.0 - FAST_TAIL * fast) * float(shape.get("tail", 1.0)) / (2.0 * r * Drops.VISUAL) * tear
		var at: Array = Profiles.at(shape, d.py[i])
		var where: Vector2 = at[0]
		if shape.has("plan"):
			# A front: the face falls back towards its corners, and ends at its edge.
			var back := Profiles.recede(shape, where.y, d.px[i] - d.width * 0.5)
			if back < 0.0: continue
			where.x -= back
		var normal2: Vector2 = at[1]
		var normal := Vector3(normal2.x, normal2.y, 0.0)
		var up := Vector3(-normal2.y, normal2.x, 0.0)
		var along := Vector3(0.0, 0.0, 1.0)
		var s: float = d.seed[i]
		var shown := r * Drops.VISUAL
		var ax := (along * dir.x + up * dir.y) * (shown * stretch)
		var ay := (along * -dir.y + up * dir.x) * (shown * (0.86 + 0.14 * s))
		var az := normal * shown
		var o := Vector3(where.x, where.y, d.px[i]) + normal * PROUD
		var b := count * 20
		count += 1
		out[b] = ax.x; out[b + 1] = ay.x; out[b + 2] = az.x; out[b + 3] = o.x
		out[b + 4] = ax.y; out[b + 5] = ay.y; out[b + 6] = az.y; out[b + 7] = o.y
		out[b + 8] = ax.z; out[b + 9] = ay.z; out[b + 10] = az.z; out[b + 11] = o.z
		# (The way as one angle, and the drop's local position: game/train_body_pack.gd.)
		out[b + 12] = sp; out[b + 13] = shown * stretch; out[b + 14] = atan2(dir.y, dir.x); out[b + 15] = o.z
		out[b + 16] = Pack.drop_custom_x(o.x, r); out[b + 17] = o.y; out[b + 18] = floorf(s * 256.0) + (normal2.y * 0.5 + 0.5) * 0.99; out[b + 19] = d.path[i]
	return count

## MultiMesh layout for the water leaving the lip: the transform's origin is where the water
## let go (the lip, or the foot of a stream's neck), its basis the identity; colour = age at the
## step (s), its speed there (m/s), radius (m), the fall left to the ground (m); custom = kind
## (0 a drop, 1 a stream's neck, 2 a splash) with the local x, the seed with the local y, the
## neck's length (m), the local z (game/train_body_pack.gd). Returns how many.
static func fill_falls(d: Drops, shape: Dictionary, out: PackedFloat32Array) -> int:
	var lip: Vector2 = Profiles.at(shape, 0.0)[0]
	var count := 0
	var limit := out.size() / 20
	var front := shape.has("plan")
	for k in Drops.FALLS:
		var age: float = d.time - d.fall_at[k]
		if d.fall_at[k] < -50.0 or count >= limit or age > d.flight(d.fall_h[k], d.fall_v[k]): continue
		var back := Profiles.recede(shape, lip.y, d.fall_x[k] - d.width * 0.5) if front else 0.0
		if back < 0.0: continue
		_fall_entry(out, count, Vector3(lip.x - back + 0.004, lip.y - d.fall_h[k], d.fall_x[k]), age, d.fall_v[k], d.fall_r[k], d.fall - d.fall_h[k], 0.0, d.fall_seed[k], 0.0)
		count += 1
	for p in d.point_x.size():
		var neck := d.neck_of(p)
		if neck <= 0.005 or count >= limit: continue
		var back := Profiles.recede(shape, lip.y, d.point_x[p] - d.width * 0.5) if front else 0.0
		if back < 0.0: continue
		_fall_entry(out, count, Vector3(lip.x - back + 0.004, lip.y, d.point_x[p]), 0.0, 0.0, 0.0026, d.fall, 1.0, float(p) * 0.37 + 0.11, neck)
		count += 1
	for k in Drops.SPLASHES:
		var age: float = d.time - d.splash_at[k]
		if age > Drops.SPLASH_LIFE or count >= limit: continue
		var back := Profiles.recede(shape, lip.y, d.splash_x[k] - d.width * 0.5) if front else 0.0
		if back < 0.0: continue
		_fall_entry(out, count, Vector3(lip.x - back + 0.004, lip.y - d.fall, d.splash_x[k]), age, 0.0, d.splash_r[k], 0.0, 2.0, d.splash_seed[k], 0.0)
		count += 1
	return count

## MultiMesh layout for the spray off the trailing end (in the vehicle's frame, both sides): as
## the falls' (kind 3). The end the air goes to is trailing.
static func fill_spray(d: Drops, shape: Dictionary, out: PackedFloat32Array, share: float = 1.0) -> int:
	if absf(d.air_along) < 6.0 or share <= 0.0: return 0
	var end := (float(shape.z1) + SPRAY_OVERHANG) if d.air_along > 0.0 else (float(shape.z0) - SPRAY_OVERHANG)
	var top: Vector2 = Profiles.at(shape, float(shape.height))[0]
	var count := 0
	var limit := out.size() / 20
	for k in Drops.SPRAYS:
		var age: float = d.time - d.spray_at[k]
		if age > SPRAY_LIFE or count + 2 > limit: continue
		var s := fposmod(float(k) * 0.618 + d.spray_where[k] * 7.0, 1.0)
		if s > share: continue
		if d.spray_kind[k] == 0:
			var at: Vector2 = Profiles.at(shape, d.spray_where[k])[0]
			for side: float in [1.0, -1.0]:
				_fall_entry(out, count, Vector3(side * at.x, at.y, end), age, 0.0, d.spray_r[k], at.y - float(shape.ground), 3.0, fposmod(s * 13.0 + side, 1.0), 0.0)
				count += 1
		else:
			var across := d.spray_where[k] * 2.0 - 1.0
			_fall_entry(out, count, Vector3(across * top.x, top.y + 0.12 * (1.0 - across * across), end), age, 0.0, d.spray_r[k], top.y - float(shape.ground), 3.0, s, 0.0)
			count += 1
	return count

static func _fall_entry(out: PackedFloat32Array, index: int, o: Vector3, age: float, v0: float, r: float, left: float, kind: float, s: float, neck: float) -> void:
	var b := index * 20
	out[b] = 1.0; out[b + 1] = 0.0; out[b + 2] = 0.0; out[b + 3] = o.x
	out[b + 4] = 0.0; out[b + 5] = 1.0; out[b + 6] = 0.0; out[b + 7] = o.y
	out[b + 8] = 0.0; out[b + 9] = 0.0; out[b + 10] = 1.0; out[b + 11] = o.z
	out[b + 12] = age; out[b + 13] = v0; out[b + 14] = r; out[b + 15] = left
	out[b + 16] = Pack.fall_custom_x(kind, o.x); out[b + 17] = Pack.fall_custom_y(o.y, s); out[b + 18] = neck; out[b + 19] = o.z
