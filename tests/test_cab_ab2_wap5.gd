extends "res://tests/test_cab_wap7.gd"
## The Amrit Bharat's WAP5 (game/cab/ab2_wap5.gd). Its desk is the WAP5's, which is the WAP7's, so every test of that
## one is made here too, on the push-pull train; its room and its floor are its own, and its blunt cab has no desk.
const Ab2 := preload("res://game/cab/ab2_wap5.gd")
const Wag9Test := preload("res://tests/test_cab_wag9.gd")
const Walk := preload("res://game/train_walk.gd")
const Gangway := preload("res://game/gangway_connection.gd")
const Navigation := preload("res://game/interior_navigation.gd")

func _init() -> void:
	stock = "ab2"; key = "ab2_wap5"; described = Ab2.DESK; limit = 130
	pull_max = 258.0        # of this locomotive: half the train's
	power = 4400.0          # the same

func test_the_display_names_the_locomotive():
	var made := _game(); var works: Works = made[1]
	works._process(LONG)
	var screen = works.desk.screens[0]
	var ok: bool = screen.kind == "WAP5" and screen.number == "35028"
	_end()
	return ok

## From either end of the train the player sits behind a windscreen of a nose: the desk stands in the front cab of that
## locomotive, unturned, and its plain desk is away.
func test_both_ends_of_the_train():
	for end in [1, 2]:
		var made := _game(); var game: Shared.Game = made[0]; var works: Works = made[1]
		game.train.cab_end = end
		works._process(LONG)
		var place := works.where()
		var last: int = game.tv.cars.size() - 1
		var ok: bool = not place.is_empty() and place.index == (last if end == 2 else 0) and not place.back and place.in_use and works.desk != null
		var rest: MeshInstance3D = game.tv.models[last if end == 2 else 0].find_child("Visual_CAB_A_DESK_REST", true, false)
		ok = ok and rest != null and not rest.visible and game.tv.models[0].find_child("Visual_CAB_B_DESK_REST", true, false) == null
		_end()
		if not ok: return "driven from cab %d: %s" % [end, place]
	return true

## The body's panels turned inwards before the side windows are away while one sits there, and back afterwards.
func test_nothing_of_the_body_stands_before_the_side_windows():
	var made := _game(); var game: Shared.Game = made[0]; var works: Works = made[1]
	works._process(LONG)
	var blinds := game.tv.models[0].find_child("Visual_CAB_A_DESK_REST_BLINDS", true, false) as MeshInstance3D
	var away := blinds != null and not blinds.visible
	works.take_out()
	var back: bool = blinds != null and blinds.visible and blinds in game.tv.interior_meshes[0]
	_end()
	return true if away and back else "away %s, back %s" % [away, back]

## The headlamps stand over the windscreen, and their wide light casts no shadow: it must not fall on the desk.
func test_no_headlight_falls_on_the_desk():
	var made := _game(); var game: Shared.Game = made[0]; var works: Works = made[1]
	works._process(LONG)
	var bad := ""
	for lamp: SpotLight3D in game.tv.lamps[0]:
		for light: Light3D in [lamp] + lamp.find_children("*", "Light3D", true, false):
			for mesh: VisualInstance3D in works.desk.model.find_children("*", "MeshInstance3D", true, false):
				if light.light_cull_mask & mesh.layers: bad = "%s lights %s" % [light.name, mesh.name]
				if mesh.layers & 2 == 0: bad = "%s is out of the cab's own light" % mesh.name
	_end()
	return true if bad.is_empty() else bad

func test_standing_up_and_out():
	preload("res://game/cab/floors.gd").add()
	var doors := [Vector2(-1.542, -7.625), Vector2(1.542, -7.625)]
	for grid: Dictionary in [Walk._profiles[key], Gangway.profiles[key]]:
		var nav := Navigation.new(grid)
		var up: Dictionary = nav.nearest(Vector2(described.eye.x, described.eye.z), false, 2.5, 40)
		if up.is_empty() or up.distance > 1.1: return "nowhere to stand by the seat: %s" % [up]
		if absf(nav.floor_height(up.point) - 1.76) > .03: return "the floor is at %.3f" % nav.floor_height(up.point)
		var here: Array = nav.component(up.point, true)
		for door: Vector2 in doors:
			var step: Dictionary = nav.nearest(Vector2(door.x * .6, door.y), false, 1.7, 40)
			if step.is_empty() or not here.has(nav.cell(step.point)): return "the door at %s is not reached" % door
	return true

## Walls all round but for the windscreen, the two windows of each side and the doorway behind.
func test_the_room_closes_round_the_driver():
	var eye: Vector3 = described.eye
	return Wag9Test.closed(key, described, func(p: Vector3) -> bool:
		# Ahead: where the way goes through the raked windscreen, if that comes first.
		var way := p - eye; var rake := -way.z + .79 * way.y
		if rake > .001: p = eye + way * minf(1.0, (9.087 - .79 * (eye.y - 2.8) + eye.z) / rake)
		return p.y > 2.58 and p.y < 3.60,
		func(p: Vector3) -> bool: return absf(p.x) < .362 and p.y < 3.50, -7.245)

## The blunt cab is never driven from: one who walks there finds the plain desk.
func test_the_rear_cab_shows_the_same():
	var made := _game(); var game: Shared.Game = made[0]; var works: Works = made[1]
	game.tv.set_cab_view(false); game.cam.mode = 0
	game.walker = Shared.Walker.new(); game.walker.active = true; game.walker.position = Vector2(0, 7.4)
	works._process(LONG)
	var ok: bool = works.desk == null and works.where().is_empty()
	game.walker.position = Vector2(0, -7.6)
	works._process(LONG)
	ok = ok and works.desk != null
	_end()
	return ok
