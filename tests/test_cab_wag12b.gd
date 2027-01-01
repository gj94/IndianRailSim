extends RefCounted
## The WAG-12B's working cab (game/cab/wag12b.gd), one at each outer end of its two sections.
const Works := preload("res://game/cab/works.gd")
const Desk := preload("res://game/cab/desk.gd")
const Values := preload("res://game/cab/values.gd")
const Wag12b := preload("res://game/cab/wag12b.gd")
const Wag9Test := preload("res://tests/test_cab_wag9.gd")
const WeatherState := preload("res://game/weather_state.gd")
const LONG := 100.0

var _top: Node3D

func _game() -> Array: return Wag9Test.freight(self, "wag12", 706.0)
func _end() -> void:
	if _top != null: _top.free()
	_top = null
func _part(desk: Desk, part: String) -> Node3D: return desk.model.find_child(part, true, false)
func _angle(desk: Desk, part: String) -> float:
	for p in desk.parts:
		if p.node == _part(desk, part): return p.turned
	return NAN
## Where a point of a part is in the vehicle, metres.
func _at(works: Works, part: String, point: Vector3) -> Vector3:
	return works.desk.global_transform.affine_inverse() * _part(works.desk, part).global_transform * point

func test_the_description_fits_the_model():
	for key: String in ["wag12b_a", "wag12b_b"]:
		var desk := Desk.new(); desk.setup(key, preload("res://game/cab/classes.gd").desk(key))
		var found := desk.problems(); desk.free()
		if not found.is_empty(): return "%s: %s" % [key, found]
	return true

## [handle, emergency] -> power handle, brake handle, reverser.
func test_the_handles():
	var made := _game(); var train: Train = made[0].train; var works: Works = made[1]
	for row: Array in [[0.0, false, 0.0, 0.0], [.5, false, -23.25, 0.0], [1.0, false, -46.5, 0.0], [-.02, false, 0.0, 10.3], [-1.0, false, 0.0, 28.6], [0.0, true, 0.0, 38.0]]:
		train.controller = row[0]; train.emergency = row[1]; works._process(LONG)
		var got := [_angle(works.desk, "Handle_power"), _angle(works.desk, "Handle_brake"), _angle(works.desk, "Handle_reverser")]
		if absf(got[0] - row[2]) > .1 or absf(got[1] - row[3]) > .1 or absf(got[2] + 13.0) > .1: _end(); return "at %s: %s" % [row, got]
	# As the driver sees them: power away from them, the brake towards them.
	train.emergency = false; train.controller = 0.0; works._process(LONG)
	var grip := Vector3(0, 0, .19); var rest := _at(works, "Handle_power", grip); var rest_brake := _at(works, "Handle_brake", grip)
	train.controller = 1.0; works._process(LONG)
	var ok: bool = _at(works, "Handle_power", grip).z < rest.z - .10
	train.controller = -1.0; works._process(LONG)
	ok = ok and _at(works, "Handle_brake", grip).z > rest_brake.z + .06 and rest.x > -.40 and rest_brake.x < -1.0
	_end()
	return true if ok else "a handle goes the wrong way"

func test_switches_and_lamps():
	var made := _game(); var view = made[0].tv; var works: Works = made[1]
	var before: String = WeatherState.wiper_mode
	WeatherState.wiper_mode = "fast"; view.headlight_mode = 2
	if not view.cab_lamp: view.toggle_cab_lamp()
	works._process(LONG)
	var got := [_angle(works.desk, "Switch_headlight"), _angle(works.desk, "Switch_wiper"), _angle(works.desk, "Switch_cab_light")]
	WeatherState.wiper_mode = before
	if absf(got[0] + 100.0) > .1 or absf(got[1] + 150.0) > .1 or absf(got[2] + 70.0) > .1: _end(); return str(got)
	made[0].train.emergency = true; works._process(LONG)
	var ok: bool = works.values.emergency == 1.0
	_end()
	return ok

## What the displays say is what the train gives; what is not known stays "--" by never being asked for.
func test_the_displays():
	var made := _game(); var train: Train = made[0].train; var works: Works = made[1]
	train.speed = 62.0 / 3.6; train.controller = .5; works._process(LONG)
	var drive: Array = works.desk.screens[0].shown(works.values); var loco: Array = works.desk.screens[1].shown(works.values)
	var ok: bool = absf(drive[2] - 62.0) < .11 and drive[5] == 50 and drive[8] == 1 and not drive[7] and loco[3] == drive[4]
	train.emergency = true; works._process(LONG)
	ok = ok and works.desk.screens[0].shown(works.values)[7]
	_end()
	return true if ok else "%s %s" % [drive, loco]

## Driven from the second section the desk stands in that one, and only there; the plain one is hidden only behind it.
func test_both_sections():
	var made := _game(); var view = made[0].tv; var works: Works = made[1]
	for end: int in [1, 2]:
		made[0].train.cab_end = end; view.set_cab_view(true); works._process(LONG)
		var car: Node3D = view.cars[end - 1]
		if works.desk == null or works.desk.get_parent() != car: _end(); return "no desk in section %d" % end
		var at := car.to_local(works.desk.model.find_child("Handle_power", true, false).global_position)
		if at.z > -7.9 or at.x > 0.0: _end(); return "section %d: the desk at %s" % [end, at]
		for i in 2:
			var rest := view.models[i].find_child("Visual_CAB_DESK_REST", true, false) as MeshInstance3D
			if rest == null or rest.visible == (i == end - 1): _end(); return "the plain desk of section %d" % (i + 1)
	_end()
	return true

func test_the_cab_is_lit():
	var made := _game(); var view = made[0].tv
	view._lit_car = -2; view.update_interior_lighting()
	var ok: bool = view._window_fills[0].visible and view._cab_bounce[0].visible and view._instrument_lamps[0].visible \
		and view._instrument_lamps[0].position == Wag12b.DESK.desk_lamp.at and view._interior_fixtures[0].light_energy > 0.0 and view._interior_fixtures[0].position == Wag12b.DESK.cab_light.at
	_end()
	return ok

func test_standing_up_and_out():
	preload("res://game/cab/floors.gd").add()
	for key: String in ["wag12b_a", "wag12b_b"]:
		var got = Wag9Test.walkable(key, Wag12b.DESK.eye, 1)
		if not got is bool: return got
	return true

func test_the_room_closes_round_the_driver():
	return Wag9Test.closed("wag12b_a", Wag12b.DESK, func(p: Vector3) -> bool: return p.y > 2.40 and p.y < 3.90, func(p: Vector3) -> bool: return absf(p.x) < .393 and p.y < 3.34, -5.92)
