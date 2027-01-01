extends RefCounted
## Junction route indicators as drawn (game/route_feather_view.gd) and on the
## line-ahead card. Display only.
const FeatherView := preload("res://game/route_feather_view.gd")
const Card := preload("res://game/line_ahead_card.gd")
const Fixture := preload("res://tests/test_route_feathers.gd")

func test_arms_run_out_from_above_the_head_at_their_angle():
	var head_top := 6.64
	for side in ["left","right"]:
		var sign := 1.0 if side=="left" else -1.0
		var one: Array=FeatherView.lamp_positions(side,1)
		var two: Array=FeatherView.lamp_positions(side,2)
		var three: Array=FeatherView.lamp_positions(side,3)
		if one.size()!=5:return "Five lamps an arm"
		for k in 4:
			if (one[k+1].x-one[k].x)*sign<=0 or one[k+1].y<=one[k].y:return "Position 1 should rise outwards (%s)" % side
			if (two[k+1].x-two[k].x)*sign<=0 or not is_equal_approx(two[k+1].y,two[k].y):return "Position 2 should be level (%s)" % side
			if (three[k+1].x-three[k].x)*sign<=0 or three[k+1].y>=three[k].y:return "Position 3 should fall outwards (%s)" % side
		if not is_equal_approx(absf(one[4].x-one[0].x),absf(one[4].y-one[0].y)):return "Position 1 is not 45 degrees"
		for p: Vector3 in one+two:
			if p.y<=head_top:return "Lamp inside the head"
	return true

## The signal node faces the train (world_view.gd); "left" must land on the
## driver's left. Fixture trains run along +X, so their left is -Z.
func test_left_is_the_drivers_left():
	var fwd := Vector3(1,0,0)
	var basis := Basis.looking_at(-fwd,Vector3.UP)
	var lamp: Vector3=basis*FeatherView.lamp_positions("left",2)[4]
	var mid: Vector3=basis*FeatherView.ORIGIN
	return true if lamp.z<mid.z-.3 else "Left arm points to %s" % lamp

func test_the_arm_of_the_set_route_lights_and_the_rest_stay_dark():
	var w: RailWorld=Fixture.new().fixture()
	var node := Node3D.new()
	var arms := FeatherView.build(node,preload("res://sim/route_feathers.gd").arms(w,"S1"))
	var result: Variant=true
	if arms.keys().size()!=2 or not arms.has("left1") or not arms.has("left2"):result="Arms %s" % [arms.keys()]
	else:
		FeatherView.refresh(arms,w,"S1")
		if arms.values().any(func(m):return m.visible):result="Lit at danger"
		elif not w.set_route("S1","BUFFER:b1").ok:result="Route not set"
		else:
			FeatherView.refresh(arms,w,"S1")
			if not arms.left1.visible or arms.left2.visible:result="Wrong arm lit for b1"
			else:
				w.set_signal("S1",false)
				FeatherView.refresh(arms,w,"S1")
				if arms.values().any(func(m):return m.visible):result="Still lit at danger"
	node.free()
	return result

func test_a_signal_without_diverging_routes_gets_no_arms():
	var node := Node3D.new()
	var arms := FeatherView.build(node,[])
	var children := node.get_child_count()
	node.free()
	return arms.is_empty() and children==0

func test_the_card_shows_the_lit_feather_of_the_next_signal():
	var journey := {scheduled = true, distance_m = 4000.0, estimated_seconds = 300.0}
	var plain: Array=Card.plan(journey,{rows = []},func(_id):return true)
	if plain.any(func(i):return i.kind=="feather"):return "Feather row with nothing lit"
	var items: Array=Card.plan(journey,{rows = [], feather = {side = "right", position = 1, distance_m = 420.0}},func(_id):return true)
	var row: Dictionary={}
	for i: Dictionary in items:if i.kind=="feather":row=i
	if row.is_empty():return "No feather row"
	return true if (row.side=="right" and row.position==1 and row.far=="420 m") else "Row %s" % row
