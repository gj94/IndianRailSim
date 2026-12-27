extends RefCounted
## Sweeps the rendered axles over the same contacts used by sound and track gaps, and
## moves each vehicle's sprung body (sim/ride_dynamics.gd) with its family's suspension
## (game/ride_profiles.gd): points, curves, track quality by line, hunting and, for
## screw- and centre-buffer-coupled rakes, slack running in and out along the train
## (game/ride_slack.gd). Presentation only (docs/ride-dynamics.md).
const Body := preload("res://sim/ride_dynamics.gd")
const Sweep := preload("res://game/contact_sweep.gd")
const Profiles := preload("res://game/ride_profiles.gd")
const Slack := preload("res://game/ride_slack.gd")
const Brake := preload("res://game/cab_brake.gd")
## Graphics -> Ride motion: 1 realistic, .5 gentle, 0 off (bodies follow the track
## exactly and nothing is worked out).
static var motion_scale := 1.0
var bodies := []
var sweep := Sweep.new()
var _view: WeakRef
var view:
	get: return _view.get_ref()
var axles := []
var last_speed := 0.0
var last_cab := 0
var last_distance := 0.0
var ready := false
var contact_count := 0
## Grows with every update that moved a body (ported_train_view.gd keeps still poses).
var version := 0
## At a stand with every body at rest (within a micrometre and a microradian, then put
## exactly at rest): nothing moves until the train does, so nothing is worked out.
var settled := false
const REST := 1e-6
## Run-in and run-out impacts between vehicles since the reader last cleared it, as
## {car = formation index of the vehicle ahead of the coupling, other = the one behind,
## strength = 0..1, kind = "run_in" (buffing) or "run_out" (draw)}. For the sound; nothing
## here reads it, and it is capped so an unread list stays small.
var buffer_hits := []
const HITS_KEPT := 64
const SLACK_LURCH := 1.5
## The train's acceleration, smoothed (the simulation's speed moves in ticks).
var _acceleration := 0.0
var slack = null
## Distinct profiles of this rake and each body's index into them.
var _profiles := []
var _profile_of := PackedInt32Array()
var _axle_share := PackedFloat64Array()
var _terms := []

func _init(vehicle) -> void:
	_view=weakref(vehicle)
	var formation: Array=vehicle.formation if "formation" in vehicle else []
	for i in vehicle.cars.size():
		var body := Body.new()
		if i<formation.size():
			var model: String=formation[i].model
			body.profile=Profiles.for_model(model)
			body.half=float(Profiles.Stock.geometry(model).bogie)
		var at:=_profiles.find(body.profile)
		if at<0: _profiles.append(body.profile); at=_profiles.size()-1
		_profile_of.append(at)
		bodies.append(body)
	if not formation.is_empty() and "choice" in vehicle:
		var kind: String=Profiles.coupling(vehicle.choice)
		if kind!="none" and formation.size()>1:
			var masses := PackedFloat64Array()
			for entry in formation: masses.append(Profiles.mass(entry.model))
			slack=Slack.new(masses,Profiles.COUPLINGS[kind])

func reset(at: float) -> void:
	axles=view.sound_axles()
	# Two bogies a vehicle: an axle's share of its bogie (a half on coaches, a third on Co-Co).
	_axle_share.resize(bodies.size()); _axle_share.fill(0.0)
	for axle in axles: _axle_share[axle.car]+=1.0
	for i in bodies.size(): _axle_share[i]=2.0/_axle_share[i] if _axle_share[i]>0.0 else 1.0
	_axle_backs.clear()
	sweep.reset()
	for i in bodies.size(): bodies[i].reset(at-view._center(i))
	last_speed=view.train.speed; last_cab=view.train.cab_end
	last_distance=at; ready=true
	settled=false; version+=1
	_acceleration=0.0
	if slack!=null: slack.reset()

## Reused each update: the axles' distances behind the head and, per body, its curve's
## uncompensated acceleration per (m/s)² and the track's roughness there (the same for
## every slice of one update: it depends on where each body is, not when).
var _axle_backs := []
var _body_curves := PackedFloat64Array()
var _body_cant := PackedFloat64Array()
var _body_quality := PackedFloat64Array()
var _curves_ready := false

func update(delta: float,layout) -> void:
	if delta<=0 or layout==null: return
	var v=view
	if motion_scale<=0.0:
		# Off: bodies on the track; nothing worked out until it is turned on again.
		if not settled:
			for body in bodies: body.reset(body.distance)
			settled=true; version+=1; ready=false
		return
	var P=v.get_script()
	var prof: bool=P.get("profiling")==true
	var _p:=Time.get_ticks_usec() if prof else 0
	var at: float=v.motion.odometer() if v.motion!=null else v.train.odometer
	if not ready or last_cab!=v.train.cab_end or absf(at-last_distance)>40: reset(at)
	var standing: bool=v.train.speed==0.0 and last_speed==0.0 and at==last_distance
	if settled and standing: return
	settled=false
	version+=1
	var locations := []
	if v.motion!=null and v.motion.has_method("locate_into"):
		if _axle_backs.size()!=axles.size():
			_axle_backs.clear()
			for axle in axles:_axle_backs.append(axle.x)
		v.motion.locate_into(_axle_backs,locations)
	else:
		for axle in axles:
			locations.append(v.motion.locate(axle.x) if v.motion!=null else v.train.locate_behind(v.graph,axle.x))
	_curves_ready=false
	if prof:_p=P._part("ride_locate",_p)
	var hits := sweep.advance(locations,layout,delta)
	if prof:_p=P._part("ride_sweep",_p)
	if sweep.discontinuity: reset(at); return
	var raw := clampf((v.train.speed-last_speed)/delta,-1.5,1.5)
	# Smoothed over about a fifth of a second: the speed moves in simulation ticks.
	_acceleration+=(raw-_acceleration)*(1.0-exp(-delta/.2))
	var acceleration := _acceleration
	_advance(delta,at,acceleration,layout)
	# Each impulse at the frame's end, carried forward by the time since the wheel
	# struck (the bodies are linear between their stops; a frame of decay is a few per cent).
	for hit in hits:
		var axle: Dictionary=axles[hit.axle]
		var car: int=axle.car
		var along: float=(v._center(car)-axle.x)/maxf(1,v.Stock.geometry(v.formation[car].model).bogie)
		var c: Dictionary=hit.contact
		var turn: float=locations[hit.axle].dir*v._direction(car)
		# A point turns the bogie once: each of its axles carries its share of the kick.
		bodies[car].contact(v.train.speed,c.get("ride",c.strength),along*v._direction(car),c.side*turn,c.get("kick",0.0)*turn*_axle_share[car],-float(hit.relative))
		contact_count+=1
	if slack!=null: _slack(delta,acceleration)
	last_distance=at; last_speed=v.train.speed
	if standing and hits.is_empty() and _at_rest():
		for body in bodies:
			body.displacement=Vector3.ZERO;body.velocity=Vector3.ZERO
			body.angles=Vector3.ZERO;body.angular_velocity=Vector3.ZERO
			body.hunt=Vector3.ZERO
		settled=true
	if prof:P._part("ride_bodies",_p)

## The frame: every body over the same sub-steps, so each profile's spring terms are
## worked out once an update, not once a body.
var _count := 1
func _advance(delta: float,at: float,acceleration: float,layout) -> void:
	if delta<=0: return
	var v=view
	_count=Body.steps(delta)
	_terms.resize(_profiles.size())
	for k in _profiles.size(): _terms[k]=Body.terms(_profiles[k],delta/_count)
	if not _curves_ready:
		_curves_ready=true
		_body_curves.resize(bodies.size()); _body_cant.resize(bodies.size()); _body_quality.resize(bodies.size())
		var backs:=[]
		for i in bodies.size():backs.append(v._center(i))
		var locs:=[]
		if v.motion!=null and v.motion.has_method("locate_into"):v.motion.locate_into(backs,locs)
		else:
			for back in backs:locs.append(v.motion.locate(back) if v.motion!=null else v.train.locate_behind(v.graph,back))
		var graph: TrackGraph=layout.graph
		for i in bodies.size():
			var loc: Dictionary=locs[i]
			var edge: Dictionary=graph.edges[loc.edge]
			var curve: float=layout.curvature(loc.edge,loc.s)
			_body_curves[i]=curve*loc.dir*v._direction(i)
			var zone := _points_zone(layout,loc.edge,loc.s)
			_body_cant[i]=0.0 if zone>0 else Profiles.cant_acceleration(edge,curve)
			# Points: the straight road a little rougher than plain line, a diverging road clearly.
			_body_quality[i]=_edge_quality(edge)*(1.0 if zone==0 else (1.3 if zone==1 else 1.8))
	var speed: float=v.train.speed
	for i in bodies.size():
		var curve: float=_body_curves[i]
		# The curve's pull that its cant does not balance (none on points: never canted).
		var lateral: float=signf(curve)*maxf(speed*speed*absf(curve)-_body_cant[i],0.0)
		bodies[i].step(_terms[_profile_of[i]],_count,at-v._center(i),speed,acceleration*v._direction(i),lateral,_body_quality[i])

## 0 off points, 1 on the straight road through a set of points, 2 on a diverging road.
static func _points_zone(layout,edge: String,s: float) -> int:
	var list: Array=layout.junctions.get(edge,[])
	if list.is_empty(): return 0
	var length: float=layout.graph.edges[edge].length
	var a: String=layout.graph.edges[edge].a
	for j in list:
		var from_node: float=s if a==j.node else length-s
		if from_node<=maxf(j.end,j.nose)+3.0: return 2 if j.get("diverging",false) else 1
	return 0

## Track roughness by edge, worked out once per edge (game/ride_profiles.gd quality()).
static var _qualities := {}
static func _edge_quality(edge: Dictionary) -> float:
	var known=_qualities.get(edge.id)
	if known!=null: return known
	var q: float=Profiles.quality(edge)
	_qualities[edge.id]=q
	return q

## Slack along the train: the couplings' play taken up as the train starts and brakes;
## each vehicle's jolt as it is picked up or runs in is felt by its body, fore and aft.
func _slack(delta: float,acceleration: float) -> void:
	var v=view
	var train=v.train
	# In train order, head first (driven from the other end, or the locomotive run round,
	# the formation lies the other way): arranged again when that changes.
	var n:=bodies.size()
	var key: int=train.cab_end*2+(1 if v._center(0)<=v._center(n-1) else 0)
	if slack.order.size()!=n or slack.cab!=key:
		var chain:=[]
		for i in n: chain.append(i)
		chain.sort_custom(func(a,b): return v._center(a)<v._center(b))
		var backs:=PackedFloat64Array()
		for i in chain: backs.append(v._center(i))
		slack.arrange(PackedInt32Array(chain),key,backs)
	var order: PackedInt32Array=slack.order
	# Power or brake from the handle; with it at coast (or not reported), from the
	# acceleration beyond what gradients and running resistance give.
	var handle: float=train.controller
	var traction:=0.0
	var braking:=0.0
	# (Driven by hand, the brake works on after the handle has gone back to coast.)
	var brake: float=Brake.effort(train) if Brake.real(train) else 0.0
	if handle>.01 and brake<.05: traction=maxf(acceleration,0.0)
	elif handle< -.01 or train.emergency or brake>.05: braking=minf(acceleration,0.0)
	else:
		traction=maxf(acceleration-.04,0.0)
		braking=minf(acceleration+.12,0.0)
	var jolts: PackedFloat64Array=slack.advance(delta,acceleration,traction,braking,train.speed)
	for k in order.size():
		var jolt: float=jolts[k]
		if jolt==0.0: continue
		var i: int=order[k]
		var body=bodies[i]
		# The vehicle is pulled or pushed along with its coupling (forward is -z), and the
		# view in it lurches the more for the person's own give (SLACK_LURCH).
		body.velocity.z-=jolt*SLACK_LURCH*v._direction(i)
		body.angular_velocity.x+=jolt*.02*v._direction(i)
	for hit in slack.hits:
		if buffer_hits.size()>=HITS_KEPT: buffer_hits.pop_front()
		buffer_hits.append({car=order[hit.ahead],other=order[hit.ahead+1],strength=hit.strength,kind=hit.kind})
	slack.hits.clear()

func _at_rest() -> bool:
	for body in bodies:
		for axis in 3:
			if absf(body.displacement[axis])>REST or absf(body.velocity[axis])>REST or absf(body.angles[axis])>REST or absf(body.angular_velocity[axis])>REST:return false
	if slack!=null and not slack.at_rest(): return false
	return true

func offset(index: int) -> Transform3D:
	var body=bodies[index]
	var hunt: Vector3=body.hunt
	var s := motion_scale
	return Transform3D(Basis.from_euler(Vector3(body.angles.x,body.angles.y+hunt.y,body.angles.z+hunt.z)*s),Vector3(body.displacement.x+hunt.x,body.displacement.y,body.displacement.z)*s)
