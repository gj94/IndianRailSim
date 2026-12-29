extends SceneTree
## A quick look at one place on the map, without starting a journey: builds the railway
## and only the scenery streamed around that place (no timetable, trains, dispatcher,
## sound or HUD), points cameras at it and saves pictures. Windowed (it renders).
##
##   <godot> --path . --resolution 1600x900 --script res://tools/look.gd -- --at=<place> [options]
##
## Places (--at, several separated by ";"):
##   lc:<id>             a level crossing from data/terrain/level_crossings.json ("lc:-56193:-140635")
##   lc#<n>              the n-th level crossing in that file (0-based)
##   <CODE>              a station by code (ERS, KTYM, ...)
##   edge:<EDGE>:<s>     a point on a track edge, s metres from its start
##   xz:<x>,<z>          an absolute map position
##   signal:<CODE>#<n>   the n-th nearest signal to a station, of those that face the cab views
##   board#<n>           the n-th yellow speed board on the running lines (cab views face it)
##   between:<A>-<B>     the middle of the running line between stations A and B (codes)
##   off!<place>         the place without the open trackside data (docs/open-trackside-data.md), to
##                       compare in one run; go somewhere far in between, so its tiles are rebuilt:
##                       --at="KPY;TVC;off!KPY;TVC;KPY"
## Options:
##   --views=aerial,low,cab    which pictures (also: wide, top, side, road, cab-far = 450 m back,
##                             cab@<m> = the cab view <m> metres before the place,
##                             coach-l, coach-r = out of a coach window at the place, left or right;
##                             head-l, head-r = head out of a door there, looking ahead along the train)
##   --time=HH:MM              railway clock (default 12:00; 22:00 for night)
##   --lamp=<model>            whose headlight is lit (default wap7), --dim for its dim beam
##   --dir=1|-1                which way along the track the cab views face (default 1)
##   --back=<m>                how far before the place the cab view stands (default 60)
##   --day                     the shipped day's timetable is read first, so that a station no train
##                             calls at is quiet, as in play (game/station_calls.gd); without it
##                             every station has its people
##   --gates=closed|open       level-crossing barriers (default closed: a train stands on the crossing)
##   --out=<folder>            where pictures go (default res://.local/look)
##   --gpu                     after each picture, render 120 more frames (vsync off) and print a
##                             LOOKGPU line: GPU and CPU render ms (median, p95), draw calls,
##                             primitives. Draw calls and primitives are exact; the ms are noisy
##                             when other programs use the GPU, so compare back-to-back runs.
##   --ab=<names>              after each picture, the nodes of these names (GroundMist, WaterRafts,WaterRaftLeaves) shown and
##                             hidden in turn, 12 times 50 frames each: what they cost the card in this very picture
##   --parts                   after each picture, hide one kind of scenery at a time and print what the
##                             picture costs without it: a LOOKPART line for each kind, dearest first
##   --aa                      the game's default anti-aliasing (TAA, 2x MSAA, FXAA); without it none
##   --film=<frames>           after each cab picture, drive the camera on along the track and save
##                             every frame (film-<place>-<view>-NNN.png), for things that only show
##                             in motion: shimmer, detail hand-overs. --speed=<m/s> (default 25)
##   --drive=<seconds>         after each cab picture, drive the camera and the stand-in train on at
##                             --speed (default 25 m/s), streaming as in play, and print a LOOKDRIVE
##                             line: GPU ms, frame ms (median, p95, p99, worst) and memory
##   --signals                 after each place's pictures, a LOOKSIG line for each signal within 900 m:
##                             how it is sited (docs/signal-siting.md: left, tall, right, gantry,
##                             bracket), where its head stands across (+ left, - right of its road)
##                             and along from the signal, and whether it is built
##   --textures                at the end, how much video memory the pictures and the shapes take
##   --stay                    keep the window open after the pictures with a free camera:
##                             right mouse drag looks, WASD moves, Q/E down/up, Shift fast, Esc quits
## Prints one LOOK line per picture with the file it wrote and what stands nearest.
const Budget := preload("res://game/railway_render_budget.gd")
const NightLights := preload("res://game/train_night_lights.gd")
const Gates := preload("res://game/level_crossing_view.gd")
const RAIL_TOP := .5
const CAB_HEIGHT := 3.9   # driver's eye over the rail top on a WAP-7 or MEMU

var wv
var world: RailWorld
var stage: Node3D
var cam: Camera3D
var lamp_car: Node3D
var args := {}

class Streamer extends Node:
	var wv
	func _process(_d: float) -> void:
		if wv!=null:wv.update()

class Fly extends Camera3D:
	var yaw := 0.0
	var pitch := 0.0
	var flying := false
	func aim(eye: Vector3, target: Vector3) -> void:
		var d := (target-eye).normalized()
		position=eye
		yaw=atan2(-d.x,-d.z);pitch=asin(clampf(d.y,-1,1))
		rotation=Vector3(pitch,yaw,0)
	func _unhandled_input(e: InputEvent) -> void:
		if not flying:return
		if e is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
			yaw-=e.relative.x*.004;pitch=clampf(pitch-e.relative.y*.004,-1.5,1.5)
			rotation=Vector3(pitch,yaw,0)
		if e is InputEventKey and e.pressed and e.physical_keycode==KEY_ESCAPE:get_tree().quit()
	func _process(d: float) -> void:
		if not flying:return
		var v := Vector3.ZERO
		if Input.is_physical_key_pressed(KEY_W):v-=basis.z
		if Input.is_physical_key_pressed(KEY_S):v+=basis.z
		if Input.is_physical_key_pressed(KEY_A):v-=basis.x
		if Input.is_physical_key_pressed(KEY_D):v+=basis.x
		if Input.is_physical_key_pressed(KEY_E):v+=Vector3.UP
		if Input.is_physical_key_pressed(KEY_Q):v-=Vector3.UP
		position+=v*d*(120.0 if Input.is_physical_key_pressed(KEY_SHIFT) else 25.0)

func _initialize() -> void:call_deferred("run")

func run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--") and "=" in a:args[a.get_slice("=",0).trim_prefix("--")]=a.substr(a.find("=")+1)
		elif a.begins_with("--"):args[a.trim_prefix("--")]=true
	# Pipelines are made ahead for the project's setting, not the viewport's.
	if args.has("aa"):ProjectSettings.set_setting("rendering/anti_aliasing/quality/msaa_3d",Viewport.MSAA_2X)
	if not args.has("at"):printerr("LOOK needs --at=<place> (see tools/look.gd)");quit(2);return
	# As main.gd: without it every tree is drawn into the bounced light in full (until 24 Dec 2026
	# this tool measured that: 2-3 ms of GPU a frame that the game does not have).
	if not args.has("gi-all"):preload("res://game/gi_participation.gd").install(self)
	var began:=Time.get_ticks_msec()
	world=preload("res://sim/layouts/kerala_coast.gd").build(true)
	if args.has("day"):
		var day: Dictionary=preload("res://sim/service_pack.gd").decode(FileAccess.get_file_as_string("res://art/timetables/kerala-round-the-clock.json"),"kerala_coast")
		if not day.ok:printerr("LOOK the day does not load: ",day.reason);quit(2);return
		world=day.world
		preload("res://game/station_calls.gd").know(world)
	var places:=[]
	for text: String in str(args.at).split(";",false):
		var place:=_place(text.strip_edges())
		if place.is_empty():printerr("LOOK unknown place ",text);quit(2);return
		places.append(place)
	print("LOOK railway built in %d ms" % (Time.get_ticks_msec()-began))
	var out: String=str(args.get("out","res://.local/look"))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	var views: PackedStringArray=str(args.get("views","aerial,low,cab")).split(",",false)
	var clock: float=_clock(str(args.get("time","12:00")))
	world.clock_start=clock-world.time
	# A stand-in train: it gives the scenery its origin and closes (or leaves open) the gates.
	var stand_in:=Train.new("LOOK",20.0)
	stand_in.lifecycle="active"
	world.trains.clear();world.trains[stand_in.id]=stand_in
	_put_train(stand_in,places[0])
	stage=Node3D.new();stage.name="Look";root.add_child(stage)
	wv=preload("res://game/geographic_world.gd").new()
	wv.selected_train=stand_in.id
	wv.build(world,stage)
	cam=Fly.new();cam.far=Budget.VIEW_DISTANCE;cam.fov=60.0
	stage.add_child(cam);cam.make_current()
	lamp_car=Node3D.new();stage.add_child(lamp_car)
	# --lamp=<model>: the headlight stands as high as that vehicle's (headlamp_places.gd).
	var lamp:=NightLights.headlight(lamp_car,0.0,false,[],preload("res://game/headlamp_places.gd").at(str(args.get("lamp","wap7")),false,20.0)[0])
	if args.has("dim"):NightLights.set_mode(lamp,1);lamp.set_meta("beam_mode",1)
	var streamer:=Streamer.new();streamer.wv=wv;stage.add_child(streamer)
	print("LOOK scenery set up in %d ms" % (Time.get_ticks_msec()-began))
	if args.has("aa"):
		root.use_taa=true;root.msaa_3d=Viewport.MSAA_2X;root.screen_space_aa=Viewport.SCREEN_SPACE_AA_FXAA
		preload("res://game/scenery_lod.gd").set_distance(1.0,1.0) # tells the shaders that a temporal one runs: their patterns then move
	if args.has("gpu") or args.has("ab"):
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(),true)
	var first:=true
	for place: Dictionary in places:
		var Open:=preload("res://game/open_trackside.gd")
		if str(args.at).contains("off!") and Open.enabled==str(place.tag).begins_with("off-"):
			Open.enabled=not Open.enabled
			for id: String in wv._warm.keys():wv._remove(id) # hidden tiles built the other way
		if not first:_put_train(stand_in,place)
		for view in views:
			if not _frame(place,view):continue
			await _settle(first)
			first=false
			await RenderingServer.frame_post_draw
			var file:="%s/%s-%s-%s.png" % [out,place.tag,str(args.get("time","12:00")).replace(":",""),view.replace("@","")]
			root.get_texture().get_image().save_png(file)
			print("LOOK %s %s -> %s  (%d ms)" % [place.tag,view,ProjectSettings.globalize_path(file),Time.get_ticks_msec()-began])
			if args.has("ab"):await _ab("%s %s" % [place.tag,view])
			if args.has("gpu"):await _measure("%s %s" % [place.tag,view])
			if args.has("parts"):await _parts("%s %s" % [place.tag,view])
			if args.has("stages"):await _stages("%s %s" % [place.tag,view])
			if args.has("drive") and view.begins_with("cab"):await _drive(place,stand_in)
			if args.has("film") and view.begins_with("cab"):await _film(place,view,out)
		if args.has("signals"):_report_signals(place)
	if args.has("textures"): # what lies in the video memory, the largest first
		print("LOOKMEM textures %.0f MB, buffers %.0f MB, all %.0f MB" % [RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED)/1048576.0,RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_BUFFER_MEM_USED)/1048576.0,RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)/1048576.0])
	if args.has("stay"):
		cam.flying=true
		print("LOOK staying: right drag looks, WASD/QE moves, Shift fast, Esc quits")
		return
	quit()

## --signals: every signal within 900 m of the place, whether its post is built and where its
## head stands against where the railway has the signal (7 Dec 2026: Turavur's S3 was missing).
func _report_signals(place: Dictionary) -> void:
	var g: TrackGraph=world.graph
	var at: Vector3=g.position(place.edge,place.s)
	var origin: Vector3=wv.coordinate_origin
	for sid: String in world.signals:
		var sig: Dictionary=world.signals[sid]
		var p: Vector3=g.position(sig.edge,sig.s)
		if p.distance_to(at)>900.0:continue
		var lamps=wv.signal_lamps.get(sid)
		if lamps==null or lamps.is_empty() or not is_instance_valid(lamps[0]) or not lamps[0].is_inside_tree():
			print("LOOKSIG %-22s NOT BUILT (signal at %s)" % [sid,p]);continue
		var head: Vector3=(lamps[0] as Node3D).global_position+origin
		var flat:=Vector2(head.x-p.x,head.z-p.z)
		var fwd: Vector3=g.tangent(sig.edge,sig.s,sig.dir)
		var along:=flat.dot(Vector2(fwd.x,fwd.z).normalized())
		var left:=Vector3.UP.cross(fwd).normalized()
		var kind: String=str(wv._signal_place(sid).get("kind","?"))
		print("LOOKSIG %-22s %-7s head %+.1f m across, %+.1f m along from the signal, %.1f m up, visible %s, head at xz:%.0f,%.0f" % [sid,kind,flat.dot(Vector2(left.x,left.z)),along,head.y-p.y,(lamps[0] as Node3D).is_visible_in_tree(),head.x,head.z])

## Drives the cab camera on from where the picture was taken, one sixtieth of a
## second of travel per frame, and saves every frame.
func _film(place: Dictionary, view: String, out: String) -> void:
	var g: TrackGraph=world.graph
	var dir: int=int(place.get("dir",int(str(args.get("dir","1")).to_int())))
	var back: float=450.0 if view=="cab-far" else (view.trim_prefix("cab@").to_float() if view.begins_with("cab@") else float(args.get("back","60")))
	var speed: float=float(args.get("speed","25"))
	var origin: Vector3=wv.coordinate_origin
	for i in int(args.film):
		var at:=_along(place.edge,place.s,dir,-back+speed*float(i+1)/60.0)
		var rail: Vector3=g.position(at.edge,at.s)
		var ahead: Vector3=g.tangent(at.edge,at.s,at.dir)
		var eye:=rail+Vector3.UP*(RAIL_TOP+CAB_HEIGHT)
		cam.aim(eye-origin,eye+ahead*50.0-Vector3.UP*1.5-origin)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/film-%s-%s-%03d.png" % [out,place.tag,view.replace("@",""),i])
	print("LOOK film %s %s: %d frames at %.0f m/s" % [place.tag,view,int(args.film),speed])

func _drive(place: Dictionary, t: Train) -> void:
	var g: TrackGraph=world.graph
	var dir: int=int(place.get("dir",int(str(args.get("dir","1")).to_int())))
	var speed: float=float(args.get("speed","25"));var seconds:=float(args.drive)
	var rid:=root.get_viewport_rid()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	RenderingServer.viewport_set_measure_render_time(rid,true)
	var gpu:=[];var frames:=[];var began:=Time.get_ticks_usec();var last:=began
	var slow:=[];var stream:=[];wv.collect_parts=true
	var trace: FileAccess=null
	if args.has("trace"):trace=_trace_open(place.tag)
	while (Time.get_ticks_usec()-began)*1e-6<seconds:
		var at:=_along(place.edge,place.s,dir,speed*(Time.get_ticks_usec()-began)*1e-6)
		world.place_train(t,at.edge,at.s,at.dir)
		var origin: Vector3=wv.coordinate_origin
		var eye: Vector3=g.position(at.edge,at.s)+Vector3.UP*(RAIL_TOP+CAB_HEIGHT)
		cam.aim(eye-origin,eye+g.tangent(at.edge,at.s,at.dir)*50.0-Vector3.UP*1.5-origin)
		await RenderingServer.frame_post_draw
		var now:=Time.get_ticks_usec()
		frames.append((now-last)*.001);last=now
		stream.append(wv.last_stream_ms)
		if trace!=null:_trace_row(trace,(now-began)*1e-6,frames[-1],rid)
		if frames[-1]>22.0:
			var parts: Dictionary=wv.last_parts.duplicate();var names:=parts.keys()
			names.sort_custom(func(a,b):return parts[a]>parts[b])
			slow.append([frames[-1],"%.1f ms at %.1f s: world update %.1f ms, render thread %.1f ms, gpu %.1f ms %s" % [frames[-1],(now-began)*1e-6,wv.last_stream_ms,
				RenderingServer.viewport_get_measured_render_time_cpu(rid),RenderingServer.viewport_get_measured_render_time_gpu(rid),
				names.slice(0,4).map(func(n):return "%s %.1f" % [n,parts[n]])]])
		gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
	var order:=frames.duplicate();order.sort();gpu.sort();stream.sort()
	slow.sort_custom(func(a,b):return a[0]>b[0])
	for row in slow.slice(0,8):print("LOOKSLOW %s %s" % [place.tag,row[1]])
	print("LOOKSLOW %s world update: median %.2f, p99 %.2f, worst %.1f ms" % [place.tag,stream[stream.size()/2],stream[int(stream.size()*.99)],stream[-1]])
	var over:=frames.filter(func(ms):return ms>25.0).size()
	if trace!=null:print("LOOKJOBS ",preload("res://game/own_thread.gd").longest)
	print("LOOKDRIVE %s %.0f s at %.0f m/s: gpu %.2f / p95 %.2f  frame %.2f / p95 %.2f / p99 %.2f / worst %.1f ms, %d of %d frames over 25 ms, static %d MB, video %d MB" % [place.tag,seconds,speed,
		gpu[gpu.size()/2],gpu[int(gpu.size()*.95)],order[order.size()/2],order[int(order.size()*.95)],order[int(order.size()*.99)],order[-1],over,order.size(),
		int(OS.get_static_memory_usage()/1048576.0),int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)/1048576.0)])

## --trace: one row a frame in .local/trace/<place>.csv: where the wall time went on both threads
## (run with `--render-thread separate`, as the packaged game draws), and what streamed in.
## The render thread's stamps are taken on that thread, so nothing here makes one wait for the other:
## `commands` is what the main thread and the builders had asked of the renderer (meshes, instances),
## `drawn` the drawing itself, `between` from there to the next frame's first command.
var _tr_no:=0
var _rt:={};var _rt_lock:=Mutex.new();var _tr:={}
func _rt_stamp(name: String) -> void:
	var now:=Time.get_ticks_usec()
	_rt_lock.lock()
	if name=="first":
		_rt.last={commands=_rt.get("before",now)-_rt.get("first",now),drawn=_rt.get("after",now)-_rt.get("before",now),between=now-_rt.get("after",now)}
		_rt.pipes=[]
		for i in 5:_rt.pipes.append(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_CANVAS+i))
		_rt.memory=RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)
		_rt.objects=RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	_rt[name]=now
	_rt_lock.unlock()
func _trace_open(tag: String) -> FileAccess:
	DirAccess.make_dir_recursive_absolute("res://.local/trace")
	var fresh:=_tr.is_empty()
	_tr={pre=0,process=0,pipes=[0,0,0,0,0],ids={},upload=0,nodes=0,video=0}
	if fresh:
		process_frame.connect(func():
			_tr.process=Time.get_ticks_usec()
			RenderingServer.call_on_render_thread(_rt_stamp.bind("first")))
		RenderingServer.frame_pre_draw.connect(func():
			_tr.pre=Time.get_ticks_usec()
			RenderingServer.call_on_render_thread(_rt_stamp.bind("before")))
		RenderingServer.frame_post_draw.connect(func():RenderingServer.call_on_render_thread(_rt_stamp.bind("after")))
	_tr_no+=1
	var f:=FileAccess.open("res://.local/trace/%d-%s.csv" % [_tr_no,tag],FileAccess.WRITE)
	f.store_line("t,frame,process,draw,world,commands,drawn,between,gpu,canvas,mesh,surface,drawp,special,upload_kb,video_kb,nodes,draws,building,activating,arrived,pool")
	return f
## Jobs of ours open in the engine's shared pool: with a separate render thread the drawing is itself
## a job there, and while it waits for a frame it may take one of these up.
func _pool_jobs() -> String:
	var open:=[]
	if wv.horizon!=null and wv.horizon._job>=0:open.append("horizon")
	if wv._underpass_task>=0:open.append("underpass")
	if wv._signal_sides_task>=0:open.append("signals")
	if wv.yards!=null and wv.yards.yards.any(func(y):return y.task>=0):open.append("yard")
	if wv.road_traffic!=null:
		if wv.road_traffic._step>=0:open.append("traffic")
		if not wv.road_traffic._builds.is_empty():open.append("lanes%d" % wv.road_traffic._builds.size())
	return " ".join(open)
func _trace_row(f: FileAccess,t: float,ms: float,rid: RID) -> void:
	var now:=Time.get_ticks_usec()
	_rt_lock.lock();var r: Dictionary=_rt.duplicate(true);_rt_lock.unlock()
	var last: Dictionary=r.get("last",{commands=0,drawn=0,between=0})
	var pipes: Array=r.get("pipes",[0,0,0,0,0]);var made:=[]
	for i in 5:made.append(str(int(pipes[i])-int(_tr.pipes[i])))
	_tr.pipes=pipes
	var Pacer:=preload("res://game/upload_pacer.gd")
	var building:=[]
	for w in wv.workers:
		if not w.runner.job.is_empty():building.append(w.runner.job.id)
	var arrived:=[]
	for id in wv.loaded:
		if not _tr.ids.has(id):arrived.append(id);_tr.ids[id]=true
	var nodes:=int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	f.store_line("%.3f,%.2f,%.2f,%.2f,%.2f,%.2f,%.2f,%.2f,%.2f,%s,%d,%d,%d,%d,%s,%s,%s,%s" % [t,ms,(_tr.pre-_tr.process)*.001,(now-_tr.pre)*.001,wv.last_stream_ms,
		last.commands*.001,last.drawn*.001,last.between*.001,RenderingServer.viewport_get_measured_render_time_gpu(rid),",".join(made),
		(Pacer.bytes_total-_tr.upload)/1024,(int(r.get("memory",0))-_tr.video)/1024,nodes-_tr.nodes,int(r.get("objects",0))," ".join(building)," ".join(wv._activating.keys())," ".join(arrived),_pool_jobs()])
	_tr.upload=Pacer.bytes_total;_tr.video=int(r.get("memory",0));_tr.nodes=nodes

func _parts(label: String) -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(),true)
	var kinds:={}
	for id in wv.loaded:
		for node in wv.loaded[id].node.get_children():
			if not node is GeometryInstance3D or not node.visible:continue
			var role:="shadow " if node.get_meta("scenery_shadow",false) else ("card " if node.get_meta("impostor",false) else "")
			var kind: String=role+str(node.get_meta("scenery_kind",str(node.name).lstrip("@").split("@")[0].rstrip("0123456789_")))
			if not kinds.has(kind):kinds[kind]=[]
			kinds[kind].append(node)
	var whole: Array=await _cost(80)
	print("LOOKPART %s: everything %.2f ms, %d primitives" % [label,whole[0],whole[1]])
	var rows:=[];var began:=Time.get_ticks_msec()
	for kind: String in kinds:
		var drawn:=0
		for node in kinds[kind]:node.visible=false
		var without: Array=await _cost(14)
		for node in kinds[kind]:node.visible=true
		drawn=int(whole[1])-int(without[1])
		if Time.get_ticks_msec()-began>110000:print("LOOKPART   stopped at ",kind);break
		if drawn>2000 or whole[0]-without[0]>.15:rows.append([whole[0]-without[0],kind,drawn,kinds[kind].size()])
	rows.sort_custom(func(a,b):return a[0]>b[0])
	print("LOOKPART   %d kinds" % kinds.size())
	for row in rows.slice(0,40):print("LOOKPART   %+.2f ms  %-42s %d primitives, %d nodes" % row)

## --stages: what each class of scenery and each stage of the drawing costs in this view: switched off
## and on again five times over, the middle of the five differences.
func _stages(label: String) -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(),true)
	var Gi:=preload("res://game/gi_participation.gd")
	var sets:={"tree models":[],"tree shadows":[],"tree billboards":[],"houses":[],"all of these":[]}
	for id in wv.loaded:
		for node in wv.loaded[id].node.get_children():
			if not node is GeometryInstance3D or not node.visible:continue
			var kind:=str(node.get_meta("scenery_kind",str(node.name))).to_lower();var name:=""
			if node.get_meta("scenery_shadow",false):name="tree shadows"
			elif "architecture" in kind or "bld_" in kind or "house" in kind or "shop" in kind or "forecourt" in kind:name="houses"
			elif Gi.VEGETATION.any(func(t):return t in kind) and not ("grass" in kind or "verge" in kind):name="tree billboards" if node.get_meta("impostor",false) else "tree models"
			if not name.is_empty():sets[name].append(node);sets["all of these"].append(node)
	var env: Environment=root.get_camera_3d().environment if root.get_camera_3d().environment!=null else root.world_3d.environment
	var sun: DirectionalLight3D=null
	for light in root.find_children("*","DirectionalLight3D",true,false):
		if light.visible and light.shadow_enabled:sun=light
	var jobs:=[]
	for name in sets:jobs.append(["%s (%d)" % [name,sets[name].size()],func(on: bool):
		for n in sets[name]:n.visible=on])
	# Where the trees' own time goes: their distance levels, their material, their casters by distance.
	var bands:={}
	for n in sets["tree models"]:
		var band:="tree models from %3d m" % int(n.visibility_range_begin)
		bands.get_or_add(band,[]).append(n)
	for n in sets["tree shadows"]:
		var band:="tree shadows from %3d m" % int(n.visibility_range_begin)
		bands.get_or_add(band,[]).append(n)
	for band in bands:jobs.append([band,func(on: bool):
		for n in bands[band]:n.visible=on])
	# What the near models would cost as the next level down, and by kind.
	var nearest:=[];var next:={};var by_kind:={}
	for n in sets["tree models"]:
		var kind:=str(n.get_meta("scenery_kind",""))
		if n.visibility_range_begin==0.0 and n.visibility_range_end<60.0:nearest.append(n)
		elif n.visibility_range_begin>0.0 and n.visibility_range_begin<60.0:next[n]=n.visibility_range_begin
		if n.visibility_range_begin==0.0:by_kind.get_or_add("near "+kind,[]).append(n)
	jobs.append(["the next level for the near one",func(on: bool):
		for n in nearest:n.visible=on
		for n in next:n.visibility_range_begin=next[n] if on else 0.0])
	for name in by_kind:jobs.append([name,func(on: bool):
		for n in by_kind[name]:n.visible=on])
	var plain:=StandardMaterial3D.new();plain.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	plain.albedo_color=Color(.1,.2,.05);plain.cull_mode=BaseMaterial3D.CULL_DISABLED
	jobs.append(["tree models drawn plain",func(on: bool):
		for n in sets["tree models"]:n.material_override=null if on else plain])
	jobs.append(["half the pixels each way",func(on: bool):root.scaling_3d_scale=1.0 if on else .5])
	var msaa:=root.msaa_3d
	jobs.append(["antialiasing (MSAA, to none)",func(on: bool):root.msaa_3d=msaa if on else Viewport.MSAA_DISABLED])
	jobs.append(["antialiasing (MSAA to 4x)",func(on: bool):root.msaa_3d=msaa if on else Viewport.MSAA_4X])
	if sun!=null:jobs.append(["sun's shadow maps",func(on: bool):sun.shadow_enabled=on])
	for key in ["ssao_enabled","ssil_enabled","sdfgi_enabled","volumetric_fog_enabled","ssr_enabled","glow_enabled"]:
		if env.get(key):jobs.append([key.trim_suffix("_enabled"),func(on: bool):env.set(key,on)])
	var whole: Array=await _cost(80)
	print("LOOKSTAGE %s: everything %.2f ms, msaa %d, %d primitives, %d draws" % [label,whole[0],msaa,whole[1],RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)])
	for name in ["houses","houses' fine parts"]:
		var casting: Array=sets["houses"].filter(func(n):return n.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_ON and (name=="houses" or "detail" in str(n.name).to_lower()))
		jobs.append(["shadows of the %s (%d)" % [name,casting.size()],func(on: bool):
			for n in casting:n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON if on else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF])
	var only:=str(args.get("stages",""))
	if only=="true":only=""
	for job in jobs:
		if not only.is_empty() and not only in str(job[0]):continue
		var gains:=[];var triangles:=0
		for i in 5:
			var before: Array=await _cost(16)
			job[1].call(false)
			for k in 6:await process_frame
			var without: Array=await _cost(16)
			job[1].call(true)
			for k in 6:await process_frame
			gains.append(before[0]-without[0]);triangles=int(before[1])-int(without[1])
		gains.sort()
		print("LOOKSTAGE   %+.2f ms  %-32s %d primitives" % [gains[2],job[0],triangles])

func _cost(count: int) -> Array:
	var gpu:=[];var prims:=0
	for i in count+6:
		await RenderingServer.frame_post_draw
		if i<6:continue
		gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid()))
		prims=RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	gpu.sort()
	return [gpu[gpu.size()/2],prims]

## Renders 120 frames where the picture was taken and prints what they cost.
func _ab(label: String) -> void:
	var nodes:=[]
	for name in str(args.ab).split(","):nodes.append_array(root.find_children(name+"*","GeometryInstance3D",true,false))
	var was:=[];for node in nodes:was.append(node.visible)
	var shown:=[];var hidden:=[];var rid:=root.get_viewport_rid()
	for node in nodes:node.set_process(false)
	for turn in 24:
		for i in nodes.size():nodes[i].visible=was[i] and turn%2==0
		for i in 50:
			await RenderingServer.frame_post_draw
			if i>=10:(shown if turn%2==0 else hidden).append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
	for i in nodes.size():nodes[i].visible=was[i];nodes[i].set_process(true)
	shown.sort();hidden.sort();var m: int=shown.size()/2
	print("LOOKAB %s %s: %d nodes, shown %.3f ms, hidden %.3f ms, so %+.3f ms at the median" % [label,args.ab,was.count(true),shown[m],hidden[m],shown[m]-hidden[m]])

func _measure(label: String) -> void:
	var rid:=root.get_viewport_rid()
	var gpu:=[];var cpu:=[];var calls:=0;var prims:=0
	for i in 140:
		await RenderingServer.frame_post_draw
		if i<20:continue
		gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
		cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(rid))
		calls=RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		prims=RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	gpu.sort();cpu.sort()
	print("LOOKGPU %s  gpu %.2f / p95 %.2f ms  cpu %.2f / p95 %.2f ms  draws %d  primitives %d  porch lamps lit %d of %d" % [label,
		gpu[gpu.size()/2],gpu[int(gpu.size()*.95)],cpu[cpu.size()/2],cpu[int(cpu.size()*.95)],calls,prims,wv.residential_lights.active_lights,wv.residential_lights.visible_fixtures])

## Waits for the scenery around the camera to finish loading.
func _settle(first: bool) -> void:
	var started:=Time.get_ticks_msec()
	for i in 6:await process_frame
	while (wv.loading or wv.has_pending_work()) and Time.get_ticks_msec()-started<(180000 if first else 60000):await process_frame
	for i in 20:await process_frame   # gates swing, fades settle, shadows update

## Resolves --at text into {tag, point (absolute), edge, s, forward, road?}.
func _place(text: String) -> Dictionary:
	if text.begins_with("off!"):
		var plain:=_place(text.trim_prefix("off!"))
		if not plain.is_empty():plain.tag="off-"+str(plain.tag)
		return plain
	var g: TrackGraph=world.graph
	if text.begins_with("lc:") or text.begins_with("lc#"):
		var all:=Gates.jobs().filter(func(j):return j.item=="level_crossing")
		var job: Dictionary={}
		if text.begins_with("lc#"):
			var n:=text.trim_prefix("lc#").to_int()
			if n>=0 and n<all.size():job=all[n]
		else:
			for j in all:
				if j.id==text:job=j;break
		if job.is_empty():return {}
		var near:=_nearest(job.point)
		return {tag=text.replace(":","_").replace("#","_"),point=job.point,edge=near.edge,s=near.s,road=Vector3(job.road.x,0,job.road.y)}
	if text.begins_with("sid:"): # sid:<id>: that signal, as the train it is for comes to it
		var one: Dictionary=world.signals.get(text.trim_prefix("sid:"),{})
		if one.is_empty():return {}
		return {tag=text.replace(":","_").replace("#","_"),point=g.position(one.edge,one.s),edge=one.edge,s=one.s,dir=int(one.get("dir",1))}
	if text.begins_with("signal:"):
		# signal:<CODE>#<n>: the n-th nearest signal to a station that faces trains running along the edge.
		var station:=_place(text.trim_prefix("signal:").get_slice("#",0))
		if station.is_empty():return {}
		var found:=[]
		for sid: String in world.signals:
			var sig: Dictionary=world.signals[sid]
			if int(sig.dir)==1:found.append([g.position(sig.edge,sig.s).distance_squared_to(station.point),sid])
		found.sort()
		var chosen: Dictionary=world.signals[found[mini(text.get_slice("#",1).to_int(),found.size()-1)][1]]
		return {tag=text.replace(":","_").replace("#","_"),point=g.position(chosen.edge,chosen.s),edge=chosen.edge,s=chosen.s}
	if text.begins_with("board#"):
		var View:=preload("res://game/track_speed_board_view.gd")
		var codes:={}
		for st in world.stations:codes[str(st.code)]=true
		var boards:=preload("res://sim/track_speed_boards.gd").build(world).filter(func(b):
			return b.kind=="speed" and View.running_line(str(b.source),codes) and View.running_line(str(b.edge),codes))
		var n:=text.trim_prefix("board#").to_int()
		if n<0 or n>=boards.size():return {}
		var b: Dictionary=boards[n]
		print("LOOK board#%d of %d: %d km/h on %s at %.0f m" % [n,boards.size(),roundi(b.limit*3.6),b.edge,b.s])
		return {tag="board_%d" % n,point=g.position(b.edge,b.s),edge=b.edge,s=b.s,dir=int(b.dir)}
	if text.begins_with("between:"):
		var pair:=text.trim_prefix("between:").to_upper().split("-")
		if pair.size()!=2:return {}
		var best:="";var longest:=0.0
		for id: String in g.edges:
			if (id.begins_with(pair[0]+"_"+pair[1]+"_") or id.begins_with(pair[1]+"_"+pair[0]+"_")) and g.edges[id].length>longest:longest=g.edges[id].length;best=id
		if best.is_empty():return {}
		return {tag="%s-%s" % [pair[0],pair[1]],point=g.position(best,longest*.5),edge=best,s=longest*.5}
	if text.begins_with("edge:"):
		var parts:=text.split(":")
		if parts.size()<3 or not g.edges.has(parts[1]):return {}
		var s: float=g.edges[parts[1]].length*.5 if parts[2]=="mid" else clampf(parts[2].to_float(),0,g.edges[parts[1]].length)
		return {tag="%s_%d" % [parts[1],roundi(s)],point=g.position(parts[1],s),edge=parts[1],s=s}
	if text.begins_with("xz:"):
		var xz:=text.trim_prefix("xz:").split(",")
		var p:=Vector3(xz[0].to_float(),0,xz[1].to_float())
		var near:=_nearest(p)
		p.y=g.position(near.edge,near.s).y
		return {tag="xz_%d_%d" % [roundi(p.x),roundi(p.z)],point=p,edge=near.edge,s=near.s}
	for st in world.stations:
		if str(st.code)==text.to_upper():
			var road: String=st.platform_tracks[0] if not st.platform_tracks.is_empty() else ""
			if road.is_empty():return {}
			var s: float=g.edges[road].length*.5
			return {tag=text.to_upper(),point=g.position(road,s),edge=road,s=s}
	return {}

## The nearest point on any track to `p` (plan distance).
func _nearest(p: Vector3) -> Dictionary:
	var g: TrackGraph=world.graph
	var best:=INF;var edge:="";var s:=0.0
	var q:=Vector2(p.x,p.z)
	for id: String in g.edges:
		var e: Dictionary=g.edges[id]
		var pts: PackedVector3Array=e.points
		for i in range(1,pts.size()):
			var a:=Vector2(pts[i-1].x,pts[i-1].z);var b:=Vector2(pts[i].x,pts[i].z)
			var c:=Geometry2D.get_closest_point_to_segment(q,a,b)
			var d:=q.distance_squared_to(c)
			if d<best:
				best=d;edge=id
				var t:=0.0 if a.distance_squared_to(b)<.0001 else a.distance_to(c)/a.distance_to(b)
				s=lerpf(e.cum[i-1],e.cum[i],t)
	return {edge=edge,s=s,metres=sqrt(best)}

## A point `metres` along the track from (edge, s) in direction dir, following the points as set.
func _along(edge: String, s: float, dir: int, metres: float) -> Dictionary:
	var g: TrackGraph=world.graph
	var left:=metres
	var travel:=dir if metres>=0 else -dir
	left=absf(left)
	for i in 64:
		var room:=absf(g.exit_s(edge,travel)-s)
		# dir: the way the original direction faces on the edge reached.
		var facing:=travel if metres>=0 else -travel
		if left<=room:return {edge=edge,s=s+travel*left,dir=facing}
		left-=room
		var next: Dictionary=g.next(edge,travel)
		if next.is_empty():return {edge=edge,s=g.exit_s(edge,travel),dir=facing}
		edge=next.edge;travel=next.dir;s=g.entry_s(edge,travel)
	return {edge=edge,s=s,dir=travel if metres>=0 else -travel}

func _put_train(t: Train, place: Dictionary) -> void:
	var dir: int=int(place.get("dir",int(str(args.get("dir","1")).to_int())))
	var closed: bool=str(args.get("gates","closed"))!="open"
	# Closed: standing just past the crossing. Open: standing still short of it.
	var at:=_along(place.edge,place.s,dir,5.0 if closed else -40.0)
	world.place_train(t,at.edge,at.s,at.dir)
	t.speed=0.0

## Places the camera for one view; false when the view does not apply.
func _frame(place: Dictionary, view: String) -> bool:
	var g: TrackGraph=world.graph
	var origin: Vector3=wv.coordinate_origin
	var p: Vector3=place.point
	var dir: int=int(place.get("dir",int(str(args.get("dir","1")).to_int())))
	var f: Vector3=g.tangent(place.edge,place.s,dir);f.y=0;f=f.normalized()
	var side:=f.cross(Vector3.UP)
	var ground: float=wv.geo.ground_at(p.x,p.z) if wv.geo!=null else p.y
	lamp_car.visible=false
	var eye:=Vector3.ZERO;var target:=p+Vector3.UP*1.5
	var back_from: float=-1.0
	if view.begins_with("cab@"):back_from=view.trim_prefix("cab@").to_float();view="cab"
	match view:
		"aerial":eye=p+side*45-f*35+Vector3.UP*40
		"wide":eye=p+side*220-f*160+Vector3.UP*130
		"top":eye=p+Vector3.UP*90-f*4;target=p
		"side":eye=p+side*30+Vector3.UP*4
		"low":eye=p+side*9-f*28;eye.y=_ground(eye)+1.7
		"coach-l","coach-r":
			# A seated passenger's eye at the window, looking out and a little ahead.
			var left_or_right:=-1.0 if view=="coach-l" else 1.0
			eye=g.position(place.edge,place.s)+Vector3.UP*(RAIL_TOP+2.45)+side*left_or_right*1.45
			target=eye+side*left_or_right*10.0+f*4.0-Vector3.UP*.35
		"head-l","head-r":
			var out_side:=-1.0 if view=="head-l" else 1.0
			eye=g.position(place.edge,place.s)+Vector3.UP*(RAIL_TOP+2.75)+side*out_side*1.95
			target=eye+f*10.0+side*out_side*3.6-Vector3.UP*.7
		"road":
			if not place.has("road"):return false
			var r: Vector3=place.road
			eye=p+r*32+side*.1;eye.y=_ground(eye)+1.6;target=p+Vector3.UP*1.2
		"cab","cab-far":
			var back: float=(back_from if back_from>=0.0 else float(args.get("back","60"))) if view=="cab" else 450.0
			var at:=_along(place.edge,place.s,dir,-back)
			var rail: Vector3=g.position(at.edge,at.s)
			var ahead: Vector3=g.tangent(at.edge,at.s,at.dir)
			eye=rail+Vector3.UP*(RAIL_TOP+CAB_HEIGHT)
			target=eye+ahead*50.0-Vector3.UP*1.5
			var to:=p-rail;to.y=0
			print("LOOK cab on %s at %.0f m, %.0f m from the place, facing it: %s" % [at.edge,at.s,to.length(),to.dot(ahead)>0])
			# The headlight sits on the loco's nose, just ahead of the driver.
			lamp_car.visible=true
			# The headlight's own offset (2.25 m) is over the loco body's origin at the rail top.
			lamp_car.global_transform=Transform3D(Basis.looking_at(ahead,Vector3.UP),rail+Vector3.UP*RAIL_TOP-origin+ahead*1.5)
		_:
			printerr("LOOK unknown view ",view);return false
	cam.aim(eye-origin,target-origin)
	return true

## Ground under a camera position (so road and low views never stand inside a cutting side).
func _ground(at: Vector3) -> float:
	return maxf(wv.geo.ground_at(at.x,at.z) if wv.geo!=null else at.y,at.y-8.0)

static func _clock(text: String) -> float:
	var parts:=text.split(":")
	return parts[0].to_int()*3600.0+(parts[1].to_int()*60.0 if parts.size()>1 else 0.0)
