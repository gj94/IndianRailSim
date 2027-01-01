extends RefCounted
## The working desk of the Vande Bharat (game/cab/vande_bharat.gd, docs/cabs/vande-bharat.md) on a train of the game.
const Works := preload("res://game/cab/works.gd")
const Vande := preload("res://game/cab/vande_bharat.gd")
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
	var made := _game("vb8")
	made[1]._process(LONG)
	return _done(true if made[1].desk != null and made[1].desk.key == "vb_dtc" and made[1].desk.problems().is_empty() else "%s" % [made[1].desk])

## The dial is even, 1.2 degrees for a km/h; the handle has the maker's angles.
func test_the_needle_and_the_handle():
	var made := _game("vb8")
	var game = made[0]; var works = made[1]
	for row: Array in [[0.0, 0.0, 0.0, 0.0], [100.0, .5, -120.0, -28.0], [160.0, 1.0, -192.0, -45.0], [230.0, .01, -240.0, -11.0], [60.0, -.01, -72.0, 11.0], [20.0, -1.0, -24.0, 36.0]]:
		game.train.speed = row[0] / 3.6; game.train.controller = row[1]
		works._process(LONG); works._process(LONG)
		var got := [_turned(works, "Needle_speed"), _turned(works, "Handle_master")]
		if absf(got[0] - row[2]) > .1 or absf(got[1] - row[3]) > .4: return _done("at %s: %s" % [row, got])
	game.train.emergency = true
	works._process(LONG)
	if not _near(_turned(works, "Handle_master"), 45.0): return _done("the notch of the emergency brake")
	# Near the driver is backwards: the bar of the handle comes towards the seat.
	var handle := works.desk.model.find_child("Handle_master", true, false) as Node3D
	var top: float = (works.desk.global_transform.affine_inverse() * handle.global_transform * Vector3(0, 0, .11)).z
	var foot: float = (works.desk.global_transform.affine_inverse() * handle.global_position).z
	return _done(true if top > foot + .05 else "the emergency brake is not near the driver: %.3f from %.3f" % [top, foot])

func test_the_switches():
	var made := _game("vb8")
	var game = made[0]; var works = made[1]
	for row: Array in [[0, 0.0], [1, -90.0], [2, -45.0]]:   # off, dim, bright
		game.tv.headlight_mode = row[0]
		works._process(LONG)
		if not _near(_turned(works, "Switch_headlight"), row[1]): return _done("the headlight switch at %s" % [row])
	for row: Array in [["off", 0.0], ["intermittent", -90.0], ["slow", -180.0], ["fast", -270.0]]:
		WeatherState.wiper_mode = row[0]
		works._process(LONG)
		if not _near(_turned(works, "Switch_wiper"), row[1]): return _done("the wiper switch at %s" % [row])
	game.tv.cab_lamp = true
	works._process(LONG)
	var on := _near(_turned(works, "Switch_cab_light"), -90.0)
	game.tv.cab_lamp = false
	works._process(LONG)
	if not on or not _near(_turned(works, "Switch_cab_light"), 0.0): return _done("the cab light's switch")
	var horn := works.desk.model.find_child("Button_horn_high", true, false) as Node3D
	var out := horn.position
	game.audio.engine.horn_player.playing = true
	works._process(LONG)
	return _done(true if absf(horn.position.distance_to(out) - .0035) < .0002 else "the horn's button")

func test_the_lamps():
	var made := _game("vb8")
	var game = made[0]; var works = made[1]
	works._process(LONG)
	var lamps := func() -> Array: return ["Lamp_emr_brake", "Lamp_brake", "Lamp_door_open", "Lamp_doors_closed", "Lamp_panto"].map(func(n): return _lit(works, n))
	if lamps.call() != [false, false, false, true, true]: return _done("standing with shut doors: %s" % [lamps.call()])
	game.train.controller = -.4; game.train.speed = 20.0
	works._process(LONG)
	if lamps.call() != [false, true, false, true, true]: return _done("braking: %s" % [lamps.call()])
	game.train.controller = 0.0; game.train.emergency = true
	works._process(LONG)
	if lamps.call() != [true, true, false, true, true]: return _done("in an emergency: %s" % [lamps.call()])
	game.train.emergency = false
	works.values.doors_closed = 0.0
	works.desk.follow(works.values, LONG)
	return _done(true if lamps.call().slice(2, 4) == [true, false] else "with a door open: %s" % [lamps.call()])

## The page says what the train does, and a dash for what is not simulated.
func test_the_train_screen():
	for row: Array in [["vb8", 2], ["vb16", 4], ["vb8o", 2], ["vb16o", 4]]:
		var made := _game(row[0])
		var game = made[0]; var works = made[1]
		game.train.speed = 100.0 / 3.6; game.train.controller = .6
		works._process(LONG)
		var screen = works.desk.screens[0]
		var now: Array = screen.shown(works.values)
		if now[0] != game.train.id or now.slice(2) != ["Drive", 100, 60, 60, true, false, row[1]]: return _done("%s pulling: %s" % [row[0], now])
		game.train.controller = 0.0
		works._process(LONG)
		now = screen.shown(works.values)
		if now[2] != "Coast" or now[4] != 0 or now[7]: return _done("coasting: %s" % [now])
		game.train.controller = -.5
		works._process(LONG)
		now = screen.shown(works.values)
		if now[2] != "Brake" or now[4] != 50 or now[6] or now[5] != roundi(works.values.brake * 100.0): return _done("braking: %s" % [now])
		game.train.emergency = true
		works._process(LONG)
		now = screen.shown(works.values)
		if now[2] != "Brake" or not now[7]: return _done("in an emergency: %s" % [now])
		_done(true)
	return true

## Both ends are the same vehicle, the rear one turned; the needle hangs before the driver's own eyes.
func test_both_ends():
	var made := _game("vb16")
	var game = made[0]; var works = made[1]
	for end: int in [1, 2]:
		game.train.cab_end = end
		works._process(LONG)
		if works.desk.get_parent() != game.tv.cars[0 if end == 1 else -1]: return _done("end %d: the desk is not in its car" % end)
		var eye: Transform3D = game.tv.cab_transform()
		var needle := works.desk.model.find_child("Needle_speed", true, false) as Node3D
		var at: Vector3 = eye.affine_inverse() * needle.global_position
		if at.z > -.6 or at.z < -1.6 or absf(at.x) > 1.0 or at.y > -.1: return _done("end %d: the dial is at %s of the driver" % [end, at])
		if (eye.basis.inverse() * needle.global_basis.z).z < .7: return _done("end %d: the dial looks away" % end)
	return _done(true)

func test_no_part_is_forgotten():
	var moving := {}
	for part: Dictionary in Vande.DESK.parts: moving[part.node] = true
	for name_ in ["Needle_speed", "Handle_master", "Handle_reverser", "Switch_key", "Button_horn_high", "Button_horn_low"]:
		if not moving.has(name_): return "%s stands still" % name_
	for name_: String in Vande.DESK.still:
		if (Vande.DESK.still[name_] as String).length() < 10: return "no reason given for %s" % name_
	return true
