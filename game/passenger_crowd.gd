extends Node3D
## Observer-local GPU-instanced people; their journeys live in RailWorld.
const MAX_SEATED:=140
const MAX_MOVING:=80
const RANGE:=100.0
## MPFB people (tools/blender/build_mpfb_passengers.py): standing kinds, then seated.
## Meshes, materials, levels of detail and the walking rules: game/passenger_figures.gd.
const Figures:=preload("res://game/passenger_figures.gd")
const PEOPLE:=["man_mundu","man_trousers","man_phone","woman_sari","woman_churidar","elder_mundu"]
## Passenger id -> person; an even mix of men and women.
const STYLE:=Figures.STYLE
const KINDS:=["pax_man_mundu","pax_man_trousers","pax_man_phone","pax_woman_sari","pax_woman_churidar","pax_elder_mundu","pax_seated_man_mundu","pax_seated_man_trousers","pax_seated_man_phone","pax_seated_woman_sari","pax_seated_woman_churidar","pax_seated_elder_mundu"]
var game
var batches:=[]
var _paths:={}
var _events:={}
var _seat_poses:={}
var _levels:={} # person -> level of detail last drawn (hysteresis)
var _left_seen:={} # boarders left on the platform by closed manual doors, already sent walking
var render_budget:=1.0
var visible_count:=0
var seated_count:=0
var moving_count:=0

var _clock:=0.0
var platforms:=preload("res://game/passenger_platform.gd").new()

func setup(owner) -> void:
	game=owner
	_paths=JSON.parse_string(FileAccess.get_file_as_string("res://data/interiors/passenger_paths.json"))
	# The platform-only figures too, so the first station does not load them mid-frame.
	for person in Figures.PEOPLE:Figures.figure(Figures.kind(person,false))
	for i in KINDS.size():
		var figure: Dictionary=Figures.figure(KINDS[i])
		var standing: bool=i<PEOPLE.size()
		var levels:=[]
		# Full mesh, mid, low, and (standing people only) the low mesh once more as the
		# shadow of everyone within the mid distance: a shadow needs no fingers.
		for level in 4 if standing else 3:
			var instance:=MultiMeshInstance3D.new()
			var mm:=MultiMesh.new();mm.transform_format=MultiMesh.TRANSFORM_3D;mm.use_custom_data=true
			mm.mesh=figure.meshes[2 if level==3 else level];mm.instance_count=MAX_SEATED+MAX_MOVING;mm.visible_instance_count=0
			instance.multimesh=mm;instance.name=KINDS[i]+["","_mid","_low","_shadow"][level]
			instance.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if level==3 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			instance.layers |= 2 # Occupied-car ceiling lamps also illuminate its passengers.
			add_child(instance)
			levels.append({node=instance,mm=mm,count=0})
		batches.append({levels=levels,material=figure.material,asset_pose=figure.pose,skirt=Figures.wears_skirt(PEOPLE[i%PEOPLE.size()])})

func update() -> void:
	if game==null or game.cam==null:return
	_clock=game.world.time
	for id in _events.keys():
		if not game.world.trains.has(id):_events.erase(id)
	var seated:=[];var moving:=[]
	for id in game.train_views:
		if not game.world.trains.has(id) or game.world.trains[id].lifecycle!="active":continue
		var t: Train=game.world.trains[id];var view=game.train_views[id]
		var p:=t.passengers
		if p.is_empty():continue
		for car in view.cars.size():
			var transform: Transform3D=view.cars[car].global_transform
			var near: bool=transform.origin.distance_squared_to(game.cam.global_position)<(RANGE+15)*(RANGE+15)
			var side:=roundi(p.side*t.path[0].dir*view._direction(car))
			if car<view.passenger_portals.size():view.passenger_portals[car].update(side,p.door_open if near else 0.0)
			if not near or p.cars[car].seats.is_empty():continue
			var policy:=preload("res://game/train_visibility.gd")
			# The train the player is in (on foot, none: docs/on-foot.md).
			var own: bool=id==(game.own_train_id() if game.has_method("own_train_id") else game.train.id)
			var occupied: int=policy.occupied_car(game) if own else -100
			var detail_factor: float=game.graphics_options.values.train_detail if game.get("graphics_options")!=null else 1.0
			if not policy.seated_allowed(game.cam.mode,own,car,occupied,transform.origin.distance_to(game.cam.global_position)/detail_factor,game.cam._blend<1.0):continue
			var c: Dictionary=p.cars[car]
			var poses: Array=_seats(c.model,view.specs[car].passengers)
			for seat in c.seats.size():
				if c.seats[seat]<0:continue
				if own and view.passenger_on and view.passenger_seat and view.passenger_coach==car and seat==(maxi(0,view.passenger_seat_index) if view.passenger_seat_index>=0 else mini(view.passenger_bay*maxi(1,c.seats.size()/9),c.seats.size()-1)):continue
				var pose: Transform3D=transform*poses[seat]
				var d:=pose.origin.distance_squared_to(game.cam.global_position)
				if d>RANGE*RANGE or d<.36:continue
				seated.append({pose=pose,id=c.ids[seat],distance=d,walk=0.0,seated=true})
		if not p.get("left",[]).is_empty() and t.path[0].edge==p.road and t.speed<.1:_left_behind(t,view)
		if p.phase not in ["opening","exchange","closing"]:
			_events.erase(id)
			continue
		if not _events.has(id) or _events[id].visit!=p.visit or _events[id].road!=p.road:
			_events[id]={visit=p.visit,road=p.road,routes={}}
		for event in p.events:
			var car: int=event.car
			if view.cars[car].global_position.distance_squared_to(game.cam.global_position)>RANGE*RANGE:continue
			if event.state==2:
				if event.kind=="alight" and p.elapsed-event.end<35:_event_pose(t,view,event)
				continue
			# Waiting boarders stand off the edge until their individual slot.
			if event.kind=="alight" and event.state==0:continue
			var actor:=_event_pose(t,view,event)
			if actor.is_empty():continue
			actor.distance=actor.pose.origin.distance_squared_to(game.cam.global_position)
			if actor.distance<RANGE*RANGE and actor.distance>.36:moving.append(actor)
	var origin: Vector3=game.wv.coordinate_origin if game.geographic_drive else Vector3.ZERO
	moving.append_array(platforms.actors(_clock,origin,game.cam.global_position))
	seated.sort_custom(func(a,b):return a.distance<b.distance)
	moving.sort_custom(func(a,b):return a.distance<b.distance)
	for b in batches:
		for level in b.levels:level.count=0
	Figures.game_clock=true;Figures.detail=clampf(render_budget,.5,1.5);Figures.set_time(_clock)
	seated_count=mini(floori(MAX_SEATED*render_budget),seated.size())
	moving_count=mini(floori(MAX_MOVING*render_budget),moving.size())
	for i in seated_count:_draw(seated[i])
	for i in moving_count:_draw(moving[i])
	# People walking in the open put umbrellas up in the rain (game/weather_umbrellas.gd; presentation only).
	var walking:=[]
	for i in moving_count:walking.append([moving[i].pose,moving[i].id])
	preload("res://game/weather_umbrellas.gd").walkers=walking
	visible_count=seated_count+moving_count
	for b in batches:
		for level in b.levels:
			if level.mm.visible_instance_count!=level.count:level.mm.visible_instance_count=level.count
	if _levels.size()>4000:_levels.clear()

func _seats(model: String, seats: Array) -> Array:
	if not _seat_poses.has(model):
		var poses:=[]
		for s in seats:
			poses.append(Transform3D(Basis.looking_at(Vector3(s.forward[0],0,s.forward[2]).normalized()),Vector3(s.position[0],s.position[1],s.position[2])))
		_seat_poses[model]=poses
	return _seat_poses[model]

func _draw(actor: Dictionary) -> void:
	var style: int=STYLE[posmod(actor.id,STYLE.size())]
	var kind: int=PEOPLE.size()+style if actor.seated else style
	var b: Dictionary=batches[kind]
	var key: int=actor.id*2+(1 if actor.seated else 0)
	var lod:=Figures.lod_for(sqrt(actor.distance),_levels.get(key,-1))
	_levels[key]=lod
	if lod>2:return
	var person_seed:=Figures.seed_of(actor.id)
	var data:=Figures.custom(person_seed,actor.get("step",0.0),actor.walk,actor.get("cycles",0.0),actor.get("fade",1.0),actor.get("attends",false),0 if actor.seated else Figures.holding.get(actor.id*31+7,0))
	var pose: Transform3D=actor.pose*b.asset_pose
	for index in ([lod,3] if lod<=1 and not actor.seated else [lod]):
		var level: Dictionary=b.levels[index]
		if level.count>=level.mm.instance_count:continue
		level.mm.set_instance_transform(level.count,pose)
		level.mm.set_instance_custom_data(level.count,data)
		level.count+=1

## Boarders the player's doors closed on (sim/passenger_service.gd close_doors):
## they turn from where they queued and walk off along the platform, as people
## who have got off do, instead of walking through the shut doors.
func _left_behind(t: Train, view) -> void:
	var p:=t.passengers
	if not _events.has(t.id) or _events[t.id].visit!=p.visit or _events[t.id].road!=p.road:
		_events[t.id]={visit=p.visit,road=p.road,routes={}}
	for e: Dictionary in p.left:
		var key:="%s:%d:%d:left" % [t.id,p.visit,e.id]
		if _left_seen.has(key) or e.car>=view.cars.size():continue
		if view.cars[e.car].global_position.distance_squared_to(game.cam.global_position)>RANGE*RANGE:continue
		_left_seen[key]=true
		if _event_pose(t,view,e).is_empty():continue
		var route: Dictionary=_events[t.id].routes.get(str(e.id)+":board",{})
		if not route.is_empty():platforms.remember(key,e.id,route.berth,_clock,_clock)
	if _left_seen.size()>2000:_left_seen.clear()

func _event_pose(t: Train, view, e: Dictionary) -> Dictionary:
	var p:=t.passengers;var car: int=e.car
	var key: String=str(e.id)+":"+e.kind
	var cached: Dictionary=_events[t.id].routes
	if cached.has(key):return _sample_event(t,e,cached[key])
	var model: String=view.formation[car].model
	var data: Dictionary=_paths.get(model,{})
	if data.is_empty():return {}
	var side:=roundi(p.side*t.path[0].dir*view._direction(car))
	var ds:=_door_indices(data,model,side)
	if ds.is_empty():return {}
	var door_index: int=ds[mini(e.door,ds.size()-1)]
	var route: Array=data.paths[door_index][e.seat]
	if route.is_empty():return {}
	var transform: Transform3D=view.cars[car].global_transform
	var door: Dictionary=data.doors[door_index]
	var seat: Array=view.specs[car].passengers[e.seat].position
	var points: Array[Vector3]=[transform*Vector3(seat[0],seat[1],seat[2])]
	for point in route:points.append(transform*Vector3(point[0],point[1],point[2]))
	var inside_count:=points.size()
	var lip:=transform*Vector3(door.point[0],route[-1][1],door.point[1])
	points.append(lip)
	var back: float=view._center(car)+view._direction(car)*door.point[1]
	var loc: Dictionary=view.motion.locate(back)
	var origin: Vector3=game.wv.coordinate_origin if game.geographic_drive else Vector3.ZERO
	var berth: Dictionary=platforms.landing(game.world,loc.edge,loc.s,p.side,e.id)
	if berth.is_empty():return {}
	points.append(berth.nav.point(berth.entry,origin))
	points.append(berth.nav.point(berth.queue,origin))
	cached[key]={points=points,inside_count=inside_count,berth=berth,origin=origin,forward=-transform.basis.z}
	return _sample_event(t,e,cached[key])

func _sample_event(t: Train, e: Dictionary, route: Dictionary) -> Dictionary:
	var p:=t.passengers
	if e.kind=="alight" and e.state==2:
		platforms.remember(t.id+":"+str(p.visit)+":"+str(e.id),e.id,route.berth,_clock-p.elapsed+e.end,_clock)
	var ratio:=clampf((p.elapsed-e.begin)/(e.end-e.begin),0,1)
	var style: int=STYLE[posmod(e.id,STYLE.size())]
	var direction: Vector3;var origin: Vector3=game.wv.coordinate_origin if game.geographic_drive else Vector3.ZERO
	var sample: Dictionary;var gait: Dictionary;var walk:=0.0
	if Figures.legacy_gait:
		sample=_walk_path(route.points,route.inside_count,ratio,e.kind=="board")
		gait=walk_gait(route.points,route.inside_count,ratio,e.kind=="board",e.end-e.begin,Figures.seed_of(e.id),batches[style].skirt)
		# Eased in and out over a third of a second, so nobody snaps into or out of a stride.
		walk=smoothstep(0.0,.35,p.elapsed-e.begin)*smoothstep(0.0,.35,e.end-p.elapsed) if e.state==1 else 0.0
	else:
		# Setting off and arriving take half a second each, in which the pace and the stride
		# grow and shrink together: the feet stay planted, and the heading turns through
		# each corner of the path instead of snapping round.
		var eased:=ease_ends(ratio,e.end-e.begin)
		sample=_walk_route(route.points,route.inside_count,eased.x,e.kind=="board")
		gait=route_gait(route.points,route.inside_count,ratio,e.kind=="board",e.end-e.begin,Figures.seed_of(e.id),batches[style].skirt)
		walk=eased.y if e.state==1 else 0.0
	direction=sample.direction
	var pose:=Transform3D(Basis.looking_at(direction if direction.length_squared()>.001 else route.forward),sample.point+route.origin-origin)
	# Someone waiting their turn at the door watches the door, not the scenery.
	return {pose=pose,id=e.id,walk=walk,step=gait.step,cycles=gait.cycles,attends=e.state==0,seated=false}

## The way covered (x, 0..1) and the pace as a share of the steady pace (y) after `ratio`
## of a walk lasting `duration` seconds that sets off and arrives over a moment each.
static func ease_ends(ratio: float, duration: float) -> Vector2:
	var r:=minf(.5,duration*.25)/maxf(duration,.01)
	var k:=1.0/(1.0-r)
	if ratio<r:
		var u:=ratio/r
		return Vector2(k*r*(u*u*u-.5*u*u*u*u),u*u*(3.0-2.0*u))
	if ratio>1.0-r:
		var u:=(1.0-ratio)/r
		return Vector2(1.0-k*r*(u*u*u-.5*u*u*u*u),u*u*(3.0-2.0*u))
	return Vector2(k*(ratio-.5*r),1.0)

## First and last point (in the order walked) of the coach, the doorway and the platform.
static func _legs(count: int, inside_count: int, boarding: bool) -> Array:
	if boarding:return [[0,count-inside_count-2],[count-inside_count-2,count-inside_count],[count-inside_count,count-1]]
	return [[0,inside_count-1],[inside_count-1,inside_count+1],[inside_count+1,count-1]]

## Where somebody is after `way` (0..1, from ease_ends) of a boarding or alighting path and
## which way they face: along the path, turning through each corner over a short step
## either side of it.
static func _walk_route(points: Array[Vector3], inside_count: int, way: float, boarding: bool) -> Dictionary:
	var ordered: Array[Vector3]=points.duplicate()
	if boarding:ordered.reverse()
	var legs:=_legs(ordered.size(),inside_count,boarding)
	var weights:=[.25,.1,.65] if boarding else [.65,.1,.25]
	var leg:=2
	for i in 3:
		if way<=weights[i] or i==2:leg=i;break
		way-=weights[i]
	var first: int=legs[leg][0];var last: int=maxi(legs[leg][1],first)
	var length:=0.0
	for i in range(first+1,last+1):length+=ordered[i-1].distance_to(ordered[i])
	var remaining:=length*clampf(way/weights[leg],0,1)
	var at:=first
	while at<last-1 and remaining>ordered[at].distance_to(ordered[at+1]):
		remaining-=ordered[at].distance_to(ordered[at+1]);at+=1
	if last<=first:return {point=ordered[first],direction=Vector3.ZERO}
	var segment:=ordered[at].distance_to(ordered[at+1])
	var point:=ordered[at].lerp(ordered[at+1],clampf(remaining/maxf(.001,segment),0,1))
	var heading:=_flat(ordered[at+1]-ordered[at])
	var turn:=minf(.4,segment*.5)
	if remaining<turn and at>0:
		var before:=_flat(ordered[at]-ordered[at-1])
		if before.dot(heading)>-.9:heading=before.lerp(heading,.5+.5*remaining/turn).normalized()
	elif segment-remaining<turn and at+2<ordered.size():
		var after:=_flat(ordered[at+2]-ordered[at+1])
		if after.dot(heading)>-.9:heading=heading.lerp(after,.5-.5*(segment-remaining)/turn).normalized()
	return {point=point,direction=heading}

static func _flat(v: Vector3) -> Vector3:
	v.y=0
	return v.normalized() if v.length_squared()>.000001 else Vector3.ZERO

## Step length and gait cycles after `ratio` of the time of a path walked with ease_ends. Each
## of the three legs is walked at its own steady pace and an even cadence; setting off and
## arriving, pace and stride change together (the shader's stride is step x walk), so the
## cycles go with the time spent on each leg and the foot on the ground stays where it is.
static func route_gait(points: Array[Vector3], inside_count: int, ratio: float, boarding: bool, duration: float, person_seed: float, skirt: bool) -> Dictionary:
	var ordered: Array[Vector3]=points.duplicate()
	if boarding:ordered.reverse()
	var legs:=_legs(ordered.size(),inside_count,boarding)
	var weights:=[.25,.1,.65] if boarding else [.65,.1,.25]
	var r:=minf(.5,duration*.25)/maxf(duration,.01)
	var k:=1.0/(1.0-r)
	var cycles:=0.0;var step:=.5;var begun:=0.0;var covered:=0.0
	for i in 3:
		var length:=0.0
		for j in range(legs[i][0]+1,legs[i][1]+1):length+=ordered[j-1].distance_to(ordered[j])
		covered+=weights[i]
		# The share of the time at which this leg ends (the legs meet outside the eased ends).
		var ends:=1.0 if i==2 else covered/k+.5*r
		step=Figures.step_length(k*length/maxf(.1,weights[i]*duration),person_seed,skirt)
		cycles+=k*length/(2.0*step*weights[i])*(clampf(ratio,begun,ends)-begun)
		if ratio<=ends:break
		begun=ends
	return {step=step,cycles=cycles}

## Step length and gait cycles walked so far on a boarding or alighting path. Each of the
## three legs of the path (coach, doorway, platform) is walked at its own steady speed, so
## the cycles are summed leg by leg: the phase follows distance, never the clock.
static func walk_gait(points: Array[Vector3], inside_count: int, ratio: float, boarding: bool, duration: float, person_seed: float, skirt: bool) -> Dictionary:
	var segments:=[points.slice(0,inside_count),points.slice(inside_count-1,inside_count+2),points.slice(inside_count+1)]
	var weights:=[.25,.1,.65] if boarding else [.65,.1,.25]
	if boarding:segments.reverse()
	var cycles:=0.0;var step:=.5
	for i in 3:
		var length:=0.0
		for k in range(1,segments[i].size()):length+=segments[i][k-1].distance_to(segments[i][k])
		step=Figures.step_length(length/maxf(.1,weights[i]*duration),person_seed,skirt)
		var part:=clampf(ratio/weights[i],0,1)
		cycles+=Figures.gait_cycles(length*part,step)
		if ratio<=weights[i]:break
		ratio-=weights[i]
	return {step=step,cycles=cycles}

func _door_indices(data: Dictionary, model: String, side: int) -> Array:
	var result:=[]
	for i in data.doors.size():
		var d: Array=data.doors[i].point
		if signi(d[0])!=side or (model=="vb_dtc" and absf(d[0])>1.61):continue
		result.append(i)
	result.sort_custom(func(a,b):return data.doors[a].point[1]<data.doors[b].point[1])
	return [result[0],result[-1]] if result.size()>1 else result

static func _walk_path(points: Array[Vector3], inside_count: int, ratio: float, boarding: bool) -> Dictionary:
	var segments:=[points.slice(0,inside_count),points.slice(inside_count-1,inside_count+2),points.slice(inside_count+1)]
	var weights:=[.25,.1,.65] if boarding else [.65,.1,.25]
	if boarding:
		segments.reverse()
		for segment in segments:segment.reverse()
	for i in 3:
		if ratio<=weights[i] or i==2:return _along(segments[i],clampf(ratio/weights[i],0,1))
		ratio-=weights[i]
	return {}

static func _along(points: Array[Vector3], ratio: float) -> Dictionary:
	var length:=0.0
	for i in range(1,points.size()):length+=points[i-1].distance_to(points[i])
	var remaining:=length*ratio
	for i in range(1,points.size()):
		var segment:=points[i-1].distance_to(points[i])
		if remaining<=segment or i==points.size()-1:
			var direction:=points[i]-points[i-1];direction.y=0
			return {point=points[i-1].lerp(points[i],clampf(remaining/maxf(.001,segment),0,1)),direction=direction.normalized()}
		remaining-=segment
	return {point=points[-1],direction=Vector3.FORWARD}
