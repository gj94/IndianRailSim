extends RefCounted
## Platform queues and disembarked people remain in railway coordinates on rebases.
const Surface:=preload("res://game/platform_navigation.gd")
const Figures:=preload("res://game/passenger_figures.gd")
var surfaces:={}
var departures:={}


func landing(world, road: String, s: float, side: int, seed_value: int) -> Dictionary:
	var key:=road+"/"+str(side)
	if not surfaces.has(key):surfaces[key]=Surface.new(world,road,side)
	var nav=surfaces[key]
	var entry: Dictionary=nav.landing(s)
	if entry.is_empty():return {}
	var queue: Vector2=entry.point
	for i in 24:
		var candidate:=Vector2(s+float(posmod(seed_value+i,11)-5)*.70,2.9+float(posmod(seed_value+i,3))*.37)
		if nav.allowed(candidate):queue=candidate;break
	return {nav=nav,entry=entry.point,queue=queue}

func remember(key: String, seed_value: int, berth: Dictionary, completed: float, now: float) -> void:
	if departures.has(key) or now-completed>30 or departures.size()>=160:return
	# People do not all walk at one speed, or along one line.
	var person_seed:=Figures.seed_of(seed_value)
	departures[key]={id=seed_value,nav=berth.nav,point=berth.queue,born=completed,updated=now,walk=0.0,travelled=0.0,cycles=0.0,
		speed=.95+.5*fposmod(person_seed*5.3,1.0),lane=fposmod(person_seed*9.7,1.0),skirt=Figures.wears_skirt(Figures.rider(seed_value))}

func actors(now: float, origin: Vector3, camera: Vector3) -> Array:
	var result:=[]
	# Who is where, in one-metre cells along each platform: nobody walks through the back
	# of the person in front, they fall in behind.
	var cells:={}
	for key in departures:
		var q: Dictionary=departures[key]
		var cell: int=q.nav.get_instance_id()*4096+floori(q.point.x)
		if not cells.has(cell):cells[cell]=[]
		cells[cell].append(q)
	for key in departures.keys():
		var person: Dictionary=departures[key];var age: float=now-person.born
		if age>35:departures.erase(key);continue
		var nav=person.nav
		var point: Vector2=person.point
		var direction:=1.0 if point.x<(nav.start+nav.end)*.5 else -1.0
		var target:=Vector2((nav.start+nav.end)*.5+float(posmod(person.id,9)-4),2.02+nav.width-.5-person.lane*minf(1.2,nav.width*.3))
		var elapsed: float=clampf(now-person.updated,0,2)
		var heading:=(target-point).normalized()
		var speed: float=person.speed
		for offset in [-1,0,1]:
			for other: Dictionary in cells.get(nav.get_instance_id()*4096+floori(point.x)+offset,[]):
				if is_same(other,person):continue
				var gap: Vector2=other.point-point
				if gap.length_squared()<.49 and gap.dot(heading)>.05:speed=minf(speed,.25)
		# A stride takes a moment to reach and to leave.
		var wanted:=0.0 if point.distance_squared_to(target)<.04 else speed
		person.pace=move_toward(person.get("pace",0.0),wanted,elapsed*2.2)
		var next: Vector2=nav.move(point,heading*person.pace*elapsed) if person.pace>0 else point
		person.point=next;person.updated=now
		var position: Vector3=nav.point(next,origin)
		var forward: Vector3=person.get("forward",nav.graph.tangent(nav.edge,next.x,1)*direction)
		var moved:=next.distance_to(point) if elapsed>0 else 0.0
		# Stride and phase by the distance covered (the foot on the ground stays put, setting off and stopping too).
		var gait:=Figures.stride({walk=person.walk,cycles=person.cycles},moved,person.pace,elapsed,Figures.seed_of(person.id),person.skirt)
		var step: float=gait.step
		if elapsed>0:
			person.walk=gait.walk;person.cycles=gait.cycles
			if moved>.0005:
				var along: Vector3=nav.point(next,origin)-nav.point(point,origin)
				# Turn into the new heading over a few steps instead of snapping to it.
				forward=forward.normalized().slerp(along.normalized(),clampf(elapsed*6.0,0,1)) if forward.length_squared()>.0001 and forward.normalized().dot(along.normalized())>-.95 else along
		person.forward=forward
		if position.distance_squared_to(camera)<10000:
			result.append({pose=Transform3D(Basis.looking_at(forward.normalized()),position),id=person.id,walk=person.walk,step=step,cycles=person.cycles,seated=false,distance=position.distance_squared_to(camera),fade=clampf((35-age)/5,0,1)})
	return result
