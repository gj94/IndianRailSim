extends RefCounted
const Space := preload("res://game/listening_space.gd")

func test_gangway_weight_only_at_connected_coach_ends():
	if Space.gangway_weight("icf_gs",Vector3(0,2,0))>0:return "Saloon is not a gangway"
	if Space.gangway_weight("icf_gs",Vector3(0,2,11.2))<.99:return "Past the ICF join is the gangway"
	if Space.gangway_weight("icf_gs",Vector3(0,2,-11.2))<.99:return "Both ICF ends have gangways"
	if Space.gangway_weight("vb_dtc",Vector3(0,2,-11.9))>0:return "DTC cab end has no gangway"
	if Space.gangway_weight("wap7",Vector3(0,2,11.9))>0:return "WAP-7 has no gangway"
	if Space.gangway_weight("icf_gs",Vector3(1.2,2,11.2))>0:return "The vestibule beside the gangway is not in it"
	return true

func test_own_wheels_are_louder_and_brighter_in_the_gangway_than_the_vestibule():
	for model in ["icf_gs","lhb_3a","vb_mc"]:
		var vestibule:=Space.compartment(model,Vector3(0,2,9.8),24,0)
		var gangway:=Space.compartment(model,Vector3(0,2,12.2),24,0)
		var a:=Space.response(vestibule,true,"track")
		var b:=Space.response(gangway,true,"track")
		if b.x<=a.x*1.2 or b.y<=a.y:return "%s gangway %s vs vestibule %s" % [model,b,a]
	var icf:=Space.response(Space.compartment("icf_gs",Vector3(0,2,11.5),23,0),true,"track")
	var vb:=Space.response(Space.compartment("vb_mc",Vector3(0,2,12.2),24,0),true,"track")
	if icf.x<=vb.x:return "An open ICF gangway is louder than a sealed VB one"
	return true

func test_icf_gangway_lets_the_slipstream_in_but_not_a_vb_one():
	# An AC coach: a non-AC saloon is already open to the air through its windows.
	var icf:=Space.response(Space.compartment("icf_3a",Vector3(0,2,11.5),23,0),true,"wind")
	var saloon:=Space.response(Space.compartment("icf_3a",Vector3(0,2,0),23,0),true,"wind")
	var vb:=Space.response(Space.compartment("vb_mc",Vector3(0,2,12.2),24,0),true,"wind")
	if icf.x<saloon.x*1.5:return "ICF gangway wind %s saloon %s" % [icf,saloon]
	if vb.x>icf.x*.5:return "VB gangway is sealed"
	return true
