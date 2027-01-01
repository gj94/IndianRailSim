extends "res://game/world_view.gd"
## Bounded streamed presentation of a full-scale geographic simulation.
const StartupTrace := preload("res://game/startup_trace.gd")
const LoadLog := preload("res://game/journey_load_log.gd")
const StartScreen := preload("res://game/start_screen.gd") # a frame of the loading screen from inside the set-up (docs/first-start.md)
const GeoData := preload("res://game/geographic_data.gd")
const SceneryChunk := preload("res://game/geographic_scenery_chunk.gd")
const RailwayChunk := preload("res://game/geographic_railway_chunk.gd")
const TrackChunk := preload("res://game/geographic_track_chunk.gd")
const LocalGraph := preload("res://game/local_track_graph.gd")
const Library := preload("res://game/scenery_library.gd")
const JointLayout := preload("res://game/rail_joint_layout.gd")
const StreamWorker := preload("res://game/stream_worker.gd")
const FirstAlone := preload("res://game/first_alone.gd")
const AuthoredStation := preload("res://game/authored_station.gd")
var performance := {}
var _asset_worker
var _prepared_stations := {}
var _activating := {}
var hang_watch # main.gd sets it: stall breadcrumbs for streaming stages
var _warm := {} # Hidden scene trees retain uploaded buffers for nearby revisits.
var residential_lights
var cache_hits := 0
var completed_jobs := 0
var last_stream_ms := 0.0
## The sections of the last update(), in milliseconds, for the frame tracer
## (game/frame_trace.gd sets collect_parts): which part of a long update it was.
var collect_parts := false
var last_parts := {}
func _part(name: String,since: int) -> int:
	var now:=Time.get_ticks_usec()
	if collect_parts:last_parts[name]=float(last_parts.get(name,0.0))+(now-since)*.001
	return now
var collect_timing := false
var job_trace := []
var geo
var ohe_layout
var speed_boards
var lineside
## Loaded level crossings: id -> {pivots, point, track} (game/level_crossing_view.gd).
var level_crossings := {}
var work_sites # game/work_sites.gd: gangs at the temporary speed restrictions
var chaos_view # game/chaos_view.gd: what is seen of chaos mode, asleep without it (docs/chaos-view.md)
var yards # game/yard_scenery.gd: stabled rakes, the pit-line shed, masts
var road_traffic # game/geographic_road_traffic.gd (not headless)
var materials := {}
var assets
var track_template
var loaded := {}
var wanted := {}
var queue: Array = []
var workers: Array = []
var track_index := {}
var track_jobs: Array = []
var _static_jobs := {}
var _static_indexed := false
var _last_cell := Vector2i(999999,999999)
var _last_focus := Vector3(INF,0,INF)
var loading := true
## While the loading screen is up nobody needs smooth frames: assemble for most
## of each frame, let finished pieces queue, and draw the hidden view small.
## Per pass of the loader; a loading frame runs many passes (LOADING_FRAME_USEC).
const LOADING_ACTIVATION_USEC:=2000
const LOADING_ACTIVATION_CHILDREN:=96
const LOADING_FRAME_USEC:=14000
const LOADING_BACKLOG:=64
const LOADING_SCAN:=400
const LOADING_RENDER_SCALE:=.25
var _render_saved:={}
## Without a display (tests, tools) nothing paces the loop, and holding each
## update for LOADING_FRAME_USEC would only slow them.
var _paced_by_frames:=DisplayServer.get_name()!="headless"
var _lane_clearance_result
var _lane_route_ms:=[0,0,0]
var _lane_clearance_ms:=[0,0]
var _lane_wires_ms:=0
var _lane_ms: Dictionary:
	get:return {"railway into route data":_lane_route_ms[0],"station sites":_lane_route_ms[1],"road reservations":_lane_route_ms[2],
		"vegetation clearance":_lane_clearance_ms[0],"speed boards":_lane_clearance_ms[1],"wire layout":_lane_wires_ms}
var closing := false
var _loading_label: Label
var _loading_layer: CanvasLayer
var _loading_panel: Control
var _loading_screen
## Draws nothing of the world while the screen covers it, and keeps the screen up until the
## renderer has its pipelines (game/loading_curtain.gd).
var _curtain:=preload("res://game/loading_curtain.gd").new()
var _curtain_open:=false
var _scenery_in:=false
## Trains near enough to be drawn whose carriages are still being put together
## (game/traffic_presentation.gd): the screen waits for them too. A train that came in just
## after it lifted stopped the picture for one to two seconds on a first start.
var trains_ahead:=0
## The scenery is in and only trains are waited for: no longer than this. One that never gets
## finished would otherwise keep the screen up for good.
const TRAINS_WAIT_MSEC:=60000
var _trains_since:=-1
func may_attach() -> bool:return not loading or (_curtain.may_attach() and not _curtain.revealing)
func attached(count: int) -> void:
	if loading:_curtain.attached(count)
var _labels_on := false
var _joints_on := false
var _joint_focus := Vector3(INF,0,INF)
var selected_train := ""
var initial_station := ""
var _with_points:=[]
var _view_tick := 0
var camera_absolute := Vector3.ZERO
var prefetch_enabled := true
var _travel_train: Train
var _travel_scale := 1
var _travel_key := ""
var _travel_dirty := false
var _collecting_prefetch := false
var _prefetch_priority := 0.0
var prefetch_count := 0
var prefetch_completed := 0
var prefetch_hits := 0
const Budget := preload("res://game/railway_render_budget.gd")
const Prepared := preload("res://game/prepared_scenery.gd")
const Lookahead := preload("res://game/stream_lookahead.gd")
var corridor_tiles: Dictionary={}
var horizon # distant hills (game/geographic_horizon.gd), null without data
var tunnels: Array = [] # [{node, origin}] from game/geographic_tunnels.gd

func build(w: RailWorld,parent: Node3D) -> void:
	collect_timing=parent.get_tree().get_meta("benchmark",false)
	world=w
	preload("res://game/station_calls.gd").know(w) # before any builder: which stations have no trains today
	# What the build worked out for this railway (game/prepared_scenery.gd); {}: the lanes below do it.
	while StartScreen.up() and Prepared.reading():StartScreen.beat();OS.delay_msec(2)
	var prepared:=Prepared.take(w)
	if not prepared.is_empty():_signal_places=prepared.places.signals
	elif DisplayServer.get_name()!="headless" or OS.has_environment("TRAIN_GAME_SIGNAL_SIDES"):
		# A copy of where each signal stands: the railway steps while the pool thread reads.
		var standing:={}
		for sid: String in w.signals:standing[sid]={edge=w.signals[sid].edge,s=w.signals[sid].s,dir=w.signals[sid].dir}
		_signal_sides_task=preload("res://game/pool_job.gd").add_task(_place_signals.bind(w.graph,standing),false,"Signal sides")
	root=Node3D.new(); root.name="KeralaCoast"
	parent.add_child(root)
	root.tree_exiting.connect(_shutdown)
	var t: Train=world.trains.get(selected_train,world.trains.values()[0])
	var position:=world.graph.position(t.path[0].edge,t.head_s)
	coordinate_origin=Vector3(floorf(position.x/1024)*1024,0,floorf(position.z/1024)*1024)
	geo=GeoData.new(world.scenery.route) if prepared.is_empty() else Prepared.geo_of(w,prepared)
	StartupTrace.mark("scenery: route data")
	# Three lanes of pure calculation run on threads while the main thread loads
	# the model library and materials (which need the renderer). Each lane reads
	# the railway and writes only its own results; they were a single queue of
	# about 14 s on the main thread.
	var lanes:=[]
	for lane: Callable in ([_lane_route,_lane_clearance,_lane_wires] if prepared.is_empty() else [_lane_prepared.bind(prepared)]):
		var thread:=Thread.new();thread.start(lane);lanes.append(thread)
	assets=Library.new(self)
	assets.catalog=JSON.parse_string(FileAccess.get_file_as_string("res://assets/models/scenery/manifest.json"))
	# Model files are read by background threads from now; asset() below collects them.
	var kinds: Array=[]
	kinds.append_array(preload("res://game/geographic_building_layout.gd").KINDS+preload("res://game/kerala_scenery.gd").ASSETS+["young_palm","tree_small_02","shrub","reeds"])
	kinds.append_array(preload("res://game/geographic_life.gd").KINDS+preload("res://game/geographic_landmarks.gd").KINDS)
	kinds.append_array(["coconut_palm","mango_tree","rain_tree","verge_patch","kerala_tvc_heritage","kerala_ers_entry","kerala_ncj_entry","kerala_coastal_station","passenger_man","passenger_sari","passenger_phone","passenger_sari_blue","tea_kiosk","hatchback","auto_rickshaw","motorcycle","utility_pole","passenger_seated","passenger_seated_sari","passenger_seated_blue","passenger_seated_man","passenger_seated_phone","villager_mundu","villager_checked","villager_umbrella"])
	kinds=kinds.filter(func(kind):return not Library.Trees.replaces(kind)) # the older trees nothing is planted of any more
	assets.request(kinds)
	_noise_tex=NoiseTexture2D.new()
	_noise_tex.width=256; _noise_tex.height=256; _noise_tex.seamless=true
	var noise:=FastNoiseLite.new(); noise.frequency=.012
	_noise_tex.noise=noise
	_build_environment()
	if graphics_options!=null and StartScreen.up():
		graphics_options.apply_early(root.get_viewport(),root)
		_curtain.raise(root.get_viewport())
		StartScreen.breather=_curtain.breathe
	StartupTrace.mark("scenery: sky and lights")
	StartScreen.beat("Loading trees, houses and people",.20)
	for kind: String in kinds:assets.asset(kind);StartScreen.beat()
	assets.meshes["coastal_grass"]=[{mesh=preload("res://game/coastal_groundcover.gd").mesh(assets.material("grass")),transform=Transform3D.IDENTITY}]
	assets.meshes["coastal_grass_medium"]=[{mesh=preload("res://game/coastal_groundcover.gd").mesh(assets.material("grass"),96,2.0),transform=Transform3D.IDENTITY}]
	assets.meshes["coastal_grass_far"]=[{mesh=preload("res://game/coastal_groundcover.gd").mesh(assets.material("grass"),24,4.0),transform=Transform3D.IDENTITY}]
	assets.prepare_impostors()
	preload("res://game/trackside_assets.gd").prepare(assets)
	preload("res://game/open_trackside.gd").prepare() # real houses and trees where open data has them (docs/open-trackside-data.md)
	preload("res://game/verge_growth.gd").prepare() # agent verge: clump mesh + material before the builders (docs/verge-scenery.md)
	preload("res://game/platform_luggage.gd").prepare() # agent bags: luggage models + material before the station builders (docs/people.md)
	preload("res://game/platform_settled.gd").prepare() # those who sit on the floor
	preload("res://game/station_life_kit.gd").prepare() # what stands on the platforms: models + materials before the station builders (docs/station-life.md)
	preload("res://game/line_life.gd").prepare(root,w) # agent linelife: figures, props and the one manager node before the builders (docs/line-life.md)
	preload("res://game/sky_water_life.gd").prepare() # agent skywater: bird meshes + materials before the builders (docs/sky-water-life.md)
	Library.tune_foliage(assets.impostors) # on the main thread, before night windows bind the same materials (thread audit, 10 Dec 2026)
	StartupTrace.mark("scenery: model library")
	StartScreen.beat("Mixing paint, ballast and earth",.38)
	_make_materials()
	day_night.bind_scenery(assets,[materials.architecture])
	StartupTrace.mark("scenery: materials")
	StartScreen.beat("Raising the hills",.42)
	var Horizon:=preload("res://game/geographic_horizon.gd")
	if Horizon.available():
		horizon=Horizon.new()
		horizon.setup(_noise_tex,coordinate_origin)
		root.add_child(horizon)
		horizon.update(position,400) # the first view is complete before play
	residential_lights=preload("res://game/residential_lighting.gd").new(root)
	preload("res://game/weather_wet.gd").attach(self,root) # wet surfaces, puddles and drips (docs/wet-weather.md)
	preload("res://game/crown_water.gd").attach(self,root) # how wet and how clouded over the crowns are (docs/trees.md)
	preload("res://game/crown_drips.gd").attach(self,root) # drops out of the crowns after rain (docs/trees.md)
	preload("res://game/weather_water.gd").attach(self,root) # rivers, backwaters, roads in the weather (docs/wet-weather.md)
	preload("res://game/sky_water_life.gd").attach(self,root) # agent skywater: the birds' clock and the egrets put up by the train (docs/sky-water-life.md)
	preload("res://game/water_drift.gd").attach(root,self) # water hyacinth adrift: its clock (docs/track-edges.md)
	preload("res://game/ground_mist.gd").attach(root,self) # mist over paddy and water on calm mornings (docs/ground-mist.md)
	preload("res://game/world_motion.gd").attach(root,self) # agent motion: the train's slipstream in the growth (docs/world-motion.md)
	StartupTrace.mark("scenery: horizon")
	StartScreen.beat("Laying the track",.52)
	track_template=TrackView.new()
	track_template.wv=self
	track_template._materials()
	track_template.sleeper=track_template._sleeper_mesh()
	track_template.bearer=track_template._sleeper_mesh(true)
	track_template.fastening=track_template._fastening_mesh()
	track_template.stone=track_template._stone_mesh()
	track_template.fishplate=track_template._fishplate_mesh()
	track_template.single_fishplate=track_template._fishplate_mesh(true)
	track_template.wv=null
	var sections: Dictionary=Prepared.track_sections(w) if prepared.is_empty() else prepared.track
	track_jobs=sections.jobs;track_index=sections.index
	StartupTrace.mark("scenery: track template and index")
	StartScreen.beat("Clearing the line and stringing the wires",.56)
	for lane: Thread in lanes:
		while StartScreen.up() and lane.is_alive():StartScreen.beat();OS.delay_msec(2)
		lane.wait_to_finish()
	StartupTrace.mark("scenery: waiting for the lanes")
	StartScreen.beat("Boring tunnels, setting posts and boards",.74)
	if not prepared.is_empty():speed_boards=preload("res://game/track_speed_board_view.gd").new(w,null,prepared.places.boards)
	else:for lane: String in _lane_ms:StartupTrace.note("scenery lane: "+lane,_lane_ms[lane])
	geo.vegetation_clearance=_lane_clearance_result
	night_lights.add_forecourts(world,geo.station_sites)
	corridor_tiles=Budget.corridor_tiles(geo.segments) if prepared.is_empty() else prepared.places.corridor
	tunnels=preload("res://game/geographic_tunnels.gd").build(world,root,coordinate_origin,geo)
	geo.tunnels_changed();geo._native_ground() # (their bores are measured now; made here, before the builders share it)
	StartupTrace.mark("scenery: tunnels")
	lineside=preload("res://game/lineside_furniture_view.gd").new(world,geo,geo.vegetation_clearance,{} if prepared.is_empty() else prepared.places.lineside)
	if prepared.is_empty():
		Prepared.add_lineside(geo.vegetation_clearance,lineside)
		preload("res://game/vegetation_clearance.gd").add_backs(geo.vegetation_clearance,world)
	StartupTrace.mark("scenery: lineside furniture")
	StartScreen.beat("Setting the gangs to work",.80)
	work_sites=preload("res://game/work_sites.gd").new()
	root.add_child(work_sites)
	work_sites.setup(world,coordinate_origin,geo)
	chaos_view=preload("res://game/chaos_view.gd").new();root.add_child(chaos_view);chaos_view.setup(world,coordinate_origin,geo,self) # asleep until its prepare() (docs/chaos-view.md)
	StartupTrace.mark("scenery: work sites")
	StartScreen.beat("Filling the yards",.84)
	yards=preload("res://game/yard_scenery.gd").new()
	root.add_child(yards)
	yards.setup(world,self)
	StartupTrace.mark("scenery: yards")
	preload("res://game/water_mat.gd").prepare(_noise_tex)
	preload("res://game/sight_lines.gd").prepare(world,_signal_places,speed_boards.jobs,lineside.jobs) # what nothing planted may hide (docs/track-edges.md)
	preload("res://game/signal_asset.gd").prepare();FeatherView.warm() # read back from the renderer: not in play
	if DisplayServer.get_name()!="headless":road_traffic=preload("res://game/geographic_road_traffic.gd").new();road_traffic.setup(self)
	performance=preload("res://game/performance_profile.gd").settings()
	# The builders read these tables with no lock: from here on nothing may add to them
	# (a kind left out of the preload fails loudly instead of racing; docs/thread-audit.md).
	Library.build_primitives(assets.impostors.values());Library.build_primitives(assets.meshes.values())
	Library.build_primitives(preload("res://game/building_impostors.gd").hulls.values())
	assets.prepare_far()
	assets.meshes.make_read_only();assets.finishes.make_read_only()
	for i in performance.workers:
		# Each builder makes its own copy of the route data on its first job
		# (_worker): eight copies took most of a second here.
		var runner:=StreamWorker.new()
		workers.append({runner=runner,geo=null})
		runner.start(_worker.bind(i))
	_asset_worker=StreamWorker.new()
	_asset_worker.start(_prepare_station)
	StartupTrace.mark("scenery: worker threads")
	# The screen that came up before the set-up (game/start_screen.gd) goes on as this one's;
	# it stays under the window until the set-up is over, so that no beat finds it half moved.
	_loading_layer=StartScreen.lend()
	if _loading_layer!=null:
		_loading_screen=_loading_layer.get_child(0)
	else:
		_loading_layer=CanvasLayer.new(); _loading_layer.layer=8
		parent.add_child(_loading_layer)
		_loading_screen=preload("res://game/loading_screen.gd").new()
		_loading_layer.add_child(_loading_screen)
	_loading_panel=_loading_screen
	_loading_label=_loading_screen.detail
	_request(position)
	StartupTrace.mark("scenery: first request")

## A builder thread's own view of the route data: the elevation cache is per copy.
## Roads that pass under railway bridges, worked out ahead of the camera on a
## worker thread and handed to the main thread's terrain data. A height asked for
## near a bridge needs them (geographic_earthworks.gd underpass), and the terrain
## data reads them the first time from the map tiles around the point: up to four
## tiles of JSON and a walk along every road, about 200 ms. Signals, speed boards
## and lineside furniture are built on the main thread and ask for such heights, as
## far ahead as scenery is prefetched: a board beside a bridge was a 200 ms hitch
## (5 Dec 2026, V011 south of Kuzhithurai, the same frame in every run).
const OwnThread := preload("res://game/own_thread.gd") # long jobs, not in the shared pool
var _underpass_task := -1
var _underpass_done := 0 # when it was seen done, ms
var _underpass_found := {}
var _underpass_geo
var _underpass_asked := {}
var _underpass_cell := Vector2i(1<<30,0)
func _warm_underpasses(focus: Vector3) -> void:
	if _underpass_task>=0:
		if not OwnThread.is_task_completed(_underpass_task):return
		# What it found is used at once; its thread, of low priority, is given a second to leave
		# before it is joined (R137's trial package stood 26 ms here in two drives of six).
		if _underpass_done==0:
			_underpass_done=Time.get_ticks_msec()
			preload("res://game/geographic_earthworks.gd").adopt(geo,_underpass_found)
			_underpass_found={}
		if Time.get_ticks_msec()-_underpass_done<1000:return
		OwnThread.wait_for_task_completion(_underpass_task);_underpass_task=-1;_underpass_done=0
	var cell:=Vector2i(floori(focus.x/512),floori(focus.z/512))
	if cell==_underpass_cell:return
	_underpass_cell=cell
	var reach:=ceili((float(performance.get("prefetch_metres",3000.0))+600.0)/512.0)
	var keys:=[]
	for x in range(cell.x-reach,cell.x+reach+1):
		for z in range(cell.y-reach,cell.y+reach+1):
			var key:=Vector2i(x,z)
			if _underpass_asked.has(key) or not geo.tile_keys.has(key):continue
			_underpass_asked[key]=true;keys.append(key)
	if keys.is_empty():return
	# Nearest first: what is built soonest is ready soonest.
	keys.sort_custom(func(a,b):return (a-cell).length_squared()<(b-cell).length_squared())
	_underpass_task=OwnThread.add_task(_underpass_work.bind(keys),false,"Underpass roads ahead")

func _underpass_work(keys: Array) -> void:
	var Earthworks:=preload("res://game/geographic_earthworks.gd")
	if _underpass_geo==null:_underpass_geo=_worker_data()
	var found:={}
	for key: Vector2i in keys:
		if closing:break
		if Earthworks.tile_near_bridge(_underpass_geo,key):found[key]=Earthworks.underpass_roads(_underpass_geo,key)
	_underpass_found=found

func _worker_data():
	var data:=GeoData.new(world.scenery.route,geo)
	data.share_railway(geo)
	data.station_sites=geo.station_sites
	data.vegetation_clearance=geo.vegetation_clearance
	data.road_profiles=geo.road_profiles
	data.road_reservations=geo.road_reservations
	return data

## Start-up lane: the railway into the route data, then what is derived from it.
func _lane_route() -> void:
	var began:=Time.get_ticks_msec()
	geo.install_railway(world)
	var installed:=Time.get_ticks_msec()
	geo.station_sites=preload("res://game/coastal_station_sites.gd").build(world,geo)
	var sited:=Time.get_ticks_msec()
	geo.road_reservations=preload("res://game/geographic_road_reservations.gd").new(world,geo.station_sites)
	_lane_route_ms=[installed-began,sited-installed,Time.get_ticks_msec()-sited]

## Start-up lane: where vegetation must keep clear, then the speed boards that
## are placed against it.
func _lane_clearance() -> void:
	var began:=Time.get_ticks_msec()
	var clearance=preload("res://game/vegetation_clearance.gd").build(world)
	var cleared:=Time.get_ticks_msec()
	speed_boards=preload("res://game/track_speed_board_view.gd").new(world,clearance)
	Prepared.add_boards(clearance,speed_boards)
	_lane_clearance_result=clearance
	_lane_clearance_ms=[cleared-began,Time.get_ticks_msec()-cleared]

## The one lane of a prepared start: what is quicker made again than stored.
func _lane_prepared(parts: Dictionary) -> void:
	_lane_clearance_result=Prepared.clearance_of(parts)
	ohe_layout=preload("res://game/geographic_ohe_layout.gd").new(world,true,parts.places.wires)

## Start-up lane: the overhead wire layout.
func _lane_wires() -> void:
	var began:=Time.get_ticks_msec()
	ohe_layout=preload("res://game/geographic_ohe_layout.gd").new(world)
	_lane_wires_ms=Time.get_ticks_msec()-began

func _make_materials() -> void:
	var ground:=ShaderMaterial.new()
	ground.shader=load("res://game/shaders/geographic_ground.gdshader")
	ground.set_shader_parameter("soil_albedo",ph_tex("red_laterite_soil_stones","diff"))
	ground.set_shader_parameter("soil_normal",ph_tex("red_laterite_soil_stones","nor_gl"))
	ground.set_shader_parameter("macro_noise",_noise_tex)
	preload("res://game/verge_growth.gd").dress(ground,_noise_tex) # creepers, grass, fallen leaves (docs/ground-as-it-is.md)
	materials.ground=ground
	# The ground beside the five new lines (game/regional_flora.gd): the same finish
	# with the region per vertex (dry grass, red and black soil, forest floor).
	var regional: ShaderMaterial=ground.duplicate()
	regional.shader=load("res://game/shaders/geographic_ground_regional.gdshader")
	materials.ground_dry=regional
	var paddy:=ShaderMaterial.new()
	paddy.shader=load("res://game/shaders/kerala_paddy.gdshader")
	paddy.set_shader_parameter("grass_albedo",ph_tex("leafy_grass","diff"))
	paddy.set_shader_parameter("soil_albedo",ph_tex("red_laterite_soil_stones","diff"))
	paddy.set_shader_parameter("macro_noise",_noise_tex)
	preload("res://game/verge_growth.gd").dress(paddy) # its bunds and margins
	materials.paddy=paddy
	materials.architecture=assets.material("architecture").duplicate()
	materials.architecture.set_shader_parameter("instanced_palette",false)
	materials.architecture_detail=materials.architecture
	preload("res://game/world_motion.gd").add_materials(materials) # agent motion: town shops' tarpaulin awnings flap (docs/world-motion.md); adds nothing when off
	materials.concrete=pbr("brushed_concrete",2.0,Color(.98,.96,.90)) # lighter: bridges and platform walls read as weathered concrete, not charcoal
	materials.platform=_station_finish(1,Color(.57,.54,.48),1.2)
	materials.forecourt=_station_finish(1,Color(.43,.44,.42),1.8)
	var road:=ShaderMaterial.new()
	road.shader=load("res://game/shaders/scenery_road.gdshader")
	road.set_shader_parameter("surface_albedo",ph_tex("aerial_asphalt_01","diff"))
	road.set_shader_parameter("surface_normal",ph_tex("aerial_asphalt_01","nor_gl"))
	road.set_shader_parameter("surface_rough",ph_tex("aerial_asphalt_01","rough"))
	road.set_shader_parameter("metres",5.0)
	road.set_shader_parameter("route_origin",coordinate_origin)
	materials.road=road
	# Shared photographic textures; a few batches per tile, no extra objects or
	# terrain tessellation. All finishes keep the road's absolute metre UVs.
	for row in [["road_concrete","brushed_concrete",2.0,Vector3(.70,.68,.61)],
		["road_pavers","brushed_concrete",2.0,Vector3(.65,.58,.48)],
		["road_gravel","gravel_floor_02",2.0,Vector3(.67,.61,.49)],
		["road_earth","red_laterite_soil_stones",2.5,Vector3(.69,.57,.44)]]:
		var finish: ShaderMaterial=road.duplicate()
		for pair in [["surface_albedo","diff"],["surface_normal","nor_gl"],["surface_rough","rough"]]:
			finish.set_shader_parameter(pair[0],ph_tex(row[1],pair[1]))
		finish.set_shader_parameter("metres",row[2])
		finish.set_shader_parameter("tint",row[3])
		finish.set_shader_parameter("paving",row[0]=="road_pavers")
		finish.set_shader_parameter("loose_surface",row[0] in ["road_gravel","road_earth"])
		materials[row[0]]=finish
	materials.station_asphalt=road.duplicate()
	materials.station_asphalt.set_shader_parameter("road_surface",false)
	materials.station_asphalt.set_shader_parameter("tint",Vector3(.40,.42,.41))
	materials.station_fence=mat(Color(.13,.20,.17))
	materials.station_boundary=ShaderMaterial.new()
	materials.station_boundary.shader=load("res://game/shaders/station_boundary.gdshader")
	materials.station_boundary.set_shader_parameter("concrete_albedo",ph_tex("brushed_concrete","diff"))
	materials.station_boundary.set_shader_parameter("concrete_normal",ph_tex("brushed_concrete","nor_gl"))
	materials.station_white=mat(Color(.78,.77,.69))
	materials.station_drain=mat(Color(.075,.085,.08))
	materials.road_shoulder=pbr("gravel_floor_02",2.0,Color(.68,.61,.52)) # dusty laterite gravel; the saturated red strip read as a painted kerb
	materials.ballast=pbr("gravel_floor_02",2.0,Color(.40,.39,.35))
	materials.metal=steel()
	# Researched bridge types (geographic_bridge_styles.gd): girder steel in Indian Railways'
	# aluminium-grey bridge paint, a blue-painted variant (Piravom Road), dark floor steel,
	# and dressed stone for the old masonry piers.
	materials.bridge_steel=mat(Color(.60,.62,.62))
	materials.bridge_steel.metallic=.45
	materials.bridge_steel.roughness=.55
	materials.bridge_steel_blue=mat(Color(.17,.33,.55))
	materials.bridge_steel_blue.metallic=.35
	materials.bridge_steel_blue.roughness=.5
	materials.bridge_steel_dark=mat(Color(.24,.23,.22))
	materials.bridge_steel_dark.metallic=.4
	materials.bridge_steel_dark.roughness=.7
	materials.bridge_masonry=pbr("stone_block_wall",2.4,Color(.92,.88,.82))
	materials.bridge_concrete=preload("res://game/road_bridge_works.gd").material(ph_tex("brushed_concrete","diff"),ph_tex("brushed_concrete","nor_gl"))
	materials.bridge_lamp_light=preload("res://game/road_bridge_works.gd").lamp_light()
	materials.merge(preload("res://game/crossing_dressing_bridges.gd").materials()) # bridge railings' paint, water stains
	materials.siding_steel=mat(Color(.27,.22,.18))
	materials.siding_steel.metallic=.55
	materials.siding_steel.roughness=.72
	materials.bridge_structure=ShaderMaterial.new() # stone, steel and concrete of the railway's bridges (game/rail_bridge_mass.gd)
	materials.bridge_structure.shader=load("res://game/shaders/bridge_structure.gdshader")
	for pair: Array in [["concrete","brushed_concrete"],["stone","stone_block_wall"]]:
		materials.bridge_structure.set_shader_parameter(pair[0]+"_albedo",ph_tex(pair[1],"diff"))
		materials.bridge_structure.set_shader_parameter(pair[0]+"_normal",ph_tex(pair[1],"nor_gl"))
	materials.roof=_station_finish(2,Color(.43,.46,.44),2.0)
	materials.paint=mat(Color(.84,.79,.60))
	materials.sign=mat(Color(.91,.72,.20))
	materials.furniture=ShaderMaterial.new()
	materials.furniture.shader=load("res://game/shaders/station_furniture.gdshader")
	materials.furniture.set_shader_parameter("grain",ph_tex("brushed_concrete","rough"))
	materials.merge(preload("res://game/station_board_screens.gd").make_materials())
	materials.merge(preload("res://game/kerala_station_building.gd").make_materials())
	# 25 kV overhead line: brown glazed porcelain, weathered galvanised masts and
	# fittings (vertex colour darkens the balance weights), dull copper wire.
	materials.insulator=StandardMaterial3D.new()
	materials.insulator.albedo_color=Color(.30,.13,.06)
	materials.insulator.roughness=.22
	materials.insulator.metallic_specular=.6
	materials.ohe_steel=StandardMaterial3D.new()
	# (Weathered galvanising is a dull grey that scatters light: as a half-metal at .55 roughness,
	# and glossier still in the wet, a row of masts in the train's own headlight was a white
	# block brighter than the signal beside it, 8 December 2026.)
	materials.ohe_steel.albedo_color=Color(.47,.49,.48)
	materials.ohe_steel.metallic=.15
	materials.ohe_steel.roughness=.78
	materials.ohe_steel.vertex_color_use_as_albedo=true
	materials.wire=mat(Color(.11,.12,.11))
	materials.water=ShaderMaterial.new()
	materials.water.shader=load("res://game/shaders/geographic_water.gdshader")
	materials.water.set_shader_parameter("route_origin",coordinate_origin)
	# Flood margins round the shores (game/geographic_water_surface.gd): no area until the water rises.
	materials.water_margin=ShaderMaterial.new()
	materials.water_margin.shader=load("res://game/shaders/geographic_water_margin.gdshader")
	materials.water_margin.set_shader_parameter("route_origin",coordinate_origin)
	preload("res://game/extreme_visuals.gd").apply_route_origin(materials,coordinate_origin)

func _station_finish(kind: int,color: Color,metres: float) -> ShaderMaterial:
	var material:=ShaderMaterial.new()
	material.shader=load("res://game/shaders/station_surface.gdshader")
	material.set_shader_parameter("surface_kind",kind)
	material.set_shader_parameter("base_color",color)
	material.set_shader_parameter("metres",metres)
	for pair in [["surface_albedo","diff"],["surface_normal","nor_gl"],["surface_rough","rough"]]:
		material.set_shader_parameter(pair[0],ph_tex("brushed_concrete",pair[1]))
	return material

func _request(focus: Vector3) -> void:
	if not _static_indexed:_index_static()
	_last_focus=focus
	var cell:=Vector2i(floori(focus.x/512),floori(focus.z/512))
	_last_cell=cell
	var previous: Dictionary=wanted
	wanted={}
	_collecting_prefetch=false;_travel_dirty=false;prefetch_count=0
	_collect(focus,previous)
	# Hidden work never contributes to the visible footprint or loading gate.
	# Retire old warm chunks before spending memory on speculative new sections.
	if prefetch_enabled and _travel_train!=null and not _travel_train.path.is_empty() and _video_memory_used()<float(performance.get("gpu_cache_ceiling",INF)):
		var head: Dictionary=_travel_train.path[0]
		var ahead:=Lookahead.distance(_travel_train.speed,_travel_scale,performance.get("prefetch_metres",3000.0))
		var points:=Lookahead.points(geo.route,world.graph.edges[head.edge],_travel_train.head_s,head.dir,ahead)
		_collecting_prefetch=true
		for i in points.size():
			_prefetch_priority=5000000.0+i*1000000.0
			_collect(points[i],{})
	_collecting_prefetch=false
	prefetch_count=0
	for job in wanted.values():
		if job.get("prefetch",false):prefetch_count+=1
	queue.clear()
	for id in wanted:
		if loaded.has(id):
			var visible_now: bool=not wanted[id].get("prefetch",false)
			if visible_now and not loaded[id].node.visible:
				cache_hits+=1
				if loaded[id].get("prefetched",false):prefetch_hits+=1;loaded[id].prefetched=false
			loaded[id].node.visible=visible_now
			_warm.erase(id)
			continue
		if _activating.has(id) or workers.any(func(worker): return not worker.runner.job.is_empty() and worker.runner.job.id==id):continue
		queue.append(wanted[id])
	queue.sort_custom(func(a,b): return a.priority<b.priority)
	for id in loaded.keys():
		if wanted.has(id):continue
		if not _warm.has(id):
			loaded[id].node.visible=false
			_warm[id]=Time.get_ticks_msec()
	_sync_terrain_patches()
	_refresh_loading()

func set_travel_context(t: Train, scale: int) -> void:
	_travel_train=t;_travel_scale=scale
	var key:=""
	if t!=null and not t.path.is_empty():
		var direction: int=t.path[0].dir
		var edge: Dictionary=world.graph.edges.get(t.path[0].edge,{})
		if edge.has("chainage_start"):direction*=int(signf(float(edge.chainage_end)-float(edge.chainage_start)))
		key="%s:%d:%d:%d" % [t.id,direction,scale,int(t.speed/8)]
	if key!=_travel_key:_travel_key=key;_travel_dirty=true

func _index_static() -> void:
	_static_jobs.clear();_static_indexed=true
	for index in world.stations.size():
		var station: Dictionary=world.stations[index]
		_index_job({id="station:"+station.code,kind="station",index=index,point=station.origin,bias=3000.0,radius=Budget.STATION_RADIUS})
	for sid in world.signals:
		var sig: Dictionary=world.signals[sid]
		_index_job({id="signal:"+sid,kind="signal",sid=sid,point=world.graph.position(sig.edge,sig.s),bias=0.0,radius=Budget.RAIL_RADIUS})
	for board in speed_boards.jobs:
		var job: Dictionary=board.duplicate();job.bias=0.0;job.radius=Budget.RAIL_RADIUS;_index_job(job)
	for item in lineside.jobs:
		var job: Dictionary=item.duplicate();job.bias=0.0;job.radius=Budget.RAIL_RADIUS;_index_job(job)

func _index_job(job: Dictionary) -> void:
	var cell:=Vector2i(floori(job.point.x/512),floori(job.point.z/512))
	if not _static_jobs.has(cell):_static_jobs[cell]=[]
	_static_jobs[cell].append(job)

func _collect(focus: Vector3, previous: Dictionary) -> void:
	var cell:=Vector2i(floori(focus.x/512),floori(focus.z/512))
	for x in range(cell.x-4,cell.x+5):
		for z in range(cell.y-4,cell.y+5):
			var key:=Vector2i(x,z)
			var p:=Vector3(x*512+256,0,z*512+256)
			var d:=Vector2(p.x-focus.x,p.z-focus.z).length_squared()
			var kind: String="tile" if corridor_tiles.has(key) else "landscape"
			# Retain tiles across a full request interval to avoid boundary chatter.
			var old: Dictionary=previous.get(kind+":"+str(key),{})
			var detail_radius: float=Budget.DETAIL_RADIUS+(240.0 if not old.is_empty() and not old.get("prefetch",false) else 0.0)
			if Budget.tile_distance_squared(key,512,focus)<=detail_radius*detail_radius:
				_add_job({id=kind+":"+str(key),kind=kind,key=key,point=p,priority=d+10000})
			for entry in _static_jobs.get(key,[]):
				var distance:=Vector2(entry.point.x-focus.x,entry.point.z-focus.z).length_squared()
				if distance>=entry.radius*entry.radius:continue
				var job: Dictionary=entry.duplicate();job.priority=distance+entry.bias;_add_job(job)
			for index in track_index.get(key,[]):
				var job: Dictionary=track_jobs[index].duplicate()
				var distance:=Vector2(job.point.x-focus.x,job.point.z-focus.z).length_squared()
				if distance>Budget.RAIL_RADIUS*Budget.RAIL_RADIUS: continue
				job.priority=distance*.70
				_add_job(job)
				var ohe:=job.duplicate(); ohe.id="ohe:"+job.id; ohe.kind="ohe"; ohe.priority+=120000
				_add_job(ohe)
	var far_cell:=Vector2i(floori(focus.x/2048),floori(focus.z/2048))
	for x in range(far_cell.x-2,far_cell.x+3):
		for z in range(far_cell.y-2,far_cell.y+3):
			var p:=Vector3(x*2048+1024,0,z*2048+1024)
			var d:=Vector2(p.x-focus.x,p.z-focus.z).length_squared()
			if Budget.tile_distance_squared(Vector2i(x,z),2048,focus)>Budget.BACKGROUND_RADIUS*Budget.BACKGROUND_RADIUS: continue
			_add_job({id="far:%d:%d" % [x,z],kind="far",key=Vector2i(x,z),point=p,priority=d+1200000})

func _sync_terrain_patches() -> void:
	for chunk in loaded.values():
		if not chunk.has("terrain_patches"):continue
		for tile in chunk.terrain_patches:
			var near_id: String=("tile:" if corridor_tiles.has(tile) else "landscape:")+str(tile)
			# Requested/half-assembled geometry is not coverage. Warm tiles are
			# hidden, so immediately restore the existing coarse patch behind them.
			var covered: bool=loaded.has(near_id) and loaded[near_id].node.visible
			chunk.terrain_patches[tile].visible=not covered

func _add_job(job: Dictionary) -> void:
	if wanted.has(job.id):return
	job=job.duplicate()
	if _collecting_prefetch:
		if prefetch_count>=int(performance.get("prefetch_jobs",260)):return
		job.prefetch=true;job.priority+=_prefetch_priority;prefetch_count+=1
	if collect_timing:job.requested_usec=Time.get_ticks_usec()
	wanted[job.id]=job

func _remove(id: String) -> void:
	var chunk: Dictionary=loaded[id]
	if id.begins_with("signal:"):
		signal_lamps.erase(id.trim_prefix("signal:"))
		signal_feathers.erase(id.trim_prefix("signal:"))
	for label in chunk.get("labels",[]): labels.erase(label)
	level_crossings.erase(id)
	_retire(chunk.node)
	loaded.erase(id)
	_warm.erase(id)

## A section, and the graphics programs of whatever in it fades with distance asked for.
const FadePrograms := preload("res://game/fade_programs.gd")
func _worker(job: Dictionary,index: int) -> Dictionary:
	# (The first of each kind alone: first_alone.gd. The ground takes up to a second; the others are quick, so two of each.)
	var kind: String=job.kind;var lane: String="ground" if kind in ["tile","landscape","far"] else "railway"
	var alone: bool=FirstAlone.enter(kind,lane,1 if lane=="ground" else 2)
	var built:=_build_section(job,index)
	if alone:FirstAlone.leave(kind,lane)
	FadePrograms.ask(built.get("node"))
	return built

func _build_section(job: Dictionary,index: int) -> Dictionary:
	if workers[index].geo==null:workers[index].geo=_worker_data()
	var data=workers[index].geo
	match job.kind:
		"tile","landscape","far":
			var built: Variant=SceneryChunk.new(data,materials,assets).build(job.key,job.kind=="far",job.get("holes",[]),job.kind!="landscape")
			if built is Dictionary and not built.is_empty():return built
			# The build failed (a script error returns null): at least the plain ground,
			# or the tile never appears and the railway's banks stand as walls.
			push_warning("Scenery tile %s failed to build; plain ground instead" % job.id)
			if job.kind=="far":return {}
			return preload("res://game/geographic_plain_ground.gd").build(SceneryChunk.new(data,materials,assets),job.key)
		"station": return RailwayChunk.new(world,data,materials,assets).build_station(job.index)
		"ohe": return RailwayChunk.new(world,data,materials,assets).build_ohe(job.edge,job.start,job.end,ohe_layout)
		"track": return TrackChunk.new(track_template,world.graph).build(job.edge,job.start,job.end,job.nodes)
		"lineside": return LevelCrossingView.build_on_worker(lineside,job,data)   # level crossings only (_on_main())
	return {}

func _prepare_station(job: Dictionary) -> Dictionary:
	var code: String=world.stations[job.index].code
	if AuthoredStation.available(code):AuthoredStation.prepare(code)
	if code=="ERS":AuthoredStation.prepare("ERS_EAST")
	if world.depots.values().any(func(d):return d.station==code):AuthoredStation.prepare("ERS_WORKSHOP")
	return {code=code}

func _station_prepared(job: Dictionary) -> bool:
	if not _prepared_stations.has(job.id):return false
	var code: String=world.stations[job.index].code
	if AuthoredStation.available(code) and not AuthoredStation.is_prepared(code):return false
	if code=="ERS" and not AuthoredStation.is_prepared("ERS_EAST"):return false
	if world.depots.values().any(func(d):return d.station==code) and not AuthoredStation.is_prepared("ERS_WORKSHOP"):return false
	return true

func has_pending_work() -> bool:
	return not queue.is_empty() or not _activating.is_empty() or workers.any(func(w):return not w.runner.job.is_empty()) or (_asset_worker!=null and not _asset_worker.job.is_empty()) or (road_traffic!=null and road_traffic.pending())

func _stage(id: String,result: Dictionary) -> void:
	# Insert small sets of top-level children across frames. Source hierarchy,
	# materials and local transforms survive; only activation is staggered.
	var holder:=Node3D.new()
	holder.name=result.node.name if not str(result.node.name).is_empty() else "StreamedChunk"
	for key in result.node.get_meta_list():holder.set_meta(key,result.node.get_meta(key))
	holder.position=result.origin-coordinate_origin
	holder.visible=false
	root.add_child(holder)
	_activating[id]={result=result,holder=holder}

## Behind the loading screen the terrain tiles decide when it lifts: each takes
## seconds to build where a length of track takes a fraction of one, and they
## used to wait their turn behind a hundred track jobs. Start them first.
func _next_job() -> Dictionary:
	if loading:
		for i in mini(queue.size(),LOADING_SCAN):
			var job: Dictionary=queue[i]
			if job.priority>850000:break
			if job.kind=="tile":return queue.pop_at(i)
	return queue.pop_front()

## The loading screen is opaque. Streaming is paced by frames (one submission a
## worker and one activation budget a frame), and drawing the railway at full
## size behind the screen held that to under 40 frames a second at 4K. Draw it
## small while the screen is up; it is still drawn, so meshes and pipelines are
## ready when the screen lifts.
func _loading_render(reduced: bool) -> void:
	var viewport:=root.get_viewport() if root!=null and root.is_inside_tree() else null
	if viewport==null:return
	if reduced:
		if not is_equal_approx(viewport.scaling_3d_scale,LOADING_RENDER_SCALE):
			# First time, or the graphics settings were applied meanwhile: remember theirs.
			_render_saved={scale=viewport.scaling_3d_scale,mode=viewport.scaling_3d_mode}
			viewport.scaling_3d_mode=Viewport.SCALING_3D_MODE_BILINEAR
			viewport.scaling_3d_scale=LOADING_RENDER_SCALE
	elif not _render_saved.is_empty():
		if is_equal_approx(viewport.scaling_3d_scale,LOADING_RENDER_SCALE):
			viewport.scaling_3d_mode=_render_saved.mode
			viewport.scaling_3d_scale=_render_saved.scale
		_render_saved={}

func _activate() -> void:
	var began:=Time.get_ticks_usec()
	var children:=0
	# Use idle loading frames for assembly; retain the driving-time hitch budget.
	var usec_budget: int=LOADING_ACTIVATION_USEC if loading else performance.activation_usec
	var child_budget: int=LOADING_ACTIVATION_CHILDREN if loading else performance.activation_children
	if loading and not _curtain.may_attach():return
	var pending_ids:=_activating.keys()
	pending_ids.sort_custom(func(a,b):return wanted.get(a,{}).get("priority",INF)<wanted.get(b,{}).get("priority",INF))
	for id in pending_ids:
		var pending: Dictionary=_activating[id]
		var result: Dictionary=pending.result
		if hang_watch!=null:hang_watch.at("stream_activate",id)
		if not wanted.has(id):
			result.node.free();pending.holder.queue_free();_activating.erase(id)
			continue
		while result.node.get_child_count()>0:
			var child: Node=result.node.get_child(0)
			result.node.remove_child(child)
			pending.holder.add_child(child)
			if graphics_options!=null:preload("res://game/near_trees.gd").options=graphics_options;graphics_options.apply_tree(child)
			children+=1
			if loading:
				_curtain.attached(1)
				if not _curtain.may_attach():return
			if children>=child_budget or Time.get_ticks_usec()-began>=usec_budget:return
		result.node.free()
		result.node=pending.holder
		if result.has("adapter"):result.adapter.root=result.node
		loaded[id]=result
		if LoadLog.open:LoadLog.mark("section in the world: "+id)
		result.node.visible=not wanted[id].get("prefetch",false)
		result.prefetched=not result.node.visible
		if result.prefetched:prefetch_completed+=1
		_sync_terrain_patches()
		_activating.erase(id)
		completed_jobs+=1
		if collect_timing:job_trace.append({id=id,event="activated",ticks_usec=Time.get_ticks_usec()})

## A removed chunk is hidden and stopped at once, then queued for deletion a few children a
## frame (RETIRE_PER_FRAME), the chunk itself last (4 Dec 2026: one queue_free of a whole
## chunk cost up to 21 ms in the frame's flush). Queued, not freed on the spot: freeing
## mid-frame crashed a headless x8 run (signal 11), and queue_free leaves it to the
## engine's end-of-frame flush, which is safe.
const RETIRE_PER_FRAME := 6
var _retiring: Array[Node] = []
var retired_frees := 0
## Builder results taken so far (the frame trace counts them per frame).
var builds_taken := 0

func _retire(node: Node) -> void:
	if node==null or not is_instance_valid(node):return
	if node is Node3D:node.visible=false
	node.process_mode=Node.PROCESS_MODE_DISABLED
	_retiring.append(node)

func _free_retired() -> void:
	var queued:=0
	while not _retiring.is_empty() and queued<RETIRE_PER_FRAME:
		var node: Node=_retiring[-1]
		if not is_instance_valid(node) or node.is_queued_for_deletion():
			_retiring.pop_back();continue
		var next: Node=null
		for child in node.get_children():
			if not child.is_queued_for_deletion():next=child;break
		if next==null:
			_retiring.pop_back();node.queue_free()
		else:
			next.queue_free()
		queued+=1;retired_frees+=1

## Video memory in use, as the renderer last reported it. Asking from the main
## thread (Performance.get_monitor, RenderingServer.get_rendering_info) is a round
## trip to the render thread: with the renderer on its own thread the main thread
## stood and waited for it, and _trim_warm asked in every frame of play (5 Dec
## 2026). The render thread reads it for us twice a second instead; the answer is
## at most that old, which is plenty for a memory ceiling.
class VideoMemory extends RefCounted:
	var bytes := 0.0
	## Bound to itself: the scenery may be gone when the renderer comes to it, and the release
	## engine crashes on a method of an object that is (game/loading_curtain.gd _question()).
	func question() -> Callable:return _read.bind(self)
	func _read(_held: RefCounted) -> void:bytes=float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED))
var _video_memory := VideoMemory.new()
var _video_memory_asked := -1000
func _video_memory_used() -> float:
	var frame:=Engine.get_process_frames()
	if frame-_video_memory_asked>=30:
		_video_memory_asked=frame
		RenderingServer.call_on_render_thread(_video_memory.question())
	return _video_memory.bytes

func _trim_warm() -> void:
	if _warm.is_empty():return
	var id: String=_warm.keys()[0]
	var expired: bool=Time.get_ticks_msec()-_warm[id]>performance.warm_seconds*1000
	var pressure:=_video_memory_used()>float(performance.gpu_cache_ceiling)
	# Bound memory and destruction work. Never evict visible scenery for a budget.
	if expired or pressure or _warm.size()>int(performance.warm_chunks):_remove(id)

const SignalPlace:=preload("res://game/signal_post_place.gd")
## Every signal's siting (docs/signal-siting.md: a post on the left, a post on the right with
## the arrow, a gantry or a bracket), worked out once on a pool thread from `build` (sampling
## the whole railway's tracks takes about four seconds: never on the main thread).
var _signal_places:={}
var _signal_sides_task:=-1

func _place_signals(graph,signals: Dictionary) -> void:
	_signal_places=SignalPlace.placements(graph,SignalPlace.index(graph),signals)

func _signal_place(sid: String) -> Dictionary:
	if _signal_sides_task>=0:
		preload("res://game/pool_job.gd").wait_for_task_completion(_signal_sides_task);_signal_sides_task=-1
	return _signal_places.get(sid,SignalPlace.fallback())

## One builder for every signal, with its materials. Each signal had its own, made and thrown
## away: a new steel and a new concrete a signal, and the concrete's three pictures read from
## disk again whenever no signal nearby still held them (45-75 ms on the main thread in play,
## `build signal:...` in the frame trace; found 24 December 2026).
var _signal_context
func _signal(job: Dictionary) -> Dictionary:
	var sig: Dictionary=world.signals[job.sid]
	var origin:=Vector3(floorf(job.point.x/256)*256,0,floorf(job.point.z/256)*256)
	var context=_signal_context
	if context==null:
		context=load("res://game/world_view.gd").new();_signal_context=context
	context.root=Node3D.new()
	context.labels=[];context.signal_lamps={};context.signal_feathers={};context.route_indicators={};context.signal_place={}
	context.world=RailWorld.new()
	context.world.graph=LocalGraph.new(world.graph,origin,[sig.edge])
	context.world.signals={job.sid:sig}
	context.world.automatic_signals=world.automatic_signals
	context.feather_world=world
	# The one-signal context cannot see the other tracks or signals: where the head stands
	# and what carries it come from the whole railway.
	context.signal_place[job.sid]=_signal_place(job.sid)
	context._build_signal(job.sid)
	signal_lamps[job.sid]=context.signal_lamps[job.sid]
	if context.signal_feathers.has(job.sid):signal_feathers[job.sid]=context.signal_feathers[job.sid]
	labels.append_array(context.labels)
	for label in context.labels: label.visible=_labels_on
	return {node=context.root,origin=origin,labels=context.labels}

## The screen covers the world and nothing of it is being drawn (game/loading_curtain.gd).
func unseen() -> bool:return loading and not _curtain.revealing and not _curtain.off

## The player's camera was just made: the curtain goes in front of it before a frame is drawn.
func curtain_up() -> void:
	if loading:_curtain.raise(root.get_viewport())

## Every frame: the screen lifts when the scenery, the trains near it and their pipelines are in.
func _lift_screen(viewport: Viewport) -> void:
	if not loading or not _scenery_in:_trains_since=-1
	elif _trains_since<0:_trains_since=Time.get_ticks_msec()
	if not loading:return
	var trains_in:=trains_ahead<=0 or (_trains_since>=0 and Time.get_ticks_msec()-_trains_since>TRAINS_WAIT_MSEC)
	if _curtain.update(viewport,_scenery_in and trains_in):_curtain_open=true;preload("res://game/pipelines_ahead.gd").end();_refresh_loading()

func _refresh_loading() -> void:
	var missing:=0
	var required:=0
	for id in wanted:
		var job: Dictionary=wanted[id]
		if job.priority>850000 or job.kind=="far": continue
		required+=1
		if not loaded.has(id): missing+=1
	if missing>0:_curtain_open=false
	var covered:=missing>0 or not _curtain_open
	if LoadLog.open and missing==0 and not _scenery_in:LoadLog.mark("nearby sections all in: %d; %d of %d pipelines through" % [required,_curtain.done,_curtain.asked])
	_scenery_in=missing==0
	if LoadLog.open and covered!=loading:LoadLog.mark("loading screen %s: %d of %d nearby sections ready" % ["up" if covered else "down",required-missing,required])
	loading=covered
	preload("res://game/draw_pace.gd").open=not loading and DisplayServer.get_name()!="headless"
	_loading_panel.visible=loading
	_loading_render(loading)
	if loading and _loading_screen!=null:
		var generating:=0
		for worker in workers:
			var job: Dictionary=worker.runner.job
			if not job.is_empty() and wanted.has(job.id) and job.priority<=850000 and job.kind!="far":generating+=1
		var attaching:=0
		for id in _activating:
			if wanted.has(id) and wanted[id].priority<=850000 and wanted[id].kind!="far":attaching+=1
		var station:=""
		if _asset_worker!=null and not _asset_worker.job.is_empty():
			var job: Dictionary=_asset_worker.job
			if wanted.has(job.id) and job.priority<=850000:station=str(world.stations[job.index].name)
		_loading_screen.report(required-missing,required,station,generating,maxi(0,missing-generating-attaching),attaching)
		_loading_screen.pipelines(_curtain.done-maxi(0,_curtain.before),_curtain.asked-maxi(0,_curtain.before),missing==0,trains_ahead)

## One pass of the loader: collect finished builds, hand out new ones, attach
## what is ready.
## How many builders may work at once. All of them behind the loading screen and
## for anything near the camera. In play, scenery well ahead is built by a few at a
## time: with all eight busy at once (a burst each 220 m of travel) everything on
## the main thread ran two to five times slower for half a second, sound, trains and
## the simulation step alike (frames of 33-54 ms about every 12 s on V011, 5 Dec
## 2026). Two at a time took three times as long over the same work and left no
## such frames; one at a time was no better than two. Faster time needs them back.
const URGENT_PRIORITY := 600.0*600.0 # squared metres from the camera, as jobs are ordered
static var _play_workers_override := int(OS.get_environment("TRAIN_GAME_PLAY_WORKERS")) if OS.has_environment("TRAIN_GAME_PLAY_WORKERS") else 0
func _builders_allowed() -> int:
	if loading or queue.is_empty() or float(queue[0].priority)<URGENT_PRIORITY:return workers.size()
	var calm:=_play_workers_override if _play_workers_override>0 else int(performance.get("play_workers",2))
	return clampi(calm*maxi(1,_travel_scale),1,workers.size())

const MAIN_KINDS := ["signal","speed_board","lineside"]
const MAIN_BUILDS_A_FRAME := 1
## Level crossings are lineside jobs built by a builder thread (level_crossing_view.gd off_thread()).
const LevelCrossingView := preload("res://game/level_crossing_view.gd")
func _on_main(job: Dictionary) -> bool:
	return job.kind in MAIN_KINDS and not LevelCrossingView.off_thread(job)
func _stream_step() -> void:
	if hang_watch!=null:hang_watch.at("stream_take")
	var prepared: Dictionary=_asset_worker.take()
	if not prepared.is_empty():
		_prepared_stations[prepared.job.id]=true
		_trace_job(prepared,"assets")
		# Asset preparation parks station jobs at the back. Restore proximity order
		# once ready so a large nearby station does not wait behind far scenery.
		queue.sort_custom(func(a,b):return a.priority<b.priority)
	var busy:=0
	for worker in workers:
		if not worker.runner.job.is_empty():busy+=1
	# Signals, speed boards and lineside furniture are built here, on the main thread
	# (1-7 ms each). Each idle builder used to pull one, so a run of them at the head of
	# the queue was built in one frame: one a frame in play, any number while loading.
	var main_builds:=0
	for worker in workers:
		var take_began:=Time.get_ticks_usec()
		var finished: Dictionary=worker.runner.take()
		_part("take",take_began)
		if not finished.is_empty():
			builds_taken+=1
			_trace_job(finished,"geometry")
			var result: Dictionary=finished.result
			var id: String=finished.job.id
			if not result.is_empty():
				if wanted.has(id):
					var stage_began:=Time.get_ticks_usec()
					_stage(id,result)
					stage_began=_part("stage "+id,stage_began)
					if result.has("crossing"):level_crossings[id]=result.crossing;LevelCrossingView.arrive(result.crossing,world);_part("crossing "+id,stage_began)
				else: result.node.free()
		if not finished.is_empty():busy-=1
		if worker.runner.job.is_empty() and not queue.is_empty() and busy<_builders_allowed() and _activating.size()<(LOADING_BACKLOG if loading else workers.size()*2):
			if not loading and main_builds>=MAIN_BUILDS_A_FRAME and _on_main(queue[0]):continue
			if loading and not _curtain.may_attach() and _on_main(queue[0]):continue
			var job: Dictionary=_next_job()
			if _on_main(job):
				main_builds+=1
				if hang_watch!=null:hang_watch.at("stream_build",job.id)
				var build_began:=Time.get_ticks_usec()
				var result: Dictionary=_signal(job) if job.kind=="signal" else (lineside.build(job,geo) if job.kind=="lineside" else speed_boards.build(job,geo))
				var build_done:=_part("build "+job.id,build_began)
				FadePrograms.ask(result.node)
				result.node.position=result.origin-coordinate_origin
				result.node.visible=not wanted[job.id].get("prefetch",false)
				result.prefetched=not result.node.visible
				if result.prefetched:prefetch_completed+=1
				root.add_child(result.node); loaded[job.id]=result
				if loading:_curtain.attached(4)
				if LoadLog.open:LoadLog.mark("section built on the main thread and in the world: %s %s in %d ms" % [job.kind,job.id,roundi((Time.get_ticks_usec()-build_began)*.001)])
				if result.has("crossing"):level_crossings[job.id]=result.crossing
				_part("attach "+job.id,build_done)
			else:
				if job.kind=="station" and not _station_prepared(job):
					if _asset_worker.job.is_empty():_asset_worker.submit(job)
					queue.append(job)
				else:
					worker.runner.submit(job);busy+=1
	var activate_began:=Time.get_ticks_usec()
	_activate()
	_part("activate",activate_began)

func update() -> void:
	if closing: return
	var began:=Time.get_ticks_usec()
	# This frame's share of new mesh data for the renderer; all of it behind the loading screen.
	preload("res://game/upload_pacer.gd").grant(loading)
	if collect_parts:last_parts.clear()
	var mark:=began
	update_environment()
	mark=_part("environment",mark)
	var camera:=root.get_viewport().get_camera_3d()
	if camera!=null:
		camera_absolute=camera.global_position+coordinate_origin
		if horizon!=null and horizon.visible:horizon.update(camera_absolute)
		mark=_part("horizon",mark)
		preload("res://game/near_trees.gd").step(camera.global_position,loading)
		mark=_part("trees",mark)
		var cell:=Vector2i(floori(camera_absolute.x/512),floori(camera_absolute.z/512))
		if _travel_dirty or cell!=_last_cell or Vector2(camera_absolute.x-_last_focus.x,camera_absolute.z-_last_focus.z).length_squared()>220*220:
			_request(camera_absolute)
		mark=_part("request",mark)
		_warm_underpasses(camera_absolute)
		mark=_part("underpasses",mark)
	_stream_step()
	mark=_part("stream",mark)
	# Behind the loading screen, run the loader many times a frame, so handing out
	# work, attaching finished pieces and answering the builder threads' renderer
	# requests are not paced by the frame rate. Measured together with tiles-first
	# and the small hidden view (30 Nov 2026): the loading screen is up about a
	# fifth less. Twelve builders in place of eight made every tile slower and the
	# screen stay up longer, so performance_profile.gd keeps eight.
	if loading and _paced_by_frames:
		while Time.get_ticks_usec()-began<LOADING_FRAME_USEC and _curtain.may_attach():
			RenderingServer.force_sync()
			_stream_step()
			OS.delay_usec(200)
	_lift_screen(root.get_viewport())
	if hang_watch!=null:hang_watch.at("stream_trim")
	_trim_warm()
	mark=_part("trim",mark)
	_free_retired()
	FadePrograms.tidy()
	mark=_part("retire",mark)
	if hang_watch!=null:hang_watch.at("stream_points")
	# A quarter of the tiles a frame are asked whether points have been thrown; the blades of those
	# tiles then move in every frame until they lie. (Every blade in every frame was .7 ms at Shoranur.)
	# (Most tiles have no points: which have is looked up four times a second.)
	if _view_tick%16==0:_with_points=loaded.values().filter(func(c):return c.has("adapter") and not c.adapter.graph.switches.is_empty())
	var turn:=_view_tick
	for chunk: Dictionary in _with_points:
		if not is_instance_valid(chunk.node) or not chunk.node.visible:continue
		var adapter=chunk.adapter
		turn+=1
		if turn%4!=0 and not adapter.points_moving:continue
		for node in adapter.graph.switches:
			adapter.graph.switches[node].reversed=world.graph.switches[node].reversed
		adapter.update_points()
	mark=_part("points",mark)
	_view_tick+=1
	if _view_tick%6==0:
		for sid in signal_lamps:
			if _warm.has("signal:"+sid):continue
			var signals:=preload("res://game/signal_asset.gd")
			signals.apply(signal_lamps[sid],signals.shown(world,sid))
		for sid in signal_feathers:
			if _warm.has("signal:"+sid):continue
			FeatherView.refresh(signal_feathers[sid],world,sid)
		preload("res://game/level_crossing_view.gd").refresh(level_crossings,world)
		_refresh_loading()
	mark=_part("signals",mark)
	if _joints_on and camera_absolute.distance_squared_to(_joint_focus)>150*150: _make_joint_markers()
	last_stream_ms=(Time.get_ticks_usec()-began)*.001

func _trace_job(finished: Dictionary,role: String) -> void:
	if LoadLog.open:LoadLog.mark("section built (%s): %s %s in %d ms, waited %d ms for a builder" % [role,finished.job.kind,finished.job.id,roundi((finished.finished_usec-finished.began_usec)*.001),roundi((finished.began_usec-finished.submitted_usec)*.001)])
	if not collect_timing:return
	job_trace.append({id=finished.job.id,event=role,kind=finished.job.kind,requested_usec=finished.job.get("requested_usec",0),
		submitted_usec=finished.submitted_usec,began_usec=finished.began_usec,finished_usec=finished.finished_usec,
		build_ms=(finished.finished_usec-finished.began_usec)*.001,wanted=wanted.has(finished.job.id)})

func rebase(origin: Vector3) -> void:
	coordinate_origin=origin
	materials.water.set_shader_parameter("route_origin",origin)
	if materials.has("water_margin"):materials.water_margin.set_shader_parameter("route_origin",origin)
	for name in preload("res://game/geographic_road_finishes.gd").KINDS+["station_asphalt"]:
		if materials.has(name):materials[name].set_shader_parameter("route_origin",origin)
	preload("res://game/extreme_visuals.gd").apply_route_origin(materials,origin)
	if horizon!=null:horizon.rebase(origin)
	preload("res://game/world_motion.gd").rebase(origin) # agent motion: the wind's fronts belong to the land (docs/world-motion.md)
	for tunnel in tunnels:tunnel.node.position=tunnel.origin-origin
	if work_sites!=null:work_sites.rebase(origin)
	if chaos_view!=null:chaos_view.rebase(origin)
	if yards!=null:yards.rebase(origin)
	for chunk in loaded.values(): chunk.node.position=chunk.origin-origin
	for pending in _activating.values():pending.holder.position=pending.result.origin-origin
	if _joints_on: _make_joint_markers()
	update_environment(true)

func station_is_present(code: String) -> bool:
	var id:="station:"+code
	return loaded.has(id) and loaded[id].node.visible

func update_environment(force: bool=false) -> void:
	super.update_environment(force)
	if residential_lights==null or day_night==null or day_night.state.is_empty():return
	var camera:=root.get_viewport().get_camera_3d()
	if camera!=null:residential_lights.update(loaded,camera.global_position+coordinate_origin,coordinate_origin,day_night.state.night,day_night.state.hour,force)

func terrain_height(x: float,z: float) -> float:
	return geo.ground_at(x+coordinate_origin.x,z+coordinate_origin.z)

func build_joints(_spacing: float,_offset: float) -> void:
	_joint_root=Node3D.new(); _joint_root.name="JointInspection"
	root.add_child(_joint_root); _joint_root.visible=false

func _make_joint_markers() -> void:
	if _joint_root==null: return
	for child in _joint_root.get_children(): child.queue_free()
	joint_markers.clear(); _flash.clear()
	_joint_focus=camera_absolute
	var mesh:=BoxMesh.new(); mesh.size=Vector3(2.6,.06,.18)
	for chunk in track_jobs:
		if chunk.point.distance_squared_to(camera_absolute)>650*650: continue
		for k in range(ceili((chunk.start-JointLayout.OFFSET)/JointLayout.SPACING),ceili((chunk.end-JointLayout.OFFSET)/JointLayout.SPACING)):
			var s:=JointLayout.OFFSET+k*JointLayout.SPACING
			var marker:=MeshInstance3D.new(); marker.mesh=mesh
			marker.material_override=mat(Color(1,.8,.05),true)
			marker.position=world.graph.position_relative(chunk.edge,s,coordinate_origin)+Vector3.UP*.54
			marker.basis=Basis.looking_at(world.graph.tangent(chunk.edge,s,1))
			_joint_root.add_child(marker)
			joint_markers["%s|%d" % [chunk.edge,k]]=marker

func set_joints_visible(value: bool) -> void:
	_joints_on=value
	if _joint_root!=null: _joint_root.visible=value
	if value: _make_joint_markers()

func set_labels_visible(value: bool) -> void:
	_labels_on=value
	for label in labels:
		if is_instance_valid(label): label.visible=value

func _shutdown() -> void:
	closing=true
	preload("res://game/draw_pace.gd").open=false
	if _underpass_task>=0:
		OwnThread.wait_for_task_completion(_underpass_task);_underpass_task=-1
	# Thread audit, 10 December 2026: the signal sides and the sky cells' task are joined too.
	if _signal_sides_task>=0:
		preload("res://game/pool_job.gd").wait_for_task_completion(_signal_sides_task);_signal_sides_task=-1
	if day_night!=null:day_night.sky_cells.finish()
	_loading_render(false)
	_curtain.finish()
	if is_instance_valid(_loading_layer) and _loading_layer.get_parent()==root.get_tree().root:_loading_layer.queue_free()
	if _asset_worker!=null:_asset_worker.close()
	for worker in workers:
		var finished: Dictionary=worker.runner.close()
		if not finished.is_empty() and not finished.result.is_empty():finished.result.node.free()
	for pending in _activating.values():pending.result.node.free()
	_activating.clear()
	preload("res://game/near_trees.gd").clear()
	FadePrograms.tidy(true)
	loaded.clear()
	_retiring.clear() # still children of the root, freed with it
	track_template=null
	assets=null
