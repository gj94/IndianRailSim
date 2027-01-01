extends RefCounted
## Level-crossing and bridge dressing (game/crossing_dressing.gd, game/crossing_dressing_bridges.gd,
## docs/crossings-and-bridges.md): placement rules. Nothing new stands in the train's path,
## everything is the same however often (and from whatever chunk origin) it is built, quiet
## gates have no lodge, and the bridge railings, boards and guard rails keep the structure gauge.
const Gates := preload("res://game/level_crossing_view.gd")
const Dressing := preload("res://game/crossing_dressing.gd")
const Dress := preload("res://game/crossing_dressing_bridges.gd")
const Bridges := preload("res://game/geographic_bridges.gd")
const GeoMesh := preload("res://game/geographic_mesh.gd")
var world
var geo
var layout

func setup() -> void:
	if world != null:return
	world = preload("res://sim/layouts/kerala_coast.gd").build()
	geo = preload("res://game/geographic_data.gd").new(world.scenery.route)
	layout = preload("res://game/geographic_ohe_layout.gd").new(world)

func _double_line(angle: float) -> Dictionary:
	var w:=RailWorld.new();var g:=w.graph
	g.add_node("a",Vector3(-500,0,0));g.add_node("b",Vector3(500,0,0))
	g.add_node("c",Vector3(-500,0,4.5));g.add_node("d",Vector3(500,0,4.5))
	g.add_edge("U","a","b");g.add_edge("D","c","d")
	var tracks:=preload("res://game/scenery_clearance.gd").new(g)
	var road:=Vector3(cos(deg_to_rad(angle)),0,sin(deg_to_rad(angle)))
	return {tracks=tracks,road=road}

## Builds a crossing with every deferred piece; {kinds: kind -> PackedVector3Array, node, labels}.
func _built(job: Dictionary) -> Dictionary:
	var assembly:=Node3D.new()
	var batch:=GeoMesh.new()
	Gates.build(assembly,batch,job)
	for piece: Callable in assembly.get_meta("later",[]):piece.call(batch)
	var kinds:={}
	for kind: String in batch.surfaces:kinds[kind]=(batch.surfaces[kind] as SurfaceTool).commit_to_arrays()[Mesh.ARRAY_VERTEX]
	var labels:=assembly.find_children("*","Label3D",true,false).size()
	var skirts:=assembly.find_children("BoomSkirt","MeshInstance3D",true,false).size()
	assembly.free()
	return {kinds=kinds,labels=labels,skirts=skirts}

func _job(id: String, highway: String, angle: float) -> Dictionary:
	var site:=_double_line(angle)
	var job:={id=id,highway=highway,point=Vector3.ZERO,forward=site.road,width=5.5,span=0.0,lodge=[4.0,9.0],track=Vector2(1,0)}
	Gates.fit(job,site.tracks)
	return job

## Nothing of the fences, winches, boards or skirts (or anything else) rises above the
## rail top within GATE_CLEAR of a track centre, square and skewed, single and double line.
func test_fences_winches_and_boards_stand_clear_of_the_tracks():
	for angle in [90.0,55.0,35.0]:
		for id in ["lc:1:1","lc:7:3","lc:-9:12","lc:40:-2"]:
			var job:=_job(id,"secondary",angle)
			var basis:=Basis.looking_at(job.forward,Vector3.UP)
			var built:=_built(job)
			for kind: String in built.kinds:
				for v: Vector3 in built.kinds[kind]:
					var p:=basis*Vector3(v.x,0,v.z)
					var near:=minf(absf(p.z),absf(p.z-4.5))
					if near<Gates.GATE_CLEAR-.01 and v.y>.701:return "%s %s at %.0f°: %s %.2f m from a track rises to %.2f" % [id,kind,angle,kind,near,v.y]
	return true

## Every site's finish, paint, fences and lodge come from its id alone: the same twice.
func test_dressing_is_the_same_every_build():
	var job:=_job("lc:123:456","primary",70.0)
	var a:=_built(job);var b:=_built(job.duplicate(true))
	if a.kinds.keys()!=b.kinds.keys():return "Kinds differ: %s / %s" % [a.kinds.keys(),b.kinds.keys()]
	for kind in a.kinds:
		if a.kinds[kind]!=b.kinds[kind]:return "Vertices of %s differ" % kind
	return true if a.labels==b.labels else "Labels differ"

## A quiet village gate has no lodge (frames 26 and 27); a primary road's has; both keep
## their lamp posts, a skirt under each boom, fences and the stop-look boards.
func test_quiet_gates_have_no_lodge_and_every_gate_is_dressed():
	if not Dressing.enabled():return true
	var quiet:=_built(_job("lc:5:5","residential",80.0))
	var busy:=_built(_job("lc:5:5","primary",80.0))
	if quiet.kinds.has("lc_lodge"):return "Lodge at a residential road"
	if not busy.kinds.has("lc_lodge"):return "No lodge at a primary road"
	for built in [quiet,busy]:
		if not built.kinds.has("lc_wood"):return "No fence"
		if built.skirts!=2:return "Expected two boom skirts, got %d" % built.skirts
		if built.labels<4:return "Stop-look boards missing (%d labels)" % built.labels
	return true

## Shipped sites: about two in five brick, a third black and yellow, few lodges.
func test_shipped_sites_mix_finishes_paints_and_lodges():
	if not Dressing.enabled():return true
	var brick:=0;var yellow:=0;var lodges:=0;var n:=0
	for job: Dictionary in Gates.jobs():
		if job.item!="level_crossing":continue
		n+=1
		if Dressing.finish(job)=="brick":brick+=1
		if Dressing.boom_paint(job).b=="black":yellow+=1
		if Dressing.busy(job):lodges+=1
	if n<200:return "Only %d crossings" % n
	if brick<n*.25 or brick>n*.55:return "%d of %d brick" % [brick,n]
	if yellow<n*.2 or yellow>n*.5:return "%d of %d black and yellow" % [yellow,n]
	return true if lodges<n*.25 else "%d of %d crossings have a lodge" % [lodges,n]

## Draws every road's part of a span through the chunk path (approaches, abutments, boards
## and the deck) into one batch from `origin`.
func _bridge(span: Dictionary, origin: Vector3) -> Dictionary:
	var batch:=GeoMesh.new()
	for eid: String in world.graph.edges:
		var e: Dictionary=world.graph.edges[eid]
		var parts: Array=Bridges.intervals(e,0,e.length,[span])
		if parts.is_empty():continue
		var lo: float=maxf(0.0,float(parts[0].start)-10.0);var hi: float=minf(e.length,float(parts[-1].end)+10.0)
		Bridges.draw(batch,world.graph,geo,layout,eid,lo,hi,origin)
	return {batch=batch}

func _span(source: String) -> Dictionary:
	for span in geo.bridges:
		if str(span.get("style",{}).get("source",""))==source:return span
	return {}

## Railings, chevron posts, refuges, boards and cable pipes stay 2.36 m (the structure gauge,
## docs/lineside-clearance.md) or more from every track
## centre; guard rails (the only new thing nearer) never rise to the rail top.
func test_bridge_dressing_keeps_the_structure_gauge():
	setup()
	if not Dress.enabled():return true
	for source in ["96075200","243544524","101821165"]:
		var span:=_span(source)
		if span.is_empty():return "Bridge %s not on the map" % source
		var mid: float=(float(span.start)+float(span.end))*.5
		var origin:=Vector3.ZERO
		for eid: String in world.graph.edges:
			var e: Dictionary=world.graph.edges[eid]
			if mid>=e.chainage_start and mid<e.chainage_end or mid<=e.chainage_start and mid>e.chainage_end:
				var p: Vector3=world.graph.position(eid,(mid-e.chainage_start)/(e.chainage_end-e.chainage_start)*e.length)
				origin=Vector3(floorf(p.x/256)*256,0,floorf(p.z/256)*256);break
		var batch=_bridge(span,origin).batch
		if not batch.surfaces.has("span_paint"):return "%s: no painted railings" % source
		for v: Vector3 in (batch.surfaces.span_paint as SurfaceTool).commit_to_arrays()[Mesh.ARRAY_VERTEX]:
			if not layout.clearance.clear_point(v+origin,2.36):return "%s: paint at %s within 2.36 m (the structure gauge) of a track" % [source,v+origin]
		if not batch.surfaces.has("metal"):return "%s: no guard rails" % source
	return Dress.GUARD_TOP<.5 and Dress.GUARD_OFFSET+.035<.70

## The same bridge built from two chunk origins (origin rebasing) puts its railings, boards
## and stains in the same absolute places.
func test_bridge_dressing_is_the_same_from_any_origin():
	setup()
	var span:=_span("243544524")
	if span.is_empty():return "Perumon bridge not on the map"
	var sets:=[]
	for origin: Vector3 in [Vector3(34560,0,109824),Vector3(34816,0,110080)]:
		var batch=_bridge(span,origin).batch
		var points:={}
		for kind in ["span_paint","span_grime"]:
			if not batch.surfaces.has(kind):continue
			for v: Vector3 in (batch.surfaces[kind] as SurfaceTool).commit_to_arrays()[Mesh.ARRAY_VERTEX]:
				var q: Vector3=v+origin
				points["%s:%d,%d,%d" % [kind,roundi(q.x*20),roundi(q.y*20),roundi(q.z*20)]]=true
		sets.append(points)
	if sets[0].is_empty():return "Nothing drawn"
	var missing:=0
	for key in sets[0]:
		if not sets[1].has(key):missing+=1
	# Float rounding at a 5 cm grid may move a handful of points across a cell edge.
	return true if missing<=sets[0].size()/100 else "%d of %d points moved" % [missing,sets[0].size()]

## Water names and numbers for the boards.
func test_bridge_boards_name_the_water():
	setup()
	var span:=_span("243544524")
	var batch:=GeoMesh.new()
	Dress.board(batch,geo,layout,Vector3(0,10,0),Vector3(0,0,-1),Vector3(1,0,0),span,Vector3(1e6,0,1e6))
	var labels: Array=batch.get_meta("labels",[])
	var texts:=labels.map(func(l):return l.text)
	return true if ("ASHTAMUDI LAKE" in texts and texts.any(func(t):return str(t).begins_with("BR. No."))) else "Board reads %s" % [texts]

## Road underpasses: height-gauge portals stand on roads under short railway bridges, their
## posts clear of every track (the structure gauge), the bar under the deck's soffit.
func test_underpass_gauges_keep_clear_of_the_tracks():
	setup()
	if not Dress.enabled():return true
	var found:=0
	for span in geo.bridges:
		if float(span.end)-float(span.start)>60.0:continue
		for eid: String in world.graph.edges:
			var e: Dictionary=world.graph.edges[eid]
			var parts: Array=Bridges.intervals(e,0,e.length,[span])
			if parts.is_empty():continue
			var p: Vector3=world.graph.position(eid,(parts[0].start+parts[0].end)*.5)
			var origin:=Vector3(floorf(p.x/256)*256,0,floorf(p.z/256)*256)
			var batch:=GeoMesh.new()
			for part in parts:Bridges._underpass(batch,world.graph,geo,layout,eid,part,origin)
			if not batch.has_meta("labels"):break
			found+=1
			for v: Vector3 in (batch.surfaces.span_paint as SurfaceTool).commit_to_arrays()[Mesh.ARRAY_VERTEX]:
				if not layout.clearance.clear_point(v+origin,2.36):return "Gauge at %s within the structure gauge" % [v+origin]
			break
		if found>=4:break
	return true if found>0 else "No underpass gauge found"

## The winch and the stop-look board are pushed clear of a road that bends away just past
## the gates.
func test_props_keep_off_a_bending_road():
	var job:=_job("lc:3:3","tertiary",90.0)
	job.approaches=[[[0,-2],[0,-6],[3,-10],[7,-14]],[[0,2],[0,6],[-3,10],[-7,14]]]
	var deck=Gates._deck(job,Callable())
	for q in [Vector2(4.0,-10.0),Vector2(-4.0,10.0)]:
		var moved: Vector2=Dressing.off_road(deck,q,Vector2(1,0) if q.x>0 else Vector2(-1,0),float(deck.road)+1.2)
		if Dressing._road_distance(deck,moved)<float(deck.road)+1.2-.01:return "Still on the road at %s" % [moved]
	return true
