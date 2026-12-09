extends "res://tools/weather_look.gd"
## One fixed camera at a place through a whole storm of the weather field (the review's
## before/after sheets, .local/weather-ground-brief.md): finds a seed of a preset whose rain
## passes over the place in a window of the day, then takes pictures before it (dry), as the
## front comes, at the first drops, 2 and 10 minutes in, at the peak, an hour in if it lasts,
## as the rain stops and 10, 30 and 90 minutes after; each with the clock, the rain and the
## ground's state at the camera in a JSON beside it (tools/weather_story_sheet.ps1 makes the
## contact sheet). The field is pure: each picture sets the railway clock and re-samples the
## driver (snap), so the ground is the field's history at that clock (field.ground: three
## hours of wetting and drying), not the frames before it. Windowed (it renders).
##
##   <godot> --path . --resolution 1600x900 --script res://tools/weather_story.gd -- --at=<place> --name=<tag> [options]
##
## --at=<place>         as weather_look: a station code (KTYM), edge:<EDGE>:<s>, between:<A>-<B>
## --name=<tag>         the place's name in file names (default the place's tag)
## --views=<list>       views separated by ';', each `label=spec`: spec a weather_look view
##                      (cab, headout, platform, aerial, sky) or offsets in metres from the
##                      place in its own frame, `side,up,along>side,up,along` (eye > target;
##                      side + is to the right looking along the track's + direction)
##                      (default `platform=platform`)
## --fov=<deg>          default 65
## --preset=<id>        weather field preset (default severe by day, stormy_night by night)
## --when=day|night     the window searched: day 11:00-17:30, night 19:30-01:30 (default day)
## --window=HH:MM-HH:MM instead of --when's
## --min-peak=<r>       the storm's peak rain at the place at least this (default .6)
## --seed=<n>           search from this seed (default 1); --tries=<n> (default 300)
## --plan=<file>        the seed and clocks found are kept in this JSON and reused next time
##                      (default .local/weather-ground/review/plans/<name>-<when>.json), so
##                      every set looks at the same storm; --refind searches again
## --find-only          search and print, no pictures (headless is fine)
## --retime=<plan.json>  when --plan does not exist yet: the old plan's preset and seed, its storm's
##                      clocks found again near its first drops (after a change to the field)
## --only=a,b           only these pictures (labels as below: before, peak, ...), to try views
## --film=<seconds>     instead of the stills: the camera runs along the track at --speed m/s
##                      (default 30) from --film-from (a label of the plan, default `first-drops`,
##                      minus --film-lead seconds, default 120) at the place, the clock running with it, a
##                      picture every --film-every seconds (default 4); the cab or headout view
##                      (--film-view), toward the storm (the track's direction where it rains
##                      first ahead)
## --trace=<seconds>    with --film or alone: the frame time of every frame (ms) while the clock
##                      runs from --film-from through a front, into <name>-trace.json
## --out=<folder>       default res://.local/weather-ground/review/story
const Field := preload("res://game/weather_field.gd")
const Driver := preload("res://game/weather_driver.gd")
const Weather := preload("res://game/weather.gd")
const GROUND_SCRIPT := "res://game/weather_ground.gd"

## The pictures, in time order: label and minutes from its anchor.
const STEPS := [["before", "start", -30.0], ["front", "start", -3.0], ["edge", "start", -0.75], ["first-drops", "start", 0.5],
	["2-min", "start", 2.0], ["10-min", "start", 10.0], ["peak", "peak", 0.0], ["1-hour", "start", 60.0],
	["stopping", "end", -1.0], ["10-after", "end", 10.0], ["30-after", "end", 30.0], ["90-after", "end", 90.0]]

var place_xz := Vector2.ZERO
var plan := {}
var name_tag := ""

func run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--") and "=" in a:args[a.get_slice("=",0).trim_prefix("--")]=a.substr(a.find("=")+1)
		elif a.begins_with("--"):args[a.trim_prefix("--")]=true
	if not args.has("at"):printerr("STORY needs --at=<place>");quit(2);return
	world=preload("res://sim/layouts/kerala_coast.gd").build(true)
	var place:=_place(str(args.at))
	if place.is_empty():printerr("STORY unknown place ",args.at);quit(2);return
	name_tag=str(args.get("name",place.tag))
	place_xz=Vector2(place.point.x,place.point.z)
	var when: String=str(args.get("when","day"))
	var out: String=str(args.get("out","res://.local/weather-ground/review/story"))
	var plan_file: String=str(args.get("plan","res://.local/weather-ground/review/plans/%s-%s.json" % [name_tag,when]))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(plan_file).get_base_dir())
	# --retime=<old plan>: the same preset and seed, its storm's clocks found again near the old
	# plan's first drops (the field changed since: the same storm arrives a little earlier or later).
	if args.has("retime") and not FileAccess.file_exists(plan_file):
		var old_plan=JSON.parse_string(FileAccess.get_file_as_string(str(args.retime)))
		if old_plan is Dictionary:
			var drops: float=float(old_plan.times["first-drops"])
			if args.has("debug-series"):
				var fd:=Field.make(str(old_plan.preset),int(old_plan.seed));var line:=""
				for k in 40:line+="%.2f " % float(fd.sample(place_xz,drops-1500.0+k*60.0).rain)
				print("STORY series from -25 min: ",line)
			args.preset=str(old_plan.preset);args.seed=str(int(old_plan.seed));args.tries="1";args["min-peak"]=".3"
			args["window-from"]=drops-2400.0;args["window-to"]=drops+2400.0
			var again:=_find(when)
			if again.is_empty():print("STORY retime: the storm of seed %d no longer passes; the old clocks kept" % int(old_plan.seed));again=old_plan
			else:print("STORY retime: first drops %s -> %s" % [_hhmm(drops),_hhmm(float(again.times["first-drops"]))])
			var f0:=FileAccess.open(plan_file,FileAccess.WRITE);f0.store_string(JSON.stringify(again,"	"));f0.close()
	if FileAccess.file_exists(plan_file) and not args.has("refind"):
		plan=JSON.parse_string(FileAccess.get_file_as_string(plan_file))
		print("STORY plan from %s: %s seed %d" % [plan_file,plan.preset,int(plan.seed)])
	else:
		plan=_find(when)
		if plan.is_empty():printerr("STORY no storm found over %s (%s)" % [name_tag,when]);quit(3);return
		var f:=FileAccess.open(plan_file,FileAccess.WRITE);f.store_string(JSON.stringify(plan,"\t"));f.close()
	_print_plan()
	# How far the track runs on each way from the place with the points as they lie (a film stops
	# where it ends).
	for sgn in [1,-1]:
		var end:=_along(place.edge,place.s,1,4500.0*sgn)
		var d:=Vector2(place.point.x,place.point.z).distance_to(_xz(world.graph.position(end.edge,end.s)))
		print("STORY track %s: %.0f m straight-line reach for 4500 m asked (%s)" % ["+" if sgn>0 else "-",d,end.edge])
	if args.has("find-only"):quit();return
	var dir:="%s/%s-%s" % [out,name_tag,when]
	if args.has("film"):dir+="-film"
	elif args.has("trace"):dir+="-trace"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	# The railway at the first picture's clock; the stand-in loco at the place.
	world.clock_start=float(plan.times.before)-world.time
	var stand_in:=Train.new("LOOK",20.0);stand_in.lifecycle="active"
	world.trains.clear();world.trains[stand_in.id]=stand_in
	var at:=_along(place.edge,place.s,1,5.0)
	world.place_train(stand_in,at.edge,at.s,at.dir)
	stage=Node3D.new();stage.name="Look";root.add_child(stage)
	wv=preload("res://game/geographic_world.gd").new()
	wv.selected_train=stand_in.id
	wv.build(world,stage)
	cam=Camera3D.new();cam.far=Budget.VIEW_DISTANCE;cam.fov=float(args.get("fov","65"));cam.near=.1
	stage.add_child(cam);cam.make_current()
	lamp_car=Node3D.new();stage.add_child(lamp_car)
	NightLights.headlight(lamp_car,0.0,false)
	var streamer:=Streamer.new();streamer.wv=wv;stage.add_child(streamer)
	game=Stand.new();game.name="WeatherGame";game.wv=wv;game.world=world;game.cam=cam
	root.add_child(game)
	var haze: Dictionary=Budget.haze(2200.0,wv.get("horizon")!=null)
	var views:=_views()
	_aim(place,views[0][1])
	await _settle(true)
	Driver.hand_seed(int(plan.seed))
	Weather.apply(game,str(plan.preset),haze)
	for k in 10:await process_frame
	_switches()
	if args.has("film") or args.has("trace"):
		await _run_film(place,dir)
		quit();return
	var frames:=[]
	var order:=_order()
	for i in order.size():
		var step: Array=order[i]
		var clock: float=float(plan.times[step[0]])
		# The ground water map (game/weather_ground.gd) steps a jump of the clock up to 15 minutes a
		# minute at a time and replays a longer one's whole history; map_ready says when it is in.
		world.clock_start=clock-world.time
		var driver=game.get_node("Weather")
		driver.snap()
		# The worker's sample comes in and snaps; the rain's particles fill; the sky redraws.
		for k in 30:await process_frame
		wv.update_environment(true)
		for k in 120:await process_frame
		var shots:=[]
		var ready_all:=true
		for v in views:
			_aim(place,v[1])
			for k in 8:await process_frame
			ready_all=await _ground_ready() and ready_all
			# Scenery still streaming in round the camera (a view far from the last): wait, 20 s at most.
			var until:=Time.get_ticks_msec()+20000
			while (wv.loading or wv.has_pending_work()) and Time.get_ticks_msec()<until:await process_frame
			await _calm()
			var file:="%s/%02d-%s-%s.png" % [dir,i,step[0],v[0]]
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(file)
			shots.append({view=v[0],file=ProjectSettings.globalize_path(file)})
		var eye:=Vector2(cam.global_position.x+wv.coordinate_origin.x,cam.global_position.z+wv.coordinate_origin.z)
		var record:=_record(step[0],clock,eye)
		record.shots=shots
		record.map_ready=ready_all
		frames.append(record)
		print("STORY %s %-11s %s  rain %.2f (field %.2f)  wet %.2f puddles %.2f (field %.2f / %.2f)  ground %s  dark %.2f gloom %.2f" % [name_tag,step[0],_hhmm(clock),
			record.rain,record.field_rain,record.wetness,record.puddles,record.field_wet,record.field_puddles,str(record.get("ground","-")),record.darkness,record.gloom])
	var index:={place=name_tag,at=str(args.at),when=when,preset=plan.preset,seed=plan.seed,commit=_commit(),taken=Time.get_datetime_string_from_system(),
		views=views.map(func(v):return v[0]),frames=frames}
	var f2:=FileAccess.open("%s/frames.json" % dir,FileAccess.WRITE);f2.store_string(JSON.stringify(index,"\t"));f2.close()
	print("STORY done -> ",ProjectSettings.globalize_path(dir))
	quit()

## --red-lights: at each film picture, the red lights within 400 m of the camera (whose light
## is a red wash on the ground?).
func _red_lights(label: String) -> void:
	for node in root.find_children("*","Light3D",true,false):
		var l: Light3D=node
		if not l.is_visible_in_tree() or l.light_energy<=0.0:continue
		if l.light_color.r<=2.0*maxf(l.light_color.g,.05):continue
		var d:=l.global_position.distance_to(cam.global_position)
		if d>400.0:continue
		var reach:=float(l.get("omni_range")) if l is OmniLight3D else (float(l.get("spot_range")) if l is SpotLight3D else -1.0)
		print("STORY red light at %s: %s (%s) %.0f m away, energy %.2f, range %.0f" % [label,l.get_path(),l.get_class(),d,l.light_energy,reach])
	# Decals tint everything under them, grass and rails too.
	for node in root.find_children("*","Decal",true,false):
		var dc: Decal=node
		if not dc.is_visible_in_tree():continue
		var dd:=dc.global_position.distance_to(cam.global_position)
		if dd>150.0:continue
		print("STORY decal at %s: %s %.0f m away, size %s, modulate %s, emission %.2f" % [label,dc.get_path(),dd,str(dc.size),str(dc.modulate),dc.emission_energy])

## Diagnostics: --no-reflections (the wet surfaces reflect no lamps or signal lenses:
## game/weather_reflections.gd kept empty), --no-halos (signal lens glows hidden),
## --no-lamp (the stand-in loco's headlight off), --no-glow (the environment's bloom off).
func _switches() -> void:
	if args.has("no-reflections"):
		var wet: Node=root.find_child("WeatherWet",true,false)
		if wet!=null and wet.get("reflections")!=null:wet.reflections.wv=null
		print("STORY switch: no lamp reflections on wet surfaces (%s)" % ("done" if wet!=null else "WeatherWet not found"))
	if args.has("no-halos"):
		var n:=0
		for node in root.find_children("*","GeometryInstance3D",true,false):
			var m=(node as GeometryInstance3D).material_override
			# The glow is the lit lens material's next pass (game/signal_asset.gd).
			if m is ShaderMaterial and m.next_pass is ShaderMaterial and m.next_pass.shader!=null and str(m.next_pass.shader.resource_path).ends_with("signal_lens_halo.gdshader"):m.next_pass=null;n+=1
		print("STORY switch: %d signal lens glows hidden" % n)
	if args.has("no-glow"):
		for node in root.find_children("*","WorldEnvironment",true,false):
			if node.environment!=null:node.environment.glow_enabled=false
		var envs:=0
		if wv.get("day_night")!=null and wv.day_night.get("environment")!=null:wv.day_night.environment.glow_enabled=false;envs+=1
		print("STORY switch: glow (bloom) off")
	if args.has("no-lamp"):
		for node in lamp_car.find_children("*","Light3D",true,false):node.visible=false
		print("STORY switch: stand-in headlight off")

## The values under a picture: the weather the driver shows at the camera and the field's own
## (the ground from its history), and the ground map's if it exists.
func _record(label: String,clock: float,eye: Vector2) -> Dictionary:
	var field=WeatherState.field
	var s: Dictionary=field.sample(eye,clock)
	var g: Vector2=field.ground(eye,clock)
	var r:={label=label,clock=clock,time=_hhmm(clock),rain=WeatherState.rain,field_rain=float(s.rain),wetness=WeatherState.wetness,puddles=WeatherState.puddles,
		field_wet=g.x,field_puddles=g.y,darkness=WeatherState.darkness,gloom=WeatherState.gloom,level=WeatherState.level,
		rain_1h=field.recent_rain(eye,clock,3600.0)}
	var ground=_ground_at(eye)
	if ground!=null:r.ground=[snappedf(ground.r,.01),snappedf(ground.g,.01),snappedf(ground.b,.01),snappedf(ground.a,.01)]
	return r

## WeatherGround.at(scene_xz) once the GROUND agent's map exists (the camera's place in the
## scene's rebased frame); null before.
func _ground_at(eye: Vector2):
	if not ResourceLoader.exists(GROUND_SCRIPT):return null
	var script: Script=load(GROUND_SCRIPT)
	for m in script.get_script_method_list():
		if str(m.name)=="at":
			var scene_xz:=Vector2(eye.x-wv.coordinate_origin.x,eye.y-wv.coordinate_origin.z)
			var c=script.call("at",scene_xz)
			if c is Color:return c
	return null

## Waits out a lightning flash (a picture lit by a strike is not the storm's light).
func _calm() -> void:
	var lightning=game.get_node("Weather").lightning
	for k in 240:
		if WeatherState.flash<.01 and (lightning.get("_strike")==null or lightning._strike.is_empty()):return
		await process_frame

## The steps in time order, with the 1-hour picture only if it still rains then.
func _order() -> Array:
	var out:=[]
	for step in STEPS:
		if args.has("only") and step[0] not in str(args.only).split(","):continue
		if plan.times.has(step[0]):out.append(step)
	out.sort_custom(func(x,y):return float(plan.times[x[0]])<float(plan.times[y[0]]))
	return out

## Seeds of the preset from --seed on: the first storms over the place in the window (dry for
## 45 minutes before, a peak of at least --min-peak, ending within the search), best of the
## first few found.
func _find(when: String) -> Dictionary:
	var preset: String=str(args.get("preset","severe" if when=="day" else "stormy_night"))
	var win: String=str(args.get("window","11:00-17:30" if when=="day" else "19:30-25:30"))
	var w0:=_clock(win.get_slice("-",0));var w1:=_clock(win.get_slice("-",1))
	if w1<w0:w1+=86400.0
	if args.has("window-from"):w0=float(args["window-from"]);w1=float(args["window-to"])
	var min_peak: float=float(args.get("min-peak",".6"))
	var from:=int(args.get("seed","1"));var tries:=int(args.get("tries","300"))
	var t0:=w0-3600.0;var t1:=w1+4.0*3600.0
	var n:=int((t1-t0)/60.0)
	var best:={};var found:=0
	var began:=Time.get_ticks_msec()
	for k in tries:
		var seed:=from+k
		var f:=Field.make(preset,seed)
		var series:=PackedFloat32Array();series.resize(n)
		for i in n:series[i]=float(f.sample(place_xz,t0+i*60.0).rain)
		var i:=int((w0-t0)/60.0)
		var last:=int((w1-t0)/60.0)
		while i<=last:
			if series[i]>=.08 and _max(series,i-45,i-2)<.02:
				var j:=i+1
				while j<n-21 and _max(series,j,j+20)>=.04:j+=1
				if j>=n-21 or (j-i)<8:break
				var pk:=i
				for m in range(i,j):if series[m]>series[pk]:pk=m
				var front_dir:=Vector2.ZERO
				if args.has("front") and series[pk]>=min_peak:
					front_dir=_leading_cell(f,t0+i*60.0)
				if series[pk]>=min_peak and (not args.has("front") or front_dir!=Vector2.ZERO):
					# Rain in the hour after the start, and the minutes it rains: a full storm.
					var score:=series[pk]+minf(float(j-i),75.0)/150.0
					var stop:=j-1
					while stop>pk and series[stop]<.05:stop-=1
					var plan_now:={preset=preset,seed=seed,score=score,peak_rain=series[pk],minutes=j-i,
						times={"before":t0+(i-30)*60.0,"front":t0+(i-3)*60.0,"edge":t0+i*60.0-45.0,"first-drops":t0+i*60.0+30.0,"2-min":t0+(i+2)*60.0,"10-min":t0+(i+10)*60.0,
							"peak":t0+pk*60.0,"stopping":t0+stop*60.0,"10-after":t0+(stop+10)*60.0,"30-after":t0+(stop+30)*60.0,"90-after":t0+(stop+90)*60.0}}
					if j-i>60 and _max(series,i+59,i+61)>=.05:plan_now.times["1-hour"]=t0+(i+60)*60.0
					if front_dir!=Vector2.ZERO:plan_now.front_dir=[front_dir.x,front_dir.y]
					# Too close to another anchor: the 2- and 10-minute pictures fold into the peak.
					for key in ["2-min","10-min"]:
						if absf(float(plan_now.times[key])-float(plan_now.times.peak))<45.0:plan_now.times.erase(key)
					if absf(float(plan_now.times.stopping)-float(plan_now.times.peak))<45.0:plan_now.times.stopping=float(plan_now.times.peak)+120.0
					found+=1
					if best.is_empty() or score>float(best.score):best=plan_now
				i=j
			i+=1
		if found>=6:break
	print("STORY search %s over %s: %d storms in %d ms" % [preset,name_tag,found,Time.get_ticks_msec()-began])
	return best

## --front: the cell whose rain begins at the place at `clock` is mature (age .3-.6) and the place
## lies on its leading side (the direction from its centre within 60 degrees of its motion): its
## direction of motion, else zero.
func _leading_cell(f,clock: float) -> Vector2:
	for c: Dictionary in f.cells_near(place_xz,clock,1500.0):
		if float(c.rain)<.2 or float(c.distance)>300.0:continue
		var v: Vector2=c.velocity
		if v.length()<.5:continue
		var to_place:=(place_xz-Vector2(c.centre)).normalized()
		var age:=float(c.age)
		if age>=.3 and age<=.6 and to_place.dot(v.normalized())>.5:return v.normalized()
	return Vector2.ZERO

static func _max(series: PackedFloat32Array,a: int,b: int) -> float:
	var m:=0.0
	for i in range(maxi(a,0),mini(b,series.size())):m=maxf(m,series[i])
	return m

func _print_plan() -> void:
	var parts:=[]
	for step in _order():parts.append("%s %s" % [step[0],_hhmm(float(plan.times[step[0]]))])
	print("STORY %s: %s seed %d, peak %.2f, %d min of rain: %s" % [name_tag,plan.preset,int(plan.seed),float(plan.peak_rain),int(plan.minutes),", ".join(parts)])

## `label=spec` views from --views.
func _views() -> Array:
	var out:=[]
	for item in str(args.get("views","platform=platform")).split(";",false):
		var label:=item.get_slice("=",0) if "=" in item else item
		var spec:=item.substr(item.find("=")+1) if "=" in item else item
		out.append([label,spec])
	return out

## A named view of weather_look, or `side,up,along>side,up,along` from the place.
func _aim(place: Dictionary,spec: String) -> void:
	if not (">" in spec):
		_frame(place,spec,0.0);return
	var g: TrackGraph=world.graph
	var f: Vector3=g.tangent(place.edge,place.s,1);f.y=0;f=f.normalized()
	var side:=f.cross(Vector3.UP)
	var e:=spec.get_slice(">",0).split(",");var t:=spec.get_slice(">",1).split(",")
	var p: Vector3=place.point
	var eye:=p+side*float(e[0])+Vector3.UP*float(e[1])+f*float(e[2])
	var target:=p+side*float(t[0])+Vector3.UP*float(t[1])+f*float(t[2])
	# Never under the ground: the eye at least 1.6 m over the terrain's height where known.
	cam.global_position=eye-wv.coordinate_origin
	cam.look_at(target-wv.coordinate_origin,Vector3.UP)
	lamp_car.global_transform=Transform3D(Basis.looking_at(f,Vector3.UP),p+Vector3.UP*RAIL_TOP-wv.coordinate_origin)

## The camera runs along the track into the storm with the clock (or stands, for --trace alone),
## pictures every --film-every s; every frame's time kept for the trace.
func _run_film(place: Dictionary,dir: String) -> void:
	var g: TrackGraph=world.graph
	var speed: float=float(args.get("speed","30")) if args.has("film") else 0.0
	var seconds: float=float(args.get("film",args.get("trace","120")))
	var from_label: String=str(args.get("film-from","first-drops"))
	var lead: float=float(args.get("film-lead","120"))
	var clock0: float=float(plan.times[from_label])-lead
	# Toward the storm: the direction along the track where it rains first, a minute after the start.
	var dir_sign:=1
	var tan2:=_xz(g.tangent(place.edge,place.s,1)).normalized()*2000.0
	var fa: Dictionary=WeatherState.field.sample(_xz(place.point)+tan2,clock0) if WeatherState.field!=null else {rain=0.0}
	var fb: Dictionary=WeatherState.field.sample(_xz(place.point)-tan2,clock0) if WeatherState.field!=null else {rain=0.0}
	if float(fb.rain)>float(fa.rain):dir_sign=-1
	var view: String=str(args.get("film-view","cab"))
	var every: float=float(args.get("film-every","4"))
	# Running toward the rain, at the place as the first drops fall there: it starts speed x lead
	# behind the place (as far as the track runs back with the points as they lie).
	var back_end:=_along(place.edge,place.s,1,-dir_sign*speed*lead)
	var room:=Vector2(place.point.x,place.point.z).distance_to(_xz(g.position(back_end.edge,back_end.s)))
	var start_back:=-minf(speed*lead,maxf(room-30.0,0.0))
	world.clock_start=clock0-world.time
	var driver=game.get_node("Weather")
	_film_camera(place,dir_sign,start_back,view)
	driver.snap()
	for k in 30:await process_frame
	wv.update_environment(true)
	await _settle(false)
	for k in 120:await process_frame
	var times:=PackedFloat32Array()
	var weather_us:=PackedInt32Array()
	var t:=0.0;var next_shot:=0.0;var n:=0
	var last:=Time.get_ticks_usec()
	var frames:=[]
	while t<seconds:
		var now:=Time.get_ticks_usec()
		var dt:=float(now-last)*.000001;last=now
		if n>0:times.append(dt*1000.0);weather_us.append(int(driver.cost_us))
		n+=1
		# The clock runs at one second a second of the run, whatever the frame time.
		var step:=1.0/60.0
		t+=step
		world.clock_start=clock0+t-world.time
		_film_camera(place,dir_sign,start_back+speed*t,view)
		if args.has("film") and t>=next_shot:
			next_shot+=every
			var shots:=[]
			if speed==0.0 and args.has("views"):
				for v in _views():
					_aim_front(place,v[1])
					await RenderingServer.frame_post_draw
					var vfile:="%s/%03d-%s.png" % [dir,frames.size(),v[0]]
					root.get_texture().get_image().save_png(vfile)
					shots.append({view=v[0],file=ProjectSettings.globalize_path(vfile)})
			else:
				await RenderingServer.frame_post_draw
				var file:="%s/%03d-%s.png" % [dir,frames.size(),view]
				root.get_texture().get_image().save_png(file)
				shots.append({view=view,file=ProjectSettings.globalize_path(file)})
			var eye:=Vector2(cam.global_position.x+wv.coordinate_origin.x,cam.global_position.z+wv.coordinate_origin.z)
			var rec:=_record("t%+ds" % roundi(t-lead),clock0+t,eye)
			if args.has("red-lights"):_red_lights(rec.label)
			rec.shots=shots
			frames.append(rec)
			print("STORY film %s %s rain %.2f wet %.2f puddles %.2f" % [rec.label,rec.time,rec.rain,rec.wetness,rec.puddles])
		else:
			await process_frame
	var sorted:=Array(times);sorted.sort()
	var worst:=0.0
	for x in times:worst=maxf(worst,x)
	print("STORY trace %d frames: median %.2f ms, p99 %.2f, worst %.2f; weather driver main thread median %d us" % [times.size(),sorted[sorted.size()/2],sorted[int(sorted.size()*.99)],worst,Array(weather_us)[weather_us.size()/2] if weather_us.size()>0 else 0])
	var index:={place=name_tag,at=str(args.at),when=str(args.get("when","day")),preset=plan.preset,seed=plan.seed,commit=_commit(),taken=Time.get_datetime_string_from_system(),views=[view],frames=frames,
		trace_ms=Array(times),weather_us=Array(weather_us),speed=speed,from=from_label}
	var f2:=FileAccess.open("%s/frames.json" % dir,FileAccess.WRITE);f2.store_string(JSON.stringify(index));f2.close()
	print("STORY done -> ",ProjectSettings.globalize_path(dir))

## A standing film's view: `along` (from 3 m up, looking where the front goes, so it comes from
## behind and crosses the view away from the camera), `against` (looking at the front coming),
## `side` (across its path), else as _aim.
func _aim_front(place: Dictionary,spec: String) -> void:
	var high:=spec.ends_with("15")
	var kind:=spec.trim_suffix("15")
	if not plan.has("front_dir") or kind not in ["along","against","side"]:
		_aim(place,spec);return
	var d:=Vector3(float(plan.front_dir[0]),0,float(plan.front_dir[1]))
	if kind=="against":d=-d
	if kind=="side":d=d.cross(Vector3.UP)
	var p: Vector3=place.point
	# `along15` and so on: from 15 m up, looking further and steeper down (a field's whole width).
	var up:=15.0 if high else float(args.get("front-eye","4"))
	var eye:=p+Vector3.UP*up-d*20.0
	cam.global_position=eye-wv.coordinate_origin
	cam.look_at(eye+d*200.0-Vector3.UP*(40.0 if high else 12.0)-wv.coordinate_origin,Vector3.UP)

func _film_camera(place: Dictionary,dir_sign: int,metres: float,view: String) -> void:
	var g: TrackGraph=world.graph
	var at:=_along(place.edge,place.s,1,metres*dir_sign)
	var rail: Vector3=g.position(at.edge,at.s)
	var ahead: Vector3=g.tangent(at.edge,at.s,at.dir)*float(dir_sign)
	var flat:=Vector3(ahead.x,0,ahead.z).normalized()
	var origin: Vector3=wv.coordinate_origin
	lamp_car.global_transform=Transform3D(Basis.looking_at(flat,Vector3.UP),rail+Vector3.UP*RAIL_TOP-origin+flat*1.5)
	var eye:=rail+Vector3.UP*(RAIL_TOP+CAB_HEIGHT);var target:=eye+flat*50.0-Vector3.UP*1.5
	if view=="headout":
		var right:=flat.cross(Vector3.UP)
		eye=rail+Vector3.UP*(RAIL_TOP+3.6)-right*1.75+flat*.2
		target=eye+flat*40.0-right*1.2-Vector3.UP*2.2
	cam.global_position=eye-origin
	cam.look_at(target-origin,Vector3.UP)

## weather_look's places, and look.gd's level crossings (lc#<n>, lc:<id>) and map positions
## (xz:<x>,<z>; the nearest track gives the frame).
func _place(text: String) -> Dictionary:
	var g: TrackGraph=world.graph
	if text.begins_with("lc:") or text.begins_with("lc#"):
		var all:=preload("res://game/level_crossing_view.gd").jobs().filter(func(j):return j.item=="level_crossing")
		var job: Dictionary={}
		if text.begins_with("lc#"):
			var n:=text.trim_prefix("lc#").to_int()
			if n>=0 and n<all.size():job=all[n]
		else:
			for j in all:
				if j.id==text:job=j;break
		if job.is_empty():return {}
		var near:=_nearest(job.point)
		return {tag=text.replace(":","_").replace("#","_"),point=job.point,edge=near.edge,s=near.s}
	if text.begins_with("xz:"):
		var xz:=text.trim_prefix("xz:").split(",")
		var p:=Vector3(xz[0].to_float(),0,xz[1].to_float())
		var near:=_nearest(p)
		p.y=g.position(near.edge,near.s).y
		return {tag="xz_%d_%d" % [roundi(p.x),roundi(p.z)],point=p,edge=near.edge,s=near.s}
	return super._place(text)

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
	return {edge=edge,s=s}

static func _xz(p: Vector3) -> Vector2:
	return Vector2(p.x,p.z)

static func _hhmm(clock: float) -> String:
	var c:=fposmod(clock,86400.0)
	return "%02d:%02d" % [int(c/3600.0),int(fmod(c,3600.0)/60.0)]

static func _commit() -> String:
	var out:=[]
	var code:=OS.execute("git",["-C",ProjectSettings.globalize_path("res://"),"rev-parse","--short","HEAD"],out)
	# The review's R119 reference copy is not a repository.
	if code!=0 or out.is_empty():return "R119 (reference copy)"
	return str(out[0]).strip_edges()
