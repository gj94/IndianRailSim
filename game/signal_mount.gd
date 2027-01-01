extends RefCounted
## What carries a signal's head, as game/signal_post_place.gd sited it (docs/signal-siting.md):
##   - a post: plinth, post and the head with its rear ladder (game/signal_asset.gd);
##   - a hung head (gantry, bracket): the head without a ladder, on two hangers up to the beam;
##   - a right-hand signal's arrow marker under its head, pointing to its line (IRSEM 2021
##     para 7.1.5(c); drawing 19-D10 sheet 8: a red retro-reflective plate with a white arrow,
##     275 x 130 mm, drawn 1.8 times that, as wide as the game's number plate);
##   - on a gantry's lead signal and on a bracket: the structure, lattice uprights on concrete
##     blocks and a lattice beam with a walkway, its underside 7.6 m over rail, behind the heads.
## The node faces the approaching train: local -Z towards it, local +X to the driver's left
## (game/world_view.gd builds it with Basis.looking_at(-forward)), y up from the graph's track
## reference (the rail top is 0.5 m above it).
const Words := preload("res://game/label_words.gd")
const SignalAsset := preload("res://game/signal_asset.gd")
const Place := preload("res://game/signal_post_place.gd")
const PlateShader := preload("res://game/shaders/speed_board_plate.gdshader")
const STEEL := Color("a3a7a3")          # galvanised steel
const CONCRETE := Color("8e8a82")
const ARROW_SIZE := Vector2(.5, .236)   # drawing 19-D10's 275 x 130 mm at the number plate's width
const POST_TOP := 5.6                   # a post's top over the track reference, with no lift
const HEAD_FOOT := 4.535                # the backplate's foot (signal_asset.gd: 5.6 - 2.13 / 2)
const HEAD_TOP := 6.665
const HANGER_Z := .26                   # hangers behind the backplate, into the beam's front chord

static var _plinth: BoxMesh
static var _posts := {}
static var _hangers := {}
static var _arrow: ArrayMesh
static var _steel: StandardMaterial3D
static var _concrete: StandardMaterial3D

static func _prepare() -> void:
	if _plinth != null: return
	_plinth = BoxMesh.new(); _plinth.size = Vector3(.6, .4, .6)
	_steel = StandardMaterial3D.new(); _steel.albedo_color = Color.WHITE; _steel.vertex_color_use_as_albedo = true
	_steel.vertex_color_is_srgb = true; _steel.metallic = .5; _steel.roughness = .55
	_concrete = StandardMaterial3D.new(); _concrete.albedo_color = Color.WHITE; _concrete.vertex_color_use_as_albedo = true
	_concrete.vertex_color_is_srgb = true; _concrete.roughness = .92
	preload("res://game/weather_soak.gd").add(_steel, .5); preload("res://game/weather_soak.gd").add(_concrete, .65)
	# The arrow marker: red sheeting, the white arrow pointing to local +X (the driver's left:
	# a right-hand signal's line). The speed boards' retro-reflective sheeting, not grown at night.
	var plate := SurfaceTool.new(); plate.begin(Mesh.PRIMITIVE_TRIANGLES)
	SignalAsset.box(plate, Vector3(ARROW_SIZE.x, ARROW_SIZE.y, .025), Vector3.ZERO, Color.WHITE)
	var arrow := SurfaceTool.new(); arrow.begin(Mesh.PRIMITIVE_TRIANGLES)
	var k := ARROW_SIZE.x / .275   # metres per drawing metre
	var tip := Vector3((.265 - .1375) * k, 0, -.016)
	var shaft := Vector3((.255 - .012) * k, .035 * k, .006)
	SignalAsset.box(arrow, shaft, Vector3((.010 - .1375) * k + shaft.x * .5, 0, -.016), Color.WHITE)
	for sign: float in [1.0, -1.0]:
		# The head's two bars, swept back 30 degrees from the tip, 25 mm wide (drawing 19-D10).
		var bar := Vector3(.092 * k, .025 * k, .006)
		var angle := sign * deg_to_rad(30.0)
		var along := Vector3(-cos(angle), -sin(angle), 0) * (bar.x * .5 - .006 * k)
		var b := BoxMesh.new(); b.size = bar
		SignalAsset.shape(arrow, b, Transform3D(Basis(Vector3.BACK, angle), tip + along), Color.WHITE)
	_arrow = plate.commit()
	arrow.commit(_arrow)
	for i in 2:
		var m := ShaderMaterial.new(); m.shader = PlateShader
		m.set_shader_parameter("plate_color", Color("c8150f") if i == 0 else Color("f2f1ec"))
		m.set_shader_parameter("plate_roughness", .4)
		m.set_shader_parameter("max_grow", 1.0)
		_arrow.surface_set_material(i, m)

static func _post_mesh(height: float) -> BoxMesh:
	var key := snappedf(height, .01)
	if not _posts.has(key):
		var m := BoxMesh.new(); m.size = Vector3(.16, height, .16); _posts[key] = m
	return _posts[key]

## The head's lift for a placement (a post's normal head: 0).
static func lift(place: Dictionary) -> float:
	return float(place.get("lift", 0.0))

## Where the number plate goes: on the post, or under a hung head.
static func plate_y(place: Dictionary) -> float:
	return 3.8 if place.get("post", true) else HEAD_FOOT + lift(place) - .17

## Builds the post or hangers, the head, the arrow and any structure under `node`. Returns the
## head's lamps (signal_asset.gd apply()). `post_material`/`plinth_material`: the view's own
## (null: plain). `automatic`: the signal carries the "A" marker on its post (its arrow, if
## any, then goes under the number plate). `name`: the signal's id, on its number plate.
static func build(node: Node3D, place: Dictionary, post_material: Material = null, plinth_material: Material = null, automatic: bool = false, name: String = "") -> Array:
	_prepare()
	var up := lift(place)
	var on_post: bool = place.get("post", true)
	if on_post:
		var plinth := MeshInstance3D.new(); plinth.mesh = _plinth; plinth.position.y = .2
		plinth.material_override = plinth_material; node.add_child(plinth)
		var post := MeshInstance3D.new(); post.mesh = _post_mesh(5.4 + up); post.position.y = .2 + (5.4 + up) * .5
		post.material_override = post_material; node.add_child(post)
	var lamps := SignalAsset.build(node, up, on_post)
	if not on_post:
		var hangers := MeshInstance3D.new(); hangers.mesh = _hanger_mesh(Place.BEAM_SOFFIT - (HEAD_TOP + up))
		hangers.position.y = HEAD_TOP + up; hangers.material_override = _steel; node.add_child(hangers)
	_number_plate(node, plate_y(place), name)
	var lowest := plate_y(place) - .23 * .5
	if float(place.get("arrow", 0.0)) != 0.0:
		var arrow := MeshInstance3D.new(); arrow.mesh = _arrow
		var y := HEAD_FOOT + up - ARROW_SIZE.y * .5 - .06
		if (on_post and automatic) or not on_post: y = plate_y(place) - .23 * .5 - ARROW_SIZE.y * .5 - .04
		arrow.position = Vector3(0, y, -.1)
		if float(place.arrow) < 0.0: arrow.rotation.z = PI
		node.add_child(arrow)
		lowest = minf(lowest, y - ARROW_SIZE.y * .5)
	if not on_post:
		# A strap down from the hung head's foot carries its number plate (and arrow).
		var strap := MeshInstance3D.new(); var box := BoxMesh.new()
		box.size = Vector3(.08, HEAD_FOOT + up - lowest + .02, .04); strap.mesh = box
		strap.position = Vector3(0, (HEAD_FOOT + up + lowest) * .5, -.06); strap.material_override = post_material
		node.add_child(strap)
	if place.has("structure"): node.add_child(structure(place.structure))
	return lamps

## The signal's number plate, black on white (IRSEM 19.2.2), readable up close without a
## HUD marker.
static var _plate_box: BoxMesh
static var _plate_material: StandardMaterial3D
static func _number_plate(node: Node3D, y: float, name: String) -> void:
	if _plate_box == null:
		_plate_box = BoxMesh.new(); _plate_box.size = Vector3(.5, .23, .05)
		_plate_material = StandardMaterial3D.new(); _plate_material.albedo_color = Color("e2dfcf"); _plate_material.roughness = .85
		preload("res://game/weather_soak.gd").add(_plate_material, .2)
	var plate := MeshInstance3D.new(); plate.mesh = _plate_box; plate.material_override = _plate_material
	plate.position = Vector3(0, y, -.13); node.add_child(plate)
	var label := Label3D.new()
	Words.put(label,&"text",name); Words.put(label,&"font_size",48); Words.put(label,&"pixel_size",.002)
	Words.put(label,&"modulate",Color("151b1b")); Words.put(label,&"outline_size",0)
	label.rotation.y = PI; label.position = Vector3(0, y, -.16)
	node.add_child(label)

## Two flat hangers from a hung head's top up to the beam, `length` metres.
static func _hanger_mesh(length: float) -> ArrayMesh:
	var key := snappedf(length, .01)
	if not _hangers.has(key):
		var batch := SurfaceTool.new(); batch.begin(Mesh.PRIMITIVE_TRIANGLES)
		for x: float in [-.3, .3]:
			SignalAsset.box(batch, Vector3(.08, length + .1, .025), Vector3(x, length * .5, HANGER_Z), STEEL)
		# The flat the head is bolted to, across its back.
		SignalAsset.box(batch, Vector3(.7, .08, .06), Vector3(0, .04, HANGER_Z - .02), STEEL)
		_hangers[key] = batch.commit()
	return _hangers[key]

## A gantry's or bracket's structure (`s`: {kind, uprights, from, to}, metres to the left of
## the node across the road): one mesh of two surfaces, galvanised steel and concrete.
static func structure(s: Dictionary) -> MeshInstance3D:
	_prepare()
	var steel := SurfaceTool.new(); steel.begin(Mesh.PRIMITIVE_TRIANGLES)
	var concrete := SurfaceTool.new(); concrete.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lo := Place.BEAM_SOFFIT; var hi := Place.BEAM_SOFFIT + Place.BEAM_DEPTH
	var front := Place.BEAM_FRONT + .05; var back := Place.BEAM_BACK - .05
	var mid := (front + back) * .5
	var x0: float = s.from; var x1: float = s.to
	var bracket: bool = s.kind == "bracket"
	var uprights: Array = s.uprights
	# Uprights: four corner angles laced on every face, on a concrete block.
	for u: float in uprights:
		var top := hi + (1.2 if bracket else 0.0)
		for cx: float in [-.16, .16]:
			for cz: float in [front, back]:
				SignalAsset.box(steel, Vector3(.07, top + 1.0, .07), Vector3(u + cx, (top - 1.0) * .5, cz), STEEL)
		var y := .9
		while y < top - .3:
			for cz: float in [front, back]: SignalAsset.box(steel, Vector3(.32, .05, .03), Vector3(u, y, cz), STEEL)
			for cx: float in [-.16, .16]: SignalAsset.box(steel, Vector3(.03, .05, back - front), Vector3(u + cx, y + .45, mid), STEEL)
			y += .9
		SignalAsset.box(concrete, Vector3(.9, 1.6, back - front + .5), Vector3(u, -.2, mid), CONCRETE)
		# Knee braces from the upright to the beam's bottom chord, on both faces.
		for dir: float in [1.0, -1.0]:
			var reach := 1.4
			if (u + dir * reach > x1 + .01) or (u + dir * reach < x0 - .01): continue
			for cz: float in [front, back]: _bar(steel, Vector3(u + dir * .16, lo - 1.4, cz), Vector3(u + dir * reach, lo, cz), .06)
	# The beam: four chords, verticals and diagonals on both faces, cross members, a walkway
	# grating on top with a hand rail on the far side.
	var a := x0 - .25; var b := x1 + .25
	for cy: float in [lo + .05, hi - .05]:
		for cz: float in [front, back]:
			SignalAsset.box(steel, Vector3(b - a, .1, .1), Vector3((a + b) * .5, cy, cz), STEEL)
	var bays := maxi(1, ceili((b - a) / 1.5))
	var step := (b - a) / bays
	for i in bays + 1:
		var x := a + i * step
		for cz: float in [front, back]: SignalAsset.box(steel, Vector3(.06, hi - lo - .1, .06), Vector3(x, (lo + hi) * .5, cz), STEEL)
		for cy: float in [lo + .05, hi - .05]: SignalAsset.box(steel, Vector3(.06, .06, back - front), Vector3(x, cy, mid), STEEL)
		if i < bays:
			var up := i % 2 == 0
			for cz: float in [front, back]:
				_bar(steel, Vector3(x, lo + .05 if up else hi - .05, cz), Vector3(x + step, hi - .05 if up else lo + .05, cz), .05)
	SignalAsset.box(steel, Vector3(b - a, .03, back - front + .2), Vector3((a + b) * .5, hi + .015, mid), Color("8d918e"))
	var post := a
	while post <= b + .01:
		SignalAsset.box(steel, Vector3(.04, 1.0, .04), Vector3(post, hi + .5, back + .08), STEEL)
		post += 1.5
	for ry: float in [hi + .55, hi + 1.0]: SignalAsset.box(steel, Vector3(b - a, .04, .04), Vector3((a + b) * .5, ry, back + .08), STEEL)
	if bracket:
		# A cantilever: a tie from the upright's top to the beam's far end.
		var u: float = uprights[0]
		var far := x0 if absf(x0 - u) > absf(x1 - u) else x1
		for cz: float in [front, back]: _bar(steel, Vector3(u, hi + 1.15, cz), Vector3(far, hi, cz), .05)
	var mesh := steel.commit()
	concrete.commit(mesh)
	mesh.surface_set_material(0, _steel)
	mesh.surface_set_material(1, _concrete)
	var node := MeshInstance3D.new(); node.mesh = mesh; node.name = "SignalStructure"
	return node

## A square bar of `width` from `a` to `b`.
static func _bar(batch: SurfaceTool, a: Vector3, b: Vector3, width: float) -> void:
	var d := b - a
	var length := d.length()
	if length < .01: return
	var y := d / length
	var x := y.cross(Vector3.BACK if absf(y.z) < .9 else Vector3.RIGHT).normalized()
	var z := x.cross(y).normalized()
	var m := BoxMesh.new(); m.size = Vector3(width, length, width)
	SignalAsset.shape(batch, m, Transform3D(Basis(x, y, z), (a + b) * .5), STEEL)
