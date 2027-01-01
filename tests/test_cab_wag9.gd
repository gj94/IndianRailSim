extends "res://tests/test_cab_wap7.gd"
## The WAG-9's working cab (game/cab/wag9.gd). Its desk is the WAP7's, so every test of that one is made here too,
## on a WAG-9; its room, its floor (game/cab/floors.gd) and its lamps are its own.
const Wag9 := preload("res://game/cab/wag9.gd")
const Classes := preload("res://game/cab/classes.gd")
const Walk := preload("res://game/train_walk.gd")
const Gangway := preload("res://game/gangway_connection.gd")
const Platform := preload("res://game/platform_walk.gd")
const Freight := preload("res://tests/freight_view.gd")
const Navigation := preload("res://game/interior_navigation.gd")

func _init() -> void:
	stock = "wag9"; key = "wag9"; described = Wag9.DESK; limit = 100; pull_max = 458.0

## With wagons behind it, so heavy that the locomotive's whole pull is asked for (alone it weighs 123 t).
func _game() -> Array: return freight(self, stock, pull_max)

static func freight(test, which: String, kilonewtons: float) -> Array:
	test._top = Node3D.new(); (Engine.get_main_loop() as SceneTree).root.add_child(test._top)
	var world: RailWorld = PortedFleet.build("icf")
	var train: Train = world.trains.values()[0]
	Freight.make(train, which, 0.0)
	train.mass = kilonewtons * 1000.0
	train.automatic = false
	var view = Freight.new()
	view.build(train, world.graph, test._top, null)
	view.set_cab_view(true)
	var game := Shared.Game.new()
	game.tv = view; game.train = train; game.world = world
	var works := Works.new()
	works.game = game
	test._top.add_child(works)
	works.set_process(false)
	return [game, works]

func test_the_display_names_the_class():
	var made := _game(); var works: Works = made[1]
	works._process(LONG)
	var screen = works.desk.screens[0]
	var ok: bool = screen.kind == "WAG9" and screen.number == "31034"
	_end()
	return ok

## What stood in the plain cab is hidden while the working one is in; the shell, the glass and the floor are not touched.
func test_the_plain_desk_makes_way():
	var made := _game(); var game: Shared.Game = made[0]; var works: Works = made[1]
	var model: Node3D = game.tv.models[0]
	for end: String in ["A", "B"]:
		var rest := model.find_child("Visual_CAB_%s_DESK_REST" % end, true, false) as MeshInstance3D
		var shell := model.find_child("Visual_CAB_%s" % end, true, false) as MeshInstance3D
		if rest == null or shell == null: _end(); return "no resting desk in cab " + end
	works._process(LONG)
	var front := model.find_child("Visual_CAB_A_DESK_REST", true, false) as MeshInstance3D
	var rear := model.find_child("Visual_CAB_B_DESK_REST", true, false) as MeshInstance3D
	var shell := model.find_child("Visual_CAB_A", true, false) as MeshInstance3D
	var ok: bool = not front.visible and rear.visible and shell.visible
	game.tv.set_cab_view(false); game.cam.mode = 0
	works._process(LONG)
	ok = ok and front.visible
	_end()
	return ok

## Lit as a locomotive: daylight through the windscreens, a lamp in each cab that the switch turns off.
func test_the_cab_is_lit():
	var made := _game(); var view = made[0].tv
	view._lit_car = -2; view.update_interior_lighting()
	var ok: bool = view._window_fills[0].visible and view._cab_bounce[0].visible and view._instrument_lamps[0].visible \
		and view._instrument_lamps[0].position == Wag9.DESK.desk_lamp.at and view._interior_fixtures[0].light_energy > 0.0
	if view.cab_lamp: view.toggle_cab_lamp()
	view.tune_interior_lighting()
	ok = ok and view._interior_fixtures[0].light_energy == 0.0
	_end()
	return ok

## One can stand up in both cabs, reach the desk and the side doors, and step out at a platform.
func test_standing_up_and_out():
	preload("res://game/cab/floors.gd").add()
	return walkable(key, described.eye, 2)

static func walkable(key: String, eye: Vector3, cabs: int):
	if not Walk._profiles.has("wap7") or not Gangway.profiles.has("wap7") or not Platform._doors.has("wap7"): return "the other vehicles' floors are gone"
	if not Walk._profiles.has(key) or not Gangway.profiles.has(key) or not Platform._doors.has(key): return "no floor for " + key
	for grid: Dictionary in [Walk._profiles[key], Gangway.profiles[key]]:
		var nav := Navigation.new(grid)
		for side: float in ([1.0, -1.0] if cabs == 2 else [1.0]):
			var seat := Vector2(eye.x, eye.z) * side
			var up: Dictionary = nav.nearest(seat, false, 2.5, 40)
			if up.is_empty() or up.distance > 1.1: return "nowhere to stand by the seat of %s: %s" % [key, up]
			if absf(nav.floor_height(up.point) - 1.7) > .16: return "the floor is at %.2f" % nav.floor_height(up.point)
			var here: Array = nav.component(up.point, true)
			var doors := 0
			for door: Dictionary in Platform._doors[key].doors:
				if signf(door.point[1]) != signf(seat.y): continue
				var step: Dictionary = nav.nearest(Vector2(door.point[0] * .6, door.point[1]), false, 1.7, 40)
				if step.is_empty() or not here.has(nav.cell(step.point)): return "the door at %s is not reached" % [door.point]
				doors += 1
			if doors != 2: return "%d doors in a cab of %s" % [doors, key]
	return true

## The room is whole: walls to every side of the driver's eye but where the windows are, a floor, a ceiling.
func test_the_room_closes_round_the_driver():
	return closed(key, described, func(p: Vector3) -> bool: return p.y > 2.66 and p.y < 3.60,
		func(p: Vector3) -> bool: return absf(p.x) < .362 and p.y < 3.50)

## `window(p)`: where a way out leaves the cab, 1.50 m to a side or at the front, may be in a window; `door(p)`: at
## the back wall, may be the doorway to the machine room (its door is the body's own).
static func closed(key: String, description: Dictionary, window: Callable, door: Callable, back: float = -6.95):
	var desk := Desk.new(); desk.setup(key, description)
	var faces := PackedVector3Array()
	for name: String in ["Room", "Fittings", "Desk"]:
		var node: MeshInstance3D = desk.model.find_child(name, true, false)
		if node == null: desk.free(); return "no " + name
		for s in node.mesh.get_surface_count():
			var arrays := node.mesh.surface_get_arrays(s); var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			for i: int in arrays[Mesh.ARRAY_INDEX]: faces.append(node.transform * v[i])
	desk.free()
	var room := TriangleMesh.new(); room.create_from_faces(faces)
	var eye: Vector3 = description.eye; var open := PackedStringArray(); var out := 0; var seen := 0
	for i in 72:
		for j in range(-8, 9):
			var a := TAU * i / 72.0; var b := j * PI / 18.0
			var way := Vector3(sin(a) * cos(b), sin(b), -cos(a) * cos(b)); var hit := room.intersect_ray(eye, way); seen += 1
			if not hit.is_empty(): continue
			var t := INF
			if absf(way.x) > .001: t = minf(t, (1.50 * signf(way.x) - eye.x) / way.x)
			if way.z < -.001: t = minf(t, (-9.25 - eye.z) / way.z)
			var p := eye + way * t; out += 1
			if way.z > .001 and door.call(eye + way * ((back - eye.z) / way.z)): continue
			if not window.call(p): open.append("%d/%d at %s" % [i * 5, j * 10, p.snapped(Vector3.ONE * .01)])
	if not open.is_empty(): return "open at " + ", ".join(open.slice(0, 6))
	return true if out > seen / 20 and out < seen / 3 else "%d of %d ways lead out" % [out, seen]
