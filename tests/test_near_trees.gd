extends RefCounted
## game/near_trees.gd: near models of trees are made when the camera comes and dropped behind it (docs/trees.md).
const Lod := preload("res://game/scenery_lod.gd")
const Near := preload("res://game/near_trees.gd")
const Trees := preload("res://game/tree_models.gd")
const Assets := preload("res://game/trackside_assets.gd")
class Stand:
	var root: Node3D
	func _init(node: Node3D) -> void:root=node

func _wood(count: int) -> Array:
	var stage:=Node3D.new();(Engine.get_main_loop() as SceneTree).root.add_child(stage)
	var stand:=Stand.new(stage)
	var library=preload("res://game/scenery_library.gd").new(stand)
	Trees.prepare(library);Trees.prepare_cards(library,Assets.atlases)
	var rng:=RandomNumberGenerator.new();rng.seed=11
	for i in count:library.place(["mango_tree","coconut_palm","neem_tree"][i%3],Vector3(rng.randf()*1000,2,rng.randf()*1000),rng.randf()*TAU,Vector3.ONE*rng.randf_range(.8,1.2))
	for kind: String in library.placements:Assets.flush(library,kind)
	return [stage,library,stand]

func test_every_tree_has_one_billboard_and_near_models_when_the_eye_is_close() -> Variant:
	if Trees.off:return true
	var made:=_wood(400);var stage: Node3D=made[0];var trees:=0
	for kind: String in made[1].placements:trees+=made[1].placements[kind].size()
	var cards:=0
	for node in stage.get_children():
		if node is MultiMeshInstance3D:cards+=node.multimesh.instance_count
	if cards!=trees:stage.free();return "%d billboards for %d trees" % [cards,trees]
	if Near.SHADOW_END!=Assets.SHADOW_END+40.0:return "another shadow range"
	var near: Node3D=stage.get_meta("near_trees")
	if near.made!=0:stage.free();return "near models before anybody looked"
	var why:=""
	for eye in [Vector3(500,4,-600),Vector3(500,4,200),Vector3(500,4,240),Vector3(20,4,900)]:
		Near.step(eye,true);Near.step(eye,true)
		for item: Dictionary in near.plans:
			var away: float=eye.distance_to(item.centre)
			if away<Near.needed(item.last) and item.made.is_empty():why="a batch %.0f m off was not made" % away
			if away>Near.needed(item.last)+Near.AHEAD+Near.BEHIND and not item.made.is_empty():why="a batch %.0f m off was kept" % away
			if not item.made.is_empty():
				if item.made.size()!=item.parts.size():why="%d of %d levels" % [item.made.size(),item.parts.size()]
				for node: MultiMeshInstance3D in item.made:
					if node.multimesh.instance_count!=item.packed.size()/16:why="a level lost trees"
	Near.step(Vector3(500,4,-4000),true)
	if why.is_empty() and near.made!=0:why="%d batches kept from 4 km" % near.made
	stage.free();Near.clear()
	return true if why.is_empty() else why

## A jump of the camera: nearest first within the frame's budget, the billboards told how far the models reach, then all.
func test_after_a_jump_billboards_stand_until_the_models_are_made() -> Variant:
	if Trees.off:return true
	var made:=_wood(900);var stage: Node3D=made[0];var near: Node3D=stage.get_meta("near_trees");var why:=""
	for node in stage.get_children():
		if node is MultiMeshInstance3D and node.visibility_range_begin>0.0:why="a billboard batch that is not drawn near by"
	Near.step(Vector3(500,4,-3000));Near.stats.made=0;Near.stats.reused=0
	var frames:=0;var held:=false
	for eye in [Vector3(500,4,100),Vector3(500,4,900)]:
		Near.step(eye);frames=1
		while true:
			var missing:=INF
			for item: Dictionary in near.plans:
				var away: float=eye.distance_to(item.centre)
				if item.made.is_empty() and away<Near.needed(item.last):missing=minf(missing,away-item.reach)
			if missing<Near._radius:why="a tree %.0f m off has no model and the billboards are told %.0f" % [missing,Near._radius]
			if Near._radius<Near.ALL:held=true
			if missing==INF and Near._radius==Near.ALL:break
			Near.step(eye);frames+=1
			if frames>600:why="not done after 600 frames";break
	if not held:why="the jump was no jump: nothing was awaited"
	Near.step(Vector3(500,4,-3000));for i in 400:Near.step(Vector3(500,4,-3000))
	if near.made!=0:why="%d sets kept from 3 km" % near.made
	if Near.stats.reused==0:why="no set was used again"
	stage.free();Near.clear()
	return true if why.is_empty() else why

## The player's vegetation density leaves the same trees standing near and far.
func test_density_keeps_the_same_trees_as_models_and_as_billboards() -> Variant:
	if Trees.off:return true
	var made:=_wood(500);var stage: Node3D=made[0];var why:=""
	for density in Lod.DENSITIES:
		var near:={};var far:={}
		for item: Dictionary in stage.get_meta("near_trees").plans:
			var n: int=item.packed.size()/16
			for i in maxi(1,floori(n*density)):near[(item.origin+Vector3(item.packed[i*16+3],0,item.packed[i*16+11])).snapped(Vector3.ONE*.1)]=true
		for node in stage.get_children():
			if not node is MultiMeshInstance3D:continue
			for i in int(node.get_meta("density_counts")[density]):far[i+node.get_instance_id()*1000]=true
		if near.size()!=far.size():why="density %.2f: %d near, %d far" % [density,near.size(),far.size()]
	stage.free()
	return true if why.is_empty() else why

## A MultiMesh given another mesh has its buffer read back from the card, 17 ms: no set may be used for another kind.
func test_no_set_changes_its_mesh() -> Variant:
	var text:=FileAccess.get_file_as_string("res://game/near_trees.gd")
	if text.contains("mm.mesh="):return "near_trees.gd gives a MultiMesh that holds places another mesh"
	return true
