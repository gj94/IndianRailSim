extends SceneTree
## The weather at one place on the map, without a journey (docs/weather.md): builds the
## railway and the scenery round the place as tools/look.gd does, a headlight on a stand-in
## loco, and the game's weather (game/weather_driver.gd) at each level asked for; saves
## pictures, films a cab running along the track, and measures what each level costs.
## Windowed (it renders); run it through .local/agents-1208/window.sh on a shared PC.
##
##   <godot> --path . --resolution 1600x900 --script res://tools/weather_look.gd -- --at=<place> [options]
##
## --at=<place>          a station code (ERS), edge:<EDGE>:<s>, between:<A>-<B> (as look.gd)
## --time=HH:MM          railway clock (default 22:00)
## --levels=a,b,...      weather levels in turn (default clear,light,medium,heavy,stormy)
## --views=cab,headout,platform,aerial   pictures at each level (default cab)
## --back=<m>            the cab stands this far before the place (default 60)
## --speed=<m/s>         the cab runs at this speed while filming and measuring (default 0)
## --film=<n>            after each level's pictures, <n> frames of the cab running on
## --every=<k>           keep every k-th film frame (default 1)
## --strike=<s>          a lightning strike ahead this many seconds into each film
## --gpu                 per level: 200 frames, GPU/CPU ms median and p95, draw calls, primitives
## --gpu-parts           then, at the last level, the same with each part of the rain off in turn
## --parts-shots         then, at the last level, pictures with each part of the rain off in turn
##                       and with it alone (game/weather_rain.gd parts: near, far, splash, ...)
## --aa                  the game's anti-aliasing (TAA, 2x MSAA, FXAA); without it none
## --out=<folder>        where pictures go (default res://.local/weather)
const Budget := preload("res://game/railway_render_budget.gd")
const NightLights := preload("res://game/train_night_lights.gd")
const WeatherState := preload("res://game/weather_state.gd")
const RAIL_TOP := .5
const CAB_HEIGHT := 3.9
var wv
var world: RailWorld
var stage: Node3D
var cam: Camera3D
var lamp_car: Node3D
var game: Stand
var args := {}

## What the weather reads of the game.
class Stand extends Node:
	var wv
	var world
	var cam
	var tv = null
	var paused := false
	var time_scale := 1

class Streamer extends Node:
	var wv
	func _process(_d: float) -> void:
		if wv!=null:wv.update()

func _initialize() -> void:call_deferred("run")

func run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--") and "=" in a:args[a.get_slice("=",0).trim_prefix("--")]=a.substr(a.find("=")+1)
		elif a.begins_with("--"):args[a.trim_prefix("--")]=true
	if not args.has("at"):printerr("WLOOK needs --at=<place>");quit(2);return
	world=preload("res://sim/layouts/kerala_coast.gd").build(true)
	var place:=_place(str(args.at))
	if place.is_empty():printerr("WLOOK unknown place ",args.at);quit(2);return
	var out: String=str(args.get("out","res://.local/weather"))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	var time: String=str(args.get("time","22:00"))
	world.clock_start=_clock(time)-world.time
	var stand_in:=Train.new("LOOK",20.0);stand_in.lifecycle="active"
	world.trains.clear();world.trains[stand_in.id]=stand_in
	var at:=_along(place.edge,place.s,1,5.0)
	world.place_train(stand_in,at.edge,at.s,at.dir)
	stage=Node3D.new();stage.name="Look";root.add_child(stage)
	wv=preload("res://game/geographic_world.gd").new()
	wv.selected_train=stand_in.id
	wv.build(world,stage)
	cam=Camera3D.new();cam.far=Budget.VIEW_DISTANCE;cam.fov=65.0;cam.near=.1
	stage.add_child(cam);cam.make_current()
	lamp_car=Node3D.new();stage.add_child(lamp_car)
	NightLights.headlight(lamp_car,0.0,false)
	var streamer:=Streamer.new();streamer.wv=wv;stage.add_child(streamer)
	game=Stand.new();game.name="WeatherGame";game.wv=wv;game.world=world;game.cam=cam
	root.add_child(game)
	if args.has("aa"):
		root.use_taa=true;root.msaa_3d=Viewport.MSAA_2X;root.screen_space_aa=Viewport.SCREEN_SPACE_AA_FXAA
	if args.has("gpu"):
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(),true)
	var haze: Dictionary=Budget.haze(2200.0,wv.get("horizon")!=null)
	var levels: PackedStringArray=str(args.get("levels","clear,light,medium,heavy,stormy")).split(",",false)
	var views: PackedStringArray=str(args.get("views","cab")).split(",",false)
	_frame(place,"cab",0.0)
	await _settle(true)
	for level in levels:
		preload("res://game/weather.gd").apply(game,level,haze)
		var driver=game.get_node("Weather")
		driver.choice=preload("res://game/weather.gd").canonical(level)
		driver.snap()
		for view in views:
			if not _frame(place,view,0.0):continue
			for i in 40:await process_frame
			await _ground_ready()
			await RenderingServer.frame_post_draw
			var file:="%s/%s-%s-%s-%s.png" % [out,place.tag,time.replace(":",""),level,view]
			root.get_texture().get_image().save_png(file)
			print("WLOOK %s %s %s -> %s" % [level,view,time,ProjectSettings.globalize_path(file)])
		if args.has("gpu"):await _measure(place,level)
		if args.has("film"):await _film(place,level,out,time)
	# --parts-shots: at the last level, a picture of each view with each part of the rain off in
	# turn, then with only that part on (which part draws what).
	if args.has("parts-shots"):
		var Rain:=preload("res://game/weather_rain.gd")
		var configs:=["all","none"]
		for key in Rain.parts:configs.append("-"+key);configs.append("only-"+key)
		for config: String in configs:
			for key in Rain.parts:
				Rain.parts[key]=config=="all" or (config.begins_with("-") and config!="-"+key) or config=="only-"+key
			for view in views:
				if not _frame(place,view,0.0):continue
				for i in 60:await process_frame
				await RenderingServer.frame_post_draw
				var file:="%s/%s-%s-%s-%s-parts-%s.png" % [out,place.tag,time.replace(":",""),levels[-1],view,config]
				root.get_texture().get_image().save_png(file)
				print("WLOOK parts %s %s -> %s" % [config,view,ProjectSettings.globalize_path(file)])
		for key in Rain.parts:Rain.parts[key]=true
	# --gpu-parts: at the last level, each part of the rain off in turn (A/B within one run).
	if args.has("gpu-parts"):
		var Rain:=preload("res://game/weather_rain.gd")
		for config in ["all","-near","-far","-splash","-curtain","-beams","-spray","none","all"]:
			for key in Rain.parts:Rain.parts[key]=config!="none" and config!="-"+key
			await _measure(place,"%s %s" % [levels[-1],config])
	quit()

## The cab runs on along the track at --speed, a sixtieth of a second a frame.
func _film(place: Dictionary,level: String,out: String,time: String) -> void:
	var speed: float=float(args.get("speed","0"))
	var every:=maxi(1,int(args.get("every","1")))
	var strike: float=float(args.get("strike","-1"))
	var lightning=game.get_node("Weather").lightning
	var struck:=false
	for i in int(args.film):
		_frame(place,"cab",speed*float(i)/60.0)
		if strike>=0.0 and not struck and float(i)/60.0>=strike:
			struck=true
			lightning.force(Vector2.ZERO,float(args.get("strike-distance","2500")),true)
		await RenderingServer.frame_post_draw
		if i%every==0:
			root.get_texture().get_image().save_png("%s/film-%s-%s-%s-%03d.png" % [out,place.tag,time.replace(":",""),level,i/every])
	print("WLOOK film %s %s: %d frames at %.0f m/s" % [place.tag,level,int(args.film),speed])

func _measure(place: Dictionary,level: String) -> void:
	_frame(place,"cab",0.0)
	var rid:=root.get_viewport_rid()
	var gpu:=[];var cpu:=[];var calls:=0;var prims:=0;var main:=[]
	var speed: float=float(args.get("speed","0"))
	var driver=game.get_node("Weather")
	for i in 230:
		_frame(place,"cab",speed*float(i)/60.0)
		await RenderingServer.frame_post_draw
		if i<30:continue
		gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
		cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(rid))
		calls=RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		prims=RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
		main.append(driver.cost_us)
	gpu.sort();cpu.sort();main.sort()
	print("WLOOKGPU %s %s  gpu %.2f / p95 %.2f ms  cpu %.2f ms  draws %d  primitives %d  driver %d us" % [place.tag,level,
		gpu[gpu.size()/2],gpu[int(gpu.size()*.95)],cpu[cpu.size()/2],calls,prims,main[main.size()/2]])

## Waits until the ground water map holds the weather's history at the camera
## (game/weather_ground.gd map_ready, false after a jump of the clock or the camera or a change of
## weather), at most `seconds`; says so when it was not reached. True at once without the map.
func _ground_ready(seconds: float = 30.0) -> bool:
	if not ResourceLoader.exists("res://game/weather_ground.gd"):return true
	var ground: Script=load("res://game/weather_ground.gd")
	if ground.get("map_ready")==null:return true
	for i in 5:await process_frame # map_ready is worked out once a frame
	var until:=Time.get_ticks_msec()+int(seconds*1000.0)
	while not bool(ground.get("map_ready")):
		if Time.get_ticks_msec()>until:
			print("GROUNDWAIT the ground water map was not ready after %.0f s: picture taken anyway" % seconds)
			return false
		await process_frame
	return true

func _settle(first: bool) -> void:
	var started:=Time.get_ticks_msec()
	for i in 6:await process_frame
	while (wv.loading or wv.has_pending_work()) and Time.get_ticks_msec()-started<(180000 if first else 60000):await process_frame
	for i in 20:await process_frame

## Camera for a view; `run_on` moves the cab (and its headlight) that far on.
func _frame(place: Dictionary,view: String,run_on: float) -> bool:
	var g: TrackGraph=world.graph
	var origin: Vector3=wv.coordinate_origin
	var p: Vector3=place.point
	var f: Vector3=g.tangent(place.edge,place.s,1);f.y=0;f=f.normalized()
	var side:=f.cross(Vector3.UP)
	var back: float=float(args.get("back","60"))
	var at:=_along(place.edge,place.s,1,-back+run_on)
	var rail: Vector3=g.position(at.edge,at.s)
	var ahead: Vector3=g.tangent(at.edge,at.s,at.dir)
	var flat:=Vector3(ahead.x,0,ahead.z).normalized()
	lamp_car.global_transform=Transform3D(Basis.looking_at(ahead,Vector3.UP),rail+Vector3.UP*RAIL_TOP-origin+ahead*1.5)
	var eye:=Vector3.ZERO;var target:=Vector3.ZERO
	match view:
		"cab":
			eye=rail+Vector3.UP*(RAIL_TOP+CAB_HEIGHT);target=eye+ahead*50.0-Vector3.UP*1.5
		"headout":
			var right:=flat.cross(Vector3.UP)
			eye=rail+Vector3.UP*(RAIL_TOP+3.6)-right*1.75+flat*.2
			target=eye+flat*40.0-right*1.2-Vector3.UP*2.2
		"headout-back":
			var right:=flat.cross(Vector3.UP)
			eye=rail+Vector3.UP*(RAIL_TOP+3.6)-right*1.75
			target=eye-flat*40.0-right*.8-Vector3.UP*2.0
		"platform":
			eye=p+side*6.0+Vector3.UP*2.4-f*12.0;target=p+f*25.0+Vector3.UP*1.0
		"aerial":
			eye=p+side*45-f*35+Vector3.UP*40;target=p+Vector3.UP*1.5
		"sky":
			eye=rail+Vector3.UP*(RAIL_TOP+CAB_HEIGHT);target=eye+ahead*50.0+Vector3.UP*18.0
		_:
			return false
	cam.global_position=eye-origin
	cam.look_at(target-origin,Vector3.UP)
	return true

func _place(text: String) -> Dictionary:
	var g: TrackGraph=world.graph
	if text.begins_with("edge:"):
		var parts:=text.split(":")
		if parts.size()<3 or not g.edges.has(parts[1]):return {}
		var s: float=g.edges[parts[1]].length*.5 if parts[2]=="mid" else clampf(parts[2].to_float(),0,g.edges[parts[1]].length)
		return {tag="%s_%d" % [parts[1],roundi(s)],point=g.position(parts[1],s),edge=parts[1],s=s}
	if text.begins_with("between:"):
		var pair:=text.trim_prefix("between:").to_upper().split("-")
		if pair.size()!=2:return {}
		var best:="";var longest:=0.0
		for id: String in g.edges:
			if (id.begins_with(pair[0]+"_"+pair[1]+"_") or id.begins_with(pair[1]+"_"+pair[0]+"_")) and g.edges[id].length>longest:longest=g.edges[id].length;best=id
		if best.is_empty():return {}
		return {tag="%s-%s" % [pair[0],pair[1]],point=g.position(best,longest*.5),edge=best,s=longest*.5}
	for st in world.stations:
		if str(st.code)==text.to_upper():
			var road: String=st.platform_tracks[0] if not st.platform_tracks.is_empty() else ""
			if road.is_empty():return {}
			var s: float=g.edges[road].length*.5
			return {tag=text.to_upper(),point=g.position(road,s),edge=road,s=s}
	return {}

func _along(edge: String, s: float, dir: int, metres: float) -> Dictionary:
	var g: TrackGraph=world.graph
	var left:=absf(metres)
	var travel:=dir if metres>=0 else -dir
	for i in 64:
		var room:=absf(g.exit_s(edge,travel)-s)
		var facing:=travel if metres>=0 else -travel
		if left<=room:return {edge=edge,s=s+travel*left,dir=facing}
		left-=room
		var next: Dictionary=g.next(edge,travel)
		if next.is_empty():return {edge=edge,s=g.exit_s(edge,travel),dir=facing}
		edge=next.edge;travel=next.dir;s=g.entry_s(edge,travel)
	return {edge=edge,s=s,dir=travel if metres>=0 else -travel}

static func _clock(text: String) -> float:
	var parts:=text.split(":")
	return parts[0].to_int()*3600.0+(parts[1].to_int()*60.0 if parts.size()>1 else 0.0)
