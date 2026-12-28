extends RefCounted
## Model-to-billboard hand-over (game/scenery_lod.gd, docs/detail-hand-over.md).
const Lod:=preload("res://game/scenery_lod.gd")
const Options:=preload("res://game/graphics_options.gd")

func _group() -> Dictionary:
	var part:={mesh=BoxMesh.new(),transform=Transform3D.IDENTITY}
	var groups: Array=Lod.groups([Transform3D(Basis.IDENTITY,Vector3(2,0,2)),Transform3D(Basis.IDENTITY,Vector3(62,0,2))],[part])
	return groups[0] if groups.size()==1 else {}

func _image(group: Dictionary) -> MultiMeshInstance3D:
	return Lod.instance(group,{mesh=QuadMesh.new(),transform=Transform3D.IDENTITY,impostor=true})

func test_a_batch_knows_how_far_its_trees_stand_from_its_centre():
	var group:=_group()
	return not group.is_empty() and is_equal_approx(group.reach,30.0)

func test_model_levels_never_fade_through_the_engine():
	var node:=MeshInstance3D.new()
	Lod.level(node,45,95)
	var ok: bool=node.visibility_range_fade_mode==GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	ok=ok and node.visibility_range_begin==45 and node.visibility_range_end==95
	ok=ok and node.visibility_range_begin_margin==Lod.HYSTERESIS and node.visibility_range_end_margin==Lod.HYSTERESIS
	node.free();return ok

func test_every_billboard_is_whole_before_the_model_batch_can_go():
	# The batch may go once its centre is 188 m off; its nearest tree is then 158 m off.
	var set:=Lod.bands(190,30,1.0)
	var ok: bool=is_equal_approx(set.y,190-Lod.HYSTERESIS-30) and is_equal_approx(set.x,set.y-Lod.HAND_OVER_BAND)
	# The billboard stays in front of the model until the farthest tree's batch is certainly gone.
	return ok and is_equal_approx(set.z,190+Lod.HYSTERESIS+30)

func test_each_billboard_carries_its_batch_and_no_node_uses_an_instance_uniform():
	var group:=_group()
	var node:=_image(group)
	Lod.billboard(node,group,190,2700,"tf3_KL_LS_Jackfruit_Tree")
	var data:=Lod.carried(.25,190,30,Lod.distance_class("tf3_KL_LS_Jackfruit_Tree"))
	var ok: bool=data==Color(.25,190,30,1)
	ok=ok and node.visibility_range_fade_mode==GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	# Drawn from where its nearest tree can start to appear.
	ok=ok and is_equal_approx(node.visibility_range_begin,Lod.bands(190,30,1.0).x-30) and node.visibility_range_end==2700
	# Godot allows instance uniforms on about 4,000 objects; the map has more billboard batches.
	ok=ok and node.get_instance_shader_parameter("hand_over")==null
	ok=ok and not FileAccess.get_file_as_string("res://game/shaders/scenery_impostor.gdshaderinc").contains("instance uniform")
	node.free();return ok

func test_kinds_follow_the_distance_setting_that_moves_their_models():
	return Lod.distance_class("tf3_KL_LS_Banana_Clump")==1 and Lod.distance_class("tf3_BLD_Home_Verandah_01")==2 \
		and Lod.distance_class("balcony_villa",true)==2 and Lod.distance_class("tf3_KL_LS_Country_Canoe")==3

func test_a_short_range_leaves_the_billboard_whole_from_the_eye():
	var set:=Lod.bands(20,30,1.0)
	return set.x==0.0 and set.y==0.0 and set.z==52.0

func test_a_short_range_kind_keeps_its_models_until_its_nearest_tree_is_at_that_range():
	var group:=_group()
	var far: float=Lod.model_end(group,190)
	var near: float=Lod.model_end(group,85)
	return far==190 and is_equal_approx(near,85+Lod.HYSTERESIS+30) and is_equal_approx(Lod.bands(near,30,1.0).y,85)

func test_the_vegetation_distance_setting_moves_the_hand_over_with_the_model():
	var group:=_group()
	var model:=MeshInstance3D.new();model.set_meta("scenery_kind","tf3_KL_LS_Jackfruit_Tree_LOD2")
	var image:=_image(group);image.set_meta("scenery_kind","tf3_KL_LS_Jackfruit_Tree");image.set_meta("impostor",true)
	Lod.level(model,95,190);Lod.billboard(image,group,190,2700,"tf3_KL_LS_Jackfruit_Tree")
	var settings:=Options.new();settings.preset("High");settings.set_option("vegetation_distance",0.5)
	settings.apply_tree(model);settings.apply_tree(image)
	var half:=Lod.bands(190,30,0.5)
	var ok: bool=model.visibility_range_end==95 and model.visibility_range_end_margin==1
	ok=ok and is_equal_approx(half.y,95-1-30) and is_equal_approx(half.z,95+1+30)
	ok=ok and is_equal_approx(image.visibility_range_begin,half.x-30) and image.visibility_range_end==2700
	settings.set_option("vegetation_distance",1.0)
	settings.apply_tree(model);settings.apply_tree(image)
	ok=ok and model.visibility_range_end==190 and is_equal_approx(image.visibility_range_begin,Lod.bands(190,30,1.0).x-30)
	model.free();image.free();return ok

func test_the_shader_global_starts_at_the_full_distance_with_the_same_band_and_hysteresis():
	var text:=FileAccess.get_file_as_string("res://project.godot")
	var at:=text.find("detail_hand_over={")
	return at>=0 and text.substr(at,90).contains("Vector4(1, 1, %d, %d)" % [int(Lod.HYSTERESIS),int(Lod.HAND_OVER_BAND)])

func test_a_temporal_anti_aliasing_gets_a_moving_pattern_it_can_blend():
	var viewport:=SubViewport.new()
	viewport.use_taa=true
	var ok: bool=Lod.temporal(viewport)
	viewport.use_taa=false
	ok=ok and not Lod.temporal(viewport)
	viewport.free()
	# The band's sign says which pattern; its size is the band either way.
	var text:=FileAccess.get_file_as_string("res://game/shaders/scenery_impostor.gdshaderinc")
	return ok and text.contains("detail_hand_over.w<0.0") and text.contains("abs(detail_hand_over.w)")

func test_billboards_and_broadleaf_leaves_take_no_shadow_streaks():
	for path in ["res://game/shaders/scenery_impostor.gdshader","res://game/shaders/tree_card.gdshader","res://game/shaders/scenery_scanned_leaf.gdshader"]:
		if not FileAccess.get_file_as_string(path).contains("shadows_disabled"):return path+" receives shadows"
	return true

func test_coconut_leaflets_are_widened_to_a_pixel_far_off():
	var library:=preload("res://game/scenery_library.gd")
	var source:=StandardMaterial3D.new();source.resource_name="TF3_KL_Coconut_Frond"
	var mesh:=ArrayMesh.new()
	var arrays:=[];arrays.resize(Mesh.ARRAY_MAX);arrays[Mesh.ARRAY_VERTEX]=PackedVector3Array([Vector3.ZERO,Vector3.RIGHT,Vector3.UP])
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays);mesh.surface_set_material(0,source)
	library.tune_mesh("tf3_KL_LS_Coconut_Tall_A",mesh)
	var mat:=mesh.surface_get_material(0)
	return mat is ShaderMaterial and mat.shader.resource_path.ends_with("scenery_frond.gdshader")
