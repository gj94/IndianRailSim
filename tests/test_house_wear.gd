extends RefCounted
## House weathering and the mapped buildings' facades (game/house_wear.gd,
## game/shaders/house_wear.gdshaderinc, docs/house-weathering.md).
const Wear := preload("res://game/house_wear.gd")
const Batch := preload("res://game/geographic_mesh.gd")
const SWITCH := "TRAIN_GAME_NO_HOUSE_WEAR"

func _arrays(batch,kind: String="architecture") -> Array:
	var st: SurfaceTool=batch.surfaces[kind]
	return st.commit_to_arrays()

func _with_switch(off: bool,body: Callable):
	var before:=OS.get_environment(SWITCH)
	OS.set_environment(SWITCH,"1" if off else "")
	var result=body.call()
	OS.set_environment(SWITCH,before)
	return result

func test_switch_turns_the_wear_off():
	var on: float=_with_switch(false,func():return Wear.strength())
	var off: float=_with_switch(true,func():return Wear.strength())
	return true if on==1.0 and off==0.0 else "strength on %s off %s" % [on,off]

## A mapped wall carries category 11 and its facade coordinates; with the switch off
## it is the old plain quad (category 1, the batch's own UVs).
func test_mapped_wall_carries_its_facade_coordinates():
	var a:=Vector3(10,2,5);var b:=Vector3(19.5,2,5)
	var colour:=Color(.68,.68,.56,1.0/15.0)
	var arrays: Array=_with_switch(false,func():
		var batch:=Batch.new();Wear.wall(batch,a,b,6.2,Vector3(0,0,1),colour,1234);return _arrays(batch))
	var uv: PackedVector2Array=arrays[Mesh.ARRAY_TEX_UV]
	var colours: PackedColorArray=arrays[Mesh.ARRAY_COLOR]
	var slot:=Wear.building_slot(1234)
	for c in colours:
		if absf(c.a*15.0-11.0)>.01:return "category %s" % (c.a*15.0)
	var columns:=floorf(9.5/3.0)
	for t in uv:
		if t.x<256.0*slot-.001 or t.x>256.0*slot+columns+.001:return "u %s outside the building's 256 block" % t.x
		if t.y<-.001 or t.y>6.2+.001:return "v %s outside the wall" % t.y
	var old: Array=_with_switch(true,func():
		var batch:=Batch.new();Wear.wall(batch,a,b,6.2,Vector3(0,0,1),colour,1234);return _arrays(batch))
	var want:=Batch.new();want.quad("architecture",a,b,b+Vector3.UP*6.2,a+Vector3.UP*6.2,Vector3(0,0,1),colour)
	var expect: Array=_arrays(want)
	if old[Mesh.ARRAY_VERTEX]!=expect[Mesh.ARRAY_VERTEX] or old[Mesh.ARRAY_TEX_UV]!=expect[Mesh.ARRAY_TEX_UV] or old[Mesh.ARRAY_COLOR]!=expect[Mesh.ARRAY_COLOR]:
		return "the switched-off wall is not the old quad"
	return true

## The shader decodes the building from UV.x: every slot fits below 2^14 so the
## column lines stay sharp in 32-bit floats.
func test_building_slots_stay_small():
	for s in [0,1,60,61,122,-7,2147483647]:
		var slot:=Wear.building_slot(s)
		if slot<1 or slot>61:return "slot %d for seed %d" % [slot,s]
	return true

## One front door per building, on the ground floor of the wall facing the road.
func test_one_door_on_the_road_side():
	var walls:=[Vector3(0,0,-1),Vector3(1,0,0),Vector3(0,0,1),Vector3(-1,0,0)]
	var front:=Vector2(0,-8)
	return _with_switch(false,func():
		for seed_value in 200:
			var doors:=0
			for face in 4:
				for floor_index in 3:
					for column in 3:
						if Wear.door_here(seed_value,face,floor_index,column,3,walls[face],front):
							doors+=1
							if floor_index!=0 or face!=0:return "door on floor %d face %d" % [floor_index,face]
			if doors!=1:return "%d doors for seed %d" % [doors,seed_value]
		# No road found: the first wall.
		var count:=0
		for face in 4:
			for column in 2:
				if Wear.door_here(7,face,0,column,2,walls[face],Vector2.ZERO):count+=1
		return true if count==1 else "%d doors without a road" % count)

func test_no_parts_when_switched_off():
	var walls:=[Vector3(0,0,-1),Vector3(1,0,0)]
	return _with_switch(true,func():
		for seed_value in 50:
			for face in 2:
				for floor_index in 3:
					for column in 3:
						if Wear.door_here(seed_value,face,floor_index,column,3,walls[face],Vector2(0,-8)):return "door while off"
						if Wear.balcony_here(seed_value,face,floor_index,column,3,walls[face],Vector2(0,-8)):return "balcony while off"
		return true)

## Doors, steps, sunshades and balconies stand within a metre of the wall (the
## chunk keeps every mapped building 1 m clear of roads).
func test_parts_stay_within_a_metre_of_the_wall():
	var normal:=Vector3(0,0,-1);var along:=Vector3(1,0,0)
	var batch:=Batch.new()
	_with_switch(false,func():
		for seed_value in 8:
			Wear.door(batch,Vector3(4,1.65,0),along,normal,seed_value,3.2,Vector2(0,-6))
			Wear.balcony(batch,Vector3(4,1.65+3.1,0),along,normal,3.2,Color(.6,.6,.6)))
	for kind in ["architecture","architecture_detail"]:
		var v: PackedVector3Array=_arrays(batch,kind)[Mesh.ARRAY_VERTEX]
		for p in v:
			if p.z<-1.0 or p.z>.2:return "%s reaches %.2f m from the wall" % [kind,-p.z]
	return true

## The stair-head room and the tank stand inside the footprint, on the roof.
func test_roof_parts_inside_the_footprint():
	var rings:=[PackedVector2Array([Vector2(0,0),Vector2(12,0),Vector2(12,9),Vector2(0,9)]),
		PackedVector2Array([Vector2(0,0),Vector2(20,2),Vector2(18,12),Vector2(3,10),Vector2(-1,5)])]
	for ring: PackedVector2Array in rings:
		var centre:=Vector2.ZERO
		for p in ring:centre+=p
		centre/=ring.size()
		for seed_value in 40:
			var batch:=Batch.new()
			_with_switch(false,func():Wear.roof_top(batch,ring,centre,10.0,3,seed_value))
			for kind in ["architecture","architecture_detail"]:
				if not batch.surfaces.has(kind):continue
				for p in _arrays(batch,kind)[Mesh.ARRAY_VERTEX]:
					if p.y<10.0-.001:return "%s below the roof at seed %d" % [kind,seed_value]
					var grown:=PackedVector2Array()
					for q in ring:grown.append(centre+(q-centre)*1.02)
					if not Geometry2D.is_point_in_polygon(Vector2(p.x,p.z),grown):return "%s outside the footprint at seed %d: %s" % [kind,seed_value,p]
	return true

## Switched off, the roof keeps the old box tank exactly.
func test_roof_switched_off_is_the_old_tank():
	var ring:=PackedVector2Array([Vector2(0,0),Vector2(12,0),Vector2(12,9),Vector2(0,9)])
	var got:=Batch.new()
	_with_switch(true,func():Wear.roof_top(got,ring,Vector2(6,4.5),8.0,2,4))
	var want:=Batch.new()
	want.box("architecture",Vector3(6,8.65,4.5),Vector3(1.2,1.3,1.2),Color(.045,.055,.05,0))
	return true if _arrays(got)[Mesh.ARRAY_VERTEX]==_arrays(want)[Mesh.ARRAY_VERTEX] else "switched-off roof differs"

## Same building, same parts: tile rebuilds and other threads see one result.
func test_deterministic_across_threads():
	var ring:=PackedVector2Array([Vector2(0,0),Vector2(14,0),Vector2(14,10),Vector2(0,10)])
	var build:=func() -> PackedVector3Array:
		var batch:=Batch.new()
		for seed_value in 30:
			Wear.wall(batch,Vector3(0,0,0),Vector3(14,0,0),6.2,Vector3(0,0,-1),Color(.6,.6,.6,1.0/15.0),seed_value)
			Wear.roof_top(batch,ring,Vector2(7,5),6.2,2,seed_value)
			Wear.door(batch,Vector3(3,1.65,0),Vector3(1,0,0),Vector3(0,0,-1),seed_value,3.5,Vector2(0,-5))
		return _arrays(batch)[Mesh.ARRAY_VERTEX]
	var want: PackedVector3Array=build.call()
	var results:=[null,null,null,null]
	var threads:=[]
	for k in 4:
		var t:=Thread.new();t.start(func():results[k]=build.call());threads.append(t)
	for t in threads:t.wait_to_finish()
	for r in results:
		if r!=want:return "a thread built different parts"
	return true

## The wear lives in the architecture shader through its include, and the material
## takes the switch.
func test_shaders_carry_the_wear():
	var arch:=FileAccess.get_file_as_string("res://game/shaders/scenery_architecture.gdshader")
	if not arch.contains("house_wear.gdshaderinc") or not arch.contains("house_weather_by("):return "architecture shader lacks the wear"
	if not arch.contains("category==11"):return "no mapped-building facade"
	var inc:=FileAccess.get_file_as_string("res://game/shaders/house_wear.gdshaderinc")
	if not inc.contains("uniform float house_wear"):return "no house_wear uniform"
	if inc.contains("sampler2D"):return "the wear must not bring textures"
	var imp:=FileAccess.get_file_as_string("res://game/shaders/scenery_impostor.gdshaderinc")
	if not imp.contains("building_wear"):return "impostors do not follow the wear"
	var veh:=FileAccess.get_file_as_string("res://game/shaders/road_vehicle.gdshader")
	if not veh.contains("uniform float grime"):return "vehicles have no grime switch"
	var surface:=FileAccess.get_file_as_string("res://game/shaders/scenery_surface.gdshader")
	if not surface.contains("house_weather(") or not surface.contains("uniform int wear_category = 0"):return "model masonry/roof materials lack the wear"
	return true

## Kit buildings: plaster, tile, metal and timber take the wear material (one per
## source); glass, leaves, other kits and the switched-off game keep their own.
func test_kit_building_materials():
	var plaster:=StandardMaterial3D.new();plaster.resource_name="TF3_BLD_MAT_plaster_teal";plaster.roughness=.8
	var tile:=StandardMaterial3D.new();tile.resource_name="TF3_BLD_MAT_roof_clay"
	var glass:=StandardMaterial3D.new();glass.resource_name="TF3_BLD_MAT_glass";glass.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	var leaf:=StandardMaterial3D.new();leaf.resource_name="TF3_BLD_MAT_leaf"
	return _with_switch(false,func():
		var a=Wear.standard(plaster,"tf3_BLD_Home_Concrete_01")
		if not a is ShaderMaterial or a.get_shader_parameter("wear_category")!=1:return "plaster not converted"
		if Wear.standard(plaster.duplicate(),"tf3_BLD_Cottage_Hipped_01")!=a:return "a second copy of the same material made a second material"
		var b=Wear.standard(tile,"tf3_BLD_Home_Concrete_01")
		if not b is ShaderMaterial or b.get_shader_parameter("wear_category")!=2:return "tile not converted"
		if Wear.standard(glass,"tf3_BLD_Home_Concrete_01")!=glass:return "glass converted"
		if Wear.standard(leaf,"tf3_BLD_Home_Concrete_01")!=leaf:return "leaf converted"
		if Wear.standard(plaster,"tf3_KL_LS_Coconut_Tall_A")!=plaster:return "a non-building kit converted"
		var off=_with_switch(true,func():return Wear.standard(tile,"tf3_BLD_Home_Concrete_01"))
		if off!=tile:return "converted while switched off"
		return true)
