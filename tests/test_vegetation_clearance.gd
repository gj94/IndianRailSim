extends RefCounted
const Clearance:=preload("res://game/vegetation_clearance.gd")
func world() -> RailWorld:
	var w:=RailWorld.new()
	w.graph.add_node("A",Vector3(-550,0,0));w.graph.add_node("B",Vector3(550,0,0))
	w.graph.add_edge("P1","A","B")
	w.stations=[{code="TEST",platform_tracks=["P1"],platform_details={P1={offset=0,platform_width=5,platform_side=-1}},platform_half=50}]
	return w

func test_new_grass_can_grow_beside_track_without_entering_ballast():
	var mask=Clearance.build(world())
	if mask.clear(Vector2(0,4),2):return "Grass can overhang ballast"
	return mask.clear(Vector2(0,7),2)

func test_platform_exclusion_uses_outer_edge_not_route_centreline():
	var w:=world()
	var mask=Clearance.build(w)
	if mask.clear(Vector2(0,-5),2):return "Grass grows on platform"
	return mask.clear(Vector2(0,-10),2)

func test_clearance_preserves_other_running_lines_and_depot_spurs():
	var w:=world()
	w.graph.add_node("C",Vector3(-60,0,22));w.graph.add_node("D",Vector3(60,0,22))
	w.graph.add_edge("DEPOT","C","D")
	var mask=Clearance.build(w)
	return not mask.clear(Vector2(0,22),2) and mask.clear(Vector2(0,14),2)

func test_grass_mesh_is_bounded_bent_geometry_with_fixed_triangle_budget():
	var mesh:=preload("res://game/coastal_groundcover.gd").mesh(StandardMaterial3D.new())
	var arrays:=mesh.surface_get_arrays(0)
	var points: PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
	var bounds:=mesh.get_aabb()
	if arrays[Mesh.ARRAY_INDEX].size()/3>1152:return "Ground cover exceeds agreed per-instance budget"
	# Rank railway grass (docs/lineside-growth.md): tussocks to about 1.2 m before the
	# patch's own .6-1.4 vertical scale.
	if bounds.size.y<.70 or bounds.size.y>1.30:return "Grass is a lawn or implausibly tall"
	for p in points:
		if Vector2(p.x,p.z).length()>2.01:return "Grass exceeds exclusion radius"
	return true

## What _open (game/kerala_roadside.gd) asks of a tile, on dry open land with no road near.
class OpenTile:
	class Ground:
		var station_sites := {}
		var vegetation_clearance
		## The main line's own index: it leaves out loops near the line.
		func nearest_rail(_x: float, z: float) -> Dictionary: return {distance = absf(z - 200.0)}
	class Roads:
		func clear(_p: Vector2, _radius: float) -> bool: return true
	var geo := Ground.new()
	var mapped_road_clearance := Roads.new()
	var water_levels := []
	func _class_at(_x: float, _z: float) -> int: return 1
	func _near_mapped_rail(_p: Vector2, _reach: float) -> bool: return false

## Nine utility poles stood on the loops laid 20 to 26 m from the line at Ettumanur (27 December 2026).
func test_no_pole_stands_on_a_loop_far_from_the_main_line():
	var w:=world()
	for at in [["A2",0.0],["B2",550.0]]:w.graph.add_node(at[0],Vector3(at[1],0,226))
	w.graph.add_edge("LOOP","A2","B2")
	var tile:=OpenTile.new();tile.geo.vegetation_clearance=Clearance.build(w)
	var Roadside:=preload("res://game/kerala_roadside.gd")
	if Roadside._open(tile,Vector2(250,226),Vector2(250,226)):return "A pole may stand on the loop"
	return Roadside._open(tile,Vector2(250,240),Vector2(250,240))
