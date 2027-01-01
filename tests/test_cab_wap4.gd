extends RefCounted
## The WAP4's working cab (game/cab/wap4.gd): every needle and handle where the real one stands, in both cabs, the
## wheel and the red number as a tap changer runs, and the room that replaces the vehicle's own.
const Works := preload("res://game/cab/works.gd")
const Desk := preload("res://game/cab/desk.gd")
const Classes := preload("res://game/cab/classes.gd")
const Wap4 := preload("res://game/cab/wap4.gd")
const Shared := preload("res://tests/test_cab_works.gd")
const PortedFleet := preload("res://sim/layouts/ported_fleet.gd")
const View := preload("res://game/ported_train_view.gd")
const LONG := 100.0
const TIP := Vector3(0, .07, 0)
const GRIP := Vector3(0, -.08, 0)
const A9_GRIP := Vector3(-.061, -.068, .059)  # the end of its handle, as the model has it

var _top: Node3D

func _game() -> Array:
	_top = Node3D.new(); (Engine.get_main_loop() as SceneTree).root.add_child(_top)
	var world: RailWorld = PortedFleet.build("humsafar")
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
	works._process(LONG)
	return [game, works, train]

func _end(result = true):
	if _top != null: _top.free()
	_top = null
	return result

func _part(works: Works, part: String) -> Node3D: return works.desk.model.find_child(part, true, false)
func _angle(works: Works, part: String) -> float:
	for p in works.desk.parts:
		if p.node == _part(works, part): return p.turned
	return NAN
func _near(a: float, b: float, by: float = .06) -> bool: return absf(a - b) < by
## Where a point of a part is in the vehicle, metres.
func _at(works: Works, part: String, point: Vector3) -> Vector3:
	return works.desk.global_transform.affine_inverse() * _part(works, part).global_transform * point

func test_the_description_fits_the_model():
	var desk := Desk.new()
	desk.setup("ir_wap4", Wap4.DESK)
	var found := desk.problems()
	desk.free()
	return true if found.is_empty() else str(found)

## [km/h, handle, emergency] -> speedometer, A9.
func test_zero_middle_and_full():
	var made := _game()
	var train: Train = made[2]; var works: Works = made[1]
	for row: Array in [[0.0, 0.0, false, 120.0, 0.0], [90.0, .5, false, 0.0, 0.0], [180.0, 1.0, false, -120.0, 0.0], [200.0, 0.0, false, -120.0, 0.0],
			[60.0, -.02, false, 40.0, 26.0], [30.0, -.51, false, 80.0, 61.0], [15.0, -1.0, false, 100.0, 96.0], [15.0, 0.0, true, 100.0, 117.0]]:
		train.speed = row[0] / 3.6; train.controller = row[1]; train.emergency = row[2]
		works._process(LONG)
		var got := [_angle(works, "Needle_speed"), _angle(works, "Handle_a9")]
		if not (_near(got[0], row[3]) and _near(got[1], row[4])): return _end("at %s: %s" % [row, got])
	return _end()

## The wheel is not left at the notch: 0, + while it runs up, N when it is there, - while it runs down.
func test_the_tap_changer_runs():
	var made := _game()
	var train: Train = made[2]; var works: Works = made[1]
	var number = works.desk.screens[0]
	if works.values.notch != 0 or number._now != [0] or not _near(_angle(works, "Handle_notch"), 0.0): return _end("at rest: %s" % [number._now])
	train.speed = 10.0; train.controller = 1.0
	for i in 30: works._process(.1)
	var half := int(works.values.notch)
	if half < 6 or half > 9 or not _near(_angle(works, "Handle_notch"), -120.0, 1.0): return _end("running up: %d at %.1f" % [half, _angle(works, "Handle_notch")])
	for i in 120: works._process(.1)
	if works.values.notch != 32 or number._now != [32] or not _near(_angle(works, "Handle_notch"), -80.0, 1.0): return _end("held: %s" % [number._now])
	train.controller = .5
	for i in 20: works._process(.1)
	if not _near(_angle(works, "Handle_notch"), -35.0, 1.0): return _end("running down: %.1f" % _angle(works, "Handle_notch"))
	for i in 80: works._process(.1)
	if number._now != [16]: return _end("half: %s" % [number._now])
	train.controller = 0.0; train.emergency = true
	for i in 15: works._process(.1)
	return _end(true if number._now == [0] and _near(_angle(works, "Handle_notch"), 0.0, 1.0) else "emergency: %s" % [number._now])

## Not only the angles: which way things go, as the driver sees them.
func test_which_way_things_go():
	var made := _game()
	var train: Train = made[2]; var works: Works = made[1]
	var wrong := PackedStringArray()
	var hub := _at(works, "Needle_speed", Vector3.ZERO); var zero := _at(works, "Needle_speed", TIP)
	if not (zero.x < hub.x - .03 and zero.y < hub.y - .02): wrong.append("speed 0 at the lower left")
	# The red pointer: towards the driver at 0, to the driver's left for +, N and -.
	var middle := _at(works, "Handle_notch", Vector3.ZERO)
	if not _at(works, "Handle_notch", GRIP).z > middle.z + .06: wrong.append("wheel at 0")
	var run := _at(works, "Handle_a9", A9_GRIP)
	train.speed = 50.0; train.controller = 1.0
	works._process(LONG)
	var full := _at(works, "Needle_speed", TIP)
	if not (full.x > hub.x + .03 and full.y < hub.y - .02): wrong.append("speed 180")
	if not _at(works, "Handle_notch", GRIP).x < middle.x - .06: wrong.append("wheel at N")
	if not _at(works, "Handle_reverser", Vector3(.06, 0, 0)).z < _at(works, "Handle_reverser", Vector3.ZERO).z - .02: wrong.append("reverser forward")
	train.controller = -1.0
	works._process(LONG)
	if not _at(works, "Handle_a9", A9_GRIP).x > run.x + .08: wrong.append("A9 applied goes to the right")
	return _end(true if wrong.is_empty() else ", ".join(wrong))

func test_the_rear_cab_shows_the_same():
	var made := _game()
	var game: Shared.Game = made[0]; var works: Works = made[1]
	game.tv._flip = not game.tv._flip
	game.train.speed = 25.0; game.train.controller = .5
	works._process(LONG)
	var car: Node3D = game.tv.cars[0]
	var at := car.to_local(_part(works, "Needle_speed").global_position)
	return _end(works.values.cab == 2.0 and at.z > 8.0 and _near(_angle(works, "Needle_speed"), 0.0) and works.desk.screens[0]._now == [16])

func test_lamps_and_switches():
	var made := _game()
	var game: Shared.Game = made[0]; var works: Works = made[1]; var train: Train = made[2]
	var lit := func(node: String) -> bool:
		for lamp in works.desk.lamps:
			if lamp[0] == _part(works, node): return lamp[4]
		return false
	if not lit.call("Lamp_lsgr") or lit.call("Lamp_lsb"): return _end("at notch 0 LSGR alone is lit")
	train.controller = .5; works._process(LONG)
	if lit.call("Lamp_lsgr"): return _end("LSGR goes out above notch 0")
	for row: Array in [[0, false, -14.0, -14.0, -22.0], [1, true, 14.0, 14.0, 22.0], [2, true, 14.0, -14.0, 22.0]]:
		game.tv.headlight_mode = row[0]; game.tv.cab_lamp = row[1]
		works._process(LONG)
		var got := [_angle(works, "Switch_blprf"), _angle(works, "Switch_blprd"), _angle(works, "Switch_zlc")]
		if not (_near(got[0], row[2]) and _near(got[1], row[3]) and _near(got[2], row[4])): return _end("%s: %s" % [row, got])
	return _end()

## The room stands inside the vehicle's shell and the driver's eye inside the room, clear of the seat.
func test_the_room_fits():
	var desk := Desk.new()
	desk.setup("ir_wap4", Wap4.DESK)
	var room: MeshInstance3D = desk.model.find_child("Room", true, false)
	var box := room.get_aabb()
	desk.free()
	var eye: Vector3 = Classes.eye("ir_wap4", [], false)
	# The glass of the side windows is 1.507 m from the middle (measured on ir_wap4); bars and window rubber reach 1.506.
	return true if (box.position.x > -1.507 and box.end.x < 1.507 and box.position.z > -8.74 and box.end.z < -6.90 and box.position.y > 1.71 and box.end.y < 3.98 and box.has_point(eye)
		and Classes.eye("ir_wap4", [], true).is_equal_approx(Vector3(-eye.x, eye.y, -eye.z))) else str(box)
