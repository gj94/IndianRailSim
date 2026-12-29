extends RefCounted
## The trees made for this game (docs/trees.md): every model is complete, and what is planted keeps its height.
const Trees := preload("res://game/tree_models.gd")

func test_every_model_has_its_levels_shadows_and_billboard() -> Variant:
	for kind: String in Trees.MODELS:
		var model: Dictionary=Trees.MODELS[kind]
		var before:=1<<30
		for level in ["0","1","2","3"]:
			var path: String=Trees.ROOT+"%s_%s.res" % [model.file,level]
			if not ResourceLoader.exists(path):return "%s is missing" % path
			var mesh: ArrayMesh=load(path);var count:=_triangles(mesh)
			if count>=before:return "%s level %s is no lighter than the one before (%d)" % [kind,level,count]
			before=count
			if level=="0":
				var box:=mesh.get_aabb()
				if absf(box.end.y-model.height)>.05*model.height:return "%s is %.2f m tall, the table says %.2f" % [kind,box.end.y,model.height]
				if model.has("width") and absf((box.size.x+box.size.z)*.5-model.width)>.05*model.width:return "%s is %.2f m wide, the table says %.2f" % [kind,(box.size.x+box.size.z)*.5,model.width]
		for step in Trees.shadows(kind):
			var path: String=Trees.ROOT+"%s_%s.res" % [model.file,step]
			if not ResourceLoader.exists(path):return "%s is missing" % path
		if not Trees.catalog().has(kind):return "%s has no billboard" % kind
		for side in ["albedo","normal"]:
			if not ResourceLoader.exists(Trees.ROOT+"%s_card_%s.png" % [model.file,side]):return "%s: no %s picture" % [kind,side]
	return true

func _triangles(mesh: ArrayMesh) -> int:
	var n:=0
	for s in mesh.get_surface_count():n+=mesh.surface_get_array_index_len(s)/3
	return n

## A palm of 12 m must not become one of 4 m because another model stands for it.
func test_what_is_planted_keeps_its_height() -> Variant:
	if Trees.off:return true
	for kind: String in Trees.ASKED.keys()+Trees.BROAD.keys():
		for far in [false,true]:
			var made:=0.0
			if Trees.ASKED.has(kind):made=Trees.ASKED_FAR.get(kind,Trees.ASKED[kind]) if far else Trees.ASKED[kind]
			else:made=Trees.BROAD["mango_tree" if far and kind in ["rain_tree","tree_small_02"] else kind].size.x
			for i in 60:
				var scale:=lerpf(.6,1.4,float(i%7)/6.0);var at:=Vector3(i*13.7,0,i*-7.9)
				var got: Array=Trees.choose(kind,at,Vector3.ONE*scale,far)
				if not Trees.MODELS.has(got[0]):return "%s became %s, which is no model" % [kind,got[0]]
				if got!=Trees.choose(kind,at,Vector3.ONE*scale,far):return "%s: another tree at the second asking" % kind
				var share: float=got[1].y*float(Trees.MODELS[got[0]].height)/(made*scale)
				if share<.72 or share>1.45:return "%s asked %.1f m tall, %s stands %.2f times as tall" % [kind,made*scale,got[0],share]
	return true

func test_older_trees_that_are_replaced_are_not_read() -> Variant:
	if Trees.off:return true
	for kind in ["mango_tree","coconut_palm","tf3_KL_LS_Jackfruit_Tree_LOD2","tf3_KL_LS_Coconut_Tall_A","shrub"]:
		if not Trees.replaces(kind):return "%s is still read" % kind
	for kind in ["tf3_KL_LS_Fern_Clump","tf3_KL_LS_Colocasia_Clump","tf3_KL_LS_Pandanus_Clump"]:
		if not Trees.replaces(kind):return "%s is still read" % kind
	for kind in ["tf3_BLD_Home_Verandah_01","reeds"]:
		if Trees.replaces(kind):return "%s has no new model" % kind
	return true

## A pepper vine stands where its areca stands, as tall and turned the same way: it is built about that trunk.
func test_a_pepper_vine_has_its_palm() -> Variant:
	if Trees.off:return true
	var library=preload("res://game/scenery_library.gd").new()
	library.meshes["tree_Mango_A"]=[]
	for i in 200:library.place("land_areca_palm",Vector3(i*2.7,0,i%7),i*.3,Vector3(1,.9+.001*i,1))
	var palms: Array=library.placements["tree_Areca_A"];var vines: Array=library.placements.get("tree_Pepper_A",[])
	if palms.size()!=200 or vines.size()<30 or vines.size()>80:return "%d palms, %d vines" % [palms.size(),vines.size()]
	for pose in vines:
		if not pose in palms:return "a vine without its palm"
	return true

## A station plants with a library of its own that has the models but no catalogue: its trees must be the new ones too,
## since the older are not loaded and a builder thread cannot load them.
func test_a_library_with_the_models_plants_only_them() -> Variant:
	if Trees.off:return true
	var library=preload("res://game/scenery_library.gd").new()
	library.meshes["tree_Mango_A"]=[]
	for kind: String in Trees.ASKED.keys()+Trees.BROAD.keys():library.place(kind,Vector3(3,0,5))
	for kind: String in library.placements:
		if not Trees.MODELS.has(kind):return "%s was planted" % kind
	return true
