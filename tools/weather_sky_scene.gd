extends "res://tools/weather_look.gd"
## The sky over the weather map in the real scenery (docs/weather.md "Sky, light and
## lightning"): builds the railway and the scenery round a place as tools/weather_look.gd does,
## runs the game's weather with a preset of the weather field and a fixed seed, and points the
## camera at the nearest rain cells. Windowed (it renders). Check for a running game first.
##
##   <godot> --path . --resolution 1600x900 --script res://tools/weather_sky_scene.gd -- --at=<place> [options]
##
## --at=<place>       a station code (KTYM), edge:<EDGE>:<s>, between:<A>-<B> (as weather_look)
## --preset=<id>      weather field preset (default coast); --seed=<n> (default 777)
## --times=HH:MM,...  railway clock for each set of pictures (default 15:00,21:30)
## --cells=<n>        pictures toward the n nearest cells with rain (default 2), plus up and
##                    along the track
## --fixed=a,b        first pictures under these fixed levels at the same place and times
## --debug=1|2        the sky's cell debug view (1 layers, 2 opacity)
## --away             also a picture away from the first cell (looking back at the open side)
## --deepest          the cells in order of depth (rain x storm x size), not distance
## --eye=<m>          raise the camera this much above the cab (clear of canopies and trees)
## --pitch=<deg>      the cell, away and strike views look this far up (default 5)
## --storm            pictures toward the side where the field rains most nearby, and away
## --strike           a strike in the nearest storm cell, picture at its first stroke
## --strike-frames=<n> instead, every frame of the flash for n frames, each with its largest
##                    step in brightness between neighbouring columns (a hard edge shows)
## --sky=, --dome=    other sky / lightning dome shaders (work in progress)
## --out=<folder>     default res://.local/weather-map-shots/sky-scene
const Cells := preload("res://game/weather_sky_cells.gd")
const Driver := preload("res://game/weather_driver.gd")

func run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--") and "=" in a:args[a.get_slice("=",0).trim_prefix("--")]=a.substr(a.find("=")+1)
		elif a.begins_with("--"):args[a.trim_prefix("--")]=true
	if not args.has("at"):printerr("SKYSCENE needs --at=<place>");quit(2);return
	world=preload("res://sim/layouts/kerala_coast.gd").build(true)
	var place:=_place(str(args.at))
	if place.is_empty():printerr("SKYSCENE unknown place ",args.at);quit(2);return
	var out: String=str(args.get("out","res://.local/weather-map-shots/sky-scene"))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	var times: PackedStringArray=str(args.get("times","15:00,21:30")).split(",",false)
	world.clock_start=_clock(times[0])-world.time
	var stand_in:=Train.new("LOOK",20.0);stand_in.lifecycle="active"
	world.trains.clear();world.trains[stand_in.id]=stand_in
	var at:=_along(place.edge,place.s,1,5.0)
	world.place_train(stand_in,at.edge,at.s,at.dir)
	stage=Node3D.new();stage.name="Look";root.add_child(stage)
	wv=preload("res://game/geographic_world.gd").new()
	wv.selected_train=stand_in.id
	wv.build(world,stage)
	# --sky= / --dome=: shaders being worked on (as tools/weather_sky_look.gd).
	if args.has("sky"):wv.day_night.sky_material.shader=load(str(args.sky))
	cam=Camera3D.new();cam.far=Budget.VIEW_DISTANCE;cam.fov=75.0;cam.near=.1
	stage.add_child(cam);cam.make_current()
	lamp_car=Node3D.new();stage.add_child(lamp_car)
	NightLights.headlight(lamp_car,0.0,false)
	var streamer:=Streamer.new();streamer.wv=wv;stage.add_child(streamer)
	game=Stand.new();game.name="WeatherGame";game.wv=wv;game.world=world;game.cam=cam
	root.add_child(game)
	var haze: Dictionary=Budget.haze(2200.0,wv.get("horizon")!=null)
	_frame(place,"cab",0.0)
	await _settle(true)
	# --fixed=overcast,heavy: first the same place and times under fixed levels, for comparing
	# the light.
	for level in str(args.get("fixed","")).split(",",false):
		preload("res://game/weather.gd").apply(game,level,haze)
		game.get_node("Weather").choice=preload("res://game/weather.gd").canonical(level)
		game.get_node("Weather").snap()
		for time in times:
			world.clock_start=_clock(time)-world.time
			_frame(place,"cab",0.0)
			for i in 60:await process_frame
			wv.update_environment(true)
			for i in 20:await process_frame
			var lk: Dictionary=wv.day_night.weather
			print("SKYSCENE %s %s fixed %s: rain %.2f darkness %.2f; look sun %.2f ambient %.2f overcast %.2f dark %.2f; ambient energy %.2f" % [place.tag,time,level,WeatherState.rain,WeatherState.darkness,float(lk.sun),float(lk.ambient),float(lk.overcast),float(lk.dark),wv.day_night.environment.ambient_light_energy])
			await _shot("%s/%s-fixed-%s-%s-track.png" % [out,place.tag,level,time.replace(":","")])
	var preset: String=str(args.get("preset","coast"))
	Driver.hand_seed(int(args.get("seed","777")))
	preload("res://game/weather.gd").apply(game,preset,haze)
	if args.has("dome"):game.get_node("Weather").lightning.material.shader=load(str(args.dome))
	for time in times:
		world.clock_start=_clock(time)-world.time
		_frame(place,"cab",0.0)
		if args.has("eye"):cam.global_position.y+=float(args.eye)
		# The weather's worker samples the field and publishes the cells; the sky's worker packs
		# them; the cubemap takes them at its next update.
		for i in 90:await process_frame
		wv.update_environment(true)
		for i in 30:await process_frame
		# The ground water map holds the field's history here before any picture (game/weather_ground.gd).
		var waited:=Time.get_ticks_msec()
		while not preload("res://game/weather_ground.gd").map_ready and Time.get_ticks_msec()-waited<60000:await process_frame
		if not preload("res://game/weather_ground.gd").map_ready:print("SKYSCENE   WARNING: the ground water map was not ready after 60 s; pictures show the ground as it is")
		var eye:=Vector2(cam.global_position.x+wv.coordinate_origin.x,cam.global_position.z+wv.coordinate_origin.z)
		var rainy:=[]
		for c: Dictionary in WeatherState.cells:
			if float(c.rain)>.05:rainy.append(c)
		# --deepest: the deepest storm first (most rain x storm x size), not the nearest.
		if args.has("deepest"):rainy.sort_custom(func(x,y):return float(x.rain)*(.3+float(x.storm))*float(x.radius)>float(y.rain)*(.3+float(y.storm))*float(y.radius))
		var look: Dictionary=wv.day_night.weather
		print("SKYSCENE %s %s: rain here %.2f, cover %.2f, cloud %.2f, darkness %.2f, level %s, %d cells near (%d with rain); look sun %.2f ambient %.2f overcast %.2f dark %.2f; ambient energy %.2f" % [place.tag,time,WeatherState.rain,WeatherState.cover,WeatherState.cloud,WeatherState.darkness,WeatherState.level,WeatherState.cells.size(),rainy.size(),
			float(look.get("sun",1.0)),float(look.get("ambient",1.0)),float(look.get("overcast",0.0)),float(look.get("dark",0.0)),wv.day_night.environment.ambient_light_energy])
		var sc=wv.day_night.sky_cells
		var envf: Environment=wv.day_night.environment
		print("SKYSCENE   depth haze %.0f..%.0f m curve %.2f density %.2f colour %s; volumetric %.4f" % [envf.fog_depth_begin,envf.fog_depth_end,envf.fog_depth_curve,envf.fog_density,str(envf.fog_light_color),envf.volumetric_fog_density])
		print("SKYSCENE   sky cells in the texture %d, shader cell_count %d, eye (%.0f, %.0f), WeatherState.place (%.0f, %.0f)" % [sc.count,wv.day_night._cell_count_shown,eye.x,eye.y,WeatherState.place.x,WeatherState.place.y])
		if args.has("debug"):wv.day_night.sky_material.set_shader_parameter("cell_debug",int(args.debug))
		var tag:="%s-%s-%s" % [place.tag,preset,time.replace(":","")]
		await _shot("%s/%s-track.png" % [out,tag])
		# --storm: toward where the field rains and glooms most on a ring 6 km round the eye
		# (the cells' listed distances are to their bounding circles), and away from it.
		if args.has("storm") and WeatherState.field!=null:
			var best_b:=0.0;var best_v:=-1.0
			var clock_now: float=world.clock_seconds()
			for k in 24:
				var bb:=TAU*k/24.0
				var sm: Dictionary=WeatherState.field.sample(eye+Vector2(sin(bb),cos(bb))*6000.0,clock_now)
				var v:=float(sm.rain)+float(sm.get("gloom",0.0))+.5*float(sm.cloud)
				if v>best_v:best_v=v;best_b=bb
			var here: Dictionary=WeatherState.field.sample(eye,clock_now)
			var to_rain:=-1.0
			for km in range(0,31):
				var sm2: Dictionary=WeatherState.field.sample(eye+Vector2(sin(best_b),cos(best_b))*km*1000.0,clock_now)
				if float(sm2.rain)>.3:to_rain=km;break
			print("SKYSCENE   storm side %.0f deg: rain begins about %s km off (here rain %.2f gloom %.2f)" % [rad_to_deg(best_b),str(to_rain) if to_rain>=0 else ">30",float(here.rain),float(here.get("gloom",0.0))])
			_aim_bearing(best_b,float(args.get("pitch","5")))
			await _shot("%s/%s-storm.png" % [out,tag])
			_aim_bearing(best_b+PI,float(args.get("pitch","5")))
			await _shot("%s/%s-open.png" % [out,tag])
		# --antisun: away from the sun (where a rainbow stands), a little up.
		if args.has("antisun"):
			var sd: Vector3=wv.day_night.state.sun
			_aim_bearing(atan2(-sd.x,-sd.z),float(args.get("pitch","12")))
			await _shot("%s/%s-antisun.png" % [out,tag])
		_aim_up()
		await _shot("%s/%s-up.png" % [out,tag])
		for i in mini(int(args.get("cells","2")),rainy.size()):
			var c: Dictionary=rainy[i]
			var b:=Cells.bearing(eye,c.centre)
			print("SKYSCENE   cell %d: %.1f km to its rain, bearing %.0f deg, rain %.2f, storm %.2f, %.1f x %.1f km" % [i,float(c.distance)/1000.0,rad_to_deg(b),float(c.rain),float(c.storm),float(c.get("length",c.radius))*.002,float(c.get("width",c.radius))*.002])
			_aim_bearing(b,float(args.get("pitch","5")))
			await _shot("%s/%s-cell%d.png" % [out,tag,i])
			if i==0 and args.has("away"):
				_aim_bearing(b+PI,float(args.get("pitch","5")))
				await _shot("%s/%s-away.png" % [out,tag])
		# --strike-at=<m>: a strike that far off where the camera looks (a near strike over the land,
		# its light in the rain round it), picture at its first stroke.
		if args.has("strike-at"):
			var lt=game.get_node("Weather").lightning
			_frame(place,"cab",0.0)
			if args.has("eye"):cam.global_position.y+=float(args.eye)
			var f3:=-cam.global_basis.z
			lt._begin({direction=Vector2(f3.x,f3.z).normalized(),distance=float(args.get("strike-at")),bolt=true})
			while not lt._strike.is_empty() and float(lt._strike.t)<.064:await process_frame
			await _shot("%s/%s-strike-near.png" % [out,tag])
		if args.has("strike"):
			var lightning=game.get_node("Weather").lightning
			var sky_cells=wv.day_night.sky_cells
			# The nearest cell with any storm (pictures want a strike even where the field's
			# storms carry none).
			var asked: Dictionary={}
			if sky_cells.count>0 and not sky_cells.storms.is_empty():
				var near_id:=-1;var best:=INF
				for c: Dictionary in sky_cells.storms:
					var d:=Vector2(c.centre).distance_to(eye)
					if d<best:best=d;near_id=int(c.id)
				asked=lightning._in_cell(sky_cells,near_id)
			if asked.is_empty():print("SKYSCENE   no storm cell near")
			if not asked.is_empty():
				_aim_bearing(atan2(asked.direction.x,asked.direction.y),float(args.get("pitch","6")))
				asked.bolt=true
				lightning._begin(asked)
				var frames:=int(args.get("strike-frames","1"))
				if frames<=1:
					while not lightning._strike.is_empty() and float(lightning._strike.t)<.064:await process_frame
					await _shot("%s/%s-strike.png" % [out,tag])
				else:
					# Every frame of the flash, and how hard the sharpest step between neighbouring
					# columns is (a flash must light the whole picture, with no edge).
					for k in frames:
						await RenderingServer.frame_post_draw
						var img:=root.get_texture().get_image()
						img.save_png("%s/%s-strike-%02d.png" % [out,tag,k])
						print("SKYSCENE   frame %d t %.3f column step %.3f" % [k,float(lightning._strike.get("t",-1.0)),column_step(img)])
				print("SKYSCENE   strike %.1f km" % [asked.distance/1000.0])
	# --hold=<s>: at the end, stay that long looking along the track (GPU A/B by env).
	if args.has("hold"):
		_frame(_place(str(args.at)),"cab",0.0)
		if args.has("eye"):cam.global_position.y+=float(args.eye)
		# With TRAIN_GAME_AIR_AB the veil's A/B starts now (3 s from now), here.
		if OS.get_environment("TRAIN_GAME_AIR_AB")!="" and wv.day_night.get("air")!=null:wv.day_night.air._ab_start=Time.get_ticks_msec()*.001+3.0;wv.day_night.air._ab_frames=0;wv.day_night.air._ab={off=[],on=[]}
		var until:=Time.get_ticks_msec()+int(float(args.hold)*1000.0)
		while Time.get_ticks_msec()<until:await process_frame
	quit()

## The largest jump in mean brightness between neighbouring columns (0..1): a hard vertical
## edge across the picture (a light or sky reaching only part of it) shows as a large step.
static func column_step(img: Image) -> float:
	var w:=img.get_width();var h:=img.get_height()
	var prev:=-1.0;var worst:=0.0
	for x in range(0,w,2):
		var sum:=0.0
		for y in range(0,h,6):sum+=img.get_pixel(x,y).get_luminance()
		var m:=sum/float((h+5)/6)
		if prev>=0.0:worst=maxf(worst,absf(m-prev))
		prev=m
	return worst

func _shot(file: String) -> void:
	for i in 4:await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(file)
	print("SKYSCENE -> ",ProjectSettings.globalize_path(file))

func _aim_bearing(bearing: float,up_degrees: float) -> void:
	var p:=deg_to_rad(up_degrees)
	cam.look_at(cam.global_position+Vector3(sin(bearing)*cos(p),sin(p),cos(bearing)*cos(p)),Vector3.UP)

func _aim_up() -> void:
	var f:=-cam.global_basis.z;f.y=0
	if f.length()<.01:f=Vector3.FORWARD
	f=f.normalized()
	cam.look_at(cam.global_position+f*.5+Vector3.UP,Vector3.UP)
