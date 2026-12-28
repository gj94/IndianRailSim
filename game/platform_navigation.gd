extends RefCounted
## Metre-space pedestrian surface matching the geographic platform renderer.
## Position is (distance along the road, distance outward from the track centre).
const RADIUS := .20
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
	var midpoint: float=preload("res://game/station_furniture.gd").middle_of(graph.edges[edge])
	var span:=preload("res://sim/berth_clearance.gd").platform_span(w,road)
	var half: float=(span.y-span.x)*.5
	start=span.x;end=span.y
	var shelter:=48.0 if station.get("through_halt",false) else 180.0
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
			obstacles.append(Rect2(here-.08,centre-.08,.16,.16).grow(RADIUS))
			if posmod(s,36)<12: obstacles.append(Rect2(here-.24,centre-1.05,.48,2.1).grow(RADIUS))
		for s in [(start+end)*.5-maxf(0,half-28),(start+end)*.5+maxf(0,half-28)]:
			for offset in [-2.4,2.4]: obstacles.append(Rect2(s+offset-.07,2.02+width-.57,.14,.14).grow(RADIUS))
		# Footbridge stairs landing on this face or its island.
		var plan: Dictionary=Civil.bridge_plan(graph,station)
		for landing in plan.get("landings",{}).values():
			if landing.edge!=edge and not (island and landing.edge==drawn.partner):continue
			var s0: float=landing.s if landing.edge==edge else Bands.closest_s(graph,edge,graph.position(landing.edge,landing.s))
			var lateral: float=2.02+(width if island else width*.5)
			var a: float=s0-float(landing.dir)*.3;var b: float=s0+float(landing.dir)*12.9
			obstacles.append(Rect2(minf(a,b),lateral-1.15,absf(b-a),2.3).grow(RADIUS))
		if island and not station.get("through_halt",false):
			# Back-to-back benches down the middle (station_furniture).
			var bench_at: float=preload("res://game/station_furniture.gd").bench_lateral(drawn)
			var posts:=preload("res://game/station_lighting.gd").post_positions(Vector2(start,end),midpoint,shelter)
			for k in range(posts.size()-1):
				if k%2==1 or posts[k+1]-posts[k]>40:continue
				var bench: float=(posts[k]+posts[k+1])*.5
				if Civil.near_bridge(graph,station,edge,bench,-20,32):continue
				obstacles.append(Rect2(bench-.9,bench_at-.25,1.8,.5).grow(RADIUS))
				if k%4==0:obstacles.append(Rect2(bench+2.4-.45,bench_at-.22,.9,.44).grow(RADIUS))
		# The open-platform benches and bin pairs of a side platform, the water stand and the
		# tea stall (station_furniture.footprints: where station_furniture draws them).
		for rect: Rect2 in preload("res://game/station_furniture.gd").footprints(graph,station,drawn,not island):
			obstacles.append(rect.grow(RADIUS))
	if station.get("through_halt",false): return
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
	if nominal>=3:
		# Body, serving counter and crate from scenery_props.py:tea_kiosk.
		var kiosk:=Vector2(midpoint-110,2.02+nominal*.6)
		obstacles.append(Rect2(kiosk+Vector2(-1.07,-1.85),Vector2(2.4,3.7)).grow(RADIUS))
		obstacles.append(Rect2(kiosk+Vector2(-1.605,-1.775),Vector2(.57,3.55)).grow(RADIUS))
		obstacles.append(Rect2(kiosk+Vector2(-2.41,-side*1.32-.35),Vector2(.62,.7)).grow(RADIUS))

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

func allowed(position: Vector2) -> bool:
	if edge.is_empty() or position.x<start+RADIUS or position.x>end-RADIUS: return false
	if position.y<2.02+RADIUS or position.y>2.02+width-RADIUS: return false
	return not obstacles.any(func(r):return r.has_point(position))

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
