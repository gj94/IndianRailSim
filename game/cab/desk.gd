extends Node3D
## One working driver's desk: the model of a class with its needles, handles, lamps and screens moved by
## the values of the train (docs/cabs/system.md, "The description"). Made once for a class and kept;
## game/cab/works.gd puts it into the cab the player is in and takes it out again.
const Values := preload("res://game/cab/values.gd")
const Screen := preload("res://game/cab/screen.gd")
const MOVING := ["Needle_", "Handle_", "Switch_", "Button_"]
const NAMED := ["Needle_", "Handle_", "Switch_", "Button_", "Lamp_", "Screen_"]
const NO_WEAR := ["face", "glass", "glow"]
const TURN := .02          # degrees a part must have moved to be written
const SHIFT := .00002      # metres

class Part:
	var node: Node3D
	var rest: Transform3D
	var axis := Vector3.ZERO
	var from := PackedFloat32Array()
	var to := PackedFloat32Array()
	var slide := Vector3.ZERO
	var time := 0.0
	var at := 0.0             # the value it stands at
	var settled := false
	var turned := INF         # as written
	var moved := INF

	func degrees() -> float:
		var n := from.size()
		if n == 0: return 0.0
		if at <= from[0]: return to[0]
		for i in range(1, n):
			if at <= from[i]: return lerpf(to[i - 1], to[i], (at - from[i - 1]) / (from[i] - from[i - 1]))
		return to[n - 1]

	## One frame towards `wanted`. True when it was written.
	func follow(wanted: float, delta: float) -> bool:
		var gap := wanted - at
		if time <= 0.0 or delta < 0.0: at = wanted
		else: at += gap * (1.0 - exp(-3.0 * delta / time))
		if absf(wanted - at) < .0005 * maxf(1.0, absf(wanted)): at = wanted
		settled = at == wanted
		var turn := degrees()
		var shift := at * slide.length()
		if turn == turned and shift == moved: return false
		if not settled and absf(turn - turned) < TURN and absf(shift - moved) < SHIFT: return false
		turned = turn; moved = shift
		var xf := rest
		if axis != Vector3.ZERO: xf.basis = rest.basis * Basis(axis, deg_to_rad(turn))
		xf.origin = rest.origin + rest.basis * (slide * at)
		node.transform = xf
		return true

var key := ""
var description := {}
var model: Node3D
var parts: Array[Part] = []
var lamps: Array = []         # [node, lit material, value number, on at, is lit, only at that value]
var screens: Array = []
var glows: Array = []         # [material, value number, energy, written]
var written := 0              # parts, lamps and glows written since it was made
var _names: Array[StringName] = []
var _now := PackedFloat32Array()
var _parts_of: Array = []     # value number -> its parts
var _busy := PackedByteArray()  # value number -> 1 while one of its parts is on its way
var _problems := PackedStringArray()

## From the loading screen or a loader's hand: everything is made here, nothing in play.
func setup(model_key: String, desk: Dictionary) -> void:
	key = model_key; description = desk
	name = "WorkingDesk"
	var source = load(desk.model)
	model = source.instantiate() if source is PackedScene else source.build()
	add_child(model)
	for row: Dictionary in desk.get("parts", []): _add_part(row)
	for row: Dictionary in desk.get("lamps", []): _add_lamp(row)
	for row: Dictionary in desk.get("glow", []): _add_glow(row)
	for row: Dictionary in desk.get("screens", []): _add_screen(row)
	_finish_meshes()
	_now.resize(_names.size()); _now.fill(NAN)
	_busy.resize(_names.size())

func _node(row: Dictionary) -> Node3D:
	var found := model.find_child(row.node, true, false) as Node3D
	if found == null: _problems.append("no node " + str(row.node))
	return found

func _number(value: String) -> int:
	if not value in Values.NAMES: _problems.append("no value " + value)
	var i := _names.find(StringName(value))
	if i < 0:
		i = _names.size(); _names.append(StringName(value)); _parts_of.append([])
	return i

func _add_part(row: Dictionary) -> void:
	var node := _node(row)
	if node == null: return
	var part := Part.new()
	part.node = node; part.rest = node.transform
	part.axis = Vector3(row.get("axis", Vector3.ZERO)).normalized()
	for point: Array in row.get("map", []): part.from.append(point[0]); part.to.append(point[1])
	part.slide = row.get("slide", Vector3.ZERO)
	part.time = row.get("time", .12)
	parts.append(part)
	_parts_of[_number(row.value)].append(part)

func _add_lamp(row: Dictionary) -> void:
	var node := _node(row) as MeshInstance3D
	if node == null: return
	var lit := StandardMaterial3D.new()
	var colour: Color = row.get("colour", Color.WHITE)
	lit.albedo_color = colour
	lit.emission_enabled = true; lit.emission = colour
	lit.emission_energy_multiplier = row.get("energy", 1.6)
	lit.roughness = .35
	lamps.append([node, lit, _number(row.value), float(row.get("at", .5)), false, row.get("only", false)])

func _add_glow(row: Dictionary) -> void:
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		for i in mesh.mesh.get_surface_count():
			var material := mesh.get_active_material(i) as BaseMaterial3D
			if material == null or material.resource_name != row.material: continue
			if glows.all(func(g: Array) -> bool: return g[0] != material):
				glows.append([material, _number(row.get("value", "night")), float(row.get("energy", 1.0)), INF])
	if glows.is_empty() or (glows[-1][0] as Material).resource_name != row.material: _problems.append("no material " + str(row.material))

## Gives the glowing dials their pictures again, so that the renderer binds them anew. A precaution: once (28 December
## 2026, not seen again in 50 starts) the engine drew a desk's three glowing faces without their textures from the first
## frame on ("Uniforms were never supplied for set (4)"). They are the only materials with a picture that are also
## changed as soon as they are read. The cause is not known.
func bind_again() -> void:
	for glow: Array in glows:
		var material := glow[0] as BaseMaterial3D
		for which: BaseMaterial3D.TextureParam in [BaseMaterial3D.TEXTURE_ALBEDO, BaseMaterial3D.TEXTURE_EMISSION]:
			var picture := material.get_texture(which)
			if picture != null: material.set_texture(which, picture)

func _add_screen(row: Dictionary) -> void:
	var node := _node(row) as MeshInstance3D
	var script = load(row.script) if ResourceLoader.exists(row.script) else null
	if node == null or script == null:
		if script == null: _problems.append("no screen script " + str(row.script))
		return
	var screen: Screen = script.new()
	screen.name = "Screen%d" % screens.size()
	screen.setup(row)
	add_child(screen)
	node.material_override = screen.material
	screens.append(screen)

## Seen on both layers; a cab under its own headlamps (`under_lamp`) on the cabs' alone, which no headlight lights.
func _layers() -> int: return 2 if description.get("under_lamp", false) else 3

func _finish_meshes() -> void:
	# The cab's lamps light layer 2 only; the shadow is the resting desk's, always there.
	var wear: ShaderMaterial = null
	if description.get("wear", false):
		wear = ShaderMaterial.new(); wear.shader = preload("res://game/shaders/cab_wear.gdshader")
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		mesh.layers = _layers()
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if wear == null or not _wears(mesh): continue
		# (Grime sits still on what stands still: the shader wants the place in the vehicle.)
		var own: ShaderMaterial = wear.duplicate()
		own.set_shader_parameter("to_car", Projection(_to_desk(mesh)))
		mesh.material_overlay = own

func _wears(mesh: MeshInstance3D) -> bool:
	var at: Node = mesh
	while at != model:
		for start: String in NAMED:
			if str(at.name).begins_with(start): return false
		at = at.get_parent()
	for i in mesh.mesh.get_surface_count():
		var material := mesh.get_active_material(i)
		for word: String in NO_WEAR:
			if material != null and word in material.resource_name.to_lower(): return false
	return true

func _to_desk(node: Node3D) -> Transform3D:
	var out := Transform3D.IDENTITY
	var at: Node = node
	while at != self:
		if at is Node3D: out = (at as Node3D).transform * out
		at = at.get_parent()
	return out

## What is wrong with a description: names that are not in the model or the values, moving parts that
## nothing moves and no `still` explains. For the tests; empty is right.
func problems() -> PackedStringArray:
	var out := _problems.duplicate()
	var known := {}
	for list: String in ["parts", "lamps", "screens"]:
		for row: Dictionary in description.get(list, []): known[row.node] = true
	for node_name: String in description.get("still", {}):
		if model.find_child(node_name, true, false) == null: out.append("still: no node " + node_name)
		if known.has(node_name): out.append("both moved and still: " + node_name)
		known[node_name] = true
	for node: Node in model.find_children("*", "Node3D", true, false):
		if known.has(str(node.name)): continue
		for start: String in NAMED:
			if str(node.name).begins_with(start): out.append("neither moved nor still: " + str(node.name))
	return out

## The desk as `v` has it, one frame on. `at_once`: just put in, everything in its place.
func follow(v: Values, delta: float, at_once: bool = false) -> void:
	if at_once: delta = -1.0
	for i in _names.size():
		var value: float = v.get(_names[i])
		if value == _now[i] and _busy[i] == 0 and not at_once: continue
		var changed := value != _now[i]
		_now[i] = value
		var busy := 0
		for part: Part in _parts_of[i]:
			if part.settled and not changed and not at_once: continue
			if part.follow(value, delta): written += 1
			if not part.settled: busy = 1
		_busy[i] = busy
		if not changed: continue
		for lamp: Array in lamps:
			if lamp[2] != i: continue
			var lit: bool = is_equal_approx(value, lamp[3]) if lamp[5] else value >= lamp[3]
			if lit == lamp[4]: continue
			lamp[4] = lit; written += 1
			(lamp[0] as MeshInstance3D).material_override = lamp[1] if lit else null
		for glow: Array in glows:
			if glow[1] != i or absf(glow[3] - value) < .02: continue
			glow[3] = value; written += 1
			(glow[0] as BaseMaterial3D).emission_energy_multiplier = glow[2] * value
	for screen: Screen in screens: screen.follow(v, maxf(delta, 0.0), at_once)

## The lamps lit and dark at once, for the renderer to make its programs behind the loading screen.
func lit_copies() -> Array:
	return lamps.map(func(lamp: Array) -> MeshInstance3D:
		var copy := MeshInstance3D.new()
		copy.material_override = lamp[1]; copy.layers = _layers(); copy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		copy.mesh = lamp[0].mesh
		return copy)
