extends RefCounted
## The working cab of the DEMU (game/cab/demu.gd, docs/cabs/demu.md) on a train of the game.
const Works := preload("res://game/cab/works.gd")
const Demu := preload("res://game/cab/demu.gd")
const PortedFleet := preload("res://sim/layouts/ported_fleet.gd")
const View := preload("res://game/ported_train_view.gd")
const WeatherState := preload("res://game/weather_state.gd")
const Shared := preload("res://tests/test_cab_works.gd")
const LONG := 100.0  # seconds: every part has arrived

var _top: Node3D

func _game(choice: String) -> Array:
	if _top == null:
		_top = Node3D.new(); (Engine.get_main_loop() as SceneTree).root.add_child(_top)
	var world: RailWorld = PortedFleet.build(choice)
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

func test_the_description_fits_the_model():
	var made := _game("demu")
	made[1]._process(LONG)
	return _done(true if made[1].desk != null and made[1].desk.key == "ir_demu_dpc" and made[1].desk.problems().is_empty() else "%s" % [made[1].desk.problems() if made[1].desk != null else "no desk"])

## The indicator is even, 1.55 degrees for a km/h. The throttle stands only at whole notches, idle far, 8 near.
func test_the_needle_and_the_throttle():
	var made := _game("demu")
	var game = made[0]; var works = made[1]
	for row: Array in [[0.0, 0.0, 0.0, 0], [40.0, .5, -62.0, 4], [80.0, 1.0, -124.0, 8], [20.0, .02, -31.0, 1], [160.0, 0.0, -248.0, 0], [190.0, -.5, -248.0, 0], [60.0, .3, -93.0, 2]]:
		game.train.speed = row[0] / 3.6; game.train.controller = row[1]
		works._process(LONG); works._process(LONG)
		var got := [_turned(works, "Needle_speed"), _turned(works, "Handle_throttle")]
		if absf(got[0] - row[2]) > .1 or not _near(got[1], row[3] * 7.0): return _done("at %s: %s" % [row, got])
	game.train.controller = 1.0
	works._process(LONG); works._process(LONG)
	var handle := works.desk.model.find_child("Handle_throttle", true, false) as Node3D
	var grip := func() -> Vector3: return works.desk.global_transform.affine_inverse() * handle.global_transform * Vector3(0, -.158 * sin(deg_to_rad(-28.0)), .158 * cos(deg_to_rad(28.0)))
	var full: Vector3 = grip.call()
	game.train.emergency = true
	works._process(LONG); works._process(LONG)
	var idle: Vector3 = grip.call()
	return _done(true if _near(_turned(works, "Handle_throttle"), 0.0) and full.z > idle.z + .12 else "power is not drawn towards the driver: %s, idle %s" % [full, idle])

func test_the_brake_handle():
	var made := _game("demu")
	var game = made[0]; var works = made[1]
	for row: Array in [[.8, 0.0], [-.5, 22.5], [-1.0, 45.0]]:
		game.train.controller = row[0]
		works._process(LONG)
		if absf(_turned(works, "Handle_brake") - row[1]) > .1: return _done("at %s: %s" % [row, _turned(works, "Handle_brake")])
	game.train.emergency = true
	works._process(LONG)
	return _done(true if _near(_turned(works, "Handle_brake"), 125.0) else "EMERGENCY: %s" % _turned(works, "Handle_brake"))

func test_the_switches():
	var made := _game("demu")
	var works = made[1]
	works._process(LONG)
	if not _near(_turned(works, "Handle_reverser"), 45.0): return _done("the reverser of the cab in use: %s" % _turned(works, "Handle_reverser"))
	for row: Array in [["off", 0.0, 0.0], ["intermittent", 35.0, 0.0], ["slow", 35.0, -120.0], ["fast", 35.0, -240.0]]:
		WeatherState.wiper_mode = row[0]
		works._process(LONG)
		if not _near(_turned(works, "Switch_wiper"), row[1]) or not _near(_turned(works, "Switch_wiper_speed"), row[2]): return _done("the wiper switches at %s" % [row])
	return _done(true)

## Both displays: the notch as on the handle, IDLE without one; three two-car units pull alike.
func test_the_displays():
	var made := _game("demu")
	var game = made[0]; var works = made[1]
	for row: Array in [[15.0, 1.0, 8], [61.44, .5, 4], [40.0, 0.0, 0], [40.0, -.5, 0]]:
		game.train.speed = row[0] / 3.6; game.train.controller = row[1]
		works._process(LONG); works._process(LONG)
		var left: Array = works.desk.screens[0].shown(works.values)
		var right: Array = works.desk.screens[1].shown(works.values)
		if left[0] != game.train.id or absf(left[2] - row[0]) > .06 or left[6] != 3 or left[7] != "Forward" or left[8] != row[2]: return _done("left at %s: %s" % [row, left])
		if right.slice(2) != [row[2], 3]: return _done("right at %s: %s" % [row, right])
		if absf(left[5] * 3.0 - works.values.pull_kn) > 1.6: return _done("the pull at %s: %s of %s" % [row, left, works.values.pull_kn])
	return _done(true)

## A cab at one end of each car: the last car's leads the other way, its room turned about.
func test_both_ends():
	var made := _game("demu")
	var game = made[0]; var works = made[1]
	for end: int in [1, 2]:
		game.train.cab_end = end
		works._process(LONG)
		if works.desk == null or works.desk.get_parent() != game.tv.cars[0 if end == 1 else -1]: return _done("end %d: the desk is not in its car" % end)
		var eye: Transform3D = game.tv.cab_transform()
		var here: Transform3D = works.desk.global_transform.affine_inverse() * eye
		if here.origin.distance_to(Demu.DESK.eye) > .02: return _done("end %d: the driver sits at %s of the room" % [end, here.origin])
		var needle := works.desk.model.find_child("Needle_speed", true, false) as Node3D
		var at: Vector3 = eye.affine_inverse() * needle.global_position
		if at.z > -.4 or at.z < -1.2 or at.x < .6 or at.x > 1.2 or at.y > -.1 or at.y < -.6: return _done("end %d: the dial is at %s of the driver" % [end, at])
		if (eye.basis.inverse() * needle.global_basis.z).z < .6: return _done("end %d: the dial looks away" % end)
	return _done(true)

## Nothing of the room stands in the way in: the rear wall with its cupboards, the floor between the seats.
func test_the_way_in_is_clear():
	var made := _game("demu")
	made[1]._process(LONG)
	for mesh: MeshInstance3D in made[1].desk.model.find_children("*", "MeshInstance3D", true, false):
		var box: AABB = mesh.transform * mesh.get_aabb()
		if box.end.z > -8.90: return _done("%s reaches through the rear wall: %.2f" % [mesh.name, box.end.z])
	return _done(true)
