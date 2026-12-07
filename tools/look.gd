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
##   board#<n>           the n-th yellow speed board on the running lines (cab views face it)
##   between:<A>-<B>     the middle of the running line between stations A and B (codes)
## Options:
##   --views=aerial,low,cab    which pictures (also: wide, top, side, road, cab-far = 450 m back,
##                             cab@<m> = the cab view <m> metres before the place)
##   --time=HH:MM              railway clock (default 12:00; 22:00 for night)
##   --dir=1|-1                which way along the track the cab views face (default 1)
##   --back=<m>                how far before the place the cab view stands (default 60)
##   --gates=closed|open       level-crossing barriers (default closed: a train stands on the crossing)
##   --out=<folder>            where pictures go (default res://.local/look)
##   --gpu                     after each picture, render 120 more frames (vsync off) and print a
##                             LOOKGPU line: GPU and CPU render ms (median, p95), draw calls,
##                             primitives. Draw calls and primitives are exact; the ms are noisy
##                             when other programs use the GPU, so compare back-to-back runs.
##   --aa                      the game's default anti-aliasing (TAA, 2x MSAA, FXAA); without it none
##   --film=<frames>           after each cab picture, drive the camera on along the track and save
##                             every frame (film-<place>-<view>-NNN.png), for things that only show
##                             in motion: shimmer, detail hand-overs. --speed=<m/s> (default 25)
##   --signals                 after each place's pictures, a LOOKSIG line for each signal within 900 m:
##                             how it is sited (docs/signal-siting.md: left, tall, right, gantry,
##                             bracket), where its head stands across (+ left, - right of its road)
##                             and along from the signal, and whether it is built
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
	if not args.has("at"):printerr("LOOK needs --at=<place> (see tools/look.gd)");quit(2);return
	var began:=Time.get_ticks_msec()
	world=preload("res://sim/layouts/kerala_coast.gd").build(true)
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
	NightLights.headlight(lamp_car,0.0,false)
	var streamer:=Streamer.new();streamer.wv=wv;stage.add_child(streamer)
	print("LOOK scenery set up in %d ms" % (Time.get_ticks_msec()-began))
	if args.has("aa"):
		root.use_taa=true;root.msaa_3d=Viewport.MSAA_2X;root.screen_space_aa=Viewport.SCREEN_SPACE_AA_FXAA
	if args.has("gpu"):
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(),true)
	var first:=true
	for place: Dictionary in places:
		if not first:_put_train(stand_in,place)
		for view in views:
			if not _frame(place,view):continue
			await _settle(first)
			first=false
			await RenderingServer.frame_post_draw
			var file:="%s/%s-%s-%s.png" % [out,place.tag,str(args.get("time","12:00")).replace(":",""),view.replace("@","")]
			root.get_texture().get_image().save_png(file)
			print("LOOK %s %s -> %s  (%d ms)" % [place.tag,view,ProjectSettings.globalize_path(file),Time.get_ticks_msec()-began])
			if args.has("gpu"):await _measure("%s %s" % [place.tag,view])
			if args.has("film") and view.begins_with("cab"):await _film(place,view,out)
		if args.has("signals"):_report_signals(place)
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

## Renders 120 frames where the picture was taken and prints what they cost.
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
	print("LOOKGPU %s  gpu %.2f / p95 %.2f ms  cpu %.2f / p95 %.2f ms  draws %d  primitives %d" % [label,
		gpu[gpu.size()/2],gpu[int(gpu.size()*.95)],cpu[cpu.size()/2],cpu[int(cpu.size()*.95)],calls,prims])

## Waits for the scenery around the camera to finish loading.
func _settle(first: bool) -> void:
	var started:=Time.get_ticks_msec()
	for i in 6:await process_frame
	while (wv.loading or wv.has_pending_work()) and Time.get_ticks_msec()-started<(180000 if first else 60000):await process_frame
	for i in 20:await process_frame   # gates swing, fades settle, shadows update

## Resolves --at text into {tag, point (absolute), edge, s, forward, road?}.
func _place(text: String) -> Dictionary:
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
