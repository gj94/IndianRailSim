extends RefCounted
## The seat map (game/coach_directory.gd `seat_rows`/`seat_page`, the HUD's "seats" page):
## the user, 6 Dec 2026, "an option in menu to allow them to immediately move to any seat
## on any coach". A coach's seats as rows from the front of the train, left to right facing
## forward, taken seats marked.
const Directory := preload("res://game/coach_directory.gd")
const Hud := preload("res://game/hud.gd")

## The parts of a train view the directory reads.
class View extends Node3D:
	var specs: Array = []
	var cars: Array = []
	var formation: Array = []

class FakeTrain extends RefCounted:
	var cab_end := 1
	var passengers := {}

## Two cars in a row along -z, the leading one first. A 2+2 layout: two rows of four,
## the first row nearer the car's model front (-z); seats at x -1.2, -0.7 | 0.7, 1.2.
static func _view(second_turned: bool) -> View:
	var view := View.new()
	Engine.get_main_loop().root.add_child(view)
	var seats := []
	for z in [-2.0, 2.0]:
		for x in [-1.2, -.7, .7, 1.2]:
			seats.append({position = [x, 1.3, z], forward = [0, 0, -1 if z < 0 else 1]})
	for i in 2:
		var car := Node3D.new()
		view.add_child(car)
		car.position = Vector3(0, 0, -25.0 * (1 - i))   # car 0 leads, towards -z
		if i == 1 and second_turned: car.rotation.y = PI
		view.cars.append(car)
		view.specs.append({passengers = seats})
		view.formation.append({model = "icf_2s"})
	return view

func test_rows_run_from_the_front_and_left_to_right_facing_forward():
	var view := _view(false)
	var train := FakeTrain.new()
	train.passengers = {cars = [{seats = [-1, 7, -1, -1, -1, -1, -1, -1]}, {seats = []}]}
	var rows := Directory.seat_rows(view, train, 0, 2)
	view.free()
	if rows.size() != 2: return "rows %d, not 2" % rows.size()
	var first: Array = rows[0].map(func(s): return s.number)
	if first != [1, 2, 3, 4]: return "front row left to right is %s, not [1, 2, 3, 4]" % [first]
	if not rows[0][1].aisle_after or rows[0][0].aisle_after: return "the aisle is not after the second seat"
	if not (rows[0][0].window and rows[0][3].window and not rows[0][1].window): return "window seats are not the row's ends"
	if rows[0][1].free: return "seat 2 is taken and shown free"
	if not rows[0][2].here: return "the player's own seat is not marked"
	if not rows[0][0].ahead or rows[1][0].ahead: return "facing: front row should face forward, back row back"
	return true

func test_a_turned_coach_is_shown_the_way_the_train_runs():
	var view := _view(true)
	var train := FakeTrain.new()
	train.passengers = {cars = [{seats = []}, {seats = []}]}
	var rows := Directory.seat_rows(view, train, 1)
	view.free()
	# Turned round, the car's model back (+z) leads and its +x is on the left.
	var first: Array = rows[0].map(func(s): return s.number)
	if first != [8, 7, 6, 5]: return "front row of a turned coach is %s, not [8, 7, 6, 5]" % [first]
	return true if rows[0][0].ahead else "the turned coach's front row should face forward"

func test_the_seat_page_offers_every_free_seat_and_the_aisle():
	var view := _view(false)
	var train := FakeTrain.new()
	train.passengers = {cars = [{seats = [-1, 7, -1, -1, 3, -1, -1, -1]}, {seats = []}]}
	var page := Directory.seat_page(view, train, 0)
	view.free()
	var hud = Hud.new()
	Engine.get_main_loop().root.add_child(hud)
	hud.controller_options.seat_page = page
	hud.show_modal("seats")
	var chosen := []; var taken := 0; var aisle := false; var back := false
	for child in hud._buttons.get_children():
		if child is Button:
			aisle = aisle or child.get_meta("action", "") == "aisle:0"
			back = back or child.get_meta("action", "") == "coaches"
		for seat in child.get_children():
			if seat is Button:
				if seat.disabled: taken += 1
				else: chosen.append(seat.get_meta("action"))
	hud.free()
	if not (aisle and back): return "the page lacks the aisle or the way back"
	if taken != 2: return "%d seats shown taken, not 2" % taken
	return true if chosen.size() == 6 and "sit:0:0" in chosen and not "sit:0:1" in chosen else "free seats offered: %s" % [chosen]
