extends RefCounted
## Platform civil works: the track-facing edge (an overhanging coping with the
## yellow safety strip over a darker face wall set back beneath it), the floor,
## end ramps, sheds sized by the station, and the footbridge.
##
## Heights are over the track datum (rail top + .5 m lies below): the platform
## surface is at 1.26 and the coping nose stays exactly 2.02 m from the track
## centre, the edge trains and passengers use (platform_fit, platform_navigation).
const RAMP_LENGTH:=10.0   # platform-end ramp, about 1:8 like Indian Railways ramps
const EDGE:=2.02          # coping nose from the track centre (unchanged)
const COPING:=.45         # precast coping slab, measured back from the nose
const LIP:=.15            # the coping overhangs the face wall by this much
const STRIP:=.30          # painted yellow safety strip along the nose
const TIE:=6.30           # shed tie beams and eaves: 5.04 m over the platform, where boards and lamps hang
const BAY:=12.0           # shed column spacing
const SEAT_CLEAR:=2.4     # seats and screens under a shed keep this from the track centres (the gauge's 2.36 m)
const SEAT_ACROSS:=1.7     # with less room than this a seat stands along the platform: a metre to pass it by
const YELLOW:=Color(.86,.66,.10)
const FACE_PAINT:=Color(.34,.33,.31)    # weathered face wall below the coping
const COLUMN_CREAM:=Color(.80,.74,.58)
const COLUMN_BROWN:=Color(.30,.17,.10)
const TRUSS_GREY:=Color(.56,.58,.58)
const FASCIA_BROWN:=Color(.36,.19,.11)
const SHEET_UNDERSIDE:=Color(.60,.61,.60)
const Drips:=preload("res://game/weather_drip_edges.gd")
const Dressing:=preload("res://game/station_dressing.gd")
const COPING_STYLE:={id=3.0,tint=Color(.70,.69,.65)}
## Paint colours above are sRGB; vertex colours reach the shaders as linear.
static func lin(c: Color) -> Color:
	return c.srgb_to_linear()
## Shed lengths by station class (shed_tier). Off, every face keeps the old
## extent (180 m each way from the middle, 48 m at through halts) on the old
## column grid, which station_lighting, station_furniture, station_board_screens,
## platform_crowd_plan and platform_navigation still assume. Turn on together
## with their patches (.local/night/platforms/patches), which read the extent
## from shed_runs/shed_span/shed_hangings instead.
const SIZED_SHEDS:=false

## Rear retaining face of one 8 m piece (and optional end caps). The track-facing
## face is drawn by deck(), set back under the coping.
static func edge(batch,geo,a: Vector3,b: Vector3,right: Vector3,side: float,width: float,origin: Vector3,cap_start: bool,cap_end: bool,right_b=null) -> void:
	var near: Vector3=right*side*(EDGE+LIP)
	var far_edge: Vector3=right*side*(EDGE+width)
	var far_end: Vector3=far_edge if right_b==null else (right_b as Vector3)*side*(EDGE+width)
	var far_a:=a+far_edge;var far_b:=b+far_end
	var ground_a: float=minf(a.y-.18,geo.ground_at(far_a.x+origin.x,far_a.z+origin.z)-.2)
	var ground_b: float=minf(b.y-.18,geo.ground_at(far_b.x+origin.x,far_b.z+origin.z)-.2)
	batch.quad("concrete",Vector3(far_a.x,ground_a,far_a.z),Vector3(far_b.x,ground_b,far_b.z),far_b+Vector3.UP*1.26,far_a+Vector3.UP*1.26,right*side)
	for end in [0,1]:
		if (end==0 and not cap_start) or (end==1 and not cap_end):continue
		var p: Vector3=a if end==0 else b
		var low: float=ground_a if end==0 else ground_b
		batch.quad("concrete",Vector3(p.x+near.x,low,p.z+near.z),Vector3(p.x+far_edge.x,low,p.z+far_edge.z),p+far_edge+Vector3.UP*1.26,p+near+Vector3.UP*1.26,(a-b).normalized()*(1 if end==0 else -1))

## One piece of a drawn face between track-centre points a and b (s_a..s_b along
## its road): the face wall 15 cm back under the coping nose, the coping's lip
## and underside, the yellow strip and bare coping on top, and the floor behind.
## The face's width over the piece s0..s1 of its road: an island's half meets its
## partner's on the midline, so where the two roads close in towards the points the
## half narrows with them (Kayamkulam's P3/P4 island reached over P4's coping at its
## north end: docs/lineside-clearance.md). Other faces keep their width.
const WIDEN:=2.1
static func width_at(graph,face: Dictionary,s0: float,s1: float) -> float:
	var width: float=face.platform_width
	if face.has("cut"):return minf(_cut_at(face.cut,s0),_cut_at(face.cut,s1)) # (station_platform_bands.gd: another line's track beside it)
	var partner: String=str(face.get("partner",""))
	if not face.get("island",false) or partner.is_empty() or not graph.edges.has(partner):return width
	var road: String=face.edge
	var pts: PackedVector3Array=graph.edges[partner].points
	var half:=INF
	for s in [s0,s1]:
		var p: Vector3=graph.position(road,s)
		var q:=Vector2(p.x,p.z)
		# Nearest of every eighth point, then the segments round it.
		var near:=0;var gap:=INF
		for i in range(0,pts.size(),8):
			var d:=q.distance_squared_to(Vector2(pts[i].x,pts[i].z))
			if d<gap:gap=d;near=i
		var best:=INF
		for i in range(maxi(1,near-9),mini(pts.size(),near+10)):
			best=minf(best,q.distance_squared_to(Geometry2D.get_closest_point_to_segment(q,Vector2(pts[i-1].x,pts[i-1].z),Vector2(pts[i].x,pts[i].z))))
		# Past the partner's own end (its road goes over into a ladder there) the track it runs on into counts: the
		# slab lay over the rails of it, at Chengalpattu P1 for 144 m.
		if (near<8 or near>=pts.size()-9) and preload("res://game/station_platform_bands.gd").chennai():
			var last: Vector3=pts[0] if near<8 else pts[-1]
			if absf(sqrt(best)-q.distance_to(Vector2(last.x,last.z)))<.001:
				var on:=_runs_on(graph,road,partner,graph.edges[partner].a if near<8 else graph.edges[partner].b,p,graph.tangent(road,s,1).cross(Vector3.UP)*float(face.platform_side),2.0*(EDGE+width+WIDEN))
				if on<INF:best=on*on
		half=minf(half,sqrt(best)*.5-EDGE)
	# Where the two roads bow apart the halves follow them, up to WIDEN each: they left a slot
	# down the middle of the island (half a metre at Kayamkulam, over three at Vanchi Maniyachchi).
	return maxf(half if half<=width+WIDEN else width,0.0)

static func _cut_at(line: Array,s: float) -> float:
	for i in range(1,line.size()):
		if s<=line[i][0]:return lerpf(line[i-1][1],line[i][1],clampf((s-line[i-1][0])/maxf(line[i][0]-line[i-1][0],.01),0.0,1.0))
	return line[-1][1]

## An outer platform that another line's track leaves less than its full width here.
static func cut_short(graph,face: Dictionary,s: float) -> bool:
	return face.has("cut") and width_at(graph,face,s,s)<float(face.nominal_width)-.1

## No floor at all here: an island's road where the other one has come up to it (Villupuram P8's first 12 metres). Neither slab nor lamp.
static func no_floor(graph,face: Dictionary,s: float) -> bool:
	return preload("res://game/station_platform_bands.gd").chennai() and width_at(graph,face,s,s)<.1

## How far from `p`, square to its road on the platform's side (`out`), the track lies that goes on from `node`, the end of
## the road opposite (INF: none within `far` metres). Looked for over the next few pieces of track, some 300 m.
static func _runs_on(graph,road: String,partner: String,node: String,p: Vector3,out: Vector3,far: float) -> float:
	var a:=Vector2(p.x,p.z);var b:=a+Vector2(out.x,out.z).normalized()*far
	var least:=INF;var seen:={road:true,partner:true};var open:=[[node,0.0]]
	while not open.is_empty():
		var here: Array=open.pop_front()
		for id: String in graph.nodes[here[0]].edges:
			if seen.has(id):continue
			seen[id]=true
			var e: Dictionary=graph.edges[id];var pts: PackedVector3Array=e.points
			for i in range(1,pts.size()):
				var hit=Geometry2D.segment_intersects_segment(a,b,Vector2(pts[i-1].x,pts[i-1].z),Vector2(pts[i].x,pts[i].z))
				if hit!=null and a.distance_to(hit)>EDGE:least=minf(least,a.distance_to(hit))
			if here[1]+float(e.length)<300.0:open.append([e.b if e.a==here[0] else e.a,here[1]+float(e.length)])
	return least

## How far out from the road's centre there is floor over from..to: on an island across both halves, to the
## other road's coping. (Everything else stands by the face's one width: at Vanchi Maniyachchi's P3/P4 the
## roads close in to .8 m of floor, and benches and bins stood over the rails there.)
const BY_THE_EDGE:=.9   # what stands on the floor keeps this much of it free before the other road
static func reach(graph,face: Dictionary,from: float,to: float) -> float:
	var island: bool=face.get("island",false) and not str(face.get("partner","")).is_empty()
	if not island and not face.has("cut"):return INF
	var least:=INF;var s:=from
	while true:
		least=minf(least,width_at(graph,face,s,s))
		if s>=to:break
		s=minf(s+2.0,to)
	return EDGE+least*(2.0 if island else 1.0)

## An island's roof follows the floor: the half beyond the column line is drawn in where the other road closes in, to the
## coping and the usual half metre over it (it stood up to 5.8 m over the next track, at Madurai P7/P8). 1 = the full half.
const EAVE_OVER:=.5
const EAVE_BEND:=.25   # as much further it may reach between two samples
static func roof_share(graph,face: Dictionary,s: float,half: float) -> float:
	if not face.get("island",false):return 1.0
	return clampf(reach(graph,face,s,s)+EAVE_OVER-EDGE-float(face.platform_width),minf(1.0,half),half)/half

## x metres across from the column line with the far half drawn in to `share`; a whole profile so.
static func _drawn_in(x: float,share: float) -> float:return x*share if x>0.0 else x
static func _profile_in(profile: Array,share: float) -> Array:
	return profile if share>=1.0 else profile.map(func(at: Vector2):return Vector2(_drawn_in(at.x,share),at.y))

## Something from..to along the road that ends `out` from its centre has no floor under it, or no way past it.
static func off_floor(graph,face: Dictionary,from: float,to: float,out: float) -> bool:
	return out+BY_THE_EDGE>reach(graph,face,from,to)

## An island's shed stands on its middle: no column where there is no floor for it.
static func no_column(graph,face: Dictionary,s: float) -> bool:
	if face.has("cut"):return width_at(graph,face,s-BAY*.5,s+BAY*.5)<float(face.platform_width)-.3 # (nor a roof, which would hang over the other track)
	return bool(face.get("island",false)) and off_floor(graph,face,s,s,EDGE+float(face.platform_width)+.1)

## Where a post stands that belongs in the middle of its half: there, or on the island's own middle where
## the half is narrower than that.
static func post_lateral(graph,face: Dictionary,s: float) -> float:
	var usual: float=float(face.platform_width)*.5
	return EDGE+(minf(usual,width_at(graph,face,s,s)*(.5 if face.has("cut") else 1.0)) if face.get("island",false) or face.has("cut") else usual)

## `sheds` = shed_runs() of this face: the floor under a roof takes less sky.
static func deck(batch,station: Dictionary,face: Dictionary,a: Vector3,b: Vector3,right: Vector3,right_b: Vector3,s_a: float,s_b: float,sheds: Array) -> void:
	var side: float=face.platform_side
	var width: float=face.platform_width
	var ra: Vector3=right*side;var rb: Vector3=right_b*side
	var at:=func(p: Vector3,r: Vector3,lateral: float,h: float)->Vector3:return p+r*lateral+Vector3.UP*h
	var toward:=-(ra+rb).normalized()
	# Face wall, darker towards its foot in the track bed.
	var foot:=-.18;var under:=1.26-.12
	var dressed:=Dressing.on()
	_painted(batch,at.call(a,ra,EDGE+LIP,foot),at.call(b,rb,EDGE+LIP,foot),at.call(b,rb,EDGE+LIP,under),at.call(a,ra,EDGE+LIP,under),toward,Dressing.face_paint(station) if dressed else lin(FACE_PAINT),Vector2(0,under-foot),Dressing.face_peel(station) if dressed else 0.0)
	# Coping: nose, underside, yellow strip, bare top.
	batch.quad("concrete",at.call(a,ra,EDGE,under),at.call(b,rb,EDGE,under),at.call(b,rb,EDGE,1.26),at.call(a,ra,EDGE,1.26),toward)
	batch.quad("concrete",at.call(a,ra,EDGE,under),at.call(b,rb,EDGE,under),at.call(b,rb,EDGE+LIP,under),at.call(a,ra,EDGE+LIP,under),Vector3.DOWN)
	batch.quad("furniture",at.call(a,ra,EDGE,1.262),at.call(b,rb,EDGE,1.262),at.call(b,rb,EDGE+STRIP,1.262),at.call(a,ra,EDGE+STRIP,1.262),Vector3.UP,lin(Dressing.nose_paint(station) if dressed else YELLOW))
	# The coping's top in the platform finish (style 3: precast concrete slabs), so it wets from
	# the ground water map under the same roof mask as the floor (station_surface.gdshader).
	floor_quad(batch,at.call(a,ra,EDGE+STRIP,1.26),at.call(b,rb,EDGE+STRIP,1.26),at.call(b,rb,EDGE+COPING,1.26),at.call(a,ra,EDGE+COPING,1.26),COPING_STYLE,[Vector2(EDGE+STRIP,s_a),Vector2(EDGE+STRIP,s_b),Vector2(EDGE+COPING,s_b),Vector2(EDGE+COPING,s_a)],[shade_at(sheds,s_a),shade_at(sheds,s_b),shade_at(sheds,s_b),shade_at(sheds,s_a)],eaves_code(station,face),column_phase(sheds))
	# Floor, in four steps along the piece so the shade under a shed end stays crisp.
	var style:=Dressing.main_floor(station) if dressed else floor_style(station)
	var far:=EDGE+width
	# The outermost strip ends where the island's middle is at each end of the piece (`mid_a`, `mid_b`): the piece is
	# as wide as its narrower end, and halves that taper fast fell short of each other, a slot of up to .3 m.
	var out_a:=maxf(far,EDGE+float(face.get("mid_a",width)));var out_b:=maxf(far,EDGE+float(face.get("mid_b",width)))
	if maxf(out_a,out_b)<=EDGE+COPING+.01:return
	far=maxf(far,EDGE+COPING)
	# Bands across the floor: (from, to, style). Dressed: the red paver or tile band and
	# the tactile line behind the coping (station_dressing.gd bands()).
	var strips:=[]
	var from:=EDGE+COPING
	if dressed:
		for band: Dictionary in Dressing.bands(station,far-from):
			strips.append([from,from+float(band.width),band.style]);from+=float(band.width)
	strips.append([from,far,style])
	var pieces:=4
	for i in pieces:
		var t0:=float(i)/pieces;var t1:=float(i+1)/pieces
		var p0:=a.lerp(b,t0);var p1:=a.lerp(b,t1)
		var r0:=ra.lerp(rb,t0).normalized();var r1:=ra.lerp(rb,t1).normalized()
		var shade0:=shade_at(sheds,lerpf(s_a,s_b,t0));var shade1:=shade_at(sheds,lerpf(s_a,s_b,t1))
		var sa:=lerpf(s_a,s_b,t0);var sb:=lerpf(s_a,s_b,t1)
		for j in strips.size():
			var strip: Array=strips[j]
			var l0: float=strip[0];var l1: float=strip[1];var l2:=l1
			if j==strips.size()-1:l1=maxf(l0,lerpf(out_a,out_b,t0));l2=maxf(l0,lerpf(out_a,out_b,t1))
			var uv:=[Vector2(l0,sa),Vector2(l0,sb),Vector2(l2,sb),Vector2(l1,sa)]
			floor_quad(batch,at.call(p0,r0,l0,1.26),at.call(p1,r1,l0,1.26),at.call(p1,r1,l2,1.26),at.call(p0,r0,l1,1.26),strip[2],uv,[shade0,shade1,shade1,shade0],eaves_code(station,face),column_phase(sheds))

## A floor quad in the "platform" finish: UV2 = (floor style, sky shade 0..1)
## (station_surface.gdshader kind 1; style 0 = the old pavers elsewhere).
## UV = (metres across, metres along the platform) at each corner, so tile
## joints run square to the edge.
## `eaves`: where the shed's eaves stand over this floor, for the rain (eaves_code()); the
## vertex colour's alpha carries it to station_surface.gdshader.
## `phase`: where the shed's columns stand along it (column_phase()), carried in UV2.x's fraction.
static func floor_quad(batch,a: Vector3,b: Vector3,c: Vector3,d: Vector3,style: Dictionary,uv: Array,shade: Array=[0.0,0.0,0.0,0.0],eaves: float=0.0,phase: float=0.0) -> void:
	var uv2:=[]
	for i in 4:
		uv2.append(Vector2(style.id+phase*.4,shade[i]))
	var tint:=lin(style.tint);tint.a=eaves
	batch.triangle("platform",a,b,c,Vector3.UP,tint,[uv[0],uv[1],uv[2]],[uv2[0],uv2[1],uv2[2]])
	batch.triangle("platform",a,c,d,Vector3.UP,tint,[uv[0],uv[2],uv[3]],[uv2[0],uv2[2],uv2[3]])
	batch.surface("platform").set_uv2(Vector2.ZERO) # later unstyled vertices stay legacy

## Where a face's shed eaves stand, for the rain on its floor (station_surface.gdshader): the
## face's width / 64, + .25 on an island (whose roof overhangs both copings), + .5 when the eaves
## have gutters (the big stations' arched sheds, with downpipes on their columns). A side face's roof spans min(5, width + 1) m on its
## middle (shelters()).
static func eaves_code(station: Dictionary,face: Dictionary) -> float:
	var island: bool=face.get("island",false)
	return clampf(float(face.platform_width)/64.0,.01,.234)+(.25 if island else 0.0)+(.5 if shed_tier(station)=="major" else 0.0)

## The shed's column grid along the road (its first column's s, modulo BAY, over BAY): the floor
## works out where the columns, and the downpipes' shoes on them, stand (station_surface.gdshader).
static func column_phase(sheds: Array) -> float:
	if sheds.is_empty() or (sheds[0] as Array).is_empty():return 0.0
	return fposmod(float(sheds[0][0]),BAY)/BAY

## A painted masonry quad (station_boundary.gdshader): UV2.x = height over the
## wall's foot at each corner, for the splash and grime.
static func _painted(batch,a: Vector3,b: Vector3,c: Vector3,d: Vector3,normal: Vector3,colour: Color,heights: Vector2,peel: float=0.0) -> void:
	var h:=[heights.x,heights.x,heights.y,heights.y]
	var pts:=[a,b,c,d]
	var uv:=[]
	for p: Vector3 in pts:uv.append(Vector2(p.x+p.z,p.y))
	batch.triangle("station_boundary",a,b,c,normal,colour,[uv[0],uv[1],uv[2]],[Vector2(h[0],peel),Vector2(h[1],peel),Vector2(h[2],peel)])
	batch.triangle("station_boundary",a,c,d,normal,colour,[uv[0],uv[2],uv[3]],[Vector2(h[0],peel),Vector2(h[2],peel),Vector2(h[3],peel)])

## Floor finish by station: polished grey granite tiles at the big stations,
## Kota stone at town stations, cement concrete (or red oxide) at small ones.
static func floor_style(station: Dictionary) -> Dictionary:
	var tier:=shed_tier(station)
	var pick:=posmod(hash(String(station.get("code",""))+"floor"),3)
	match tier:
		"major":return {id=2.0,tint=Color(.70,.69,.66)}
		"town":return {id=2.0,tint=Color(.55,.58,.54)}
	if pick==0:return {id=1.0,tint=Color(.52,.29,.22)}
	return {id=1.0,tint=Color(.62,.60,.55)}

## Where a ramp's surface lies, in five sections from the platform down: {near, far (Vector3 at
## its track side and rear), ground (under it), along (s on the road)}, or {} where it has no room.
static func ramp_line(geo,graph: TrackGraph,road: String,s: float,direction: float,side: float,width: float,origin: Vector3,to_crossing: bool=false) -> Dictionary:
	var length: float=graph.edges[road].length
	var s_low:=clampf(s+direction*RAMP_LENGTH,0,length)
	if absf(s_low-s)<1:return {}
	var steps:=4
	var near:=[];var far:=[];var ground:=[];var along:=[]
	# Past the platform's end the roads close in (an island's two roads converging to the
	# points): the ramp keeps EDGE from every other track, as a coping does, narrowing to
	# nothing where there is no room (it ran onto the next road at Kayamkulam P3/P4,
	# docs/lineside-clearance.md).
	var room=preload("res://game/track_room.gd").new(graph,[road],2,graph.position(road,clampf((s+s_low)*.5,0,length)),RAMP_LENGTH+EDGE+width+20.0)
	for i in steps+1:
		var t:=float(i)/steps
		var at:=lerpf(s,s_low,t)
		along.append(at)
		var p:=graph.position_relative(road,at,origin)
		var r:=graph.tangent(road,at,1).cross(Vector3.UP)*side
		var reach:=EDGE+width
		while reach>EDGE+LIP and room.nearest(p+r*reach+origin,road)<EDGE:reach-=.25
		reach=maxf(reach,EDGE+LIP)
		var n:=p+r*(EDGE+LIP);var f:=p+r*reach
		# Where even the coping's line is within EDGE of another road, the roads have met
		# (the points): no ramp at this end at all.
		if room.nearest(n+origin,road)<EDGE:return {}
		var g:=minf(geo.ground_at(f.x+origin.x,f.z+origin.z),geo.ground_at(n.x+origin.x,n.z+origin.z))
		g=minf(g,p.y+.1)
		# On a high bank the ground falls away beside the line: the ramp ends at the height of
		# the formation, on its own end wall (CNV P3's went 7.5 m down in 10).
		var h:=lerpf(p.y+1.26,p.y+.488 if to_crossing else maxf(g+.04,p.y-.6),t) # (station_walk_crossing.gd TOP)
		near.append(Vector3(n.x,h,n.z));far.append(Vector3(f.x,h,f.z));ground.append(minf(g-.2,p.y-.18))
	return {near=near,far=far,ground=ground,along=along}

## Sloping ramp from the platform deck down to the ground beyond one end
## (direction -1 = before the start, +1 = after the end), replacing the old
## sheer concrete end wall. Its track-facing side lines up with the face wall.
static func ramp(batch,geo,graph: TrackGraph,road: String,s: float,direction: float,side: float,width: float,origin: Vector3,station: Dictionary={},to_crossing: bool=false) -> void:
	var laid:=ramp_line(geo,graph,road,s,direction,side,width,origin,to_crossing)
	if laid.is_empty():return
	var near: Array=laid.near;var far: Array=laid.far;var ground: Array=laid.ground;var along: Array=laid.along
	var steps:=4;var s_low: float=along[-1]
	var dressed:=Dressing.on() and not station.is_empty()
	var style:=Dressing.main_floor(station) if dressed else floor_style(station)
	for i in steps:
		var n0:=Vector2(EDGE+LIP,along[i]);var n1:=Vector2(EDGE+LIP,along[i+1])
		var f0:=Vector2(EDGE+width,along[i]);var f1:=Vector2(EDGE+width,along[i+1])
		if direction<0:
			floor_quad(batch,near[i+1],near[i],far[i],far[i+1],style,[n1,n0,f0,f1])
		else:
			floor_quad(batch,near[i],near[i+1],far[i+1],far[i],style,[n0,n1,f1,f0])
		for pair in [[near,-1.0],[far,1.0]]:
			var line: Array=pair[0]
			var a: Vector3=line[i];var b: Vector3=line[i+1]
			var normal: Vector3=(b-a).cross(Vector3.UP).normalized()*pair[1]*direction*side
			if pair[1]<0:
				_painted(batch,Vector3(a.x,ground[i],a.z),Vector3(b.x,ground[i+1],b.z),b,a,normal,Dressing.face_paint(station) if dressed else lin(FACE_PAINT),Vector2(0,1.2),Dressing.face_peel(station) if dressed else 0.0)
			else:
				batch.quad("concrete",Vector3(a.x,ground[i],a.z),Vector3(b.x,ground[i+1],b.z),b,a,normal)
	# Low toe where the ramp meets the ground.
	var last: int=steps
	batch.quad("concrete",Vector3(near[last].x,ground[last],near[last].z),Vector3(far[last].x,ground[last],far[last].z),far[last],near[last],graph.tangent(road,s_low,1)*direction)

# --- sheds -------------------------------------------------------------------

## Shed size class: "major" (long sheds), "town" (three or more platform faces),
## "small" (a crossing station), "halt" (one to three short sheds by the
## building), or "" for none (Varkala's authored open shelters).
static func shed_tier(station: Dictionary) -> String:
	if String(station.get("code",""))=="VRLR":return ""
	if station.get("major",false):return "major"
	if station.get("halt",false):return "halt"
	if preload("res://game/station_platform_bands.gd").faces(station).size()>=3:return "town"
	return "small"

## The face the station building stands behind: the outer face on the left,
## else the outer face on the right (as coastal_station_placement.site).
static func _main_face(station: Dictionary,faces: Array) -> Dictionary:
	var minimum:=INF;var maximum:=-INF
	for road in station.get("operating_roads",[]):
		minimum=minf(minimum,float(road.offset));maximum=maxf(maximum,float(road.offset))
	for face: Dictionary in faces:
		if face.platform_side<0 and float(face.get("offset",0.0))<=minimum+.01:return face
	for face: Dictionary in faces:
		if face.platform_side>0 and float(face.get("offset",0.0))>=maximum-.01:return face
	return faces[0] if not faces.is_empty() else {}

## Column chainages, in runs of one shed each, on the face's own road. The
## columns stand on a 12 m grid from the road's middle; the roof of a run reaches
## 6 m past its end columns. Stair windows of the footbridge split a run. The
## second half of an island has its partner's runs, mapped onto its own road.
## Shared by everything under the sheds: lamps, boards, screens, benches, the
## waiting crowd and the walker's obstacles.
static func shed_runs(graph,station: Dictionary,face: Dictionary) -> Array:
	var Bands:=preload("res://game/station_platform_bands.gd")
	if face.get("island",false) and not face.get("primary",true):
		var partner:=Bands.face(station,face.partner,-float(face.platform_side))
		if partner.is_empty():return []
		var mapped:=[]
		for run: Array in _own_runs(graph,station,partner):
			var out:=[]
			for s: float in run:out.append(Bands.closest_s(graph,face.edge,graph.position(face.partner,s)))
			if out.size()>1 and out[0]>out[-1]:out.reverse()
			mapped.append(out)
		return mapped
	return _own_runs(graph,station,face)

static func _own_runs(graph,station: Dictionary,face: Dictionary) -> Array:
	var Bands:=preload("res://game/station_platform_bands.gd")
	var tier:=shed_tier(station)
	if tier=="" or not Bands.usable(face):return []
	if not SIZED_SHEDS:return _legacy_runs(graph,station,face)
	var faces:=Bands.faces(station)
	var main:=_main_face(station,faces)
	var is_main: bool=not main.is_empty() and (String(main.edge)==String(face.edge) and is_equal_approx(float(main.platform_side),float(face.platform_side)) or (face.get("island",false) and String(main.edge)==String(face.get("partner",""))))
	var ranges:=[]
	match tier:
		"major":ranges=[Vector2i(-12,12)] if is_main else [Vector2i(-8,8)]
		"town":ranges=[Vector2i(-5,5)] if is_main else [Vector2i(-3,3)]
		"small":ranges=[Vector2i(-3,3)] if is_main else [Vector2i(-1,1)]
		"halt":
			if is_main:
				var count:=1+posmod(hash(String(station.code)+"sheds"),3)
				ranges=[Vector2i(-1,1)]
				if count>=2:ranges.append(Vector2i(3,4))
				if count>=3:ranges.append(Vector2i(-4,-3))
			else:ranges=[Vector2i(-1,0)]
	var road: String=face.edge
	var span:=_span(graph,road)
	var centre:=float(ceili(preload("res://game/station_furniture.gd").middle_of(graph.edges[road])))
	var runs:=[]
	for r: Vector2i in ranges:
		var run:=[]
		for k in range(r.x,r.y+1):
			var s:=centre+BAY*k
			if s<span.x+8 or s>span.y-8 or near_bridge(graph,station,road,s,-10,22) or no_column(graph,face,s):
				if not run.is_empty():runs.append(run)
				run=[];continue
			run.append(s)
		if not run.is_empty():runs.append(run)
	runs.sort_custom(func(x,y):return x[0]<y[0])
	return runs

## The old extent: columns every 12 m from ceil(middle - half) to below
## middle + half, half 180 m (48 m at through halts), less the stair windows.
static func _legacy_runs(graph,station: Dictionary,face: Dictionary) -> Array:
	var road: String=face.edge
	var middle: float=preload("res://game/station_furniture.gd").middle_of(graph.edges[road])
	var half:=48.0 if station.get("through_halt",false) else 180.0
	var runs:=[];var run:=[]
	for s in range(ceili(middle-half),floori(middle+half),12):
		if near_bridge(graph,station,road,s,-10,22) or no_column(graph,face,s):
			if not run.is_empty():runs.append(run)
			run=[];continue
		run.append(float(s))
	if not run.is_empty():runs.append(run)
	return runs

## Every column of the face's sheds, in order.
static func shed_columns(graph,station: Dictionary,face: Dictionary) -> Array:
	var out:=[]
	for run: Array in shed_runs(graph,station,face):out.append_array(run)
	return out

## Roof extent on the face's own road as (middle, half length); half 0 = no shed.
static func shed_span(graph,station: Dictionary,face: Dictionary) -> Vector2:
	var lo:=INF;var hi:=-INF
	for run: Array in shed_runs(graph,station,face):
		for s: float in run:lo=minf(lo,s-BAY*.5);hi=maxf(hi,s+BAY*.5)
	if lo>hi:return Vector2(preload("res://game/station_furniture.gd").middle_of(graph.edges[face.edge]),0.0)
	return Vector2((lo+hi)*.5,(hi-lo)*.5)

## Bay centres (midway between neighbouring columns of one shed), in order.
static func shed_bays(graph,station: Dictionary,face: Dictionary) -> Array:
	var out:=[]
	for run: Array in shed_runs(graph,station,face):
		for i in run.size()-1:out.append((float(run[i])+float(run[i+1]))*.5)
	return out

## Where the hanging platform-number boards and departure screens go: distinct
## bay centres, so neither hangs on a column or on the other. {boards, screens}
static func shed_hangings(graph,station: Dictionary,face: Dictionary) -> Dictionary:
	# Bays clear of the footbridge stairs (the window boards and screens keep).
	var bays:=shed_bays(graph,station,face).filter(func(s):return not near_bridge(graph,station,face.edge,s,-20,32))
	var n:=bays.size()
	if n==0:return {boards=[],screens=[]}
	var board_index:=[n>>1] if n<6 else [1,n>>1,n-2]
	var wanted:=[(n>>1)+1] if n<6 else [n>>2,(n>>1)+1,(3*n)>>2]
	var screen_index:=[]
	for i: int in wanted:
		var k:=clampi(i,0,n-1)
		for step in [0,1,-1,2,-2]:
			var c: int=k+step
			if c>=0 and c<n and c not in board_index and c not in screen_index:k=c;break
		if k not in board_index and k not in screen_index:screen_index.append(k)
	var boards:=[];var screens:=[]
	for i: int in board_index:
		if i>=0 and i<n and bays[i] not in boards:boards.append(bays[i])
	for i: int in screen_index:
		screens.append(bays[i])
	return {boards=boards,screens=screens}

## 1 under a shed roof, fading to 0 within 3 m past its ends.
static func shade_at(runs: Array,s: float) -> float:
	var best:=0.0
	for run: Array in runs:
		var lo: float=float(run[0])-BAY*.5;var hi: float=float(run[-1])+BAY*.5
		var outside:=maxf(lo-s,s-hi)
		best=maxf(best,1.0-clampf(outside/3.0,0.0,1.0) if outside>0 else 1.0)
	return best

## Sheet colour of a station's sheds: aluminium at the big stations, otherwise
## galvanised grey or a colour-coated sheet (brick red, slate blue).
static func roof_colour(station: Dictionary) -> Color:
	if Dressing.on():return Dressing.roof_colour(station)
	if shed_tier(station)=="major":return Color(.56,.58,.58)
	match posmod(hash(String(station.get("code",""))+"roof"),4):
		0:return Color(.52,.20,.15)
		1:return Color(.28,.36,.46)
	return Color(.58,.60,.59)

## Profile across a roof from eave to eave: (x from the column line, rise over
## the eaves). Pitched: two straight slopes; major stations: a shallow arch.
static func _profile(half: float,rise: float,curved: bool) -> Array:
	var out:=[]
	var steps:=6 if curved else 2
	for i in steps+1:
		var x:=lerpf(-half,half,float(i)/steps)
		var t:=x/half
		out.append(Vector2(x,rise*((1.0-t*t) if curved else (1.0-absf(t)))))
	return out

## Platform sheds of one drawn face: painted steel columns every 12 m down the
## face's middle carrying trusses (tie beam at 6.30 m, rafters to a ridge), a
## pitched or arched sheet roof with fascia boards, and longitudinal runners
## the boards, screens and lamps hang from. An island gets ONE wider shed on its
## midline, drawn by its primary face; strips too narrow to use get none.
static func shelters(batch,graph: TrackGraph,station: Dictionary,face: Dictionary,origin: Vector3) -> void:
	var Bands:=preload("res://game/station_platform_bands.gd")
	if not Bands.usable(face) or (face.island and not face.primary):return
	var runs:=shed_runs(graph,station,face)
	if runs.is_empty():return
	var road: String=face.edge
	var side: float=face.platform_side
	var width: float=face.platform_width
	var lateral:=EDGE+(width if face.island else width*.5)
	var half:=(width*2.0+1.0 if face.island else minf(5.0,width+1.0))*.5
	var curved:=shed_tier(station)=="major"
	var rise:=minf(half*(.24 if curved else .2),.9)
	var profile:=_profile(half,rise,curved)
	var sheet:=lin(roof_colour(station))
	var dressed:=Dressing.on()
	var truss:=lin(Dressing.TRUSS_WHITE if dressed else TRUSS_GREY)
	var fascia:=lin(Dressing.VALANCE if dressed else FASCIA_BROWN)
	var underside:=lin(roof_colour(station).lerp(Color(.66,.67,.66),.55) if dressed else SHEET_UNDERSIDE)
	var mid_s: float=preload("res://game/station_furniture.gd").middle_of(graph.edges[road])
	var tier:=shed_tier(station)
	# What holds the roof up (station_shed_frame.gd).
	const Frame:=preload("res://game/station_shed_frame.gd")
	var frame: Array=Frame.kind(station,tier) if Frame.on() else []
	# Runners at TIE under the column line and, on an island, under each half's middle.
	var runners:=[0.0]
	if face.island:runners=[-width*.5,0.0,width*.5]
	if station.get("major",false):
		# Coach position indicators hang 1 m in from each face's rear (station_furniture).
		if face.island:runners.append_array([-1.0,1.0])
		elif width*.5-1.0>.3:runners.append(width*.5-1.0)
	for run: Array in runs:
		var s0: float=float(run[0])-BAY*.5;var s1: float=float(run[-1])+BAY*.5
		var count:=maxi(1,roundi((s1-s0)/6.0))
		var samples:=[]
		for i in count+1:
			var s:=lerpf(s0,s1,float(i)/count)
			var p:=graph.position_relative(road,s,origin)
			var r:=graph.tangent(road,s,1).cross(Vector3.UP)*side
			var share:=roof_share(graph,face,s,half)
			samples.append({p=p+r*lateral,r=r,s=s,share=share,profile=_profile_in(profile,share),floor=minf(EDGE+(width*2.0 if face.island else width),reach(graph,face,s,s))})
		# Between two samples the eave is straight; where the coping bends in between, both are drawn in to it.
		for i in count:
			var A: Dictionary=samples[i];var B: Dictionary=samples[i+1]
			if minf(A.share,B.share)>=1.0 or not Bands.chennai():continue
			var past: float=(A.share+B.share)*.5-roof_share(graph,face,(A.s+B.s)*.5,half)
			if past*half<=EAVE_BEND:continue
			for one: Dictionary in [A,B]:one.share=maxf(one.share-past,minf(1.0,half)/half);one.profile=_profile_in(profile,one.share)
		for i in count:
			var A: Dictionary=samples[i];var B: Dictionary=samples[i+1]
			var slope:=0.0
			for j in profile.size()-1:
				var x0: Vector2=A.profile[j];var x1: Vector2=A.profile[j+1]
				var y0: Vector2=B.profile[j];var y1: Vector2=B.profile[j+1]
				var a0: Vector3=A.p+A.r*x0.x+Vector3.UP*(TIE+x0.y);var a1: Vector3=A.p+A.r*x1.x+Vector3.UP*(TIE+x1.y)
				var b0: Vector3=B.p+B.r*y0.x+Vector3.UP*(TIE+y0.y);var b1: Vector3=B.p+B.r*y1.x+Vector3.UP*(TIE+y1.y)
				var normal:=(a1-a0).cross(b0-a0).normalized()
				if normal.y<0:normal=-normal
				var run_length:=x0.distance_to(x1)
				var u0:=slope;var u1:=slope+run_length;slope=u1
				var lift:=Vector3.UP*.05
				_sheet(batch,a0+lift,a1+lift,b1+lift,b0+lift,normal,sheet,[Vector2(u0,A.s),Vector2(u1,A.s),Vector2(u1,B.s),Vector2(u0,B.s)])
				_sheet(batch,a0,a1,b1,b0,-normal,underside,[Vector2(u0,A.s),Vector2(u1,A.s),Vector2(u1,B.s),Vector2(u0,B.s)])
			# Fascia boards along both eaves.
			for x in [-half,half]:
				var out_a: Vector3=A.r*signf(x);var out_b: Vector3=B.r*signf(x)
				var ea: Vector3=A.p+A.r*_drawn_in(x,A.share);var eb: Vector3=B.p+B.r*_drawn_in(x,B.share)
				batch.quad("furniture",ea+Vector3.UP*(TIE-.20),eb+Vector3.UP*(TIE-.20),eb+Vector3.UP*(TIE+.09),ea+Vector3.UP*(TIE+.09),(out_a+out_b).normalized(),fascia)
				if dressed and not curved:Dressing.gutter(batch,ea,eb,(out_a+out_b).normalized())
				# Rain off this eave (game/weather_drip_edges.gd): onto the floor, or past
				# the coping onto the track bed (the ballast's top, .3 m over the datum).
				# The big stations' sheets have gutters: they brim over in heavy rain, and
				# downpipes on the columns and the shed's corners pour.
				var across: float=lateral+_drawn_in(x,A.share)
				var on_floor: bool=across>=EDGE and across<=A.floor
				Drips.add("station:"+String(station.code),ea+Vector3.UP*TIE+origin,eb+Vector3.UP*TIE+origin,(out_a+out_b),TIE-1.26 if on_floor else TIE-.30,Drips.GUTTER if curved else Drips.EAVE,absf(_drawn_in(x,A.share)))
				if curved and (i==0 or i==count-1):
					var corner: Vector3=(ea if i==0 else eb)+Vector3.UP*(TIE-.25)+origin
					Drips.add("station:"+String(station.code),corner,corner,(out_a+out_b),(TIE-1.51) if on_floor else TIE-.55,Drips.SPOUT)
			# Longitudinal runners and eaves beams.
			for x: float in runners:
				batch.beam("furniture",A.p+A.r*_drawn_in(x,A.share)+Vector3.UP*(TIE-.08),B.p+B.r*_drawn_in(x,B.share)+Vector3.UP*(TIE-.08),.14,truss,.16)
			for x in [-(half-.3),half-.3]:
				var h: float=_rise_at(profile,x)
				batch.beam("furniture",A.p+A.r*_drawn_in(x,A.share)+Vector3.UP*(TIE+h-.06),B.p+B.r*_drawn_in(x,B.share)+Vector3.UP*(TIE+h-.06),.09,truss,.12)
			batch.beam("furniture",A.p+Vector3.UP*(TIE+rise-.07),B.p+Vector3.UP*(TIE+rise-.07),.10,truss,.12)
			if not frame.is_empty():Frame.along(batch,A,B,half,rise,profile,truss,frame)
		# Barge boards across both ends.
		for end in [0,count]:
			var E: Dictionary=samples[end]
			var f: Vector3=graph.tangent(road,E.s,1)*(-1.0 if end==0 else 1.0)
			for j in profile.size()-1:
				var x0: Vector2=E.profile[j];var x1: Vector2=E.profile[j+1]
				var p0: Vector3=E.p+E.r*x0.x+Vector3.UP*(TIE+x0.y);var p1: Vector3=E.p+E.r*x1.x+Vector3.UP*(TIE+x1.y)
				batch.quad("furniture",p0-Vector3.UP*.14,p1-Vector3.UP*.14,p1+Vector3.UP*.09,p0+Vector3.UP*.09,f,fascia)
		# Columns and trusses.
		for s: float in run:
			var p:=graph.position_relative(road,s,origin)
			var f:=graph.tangent(road,s,1)
			var r:=f.cross(Vector3.UP)*side
			var centre: Vector3=p+r*lateral
			var basis:=Basis.looking_at(f)
			var top: float=TIE+rise-.1
			var share:=roof_share(graph,face,s,half);var far:=half*share;var shape:=_profile_in(profile,share)
			if dressed:
				if frame.is_empty():Dressing.column(batch,centre,top,basis)
				else:Frame.column(batch,centre,top,basis,frame)
				Dressing.column_fittings(batch,centre,f,r,s,mid_s,tier)
				if not curved and posmod(roundi(s),36)>=24:Dressing.downpipe(batch,centre,f,r,far)
			else:
				batch.box("furniture",centre+Vector3.UP*((1.26+top)*.5),Vector3(.20,top-1.26,.20),lin(COLUMN_CREAM),basis)
				batch.box("furniture",centre+Vector3.UP*(1.26+.6),Vector3(.23,1.2,.23),lin(COLUMN_BROWN),basis)
			if not frame.is_empty():Frame.across(batch,centre,r,f,half,far,shape,truss,frame)
			else:
				batch.beam("furniture",centre-r*(half-.2)+Vector3.UP*(TIE-.06),centre+r*(far-.2)+Vector3.UP*(TIE-.06),.10,truss,.14)
				for j in shape.size()-1:
					var x0: Vector2=shape[j];var x1: Vector2=shape[j+1]
					batch.beam("furniture",centre+r*x0.x+Vector3.UP*(TIE+x0.y-.06),centre+r*x1.x+Vector3.UP*(TIE+x1.y-.06),.09,truss,.11)
				for x in [-half*.5,far*.5]:
					batch.beam("furniture",centre+r*x+Vector3.UP*(TIE-.06),centre+r*x+Vector3.UP*(TIE+_rise_at(shape,x)-.08),.06,truss)
				# Knee braces from the column to the tie.
				for x in [-1.1,1.1]:
					batch.beam("furniture",centre+Vector3.UP*(TIE-1.0),centre+r*x+Vector3.UP*(TIE-.1),.07,truss)
			if curved and posmod(roundi(s),36)>=12:
				# A downpipe: the gutters of both eaves led under the tie to the column and down
				# it to a shoe just over the floor, which pours along the platform in the rain
				# (game/weather_drip_edges.gd SHOE; two columns in three, clear of the seats).
				var pipe:=centre+f*.17
				var grey:=lin(Color(.22,.23,.22))
				for x in [-(half-.12),far-.12]:
					batch.beam("furniture",centre+r*x+Vector3.UP*(TIE-.28),pipe+Vector3.UP*(TIE-.28),.10,grey)
				batch.beam("furniture",pipe+Vector3.UP*(1.26+.42),pipe+Vector3.UP*(TIE-.22),.10,grey)
				batch.beam("furniture",pipe+Vector3.UP*(1.26+.42),pipe+f*.16+Vector3.UP*(1.26+.34),.10,grey)
				Drips.add("station:"+String(station.code),pipe+f*.2+Vector3.UP*(1.26+.34)+origin,pipe+f*.2+Vector3.UP*(1.26+.34)+origin,f,.34,Drips.SHOE,BAY*1.5*(half+far))
			if posmod(roundi(s),36)<12:
				# The seat round the column runs across the platform; on a strip too narrow
				# for that (Varkala's and Mayyanad's, 1.6-1.9 m) it runs along it, and keeps
				# SEAT_CLEAR from the tracks either side (docs/lineside-clearance.md).
				var room_across: float=lateral-SEAT_CLEAR
				if dressed and room_across>=.26:
					# The concrete seat at the column's foot (Kollam, frame 05 of the reference).
					Dressing.column_seat(batch,centre,r if room_across>=SEAT_ACROSS else f,station)
				elif room_across>=SEAT_ACROSS:
					batch.box("metal",centre+Vector3.UP*1.85,Vector3(2.1,.09,.48),Color.WHITE,basis)
					for x in [-.8,.8]: batch.box("metal",centre+r*x+Vector3.UP*1.54,Vector3(.07,.50,.38),Color.WHITE,basis)
				elif room_across>=.26:
					batch.box("metal",centre+Vector3.UP*1.85,Vector3(.48,.09,2.1),Color.WHITE,basis)
					for x in [-.8,.8]: batch.box("metal",centre+f*x+Vector3.UP*1.54,Vector3(.38,.50,.07),Color.WHITE,basis)
	if dressed and tier!="halt":
		# Ceiling fans from the tie beams, in every other bay clear of the hanging boards
		# and screens, up to .9 m behind the column line, in bays clear of the lamps (station_dressing.gd).
		var hung:=shed_hangings(graph,station,face)
		var taken: Array=hung.boards+hung.screens
		var k:=0
		for s: float in shed_bays(graph,station,face):
			k+=1
			if k%2==1 or taken.any(func(x):return absf(float(x)-s)<1.0) or near_bridge(graph,station,road,s,-20,32):continue
			var p:=graph.position_relative(road,s,origin)
			var r:=graph.tangent(road,s,1).cross(Vector3.UP)*side
			Dressing.ceiling_fan(batch,p+r*(lateral+maxf(0.0,minf(.9,(width*2.0 if face.island else width)*.5-.8)))+Vector3.UP*(TIE-.06),s)
	batch.surface("roof").set_uv2(Vector2.ZERO) # later unstyled vertices stay legacy

static func _rise_at(profile: Array,x: float) -> float:
	for j in profile.size()-1:
		var x0: Vector2=profile[j];var x1: Vector2=profile[j+1]
		if x>=x0.x-.001 and x<=x1.x+.001:return lerpf(x0.y,x1.y,(x-x0.x)/maxf(x1.x-x0.x,.001))
	return 0.0

## A roof sheet quad: UV = (metres down the slope, metres along the track) for
## the corrugation and sheet laps; UV2.x = 1 marks a generated shed roof whose
## vertex colour is its paint (station_surface.gdshader kind 2).
static func _sheet(batch,a: Vector3,b: Vector3,c: Vector3,d: Vector3,normal: Vector3,colour: Color,uv: Array) -> void:
	var one:=Vector2(1,0)
	batch.triangle("roof",a,b,c,normal,colour,[uv[0],uv[1],uv[2]],[one,one,one])
	batch.triangle("roof",a,c,d,normal,colour,[uv[0],uv[2],uv[3]],[one,one,one])

static func perimeter(batch,geo,world: RailWorld,station: Dictionary,origin: Vector3) -> void:
	preload("res://game/station_platform_boundary.gd").draw(batch,geo,world,station,origin)

static func has_bridge(station: Dictionary) -> bool:
	# A halt has one only where station_walk_links.gd says so (elsewhere people cross on the
	# level at the platforms' end).
	if preload("res://game/station_walk_links.gd").kind(station)!="bridge":return false
	var offsets: Array[float]=[]
	for face in preload("res://sim/platform_faces.gd").entries(station):
		if face.platform_width<STAIR_FACE:continue
		var offset: float=face.get("offset",0)+face.platform_side*(2.02+face.platform_width*.5)
		var duplicate:=false
		for old: float in offsets:
			if absf(offset-old)<2:duplicate=true
		if not duplicate:offsets.append(offset)
	return offsets.size()>1

## Narrowest drawn face a stair stands on (Varkala's P2 is 1.64 m wide, Murukkampuzha's 1.9).
const STAIR_FACE:=1.6
## The stair: treads of 2 x TREAD, and its rails, posts and roof RAILS further out. Where the
## platform is narrow it is narrower too, so a person passes between it and the coping.
const TREAD:=1.06
const RAILS:=.09
const DECK:=8.2          # the footbridge's floor over the track datum
const DECK_HALF:=1.6
const DECK_END:=1.2      # the deck goes this far past its outermost stairs, under its roof
const STAIR_STEPS:=39
const STAIR_GOING:=.29

## Where across a face its stair stands: {lateral, half} (half a tread's width). Down the middle
## of an island; on a side platform against the rear edge, inside the fence, the way along the
## edge left free.
static func stair_place(width: float,island: bool) -> Dictionary:
	if island:return {lateral=EDGE+width,half=minf(TREAD,width-.55-RAILS)}
	var rear:=.25 if width>=2.6 else .06   # a narrow one has another road behind it, and no fence
	var outer:=clampf((width-.5-rear)*.5,.5,TREAD+RAILS)
	return {lateral=EDGE+width-rear-outer,half=outer-RAILS}

static var _bridge_plans:={}
static var _bridge_lock:=Mutex.new()
## The station footbridge crosses square to the first platform road on ONE line,
## and every stairway lands where that line meets its own platform (on a curve
## the roads' own "middle + 60 m" points lie up to 108 m apart along the track).
## The line is moved, from that road's middle + 60 m, to the nearest place where
## every stair still lands on its platform. Islands get one stair, on the
## midline. Shared with everything that keeps clear of the stairs.
## {p, f, r: on the line (world coordinates); landings: {edge: {s, dir, lateral}}}
static func bridge_plan(graph,station: Dictionary) -> Dictionary:
	var key:=str(graph.get_instance_id())+"/"+str(station.get("code",""))
	# Chunk builders and the crowd's planner call this from worker threads: the
	# cache is read and written under a lock (two writers at once can crash).
	_bridge_lock.lock()
	var known: bool=_bridge_plans.has(key)
	var plan: Dictionary=_bridge_plans[key] if known else {}
	_bridge_lock.unlock()
	if known:return plan
	if has_bridge(station):plan=_plan_bridge(graph,station)
	_bridge_lock.lock()
	_bridge_plans[key]=plan
	_bridge_lock.unlock()
	return plan

static func _plan_bridge(graph,station: Dictionary) -> Dictionary:
	var Bands:=preload("res://game/station_platform_bands.gd")
	var faces:=Bands.faces(station).filter(func(face):return face.platform_width>=STAIR_FACE or (face.island and face.platform_width*2.0>=2.6))
	var road: String=station.platform_tracks[0]
	var middle: float=preload("res://game/station_furniture.gd").middle_of(graph.edges[road])
	var usual: Array=PLACES.get(String(station.get("code","")),preload("res://game/station_walk_links_chennai.gd").PLACES.get(String(station.get("code","")),[60.0,false]))
	for k in 61:
		# 60, 64, 56, 68, 52 ... metres past the middle: nearest valid first.
		var shift: float=usual[0]+(4.0*ceilf(k*.5))*(1.0 if k%2==1 else -1.0)
		var plan:=bridge_at(graph,faces,road,middle+shift,usual[1])
		if not plan.is_empty():return plan if plan.landings.size()>1 else {}
	return {}

## Bridges that stand elsewhere, so that their stairs do not hide a signal from the driver
## (tools/check_station_walk_sight.gd, docs/walking.md): {code: [metres past the middle, its
## stairs run the other way]}.
const PLACES:={"KDU":[-60.0,true],"MQU":[60.0,true],"PTB":[-60.0,false],"WRA":[-10.0,false],"SDN":[-20.0,false],"PGTN":[40.0,true],"CNV":[-10.0,false]}

## The bridge across `road` at `s_ref`, or {} where a stair would not land on its platform.
static func bridge_at(graph,faces: Array,road: String,s_ref: float,turned: bool) -> Dictionary:
	var Bands:=preload("res://game/station_platform_bands.gd")
	var p: Vector3=graph.position(road,s_ref)
	var f: Vector3=graph.tangent(road,s_ref,-1 if turned else 1);f=Vector3(f.x,0,f.z).normalized()
	var landings:={}
	for face: Dictionary in faces:
		if face.island and not face.primary:continue
		var s:=Bands.closest_s(graph,face.edge,p)
		var own: Vector3=graph.tangent(face.edge,s,1)
		var dir:=1.0 if own.dot(f)>=0 else -1.0
		var span:=_span(graph,face.edge)
		# The stair runs 1.6-12.9 m along the track from the landing.
		var lo:=s+dir*-2.0;var hi:=s+dir*14.0
		if minf(lo,hi)<span.x+4 or maxf(lo,hi)>span.y-4:return {}
		var place:=stair_place(face.platform_width,face.island)
		landings[face.edge+"/"+str(int(face.platform_side))]={edge=face.edge,s=s,dir=dir,lateral=place.lateral,half=place.half,side=face.platform_side}
	return {p=p,f=f,r=f.cross(Vector3.UP),landings=landings,windows={}}

static func _span(graph,road: String) -> Vector2:
	return preload("res://game/station_furniture.gd")._span_of(graph.edges[road])

## True when s on `road` lies in the window (from..to metres along the stair's
## run, measured from its landing) that the stairs of the footbridge occupy.
static func near_bridge(graph,station: Dictionary,road: String,s: float,from: float,to: float) -> bool:
	var plan:=bridge_plan(graph,station)
	if plan.is_empty():return false
	if not plan.windows.has(road):
		# Landings on this road, or on its island partner mapped onto it: [s, dir].
		var list:=[]
		for landing in plan.landings.values():
			if landing.edge!=road and not _island_partner_of(station,road,landing.edge):continue
			var s0: float=landing.s
			if landing.edge!=road:s0=preload("res://game/station_platform_bands.gd").closest_s(graph,road,graph.position(landing.edge,landing.s))
			list.append([s0,float(landing.dir)])
		plan.windows[road]=list
	for window: Array in plan.windows[road]:
		var along: float=(s-float(window[0]))*float(window[1])
		if along>from and along<to:return true
	return false

static func _island_partner_of(station: Dictionary,road: String,other: String) -> bool:
	for face in preload("res://game/station_platform_bands.gd").faces(station):
		if face.edge==road and face.island and face.partner==other:return true
	return false

## The footbridge as built, in the frame of `origin`: {f, r (along and across the line), start,
## end (the deck's ends on the crossing line, at track datum), half (of the deck), stairs:
## [{at (the landing on the crossing line, track datum), deck (its height there over `at`), rise,
## steps, half, along (metres from start), edge, side}]} or {}. The drawing below, the roof
## (station_furniture.gd) and the walker's surface (station_walk.gd) all read it.
static func bridge_shape(graph,station: Dictionary,origin: Vector3) -> Dictionary:
	var plan:=bridge_plan(graph,station)
	if plan.is_empty():return {}
	var f: Vector3=plan.f
	var r: Vector3=plan.r
	var line_p: Vector3=plan.p-origin
	var stairs:=[]
	for landing in plan.landings.values():
		var at: Vector3=graph.position_relative(landing.edge,landing.s,origin)
		var own: Vector3=graph.tangent(landing.edge,landing.s,1).cross(Vector3.UP)
		at+=own*float(landing.side)*float(landing.lateral)
		# Onto the crossing line itself, so the deck meets every stair square.
		var across:=(at-line_p).dot(r)
		at=Vector3(line_p.x,at.y,line_p.z)+r*across
		if stairs.any(func(other):return absf((at-other.at).dot(r))<2.0):continue
		stairs.append({at=at,half=landing.half,edge=landing.edge,side=landing.side})
	if stairs.size()<2:return {}
	stairs.sort_custom(func(a,b):return a.at.dot(r)<b.at.dot(r))
	var start: Vector3=stairs[0].at-r*DECK_END;var end: Vector3=stairs[-1].at+r*DECK_END
	var span:=Vector2(end.x-start.x,end.z-start.z).length()
	for stair in stairs:
		stair.along=(stair.at-start).dot(r)
		stair.deck=lerpf(start.y,end.y,stair.along/span)+DECK-stair.at.y
		stair.steps=STAIR_STEPS
		stair.rise=(stair.deck-1.26)/STAIR_STEPS
	return {f=f,r=r,start=start,end=end,half=DECK_HALF,stairs=stairs}

## Where the footbridge's lamps shine from: under the deck's tubes, every second pair, and under
## the two tubes of each stair's roof. Absolute (station_lighting.gd).
static func bridge_lamps(graph,station: Dictionary) -> Array[Vector3]:
	var out: Array[Vector3]=[]
	var shape:=bridge_shape(graph,station,Vector3.ZERO) if has_bridge(station) else {}
	if shape.is_empty():return out
	var pairs:=maxi(1,ceili(shape.start.distance_to(shape.end)/4.5))
	for i in range(0,pairs,2):
		out.append(shape.start.lerp(shape.end,minf(i+1.0,pairs-.5)/pairs if pairs>1 else .5)+Vector3.UP*(DECK+2.45))
	for stair in shape.stairs:
		for t: float in Dressing.STAIR_TUBES:
			out.append(stair.at+shape.f*(1.6+stair.steps*STAIR_GOING*t)+Vector3.UP*(lerpf(stair.deck,1.26,t)+2.3))
	return out

## Lamps under the deck over each platform: no canopy or post stands near the stairs, and the
## platform was dark there for forty metres. Absolute.
static func under_lamps(graph,station: Dictionary) -> Array[Vector3]:
	var out: Array[Vector3]=[]
	var shape:=bridge_shape(graph,station,Vector3.ZERO) if has_bridge(station) else {}
	for stair in shape.get("stairs",[]):out.append(stair.at+Vector3.UP*(float(stair.deck)-.42))
	return out

## A step's tread and riser as one sees them: cement in the platforms' finish, which knows the light under a
## roof (the bounce by day, dry in rain). As bare concrete, twice as dark as cement, the risers were nearly black.
const STEP_STYLE:={id=3.0,tint=Color(.56,.55,.52)}
static func _step_faces(batch,centre: Vector3,f: Vector3,r: Vector3,half: float,top: float,rise: float) -> void:
	var tint:=lin(STEP_STYLE.tint);tint.a=.45   # (eaves_code() of an island, and UV.x far inside: under its roof)
	var uv2:=[Vector2(STEP_STYLE.id,1),Vector2(STEP_STYLE.id,1),Vector2(STEP_STYLE.id,1)]
	var side:=r*half
	for face in [[-.101,top,-.101,top+rise-.012,f],[-.101,top+.004,.15,top+.004,Vector3.UP]]:
		var low: Vector3=centre+f*float(face[0])+Vector3.UP*float(face[1])
		var high: Vector3=centre+f*float(face[2])+Vector3.UP*float(face[3])
		var span:=low.distance_to(high)
		var uv:=[Vector2(50,.03),Vector2(50,half*2+.03),Vector2(50+span,half*2+.03),Vector2(50+span,.03)]
		batch.triangle("platform",low-side,low+side,high+side,face[4],tint,[uv[0],uv[1],uv[2]],uv2)
		batch.triangle("platform",low-side,high+side,high-side,face[4],tint,[uv[0],uv[2],uv[3]],uv2)

static func bridge(batch,world: RailWorld,station: Dictionary,origin: Vector3,root: Node3D=null) -> void:
	var shape:=bridge_shape(world.graph,station,origin)
	if shape.is_empty():return
	var f: Vector3=shape.f
	var r: Vector3=shape.r
	var start: Vector3=shape.start;var end: Vector3=shape.end
	var deck:=DECK
	batch.beam("concrete",start+Vector3.UP*(deck-.16),end+Vector3.UP*(deck-.16),DECK_HALF*2,Color.WHITE,.32)
	# Rain drips off both edges of the deck (game/weather_drip_edges.gd).
	for signum in [-1,1]:
		Drips.add("bridge:"+String(station.code),start+f*signum*1.6+Vector3.UP*(deck-.32)+origin,end+f*signum*1.6+Vector3.UP*(deck-.32)+origin,f*signum,deck-.32-1.26,Drips.EDGE)
	var dressed:=Dressing.on()
	# The sides are open where a stair meets the deck: [from, to] metres from its start.
	var heads:=[]
	for stair in shape.stairs:heads.append(Vector2(stair.along-stair.half-.05,stair.along+stair.half+.05))
	if dressed:Dressing.footbridge_sides(batch,start,end,f,deck,heads)
	else:
		for signum in [-1,1]:
			batch.beam("station_fence",start+f*signum*1.52+Vector3.UP*(deck+1.05),end+f*signum*1.52+Vector3.UP*(deck+1.05),.055)
			for i in range(ceili(start.distance_to(end)/.32)+1):
				var at: Vector3=start.lerp(end,minf(1,i*.32/maxf(.01,start.distance_to(end))))+f*signum*1.52
				batch.box("station_fence",at+Vector3.UP*(deck+.52),Vector3(.026,1.05,.026))
	for stair in shape.stairs:
		var base: Vector3=stair.at
		var top_deck: float=stair.deck
		var half: float=stair.half
		var basis:=Basis.looking_at(f)
		for signum in [-1,1]:
			var column: Vector3=base+r*signum*(half-.18)
			batch.box("metal",column+Vector3.UP*4.55,Vector3(.17,6.6,.17),Color.WHITE,basis)
			batch.box("concrete",column+Vector3.UP*1.38,Vector3(.48,.24,.48),Color.WHITE,basis)
		var steps: int=stair.steps;var rise: float=stair.rise
		for i in steps:
			var top: float=top_deck-(i+1)*rise
			var centre: Vector3=base+f*(1.6+(i+.5)*STAIR_GOING)
			batch.box("concrete",centre+Vector3.UP*(top-.065),Vector3(half*2,.13,.30),Color.WHITE,basis)
			batch.box("concrete",centre-f*.14+Vector3.UP*(top+rise*.5),Vector3(half*2,rise,.07),Color.WHITE,basis)
			if dressed:_step_faces(batch,centre,f,r,half,top,rise)
		if dressed:
			# The platform's lamp under the deck (under_lamps()).
			batch.box(Dressing.UNSHADOWED,base+Vector3.UP*(top_deck-.36),Vector3(.30,.08,1.1),lin(Color(.30,.32,.33)),basis)
			batch.box(Dressing.UNSHADOWED,base+Vector3.UP*(top_deck-.405),Vector3(.24,.012,1.04),Color(.98,.97,.92,0.0),basis)
			Dressing.footbridge_stair(batch,base,f,r,top_deck,steps,half)
			if root!=null:Dressing.fob_board(batch,root,base,f,r,top_deck,steps,half,station)
			continue
		for signum in [-1,1]:
			var top: Vector3=base+f*1.6+r*signum*(half+.04)+Vector3.UP*(top_deck+.98)
			var bottom: Vector3=base+f*(1.6+steps*STAIR_GOING)+r*signum*(half+.04)+Vector3.UP*(1.26+.98)
			batch.beam("station_fence",top,bottom,.06)
			batch.beam("metal",top-Vector3.UP*1.2,bottom-Vector3.UP*1.2,.15,Color.WHITE,.24)
			for i in range(0,steps,3):
				var at:=top.lerp(bottom,float(i)/steps)
				batch.box("station_fence",at-Vector3.UP*.48,Vector3(.04,.96,.04))
