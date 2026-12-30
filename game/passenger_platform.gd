extends RefCounted
## Platform queues and disembarked people remain in railway coordinates on rebases.
const Surface:=preload("res://game/platform_navigation.gd")
const Figures:=preload("res://game/passenger_figures.gd")
const NOBODY:=[]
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
		if nav.clear(candidate):queue=candidate;break
	return {nav=nav,entry=entry.point,queue=queue}

## No more than MOST walk away at a time; whoever gets off close to you is always taken on (they vanished at the door
## while an express emptied at Shoranur, up to NEAR_MOST).
const MOST:=160
const NEAR_MOST:=480
func remember(key: String, seed_value: int, berth: Dictionary, completed: float, now: float, near:=false) -> void:
	if departures.has(key) or now-completed>30 or departures.size()>=(NEAR_MOST if near else MOST):return
	# People do not all walk at one speed, or along one line.
	var person_seed:=Figures.seed_of(seed_value)
	departures[key]={id=seed_value,nav=berth.nav,point=berth.queue,born=completed,updated=now,leaves=maxf(completed+SEEN,now-FADING*.5),going=false,turn=0.0,turns_until=0.0,stopped=0.0,tries=0,walk=0.0,travelled=0.0,cycles=0.0,
		speed=.95+.5*fposmod(person_seed*5.3,1.0),lane=fposmod(person_seed*9.7,1.0),skirt=Figures.skirted(Figures.rider(seed_value),seed_value)}

## Everybody walking away, as they stand now. Each one's way is worked out a tenth of a second ahead, at their own
## moments, and between two such places they go straight: worked out in every frame it was 3 ms for a full platform.
## `worth`: beyond this many metres nobody is drawn (passenger_crowd.gd); they walk on by the second and are left out.
func actors(now: float, origin: Vector3, camera: Vector3, worth:=INF) -> Array:
	var result:=[];var cells:={}
	for key in departures.keys():
		var person: Dictionary=departures[key]
		if now>person.leaves+FADING:departures.erase(key);continue
		if not person.has("target"):_set_off(person,origin)
		elif person.origin!=origin:
			person.at=person.nav.point(person.point,origin);person.from=person.nav.point(person.was,origin);person.origin=origin
		var away: float=(person.at as Vector3).distance_to(camera);var near:=away<=worth+3.0
		# Nobody who is still walking dissolves in front of you.
		if now>=person.leaves and not person.going:
			if away<BEFORE_YOU and not person.stands and now-person.born<LONGEST:person.leaves=now+1.0
			else:person.going=true;person.leaves=now
		if now>=person.updated and not person.stands:
			if cells.is_empty():cells=_cells()
			_walk_on(person,now+(.08+.04*fposmod(person.id*.618,1.0) if near else .7+.3*fposmod(person.id*.618,1.0)),cells)
		if not near:continue
		var u:=1.0 if person.stands else clampf((now-person.since)/maxf(person.updated-person.since,.001),0,1)
		var position:=(person.from as Vector3).lerp(person.at,u);var apart:=position.distance_squared_to(camera)
		if apart>=10000:continue
		var forward:=(person.faced as Vector3).lerp(person.forward,u)
		if forward.length_squared()<.0001:forward=person.forward
		result.append({pose=Transform3D(Basis.looking_at(forward.normalized()),position),id=person.id,walk=lerpf(person.walked,person.walk,u),step=lerpf(person.stepped,person.step,u),
			cycles=lerpf(person.turned,person.cycles,u),seated=false,distance=apart,fade=clampf((person.leaves+FADING-now)/FADING,0,1),road=person.nav.edge,point=person.point})
	return result

func _set_off(person: Dictionary, origin: Vector3) -> void:
	var nav=person.nav;var point: Vector2=person.point
	person.target=Vector2((nav.start+nav.end)*.5+float(posmod(person.id,9)-4),2.02+nav.width-.5-person.lane*minf(1.2,nav.width*.3))
	person.forward=(nav.graph.tangent(nav.edge,point.x,1)*(1.0 if point.x<(nav.start+nav.end)*.5 else -1.0)).normalized()
	person.at=nav.point(point,origin);person.origin=origin;person.was=point;person.from=person.at;person.since=person.updated
	person.faced=person.forward;person.walked=person.walk;person.step=0.0;person.stepped=0.0;person.turned=person.cycles;person.pace=0.0;person.stands=false

## Who is where, in one-metre cells along each platform: nobody walks through the back
## of the person in front, they fall in behind.
func _cells() -> Dictionary:
	var cells:={}
	for key in departures:
		var q: Dictionary=departures[key]
		var cell: int=q.nav.get_instance_id()*4096+floori(q.point.x)
		if not cells.has(cell):cells[cell]=[]
		cells[cell].append(q)
	return cells

## Works out where `person` is at the time `then`, from where they are at `updated`.
func _walk_on(person: Dictionary, then: float, cells: Dictionary) -> void:
	var nav=person.nav;var point: Vector2=person.point;var target: Vector2=person.target
	var elapsed: float=clampf(then-person.updated,0,2)
	person.from=person.at;person.was=point;person.since=person.updated;person.faced=person.forward
	person.walked=person.walk;person.stepped=person.step;person.turned=person.cycles;person.updated=then
	var heading:=(target-point).normalized();var left:=point.distance_to(target)
	var speed: float=person.speed
	var cell: int=nav.get_instance_id()*4096+floori(point.x)
	if left>.2 and _in_front(cells,cell,point,heading):
		# Round whoever is in front, on the side away from the train first; between others at a crawl.
		var in_wards:=.75 if heading.x>0 else -.75;var found:=false
		if left>1.5:
			for turn: float in ([in_wards,-in_wards] if point.y>3.4 else [in_wards]):
				if _in_front(cells,cell,point,heading.rotated(turn)):continue
				person.turn=turn;person.turns_until=then+.8;found=true;break
		if not found:speed=minf(speed,.25)
	# (And keeps to that side for a moment, or they would weave.)
	if person.turns_until>then and left>1.5:heading=heading.rotated(person.turn);speed*=.9
	# A stride takes a moment to reach and to leave.
	person.pace=move_toward(person.pace,0.0 if left<.2 else speed,elapsed*2.2)
	var next: Vector2=nav.move(point,heading*minf(person.pace*elapsed,left)) if person.pace>0 else point
	person.point=next
	if next!=point:person.at=nav.point(next,person.origin)
	var moved:=next.distance_to(point)
	# Up against a pillar or a trolley: along it, away from the train first, the other way if that leads nowhere either.
	person.stopped=person.stopped+elapsed if person.pace>.2 and moved<person.pace*elapsed*.35 else 0.0
	if person.stopped>.35:
		person.stopped=0.0;person.tries+=1
		person.turn=(1.45 if target.x>point.x else -1.45)*(1.0 if posmod(person.tries,4)<2 else -1.0);person.turns_until=then+1.1
	# Stride and phase by the distance covered (the foot on the ground stays put, setting off and stopping too).
	var gait:=Figures.stride({walk=person.walk,cycles=person.cycles},moved,person.pace,elapsed,Figures.seed_of(person.id),person.skirt)
	person.step=gait.step;person.walk=gait.walk;person.cycles=gait.cycles
	if moved>.0005:
		var along:=((person.at as Vector3)-(person.from as Vector3)).normalized()
		# Turn into the new heading over a few steps instead of snapping to it.
		var forward: Vector3=person.forward
		person.forward=forward.slerp(along,clampf(elapsed*4.0,0,1)) if forward.dot(along)>-.95 else forward.rotated(Vector3.UP,minf(elapsed*8.0,1.5))
	person.stands=left<.2 and person.pace<=0.0 and person.walk<=0.0

static func _in_front(cells: Dictionary, cell: int, point: Vector2, heading: Vector2) -> bool:
	for offset in [-1,0,1]:
		for other: Dictionary in cells.get(cell+offset,NOBODY):
			var gap: Vector2=other.point-point
			if gap.length_squared()<.49 and gap.dot(heading)>.05+.35*gap.length():return true
	return false

## People who have got off are seen for so long, seconds, and then dissolve; those walking near you for longer.
const SEEN:=30.0
const FADING:=5.0
const LONGEST:=100.0
const BEFORE_YOU:=25.0
