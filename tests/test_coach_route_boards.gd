extends RefCounted
## Coach route boards (game/coach_route_boards.gd): found on the ICF and LHB coaches,
## lettered with the train's own number and route, left alone without a service.
const Boards := preload("res://game/coach_route_boards.gd")

func _train(id: String, name: String, from: String, to: String) -> Train:
	var t:=Train.new(id,100.0);t.service_name=name;t.journey={origin=from,destination=to}
	return t

func test_boards_are_found_on_both_sides():
	for spec in [["icf_sl",2],["lhb_3a",4]]:
		var model: Node3D=load("res://assets/models/ported/%s.glb" % spec[0]).instantiate()
		var found: Array=Boards.boards(model,spec[0])
		model.free()
		if found.size()!=spec[1]:return "%s: %d boards" % [spec[0],found.size()]
		if found.filter(func(b):return b.side>0).size()*2!=found.size():return "%s: not one per side" % spec[0]
	return true

func test_the_board_reads_the_service():
	var line:=Boards.line(_train("K1","Ernakulam Junction–Nagercoil Junction Passenger","Ernakulam Junction","Nagercoil Junction"))
	return true if line=="K1  ERNAKULAM JN – NAGERCOIL JN" else "Read: "+line

func test_a_train_without_a_service_keeps_its_boards_as_built():
	var model: Node3D=load("res://assets/models/ported/icf_sl.glb").instantiate()
	var before:=model.get_child_count()
	Boards.dress(model,"icf_sl",Train.new("EMPTY",100.0))
	var unchanged:=model.get_child_count()==before
	Boards.dress(model,"icf_sl",_train("M013","Kannur–Tirunelveli Mail / Express","Kannur","Tirunelveli"))
	# By what they say: the engine gives the second board of a coach a name of its own.
	var lettered:=model.find_children("*","Label3D",true,false).filter(func(l):return l.text=="M013  KANNUR – TIRUNELVELI").size()
	model.free()
	return true if (unchanged and lettered==2) else "unchanged=%s lettered=%d" % [unchanged,lettered]
