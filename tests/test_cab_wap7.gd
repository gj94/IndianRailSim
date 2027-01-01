extends RefCounted
## The WAP7's working desk (game/cab/wap7.gd): every needle and handle where the real one stands, in both cabs, and
## the display that shows only what the game knows.
const Works := preload("res://game/cab/works.gd")
const Desk := preload("res://game/cab/desk.gd")
const Values := preload("res://game/cab/values.gd")
const Wap7 := preload("res://game/cab/wap7.gd")
const Shared := preload("res://tests/test_cab_works.gd")
const PortedFleet := preload("res://sim/layouts/ported_fleet.gd")
const View := preload("res://game/ported_train_view.gd")
const LONG := 100.0

# What the same desk in another locomotive has otherwise (test_cab_wap5.gd).
var stock := "icf"
var key := "wap7"
var described: Dictionary = Wap7.DESK
var pull_max := 322.6      # kilonewtons, the game's own: mass times pull of the train
var power := 4500.0        # kilowatts
var limit := 130           # where the ring of speed turns red

var _top: Node3D

func _game() -> Array:
	_top = Node3D.new(); (Engine.get_main_loop() as SceneTree).root.add_child(_top)
	var world: RailWorld = PortedFleet.build(stock)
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

func _end() -> void:
	if _top != null: _top.free()
	_top = null

func _part(desk: Desk, part: String) -> Node3D: return desk.model.find_child(part, true, false)
func _angle(desk: Desk, part: String) -> float:
	for p in desk.parts:
		if p.node == _part(desk, part): return p.turned
	return NAN
func _near(a: float, b: float, by: float = .06) -> bool: return absf(a - b) < by
## Where a point of a part is in the vehicle, metres.
func _at(works: Works, part: String, point: Vector3) -> Vector3:
	return works.desk.global_transform.affine_inverse() * _part(works.desk, part).global_transform * point

func test_the_description_fits_the_model():
	var desk := Desk.new()
	desk.setup(key, described)
	var found := desk.problems()
	desk.free()
	return true if found.is_empty() else str(found)

## [km/h, handle, emergency] -> speedometer, throttle, A9.
func test_zero_middle_and_full():
	var made := _game()
	var train: Train = made[0].train; var works: Works = made[1]
	for row: Array in [[0.0, 0.0, false, 120.0, 0.0, 0.0], [90.0, .5, false, 0.0, -12.7, 0.0], [180.0, 1.0, false, -120.0, -25.4, 0.0], [200.0, 0.0, false, -120.0, 0.0, 0.0],
			[60.0, -.02, false, 40.0, 0.0, 26.0], [30.0, -.51, false, 80.0, 0.0, 61.0], [15.0, -1.0, false, 100.0, 0.0, 96.0], [15.0, 0.0, true, 100.0, 0.0, 117.0]]:
		train.speed = row[0] / 3.6; train.controller = row[1]; train.emergency = row[2]
		works._process(LONG)
		var got := [_angle(works.desk, "Needle_speed"), _angle(works.desk, "Handle_throttle"), _angle(works.desk, "Handle_a9")]
		for i in 3:
			if not _near(got[i], row[3 + i]): _end(); return "at %s: %s" % [row, got]
	_end()
	return true

## Not only the angles: which way things go, as the driver sees them.
func test_which_way_things_go():
	var made := _game()
	var train: Train = made[0].train; var works: Works = made[1]
	var wrong := PackedStringArray()
	works._process(LONG)
	var ball := Vector3(0, 0, .25); var lever := Vector3(-.06, 0, 0); var grip := Vector3(0, -.10, 0); var tip := Vector3(0, .07, 0)
	var rest := [_at(works, "Handle_throttle", ball), _at(works, "Handle_a9", grip), _at(works, "Needle_bogie_1", Vector3.ZERO)]
	# Zero stands at the lower left of the dial.
	var hub := _at(works, "Needle_speed", Vector3.ZERO); var zero := _at(works, "Needle_speed", tip)
	if not (zero.x < hub.x - .03 and zero.y < hub.y - .02): wrong.append("speed 0")
	train.speed = 50.0; train.controller = 1.0
	works._process(LONG)
	var full := _at(works, "Needle_speed", tip)
	if not (full.x > hub.x + .03 and full.y < hub.y - .02): wrong.append("speed 180")
	if not _at(works, "Handle_throttle", ball).z < rest[0].z - .08: wrong.append("power is pushed away from the driver")
	# The game's own pull, the power at 30 m/s (108 km/h): 150 kN of 322.6 on the WAP7.
	train.speed = 30.0; works._process(LONG)
	var share: float = made[1].values.pull
	if not _near(share, power / 30.0 / pull_max, .01): wrong.append("pull %f" % share)
	var rise: float = _at(works, "Needle_bogie_1", Vector3.ZERO).distance_to(rest[2])
	if not _near(rise, .040 * share, .0002): wrong.append("bogie meter %f" % rise)
	if not _at(works, "Handle_reverser", lever).z < _at(works, "Handle_reverser", Vector3.ZERO).z - .02: wrong.append("reverser forward")
	# To apply, the ball goes from near the driver round by the right (anticlockwise from above).
	train.controller = -1.0
	works._process(LONG)
	if not _at(works, "Handle_a9", grip).x > rest[1].x + .05: wrong.append("A9 applied")
	_end()
	return true if wrong.is_empty() else ", ".join(wrong)

func test_the_rear_cab_shows_the_same():
	var made := _game()
	var game: Shared.Game = made[0]; var works: Works = made[1]
	game.tv._flip = not game.tv._flip
	game.train.speed = 25.0; game.train.controller = .5
	works._process(LONG)
	var car: Node3D = game.tv.cars[0]
	var at := car.to_local(_part(works.desk, "Needle_speed").global_position)
	var ok: bool = works.values.cab == 2.0 and at.z > 7.5 and _near(_angle(works.desk, "Needle_speed"), 0.0) and _near(_angle(works.desk, "Handle_throttle"), -12.7) and works.desk.screens[0]._now[4] == 2
	_end()
	return ok

func test_the_display_shows_what_the_game_knows():
	var made := _game()
	var game: Shared.Game = made[0]; var works: Works = made[1]
	works._process(LONG)
	var screen = works.desk.screens[0]
	var still: Array = screen._now.duplicate()
	if still[0] != 0 or still[1] != 0 or still[2] != 0 or still[3] != 1 or still[4] != 1 or still[7]: _end(); return "at a stand: %s" % [still]
	game.train.speed = 5.0; game.train.controller = .5
	works._process(LONG)
	# Below the speed where the power is reached the greatest pull is that at a stand.
	if screen._now[0] != 18 or absf(screen._now[1] - pull_max * .5) > 1.0 or absf(screen._now[2] - pull_max * .5) > 1.0: _end(); return "half power: %s" % [screen._now]
	game.train.controller = 0.0; game.train.emergency = true
	works._process(LONG)
	var ok: bool = screen._now[1] == 0 and screen._now[2] == 0 and screen._now[7]
	# Nothing new to see: not drawn again.
	var painted: int = screen.painted
	for i in 60: works._process(.1)
	ok = ok and screen.painted == painted and screen.limit == limit
	_end()
	return true if ok else "emergency: %s, drawn %d after %d" % [screen._now, screen.painted, painted]

func test_switches_follow_lamps():
	var made := _game()
	var game: Shared.Game = made[0]; var works: Works = made[1]
	for row: Array in [[0, false, 0.0, 22.0, -22.0], [1, true, 22.0, 22.0, 22.0], [2, true, 22.0, -22.0, 22.0]]:
		game.tv.headlight_mode = row[0]; game.tv.cab_lamp = row[1]
		works._process(LONG)
		var got := [_angle(works.desk, "Switch_blpr"), _angle(works.desk, "Switch_zprd"), _angle(works.desk, "Switch_zlc")]
		if not (_near(got[0], row[2]) and _near(got[1], row[3]) and _near(got[2], row[4])): _end(); return "%s: %s" % [row, got]
	_end()
	return true
