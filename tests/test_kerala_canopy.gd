extends RefCounted
## Kerala home-garden canopy (geographic_scenery_chunk.gd _outer_canopy, _far_canopy;
## scenery_library.gd place_far): species, palm heights, far patch heights.
const Chunk := preload("res://game/geographic_scenery_chunk.gd")
const Library := preload("res://game/scenery_library.gd")
const COCONUT_MODEL_HEIGHT := 14.77 # tf3 KL_LS_Coconut_Tall_A, manifest godot_size.y

func test_canopy_palms_stand_18_to_25_m_and_broadleaf_dominates_forest():
	var rng := RandomNumberGenerator.new(); rng.seed = 7
	var palms := 0; var broadleaf := 0; var forest_broadleaf := 0
	for i in 4000:
		var pick: Dictionary = Chunk.canopy_tree(rng, false, false)
		if pick.kind == "coconut_palm" and pick.scale.x > .9:
			var height: float = COCONUT_MODEL_HEIGHT * pick.scale.y
			if height < 17.0 or height > 25.0: return "Coconut palm %.1f m" % height
			palms += 1
		elif pick.kind == "mango_tree": broadleaf += 1
		if Chunk.canopy_tree(rng, true, false).kind == "mango_tree": forest_broadleaf += 1
	if palms < 1000 or broadleaf < 1000: return "Mix lost a species: %d palms, %d broadleaf" % [palms, broadleaf]
	return true if forest_broadleaf > broadleaf else "Mapped forest should be more broadleaf"

func test_openness_thins_but_never_clears_the_canopy():
	var lo := 1.0; var hi := 0.0
	for x in range(0, 20000, 37):
		var o: float = Chunk.canopy_openness(Vector2(x * 1.3, x * .7 + 50))
		lo = minf(lo, o); hi = maxf(hi, o)
	return true if (lo >= 0.0 and hi <= .7 and hi - lo > .2) else "Openness range %.2f-%.2f" % [lo, hi]

func test_far_canopy_stands_on_the_far_patch_mesh():
	var corners := PackedFloat32Array()
	for z in 5:
		for x in 5: corners.append(float(x * 3 + z * 7))
	# Vertices exact; inside a cell, on the plane of the drawn triangle (a,b,c or a,c,d).
	if not is_equal_approx(Chunk._far_height(corners, 128, 256), 3.0 + 14.0): return "Vertex height"
	var upper: float = Chunk._far_height(corners, 96, 32)   # u .75 >= v .25: triangle a,b,c
	var lower: float = Chunk._far_height(corners, 32, 96)   # v > u: triangle a,c,d
	if not is_equal_approx(upper, .75 * 3 + .25 * 7): return "Upper triangle %f" % upper
	return true if is_equal_approx(lower, .25 * 3 + .75 * 7) else "Lower triangle %f" % lower

func test_far_kinds_use_the_near_trees_atlases():
	var library = Library.new()
	for kind in ["tf3_KL_LS_Coconut_Tall_A", "tf3_KL_LS_Jackfruit_Tree", "tf3_KL_LS_Banana_Clump", "tf3_KL_LS_Coconut_Leaning_B"]:
		library.impostors[kind] = QuadMesh.new()
	if library.far_kind("coconut_palm") != "tf3_KL_LS_Coconut_Tall_A": return "Coconut canopy is not the trackside palm"
	if library.far_kind("rain_tree") != "tf3_KL_LS_Jackfruit_Tree": return "Old rain-tree impostor still used far away"
	if library.far_kind("banana_clump") != "tf3_KL_LS_Banana_Clump": return "Banana understorey missing"
	library.place_far("mango_tree", Vector3.ZERO, 0.0, Vector3(1.2, 1.1, 1.2))
	library.place_far("shrub", Vector3.ZERO)
	return true if (library.far_placements.has("tf3_KL_LS_Jackfruit_Tree") and library.far_placements.size() == 1) else "Placements %s" % str(library.far_placements.keys())
