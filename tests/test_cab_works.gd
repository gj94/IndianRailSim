extends RefCounted
## The shared system of the working cabs (game/cab/, docs/cabs/system.md), on a plain desk made in code.
const StandIn := preload("res://tests/cab_stand_in.gd")
const Works := preload("res://game/cab/works.gd")
const Desk := preload("res://game/cab/desk.gd")
const Values := preload("res://game/cab/values.gd")
const Classes := preload("res://game/cab/classes.gd")
const PortedFleet := preload("res://sim/layouts/ported_fleet.gd")
const View := preload("res://game/ported_train_view.gd")
const LONG := 100.0  # seconds: every part has arrived

class Cam extends RefCounted:
	var mode := 1
class Outside extends RefCounted:
	var outside := false
class Walker extends RefCounted:
	var active := false
	var bridge := {}
	var platform := Outside.new()
	var car := 0
	var position := Vector2.ZERO
class Horn extends RefCounted:
	var playing := false
class Engine_ extends RefCounted:
	var horn_player := Horn.new()
class Sound extends RefCounted:
	var engine := Engine_.new()
class Game extends RefCounted:
	var tv
	var train: Train
	var world
	var audio := Sound.new()
	var cam := Cam.new()
	var walker := Walker.new()

var _top: Node3D
var _views := {}

## A train of `choice` on a small railway, its view, and the works with the player in the cab.
func _game(choice: String, key: String) -> Array:
	StandIn.use(key)
	if _top == null:
		_top = Node3D.new(); (Engine.get_main_loop() as SceneTree).root.add_child(_top)
	var world: RailWorld = PortedFleet.build(choice)
	var train: Train = world.trains.values()[0]
	train.automatic = false
	var view = View.new()
	view.build(train, world.graph, _top, null)
	view.set_cab_view(true)
	var game := Game.new()
	game.tv = view; game.train = train; game.world = world
	var works := Works.new()
	works.game = game
	_top.add_child(works)
	works.set_process(false)
	return [game, works]

func _end() -> void:
	StandIn.done()
	if _top != null: _top.free()
	_top = null

func _angle(desk: Desk, part: String) -> float:
	var node := desk.model.find_child(part, true, false) as Node3D
	for p in desk.parts:
		if p.node == node: return p.turned
	return NAN

func _near(a: float, b: float) -> bool: return absf(a - b) < .05

func test_needles_and_handles_at_zero_middle_and_full():
	var made := _game("icf", "wap7")
	var game: Game = made[0]; var works: Works = made[1]
	var train := game.train
	for row: Array in [[0.0, 0.0, 120.0, 0.0, 0.0], [90.0, .5, 0.0, -20.0, 0.0], [180.0, 1.0, -120.0, -40.0, 0.0], [240.0, -.5, -120.0, 0.0, 45.0], [0.0, -1.0, 120.0, 0.0, 90.0]]:
		train.speed = row[0] / 3.6; train.controller = row[1]
		works._process(LONG); works._process(LONG)
		var got := [_angle(works.desk, "Needle_speed"), _angle(works.desk, "Handle_power"), _angle(works.desk, "Handle_brake")]
		for i in 3:
			if not _near(got[i], row[2 + i]): _end(); return "at %s: %s" % [row, got]
	# And the node really stands so.
	var needle := works.desk.model.find_child("Needle_speed", true, false) as Node3D
	var ok := _near(rad_to_deg(needle.rotation.z), 120.0)
	_end()
	return ok

func test_the_emergency_brake_and_the_automatic_driver_show():
	var made := _game("icf", "wap7")
	var game: Game = made[0]; var works: Works = made[1]
	var lamp := func() -> bool: return (works.desk.model.find_child("Lamp_emergency", true, false) as MeshInstance3D).material_override != null
	works._process(LONG)
	if lamp.call(): _end(); return "the emergency lamp is lit with no emergency"
	game.train.emergency = true
	works._process(LONG)
	if works.values.handle != -2.0 or works.values.brake_handle != 2.0 or works.values.cab != 1.0 or works.values.panto < 1.0: _end(); return "the notch of the emergency brake, or the pantograph"
	var ok: bool = lamp.call() and _near(_angle(works.desk, "Handle_brake"), 90.0) and _near(_angle(works.desk, "Needle_brake"), -270.0)
	if not ok: _end(); return "the emergency brake does not show"
	game.train.emergency = false; game.train.automatic = true; game.train.controller = .75
	works._process(LONG)
	var v := works.values
	if not (is_equal_approx(v.pull, .75) and is_equal_approx(v.pull_kn, .75 * v.pull_max_kn) and v.pull_max_kn > 200.0 and v.pull_max_kn < 400.0): _end(); return "the pull: %s of %s kN" % [v.pull_kn, v.pull_max_kn]
	game.train.speed = 30.0   # above the speed where all the power is used
	works._process(LONG)
	if v.pull > .74 or absf(v.pull_kn * 30.0 - .75 * game.train.max_power / 1000.0) > 1.0: _end(); return "the pull at speed: %s kN" % v.pull_kn
	ok = not lamp.call() and _near(_angle(works.desk, "Handle_power"), -30.0) and _near(_angle(works.desk, "Handle_brake"), 0.0)
	if not ok: _end(); return "the automatic driver's handle does not show"
	game.audio.engine.horn_player.playing = true
	works._process(LONG)
	ok = is_equal_approx((works.desk.model.find_child("Button_horn", true, false) as Node3D).position.y, 2.23 - .004)
	_end()
	return ok if ok else "the horn does not show"

## A tap changer (docs/cabs/system.md `notches`): whole steps in their time, none left in an emergency.
## The dead man's grip is held in the cab in use only; a train that stands holds itself with its brake.
func test_the_grip_and_the_brake_at_a_stand():
	var world: RailWorld = PortedFleet.build("memu3")
	var train: Train = world.trains.values()[0]
	train.automatic = false
	var values := Values.new()
	# speed, controller, in the cab in use -> grip, holding
	for row: Array in [[0.0, 0.0, true, 0.0, 1.0], [0.0, .3, true, 1.0, 1.0], [15.0, 0.0, true, 1.0, 0.0], [15.0, -.5, true, 1.0, 1.0], [15.0, 0.0, false, 0.0, 0.0], [0.0, 0.0, false, 0.0, 1.0]]:
		train.speed = row[0]; train.controller = row[1]
		values.read(train, row[2])
		if values.grip != row[3] or values.holding != row[4]: return "%s: grip %s, holding %s" % [row, values.grip, values.holding]
	return true

func test_notches_run_one_at_a_time():
	var v: Values = Values.new(); var t := Train.new("X", 700.0)
	var row := {steps = 32, time = .4}; var before := 0.0
	t.controller = .01; v.read(t); v.follow_notch(row, .016, true)
	if v.notch != 1.0 or v.notch_handle != 2.0: return "any order is the first notch: %s" % v.notch
	t.controller = .5; v.read(t)
	var seconds := 0.0
	while v.notch < 16.0 and seconds < 20.0:
		before = v.notch
		v.follow_notch(row, .05); seconds += .05
		if v.notch - before > 1.0 or (v.notch < 16.0 and (v.notch_way != 1.0 or v.notch_handle != 3.0)): return "not one at a time: %s" % v.notch
	if absf(seconds - 15 * .4) > .5: return "15 notches took %.2f s" % seconds
	v.follow_notch(row, .05)
	if v.notch_way != 0.0 or v.notch_handle != 2.0: return "it does not hold"
	t.controller = .25; v.read(t); v.follow_notch(row, .05)
	if v.notch_way != -1.0 or v.notch_handle != 1.0: return "it does not run down"
	t.emergency = true; v.read(t); v.follow_notch(row, .05)
	if v.notch != 0.0 or v.notch_handle != 0.0: return "the emergency brake leaves notch %s" % v.notch
	t.emergency = false; t.controller = 1.0; v.read(t); v.follow_notch({steps = 8}, .016)
	return true if v.notch == 8.0 else "without a time it is at once: %s" % v.notch

## `eye` and `desk_lamp` of a description, in both cabs.
func test_a_description_gives_its_own_eye_and_lamp():
	var made := _game("icf", "wap7")
	var game: Game = made[0]
	var marks := [{position = [-.6, 3.5, -7.9]}, {position = [.7, 3.4, 7.8]}]
	var old := Classes.given.duplicate()
	Classes.given.x = {eye = Vector3(-.66, 3.3, -7.7)}
	var ok: bool = Classes.eye("x", marks, false) == Vector3(-.66, 3.3, -7.7) and Classes.eye("x", marks, true) == Vector3(.66, 3.3, 7.7) \
		and Classes.eye("none", marks, true).is_equal_approx(Vector3(.7, 3.4, 7.8)) and Classes.eye("none", marks.slice(0, 1), true).is_equal_approx(Vector3(.6, 3.5, 7.9))
	Classes.given.erase("x")
	if not ok: _end(); return "the eye"
	Classes.given.wap7 = {desk_lamp = {at = Vector3(-.5, 3.0, -8.4), range = 1.3, energy = .25}, cab_light = {at = Vector3(.1, 3.74, -7.45), range = 3.2, energy = .8}}
	game.tv._lit_car = -2; game.tv.update_interior_lighting()
	var lamps: Array = game.tv._instrument_lamps
	ok = lamps[0].position == Vector3(-.5, 3.0, -8.4) and lamps[1].position == Vector3(.5, 3.0, 8.4) and is_equal_approx(lamps[1].omni_range, 1.3) and lamps[0].visible
	var fixtures: Array = game.tv._interior_fixtures
	ok = ok and fixtures[0].position == Vector3(.1, 3.74, -7.45) and fixtures[3].position == Vector3(-.1, 3.74, 7.45) and is_equal_approx(fixtures[3].omni_range, 3.2) \
		and is_equal_approx(fixtures[0].get_meta("base_energy"), .8) and is_equal_approx(fixtures[1].get_meta("base_energy"), .5)
	Classes.given = old
	_end()
	return true if ok else "the lamps"

## The cab lamp's switch (I) and the light agree, in a locomotive and in a unit; a unit's saloon keeps its lamps.
func test_the_cab_lamp_and_its_switch_agree():
	for row: Array in [["icf", "wap7"], ["vb8", "vb_dtc"], ["memu3", "ir_memu_dmc"]]:
		var made := _game(row[0], row[1])
		var game: Game = made[0]; var works: Works = made[1]
		var view = game.tv
		view.update_interior_lighting()
		var lit := []
		for on: bool in [true, false]:
			if view.cab_lamp != on: view.toggle_cab_lamp()
			works._process(LONG)
			lit.append([view._interior_fixtures[0].light_energy, view._interior_fixtures[1].light_energy, works.values.cab_lamp])
		var own: Dictionary = Classes.desk(row[1]).get("cab_light", {})
		if not own.is_empty() and view._interior_fixtures[0].position != own.at: _end(); return row[1] + ": the lamp is not in the cab"
		view.passenger_on = true
		view.tune_interior_lighting()
		if row[1] != "wap7" and view._interior_fixtures[0].position != Vector3(0, 3.14, -8.1): _end(); return row[1] + ": the lamp is not back in the saloon"
		var saloon: float = view._interior_fixtures[0].light_energy
		_end()
		if lit[0][0] <= 0.0 or lit[1][0] != 0.0 or lit[0][2] != 1.0 or lit[1][2] != 0.0: return "%s: %s" % [row[1], lit]
		if row[1] != "wap7" and (lit[1][1] <= 0.0 or saloon <= 0.0): return "the saloon went dark: %s %s" % [lit, saloon]
	return true

func test_parts_follow_and_never_swing_past():
	var made := _game("icf", "wap7")
	var game: Game = made[0]; var works: Works = made[1]
	works._process(.016)
	game.train.controller = 1.0
	var last := 0.0
	for i in 60:
		works._process(.016)
		var now := _angle(works.desk, "Handle_power")
		if now > last + .001 or now < -40.001: _end(); return "not steady: %f after %f" % [now, last]
		if i == 0 and now < -30.0: _end(); return "it jumped"
		last = now
	_end()
	return true if _near(last, -40.0) else "it did not arrive: %f" % last

func test_nothing_is_written_when_nothing_changes():
	var made := _game("icf", "wap7")
	var game: Game = made[0]; var works: Works = made[1]
	game.train.speed = 20.0; game.train.controller = .4
	for i in 300: works._process(.016)
	var written := works.desk.written; var painted: int = works.desk.screens[0].painted
	for i in 300: works._process(.016)
	var ok: bool = works.desk.written == written and works.desk.screens[0].painted == painted and painted == 1
	game.train.speed = 21.0
	works._process(.3)
	ok = ok and works.desk.screens[0].painted == 2 and works.desk.written > written
	_end()
	return ok

func test_both_cabs_and_changing_ends():
	# The locomotive's rear cab: the whole desk turned about, beside the other end.
	var made := _game("icf", "wap7")
	var game: Game = made[0]; var works: Works = made[1]
	works._process(.016)
	var front := works.desk.model.find_child("Needle_speed", true, false) as Node3D
	var car: Node3D = game.tv.cars[0]
	var ok := car.to_local(front.global_position).z < -8.0 and car.to_local(front.global_position).x < 0.0
	game.train.speed = 25.0
	game.tv._flip = not game.tv._flip   # it has run round: it leads with its other end
	works._process(.016)
	var at := car.to_local(front.global_position)
	ok = ok and works.desk != null and works.desk.get_parent() == car and at.z > 8.0 and at.x > 0.0 and _near(_angle(works.desk, "Needle_speed"), 0.0)
	_end()
	if not ok: return "the locomotive's rear cab"
	# A Vande Bharat's other end is another vehicle.
	made = _game("vb8", "vb_dtc")
	game = made[0]; works = made[1]
	works._process(.016)
	var first: bool = works.desk != null and works.desk.get_parent() == game.tv.cars[0]
	game.train.cab_end = 2
	works._process(.016)
	var desks: int = game.tv.cars.map(func(c: Node3D) -> int: return c.find_children("WorkingDesk*", "", true, false).size()).reduce(func(a, b): return a + b)
	ok = first and works.desk.get_parent() == game.tv.cars[-1] and desks == 1
	_end()
	return ok if ok else "changing ends on a Vande Bharat"

func test_only_the_players_cab_has_one_and_leaving_takes_it_out():
	var made := _game("icf", "wap7")
	var game: Game = made[0]; var works: Works = made[1]
	var other = View.new()
	other.build(game.train, game.world.graph, _top, null)
	works._process(.016)
	if works.desk == null: _end(); return "no desk in the player's cab"
	for car: Node3D in other.cars:
		for part: Node in car.find_children("*", "", true, false):
			if part is SubViewport or str(part.name).begins_with("Needle_") or str(part.name) == "WorkingDesk": _end(); return "another train has " + str(part.name)
	game.tv.set_cab_view(false); game.cam.mode = 0
	works._process(.016)
	var ok: bool = works.desk == null and game.tv.cars[0].find_children("WorkingDesk*", "", true, false).is_empty()
	# Looking out of the cab window it stays; as a passenger it does not.
	game.cam.mode = 3
	works._process(.016)
	ok = ok and works.desk != null
	game.tv.passenger_head_out = true
	works._process(.016)
	ok = ok and works.desk == null
	_end()
	return ok if ok else "leaving the cab"

## The resting desk (tools/cab_desk_split.py): a node of its own, finished as the interior it came from, shown
## in every cab but the one with the working desk.
func test_the_resting_desk_is_hidden_only_behind_the_working_one():
	for row: Array in [["icf", "wap7", ["A", "B"]], ["vb8", "vb_dtc", [""]]]:
		var made := _game(row[0], row[1])
		var game: Game = made[0]; var works: Works = made[1]
		var rests := []
		for end: String in row[2]:
			var end_name: String = "Visual_CAB_" + (end + "_" if end != "" else "")
			var rest := game.tv.models[0].find_child(end_name + "DESK_REST", true, false) as MeshInstance3D
			var room := game.tv.models[0].find_child(end_name + "INTERIOR", true, false) as MeshInstance3D
			if rest == null or room == null or rest.get_parent() != room.get_parent(): _end(); return row[1] + end + ": no resting desk beside the interior"
			rests.append(rest)
			for what: String in ["layers", "visibility_range_end", "visibility_range_end_margin", "cast_shadow", "transform", "visible"]:
				if rest.get(what) != room.get(what): _end(); return "%s: %s is %s, the interior's %s" % [rest.name, what, rest.get(what), room.get(what)]
			if (rest.material_overlay == null) != (room.material_overlay == null): _end(); return "the grime of " + rest.name
			if not game.tv.interior_meshes[0].has(rest): _end(); return "not put away with the interior: " + rest.name
			var finishes := {}
			for i in room.mesh.get_surface_count(): finishes[room.get_active_material(i).resource_name] = room.get_active_material(i)
			for i in rest.mesh.get_surface_count():
				var material := rest.get_active_material(i)
				if not material is ShaderMaterial or not material.has_meta("optical_glass"): _end(); return "not the author's finish: " + material.resource_name
				if row[1] == "wap7" and finishes.get(material.resource_name, material) != material: _end(); return "a copy of " + material.resource_name
		works._process(.016)
		var ok: bool = not rests[0].visible and not game.tv.interior_meshes[0].has(rests[0]) and rests.slice(1).all(func(r: MeshInstance3D) -> bool: return r.visible)
		game.tv.set_cab_view(false); game.cam.mode = 0
		works._process(.016)
		ok = ok and rests.all(func(r: MeshInstance3D) -> bool: return r.visible and game.tv.interior_meshes[0].count(r) == 1)
		_end()
		if not ok: return row[1] + ": hidden or shown at the wrong time"
	return true

func test_walking_from_cab_to_cab():
	var made := _game("icf", "wap7")
	var game: Game = made[0]; var works: Works = made[1]
	game.tv.set_cab_view(false); game.cam.mode = 4; game.train.controller = .5
	game.walker.active = true
	var seen := []
	for z: float in [-8.0, -5.0, -3.0, 3.0, 8.0]:
		game.walker.position = Vector2(0, z)
		works._process(LONG)
		seen.append("" if works.desk == null else ("back" if works._back else "front"))
	var ok := seen == ["front", "front", "", "", "back"]
	# A cab whose own room lies nearer the middle, as the diesels': kept to its back wall.
	var old := Classes.given.duplicate()
	var near: Dictionary = Classes.desk("wap7").duplicate()
	near.room = {mesh = "Visual_CAB_MACHINERY_INTERIOR", from = Vector3(-1.5, 1.6, -6.2), to = Vector3(1.5, 4.1, -3.86)}
	Classes.given.wap7 = near
	for z: float in [-5.0, -3.9, -3.6]:
		game.walker.position = Vector2(0, z)
		seen.append("" if works.where().is_empty() else "in")
	Classes.given = old
	ok = ok and seen.slice(5) == ["in", "in", ""]
	game.walker.position = Vector2(0, 8.0)
	# Nobody drives from the rear cab: its handles are at rest, its speedometer is not.
	game.train.speed = 25.0
	works._process(LONG)
	ok = ok and _near(_angle(works.desk, "Handle_power"), 0.0) and _near(_angle(works.desk, "Needle_speed"), 0.0)
	game.walker.platform.outside = true
	works._process(.016)
	ok = ok and works.desk == null
	_end()
	return ok if ok else str(seen)

func test_changing_trains_takes_the_desk_along():
	var made := _game("icf", "wap7")
	var game: Game = made[0]; var works: Works = made[1]
	works._process(.016)
	var first = game.tv
	var view = View.new()
	view.build(game.train, game.world.graph, _top, null)
	view.set_cab_view(true)
	first.set_cab_view(false)
	game.tv = view
	works._process(.016)
	var ok: bool = works.desk.get_parent() == view.cars[0] and first.cars[0].find_children("WorkingDesk*", "", true, false).is_empty()
	# A desk lost with a vehicle taken away is made again.
	view.cars[0].free()
	view.cars.clear()
	game.tv = first; first.set_cab_view(true)
	works._process(.016)
	ok = ok and is_instance_valid(works.desk) and works.desk.get_parent() == first.cars[0]
	_end()
	return ok

func test_the_description_is_checked():
	var desk := Desk.new()
	desk.setup("wap7", StandIn.DESK)
	var right := desk.problems()
	desk.free()
	var wrong := StandIn.DESK.duplicate(true)
	wrong.parts[0].node = "Needle_none"; wrong.parts[1].value = "steam"; wrong.erase("still")
	desk = Desk.new()
	desk.setup("wap7", wrong)
	var found := desk.problems()
	desk.free()
	return true if right.is_empty() and found.size() == 4 else "%s / %s" % [right, found]

## The classes that are there: every name in a description is in its model, and what does not move is listed.
func test_the_classes_descriptions():
	for key: String in Classes.DESKS:
		var row := Classes.desk(key)
		if row.is_empty() or not ResourceLoader.exists(row.model): continue
		var desk := Desk.new()
		desk.setup(key, row)
		var found := desk.problems()
		desk.free()
		if not found.is_empty(): return "%s: %s" % [key, found]
	return true

## The floor of a cab with a room of its own is baked anew (tools/blender/bake_cab_floor.py): one stands up
## beside the seat, walks out of the cab and comes back in.
func test_the_floor_of_a_new_room_leads_out_and_in():
	preload("res://game/cab/floors.gd").add()      # (some are in assets/models/cabs/floors.json)
	var grids: Dictionary = preload("res://game/train_walk.gd")._profiles
	for key: String in Classes.DESKS:
		var d := Classes.desk(key)
		if not d.has("room"): continue
		if not grids[key].has("cab_from"): return key + ": the old floor"
		var nav := preload("res://game/interior_navigation.gd").new(grids[key])
		for side: float in ([1.0, -1.0] if key in ["ir_wap4", "ir_wap5", "ir_wdp4d"] else [1.0]):
			var seat := Vector2(d.eye.x, d.eye.z) * side
			var stand: Dictionary = nav.nearest(seat, false, 1.2)
			if stand.is_empty(): return "%s: nowhere to stand by the seat" % key
			var inward := int(signf(-seat.y))
			var out := {}
			for way: Dictionary in nav.room_exits(stand.point):
				if way.direction == inward: out = way.bridge
			if out.is_empty() and absf(nav.end_point(stand.point, inward).get("point", seat).y) > 5.0: return "%s: no way out of the cab from %s" % [key, stand.point]
			if out.is_empty(): continue
			var home := false
			for way: Dictionary in nav.room_exits(out.point):
				if way.direction == -inward and not way.bridge.is_empty() and seat.distance_to(way.bridge.point) < 1.8: home = true
			if not home: return "%s: no way back into the cab" % key
	return true
