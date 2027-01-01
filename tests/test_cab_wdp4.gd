extends RefCounted
## The working cabs of the WDP4, WDP4B and WDP4D (game/cab/wdp4.gd, wdp4b.gd, wdp4d.gd): every needle and handle where the real one stands,
## the throttle by its eight notches, the lit figures, and nothing shown that the game does not know.
const Works := preload("res://game/cab/works.gd")
const Desk := preload("res://game/cab/desk.gd")
const Classes := preload("res://game/cab/classes.gd")
const Wdp4 := preload("res://game/cab/wdp4.gd")
const Wdp4b := preload("res://game/cab/wdp4b.gd")
const Wdp4d := preload("res://game/cab/wdp4d.gd")
const Shared := preload("res://tests/test_cab_works.gd")
const PortedFleet := preload("res://sim/layouts/ported_fleet.gd")
const View := preload("res://game/ported_train_view.gd")
const LONG := 100.0
const TIP := Vector3(0, .05, 0)
const SPEED_TIP := Vector3(-.045, -.046, 0)  # the WDP4's needle is built standing on 0

var _top: Node3D

func _game(choice: String) -> Array:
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

func test_the_descriptions_fit_the_models():
	for row: Array in [["ir_wdp4", Wdp4.DESK], ["ir_wdp4b", Wdp4b.DESK], ["ir_wdp4d", Wdp4d.DESK]]:
		var desk := Desk.new()
		desk.setup(row[0], row[1])
		var found := desk.problems()
		desk.free()
		if not found.is_empty(): return "%s: %s" % [row[0], found]
	return true

## [km/h, handle, emergency] -> speedometer, AUTO handle.
func test_zero_middle_and_full():
	var made := _game("lhb_wdp4")
	var train: Train = made[2]; var works: Works = made[1]
	for row: Array in [[0.0, 0.0, false, 0.0, 0.0], [80.0, .5, false, -135.0, 0.0], [160.0, 1.0, false, -270.0, 0.0], [175.0, 0.0, false, -270.0, 0.0],
			[60.0, -.51, false, -101.25, -31.0], [15.0, -1.0, false, -25.3125, -52.0], [15.0, 0.0, true, -25.3125, -72.0]]:
		train.speed = row[0] / 3.6; train.controller = row[1]; train.emergency = row[2]
		works._process(LONG)
		var got := [_angle(works, "Needle_speed"), _angle(works, "Handle_auto")]
		if not (_near(got[0], row[3]) and _near(got[1], row[4])): return _end("at %s: %s" % [row, got])
	return _end()

## Eight notches; idle as soon as the brake or an emergency is asked for.
func test_the_throttle():
	var made := _game("lhb_wdp4")
	var train: Train = made[2]; var works: Works = made[1]
	for row: Array in [[0.0, false, 0], [.02, false, 1], [.5, false, 4], [1.0, false, 8], [-.4, false, 0], [1.0, true, 0]]:
		train.controller = row[0]; train.emergency = row[1]
		for i in 40: works._process(.1)
		if int(works.values.notch) != row[2] or not _near(_angle(works, "Handle_throttle"), row[2] * 7.5): return _end("%s: notch %s at %.1f" % [row, works.values.notch, _angle(works, "Handle_throttle")])
	return _end()

## Not only the angles: which way things go, as the driver sees them (x right, y up, z towards the driver).
func test_which_way_things_go():
	var made := _game("lhb_wdp4")
	var train: Train = made[2]; var works: Works = made[1]
	var wrong := PackedStringArray()
	var hub := _at(works, "Needle_speed", Vector3.ZERO); var zero := _at(works, "Needle_speed", SPEED_TIP)
	if not (zero.x < hub.x - .02 and zero.y < hub.y - .015): wrong.append("speed 0 at the lower left")
	var top := _at(works, "Needle_effort", TIP)
	if absf(top.x - _at(works, "Needle_effort", Vector3.ZERO).x) > .002: wrong.append("effort 0 at the top")
	var idle := _at(works, "Handle_throttle", Vector3(0, .1, 0)); var run := _at(works, "Handle_auto", Vector3(0, .1, 0))
	if not _at(works, "Handle_reverser", Vector3(0, .1, 0)).z < _at(works, "Handle_reverser", Vector3.ZERO).z: wrong.append("reverser forward is away")
	train.speed = 44.4; train.controller = 1.0
	for i in 40: works._process(.1)
	var full := _at(works, "Needle_speed", SPEED_TIP)
	if not (full.x > hub.x + .02 and full.y < hub.y - .015): wrong.append("speed 160 at the lower right")
	if absf(_at(works, "Handle_throttle", Vector3(0, .1, 0)).z - idle.z) < .03: wrong.append("throttle does not travel")
	train.speed = 5.0
	works._process(LONG)
	if not _at(works, "Needle_effort", TIP).x > top.x + .005: wrong.append("pulling goes to the right")
	train.controller = -1.0
	works._process(LONG)
	if not _at(works, "Handle_auto", Vector3(0, .1, 0)).z < run.z - .03: wrong.append("the brake is applied away from the driver")
	return _end(true if wrong.is_empty() else ", ".join(wrong))

func test_the_wdp4b_shows_lit_figures():
	var made := _game("lhb_wdp4b")
	var train: Train = made[2]; var works: Works = made[1]
	if _part(works, "Needle_speed") != null: return _end("the WDP4B has no needle for the speed")
	for row: Array in [[0.0, 0], [7.6, 8], [104.2, 104]]:
		train.speed = row[0] / 3.6
		works._process(LONG)
		if works.desk.screens[0]._now != [row[1]]: return _end("%s: %s" % [row, works.desk.screens[0]._now])
	return _end()

func test_lamp_and_switches():
	var made := _game("lhb_wdp4")
	var game: Shared.Game = made[0]; var works: Works = made[1]
	for row: Array in [[0, 0.0], [1, -45.0], [2, -90.0]]:
		game.tv.headlight_mode = row[0]
		works._process(LONG)
		if not _near(_angle(works, "Switch_headlight"), row[1]): return _end("%s: %.1f" % [row, _angle(works, "Switch_headlight")])
	if works.desk.lamps.size() != 2 or works.desk.lamps[0][4] or works.desk.lamps[1][4]: return _end("the alerter and PCS OPEN are dark while nothing is asked")
	(made[2] as Train).emergency = true
	works._process(LONG)
	return _end(true if works.desk.lamps[1][4] and not works.desk.lamps[0][4] else "PCS OPEN is lit in an emergency, the alerter is not")

## The effort meter: 540 kN at the end of its scale, 22.5 degrees for each hundred.
func test_the_effort_meter():
	var made := _game("lhb_wdp4")
	var train: Train = made[2]; var works: Works = made[1]
	train.speed = 5.0; train.controller = 1.0
	works._process(LONG)
	var kn: float = works.values.pull_kn
	return _end(true if kn > 50.0 and _near(_angle(works, "Needle_effort"), -minf(kn, 540.0) * .225, .1) else "%.0f kN at %.1f" % [kn, _angle(works, "Needle_effort")])

## What stands still says so, and is not moved.
func test_what_the_game_does_not_know_stands_still():
	for name: String in Wdp4d.DESK.still:
		for part in Wdp4d.DESK.parts:
			if part.node == name: return name + " moves in the WDP4D"
	for name in ["Needle_mr", "Needle_er", "Needle_bc", "Needle_bp", "Needle_flow", "Handle_direct"]:
		if not Wdp4.DESK.still.has(name): return name + " is not listed"
		for part in Wdp4.DESK.parts:
			if part.node == name: return name + " moves"
	return true

## The room stands inside the vehicle's shell and the driver's eye inside the room.
func test_the_rooms_fit():
	for row: Array in [["ir_wdp4", Wdp4.DESK, 1.46, -8.72, -6.60], ["ir_wdp4b", Wdp4b.DESK, 1.53, -8.72, -6.60], ["ir_wdp4d", Wdp4d.DESK, 1.53, -10.58, -8.38]]:
		var desk := Desk.new()
		desk.setup(row[0], row[1])
		var box: AABB = (desk.model.find_child("Room", true, false) as MeshInstance3D).get_aabb()
		desk.free()
		var eye: Vector3 = Classes.eye(row[0], [], false)
		if not (box.position.x > -row[2] and box.end.x < row[2] and box.position.z > row[3] and box.end.z < row[4] and box.position.y > 1.70 and box.end.y < 4.17 and box.has_point(eye)): return "%s: %s" % [row[0], box]
	return true

## The WDP4D: the screen by the game's own values, and the same in the rear cab.
func test_the_wdp4d_in_both_cabs():
	var made := _game("lhb_wdp4d")
	var game: Shared.Game = made[0]; var works: Works = made[1]; var train: Train = made[2]
	var screen = works.desk.screens[0]
	if screen._now.slice(0, 4) != [0, 0, 1, 0]: return _end("at rest: %s" % [screen._now])
	train.speed = 25.0; train.controller = 1.0
	for i in 40: works._process(.1)
	var pull := roundi(works.values.pull_kn)
	if pull <= 0 or screen._now.slice(0, 4) != [90, pull, 1, 8]: return _end("under power: %s, %d kN" % [screen._now, pull])
	if not _near(_angle(works, "Handle_throttle"), 60.0): return _end("throttle at %.1f" % _angle(works, "Handle_throttle"))
	if screen._now[6]: return _end("PCSopen without an emergency")
	train.emergency = true
	works._process(LONG)
	if not screen._now[6]: return _end("no PCSopen in an emergency")
	train.emergency = false
	game.tv._flip = not game.tv._flip
	works._process(LONG)
	var at: Vector3 = (game.tv.cars[0] as Node3D).to_local(_part(works, "Screen_1").global_position)
	return _end(true if (works.values.cab == 2.0 and at.z > 9.5 and works.desk.screens[0]._now[0] == 90) else "rear cab: %s %s %s" % [works.values.cab, at, works.desk.screens[0]._now])

## Bars where the model has no net: two windscreens of the one cab, 14 upright bars each, before the glass.
func test_the_bars_of_a_cab_without_a_net():
	const Guards := preload("res://game/stone_guards.gd")
	for key: String in ["ir_wdp4", "ir_wdp4b"]:
		var model: Node3D = load("res://assets/models/ported/%s.glb" % key).instantiate()
		Guards.apply(model)
		var found := model.find_children("StoneGuards", "MeshInstance3D", true, false)
		var said := "" if found.size() == 1 else "%d sets of bars" % found.size()
		if said == "":
			var box: AABB = (found[0] as MeshInstance3D).mesh.get_aabb()
			if box.position.z < -8.80 or box.end.z > -8.30 or box.position.y < 3.0 or box.end.y > 3.96 or box.size.x < 2.6: said = str(box)
			if (found[0] as MeshInstance3D).material_override == null: said = "no paint"
		model.free()
		if said != "": return "%s: %s" % [key, said]
	return true

## The wipers: two, the model's own taken off, at rest right of what the driver looks at and left of what the assistant does.
func test_the_wipers_rest_clear_of_the_line_ahead():
	const Glass := preload("res://game/cab_glass.gd")
	const Wipers := preload("res://game/cab_wipers.gd")
	for row: Array in [["ir_wdp4", Wdp4.DESK], ["ir_wdp4b", Wdp4b.DESK], ["ir_wdp4d", Wdp4d.DESK]]:
		var model: Node3D = load("res://assets/models/ported/%s.glb" % row[0]).instantiate()
		var glass := Glass.analyse(model, row[0], row[1].eye, -1.0)
		var found := Wipers.find(glass)
		var said := "" if found.size() == 2 else "%d wipers" % found.size()
		for w: Dictionary in found:
			if w.parts.size() < 1: said = "the model's own wiper stays"
			var at: Vector2 = w.pivot + Vector2.from_angle(w.park) * (float(w.r0) + float(w.r1)) * .5
			var place: Vector3 = glass.frame * Vector3(at.x, at.y, 0)
			if absf(place.x) > .28: said = "a blade rests at x %.2f" % place.x
		model.free()
		if said != "": return "%s: %s" % [row[0], said]
	return true
