extends RefCounted
## Nothing drawn beside the railway stands in a track's structure gauge (the Indian
## Railways schedule of dimensions: tools/lineside_clearance.gd, docs/lineside-clearance.md).
## The whole map is surveyed by tools/survey_lineside_clearance.gd (minutes); this holds the
## rule at the stations relaid in R109 and at the places the survey found things in tracks.
const Scan := preload("res://tools/lineside_clearance.gd")
const Place := preload("res://game/signal_post_place.gd")
const Mount := preload("res://game/signal_mount.gd")
const Lineside := preload("res://game/lineside_furniture_view.gd")
const Boards := preload("res://game/track_speed_board_view.gd")
const Lighting := preload("res://game/station_lighting.gd")
const Furniture := preload("res://game/station_furniture.gd")
const Bands := preload("res://game/station_platform_bands.gd")
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
## Kayamkulam, Shoranur, Thrissur, Podanur, Kanjikode, Ernakulam Jn (relaid in R109), and
## Walayar, where the survey of 6 Dec 2026 found cess grass on the ghat's line B.
const STATIONS := ["KYJ","SRR","TCR","PTJ","KJKD","ERS","WRA"]
const RADIUS := 1600.0

static var _world: RailWorld
static var _region: RailWorld
static var _lineside

## The shipped railway (the relaid stations are on the further lines' map).
static func _shipped() -> RailWorld:
	if _world!=null:return _world
	Kerala.todays_railway(false)
	_world=Kerala.build(true)
	return _world

static func _areas(w: RailWorld, margin: float) -> Array:
	var out:=[]
	for c: Vector3 in _centres(w):out.append(Rect2(c.x-RADIUS-margin,c.z-RADIUS-margin,(RADIUS+margin)*2,(RADIUS+margin)*2))
	return out

## The railway near the stations only (its tracks, signals and stations), for the
## builders that lay out the whole map when made (lineside, speed boards: seconds).
static func _near_world() -> RailWorld:
	if _region!=null:return _region
	var w:=_shipped()
	var areas:=_areas(w,600.0)
	var selected:=[]
	for id: String in w.graph.edges:
		if Scan._touches(w.graph.edges[id].points,areas):selected.append(id)
	var r:=RailWorld.new()
	r.graph=preload("res://game/local_track_graph.gd").new(w.graph,Vector3.ZERO,selected)
	for sid: String in w.signals:
		if r.graph.edges.has(w.signals[sid].edge):r.signals[sid]=w.signals[sid]
	r.stations=w.stations
	r.scenery=w.scenery
	_region=r
	return r

static func _centres(w: RailWorld) -> Array:
	var out:=[]
	for st: Dictionary in w.stations:
		if str(st.code) in STATIONS:out.append(st.origin)
	return out

static func _near(centres: Array, p: Vector3, margin: float=0.0) -> bool:
	for c: Vector3 in centres:
		if Vector2(c.x-p.x,c.z-p.z).length()<=RADIUS+margin:return true
	return false

## One index of the tracks near the stations, emptied for each test.
static var _scanner
static func _scan(w: RailWorld, _centres_unused: Array):
	if _scanner==null:_scanner=Scan.new(w.graph,_areas(w,400.0))
	_scanner.findings.clear();_scanner.looked.clear()
	return _scanner

static func _report(scan) -> String:
	var objects: Array=scan.objects()
	if objects.is_empty():return ""
	var o: Dictionary=objects[0]
	return "%d objects in a track's gauge; worst %s %.2f m from %s:%.0f at %.2f m over rail (needs %.2f)" % [objects.size(),o.kind,o.d,o.edge,o.s,o.h,o.need]

## Only the tracks near some places, for signal_post_place.gd's index (the whole
## railway's takes seconds).
class Region:
	var graph
	var edges:={}
	func _init(g, areas: Array) -> void:
		graph=g
		for id: String in g.edges:
			if Scan._touches(g.edges[id].points,areas):edges[id]=g.edges[id]
	func position(id: String, s: float) -> Vector3:return graph.position(id,s)
	func tangent(id: String, s: float, dir: int) -> Vector3:return graph.tangent(id,s,dir)

func test_the_gauge_is_the_schedule_of_dimensions():
	var cases:=[[-.3,1.905],[0.0,1.905],[.3,1.905],[.685,2.1325],[1.065,2.36],[3.0,2.36],[4.4,2.36],[4.6,1.7],[5.0,0.0],[-.7,0.0]]
	for c: Array in cases:
		if not is_equal_approx(Scan.required(c[0]),c[1]):return "at %.2f m over rail the gauge is %.3f m, not %.3f" % [c[0],Scan.required(c[0]),c[1]]
	return true

func test_the_scan_sees_a_post_in_the_six_foot_and_not_one_in_the_cess():
	var g:=TrackGraph.new()
	for i in 2:
		g.add_node("a%d" % i,Vector3(i*4.5,0,0));g.add_node("b%d" % i,Vector3(i*4.5,0,-400))
		g.add_edge("t%d" % i,"a%d" % i,"b%d" % i)
	var scan=Scan.new(g)
	# A post 2.25 m from both tracks (the middle of the six-foot), 2 m over rail.
	scan.points(PackedVector3Array([Vector3(2.25,2.5,-100)]),"post")
	if scan.findings.size()!=2:return "a post in the six-foot fouled %d tracks, not 2" % scan.findings.size()
	scan.findings.clear()
	scan.points(PackedVector3Array([Vector3(-2.5,2.5,-100),Vector3(-1.95,.6,-100)]),"post")
	if not scan.findings.is_empty():return "a post 2.5 m out in the cess was reported"
	# A platform's coping (1.68 m, 0.84 m over rail) is allowed for stations only.
	scan.points(PackedVector3Array([Vector3(-1.68,1.34,-100)]),"platform",true)
	if not scan.findings.is_empty():return "a platform coping was reported"
	scan.points(PackedVector3Array([Vector3(-1.68,1.34,-100)]),"board")
	if scan.findings.is_empty():return "a board 1.68 m from the track was not reported"
	scan.findings.clear()
	# Beyond a buffer stop the track's gauge ends.
	scan.points(PackedVector3Array([Vector3(0,2.5,3.0)]),"building")
	return true if scan.findings.is_empty() else "something beyond a buffer stop was reported"

## Signal posts, heads, arrows, gantries and brackets (signal_post_place.gd placements,
## signal_mount.gd, as world_view.gd _build_signal builds them).
func test_signals_at_the_relaid_stations_stand_clear():
	var w:=_shipped()
	if w==null:return "no catalogue"
	var centres:=_centres(w)
	if centres.size()!=STATIONS.size():return "only %d of the stations found" % centres.size()
	var region:=Region.new(w.graph,_areas(w,300.0))
	var index:=Place.index(region)
	var scan=_scan(w,centres)
	var near:={}
	for sid: String in w.signals:
		var sig: Dictionary=w.signals[sid]
		if region.edges.has(sig.edge) and _near(centres,w.graph.position(sig.edge,sig.s),200.0):near[sid]=sig
	var places:=Place.placements(region,index,near)
	var checked:=0
	for sid: String in near:
		var sig: Dictionary=near[sid]
		if not _near(centres,w.graph.position(sig.edge,sig.s)):continue
		var fwd: Vector3=w.graph.tangent(sig.edge,sig.s,sig.dir)
		var node:=Node3D.new()
		node.position=Place.head_at(w.graph,sig,places[sid])
		node.basis=Basis.looking_at(-fwd,Vector3.UP)
		Mount.build(node,places[sid],null,null,sid in w.automatic_signals,sid)
		scan.scan(node,Transform3D.IDENTITY,func(_n)->String:return "signal "+sid)
		node.free()
		checked+=1
	if checked<100:return "only %d signals near the relaid stations" % checked
	var bad:=_report(scan)
	return true if bad.is_empty() else bad

## Km posts, location boxes, gradient posts, W/L boards, cess grass and cable markers.
func test_lineside_furniture_and_cess_at_the_relaid_stations_stand_clear():
	var w:=_shipped()
	if w==null:return "no catalogue"
	var centres:=_centres(w)
	if _lineside==null:_lineside=Lineside.new(_near_world(),null,null)
	var scan=_scan(w,centres)
	var counts:={}
	for job: Dictionary in _lineside.jobs:
		if job.item=="level_crossing" or not _near(centres,job.point):continue
		counts[job.item]=int(counts.get(job.item,0))+1
		if job.item=="cess":
			var placed: Dictionary=_lineside.cess_placements(job,null)
			for key in placed.pieces:
				var list:=PackedVector3Array()
				for t: Transform3D in placed.pieces[key]:list.append_array(_tuft(t))
				scan.points(list,"cess_grass")
			for t: Transform3D in placed.markers:scan.points(t*_marker(),"cable_marker")
			continue
		var built: Dictionary=_lineside.build(job,null)
		var item: String=job.item
		scan.scan(built.node,Transform3D(Basis(),built.origin),func(_n)->String:return item)
		built.node.free()
	for item in ["cess","location_box","whistle_board"]:
		if int(counts.get(item,0))<10:return "only %d %s near the relaid stations" % [counts.get(item,0),item]
	var bad:=_report(scan)
	return true if bad.is_empty() else bad

## A tuft by its outline in plan (grass keeps the 1.905 m at any height: Scan.points soft).
static var _tuft_points: PackedVector3Array
static func _tuft(t: Transform3D) -> PackedVector3Array:
	if _tuft_points.is_empty():_tuft_points=Scan.outline(Lineside.tuft_mesh())
	return t*_tuft_points
static func _marker() -> PackedVector3Array:
	return Lineside.marker_mesh().surface_get_arrays(0)[Mesh.ARRAY_VERTEX]

## Speed indicators (track_speed_board_view.gd).
func test_speed_boards_at_the_relaid_stations_stand_clear():
	var w:=_shipped()
	if w==null:return "no catalogue"
	var centres:=_centres(w)
	var view:=Boards.new(_near_world(),null)
	var scan=_scan(w,centres)
	var checked:=0
	for job: Dictionary in view.jobs:
		if not _near(centres,job.point):continue
		var built: Dictionary=view.build(job)
		scan.scan(built.node,Transform3D(Basis(),built.origin),func(_n)->String:return "speed_board")
		built.node.free()
		checked+=1
	if checked<40:return "only %d speed boards near the relaid stations" % checked
	var bad:=_report(scan)
	return true if bad.is_empty() else bad

## Platform lamp posts (station_lighting.gd) and platform furniture (station_furniture.gd).
func test_platform_lamps_and_furniture_at_the_relaid_stations_stand_clear():
	var w:=_shipped()
	if w==null:return "no catalogue"
	var centres:=_centres(w)
	var scan=_scan(w,centres)
	var holder:=Node3D.new()
	var lighting=Lighting.new(w,holder)
	var shape: PackedVector3Array=(lighting.posts.multimesh.mesh as Mesh).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var posts:=0
	for group: Dictionary in lighting.groups:
		for site: Dictionary in group.sites:
			if site.get("kind","")!="post" or not _near(centres,site.position):continue
			scan.points(Transform3D(site.basis,site.position)*shape,"lamp_post",true)
			posts+=1
	holder.free()
	var faces:=0
	for st: Dictionary in w.stations:
		if not str(st.code) in STATIONS:continue
		var batch=preload("res://game/geographic_mesh.gd").new()
		var root:=Node3D.new()
		var placed:={}
		for face in Bands.faces(st):
			Furniture.draw(batch,root,w.graph,st,face,Vector3.ZERO,placed)
			faces+=1
		for surface: String in batch.surfaces:
			var arrays: Array=(batch.surfaces[surface] as SurfaceTool).commit_to_arrays()
			scan.points(arrays[Mesh.ARRAY_VERTEX],"furniture:"+surface,true)
		root.free()
	if posts<20 or faces<20:return "only %d lamp posts and %d platform faces at the relaid stations" % [posts,faces]
	var bad:=_report(scan)
	return true if bad.is_empty() else bad

## The gangs and their material at the temporary speed restrictions (work_sites.gd):
## the new rails lay across the tracks (6 Dec 2026), workers stood 2.4 m off other lines.
func test_work_sites_stand_clear():
	var w:=_shipped()
	var sites:=preload("res://game/work_sites.gd").new()
	sites.setup(w,Vector3.ZERO,null)
	if sites.sites.is_empty():sites.free();return "no work sites"
	var scan=Scan.new(w.graph,sites.sites.map(func(site)->Rect2:return Rect2(site.anchor.x-1500,site.anchor.z-1500,3000,3000)))
	scan.scan(sites,Transform3D.IDENTITY,func(_n)->String:return "work_site")
	sites.free()
	var bad:=_report(scan)
	return true if bad.is_empty() else bad

## Overhead equipment under a road deck that runs beside the line too low to be over it
## (an overbridge's approach): no drop tube hangs from it into the gauge (Chengannur, 7 Dec
## 2026; geographic_ohe_layout.gd `_hung`). The relaid stations' masts are surveyed by
## tools/survey_lineside_clearance.gd (the whole map's layout takes half a minute to make).
func test_overhead_equipment_by_a_low_deck_stands_clear():
	return _low_deck(preload("res://game/geographic_ohe_layout.gd"))

static func _low_deck(Layout) -> Variant:
	var drops:=0
	for height in [4.0,5.2,6.5,7.2,10.0]:
		var w:=RailWorld.new()
		for i in 2:
			var eid:="R"+str(i)
			w.graph.add_node(eid+"A",Vector3(0,0,i*5.3));w.graph.add_node(eid+"B",Vector3(900,0,i*5.3))
			w.graph.add_edge(eid,eid+"A",eid+"B")
			w.graph.edges[eid].merge({chainage_start=0.0,chainage_end=900.0})
		var layout=Layout.new(w)
		# An elevated road along the line, its centre 4 m out from the first track,
		# `height` over the track reference (geographic_ohe_layout.gd's own test case).
		layout._index_deck(Vector2(150,-4),Vector2(750,-4),height,height)
		layout.rows=PackedFloat64Array();layout.soffit={};layout._build_rows()
		var scan=Scan.new(w.graph)
		var hung:=0
		for eid: String in w.graph.edges:
			var batch=preload("res://game/geographic_mesh.gd").new()
			for plan in layout.plans(eid,0.0,900.0,Vector3.ZERO):
				layout.draw(batch,plan)
				if plan.get("soffit",false):hung+=1
				for fixture in plan.get("fixtures",[]):if fixture.kind=="drop":drops+=1
			for surface: String in batch.surfaces:
				if surface=="wire":continue
				scan.points((batch.surfaces[surface] as SurfaceTool).commit_to_arrays()[Mesh.ARRAY_VERTEX],"ohe:"+surface)
		var bad:=_report(scan)
		if not bad.is_empty():return "a deck %.1f m up beside the line: %s" % [height,bad]
		if hung==0:return "no support hangs by a deck %.1f m up" % height
	# A real overbridge (10 m) still carries the wire on drop tubes.
	return true if drops>0 else "no drop tube under any deck"

## The yellow nameboards (geographic_railway_chunk.gd nameboards()) at the stations where
## they stood on a neighbouring track (on SRR P8's centre line).
func test_station_nameboards_stand_clear():
	var w:=_shipped()
	var codes:=["SRR","VTK","CLT","TRVL","NCJ","KZK","TVCN","SRTL","VAK","KPY","ALLP","KYJ"]
	var Chunk:=preload("res://game/geographic_railway_chunk.gd")
	var box:=BoxMesh.new();box.size=Vector3(5.6,1.5,.1)
	var post:=BoxMesh.new();post.size=Vector3(.13,2.4,.13)
	var areas:=[]
	for st: Dictionary in w.stations:
		if str(st.code) in codes:areas.append(Rect2(st.origin.x-1800,st.origin.z-1800,3600,3600))
	var scan=Scan.new(w.graph,areas)
	var boards:=0
	for st: Dictionary in w.stations:
		if not str(st.code) in codes:continue
		for board: Dictionary in Chunk.nameboards(w,st):
			var node:=Node3D.new()
			for part: Array in [[box,Vector3.UP*3.45],[post,Vector3(-2.4,2.45,0)],[post,Vector3(2.4,2.45,0)]]:
				var m:=MeshInstance3D.new();m.mesh=part[0];m.position=part[1];node.add_child(m)
			scan.scan(node,Transform3D(board.basis,board.position),func(_n)->String:return "nameboard "+str(st.code),true)
			node.free()
			boards+=1
	if boards<30:return "only %d nameboards at the %d stations" % [boards,codes.size()]
	var bad:=_report(scan)
	return true if bad.is_empty() else bad

## Hanging screens and the seats round shed columns on Varkala's and Mayyanad's narrow
## platforms (station_board_screens.gd, station_platform_civil.gd shelters), and the
## ramps off Kayamkulam's island where its roads close in (station_platform_civil.gd ramp).
func test_narrow_platform_furniture_and_island_ramps_stand_clear():
	var w:=_shipped()
	var Civil:=preload("res://game/station_platform_civil.gd")
	var Screens:=preload("res://game/station_board_screens.gd")
	var areas:=[]
	var picked:=[]
	for st: Dictionary in w.stations:
		if str(st.code) in ["VAK","MQU","KYJ"]:picked.append(st);areas.append(Rect2(st.origin.x-1600,st.origin.z-1600,3200,3200))
	var scan=Scan.new(w.graph,areas)
	var housing:=BoxMesh.new();housing.size=Vector3(Screens.SCREEN.x+.1,Screens.SCREEN.y+.1,.09)
	var screens:=0
	for st: Dictionary in picked:
		for site: Dictionary in Screens.sites(w.graph,st,Vector3.ZERO):
			var m:=MeshInstance3D.new();m.mesh=housing
			scan.scan(m,Transform3D(site.basis,site.p),func(_n)->String:return "screen "+str(st.code),true)
			m.free();screens+=1
		var batch=preload("res://game/geographic_mesh.gd").new()
		for face in Bands.faces(st):
			Civil.shelters(batch,w.graph,st,face,Vector3.ZERO)
			if str(st.code)=="KYJ":
				var span:=preload("res://sim/berth_clearance.gd").platform_span(w,face.edge)
				# The platform itself, as geographic_railway_chunk.gd lays it in 8 m pieces.
				var ground:=Ground.new(w.graph.position(face.edge,span.x).y-.6)
				for s in range(ceili(span.x),floori(span.y),8):
					var a: Vector3=w.graph.position(face.edge,s);var b: Vector3=w.graph.position(face.edge,minf(s+8,span.y))
					var right:=w.graph.tangent(face.edge,s,1).cross(Vector3.UP);var right_b:=w.graph.tangent(face.edge,minf(s+8,span.y),1).cross(Vector3.UP)
					var piece: Dictionary=face.duplicate()
					piece.platform_width=Civil.width_at(w.graph,face,s,minf(s+8,span.y))
					Civil.edge(batch,ground,a,b,right,face.platform_side,piece.platform_width,Vector3.ZERO,false,false,right_b)
					Civil.deck(batch,st,piece,a,b,right,right_b,s,minf(s+8,span.y),[])
				for end in [[float(ceili(span.x)),-1.0],[span.y,1.0]]:
					Civil.ramp(batch,Ground.new(w.graph.position(face.edge,span.x).y-.6),w.graph,face.edge,end[0],end[1],face.platform_side,face.platform_width,Vector3.ZERO,st)
		for surface: String in batch.surfaces:
			scan.points((batch.surfaces[surface] as SurfaceTool).commit_to_arrays()[Mesh.ARRAY_VERTEX],"platform:"+surface,true)
	if screens<6:return "only %d screens" % screens
	var bad:=_report(scan)
	return true if bad.is_empty() else bad

## Ground at one height, for station_platform_civil.gd ramp() without the map's terrain.
class Ground:
	var y:=0.0
	func _init(height: float) -> void:y=height
	func ground_at(_x: float,_z: float) -> float:return y

## The depot workshop beside every depot (geographic_railway_chunk.gd _workshop_offset):
## it stood over roads 1 and 2.
func test_depot_workshops_stand_clear_of_the_depot_roads():
	var w:=_shipped()
	var Chunk:=preload("res://game/geographic_railway_chunk.gd")
	var chunk=Chunk.new(w,null,{},null)
	var bounds: Array=preload("res://game/authored_station.gd").prepare("ERS_WORKSHOP").bounds
	var depth: float=float(bounds[1][1])-float(bounds[0][1])+2.0
	var length: float=float(bounds[1][0])-float(bounds[0][0])+2.0
	var placed:=0
	var areas:=[]
	for road: String in w.depots:
		if road.ends_with("ROAD4"):
			var p: Vector3=w.graph.position(road,w.graph.edges[road].length*.65)
			areas.append(Rect2(p.x-300,p.z-300,600,600))
	var scan=Scan.new(w.graph,areas)
	for road: String in w.depots:
		if not road.ends_with("ROAD4"):continue
		var s: float=w.graph.edges[road].length*.65
		var forward:=w.graph.tangent(road,s,1)
		var outward:=forward.cross(Vector3.UP)*(1.0 if w.graph.edges[road].lateral>0 else -1.0)
		var at: float=chunk._workshop_offset(road,s,outward)
		if is_nan(at):continue
		placed+=1
		var centre: Vector3=w.graph.position(road,s)+outward*at
		var corners:=PackedVector3Array()
		for u in range(-4,5):
			for v in range(-2,3):corners.append(centre+forward*u*length/8.0+outward*v*depth/4.0+Vector3.UP*2.0)
		scan.points(corners,"workshop "+road)
	if placed<30:return "only %d of the depots have their workshop" % placed
	var bad:=_report(scan)
	return true if bad.is_empty() else bad
