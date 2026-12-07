extends RefCounted
const Doors := preload("res://game/passage_doors.gd")
const Gangway := preload("res://game/gangway_connection.gd")
const Camera := preload("res://game/controller_camera.gd")
const VB := ["vb_dtc","vb_mc","vb_mc2","vb_tc_cc","vb_tc_ec","vb_ndtc_ec","vb_ndtc_ec2"]

func test_every_vande_bharat_car_has_two_saloon_sliding_doors():
	for model in VB:
		var list: Array=Doors.doors(model)
		if list.size()!=2:return "%s has %d saloon doors" % [model,list.size()]
		for d in list:
			if absf(d.half-.43)>.03:return "%s door width %.2f" % [model,d.half*2]
	for model in ["icf_gs","lhb_3a","wap7"]:
		if not Doors.doors(model).is_empty():return model+" should have no openable saloon doors"
	return true

func test_wc_doors_stay_drawn_and_saloon_doors_are_replaced():
	var boxes: Array=Gangway.load_profiles()["vb_tc_cc"].open_doors
	var kept: Array=boxes.filter(func(b):return Doors.keep_drawn(b))
	if kept.size()!=1:return "The WC door box should be kept drawn"
	if boxes.filter(func(b):return not Doors.keep_drawn(b)).size()!=2:return "Two saloon door boxes remain discarded for the leaves"
	return true

func test_closed_door_blocks_and_open_door_lets_the_walker_through():
	var d: Dictionary=Doors.doors("vb_tc_cc")[1]
	var before:=Vector2(0,d.z-.30)
	var into:=Vector2(0,d.z-.15)
	if not Doors.blocks(d,0.0,before,into):return "Closed door should block"
	if not Doors.blocks(d,.5,before,into):return "Half-open door still blocks the aisle"
	if Doors.blocks(d,1.0,before,into):return "Open door should let the walker through"
	if Doors.blocks(d,0.0,into,Vector2(0,d.z-.25)):return "Stepping back out of a doorway must be allowed"
	if Doors.blocks(d,0.0,Vector2(1.2,d.z-.3),Vector2(1.2,d.z-.15)):return "Only the doorway is blocked"
	if not Doors.occupied(d,Vector2(.1,d.z+.1)):return "Standing in the doorway should count as occupied"
	return true

func test_walker_faces_the_nearest_door_in_reach():
	var list: Array=Doors.doors("vb_mc")
	var d: Dictionary=list[0]
	var p:=Vector2(0,d.z+1.0)
	if Doors.facing(list,p,Vector2(0,-1))!=0:return "Facing the door from the saloon"
	if Doors.facing(list,p,Vector2(0,1))!=-1:return "Back turned should not target the door"
	if Doors.facing(list,Vector2(0,d.z+3.0),Vector2(0,-1))!=-1:return "Too far away"
	return true

func test_dpad_jump_is_replaced_by_walking_only_on_connected_coaches():
	var vb:=[]
	for m in ["vb_dtc","vb_mc","vb_tc_cc","vb_mc2"]:vb.append({model=m,reverse=false})
	for m in ["vb_mc2","vb_tc_cc","vb_mc","vb_dtc"]:vb.append({model=m,reverse=true})
	if not Camera.walk_connected(vb,0,7):return "Whole VB8 is connected on foot"
	if not Camera.walk_connected(vb,6,2):return "Reversed half connects back"
	var icf:=[{model="wap7",reverse=false},{model="icf_gs",reverse=false},{model="icf_2s",reverse=false}]
	if Camera.walk_connected(icf,0,1):return "WAP-7 has no gangway to the coaches"
	if not Camera.walk_connected(icf,1,2):return "ICF coaches are joined by a gangway"
	return true
