extends "res://tools/weather_look.gd"
## A train going past (or stopping at) a station in the rain, filmed from where people stand
## (docs/wet-weather.md "A train goes past in the rain"): the railway, the scenery and the weather
## as tools/weather_look.gd builds them, with one real train (its own model and wheels) driven
## along its road. Windowed.
##
##   <godot> --path . --resolution 1600x900 --script res://tools/film_passing.gd -- --at=<station> [options]
##
## --at=lc#<n> | edge:<EDGE>:<s>   a level crossing (as tools/look.gd counts them) or a bridge, with the
##                       cameras gate (a person waiting on the road), gate-low, below (on the
##                       bank or the water beside a bridge), below-far, deck (level with a bridge's rails)
##                       (--side=-1: from the other side of the line; --off=<m>: that far from it)
## --train=<stock>       sim/stock/ported_stock.gd CHOICES (default vb16)
## --speed=<m/s>         running through (default 33 = 119 km/h)
## --stop                it brakes at 0.8 m/s2 to stand with its nose 60 m past the camera
## --time=HH:MM, --levels=stormy[,heavy]   as weather_look
## --views=a,b,...       cameras: edge (2 m from the coping, looking at the coming train),
##                       across (6 m back, square to the track), away (4 m back, looking after it),
##                       along (12 m back at the platform's far end), bridge (7.5 m up over the
##                       road), opposite (from a coach on the next road), roofed (under the shed,
##                       2.5 m from the edge), floor (low over the coping: puddles), eave (looking
##                       up along the eave), headout (from a coach door, forwards), headout-back,
##                       cab-rear (nothing: the tail seen from the track behind it), low
## --along=<m>|open           the camera's place along the platform from its middle (default 0)
## --shots=t1,t2,...     seconds after the nose passes the camera (default -0.6,0,0.4,1,3,7,9,12,18)
##                       (the train is 400 m long: at 33 m/s its tail passes 12 s after its nose)
## --burst=<n>           n successive frames at each of these times instead of one
## --preset=<name>        the game's graphics preset; --meet[=<s>] a second train the other way;
## --walk=<m>, --env=a=b, --gi=off: what the light does (see _levels)
## --cell=<px>           width of a frame in the contact sheet (default 640)
## --aa                  the game's anti-aliasing; --gpu: GPU ms, with the work here on and off in turn
## --out=<folder>, --tag=<text>
## Contact sheets: <out>/<tag>-<view>-<time>-<level>.png, three frames a row in the order of --shots.
const Motion := preload("res://game/train_motion.gd")
const Stock := preload("res://sim/stock/ported_stock.gd")
const Bands := preload("res://game/station_platform_bands.gd")
const EYE := 1.62
var train: Train
var view
var motion
var face: Dictionary
var cam_s := 0.0
var travelled := 0.0
var run_speed := 33.0
var start_path: Array
var start_s := 0.0
const LEAD := 260.0

class Player extends Stand:
	var train_views := {}
	var graphics_options = null
	var passenger_crowd = null
	var cars := []

func run() -> void:
	print("FILM pid %d" % OS.get_process_id())
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--") and "=" in a:args[a.get_slice("=",0).trim_prefix("--")]=a.substr(a.find("=")+1)
		elif a.begins_with("--"):args[a.trim_prefix("--")]=true
	world=preload("res://sim/layouts/kerala_coast.gd").build(true)
	var station: Dictionary={}
	for st in world.stations:
		if str(st.code)==str(args.get("at","SRTL")).to_upper():station=st
	if str(args.get("at","")).begins_with("lc#") or str(args.get("at","")).begins_with("edge:"):face=_open_line(str(args.at))
	else:for f in Bands.faces(station):
		if Bands.usable(f) and (not args.has("road") or str(f.edge)==str(args.road)):face=f;break
	if face.is_empty():printerr("FILM no platform at ",args.get("at"));quit(2);return
	var g: TrackGraph=world.graph
	cam_s=clampf(float(face.get("s",g.edges[face.edge].length*.5))+float(args.get("along","0")),0.0,g.edges[face.edge].length)
	if str(args.get("along",""))=="open":
		# By somebody waiting out in the rain (the umbrellas).
		const Umbrellas:=preload("res://game/weather_umbrellas.gd")
		for item in Umbrellas.Plan.plan(g,station).get(face.edge,[]):
			var lateral: float=2.02+float(face.platform_width)*.5+float(item.across)
			if absi(hash(str(station.code)+str(face.edge)))>=0 and not item.get("seated",false) and not Umbrellas.covered(g,station,face.edge,item.s,lateral):
				cam_s=item.s+1.0
				print("FILM somebody in the open at %.0f m"%item.s);break

	print("FILM %s road %s, %.0f m, platform side %s width %.1f island %s" % [args.get("at","SRTL"),face.edge,g.edges[face.edge].length,face.platform_side,face.platform_width,face.island])
	var out: String=str(args.get("out","res://.local/film"))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	var time: String=str(args.get("time","12:00"))
	world.clock_start=_clock(time)-world.time
	run_speed=float(args.get("speed","33"))
	world.trains.clear()
	train=Train.new("OWN",400.0);train.lifecycle="active"
	Stock.configure(train,str(args.get("train","vb16")))
	_place_train()
	world.trains[train.id]=train
	stage=Node3D.new();stage.name="Look";root.add_child(stage)
	wv=preload("res://game/geographic_world.gd").new()
	wv.selected_train=train.id
	wv.build(world,stage)
	cam=Camera3D.new();cam.far=Budget.VIEW_DISTANCE;cam.fov=62.0;cam.near=.05
	stage.add_child(cam);cam.make_current()
	var streamer:=Streamer.new();streamer.wv=wv;stage.add_child(streamer)
	var player:=Player.new();player.name="WeatherGame";player.wv=wv;player.world=world;player.cam=cam
	game=player;root.add_child(game);current_scene=game
	if args.has("aa"):
		root.use_taa=true;root.msaa_3d=Viewport.MSAA_2X;root.screen_space_aa=Viewport.SCREEN_SPACE_AA_FXAA
	var parent:=Node3D.new();parent.name="Train_OWN";stage.add_child(parent)
	motion=Motion.new(train,g);motion.coordinate_origin=wv.coordinate_origin
	view=preload("res://game/ported_train_view.gd").new()
	view.motion=motion;view.build(train,world.graph,parent,wv);view.update()
	player.train_views[train.id]=view;player.tv=view
	start_path=train.path.duplicate(true);start_s=train.head_s
	if args.has("meet"):_second_train(stage,player)
	_camera("across")
	await _settle(true)
	var night:=1.0 if _clock(time)<5.5*3600 or _clock(time)>18.8*3600 else 0.0
	NightLights.set_night(night)
	RenderingServer.global_shader_parameter_set("train_night_glow",1.8*night)
	preload("res://game/fleet_surface.gd").set_night(night)
	var haze: Dictionary=Budget.haze(2200.0,wv.get("horizon")!=null)
	if args.has("serve"):await _serve(out)
	else:await _levels(out,time,haze)
	quit()

## --serve: the window stays; each time the file <out>/cmd.txt appears its options (one line, as on
## the command line) are run over the last ones with the shaders read again from disk, and
## <out>/done.txt is written. "quit" ends it. (Loading the railway takes minutes, a look seconds.)
const SHADERS := ["weather_shed","scenery_road","crossing_water","weather_spray_plume","weather_spray_drops","weather_spray_wheels","weather_eave_sheet","weather_drip","station_surface","station_boundary","weather_umbrella"]
var _stood_at:=""
const INCLUDES := ["weather_passing","weather_spray_common"]
func _serve(out: String) -> void:
	var cmd:=out+"/cmd.txt"
	var asked:=args.duplicate()
	print("FILM serving")
	while true:
		if not FileAccess.file_exists(cmd):
			await process_frame
			continue
		for i in 5:await process_frame
		var text:=FileAccess.get_file_as_string(cmd).strip_edges()
		DirAccess.remove_absolute(ProjectSettings.globalize_path(cmd))
		if text=="quit":return
		args=asked.duplicate()
		for a in text.split(" ",false):
			if "=" in a:args[a.get_slice("=",0).trim_prefix("--")]=a.substr(a.find("=")+1)
			else:args[a.trim_prefix("--")]=true
		for name in INCLUDES:
			var path: String="res://game/shaders/%s.gdshaderinc" % name
			if ResourceLoader.exists(path):(load(path) as ShaderInclude).code=FileAccess.get_file_as_string(path)
		for name in SHADERS:
			var path: String="res://game/shaders/%s.gdshader" % name
			if ResourceLoader.exists(path):
				var shader: Shader=load(path)
				shader.code="shader_type spatial;";shader.code=FileAccess.get_file_as_string(path)
		var time: String=str(args.get("time","12:00"))
		run_speed=float(args.get("speed","33"))
		if (str(args.at).begins_with("lc#") or str(args.at).begins_with("edge:")) and str(args.at)!=_stood_at:
			# (another open place: the train goes there too)
			_stood_at=str(args.at);face=_open_line(_stood_at);cam_s=face.s
			_place_train()
			start_path=train.path.duplicate(true);start_s=train.head_s
			_reset();_camera("across")
			await _settle(true)
		if args.has("tune"):
			# --tune=plume.amount=1.2,wheels.amount=.8 : shader parameters by eye
			var spray=game.get_node("Weather").rain_view.spray
			for pair in str(args.tune).split(",",false):
				var kv:=pair.split("=");var where:=kv[0].split(".")
				spray.get(where[0]+"_material").set_shader_parameter(where[1],str_to_var(kv[1]))
		world.clock_start=_clock(time)-world.time
		var night:=1.0 if _clock(time)<5.5*3600 or _clock(time)>18.8*3600 else 0.0
		NightLights.set_night(night)
		RenderingServer.global_shader_parameter_set("train_night_glow",1.8*night)
		preload("res://game/fleet_surface.gd").set_night(night)
		wv.day_night.update(world.clock_seconds(),true)
		await _levels(out,time,Budget.haze(2200.0,wv.get("horizon")!=null))
		FileAccess.open(out+"/done.txt",FileAccess.WRITE).store_string("done")
		print("FILM served")

func _levels(out: String,time: String,haze: Dictionary) -> void:
	for level in str(args.get("levels","stormy")).split(",",false):
		if args.has("preset"):
			# --preset=Performance|Balanced|High|Epic: the game's own graphics options.
			var options:=preload("res://game/graphics_options.gd").new()
			options.preset(str(args.preset));options.values.weather=level;options.values.vsync=false
			options.game=game;game.graphics_options=options;options.apply();haze=options._haze()
		preload("res://game/weather.gd").apply(game,level,haze)
		var driver=game.get_node("Weather")
		driver.choice=preload("res://game/weather.gd").canonical(level)
		driver.snap()
		preload("res://game/weather_umbrellas.gd").hurry=args.has("hurry")
		# --soak=<minutes>: how long it has rained here (25).
		var state=preload("res://game/weather_state.gd")
		state.wetness=0.0;state.soil=0.0;state.puddles=0.0
		driver._step_ground(float(args.get("soak","25"))*60.0,float(preload("res://game/weather.gd").preset(level).rain))
		var env: Environment=wv.day_night.environment
		if args.has("gi"):env.sdfgi_enabled=str(args.gi)!="off"
		elif not _gi_settled:
			# The bounced light's voxels are made once as the camera arrives; here that is before the
			# station's roofs have streamed in, and daylight then falls through them: the first films of
			# a window came out a third too bright, those after any far camera move did not. In the game
			# the station stands long before the eye reaches it. So: made again, now that all is there.
			_gi_settled=true
			env.sdfgi_enabled=false
			for i in 4:await process_frame
			env.sdfgi_enabled=true
			for i in 60:await process_frame
		# --env=sdfgi_energy=1.6,... : properties of the environment, for comparisons
		for pair in str(args.get("env","")).split(",",false):env.set(pair.get_slice("=",0),str_to_var(pair.get_slice("=",1)))
		if args.has("walk"):
			# --walk=<m>: the camera goes this far along the platform and comes back at 4 m/s before
			# filming (the renderer's bounced light is worked out again only as the camera moves).
			_camera("across")
			var home: Transform3D=cam.global_transform
			var metres:=float(args.walk);var steps:=maxi(ceili(absf(metres)/.07),1)
			var way: Vector3=g_way()*signf(metres)
			for i in steps*2:
				cam.global_transform=home.translated(way*absf(metres)*float(mini(i,steps*2-i))/steps)
				await process_frame
		for i in 40:await process_frame
		await _ground_ready()
		if args.has("gpu"):
			for v in str(args.get("views","across")).split(",",false):await _cost(v,level)
			continue
		for v in str(args.get("views","edge,across")).split(",",false):
			await _pass(v,out,time,level)

## Puts the train on an open line LEAD metres short of the camera with all of its road behind it (a
## one-way track cannot be followed backwards by the graph itself).
func _place_train() -> void:
	var way: int=face.get("way",1)
	if not face.has("way"):
		var at:=_along(face.edge,cam_s,1,-LEAD);world.place_train(train,at.edge,at.s,at.dir);return
	var g: TrackGraph=world.graph
	var before:={}
	for id: String in g.edges:
		for d in [1,-1]:
			var n: Dictionary=g.next(id,d)
			if not n.is_empty() and not before.has([n.edge,n.dir]):before[[n.edge,n.dir]]={edge=id,dir=d}
	var road:=[{edge=face.edge,dir=way}];var room: float=absf(cam_s-g.entry_s(face.edge,way))
	while room<LEAD+train.length+50.0 and before.has([road[-1].edge,road[-1].dir]):
		road.append(before[[road[-1].edge,road[-1].dir]]);room+=g.edges[road[-1].edge].length
	var left:=LEAD;var i:=0;var s:=cam_s
	while left>absf(s-g.entry_s(road[i].edge,road[i].dir)) and i<road.size()-1:
		left-=absf(s-g.entry_s(road[i].edge,road[i].dir));i+=1;s=g.exit_s(road[i].edge,road[i].dir)
	world.place_train(train,road[i].edge,s-road[i].dir*left,road[i].dir)
	train.path=road.slice(i)

## A place away from the stations, as a platform face without a platform.
func _open_line(text: String) -> Dictionary:
	var g: TrackGraph=world.graph
	var at:={}
	if text.begins_with("lc#"):
		var jobs:=preload("res://tools/look.gd").Gates.jobs().filter(func(j):return j.item=="level_crossing")
		var p: Vector3=jobs[clampi(text.trim_prefix("lc#").to_int(),0,jobs.size()-1)].point
		var best:=INF
		for id: String in g.edges:
			var e: Dictionary=g.edges[id]
			for i in range(1,e.points.size()):
				var a:=Vector2(e.points[i-1].x,e.points[i-1].z);var b:=Vector2(e.points[i].x,e.points[i].z)
				var c:=Geometry2D.get_closest_point_to_segment(Vector2(p.x,p.z),a,b)
				var d:=c.distance_squared_to(Vector2(p.x,p.z))
				if d<best:best=d;at={edge=id,s=lerpf(e.cum[i-1],e.cum[i],a.distance_to(c)/maxf(a.distance_to(b),.001))}
	else:at={edge=text.get_slice(":",1),s=text.get_slice(":",2).to_float()}
	# One-way tracks: the way that leads on.
	var way:=1;var on: String=at.edge;var d:=1;var room: float=g.edges[on].length-float(at.s)
	while room<700.0:
		var next: Dictionary=g.next(on,d)
		if next.is_empty():way=-1;break
		on=next.edge;d=next.dir;room+=g.edges[on].length
	return {edge=at.edge,s=at.s,way=way,platform_side=int(args.get("side","1")),platform_width=8.0,island=false}

func _reset() -> void:
	train.path=start_path.duplicate(true);train.head_s=start_s;train.speed=run_speed;travelled=0.0
	motion.reset();view.update()
	if other!=null:
		other.path=other_path.duplicate(true);other.head_s=other_s;other.speed=run_speed;other_travelled=0.0
		other_motion.reset();other_view.update()

## Metres the nose has run `t` seconds after it started LEAD metres short of the camera.
func _where(t: float) -> float:
	if not args.has("stop"):return run_speed*t
	var brake:=.8;var stand_at:=LEAD+60.0
	var from:=stand_at-run_speed*run_speed/(2.0*brake)
	if from<0.0:
		var v0:=sqrt(2.0*brake*stand_at)
		t=minf(t,v0/brake);return v0*t-.5*brake*t*t
	var t1:=from/run_speed
	if t<t1:return run_speed*t
	var u:=minf(t-t1,run_speed/brake)
	return from+run_speed*u-.5*brake*u*u

func _drive(t: float,delta: float) -> void:
	var to:=_where(t)
	if to>travelled:
		train.advance(world.graph,to-travelled)
	train.speed=maxf((to-travelled)/maxf(delta,.001),0.0)
	travelled=to
	_drive_other(t,delta)
	if motion.coordinate_origin!=wv.coordinate_origin:motion.coordinate_origin=wv.coordinate_origin
	view.update()

func _pass(kind: String,out: String,time: String,level: String) -> void:
	_reset();_camera(kind)
	for i in 30:await process_frame
	var times:=[]
	for text in str(args.get("shots","-0.6,0,0.4,1,3,7,9,12.6,18")).split(",",false):times.append(float(text))
	var burst:=int(args.get("burst","1"))
	var frames: Array[Image]=[]
	var cell:=int(args.get("cell","640"))
	var t:=0.0;var last:=Time.get_ticks_usec();var next:=0;var left:=0
	var pass_at:=_time_of(LEAD)
	var worst:=0.0
	while next<times.size() or left>0:
		await process_frame
		var now:=Time.get_ticks_usec()
		var delta: float=minf((now-last)*1e-6,.1);last=now
		t+=delta;_drive(t,delta);_camera(kind)
		if left==0 and next<times.size() and t-pass_at>=times[next]:left=burst;next+=1
		if left>0:
			left-=1
			await RenderingServer.frame_post_draw
			var image:=root.get_texture().get_image()
			image.resize(cell,cell*image.get_height()/image.get_width(),Image.INTERPOLATE_BILINEAR)
			frames.append(image)
			if args.has("where"):print("FILM %.2f s: nose %s at %s, %.0f m from the camera, on %s" % [t-pass_at,"drawn" if (view.cars[0] as Node3D).is_visible_in_tree() else "hidden",view.cars[0].global_position,view.cars[0].global_position.distance_to(cam.global_position),train.path[0]])
			if args.has("where"):
				var spray=game.get_node("Weather").rain_view.spray;var codes:={}
				for slot in spray._slots:
					if slot!=null:var c:=roundi(slot[6].g)*10+roundi(slot[6].b);codes[c]=int(codes.get(c,0))+1
				print("FILM   slots by what is on their left and right %s, sheds %d, structures %s, trains %s" % [codes,spray._sheds.filter(func(x):return x!=null).size(),spray.structures!=null and spray.structures.ready,preload("res://game/weather_passing.gd").trains.map(func(x):return [x.id,snappedf(x.strength,.01),snappedf(x.nose_s,.1)])])
	var columns:=mini(3,frames.size())
	var h: int=frames[0].get_height()
	var sheet:=Image.create_empty(cell*columns,h*ceili(float(frames.size())/columns),false,frames[0].get_format())
	for i in frames.size():sheet.blit_rect(frames[i],Rect2i(0,0,cell,h),Vector2i(cell*(i%columns),h*(i/columns)))
	var file:="%s/%s-%s-%s-%s.png" % [out,args.get("tag","film"),kind,time.replace(":",""),level]
	sheet.save_png(file)
	print("FILM %s -> %s" % [kind,ProjectSettings.globalize_path(file)])

var _gi_settled:=false

## --meet: a second train of the same kind comes the other way on the nearest other platform road,
## its nose at the camera --meet=<s> (default 4) after the first one's.
var other: Train
var other_view
var other_motion
var other_travelled:=0.0
var other_path: Array
var other_s:=0.0
func _second_train(parent: Node3D,player: Player) -> void:
	var g: TrackGraph=world.graph
	var here: Vector3=g.position(face.edge,cam_s)
	var road:={};var best:=INF
	for edge in g.edges:
		if str(edge)==str(face.edge):continue
		var length: float=g.edges[edge].length
		if length<150.0:continue
		for i in int(length/10.0):
			var p: Vector3=g.position(edge,i*10.0)
			var d:=Vector2(p.x-here.x,p.z-here.z).length()
			if d<best and d>3.5:best=d;road={edge=edge,s=i*10.0}
	if best>25.0:print("FILM no road for a second train");return
	var way:=-1 if g.tangent(road.edge,road.s,1).dot(g.tangent(face.edge,cam_s,1))>0.0 else 1
	other=Train.new("MEET",400.0);other.lifecycle="active"
	Stock.configure(other,str(args.get("train","vb16")))
	other_lead=LEAD+run_speed*float(args.get("meet","4") if str(args.get("meet"))!="true" else "4")
	var at:=_along(road.edge,road.s,way,-other_lead)
	world.place_train(other,at.edge,at.s,at.dir)
	world.trains[other.id]=other
	var node:=Node3D.new();node.name="Train_MEET";parent.add_child(node)
	other_motion=Motion.new(other,g);other_motion.coordinate_origin=wv.coordinate_origin
	other_view=preload("res://game/ported_train_view.gd").new()
	other_view.motion=other_motion;other_view.build(other,g,node,wv);other_view.update()
	player.train_views[other.id]=other_view
	other_path=other.path.duplicate(true);other_s=other.head_s
	print("FILM second train on %s, %.1f m off"%[road.edge,best])
var other_lead:=0.0

func _drive_other(t: float,delta: float) -> void:
	if other==null:return
	var to:=run_speed*t
	if to>other_travelled:other.advance(world.graph,to-other_travelled)
	other.speed=maxf((to-other_travelled)/maxf(delta,.001),0.0);other_travelled=to
	if other_motion.coordinate_origin!=wv.coordinate_origin:other_motion.coordinate_origin=wv.coordinate_origin
	other_view.update()

func g_way() -> Vector3:
	var f: Vector3=world.graph.tangent(face.edge,cam_s,int(face.get("way",1)));f.y=0
	return f.normalized()

func _time_of(metres: float) -> float:
	var t:=0.0
	while _where(t)<metres and t<200.0:t+=.01
	return t

func _camera(kind: String) -> void:
	var g: TrackGraph=world.graph
	var origin: Vector3=wv.coordinate_origin
	var f: Vector3=g.tangent(face.edge,cam_s,int(face.get("way",1)));f.y=0;f=f.normalized()
	var right: Vector3=f.cross(Vector3.UP)*float(face.platform_side)
	var rail: Vector3=g.position(face.edge,cam_s)
	var coping:=rail+right*2.02+Vector3.UP*1.26
	var eye:=coping;var to:=coping
	var deep: float=float(face.platform_width)-.45   # never past the back wall of a narrow platform
	match kind:
		"edge":eye=coping+right*2.0+Vector3.UP*EYE;to=eye-f*20.0-right*3.4-Vector3.UP*1.6
		"across":eye=coping+right*minf(6.0,deep)+Vector3.UP*EYE;to=eye-right*8.0-f*3.0-Vector3.UP*2.2
		"away":eye=coping+right*minf(4.0,deep)+Vector3.UP*EYE;to=eye+f*20.0-right*5.0-Vector3.UP*1.8
		"roofed":eye=coping+right*2.5+Vector3.UP*EYE;to=eye-f*20.0-right*2.0-Vector3.UP*.5
		"floor":eye=coping+right*2.2+Vector3.UP*.75;to=eye-f*6.0-right*2.0-Vector3.UP*1.1
		"eave":eye=coping+right*2.6+Vector3.UP*EYE;to=eye-f*14.0-right*2.6+Vector3.UP*2.3
		"along":
			var s: float=g.edges[face.edge].length*.5+190.0
			var p: Vector3=g.position(face.edge,minf(s,g.edges[face.edge].length))
			eye=p+right*5.0+Vector3.UP*(1.26+EYE);to=eye-f*40.0-right*4.0-Vector3.UP*1.5
		"bridge":eye=rail+right*1.0+Vector3.UP*8.2;to=eye-f*30.0-right*.5-Vector3.UP*6.0
		"bridge-after":eye=rail+right*1.0+Vector3.UP*8.2;to=eye+f*30.0-right*.5-Vector3.UP*6.0
		"opposite":eye=rail-right*(5.3-1.5)+Vector3.UP*2.9;to=eye+right*6.0-f*5.0-Vector3.UP*.7
		"behind":eye=rail+Vector3.UP*2.4;to=eye+f*40.0-Vector3.UP*.5
		"low":eye=rail-right*7.0-f*4.0+Vector3.UP*1.9;to=rail-f*24.0+Vector3.UP*1.6
		"gate":eye=rail+right*float(args.get("off","8"))+f*1.0+Vector3.UP*(EYE+.1);to=rail-f*3.0+Vector3.UP*.4
		"gate-low":eye=rail+right*float(args.get("off","6"))+Vector3.UP*.8;to=rail-f*4.0+Vector3.UP*.3
		"below":eye=rail+right*float(args.get("off","12"))+f*6.0;eye.y=maxf(wv.geo.height_at(eye.x,eye.z),float(args.get("water","-100")))+EYE;to=rail-f*16.0-Vector3.UP*2.5
		"below-far":eye=rail+right*float(args.get("off","30"))+f*25.0;eye.y=maxf(wv.geo.height_at(eye.x,eye.z),float(args.get("water","-100")))+EYE+1.0;to=rail-f*12.0-Vector3.UP*2.0
		"deck":eye=rail+right*float(args.get("off","9"))+f*8.0+Vector3.UP*1.5;to=rail-f*14.0-Vector3.UP*1.5
		"headout","headout-back":
			var car: Node3D=view.cars[mini(8,view.cars.size()-1)]
			var ahead: Vector3=(view.cars[mini(7,view.cars.size()-2)].global_position-car.global_position).normalized()
			var out_side: Vector3=ahead.cross(Vector3.UP)*float(face.platform_side)
			var e: Vector3=car.global_position+out_side*1.95+Vector3.UP*2.6
			cam.global_position=e
			cam.look_at(e+(ahead if kind=="headout" else -ahead)*20.0+out_side*2.0-Vector3.UP*4.0,Vector3.UP)
			return
	cam.global_position=eye-origin
	cam.look_at(to-origin,Vector3.UP)

## GPU cost: the train runs past again and again; every other pass with this work hidden
## (weather_passing.gd `off`), the frames from 0.5 s to 13 s after the nose, medians.
func _cost(kind: String,level: String) -> void:
	## A pass held still at --hold=<seconds after the nose> (.8,13): the spray and the shaders' share on
	## and off in turn every eight frames, so that whatever else the graphics card does falls on both.
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var rid:=root.get_viewport_rid();RenderingServer.viewport_set_measure_render_time(rid,true)
	var spray=game.get_node("Weather").rain_view.spray
	for held in str(args.get("hold","0.8,13")).split(",",false):
		_reset();_camera(kind)
		var t:=_time_of(LEAD)-2.0;var last:=Time.get_ticks_usec()
		while t<_time_of(LEAD)+held.to_float():
			await process_frame
			var now:=Time.get_ticks_usec();var delta: float=minf((now-last)*1e-6,.1);last=now
			t+=delta;_drive(t,delta);_camera(kind)
		spray.set_process(false)
		const Passing:=preload("res://game/weather_passing.gd")
		var state:=Vector4(Passing.trains.size(),Passing.clock,1.0 if Passing._wash_live else 0.0,Passing.water)
		var shown: Array=[spray.plume_node.visible,spray.wheels_node.visible,spray.drops_node.visible,spray.shed_node.visible]
		var sums:={true:[],false:[]}
		for turn in int(args.get("turns","80")):
			var on:=turn%2==1
			spray.plume_node.visible=on and shown[0];spray.wheels_node.visible=on and shown[1];spray.drops_node.visible=on and shown[2];spray.shed_node.visible=on and shown[3]
			RenderingServer.global_shader_parameter_set(&"passing_state",state if on else Vector4(0,state.y,0,state.w))
			var least:=INF
			for i in 9:
				await process_frame
				if i>3:least=minf(least,RenderingServer.viewport_get_measured_render_time_gpu(rid))
			sums[on].append(least)
		spray.plume_node.visible=shown[0];spray.wheels_node.visible=shown[1];spray.drops_node.visible=shown[2];spray.shed_node.visible=shown[3]
		spray.set_process(true)
		# Each turn on against the turns off before and after it: the card's clock drifts.
		var gains: Array=[]
		for i in sums[true].size()-1:gains.append(sums[true][i]-(sums[false][i]+sums[false][i+1])*.5)
		gains.sort();sums[false].sort()
		print("FILMGPU %s %s %s at %s s, %s: %+.2f ms (middle half %+.2f to %+.2f) over %.2f" % [kind,level,str(args.get("time","12:00")),held,root.size,gains[gains.size()/2],gains[gains.size()/4],gains[gains.size()*3/4],sums[false][sums[false].size()/2]])
