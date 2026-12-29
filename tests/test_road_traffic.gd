extends RefCounted
## Road traffic on the map's roads (game/road_traffic_sim.gd, game/road_traffic_lanes.gd,
## game/road_vehicles.gd, the crossings' states in game/level_crossing_view.gd): vehicles
## queue at a closed level crossing and move off when it opens, nobody passes a lowered
## barrier or stops on the tracks, traffic keeps left. docs/road-traffic.md.
const Sim := preload("res://game/road_traffic_sim.gd")
const Lanes := preload("res://game/road_traffic_lanes.gd")
const Vehicles := preload("res://game/road_vehicles.gd")
const Gates := preload("res://game/level_crossing_view.gd")
const CROSSING := "lc:test"
const LINE := 300.0   # the stop line on the lane eastwards

## A straight road 600 m long along +x (a lane each way, 1.5 m off the middle), crossing a
## railway at x = 312 with its stop lines at 300 m along each lane.
static func _sim() -> Sim:
	var sim:=Sim.new(7)
	sim.anchored=true;sim.warmed=true;sim.amount=0.0
	sim.camera=Vector2(300,0);sim.forward=Vector2(1,0)
	var east:=PackedVector3Array();var west:=PackedVector3Array()
	for i in 61:
		east.append(Vector3(i*10.0,0,-1.5))
		west.append(Vector3(600.0-i*10.0,0,1.5))
	var caps:=PackedFloat32Array();caps.resize(61);caps.fill(40.0)
	var stop:={crossing=CROSSING,s=LINE,enter=LINE+1.7,clear=LINE+25.0}
	var back:={crossing=CROSSING,s=LINE-25.0+1.7,enter=LINE-25.0+3.4,clear=LINE+1.7}
	sim.add_tile(Vector2i.ZERO,{pieces=[{cls=2,width=6.5,town=0.0,tamil=false,way="w1",lanes=[
		{pts=east,caps=caps,from=Vector2i(0,0),to=Vector2i(1200,0),from_junction=false,to_junction=false,stops=[stop]},
		{pts=west,caps=caps,from=Vector2i(1200,0),to=Vector2i(0,0),from_junction=false,to_junction=false,stops=[back]}]}]})
	return sim

static func _run(sim: Sim,seconds: float,check: Callable=Callable()) -> String:
	var t:=0.0
	while t<seconds:
		sim.step(.1);t+=.1
		if check.is_valid():
			var problem: String=check.call()
			if not problem.is_empty():return "at %.1f s: %s" % [t,problem]
	return ""

func test_vehicles_queue_at_a_closed_crossing_and_move_off_once_it_opens():
	var sim:=_sim()
	var lane: Sim.Lane=sim.lanes[0]
	sim.set_crossings({CROSSING:[Gates.STATE_CLOSED,1.0]})
	var queue:=[]
	for i in 6:queue.append(sim.place(lane,40.0+i*35.0,i%4,8.0))
	var problem:=_run(sim,60.0)
	if not problem.is_empty():return problem
	queue.sort_custom(func(a,b):return a.s>b.s)
	var first: Sim.Car=queue[0]
	if absf(first.s-LINE)>2.5 or first.v>.1:return "the first vehicle stands at %.1f m (line %.0f) at %.1f m/s" % [first.s,LINE,first.v]
	for i in range(1,queue.size()):
		var gap: float=queue[i-1].s-queue[i-1].length-queue[i].s
		if gap<.5 or gap>6.0:return "gap %.1f m behind vehicle %d" % [gap,i-1]
		if queue[i].v>.1:return "vehicle %d still moving at %.1f m/s" % [i,queue[i].v]
	sim.set_crossings({CROSSING:[Gates.STATE_OPEN,0.0]})
	sim.step(.1)
	if first.v>.01:return "moved off before the drivers could react"
	problem=_run(sim,40.0)
	if not problem.is_empty():return problem
	for car: Sim.Car in queue:
		if car.lane!=null and car.s<LINE+30.0:return "a vehicle is still at %.1f m after the crossing opened" % car.s
	return true

func test_nobody_passes_a_lowered_barrier_nor_stops_on_the_tracks():
	var sim:=_sim()
	var lane: Sim.Lane=sim.lanes[0]
	# Traffic flowing freely, then the warning: everyone short of the line stays short of it.
	for i in 10:sim.place(lane,20.0+i*28.0,i%Vehicles.ORDER.size(),10.0)
	var problem:=_run(sim,3.0)
	if not problem.is_empty():return problem
	var short:={}
	for car: Sim.Car in sim.cars:
		if car.s<LINE:short[car]=true
	sim.set_crossings({CROSSING:[Gates.STATE_WARNING,0.0]})
	var states:=[[Gates.STATE_WARNING,0.0],[Gates.STATE_CLOSED,.5],[Gates.STATE_CLOSED,1.0]]
	var t:=0.0
	while t<45.0:
		var at: int=mini(int(t/4.0),states.size()-1)
		sim.set_crossings({CROSSING:states[at]})
		sim.step(.1);t+=.1
		for car: Sim.Car in sim.cars:
			if short.has(car) and car.lane==lane and car.s>LINE+.06:return "a vehicle passed the stop line (%.2f m) with the barriers coming down" % car.s
		# Those already past the line when the warning came are off the crossing by the time the barriers are down.
		if at==2:
			for car: Sim.Car in sim.cars:
				if car.lane==lane and car.s>LINE+.06 and car.s-car.length<LINE+25.0:return "a vehicle is on the crossing (front %.1f m) under lowered barriers" % car.s
	return true

func test_a_vehicle_waits_at_the_line_while_the_road_beyond_the_crossing_is_full():
	var sim:=_sim()
	var lane: Sim.Lane=sim.lanes[0]
	sim.set_crossings({CROSSING:[Gates.STATE_OPEN,0.0]})
	sim.crossing_state[CROSSING].open_since=-100.0
	var stuck:=sim.place(lane,LINE+25.0+4.0,0,0.0)
	stuck.want=0.0;stuck.accel=0.0
	var follower:=sim.place(lane,200.0,0,8.0)
	var problem:=_run(sim,30.0)
	if not problem.is_empty():return problem
	if follower.s>LINE+.06:return "the follower went onto the crossing (%.1f m) with nowhere to go beyond it" % follower.s
	if follower.s<LINE-3.0:return "the follower stopped %.1f m short of the line" % (LINE-follower.s)
	return true

## A T junction at the origin: a state highway east-west (the major road), a village lane
## from the north joining it.
static func _junction_sim() -> Sim:
	var sim:=Sim.new(11)
	sim.anchored=true;sim.warmed=true;sim.amount=0.0
	sim.camera=Vector2.ZERO;sim.forward=Vector2(1,0)
	var line:=func(a: Vector2,b: Vector2)->PackedVector3Array:
		var pts:=PackedVector3Array()
		for i in 31:pts.append(Vector3(lerpf(a.x,b.x,i/30.0),0,lerpf(a.y,b.y,i/30.0)))
		return pts
	var caps:=PackedFloat32Array();caps.resize(31);caps.fill(40.0)
	var j:=Vector2i.ZERO;var w:=Vector2i(-600,0);var e:=Vector2i(600,0);var n:=Vector2i(0,-600)
	var lane:=func(a: Vector2,b: Vector2,from: Vector2i,to: Vector2i)->Dictionary:
		return {pts=line.call(a,b),caps=caps,from=from,to=to,from_junction=from==j,to_junction=to==j,stops=[]}
	sim.add_tile(Vector2i.ZERO,{pieces=[
		{cls=1,width=7.5,town=0.0,tamil=false,way="w",lanes=[lane.call(Vector2(-300,-1.9),Vector2(-6,-1.9),w,j),lane.call(Vector2(-6,1.9),Vector2(-300,1.9),j,w)]},
		{cls=1,width=7.5,town=0.0,tamil=false,way="e",lanes=[lane.call(Vector2(6,-1.9),Vector2(300,-1.9),j,e),lane.call(Vector2(300,1.9),Vector2(6,1.9),e,j)]},
		{cls=4,width=3.6,town=0.0,tamil=false,way="n",lanes=[lane.call(Vector2(.95,-300),Vector2(.95,-6),n,j),lane.call(Vector2(-.95,-6),Vector2(-.95,-300),j,n)]}]})
	return sim

func test_a_side_road_gives_way_to_the_main_road_at_a_junction():
	var sim:=_junction_sim()
	var main: Sim.Lane=sim.lanes[0];var side: Sim.Lane=sim.lanes[4]
	if not main.major or side.major:return "major %s, side road major %s" % [main.major,side.major]
	var majors:=[]
	for i in 6:
		var car:=sim.place(main,main.length-20.0-i*22.0,0,10.0)
		car.want=10.0;majors.append(car)
	var minor:=sim.place(side,side.length-14.0,1,6.0)
	var last_major:=-100.0;var t:=0.0;var entered:=-1.0
	while t<40.0:
		sim.step(.1);t+=.1
		for car: Sim.Car in majors:
			if car.lane==main and main.length-car.s<15.0:last_major=t
		if entered<0.0 and minor.lane==side and minor.s>side.length-.3:
			entered=t
			if t-last_major<1.0 and minor.waited<Sim.IMPATIENCE:return "the side-road vehicle pulled out %.1f s after a main-road vehicle" % (t-last_major)
	if entered<0.0:return "the side-road vehicle never got out (waited %.1f s)" % minor.waited
	return true if entered>10.0 else "the side-road vehicle pulled out at %.1f s, into the main road's stream" % entered

func test_a_vehicle_between_the_barriers_holds_them_up():
	var sim:=_sim()
	var lane: Sim.Lane=sim.lanes[0]
	sim.place(lane,LINE+10.0,0,5.0)
	sim.step(0.0)
	return true if sim.occupied.has(CROSSING) else "the crossing is not reported occupied"

func test_traffic_keeps_left_two_wheelers_nearer_the_edge():
	# A piece of road along +x: its eastbound lane lies to the north (-z), its westbound to the south.
	var c:=Lanes.Context.new()
	c.geo=FlatGround.new()
	var points: Array[Vector3]=[]
	for i in 26:points.append(Vector3(i*4.0,0,0))
	var flags: Array[bool]=[]
	flags.resize(points.size());flags.fill(false)
	var made: Dictionary=Lanes._lanes(c,{id="w1",tags={highway="secondary"}},{points=points,profiled=flags,start_junction=false,end_junction=false},[],[])
	if made.is_empty():return "no lanes"
	var east: PackedVector3Array=made.lanes[0].pts;var west: PackedVector3Array=made.lanes[1].pts
	var offset:=Lanes.lane_offset(6.5)
	if east[0].x>east[-1].x or absf(east[5].z+offset)>.01:return "eastbound lane at z %.2f, not %.2f" % [east[5].z,-offset]
	if west[0].x<west[-1].x or absf(west[5].z-offset)>.01:return "westbound lane at z %.2f, not %.2f" % [west[5].z,offset]
	# Drawn: a motorcycle's place is further left than its lane.
	var sim:=_sim()
	sim.place(sim.lanes[0],290.0,4,0.0)
	sim.step(0.0)
	var buffer: Array=sim.buffers[4]
	if int(buffer[1])!=1:return "the motorcycle is not drawn near (%d)" % int(buffer[1])
	var data: PackedFloat32Array=buffer[0]
	var z: float=data[11]
	if z>-1.5-.5:return "the motorcycle rides at z %.2f, not left of its lane (-1.5)" % z
	# Facing east: its -Z axis (third column, negated) points along +x.
	if -data[2]<.99:return "the motorcycle faces %.2f along the road" % -data[2]
	return true

class FlatGround:
	var road_profiles=null
	var road_reservations=null
	func ground_at(_x: float,_z: float) -> float:return 0.0
	func nearest_rail(_x: float,_z: float) -> Dictionary:return {distance=100.0}

func test_lanes_cross_a_ditch_under_the_road_but_end_at_a_river():
	var pieces_over:=func(width: float)->int:
		var c:=Lanes.Context.new()
		c.geo=FlatGround.new()
		var road:={id="w9",kind="road",tags={highway="secondary"},geometry={type="LineString",coordinates=[[0.0,100.0],[200.0,100.0]]}}
		var x0:=100.0-width*.5;var x1:=100.0+width*.5
		var water:={id="r1",kind="water",tags={},geometry={type="Polygon",coordinates=[[[x0,60.0],[x1,60.0],[x1,140.0],[x0,140.0],[x0,60.0]]]}}
		c.tile_features=[road,water]
		var made:=Lanes._pieces(c,road,road.geometry.coordinates,{},preload("res://game/geographic_road_water.gd").new([water]),null)
		return made.size()
	var ditch: int=pieces_over.call(5.0)
	if ditch!=1:return "a 5 m ditch cut the road into %d pieces" % ditch
	var river: int=pieces_over.call(40.0)
	return true if river==2 else "a 40 m river left %d pieces of road, not 2" % river

func test_crossing_state_warns_before_the_barriers_close_and_opens_after_the_train():
	var point:=Vector2(0,0);var track:=Vector2(1,0)
	var train:={head=Vector2(-2000,0),heading=Vector2(1,0),length=200.0,speed=30.0,moving=true}
	if Gates.crossing_state(point,track,[train])!=Gates.STATE_OPEN:return "closed with the train 2 km off"
	train.head=Vector2(-900,0)
	if Gates.crossing_state(point,track,[train])!=Gates.STATE_WARNING:return "no warning 900 m out at 30 m/s"
	train.head=Vector2(-600,0)
	if Gates.crossing_state(point,track,[train])!=Gates.STATE_CLOSED:return "not closed 600 m out"
	train.head=Vector2(150,0)
	if Gates.crossing_state(point,track,[train])!=Gates.STATE_CLOSED:return "open while the train is on it"
	train.head=Vector2(260,0)
	if Gates.crossing_state(point,track,[train])!=Gates.STATE_OPEN:return "still closed once the train has passed"
	# A train on a line nearby, not this one, closes nothing.
	train.head=Vector2(-300,60)
	return true if Gates.crossing_state(point,track,[train])==Gates.STATE_OPEN else "closed for a train 60 m away"

func test_vehicle_meshes_are_light_enough_for_hundreds_on_screen():
	for kind: String in Vehicles.ORDER:
		var meshes: Dictionary=Vehicles.meshes(kind)
		if meshes.near_triangles<60 or meshes.near_triangles>2500:return "%s near mesh %d triangles" % [kind,meshes.near_triangles]
		if meshes.far_triangles<10 or meshes.far_triangles>220:return "%s far mesh %d triangles" % [kind,meshes.far_triangles]
		var aabb: AABB=(meshes.near as Mesh).get_aabb()
		var length: float=Vehicles.KINDS[kind].length
		if absf(aabb.size.z-length)>.35:return "%s is %.2f m long, not %.2f" % [kind,aabb.size.z,length]
		if aabb.position.y<-.05:return "%s reaches %.2f m below the road" % [kind,aabb.position.y]
	return true

func test_buffers_are_laid_out_as_the_multimesh_reads_them():
	var mm:=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D;mm.use_custom_data=true;mm.instance_count=1
	var basis:=Basis.looking_at(Vector3(1,0,1).normalized(),Vector3.UP)
	mm.set_instance_transform(0,Transform3D(basis,Vector3(3,4,5)))
	mm.set_instance_custom_data(0,Color(.1,.2,.3,17.0))
	var reference: PackedFloat32Array=mm.buffer
	if reference.size()!=Sim.STRIDE:return true   # no buffer kept by this renderer (headless)
	var sim:=_sim()
	var car:=sim.place(sim.lanes[0],100.0,0,0.0)
	car.paint=Color(.1,.2,.3);car.accent=1;car.braking=true
	var slot:=[PackedFloat32Array(),0,PackedFloat32Array(),0]
	sim._fill(slot,0,[[basis,Vector3(3,4,5),car]])
	var data: PackedFloat32Array=slot[0]
	for i in Sim.STRIDE:
		if absf(data[i]-reference[i])>1e-4:return "float %d is %.3f, the MultiMesh has %.3f" % [i,data[i],reference[i]]
	return true

## Beside water the ground slopes down to it. The traffic drives on that drawn ground, not on the terrain data, which left
## cars and parked motorcycles up to 5 m in the air.
func test_vehicles_by_water_stand_on_the_drawn_ground():
	const Lanes := preload("res://game/road_traffic_lanes.gd")
	const Chunk := preload("res://game/geographic_scenery_chunk.gd")
	const Foundations := preload("res://game/geographic_foundations.gd")
	var Map := preload("res://sim/layouts/kerala_coast.gd"); Map.todays_railway(false)
	var w = Map.build(true)
	var geo = preload("res://game/geographic_data.gd").new(w.scenery.route); geo.install_railway(w)
	geo.road_profiles = preload("res://game/geographic_road_profiles.gd").new()
	Map.todays_railway(true)
	var points := 0; var off := 0; var most := 0.0
	for at: Vector2 in [Vector2(-10040, -60436), Vector2(6511, -86765), Vector2(-3132, -43781), Vector2(3765, 55150), Vector2(118254, 195164)]:
		var key := Vector2i(floori(at.x/512), floori(at.y/512)); var fs: Array = geo.tile(key).get("features", [])
		var c = Chunk.new(geo, {}, null); c.origin = Vector3(key.x*512, 0, key.y*512); c.tile_features = fs
		for f in fs:
			if f.kind == "water": c.water_levels.append({geometry = f.geometry, height = f.get("water_height", 0.0)})
		c._index_shores()
		for piece: Dictionary in Lanes.build(geo, key).pieces:
			for lane: Dictionary in piece.lanes:
				if not lane.walk or not lane.stops.is_empty(): continue
				for p: Vector3 in lane.pts:
					if not Rect2(0, 0, 512, 512).has_point(Vector2(p.x, p.z)): continue
					if not geo.road_profiles.sample(piece.way, Vector2(p.x + c.origin.x, p.z + c.origin.z)).is_empty(): continue
					var gap := absf(p.y - Foundations.surface_height(c._ground, p.x, p.z) - .07)
					points += 1; off += int(gap > .3); most = maxf(most, gap)
	return true if points > 100 and off == 0 else "%d of %d points off the ground, by %.1f m at most" % [off, points, most]
