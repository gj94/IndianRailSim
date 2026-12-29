extends RefCounted
const Track:=preload("res://game/track_view.gd")
const Detail:=preload("res://game/track_detail.gd")

func test_distant_meshes_reduce_work_and_keep_sleeper_bounds():
	Detail.prepare()
	var full:=Track.new()._sleeper_mesh()
	var near_box:=full.get_aabb();var far_box: AABB=Detail.meshes.sleeper.get_aabb()
	var clips:=Track.new()._fastening_mesh()
	return near_box.position.is_equal_approx(far_box.position) and near_box.size.is_equal_approx(far_box.size) and Detail.meshes.sleeper.get_faces().size()<full.get_faces().size()/2 and Detail.meshes.fastening.get_faces().size()<clips.get_faces().size()/4

## The far sleeper stands no higher over the stones than the near one, anywhere across: a plain box
## showed the headlight a whole pale face from 125 m on.
func test_far_sleeper_has_the_near_ones_height_across():
	Detail.prepare()
	for pair in [[Track.new()._sleeper_mesh(),Detail.meshes.sleeper],[Track.new()._sleeper_mesh(true),Detail.meshes.bearer]]:
		for x in [0.0,.3,.5,.8,1.0,1.2]:
			var near_top:=_top(pair[0],x);var far_top:=_top(pair[1],x)
			if absf(near_top-far_top)>.008:return "At %.1f m from the middle the far sleeper is %.3f high, the near one %.3f" % [x,far_top,near_top]
	return true

static func _top(mesh: Mesh,x: float) -> float:
	var f:=mesh.get_faces();var best:=-9.0
	for i in range(0,f.size(),3):
		var hit: Variant=Geometry3D.ray_intersects_triangle(Vector3(x,2,.013),Vector3.DOWN,f[i],f[i+1],f[i+2])
		if hit!=null:best=maxf(best,(hit as Vector3).y)
	return best

func test_track_reference_switch_restores_full_distance_and_far_replacement():
	Detail.prepare()
	var parent:=Node3D.new()
	var near_node:=MultiMeshInstance3D.new();parent.add_child(near_node)
	var mm:=MultiMesh.new();mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.mesh=Track.new()._sleeper_mesh();mm.instance_count=1;near_node.multimesh=mm
	near_node.visibility_range_end=650
	Detail.attach(near_node,"Sleepers",650,[Transform3D.IDENTITY])
	var far=parent.get_node("HLOD_Sleepers")
	var valid: bool=near_node.visibility_range_end==far.visibility_range_begin and far.visibility_range_end==650
	Detail.set_reference(parent,true)
	valid=valid and near_node.visibility_range_end==650 and not far.visible
	Detail.set_reference(parent,false)
	valid=valid and near_node.visibility_range_end==125 and far.visible
	parent.free()
	return valid

## Indian Railways section: crib filled to the sleeper top, a heaped shoulder
## beyond the sleeper end, a 1.5:1 slope reaching below the graded formation.
func test_ballast_section_fills_cribs_and_reaches_formation():
	var profile: Array=Track.bed_profile(0.0,0.0,0.0,false)
	if profile.size()!=13:return "Bed profile must keep 13 points (fixed quad strip): %d" % profile.size()
	for v: Vector2 in profile:
		if absf(v.x)<=1.30 and v.y<.275:return "Crib ballast below the sleeper top at x=%.2f: %.3f" % [v.x,v.y]
	if Track.bed_height(1.5)<.29:return "Shoulder not heaped beyond the sleeper end"
	var first: Vector2=profile[0];var last: Vector2=profile[12]
	if first.y>-.15 or last.y>-.15:return "Toe does not reach the formation (-.15)"
	if absf(first.x)<2.5 or absf(last.x)<2.5:return "Bed too narrow: %.2f" % last.x
	var slope: float=(profile[10].x-profile[11].x)/(profile[11].y-profile[10].y)
	if absf(absf(slope)-1.5)>.05:return "Shoulder slope is not 1.5:1 (%.2f)" % slope
	# Rails, sleepers and their positions are fixed by the simulation.
	if Track.RAIL_TOP!=.5:return "Rail top moved"
	var soil: Array=Track.bed_profile(0.0,0.0,0.0,true)
	if (soil[1] as Vector2).y<-.15 or (soil[1] as Vector2).y>0.0:return "Cess not just above the formation"
	return true

## Neighbouring beds (double line, loops, turnout leads) meet half way at the
## same height, so no seam or grass wedge shows between them.
func test_neighbouring_beds_meet_at_sleeper_level():
	for spacing in [5.3,8.0]:
		var a: Array=Track.bed_profile(0.0,0.0,spacing,false)
		var b: Array=Track.bed_profile(0.0,spacing,0.0,false)
		var join_a: Vector2=a[10]
		var join_b: Vector2=b[2]+Vector2(spacing,0)
		if not join_a.is_equal_approx(join_b):return "Beds at %.1f m do not meet: %s %s" % [spacing,join_a,join_b]
		if join_a.y<(.2 if spacing<6.0 else .15):return "Ballast between tracks %.1f m apart sinks to %.3f" % [spacing,join_a.y]
	# A turnout's shared bed hands over to two beds without a step.
	var merged: Array=Track.bed_profile(4.949,0.0,0.0,false)
	var split: Array=Track.bed_profile(0.0,0.0,4.95,false)
	if absf((merged[6] as Vector2).y-(split[10] as Vector2).y)>.01 or absf((merged[6] as Vector2).x-(split[10] as Vector2).x)>.01:
		return "Turnout bed steps where the two roads separate"
	return true

func test_parallel_track_is_found_by_chainage():
	var g:=TrackGraph.new()
	g.add_node("a",Vector3(0,0,0));g.add_node("b",Vector3(200,0,0))
	g.add_node("c",Vector3(0,0,5.3));g.add_node("d",Vector3(200,0,5.3))
	g.add_node("e",Vector3(0,0,-30));g.add_node("f",Vector3(200,0,-30))
	g.add_edge("U","a","b");g.add_edge("D","c","d");g.add_edge("FAR","e","f")
	for id in ["U","D","FAR"]:
		g.edges[id].chainage_start=1000.0;g.edges[id].chainage_end=1200.0
	var t:=Track.new();t.graph=g
	var p: Dictionary=t._sample("U",100.0)
	var fill: Vector2=t._fill_at("U",p)
	if not is_equal_approx(fill.y,5.3) or fill.x!=0.0:return "Double line not found: %s" % fill
	var q: Dictionary=t._sample("D",100.0)
	if not is_equal_approx(t._fill_at("D",q).x,5.3):return "Neighbour not found from the other side"
	return true
