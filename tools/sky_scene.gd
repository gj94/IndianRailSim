extends "res://tools/weather_look.gd"
## The sky and the light over the land at one place (docs/day-night.md "Clouds with bodies"): builds the
## railway and the scenery round the place as tools/weather_look.gd does and saves a picture for each
## time of day, weather and view. Windowed (it renders).
##
##   <godot> --path . --resolution 1600x900 --script res://tools/sky_scene.gd -- --at=<place> [options]
##
## --at=<place>        as tools/weather_look.gd
## --times=HH:MM,...   default 06:15,09:00,12:30,17:45,18:30,22:00
## --weathers=a,b,...  fixed levels or presets of the weather field, a seed after ":" (default
##                     clear,scattered:777,overcast,stormy)
## --views=a,b,...     cab, headout, platform, aerial, sky (as weather_look), high (300 m up, over the
##                     land to the horizon), coach-l, coach-r (out of a coach window), up
## --strip=<n>         for each time, weather and view: <n> pictures, --step=<s> of railway clock apart
##                     (default 10), the clock running on evenly between them (--rate, default 5 times)
## --find=<m>          moves the clock on until the camera stands in the sun and the line <m> ahead in a cloud's shadow
## --inside            the eye adapts as in a cab or coach (game/eye_light.gd); TRAIN_GAME_EYES=0 turns that off
## --speed=<m/s>       the cab moves on along the line in a strip (default 0)
## --gpu               after each picture 160 frames, GPU ms: SKYGPU lines (vsync off)
## --ab                with --gpu: clouds, exposure and the towns' glow all on and all off in turn, both orders
## --tag=<text>        put before each file's name; --out=<folder> default res://.local/sky
## --aa                the game's anti-aliasing
func run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--") and "=" in a:args[a.get_slice("=",0).trim_prefix("--")]=a.substr(a.find("=")+1)
		elif a.begins_with("--"):args[a.trim_prefix("--")]=true
	if not args.has("at"):printerr("SKYSCENE needs --at=<place>");quit(2);return
	world=preload("res://sim/layouts/kerala_coast.gd").build(true)
	var place:=_place(str(args.at))
	if place.is_empty():printerr("SKYSCENE unknown place ",args.at);quit(2);return
	var out: String=str(args.get("out","res://.local/sky"))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	var times: PackedStringArray=str(args.get("times","06:15,09:00,12:30,17:45,18:30,22:00")).split(",",false)
	var weathers: PackedStringArray=str(args.get("weathers","clear,scattered:777,overcast,stormy")).split(",",false)
	var views: PackedStringArray=str(args.get("views","cab")).split(",",false)
	world.clock_start=_clock(times[0])-world.time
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
	_frame(place,"cab",0.0)
	await _settle(true)
	for named in weathers:
		var level:=named.get_slice(":",0)
		if ":" in named:preload("res://game/weather_driver.gd").hand_seed(int(named.get_slice(":",1)))
		for time in times:
			world.clock_start=_clock(time)-world.time
			preload("res://game/weather.gd").apply(game,level,haze)
			game.get_node("Weather").snap()
			_frame(place,views[0],0.0)
			for i in 60:await process_frame
			wv.update_environment(true)
			await _ground_ready()
			if args.has("find"):_find(place,float(args.find))
			for view in views:
				if not _frame(place,view,0.0):print("SKYSCENE no view ",view);continue
				cam.set_meta("eye_inside",args.has("inside") and view.begins_with("c")) # (cab, coach)
				for i in 50:
					_run(1.0/60.0)
					await process_frame
				var tag:="%s%s-%s-%s-%s" % [str(args.get("tag","")),place.tag,level,time.replace(":",""),view]
				if args.has("strip"):await _strip(place,view,"%s/%s" % [out,tag])
				else:await _shot("%s/%s.png" % [out,tag])
				if args.has("gpu"):await _cost(tag)
	quit()

## The railway clock moves on by `seconds` (the clouds, the sun and the showers follow it).
func _run(seconds: float) -> void:
	world.clock_start+=seconds
	wv.update_environment()

func _strip(place: Dictionary,view: String,file: String) -> void:
	var step: float=float(args.get("step","10"));var rate: float=float(args.get("rate","5"));var speed: float=float(args.get("speed","0"))
	var on:=0.0
	for k in int(args.strip):
		await _shot("%s-%02d.png" % [file,k])
		var dn=wv.day_night
		var clouds=dn.get("clouds")
		printerr("SKYSTRIP %02d exposure %.3f clock %.0f sun %.3f%s" % [k,wv.day_night.environment.tonemap_exposure,world.clock_seconds(),dn.sun.light_energy," open %.2f" % clouds.sunlit if clouds!=null else ""])
		var left:=step
		while left>1e-6:
			var dt:=minf(left,rate/60.0);left-=dt;on+=dt
			_run(dt)
			if speed>0.0:_frame(place,view,on*speed)
			await process_frame

func _cost(tag: String) -> void:
	var rid:=root.get_viewport_rid()
	var clouds=wv.day_night.get("clouds")
	var sets:=[[],[]]
	var rounds:=12 if args.has("ab") and clouds!=null else 2
	var material: ShaderMaterial=wv.day_night.sky_material
	var whole: Shader=material.shader;var bare:=Shader.new()
	var lines:=whole.code.split("\n");var kept:=PackedStringArray()
	for l in lines:if "town_glow" not in l:kept.append(l)
	bare.code="\n".join(kept)
	for r in rounds:
		var on: int=1 if rounds==2 else [1,0,0,1][r%4]
		if rounds>2:
			clouds.set_enabled(on==1);material.shader=whole if on==1 else bare
			preload("res://game/eye_light.gd").enabled=on==1
		for i in 100:
			_run(1.0/60.0)
			await RenderingServer.frame_post_draw
			if i>=30:sets[on].append(RenderingServer.viewport_get_measured_render_time_gpu(rid)+(clouds.bake_ms() if clouds!=null and on==1 else 0.0))
	if clouds!=null and rounds>2:clouds.set_enabled(true);material.shader=whole;preload("res://game/eye_light.gd").enabled=true
	for s: Array in sets:s.sort()
	var text:="SKYGPU %s size %s" % [tag,str(root.size)]
	for k in [1,0]:
		var s: Array=sets[k]
		if not s.is_empty():text+="  %s %.2f / p95 %.2f ms" % ["with" if k==1 else "without",s[s.size()/2],s[int(s.size()*.95)]]
	printerr(text)

func _shot(file: String) -> void:
	for i in 3:await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(file)
	print("SKYSCENE -> ",ProjectSettings.globalize_path(file))

func _frame(place: Dictionary,view: String,run_on: float) -> bool:
	if view not in ["town","high","coach-l","coach-r","up"]:return super._frame(place,view,run_on)
	super._frame(place,"cab",run_on)
	var g: TrackGraph=world.graph
	var origin: Vector3=wv.coordinate_origin
	var at:=_along(place.edge,place.s,1,run_on)
	var p: Vector3=g.position(at.edge,at.s)
	var f: Vector3=g.tangent(at.edge,at.s,at.dir);f.y=0;f=f.normalized()
	var side:=f.cross(Vector3.UP)
	var eye:=Vector3.ZERO;var target:=Vector3.ZERO
	match view:
		"high":eye=p+Vector3.UP*300.0-f*200.0;target=eye+f*1000.0-Vector3.UP*170.0
		"town": # from over the trees to the town that glows most from here
			eye=p+Vector3.UP*28.0
			var near: Array=preload("res://game/town_glow.gd").nearest(eye,wv.day_night.towns,20.0,wv.day_night.weather)
			var to: Vector4=near[0] if not near.is_empty() else Vector4(f.x,f.z,0,0)
			target=eye+Vector3(to.x,0,to.y).normalized()*100.0+Vector3.UP*22.0
			printerr("SKYTOWN %.1f km, strength %.2f" % [Vector2(to.x,to.y).length(),to.z])
		"up":eye=p+Vector3.UP*4.4;target=eye+f*5.0+Vector3.UP*7.0
		"coach-l","coach-r":
			var hand:=-1.0 if view=="coach-l" else 1.0
			eye=p+Vector3.UP*(RAIL_TOP+2.45)+side*hand*1.45
			target=eye+side*hand*10.0+f*4.0-Vector3.UP*.35
	cam.global_position=eye-origin
	cam.look_at(target-origin,Vector3.UP)
	return true

func _find(place: Dictionary,ahead: float) -> void:
	var clouds=wv.day_night.clouds
	var a:=_along(place.edge,place.s,1,0.0);var b:=_along(place.edge,place.s,1,ahead)
	var way: Vector3=world.graph.position(b.edge,b.s)-world.graph.position(a.edge,a.s)
	for i in 3000:
		world.clock_start+=5.0
		wv.update_environment()
		var here: float=clouds.sunlit
		var there: float=clouds.light_at(clouds.map_at+Vector2(way.x,way.z)+clouds.to_cloud(wv.day_night.state.sun))
		if here>.9 and there<.55:printerr("SKYFIND after %d s: here %.2f there %.2f" % [i*5,here,there]);return
	printerr("SKYFIND nothing")
