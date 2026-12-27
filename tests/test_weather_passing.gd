extends RefCounted
## The passing-train field, the spray's slots and the wash map (docs/wet-weather.md "A train goes past
## in the rain"). Presentation only.
const Passing := preload("res://game/weather_passing.gd")

class Car extends Node3D:
	pass
class View extends RefCounted:
	var cars := []
	var train = null

## Ten vehicles along +x, the first in front, its middle at `x`; a bend of `radius` (0: straight).
func _train(x: float) -> View:
	var view := View.new()
	for i in 10:
		var car := Car.new()
		Engine.get_main_loop().root.add_child(car)
		car.global_transform = Transform3D(Basis.looking_at(Vector3.RIGHT, Vector3.UP), Vector3(x - i * 23.0, 0, 0))
		view.cars.append(car)
	return view

func _free(view: View) -> void:
	for car in view.cars: car.free()

func _run(view: View, metres: float, delta: float, eye: Vector3, lift: float, origin := Vector3.ZERO) -> void:
	for car in view.cars: car.global_position.x += metres
	Passing.step(delta, {"T": view}, eye, origin, lift)

func test_dry_or_standing_nothing_is_worked_out():
	Passing.reset()
	var view := _train(0.0)
	for i in 20: _run(view, .5, 1.0 / 60.0, Vector3(0, 2, 5), 0.0)
	var dry := Passing.trains.size()
	Passing.reset()
	for i in 20: _run(view, 0.0, 1.0 / 60.0, Vector3(0, 2, 5), 1.0)
	var standing := Passing.trains.size()
	_free(view)
	if dry != 0: return "A train sprays on a dry track"
	if standing != 0: return "A standing train is in the field"
	return true

func test_the_field_follows_a_train():
	Passing.reset()
	var view := _train(-100.0)
	for i in 60: _run(view, .5, 1.0 / 60.0, Vector3(0, 2, 5), 1.0)
	if Passing.trains.size() != 1: _free(view); return "Expected one train"
	var t: Dictionary = Passing.trains[0]
	# Its first vehicle's middle is at -70: the nose half a vehicle ahead, the tail nine and a half behind.
	var bad := ""
	if absf(t.speed - 30.0) > 1.0: bad = "Speed %.1f m/s, not 30" % t.speed
	elif absf(t.nose_s + 58.5) > .6: bad = "Nose %.1f m from the eye, not -58.5" % t.nose_s
	elif absf(t.tail_s + 288.5) > .6: bad = "Tail at %.1f, not -288.5" % t.tail_s
	elif t.at.distance_to(Vector3.ZERO) > .1: bad = "Nearest point of its track at %s" % t.at
	elif t.dir.dot(Vector3.RIGHT) < .999: bad = "It runs %s" % t.dir
	elif absf(t.strength - 1.0) > .08: bad = "Strength %.2f at 108 km/h in a downpour" % t.strength
	# The floating origin jumps: no movement comes of it.
	if bad.is_empty():
		for car in view.cars: car.global_position.x -= 1024.0
		_run(view, .5, 1.0 / 60.0, Vector3(-1024, 2, 5), 1.0, Vector3(1024, 0, 0))
		if absf(Passing.trains[0].speed - 30.0) > 1.0: bad = "The origin's jump changed the speed to %.1f" % Passing.trains[0].speed
	# Running tail first (reversed formation, nose_s and tail_s the other way about).
	if bad.is_empty():
		Passing.reset()
		for i in 60: _run(view, -.5, 1.0 / 60.0, Vector3(-1024, 2, 5), 1.0)
		var r: Dictionary = Passing.trains[0]
		if r.dir.dot(Vector3.LEFT) < .999 or absf(r.nose_s - r.tail_s - 230.0) > .6: bad = "Reversed: runs %s, %.1f m long" % [r.dir, r.nose_s - r.tail_s]
	_free(view)
	return true if bad.is_empty() else bad

func test_spray_by_speed_and_water():
	if Passing.strength_at(3.0, 1.0) > .01: return "Spray at walking pace"
	if Passing.strength_at(15.0, 1.0) > Passing.strength_at(30.0, 1.0) * .3: return "Not by the square of the speed"
	if Passing.water_now(0.0, 0.0, 0.0) != 0.0: return "Water on a dry day"
	if Passing.water_now(1.0, 1.0, .8) < .95: return "A storm is not full"
	var after := Passing.water_now(0.0, .8, .6)
	if after <= .05 or after > .35: return "After the rain %.2f" % after
	return true

func test_the_air_beside_a_train():
	var along := Vector3.RIGHT; var right := Vector3.BACK
	var beside := Passing.air_beside(-60.0, 2.6, 1.0, 40.0, -200.0, 33.0, along, right)
	var far := Passing.air_beside(-60.0, 9.0, 1.0, 40.0, -200.0, 33.0, along, right)
	var bow := Passing.air_beside(40.0, 2.6, 1.0, 40.0, -200.0, 33.0, along, right)
	var before := Passing.air_beside(90.0, 2.6, 1.0, 40.0, -200.0, 33.0, along, right)
	var after := Passing.air_beside(-215.0, 2.6, 1.0, 40.0, -200.0, 33.0, along, right)
	var long_after := Passing.air_beside(-700.0, 2.6, 1.0, 40.0, -200.0, 33.0, along, right)
	if beside.x < 3.0 or absf(beside.z) > .5: return "Beside it %s" % beside
	if far.length() > .8: return "Nine metres off %s" % far
	if bow.z < 4.0: return "The nose pushes %s" % bow
	if before.length() > .1: return "Fifty metres before it %s" % before
	if after.x < 3.0: return "Just behind it %s" % after
	if long_after.length() > .05: return "Half a kilometre behind %s" % long_after
	return true

func test_the_wash_stays_and_dries():
	Passing.reset(); Passing.prepare()
	Passing.clock = 100.0
	var eye := Vector3(5000.0, 0, -7000.0)
	Passing.throw_wash(eye, Vector3.BACK, 1.0, 3.0, 1.0, eye)
	var u := Vector2i(posmod(5000, 128), posmod(-7000 + 2, 128))
	if Passing._wash_image.get_pixelv(u).r < .6: return "Nothing thrown at the coping"
	if Passing._wash_image.get_pixel(u.x, posmod(-7000 + 9, 128)).r > 0.0: return "Thrown seven metres"
	# The camera a long way on: that place is somewhere else's now.
	Passing.throw_wash(eye + Vector3(130, 0, 0), Vector3.BACK, 1.0, 3.0, 1.0, eye + Vector3(130, 0, 0))
	if Passing._wash_image.get_pixelv(u).r > 0.0: return "A wash 130 m back still in the map"
	var last := 2.0
	for age in [0.0, 10.0, 60.0, 300.0, 1200.0]:
		var left := Passing.wash_left(age)
		if left >= last: return "It does not dry"
		last = left
	if Passing.wash_left(60.0) < .45 or last > .05: return "Dries wrongly: %.2f after a minute, %.2f after twenty" % [Passing.wash_left(60.0), last]
	Passing.reset()
	return true

## Every shader that takes the field does so behind passing_any() (or the wash's own flag).
func test_dry_shaders_branch_out():
	for path in ["scenery_road", "crossing_water", "station_surface", "station_boundary", "weather_drip", "weather_eave_sheet", "weather_umbrella"]:
		var code := FileAccess.get_file_as_string("res://game/shaders/%s.gdshader" % path)
		if not "passing_any()" in code: return "%s has no passing_any()" % path
	return true

# --- Level crossings and bridges ---------------------------------------------------------

const Spray := preload("res://game/weather_spray.gd")

class Track:
	var path := [1]
	var s := 0.0
	var dir := 1
	func locate_behind(_graph, back: float) -> Dictionary: return {edge = "E", s = s - back * dir, dir = dir}
class Seen:
	var train := Track.new()
class Line:
	var graph = null
class Decks:
	var ready := true
	const ALL := [{kind = 3, a = 100.0, b = 107.0}, {kind = 0, a = 200.0, b = 300.0, under = 2.2, edge = 3.3, sides = 0, water = 2.0},
		{kind = 2, a = 400.0, b = 500.0, under = 1.35, edge = 4.2, sides = 1, water = 2.0}]
	func deck_at(_id: String, at: float) -> Dictionary:
		for d in ALL: if at >= d.a and at <= d.b: return d
		return {}

func _spray() -> Node:
	var spray := Spray.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(spray)
	spray.set_process(false)
	spray._faces_of = Line.new(); spray.structures = Decks.new()
	spray._faces = {"E": [[600.0, 700.0, 1.0]]}
	return spray

## A slot knows what it lies on: the road of a crossing, an open steel deck, a ballasted one, and
## a platform only on its own side.
func test_a_slot_knows_the_crossing_and_the_bridge():
	var spray := _spray(); var view := Seen.new(); var bad := ""
	for want in [[50.0, 0, 0], [104.0, 2, 2], [250.0, 3, 3], [450.0, 4, 4], [650.0, 0, 1]]:
		view.train.s = want[0]
		var got: Array = spray._walls(view, 0.0)
		if got[0] != want[1] or got[1] != want[2]: bad = "At %.0f m: %s" % [want[0], got]
	view.train.s = 650.0; view.train.dir = -1
	if spray._walls(view, 0.0) != [1, 0]: bad = "The other way the platform is on the left"
	spray.free()
	return true if bad.is_empty() else bad

## Only a crossing's road and a platform keep what is thrown on them: nothing on ballast or a bridge.
func test_the_road_of_a_crossing_is_washed_and_the_ballast_is_not():
	Passing.reset()
	var spray := _spray(); var at := Vector3(10, 0, 20); var bad := ""
	for want in [[0, 0], [1, 1], [2, 1], [3, 0], [4, 0]]:
		spray._landing.clear()
		spray._wash_at(at, Vector3.BACK, [want[0], 0], 1.0, at, 1.0)
		if spray._landing.size() != want[1]: bad = "On %d: %d washes" % [want[0], spray._landing.size()]
	spray._landing.clear(); spray._wash_at(at, Vector3.BACK, [2, 1], 1.0, at, 1.0)
	if bad.is_empty() and spray._landing[0][4] <= spray._landing[1][4]: bad = "The road's film goes no farther than a platform's"
	spray.free(); Passing.reset()
	return true if bad.is_empty() else bad

## A bridge sheds from its underside to the water, from its open side only, and stops after the tail.
func test_a_bridge_sheds_its_water():
	Passing.reset(); Passing.clock = 50.0
	var spray := _spray(); var view := Seen.new(); var bad := ""
	var l := {id = "T", way = 0.0, number = 0, open = []}
	for run in [[250.0, 1, 0.0], [450.0, 1, 100.0], [450.0, -1, -100.0]]:
		view.train.s = run[0]; view.train.dir = run[1]
		var walls: Array = spray._walls(view, 0.0)
		var at := Vector3(run[0], 8.0, 0.0); var dir: Vector3 = Vector3.RIGHT * float(run[1])
		var before: int = spray._shed
		var slot: int = spray._put(l, at, dir, 0.0, Passing.clock, 25.0, 1.0, walls)
		spray._shed_at(slot, at, dir, Passing.clock, 1.0)
		if spray._shed != before + 1: bad = "Nothing shed at %.0f" % run[0]; break
		var colour: Color = spray._sheds[before][3]
		if absf(colour.r - (8.0 - colour.g - 2.0)) > .01: bad = "Falls %.2f m to the water" % colour.r
		if absf(colour.b - run[2]) > 5.0: bad = "Sheds from the wrong side: %.1f" % colour.b
		if spray._slots[slot][7] != before: bad = "The slot does not know its shed"
	# On a slab at the ground there is nothing to fall.
	if bad.is_empty():
		var before: int = spray._shed
		spray._shed_at(0, Vector3(450, 3.6, 0), Vector3.RIGHT, 50.0, 1.0)
		if spray._shed != before: bad = "Water falls from a culvert on the ground"
	spray.free(); Passing.reset()
	return true if bad.is_empty() else bad
