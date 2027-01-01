extends RefCounted
## Material-batched civil works, in the station chunk's local frame.
const Plans:=preload("res://game/station_precinct_plan.gd")
const Foundation:=preload("res://game/geographic_station_foundation.gd")
static func draw(batch,geo,world: RailWorld,station: Dictionary,origin: Vector3,props) -> void:
	for plan: Dictionary in Plans.entries(geo.station_sites,station):
		if plan.halt:continue
		var p: Vector3=plan.building-origin
		var basis: Basis=plan.basis
		var half: float=plan.half;var front: float=plan.front;var outer: float=plan.outer
		var depth: float=front-outer
		# One connected ground plane from the entrance steps to the public road.
		var centre: Vector3=p+basis.z*(front+outer)*.5
		Foundation.draw(batch,geo,centre-Vector3.UP*.035,basis,Vector2(half*2,depth),origin)
		batch.box("forecourt",centre-Vector3.UP*.015,Vector3(half*2,.10,depth),Color.WHITE,basis)
		# Entrance promenade, accessible kerb crossing and a separate vehicle lane.
		_slab(batch,p,basis,0,front-2.6,half*2,5.2,.16,"forecourt")
		_slab(batch,p,basis,0,front-8.8,half*2-1,7.0,.05,"station_asphalt")
		_slab(batch,p,basis,0,front-16.0,half*2-1,7.1,.06,"station_asphalt")
		# Protected station-side pavement with a central ramp/crossing.
		for side in [-1,1]:
			_slab(batch,p,basis,side*(half*.5+2),front-5.2,half-4,.22,.22,"concrete")
			for x in range(6,floori(half)-3,4):
				var at: Vector3=p+basis*Vector3(x*side,.65,front-4.95)
				batch.box("station_fence",at,Vector3(.10,1.0,.10),Color.WHITE,basis)
				batch.box("station_white",at+Vector3.UP*.26,Vector3(.115,.10,.115),Color.WHITE,basis)
		var a: Vector3=p+basis*Vector3(-2,0,front-4.0)+Vector3.UP*.22
		var b: Vector3=p+basis*Vector3(2,0,front-4.0)+Vector3.UP*.22
		var c: Vector3=p+basis*Vector3(2,0,front-6.0)+Vector3.UP*.09
		var d: Vector3=p+basis*Vector3(-2,0,front-6.0)+Vector3.UP*.09
		batch.quad("forecourt",a,b,c,d,Vector3.UP)
		for z in range(7):
			_slab(batch,p,basis,0,front-5.9-z*.84,3.9,.38,.065,"station_white")
		# Formal bays leave the entrance/crosswalk and the circulation lane open.
		for side in [-1,1]:
			for x in range(7,floori(half)-2,3):
				_slab(batch,p,basis,float(x)*side,front-16.2,.065,5.0,.071,"station_white")
		var lively: bool=OS.get_environment("TRAIN_GAME_IMPORTED_STATIONS")!="1" # off only for GPU comparisons
		# Prepaid auto stand on one side (a rank in the bays), cars on the other.
		for side in [-1,1]:
			for i in (5 if plan.major else 3):
				var x: float=side*(8.5+i*6.0)
				if absf(x)>half-5:continue
				var kind:="auto_rickshaw" if i==0 else "hatchback"
				if lively and side<0:
					x=-(8.5+i*3.0)
					kind="auto_rickshaw" if i<4 else "hatchback"
				if plan.get("quiet",false) and (i>0 or side>0):continue # one auto, no cars
				props.place(kind,p+basis*Vector3(x,.11,front-16.0),atan2(basis.z.x,basis.z.z)+(PI if side<0 else 0))
		for i in (2 if plan.get("quiet",false) else (10 if plan.major else 5)):
			var x: float=-half+7+i*1.05
			if x>-6:break
			props.place("motorcycle",p+basis*Vector3(x,.08,outer+2.1),atan2(basis.z.x,basis.z.z)+PI*.25)
		# Landscaped pockets outside movement lanes; trees don't occupy pavement.
		for side in [-1,1]:
			var x: float=side*(half-3.2)
			var z: float=outer+2.2
			_slab(batch,p,basis,x,z,4.7,2.8,.30,"concrete")
			_slab(batch,p,basis,x,z,4.3,2.4,.32,"road_shoulder")
			for offset in ([-1.6,1.6] if OS.get_environment("TRAIN_GAME_IMPORTED_STATIONS")!="1" else [-1.3,0,1.3]):
				props.place("shrub",p+basis*Vector3(x+offset,.33,z),0,Vector3(.75,.65,.75))
			# Coconut palms (10 600 triangles; a rain or mango tree is 63 000).
			if lively:props.place("coconut_palm",p+basis*Vector3(x,.33,z),side*1.3,Vector3.ONE*.9)
		# A tea shop by the boundary, facing the station, with its regulars.
		# Open railing keeps the facade visible; gates align with accepted roads.
		var gates:=[0.0];var left_gates:=[];var right_gates:=[]
		for connection in plan.access:
			var local: Vector3=basis.inverse()*(connection[0]-plan.building)
			if absf(local.x+half)<.1:left_gates.append(local.z)
			elif absf(local.x-half)<.1:right_gates.append(local.z)
			else:gates.append(local.x)
		_fence(batch,p,basis,Vector2(-half,outer),Vector2(half,outer),gates,plan.major)
		left_gates.append_array(preload("res://game/station_walk_front.gd").side_gate(world,station,plan,-1.0))
		right_gates.append_array(preload("res://game/station_walk_front.gd").side_gate(world,station,plan,1.0))
		for side in [-1,1]:
			_fence(batch,p,basis,Vector2(side*half,outer),Vector2(side*half,_back(world,station,plan,side*half)),left_gates if side<0 else right_gates,plan.major)
		# A tea shop inside the wall, its back 1.2 m off it, clear of the gates,
		# the corner lamps and the planting pocket, facing the station.
		if lively:
			var shop_x:=INF
			for candidate: float in [half*.45,half*.3,half*.6,half-9.0]:
				if candidate<5.0 or candidate>half-7.0:continue
				if gates.all(func(g):return absf(float(g)-candidate)>6.5):shop_x=candidate;break
			if shop_x<INF:
				tea_shop(batch,p+basis*Vector3(shop_x,.1,outer+2.3),basis,"stall:"+String(station.code),origin)
				for k in (0 if plan.get("quiet",false) else 2):
					# Standing at the counter's ends, glass in hand.
					props.place(["villager_mundu","villager_checked"][k],p+basis*Vector3(shop_x+(k*2-1)*2.2,.1,outer+3.3),atan2(basis.z.x,basis.z.z)+PI+(k-.5)*1.6)
		for x in [-half+2,half-2]:
			for z in [front-4,outer+1]:
				var at: Vector3=p+basis*Vector3(x,0,z)
				batch.box("concrete",at+Vector3.UP*.14,Vector3(.5,.28,.5))
				batch.box("station_fence",at+Vector3.UP*2.5,Vector3(.10,5,.10))
				batch.box("metal",at+Vector3.UP*5+basis.z*.3,Vector3(.35,.12,.8),Color.WHITE,basis)
		# Covered surface drains along the kerb, clear of pedestrian entrances.
		for side in [-1,1]:
			var x: float=side*(half*.5+2.5)
			_slab(batch,p,basis,x,front-5.45,half-5,.25,.056,"station_drain")
			for k in range(6,floori(half)-2,2):
				_slab(batch,p,basis,k*side,front-5.45,.045,.29,.065,"metal")
		for connection in plan.access:_road_link(batch,geo,connection,origin)
	if OS.get_environment("TRAIN_GAME_IMPORTED_STATIONS")!="1":standin_forecourt(batch,geo,world,station,origin,props)

## The paved apron in front of a station building with no surveyed precinct
## (station_precinct_plan._standin): an auto rank by a palm, parked
## two-wheelers and a tea shop.
static func standin_forecourt(batch,geo,world: RailWorld,station: Dictionary,origin: Vector3,props) -> void:
	var quiet: bool=preload("res://game/station_calls.gd").quiet(world.graph,station)
	for plan: Dictionary in preload("res://game/station_building_places.gd").plans(world,station):
		if not plan.get("standin",false) or plan.halt:continue
		var p: Vector3=plan.building-origin
		var basis: Basis=plan.basis
		var width: float=plan.half*2
		var apron: float=plan.apron
		var face: float=-plan.footprint.y*.5
		# The site is not graded: lay the apron on the highest ground under it, but
		# never above the building's floor; the foundation skirts the rest.
		var centre: Vector3=preload("res://game/station_walk_front.gd").apron(geo,plan)-origin
		Foundation.draw(batch,geo,centre-Vector3.UP*.035,basis,Vector2(width,apron),origin)
		batch.box("forecourt",centre-Vector3.UP*.015,Vector3(width,.10,apron),Color.WHITE,basis)
		var at:=func(x: float,z: float)->Vector3:
			var q: Vector3=p+basis*Vector3(x,0,z)
			return Vector3(q.x,maxf(centre.y+.04,geo.ground_at(q.x+origin.x,q.z+origin.z)),q.z)
		var facing: float=atan2(basis.z.x,basis.z.z)
		for i in (1 if quiet else 3):props.place("auto_rickshaw",at.call(-7.0-i*2.6,face-6.4),facing+PI)
		props.place("coconut_palm",at.call(-width*.5+1.4,face-apron+1.6),.4,Vector3.ONE*.9)
		for i in (2 if quiet else 5):props.place("motorcycle",at.call(6.8+i*1.05,face-8.4),facing+PI*.25)
		tea_shop(batch,at.call(minf(15.0,width*.5-1.8),face-apron+1.5),basis,"stall:"+String(station.code),origin)
		if quiet:continue
		props.place("villager_mundu",at.call(minf(15.0,width*.5-1.8)-1.6,face-apron+3.4),facing+.4)
		props.place("villager_checked",at.call(minf(15.0,width*.5-1.8)+1.0,face-apron+3.6),facing-2.2)

## Roadside tea shop (chaya kada): painted plank kiosk, open counter lit warm at
## night, glass snack jars, hanging bananas, a sheet roof and a bench. `basis.z`
## is the way it faces.
## `owner` and `origin`: where its roof's front edge drips in the rain (weather_drip_edges.gd).
static func tea_shop(batch,at: Vector3,basis: Basis,owner: String="",origin: Vector3=Vector3.ZERO) -> void:
	var paint:=Color(.13,.40,.44)
	var lit:=Color(1.0,.78,.48,0.0)
	batch.box("furniture",at+Vector3.UP*1.05,Vector3(2.4,2.1,1.8),paint,basis)
	batch.box("furniture",at+basis*Vector3(0,1.45,.911),Vector3(1.9,.85,.01),lit,basis)
	batch.box("furniture",at+basis*Vector3(0,.98,1.05),Vector3(2.2,.08,.45),Color(.42,.30,.18),basis)
	for k in 4:batch.box("furniture",at+basis*Vector3(-.75+k*.5,1.14,1.1),Vector3(.2,.24,.2),Color(.78,.80,.74),basis)
	for k in 2:batch.box("furniture",at+basis*Vector3(-.5+k*1.0,1.7,1.2),Vector3(.22,.38,.18),Color(.80,.66,.16),basis)
	# Sheet roof sloping to the front, rust-red, on two poles.
	batch.box("furniture",at+basis*Vector3(0,2.3,.7),Vector3(2.8,.05,2.3),Color(.45,.20,.12),basis*Basis(Vector3.RIGHT,.18))
	for x in [-1.3,1.3]:batch.box("furniture",at+basis*Vector3(x,1.05,1.7),Vector3(.06,2.1,.06),Color(.10,.10,.10),basis)
	# A small name board along the roof's front edge.
	batch.box("furniture",at+basis*Vector3(0,2.0,1.84),Vector3(1.8,.3,.04),Color(.62,.10,.08),basis)
	batch.box("furniture",at+basis*Vector3(0,.42,2.3),Vector3(2.0,.06,.36),Color(.42,.30,.18),basis)
	for x in [-.8,.8]:batch.box("furniture",at+basis*Vector3(x,.2,2.3),Vector3(.06,.4,.3),Color(.30,.22,.14),basis)
	if not owner.is_empty():
		preload("res://game/weather_drip_edges.gd").add(owner,origin+at+basis*Vector3(-1.4,2.09,1.83),origin+at+basis*Vector3(1.4,2.09,1.83),basis.z,2.0,preload("res://game/weather_drip_edges.gd").EAVE)

static func halt_boundary(batch,geo,station: Dictionary,origin: Vector3) -> void:
	for plan: Dictionary in Plans.entries(geo.station_sites,station):
		var p: Vector3=plan.building-origin
		_fence(batch,p,plan.basis,Vector2(-plan.half,plan.front-.25),Vector2(plan.half,plan.front-.25),[0.0],false)

## How far back a side fence runs: to the platform's rear, never onto it (the line curves away
## from a wide forecourt: Kannur's stood across platform 1).
static func _back(world: RailWorld,station: Dictionary,plan: Dictionary,x: float) -> float:
	const Bands:=preload("res://game/station_platform_bands.gd")
	var back: float=plan.back
	for face: Dictionary in Bands.faces(station):
		if not Bands.usable(face):continue
		while back>0.0:
			var q: Vector3=plan.building+plan.basis*Vector3(x,0,back)
			var s:=Bands.closest_s(world.graph,face.edge,q)
			var rail: Vector3=world.graph.position(face.edge,s)
			var out: float=(q-rail).dot(world.graph.tangent(face.edge,s,1).cross(Vector3.UP))*float(face.platform_side)
			const Back:=preload("res://game/platform_back.gd")
			if out>2.02+float(face.platform_width)+Back.deep(Back.strip(station,face.edge,face.platform_side),s)+.35 or out<-1.0:break
			back-=.25
	return back

static func _slab(batch,p: Vector3,basis: Basis,x: float,z: float,width: float,depth: float,top: float,kind: String) -> void:
	batch.box(kind,p+basis*Vector3(x,top-.035,z),Vector3(width,.07,depth),Color.WHITE,basis)

## The compound wall of a Kerala station: a low lime-plastered cream wall on
## a maroon plinth with a maroon coping and piers every bay; at a major station
## a lower wall carries steel railings. Open where roads and the entrance enter.
## Runs along the plan's local x or z axis, from a to b (local x, z).
static func _fence(batch,p: Vector3,basis: Basis,a: Vector2,b: Vector2,gates: Array,railing: bool=false) -> void:
	if OS.get_environment("TRAIN_GAME_IMPORTED_STATIONS")=="1":return _old_fence(batch,p,basis,a,b,gates) # GPU comparisons only
	var Building:=preload("res://game/kerala_station_building.gd")
	var d=Building.Drawer.new(batch,Transform3D(basis,p))
	var span:=a.distance_to(b)
	var count:=maxi(1,ceili(span/3.0))
	var along_x: bool=absf(b.x-a.x)>absf(b.y-a.y)
	var cream:=Color(.87,.75,.50);var maroon:=Color(.42,.12,.08)
	var top:=.75 if railing else 1.15
	var open:=[]
	for i in count:
		var start:=a.lerp(b,float(i)/count);var end:=a.lerp(b,float(i+1)/count)
		var centre: Vector2=(start+end)*.5
		var gap:=false
		for gate: float in gates:
			if absf((centre.x if along_x else centre.y)-gate)<4.5:gap=true
		open.append(gap)
	for i in count:
		var start:=a.lerp(b,float(i)/count);var end:=a.lerp(b,float(i+1)/count)
		var c: Vector2=(start+end)*.5
		var length: float=start.distance_to(end)
		var size:=func(l: float,t: float,h: float)->Vector3:return Vector3(l,h,t) if along_x else Vector3(t,h,l)
		if not open[i]:
			d.box(Vector3(c.x,.03,c.y),size.call(length,.34,.66),maroon,Building.TRIM)
			d.box(Vector3(c.x,(.36+top)*.5,c.y),size.call(length,.22,top-.36),cream,Building.WALL)
			d.box(Vector3(c.x,top+.05,c.y),size.call(length,.32,.1),maroon,Building.TRIM)
			if railing:
				var w: Vector3=basis*(Vector3.RIGHT if along_x else Vector3.BACK)
				var q: Vector3=p+basis*Vector3(c.x,0,c.y)
				batch.box("station_fence",q+Vector3.UP*(top+.95),size.call(length,.05,.05),Color.WHITE,basis)
				batch.box("station_fence",q+Vector3.UP*(top+.2),size.call(length,.05,.05),Color.WHITE,basis)
				for k in range(1,floori(length/.28)):
					batch.box("station_fence",q+w*(k*.28-length*.5)+Vector3.UP*(top+.55),Vector3(.025,.8,.025),Color.WHITE,basis)
		# A pier wherever a wall run starts or ends.
		for end_index in [i,i+1]:
			var walled: bool=(end_index<count and not open[end_index]) or (end_index>0 and not open[end_index-1])
			if not walled:continue
			if end_index>0 and end_index<count and end_index!=i:continue
			var e: Vector2=a.lerp(b,float(end_index)/count)
			var pier: float=top+(1.05 if railing else .3)
			d.box(Vector3(e.x,(-.3+pier)*.5,e.y),Vector3(.44,pier+.3,.44),cream,Building.WALL)
			d.box(Vector3(e.x,pier+.06,e.y),Vector3(.54,.12,.54),maroon,Building.TRIM)

static func _old_fence(batch,p: Vector3,basis: Basis,a: Vector2,b: Vector2,gates: Array) -> void:
	var count:=maxi(1,ceili(a.distance_to(b)/2.6))
	for i in count:
		var start:=a.lerp(b,float(i)/count);var end:=a.lerp(b,float(i+1)/count)
		var centre: Vector2=(start+end)*.5
		if gates.any(func(g):return absf((centre.x if absf(b.x-a.x)>absf(b.y-a.y) else centre.y)-float(g))<4.5):continue
		preload("res://game/station_boundary_mesh.gd").section(batch,p+basis*Vector3(start.x,0,start.y),p+basis*Vector3(end.x,0,end.y))

static func _road_link(batch,geo,connection: Array,origin: Vector3) -> void:
	var a: Vector3=connection[0]-origin;var b: Vector3=connection[1]-origin
	var count:=maxi(1,ceili(a.distance_to(b)/3))
	var side: Vector3=(b-a).normalized().cross(Vector3.UP).normalized()*3.0
	for i in count:
		var p:=a.lerp(b,float(i)/count);var q:=a.lerp(b,float(i+1)/count)
		p.y=maxf(p.y,geo.ground_at(p.x+origin.x,p.z+origin.z)+.06)
		q.y=maxf(q.y,geo.ground_at(q.x+origin.x,q.z+origin.z)+.06)
		batch.quad("station_asphalt",p-side,q-side,q+side,p+side,Vector3.UP)
		for signum in [-1,1]:
			var edge_p: Vector3=p+side*signum;var edge_q: Vector3=q+side*signum
			var ground_p: float=geo.ground_at(edge_p.x+origin.x,edge_p.z+origin.z)
			var ground_q: float=geo.ground_at(edge_q.x+origin.x,edge_q.z+origin.z)
			batch.quad("concrete",edge_p,edge_q,Vector3(edge_q.x,minf(ground_q-.1,edge_q.y-.08),edge_q.z),Vector3(edge_p.x,minf(ground_p-.1,edge_p.y-.08),edge_p.z),side.normalized()*signum)
