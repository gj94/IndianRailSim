extends RefCounted
## Road traffic on the mapped roads around the camera (game/geographic_road_traffic.gd
## steps it on a worker thread; tests/test_road_traffic.gd headless). Pure logic: lanes
## from game/road_traffic_lanes.gd, vehicles following each other (intelligent driver
## model), keeping left, yielding at junctions, stopping at level crossings from the
## warning until the barriers are up again, and never entering a crossing they cannot
## leave. It writes the MultiMesh buffers the node uploads; it never reads or changes
## the railway (crossing states come in from game/level_crossing_view.gd).
const Vehicles := preload("res://game/road_vehicles.gd")
const Lanes := preload("res://game/road_traffic_lanes.gd")
## Road life (docs/road-life.md): cyclists and people on foot at the road's edge, the queue
## standing at a closed crossing when the camera comes, two-wheelers filtering to its front,
## the gateman. All of it behind RoadLife.enabled (TRAIN_GAME_NO_ROAD_LIFE=1 turns it off).
const RoadLife := preload("res://game/road_life.gd")
const Figures := preload("res://game/passenger_figures.gd")

## Traffic lives within RADIUS of the camera; lanes are kept for tiles within LANE_REACH.
const RADIUS := 720.0
const LANE_REACH := 1000.0
const DROP_REACH := 1500.0
## Free speed (m/s) and vehicles per km in each direction at the busiest hour ("Busy"),
## by road class (road_traffic_lanes.gd CLASSES: national highway .. village lane).
const SPEEDS := [15.5,13.5,11.5,9.5,7.0]
const DENSITY := [34.0,24.0,15.0,8.0,3.5]
## More per km in a town's core (kerala_towns.gd intensity 1), where even the lanes are busy.
const TOWN_EXTRA := [0.0,6.0,8.0,10.0,10.0]
## At most this many vehicles round the camera (Busy; Light half), whatever the roads.
const MOST := 420
## The mix by road class, weights in Vehicles.ORDER order: hatchback, sedan, MPV, auto,
## motorcycle, scooter, KSRTC bus, private bus, lorry, mini-truck, bicycle (road life).
const MIX := [
	[17.0,9.0,12.0,6.0,14.0,10.0,6.0,4.0,14.0,8.0,1.0,0.0],
	[16.0,8.0,9.0,11.0,15.0,13.0,4.0,7.0,7.0,8.0,3.0,0.0],
	[15.0,6.0,8.0,13.0,17.0,15.0,3.0,7.0,5.0,8.0,4.0,0.0],
	[15.0,4.0,6.0,15.0,20.0,18.0,.5,3.0,2.0,7.0,5.0,0.0],
	[14.0,3.0,5.0,14.0,25.0,27.0,0.0,0.0,0.0,6.0,5.0,0.0]]
## Traffic by the hour (railway clock), 1 = the morning and evening peaks.
const HOURLY := [.10,.07,.06,.06,.10,.22,.48,.80,1.0,.95,.82,.78,.80,.78,.78,.82,.90,1.0,.98,.82,.62,.45,.30,.17]
## Personal speed (m/s) by kind relative to the road's, how far each is drawn in detail and at all.
const KIND_SPEED := [1.0,1.05,1.05,.75,1.05,.90,.95,1.05,.80,.85,.4,0.0]
const NEAR_LOD := [110.0,110.0,120.0,100.0,80.0,80.0,170.0,170.0,170.0,110.0,70.0,60.0]
const DRAW := [620.0,620.0,650.0,480.0,360.0,340.0,720.0,720.0,720.0,560.0,300.0,240.0]
const STRIDE := 16
const GLOW_STRIDE := 16
const GLOW_REACH := 900.0
const POOL_REACH := 260.0
## Wet roads (docs/wet-weather.md "Roads"): spray behind moving vehicles within SPRAY_REACH,
## lamps' reflections in the wet road within STREAK_REACH.
const SPRAY_REACH := 220.0
## Spray cards behind vehicles: off until someone has seen them look right at speed, by day
## and at night (9 Dec 2026: no picture of a vehicle at speed on a wet road yet).
const SPRAY := false
const STREAK_REACH := 320.0
const STOP_GAP := 2.0       # metres behind a stopped vehicle (two-wheelers 1.2)
const HEADWAY := 1.1        # seconds (Kerala traffic follows close)
const COMFORT := 2.4        # m/s^2 braking the drivers like
const HARD := 7.0           # the most a driver brakes
const REACTION := 1.2       # seconds after a barrier is up before the first moves off
const IMPATIENCE := 14.0    # seconds a side-road driver waits for a gap before pushing out

class Lane:
	var id:=0
	var tile:=Vector2i.ZERO
	var ox:=0.0
	var oz:=0.0
	var pts:=PackedVector3Array()
	var cum:=PackedFloat64Array()
	var caps:=PackedFloat32Array()
	var length:=0.0
	var from:=Vector2i.ZERO
	var to:=Vector2i.ZERO
	var to_junction:=false
	var cls:=4
	var width:=3.6
	var speed:=7.0
	var density:=.003
	var town:=0.0
	var tamil:=false
	var heavy_ok:=false
	var major:=false
	var stops:=[]
	var cars:=[]
	var reverse: Lane
	var centre:=Vector2.ZERO
	var reach:=0.0
	var gone:=false
	var walk:=false         # on the ground all along: people may walk its verge (road life)
	var halts:=[]           # bus stops and parked vehicles along it (road life): [{s, ...}]
	var seeded:=0           # the closure (crossing entry's serial) its queue was last seeded for
	var parks:=[]           # what stands parked along it (road life): [[kind or -1, figure, Basis, place from the anchor, Car or custom]]
	var zones:=[]           # where traffic goes round something parked: [{s0, s1, free}]
	var walk_zones:=[]      # where people on foot go round it: [[s0, s1, side, two files]]
	var verge:=PackedFloat32Array()   # the ground's height beside the road at each point (road life; empty: as the road)

class Car:
	var kind:=0
	var lane: Lane
	var s:=0.0
	var v:=0.0
	var want:=10.0
	var length:=4.0
	var accel:=1.5
	var next: Lane
	var conn:=0.0
	var c0:=Vector3.ZERO
	var c1:=Vector3.ZERO
	var c2:=Vector3.ZERO
	var paint:=Color.WHITE
	var accent:=0
	var braking:=false
	var side:=0.0
	var idx:=0
	var x:=0.0
	var z:=0.0
	var waited:=0.0
	var turn_back:=false
	# Road life (docs/road-life.md).
	var side_to:=0.0        # where it rides when nothing holds it aside; `side` eases to it
	var slot:=0.0           # where it stands across the road while `held` in a crossing's queue
	var held:=false
	var edge:=false         # a cyclist or someone on foot: at the road's edge, unseen by vehicles
	var figure:=-1          # someone on foot: index in RoadLife.FIGURES
	var seed:=0.0
	var gait:=0.0           # gait cycles walked (the people shader's phase)
	var acc:=0.0
	var halt_done:=-1.0     # the stop (lane id * 4096 + its index) a bus last called at
	var halt_until:=-1.0
	var swerved:=false      # going round something parked

var lanes:=[]
var tiles:={}           # key -> [Lane]
var asked:={}           # key -> true (asked for, not yet delivered)
var out_of:={}          # node key -> [Lane] leaving it
var junctions:={}       # node key -> {major_until, owner, owner_until}
var cars:=[]
var crossing_state:={}  # id -> {state, down, open_since}
var rng:=RandomNumberGenerator.new()
var time:=0.0
var _tick:=0.0
var _next_id:=0
var _inbox:=[]
var _inbox_lock:=Mutex.new()
var results:={}         # key -> lanes as built (kept for a revisit)
var result_order:=[]
var tile_keys:={}       # the map's tiles (geographic_data.gd tile_keys); empty: every key asked
var warmed:=false
## Lanes and vehicles are kept relative to this anchor (absolute metres, doubles), so
## their float positions stay exact; it moves only with a jump of tens of kilometres.
var anchor_x:=0.0
var anchor_z:=0.0
var anchored:=false

# Inputs, set before each step (geographic_road_traffic.gd).
var camera:=Vector2.ZERO            # absolute plan
var camera_y:=0.0
var forward:=Vector2(0,-1)
var origin_x:=0.0
var origin_z:=0.0
var hour:=12.0
var night:=0.0
var amount:=1.0                     # 1 Busy, .5 Light
## The road's water (WeatherGround.at() per vehicle, game/weather_ground.gd): from the traffic's
## frame to the scene's (add to a vehicle's place); `wet_any` false skips it all (dry weather).
var wet_any:=false
var raining:=false                  # rain falling at the camera (road life: fewer people out)
## How far spray is drawn, as a share of SPRAY_REACH (the graphics preset: WeatherGround.detail).
var spray_scale:=1.0
var scene_offset:=Vector2.ZERO
var wanted:=[]                      # tiles to build, read after a step
var occupied:=[]                    # crossings with a vehicle between their barriers

# Outputs.
var buffers:=[]                     # per kind: [near, near_count, far, far_count]
var glow:=PackedFloat32Array()
var glow_count:=0
var pools:=PackedFloat32Array()
var pool_count:=0
var spray:=PackedFloat32Array()
var spray_count:=0
var mirrors:=[]                     # near vehicles for a wet road to mirror: [centre, frame, kind, speed]
var streaks:=PackedFloat32Array()
var streak_count:=0
var out_origin:=Vector2.ZERO
var step_usec:=0
# Road life's outputs: per figure [middle detail, count, low detail, count] (transform and the
# people shader's custom data), the gatemen's flags (transform, colour), their lamps at night.
var people:=[]
var flags:=PackedFloat32Array()
var flag_count:=0
## Whether the glow, pool, spray, streak and flag buffers are the very ones of the step before.
var same:=[false,false,false,false,false]
var _lamp_rows:=[]
var gate_lanes:=[]                  # [lane, stop] of each crossing's approach the gateman stands by
var halt_lanes:=[]                  # lanes with a bus stop
var park_lanes:=[]                  # lanes with something parked along them
## Each figure's pose (game/passenger_figures.gd figure().pose) and where the gateman's raised
## hand is (hold_point()), from the main thread before the first step; tests leave them.
var figure_poses:=[]
var gate_hand:=Vector3(.24,1.32,-.26)

func _init(seed_value: int=20261206) -> void:
	rng.seed=seed_value
	for k in Vehicles.ORDER.size():buffers.append([PackedFloat32Array(),0,PackedFloat32Array(),0])
	for k in RoadLife.FIGURES.size():people.append([PackedFloat32Array(),0,PackedFloat32Array(),0]);figure_poses.append(Transform3D.IDENTITY)

## A tile's lanes from game/road_traffic_lanes.gd (any thread).
func deliver(key: Vector2i,result: Dictionary) -> void:
	_inbox_lock.lock();_inbox.append([key,result]);_inbox_lock.unlock()

## The crossings' states: id -> [state, down (0..1, or -1 when its barriers are not built)].
func set_crossings(states: Dictionary) -> void:
	for id: String in states:
		var row: Array=states[id]
		var entry: Dictionary=crossing_state.get(id,{state=0,down=0.0,open_since=-100.0,closed_since=-100.0,serial=0,shut_since=-100.0})
		var state: int=row[0];var down: float=row[1]
		# Road life: each closure is numbered (its queue is seeded once), and timed for the gateman's flag.
		if state!=0 and int(entry.state)==0:entry.serial=int(entry.get("serial",0))+1;entry.shut_since=time
		if DEBUG_LIFE and state!=int(entry.state):print("ROADLIFE gate %s state %d -> %d at %.1f s (warmed %s at %.1f)" % [id,int(entry.state),state,time,warmed,_warmed_at])
		# Barriers nobody has built yet move as built ones do (about a second).
		if down<0.0:
			var shut: bool=state==2
			if shut and int(entry.state)!=2:entry.closed_since=time
			down=clampf((time-float(entry.closed_since))/1.2,0.0,1.0) if shut else maxf(0.0,float(entry.down)-.2)
		if state==0 and down<.03 and (int(entry.state)!=0 or float(entry.down)>=.03):entry.open_since=time
		entry.state=state;entry.down=down
		crossing_state[id]=entry

## Whether vehicles may enter crossing `id` now.
func crossing_open(id: String) -> bool:
	if not crossing_state.has(id):return true
	var entry: Dictionary=crossing_state[id]
	return int(entry.state)==0 and float(entry.down)<.03 and time-float(entry.open_since)>=REACTION

## One step: take delivered lanes, move every vehicle `dt` seconds, keep the numbers up
## round the camera, and write the buffers.
func step(dt: float) -> void:
	var began:=Time.get_ticks_usec()
	if not anchored or absf(camera.x-anchor_x)>20000.0 or absf(camera.y-anchor_z)>20000.0:_anchor()
	_absorb()
	_ask()
	# Road life: while a journey loads, the map's tiles become known a few at a time, and the
	# roads were filled when the first had their lanes: filled again once the rest have come
	# (within a quarter minute of the first fill; the loading screen waits for it).
	if RoadLife.enabled and warmed and asked.is_empty() and lanes.size()>_warm_lanes*1.3+8 and Time.get_ticks_msec()-_warmed_msec<15000:clear_cars()
	if not warmed and not lanes.is_empty() and asked.is_empty():
		warm(30.0)
	if dt>0.0:
		# At most a quarter second of driving at a time (the node steps ten times a second
		# with road life, and more traffic time each when the game runs fast).
		var left:=dt
		while left>1e-6:
			var h:=minf(left,.25)
			_move(h);left-=h
		_tick+=dt
	if _tick>=.5:
		_tick=0.0
		_cull()
		_populate(12,true)
		if RoadLife.enabled and warmed:
			_seed_queues(true)
			_populate_walkers(8,true)
	write()
	step_usec=Time.get_ticks_usec()-began

## Fills the roads and runs them a while (queues at closed crossings form), behind the
## loading screen or after a jump.
func warm(seconds: float) -> void:
	warmed=true
	_populate(4000,false)
	if RoadLife.enabled:
		_positions()
		_seed_queues(false)
		_populate_walkers(400,false)
	var t:=0.0
	while t<seconds:
		_move(.25);t+=.25
		if fmod(t,2.0)<.25:_positions();_cull();_populate(200,false)
	_positions()
	_warmed_at=time;_warmed_msec=Time.get_ticks_msec();_warm_lanes=lanes.size()

## Everything forgotten (a jump of the camera or the clock): fill again.
func clear_cars() -> void:
	for lane: Lane in lanes:lane.cars.clear();lane.seeded=0
	cars.clear();junctions.clear()
	warmed=false

## Breaks the lanes' and vehicles' references to each other (they are reference counted).
func dispose() -> void:
	for car: Car in cars:car.lane=null;car.next=null
	for lane: Lane in lanes:lane.cars.clear();lane.reverse=null
	cars.clear();lanes.clear();tiles.clear();out_of.clear();junctions.clear();gate_lanes.clear();halt_lanes.clear();park_lanes.clear()

## Everything dropped and the anchor moved to the camera (first step, or a long jump).
func _anchor() -> void:
	for key: Vector2i in tiles.keys():remove_tile(key)
	clear_cars()
	anchor_x=floorf(camera.x/1024.0)*1024.0;anchor_z=floorf(camera.y/1024.0)*1024.0
	anchored=true

## Each vehicle's absolute place (for culling between pictures).
func _positions() -> void:
	for car: Car in cars:
		if car.lane==null:continue
		var p:=_path_point(car,car.s-car.length*.5)
		car.x=p.x+anchor_x;car.z=p.z+anchor_z

func _absorb() -> void:
	_inbox_lock.lock()
	var items:=_inbox;_inbox=[]
	_inbox_lock.unlock()
	for item in items:add_tile(item[0],item[1])

func add_tile(key: Vector2i,result: Dictionary) -> void:
	asked.erase(key)
	if not results.has(key):
		results[key]=result;result_order.append(key)
		while result_order.size()>48:results.erase(result_order.pop_front())
	if tiles.has(key):return
	var made:=[]
	var ox:=key.x*Lanes.TILE;var oz:=key.y*Lanes.TILE
	for piece: Dictionary in result.get("pieces",[]):
		var pair:=[]
		for data: Dictionary in piece.lanes:
			var pts: PackedVector3Array=data.pts
			if pts.size()<2:continue
			var lane:=Lane.new()
			lane.id=_next_id;_next_id+=1
			lane.tile=key;lane.ox=ox-anchor_x;lane.oz=oz-anchor_z
			lane.pts=pts;lane.caps=data.caps
			lane.cum=PackedFloat64Array();lane.cum.resize(pts.size())
			var total:=0.0
			for i in range(1,pts.size()):
				total+=Vector2(pts[i].x-pts[i-1].x,pts[i].z-pts[i-1].z).length();lane.cum[i]=total
			if total<1.0:continue
			lane.length=total
			lane.from=data.from;lane.to=data.to;lane.to_junction=data.to_junction
			lane.cls=piece.cls;lane.width=piece.width;lane.town=piece.town;lane.tamil=piece.tamil
			lane.speed=SPEEDS[lane.cls]*(1.0-.25*lane.town)
			lane.density=(DENSITY[lane.cls]*(.8+.6*lane.town)+TOWN_EXTRA[lane.cls]*lane.town)/1000.0
			lane.heavy_ok=lane.width>=5.0 and lane.cls<=3
			lane.stops=data.get("stops",[])
			lane.walk=bool(data.get("walk",false))
			lane.verge=data.get("verge",PackedFloat32Array())
			# Bus stops (road life): each with its own state (who waits, the bus calling).
			for h: Dictionary in data.get("halts",[]):
				lane.halts.append({id=lane.id*8+lane.halts.size(),s=float(h.s),n=int(h.n),seed=int(h.seed),here=-1,bus_from=-100.0,bus_until=-100.0,door_s=0.0,door_side=0.0})
			if not lane.halts.is_empty():halt_lanes.append(lane)
			if RoadLife.enabled and data.has("parks") and not (data.parks as Array).is_empty():
				_park(lane,data.parks);lane.zones=data.get("zones",[]);park_lanes.append(lane)
			var mid: Vector3=pts[pts.size()/2]
			lane.centre=Vector2(ox+mid.x,oz+mid.z)
			lane.reach=total*.5+5.0
			pair.append(lane)
			made.append(lane)
			if not out_of.has(lane.from):out_of[lane.from]=[]
			out_of[lane.from].append(lane)
		if pair.size()==2:pair[0].reverse=pair[1];pair[1].reverse=pair[0]
		for lane: Lane in pair:
			for st: Dictionary in lane.stops:
				if st.get("with_road",false):gate_lanes.append([lane,st])
	tiles[key]=made
	lanes.append_array(made)
	_rank_nodes(made)

## Which lanes enter their junction as the major road: the two pieces of the best class
## through a node, when there are exactly two; otherwise every arrival gives way in turn.
func _rank_nodes(made: Array) -> void:
	var nodes:={}
	for lane: Lane in made:nodes[lane.to]=true;nodes[lane.from]=true
	for node: Vector2i in nodes:
		var arriving:=[]
		for lane: Lane in out_of.get(node,[]):
			if lane.reverse!=null:arriving.append(lane.reverse)
		var best:=9;var count:=0
		for lane: Lane in arriving:best=mini(best,lane.cls)
		for lane: Lane in arriving:if lane.cls==best:count+=1
		for lane: Lane in arriving:lane.major=count==2 and lane.cls==best

func remove_tile(key: Vector2i) -> void:
	if not tiles.has(key):return
	for lane: Lane in tiles[key]:
		lane.gone=true
		for car: Car in lane.cars:car.lane=null
		lane.cars.clear()
		var list: Array=out_of.get(lane.from,[])
		list.erase(lane)
		if list.is_empty():out_of.erase(lane.from)
	tiles.erase(key)
	lanes=lanes.filter(func(l):return not l.gone)
	gate_lanes=gate_lanes.filter(func(g):return not g[0].gone)
	halt_lanes=halt_lanes.filter(func(l):return not l.gone)
	park_lanes=park_lanes.filter(func(l):return not l.gone)
	cars=cars.filter(func(c):return c.lane!=null and not c.lane.gone and (c.next==null or not c.next.gone))
	for car: Car in cars:
		if car.next!=null and car.next.gone:car.next=null

## Tiles wanted round the camera; tiles far away dropped.
func _ask() -> void:
	wanted=[]
	var cell:=Vector2i(floori(camera.x/Lanes.TILE),floori(camera.y/Lanes.TILE))
	var span:=ceili(LANE_REACH/Lanes.TILE)
	for x in range(cell.x-span,cell.x+span+1):
		for z in range(cell.y-span,cell.y+span+1):
			var key:=Vector2i(x,z)
			if tiles.has(key) or asked.has(key):continue
			if not tile_keys.is_empty() and not tile_keys.has(key):continue
			var rect:=Rect2(x*Lanes.TILE,z*Lanes.TILE,Lanes.TILE,Lanes.TILE)
			var nearest:=Vector2(clampf(camera.x,rect.position.x,rect.end.x),clampf(camera.y,rect.position.y,rect.end.y))
			if nearest.distance_to(camera)>LANE_REACH:continue
			if results.has(key):add_tile(key,results[key]);continue
			asked[key]=true;wanted.append(key)
	for key: Vector2i in tiles.keys():
		var rect:=Rect2(key.x*Lanes.TILE,key.y*Lanes.TILE,Lanes.TILE,Lanes.TILE)
		var nearest:=Vector2(clampf(camera.x,rect.position.x,rect.end.x),clampf(camera.y,rect.position.y,rect.end.y))
		if nearest.distance_to(camera)>DROP_REACH:remove_tile(key)
	wanted.sort_custom(func(a,b):return (Vector2(a)*Lanes.TILE).distance_squared_to(camera)<(Vector2(b)*Lanes.TILE).distance_squared_to(camera))

## Point at `s` along a lane (x, z from the anchor; height in y), extended past its ends
## along the end segments.
static func lane_point(lane: Lane,s: float) -> Vector3:
	var i:=_index(lane,s,0)
	var a: Vector3=lane.pts[i];var b: Vector3=lane.pts[i+1]
	var span: float=lane.cum[i+1]-lane.cum[i]
	var t: float=(s-lane.cum[i])/span if span>1e-6 else 0.0
	var p:=a.lerp(b,t)
	return Vector3(lane.ox+p.x,p.y,lane.oz+p.z)

## Index of the segment holding `s` (searching from `from`).
static func _index(lane: Lane,s: float,from: int) -> int:
	var n:=lane.pts.size()
	var i:=clampi(from,0,n-2)
	while i<n-2 and lane.cum[i+1]<s:i+=1
	while i>0 and lane.cum[i]>s:i-=1
	return i

func _move(dt: float) -> void:
	time+=dt
	var active:={}
	for car: Car in cars:
		if car.lane!=null:active[car.lane]=true
	for lane: Lane in active:
		var list: Array=lane.cars
		# Nearly sorted already: insertion sort by s.
		for i in range(1,list.size()):
			var car: Car=list[i]
			var j:=i-1
			while j>=0 and (list[j] as Car).s>car.s:
				list[j+1]=list[j];j-=1
			list[j+1]=car
	var moved:=[]
	for lane: Lane in active:
		var list: Array=lane.cars
		for i in range(list.size()-1,-1,-1):
			var car: Car=list[i]
			# The vehicle ahead: the next on the lane that is not beside this one (road life).
			var leader: Car=null
			var j:=i+1
			while j<list.size():
				if not _beside(car,list[j]):leader=list[j];break
				j+=1
			_drive(car,leader,dt)
			if car.s>=lane.length+car.conn:moved.append(car)
	for car: Car in moved:_hand_over(car)

## The speed a vehicle is drawn running on at between two steps (road life steps ten times a
## second; 0 without it: the picture is then every frame's own). A little of its braking or
## pulling away is taken in, so it neither overruns a stop nor lags a start.
static func _run(car: Car) -> float:
	return maxf(0.0,car.v+car.acc*.06) if RoadLife.enabled else 0.0

## The height someone stands at, `side` metres left of a lane at `s`: the road's (`road_y`) on
## the tarmac, the ground's beside it (the lane's `verge`), blended over the edge.
static func _foot(lane: Lane,s: float,side: float,road_y: float) -> float:
	if lane.verge.is_empty() or s<0.0 or s>lane.length:return road_y
	var out:=side-(lane.width*.5-Lanes.lane_offset(lane.width))
	if out<=-.1:return road_y
	var i:=_index(lane,s,0)
	var span: float=lane.cum[i+1]-lane.cum[i]
	var ground: float=lerpf(lane.verge[i],lane.verge[i+1],clampf((s-lane.cum[i])/span,0.0,1.0) if span>1e-6 else 0.0)
	return lerpf(road_y,ground,clampf((out+.1)/.4,0.0,1.0))

## Two-wheelers and bicycles: slim enough to stand beside a queue.
static func _slim(kind: int) -> bool:
	return kind==4 or kind==5 or kind==RoadLife.CYCLE

## Whether `a` and `b` on one lane do not concern each other (road life): one rides or walks
## the road's edge and the other the lane, or they are far enough apart across the road to
## stand or pass side by side (two-wheelers beside a crossing's queue). Ordinary traffic
## never is: a lane's vehicles ride within a width of each other.
static func _beside(a: Car,b: Car) -> bool:
	if a.edge!=b.edge:return true
	if a.edge:return (a.figure>=0)!=(b.figure>=0) or absf(a.side-b.side)>=.38
	return absf(a.side-b.side)>=HALF_WIDTH[a.kind]+HALF_WIDTH[b.kind]+.1

## Speed and place of one vehicle for this step.
func _drive(car: Car,leader: Car,dt: float) -> void:
	var lane: Lane=car.lane
	var gap:=INF;var lead_v:=0.0
	if leader!=null:
		gap=leader.s-leader.length-car.s;lead_v=leader.v
	elif car.next!=null and not car.next.cars.is_empty():
		var first: Car=car.next.cars[0]
		if not _beside(car,first):
			gap=lane.length+car.conn-car.s+first.s-first.length;lead_v=first.v
	var limit:=car.want
	car.idx=_index(lane,car.s,car.idx)
	if car.s<lane.length:limit=minf(limit,lane.caps[car.idx]*(1.15 if car.kind in [4,5] else 1.0))
	elif car.next!=null:limit=minf(limit,_turn_speed(lane,car.next)+1.5)
	# Road life: caught on a crossing as it shuts (the warning has begun), someone on foot runs
	# and a cyclist pedals hard: off the tracks well before the barriers are down.
	if car.edge:
		for st: Dictionary in lane.stops:
			if car.s>float(st.s)+.05 and car.s-car.length<float(st.clear) and not crossing_open(str(st.crossing)):limit=maxf(limit,3.2 if car.figure>=0 else 5.5)
	var to_end:=lane.length-car.s
	# Slow for the turn at the lane's end.
	if car.next!=null and to_end>-.1:
		var turn:=_turn_speed(lane,car.next)
		limit=minf(limit,sqrt(turn*turn+2.0*COMFORT*maxf(0.0,to_end)))
	# Things to stop for: a crossing, a junction to give way at, the end of the road.
	var stop:=INF
	var hard:=INF
	var shut:=INF   # a crossing's line ahead on this lane that is not open (road life: its queue)
	for st: Dictionary in lane.stops:
		var line: float=st.s
		if car.s>line+.05:continue
		if line-car.s>90.0:continue
		if _blocked(st,car,gap,lead_v):
			stop=minf(stop,line-car.s);hard=minf(hard,line)
			if not crossing_open(str(st.crossing)):shut=minf(shut,line-car.s)
	if car.next!=null and to_end<90.0:
		for st: Dictionary in car.next.stops:
			var line: float=float(st.s)+lane.length+car.conn
			if car.s>line+.05 or line-car.s>90.0:continue
			if _blocked(st,car,INF,0.0):stop=minf(stop,line-car.s);hard=minf(hard,line)
	if RoadLife.enabled and not lane.halts.is_empty():stop=minf(stop,_halt(car,dt))
	if lane.to_junction and car.next!=null and not car.edge and to_end<30.0 and to_end>-2.0:
		var wait:=_junction(car,to_end,dt)
		if wait<INF:stop=minf(stop,wait)
	if car.next==null and car.turn_back:stop=minf(stop,to_end-.5)
	# Intelligent driver model, a stop line being a vehicle standing still.
	var s0:=1.2 if car.kind in [4,5] else STOP_GAP
	if car.edge:s0=.55 if car.figure>=0 else 1.0
	var acc:=car.accel*(1.0-pow(car.v/maxf(limit,.5),4.0))
	for pair in [[gap,lead_v],[stop,0.0]]:
		var g: float=pair[0]
		if g==INF:continue
		var dv: float=car.v-float(pair[1])
		var wanted_gap:=s0+maxf(0.0,car.v*HEADWAY+car.v*dv/(2.0*sqrt(car.accel*COMFORT)))
		var room:=maxf(g,.05)
		acc-=car.accel*pow(wanted_gap/room,2.0)
	acc=maxf(acc,-HARD)
	var before:=car.s
	car.v=maxf(0.0,car.v+acc*dt)
	car.s+=car.v*dt
	car.braking=acc<-.8 or (car.v<.5 and (gap<6.0 or stop<6.0))
	car.acc=acc
	if car.figure>=0:car.gait+=Figures.gait_cycles(car.v*dt,Figures.step_length(maxf(car.v,.3),car.seed,RoadLife.SKIRTED[car.figure]))
	if RoadLife.enabled:_keep_side(car,leader,gap,shut,dt)
	# Never into the vehicle ahead, never past a stop line it must stop at.
	if gap<INF and car.s>before+gap-.3:car.s=maxf(before,before+gap-.3);car.v=minf(car.v,lead_v)
	if hard<INF and car.s>hard:car.s=maxf(before,hard);car.v=0.0
	if car.next==null and car.turn_back and car.v<.05 and to_end<1.5:
		car.waited+=dt
		if car.waited>1.0 and lane.reverse!=null:_turn_round(car)

## Whether a vehicle must stop at a crossing's line: the crossing is not open, or the road
## beyond it is full (never stop on the tracks). `gap`: to the vehicle ahead.
func _blocked(st: Dictionary,car: Car,gap: float,lead_v: float) -> bool:
	if not crossing_open(str(st.crossing)):return true
	# (People on foot and cyclists follow each other over: they never fill the crossing.)
	if gap==INF or car.edge:return false
	# The vehicle ahead stands within a length of the far side: wait at the line.
	var rear_ahead: float=car.s+gap
	return lead_v<2.0 and rear_ahead<float(st.clear)+car.length+1.5 and rear_ahead>float(st.s)-1.0

## Distance to wait short of a junction (INF: go). Majors mark it busy; minors give way.
func _junction(car: Car,to_end: float,dt: float) -> float:
	var lane: Lane=car.lane
	var j: Dictionary=junctions.get(lane.to,{})
	if j.is_empty():
		j={major_until=-1.0,owner=null,owner_until=-1.0}
		junctions[lane.to]=j
	var owner=j.owner
	var held: bool=owner!=null and owner!=car and float(j.owner_until)>time
	if lane.major:
		if to_end<15.0:j.major_until=time+1.2
		if held and to_end>2.5:return to_end-2.5
		return INF
	var busy: bool=float(j.major_until)>time or held
	if busy and to_end>1.0:
		if car.v<.3:car.waited+=dt
		if car.waited<IMPATIENCE or held:return to_end-1.0
	if to_end<8.0 and not held:
		j.owner=car;j.owner_until=time+3.0
	return INF

## Comfortable speed through the turn from `lane` into `next`.
static func _turn_speed(lane: Lane,next: Lane) -> float:
	var a:=_end_dir(lane,true);var b:=_end_dir(next,false)
	var angle:=absf(a.angle_to(b))
	return clampf(13.0-8.0*angle,3.0,20.0)

static func _end_dir(lane: Lane,at_end: bool) -> Vector2:
	var n:=lane.pts.size()
	var p: Vector3=lane.pts[n-2] if at_end else lane.pts[0]
	var q: Vector3=lane.pts[n-1] if at_end else lane.pts[1]
	var d:=Vector2(q.x-p.x,q.z-p.z)
	return d.normalized() if d.length_squared()>1e-8 else Vector2(0,-1)

## A vehicle reached its lane's end: into the next lane, or away.
func _hand_over(car: Car) -> void:
	var lane: Lane=car.lane
	lane.cars.erase(car)
	var j: Dictionary=junctions.get(lane.to,{})
	if not j.is_empty() and j.owner==car:j.owner=null
	if car.next==null or car.next.gone:
		_forget(car);return
	car.s-=lane.length+car.conn
	car.lane=car.next;car.idx=0;car.waited=0.0
	car.next=null;car.conn=0.0
	car.side_to=_side(car,car.lane)
	if not RoadLife.enabled:car.side=car.side_to
	car.lane.cars.push_front(car)
	_plan(car)

func _forget(car: Car) -> void:
	if car.lane!=null:car.lane.cars.erase(car)
	car.lane=null
	cars.erase(car)

## Half widths by kind (Vehicles.ORDER), for keeping wide vehicles off the centre line.
## How tall each kind stands (metres, about), and how near one is mirrored in a wet road.
const HEIGHT := [1.45,1.45,1.65,1.70,1.45,1.45,3.10,3.10,2.90,1.80,1.60,1.05]
const MIRROR_REACH := 40.0
const HALF_WIDTH := [.85,.87,.92,.65,.38,.36,1.28,1.28,1.23,.75,.28,.38]

## How far left of its lane a vehicle rides: two-wheelers near the edge, wide vehicles
## clear of the centre line on a narrow road.
static func _side(car: Car,lane: Lane) -> float:
	if car.edge:
		var edge:=lane.width*.5-Lanes.lane_offset(lane.width)
		# On foot: the verge, in two files just off the tarmac (short of the electricity poles,
		# which stand 1.05 m out). A bicycle: the tarmac's edge.
		return edge+(.25+.40*floorf(car.seed*2.0) if car.figure>=0 else (-.28 if lane.width>=5.85 else -.10))
	if car.kind in [4,5]:return .75
	return maxf(0.0,HALF_WIDTH[car.kind]+.1-Lanes.lane_offset(lane.width))

## Picks where a vehicle goes after its lane and the curve that joins them.
func _plan(car: Car) -> void:
	var lane: Lane=car.lane
	car.turn_back=false
	var options:=[]
	var weights:=[]
	var total:=0.0
	var heading:=_end_dir(lane,true)
	for out: Lane in out_of.get(lane.to,[]):
		if out==lane.reverse or out.gone:continue
		var w: float=[3.0,2.4,1.8,1.2,1.0][out.cls]
		var straight:=heading.dot(_end_dir(out,false))
		w*=1.0+2.0*maxf(0.0,straight)
		if Vehicles.KINDS[Vehicles.ORDER[car.kind]].heavy and not out.heavy_ok:w*=.02
		if car.figure>=0 and not out.walk:continue   # nobody walks beside a bridge's deck
		if out_of.get(out.to,[]).size()<=1:w*=.02   # a dead end beyond
		options.append(out);weights.append(w);total+=w
	if options.is_empty():
		car.next=null
		# A road ending short of the map's edge (at the railway's fence): turn round there.
		car.turn_back=_inside_drop(lane.to) and lane.reverse!=null and (car.figure<0 or lane.reverse.walk)
		return
	var pick:=rng.randf()*total
	var chosen: Lane=options[-1]
	for i in options.size():
		pick-=weights[i]
		if pick<=0.0:chosen=options[i];break
	car.next=chosen
	var end:=lane.pts[lane.pts.size()-1];var start:=chosen.pts[0]
	car.c0=Vector3(lane.ox+end.x,end.y,lane.oz+end.z)
	car.c2=Vector3(chosen.ox+start.x,start.y,chosen.oz+start.z)
	var chord:=Vector2(car.c2.x-car.c0.x,car.c2.z-car.c0.z).length()
	var a:=_end_dir(lane,true);var b:=_end_dir(chosen,false)
	var control:=(Vector2(car.c0.x,car.c0.z)+a*chord*.5+Vector2(car.c2.x,car.c2.z)-b*chord*.5)*.5
	car.c1=Vector3(control.x,(car.c0.y+car.c2.y)*.5,control.y)
	car.conn=(chord+Vector2(car.c1.x-car.c0.x,car.c1.z-car.c0.z).length()+Vector2(car.c2.x-car.c1.x,car.c2.z-car.c1.z).length())*.5

## A node well inside the loaded lanes (its tile and neighbours loaded), not the lanes' edge.
func _inside_drop(node: Vector2i) -> bool:
	var p:=Vector2(node)*.5
	var key:=Vector2i(floori(p.x/Lanes.TILE),floori(p.y/Lanes.TILE))
	for dx in [-1,0,1]:
		for dz in [-1,0,1]:
			var k: Vector2i=key+Vector2i(dx,dz)
			if not tiles.has(k) and (tile_keys.is_empty() or tile_keys.has(k)):return false
	return true

func _turn_round(car: Car) -> void:
	var lane: Lane=car.lane
	var back: Lane=lane.reverse
	if Vector2(car.x,car.z).distance_to(camera)>150.0:
		_forget(car);return
	lane.cars.erase(car)
	car.lane=back;car.s=maxf(car.length,back.length-maxf(0.0,lane.length-car.s));car.v=0.0;car.idx=0;car.waited=0.0
	back.cars.append(car)
	_plan(car)

## Vehicles far from the camera go.
func _cull() -> void:
	var keep:=[]
	for car: Car in cars:
		if car.lane==null:continue
		var away:=Vector2(car.x,car.z).distance_to(camera)
		if away>RADIUS+120.0 or (car.figure>=0 and away>WALK_REACH+40.0):
			car.lane.cars.erase(car);car.lane=null;continue
		keep.append(car)
	cars=keep

## Brings the number of vehicles round the camera up to the roads' share for the hour.
## `hidden`: only where a new vehicle would not be seen appearing.
func _populate(budget: int,hidden: bool) -> void:
	if lanes.is_empty() or amount<=0.0:return
	var hour_factor: float=HOURLY[posmod(int(hour),24)]
	var candidates:=[];var weights:=PackedFloat64Array();var total:=0.0;var target:=0.0
	for lane: Lane in lanes:
		var d:=lane.centre.distance_to(camera)
		if d-lane.reach>RADIUS:continue
		var share:=1.0 if d+lane.reach<=RADIUS else clampf((RADIUS-(d-lane.reach))/(2.0*lane.reach),0.0,1.0)
		var w:=lane.density*lane.length*share*hour_factor*amount
		target+=w;candidates.append(lane);total+=w;weights.append(total)
	var present:=0
	for car: Car in cars:
		if car.figure<0 and Vector2(car.x,car.z).distance_to(camera)<=RADIUS:present+=1
	var missing:=mini(budget,roundi(minf(target,MOST*amount))-present)
	var tries:=missing*4
	while missing>0 and tries>0 and total>0.0:
		tries-=1
		var pick:=rng.randf()*total
		var low:=0;var high:=weights.size()-1
		while low<high:
			var m:=(low+high)/2
			if weights[m]<pick:low=m+1
			else:high=m
		if _spawn(candidates[low],hidden):missing-=1

## One new vehicle on `lane`, where there is room; false when it did not fit.
func _spawn(lane: Lane,hidden: bool) -> bool:
	var kind:=_kind(lane)
	if kind<0:return false
	var name: String=Vehicles.ORDER[kind]
	var info: Dictionary=Vehicles.KINDS[name]
	var length: float=info.length
	if lane.length<length+2.0:return false
	# Towards a dead end hardly anybody drives: who gets there turns round on the spot.
	if out_of.get(lane.to,[]).size()<=1 and rng.randf()<.9 and _inside_drop(lane.to):return false
	var s:=rng.randf_range(length,lane.length)
	var p:=lane_point(lane,s-length*.5)
	var to:=Vector2(p.x+anchor_x,p.z+anchor_z)-camera
	if to.length()>RADIUS:return false
	if hidden:
		var d:=to.length()
		if d<300.0 and not (d>90.0 and to.dot(forward)<-.3*d):return false
	for st: Dictionary in lane.stops:
		if s>float(st.enter)-2.0 and s-length<float(st.clear)+2.0:return false
		if not crossing_open(str(st.crossing)) and s>float(st.s) and s<float(st.clear)+2.0:return false
	var cyclist:=kind==RoadLife.CYCLE
	for other: Car in lane.cars:
		if other.edge!=cyclist:continue
		if other.s>s-length-14.0 and other.s-other.length<s+14.0:return false
	var car:=Car.new()
	car.kind=kind;car.lane=lane;car.s=s;car.length=length;car.accel=info.accel
	car.want=lane.speed*KIND_SPEED[kind]*rng.randf_range(.85,1.15)
	if cyclist:car.edge=true;car.want=rng.randf_range(3.2,4.8);car.seed=rng.randf()
	car.v=minf(car.want,lane.caps[_index(lane,s,0)])*rng.randf_range(.6,1.0)
	car.side=_side(car,lane);car.side_to=car.side
	car.x=p.x+anchor_x;car.z=p.z+anchor_z
	_paint(car,name,lane)
	var i:=0
	while i<lane.cars.size() and (lane.cars[i] as Car).s<s:i+=1
	lane.cars.insert(i,car)
	cars.append(car)
	_plan(car)
	return true

## A vehicle of `kind` (index in Vehicles.ORDER) with its front at `s` on `lane`, moving
## at `speed` (tests and tools; traffic spawns its own).
func place(lane: Lane,s: float,kind: int,speed: float=0.0) -> Car:
	var name: String=Vehicles.ORDER[kind]
	var info: Dictionary=Vehicles.KINDS[name]
	var car:=Car.new()
	car.kind=kind;car.lane=lane;car.s=s;car.length=info.length;car.accel=info.accel
	car.want=lane.speed*KIND_SPEED[kind];car.v=speed
	car.edge=kind==RoadLife.CYCLE
	car.side=_side(car,lane);car.side_to=car.side
	_paint(car,name,lane)
	var p:=lane_point(lane,s-car.length*.5)
	car.x=p.x+anchor_x;car.z=p.z+anchor_z
	var i:=0
	while i<lane.cars.size() and (lane.cars[i] as Car).s<s:i+=1
	lane.cars.insert(i,car)
	cars.append(car)
	_plan(car)
	return car

## A kind for `lane` by its road, the hour and the region (-1: none fits).
func _kind(lane: Lane) -> int:
	var mix: Array=MIX[lane.cls]
	var night_time:=hour<5.0 or hour>=22.0
	var total:=0.0
	var weights:=[]
	for k in mix.size():
		var w: float=mix[k]
		var name: String=Vehicles.ORDER[k]
		if Vehicles.KINDS[name].heavy and not lane.heavy_ok:w=0.0
		# Bicycles (road life): by day mostly, a few at night.
		if k==RoadLife.CYCLE:w*=0.0 if not RoadLife.enabled or lane.width<5.0 else (.25 if night_time else 1.0)
		if night_time:
			if name in ["motorcycle","scooter"]:w*=.35
			elif name=="auto_rickshaw":w*=.5
			elif name=="lorry":w*=2.2
		# Tamil Nadu: its own state buses are not KSRTC's; private buses stand in.
		if lane.tamil and name=="ksrtc_bus":w=0.0
		if lane.tamil and name=="private_bus":w*=2.0
		total+=w;weights.append(total)
	if total<=0.0:return -1
	var pick:=rng.randf()*total
	for k in weights.size():
		if pick<=weights[k]:return k
	return weights.size()-1

const CAR_PAINTS := [[.38,Color(.86,.86,.84)],[.22,Color(.55,.57,.58)],[.10,Color(.30,.31,.32)],[.09,Color(.55,.06,.05)],
	[.08,Color(.08,.18,.42)],[.06,Color(.04,.04,.045)],[.04,Color(.50,.42,.30)],[.03,Color(.32,.05,.07)]]
const SHIRTS := [3,5,7,12,11,4,10,13,1,14]

func _paint(car: Car,name: String,lane: Lane) -> void:
	match name:
		"hatchback","sedan","mpv":car.paint=_pick(CAR_PAINTS);car.accent=0
		"auto_rickshaw":
			var r:=rng.randf()
			if r<.6:car.paint=Color(.93,.72,.07);car.accent=0
			elif r<.85:car.paint=Color(.93,.72,.07);car.accent=2
			elif r<.95:car.paint=Color(.88,.88,.86);car.accent=5
			else:car.paint=Color(.05,.05,.05);car.accent=1
		"motorcycle","scooter":
			car.paint=[Color(.04,.04,.045),Color(.55,.06,.05),Color(.08,.18,.42),Color(.55,.57,.58),Color(.86,.86,.84),Color(.32,.05,.07)][rng.randi()%6]
			car.accent=SHIRTS[rng.randi()%SHIRTS.size()]
		"ksrtc_bus":car.paint=Color(.72,.08,.05);car.accent=0
		"private_bus":
			var r:=rng.randf()
			if lane.tamil:car.paint=[Color(.85,.84,.80),Color(.08,.22,.62),Color(.42,.06,.10),Color(.95,.45,.06)][rng.randi()%4]
			elif r<.55:car.paint=Color(.08,.25,.66)
			elif r<.8:car.paint=Color(.08,.42,.18)
			else:car.paint=Color(.42,.06,.10)
			car.accent=[3,1,9,7][rng.randi()%4]
		"lorry":
			car.paint=[Color(.92,.45,.06),Color(.95,.72,.08),Color(.12,.30,.62),Color(.70,.08,.05),Color(.10,.45,.20)][rng.randi()%5]
			car.accent=[1,4,5,2,9][rng.randi()%5]
		"mini_truck":
			car.paint=Color(.88,.88,.86) if rng.randf()<.7 else [Color(.55,.57,.58),Color(.08,.18,.42),Color(.95,.72,.08)][rng.randi()%3]
			car.accent=0

func _pick(table: Array) -> Color:
	var r:=rng.randf()
	for row in table:
		r-=float(row[0])
		if r<=0.0:return row[1]
	return table[0][1]

## Position at `s` of a car's path: its lane, the curve into the next one, or beyond.
func _path_point(car: Car,s: float) -> Vector3:
	var lane: Lane=car.lane
	if s<=lane.length or car.next==null or car.conn<=.01:return lane_point(lane,s)
	var t:=clampf((s-lane.length)/car.conn,0.0,1.0)
	if s>lane.length+car.conn:return lane_point(car.next,s-lane.length-car.conn)
	var u:=1.0-t
	return car.c0*(u*u)+car.c1*(2.0*u*t)+car.c2*(t*t)

## Writes each kind's buffers (transform and custom data) and the night's glow cards.
func write() -> void:
	out_origin=Vector2(origin_x,origin_z)
	var counts_near:=[];var counts_far:=[]
	var near_lists:=[];var far_lists:=[]
	for k in Vehicles.ORDER.size():near_lists.append([]);far_lists.append([])
	var glows:=[];var pool_list:=[];var spray_list:=[]
	var walkers:=[]
	for k in RoadLife.FIGURES.size():walkers.append([[],[]])
	occupied=[]
	var mirror_list:=[]
	for car: Car in cars:
		if car.lane==null:continue
		var front:=_path_point(car,car.s-car.length*.15)
		var rear:=_path_point(car,car.s-car.length*.85)
		var centre:=(front+rear)*.5
		car.x=centre.x+anchor_x;car.z=centre.z+anchor_z
		var d:=Vector2(car.x,car.z).distance_to(camera)
		for st: Dictionary in car.lane.stops:
			if car.s>float(st.enter) and car.s-car.length<float(st.clear):occupied.append(st.crossing)
		if d>(RoadLife.PEOPLE_DRAW if car.figure>=0 else DRAW[car.kind]):continue
		var f:=Vector3(front.x-rear.x,front.y-rear.y,front.z-rear.z)
		if f.length_squared()<1e-6:f=Vector3(0,0,-1)
		f=f.normalized()
		var basis:=Basis.looking_at(f,Vector3.UP)
		var lateral:=Vector3.ZERO
		if car.side!=0.0:lateral=basis.x*(-car.side)
		var at:=Vector3(centre.x+(anchor_x-origin_x),centre.y,centre.z+(anchor_z-origin_z))+lateral
		var entry:=[basis,at,car]
		if car.figure>=0:
			at.y=_foot(car.lane,car.s-car.length*.5,car.side,centre.y)
			# The step's length says the pace (the shader runs the walker on between steps by it).
			walkers[car.figure][0 if d<=RoadLife.PEOPLE_NEAR else 1].append([basis,at,Figures.custom(car.seed,Figures.step_length(car.v,car.seed,RoadLife.SKIRTED[car.figure]),clampf(car.v/.5,0.0,1.0),car.gait)])
			continue
		# Not drawn round a camera standing in it (a free camera, a picture taken on the road).
		if d<12.0:
			var local:=basis.inverse()*Vector3(camera.x-car.x,camera_y-centre.y,camera.y-car.z)
			if absf(local.x)<HALF_WIDTH[car.kind]+.4 and absf(local.z)<car.length*.5+.4 and local.y<3.6:continue
		if d<=NEAR_LOD[car.kind]:near_lists[car.kind].append(entry)
		else:far_lists[car.kind].append(entry)
		if night>.02 and d<GLOW_REACH:glows.append(entry)
		if night>.02 and d<POOL_REACH:pool_list.append(entry)
		if SPRAY and wet_any and d<SPRAY_REACH*spray_scale:spray_list.append(entry)
		if wet_any and d<MIRROR_REACH:mirror_list.append([at,basis,car.kind,car.v])
	_lamp_rows=[]
	if RoadLife.enabled:_write_life(walkers)
	if RoadLife.enabled:_write_parked(near_lists,far_lists,walkers)
	for k in Vehicles.ORDER.size():
		_fill(buffers[k],0,near_lists[k])
		_fill(buffers[k],2,far_lists[k])
	if RoadLife.enabled:
		for k in RoadLife.FIGURES.size():
			_fill_people(people[k],0,walkers[k][0],k)
			_fill_people(people[k],2,walkers[k][1],k)
	_write_glow(glows,pool_list)
	_write_wet(glows,spray_list)
	mirrors=mirror_list

static func _capacity(count: int) -> int:
	var cap:=16
	while cap<count:cap*=2
	return cap

## Puts a buffer in its slot ([near, count, far, count, near the same, far the same]) and
## notes whether it is the very buffer of the step before (road life: a queue standing at a
## gate, parked things, people waiting: the node then leaves the MultiMesh as it is).
func _keep(slot: Array,index: int,data: PackedFloat32Array,count: int) -> void:
	if slot.size()<6:slot.resize(6);slot[4]=false;slot[5]=false
	slot[4+index/2]=RoadLife.enabled and count==int(slot[index+1]) and data==(slot[index] as PackedFloat32Array)
	slot[index]=data;slot[index+1]=count

## Room for count, never less than last time unless far too much (the MultiMesh then
## keeps its size from frame to frame).
static func _room(count: int,last: int) -> int:
	var cap:=_capacity(count)
	if last>=cap and last<=maxi(64,cap*8):return last
	return cap

func _fill(slot: Array,index: int,entries: Array) -> void:
	var count:=entries.size()
	var data:=PackedFloat32Array()
	data.resize(_room(count,(slot[index] as PackedFloat32Array).size()/STRIDE)*STRIDE)
	var o:=0
	for entry: Array in entries:
		var b: Basis=entry[0];var p: Vector3=entry[1];var car: Car=entry[2]
		data[o]=b.x.x;data[o+1]=b.y.x;data[o+2]=b.z.x;data[o+3]=p.x
		data[o+4]=b.x.y;data[o+5]=b.y.y;data[o+6]=b.z.y;data[o+7]=p.y
		data[o+8]=b.x.z;data[o+9]=b.y.z;data[o+10]=b.z.z;data[o+11]=p.z
		data[o+12]=car.paint.r;data[o+13]=car.paint.g;data[o+14]=car.paint.b
		data[o+15]=float(car.accent)+(16.0 if car.braking else 0.0)+(32.0 if car.v<.15 and car.kind<RoadLife.CYCLE and RoadLife.enabled else 0.0)+64.0*roundf(_run(car)*16.0)
		o+=STRIDE
	_keep(slot,index,data,count)

func _write_glow(glows: Array,pool_list: Array) -> void:
	var rows:=[]
	for entry: Array in glows:
		var b: Basis=entry[0];var p: Vector3=entry[1];var car: Car=entry[2]
		var lamps: Dictionary=Vehicles.LAMPS[Vehicles.ORDER[car.kind]]
		var two: bool=car.kind in [4,5]
		for lamp: Vector3 in lamps.head:
			rows.append([b.scaled(Vector3.ONE*(.55 if two else .75)),p+b*lamp,Color(1.0,.86,.62)*1.4,_run(car)])
		var back:=b.rotated(Vector3.UP,PI)
		for lamp: Vector3 in lamps.tail:
			rows.append([back.scaled(Vector3.ONE*.42),p+b*lamp,Color(1.0,.06,.03)*(1.0 if car.braking else .55),-_run(car)])
	rows.append_array(_lamp_rows)
	var made:=_rows(rows,glow.size()/GLOW_STRIDE)
	same[0]=RoadLife.enabled and rows.size()==glow_count and made==glow
	glow=made;glow_count=rows.size()
	var pool_rows:=[]
	for entry: Array in pool_list:
		var b: Basis=entry[0];var p: Vector3=entry[1];var car: Car=entry[2]
		var two: bool=car.kind in [4,5]
		if car.kind==RoadLife.CYCLE:continue   # a bicycle throws no beam
		var nose:=p+b*Vector3(0,.06,-Vehicles.KINDS[Vehicles.ORDER[car.kind]].length*.5)
		pool_rows.append([b.scaled_local(Vector3(.45 if two else 1.0,1,1)),nose,Color(1.0,.88,.66)*(.6 if two else 1.0),_run(car)])
	made=_rows(pool_rows,pools.size()/GLOW_STRIDE)
	same[1]=RoadLife.enabled and pool_rows.size()==pool_count and made==pools
	pools=made;pool_count=pool_rows.size()

const WeatherGround:=preload("res://game/weather_ground.gd")
## Wet roads: spray behind each moving vehicle (thick with the water on the road and the
## speed), and each lit lamp's reflection in the wet road (a streak towards the camera).
func _write_wet(glows: Array,spray_list: Array) -> void:
	var rows:=[]
	for entry: Array in spray_list:
		var b: Basis=entry[0];var p: Vector3=entry[1];var car: Car=entry[2]
		if car.v<2.5:continue
		var g: Color=WeatherGround.at(Vector2(car.x,car.z)+scene_offset)
		# Spray needs a film at least; standing water and the rain falling thicken it.
		var water: float=clampf(g.r*.45+g.b*.55+g.a*.25,0.0,1.0)
		var thick: float=water*smoothstep(2.5,14.0,car.v)
		if thick<.04:continue
		var spec: Dictionary=Vehicles.KINDS[Vehicles.ORDER[car.kind]]
		var two: bool=spec.two
		var heavy: bool=spec.heavy
		var width:=.5 if two else (2.4 if heavy else 1.65)
		var height:=(1.0 if two else (2.2 if heavy else 1.4))*(.55+.45*smoothstep(8.0,20.0,car.v))
		var trail:=(2.0+car.v*.35)*(1.3 if heavy else 1.0)
		var rear:=p+b*Vector3(0,0,float(spec.length)*.5)
		rows.append([b.scaled_local(Vector3(width,height,trail)),rear,Color(thick,car.v,float(car.idx%97)/97.0)])
	var made:=_rows(rows,spray.size()/GLOW_STRIDE)
	same[2]=RoadLife.enabled and rows.size()==spray_count and made==spray
	spray=made;spray_count=rows.size()
	var lines:=[]
	if wet_any and night>.02:
		for entry: Array in glows:
			var b: Basis=entry[0];var p: Vector3=entry[1];var car: Car=entry[2]
			if Vector2(car.x,car.z).distance_to(camera)>STREAK_REACH:continue
			var g: Color=WeatherGround.at(Vector2(car.x,car.z)+scene_offset)
			var film: float=clampf(maxf(g.r,g.b),0.0,1.0)
			if film<.15:continue
			var lamps: Dictionary=Vehicles.LAMPS[Vehicles.ORDER[car.kind]]
			for lamp: Vector3 in lamps.head:
				lines.append([b.scaled(Vector3.ONE*film),p+b*Vector3(lamp.x,.03,lamp.z-.4),Color(1.0,.86,.62)*1.2,_run(car)])
			for lamp: Vector3 in lamps.tail:
				lines.append([b.scaled(Vector3.ONE*film*.8),p+b*Vector3(lamp.x,.03,lamp.z+.3),Color(1.0,.06,.03)*(1.0 if car.braking else .6),_run(car)])
	made=_rows(lines,streaks.size()/GLOW_STRIDE)
	same[3]=RoadLife.enabled and lines.size()==streak_count and made==streaks
	streaks=made;streak_count=lines.size()

static func _rows(rows: Array,last: int) -> PackedFloat32Array:
	var data:=PackedFloat32Array()
	data.resize(_room(rows.size(),last)*GLOW_STRIDE)
	var o:=0
	for row: Array in rows:
		var b: Basis=row[0];var p: Vector3=row[1];var c: Color=row[2]
		data[o]=b.x.x;data[o+1]=b.y.x;data[o+2]=b.z.x;data[o+3]=p.x
		data[o+4]=b.x.y;data[o+5]=b.y.y;data[o+6]=b.z.y;data[o+7]=p.y
		data[o+8]=b.x.z;data[o+9]=b.y.z;data[o+10]=b.z.z;data[o+11]=p.z
		# .a: the speed its vehicle runs on at between steps (road life; the shaders read no other .a).
		data[o+12]=c.r;data[o+13]=c.g;data[o+14]=c.b;data[o+15]=float(row[3]) if row.size()>3 else 0.0
		o+=GLOW_STRIDE
	return data

# ---- Road life (docs/road-life.md) ------------------------------------------------------

## People walk within this distance of the camera (they are drawn to RoadLife.PEOPLE_DRAW).
const WALK_REACH := 330.0
## People on foot per km of road, each side, at the day's busiest (times .6 in the country to 3
## in a town's core), by road class; and the most round the camera.
const WALK_PER_KM := [1.0,4.0,5.0,5.0,3.0]
const MOST_WALKERS := 70
## A queue is seeded only where nobody sees it appear.
const SEED_HIDDEN := 300.0
static var DEBUG_LIFE:=OS.has_environment("TRAIN_GAME_TRAFFIC_DEBUG")
var _warmed_at:=-100.0
var _warmed_msec:=-100000
var _warm_lanes:=0

## Road life's own parts (the queue seeded at a shut gate, filtering, the gateman, people on
## foot, bus stops, parked things) are in game/road_life_sim.gd, which extends this script
## and is the one the node runs; here they do nothing.
func _keep_side(_car: Car,_leader: Car,_gap: float,_shut: float,_dt: float) -> void:
	pass
func _halt(_car: Car,_dt: float) -> float:
	return INF
func _seed_queues(_hidden: bool) -> void:
	pass
func _populate_walkers(_budget: int,_hidden: bool) -> void:
	pass
func _write_life(_walkers: Array) -> void:
	pass
func _write_parked(_near_lists: Array,_far_lists: Array,_walkers: Array) -> void:
	pass
func _fill_people(_slot: Array,_index: int,_entries: Array,_figure: int) -> void:
	pass
func _park(_lane: Lane,_parks: Array) -> void:
	pass
