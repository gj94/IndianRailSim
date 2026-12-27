extends RefCounted
## Shapes kept once (game/primitive_arrays.gd) are the engine's own, vertex for vertex.
const Arrays := preload("res://game/primitive_arrays.gd")

func _same(mesh: PrimitiveMesh) -> bool:
	var own := mesh.get_mesh_arrays()
	var kept := Arrays.of(mesh)
	if own[Mesh.ARRAY_INDEX] != kept.indices or own[Mesh.ARRAY_NORMAL] != kept.normals or own[Mesh.ARRAY_TEX_UV] != kept.uvs: return false
	for i in own[Mesh.ARRAY_VERTEX].size():
		if not own[Mesh.ARRAY_VERTEX][i].is_equal_approx(kept.vertices[i]): return false
	return true

func test_a_box_of_any_size_is_the_engines_box():
	for size in [Vector3.ONE, Vector3(.07, 9.2, .07), Vector3(14.5, .03, 1.1)]:
		var mesh := BoxMesh.new(); mesh.size = size
		if not _same(mesh): return "a box of %s differs" % size
	return true

func test_a_cylinder_is_the_engines_and_not_another_ones():
	for radius in [.14, .162]:
		var mesh := CylinderMesh.new(); mesh.top_radius = radius; mesh.bottom_radius = radius; mesh.height = .05; mesh.radial_segments = 16; mesh.rings = 1
		if not _same(mesh): return "a cylinder of radius %s differs" % radius
	return true

## In play a mesh is not read back from the graphics card to be put into another: the renderer
## finishes every frame under way first (26 December 2026, docs/smooth-steps.md). These do it
## behind the loading screen only; a new one needs a look at when it runs.
func test_only_known_scripts_read_a_plain_shape_back() -> Variant:
	var known := ["primitive_arrays.gd", "buffer_stop.gd", "route_feather_view.gd", "station_lighting.gd", "track_detail.gd", "track_view.gd"]
	var bad := []
	for file in DirAccess.get_files_at("res://game"):
		if not file.ends_with(".gd") or file in known: continue
		var text := FileAccess.get_file_as_string("res://game/" + file)
		if ".append_from(" in text or ".get_mesh_arrays()" in text: bad.append(file)
	return true if bad.is_empty() else "read a shape back: %s" % [bad]

func test_all_points_share_two_sets_of_rods() -> Variant:
	var Track := preload("res://game/track_view.gd")
	var right: ArrayMesh = Track.rods_mesh(1.0); var left: ArrayMesh = Track.rods_mesh(-1.0)
	if Track.rods_mesh(1.0) != right or right == left: return "made afresh, or both the same"
	if right.surface_get_array_index_len(0) != 7 * 36: return "not seven boxes: %d" % right.surface_get_array_index_len(0)
	# The drive rod ends at the machine, 1.47 m out on its side.
	return true if is_equal_approx(right.get_aabb().end.x, 1.47) and is_equal_approx(left.get_aabb().position.x, -1.47) else "the rods do not reach the machine: %s %s" % [right.get_aabb(), left.get_aabb()]
