extends Node3D
## Road traffic on the Kerala map's own roads around the camera (docs/road-traffic.md):
## cars, autos, two-wheelers, KSRTC and private buses, lorries and mini-trucks keeping
## left, following each other, giving way at junctions and queueing at level crossings
## while the barriers are down. Presentation only: it reads the crossings' states the way
## game/level_crossing_view.gd does and never touches the railway.
##
## Work: lanes are built per map tile on worker threads (game/road_traffic_lanes.gd) and
## the vehicles are stepped on a worker thread (game/road_traffic_sim.gd); the main thread
## only hands over the camera and crossing states and uploads one buffer per MultiMesh
## (each vehicle kind near and far, the night's lamp glow and headlight pools). No nodes
## or scripts per vehicle.
const Sim := preload("res://game/road_traffic_sim.gd")
const Reflections := preload("res://game/weather_reflections.gd")
const Lanes := preload("res://game/road_traffic_lanes.gd")
const Vehicles := preload("res://game/road_vehicles.gd")
const Gates := preload("res://game/level_crossing_view.gd")
## Road life (docs/road-life.md): people on the roads and the gatemen's flags, from the same
## worker step and drawn the same way (TRAIN_GAME_NO_ROAD_LIFE=1: none of it).
const RoadLife := preload("res://game/road_life.gd")
const Figures := preload("res://game/passenger_figures.gd")

## The graphics option (game/graphics_options.gd "road_traffic"): "off", "light" or "busy".
## TRAIN_GAME_ROAD_TRAFFIC (off / light / busy) sets it for a run (before/after measurements).
static var level := OS.get_environment("TRAIN_GAME_ROAD_TRAFFIC") if OS.get_environment("TRAIN_GAME_ROAD_TRAFFIC") in ["off","light","busy"] else "busy"
const AMOUNT := {"off":0.0,"light":.5,"busy":1.0}
const MAX_STEP := .25        # seconds of traffic a frame at most (x8/x16 cost no more)
const BUILDERS := 2

var view
var world
var sim
var near_nodes:=[]
var far_nodes:=[]
var glow_node: MultiMeshInstance3D
var pool_node: MultiMeshInstance3D
var body_material: ShaderMaterial
var glow_material: ShaderMaterial
var pool_material: ShaderMaterial
## Wet roads (docs/wet-weather.md "Roads"): spray behind the vehicles, lamps' streaks in the wet.
var spray_node: MultiMeshInstance3D
var streak_node: MultiMeshInstance3D
var streak_material: ShaderMaterial
var people_nodes:=[]       # per RoadLife.FIGURES: middle detail, low detail
var flag_node: MultiMeshInstance3D
var _wet_read:=-100000
var _lamps:=0.0
var _step:=-1
var _builds:={}            # tile key -> [task, slot]
var _geos:=[]              # a copy of the route data per builder slot, made on its thread
var _free_slots:=[]
var _last_time:=-1.0
var _last_camera:=Vector2(INF,INF)
var _crossings:=[]
var _crossing_focus:=Vector2(INF,INF)
var _crossing_read:=-100000
var _night_read:=-100000
var closing:=false
var _stepped_at:=Vector2(INF,INF)
var _stepped_amount:=-1.0
var _sent_states:={}
## TRAIN_GAME_TRAFFIC_DEBUG=1 prints the traffic's numbers every two seconds.
static var DEBUG:=OS.has_environment("TRAIN_GAME_TRAFFIC_DEBUG")
var _debug_read:=0
var _worst_usec:=0
var _parts:=[0,0,0]
## Main-thread time of the last update (microseconds), and the worker's last step.
var update_usec:=0

func setup(v) -> void:
	view=v;world=v.world
	name="RoadTraffic"
	sim=preload("res://game/road_life_sim.gd").new() if RoadLife.enabled else Sim.new()
	sim.tile_keys=v.geo.tile_keys
	_geos.resize(BUILDERS)
	for i in BUILDERS:_free_slots.append(i)
	Lanes.crossings()
	body_material=ShaderMaterial.new();body_material.shader=load("res://game/shaders/road_vehicle.gdshader")
	body_material.set_shader_parameter("grime",preload("res://game/house_wear.gd").strength()) # road dirt; TRAIN_GAME_NO_HOUSE_WEAR=1 turns it off
	glow_material=ShaderMaterial.new();glow_material.shader=load("res://game/shaders/road_vehicle_glow.gdshader")
	pool_material=ShaderMaterial.new();pool_material.shader=glow_material.shader;pool_material.set_shader_parameter("pool",true)
	for kind: String in Vehicles.ORDER:
		var meshes: Dictionary=Vehicles.meshes(kind)
		var riders: Array=RoadLife.riders(kind) if RoadLife.enabled else []
		near_nodes.append(_multimesh("Traffic_"+kind,meshes.near if riders.is_empty() else meshes.bare,body_material,true))
		var on_it:=[]
		for one: Dictionary in riders:
			on_it.append(_multimesh("Riders_"+one.name,one.mesh,one.material,true));_rider_materials.append([one.material,near_nodes.size()-1])
		_riders.append(on_it)
		far_nodes.append(_multimesh("TrafficFar_"+kind,meshes.far,body_material,false))
	glow_node=_multimesh("TrafficGlow",_flare_mesh(),glow_material,false)
	pool_node=_multimesh("TrafficHeadlightPools",_pool_mesh(),pool_material,false)
	streak_material=ShaderMaterial.new();streak_material.shader=glow_material.shader;streak_material.set_shader_parameter("streak",true)
	streak_node=_multimesh("TrafficWetStreaks",_flare_mesh(),streak_material,false)
	var spray_material:=ShaderMaterial.new();spray_material.shader=load("res://game/shaders/road_vehicle_spray.gdshader")
	spray_node=_multimesh("TrafficSpray",_flare_mesh(),spray_material,false)
	if RoadLife.enabled:
		var looks:=RoadLife.looks()
		for k in RoadLife.FIGURES.size():
			if not looks[k].is_empty():
				# A new person: the outfit where the old figure was, the head beside it with the same data.
				for name: String in [looks[k][1],looks[k][0]]:
					var piece: Dictionary=RoadLife.road_piece(name,k)
					sim.figure_poses[k]=piece.pose
					_people_materials.append([piece.material,k])
					var into:=people_nodes if name==looks[k][1] else _heads
					into.append(_multimesh("RoadPeople_"+name,piece.meshes[1],piece.material,false))
					into.append(_multimesh("RoadPeopleFar_"+name,piece.meshes[2],piece.material,false))
				if k==RoadLife.GATEMAN:sim.gate_hand=RoadLife.People.Motion.hold_point(RoadLife.People.info(looks[k][0]),false,RoadLife.GATEMAN_SEED).hand
				continue
			_heads.append(null);_heads.append(null)
			var figure: Dictionary=Figures.figure(Figures.kind(RoadLife.FIGURES[k],false))
			sim.figure_poses[k]=figure.pose
			var material: ShaderMaterial=RoadLife.people_material(figure.material,figure.pose)
			if material!=null:_people_materials.append([material,k])
			people_nodes.append(_multimesh("RoadPeople_"+RoadLife.FIGURES[k],figure.meshes[1],material,false))
			people_nodes.append(_multimesh("RoadPeopleFar_"+RoadLife.FIGURES[k],figure.meshes[2],material,false))
		_people_shown.resize(RoadLife.FIGURES.size())
		if looks[RoadLife.GATEMAN].is_empty():sim.gate_hand=Figures.hold_point(Figures.kind(RoadLife.FIGURES[RoadLife.GATEMAN],false),RoadLife.GATEMAN_SEED).hand
		var flag_material:=ShaderMaterial.new();flag_material.shader=load("res://game/shaders/road_life_flag.gdshader")
		flag_node=_multimesh("RoadLifeFlags",RoadLife.flag_mesh(),flag_material,false)
	v.root.add_child(self)
	tree_exiting.connect(_shutdown)

func _multimesh(label: String,mesh: Mesh,material: Material,shadows: bool) -> MultiMeshInstance3D:
	var mm:=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.use_custom_data=true
	mm.mesh=mesh
	# Road life: room for the first sixteen is made now, under the loading screen (the step's
	# buffers begin at sixteen), not in the frame the first of a kind comes into view.
	if RoadLife.enabled:mm.instance_count=16;mm.visible_instance_count=0
	var node:=MultiMeshInstance3D.new()
	node.name=label;node.multimesh=mm;node.material_override=material
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.gi_mode=GeometryInstance3D.GI_MODE_DISABLED
	node.visible=false
	add_child(node)
	return node

static func _flare_mesh() -> Mesh:
	var quad:=QuadMesh.new()
	quad.size=Vector2.ONE
	return quad

## A card on the road ahead of a vehicle's nose: from 0.5 to 13 m ahead, 3.2 m wide at the
## vehicle and 7.2 m at the far end (road_vehicle_glow.gdshader reads both back from the place)
## (UV.y 1 at the vehicle, 0 far ahead).
static func _pool_mesh() -> Mesh:
	var v:=PackedVector3Array([Vector3(-1.6,0,-.5),Vector3(1.6,0,-.5),Vector3(3.6,0,-13.0),Vector3(-3.6,0,-13.0)])
	var uv:=PackedVector2Array([Vector2(0,1),Vector2(1,1),Vector2(1,0),Vector2(0,0)])
	var arrays:=[];arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=v;arrays[Mesh.ARRAY_TEX_UV]=uv
	arrays[Mesh.ARRAY_NORMAL]=PackedVector3Array([Vector3.UP,Vector3.UP,Vector3.UP,Vector3.UP])
	arrays[Mesh.ARRAY_INDEX]=PackedInt32Array([0,2,1,0,3,2])
	var mesh:=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return mesh

## Road life (docs/road-life.md): the traffic is stepped ten times a second, not every frame,
## and between steps the vertex shaders run each vehicle and walker on by its own speed times
## the traffic seconds since the step (`age`). Without road life: a step a frame, as before.
const STEP_MSEC := 100
const AGE_MOST := .35       # a step that is late (the first fill) leaves the picture standing
var _clock:=0.0             # traffic seconds run: the railway's clock, at most MAX_STEP a frame
var _step_clock:=0.0        # the clock the running (or last) step takes the traffic to
var _shown_clock:=0.0       # the clock of the picture in the MultiMeshes
var _step_started:=-100000
var _reset:=false
var _age:=-1.0
var _people_materials:=[]   # [material of the roads' own, which of RoadLife.FIGURES]
var _heads:=[]              # of the new people, beside people_nodes (null: an old figure is whole)
var _people_shown:=PackedInt32Array()
var _riders:=[]             # of each kind, the nodes drawn with its near buffer: who rides it
var _rider_materials:=[]    # [material, which kind]

func _process(_delta: float) -> void:
	if closing or world==null:return
	var began:=Time.get_ticks_usec()
	var amount: float=AMOUNT.get(level,1.0)
	if amount<=0.0:
		if visible:visible=false
		if _step>=0 and WorkerThreadPool.is_task_completed(_step):
			WorkerThreadPool.wait_for_task_completion(_step);_step=-1
			sim.clear_cars()
		update_usec=Time.get_ticks_usec()-began
		return
	if not visible:visible=true
	# Measuring: the renderer first runs what other threads queued for it (on the main
	# thread when rendering is not on its own thread); that is not the traffic's cost.
	if (DEBUG or STATS) and RenderingServer.is_on_render_thread():
		var flush:=Time.get_ticks_usec()
		RenderingServer.multimesh_get_instance_count(near_nodes[0].multimesh.get_rid())
		began+=Time.get_ticks_usec()-flush
	# The railway's clock since last frame; a jump (a saved game, a later time) starts the roads afresh.
	var now: float=world.time
	var dt:=0.0
	if _last_time>=0.0:
		dt=now-_last_time
		if dt<0.0 or dt>20.0:_reset=true;dt=0.0
	_last_time=now
	_clock+=minf(dt,MAX_STEP)
	if _step>=0 and WorkerThreadPool.is_task_completed(_step):
		WorkerThreadPool.wait_for_task_completion(_step);_step=-1
		var mark:=Time.get_ticks_usec()
		_upload()
		_shown_clock=_step_clock;_age=-1.0
		_mark_upload=Time.get_ticks_usec()-mark
		if DEBUG:_parts[0]=maxi(_parts[0],_mark_upload)
		_build_wanted()
		_hold_barriers()
		_note_pending()
	if RoadLife.enabled:_run_on(clampf(_clock-_shown_clock,0.0,AGE_MOST))
	# A step still running keeps last picture; with road life the next starts a tenth of a second
	# after the last (sooner when the game runs fast: no more than .3 s of traffic between pictures).
	if _step>=0 or (RoadLife.enabled and Time.get_ticks_msec()-_step_started<STEP_MSEC and _clock-_step_clock<.3):
		_note_time(began)
		return
	var camera:=get_viewport().get_camera_3d()
	if camera==null:return
	var origin: Vector3=view.coordinate_origin
	var eye:=camera.global_position
	var cx: float=float(eye.x)+float(origin.x);var cz: float=float(eye.z)+float(origin.z)
	var at:=Vector2(cx,cz)
	var look:=-camera.global_transform.basis.z
	sim.camera=at;sim.camera_y=eye.y
	sim.forward=Vector2(look.x,look.z).normalized() if Vector2(look.x,look.z).length_squared()>1e-6 else Vector2(0,-1)
	sim.origin_x=origin.x;sim.origin_z=origin.z
	if _reset or (_last_camera.x!=INF and at.distance_to(_last_camera)>400.0):sim.clear_cars()
	_reset=false
	_last_camera=at
	var step_dt:=_clock-_step_clock
	sim.hour=fmod(world.clock_seconds()/3600.0,24.0)
	sim.amount=amount
	if Time.get_ticks_msec()-_night_read>1000:
		_night_read=Time.get_ticks_msec()
		var night: float=Gates._night(world);var dark:=night
		# Headlights on in heavy rain by day too (drivers in Kerala do), softer than at night.
		var g: Color=preload("res://game/weather_ground.gd").here
		night=maxf(night,.45*smoothstep(.45,.8,g.a))
		sim.night=night
		sim.raining=g.a>.25
		if night!=_lamps or Time.get_ticks_msec()-_wet_read>4000:
			_lamps=night;_wet_read=Time.get_ticks_msec()
			for material: ShaderMaterial in [body_material,glow_material,pool_material,streak_material]:material.set_shader_parameter("night",night)
			body_material.set_shader_parameter("dark",dark)
		# The road's water round the camera: pools dim and streaks grow on a wet road.
		var wet: float=clampf(maxf(g.r,g.b),0.0,1.0)
		# (With a map, a place out of view may be wet when the camera's is not: each vehicle asks.)
		sim.wet_any=g.r>.02 or g.b>.02 or g.a>.02 or not preload("res://game/weather_ground.gd").published().is_empty()
		for material: ShaderMaterial in [pool_material,streak_material]:material.set_shader_parameter("wet",wet)
	sim.scene_offset=Vector2(-view.coordinate_origin.x,-view.coordinate_origin.z)
	# Spray within 220 m from High up, less on lower presets (none on Performance).
	sim.spray_scale=clampf(float(preload("res://game/weather_ground.gd").detail),0.0,1.0)
	var mark_states:=Time.get_ticks_usec()
	var changed:=_crossing_states(at)
	# Nothing moves (paused, a still picture): no step, nothing to upload.
	if step_dt<=0.0 and not changed and sim.warmed and _builds.is_empty() and sim.asked.is_empty() and amount==_stepped_amount and at.distance_squared_to(_stepped_at)<.0004:
		_note_time(began)
		return
	_stepped_at=at;_stepped_amount=amount
	_note_pending()
	# What the debug line prints, read before the step owns the sim (it replaces its lists).
	var counts:=[sim.lanes.size(),sim.cars.size(),sim.tiles.size(),sim.asked.size(),sim.step_usec,sim.warmed] if DEBUG else []
	var mark_task:=Time.get_ticks_usec()
	_step_clock=_clock;_step_started=Time.get_ticks_msec()
	_step=WorkerThreadPool.add_task(sim.step.bind(step_dt),true,"Road traffic")
	_stepped_now=true;_mark_states=mark_task-mark_states;_mark_task=Time.get_ticks_usec()-mark_task
	if DEBUG:
		_parts[1]=maxi(_parts[1],mark_task-mark_states);_parts[2]=maxi(_parts[2],Time.get_ticks_usec()-mark_task)
	_note_time(began)
	if DEBUG and Time.get_ticks_msec()-_debug_read>2000:
		_debug_read=Time.get_ticks_msec()
		print("TRAFFIC lanes %d cars %d tiles %d asked %d builds %d step %.2f ms main %.3f ms (worst %.3f: upload %.3f states %.3f task %.3f) average %.4f ms over %d frames, %d steps, warmed %s" % [counts[0],counts[1],counts[2],counts[3],_builds.size(),counts[4]*.001,update_usec*.001,_worst_usec*.001,_parts[0]*.001,_parts[1]*.001,_parts[2]*.001,_sum_usec*.001/maxi(1,_frames),_frames,_steps,counts[5]])
		_worst_usec=0;_parts=[0,0,0];_sum_usec=0;_frames=0;_steps=0
	if DEBUG:_steps+=1

## This frame's main-thread time: the last, and (measuring) the worst and the sum since the last debug line.
var _sum_usec:=0
var _frames:=0
var _steps:=0
func _note_time(began: int) -> void:
	update_usec=Time.get_ticks_usec()-began
	if DEBUG or STATS:
		_worst_usec=maxi(_worst_usec,update_usec);_sum_usec+=update_usec;_frames+=1
		# The run's figures leave out the loading (the first fill and the ten seconds after it).
		if _settled_msec==0:
			if not _sim_pending and _shown_clock>0.0:_settled_msec=Time.get_ticks_msec()
		elif Time.get_ticks_msec()-_settled_msec>10000:
			_all_usec+=update_usec;_all_frames+=1
			if STATS:
				_all_samples.append(update_usec)
				if _mark_upload>0:_all_upload_usec+=_mark_upload;_all_uploads+=1;_all_upload_samples.append(_mark_upload)
			if update_usec>_all_worst:_all_worst=update_usec;_all_worst_parts=[_mark_upload,_mark_states,_mark_task]
			if _stepped_now:_all_step_usec+=update_usec;_all_steps+=1
	_stepped_now=false;_mark_upload=0;_mark_states=0;_mark_task=0
## TRAIN_GAME_LIFE_STATS=1: the whole run's average and worst are printed when the traffic closes.
static var STATS:=OS.has_environment("TRAIN_GAME_LIFE_STATS")
var _all_usec:=0
var _all_frames:=0
var _all_worst:=0
var _settled_msec:=0
var _all_step_usec:=0
var _all_steps:=0
var _all_worst_parts:=[0,0,0]
var _all_upload_usec:=0
var _all_uploads:=0
var _all_upload_samples:=PackedInt32Array()
var _all_samples:=PackedInt32Array()   # (TRAIN_GAME_LIFE_STATS only: for the median and the 95th and 99th percentiles)
var _stepped_now:=false
var _mark_upload:=0
var _mark_states:=0
var _mark_task:=0

## The traffic seconds since the picture's step, to the shaders that run everything on by it:
## the vehicles', the lamp cards' when any show, and each figure's that has people in view.
func _run_on(age: float) -> void:
	if age==_age:return
	_age=age
	Reflections.vehicles_age=age
	body_material.set_shader_parameter("run_age",age)
	var base:=near_nodes.size()*2
	if _shown.size()>base+3:
		if _shown[base]>0:glow_material.set_shader_parameter("run_age",age)
		if _shown[base+1]>0:pool_material.set_shader_parameter("run_age",age)
		if _shown[base+3]>0:streak_material.set_shader_parameter("run_age",age)
	for one: Array in _rider_materials:
		if _shown.size()>0 and _shown[one[1]*2]>0:(one[0] as ShaderMaterial).set_shader_parameter("run_age",age)
	for one: Array in _people_materials:
		if _people_shown[one[1]]>0:(one[0] as ShaderMaterial).set_shader_parameter("road_age",age)

## One buffer each for the MultiMeshes; capacities only grow (the sim keeps to them).
## Straight to the renderer, and the shown count only when it changes: about one call a
## MultiMesh a frame.
func _upload() -> void:
	var place:=Vector3(sim.out_origin.x-view.coordinate_origin.x,0,sim.out_origin.y-view.coordinate_origin.z)
	Reflections.vehicles=sim.mirrors;Reflections.vehicles_from=place
	if place!=position:position=place   # (setting it moves every MultiMesh node under this one)
	if _shown.is_empty():
		_order=[]
		for k in near_nodes.size():_order.append(near_nodes[k]);_order.append(far_nodes[k])
		_order.append(glow_node);_order.append(pool_node);_order.append(spray_node);_order.append(streak_node)
		_order.append_array(people_nodes)
		if flag_node!=null:_order.append(flag_node)
		_shown.resize(_order.size());_shown.fill(-1)
	for i in _order.size():
		var data: PackedFloat32Array
		var count: int
		var unchanged:=false   # the very buffer of the step before (road life): nothing to send
		if i<near_nodes.size()*2:
			var slot: Array=sim.buffers[i/2]
			data=slot[(i%2)*2];count=slot[(i%2)*2+1];unchanged=slot.size()>5 and slot[4+i%2]
		elif i==near_nodes.size()*2:data=sim.glow;count=sim.glow_count;unchanged=sim.same[0]
		elif i==near_nodes.size()*2+1:data=sim.pools;count=sim.pool_count;unchanged=sim.same[1]
		elif i==near_nodes.size()*2+2:data=sim.spray;count=sim.spray_count;unchanged=sim.same[2]
		elif i==near_nodes.size()*2+3:data=sim.streaks;count=sim.streak_count;unchanged=sim.same[3]
		elif i<near_nodes.size()*2+4+people_nodes.size():
			var j:=i-near_nodes.size()*2-4
			var slot: Array=sim.people[j/2]
			data=slot[(j%2)*2];count=slot[(j%2)*2+1];unchanged=slot.size()>5 and slot[4+j%2]
			_people_shown[j/2]=int(slot[1])+int(slot[3])
			if count>0:Figures.tick()   # the people's clock where no game keeps it (tools/look.gd)
		else:data=sim.flags;count=sim.flag_count;unchanged=sim.same[4]
		var node: MultiMeshInstance3D=_order[i]
		var j:=i-near_nodes.size()*2-4
		var head: MultiMeshInstance3D=_heads[j] if j>=0 and j<_heads.size() else null
		if count==0:
			if _shown[i]!=0:
				node.visible=false;_shown[i]=0
				if head!=null:head.visible=false
				if i<near_nodes.size()*2 and i%2==0:
					for rider: MultiMeshInstance3D in _riders[i/2]:rider.visible=false
			continue
		if unchanged and _shown[i]==count:continue
		var capacity:=data.size()/Sim.STRIDE
		if node.multimesh.instance_count!=capacity:_shown[i]=-1
		var with: Array=[node] if head==null else [node,head]
		if i<near_nodes.size()*2 and i%2==0:with=with+_riders[i/2]
		for one: MultiMeshInstance3D in with:
			var mm: MultiMesh=one.multimesh
			if mm.instance_count!=capacity:mm.instance_count=capacity
			RenderingServer.multimesh_set_buffer(mm.get_rid(),data)
			if _shown[i]!=count:
				RenderingServer.multimesh_set_visible_instances(mm.get_rid(),count)
				if _shown[i]<=0:one.visible=true
		_shown[i]=count
var _order:=[]
var _shown:=PackedInt32Array()
## The crossings near the camera: their state as the gates have it, and how far down
## their barriers are where they are built.
func _crossing_states(at: Vector2) -> bool:
	var now:=Time.get_ticks_msec()
	if now-_crossing_read<150:return false
	_crossing_read=now
	if at.distance_to(_crossing_focus)>250.0:
		_crossing_focus=at
		_crossings=[]
		for crossing: Dictionary in Lanes.crossings():
			if (crossing.point as Vector2).distance_to(at)<Sim.RADIUS+500.0:_crossings.append(crossing)
	if _crossings.is_empty():return false
	var states:={}
	var built: Dictionary=view.level_crossings
	# Road life: while no crossing is built anywhere (a journey's start, a jump) nobody reads the
	# trains for the gates, and a crossing shut by a train standing on it would be taken for open
	# (its queue never seeded): read them here then, once a second at most, never during a time skip.
	var trains: Array=Gates.last_trains
	var sifted:=false
	# Only while the roads are not filled yet (under the loading screen): it costs a millisecond or two.
	if RoadLife.enabled and not sim.warmed and now-Gates.last_trains_msec>1000 and not _skipping():trains=Gates.trains_of(world)
	for crossing: Dictionary in _crossings:
		# A built crossing's own state and barriers (its refresh, every sixth frame); one not
		# built yet from the trains that refresh last read. The trains are never read here.
		var entry=built.get(crossing.id)
		if entry!=null and entry.has("state"):states[crossing.id]=[int(entry.state),float(entry.get("down",0.0))]
		else:
			# (Only the trains within reach of these crossings are asked: a day has a hundred running.)
			if not sifted:
				sifted=true
				trains=trains.filter(func(t):return (t.head as Vector2).distance_squared_to(at)<4000.0*4000.0)
			states[crossing.id]=[Gates.crossing_state(crossing.point,crossing.track,trains),-1.0]
	var changed:=states!=_sent_states
	_sent_states=states
	sim.set_crossings(states)
	return changed

## A time skip's worker is stepping the railway (game/time_skip.gd): the trains are not read.
func _skipping() -> bool:
	var game:=get_tree().current_scene
	if game==null or not ("time_skip" in game):return false
	var skip=game.get("time_skip")
	return skip!=null and skip.running()

## A vehicle between a crossing's barriers holds them up until it is off the tracks.
func _hold_barriers() -> void:
	if sim.occupied.is_empty():return
	var until: float=world.time+1.0
	var built: Dictionary=view.level_crossings
	for id in sim.occupied:
		var entry=built.get(id)
		if entry!=null:entry.held_until=until

const OwnThread := preload("res://game/own_thread.gd") # long jobs, not in the shared pool
## Starts building the tiles the sim asked for (two at a time), and frees finished builders.
func _build_wanted() -> void:
	for key: Vector2i in _builds.keys():
		var task: Array=_builds[key]
		if OwnThread.is_task_completed(task[0]):
			OwnThread.wait_for_task_completion(task[0])
			_free_slots.append(task[1]);_builds.erase(key)
			# Behind the build's own result: an empty tile, should the build have failed.
			sim.deliver(key,{})
	for key: Vector2i in sim.wanted:
		if _builds.has(key):continue
		if _free_slots.is_empty():
			sim.asked.erase(key)   # asked again next step
			continue
		var slot: int=_free_slots.pop_back()
		_builds[key]=[OwnThread.add_task(_build.bind(key,slot),false,"Road traffic lanes"),slot]
	sim.wanted=[]

func _build(key: Vector2i,slot: int) -> void:
	if closing:
		sim.deliver(key,{});return
	if _geos[slot]==null:_geos[slot]=view._worker_data()
	sim.deliver(key,Lanes.build(_geos[slot],key))

## Lanes still being built round the camera, or the roads not filled yet (tools wait for it).
## The sim's own lists are read only on the main thread while no step runs (`_note_pending`):
## the step task replaces `sim.lanes` (thread audit, 10 December 2026).
func pending() -> bool:
	if closing or AMOUNT.get(level,1.0)<=0.0:return false
	return not _builds.is_empty() or _sim_pending
var _sim_pending:=false
func _note_pending() -> void:
	_sim_pending=not sim.asked.is_empty() or (not sim.warmed and not sim.lanes.is_empty())

func _shutdown() -> void:
	closing=true
	if STATS and _all_frames>0:
		var plain:=_all_frames-_all_steps
		_all_samples.sort()
		var n:=_all_samples.size()
		_all_upload_samples.sort()
		if _all_uploads>0:print("ROADLIFE STATS %d uploads: %.4f ms each on average, median %.4f ms" % [_all_uploads,_all_upload_usec*.001/_all_uploads,_all_upload_samples[_all_uploads/2]*.001])
		if n>0:print("ROADLIFE STATS frames' median %.4f ms, 95th percentile %.4f ms, 99th %.4f ms (a busy PC stretches the average and the worst: the clock runs while the thread waits its turn)" % [_all_samples[n/2]*.001,_all_samples[int(n*.95)]*.001,_all_samples[int(n*.99)]*.001])
		print("ROADLIFE STATS main thread %.4f ms a frame on average, worst %.3f ms (upload %.3f, states %.3f, task %.3f), over %d frames (road life %s); %d frames started a step: %.4f ms each on average, the other %d: %.4f ms" % [_all_usec*.001/_all_frames,_all_worst*.001,_all_worst_parts[0]*.001,_all_worst_parts[1]*.001,_all_worst_parts[2]*.001,_all_frames,"on" if RoadLife.enabled else "off",_all_steps,_all_step_usec*.001/maxi(1,_all_steps),plain,(_all_usec-_all_step_usec)*.001/maxi(1,plain)])
	if _step>=0:WorkerThreadPool.wait_for_task_completion(_step);_step=-1
	for key in _builds:OwnThread.wait_for_task_completion(_builds[key][0])
	_builds.clear()
	sim.dispose()
