extends RefCounted
## Rank lineside growth (docs/lineside-growth.md): the railway strip the ground shader
## reads (geographic_scenery_chunk.gd _strip_at) and the rank grass patch
## (coastal_groundcover.gd).
const Chunk:=preload("res://game/geographic_scenery_chunk.gd")
const Grass:=preload("res://game/coastal_groundcover.gd")

class Support extends RefCounted:
	var tracks: Array # z of straight tracks along x
	func nearest(p: Vector2) -> Dictionary:
		var best:=INF
		for z: float in tracks:best=minf(best,absf(p.y-z))
		return {distance=best,height=0.0,chain=0.0}

class Geo extends RefCounted:
	const CELL:=256.0
	var segments:=[]
	var rail_bins:={}
	var formation_support
	func _init(centre_z: float,tracks: Array) -> void:
		segments.append({a=Vector3(-2000,0,centre_z),b=Vector3(2000,0,centre_z),s=0.0})
		for x in range(-9,9):
			for z in range(-2,2):rail_bins[Vector2i(x,z)]=[0]
		formation_support=Support.new();formation_support.tracks=tracks

func _beyond(uv2: Vector2) -> float:
	return absf(uv2.x)-(uv2.y-Chunk.STRIP_DATA)

func test_strip_gives_metres_beyond_the_outer_track_either_side():
	var chunk=Chunk.new(Geo.new(0.0,[-2.65,2.65]),{},null)
	for case in [[7.0,4.35],[-9.0,6.35],[2.65,0.0],[-20.0,17.35]]:
		var uv2: Vector2=chunk._strip_at(Vector2(10,case[0]))
		if uv2.y<Chunk.STRIP_DATA:return "No strip data beside the line"
		if absf(_beyond(uv2)-case[1])>.01:return "At %.2f m: %.2f beyond the outer track, not %.2f" % [case[0],_beyond(uv2),case[1]]
	return true

func test_strip_follows_the_outer_track_when_the_alignment_is_one_track():
	# Reference alignment on one track, the second track 5.3 m to one side.
	var chunk=Chunk.new(Geo.new(0.0,[0.0,5.3]),{},null)
	for case in [[10.0,4.7],[-6.0,6.0],[5.3,0.0],[0.0,0.0]]:
		var uv2: Vector2=chunk._strip_at(Vector2(-30,case[0]))
		if absf(_beyond(uv2)-case[1])>.01:return "At %.2f m: %.2f beyond the outer track, not %.2f" % [case[0],_beyond(uv2),case[1]]
	return true

func test_strip_is_linear_so_the_8m_lattice_carries_it():
	var chunk=Chunk.new(Geo.new(0.0,[-2.65,2.65]),{},null)
	var a: Vector2=chunk._strip_at(Vector2(40,-3))
	var b: Vector2=chunk._strip_at(Vector2(48,5))
	var middle: Vector2=chunk._strip_at(Vector2(44,1))
	if a.lerp(b,.5).distance_to(middle)>.001:return "Strip offset is not linear across the line"
	return true

func test_far_ground_has_no_strip_and_keeps_its_side():
	var chunk=Chunk.new(Geo.new(0.0,[-2.65,2.65]),{},null)
	var far: Vector2=chunk._strip_at(Vector2(10,-80))
	if far.y!=0.0:return "Ground 80 m out still in the strip"
	if far.x>=0.0:return "Far ground lost its side (a triangle to it would cross the line)"
	return true

func test_rank_grass_is_tall_tussocks_inside_the_budget_and_footprint():
	for level: Array in [[384,1.0],[96,2.0],[24,4.0]]:
		var mesh:=Grass.mesh(null,level[0],level[1])
		if mesh.get_faces().size()!=level[0]*Grass.RANK_SHARE/4*9:return "Grass triangle budget changed"
		for p in mesh.get_faces():
			if Vector2(p.x,p.z).length()>1.9:return "Grass outside its clearance footprint"
	var faces:=Grass.mesh(null).get_faces()
	var tall:=0
	for i in range(8,faces.size(),9):
		if faces[i].y>.45:tall+=1
	if tall<faces.size()/9/3:return "Lawn: too few blades over 45 cm (%d)" % tall
	return true
