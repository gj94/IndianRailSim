extends RefCounted
## Indian Railways lineside furniture, streamed like the speed indicators:
## - kilometre posts: white concrete posts with black route-kilometre numbers,
##   one per whole kilometre beside the outermost running line;
## - signal location boxes: grey relay cabinets on concrete plinths, just in
##   rear of each signal on whichever side has room;
## - gradient posts where the grade of the line changes (arms up, down or level,
##   with the "1 in N" figures read from the cab close by);
## - the cess beside the open line: tall grass tufts in patches along the
##   ballast toe and short concrete cable route markers every 50 m on one side.
## No neutral-section boards: the overhead layout (geographic_ohe_layout.gd) has no
## neutral sections to stand them at. No trap points: no goods sidings join a
## running line on this map (the depots' roads are hidden supply roads).
## Positions use the same rail clearance search as the speed boards, so nothing
## stands in the kinematic envelope, on a platform or on a bridge deck.
const Words := preload("res://game/label_words.gd")
const Clearance := preload("res://game/scenery_clearance.gd")
const Batch := preload("res://game/geographic_mesh.gd")
const StationSites := preload("res://game/coastal_station_sites.gd")
const Boards := preload("res://game/track_speed_board_view.gd")
const LineKm := preload("res://game/line_kilometres.gd")
const CESS_STRIP := 256.0     # metres of running line per cess job
const CESS_PIECE := 64.0      # ... drawn as pieces this long, each with its own fade
const GRASS_RANGE := 150.0
const MARKER_RANGE := 260.0
const MARKER_PITCH := 50.0
var jobs := []
var materials := {}
var graph: TrackGraph
var clearance
var _crossings := {}          # 64 m cell -> level crossing points
var _furniture := {}          # 64 m cell -> km posts, boxes and gradient posts

const STATE := ["jobs","_crossings","_furniture"]
## `saved`: what _place() worked out before (state(), game/prepared_scenery.gd).
func _init(world: RailWorld, geo=null, exclusion=null, saved: Dictionary={}) -> void:
	graph=world.graph
	clearance=Clearance.of(world.graph)
	if saved.is_empty():_place(world,geo,exclusion)
	else:
		for name: String in STATE:set(name,saved[name])
		preload("res://game/level_crossing_view.gd").prepare() # (jobs() does it otherwise)
	_make_materials()

func state() -> Dictionary:
	return {jobs=jobs,_crossings=_crossings,_furniture=_furniture}

func _place(world: RailWorld, geo, exclusion) -> void:
	var best := {} # km -> {edge, s, lateral}
	var axes:=LineKm.axes(world.scenery.get("lines",[]))
	for id: String in world.graph.edges:
		if "_DEPOT_" in id:continue
		var edge: Dictionary=world.graph.edges[id]
		var a: float=edge.get("chainage_start",0.0);var b: float=edge.get("chainage_end",0.0)
		if is_equal_approx(a,b):continue
		# Posts count each line's own kilometres from its own datum (game/line_kilometres.gd):
		# the coast and Kottayam lines from Ernakulam, the Palakkad line from Shoranur, a
		# branch from its junction; each line (and ghat leg) is its own group of posts.
		var datum:=LineKm.datum(axes,minf(a,b));var group:=LineKm.group(axes,minf(a,b))
		for number in range(ceili((minf(a,b)-datum)/1000.0),floori((maxf(a,b)-datum)/1000.0)+1):
			var at: float=datum+number*1000.0
			var s: float=edge.length*(at-a)/(b-a)
			if s<0 or s>edge.length:continue
			var lateral: float=absf(edge.get("lateral",0.0))
			var km: int=group+number
			if not best.has(km) or lateral>best[km].lateral:best[km]={edge=id,s=s,lateral=lateral,chainage=at,number=number}
	for km: int in best:
		preload("res://game/start_screen.gd").beat()
		var pick: Dictionary=best[km]
		if geo!=null and not geo.bridge_at(pick.chainage).is_empty():continue
		var point: Vector3=world.graph.position(pick.edge,pick.s)
		if geo!=null and StationSites.contains(geo.station_sites,point.x,point.z,25):continue
		var forward: Vector3=world.graph.tangent(pick.edge,pick.s,1)
		var spot:=_clear_spot(clearance,exclusion,point,forward,3.4)
		if spot.is_empty():continue
		# North of Ernakulam the axis runs below zero; the posts count outwards.
		jobs.append({id="km-post:%d" % km,kind="lineside",item="km_post",km=absi(pick.number),point=spot.point,forward=forward,rail_y=point.y})
	for sid in world.signals:
		var sig: Dictionary=world.signals[sid]
		if "_DEPOT_" in str(sig.edge):continue
		preload("res://game/start_screen.gd").beat()
		var forward: Vector3=world.graph.tangent(sig.edge,sig.s,sig.get("dir",1))
		var at: Vector3=world.graph.position(sig.edge,sig.s)-forward*3.0
		var spot:=_clear_spot(clearance,exclusion,at,forward,4.2)
		if spot.is_empty():continue
		jobs.append({id="location-box:"+str(sid),kind="lineside",item="location_box",point=spot.point,forward=forward,side=spot.side,rail_y=at.y})
	_gradient_posts(world,geo,exclusion)
	for job in jobs:_furniture_cell(job.point).append(job.point)
	if world.scenery.get("geographic",false):jobs.append_array(preload("res://game/level_crossing_view.gd").jobs(world))
	for job in jobs:
		if job.item=="level_crossing":
			var cell:=Vector2i(floori(job.point.x/64),floori(job.point.z/64))
			if not _crossings.has(cell):_crossings[cell]=[]
			_crossings[cell].append(job.point)
	_cess_jobs(world)

func _make_materials() -> void:
	var grass:=StandardMaterial3D.new()
	grass.vertex_color_use_as_albedo=true;grass.vertex_color_is_srgb=true
	grass.roughness=.92;grass.cull_mode=BaseMaterial3D.CULL_DISABLED
	grass.backlight_enabled=true;grass.backlight=Color(.10,.13,.05)
	materials.cess_grass=grass
	for pair in [["lc_white",Color("ecebe6")],["lc_red",Color("b8201c")],["lc_lamp",Color("3a1210")],["lc_shade",Color("2a2d2e")],["lc_deck",Color("3b3c3d")],["lc_yellow",Color("e8c21c")],["white",Color("e4e1d6")],["black",Color("16191a")],["cabinet",Color("8b9092")],["concrete",Color("a7a39a")],["shade",Color("3c4143")]]:
		var mat := StandardMaterial3D.new()
		mat.albedo_color=pair[1];mat.roughness=.8 if pair[0] in ["white","concrete"] else .55
		mat.vertex_color_use_as_albedo=true
		if pair[0]=="cabinet":mat.metallic=.45
		materials[pair[0]]=mat
	_crossing_materials()
	preload("res://game/weather_soak.gd").add_all(materials,.3,{cess_grass=null,lc_lamp=null,concrete=.65,lc_panel=.65,lc_deck=.65,lc_lodge=.6,lc_roof=.75,lc_groove=.5,lc_wood=.6,lc_steel=.5})

func _furniture_cell(p: Vector3) -> Array:
	var cell:=Vector2i(floori(p.x/64),floori(p.z/64))
	if not _furniture.has(cell):_furniture[cell]=[]
	return _furniture[cell]

static func _near(index: Dictionary, p: Vector3, metres: float) -> bool:
	var cell:=Vector2i(floori(p.x/64),floori(p.z/64))
	for x in range(cell.x-1,cell.x+2):
		for z in range(cell.y-1,cell.y+2):
			for q: Vector3 in index.get(Vector2i(x,z),[]):
				if Vector2(q.x-p.x,q.z-p.z).length_squared()<metres*metres:return true
	return false

## Gradient posts. The rendered line follows the ground, so its grade changes every
## few hundred metres; a post stands only where the grade over the half kilometre
## either side changes by 3 per mille (1 in 333) or more, at least 1.2 km apart, as
## the designed vertical profile of a real line would have them.
func _gradient_posts(world: RailWorld, geo, exclusion) -> void:
	var codes:={}
	for st in world.stations:codes[str(st.code)]=true
	var lines:={} # group -> {step -> {edge, s, lateral}}
	var axes:=LineKm.axes(world.scenery.get("lines",[]))
	for id: String in graph.edges:
		if not Boards.running_line(id,codes):continue
		var edge: Dictionary=graph.edges[id]
		var a: float=edge.get("chainage_start",0.0);var b: float=edge.get("chainage_end",0.0)
		if is_equal_approx(a,b):continue
		var group:=LineKm.group(axes,minf(a,b))
		if not lines.has(group):lines[group]={}
		var steps: Dictionary=lines[group]
		var lateral: float=absf(edge.get("lateral",0.0))
		for step in range(ceili(minf(a,b)/100.0),floori(maxf(a,b)/100.0)+1):
			var s: float=edge.length*(step*100.0-a)/(b-a)
			if s<0 or s>edge.length:continue
			if not steps.has(step) or lateral>steps[step].lateral:steps[step]={edge=id,s=s,lateral=lateral}
	const SPAN := 5   # steps of 100 m either side
	for group in lines:
		var steps: Dictionary=lines[group]
		var keys: Array=steps.keys();keys.sort()
		var heights:={}
		for k in keys:heights[k]=graph.position(steps[k].edge,steps[k].s).y
		var change:={}
		for k in keys:
			if not heights.has(k-SPAN) or not heights.has(k+SPAN):continue
			var before: float=(heights[k]-heights[k-SPAN])/(SPAN*100.0)
			var after: float=(heights[k+SPAN]-heights[k])/(SPAN*100.0)
			change[k]=[absf(after-before),before,after]
		var last:=-1000000
		for k in keys:
			if not change.has(k) or change[k][0]<.003 or k-last<12:continue
			var peak:=true
			for n in range(k-3,k+4):
				if n!=k and change.has(n) and change[n][0]>change[k][0]:peak=false
			if not peak:continue
			var pick: Dictionary=steps[k]
			if geo!=null and not geo.bridge_at(k*100.0).is_empty():continue
			var point: Vector3=graph.position(pick.edge,pick.s)
			if geo!=null and StationSites.contains(geo.station_sites,point.x,point.z,25):continue
			var e: Dictionary=graph.edges[pick.edge]
			var forward: Vector3=graph.tangent(pick.edge,pick.s,1 if e.chainage_end>e.chainage_start else -1)
			var spot:=_clear_spot(clearance,exclusion,point,forward,3.4)
			if spot.is_empty():continue
			last=k
			jobs.append({id="gradient-post:%d:%d" % [group,k],kind="lineside",item="gradient_post",point=spot.point,forward=forward,
				side=spot.side,rail_y=point.y,before=change[k][1],after=change[k][2]})

## "1 in N" as painted on the post, rounded the way designed grades are; L for level.
static func grade_text(grade: float) -> String:
	if absf(grade)<1.0/1500.0:return "L"
	var n:=1.0/absf(grade)
	var step:=10.0 if n<100.0 else (25.0 if n<400.0 else 100.0)
	return "1 IN %d" % int(maxf(step,roundf(n/step)*step))

## Cess jobs along every open-line road between stations, CESS_STRIP metres each.
func _cess_jobs(world: RailWorld) -> void:
	var codes:={}
	for st in world.stations:codes[str(st.code)]=true
	for id: String in graph.edges:
		if not Boards.running_line(id,codes):continue
		var edge: Dictionary=graph.edges[id]
		if is_equal_approx(edge.get("chainage_start",0.0),edge.get("chainage_end",0.0)):continue
		for k in ceili(edge.length/CESS_STRIP):
			var start: float=k*CESS_STRIP;var end: float=minf(edge.length,start+CESS_STRIP)
			if end-start<8.0:continue
			var mid:=(start+end)*.5
			jobs.append({id="cess:%s:%d" % [id,k],kind="lineside",item="cess",edge=id,start=start,end=end,
				point=graph.position(id,mid),forward=graph.tangent(id,mid,1),rail_y=graph.position(id,mid).y})

## What grows at the ballast's toe: the verge's own plants (game/verge_growth.gd), so the cess and
## the ground beyond it are one growth.
const Verge := preload("res://game/verge_growth.gd")
static func tuft_mesh() -> ArrayMesh:return Verge.mesh()

## One MultiMesh of low weeds and grass, in the tint and mixture of the place.
static func _weeds(list: Array, origin: Vector3, rng: RandomNumberGenerator) -> MultiMeshInstance3D:
	var centre:=Vector3.ZERO
	for t: Transform3D in list:centre+=t.origin
	centre/=list.size()
	var poses:=[];var customs:=PackedColorArray()
	var kinds:={} # what grows changes over 10 m and more: asked once for each 8 m (this runs between two frames)
	var dry: float=Verge.dryness_at(centre.x,centre.z)
	for t: Transform3D in list:
		var p:=t.origin
		var cell:=Vector2i(floori(p.x/8.0),floori(p.z/8.0))
		if not kinds.has(cell):
			var x:=cell.x*8.0+4.0;var z:=cell.y*8.0+4.0
			kinds[cell]=Verge.kind_at(x,z,Verge.fields(x,z),dry)
		var k: float=kinds[cell]
		var pick:=rng.randf()
		var what: Vector2i=(Verge.DRY if pick<.5 else Verge.SHORT) if k>.7 else (Verge.SHORT if pick<.45+k*.4 else (Verge.CREEPER if pick<.8 else Verge.WEED))
		t.origin=p-centre;poses.append(t)
		customs.append(Color(what.x,rng.randf(),k,what.y))
	var mi:=MultiMeshInstance3D.new();mi.multimesh=preload("res://game/instance_buffer.gd").make(tuft_mesh(),poses,customs)
	mi.position=centre-origin;mi.set_meta("scenery_kind","verge_growth")
	mi.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

## Formation height beside a track (track_view.gd bed_profile, soil): the cess path
## to 3.55 m from the track centre, then the slope down to the terrain at 4.45 m.
static func cess_height(offset: float) -> float:
	return -.11 if offset<3.55 else lerpf(-.11,-.70,clampf((offset-3.55)/.9,0,1))

## Visible ground beside the track: the drawn formation or the terrain over it.
static func _ground(lift: float, offset: float) -> float:
	return maxf(cess_height(offset),lift)

func _build_cess(job: Dictionary, geo, origin: Vector3) -> Node3D:
	var node:=Node3D.new();node.name="Cess"
	var placed:=cess_placements(job,geo)
	var rng:=RandomNumberGenerator.new();rng.seed=hash(job.id)+1
	for key in placed.pieces:
		var grass:=_weeds(placed.pieces[key],origin,rng)
		grass.name="CessGrass"
		_fade(grass,GRASS_RANGE,30.0)
		node.add_child(grass)
	if not placed.markers.is_empty():
		var posts:=_instances(placed.markers,marker_mesh(),materials.white,origin,null)
		posts.name="CableMarkers"
		_fade(posts,MARKER_RANGE,40.0)
		node.add_child(posts)
	return node

## Where the tufts (by 64 m piece) and cable markers of a cess job stand, absolute.
func cess_placements(job: Dictionary, geo=null) -> Dictionary:
	var eid: String=job.edge
	var e: Dictionary=graph.edges[eid]
	var rng:=RandomNumberGenerator.new();rng.seed=hash(job.id)
	var pieces:={}
	var markers:=[]
	var marker_side:=-1.0 # the cable route keeps to one side of the formation
	var hashed:=float(hash(eid)%97)
	var terrain:={}
	# The expensive questions (which sides are open cess, bridge, station, crossing,
	# furniture nearby) are asked once per 32 m block.
	var block: float=job.start
	while block<job.end:
		var block_end: float=minf(job.end,block+32.0)
		var p0: Vector3=graph.position(eid,block)
		var p1: Vector3=graph.position(eid,block_end)
		var f0: Vector3=graph.tangent(eid,block,1)
		var f1: Vector3=graph.tangent(eid,block_end,1)
		var chain0: float=lerpf(e.chainage_start,e.chainage_end,block/e.length)
		var skip: bool=(geo!=null and (not geo.bridge_at(chain0).is_empty() or StationSites.contains(geo.station_sites,p0.x,p0.z,30))) or _near(_crossings,p0,18.0)
		var open:=[]
		var lift:={} # side -> terrain over the track reference beside the cess
		if not skip:
			var right0:=f0.cross(Vector3.UP).normalized()
			for side in [-1.0,1.0]:
				# Outer cess only: no other track within ~10 m (beds closer are joined by
				# ballast), checked at both ends and the middle of the block (a loop may diverge
				# or another line cross within it).
				var right1:=f1.cross(Vector3.UP).normalized()
				var mid: Vector3=(p0+p1)*.5+(right0+right1).normalized()*side*5.4
				if not clearance.clear_point(p0+right0*side*5.4,5.0) or not clearance.clear_point(p1+right1*side*5.4,5.0) or not clearance.clear_point(mid,5.0):continue
				open.append(side)
				# One terrain sample per side and 64 m piece (ground_at is not cheap).
				# Low ground falls back to the drawn formation, so tufts never float.
				var key:=Vector2i(floori((block-job.start)/CESS_PIECE),int(side))
				if not terrain.has(key):
					terrain[key]=-.11
					if geo!=null:
						var a: Vector3=p0+right0*side*3.6
						terrain[key]=geo.ground_at(a.x,a.z)-p0.y
				lift[side]=terrain[key]
		var crowded: bool=not open.is_empty() and _near(_furniture,p0,26.0)
		# (A bridge may begin or end within the block: its deck stays bare.)
		var decks: bool=geo!=null and not open.is_empty() and _bridge_between(geo,chain0,lerpf(e.chainage_start,e.chainage_end,block_end/e.length))
		var s: float=block
		while not open.is_empty() and s<block_end:
			if decks and _bridge_between(geo,lerpf(e.chainage_start,e.chainage_end,maxf(0.0,s-1.5)/e.length),lerpf(e.chainage_start,e.chainage_end,minf(e.length,s+1.5)/e.length)):
				s+=2.0;continue
			# Exact per step: interpolated chords and tangents cut into tight curves.
			var p: Vector3=graph.position(eid,s)
			var f: Vector3=graph.tangent(eid,s,1)
			var right:=f.cross(Vector3.UP).normalized()
			var chain: float=lerpf(e.chainage_start,e.chainage_end,s/e.length)
			# Patches: a slow wave along the line decides how rank the grass is here.
			var rank:=.5+.32*sin(chain*.045+hashed)+.22*sin(chain*.17)
			for side: float in open:
				if fposmod(s,MARKER_PITCH)<2.0 and side==marker_side:
					var at: Vector3=p+right*side*4.0;at.y+=_ground(lift[side],4.0)
					if not crowded or not _near(_furniture,at,1.5):markers.append(Transform3D(Basis.looking_at(f,Vector3.UP),at))
				var count:=int(clampf(rank*3.6+rng.randf()*1.4-.4,0,4))
				for n in count:
					var offset:=rng.randf_range(2.75,4.35)
					var at: Vector3=p+f*rng.randf_range(-.9,.9)+right*side*offset
					if crowded and _near(_furniture,at,1.0):continue
					at.y+=_ground(lift[side],offset)
					var scale:=rng.randf_range(.38,.72)*(.75+.35*rank)
					var tuft:=Transform3D(Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3(scale,scale*rng.randf_range(.85,1.2),scale)),at)
					var key:=floori((s-job.start)/CESS_PIECE)
					if not pieces.has(key):pieces[key]=[]
					pieces[key].append(tuft)
			s+=2.0
		block=block_end
	return {pieces=pieces,markers=markers}

static func _bridge_between(geo,a: float,b: float) -> bool:
	for key in range(floori(minf(a,b)/500),floori(maxf(a,b)/500)+1):
		for span in geo.bridge_bins.get(key,[]):
			if span.start<=maxf(a,b) and span.end>=minf(a,b):return true
	return false

## One MultiMesh draw, its origin at the centre of its instances (tight bounds for the fade).
static func _instances(list: Array, mesh: Mesh, material: Material, origin: Vector3, rng) -> MultiMeshInstance3D:
	var centre:=Vector3.ZERO
	for t: Transform3D in list:centre+=t.origin
	centre/=list.size()
	var mm:=MultiMesh.new();mm.transform_format=MultiMesh.TRANSFORM_3D;mm.use_colors=rng!=null
	mm.mesh=mesh;mm.instance_count=list.size()
	for i in list.size():
		var t: Transform3D=list[i];t.origin-=centre
		mm.set_instance_transform(i,t)
		if rng!=null:
			var tone: float=rng.randf_range(.78,1.12)
			mm.set_instance_color(i,Color(tone,tone*rng.randf_range(.95,1.04),tone*.95))
	var mi:=MultiMeshInstance3D.new();mi.multimesh=mm;mi.material_override=material
	mi.position=centre-origin
	mi.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

## S&T cable route marker: a short concrete post with the painted white head and
## black band (shared mesh; vertex colours over the lineside white).
static var _marker: ArrayMesh
static func marker_mesh() -> ArrayMesh:
	if _marker!=null:return _marker
	var batch:=Batch.new()
	batch.box("white",Vector3.UP*.18,Vector3(.16,.48,.16),Color(.46,.44,.40))
	batch.box("white",Vector3.UP*.39,Vector3(.165,.07,.165),Color.WHITE)
	batch.box("white",Vector3.UP*.44,Vector3(.165,.03,.165),Color(.012,.013,.013))
	var st: SurfaceTool=batch.surfaces.white
	st.index()
	_marker=st.commit()
	return _marker

const PH := "res://assets/polyhaven/%s/%s_%s_2k.jpg"
## The level crossings' own surfaces (game/level_crossing_view.gd): RCC panels, the road's
## asphalt, flangeways, check rails, road paint, the road lamps that flash while the gates
## are down, the lodge's lit windows and lamp at night.
func _crossing_materials() -> void:
	var textured:=func(asset: String,tint: Color,metres: float,triplanar: bool=false)->StandardMaterial3D:
		var mat:=StandardMaterial3D.new()
		mat.albedo_texture=load(PH % [asset,asset,"diff"]);mat.albedo_color=tint
		mat.normal_enabled=true;mat.normal_texture=load(PH % [asset,asset,"nor_gl"])
		mat.roughness_texture=load(PH % [asset,asset,"rough"])
		mat.vertex_color_use_as_albedo=true
		if triplanar:mat.uv1_triplanar=true;mat.uv1_scale=Vector3.ONE/metres
		else:mat.uv1_scale=Vector3(1.0/metres,1.0/metres,1)
		return mat
	materials.lc_panel=textured.call("brushed_concrete",Color(.78,.77,.73),1.0)
	materials.lc_lodge=textured.call("plastered_wall",Color(.96,.86,.58),2.0,true)
	materials.lc_roof=textured.call("roof_tiles",Color(.86,.62,.5),1.6)
	# The road's own asphalt (game/geographic_world.gd), in absolute metre UVs.
	var road:=ShaderMaterial.new()
	road.shader=load("res://game/shaders/scenery_road.gdshader")
	road.set_shader_parameter("surface_albedo",load(PH % ["aerial_asphalt_01","aerial_asphalt_01","diff"]))
	road.set_shader_parameter("surface_normal",load(PH % ["aerial_asphalt_01","aerial_asphalt_01","nor_gl"]))
	road.set_shader_parameter("surface_rough",load(PH % ["aerial_asphalt_01","aerial_asphalt_01","rough"]))
	road.set_shader_parameter("metres",5.0)
	materials.lc_asphalt=road
	for pair in [["lc_groove",Color("101112"),.9,0.0],["lc_steel",Color("5d5f5e"),.45,.7],["lc_paint",Color("ffffff"),.75,0.0],
		["lc_wood",Color("5a3a22"),.8,0.0],["lc_disc",Color("c4120e"),.35,0.0]]:
		var mat:=StandardMaterial3D.new()
		mat.albedo_color=pair[1];mat.roughness=pair[2];mat.metallic=pair[3];mat.vertex_color_use_as_albedo=true
		materials[pair[0]]=mat
	# Red retro-reflective discs on the booms: the speed boards' sheeting (game/shaders/
	# speed_board_plate.gdshader), bright in a lamp near the eye (a road vehicle's or the
	# engine's headlight), dark with none. A light of their own (emission) made them glow
	# at night with nothing near (R97's "a board glows at night", 7 Dec 2026).
	var disc:=ShaderMaterial.new();disc.shader=preload("res://game/shaders/speed_board_plate.gdshader")
	disc.set_shader_parameter("plate_color",Color("c4120e"));disc.set_shader_parameter("plate_roughness",.35)
	disc.set_shader_parameter("max_grow",1.0)
	materials.lc_disc=disc
	var lamp:=ShaderMaterial.new()
	lamp.shader=Shader.new()
	lamp.shader.code="""shader_type spatial;
global uniform float train_night_glow;
instance uniform float lamp_on = 0.0;
void fragment() {
	vec3 red = vec3(1.0, .1, .04);
	ALBEDO = mix(vec3(.22, .04, .03), red, lamp_on * .7);
	ROUGHNESS = .25;
	EMISSION = red * lamp_on * (4.0 + 5.0 * train_night_glow);
}"""
	materials.lc_lamp=lamp
	var glow:=ShaderMaterial.new()
	glow.shader=Shader.new()
	glow.shader.code="""shader_type spatial;
global uniform float train_night_glow;
void fragment() {
	float night = clamp(train_night_glow / 1.8, 0.0, 1.0);
	ALBEDO = mix(vec3(.13, .15, .16), vec3(.55, .42, .25), night);
	ROUGHNESS = .3;
	EMISSION = vec3(1.0, .78, .46) * night * 2.4;
}"""
	materials.lc_glow=glow

## Nearest clear verge point on either side, starting `start` m from the rail.
static func _clear_spot(clearance, exclusion, p: Vector3, forward: Vector3, start: float) -> Dictionary:
	var left:=Vector3.UP.cross(forward).normalized()
	var offset:=start
	while offset<9.0:
		for side in [1,-1]:
			var candidate: Vector3=p+left*side*offset
			if clearance.clear_point(candidate,3.05) and (exclusion==null or exclusion.clear(Vector2(candidate.x,candidate.z),.9)):
				return {point=candidate,side=side}
		offset+=.5
	return {}

func build(job: Dictionary, geo=null) -> Dictionary:
	var origin := Vector3(floorf(job.point.x/256)*256,0,floorf(job.point.z/256)*256)
	if job.item=="cess":
		# About 2-3 ms on the main thread per 256 m (most of it one terrain sample
		# per side and 64 m); jobs are built well before they come into range.
		return {node=_build_cess(job,geo,origin),origin=origin}
	var node := Node3D.new();node.name="Lineside"
	var assembly := Node3D.new();node.add_child(assembly)
	var ground: float=job.rail_y-.6
	if geo!=null:ground=geo.ground_at(job.point.x,job.point.z)
	assembly.position=job.point-origin;assembly.position.y=ground
	assembly.basis=Basis.looking_at(job.forward,Vector3.UP)
	var batch := Batch.new()
	if job.item=="level_crossing":
		# The road crosses at rail level; the gates stand on it.
		var lift: float=job.rail_y-.2
		assembly.position.y=lift
		var Gates:=preload("res://game/level_crossing_view.gd")
		# The ground under the crossing's ramps and furniture, in the assembly's frame.
		var ground_of:=Callable()
		if geo!=null:
			var frame: Basis=assembly.basis;var point: Vector3=job.point
			ground_of=func(x: float,z: float)->float:
				var p: Vector3=point+frame*Vector3(x,0,z)
				return float(geo.ground_at(p.x,p.z))-lift
		var pivots:=Gates.build(assembly,batch,job,ground_of)
		batch.finish(assembly,materials,"LevelCrossing")
		# Booms and road lamps are their own meshes (they swing, they flash).
		for holder in assembly.find_children("*","Node3D",true,false):
			if holder.has_meta("batch"):
				holder.get_meta("batch").finish(holder,materials,"Boom" if holder in pivots else str(holder.name));holder.remove_meta("batch")
		var lamps:=[]
		for holder: Node3D in assembly.get_meta("lamps",[]):
			for lamp in holder.get_children():
				if lamp is GeometryInstance3D:lamp.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;lamps.append(lamp)
		for child in assembly.find_children("*","GeometryInstance3D",true,false):
			if not child is Label3D:_fade(child,700.0,60.0)
		return {node=node,origin=origin,crossing={pivots=pivots,point=Vector2(job.point.x,job.point.z),track=job.track,lamps=lamps,lights=assembly.get_meta("lights",[]),
			later=assembly.get_meta("later",[]),assembly=assembly,materials=materials}}
	if job.item=="whistle_board":
		preload("res://game/level_crossing_view.gd").build_whistle_board(assembly,batch)
		batch.finish(assembly,materials,"Lineside")
		for child in assembly.get_children():
			if child is GeometryInstance3D and not child is Label3D:_fade(child,700.0,60.0)
		return {node=node,origin=origin}
	if job.item=="gradient_post":
		_gradient_post(assembly,batch,job)
	elif job.item=="km_post":
		# Post, painted head and black band; the number reads both ways.
		batch.box("white",Vector3(0,.45,0),Vector3(.18,.9,.18))
		batch.box("white",Vector3(0,1.05,0),Vector3(.46,.36,.10))
		batch.box("black",Vector3(0,.12,0),Vector3(.19,.08,.19))
		for face in [1,-1]:
			var label := Label3D.new()
			Words.put(label,&"text",str(job.km));Words.put(label,&"font_size",64);Words.put(label,&"pixel_size",.0046)
			Words.put(label,&"modulate",Color("101312"));Words.put(label,&"outline_size",0);Words.put(label,&"double_sided",false);Words.put(label,&"shaded",true)
			label.position=Vector3(0,1.05,.052*face);label.rotation.y=0.0 if face>0 else PI
			_fade(label,260.0,30.0)
			assembly.add_child(label)
	else:
		# Relay/location cabinet: plinth, body, door seams, rain cap.
		var side: float=job.get("side",1)
		var turn:=Basis(Vector3.UP,PI*.5*side)
		batch.box("concrete",Vector3(0,.10,0),Vector3(1.2,.2,.8),Color.WHITE,turn)
		batch.box("cabinet",Vector3(0,.95,0),Vector3(.95,1.5,.55),Color.WHITE,turn)
		batch.box("cabinet",Vector3(0,1.74,0),Vector3(1.05,.06,.65),Color.WHITE,turn)
		for x in [-.005]:batch.box("shade",turn*Vector3(x,.95,.28),Vector3(.012,1.36,.01),Color.WHITE,turn)
		batch.box("shade",turn*Vector3(.30,1.0,.28),Vector3(.04,.14,.02),Color.WHITE,turn)
	batch.finish(assembly,materials,"Lineside")
	for child in assembly.get_children():
		if child is GeometryInstance3D and not child is Label3D:_fade(child,700.0,60.0)
	return {node=node,origin=origin}

## Lineside items fade out over the last `margin` metres instead of vanishing.
static func _fade(node: GeometryInstance3D, distance: float, margin: float) -> void:
	node.visibility_range_end=distance;node.visibility_range_end_margin=margin
	node.visibility_range_fade_mode=GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF

## IR gradient post: a short white post with two black-edged arms, each pointing up,
## down or level for the grade on its side, and the figures under each arm on the
## face towards the track (readable only close by, like the real ones).
func _gradient_post(assembly: Node3D, batch, job: Dictionary) -> void:
	batch.box("white",Vector3(0,.55,0),Vector3(.14,1.1,.14))
	batch.box("black",Vector3(0,.12,0),Vector3(.15,.08,.15))
	var side: float=job.get("side",1)
	for arm in [[-1.0,job.after],[1.0,job.before]]:
		# Local -Z is the chainage direction (ahead); +Z behind.
		var grade: float=arm[1]*(-arm[0])   # rise when walking away from the post on this arm
		var rise:=0.0 if absf(grade)<1.0/1500.0 else signf(grade)*.13
		var a:=Vector3(0,1.02,0);var b:=Vector3(0,1.02+rise,arm[0]*.56)
		var mid:=(a+b)*.5
		var basis:=Basis.looking_at((b-a).normalized(),Vector3.UP)
		batch.box("white",mid,Vector3(.05,.13,a.distance_to(b)),Color.WHITE,basis)
		batch.box("black",mid+Vector3.UP*.07,Vector3(.055,.015,a.distance_to(b)),Color.WHITE,basis)
		var label:=Label3D.new()
		Words.put(label,&"text",grade_text(arm[1]));Words.put(label,&"font_size",40);Words.put(label,&"pixel_size",.0032)
		Words.put(label,&"modulate",Color("121414"));Words.put(label,&"outline_size",0);Words.put(label,&"double_sided",false);Words.put(label,&"shaded",true)
		label.position=Vector3(side*.04,.86,arm[0]*.3)
		label.rotation.y=PI*.5 if side>0 else -PI*.5
		_fade(label,70.0,15.0)
		assembly.add_child(label)
