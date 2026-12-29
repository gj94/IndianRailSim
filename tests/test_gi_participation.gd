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

## A raised floor in the bounced light left the foot of every wall under a station roof black.
func test_raised_floors_are_left_out_and_the_walls_on_them_cast():
	var out:=[_mesh("Railway_platform",Vector3(500,1.3,9)),_mesh("Railway_station_building_floor",Vector3(60,1.4,14)),_mesh("Railway_footbridge_concrete",Vector3(3,8,40))]
	var kept:=[_mesh("Railway_station_building",Vector3(60,9,14)),_mesh("Railway_station_boundary",Vector3(500,1.3,9)),_mesh("Railway_concrete",Vector3(500,2,30)),_mesh("Railway_roof",Vector3(200,1,9))]
	var ok:=true
	for node in out:ok=ok and not Gi.casts(node)
	for node in kept:ok=ok and Gi.casts(node)
	for node in out+kept:node.free()
	return true if ok else "a raised floor casts, or a wall or roof does not"

## The building's raised floor is drawn in a mesh of its own, so that it can be left out.
func test_a_station_building_keeps_its_floor_in_its_own_mesh():
	var Building:=preload("res://game/kerala_station_building.gd")
	var batch:=preload("res://game/geographic_mesh.gd").new()
	var d:=Building.Drawer.new(batch,Transform3D.IDENTITY)
	Building._plinth(d,-10,10,-4,4,1.2)
	if not batch.surfaces.has(Building.FLOOR_KIND) or batch.surfaces.has(Building.KIND):return "the floor went into the walls' mesh"
	Building._block(d,-10,10,-4,2,1.2,4.0,Color.WHITE)
	if not batch.surfaces.has(Building.KIND):return "the walls went into the floor's mesh"
	var materials:=Building.make_materials()
	return true if materials.has(Building.FLOOR_KIND) and materials.has(Building.KIND) else "no material for a kind"

## The floors as the station code draws and names them, so that a new name cannot bring the black foot back.
func test_the_floors_the_station_code_draws_are_the_ones_left_out():
	var Civil:=preload("res://game/station_platform_civil.gd")
	var Building:=preload("res://game/kerala_station_building.gd")
	var chunk:=FileAccess.get_file_as_string("res://game/geographic_railway_chunk.gd")
	if 'batch.finish(root,materials,"Railway")' not in chunk:return "the station chunk no longer names its meshes Railway_*"
	for part in ["floors","walls"]:
		var batch:=preload("res://game/geographic_mesh.gd").new()
		var d:=Building.Drawer.new(batch,Transform3D.IDENTITY)
		if part=="floors":
			Civil.floor_quad(batch,Vector3(0,1.26,0),Vector3(8,1.26,0),Vector3(8,1.26,4),Vector3(0,1.26,4),Civil.COPING_STYLE,[Vector2.ZERO,Vector2(8,0),Vector2(8,4),Vector2(0,4)])
			Building._plinth(d,-10,10,-4,4,1.2)
		else:Building._block(d,-10,10,-4,2,1.2,4.0,Color.WHITE)
		var plain:=StandardMaterial3D.new();var materials:={}
		for kind in batch.surfaces:materials[kind]=plain
		var root:=Node3D.new();batch.finish(root,materials,"Railway")
		var wrong:=""
		if root.get_child_count()==0:wrong="no mesh was made"
		for node: GeometryInstance3D in root.get_children():
			if Gi.casts(node)==(part=="floors"):wrong="%s of the station: %s is on the wrong side" % [part,node.name]
		root.free()
		if not wrong.is_empty():return wrong
	return true

## The roofs of a station building are out as well; a flat lid stands in, on a row of light probes, whatever the ground's height.
func test_a_station_building_has_a_lid_for_the_light_in_place_of_its_roofs():
	var Building:=preload("res://game/kerala_station_building.gd")
	for ground: float in [0.0,3.1,17.45]:
		for tn: bool in [false,true]:
			var batch:=preload("res://game/geographic_mesh.gd").new()
			var d:=Building.Drawer.new(batch,Transform3D(Basis.IDENTITY,Vector3(5,ground,9)))
			Building._veranda(d,-10,10,2.0,5.0,1.2,4.2,Color.WHITE,tn)
			Building._hip_roof(d,-10,10,-5,2,5.4,.5)
			if d.kind!=Building.KIND:return "what is drawn after a roof goes into its mesh"
			var plain:=StandardMaterial3D.new();var materials:={}
			for kind in batch.surfaces:materials[kind]=plain
			var root:=Node3D.new();batch.finish(root,materials,"Railway")
			var roof: MeshInstance3D=root.get_node_or_null("Railway_station_building_roof");var lid: MeshInstance3D=root.get_node_or_null("Railway_station_light_lid")
			var wrong:=""
			if roof==null or lid==null:wrong="no roof or no lid"
			elif Gi.casts(roof) or not Gi.casts(lid):wrong="the roof casts, or its lid does not"
			elif lid.layers!=batch.LIGHT_ONLY_LAYER or lid.cast_shadow!=GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:wrong="the lid shows, or the light does not see it"
			else:
				var box:=lid.mesh.get_aabb();var row:=(box.position.y-.12)/(8.0/3.0)
				if box.size.y>.001 or absf(row-roundf(row))>.001:wrong="the lid is not flat on a row: %s" % box
				elif box.position.y<ground+1.2+3.05 or box.position.y>ground+1.2+4.2+8.0/3.0+.2:wrong="the lid is %.2f m over the ground" % (box.position.y-ground)
			root.free()
			if not wrong.is_empty():return wrong
	return true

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

## The lid stands up to 2.7 m over the roof: neither the sun's shadows nor the rain may meet it.
func test_the_sun_and_the_rain_leave_the_lights_own_layer_out():
	var bit: int=preload("res://game/geographic_mesh.gd").LIGHT_ONLY_LAYER
	if bit==preload("res://game/weather_rain.gd").LAYER:return "the rain's particles use that layer"
	var sun:=DirectionalLight3D.new();var field:=GPUParticlesCollisionHeightField3D.new()
	var known: bool="shadow_caster_mask" in sun and "heightfield_mask" in field
	sun.free();field.free()
	if not known:return "the engine has no such mask"
	for pair in [["res://game/world_view.gd","sun.shadow_caster_mask = 0xFFFFFFFF & ~preload(\"res://game/geographic_mesh.gd\").LIGHT_ONLY_LAYER"],["res://game/weather_rain.gd","field.heightfield_mask=0xFFFFF & ~preload(\"res://game/geographic_mesh.gd\").LIGHT_ONLY_LAYER"]]:
		if not FileAccess.get_file_as_string(pair[0]).contains(pair[1]):return "%s does not leave it out" % pair[0]
	return true
