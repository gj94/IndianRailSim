extends "res://game/road_traffic_sim.gd"
## Road life in the traffic's step (docs/road-life.md, game/road_life.gd): the queue standing
## at a level crossing found shut, two-wheelers going round a queue to its front, the
## gateman and his flag, people on foot, cyclists, buses calling at stops where people wait,
## parked things and how traffic and walkers go round them. game/geographic_road_traffic.gd
## runs this script in place of the traffic's own when road life is on; the traffic's script
## calls these at its hooks and carries the fields (Car.side_to, .held, .figure ..., Lane.walk,
## .halts, .parks ...). Pure logic, on the traffic's worker thread; tests/test_road_life.gd.

## Where a vehicle keeps across its lane. A two-wheeler stopped behind something wider in a
## shut crossing's queue goes round it (by the left edge where the road is wide enough, else
## by the right, at most a wheel over the centre line) and stands in that slot; once the
## queue moves, everyone eases back to their own line, those abreast of another only after
## they have sorted themselves out along the road. People on foot come onto the tarmac's
## edge to go over a crossing's deck.
func _keep_side(car: Car,leader: Car,gap: float,shut: float,dt: float) -> void:
	var lane: Lane=car.lane
	if car.held:
		if shut==INF and car.v>2.0:car.held=false
		elif car.side!=car.slot:car.side=move_toward(car.side,car.slot,1.1*dt)
		return
	if car.edge and not lane.stops.is_empty():
		var on_deck:=false
		for st: Dictionary in lane.stops:
			if car.s>float(st.s)-10.0 and car.s<float(st.clear)+6.0:on_deck=true
		var tarmac:=lane.width*.5-Lanes.lane_offset(lane.width)
		# On foot: one file at the tarmac's edge (two on a wider road); a bicycle inside them.
		if car.figure>=0:car.side_to=tarmac-.35-(.5*floorf(car.seed*2.0) if lane.width>=5.0 else 0.0) if on_deck else _side(car,lane)
		else:car.side_to=tarmac-_walk_strip(lane)-.4 if on_deck else _side(car,lane)
	# Past something parked on the verge: out onto the road's edge and round it.
	if car.figure>=0 and not lane.walk_zones.is_empty():
		car.side_to=_side(car,lane) if lane.stops.is_empty() else car.side_to
		for z: Array in lane.walk_zones:
			if car.s>float(z[0]) and car.s<float(z[1]):car.side_to=float(z[2])-(.45*floorf(car.seed*2.0) if z[3] else 0.0)
	if shut<70.0 and leader!=null and gap<3.5 and car.v<2.5 and leader.v<.5 and not car.edge and _slim(car.kind) and not _slim(leader.kind):
		var offset:=Lanes.lane_offset(lane.width)
		var need: float=HALF_WIDTH[leader.kind]+HALF_WIDTH[car.kind]+.14
		if leader.side+need<=lane.width*.5-offset-.4-_walk_strip(lane):car.slot=leader.side+need;car.held=true
		elif leader.side-need>=-(offset+.25):car.slot=leader.side-need;car.held=true
		return
	# Round something parked at the edge (a lorry being unloaded), never over the centre line.
	if not lane.zones.is_empty() and not car.edge:
		var limit:=INF
		for z: Dictionary in lane.zones:
			if car.s>float(z.s0) and car.s-car.length<float(z.s1):limit=minf(limit,float(z.free)-HALF_WIDTH[car.kind]-.62)
		if limit<INF:
			car.side_to=minf(car.side_to,maxf(limit,-(Lanes.lane_offset(lane.width)-HALF_WIDTH[car.kind]-.05)));car.swerved=true
		elif car.swerved:
			car.swerved=false;car.side_to=_side(car,lane)
	if car.side!=car.side_to and car.v>.6:
		# Abreast of another: the one behind drops back first, then both take their line.
		var list: Array=lane.cars
		var at:=list.find(car)
		var abreast:=false
		for j in [at-1,at+1,at+2]:
			if j<0 or j>=list.size() or j==at:continue
			var other: Car=list[j]
			if other.edge!=car.edge or not _beside(car,other):continue
			if other.s-other.length<car.s+1.0 and car.s-car.length<other.s+1.0:
				abreast=true
				if other.s>car.s:car.v=maxf(0.0,car.v-2.0*dt)
		if not abreast:car.side=move_toward(car.side,car.side_to,.9*dt)

## The strip at the tarmac's edge that people on foot keep at a crossing (one file, or two on
## a road 5 m wide or more); 0 on a road nobody walks.
static func _walk_strip(lane: Lane) -> float:
	if not lane.walk:return 0.0
	return .95 if lane.width>=5.0 else .55

## Who waits at a bus stop, by weight (RoadLife.FIGURES order), and where they stand.
const WAITING := [14.0,14.0,18.0,16.0,0.0,10.0,16.0,12.0]
## A bus (KSRTC or private) calls at the stops on its lane, most of them: it pulls to the
## edge, stands while those waiting get on (the longer the more there are), and goes. The
## distance to the place it must stop at now (INF: none). Other traffic waits behind it.
func _halt(car: Car,_dt: float) -> float:
	if car.kind!=6 and car.kind!=7:return INF
	var lane: Lane=car.lane
	var best:=INF
	for h: Dictionary in lane.halts:
		if car.halt_done==float(h.id):continue
		var ahead: float=float(h.s)-car.s
		if ahead<-2.0 or ahead>90.0:continue
		# Limited-stop buses and full ones run by: about three in ten.
		if posmod(hash([int(h.id),car.accent,roundi(car.want*100.0)]),10)<3:
			car.halt_done=float(h.id);continue
		car.side_to=maxf(car.side_to,lane.width*.5-Lanes.lane_offset(lane.width)-HALF_WIDTH[car.kind]-.1)
		if ahead<3.2 and car.v<.25:
			if car.halt_until<0.0:
				car.halt_until=time+4.0+1.6*maxi(0,int(h.here))+rng.randf_range(0.0,2.0)
				h.bus_from=time;h.bus_until=car.halt_until
				# Its front door: on the kerb side, behind the front wheel.
				h.door_s=car.s-2.9;h.door_side=car.side+HALF_WIDTH[car.kind]+.35
			elif time>=car.halt_until:
				car.halt_done=float(h.id);car.halt_until=-1.0
				car.side_to=_side(car,lane)
				h.here=0
				continue
		best=minf(best,maxf(ahead,0.0))
	return best

## The people waiting at each bus stop near the camera: on the verge by the stop, turned to
## the road and the way the bus comes. While a bus stands there they walk to its door one
## after another and are gone; the stop fills again when nobody is near enough to see it.
func _bus_stops(walkers: Array) -> void:
	var share:=RoadLife.walking(hour)*minf(1.0,amount*1.5)*(.4 if raining else 1.0)
	for lane: Lane in halt_lanes:
		var edge:=lane.width*.5-Lanes.lane_offset(lane.width)
		for h: Dictionary in lane.halts:
			var p:=lane_point(lane,float(h.s))
			var d:=Vector2(p.x+anchor_x,p.z+anchor_z).distance_to(camera)
			var most:=roundi(float(h.n)*share)
			if int(h.here)<0 or (d>RoadLife.PEOPLE_DRAW+25.0 and float(h.bus_until)<time):h.here=most
			if d>RoadLife.PEOPLE_DRAW+10.0 or int(h.here)<=0:continue
			var q:=lane_point(lane,float(h.s)+1.0)
			var f:=Vector3(q.x-p.x,0,q.z-p.z)
			if f.length_squared()<1e-6:continue
			f=f.normalized()
			var along:=Basis.looking_at(f,Vector3.UP)
			var boarding: bool=float(h.bus_until)>time
			var count:=int(h.here)
			for k in count:
				var r:=hash([int(h.seed),k])
				var r1:=float(posmod(r,1000))/1000.0;var r2:=float(posmod(r/1000,1000))/1000.0;var r3:=float(posmod(r/1000000,1000))/1000.0
				var figure:=_pick_waiting(r1)
				var back:=3.2+1.15*k+.5*r2                       # behind the stop, along the lane
				var out:=edge+.35+.3*r3                           # on the verge, short of the poles
				var facing:=along.rotated(Vector3.UP,-(PI*.5+.4+.9*r2))   # to the road, looking back up it for the bus
				var walk:=0.0
				if boarding:
					# One after another to the door: each takes 1.6 s to walk, then is aboard.
					var due: float=float(h.bus_from)+1.0+(float(h.bus_until)-float(h.bus_from)-1.5)*(k+1.0)/(count+1.0)
					if time>=due:continue
					var t:=clampf(1.0-(due-time)/1.6,0.0,1.0)
					if t>0.0:
						var door_back: float=float(h.s)-float(h.door_s)
						var to_door:=f*(back-door_back)-along.x*(float(h.door_side)-out)
						walk=clampf(to_door.length()/1.6,.3,1.4)
						if to_door.length_squared()>1e-4:facing=Basis.looking_at(to_door.normalized(),Vector3.UP)
						back=lerpf(back,door_back,t);out=lerpf(out,float(h.door_side),t)
				var at:=lane_point(lane,float(h.s)-back)
				var place:=Vector3(at.x+(anchor_x-origin_x),_foot(lane,float(h.s)-back,out,at.y),at.z+(anchor_z-origin_z))-along.x*out
				var seed_value:=float(posmod(r/7,1000))/1000.0
				var custom:=Figures.custom(seed_value,Figures.step_length(walk,seed_value,RoadLife.SKIRTED[figure]),clampf(walk/.5,0.0,1.0),time*.9+seed_value)
				walkers[figure][0 if d<=RoadLife.PEOPLE_NEAR else 1].append([facing,place,custom])

func _pick_waiting(roll: float) -> int:
	var total:=0.0
	for k in WAITING.size():total+=WAITING[k] if k!=RoadLife.SCHOOL else (14.0 if RoadLife.school_hour(hour) else 0.0)
	var pick:=roll*total
	for k in WAITING.size():
		pick-=WAITING[k] if k!=RoadLife.SCHOOL else (14.0 if RoadLife.school_hour(hour) else 0.0)
		if pick<=0.0:return k
	return 0

## The queue standing at a crossing found shut. A gate is shut for minutes before its train,
## but the game's barriers come down with the train 700 m off, when the camera riding it has
## only just come within reach: so each approach of a crossing that is not open is filled
## once per closure with what those minutes would have brought, by the road and the hour:
## two-wheelers across the road at the line, then autos, cars, a bus or a lorry in file with
## more two-wheelers between and beside them, bicycles and people on foot at the edge.
## `hidden`: only out of the camera's sight (an approach in sight fills by itself as before).
func _seed_queues(hidden: bool) -> void:
	for lane: Lane in lanes:
		if lane.stops.is_empty():continue
		for st: Dictionary in lane.stops:
			var entry=crossing_state.get(str(st.crossing))
			if entry==null or int(entry.state)==0:continue
			var serial:=int(entry.get("serial",0))
			if lane.seeded==serial:continue
			var p:=lane_point(lane,float(st.s))
			var to:=Vector2(p.x+anchor_x,p.z+anchor_z)-camera
			var d:=to.length()
			if d>RADIUS+60.0:continue          # not within reach yet: looked at again
			lane.seeded=serial
			# (Just after a jump the crossings' states may come a moment after the roads were filled.)
			var seen:=hidden and time-_warmed_at>5.0 and d<SEED_HIDDEN and not (d>90.0 and to.dot(forward)<-.3*d)
			if not seen:_seed_lane(lane,st)
			if DEBUG_LIFE:print("ROADLIFE queue at %s: %s (camera %d m, %d on the lane)" % [str(st.crossing),"in sight, left to fill by itself" if seen else "seeded",int(d),lane.cars.size()])

func _seed_lane(lane: Lane,st: Dictionary) -> void:
	var line: float=st.s
	for car: Car in lane.cars.duplicate():
		if car.s<=line+.05:_forget(car)
	# The same queue for the same gate at the same half hour.
	var keep:=rng
	rng=RandomNumberGenerator.new()
	rng.seed=hash([str(st.crossing),lane.from,lane.to,int(hour*2.0)])
	var shut_for:=rng.randf_range(120.0,330.0)   # Kerala's gates shut minutes before the train, often for two
	var flow: float=lane.density*lane.speed*HOURLY[posmod(int(hour),24)]*amount
	var count:=clampi(roundi(flow*shut_for)+rng.randi_range(0,1),0,28)
	var offset:=Lanes.lane_offset(lane.width)
	var edge:=lane.width*.5-offset
	var slim:=[];var wide:=[];var cycles:=0
	for i in count:
		var kind:=_kind(lane)
		if kind<0:continue
		if kind==RoadLife.CYCLE:cycles+=1
		elif _slim(kind):slim.append(kind)
		else:wide.append(kind)
	# On foot at the gate: one or two files on the tarmac's edge.
	var on_foot:=0
	if lane.walk:on_foot=mini(5,roundi(rng.randf_range(0.0,3.2)*RoadLife.walking(hour)*(1.0+lane.town)*minf(1.0,amount*2.0)))
	var files:=0 if on_foot==0 else (2 if lane.width>=5.0 else 1)
	for k in on_foot:
		var person:=_walker(lane,line-.05-.7*floorf(float(k)/files)-rng.randf_range(0.0,.2),_figure(),0.0)
		person.side=edge-.35-.5*(k%files);person.side_to=person.side
		person.seed=(.25 if k%files==0 else .75)+rng.randf_range(-.2,.2)   # the file it keeps on the deck
	# (The strip people stand and walk in at the gate is kept free of wheels, whoever comes later.)
	var strip:=_walk_strip(lane)
	cycles=mini(cycles,2)
	for k in cycles:
		var rider:=_stand(lane,RoadLife.CYCLE,line-rng.randf_range(0.0,.3)-k*2.1,0.0)
		rider.side=edge-.4-strip;rider.side_to=_side(rider,lane)
	if cycles>0:strip+=.75
	# The front rows: two-wheelers abreast from the left edge to a little over the centre line.
	var spill:=.95 if lane.width>=5.0 else 0.0
	var per_row:=maxi(1,floori((edge-.45-strip+offset+spill)/.92)+1)
	var front:=mini(mini(slim.size(),ceili(slim.size()*.75)),per_row*2)
	var rows:=ceili(float(front)/per_row)
	for k in front:
		var bike:=_stand(lane,slim[k],line-floorf(float(k)/per_row)*2.25-rng.randf_range(0.0,.45),0.0)
		bike.slot=edge-.45-strip-(k%per_row)*.92-rng.randf_range(0.0,.04)
		bike.side=bike.slot;bike.held=true
	var left:=slim.slice(front)
	# Behind them the file, a two-wheeler squeezed in here and there; where the lane is too
	# short for it, on back along the road that leads into it.
	var s:=line-rows*2.25-(.5 if rows>0 else 0.0)-rng.randf_range(0.0,.6)
	var on: Lane=lane
	var hops:=0
	var backed:=[]
	while not wide.is_empty():
		var kind: int=wide[0]
		var length: float=Vehicles.KINDS[Vehicles.ORDER[kind]].length
		if s-length<3.0:
			var back:=_lane_into(on)
			hops+=1
			if back==null or hops>3 or not back.stops.is_empty() or back.seeded==-1:break
			for car: Car in back.cars.duplicate():_forget(car)
			back.seeded=-1   # (a marker for this seeding only: no lane is filled twice)
			backed.append(back)
			on=back;s=on.length-rng.randf_range(.5,1.5)
			continue
		wide.pop_front()
		var car:=_stand(on,kind,s,0.0)
		car.side+=rng.randf_range(-.12,.12)
		if on!=lane:_turn_into(car,_lane_after(on,lane))
		if not left.is_empty() and rng.randf()<.6:
			var bike_kind: int=left.pop_back()
			var need: float=HALF_WIDTH[kind]+HALF_WIDTH[bike_kind]+.14
			var on_edge: float=on.width*.5-Lanes.lane_offset(on.width)
			var slot:=INF
			if car.side+need<=on_edge-.4-(strip if on==lane else 0.0):slot=car.side+need
			elif car.side-need>=-(Lanes.lane_offset(on.width)+.25):slot=car.side-need
			if slot!=INF and length>2.2:
				var bike:=_stand(on,bike_kind,s-rng.randf_range(.3,length-1.9),0.0)
				bike.slot=slot;bike.side=slot;bike.held=true
				if on!=lane:_turn_into(bike,_lane_after(on,lane))
			elif s-length-3.0>3.0:
				s-=length+rng.randf_range(.6,1.1)
				var bike:=_stand(on,bike_kind,s,0.0)
				if on!=lane:_turn_into(bike,_lane_after(on,lane))
				length=2.0
		s-=length+rng.randf_range(.8,1.9)
	for filled: Lane in backed:
		filled.cars.sort_custom(func(a,b):return a.s<b.s)
		filled.seeded=0
	lane.cars.sort_custom(func(a,b):return a.s<b.s)
	rng=keep

## The lane that leads into `lane` most nearly straight on (the road a queue backs up along).
func _lane_into(lane: Lane) -> Lane:
	var best: Lane=null;var straightest:=.5
	var heading:=_end_dir(lane,false)
	for out: Lane in out_of.get(lane.from,[]):
		var arriving: Lane=out.reverse
		if arriving==null or arriving==lane or arriving.gone or arriving.to!=lane.from:continue
		var straight:=_end_dir(arriving,true).dot(heading)-.1*absf(arriving.cls-lane.cls)
		if straight>straightest:straightest=straight;best=arriving
	return best

## The lane a queue standing on `from` goes into next on its way to `target` (the lanes _lane_into gave).
func _lane_after(from: Lane,target: Lane) -> Lane:
	var lane:=target
	for i in 4:
		var back:=_lane_into(lane)
		if back==null:return target
		if back==from:return lane
		lane=back
	return target

## Sends `car` into `chosen` at its lane's end (as _plan does when it picks).
func _turn_into(car: Car,chosen: Lane) -> void:
	var lane: Lane=car.lane
	car.next=chosen;car.turn_back=false
	var end:=lane.pts[lane.pts.size()-1];var start:=chosen.pts[0]
	car.c0=Vector3(lane.ox+end.x,end.y,lane.oz+end.z)
	car.c2=Vector3(chosen.ox+start.x,start.y,chosen.oz+start.z)
	var chord:=Vector2(car.c2.x-car.c0.x,car.c2.z-car.c0.z).length()
	var a:=_end_dir(lane,true);var b:=_end_dir(chosen,false)
	var control:=(Vector2(car.c0.x,car.c0.z)+a*chord*.5+Vector2(car.c2.x,car.c2.z)-b*chord*.5)*.5
	car.c1=Vector3(control.x,(car.c0.y+car.c2.y)*.5,control.y)
	car.conn=(chord+Vector2(car.c1.x-car.c0.x,car.c1.z-car.c0.z).length()+Vector2(car.c2.x-car.c1.x,car.c2.z-car.c1.z).length())*.5

## A vehicle standing with its front at `s` (the queue's seeding).
func _stand(lane: Lane,kind: int,s: float,speed: float) -> Car:
	var info: Dictionary=Vehicles.KINDS[Vehicles.ORDER[kind]]
	var car:=Car.new()
	car.kind=kind;car.lane=lane;car.s=s;car.length=info.length;car.accel=info.accel
	car.want=lane.speed*KIND_SPEED[kind]*rng.randf_range(.85,1.15);car.v=speed
	if kind==RoadLife.CYCLE:car.edge=true;car.want=rng.randf_range(3.2,4.8);car.seed=rng.randf()
	car.side=_side(car,lane);car.side_to=car.side
	_paint(car,Vehicles.ORDER[kind],lane)
	var p:=lane_point(lane,s-car.length*.5)
	car.x=p.x+anchor_x;car.z=p.z+anchor_z
	lane.cars.append(car);cars.append(car)
	_plan(car)
	return car

## Someone on foot at `s` on `lane`, walking at `speed` (0: standing).
func _walker(lane: Lane,s: float,figure: int,speed: float) -> Car:
	var car:=Car.new()
	car.kind=RoadLife.CYCLE;car.figure=figure;car.edge=true
	car.lane=lane;car.s=s;car.length=.5;car.accel=1.2
	car.seed=rng.randf()
	car.want=rng.randf_range(.8,1.0) if figure==5 else rng.randf_range(1.05,1.45)
	car.v=minf(speed,car.want)
	car.gait=rng.randf()
	car.side=_side(car,lane);car.side_to=car.side
	var p:=lane_point(lane,s)
	car.x=p.x+anchor_x;car.z=p.z+anchor_z
	var i:=0
	while i<lane.cars.size() and (lane.cars[i] as Car).s<s:i+=1
	lane.cars.insert(i,car);cars.append(car)
	_plan(car)
	return car

## Who walks: by RoadLife.WALKERS; schoolchildren only by day, most at their hours.
func _figure() -> int:
	var total:=0.0
	var weights:=[]
	for k in RoadLife.WALKERS.size():
		var w: float=RoadLife.WALKERS[k]
		if k==RoadLife.SCHOOL:w=14.0 if RoadLife.school_hour(hour) else (2.0 if hour>=7.0 and hour<18.5 else 0.0)
		total+=w;weights.append(total)
	var pick:=rng.randf()*total
	for k in weights.size():
		if pick<=weights[k]:return k
	return 0

## Keeps people walking the verges round the camera, by the road, the town and the hour;
## schoolchildren in groups at their hours, some people in twos.
func _populate_walkers(budget: int,hidden: bool) -> void:
	if amount<=0.0 or lanes.is_empty():return
	# (In rain most people keep under cover: the figures carry no umbrellas.)
	var share:=RoadLife.walking(hour)*minf(1.0,amount*1.5)*(.3 if raining else 1.0)
	var candidates:=[];var weights:=PackedFloat64Array();var total:=0.0
	for lane: Lane in lanes:
		if not lane.walk or lane.length<12.0:continue
		if lane.centre.distance_to(camera)-lane.reach>WALK_REACH:continue
		total+=WALK_PER_KM[lane.cls]*(.6+2.4*lane.town)*lane.length*.001*share
		candidates.append(lane);weights.append(total)
	if candidates.is_empty():return
	var present:=0
	for car: Car in cars:
		if car.figure>=0:present+=1
	var missing:=mini(budget,mini(ceili(total),MOST_WALKERS)-present)
	var tries:=missing*4
	while missing>0 and tries>0:
		tries-=1
		var pick:=rng.randf()*total
		var low:=0;var high:=weights.size()-1
		while low<high:
			var m:=(low+high)/2
			if weights[m]<pick:low=m+1
			else:high=m
		missing-=_spawn_walkers(candidates[low],hidden)

## One person, a pair or a group of schoolchildren on `lane`; how many were placed.
func _spawn_walkers(lane: Lane,hidden: bool) -> int:
	var s:=rng.randf_range(6.0,lane.length-1.0)
	var p:=lane_point(lane,s)
	var to:=Vector2(p.x+anchor_x,p.z+anchor_z)-camera
	var d:=to.length()
	if d>WALK_REACH:return 0
	if hidden and d<RoadLife.PEOPLE_DRAW+15.0:return 0
	for st: Dictionary in lane.stops:
		if s>float(st.s)-8.0 and s<float(st.clear)+4.0:return 0
	for other: Car in lane.cars:
		if other.figure>=0 and absf(other.s-s)<6.0:return 0
	var figure:=_figure()
	var first:=_walker(lane,s,figure,2.0)
	var group:=0
	if figure==RoadLife.SCHOOL:group=rng.randi_range(2,5) if RoadLife.school_hour(hour) else rng.randi_range(0,2)
	elif rng.randf()<.28:group=1
	for k in group:
		var other:=_walker(lane,s-.35-.75*floorf(float(k+1)/2.0)-rng.randf_range(0.0,.25),figure if figure==RoadLife.SCHOOL else _figure(),2.0)
		other.want=first.want;other.v=first.v
		other.seed=(.75 if (k%2==0)==(first.seed<.5) else .25)+rng.randf_range(-.2,.2)
		other.side=_side(other,lane);other.side_to=other.side
	return 1+group

## The people's buffers (walkers and the gatemen) and the gatemen's flags and night lamps.
func _write_life(walkers: Array) -> void:
	var flag_rows:=[]
	var manned:={}
	for gate: Array in gate_lanes:
		var lane: Lane=gate[0];var st: Dictionary=gate[1]
		# One man a crossing (a road cut at the crossing gives two lanes its stop), where the lane reaches his place.
		if manned.has(st.crossing) or float(st.enter)<2.0:continue
		manned[st.crossing]=true
		var at_s: float=float(st.enter)-1.3
		var p:=lane_point(lane,at_s)
		var d:=Vector2(p.x+anchor_x,p.z+anchor_z).distance_to(camera)
		if d>RoadLife.PEOPLE_DRAW+20.0:continue
		var q:=lane_point(lane,at_s+1.0)
		var f:=Vector3(q.x-p.x,0,q.z-p.z)
		if f.length_squared()<1e-6:continue
		var basis:=Basis.looking_at(f.normalized(),Vector3.UP)
		# Beyond the road's right-hand edge (the lane keeps left), by the gate.
		var out: float=Lanes.lane_offset(lane.width)+lane.width*.5+.75
		var place:=Vector3(p.x+(anchor_x-origin_x),p.y-.04,p.z+(anchor_z-origin_z))+basis.x*out
		var entry=crossing_state.get(str(st.crossing))
		var arm:=0.0
		if entry!=null:
			arm=clampf((time-float(entry.get("shut_since",-100.0)))*9.0,0.0,7.0) if int(entry.state)!=0 else clampf(7.0-(time-float(entry.open_since))*9.0,0.0,7.0)
		walkers[RoadLife.GATEMAN][0 if d<=RoadLife.PEOPLE_NEAR else 1].append([basis,place,Figures.custom(RoadLife.GATEMAN_SEED,0.0,0.0,0.0,1.0,false,int(arm))])
		if arm>=6.5:
			var hand:=place+basis*gate_hand
			flag_rows.append([basis,hand,Color(.006,.24,.03)])   # signal green (linear: the shader takes it as it is)
			if night>.02:_lamp_rows.append([basis.scaled(Vector3.ONE*.5),hand+Vector3(0,.2,0),Color(.15,1.0,.35)*1.3])
	_bus_stops(walkers)
	var made:=_rows(flag_rows,flags.size()/GLOW_STRIDE)
	same[4]=flag_rows.size()==flag_count and made==flags
	flags=made;flag_count=flag_rows.size()

func _fill_people(slot: Array,index: int,entries: Array,figure: int) -> void:
	var count:=entries.size()
	var data:=PackedFloat32Array()
	data.resize(_room(count,(slot[index] as PackedFloat32Array).size()/STRIDE)*STRIDE)
	var pose: Transform3D=figure_poses[figure]
	var o:=0
	for entry: Array in entries:
		var t:=Transform3D(entry[0],entry[1])*pose
		var b:=t.basis;var p:=t.origin
		var custom: Color=entry[2]
		data[o]=b.x.x;data[o+1]=b.y.x;data[o+2]=b.z.x;data[o+3]=p.x
		data[o+4]=b.x.y;data[o+5]=b.y.y;data[o+6]=b.z.y;data[o+7]=p.y
		data[o+8]=b.x.z;data[o+9]=b.y.z;data[o+10]=b.z.z;data[o+11]=p.z
		data[o+12]=custom.r;data[o+13]=custom.g;data[o+14]=custom.b;data[o+15]=custom.a
		o+=STRIDE
	_keep(slot,index,data,count)

## What stands parked along a lane (road_traffic_lanes.gd _parked()), placed once: each a
## standing vehicle with its paint (never in the traffic), or a person.
func _park(lane: Lane,parks: Array) -> void:
	var keep:=rng
	rng=RandomNumberGenerator.new()
	for park: Dictionary in parks:
		var p:=lane_point(lane,float(park.s))
		var q:=lane_point(lane,float(park.s)+1.0)
		var f:=Vector3(q.x-p.x,0,q.z-p.z)
		if f.length_squared()<1e-6:continue
		var along:=Basis.looking_at(f.normalized(),Vector3.UP)
		var place:=Vector3(p.x,float(park.y) if park.has("y") else p.y,p.z)-along.x*float(park.side)
		var basis:=along.rotated(Vector3.UP,float(park.yaw))
		var kind:=int(park.kind)
		if kind<0:
			var seed_value:=float(int(park.paint))/1000.0
			var figure:=int(park.figure)
			if figure==RoadLife.SCHOOL:figure=0   # (children are at school or walking there)
			var talk:=int(park.get("talk",0))
			lane.parks.append([kind,figure,basis,place,Figures.custom(seed_value,0.0,0.0,float(int(park.get("phase",0)))/1000.0 if talk>0 else seed_value,1.0,false,0,talk)])
			continue
		var car:=Car.new()
		car.kind=kind;car.lane=null;car.length=Vehicles.KINDS[Vehicles.ORDER[kind]].length
		rng.seed=hash([lane.from,lane.to,int(park.paint),roundi(float(park.s)*10.0)])
		_paint(car,"motorcycle" if kind==RoadLife.PARKED_BIKE else Vehicles.ORDER[kind],lane)
		lane.parks.append([kind,-1,basis,place,car])
		# People walking the verge go round it on the road's edge: a lorry's width out, in one file.
		var edge:=lane.width*.5-Lanes.lane_offset(lane.width)
		var reach:=car.length*.5+1.2
		if HALF_WIDTH[kind]>1.0:lane.walk_zones.append([float(park.s)-reach-1.5,float(park.s)+reach,float(park.side)-HALF_WIDTH[kind]-.31,false])
		elif float(park.side)-HALF_WIDTH[kind]-.35<edge+.9:lane.walk_zones.append([float(park.s)-reach,float(park.s)+reach,edge-.3,true])
	rng=keep

## The parked things near the camera, into the vehicles' and the people's lists.
func _write_parked(near_lists: Array,far_lists: Array,walkers: Array) -> void:
	var shift:=Vector3(anchor_x-origin_x,0,anchor_z-origin_z)
	for lane: Lane in park_lanes:
		if lane.centre.distance_to(camera)-lane.reach>DRAW[8]:continue
		for park: Array in lane.parks:
			var place: Vector3=park[3]
			var d:=Vector2(place.x+anchor_x,place.z+anchor_z).distance_to(camera)
			var kind: int=park[0]
			if kind<0:
				if d<=RoadLife.PEOPLE_DRAW:walkers[int(park[1])][0 if d<=RoadLife.PEOPLE_NEAR else 1].append([park[2],place+shift,park[4]])
			elif d<=DRAW[kind]:
				(near_lists if d<=NEAR_LOD[kind] else far_lists)[kind].append([park[2],place+shift,park[4]])
