extends RefCounted
## The ends of a rake. A gangway with no coach beyond it is shut by its end door
## (ICF coaches have their own; LHB and gj94 shells are given one). The last
## vehicle's rear is closed off flush with its gangway frame and carries the Indian
## Railways last-vehicle marks as photographed on running trains: a tall, narrow X
## in plain yellow paint on the closed end, the small red LV board with white
## letters low on the right, by the buffer, and the battery LED tail lamp (RDSO
## SPN 200: one flashing red lamp on an L-bracket on the last vehicle) low on the
## left. A multiple unit, a Vande Bharat or a push-pull locomotive ends in a cab:
## its own red tail lamps (the models' RedLamp / tail-lens lenses) are lit, steady,
## at the cab that trails. Drawing only: the formation and everything the
## simulation reads are as before. Called by game/ported_train_view.gd for each
## coach it builds; the view says which end is the tail (show_tail), so a rake
## whose locomotive has run round carries its marks on its other end.
const Words := preload("res://game/label_words.gd")
const Gangway := preload("res://game/gangway_connection.gd")
const NightLights := preload("res://game/train_night_lights.gd")
const LensShader := preload("res://game/shaders/tail_lamp_lens.gdshader")
const MARK := Vector2(.86, 1.22)   # the X: width and height
const MARK_STROKE := .11
const MARK_UP := 1.22              # centre of the X above the gangway floor
const BOARD := Vector2(.34, .25)
const BOARD_AT := Vector2(.95, .2) # across to the right, and up from the floor
## The LED flasher: across to the left and up from the floor (its lens centre).
const FLASHER_AT := Vector2(-.95, .28)
const FLASHER_LENS := .115
## Built-in red tail lamps of the cab vehicles, model metres (tools/measure_tail_lamps.gd):
## model end (-1 front, +1 rear) -> lens centres; every lens faces out of that end.
const BUILT_IN_TAIL := {
	"vb_dtc": {-1: [Vector3(-1.25, 1.91, -11.636), Vector3(1.25, 1.91, -11.636)]},
	"ab2_wap5": {-1: [Vector3(-1.02, 1.84, -9.229), Vector3(1.02, 1.84, -9.229)], 1: [Vector3(-1.22, 2.12, 8.505), Vector3(1.22, 2.12, 8.505)]},
	"ir_wap4": {-1: [Vector3(-1.12, 2.36, -8.8), Vector3(1.12, 2.36, -8.8)], 1: [Vector3(-1.12, 2.36, 8.8), Vector3(1.12, 2.36, 8.8)]},
	"ir_wap5": {-1: [Vector3(-1.3, 2.17, -8.478), Vector3(1.3, 2.17, -8.478)], 1: [Vector3(-1.3, 2.17, 8.478), Vector3(1.3, 2.17, 8.478)]},
	"ir_wdp4d": {-1: [Vector3(-1.1, 2.49, -10.629), Vector3(1.1, 2.49, -10.629)], 1: [Vector3(-1.1, 2.49, 10.629), Vector3(1.1, 2.49, 10.629)]},
	"ir_emu_dmc": {-1: [Vector3(-1.02, 1.75, -10.396), Vector3(1.18, 1.75, -10.396)]},
	"ir_chn_dmc": {-1: [Vector3(0, 1.50, -10.387)]},
	"ir_memu_dmc": {-1: [Vector3(-1.02, 1.75, -10.701), Vector3(1.18, 1.75, -10.701)]},
	"ir_demu_dpc": {-1: [Vector3(-1.02, 1.75, -10.701), Vector3(1.18, 1.75, -10.701)]},
}
static var _paint := {}

## By family, in carriage metres from the middle of the car: the outer face of the
## end door (face), its half width, whether the model draws that door itself (own);
## the end wall (wall) and the front of the gangway frame (front); the frame's half
## width and height; and the colour of the end.
static func end_door(model: String) -> Dictionary:
	if model.begins_with("icf_"):
		return {face = 10.503, half = .44, own = true, wall = 10.67, front = 11.0, frame = Vector2(.6, 2.3), colour = Color("2d5a9c")}
	if model.begins_with("lhb_"):
		return {face = 11.66, half = .52, own = false, wall = 11.77, front = 11.98, frame = Vector2(.6, 2.3), colour = Color("d8dbde")}
	if model.begins_with("vb_"):return {}
	return {face = 11.2, half = .52, own = false, wall = 11.58, front = 11.75, frame = Vector2(.66, 2.35), colour = Color("44474c")}

## The model end (+1 or -1) at the tail of the formation, or 0 if this car is not last.
static func tail_end(formation: Array, index: int) -> int:
	if index != formation.size() - 1:return 0
	return -1 if formation[index].reverse else 1

## The free gangway ends of a car: [{end, tail}] with tail true on the last vehicle's rear.
static func free_ends(model: String, formation: Array, index: int) -> Array:
	var profile: Dictionary = Gangway.load_profiles().get(model, {})
	if profile.is_empty() or end_door(model).is_empty():return []
	var connected := Gangway.connected_ends(formation, index)
	var tail := tail_end(formation, index)
	var out := []
	for end in profile.gangway_ends:
		if end in connected:continue
		out.append({end = int(end), tail = int(end) == tail})
	return out

## The cab ends of a car with its own red tail lamps that can trail the train: the
## formation's outer ends only (a cab coupled to another cab inside a unit never does).
static func cab_tail_ends(model: String, formation: Array, index: int) -> Array:
	if not BUILT_IN_TAIL.has(model):return []
	var out := []
	for end: int in BUILT_IN_TAIL[model]:
		# Model end -> formation side: +1 is the rear of the formation unless the car is turned.
		var towards: int = end * (-1 if formation[index].reverse else 1)
		if (towards < 0 and index == 0) or (towards > 0 and index == formation.size() - 1):out.append(end)
	return out

## Shuts and marks the car's free ends and readies the tail lamps of its outer cab ends.
## Returns the nodes shown as built (the tail as the formation stands); the alternates for
## a reversed rake are made too, hidden, and show_tail() swaps them.
static func dress(model: Node3D, key: String, formation: Array, index: int) -> Array:
	var made := []
	var ends := free_ends(key, formation, index)
	if not ends.is_empty():
		var profile: Dictionary = Gangway.load_profiles()[key]
		var door := end_door(key)
		for item in ends:
			# The marks, for when this end trails; the shut door, for when it does not.
			# Named for how the formation stands; the alternates for a reversed rake apart.
			var marks := _end_base(model, "TailMarks" if item.tail else "TailMarksAlt", item.end, float(profile.gangway_floor))
			_closed_end(marks, door)
			_mark(marks, float(door.front))
			_board(marks, float(door.wall))
			_flasher(marks, float(door.wall))
			marks.visible = item.tail
			if item.tail:made.append(marks)
			if not door.own:
				var shut := _end_base(model, "ClosedEndAlt" if item.tail else "ClosedEnd", item.end, float(profile.gangway_floor))
				_door_panel(shut, float(door.face), float(door.half))
				shut.visible = not item.tail
				if not item.tail:made.append(shut)
	for end in cab_tail_ends(key, formation, index):
		var lamps := Node3D.new()
		lamps.name = "CabTailLamps"
		lamps.set_meta("tail_end", end)
		lamps.set_meta("tail_kind", "lamps")
		model.add_child(lamps)
		for at: Vector3 in BUILT_IN_TAIL[key][end]:
			_lens(lamps, at + Vector3(0, 0, end * .012), end, .1, false)
			NightLights.tail_glare(lamps, at + Vector3(0, 0, end * .03), end, false, .42)
		lamps.visible = end == tail_end(formation, index)
		if lamps.visible:made.append(lamps)
	return made

## Which end of this car trails the train (-1, +1), or 0 when it is not the last
## vehicle: the marks or the cab's tail lamps go there and nowhere else. False when the
## car has nothing to show at that end (the view then lights its plain tail glare).
static func show_tail(model: Node3D, end: int) -> bool:
	var shown := false
	for node: Node in model.get_children():
		if not node.has_meta("tail_end"):continue
		var here: bool = int(node.get_meta("tail_end")) == end
		if str(node.get_meta("tail_kind", "")) == "shut":node.visible = not here
		else:
			node.visible = here
			shown = shown or here
	return shown

## Local +z points out of the car; z is measured from the car's middle.
static func _end_base(model: Node3D, label: String, end: int, floor_height: float) -> Node3D:
	var base := Node3D.new()
	base.name = label
	base.set_meta("tail_end", end)
	base.set_meta("tail_kind", "shut" if label.begins_with("ClosedEnd") else "marks")
	model.add_child(base)
	base.position = Vector3(0, floor_height, 0)
	base.rotation.y = 0.0 if end > 0 else PI
	return base

static func _material(name: String, color: Color, rough: float, metal: float = 0.0) -> StandardMaterial3D:
	if not _paint.has(name):
		var m := StandardMaterial3D.new()
		m.albedo_color = color;m.roughness = rough;m.metallic = metal
		_paint[name] = m
	return _paint[name]

static func _box(parent: Node3D, size: Vector3, at: Vector3, material: Material, roll: float = 0.0) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new();box.size = size
	mesh.mesh = box;mesh.position = at;mesh.rotation.z = roll
	mesh.material_override = material
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh.visibility_range_end = 300
	parent.add_child(mesh)
	return mesh

## A steel end door with its window, filling the gangway opening (an end next to
## the engine).
static func _door_panel(base: Node3D, face: float, half: float) -> void:
	var steel := _material("steel", Color("7c8288"), .5, .45)
	var glass := _material("glass", Color("1d2a30"), .15, .3)
	var rubber := _material("rubber", Color("1a1a1a"), .9)
	_box(base, Vector3(half * 2.0 + .08, 2.08, .03), Vector3(0, 1.02, face - .03), rubber)
	_box(base, Vector3(half * 2.0, 2.0, .04), Vector3(0, 1.0, face - .01), steel)
	_box(base, Vector3(.46, .52, .01), Vector3(0, 1.52, face + .012), glass)

## The last vehicle's rear: the gangway is closed off flush with its frame, in the
## colour of the end, so the end reads as one closed wall.
static func _closed_end(base: Node3D, door: Dictionary) -> void:
	var paint := _material("end_" + str(door.colour.to_html()), door.colour, .55, .15)
	var depth: float = float(door.front) - float(door.wall) + .02
	var frame: Vector2 = door.frame
	_box(base, Vector3(frame.x * 2.0, frame.y, depth), Vector3(0, frame.y * .5 - .05, float(door.front) - depth * .5 + .01), paint)

## The X, in plain yellow paint on the closed end.
static func _mark(base: Node3D, front: float) -> void:
	var yellow := _material("yellow", Color("f0b81c"), .55)
	var lean := atan2(MARK.x, MARK.y)
	var length := MARK.length()
	for roll in [lean, -lean]:
		_box(base, Vector3(MARK_STROKE, length, .006), Vector3(0, MARK_UP, front + .015), yellow, roll)

## The LV board: black letters on yellow (the board as Indian Railways describe it; the
## red one with white letters drawn before was lost on the red ends of LHB and gj94
## stock), with a black edge, low on the right of the end wall.
static func _board(base: Node3D, wall: float) -> void:
	var yellow := _material("board_yellow", Color("f2c418"), .5)
	var edge := _material("board_edge", Color("151515"), .7)
	var at := Vector3(BOARD_AT.x, BOARD_AT.y, wall + .03)
	_box(base, Vector3(BOARD.x + .03, BOARD.y + .03, .012), at + Vector3(0, 0, -.004), edge)
	_box(base, Vector3(BOARD.x, BOARD.y, .015), at, yellow)
	var label := Label3D.new()
	Words.put(label,&"text","LV")
	Words.put(label,&"font_size",112)
	Words.put(label,&"pixel_size",.0017)
	Words.put(label,&"modulate",Color("111111"))
	Words.put(label,&"outline_size",0)
	label.position = at + Vector3(0, 0, .009)
	Words.put(label,&"double_sided",false)
	Words.put(label,&"shaded",true)
	label.visibility_range_end = 150
	label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	base.add_child(label)

## The battery LED tail lamp hung on its L-bracket, low on the left of the end wall: a
## dark grey case with a round red lens that flashes about once a second, day and night
## (its glare carries it at night; by day the lit LEDs show on the lens).
static func _flasher(base: Node3D, wall: float) -> void:
	var case := _material("flasher_case", Color("2a2c2e"), .6, .2)
	var bracket := _material("flasher_bracket", Color("3a3836"), .7, .5)
	var at := Vector3(FLASHER_AT.x, FLASHER_AT.y, wall)
	_box(base, Vector3(.05, .26, .012), at + Vector3(0, -.03, .006), bracket)       # the bracket on the wall
	_box(base, Vector3(.17, .20, .10), at + Vector3(0, 0, .062), case)              # the lamp case
	_lens(base, at + Vector3(0, 0, .113), 1, FLASHER_LENS, true)
	NightLights.tail_glare(base, at + Vector3(0, 0, .14), 1, true, .6)

## A red lens facing out of `end` (+1: local +z): lit LEDs, flashing or steady.
static func _lens(parent: Node3D, at: Vector3, end: int, size: float, flashing: bool) -> void:
	var lens := MeshInstance3D.new()
	lens.name = "TailLens"
	var quad := QuadMesh.new();quad.size = Vector2(size, size)
	lens.mesh = quad
	lens.position = at
	if end < 0:lens.rotation.y = PI   # QuadMesh faces +z
	lens.material_override = lens_material(flashing)
	lens.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lens.visibility_range_end = 900
	parent.add_child(lens)

static func lens_material(flashing: bool) -> ShaderMaterial:
	var key := "lens_flash" if flashing else "lens_steady"
	if not _paint.has(key):
		var m := ShaderMaterial.new()
		m.shader = LensShader
		m.set_shader_parameter("flashing", flashing)
		_paint[key] = m
	return _paint[key]
