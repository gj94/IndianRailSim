extends RefCounted
## Road life (game/road_life.gd, game/road_life_sim.gd, docs/road-life.md): the queue standing at a level crossing
## found shut, two-wheelers at its front and filtering up beside it, people on foot and
## cyclists at the road's edge, the gateman and his flag; nobody ever through a shut gate or
## on the tracks under lowered barriers; the same queue every time; and the off switch.
const Sim := preload("res://game/road_life_sim.gd")
const Lanes := preload("res://game/road_traffic_lanes.gd")
const Vehicles := preload("res://game/road_vehicles.gd")
const Gates := preload("res://game/level_crossing_view.gd")
const RoadLife := preload("res://game/road_life.gd")
const Figures := preload("res://game/passenger_figures.gd")
const CROSSING := "lc:test"
const LINE := 300.0     # the stop line on the lane eastwards
const ENTER := 301.7    # its barrier
const CLEAR := 314.0    # past the far barrier and its stop line

## A straight state highway 600 m long along +x (7.5 m wide, a lane each way), crossing a
## double line at x = 307: gates 10.6 m apart. The camera stands `away` metres west of the line.
static func _sim(away: float=500.0,width: float=7.5,seed_value: int=7) -> Sim:
	var sim:=Sim.new(seed_value)
	sim.anchored=true;sim.warmed=true;sim.amount=1.0;sim.hour=8.5
	sim.camera=Vector2(LINE-away,0);sim.forward=Vector2(1,0)
	var offset:=Lanes.lane_offset(width)
	var east:=PackedVector3Array();var west:=PackedVector3Array()
	for i in 61:
		east.append(Vector3(i*10.0,0,-offset))
		west.append(Vector3(600.0-i*10.0,0,offset))
	var caps:=PackedFloat32Array();caps.resize(61);caps.fill(40.0)
	var stop:={crossing=CROSSING,s=LINE,enter=ENTER,clear=CLEAR,with_road=true}
	var back:={crossing=CROSSING,s=600.0-CLEAR+1.7,enter=600.0-CLEAR+3.4,clear=600.0-LINE+1.7,with_road=false}
	sim.add_tile(Vector2i.ZERO,{pieces=[{cls=1,width=width,town=.5,tamil=false,way="w1",lanes=[
		{pts=east,caps=caps,from=Vector2i(0,0),to=Vector2i(1200,0),from_junction=false,to_junction=false,stops=[stop],walk=true},
		{pts=west,caps=caps,from=Vector2i(1200,0),to=Vector2i(0,0),from_junction=false,to_junction=false,stops=[back],walk=true}]}]})
	return sim

## Every vehicle and person on the eastward lane, with what is wrong about where it stands
## while the gate is shut ("" when nothing is).
static func _trespass(sim: Sim,since_shut: Dictionary) -> String:
	var lane: Sim.Lane=sim.lanes[0]
	for car: Sim.Car in sim.cars:
		if car.lane!=lane:continue
		var who: String="someone on foot" if car.figure>=0 else Vehicles.ORDER[car.kind]
		if since_shut.has(car) and car.s>LINE+.06:return "%s went past the stop line (%.2f m) of a shut gate" % [who,car.s-LINE]
	return ""

func test_a_crossing_found_shut_has_its_queue_with_two_wheelers_across_the_front():
	var sim:=_sim()
	sim.set_crossings({CROSSING:[Gates.STATE_CLOSED,1.0]})
	for i in 6:sim.step(.1)
	var lane: Sim.Lane=sim.lanes[0]
	var waiting:=[]
	for car: Sim.Car in lane.cars:
		if car.s<=LINE+.06 and car.v<.05:waiting.append(car)
	if waiting.size()<8:return "only %d waiting at a state highway's shut gate in the morning" % waiting.size()
	for car: Sim.Car in lane.cars:
		if car.s>LINE+.06 and car.s-car.length<CLEAR:return "%s seeded beyond the stop line (%.1f m)" % [Vehicles.ORDER[car.kind],car.s]
	# The front row: two-wheelers abreast, clear of each other across the road.
	var front:=[]
	for car: Sim.Car in waiting:
		if car.s>LINE-1.0 and not car.edge:front.append(car)
	if front.size()<3:return "%d in the front row" % front.size()
	for car: Sim.Car in front:
		if not Sim._slim(car.kind):return "a %s stands in the front row" % Vehicles.ORDER[car.kind]
		if car.side>lane.width*.5-Lanes.lane_offset(lane.width)-.3:return "a two-wheeler stands off the tarmac (%.2f)" % car.side
		for other: Sim.Car in front:
			if other!=car and absf(other.side-car.side)<.74:return "two-wheelers %.2f m apart across the road" % absf(other.side-car.side)
	# Nobody stands inside anybody: along the lane or beside each other.
	for a: Sim.Car in waiting:
		for b: Sim.Car in waiting:
			if a==b or a.edge!=b.edge:continue
			var apart: bool=a.s-a.length>=b.s-.05 or b.s-b.length>=a.s-.05
			var abreast: bool=absf(a.side-b.side)>=(.45 if a.edge else Sim.HALF_WIDTH[a.kind]+Sim.HALF_WIDTH[b.kind]+.05)
			if not apart and not abreast:return "%s and %s (figures %d, %d) stand in each other (%.1f / %.1f m along, %.2f / %.2f across)" % [Vehicles.ORDER[a.kind],Vehicles.ORDER[b.kind],a.figure,b.figure,a.s,b.s,a.side,b.side]
	return true

func test_the_seeded_queue_waits_then_clears_and_nobody_passes_the_shut_gate():
	var sim:=_sim()
	sim.set_crossings({CROSSING:[Gates.STATE_CLOSED,1.0]})
	sim.step(.1);sim.step(.1);sim.step(.1);sim.step(.1);sim.step(.1);sim.step(.1)
	var held:={}
	for car: Sim.Car in sim.cars:
		if car.lane==sim.lanes[0] and car.s<=LINE+.06:held[car]=true
	var t:=0.0
	while t<40.0:
		sim.step(.1);t+=.1
		var problem:=_trespass(sim,held)
		if not problem.is_empty():return "at %.1f s: %s" % [t,problem]
	sim.set_crossings({CROSSING:[Gates.STATE_OPEN,0.0]})
	t=0.0
	while t<90.0:
		sim.step(.1);t+=.1
	var left:=0
	for car in held:
		if car.lane==sim.lanes[0] and car.s<CLEAR and not car.edge:left+=1
	return true if left==0 else "%d of the queue's vehicles are still short of the far gate 90 s after it opened" % left

func test_a_queue_is_not_made_where_the_camera_would_see_it_appear():
	var sim:=_sim(120.0)
	sim.amount=0.0   # no traffic of its own: only a seeding could put anyone there
	sim.set_crossings({CROSSING:[Gates.STATE_CLOSED,1.0]})
	sim._warmed_at=-100.0
	for i in 12:sim.step(.1)
	sim.amount=1.0
	for i in 12:sim.step(.1)
	var count:=0
	for car: Sim.Car in sim.lanes[0].cars:
		if car.v<.05 and car.s<=LINE+.06:count+=1
	return true if count==0 else "%d vehicles appeared at a gate 120 m in front of the camera" % count

func test_the_same_gate_at_the_same_hour_has_the_same_queue():
	var rows:=[]
	for seed_value in [3,99]:
		var sim:=_sim(500.0,7.5,seed_value)
		sim.set_crossings({CROSSING:[Gates.STATE_CLOSED,1.0]})
		sim._seed_lane(sim.lanes[0],sim.lanes[0].stops[0])
		var row:=[]
		for car: Sim.Car in sim.lanes[0].cars:row.append([car.kind,car.figure,snappedf(car.s,.01),snappedf(car.side,.01)])
		rows.append(row)
	if rows[0].is_empty():return "no queue"
	return true if rows[0]==rows[1] else "two runs seeded different queues (%d and %d standing)" % [rows[0].size(),rows[1].size()]

func test_a_two_wheeler_goes_round_the_queue_to_the_front():
	var sim:=_sim(120.0)
	sim.amount=0.0
	sim.set_crossings({CROSSING:[Gates.STATE_CLOSED,1.0]})
	var lane: Sim.Lane=sim.lanes[0]
	var cars:=[]
	for i in 3:cars.append(sim.place(lane,LINE-i*6.0,0,0.0))
	var bike:=sim.place(lane,LINE-40.0,4,6.0)
	var t:=0.0
	while t<40.0:
		sim.step(.1);t+=.1
		if bike.s>LINE+.06:return "the motorcycle went past the stop line (%.2f m)" % (bike.s-LINE)
	if bike.s<(cars[1] as Sim.Car).s:return "the motorcycle stayed at the back (%.1f m, the cars at %.1f, %.1f, %.1f)" % [bike.s,cars[0].s,cars[1].s,cars[2].s]
	for car: Sim.Car in cars:
		var overlap: bool=bike.s-bike.length<car.s and car.s-car.length<bike.s
		if overlap and absf(bike.side-car.side)<Sim.HALF_WIDTH[0]+Sim.HALF_WIDTH[4]:return "the motorcycle stands in a car (%.2f m across from it)" % absf(bike.side-car.side)
	if bike.side>lane.width*.5-Lanes.lane_offset(lane.width):return "the motorcycle stands off the road"
	if bike.side<-(Lanes.lane_offset(lane.width)+.3):return "the motorcycle stands on the wrong side of the road (%.2f)" % bike.side
	# The gate opens: it goes, and takes its own line again.
	sim.set_crossings({CROSSING:[Gates.STATE_OPEN,0.0]})
	t=0.0
	while t<30.0 and bike.lane==lane:
		sim.step(.1);t+=.1
	return true if bike.lane!=lane or absf(bike.side-.75)<.05 else "the motorcycle still rides %.2f m off its line 30 s after the gate opened" % absf(bike.side-.75)

func test_cyclists_and_people_on_foot_keep_the_edge_and_hold_nobody_up():
	var sim:=_sim(120.0)
	sim.amount=0.0
	sim.set_crossings({CROSSING:[Gates.STATE_OPEN,0.0]})
	sim.crossing_state[CROSSING].open_since=-100.0
	var lane: Sim.Lane=sim.lanes[0]
	var edge:=lane.width*.5-Lanes.lane_offset(lane.width)
	var rider:=sim.place(lane,60.0,RoadLife.CYCLE,4.0)
	var walker:=sim._walker(lane,80.0,0,1.2)
	var car:=sim.place(lane,30.0,0,10.0)
	if not rider.edge or not walker.edge:return "a cyclist or a walker is not at the road's edge"
	if walker.side<edge+.2:return "the walker is on the tarmac (%.2f m inside the edge)" % (edge-walker.side)
	if rider.side>edge or rider.side<edge-.6:return "the cyclist rides %.2f m from the tarmac's edge" % (edge-rider.side)
	for i in 100:sim.step(.1)
	if car.lane==lane and car.s<rider.s:return "the car is still behind the cyclist after 10 s (%.0f m, the cyclist at %.0f)" % [car.s,rider.s]
	if rider.v<2.5 or rider.v>6.0:return "the cyclist rides at %.1f m/s" % rider.v
	if walker.v<.7 or walker.v>1.6:return "the walker walks at %.1f m/s" % walker.v
	# Over the crossing's deck the walker comes onto the tarmac, and back to the verge after.
	var w2:=sim._walker(lane,LINE+4.0,0,1.2)
	for i in 30:sim.step(.1)
	if w2.side>edge-.2:return "the walker is %.2f m off the tarmac over the tracks" % (w2.side-edge)
	return true

func test_people_only_walk_roads_that_lie_on_the_ground():
	var sim:=_sim(100.0)
	(sim.lanes[1] as Sim.Lane).walk=false   # a bridge's approach
	sim.set_crossings({CROSSING:[Gates.STATE_OPEN,0.0]})
	sim.hour=8.5
	sim._populate_walkers(60,false)
	var on_foot:=0
	for car: Sim.Car in sim.cars:
		if car.figure<0:continue
		on_foot+=1
		if car.lane==sim.lanes[1]:return "someone walks beside a bridge's deck"
		if car.figure>=RoadLife.FIGURES.size():return "an unknown figure %d" % car.figure
	if on_foot==0:return "nobody walks a state highway through a town at half past eight"
	# At school time many of those walking are children, and they come in groups; none at night.
	var children:=0
	for i in 300:
		if sim._figure()==RoadLife.SCHOOL:children+=1
	if children<20:return "%d of 300 walkers are schoolchildren at school time" % children
	sim.clear_cars();sim.warmed=true
	var group:=0
	for i in 200:
		sim.clear_cars();sim.warmed=true
		sim.rng.seed=i
		var placed:=sim._spawn_walkers(sim.lanes[0],false)
		if placed>0 and (sim.cars[0] as Sim.Car).figure==RoadLife.SCHOOL:group=maxi(group,placed)
	if group<3:return "schoolchildren walk at most %d together" % group
	sim.hour=2.0
	for i in 300:
		if sim._figure()==RoadLife.SCHOOL:return "a schoolchild walks the road at two in the morning"
	return true

func test_someone_caught_on_the_crossing_is_off_it_before_the_barriers_are_down():
	var sim:=_sim(100.0)
	sim.amount=0.0
	sim.set_crossings({CROSSING:[Gates.STATE_OPEN,0.0]})
	sim.crossing_state[CROSSING].open_since=-100.0
	var lane: Sim.Lane=sim.lanes[0]
	var inside:=sim._walker(lane,LINE+.3,5,1.0)    # an elder, just past the line
	var short:=sim._walker(lane,LINE-.4,0,1.2)     # another, just short of it
	# The warning (10 s of the train's running at least), then the barriers.
	var t:=0.0
	while t<30.0:
		sim.set_crossings({CROSSING:[Gates.STATE_WARNING,0.0] if t<10.0 else [Gates.STATE_CLOSED,1.0]})
		sim.step(.1);t+=.1
		if short.s>LINE+.06:return "the walker short of the line went on after the warning (%.2f m)" % (short.s-LINE)
		if t>=10.0 and inside.lane==lane and inside.s-inside.length<CLEAR and inside.s>LINE:return "the walker is still on the crossing (%.1f m of %.1f) with the barriers down" % [inside.s-LINE,CLEAR-LINE]
	return true

func test_the_gateman_stands_by_the_gate_and_shows_his_flag_while_it_is_shut():
	var sim:=_sim(60.0)
	sim.amount=0.0
	sim.night=1.0
	sim.set_crossings({CROSSING:[Gates.STATE_OPEN,0.0]})
	sim.crossing_state[CROSSING].open_since=-100.0
	sim.step(.1)
	var slot: Array=sim.people[RoadLife.GATEMAN]
	if int(slot[1])+int(slot[3])!=1:return "%d gatemen at one crossing" % (int(slot[1])+int(slot[3]))
	if sim.flag_count!=0 or sim.glow_count!=0:return "the flag (%d) or the lamp (%d) shows with the gate open" % [sim.flag_count,sim.glow_count]
	# Where he stands: off the road on its right, on the road's side of the gate.
	var data: PackedFloat32Array=slot[0] if int(slot[1])==1 else slot[2]
	var x: float=data[3];var z: float=data[11]
	if x>ENTER-.5 or x<ENTER-4.0:return "the gateman stands %.1f m from the gate along the road" % (ENTER-x)
	if absf(z)<7.5*.5+.3:return "the gateman stands on the road (%.2f m from its middle)" % absf(z)
	sim.set_crossings({CROSSING:[Gates.STATE_WARNING,0.0]})
	for i in 12:sim.step(.1)
	if sim.flag_count!=1:return "%d flags a second after the warning began" % sim.flag_count
	if sim.glow_count!=1:return "%d lamps at night" % sim.glow_count
	var flag: PackedFloat32Array=sim.flags
	if Vector2(flag[3]-x,flag[11]-z).length()>.8 or flag[7]<1.0 or flag[7]>1.8:return "the flag is %.2f m from the gateman, %.2f m up" % [Vector2(flag[3]-x,flag[11]-z).length(),flag[7]]
	sim.set_crossings({CROSSING:[Gates.STATE_OPEN,0.0]})
	for i in 30:sim.step(.1)
	return true if sim.flag_count==0 else "the flag still shows 3 s after the gate opened"

func test_buffers_carry_each_vehicle_s_speed_for_the_shader_to_run_it_on():
	var sim:=_sim(60.0)
	sim.amount=0.0
	sim.set_crossings({CROSSING:[Gates.STATE_OPEN,0.0]})
	var car:=sim.place(sim.lanes[0],200.0,0,10.0)
	car.want=10.0
	sim.step(0.0)
	if int(sim.buffers[0][1])!=1:return "the car is not drawn near"
	var data: PackedFloat32Array=sim.buffers[0][0]
	var a: float=data[15]
	var speed:=floorf(a/64.0)*.0625
	var code:=fmod(a,64.0)
	if absf(speed-10.0)>.2:return "the buffer says %.2f m/s for a car at 10" % speed
	if int(code)%16!=car.accent or (code>=16.0)!=car.braking:return "accent and braking lost beside the speed (%.0f)" % code
	# The people's shader for the roads takes the two additions (or the roads fall back to steps).
	var plain:=ShaderMaterial.new()
	plain.shader=Figures.SHADER
	var made:=RoadLife.people_material(plain,Transform3D.IDENTITY)
	if made==null:return "the people shader no longer has the places road life adds to (people on roads then move in tenth-second steps)"
	return true if made.shader.code.contains("road_age") and made.shader.code.contains("road_pace") else "the roads' people shader lacks its additions"

func test_the_off_switch_leaves_the_traffic_as_it_was():
	RoadLife.enabled=false
	var sim:=_sim()
	sim.set_crossings({CROSSING:[Gates.STATE_CLOSED,1.0]})
	for i in 12:sim.step(.1)
	sim.warmed=false
	sim.step(.1)
	var problem:=""
	for car: Sim.Car in sim.cars:
		if car.edge or car.figure>=0 or car.kind==RoadLife.CYCLE:problem="a cyclist or a walker with road life off"
		if car.held:problem="a vehicle in a queue slot with road life off"
	if sim.flag_count!=0:problem="a flag with road life off"
	for slot: Array in sim.people:
		if int(slot[1])+int(slot[3])!=0:problem="people drawn with road life off"
	var car:=sim.place(sim.lanes[1],100.0,0,10.0)
	sim.step(0.0)
	for k in Vehicles.ORDER.size():
		var data: PackedFloat32Array=sim.buffers[k][0]
		for i in int(sim.buffers[k][1]):
			if data[i*Sim.STRIDE+15]>=64.0:problem="a speed in the buffer with road life off"
	RoadLife.enabled=true
	return true if problem.is_empty() else problem

func test_the_bicycle_is_light_and_unlit():
	var meshes: Dictionary=Vehicles.meshes("cycle")
	if int(meshes.near_triangles)>700 or int(meshes.far_triangles)>60:return "the bicycle has %d / %d triangles" % [meshes.near_triangles,meshes.far_triangles]
	if not (Vehicles.LAMPS.cycle.head as Array).is_empty():return "the bicycle has a headlamp"
	if Vehicles.ORDER[RoadLife.CYCLE]!="cycle":return "RoadLife.CYCLE is not the bicycle's place in Vehicles.ORDER"
	if Sim.MIX[0].size()!=Vehicles.ORDER.size() or Sim.HALF_WIDTH.size()!=Vehicles.ORDER.size() or Sim.DRAW.size()!=Vehicles.ORDER.size():return "a table in the traffic lacks the bicycle's entry"
	return true

func test_a_bus_calls_at_its_stop_and_those_waiting_get_on():
	var sim:=_sim(60.0)
	sim.amount=0.0
	sim.set_crossings({CROSSING:[Gates.STATE_OPEN,0.0]})
	sim.crossing_state[CROSSING].open_since=-100.0
	var lane: Sim.Lane=sim.lanes[0]
	var stop:={id=lane.id*8,s=200.0,n=5,seed=4242,here=-1,bus_from=-100.0,bus_until=-100.0,door_s=0.0,door_side=0.0}
	lane.halts.append(stop);sim.halt_lanes.append(lane)
	sim.amount=1.0;sim.step(0.0);sim.amount=0.0
	var waiting:=func()->int:
		var count:=0
		for k in RoadLife.FIGURES.size():
			if k!=RoadLife.GATEMAN:count+=int(sim.people[k][1])+int(sim.people[k][3])
		return count+int(sim.people[RoadLife.GATEMAN][1])+int(sim.people[RoadLife.GATEMAN][3])-1   # (less the gateman)
	var before: int=waiting.call()
	if before<3:return "%d people wait at a stop for five at half past eight" % before
	# Where they stand: on the verge, not on the tarmac, not past the stop.
	var edge:=lane.width*.5+0.0
	for k in RoadLife.FIGURES.size():
		for index in [0,2]:
			var data: PackedFloat32Array=sim.people[k][index]
			for i in int(sim.people[k][index+1]):
				var x: float=data[i*Sim.STRIDE+3];var z: float=data[i*Sim.STRIDE+11]
				if x>205.0 or x<180.0:continue   # (the gateman)
				if absf(z)<edge+.2:return "someone waits on the tarmac (%.2f m from the road's middle)" % absf(z)
	var bus:=sim.place(lane,120.0,6,8.0)
	var accent:=0
	while posmod(hash([int(stop.id),accent,roundi(bus.want*100.0)]),10)<3:accent+=1
	bus.accent=accent
	var behind:=sim.place(lane,100.0,0,8.0)
	var stood:=0.0;var t:=0.0;var least: int=before
	while t<60.0 and bus.lane==lane and bus.s<260.0:
		sim.amount=1.0;sim.step(.1);sim.amount=0.0;t+=.1
		if bus.v<.2 and bus.s>190.0 and bus.s<=200.5:stood+=.1
		if bus.s>200.5 and stood<.5:return "the bus ran by its stop"
		if behind.s>bus.s-bus.length+.01 and behind.lane==lane and bus.lane==lane:return "the car behind ran into the bus"
		least=mini(least,waiting.call())
	if stood<4.0:return "the bus stood %.1f s at its stop" % stood
	if stood>25.0:return "the bus stood %.1f s at its stop" % stood
	if least!=0:return "%d people are still at the stop after the bus has gone" % least
	if bus.s<240.0:return "the bus never left its stop (%.0f m after 60 s)" % bus.s
	return true

func test_stops_and_parked_things_keep_clear_of_crossings_and_are_the_same_each_time():
	var made:=func(seed_value: int,width: float)->Array:
		var pts:=PackedVector3Array()
		for i in 101:pts.append(Vector3(i*4.0,0,0))
		var lanes:=[]
		for k in 2:lanes.append({pts=pts,walk=true,stops=[{s=200.0,enter=201.7,clear=214.0}]})
		Lanes._bus_stops(lanes,2,width,seed_value)
		Lanes._parked(lanes,2,width,.9,"secondary",seed_value)
		return lanes
	var stops:=0;var lorries:=0;var bikes:=0
	for n in 400:
		var seed_value:=hash([n,"piece"])
		var lanes: Array=made.call(seed_value,6.5)
		var again: Array=made.call(seed_value,6.5)
		var edge:=6.5*.5-Lanes.lane_offset(6.5)
		for k in 2:
			var lane: Dictionary=lanes[k]
			if str(lane.get("halts",[]))!=str(again[k].get("halts",[])) or str(lane.parks)!=str(again[k].parks):return "the same piece of road got different stops or parked things"
			for h: Dictionary in lane.get("halts",[]):
				stops+=1
				if float(h.s)>170.0 and float(h.s)<239.0:return "a bus stop %.0f m from a level crossing" % absf(float(h.s)-207.0)
				if int(h.n)<2 or int(h.n)>6:return "%d people wait at a stop" % int(h.n)
			for park: Dictionary in lane.parks:
				if float(park.s)>189.0 and float(park.s)<225.0:return "something parked %.0f m from a level crossing" % absf(float(park.s)-207.0)
				if int(park.kind)==8:
					lorries+=1
					for h: Dictionary in lane.get("halts",[]):
						if absf(float(h.s)-float(park.s))<30.0:return "a lorry parked at a bus stop"
					if lane.zones.is_empty():return "traffic is not sent round a parked lorry"
				elif int(park.kind)==RoadLife.PARKED_BIKE:
					bikes+=1
					if float(park.side)<edge+1.2 or float(park.side)>edge+1.6:return "a motorcycle parked %.2f m from the tarmac's edge" % (float(park.side)-edge)
	if stops<100 or bikes<400 or lorries<8:return "%d stops, %d parked motorcycles, %d lorries on 400 pieces of town road" % [stops,bikes,lorries]
	# Not on a narrow road, not on a bridge, not out of town.
	var narrow: Array=made.call(1234,4.0)
	if not (narrow[0].get("halts",[]) as Array).is_empty():return "a bus stop on a 4 m lane"
	for seed_value in range(1000,1100):
		var pts:=PackedVector3Array()
		for i in 101:pts.append(Vector3(i*4.0,0,0))
		var lanes:=[{pts=pts,walk=false,stops=[]},{pts=pts,walk=false,stops=[]}]
		Lanes._bus_stops(lanes,2,6.5,seed_value);Lanes._parked(lanes,2,6.5,.9,"secondary",seed_value)
		if lanes[0].has("halts") or not (lanes[0].parks as Array).is_empty():return "a stop or something parked beside a bridge's deck"
		lanes=[{pts=pts,walk=true,stops=[]},{pts=pts,walk=true,stops=[]}]
		Lanes._parked(lanes,2,6.5,.05,"secondary",seed_value)
		if not (lanes[0].parks as Array).is_empty():return "something parked along a road out in the country"
	return true

func test_traffic_goes_round_a_parked_lorry_on_its_own_side_of_the_road():
	var sim:=_sim(60.0)
	sim.amount=0.0
	sim.set_crossings({CROSSING:[Gates.STATE_OPEN,0.0]})
	sim.crossing_state[CROSSING].open_since=-100.0
	var lane: Sim.Lane=sim.lanes[0]
	var edge:=lane.width*.5-Lanes.lane_offset(lane.width)
	var free:=edge+.35-1.23
	lane.zones=[{s0=140.0,s1=156.0,free=free}]
	sim._park(lane,[{kind=8,s=150.0,side=edge+.35,yaw=0.0,paint=5}])
	sim.park_lanes.append(lane)
	var bus:=sim.place(lane,60.0,6,9.0)
	var t:=0.0;var nearest:=INF
	while t<30.0 and bus.lane==lane and bus.s<200.0:
		sim.step(.1);t+=.1
		if bus.s>146.2 and bus.s-bus.length<153.8:nearest=minf(nearest,free-(bus.side+Sim.HALF_WIDTH[6]))
		if bus.side<-(Lanes.lane_offset(lane.width)-Sim.HALF_WIDTH[6])-.06:return "the bus went over the centre line (%.2f)" % bus.side
	if nearest<.1:return "the bus passed %.2f m from the parked lorry's side" % nearest
	if bus.s<190.0:return "the bus is stuck behind the parked lorry (%.0f m)" % bus.s
	for i in 80:sim.step(.1)
	if bus.lane==lane and absf(bus.side-Sim._side(bus,lane))>.05:return "the bus did not come back to its line after the lorry (%.2f)" % bus.side
	# Someone walking the verge goes round the lorry between it and the traffic, and back.
	var walker:=sim._walker(lane,138.0,0,1.2)
	var out:=INF
	for i in 200:
		sim.step(.1)
		if walker.s>146.5 and walker.s<153.5:out=minf(out,free-walker.side)
	if out<.2 or out>.5:return "the walker passed %.2f m from the lorry's side" % out
	if walker.lane==lane and walker.s>160.0 and walker.side<edge+.2:return "the walker stayed on the road after the lorry (%.2f)" % (walker.side-edge)
	# The lorry itself is drawn, standing.
	sim.step(0.0)
	return true if int(sim.buffers[8][1])+int(sim.buffers[8][3])==1 else "the parked lorry is not drawn"

func test_a_busy_gate_through_four_closures_never_has_anyone_between_lowered_barriers():
	var sim:=_sim(60.0)
	sim.hour=8.5;sim.amount=1.0
	sim.set_crossings({CROSSING:[Gates.STATE_OPEN,0.0]})
	sim.crossing_state[CROSSING].open_since=-100.0
	sim.warm(20.0)
	var t:=0.0;var kinds:={}
	var far_gate:=CLEAR-1.4
	while t<400.0:
		var phase:=fmod(t,100.0)
		# Open 45 s, the warning 10 s, the barriers coming down for 1.2 s and down till 85 s, then up.
		var row:=[Gates.STATE_OPEN,0.0]
		if phase>=45.0 and phase<55.0:row=[Gates.STATE_WARNING,0.0]
		elif phase>=55.0 and phase<85.0:row=[Gates.STATE_CLOSED,clampf((phase-55.0)/1.2,0.0,1.0)]
		elif phase>=85.0 and phase<86.2:row=[Gates.STATE_OPEN,1.0-(phase-85.0)/1.2]
		sim.set_crossings({CROSSING:row})
		sim.step(.1);t+=.1
		for lane: Sim.Lane in sim.lanes:
			var st: Dictionary=lane.stops[0]
			for car: Sim.Car in lane.cars:
				kinds["foot" if car.figure>=0 else Vehicles.ORDER[car.kind]]=true
				var between: bool=car.s>float(st.enter)+.05 and car.s-car.length<float(st.clear)-1.4
				if phase>=57.0 and phase<85.0 and between:
					return "%s between the lowered barriers at %.1f s (%.1f m past the near one)" % ["someone on foot" if car.figure>=0 else Vehicles.ORDER[car.kind],t,car.s-float(st.enter)]
				# Nobody starts across from the warning on: whoever is short of the line stays short of it.
				if phase>=45.3 and phase<85.0 and car.s>float(st.s)+.06 and car.s<float(st.enter) and car.v>.05 and car.s-car.v*.1<=float(st.s)+.06:
					return "%s went over the stop line at %.1f s, after the warning" % ["someone on foot" if car.figure>=0 else Vehicles.ORDER[car.kind],t]
	for need in ["foot","cycle","motorcycle","hatchback"]:
		if not kinds.has(need):return "the run never had a %s at the gate" % need
	return true

func test_a_buffer_that_did_not_change_is_marked_so_the_node_sends_nothing():
	var sim:=_sim(60.0)
	sim.amount=0.0
	sim.set_crossings({CROSSING:[Gates.STATE_CLOSED,1.0]})
	var lane: Sim.Lane=sim.lanes[0]
	sim.place(lane,LINE,0,0.0)
	sim.place(lane,LINE-8.0,4,0.0)
	for i in 200:sim.step(.1)   # (the motorcycle goes round the car to the line first)
	var car: Array=sim.buffers[0];var bike: Array=sim.buffers[4]
	if int(car[1])!=1 or int(bike[1])!=1:return "the standing car and motorcycle are not drawn near"
	if not car[4] or not bike[4]:return "a standing queue's buffers are not marked unchanged"
	if not sim.same[4]:return "the flag's buffer is not marked unchanged while the gate stays shut"
	var mover:=sim.place(sim.lanes[1],100.0,0,8.0)
	sim.step(.1);sim.step(.1)
	if car[4+(0 if int(car[1])==2 else 1)] and car[4]:return "the cars' buffer is marked unchanged with a car moving"
	if not bike[4]:return "the motorcycles' buffer lost its mark though none moved"
	RoadLife.enabled=false
	sim.step(.1);sim.step(.1)
	var marked: bool=bike[4]
	RoadLife.enabled=true
	return true if not marked else "buffers are marked unchanged with road life off (the old traffic sent every buffer every step)"

func test_people_at_the_gate_walk_over_together_once_it_opens():
	var sim:=_sim(60.0)
	sim.amount=0.0
	sim.set_crossings({CROSSING:[Gates.STATE_CLOSED,1.0]})
	var lane: Sim.Lane=sim.lanes[0]
	var people:=[]
	for k in 4:
		var person:=sim._walker(lane,LINE-.1-.7*k,0,0.0)
		person.seed=.25
		people.append(person)
	for i in 30:sim.step(.1)
	for person: Sim.Car in people:
		if person.s>LINE+.06:return "someone on foot went past the line of a shut gate"
	sim.set_crossings({CROSSING:[Gates.STATE_OPEN,0.0]})
	for i in 300:sim.step(.1)
	for person: Sim.Car in people:
		if person.lane==lane and person.s<CLEAR:return "30 s after the gate opened someone still stands short of the far side (%.1f m past the line)" % (person.s-LINE)
	return true

class Ground:
	var road_profiles=null
	var road_reservations=null
	var rail:=100.0
	func ground_at(_x: float,_z: float) -> float:return 0.0
	func nearest_rail(_x: float,_z: float) -> Dictionary:return {distance=rail}

func test_nobody_walks_waits_or_parks_on_a_verge_beside_the_track():
	var lanes_of:=func(rail: float)->Dictionary:
		var c:=Lanes.Context.new()
		c.geo=Ground.new();c.geo.rail=rail
		var points: Array[Vector3]=[]
		for i in 101:points.append(Vector3(i*4.0,0,0))
		var flags: Array[bool]=[]
		flags.resize(points.size());flags.fill(false)
		return Lanes._lanes(c,{id="w7",tags={highway="secondary"}},{points=points,profiled=flags,start_junction=false,end_junction=false},[],[])
	var far: Dictionary=lanes_of.call(60.0)
	if far.is_empty() or not far.lanes[0].walk or not far.lanes[1].walk:return "a road 60 m from the railway is not one to walk"
	# 6.5 m wide: its verge reaches 4.75 m from the centre line; a track 8 m away is under 4.5 m from it.
	var near: Dictionary=lanes_of.call(8.0)
	for lane: Dictionary in near.lanes:
		if lane.walk:return "people may walk a verge 3.25 m from a track"
		if lane.has("halts"):return "a bus stop on a verge beside the track"
		if not (lane.parks as Array).is_empty():return "something parked on a verge beside the track"
	# A bridge's approach (engineered heights): no walking either.
	var c:=Lanes.Context.new()
	c.geo=Ground.new()
	var points: Array[Vector3]=[]
	for i in 101:points.append(Vector3(i*4.0,0,0))
	var raised: Array[bool]=[]
	raised.resize(points.size());raised.fill(true)
	var bridge: Dictionary=Lanes._lanes(c,{id="w8",tags={highway="secondary"}},{points=points,profiled=raised,start_junction=false,end_junction=false},[],[])
	return true if not bridge.lanes[0].walk else "people may walk beside a bridge's deck"

func test_people_beside_the_road_stand_on_the_ground_there_not_at_the_road_s_height():
	var sim:=_sim(60.0)
	sim.amount=0.0
	sim.set_crossings({CROSSING:[Gates.STATE_OPEN,0.0]})
	var lane: Sim.Lane=sim.lanes[0]
	var verge:=PackedFloat32Array();verge.resize(lane.pts.size());verge.fill(.6)   # a bank 0.6 m over the road
	lane.verge=verge
	var edge:=lane.width*.5-Lanes.lane_offset(lane.width)
	if absf(Sim._foot(lane,100.0,edge+.5,0.0)-.6)>.001:return "someone on the verge stands at %.2f m, the ground there is at 0.6" % Sim._foot(lane,100.0,edge+.5,0.0)
	if absf(Sim._foot(lane,100.0,edge-.4,0.0))>.001:return "someone on the tarmac stands at %.2f m, the road is at 0" % Sim._foot(lane,100.0,edge-.4,0.0)
	var walker:=sim._walker(lane,100.0,0,1.2)
	sim.step(0.0)
	var slot: Array=sim.people[0]
	var data: PackedFloat32Array=slot[0] if int(slot[1])>0 else slot[2]
	if int(slot[1])+int(slot[3])!=1:return "the walker is not drawn"
	# (The nearer file walks a quarter metre off the tarmac, where the bank is nearly at its height.)
	return true if data[7]>.45 and data[7]<.61 else "the walker on the verge is drawn at %.2f m" % data[7]

func test_a_long_queue_backs_up_along_the_road_that_leads_to_a_short_approach():
	var sim:=Sim.new(5)
	sim.anchored=true;sim.warmed=true;sim.amount=1.0;sim.hour=8.5
	sim.camera=Vector2(-400,0);sim.forward=Vector2(1,0)
	var line:=func(x0: float,x1: float,z: float)->PackedVector3Array:
		var pts:=PackedVector3Array()
		var n:=maxi(2,int(absf(x1-x0)/4.0)+1)
		for i in n:pts.append(Vector3(lerpf(x0,x1,i/float(n-1)),0,z))
		return pts
	var caps:=func(pts: PackedVector3Array)->PackedFloat32Array:
		var c:=PackedFloat32Array();c.resize(pts.size());c.fill(40.0);return c
	# 200 m of state highway, then (a side lane joins) 36 m more up to the gate.
	var a0: PackedVector3Array=line.call(0.0,196.0,-1.9);var a1: PackedVector3Array=line.call(196.0,0.0,1.9)
	var b0: PackedVector3Array=line.call(204.0,260.0,-1.9);var b1: PackedVector3Array=line.call(260.0,204.0,1.9)
	var stop:={crossing=CROSSING,s=30.0,enter=31.7,clear=44.0,with_road=true}
	sim.add_tile(Vector2i.ZERO,{pieces=[
		{cls=1,width=7.5,town=.5,tamil=false,way="a",lanes=[
			{pts=a0,caps=caps.call(a0),from=Vector2i(0,0),to=Vector2i(400,0),from_junction=false,to_junction=true,stops=[],walk=true},
			{pts=a1,caps=caps.call(a1),from=Vector2i(400,0),to=Vector2i(0,0),from_junction=true,to_junction=false,stops=[],walk=true}]},
		{cls=1,width=7.5,town=.5,tamil=false,way="b",lanes=[
			{pts=b0,caps=caps.call(b0),from=Vector2i(400,0),to=Vector2i(520,0),from_junction=true,to_junction=false,stops=[stop],walk=true},
			{pts=b1,caps=caps.call(b1),from=Vector2i(520,0),to=Vector2i(400,0),from_junction=false,to_junction=true,stops=[],walk=true}]}]})
	sim.set_crossings({CROSSING:[Gates.STATE_CLOSED,1.0]})
	for i in 6:sim.step(.1)
	var approach: Sim.Lane=sim.lanes[2];var before: Sim.Lane=sim.lanes[0]
	var on_approach:=0;var behind:=0
	for car: Sim.Car in approach.cars:
		if not car.edge:on_approach+=1
		if car.s>float(stop.s)+.06:return "seeded beyond the stop line"
	for car: Sim.Car in before.cars:
		if car.edge or car.v>.05:continue
		behind+=1
		if car.next!=approach:return "a vehicle of the backed-up queue is not bound for the gate"
		if car.s>before.length+.01:return "a vehicle stands in the junction"
	if on_approach<3:return "%d vehicles on a 30 m approach" % on_approach
	if behind<3:return "the queue did not back up along the road (%d behind the junction, %d on the approach)" % [behind,on_approach]
	# They wait there, and do not run into each other or onto the crossing.
	for i in 300:
		sim.step(.1)
		for car: Sim.Car in approach.cars:
			if car.s>float(stop.s)+.06:return "a vehicle of the backed-up queue passed the stop line of the shut gate"
	return true

## The new people on two-wheelers (road_life.gd RIDERS) hold the grips of road_vehicles.gd's machines, and put a foot down when they wait.
func test_riders_hold_the_bars_and_put_a_foot_down():
	const Motion:=preload("res://game/passenger_motion.gd")
	const People:=preload("res://game/passenger_people.gd")
	if not People.on or not People.any():return true
	var grips:={motorcycle=Vector3(.28,1.02,-.33),scooter=Vector3(.28,1.05,-.49),cycle=Vector3(.23,.95,-.36),auto_rickshaw=Vector3(.28,1.06,-.70)}
	for kind: String in RoadLife.RIDERS:
		for one: Array in RoadLife.RIDERS[kind]:
			var sex:="w" if str(one[0]).begins_with("woman") else "m"
			for clip: String in [one[1],one[1]+"_stop"]:
				for side in ["L","R"]:
					var want: Vector3=grips[kind];if side=="L":want.x=-want.x
					var is_at: Vector3=Motion.bone_in(sex,"prop_"+side,clip).origin+one[2]
					if is_at.distance_to(want)>.09:return "%s, %s: the %s hand is at %s, the grip at %s" % [kind,clip,side,is_at,want]
			var foot: float=(Motion.bone_in(sex,"foot_L",one[1]+"_stop").origin+one[2]).y
			if kind!="auto_rickshaw" and (foot<.05 or foot>.20):return "%s: the ankle of a waiting rider is %.2f m over the road" % [kind,foot]
		var riders:=RoadLife.riders(kind)
		if riders.size()!=RoadLife.RIDERS[kind].size()*(3 if kind in ["motorcycle","scooter"] else 2):return "%s has %d pieces of riders" % [kind,riders.size()]
		if kind!="auto_rickshaw" and Vehicles.meshes(kind).bare.get_aabb().end.y>1.35:return "somebody made of boxes still rides the %s" % kind
	return true
