extends RefCounted
## A plain desk made in code, with one of each kind of part, for the tests of game/cab/ and for
## trying the shared system before a class has its model. `use()` gives it to a vehicle.
const Classes := preload("res://game/cab/classes.gd")
const DESK := {
	model = "res://tests/cab_stand_in.gd",
	parts = [
		{node = "Needle_speed", value = "speed_kmh", axis = Vector3(0, 0, 1), map = [[0, 120.0], [90, 0.0], [180, -120.0]], time = .15},
		{node = "Handle_power", value = "power_order", axis = Vector3(1, 0, 0), map = [[0, 0.0], [1, -40.0]], time = .12},
		{node = "Handle_brake", value = "brake_order", axis = Vector3(0, 1, 0), map = [[0, 0.0], [1, 90.0]], time = .12},
		{node = "Needle_brake", value = "brake", axis = Vector3(0, 0, 1), map = [[0, 0.0], [1, -270.0]], time = .2},
		{node = "Switch_reverser", value = "reverser", axis = Vector3(0, 1, 0), map = [[-1, 45.0], [0, 0.0], [1, -45.0]], time = .1},
		{node = "Button_horn", value = "horn", slide = Vector3(0, -.004, 0), time = .05},
	],
	lamps = [{node = "Lamp_emergency", value = "emergency", colour = Color("ff2a1c")}],
	glow = [{material = "stand_in_glow", value = "night", energy = 1.2}],
	screens = [{node = "Screen_main", script = "res://tests/cab_stand_in_screen.gd", pixels = Vector2i(256, 192), every = .2}],
	still = {"Needle_pipe" = "brake pipe pressure is not simulated"},
}

static func use(key: String) -> void: Classes.given[key] = DESK
static func done() -> void: Classes.given.clear()

static func build() -> Node3D:
	var top := Node3D.new()
	var grey := StandardMaterial3D.new(); grey.albedo_color = Color(.6, .62, .62)
	var white := StandardMaterial3D.new(); white.albedo_color = Color.WHITE
	var glow := StandardMaterial3D.new(); glow.resource_name = "stand_in_glow"; glow.emission_enabled = true; glow.emission = Color(.7, 1, .8)
	_box(top, "Table", Vector3(-.8, 2.2, -9.0), Vector3(1.4, .04, .5), grey)
	_box(top, "Dial_face", Vector3(-.8, 2.6, -9.2), Vector3(.2, .2, .01), glow)
	for row: Array in [["Needle_speed", Vector3(-.8, 2.6, -9.19), Vector3(.01, .16, .004)], ["Needle_brake", Vector3(-1.1, 2.6, -9.19), Vector3(.01, .1, .004)],
			["Needle_pipe", Vector3(-1.3, 2.6, -9.19), Vector3(.01, .1, .004)], ["Handle_power", Vector3(-.5, 2.3, -9.0), Vector3(.03, .2, .03)],
			["Handle_brake", Vector3(-1.2, 2.25, -9.0), Vector3(.2, .03, .03)], ["Switch_reverser", Vector3(-.65, 2.25, -9.0), Vector3(.1, .03, .02)],
			["Button_horn", Vector3(-.4, 2.23, -8.9), Vector3(.03, .02, .03)], ["Lamp_emergency", Vector3(-.4, 2.6, -9.2), Vector3(.03, .03, .01)]]:
		_box(top, row[0], row[1], row[2], white)
	var screen := MeshInstance3D.new(); screen.name = "Screen_main"
	var quad := QuadMesh.new(); quad.size = Vector2(.24, .18); screen.mesh = quad; screen.position = Vector3(-.1, 2.55, -9.15)
	top.add_child(screen)
	return top

static func _box(top: Node3D, part: String, at: Vector3, size: Vector3, material: Material) -> void:
	var node := MeshInstance3D.new(); node.name = part
	var box := BoxMesh.new(); box.size = size; box.material = material
	node.mesh = box; node.position = at
	top.add_child(node)
