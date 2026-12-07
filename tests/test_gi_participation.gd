extends RefCounted
## Which geometry feeds SDFGI (game/gi_participation.gd).
const Gi := preload("res://game/gi_participation.gd")

func _instances(name: String, size: Vector3, kind: String="") -> MultiMeshInstance3D:
	var node:=MultiMeshInstance3D.new();node.name=name
	var mesh:=BoxMesh.new();mesh.size=size
	var mm:=MultiMesh.new();mm.transform_format=MultiMesh.TRANSFORM_3D;mm.mesh=mesh;mm.instance_count=4
	node.multimesh=mm
	if not kind.is_empty():node.set_meta("scenery_kind",kind)
	return node

func _mesh(name: String, size: Vector3) -> MeshInstance3D:
	var node:=MeshInstance3D.new();node.name=name
	var mesh:=BoxMesh.new();mesh.size=size;node.mesh=mesh
	return node

func test_buildings_terrain_and_platforms_cast_small_things_do_not():
	var keep:=[_mesh("Geography_ground",Vector3(512,30,512)),_mesh("Platform",Vector3(300,1,8)),_instances("District_house",Vector3(9,7,8),"laterite_cottage")]
	var drop:=[_mesh("Bench",Vector3(1.2,.9,.5)),_instances("District_grass_tuft",Vector3(.5,.4,.5),"grass_tuft"),_mesh("Sleepers",Vector3(2.7,.2,.3)),_mesh("OHE_wire",Vector3(60,.1,.1))]
	var ok:=true
	for node in keep:ok=ok and Gi.casts(node)
	for node in drop:ok=ok and not Gi.casts(node)
	for node in keep+drop:node.free()
	return true if ok else "wrong participation for a kept or dropped kind"

func test_trees_are_left_out_but_their_shadow_proxies_cast():
	var tree:=_instances("Trackside_tf3_KL_LS_Coconut_Tall_A",Vector3(6,14,6),"tf3_KL_LS_Coconut_Tall_A")
	var district:=_instances("District_rain_tree",Vector3(12,10,12),"rain_tree")
	var proxy:=_instances("TreeShadow_tf3_KL_LS_Coconut_Tall_A",Vector3(6,14,6),"tf3_KL_LS_Coconut_Tall_A")
	var ok:=not Gi.casts(tree) and not Gi.casts(district) and Gi.casts(proxy)
	for node in [tree,district,proxy]:node.free()
	return true if ok else "trees should be out and their shadow proxies in"

func test_a_shadow_proxy_casts_whatever_its_name():
	# Godot renames a duplicate sibling ("@TreeShadow_x@12"), so the proxy is known by
	# its metadata, not only its name.
	var proxy:=_instances("Proxy_7",Vector3(8,12,8),"tf3_KL_LS_Jackfruit_Tree")
	proxy.set_meta("scenery_shadow",true)
	var ok:=Gi.casts(proxy)
	proxy.free()
	return true if ok else "a shadow proxy was left out"

func test_everything_inside_a_train_still_casts():
	# A train's own geometry keeps its cab and coach interiors dim.
	var root:=Node3D.new();root.name="Service_K1"
	var coach:=Node3D.new();coach.name="K1_icf_gs_3";root.add_child(coach)
	var body:=_mesh("Visual_BODY",Vector3(3,4,23));coach.add_child(body)
	var handle:=_mesh("Grab_handle",Vector3(.2,.3,.1));coach.add_child(handle)
	var ok:=Gi.casts(body) and Gi.casts(handle)
	root.free()
	return true if ok else "part of a train was left out of SDFGI"
