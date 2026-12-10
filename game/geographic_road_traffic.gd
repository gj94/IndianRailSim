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
const Lanes := preload("res://game/road_traffic_lanes.gd")
const Vehicles := preload("res://game/road_vehicles.gd")
const Gates := preload("res://game/level_crossing_view.gd")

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
	sim=Sim.new()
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
		near_nodes.append(_multimesh("Traffic_"+kind,meshes.near,body_material,true))
		far_nodes.append(_multimesh("TrafficFar_"+kind,meshes.far,body_material,false))
	glow_node=_multimesh("TrafficGlow",_flare_mesh(),glow_material,false)
	pool_node=_multimesh("TrafficHeadlightPools",_pool_mesh(),pool_material,false)
	streak_material=ShaderMaterial.new();streak_material.shader=glow_material.shader;streak_material.set_shader_parameter("streak",true)
	streak_node=_multimesh("TrafficWetStreaks",_flare_mesh(),streak_material,false)
	var spray_material:=ShaderMaterial.new();spray_material.shader=load("res://game/shaders/road_vehicle_spray.gdshader")
	spray_node=_multimesh("TrafficSpray",_flare_mesh(),spray_material,false)
	v.root.add_child(self)
	tree_exiting.connect(_shutdown)

func _multimesh(label: String,mesh: Mesh,material: Material,shadows: bool) -> MultiMeshInstance3D:
	var mm:=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.use_custom_data=true
	mm.mesh=mesh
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

## A card on the road ahead of a vehicle's nose: 3.2 m wide, from 0.5 to 13 m ahead
## (UV.y 1 at the vehicle, 0 far ahead).
static func _pool_mesh() -> Mesh:
	var v:=PackedVector3Array([Vector3(-1.6,0,-.5),Vector3(1.6,0,-.5),Vector3(1.6,0,-13.0),Vector3(-1.6,0,-13.0)])
	var uv:=PackedVector2Array([Vector2(0,1),Vector2(1,1),Vector2(1,0),Vector2(0,0)])
	var arrays:=[];arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=v;arrays[Mesh.ARRAY_TEX_UV]=uv
	arrays[Mesh.ARRAY_NORMAL]=PackedVector3Array([Vector3.UP,Vector3.UP,Vector3.UP,Vector3.UP])
	arrays[Mesh.ARRAY_INDEX]=PackedInt32Array([0,2,1,0,3,2])
	var mesh:=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return mesh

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
	if _step>=0:
		# The step started last frame is still running: keep last frame's picture.
		if not WorkerThreadPool.is_task_completed(_step):
			update_usec=Time.get_ticks_usec()-began
			return
		WorkerThreadPool.wait_for_task_completion(_step);_step=-1
		# Measuring: the renderer first runs what other threads queued for it (on the main
		# thread when rendering is not on its own thread); that is not this upload's cost.
		if DEBUG and RenderingServer.is_on_render_thread():
			var flush:=Time.get_ticks_usec()
			RenderingServer.multimesh_get_instance_count(near_nodes[0].multimesh.get_rid())
			began+=Time.get_ticks_usec()-flush
		var mark:=Time.get_ticks_usec()
		_upload()
		if DEBUG:_parts[0]=maxi(_parts[0],Time.get_ticks_usec()-mark)
		_build_wanted()
		_hold_barriers()
		_note_pending()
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
	var now: float=world.time
	var dt:=0.0
	if _last_time>=0.0:
		dt=now-_last_time
		# The clock jumped (a saved game, a later time): start the roads afresh.
		if dt<0.0 or dt>20.0:sim.clear_cars();dt=0.0
	_last_time=now
	dt=minf(dt,MAX_STEP)
	if _last_camera.x!=INF and at.distance_to(_last_camera)>400.0:sim.clear_cars()
	_last_camera=at
	sim.hour=fmod(world.clock_seconds()/3600.0,24.0)
	sim.amount=amount
	if Time.get_ticks_msec()-_night_read>1000:
		_night_read=Time.get_ticks_msec()
		var night: float=Gates._night(world)
		# Headlights on in heavy rain by day too (drivers in Kerala do), softer than at night.
		var g: Color=preload("res://game/weather_ground.gd").here
		night=maxf(night,.45*smoothstep(.45,.8,g.a))
		sim.night=night
		if night!=_lamps or Time.get_ticks_msec()-_wet_read>4000:
			_lamps=night;_wet_read=Time.get_ticks_msec()
			for material: ShaderMaterial in [body_material,glow_material,pool_material,streak_material]:material.set_shader_parameter("night",night)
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
	if dt<=0.0 and not changed and sim.warmed and _builds.is_empty() and sim.asked.is_empty() and amount==_stepped_amount and at.distance_squared_to(_stepped_at)<.0004:
		update_usec=Time.get_ticks_usec()-began
		if DEBUG:_worst_usec=maxi(_worst_usec,update_usec)
		return
	_stepped_at=at;_stepped_amount=amount
	_note_pending()
	# What the debug line prints, read before the step owns the sim (it replaces its lists).
	var counts:=[sim.lanes.size(),sim.cars.size(),sim.tiles.size(),sim.asked.size(),sim.step_usec,sim.warmed] if DEBUG else []
	var mark_task:=Time.get_ticks_usec()
	_step=WorkerThreadPool.add_task(sim.step.bind(dt),true,"Road traffic")
	if DEBUG:
		_parts[1]=maxi(_parts[1],mark_task-mark_states);_parts[2]=maxi(_parts[2],Time.get_ticks_usec()-mark_task)
	update_usec=Time.get_ticks_usec()-began
	if DEBUG:
		_worst_usec=maxi(_worst_usec,update_usec)
		if Time.get_ticks_msec()-_debug_read>2000:
			_debug_read=Time.get_ticks_msec()
			print("TRAFFIC lanes %d cars %d tiles %d asked %d builds %d step %.2f ms main %.3f ms (worst %.3f: upload %.3f states %.3f task %.3f) warmed %s" % [counts[0],counts[1],counts[2],counts[3],_builds.size(),counts[4]*.001,update_usec*.001,_worst_usec*.001,_parts[0]*.001,_parts[1]*.001,_parts[2]*.001,counts[5]])
			_worst_usec=0;_parts=[0,0,0]

## One buffer each for the MultiMeshes; capacities only grow (the sim keeps to them).
## Straight to the renderer, and the shown count only when it changes: about one call a
## MultiMesh a frame.
func _upload() -> void:
	position=Vector3(sim.out_origin.x-view.coordinate_origin.x,0,sim.out_origin.y-view.coordinate_origin.z)
	if _shown.is_empty():
		_order=[]
		for k in near_nodes.size():_order.append(near_nodes[k]);_order.append(far_nodes[k])
		_order.append(glow_node);_order.append(pool_node);_order.append(spray_node);_order.append(streak_node)
		_shown.resize(_order.size());_shown.fill(-1)
	for i in _order.size():
		var data: PackedFloat32Array
		var count: int
		if i<near_nodes.size()*2:
			var slot: Array=sim.buffers[i/2]
			data=slot[(i%2)*2];count=slot[(i%2)*2+1]
		elif i==near_nodes.size()*2:data=sim.glow;count=sim.glow_count
		elif i==near_nodes.size()*2+1:data=sim.pools;count=sim.pool_count
		elif i==near_nodes.size()*2+2:data=sim.spray;count=sim.spray_count
		else:data=sim.streaks;count=sim.streak_count
		var node: MultiMeshInstance3D=_order[i]
		if count==0:
			if _shown[i]!=0:node.visible=false;_shown[i]=0
			continue
		var mm: MultiMesh=node.multimesh
		var capacity:=data.size()/Sim.STRIDE
		if mm.instance_count!=capacity:mm.instance_count=capacity;_shown[i]=-1
		RenderingServer.multimesh_set_buffer(mm.get_rid(),data)
		if _shown[i]!=count:
			RenderingServer.multimesh_set_visible_instances(mm.get_rid(),count)
			if _shown[i]<=0:node.visible=true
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
	for crossing: Dictionary in _crossings:
		# A built crossing's own state and barriers (its refresh, every sixth frame); one not
		# built yet from the trains that refresh last read. The trains are never read here.
		var entry=built.get(crossing.id)
		if entry!=null and entry.has("state"):states[crossing.id]=[int(entry.state),float(entry.get("down",0.0))]
		else:states[crossing.id]=[Gates.crossing_state(crossing.point,crossing.track,Gates.last_trains),-1.0]
	var changed:=states!=_sent_states
	_sent_states=states
	sim.set_crossings(states)
	return changed

## A vehicle between a crossing's barriers holds them up until it is off the tracks.
func _hold_barriers() -> void:
	if sim.occupied.is_empty():return
	var until: float=world.time+1.0
	var built: Dictionary=view.level_crossings
	for id in sim.occupied:
		var entry=built.get(id)
		if entry!=null:entry.held_until=until

## Starts building the tiles the sim asked for (two at a time), and frees finished builders.
func _build_wanted() -> void:
	for key: Vector2i in _builds.keys():
		var task: Array=_builds[key]
		if WorkerThreadPool.is_task_completed(task[0]):
			WorkerThreadPool.wait_for_task_completion(task[0])
			_free_slots.append(task[1]);_builds.erase(key)
			# Behind the build's own result: an empty tile, should the build have failed.
			sim.deliver(key,{})
	for key: Vector2i in sim.wanted:
		if _builds.has(key):continue
		if _free_slots.is_empty():
			sim.asked.erase(key)   # asked again next step
			continue
		var slot: int=_free_slots.pop_back()
		_builds[key]=[WorkerThreadPool.add_task(_build.bind(key,slot),false,"Road traffic lanes"),slot]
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
	if _step>=0:WorkerThreadPool.wait_for_task_completion(_step);_step=-1
	for key in _builds:WorkerThreadPool.wait_for_task_completion(_builds[key][0])
	_builds.clear()
	sim.dispose()
