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
var _faders:={}
var _batch_of:={} # figure -> its place in batches
var _drawn_as:={} # person -> Drawn: the figures they are drawn with (a head and an outfit, or one old figure), their level, where they were last
var _paths:={}
var _events:={}
var _seat_poses:={}
var _left_seen:={} # boarders left on the platform by closed manual doors, already sent walking
var render_budget:=1.0
var visible_count:=0
var seated_count:=0
var moving_count:=0
var _sitting:=[];var _afoot:=[]   # those drawn now
## Those drawn now who sit in this car ("at": where in it), and those afoot, for its dark windows (game/night_mirror_people.gd).
## The seated are placed once and carried with their car, so their "pose" in the world is of the moment they were chosen. The
## same list comes back until they are chosen anew.
var _aboard:=[[],null,[]]
func aboard(model: Node3D) -> Array:
	if is_same(_aboard[0],_sitting) and _aboard[1]==model:return _aboard[2]
	var here:=[]
	for i in _near_cars.size():
		if _near_cars[i][1].models[_near_cars[i][2]]==model:here=_sitting.filter(func(p):return p.car==i)
	_aboard=[_sitting,model,here];return here
func afoot() -> Array:return _afoot

## The batches' levels anybody is in: the only ones looked at in a frame (the new people have near four hundred, most of them empty).
var _in_use:=[]
var _clock:=0.0
var platforms:=preload("res://game/passenger_platform.gd").new()

func setup(owner) -> void:
	game=owner
	_paths=JSON.parse_string(FileAccess.get_file_as_string("res://data/interiors/passenger_paths.json"))
	# The platform-only figures too, so the first station does not load them mid-frame.
	for person in Figures.PEOPLE:Figures.figure(Figures.kind(person,false))
	Figures.People.finish()
	preload("res://game/platform_life_figures.gd").prepare()
	var kinds:=KINDS+Figures.People.all_pieces()
	for i in kinds.size():
		var figure: Dictionary=Figures.figure(kinds[i])
		var standing: bool=i<PEOPLE.size() or (i>=KINDS.size() and not kinds[i].ends_with("_sit") and not kinds[i].begins_with("thing_"))
		_batch_of[kinds[i]]=i
		var levels:=[]
		# Full mesh, mid, low, and (standing people only) the low mesh once more as the
		# shadow of everyone within the mid distance: a shadow needs no fingers. Those inside a car are a
		# batch of their own: a car's lamps look at them alone, for they draw their shadow anew whenever a
		# batch in their reach is written, and one batch of the whole platform is in reach of them all.
		for level in 5 if standing else 3:
			var instance:=MultiMeshInstance3D.new()
			var mm:=MultiMesh.new();mm.transform_format=MultiMesh.TRANSFORM_3D;mm.use_custom_data=true
			mm.mesh=figure.meshes[level if level<3 else figure.meshes.size()-1];mm.instance_count=MAX_SEATED+MAX_MOVING;mm.visible_instance_count=0
			if not kinds[i].begins_with("pax_"):instance.material_override=figure.material if level<3 else figure.get("shadow",figure.material)
			instance.multimesh=mm;instance.name=kinds[i]+["","_mid","_low","_shadow","_shadow_inside"][level]
			instance.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if level>=3 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if level!=3:instance.layers |= 2 # Occupied-car ceiling lamps also illuminate its passengers.
			add_child(instance)
			levels.append({node=instance,mm=mm,count=0,seated=0,sent=[],fades=0,faded=0,used=false,material=figure.material,fading=figure.get("fading") if level<3 else null})
		if figure.has("fading") and not _faders.has(kinds[i].get_slice("_",0)):
			# The card's program for whoever fades out is made now, with the others, not when the first one walks off.
			var ready:=MultiMeshInstance3D.new();ready.multimesh=MultiMesh.new();ready.multimesh.transform_format=MultiMesh.TRANSFORM_3D
			ready.multimesh.use_custom_data=true;ready.multimesh.mesh=figure.meshes[0];ready.multimesh.instance_count=1;ready.multimesh.visible_instance_count=0
			ready.material_override=figure.fading;ready.name="Fading_"+kinds[i];add_child(ready);_faders[kinds[i].get_slice("_",0)]=ready
		batches.append({levels=levels,material=figure.material,fading=figure.get("fading"),last=figure.get("last",9),asset_pose=figure.pose,skirt=Figures.wears_skirt(PEOPLE[i%PEOPLE.size()])})

func update() -> void:
	if game==null or game.cam==null:return
	_clock=game.world.time
	for id in _events.keys():
		if not game.world.trains.has(id):_events.erase(id)
	var moving:=[]
	var eye: Vector3=game.cam.global_position
	var policy:=preload("res://game/train_visibility.gd")
	var detail_factor: float=game.graphics_options.values.train_detail if game.get("graphics_options")!=null else 1.0
	# The train the player is in (on foot, none: docs/on-foot.md).
	var own_id: String=game.own_train_id() if game.has_method("own_train_id") else game.train.id
	var occupied: int=policy.occupied_car(game)
	Figures.detail=clampf(render_budget,.5,1.5)
	var origin: Vector3=game.wv.coordinate_origin if game.geographic_drive else Vector3.ZERO
	var near_cars:=[] # [train, view, car, where it stands, its seats' hash, the player's own]
	for id in game.train_views:
		if not game.world.trains.has(id) or game.world.trains[id].lifecycle!="active":continue
		var t: Train=game.world.trains[id];var view=game.train_views[id]
		var p:=t.passengers
		if p.is_empty():continue
		var own: bool=id==own_id
		for car in view.cars.size():
			var transform: Transform3D=view.cars[car].global_transform
			var near: bool=transform.origin.distance_squared_to(eye)<(RANGE+15)*(RANGE+15)
			var side:=roundi(p.side*t.path[0].dir*view._direction(car))
			if car<view.passenger_portals.size():view.passenger_portals[car].update(side,p.door_open if near else 0.0)
			if not near or p.cars[car].seats.is_empty():continue
			if not policy.seated_allowed(game.cam.mode,own,car,occupied if own else -100,transform.origin.distance_to(eye)/detail_factor,game.cam._blend<1.0):continue
			near_cars.append([t,view,car,transform,p.cars[car].seats.hash(),own])
		if not p.get("left",[]).is_empty() and t.path[0].edge==p.road and t.speed<.1:_left_behind(t,view)
		if p.phase not in ["opening","exchange","closing"]:
			_events.erase(id)
			continue
		if not _events.has(id) or _events[id].visit!=p.visit or _events[id].road!=p.road:
			_events[id]={visit=p.visit,road=p.road,routes={}}
		var open: Dictionary=_events[id]
		if not is_same(open.get("of"),p.events) or open.size!=p.events.size():
			open.of=p.events;open.size=p.events.size();open.cars={}
			for event in p.events:open.cars.get_or_add(event.car,[]).append(event)
		for car: int in open.cars:
			if view.cars[car].global_position.distance_squared_to(eye)>RANGE*RANGE:continue
			var events: Array=open.cars[car];var over:=false
			for event: Dictionary in events:
				var state: int=event.state;var alights: bool=event.kind=="alight"
				if state==2:
					if not alights or p.elapsed-event.end>=35 or _hand_over(t,view,event):over=true
					continue
				# Waiting boarders stand off the edge until their individual slot.
				if alights and state==0:continue
				var known: Dictionary=open.routes.get(event.id*2+int(not alights),NOWHERE)
				if known.has("apart") and known.apart-(known.eye as Vector3).distance_to(eye+origin)-2.5*absf(_clock-known.asked)>_worth:continue
				var actor:=_event_pose(t,view,event)
				if actor.is_empty():continue
				actor.distance=actor.pose.origin.distance_squared_to(eye)
				known=open.routes[event.id*2+int(not alights)]
				known.apart=sqrt(actor.distance);known.eye=eye+origin;known.asked=_clock
				if actor.distance<RANGE*RANGE and not in_the_eye(actor.pose.origin,eye,STANDING_HIGH):moving.append(actor)
			# Who is through with it is not looked at again (2,300 of a train's 2,350 at the end of its call).
			if over:open.cars[car]=events.filter(func(e):return e.state!=2 or (e.kind=="alight" and p.elapsed-e.end<35 and not open.routes.get(e.id*2,NOWHERE).has("gone")))
	moving.append_array(platforms.actors(_clock,origin,eye,_worth))
	Figures.game_clock=true;Figures.set_time(_clock)
	_seat_people(near_cars,eye)
	var most:=floori(MAX_MOVING*render_budget);var asked:=moving.size()
	moving=_nearest(moving,mini(most,asked))
	moving_count=moving.size()
	_worth=INF if all_asked else (minf(RANGE,_worth+5.0) if asked<most+4 else sqrt(moving[-1].distance)+2.0)
	for level in _in_use:level.count=level.seated;level.fades=0
	for i in moving_count:_draw(moving[i])
	_afoot=moving
	# People walking in the open put umbrellas up in the rain (game/weather_umbrellas.gd; presentation only).
	var walking:=[]
	for i in moving_count:walking.append([moving[i].pose,moving[i].id,"-" if moving[i].inside else moving[i].get("road",""),moving[i].get("point",Vector2.ZERO)])
	preload("res://game/weather_umbrellas.gd").walkers=walking
	visible_count=seated_count+moving_count
	var empty:=false
	for level in _in_use:
		if level.mm.visible_instance_count!=level.count:level.mm.visible_instance_count=level.count
		# (The new people's clothes are painted without leaving pixels out, but while somebody among them fades.)
		if level.fading!=null and (level.fades>0)!=(level.faded>0):level.node.material_override=level.fading if level.fades>0 else level.material
		level.faded=level.fades
		if level.count==0:level.used=false;level.sent.clear();empty=true
	if empty:_in_use=_in_use.filter(func(level):return level.used)
	if _drawn_as.size()>4000:_drawn_as.clear()

## Only the MAX_MOVING nearest people on their feet are drawn, but where all the others are was worked out as well: 10 ms a
## frame at Shoranur while an express empties (29 December 2026). Beyond `_worth` metres (the last one drawn, and two)
## nobody is asked for until the way they and the camera have gone since could have brought them nearer.
static var all_asked:=false # (tests compare)
var _worth:=INF
const NOWHERE:={}

## Somebody who has got off walks away along the platform (passenger_platform.gd): told once, then true.
func _hand_over(t: Train, view, e: Dictionary) -> bool:
	var route: Dictionary=_events[t.id].routes.get(e.id*2,NOWHERE)
	if route.is_empty():
		_event_pose(t,view,e) # (their way was never made: the car was too far off)
		return false
	if route.has("gone"):return true
	var key:=t.id+":"+str(t.passengers.visit)+":"+str(e.id);var since: float=t.passengers.elapsed-e.end
	platforms.remember(key,e.id,route.berth,_clock-since,_clock,float(route.get("apart",INF))<45.0)
	if since>30.0 or platforms.departures.has(key):route.gone=true
	return route.has("gone")

## Nobody is drawn this near your eye, metres from the middle of their body: a face there fills the picture, or you see it from
## within. The next seat on a bench of a general coach or in a chair car (.43 to .50 m) stays empty while you sit.
const TOO_NEAR:=.51
const SEATED_HIGH:=1.25   # from the seat's mark, or the ground, to the top of the head
const STANDING_HIGH:=1.7
static func in_the_eye(at: Vector3,eye: Vector3,high: float) -> bool:
	return Vector3(eye.x-at.x,eye.y-clampf(eye.y,at.y,at.y+high),eye.z-at.z).length_squared()<TOO_NEAR*TOO_NEAR

## The `count` nearest of these people, nearest first. (The numbers are sorted, not the people:
## a comparison written in script for each pair cost half a millisecond a frame.)
static func _nearest(people: Array, count: int) -> Array:
	var keys:=PackedFloat64Array();keys.resize(people.size())
	for i in people.size():keys[i]=floorf(people[i].distance*1024.0)*65536.0+i
	keys.sort()
	var result:=[]
	for i in count:result.append(people[int(fmod(keys[i],65536.0))])
	return result

## The people in their seats. They sit still, so who is drawn is chosen anew only when somebody
## sat down or got up, a car came near or went, or the camera moved among them; between, a car
## that moves takes its people along, and for a standing one nothing is written at all.
const RENEW_MSEC:=250
const RENEW_MOVED:=.5
var _near_cars:=[]
var _near_eyes:=PackedVector3Array() # the camera in each car's own space when they were chosen
var _drawn_seated:=[]                # [multimesh, instance, pose in the car, index in _near_cars]
var _chosen_for:=[]
var _chosen_at:=-RENEW_MSEC
const BESIDE:=2.5
var _beside:=[]                      # who sits this near: [seat, index in _near_cars, too near to be drawn]
func _seat_people(near_cars: Array, eye: Vector3) -> void:
	var wanted:=[near_cars.size(),render_budget,game.tv,game.tv.passenger_on,game.tv.passenger_seat,game.tv.passenger_coach,game.tv.passenger_seat_index,game.tv.passenger_bay]
	var stale: bool=wanted!=_chosen_for
	var moved:=0.0;var carried:=false
	if not stale:
		for i in near_cars.size():
			var now: Array=near_cars[i];var before: Array=_near_cars[i]
			if now[2]!=before[2] or now[4]!=before[4] or now[5]!=before[5] or not is_same(now[1],before[1]):stale=true;break
			if now[3]!=before[3]:carried=true
			moved=maxf(moved,(now[3].affine_inverse()*eye).distance_squared_to(_near_eyes[i]))
	if not stale and moved>.0001:stale=moved>RENEW_MOVED*RENEW_MOVED or Time.get_ticks_msec()-_chosen_at>=RENEW_MSEC
	# Who is too near the eye to be drawn is asked again in every frame in which it moves.
	if not stale and moved>0.0:
		for near: Array in _beside:
			if in_the_eye(near_cars[near[1]][3]*near[0],eye,SEATED_HIGH)!=near[2]:stale=true;break
	if not stale:
		if carried:
			for d: Array in _drawn_seated:d[0].set_instance_transform(d[1],near_cars[d[3]][3]*d[2])
			_near_cars=near_cars
		return
	_chosen_for=wanted;_near_cars=near_cars;_chosen_at=Time.get_ticks_msec()
	_near_eyes.resize(near_cars.size());_drawn_seated.clear();_beside.clear()
	var seated:=[]
	for i in near_cars.size():
		var entry: Array=near_cars[i];var view=entry[1];var car: int=entry[2];var transform: Transform3D=entry[3];var own: bool=entry[5]
		_near_eyes[i]=transform.affine_inverse()*eye
		var c: Dictionary=entry[0].passengers.cars[car]
		var poses: Array=_seats(c.model,view.specs[car].passengers)
		var places: PackedVector3Array=transform*_seat_places[c.model]
		for seat in c.seats.size():
			if c.seats[seat]<0:continue
			var d:=places[seat].distance_squared_to(eye)
			if d>RANGE*RANGE:continue
			if own and view.passenger_on and view.passenger_seat and view.passenger_coach==car and seat==(maxi(0,view.passenger_seat_index) if view.passenger_seat_index>=0 else mini(view.passenger_bay*maxi(1,c.seats.size()/9),c.seats.size()-1)):continue
			if d<BESIDE*BESIDE:
				var hidden:=in_the_eye(places[seat],eye,SEATED_HIGH)
				_beside.append([poses[seat].origin,i,hidden])
				if hidden:continue
			seated.append({pose=transform*poses[seat],id=c.ids[seat],distance=d,walk=0.0,seated=true,at=poses[seat],car=i,model=c.model,seat=seat})
	seated=_nearest(seated,mini(floori(MAX_SEATED*render_budget),seated.size()))
	seated_count=seated.size();_sitting=seated
	for level in _in_use:level.count=0;level.sent.clear() # (those on their feet come after the seated ones)
	for person in seated:_draw(person)
	for level in _in_use:level.seated=level.count

var _seat_places:={} # model -> where its seats are, to be moved all at once
func _seats(model: String, seats: Array) -> Array:
	if not _seat_poses.has(model):
		var poses:=[]
		for s in seats:
			poses.append(Transform3D(Basis.looking_at(Vector3(s.forward[0],0,s.forward[2]).normalized()),Vector3(s.position[0],s.position[1],s.position[2])))
		_seat_poses[model]=poses
		var places:=PackedVector3Array()
		for pose: Transform3D in poses:places.append(pose.origin)
		_seat_places[model]=places
	return _seat_poses[model]

## Somebody drawn: what does not change from frame to frame, or is only written again when it has.
class Drawn:
	var parts: Array                 # the names of their pieces
	var person_seed:=0.0
	var lod:=-1
	var whole:=""                    # what they are in one piece, from far off
	var levels:=[null,null,null,null,null,null] # on foot, near and middle (outside, inside a car), low and far: the batches' levels they are in
	var sent:=[Transform3D(),Color()] # where and how they were last written on foot; a new one whenever that is another

func _draw(actor: Dictionary) -> void:
	var seated: bool=actor.seated
	var key: int=actor.id*2+(1 if seated else 0)
	var one: Drawn=_drawn_as.get(key)
	if one==null:
		one=Drawn.new();one.parts=Figures.parts(PEOPLE[STYLE[posmod(actor.id,STYLE.size())]],actor.id,seated);one.whole=Figures.People.whole(one.parts);one.person_seed=Figures.seed_of(actor.id)
		_drawn_as[key]=one
	var parts:=one.parts
	var lod:=Figures.lod_for(sqrt(actor.distance),one.lod,parts.size()>1)
	one.lod=lod
	if not seated:
		actor.inside=_inside(actor)
		if lod!=3:_draw_afoot(actor,one,lod)
		return
	if lod==3:return
	var data:=Figures.custom(one.person_seed,actor.get("step",0.0),actor.walk,actor.get("cycles",0.0),actor.get("fade",1.0),actor.get("attends",false),0)
	if parts.size()>1:
		# The new people sit in many ways and on the cushion itself; the old ones are modelled sitting.
		var way:=Figures.People.sitting(actor.id,parts,actor.model,actor.seat)
		if way.none:return # (a mark where the coach has no seat: nobody sits in the air)
		actor.g=way.g;data.g=way.g;actor.thing=way.thing
		actor.pose=actor.pose*way.place;actor.at=actor.at*way.place
		if way.thing!="" and lod<2:_draw_part(actor,batches[_batch_of[way.thing]],lod,data)
	else:
		# (Nor do the old ones sit in the air, where the marks of a coach are not at its benches.)
		var seat:=Figures.People.Motion.seat(actor.model,actor.seat)
		if seat.has("none"):return
		if seat.get("moved",false):actor.pose=actor.pose*seat.place;actor.at=actor.at*seat.place
	if lod==Figures.FAR:
		lod=2
		if one.whole!="":_draw_part(actor,batches[_batch_of[one.whole]],lod,data);return
	for name: String in parts:_draw_part(actor,batches[_batch_of[name if lod<2 else Figures.People.far(name)]],lod,data)

## Somebody on their feet, into every batch they are in: worked out once, not for each of their pieces (all the pieces of
## one person have the same place in them). Who stands still is not written again: every writing makes the lamps near draw
## their shadows anew.
func _draw_afoot(actor: Dictionary,one: Drawn,lod: int) -> void:
	var slot:=lod*2+int(actor.inside) if lod<2 else 5 if lod==Figures.FAR else 4
	lod=mini(lod,2)
	var into=one.levels[slot]
	if into==null:
		into=[]
		for name: String in (one.parts if slot<5 or one.whole=="" else [one.whole]):
			var b: Dictionary=batches[_batch_of[name if lod<2 else Figures.People.far(name)]]
			for index in ([lod,4 if actor.inside else 3] if lod<=1 else [lod]):
				if index<=b.last:into.append(b.levels[index])
		one.levels[slot]=into
	var fade: float=actor.get("fade",1.0)
	var pose: Transform3D=actor.pose*batches[_batch_of[one.parts[0]]].asset_pose
	var data:=Figures.custom(one.person_seed,actor.get("step",0.0),actor.walk,actor.get("cycles",0.0),fade,actor.get("attends",false),Figures.holding.get(actor.id*31+7,0))
	var sent:=one.sent
	if sent[0]!=pose or sent[1]!=data:sent=[pose,data];one.sent=sent
	for level: Dictionary in into:
		var at: int=level.count
		if at>=MAX_SEATED+MAX_MOVING:continue
		if not level.used:level.used=true;_in_use.append(level)
		if fade<1.0:level.fades+=1
		level.count=at+1
		var there: Array=level.sent;var place: int=at-level.seated
		if place>=there.size():there.append(sent)
		elif is_same(there[place],sent) or there[place][0]==pose and there[place][1]==data:continue
		else:there[place]=sent
		var mm: MultiMesh=level.mm
		mm.set_instance_transform(at,pose);mm.set_instance_custom_data(at,data)

func _draw_part(actor: Dictionary,b: Dictionary,lod: int,data: Color) -> void:
	if lod>b.last:return
	var level: Dictionary=b.levels[lod]
	if level.count>=level.mm.instance_count:return
	if not level.used:level.used=true;_in_use.append(level)
	level.mm.set_instance_transform(level.count,actor.pose*b.asset_pose)
	level.mm.set_instance_custom_data(level.count,data)
	_drawn_seated.append([level.mm,level.count,actor.at*b.asset_pose,actor.car])
	level.count+=1

## Whether somebody on their feet is within the walls of the car they get on or off.
static func _inside(actor: Dictionary) -> bool:
	var car=actor.get("car")
	if car==null or not is_instance_valid(car):return false
	var at: Vector3=(car as Node3D).global_transform.affine_inverse()*(actor.pose as Transform3D).origin
	return absf(at.x)<1.75 and absf(at.z)<13.0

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
		var route: Dictionary=_events[t.id].routes.get(e.id*2+1,{})
		if not route.is_empty():platforms.remember(key,e.id,route.berth,_clock,_clock)
	if _left_seen.size()>2000:_left_seen.clear()

func _event_pose(t: Train, view, e: Dictionary) -> Dictionary:
	var p:=t.passengers;var car: int=e.car
	var key: int=e.id*2+int(e.kind=="board")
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
	# (The new people sit where the bench is; in a MEMU that is up to 3.4 m from the mark.)
	if Figures.parts(PEOPLE[STYLE[posmod(e.id,STYLE.size())]],e.id,true).size()>1 or Figures.People.Motion.seat(model,e.seat).get("moved",false):
		var to_bench: Vector3=(_seats(model,view.specs[car].passengers)[e.seat]*Figures.People.Motion.seat(model,e.seat).place).origin
		seat=[to_bench.x,seat[1],to_bench.z]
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
	cached[key]={car=view.cars[car],points=points,inside_count=inside_count,berth=berth,origin=origin,forward=-transform.basis.z,way=_prepare(points,inside_count,e.kind=="board")}
	return _sample_event(t,e,cached[key])

func _sample_event(t: Train, e: Dictionary, route: Dictionary) -> Dictionary:
	var p:=t.passengers
	var here: Vector3=game.wv.coordinate_origin if game.geographic_drive else Vector3.ZERO
	# Who waits their turn stands still: worked out once (and again when the origin moves).
	var waits: bool=e.state==0 and p.elapsed<=e.begin
	if waits and route.has("still") and route.still_origin==here:return route.still
	if e.kind=="alight" and e.state==2:
		platforms.remember(t.id+":"+str(p.visit)+":"+str(e.id),e.id,route.berth,_clock-p.elapsed+e.end,_clock)
	var ratio:=clampf((p.elapsed-e.begin)/(e.end-e.begin),0,1)
	var style: int=STYLE[posmod(e.id,STYLE.size())]
	var direction: Vector3
	var sample: Dictionary;var gait: Dictionary;var walk:=0.0
	if Figures.legacy_gait:
		sample=_walk_path(route.points,route.inside_count,ratio,e.kind=="board")
		gait=walk_gait(route.points,route.inside_count,ratio,e.kind=="board",e.end-e.begin,Figures.seed_of(e.id),Figures.skirted(PEOPLE[style],e.id))
		# Eased in and out over a third of a second, so nobody snaps into or out of a stride.
		walk=smoothstep(0.0,.35,p.elapsed-e.begin)*smoothstep(0.0,.35,e.end-p.elapsed) if e.state==1 else 0.0
	else:
		# Setting off and arriving take half a second each, in which the pace and the stride
		# grow and shrink together: the feet stay planted, and the heading turns through
		# each corner of the path instead of snapping round.
		var eased:=ease_ends(ratio,e.end-e.begin)
		sample=_walk_way(route.way,eased.x)
		gait=_way_gait(route.way,ratio,e.end-e.begin,Figures.seed_of(e.id),Figures.skirted(PEOPLE[style],e.id))
		walk=eased.y if e.state==1 else 0.0
	direction=sample.direction
	var pose:=Transform3D(Basis.looking_at(direction if direction.length_squared()>.001 else route.forward),sample.point+route.origin-here)
	# Someone waiting their turn at the door watches the door, not the scenery.
	var actor:={pose=pose,id=e.id,walk=walk,step=gait.step,cycles=gait.cycles,attends=e.state==0,seated=false,car=route.get("car")}
	if waits:route.still=actor;route.still_origin=here
	return actor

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

## A boarding or alighting path with what does not change along it: its points in the order
## walked, its three legs, their shares of the way and lengths, and each step from point to point.
static func _prepare(points: Array[Vector3], inside_count: int, boarding: bool) -> Dictionary:
	var ordered: Array[Vector3]=points.duplicate()
	if boarding:ordered.reverse()
	var apart:=PackedFloat64Array();var lengths:=[]
	for i in ordered.size()-1:apart.append(ordered[i].distance_to(ordered[i+1]))
	var legs:=_legs(ordered.size(),inside_count,boarding)
	for leg in legs:
		var length:=0.0
		for i in range(leg[0],leg[1]):length+=apart[i]
		lengths.append(length)
	return {ordered=ordered,apart=apart,legs=legs,lengths=lengths,weights=[.25,.1,.65] if boarding else [.65,.1,.25]}

## Where somebody is after `way` (0..1, from ease_ends) of a boarding or alighting path and
## which way they face: along the path, turning through each corner over a short step
## either side of it.
static func _walk_route(points: Array[Vector3], inside_count: int, way: float, boarding: bool) -> Dictionary:
	return _walk_way(_prepare(points,inside_count,boarding),way)

static func _walk_way(path: Dictionary, way: float) -> Dictionary:
	var ordered: Array[Vector3]=path.ordered;var apart: PackedFloat64Array=path.apart
	var legs: Array=path.legs;var weights: Array=path.weights
	var leg:=2
	for i in 3:
		if way<=weights[i] or i==2:leg=i;break
		way-=weights[i]
	var first: int=legs[leg][0];var last: int=maxi(legs[leg][1],first)
	var remaining: float=path.lengths[leg]*clampf(way/weights[leg],0,1)
	var at:=first
	while at<last-1 and remaining>apart[at]:
		remaining-=apart[at];at+=1
	if last<=first:return {point=ordered[first],direction=Vector3.ZERO}
	var segment:=apart[at]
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
	return _way_gait(_prepare(points,inside_count,boarding),ratio,duration,person_seed,skirt)

static func _way_gait(path: Dictionary, ratio: float, duration: float, person_seed: float, skirt: bool) -> Dictionary:
	var weights: Array=path.weights
	var r:=minf(.5,duration*.25)/maxf(duration,.01)
	var k:=1.0/(1.0-r)
	var cycles:=0.0;var step:=.5;var begun:=0.0;var covered:=0.0
	for i in 3:
		var length: float=path.lengths[i]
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
	# (Doorways used all along the coach: sim/passenger_service.gd DOORS. Others have the two at its ends.)
	if preload("res://sim/passenger_service.gd").DOORS.has(model):return result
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
