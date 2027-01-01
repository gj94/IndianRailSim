extends RefCounted
## The working cab of the MEMU (game/cab/memu.gd, docs/cabs/memu.md) on a train of the game.
const Works := preload("res://game/cab/works.gd")
const Memu := preload("res://game/cab/memu.gd")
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

func _lit(works, name_: String) -> bool:
	return (works.desk.model.find_child(name_, true, false) as MeshInstance3D).material_override != null

func _near(a: float, b: float) -> bool: return absf(a - b) < .05

func test_the_description_fits_the_model():
	var made := _game("memu3")
	made[1]._process(LONG)
	return _done(true if made[1].desk != null and made[1].desk.key == "ir_memu_dmc" and made[1].desk.problems().is_empty() else "%s" % [made[1].desk.problems() if made[1].desk != null else "no desk"])

## The dial is even, 1.5 degrees for a km/h. The T-handle: far for power, near for the brake, last the emergency.
func test_the_needle_and_the_handle():
	var made := _game("memu3")
	var game = made[0]; var works = made[1]
	for row: Array in [[0.0, 0.0, 0.0, 0.0], [40.0, .5, -60.0, -14.0], [80.0, 1.0, -120.0, -28.0], [160.0, 0.0, -240.0, 0.0], [190.0, -.5, -240.0, 17.5], [20.0, -1.0, -30.0, 35.0]]:
		game.train.speed = row[0] / 3.6; game.train.controller = row[1]
		works._process(LONG); works._process(LONG)
		var got := [_turned(works, "Needle_speed"), _turned(works, "Handle_master")]
		if absf(got[0] - row[2]) > .1 or absf(got[1] - row[3]) > .2: return _done("at %s: %s" % [row, got])
	game.train.emergency = true
	works._process(LONG)
	if not _near(_turned(works, "Handle_master"), 45.0): return _done("EB of the handle")
	var handle := works.desk.model.find_child("Handle_master", true, false) as Node3D
	var in_desk: Transform3D = works.desk.global_transform.affine_inverse() * handle.global_transform
	return _done(true if (in_desk * Vector3(0, 0, .18)).z > in_desk.origin.z + .08 else "EB is not near the driver")

## The dead man's device: the grip is turned 25 degrees clockwise, seen from above, while the train runs.
func test_the_grip():
	var made := _game("memu3")
	var game = made[0]; var works = made[1]
	works._process(LONG)
	if not _near(_turned(works, "Handle_grip"), 0.0): return _done("at a stand: %s" % _turned(works, "Handle_grip"))
	var grip := works.desk.model.find_child("Handle_grip", true, false) as Node3D
	if grip.get_parent().name != "Handle_master": return _done("the grip does not ride on the handle")
	var before := grip.global_basis.x
	game.train.speed = 10.0
	works._process(LONG); works._process(LONG)
	if not _near(_turned(works, "Handle_grip"), -25.0): return _done("running: %s" % _turned(works, "Handle_grip"))
	return _done(true if absf(rad_to_deg(before.signed_angle_to(grip.global_basis.x, works.desk.global_basis.y)) + 25.0) < 1.5 else "the wrong way round")

func test_the_switches():
	var made := _game("memu3")
	var game = made[0]; var works = made[1]
	works._process(LONG)
	if not _near(_turned(works, "Handle_reverser"), 45.0): return _done("the reverser of the cab in use: %s" % _turned(works, "Handle_reverser"))
	for row: Array in [[0, 0.0], [1, -64.0], [2, -32.0]]:   # off, dim, bright
		game.tv.headlight_mode = row[0]
		works._process(LONG)
		if not _near(_turned(works, "Switch_headlight"), row[1]): return _done("the headlight switch at %s" % [row])
	for row: Array in [["off", 0.0, 0.0], ["intermittent", -90.0, 32.0], ["slow", -90.0, 32.0], ["fast", -90.0, -32.0]]:
		WeatherState.wiper_mode = row[0]
		works._process(LONG)
		if not _near(_turned(works, "Switch_wiper"), row[1]) or not _near(_turned(works, "Switch_wiper_speed"), row[2]): return _done("the wiper switches at %s" % [row])
	game.tv.cab_lamp = true
	works._process(LONG)
	var on := _near(_turned(works, "Switch_cab_light"), -90.0)
	game.tv.cab_lamp = false
	works._process(LONG)
	if not on or not _near(_turned(works, "Switch_cab_light"), 0.0): return _done("the cab light's switch")
	var horn := works.desk.model.find_child("Button_horn", true, false) as Node3D
	var out := horn.position
	game.audio.engine.horn_player.playing = true
	works._process(LONG)
	return _done(true if absf(out.y - horn.position.y - .004) < .0002 else "the horn's button goes down: %s" % [out - horn.position])

func test_the_lamps():
	var made := _game("memu3")
	var game = made[0]; var works = made[1]
	var lamps := func() -> Array:
		works._process(LONG)
		return ["Lamp_emr_brake", "Lamp_brake", "Lamp_panto"].map(func(n): return _lit(works, n))
	if lamps.call() != [false, true, false]: return _done("standing: %s" % [lamps.call()])
	game.train.controller = .5; game.train.speed = 20.0
	if lamps.call() != [false, false, false]: return _done("running: %s" % [lamps.call()])
	game.train.controller = -.4
	if lamps.call() != [false, true, false]: return _done("braking: %s" % [lamps.call()])
	game.train.controller = 0.0; game.train.emergency = true
	return _done(true if lamps.call() == [true, true, false] else "in an emergency: %s" % [lamps.call()])

func test_the_display():
	var made := _game("memu3")
	var game = made[0]; var works = made[1]
	var screen = null
	for row: Array in [[0.0, 0.0, "Coast", true, false], [100.0, .6, "Drive", false, true], [61.4, 0.0, "Coast", false, true], [40.0, -.5, "Brake", true, true]]:
		game.train.speed = row[0] / 3.6; game.train.controller = row[1]
		works._process(LONG)
		screen = works.desk.screens[0]
		var now: Array = screen.shown(works.values)
		if now[0] != game.train.id or now.slice(2) != [row[2], roundi(row[0]), 2, true, row[3], row[4]]: return _done("at %s: %s" % [row, now])
	return _done(true)

## A cab at one end of each car: the last car's leads the other way, its room turned about.
func test_both_ends():
	var made := _game("memu3")
	var game = made[0]; var works = made[1]
	for end: int in [1, 2]:
		game.train.cab_end = end
		works._process(LONG)
		if works.desk == null or works.desk.get_parent() != game.tv.cars[0 if end == 1 else -1]: return _done("end %d: the desk is not in its car" % end)
		var eye: Transform3D = game.tv.cab_transform()
		var here: Transform3D = works.desk.global_transform.affine_inverse() * eye
		if here.origin.distance_to(Memu.DESK.eye) > .02: return _done("end %d: the driver sits at %s of the room" % [end, here.origin])
		var needle := works.desk.model.find_child("Needle_speed", true, false) as Node3D
		var at: Vector3 = eye.affine_inverse() * needle.global_position
		if at.z > -.6 or at.z < -1.2 or absf(at.x) > .7 or at.y > -.1 or at.y < -.6: return _done("end %d: the dial is at %s of the driver" % [end, at])
		if (eye.basis.inverse() * needle.global_basis.z).z < .7: return _done("end %d: the dial looks away" % end)
	return _done(true)

## Nothing of the room stands in the way in: the passage behind it, the floor between the seats.
func test_the_way_in_is_clear():
	var made := _game("memu3")
	made[1]._process(LONG)
	for mesh: MeshInstance3D in made[1].desk.model.find_children("*", "MeshInstance3D", true, false):
		var box: AABB = (made[1].desk.global_transform.affine_inverse() * mesh.global_transform) * mesh.get_aabb()
		if box.end.z > -8.80: return _done("%s reaches into the passage: %.2f" % [mesh.name, box.end.z])
	return _done(true)
