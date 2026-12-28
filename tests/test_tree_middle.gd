extends RefCounted
## The broadleaf trees' middle detail level (tools/build_tree_middle.gd): much lighter, the same
## outline, and no gap or overlap between the levels of one batch.
const Library := preload("res://game/scenery_library.gd")
class View extends RefCounted:
	var root := Node3D.new()

func test_middle_meshes_keep_the_outline() -> Variant:
	for kind: String in Library.MIDDLE:
		var scene: Node=load("res://assets/models/scenery/%s.glb" % kind).instantiate()
		var whole: ArrayMesh=scene.find_children("*","MeshInstance3D",true,false)[0].mesh
		var middle: ArrayMesh=load("res://assets/models/scenery/middle/%s.res" % kind)
		scene.free()
		if middle.get_surface_count()!=whole.get_surface_count():return kind+": other surfaces"
		var a:=0;var b:=0
		for s in whole.get_surface_count():
			a+=whole.surface_get_array_index_len(s);b+=middle.surface_get_array_index_len(s)
		if b>a*.42:return "%s: %d of %d triangles kept" % [kind,b/3,a/3]
		var from:=whole.get_aabb().size;var to:=middle.get_aabb().size
		for axis in 3:
			if absf(to[axis]-from[axis])>.06*from[axis]+.25:return "%s: outline %s became %s" % [kind,from,to]
	return true

func test_levels_meet_and_one_casts() -> Variant:
	var view:=View.new()
	var library:=Library.new(view)
	var box:=ArrayMesh.new()
	box.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,BoxMesh.new().get_mesh_arrays())
	var part:=[{mesh=box,transform=Transform3D.IDENTITY}]
	library.placements["rain_tree"]=[Transform3D(Basis.IDENTITY,Vector3(3,0,3)),Transform3D(Basis.IDENTITY,Vector3(60,0,3))]
	# Reached the way a tile's own library reaches it: through the shared meshes.
	library.meshes["rain_tree"]=part;library.meshes["middle:rain_tree"]=part;library.impostors["rain_tree"]=QuadMesh.new()
	library._flush_tree("rain_tree")
	var casters:=0;var near:=[];var middle:=[];var cards:=[]
	for node: MultiMeshInstance3D in view.root.get_children():
		if node.cast_shadow!=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:casters+=1
		elif node.get_meta("impostor"):cards.append(node)
		elif node.visibility_range_begin==0.0:near.append(node)
		else:middle.append(node)
	var answer: Variant=true
	if casters!=1 or cards.size()!=1 or near.size()!=2 or middle.size()!=2:answer="two model batches and one shadow and one billboard batch expected: %d %d %d %d" % [near.size(),middle.size(),casters,cards.size()]
	else:
		for i in 2:
			var from: float=middle[i].visibility_range_begin+middle[i].visibility_range_begin_margin # a hidden one shows from here
			var overlap: float=near[i].visibility_range_end-near[i].visibility_range_end_margin-from
			if overlap<0.0 or overlap>1.0:answer="the levels meet with %.1f m over" % overlap
		# Each billboard is whole before the model of its own tree can go, and is drawn by then.
		var hand: Dictionary=cards[0].get_meta("hand_over")
		var bands: Vector3=preload("res://game/scenery_lod.gd").bands(hand.model_end,hand.reach,1.0)
		if hand.model_end!=middle[0].visibility_range_end or hand.reach>=hand.spread:answer="the billboards describe another batch than their models': %s" % hand
		elif bands.y>middle[0].visibility_range_end-hand.reach:answer="a model can go before its billboard is whole"
		elif cards[0].visibility_range_begin>maxf(bands.x-hand.spread,0.0):answer="the billboards are drawn too late"
	view.root.free()
	return answer

func test_lighter_levels_keep_the_tree() -> Variant:
	for name: String in preload("res://tools/build_tree_middle.gd").KIT:
		for step: String in ["far","shadow_far","shadow_least"]:
			var whole: ArrayMesh=load("res://assets/models/trackside/batched/KL_LS_%s_%s.res" % [name,"LOD2" if step=="far" else "shadow"])
			var light: ArrayMesh=load("res://assets/models/scenery/middle/%s_%s.res" % [name,step])
			if light.get_surface_count()!=whole.get_surface_count():return name+" "+step+": other surfaces"
			var a:=0;var b:=0
			for s in whole.get_surface_count():a+=whole.surface_get_array_index_len(s);b+=light.surface_get_array_index_len(s)
			if b>a*.51:return "%s %s: hardly lighter" % [name,step]
			if light.get_aabb().position.y>whole.get_aabb().position.y+.05 or light.get_aabb().position.y<-.35:return "%s %s: the trunk does not stand on the ground" % [name,step]
			if absf(light.get_aabb().end.y-whole.get_aabb().end.y)>.9:return "%s %s: another height, %.2f for %.2f" % [name,step,light.get_aabb().end.y,whole.get_aabb().end.y]
	return true

## However many casters a tree has, exactly one casts at any distance and only the last,
## the lightest, stands in the bounced light.
func test_one_caster_at_every_distance() -> Variant:
	var Trackside:=preload("res://game/trackside_assets.gd")
	var Gi:=preload("res://game/gi_participation.gd")
	var view:=View.new();var library:=Library.new(view)
	var part:=[{mesh=BoxMesh.new(),transform=Transform3D.IDENTITY}]
	for name in ["shadow","shadow_far","shadow_least"]:library.meshes[name+":palm"]=part
	var steps:=Trackside.casters(library,"palm",part)
	var answer: Variant=true;var lit:=0
	for i in steps.size():
		if steps[i].begin!=(0.0 if i==0 else steps[i-1].end):answer="a gap or an overlap at %s m" % steps[i].begin
		var node:=MultiMeshInstance3D.new();node.set_meta("scenery_kind","palm")
		Trackside.dress_caster(node,"palm",steps[i],i==steps.size()-1)
		if not Gi._vegetation(node):lit+=1
		node.free()
	if steps[-1].end!=Trackside.SHADOW_END:answer="no caster to the end"
	if lit!=1:answer="%d casters in the bounced light" % lit
	view.root.free()
	return answer
