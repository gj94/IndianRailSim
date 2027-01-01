extends RefCounted
## Station platforms, electrification and mapped bridge spans. Local geometry.
const Words := preload("res://game/label_words.gd")
const MeshBuilder := preload("res://game/geographic_mesh.gd")
const Library := preload("res://game/scenery_library.gd")
const Context := preload("res://game/world_view.gd")
var graph: TrackGraph
var world: RailWorld
var materials: Dictionary
var assets
var geo
var origin := Vector3.ZERO
var root: Node3D
var batch

func _init(w: RailWorld, data, shared_materials: Dictionary, shared_assets) -> void:
	world=w; graph=w.graph; geo=data; materials=shared_materials; assets=shared_assets

func _add_authored_annexes(station: Dictionary, p: Vector3, f: Vector3, right: Vector3, extent: float) -> void:
	if station.code=="ERS" and not preload("res://game/kerala_station_building.gd").replaces("ERS_EAST"):_mount_authored("ERS_EAST",p+right*(extent+24),f,right)
	for road: String in world.depots:
		if world.depots[road].station!=station.code or not road.ends_with("ROAD4"):continue
		var s: float=graph.edges[road].length*.65
		var forward:=graph.tangent(road,s,1)
		var outward:=forward.cross(Vector3.UP)*(1.0 if graph.edges[road].lateral>0 else -1.0)
		var at:=_workshop_offset(road,s,outward)
		if is_nan(at):continue
		_mount_authored("ERS_WORKSHOP",graph.position_relative(road,s,origin)+outward*at,forward*(1.0 if graph.edges[road].lateral>0 else -1.0),outward)

## How far out from ROAD4 the depot's workshop stands: beyond the depot's outermost road
## (ROAD1, 27 m out) with WORKSHOP_CLEAR to spare, and clear of every track near it and of
## the stabled yards' rakes, sheds and aprons (game/yard_scenery.gd YARDS); NAN for none.
## It stood 24 m out, over roads 1 and 2, its roof 0.5 m from their centres at 4 m
## (docs/lineside-clearance.md).
const WORKSHOP_CLEAR := 6.0
const WORKSHOP_YARD_CLEAR := 28.0
func _workshop_offset(road: String, s: float, outward: Vector3) -> float:
	var bounds: Array=preload("res://game/authored_station.gd").prepare("ERS_WORKSHOP").bounds
	var half_depth: float=(float(bounds[1][1])-float(bounds[0][1]))*.5+1.0
	var half_length: float=(float(bounds[1][0])-float(bounds[0][0]))*.5+1.0
	var prefix:=road.trim_suffix("ROAD4")
	var p: Vector3=graph.position(road,s)
	var forward:=graph.tangent(road,s,1)
	var depot:=[]
	var outermost:=0.0
	for id: String in graph.edges:
		if not id.begins_with(prefix):continue
		depot.append(id)
		for q: Vector3 in graph.edges[id].points:
			var d:=q-p
			if absf(d.dot(forward))<half_length+10.0:outermost=maxf(outermost,d.dot(outward))
	var room=preload("res://game/track_room.gd").new(graph,depot,2,p,400.0)
	var yards:=[]
	var Yards:=preload("res://game/yard_scenery.gd")
	if Yards.YARDS.has(world.depots[road].station):
		for id: String in Yards.YARDS[world.depots[road].station].roads:
			if graph.edges.has(id):yards.append(id)
	var yard_room=preload("res://game/track_room.gd").new(graph,yards,0,p,600.0) if not yards.is_empty() else null
	var at:=outermost+half_depth+WORKSHOP_CLEAR
	while at<outermost+half_depth+WORKSHOP_CLEAR+40.0:
		var centre:=p+outward*at
		var corners:=[]
		for u in [-1.0,0.0,1.0]:
			for v in [-1.0,0.0,1.0]:corners.append(centre+forward*u*half_length+outward*v*half_depth)
		if room.clear(corners,WORKSHOP_CLEAR) and (yard_room==null or yard_room.clear(corners,WORKSHOP_YARD_CLEAR)):return at
		at+=4.0
	return NAN

func _mount_authored(code: String, position: Vector3, forward: Vector3, right: Vector3) -> void:
	var assembly:=preload("res://game/authored_station.gd").add_building(root,code,position,forward,right,true)
	preload("res://game/geographic_station_foundation.gd").draw(batch,geo,assembly.position,assembly.basis,assembly.footprint,origin)
	batch.box("concrete",assembly.position-Vector3.UP*.065,Vector3(assembly.footprint.x,.10,assembly.footprint.y),Color.WHITE,assembly.basis)

## The station's yellow nameboards: [{position (absolute, at the platform), basis}].
## Near each end of the platform as the railway lays it (its span, not the middle of the
## road), in the middle of the face; an island's two faces share one double-sided board;
## a board whose 5.6 m keeps less than 2.4 m from any track (the gauge's 2.36 m at its
## height) is left out. They stood on a neighbouring track at 11 stations: at the road's
## middle, at the face's back, and averaged across a road with a platform each side
## (docs/lineside-clearance.md).
static func nameboards(w: RailWorld, station: Dictionary) -> Array:
	var g: TrackGraph=w.graph
	var boards:=[]
	for face in preload("res://game/station_platform_bands.gd").faces(station):
		if not preload("res://game/station_platform_bands.gd").usable(face):continue
		var road: String=face.edge
		var side: float=face.platform_side
		var span:=preload("res://sim/berth_clearance.gd").platform_span(w,road)
		var board_offset:=maxf(0,(span.y-span.x)*.5-28)
		var centre_s: float=(span.x+span.y)*.5
		for s in [centre_s-board_offset,centre_s+board_offset]:
			var right:=g.tangent(road,s,1).cross(Vector3.UP)
			var position: Vector3=g.position(road,s)+right*side*(2.02+float(face.platform_width)*.5)
			boards.append({position=position,basis=Basis.looking_at(right*side),edge=road,partner=str(face.get("partner","")) if face.get("island",false) else ""})
	# Only the two faces of one island share a board: a road with a platform each side
	# has a board on each.
	var merged:=[]
	for board: Dictionary in boards:
		var twin:=-1
		for i in merged.size():
			var pair: bool=merged[i].partner==board.edge or board.partner==merged[i].edge
			if preload("res://game/station_platform_bands.gd").chennai():pair=merged[i].partner==board.edge and board.partner==merged[i].edge # (a road with an island on each side has two boards, and only one is shared)
			if pair and Vector2(merged[i].position.x-board.position.x,merged[i].position.z-board.position.z).length()<14.0:twin=i;break
		if twin<0:merged.append(board)
		else:merged[twin].position=(merged[twin].position+board.position)*.5
	if merged.is_empty():return []
	var room=preload("res://game/track_room.gd").new(g,station.platform_tracks,3,station.origin,1600.0)
	var out:=[]
	for board: Dictionary in merged:
		var ends:=[]
		for x in [-2.85,-1.4,0.0,1.4,2.85]:ends.append(board.position+board.basis.x*x)
		if room.clear(ends,2.4):out.append({position=board.position,basis=board.basis})
	return out

func build_station(index: int) -> Dictionary:
	var station: Dictionary=world.stations[index]
	origin=Vector3(floorf(station.origin.x/256)*256,0,floorf(station.origin.z/256)*256)
	root=Node3D.new(); root.name="Station_"+station.code
	batch=MeshBuilder.new()
	var furnished:={}
	preload("res://game/station_board_screens.gd").draw(batch,root,graph,station,origin,materials)
	# Drawn faces: islands meet on their midline, no slab over a neighbouring track.
	for face in preload("res://game/station_platform_bands.gd").faces(station):
		preload("res://game/station_furniture.gd").draw(batch,root,graph,station,face,origin,furnished)
		var road: String=face.edge
		var detail: Dictionary=face
		var side: float=detail.platform_side
		var platform_far: float=2.02+detail.platform_width
		var e: Dictionary=graph.edges[road]
		var span:=preload("res://sim/berth_clearance.gd").platform_span(world,road)
		var half_platform: float=(span.y-span.x)*.5
		var start: float=span.x
		var end: float=span.y
		var sheds:=preload("res://game/station_platform_civil.gd").shed_runs(graph,station,face)
		# (To the very end: a last piece of less than a metre was left out, a crack before the ramp.)
		for s in range(ceili(start),ceili(end),8):
			var a:=graph.position_relative(road,s,origin)
			var b:=graph.position_relative(road,minf(s+8,end),origin)
			# Each end of a piece takes the track's own normal there, so curved
			# platforms bend smoothly instead of leaving faceted, overlapping slabs.
			var right:=graph.tangent(road,s,1).cross(Vector3.UP)
			var right_b:=graph.tangent(road,minf(s+8,end),1).cross(Vector3.UP)
			if preload("res://game/station_platform_civil.gd").no_floor(graph,face,s) and preload("res://game/station_platform_civil.gd").no_floor(graph,face,minf(s+8,end)):continue
			# An island's half narrows where its roads close in (station_platform_civil.gd width_at).
			var piece: Dictionary=face
			var narrow: float=preload("res://game/station_platform_civil.gd").width_at(graph,face,s,minf(s+8,end))
			if not is_equal_approx(narrow,face.platform_width):
				piece=face.duplicate();piece.platform_width=narrow
				piece.mid_a=preload("res://game/station_platform_civil.gd").width_at(graph,face,s,s);piece.mid_b=preload("res://game/station_platform_civil.gd").width_at(graph,face,minf(s+8,end),minf(s+8,end))
			preload("res://game/station_platform_civil.gd").edge(batch,geo,a,b,right,side,piece.platform_width,origin,false,false,right_b)
			# Coping with the yellow strip over a set-back face wall, and the floor.
			preload("res://game/station_platform_civil.gd").deck(batch,station,piece,a,b,right,right_b,s,minf(s+8,end),sheds)
		for ramp_end in [0,1]:
			preload("res://game/station_platform_civil.gd").ramp(batch,geo,graph,road,float(ceili(start)) if ramp_end==0 else end,-1.0 if ramp_end==0 else 1.0,side,detail.platform_width,origin,station,preload("res://game/station_walk_crossing.gd").at_end(world,station,road,-1.0 if ramp_end==0 else 1.0))
		preload("res://game/station_platform_civil.gd").shelters(batch,graph,station,face,origin)
		preload("res://game/platform_back.gd").draw(batch,geo,world,station,face,origin)   # the floor behind the old back edge (docs/platform-width.md)
		if preload("res://game/station_dressing.gd").on():
			preload("res://game/station_dressing.gd").platform_end(batch,root,world,station,face,origin)
			preload("res://game/station_dressing.gd").stop_markers(batch,root,world,face,origin)
	# The yellow nameboards (nameboards(): on the platform span, clear of every track).
	for board: Dictionary in nameboards(world,station):
		var position: Vector3=board.position-origin;var basis: Basis=board.basis
		batch.box("sign",position+Vector3.UP*3.45,Vector3(5.6,1.5,.10),Color(.91,.72,.20),basis)
		for x in [-2.4,2.4]: batch.box("concrete",position+basis.x*x+Vector3.UP*2.45,Vector3(.13,2.4,.13))
		preload("res://game/station_nameboard.gd").add(root,station,position+Vector3.UP*3.45,basis)
	preload("res://game/station_platform_civil.gd").perimeter(batch,geo,world,station,origin)
	# Frontage runs along the railway, with the distinctive entrance facing out.
	var road: String=station.platform_tracks[0]
	var midpoint: float=graph.edges[road].length*.5
	var p:=graph.position_relative(road,midpoint,origin)
	var f:=graph.tangent(road,midpoint,1)
	var right:=f.cross(Vector3.UP)
	var left_extent:=0.0
	var right_extent:=0.0
	for detail in station.operating_roads:
		left_extent=minf(left_extent,detail.offset)
		right_extent=maxf(right_extent,detail.offset)
	var position:=p+right*(left_extent-26)
	var basis:=Basis(f,Vector3.UP,right)
	var kind: String={"ERS":"kerala_ers_entry","TVC":"kerala_tvc_heritage","NCJ":"kerala_ncj_entry"}.get(station.code,"kerala_coastal_station")
	if preload("res://game/coastal_station_placement.gd").available(station.code):
		var site:=preload("res://game/coastal_station_placement.gd").site(world,station,origin)
		position=site.position;f=site.forward;right=site.right;basis=Basis(f,Vector3.UP,right)
	if preload("res://game/kerala_station_building.gd").replaces(station.code):
		preload("res://game/kerala_station_building.gd").build(batch,geo,world,station,origin,root)
		if preload("res://game/station_dressing.gd").on():preload("res://game/station_dressing.gd").building_wall(batch,root,world,station,origin)
	elif preload("res://game/authored_station.gd").available(station.code):
		var assembly:=preload("res://game/authored_station.gd").add_building(root,station.code,position,f,right)
		preload("res://game/geographic_station_foundation.gd").draw(batch,geo,assembly.position,assembly.basis,assembly.footprint,origin)
		batch.box("concrete",assembly.position-Vector3.UP*.065,Vector3(assembly.footprint.x,.10,assembly.footprint.y),Color.WHITE,assembly.basis)
		preload("res://game/coastal_station_foundation.gd").draw(batch,geo,assembly,origin)
		if preload("res://game/coastal_station_placement.gd").available(station.code):position=assembly.position-right*assembly.footprint.y*.5
	elif station.major or station.code in ["SRTL","VAK","NYY","KZT","ERL"]:
		var footprint: Vector2={"ERS":Vector2(96,22),"TVC":Vector2(114,24),"NCJ":Vector2(84,24)}.get(station.code,Vector2(66,17))
		preload("res://game/geographic_station_foundation.gd").draw(batch,geo,position,basis,footprint,origin)
		for part in assets.asset(kind):
			var model:=MeshInstance3D.new()
			model.mesh=part.mesh
			model.transform=Transform3D(basis,position)*part.transform
			root.add_child(model)
		var name_height: float={"TVC":15.85,"ERS":7.6,"NCJ":9.42}.get(station.code,5.5)
		var front: float={"TVC":4.6,"ERS":8.2,"NCJ":8.1}.get(station.code,7.15)
		_label(station.get("board_name",station.name).to_upper(),position+Vector3.UP*name_height-right*front,basis*Basis(Vector3.UP,PI),.012 if station.code=="TVC" else .014,Color(.43,.085,.06),500)
	else:
		preload("res://game/geographic_station_foundation.gd").draw(batch,geo,position,basis,Vector2(18,8),origin)
		batch.box("architecture",position+Vector3.UP*2,Vector3(18,4,8),Color(.69,.68,.54,1.0/15.0),basis)
		for x in range(-7,8,3):
			batch.box("architecture",position+f*x-right*4.03+Vector3.UP*1.8,Vector3(1.3,1.8,.06),Color(.1,.16,.17,4.0/15.0),basis)
	preload("res://game/station_apron.gd").draw(batch,world,station,origin)   # the floor up to the building's wall
	var ringed:=[]
	preload("res://game/station_life_kit.gd").draw(root,world,station,origin,geo,ringed)   # seats, stalls, parcels, plants, boards (docs/station-life.md)
	# On foot from the platforms to the front of the building, and over the tracks where there is
	# no footbridge (docs/walking.md).
	preload("res://game/station_walk_front.gd").draw(batch,root,geo,world,station,origin)
	preload("res://game/station_walk_crossing.gd").draw(batch,root,geo,world,station,origin)
	if station.get("through_halt",false):
		preload("res://game/station_precinct_view.gd").halt_boundary(batch,geo,station,origin)
		_footbridge(root,world,station,origin)
		preload("res://game/station_dressing.gd").finish_unshadowed(batch,root,materials)
		batch.finish(root,materials,"Railway")
		return {node=root,origin=origin}
	_add_authored_annexes(station,p,f,right,right_extent)
	_footbridge(root,world,station,origin)

	var context:=Context.new(); context.root=root
	var props:=Library.new(context); props.meshes=assets.meshes; props.finishes=assets.finishes;props.impostors=assets.impostors
	# Waiting crowd, luggage and bench sitters from the shared plan (the walker's
	# platform navigation blocks exactly these positions).
	var crowd: Dictionary=preload("res://game/platform_crowd_plan.gd").plan(graph,station)
	var waiting=null if OS.get_environment("TRAIN_GAME_OLD_CROWD")=="1" else preload("res://game/platform_crowd_view.gd").new()
	if waiting!=null:
		root.add_child(waiting)
		waiting.moves_at(world,station,origin)   # (platform_crowd_moves.gd: they step back from trains, go in from the rain)
	# Luggage (agent bags): real pieces in the planned boxes (platform_luggage.gd); who and what
	# stands under open sky gets wet in rain (the umbrellas' own roof test).
	var Luggage:=preload("res://game/platform_luggage.gd")
	var plain_bags:=Luggage.plain()
	var luggage:=[]
	var runs_cache:={}
	for eid in crowd:
		var detail: Dictionary=preload("res://game/station_platform_bands.gd").face(station,eid)
		var side: float=detail.platform_side
		for item in crowd[eid]:
			var lateral: float=2.02+detail.platform_width*.5+item.across
			var open_sky: bool=not preload("res://game/weather_umbrellas.gd").covered(graph,station,eid,item.s,lateral,runs_cache)
			var forward:=graph.tangent(eid,item.s,1)
			var across_dir:=forward.cross(Vector3.UP)
			var out:=across_dir*side
			var at: Vector3=graph.position_relative(eid,item.s,origin)+out*(2.02+detail.platform_width*.5+item.across)+Vector3.UP*1.27
			var d: Vector3=(-out if item.get("facing_track",false) else -across_dir) if item.get("seated",false) else forward*cos(item.angle)+out*sin(item.angle)
			# The MPFB figures, sorted by distance into levels of detail (platform_crowd_view.gd).
			if waiting!=null:waiting.add(Transform3D(Basis.looking_at(Vector3(d.x,0,d.z).normalized()),at),hash(station.code+eid)+waiting.people.size()*7919,item.get("seated",false),open_sky,{road=eid,home=Vector2(item.s,lateral),out=out,along=forward,minds=not item.bags.is_empty()})
			else:props.place(item.kind,at+(Vector3.UP*.0 if not item.get("seated",false) else Vector3.UP*-.02),atan2(d.x,d.z)+PI)
			for bag in item.bags:
				var bf:=graph.tangent(eid,bag.s,1)
				var bp: Vector3=graph.position_relative(eid,bag.s,origin)+bf.cross(Vector3.UP)*side*(2.02+detail.platform_width*.5+bag.across)+Vector3.UP*(1.27+bag.size.y*.5)
				if plain_bags:
					preload("res://game/station_furniture.gd").luggage(batch,bp,bag.size,bag.colour,Basis.looking_at(bf))
					continue
				# The bag's frame: x along the road (the plan's s, as the navigation reads it), z across.
				var along:=Vector3(bf.x,0,bf.z).normalized()
				var bag_open: bool=not preload("res://game/weather_umbrellas.gd").covered(graph,station,eid,bag.s,2.02+detail.platform_width*.5+bag.across,runs_cache)
				luggage.append([Transform3D(Basis(along,Vector3.UP,along.cross(Vector3.UP)),bp-Vector3.UP*bag.size.y*.5),bag,bag_open])
	preload("res://game/platform_settled.gd").seat(root,world,station,origin,luggage if not plain_bags else [])   # those on the benches, on the floor, at the stall
	Luggage.build(root,luggage)
	# The platforms' working life (agent platformlife): station master, sellers, porters (platform_life.gd).
	preload("res://game/platform_life.gd").attach(root,world,station,origin)
	for eid in station.platform_tracks:
		var edge: Dictionary=graph.edges[eid]
		var detail: Dictionary=station.platform_details[eid]
		if detail.platform_width<=0:continue
		var side: float=detail.platform_side
		var at:=graph.position_relative(eid,preload("res://game/station_furniture.gd").middle_of(edge)-110,origin)
		var forward:=graph.tangent(eid,preload("res://game/station_furniture.gd").middle_of(edge)-110,1)
		if detail.platform_width>=4.4:
			props.place("tea_kiosk",at+forward.cross(Vector3.UP)*side*(2.02+detail.platform_width*.6)+Vector3.UP*1.27,atan2(forward.x,forward.z))
	preload("res://game/station_precinct_view.gd").draw(batch,geo,world,station,origin,props)
	for at: Vector3 in ringed: # platform trees in their seats, one kind a station
		var tree:="tree_Neem_A" if preload("res://game/station_life_kit.gd")._tamil(station)==1 else "tree_Mango_A"
		if props.meshes.has(tree):props.place(tree,at,fposmod(at.x*3.1+at.z,TAU),Vector3.ONE*(5.1/float(preload("res://game/tree_models.gd").MODELS[tree].width))*lerpf(.86,1.0,fposmod(at.x*.37+at.z*.71,1.0)))
	props.flush()
	preload("res://game/station_dressing.gd").finish_unshadowed(batch,root,materials)
	batch.finish(root,materials,"Railway")
	return {node=root,origin=origin}



## The station footbridge in meshes of its own, which the bounced light leaves out
## (gi_participation.gd): in the platforms' meshes its deck, stairs and roof shut themselves in.
func _footbridge(root: Node3D,world: RailWorld,station: Dictionary,origin: Vector3) -> void:
	var over:=MeshBuilder.new()
	preload("res://game/station_platform_civil.gd").bridge(over,world,station,origin,root)
	preload("res://game/station_furniture.gd").footbridge_roof(over,world,station,origin)
	preload("res://game/station_dressing.gd").finish_unshadowed(over,root,materials)
	over.finish(root,materials,"Railway_footbridge")

## One font for every station's building name. A font made per label was a font file
## read and an atlas of its own for each station (and one more picture handed to the
## renderer each time: see font_warmup.gd).
static var _label_font: SystemFont
static var _label_font_lock:=Mutex.new()
static func label_font() -> SystemFont:
	_label_font_lock.lock()
	if _label_font==null:
		_label_font=SystemFont.new();_label_font.font_names=PackedStringArray(["Nirmala UI","Arial"])
	var font:=_label_font
	_label_font_lock.unlock()
	return font

func _label(text: String,position: Vector3,basis: Basis,pixel: float,color: Color,distance: float) -> void:
	var label:=Label3D.new()
	Words.put(label,&"font",label_font())
	Words.put(label,&"text",text); Words.put(label,&"font_size",64); Words.put(label,&"pixel_size",pixel)
	Words.put(label,&"modulate",color); Words.put(label,&"outline_size",0)
	label.position=position; label.basis=basis
	label.visibility_range_end=distance
	root.add_child(label)

## Indian Railways mast numbers: a white plate "km/n" on each OHE mast, facing
## the track (the numbering: geographic_ohe_layout.gd mast_number()).
func _mast_numbers(plan: Dictionary,ohe_layout) -> void:
	for base: Vector3 in plan.posts:
		var toward: Vector3=plan.points[0]-base;toward.y=0
		if plan.points.size()>1 and (plan.points[-1]-base).length()<toward.length():toward=plan.points[-1]-base;toward.y=0
		var facing: Vector3=toward.normalized() if toward.length()>.1 else plan.right
		# Turned towards oncoming trains so the driver can read it on approach.
		facing=(facing-plan.forward*.85).normalized()
		var at: Vector3=base+Vector3.UP*2.7+facing*.16
		var b:=Basis.looking_at(-facing,Vector3.UP)
		batch.box("furniture",at,Vector3(.42,.22,.02),Color(.93,.92,.86),b)
		var label:=Label3D.new()
		Words.put(label,&"text",ohe_layout.mast_number(plan,base));Words.put(label,&"font_size",48);Words.put(label,&"pixel_size",.0036)
		Words.put(label,&"modulate",Color("121514"));Words.put(label,&"outline_size",0);Words.put(label,&"double_sided",false);Words.put(label,&"shaded",true)
		label.position=at+facing*.012;label.basis=b
		label.visibility_range_end=140
		root.add_child(label)

func build_ohe(eid: String,start: float,end: float,ohe_layout) -> Dictionary:
	origin=graph.position(eid,(start+end)*.5)
	origin=Vector3(floorf(origin.x/256)*256,0,floorf(origin.z/256)*256)
	root=Node3D.new(); root.name="Electrification_"+eid
	batch=MeshBuilder.new()
	for span in ohe_layout.wire_spans(eid,start,end,origin):
		for j in range(1,span.contacts.size()):
			batch.beam("wire",span.contacts[j-1],span.contacts[j],.012)
			batch.beam("wire",span.messengers[j-1],span.messengers[j],.012)
			# No sun shadow: 6 m up, the sun's disc blurs a 12 mm wire's umbra
			# away (penumbra ~5.6 cm), and any caster thin enough to match
			# aliased into stair-stepped lines across platforms (Nov 2026).
		for dropper in span.droppers:batch.beam("wire",dropper[0],dropper[1],.009)
		preload("res://game/sky_water_life.gd").wire(self,span) # agent skywater: drongos on the catenary (docs/sky-water-life.md)

	for support in ohe_layout.plans(eid,start,end,origin):
		var over: Dictionary=geo.bridge_at(support.chainage)
		support.on_bridge=not over.is_empty()
		if support.on_bridge and over.get("water_height")==null:
			support.feet={}
			for post: Vector3 in support.posts:support.feet[post]=geo.ground_at(post.x+origin.x,post.z+origin.z)-origin.y
		ohe_layout.draw(batch,support)
		_mast_numbers(support,ohe_layout)
		preload("res://game/sky_water_life.gd").mast(self,support) # agent skywater: crows on mast tops (docs/sky-water-life.md)
	preload("res://game/geographic_bridges.gd").draw(batch,graph,geo,ohe_layout,eid,start,end,origin)

	batch.finish(root,materials,"OHE")
	preload("res://game/crossing_dressing_bridges.gd").attach_labels(batch,root) # bridge boards' words
	return {node=root,origin=origin}
