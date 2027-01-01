extends RefCounted
## The working cab of the Chennai suburban EMU (game/cab/chn_emu.gd, docs/cabs/chn_emu.md) on a train of the game.
const Works := preload("res://game/cab/works.gd")
const Classes := preload("res://game/cab/classes.gd")
const PortedFleet := preload("res://sim/layouts/ported_fleet.gd")
const View := preload("res://game/ported_train_view.gd")
const WeatherState := preload("res://game/weather_state.gd")
const Shared := preload("res://tests/test_cab_works.gd")
const LONG := 100.0  # seconds: every part has arrived

var _top: Node3D

func _game() -> Array:
	if _top == null:
		_top = Node3D.new(); (Engine.get_main_loop() as SceneTree).root.add_child(_top)
	var world: RailWorld = PortedFleet.build("emu_chn")
	var train: Train = world.trains.values()[0]
	train.automatic = false
	var view = View.new()
	view.build(train, world.graph, _top, null)
	view.set_cab_view(true)
	var game := Shared.Game.new()
	game.tv = view; game.train = train; game.world = world
	var works := Works.new()
	works.game = game
	_top.add_child(works)
	works.set_process(false)
	works._process(LONG); works._process(LONG)
	return [game, works]

func _done(said) -> Variant:
	WeatherState.wiper_mode = "off"
	if _top != null: _top.free()
	_top = null
	return said

func _turned(works, name_: String) -> float:
	for part in works.desk.parts:
		if part.node.name == name_: return part.turned
	return NAN

func _near(a: float, b: float) -> bool: return absf(a - b) < .05

func _lit(works, name_: String) -> bool:
	for lamp: Array in works.desk.lamps:
		if lamp[0].name == name_: return lamp[4]
	return false

func test_the_description_fits_the_model():
	var works = _game()[1]
	if works.desk == null: return _done("no desk")
	return _done(true if works.desk.key == "ir_chn_dmc" and works.desk.problems().is_empty() else "%s %s" % [works.desk.key, works.desk.problems()])

## A cab of gauges and levers: nothing in it is a screen, in the working room or in the one at rest.
func test_there_are_no_screens():
	var works = _game()[1]
	if works.desk == null: return _done("no desk")
	if not works.desk.screens.is_empty() or not works.desk.model.find_children("Screen_*", "", true, false).is_empty(): return _done("a screen on the working desk")
	var car := (load("res://assets/models/ported/ir_chn_dmc.glb") as PackedScene).instantiate()
	var bad := ""
	for mesh: MeshInstance3D in car.find_children("*", "MeshInstance3D", true, false):
		for i in mesh.mesh.get_surface_count():
			var paint := mesh.mesh.surface_get_material(i)
			if paint != null and ("Screen" in paint.resource_name or "Display" in paint.resource_name): bad = "%s in %s" % [paint.resource_name, mesh.name]
	car.free()
	return _done(true if bad == "" else bad)

## The recorder is even, 2 degrees for a km/h. The controller stands only at OFF, SHUNT, HALF or FULL.
func test_the_needle_and_the_controller():
	var made := _game()
	var game = made[0]; var works = made[1]
	for row: Array in [[0.0, 0.0, 0.0, 0], [20.0, .1, -40.0, 1], [50.0, .6, -100.0, 2], [100.0, 1.0, -200.0, 3], [120.0, 0.0, -240.0, 0], [140.0, -.5, -240.0, 0]]:
		game.train.speed = row[0] / 3.6; game.train.controller = row[1]
		works._process(LONG); works._process(LONG)
		var got := [_turned(works, "Needle_speed"), _turned(works, "Handle_master")]
		if absf(got[0] - row[2]) > .1 or not _near(got[1], row[3] * 30.0): return _done("at %s: %s" % [row, got])
	return _done(true)

## Let go only at a stand without power; pressed down the knob is lower. It turns with the controller, to the right for power.
func test_the_dead_mans_handle():
	var made := _game()
	var game = made[0]; var works = made[1]
	var arm := works.desk.model.find_child("Handle_grip", true, false) as Node3D
	var knob := func() -> Vector3: return works.desk.global_transform.affine_inverse() * arm.global_transform * Vector3(0, .158, .05)
	game.train.speed = 0.0; game.train.controller = 0.0
	works._process(LONG); works._process(LONG)
	var free: Vector3 = knob.call()
	if not _near(_turned(works, "Handle_grip"), 0.0): return _done("held at a stand: %s" % _turned(works, "Handle_grip"))
	game.train.speed = 10.0
	works._process(LONG); works._process(LONG)
	var held: Vector3 = knob.call()
	if not _near(_turned(works, "Handle_grip"), -30.0) or held.y > free.y - .05: return _done("not pressed down while it moves: %s to %s" % [free, held])
	game.train.controller = 1.0
	works._process(LONG); works._process(LONG)
	var full: Vector3 = knob.call()
	return _done(true if full.x > held.x + .10 and absf(full.y - held.y) < .005 else "FULL is not to the right of OFF: %s, %s" % [held, full])

func test_the_brake_handle_and_its_lamp():
	var made := _game()
	var game = made[0]; var works = made[1]
	for row: Array in [[.8, 0.0, false], [-.5, 22.5, true], [-1.0, 45.0, true], [0.0, 0.0, false]]:
		game.train.controller = row[0]
		works._process(LONG); works._process(LONG)
		if absf(_turned(works, "Handle_brake") - row[1]) > .1 or _lit(works, "Lamp_ep") != row[2]: return _done("at %s: %s, lamp %s" % [row, _turned(works, "Handle_brake"), _lit(works, "Lamp_ep")])
	game.train.controller = 1.0; game.train.emergency = true
	works._process(LONG); works._process(LONG)
	return _done(true if _near(_turned(works, "Handle_brake"), 125.0) and _near(_turned(works, "Handle_master"), 0.0) else "EMERGENCY: brake %s, controller %s" % [_turned(works, "Handle_brake"), _turned(works, "Handle_master")])

func test_the_switches_and_the_wiper_valve():
	var works = _game()[1]
	if not _near(_turned(works, "Handle_reverser"), -45.0): return _done("the reverser of the cab in use: %s" % _turned(works, "Handle_reverser"))
	for row: Array in [["off", 0.0], ["intermittent", -40.0], ["slow", -80.0], ["fast", -120.0]]:
		WeatherState.wiper_mode = row[0]
		works._process(LONG); works._process(LONG)
		if not _near(_turned(works, "Handle_wiper"), row[1]): return _done("the wiper valve at %s: %s" % [row, _turned(works, "Handle_wiper")])
	return _done(true)

## What the desk does with each value itself: the horn's pedal goes down in front, the cab light's switch over, the head light round.
func test_the_pedal_and_the_lights():
	var works = _game()[1]
	var row := {}
	for part: Dictionary in works.desk.description.parts: row[part.node] = part
	for want: Array in [["Button_horn", "horn"], ["Switch_cab_light", "cab_lamp"], ["Switch_headlight", "headlight"]]:
		if not row.has(want[0]) or row[want[0]].value != want[1]: return _done("%s does not follow %s" % want)
	var pedal := works.desk.model.find_child("Button_horn", true, false) as Node3D
	var toe := pedal.transform * Vector3(0, .12, .01)
	var down := pedal.transform * (Basis(Vector3(1, 0, 0), deg_to_rad(row.Button_horn.map[1][1])) * Vector3(0, .12, .01))
	return _done(true if down.y < toe.y - .01 and down.y > 1.226 else "the pedal goes from %s to %s" % [toe, down])

## A cab at each end: the last car's leads the other way, its room turned about. The recorder is at the driver's left, turned to them.
func test_both_ends():
	var made := _game()
	var game = made[0]; var works = made[1]
	for end: int in [1, 2]:
		game.train.cab_end = end
		works._process(LONG); works._process(LONG)
		if works.desk == null or works.desk.get_parent() != game.tv.cars[0 if end == 1 else -1]: return _done("end %d: the desk is not in its car" % end)
		var eye: Transform3D = game.tv.cab_transform()
		var here: Transform3D = works.desk.global_transform.affine_inverse() * eye
		if here.origin.distance_to(Classes.desk("ir_chn_dmc").eye) > .02: return _done("end %d: the driver sits at %s of the room" % [end, here.origin])
		var needle := works.desk.model.find_child("Needle_speed", true, false) as Node3D
		var at: Vector3 = eye.affine_inverse() * needle.global_position
		if at.z > -.4 or at.z < -1.0 or at.x > -.4 or at.x < -.9 or absf(at.y) > .35: return _done("end %d: the dial is at %s of the driver" % [end, at])
		if (needle.global_basis.z.normalized()).dot((eye.origin - needle.global_position).normalized()) < .9: return _done("end %d: the dial looks away" % end)
	return _done(true)

## The room stays inside its shell: before the rear wall, under the roof, behind the front.
func test_the_room_stays_in_its_shell():
	var works = _game()[1]
	if works.desk == null: return _done("no desk")
	for mesh: MeshInstance3D in works.desk.model.find_children("*", "MeshInstance3D", true, false):
		var box: AABB = mesh.transform * mesh.get_aabb()
		if mesh.name.begins_with("Room") and (box.end.z > -8.55 or box.position.z < -10.37 or box.end.y > 3.55 or box.position.y < 1.20 or box.end.x > 1.80 or box.position.x < -1.80): return _done("%s reaches out: %s to %s" % [mesh.name, box.position, box.end])
	return _done(true)
