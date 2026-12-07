extends SceneTree
## Everything drawn beside the railway, checked against every track's structure gauge
## (Indian Railways schedule of dimensions, broad gauge, new works: tools/lineside_clearance.gd,
## docs/lineside-clearance.md). Headless:
##
##   <godot> --headless --path . --script res://tools/survey_lineside_clearance.gd -- [options]
##
## Builds the railway and the game's own lineside builders exactly as the streamer does
## (game/geographic_world.gd), then each object's meshes, and checks every vertex against
## every track centre line near it: running lines, loops, sidings, yard and depot roads.
## What is looked at (--kinds, comma separated; default all):
##   signal         signal posts, heads, ladders, plinths (world_view.gd _build_signal)
##   speed_board    yellow speed indicators and their plates (track_speed_board_view.gd)
##   lineside       km posts, location boxes, gradient posts, LC whistle boards, cess grass
##                  and cable route markers (lineside_furniture_view.gd)
##   ohe            masts, portals, cantilevers, wires (geographic_ohe_layout.gd; bridges left out)
##   station        platforms, furniture, lamps, boards, sheds, footbridges, buildings,
##                  precincts (geographic_railway_chunk.gd build_station)
##   trackside      culverts, boundary walls and fences, sleeper stacks, rails, LC huts and the
##                  ghat's works (trackside_details.gd, ghat_works.gd) on each corridor tile
##   work_site      gangs and material at the temporary speed restrictions (work_sites.gd)
##   lamp_post      platform lamp posts beyond the sheds (station_lighting.gd)
## Level crossings (their road crosses the track by design) and bridges are not looked at.
## Options:
##   --at=KYJ,SRR,...   only around these stations (codes), within --radius (default 1500 m)
##   --list=<n>         print at most n entries (default 200)
##   --json=<file>      write every entry and the counts as JSON
## Headless, the MultiMesh instances other builders make (station props: palms, people,
## vehicles) cannot be read back and are listed as not read; without --headless (a window
## opens) they are checked too. The cess grass and markers and the lamp posts are checked
## from their placements either way.
## Prints one INTRUDES line per object (kind, place, edge:s, distance at height, needed),
## then counts by kind. Exit code 0 when nothing intrudes, 1 otherwise.
const Scan := preload("res://tools/lineside_clearance.gd")
const RailwayChunk := preload("res://game/geographic_railway_chunk.gd")
const SceneryChunk := preload("res://game/geographic_scenery_chunk.gd")
const AuthoredStation := preload("res://game/authored_station.gd")
const Details := preload("res://game/trackside_details.gd")
const Ghat := preload("res://game/ghat_works.gd")

var args := {}
var world: RailWorld
var wv
var scan
var centres: Array = []   # Vector3 of the stations asked for
var radius := 1500.0

func _initialize() -> void:call_deferred("run")

func run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--") and "=" in a:args[a.get_slice("=",0).trim_prefix("--")]=a.substr(a.find("=")+1)
		elif a.begins_with("--"):args[a.trim_prefix("--")]=true
	var began:=Time.get_ticks_msec()
	# The streamer works out signal sides on a pool thread, which a headless run skips.
	OS.set_environment("TRAIN_GAME_SIGNAL_SIDES","1")
	world=preload("res://sim/layouts/kerala_coast.gd").build(true)
	radius=float(args.get("radius","1500"))
	if args.has("at"):
		for code: String in str(args.at).to_upper().split(",",false):
			var found:=false
			for st in world.stations:
				if str(st.code)==code:centres.append(st.origin);found=true
			if not found:printerr("SURVEY unknown station ",code);quit(2);return
	var kinds: PackedStringArray=str(args.get("kinds","signal,speed_board,lineside,ohe,station,lamp_post,trackside,work_site")).split(",",false)
	var stand_in:=Train.new("SURVEY",20.0)
	stand_in.lifecycle="active"
	world.trains.clear();world.trains[stand_in.id]=stand_in
	var start: Vector3=centres[0] if not centres.is_empty() else world.stations[0].origin
	var road: String=_nearest_road(start)
	world.place_train(stand_in,road,world.graph.edges[road].length*.5,1)
	var stage:=Node3D.new();root.add_child(stage)
	wv=preload("res://game/geographic_world.gd").new()
	wv.selected_train=stand_in.id
	wv.build(world,stage)
	scan=Scan.new(world.graph)
	print("SURVEY railway and builders ready in %d ms (%d track segments)" % [Time.get_ticks_msec()-began,scan.seg_a.size()])
	for kind in kinds:
		var t:=Time.get_ticks_msec()
		match kind:
			"signal":_signals()
			"speed_board":_speed_boards()
			"lineside":_lineside()
			"ohe":_ohe()
			"station":_stations()
			"trackside":_trackside()
			"work_site":_work_sites()
			"lamp_post":_lamp_posts()
			_:printerr("SURVEY unknown kind ",kind)
		print("SURVEY %s looked at in %d ms" % [kind,Time.get_ticks_msec()-t])
	var objects: Array=scan.objects()
	var limit:=int(args.get("list","200"))
	var counts:={}
	for o: Dictionary in objects:counts[o.kind]=int(counts.get(o.kind,0))+1
	for i in mini(limit,objects.size()):
		var o: Dictionary=objects[i]
		print("INTRUDES %-26s %-6s ch %8.3f km  %s:%.0f%s  %.2f m at %.2f m over rail (needs %.2f)  xz:%.0f,%.0f" % [o.kind,_station(o.point),_chainage(o.edge,o.s)/1000.0,
			o.edge,o.s,"" if o.s_end-o.s<1 else "-%.0f" % o.s_end,o.d,o.h,o.need,o.point.x,o.point.z])
	if objects.size()>limit:print("... and %d more" % (objects.size()-limit))
	print("SURVEY %d vertices checked against %d track segments in %d s" % [scan.vertices,scan.seg_a.size(),(Time.get_ticks_msec()-began)/1000])
	var names: Array=scan.looked.keys();names.sort()
	for name: String in names:print("  %-30s %6d looked at  %4d intrude" % [name,scan.looked[name],int(counts.get(name,0))])
	for name: String in counts:
		if not scan.looked.has(name):print("  %-30s      ?           %4d intrude" % [name,counts[name]])
	if not scan.unread.is_empty():
		print("SURVEY not read (MultiMesh instances; a headless run cannot read them back, run windowed: drop --headless):")
		for name: String in scan.unread:print("  %-30s %6d" % [name,scan.unread[name]])
	print("SURVEY intruding objects: %d" % objects.size())
	if args.has("json"):
		var rows:=[]
		for o: Dictionary in objects:
			rows.append({kind=o.kind,station=_station(o.point),chainage=_chainage(o.edge,o.s),edge=o.edge,s=o.s,s_end=o.s_end,
				distance=o.d,height=o.h,needed=o.need,x=o.point.x,z=o.point.z})
		var file:=FileAccess.open(str(args.json),FileAccess.WRITE)
		file.store_string(JSON.stringify({looked=scan.looked,counts=counts,objects=rows},"\t"))
	quit(0 if objects.is_empty() else 1)

func _wanted(p: Vector3, margin: float=0.0) -> bool:
	if centres.is_empty():return true
	for c: Vector3 in centres:
		if Vector2(c.x-p.x,c.z-p.z).length()<=radius+margin:return true
	return false

func _nearest_road(p: Vector3) -> String:
	var best:="";var gap:=INF
	for id: String in world.graph.edges:
		var e: Dictionary=world.graph.edges[id]
		var q: Vector3=world.graph.position(id,e.length*.5)
		var d:=Vector2(q.x-p.x,q.z-p.z).length()
		if d<gap:gap=d;best=id
	return best

func _station(p: Vector3) -> String:
	var best:="(open line)";var gap:=2500.0
	for st: Dictionary in world.stations:
		var d:=Vector2(st.origin.x-p.x,st.origin.z-p.z).length()
		if d<gap:gap=d;best=str(st.code)
	return best

func _chainage(edge: String, s: float) -> float:
	var e: Dictionary=world.graph.edges[edge]
	return lerpf(float(e.get("chainage_start",0.0)),float(e.get("chainage_end",0.0)),s/maxf(.001,e.length))

static func _named(kind: String) -> Callable:
	return func(_node)->String:return kind

func _signals() -> void:
	for sid: String in world.signals:
		var sig: Dictionary=world.signals[sid]
		var p: Vector3=world.graph.position(sig.edge,sig.s)
		if not _wanted(p):continue
		var built: Dictionary=wv._signal({sid=sid,point=p})
		scan.scan(built.node,Transform3D(Basis(),built.origin),_named("signal"))
		built.node.free()

func _speed_boards() -> void:
	for job: Dictionary in wv.speed_boards.jobs:
		if not _wanted(job.point):continue
		var built: Dictionary=wv.speed_boards.build(job,wv.geo)
		scan.scan(built.node,Transform3D(Basis(),built.origin),_named("speed_board"))
		built.node.free()

var _tuft: PackedVector3Array
var _marker: PackedVector3Array
func _lineside() -> void:
	var View:=preload("res://game/lineside_furniture_view.gd")
	# A tuft by its outline in plan: grass keeps 1.905 m at any height (Scan.points soft).
	_tuft=Scan.outline(View.tuft_mesh())
	_marker=View.marker_mesh().surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	for job: Dictionary in wv.lineside.jobs:
		if job.item=="level_crossing" or not _wanted(job.point,200.0):continue
		if job.item=="cess":
			# From the placements the cess's MultiMeshes are made of (a headless run
			# cannot read MultiMesh instances back).
			var placed: Dictionary=wv.lineside.cess_placements(job,wv.geo)
			for key in placed.pieces:
				scan.looked.cess_grass=int(scan.looked.get("cess_grass",0))+placed.pieces[key].size()
				for t: Transform3D in placed.pieces[key]:scan.points(t*_tuft,"cess_grass")
			scan.looked.cable_marker=int(scan.looked.get("cable_marker",0))+placed.markers.size()
			for t: Transform3D in placed.markers:scan.points(t*_marker,"cable_marker")
			continue
		var built: Dictionary=wv.lineside.build(job,wv.geo)
		var item: String=job.item
		scan.scan(built.node,Transform3D(Basis(),built.origin),func(_node)->String:return item)
		built.node.free()

## The overhead equipment of each 256 m of track, as geographic_railway_chunk.gd
## build_ohe draws it, without the bridges that share its chunk.
func _ohe() -> void:
	var layout=wv.ohe_layout
	for eid: String in world.graph.edges:
		var e: Dictionary=world.graph.edges[eid]
		for start in range(0,ceili(e.length),256):
			var end:=minf(start+256,e.length)
			if not _wanted(world.graph.position(eid,(start+end)*.5),200.0):continue
			var origin: Vector3=world.graph.position(eid,(start+end)*.5)
			origin=Vector3(floorf(origin.x/256)*256,0,floorf(origin.z/256)*256)
			var batch=preload("res://game/geographic_mesh.gd").new()
			for span in layout.wire_spans(eid,start,end,origin):
				for j in range(1,span.contacts.size()):
					batch.beam("wire",span.contacts[j-1],span.contacts[j],.012)
					batch.beam("wire",span.messengers[j-1],span.messengers[j],.012)
				for dropper in span.droppers:batch.beam("wire",dropper[0],dropper[1],.009)
			for support in layout.plans(eid,float(start),end,origin):layout.draw(batch,support)
			_surfaces(batch,origin,"ohe")

## Each surface of a builder's batch, checked as kind "<prefix>:<surface>".
func _surfaces(batch, origin: Vector3, prefix: String, only: Array=[]) -> void:
	for surface: String in batch.surfaces:
		if not only.is_empty() and not only.has(surface):continue
		var arrays: Array=(batch.surfaces[surface] as SurfaceTool).commit_to_arrays()
		var kind:="%s:%s" % [prefix,surface]
		scan.looked[kind]=int(scan.looked.get(kind,0))+1
		scan.points(Transform3D(Basis(),origin)*(arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array),kind,prefix=="station")

func _stations() -> void:
	for index in world.stations.size():
		var station: Dictionary=world.stations[index]
		if not _wanted(station.origin):continue
		var code: String=station.code
		if AuthoredStation.available(code):AuthoredStation.prepare(code)
		if code=="ERS":AuthoredStation.prepare("ERS_EAST")
		if world.depots.values().any(func(d):return d.station==code):AuthoredStation.prepare("ERS_WORKSHOP")
		var built: Dictionary=RailwayChunk.new(world,wv.geo,wv.materials,wv.assets).build_station(index)
		scan.scan(built.node,Transform3D(Basis(),built.origin),func(node)->String:
			var name:=str(node.name)
			if name.begins_with("Railway_"):return "station:"+name.trim_prefix("Railway_")
			var scenery: String=str(node.get_meta("scenery_kind",""))
			if scenery.begins_with("passenger_") or scenery.begins_with("villager_"):return "person:"+scenery
			if not scenery.is_empty():return "station:prop/"+scenery
			var parent: Node=node.get_parent()
			while parent!=null and parent.get_parent()!=null and parent.get_parent()!=built.node:parent=parent.get_parent()
			return "station:model/"+(str(parent.name) if parent!=null and parent!=built.node else name).rstrip("0123456789@_"),true)
		built.node.free()

## The trackside details of each tile the railway crosses, on a chunk of their own (the
## tile's roads and buildings registered, as the scenery chunk has them; all land).
func _trackside() -> void:
	var keys:={}
	for i in wv.geo.segments.size():
		var seg: Dictionary=wv.geo.segments[i]
		keys[Vector2i(floori(seg.a.x/512),floori(seg.a.z/512))]=true
	for key: Vector2i in keys:
		var centre:=Vector3(key.x*512+256,0,key.y*512+256)
		if not _wanted(centre,400.0):continue
		var c:=SceneryChunk.new(wv.geo,wv.materials,wv.assets)
		c.origin=Vector3(key.x*512,0,key.y*512)
		c.mask.resize(4096);c.mask.fill(1)
		c.root=Node3D.new()
		c.batch=preload("res://game/geographic_mesh.gd").new()
		var tile: Dictionary=wv.geo.tile(key)
		c.tile_features=tile.get("features",[])
		c._register_occupied(c.tile_features)
		Details.add(c)
		_surfaces(c.batch,c.origin,"trackside",[Details.KIND,Ghat.ROCK,Ghat.SIGN])
		c.root.free()

func _work_sites() -> void:
	if wv.work_sites==null:return
	scan.scan(wv.work_sites,Transform3D(Basis(),wv.coordinate_origin),func(node)->String:
		var p: Vector3=(node as Node3D).global_position if (node as Node3D).is_inside_tree() else Vector3.ZERO
		return "work_site" if _wanted(p+wv.coordinate_origin,300.0) else "")

func _lamp_posts() -> void:
	var holder:=Node3D.new()
	var lighting=preload("res://game/station_lighting.gd").new(world,holder)
	var arrays: Array=(lighting.posts.multimesh.mesh as Mesh).surface_get_arrays(0)
	var shape: PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
	for group: Dictionary in lighting.groups:
		for site: Dictionary in group.sites:
			if site.get("kind","")!="post" or not _wanted(site.position):continue
			scan.looked.lamp_post=int(scan.looked.get("lamp_post",0))+1
			scan.points(Transform3D(site.basis,site.position)*shape,"lamp_post",true)
	holder.free()
