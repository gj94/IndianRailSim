extends RefCounted
## Station fixes (agent earth): cut and bank faces, buffer stops at dead ends.
const Shore=preload("res://game/geographic_shore_cells.gd")
const Chunk=preload("res://game/geographic_scenery_chunk.gd")
const BufferStop=preload("res://game/buffer_stop.gd")

## A cutting crest running diagonally across the 2 m grid.
class Support:
	var fine_cells:={}
	var earth_cells:={}
	func _init():
		for x in 20:
			for z in 20:fine_cells[Vector2i(x,z)]=true
class Crest:
	# No railway near: the ground's railway strip (lineside growth) finds no track.
	const CELL := 256.0
	var segments:=[]
	var rail_bins:={}
	var station_sites:={}
	var formation_support=Support.new()
	func ground_at(x: float,z: float) -> float:
		var d:=(x+z)*.7071-60.0
		return 10.0 if d>0 else 10.0+d*1.8 # flat top, steep face below the crest
	func nearest_rail(_x: float,_z: float) -> Dictionary:return {distance=100.0}
## The same crest at 30 degrees to the grid, so it crosses lattice lines at
## every phase, and a 2:1 face that eases into the top as the real ones do.
class Ridge extends Crest:
	func ground_at(x: float,z: float) -> float:
		var d:=x*.5+z*.866-60.0
		if d>0:return 10.0
		return 10.0-2.0*(sqrt(d*d+1.0)-1.0)

func _chunk(data):
	var c=Chunk.new(data,{},null)
	c.mask.resize(4096);c.mask.fill(0)
	return c

func _plane(points: PackedVector3Array,p: Vector2) -> float:
	# Height on the rendered triangles (split along points 0-2).
	for tri in [[points[0],points[1],points[2]],[points[0],points[2],points[3]]]:
		var a:=Vector2(tri[0].x,tri[0].z);var b:=Vector2(tri[1].x,tri[1].z);var c:=Vector2(tri[2].x,tri[2].z)
		var det:=(b-a).cross(c-a)
		var u:=(p-a).cross(c-a)/det;var v:=(b-a).cross(p-a)/det
		if u>=-.0001 and v>=-.0001 and u+v<=1.0001:return tri[0].y+u*(tri[1].y-tri[0].y)+v*(tri[2].y-tri[0].y)
	return INF

func test_fine_quads_split_along_a_diagonal_crest_not_across_it():
	var c=_chunk(Crest.new())
	var worst:=0.0;var checked:=0
	for start in [Vector2(40,40),Vector2(32,48),Vector2(48,32)]:
		var corners:=PackedVector3Array()
		for o in [Vector2.ZERO,Vector2(8,0),Vector2(8,8),Vector2(0,8)]:corners.append(Vector3(start.x+o.x,c._ground(start.x+o.x,start.y+o.y),start.y+o.y))
		for q: PackedVector3Array in Shore.quads(c,start,corners,true):
			if absf(q[0].y-q[2].y)>absf(q[1].y-q[3].y)+.001:return "Quad split across the steeper diagonal"
			var centre:=Vector2((q[0].x+q[2].x)*.5,(q[0].z+q[2].z)*.5)
			worst=maxf(worst,absf(_plane(q,centre)-c._ground(centre.x,centre.y)));checked+=1
	# A fixed split put the crest crease 1.6 m off the true ground at a quad centre.
	if checked<40:return "Too few quads checked"
	return true if worst<.05 else "Crest still faceted by %.2f m" % worst

func _alpha_at(c,p: Vector2) -> float:
	var start:=Vector2(floorf(p.x/8)*8,floorf(p.y/8)*8)
	var corners:=PackedVector3Array()
	for o in [Vector2.ZERO,Vector2(8,0),Vector2(8,8),Vector2(0,8)]:corners.append(Vector3(start.x+o.x,c._ground(start.x+o.x,start.y+o.y),start.y+o.y))
	for q: PackedVector3Array in Shore.quads(c,start,corners,true):
		for tri in [[q[0],q[1],q[2]],[q[0],q[2],q[3]]]:
			var a:=Vector2(tri[0].x,tri[0].z);var b:=Vector2(tri[1].x,tri[1].z);var d:=Vector2(tri[2].x,tri[2].z)
			var det:=(b-a).cross(d-a)
			var u:=(p-a).cross(d-a)/det;var v:=(b-a).cross(p-a)/det
			if u<-.0001 or v<-.0001 or u+v>1.0001:continue
			var t:=[]
			for k in 3:t.append(Chunk.earthwork_tint(c._tint_normal(Vector2(tri[k].x,tri[k].z))).a)
			return t[0]+u*(t[1]-t[0])+v*(t[2]-t[0])
	return NAN

func test_rock_line_along_a_diagonal_crest_runs_straight():
	var c=_chunk(Ridge.new())
	var along:=Vector2(.866,-.5);var down:=Vector2(-.5,-.866)
	var origin:=Vector2(40.0,46.19) # on the crest .5x+.866z=60
	var low:=INF;var high:=-INF
	for i in 64:
		var base:=origin+along*(i*.25-8.0)
		var found:=NAN
		var s:=-1.0
		while s<6.0:
			if _alpha_at(c,base+down*s)>=Chunk.EARTH_ALPHA+(1.0-Chunk.EARTH_ALPHA)*ROCK:found=s;break
			s+=.05
		if is_nan(found):return "No rock face below the crest"
		low=minf(low,found);high=maxf(high,found)
	# A 2 m lattice drew this line as ~2 m saw-teeth.
	# Measured: 1.3 m with the near-step alpha, 0.05 m with the linear weight.
	return true if high-low<.25 else "Rock line wanders by %.2f m along a straight crest" % (high-low)

func test_quads_keep_their_footprint_and_winding():
	var c=_chunk(Crest.new())
	var start:=Vector2(40,40)
	var corners:=PackedVector3Array()
	for o in [Vector2.ZERO,Vector2(8,0),Vector2(8,8),Vector2(0,8)]:corners.append(Vector3(start.x+o.x,c._ground(start.x+o.x,start.y+o.y),start.y+o.y))
	var area:=0.0
	for q: PackedVector3Array in Shore.quads(c,start,corners,true):
		var a:=Vector2(q[0].x,q[0].z);var b:=Vector2(q[1].x,q[1].z);var d:=Vector2(q[2].x,q[2].z)
		if (b-a).cross(d-a)<=0:return "Winding flipped"
		area+=absf((b-a).cross(d-a))*.5+absf((d-a).cross(Vector2(q[3].x,q[3].z)-a))*.5
	return true if is_equal_approx(area,64.0) else "Fine quads do not tile the cell"

func test_bank_slopes_stay_grassed_and_cut_faces_turn_to_rock():
	var bank:=Vector3(-1,2,0).normalized()     # 1:2 embankment, n.y .894
	var steep:=Vector3(-1,1,0).normalized()     # 1:1 cut, n.y .707
	var face:=Vector3(-2,1,0).normalized()      # 2:1 laterite face
	if _e(Chunk.earthwork_tint(bank))>=ROCK:return "A uniform 1:2 bank flickers onto the rock face"
	if _e(Chunk.earthwork_tint(steep))<ROCK:return "1:1 cut face lost its laterite"
	if _e(Chunk.earthwork_tint(face))<.99:return "Steep face is not bare rock"
	# Linear in the slope: the rock line must fall on a contour, not hug vertices.
	var last:=_e(Chunk.earthwork_tint(Vector3.UP))
	for i in range(1,201):
		var a:=i*PI*.5/200.0
		var t:=_e(Chunk.earthwork_tint(Vector3(-sin(a),cos(a),0)))
		if absf(t-last)>.03:return "Tint jumps by %.2f at n.y %.3f" % [absf(t-last),cos(a)]
		last=t
	return _e(Chunk.earthwork_tint(Vector3.UP))<.001

func test_earthwork_and_land_cover_alphas_survive_8_bit_vertex_colours():
	# Vertex colours are stored as 8-bit: a .95 base read back as .949 and drew
	# every flat earthwork cell as bare sand. The shader tests EARTH_ALPHA-.006.
	var threshold:=Chunk.EARTH_ALPHA-.006
	for n in [Vector3.UP,Vector3(-1,2,0).normalized(),Vector3(-2,1,0).normalized()]:
		if roundf(Chunk.earthwork_tint(n).a*255.0)/255.0<threshold:return "Earthwork corner lost its flag"
	for land in 9:
		if roundf(Chunk.land_tint(land).a*255.0)/255.0>=threshold:return "Land cover %d reads as earthwork" % land
	return true

class Flat extends Crest:
	func ground_at(_x: float,_z: float) -> float:return 5.0

func test_fine_ground_cells_keep_the_land_cover_tint():
	# A railway-land pad (class 4) under a band of 2 m cells used to turn grass
	# green in the band, drawing the pad's edge as 8 m saw-teeth.
	var c=_chunk(Flat.new())
	c.mask.fill(4)
	c.batch=preload("res://game/geographic_mesh.gd").new()
	c._terrain(512,64,false)
	var arrays: Array=c.batch.surfaces["ground"].commit_to_arrays()
	var colours: PackedColorArray=arrays[Mesh.ARRAY_COLOR]
	var vertices: PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
	var pad:=Chunk.land_tint(4);var checked:=0
	for i in vertices.size():
		if vertices[i].x>100 or vertices[i].z>100:continue # the 2 m band of the fixture
		checked+=1
		if absf(colours[i].a-pad.a)>.01 or absf(colours[i].g-pad.g)>.01:return "2 m cell tinted %s, land cover %s" % [colours[i],pad]
	return true if checked>100 else "No fine cells checked"

## The shader's earthwork weight (geographic_ground.gdshader) and its rock line.
const ROCK:=.35
func _e(c: Color) -> float:return clampf((c.a-Chunk.EARTH_ALPHA)/(1.0-Chunk.EARTH_ALPHA),0.0,1.0)

func test_deep_cut_narrows_to_the_outer_road_beyond_the_platforms():
	const E=preload("res://game/geographic_earthworks.gd")
	var regions:=E.regions({stations=[{s=10000.0}]},{stations=[{roads=[{offset=-23.1},{offset=0.0},{offset=17.8}]}]})
	var bins:=E.index(regions)
	if not is_equal_approx(E.cut_half_width(bins,10000.0),E.half_width(bins,10000.0)):return "Platforms lost their full formation"
	var beyond:=E.cut_half_width(bins,10600.0)
	if absf(beyond-(23.1+E.CUT_MARGIN))>.01:return "Cut not narrowed to the outer road: %.1f" % beyond
	# Fill (natural below formation) keeps the whole envelope.
	var rail:={height=10.15,distance=40.0,bridge=false}
	if absf(E.grade(4.0,rail,51.1,beyond)-10.0)>.001:return "Embankment envelope narrowed"
	# A 12 m deep cut 40 m out: the face, not the flat floor.
	return true if E.grade(22.0,rail,51.1,beyond)>12.0 else "Still a flat trench 40 m out"

var geo_built
func test_no_platform_edge_is_buried_by_the_narrower_cut():
	var w=_world()
	if geo_built==null:
		geo_built=preload("res://game/geographic_data.gd").new(w.scenery.route)
		geo_built.install_railway(w)
	var worst:=-INF;var where:=""
	for st in w.stations:
		for face in preload("res://sim/platform_faces.gd").entries(st):
			var e: Dictionary=w.graph.edges[face.edge]
			var s:=0.0
			while s<=e.length:
				var p: Vector3=w.graph.position(face.edge,s)
				var r: Vector3=w.graph.tangent(face.edge,s,1).cross(Vector3.UP)*face.platform_side
				var q: Vector3=p+r*(2.02+face.platform_width+1.0)
				var over: float=geo_built.ground_at(q.x,q.z)-(p.y+1.26)
				if over>worst:worst=over;where="%s %s s=%d" % [st.code,face.edge,s]
				s+=25.0
	return true if worst<.5 else "Ground %.2f m above the platform behind %s" % [worst,where]

func test_road_under_the_kayamkulam_rail_bridge_has_headroom():
	var w=_world()
	if geo_built==null:
		geo_built=preload("res://game/geographic_data.gd").new(w.scenery.route)
		geo_built.install_railway(w)
	const E=preload("res://game/geographic_earthworks.gd")
	var roads: Array=E.underpass_roads(geo_built,Vector2i(floori(23920.0/512),floori(87391.0/512)))
	if roads.is_empty():return "SH5 not found under the bridge"
	var c: Vector2=roads[0].crossing
	var rail: Dictionary=geo_built.nearest_rail(c.x,c.y)
	var clearance: float=rail.height-geo_built.ground_at(c.x,c.y)
	return true if clearance>6.0 else "Only %.2f m under the deck" % clearance

var world
func _world():
	if world==null:world=preload("res://sim/layouts/kerala_coast.gd").build()
	return world

func test_every_dead_end_has_exactly_one_buffer_stop():
	var g=_world().graph
	var ends:=0;var stops:=0
	for nid in g.nodes:
		if g.nodes[nid].edges.size()==1:ends+=1
	for eid in g.edges:
		var length: float=g.edges[eid].length
		# Chunk the edge as the track view does (64 m pieces) and count once per chunk.
		var s:=0.0
		while s<length:
			stops+=BufferStop.transforms(g,eid,s,minf(s+64.0,length),Vector3.ZERO).size()
			s+=64.0
	if ends<100:return "Expected the depot fans and terminal ends, found %d" % ends
	return true if stops==ends else "%d dead ends but %d buffer stops" % [ends,stops]

func test_buffer_stop_faces_the_track_beyond_the_rail_end():
	var g=_world().graph
	for eid in ["CLT_DEPOT_LD_ROAD1","NCJ_DEPOT_RD_ROAD4","CLT_END_D"]:
		var e: Dictionary=g.edges[eid]
		var t: Array=BufferStop.transforms(g,eid,0.0,e.length,Vector3.ZERO)
		if t.size()!=1:return "No single stop on "+eid
		var at_b: bool=g.nodes[e.b].edges.size()==1
		var end: Vector3=g.position(eid,e.length if at_b else 0.0)
		var inside: Vector3=g.position(eid,e.length-20.0 if at_b else 20.0)
		var outward: Vector3=-t[0].basis.z
		if t[0].origin.distance_to(end)>.01:return "Stop not at the end of "+eid
		if outward.dot(inside-end)>-.9*Vector2(inside.x-end.x,inside.z-end.z).length():return "Stop on "+eid+" faces the wrong way"
	return true

func test_boundary_portals_get_no_buffer_stop():
	var w=preload("res://sim/layouts/kerala_coast.gd").build(true)
	var portals: Dictionary=w.scenery.get("network_portals",{})
	if portals.is_empty():return "Boundary build has no portals"
	for road in portals:
		if not BufferStop.transforms(w.graph,road,0.0,w.graph.edges[road].length,Vector3.ZERO).is_empty():return "Stop drawn across the network exit "+road
	return true

func test_buffer_stop_mesh_is_compact_and_has_its_finishes():
	var mesh:=BufferStop.build_mesh()
	if mesh.get_surface_count()!=5:return "Expected five finishes"
	for i in mesh.get_surface_count():
		if mesh.surface_get_material(i)==null:return "Unpainted surface"
	var box:=mesh.get_aabb()
	# Within the loading gauge width, beyond the rail end (-Z), buffer height ~1.6 m.
	if box.size.x>4.5 or box.end.z>.25 or box.position.z<-3.6:return "Stop footprint %s" % box
	return true if box.end.y>2.4 and box.end.y<3.2 else "Stop height %s" % box
