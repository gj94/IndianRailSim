extends RefCounted
## Metre-space pedestrian surface matching the geographic platform renderer.
## Position is (distance along the road, distance outward from the track centre).
const RADIUS := .20
const Back := preload("res://game/platform_back.gd")
var graph: TrackGraph
var edge := ""
var side := 1.0
var width := 0.0
var start := 0.0
var end := 0.0
var obstacles: Array[Rect2] = []
## Which of `obstacles` are waiting people (index -> true), and whose platform this is: somebody
## who has left home (platform_crowd_moves.gd) is in the way where they are now as well (move()).
var who := {}
## Which of them are the footbridge's stairs (index -> true): station_walk.gd knows those as they
## are, to climb and to walk under.
var stairs := {}
## The floor behind the back edge (platform_back.gd strip()): part of the map, but nobody waits there.
var strip := {}
var code := ""

func _init(w: RailWorld, road: String="",requested_side: int=0) -> void:
	graph=w.graph
	if road.is_empty(): return
	# (A place chosen before the scenery is built: the same people as will stand there.)
	if OS.get_thread_caller_id()==OS.get_main_thread_id():preload("res://game/station_calls.gd").know(w)
	var station:=preload("res://sim/priority_dispatch.gd").station(w,road)
	if station.is_empty(): return
	code=String(station.code)
	var detail: Dictionary=station.get("platform_details",{}).get(road,{})
	if detail.get("platform_width",0)<=0: return
	if requested_side!=0 and not detail.get("platform_sides",[detail.platform_side]).any(func(value):return is_equal_approx(float(value),float(requested_side))):return
	edge=road;side=detail.platform_side if requested_side==0 else requested_side
	# The drawn face (station_platform_bands): an island face reaches its
	# midline; a face cut short by a neighbouring track is narrower than its data.
	var Bands:=preload("res://game/station_platform_bands.gd")
	var Civil:=preload("res://game/station_platform_civil.gd")
	var drawn: Dictionary=Bands.face(station,road,side)
	var nominal: float=detail.platform_width
	width=drawn.get("platform_width",nominal)
	strip=Back.strip(station,road,side)
	var midpoint: float=preload("res://game/station_furniture.gd").middle_of(graph.edges[edge])
	var span:=preload("res://sim/berth_clearance.gd").platform_span(w,road)
	var half: float=(span.y-span.x)*.5
	start=span.x;end=span.y
	var shelter:=48.0 if station.get("through_halt",false) else 180.0
	_measure(Civil,drawn)
	if Bands.usable(drawn):
		# Shelter columns and the benches under them (station_platform_civil.shelters).
		var island: bool=drawn.island
		var owner: String=edge
		if island and not drawn.primary:owner=drawn.partner
		var centre:=2.02+(width if island else width*.5)
		var owner_mid: float=preload("res://game/station_furniture.gd").middle_of(graph.edges[owner])
		for s in range(ceili(owner_mid-shelter),floori(owner_mid+shelter),12):
			if Civil.near_bridge(graph,station,owner,s,-10,22):continue
			var here: float=s if owner==edge else Bands.closest_s(graph,edge,graph.position(owner,s))
			if (here<start-1.0 or here>end+1.0) and Bands.chennai():continue # (the other half may begin sooner: past this road's end every column would come to the same place)
			if (island or drawn.has("cut")) and Civil.no_column(graph,drawn if owner==edge else Bands.face(station,owner,-side),s):continue
			obstacles.append(Rect2(here-.08,centre-.08,.16,.16).grow(RADIUS))
			# The seat round it stands across, on a narrow platform along it, on a strip not at all
			# (station_platform_civil.gd shelters()).
			var room: float=centre-Civil.SEAT_CLEAR
			if posmod(s,36)<12 and room>=Civil.SEAT_ACROSS and centre+1.05<=floor_end(here-.3,here+.3): obstacles.append(Rect2(here-.24,centre-1.05,.48,2.1).grow(RADIUS))
			elif posmod(s,36)<12 and room>=.26: obstacles.append(Rect2(here-1.05,centre-.24,2.1,.48).grow(RADIUS))
		for leg: Vector2 in _board_legs(w,Bands,Civil,station,drawn):obstacles.append(Rect2(leg-Vector2(.07,.07),Vector2(.14,.14)).grow(RADIUS))
		# Footbridge stairs landing on this face or its island.
		var plan: Dictionary=Civil.bridge_plan(graph,station)
		for landing in plan.get("landings",{}).values():
			if landing.edge!=edge and not (island and landing.edge==drawn.partner):continue
			var s0: float=landing.s if landing.edge==edge else Bands.closest_s(graph,edge,graph.position(landing.edge,landing.s))
			var lateral: float=2.02+width if island else float(landing.lateral)
			var stair_half: float=float(landing.half)+Civil.RAILS
			var a: float=s0-float(landing.dir)*.3;var b: float=s0+float(landing.dir)*12.9
			stairs[obstacles.size()]=true
			obstacles.append(Rect2(minf(a,b),lateral-stair_half,absf(b-a),stair_half*2).grow(RADIUS))
		if island and not station.get("through_halt",false):
			# Back-to-back benches down the middle (station_furniture).
			var bench_at: float=preload("res://game/station_furniture.gd").bench_lateral(drawn)
			var posts:=preload("res://game/station_lighting.gd").post_positions(Vector2(start,end),midpoint,shelter)
			for k in range(posts.size()-1):
				if k%2==1 or posts[k+1]-posts[k]>40:continue
				var bench: float=(posts[k]+posts[k+1])*.5
				if Civil.near_bridge(graph,station,edge,bench,-20,32) or preload("res://game/station_furniture.gd").no_bench(graph,drawn,bench):continue
				obstacles.append(Rect2(bench-.9,bench_at-.25,1.8,.5).grow(RADIUS))
				if k%4==0:obstacles.append(Rect2(bench+2.4-.45,bench_at-.22,.9,.44).grow(RADIUS))
		# The open-platform benches and bin pairs of a side platform, the water stand and the
		# tea stall (station_furniture.footprints: where station_furniture draws them).
		for rect: Rect2 in preload("res://game/station_furniture.gd").footprints(graph,station,drawn,not island):
			obstacles.append(rect.grow(RADIUS))
	if station.get("through_halt",false):
		_kit(w,station,drawn)
		return
	# The rendered waiting crowd and its luggage (platform_crowd_plan.gd). Two
	# roads drawn as the very same surface are planned under the first one.
	var crowd: Dictionary=preload("res://game/platform_crowd_plan.gd").plan(graph,station)
	var mine: Array=crowd.get(edge,[]) if is_equal_approx(side,float(detail.platform_side)) else []
	if mine.is_empty() and Bands.usable(drawn):
		var here:=point(Vector2(midpoint,2.02+width*.5))
		for other in crowd:
			var od: Dictionary=Bands.face(station,other)
			var om: float=Bands.closest_s(graph,other,here)
			var there:=graph.position(other,om)+graph.tangent(other,om,1).cross(Vector3.UP)*float(od.platform_side)*(2.02+float(od.platform_width)*.5)+Vector3.UP*1.26
			if here.distance_to(there)<1.0:mine=_mirror(crowd[other],od.platform_width,width);break
	for item in mine:
		var lateral: float=2.02+width*.5+item.across
		who[obstacles.size()]=true
		obstacles.append(Rect2(item.s-.2,lateral-.2,.4,.4).grow(RADIUS))
		for bag in item.bags:
			obstacles.append(Rect2(bag.s-bag.size.x*.5,2.02+width*.5+bag.across-bag.size.z*.5,bag.size.x,bag.size.z).grow(RADIUS))
	# (Drawn only on a platform this wide, on the road's first side: geographic_railway_chunk.gd.)
	if nominal>=4.4 and is_equal_approx(side,float(detail.platform_side)):
		# Body, serving counter and crate from scenery_props.py:tea_kiosk.
		var kiosk:=Vector2(midpoint-110,2.02+nominal*.6)
		obstacles.append(Rect2(kiosk+Vector2(-1.07,-1.85),Vector2(2.4,3.7)).grow(RADIUS))
		obstacles.append(Rect2(kiosk+Vector2(-1.605,-1.775),Vector2(.57,3.55)).grow(RADIUS))
		obstacles.append(Rect2(kiosk+Vector2(-2.41,-side*1.32-.35),Vector2(.62,.7)).grow(RADIUS))
	_kit(w,station,drawn)
	_sort_obstacles() # (here, on the thread that makes it: others may ask at once)

## The platform's things (station_life_kit.gd), which are put where the map is still free: always the last.
func _kit(w: RailWorld,station: Dictionary,drawn: Dictionary) -> void:
	for post: Array in strip.get("posts",[]):obstacles.append(Rect2(post[0]-.3,post[1]-.3,.6,.6).grow(RADIUS))   # masts in the strip behind
	for rect: Rect2 in preload("res://game/station_life_kit.gd").footprints(w,station,drawn,self):obstacles.append(rect.grow(RADIUS))

## The legs of the yellow nameboards as they are drawn (geographic_railway_chunk.gd nameboards(), which is too slow to
## ask here): in the middle of the face near each end; the two faces of an island share one board, half way between
## the two places, or have one each where these are far apart (one half begins further along than the other), and then
## both stand on the common floor. Where that leaves no way past, on a strip between two tracks, one walks by all the same.
const BOARD_PAST:=.25
func _board_legs(w: RailWorld,Bands,Civil,station: Dictionary,drawn: Dictionary) -> Array[Vector2]:
	if not Bands.chennai():return _board_legs_before(w,Bands,Civil,drawn)
	var out: Array[Vector2]=[]
	var boards:=[]
	var ends:=func(road: String,which: float,wide: float) -> Array:
		var span: Vector2=preload("res://sim/berth_clearance.gd").platform_span(w,road);var off:=maxf(0,(span.y-span.x)*.5-28);var got:=[]
		for s: float in [(span.x+span.y)*.5-off,(span.x+span.y)*.5+off]:
			var f:=graph.tangent(road,s,1)
			got.append([graph.position(road,s)+f.cross(Vector3.UP)*which*(2.02+wide*.5),f]) # (each square to its road)
		return got
	boards=ends.call(edge,side,width)
	if drawn.get("island",false) and not str(drawn.get("partner","")).is_empty():
		var other: Dictionary=Bands.face(station,drawn.partner,-side)
		var theirs: Array=[] if other.is_empty() else ends.call(drawn.partner,float(other.platform_side),float(other.platform_width))
		# (A shared one stands square to the road that station_platform_bands.gd names first.)
		var first:=true
		for face: Dictionary in Bands.faces(station):
			if face.edge==edge and is_equal_approx(float(face.platform_side),side):break
			if face.edge==drawn.partner and is_equal_approx(float(face.platform_side),-side):first=false;break
		for board: Array in theirs:
			var twin:=-1
			for i in boards.size():
				if Vector2(boards[i][0].x-board[0].x,boards[i][0].z-board[0].z).length()<14.0:twin=i;break
			if twin<0:boards.append(board)
			else:boards[twin]=[(boards[twin][0]+board[0])*.5,boards[twin][1] if first else board[1]]
	for one: Array in boards:
		var p: Vector3=one[0];var board: Vector3=one[1]
		var at: float=Bands.closest_s(graph,edge,p)
		var along:=graph.tangent(edge,at,1);var right:=along.cross(Vector3.UP)*side
		var across: float=(p-graph.position(edge,at)).dot(right)
		for offset: float in [-2.4,2.4]:
			var s:=at+board.dot(along)*offset;var y:=across+board.dot(right)*offset
			if s<start or s>end:continue
			if minf(y-2.02,(floor_end(s,s)-2.02)-(y-2.02))-.07-RADIUS*2.0<BOARD_PAST:continue
			out.append(Vector2(s,y))
	return out

## The same as it was, without the railway into Chennai: a board shared by the halves of an island square to this road, and none that
## stands on the other half alone.
func _board_legs_before(w: RailWorld,Bands,Civil,drawn: Dictionary) -> Array[Vector2]:
	var out: Array[Vector2]=[]
	var others:=[]
	var island: bool=drawn.get("island",false) and not str(drawn.get("partner","")).is_empty()
	if island:
		var span:=preload("res://sim/berth_clearance.gd").platform_span(w,drawn.partner);var reach:=maxf(0,(span.y-span.x)*.5-28)
		for s: float in [(span.x+span.y)*.5-reach,(span.x+span.y)*.5+reach]:others.append(Bands.closest_s(graph,edge,graph.position(drawn.partner,s)))
	var off:=maxf(0,(end-start)*.5-28)
	for s: float in [(start+end)*.5-off,(start+end)*.5+off]:
		var at:=s;var across:=2.02+width*.5
		for other: float in others:
			if absf(other-s)>=14.0:continue
			at=(s+other)*.5;across=2.02+Civil.width_at(graph,drawn,at,at);break
		for offset: float in [-2.4,2.4]:
			if minf(across-2.02,(floor_end(at+offset,at+offset)-2.02)-(across-2.02))-.07-RADIUS*2.0<BOARD_PAST:continue
			out.append(Vector2(at+offset,across))
	return out

## Where the floor ends across an island that its two roads squeeze (station_platform_civil.gd reach()), every
## STEP metres (INF: wide enough); empty where it is never narrower than this face alone.
const STEP:=2.0
var _floor:=PackedFloat32Array()
func _measure(Civil,drawn: Dictionary) -> void:
	if not drawn.get("island",false) and not drawn.has("cut"):return
	# (Roads close in slowly, by some 3 cm a metre at the most: a look every 16 m tells where it can be narrow at all, and
	# only there it is measured. All of every island was 10 ms a face, and a face may be asked for when a train comes in.)
	const LOOK:=8   # of STEPs
	var got:=PackedFloat32Array();got.resize(ceili((end-start)/STEP)+1);got.fill(INF)
	var short:=false;var before:=false
	for k in range(0,got.size()+LOOK-1,LOOK):
		var at:=minf(start+k*STEP,end)
		var near: bool=Civil.reach(graph,drawn,at,at)<2.02+width+1.0
		if near or before:
			for i in range(maxi(k-LOOK,0),mini(k+1,got.size())):
				if got[i]!=INF:continue
				var here:=minf(start+i*STEP,end)
				got[i]=Civil.reach(graph,drawn,here,here)
				if got[i]<2.02+width:short=true
		before=near
	if short:_floor=got

func floor_end(from: float,to: float) -> float:
	if _floor.is_empty():return INF
	var out:=INF
	for i in range(clampi(floori((from-start)/STEP),0,_floor.size()-1),clampi(ceili((to-start)/STEP),0,_floor.size()-1)+1):out=minf(out,_floor[i])
	return out

## `allowed`, and nobody who has left home is standing there just now. (`allowed` itself knows only
## the homes, whatever the weather: a saved place must be as good when it is loaded.)
func clear(position: Vector2) -> bool:
	return allowed(position) and not preload("res://game/platform_crowd_moves.gd").in_the_way(code,edge,position)

## Items planned from the other face of an island: across flips sign.
static func _mirror(items: Array,_planned_width: float,_width: float) -> Array:
	var out:=[]
	for item in items:
		var copy: Dictionary=item.duplicate(true);copy.across=-item.across
		for bag in copy.bags:bag.across=-bag.across
		out.append(copy)
	return out

func point(position: Vector2,origin: Vector3=Vector3.ZERO) -> Vector3:
	var right:=graph.tangent(edge,position.x,1).cross(Vector3.UP)
	return graph.position_relative(edge,position.x,origin)+right*side*position.y+Vector3.UP*1.26

## The nearest place to `p` where one may stand, no further than `reach`; else `p`. (A platform's
## furniture and stairs are sometimes corrected, and a saved game may stand where one now is.)
func nearest_allowed(p: Vector2,reach: float=6.0) -> Vector2:
	if allowed(p):return p
	for ring in range(1,ceili(reach/.25)+1):
		for k in ring*5:
			var q:=p+Vector2.from_angle(TAU*k/(ring*5))*ring*.25
			if allowed(q):return q
	return p

func allowed(position: Vector2) -> bool:
	if edge.is_empty() or position.x<start+RADIUS or position.x>end-RADIUS: return false
	if position.y<2.02+RADIUS or position.y>2.02+width-RADIUS+behind(position.x): return false
	if not _floor.is_empty() and position.y>floor_end(position.x,position.x)-RADIUS:return false
	if _sorted!=obstacles.size():_sort_obstacles()
	for rect: Rect2 in _by_place.get(floori(position.x/CELL),NONE):
		if rect.has_point(position):return false
	return true

## The obstacles by the two metres of platform they reach into: a big station has hundreds, and
## whoever walks asks several times a frame. Only added to, as `obstacles` is (also while it is
## still being filled).
const CELL:=2.0
const NONE:=[]
var _by_place:={}
var _sorted:=0
func _sort_obstacles() -> void:
	for i in range(_sorted,obstacles.size()):
		var rect:=obstacles[i]
		for cell in range(floori(rect.position.x/CELL),floori(rect.end.x/CELL)+1):
			if not _by_place.has(cell):_by_place[cell]=[]
			_by_place[cell].append(rect)
	_sorted=obstacles.size()

## How much farther back than `width` one may go at s: the strip behind the platform (platform_back.gd), its
## fence measured a body's width to either side, for where it runs aslant.
func behind(s: float) -> float:
	return 0.0 if strip.is_empty() else minf(Back.deep(strip,s),minf(Back.deep(strip,s-RADIUS),Back.deep(strip,s+RADIUS)))

func landing(s: float) -> Dictionary:
	for lateral in [2.6,2.9,3.2]:
		for offset in [0.0,.3,-.3,.6,-.6]:
			var p:=Vector2(s+offset,lateral)
			if allowed(p): return {point=p}
	return {}

func move(position: Vector2,displacement: Vector2) -> Vector2:
	var count:=maxi(1,ceili(displacement.length()/.08))
	var step:=displacement/float(count)
	var p:=position
	for i in count:
		# (Somebody has walked up to where one stands: one may walk away.)
		var ok:=clear if clear(p) else allowed
		if ok.call(p+step): p+=step
		else:
			if ok.call(p+Vector2(step.x,0)):p.x+=step.x
			if ok.call(p+Vector2(0,step.y)):p.y+=step.y
	return p
