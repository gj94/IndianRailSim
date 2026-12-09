extends SceneTree
## The sky over the weather map, without a railway (docs/weather.md "Sky, light and
## lightning"): the game's sky, light and lightning (game/day_night.gd, game/weather_lightning.gd)
## over a flat plain, with a weather field (game/weather_field.gd) and a camera placed against
## one of its cells. Windowed (it renders). Check for a running game first (house rule).
##
##   <godot> --path . --resolution 1600x900 --script res://tools/weather_sky_look.gd -- [options]
##
## --preset=<id>       field preset (default ghat_storms); --seed=<n> (default 7)
## --time=HH:MM        railway clock of day (default 15:00); --day=<n> which day (default 0)
## --cell=storm|shower the strongest storm (most storm) or the biggest shower (most rain) in the
##                     box round the railway at that time (default storm)
## --run=40,20,10,5,2,0,-1   where the camera stands: km from the cell's rim on its downwind
##                     side (it is coming towards you); 0 under the rim, -1 under the core
## --views=toward,away,up    toward the cell (a little up), away from it, up into it
## --strike            each position: a lightning strike in the cell, picture at its brightest
## --gpu               each position: GPU ms with the cells in the sky and with none (A/B), and
##                     the main thread's share (µs) of the cells' upload
## --sun=behind_me|behind_it  stand on the cell's sunny side or the side away from the sun
## --line              a line of cells instead: the longest chain of three or more rain cells whose
##                     centres are within 25 km of the next, from 10 km off its side and off its end
## --fixed=<level>     no field: a fixed level (the sky as before), for comparing
## --sky=<res path>    another sky shader (as it was before a change, or one being worked on)
## --dome=<res path>   another lightning dome shader
## --hold=<s>         stay that long at each place looking toward the cell (GPU A/B by env)
## --plain=<km>       a plain that wide with low and high hills out to 30 km and the game's far haze
##                     (the rain veils over far land, game/weather_air.gd)
## --out=<folder>      default res://.local/weather-map-shots/sky
const WeatherState := preload("res://game/weather_state.gd")
const Weather := preload("res://game/weather.gd")
const Cells := preload("res://game/weather_sky_cells.gd")
const Field := preload("res://game/weather_field.gd")
var args := {}
var wv
var dn
var cam: Camera3D
var lightning
var driver: LabDriver

## What the lightning reads of the weather's writer.
class LabDriver extends Node:
	var look: Dictionary = {}
	var game = null
	var rain_view = null
	var dn
	func _day_night():
		return dn

func _initialize() -> void:call_deferred("run")

func run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--") and "=" in a:args[a.get_slice("=",0).trim_prefix("--")]=a.substr(a.find("=")+1)
		elif a.begins_with("--"):args[a.trim_prefix("--")]=true
	var out: String=str(args.get("out","res://.local/weather-map-shots/sky"))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	var stage:=Node3D.new();stage.name="SkyLab";root.add_child(stage)
	wv=preload("res://game/world_view.gd").new()
	wv.root=stage
	wv._build_environment()
	dn=wv.day_night
	# --sky=<res path>: another sky shader (the one before a change), for a cost A/B.
	if args.has("sky"):dn.sky_material.shader=load(str(args.sky))
	# A plain to stand on: dark wet green, to the far plane.
	var ground:=MeshInstance3D.new();var plane:=PlaneMesh.new();plane.size=Vector2(6000,6000);ground.mesh=plane
	var gm:=StandardMaterial3D.new();gm.albedo_color=Color(.10,.16,.07);gm.roughness=.85;ground.material_override=gm
	stage.add_child(ground)
	# A few palms' worth of posts for scale.
	for i in 24:
		var post:=MeshInstance3D.new();var box:=BoxMesh.new();box.size=Vector3(.6,9.0+3.0*sin(i*1.7),.6);post.mesh=box
		post.material_override=gm;post.position=Vector3(cos(i*.9)*(60.0+i*9.0),box.size.y*.5,sin(i*.9)*(60.0+i*9.0));stage.add_child(post)
	cam=Camera3D.new();cam.far=2200.0;cam.fov=75.0;cam.near=.1;cam.position=Vector3(0,4.4,0)
	# --plain=<km>: a plain that wide with hills on it out to the horizon's distance (the veils of
	# rain over far land, game/weather_air.gd), and the far haze the game has with its horizon.
	if args.has("plain"):
		var size:=float(args.plain)*1000.0
		plane.size=Vector2(size,size);plane.subdivide_width=0;plane.subdivide_depth=0
		cam.far=minf(size*.5,45000.0)
		var hz: Dictionary=preload("res://game/railway_render_budget.gd").haze(2200.0,true)
		dn.environment.fog_depth_begin=hz.begin;dn.environment.fog_depth_end=hz.end
		dn.environment.fog_depth_curve=hz.curve;dn.environment.fog_density=hz.density
		var hill_mat:=StandardMaterial3D.new();hill_mat.albedo_color=Color(.09,.14,.07);hill_mat.roughness=.9
		for i in 26:
			var hill:=MeshInstance3D.new();var dome:=SphereMesh.new();dome.radial_segments=48;dome.rings=24
			hill.mesh=dome;hill.material_override=hill_mat
			var r:=lerpf(3000.0,9000.0,fposmod(i*.618,1.0))
			var d:=lerpf(6000.0,30000.0,fposmod(i*.382+.1,1.0))
			var a:=i*TAU/26.0+.3*sin(i*2.3)
			hill.scale=Vector3(r,lerpf(350.0,1400.0,fposmod(i*.7549,1.0))*2.0,r*.6)
			hill.position=Vector3(sin(a)*d,0.0,cos(a)*d);hill.rotation.y=a
			stage.add_child(hill)
	stage.add_child(cam);cam.make_current()
	driver=LabDriver.new();driver.dn=dn;stage.add_child(driver)
	lightning=preload("res://game/weather_lightning.gd").new();lightning.driver=driver;stage.add_child(lightning)
	if args.has("dome"):lightning.material.shader=load(str(args.dome))
	if args.has("gpu"):
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(),true)
	var parts:=str(args.get("time","15:00")).split(":")
	var clock:=float(args.get("day","0"))*86400.0+parts[0].to_int()*3600.0+(parts[1].to_int()*60.0 if parts.size()>1 else 0.0)
	var tag:="%s-%s" % [str(args.get("preset","ghat_storms")) if not args.has("fixed") else "fixed-"+str(args.fixed),str(args.get("time","15:00")).replace(":","")]
	var views:=str(args.get("views","toward,away,up")).split(",",false)
	if args.has("fixed"):
		WeatherState.field=null;WeatherState.cells=[]
		_look_fixed(str(args.fixed),clock)
		for i in 30:await process_frame
		for view in views:
			_aim(view,0.0)
			await _shoot("%s/%s-%s.png" % [out,tag,view])
		if args.has("gpu"):await _gpu(tag)
		quit();return
	if args.has("debug"):dn.sky_material.set_shader_parameter("cell_debug",int(args.debug) if str(args.debug).is_valid_int() else 1)
	var field=Field.make(str(args.get("preset","ghat_storms")),int(args.get("seed","7")))
	if args.has("line"):
		await _line(field,clock,out)
		quit();return
	var cell:=_find(field,clock,str(args.get("cell","storm")))
	if cell.is_empty():printerr("SKYLAB no cell at that time");quit(2);return
	print("SKYLAB cell %d at (%.0f, %.0f) km radius %.1f km core %.1f rain %.2f storm %.2f top %.0f m" % [cell.id,cell.centre.x/1000,cell.centre.y/1000,cell.radius/1000,cell.core/1000,cell.rain,cell.storm,cell.top])
	var v: Vector2=cell.velocity
	var downwind:=v.normalized() if v.length()>.01 else Vector2(.88,-.47)
	# --sun=behind_me / behind_it: stand on the cell's sunny side (the sun at your back) or its
	# far side (looking towards the sun through it), instead of downwind of it.
	if args.has("sun"):
		dn.update(clock,true)
		var to_sun:=Vector2(dn.state.sun.x,dn.state.sun.z).normalized()
		downwind=to_sun if str(args.sun)=="behind_me" else -to_sun
	for km_text in str(args.get("run","40,20,10,5,2,0,-1")).split(",",false):
		var km:=km_text.to_float()
		var place: Vector2=Vector2(cell.centre)+downwind*(float(cell.core)*.3 if km<0.0 else float(cell.radius)+km*1000.0)
		_place(field,place,clock)
		dn.update(clock,true)
		for i in 12:await process_frame
		dn.update(clock+.001,true) # the cubemap takes the cells
		for i in 30:await process_frame
		var s: Dictionary=field.sample(place,clock)
		var b:=Cells.bearing(place,cell.centre)
		var p:=Cells.project(cell,place)
		print("SKYLAB at %s km: rain %.2f cover %.2f dark %.2f storm %.2f level %s; cell bearing %.0f deg, top %.1f deg, base %.1f deg, half width %.1f deg, cells %d" % [km_text,s.rain,s.cover,s.darkness,s.storm,s.level,rad_to_deg(b),rad_to_deg(p.top),rad_to_deg(p.base),rad_to_deg(p.half_width),WeatherState.cells.size()])
		for view in views:
			_aim(view,b)
			await _shoot("%s/%s-%skm-%s.png" % [out,tag,km_text,view])
		# --hold=<s>: stay this long at the place, looking toward the cell (for TRAIN_GAME_AIR_AB).
		if args.has("hold"):
			_aim("toward",b)
			# With TRAIN_GAME_AIR_AB the veil's A/B starts now (3 s from now), here.
			if OS.get_environment("TRAIN_GAME_AIR_AB")!="" and dn.get("air")!=null:dn.air._ab_start=Time.get_ticks_msec()*.001+3.0;dn.air._ab_frames=0;dn.air._ab={off=[],on=[]}
			var until:=Time.get_ticks_msec()+int(float(args.hold)*1000.0)
			while Time.get_ticks_msec()<until:await process_frame
		if args.has("strike"):
			_aim("toward",b)
			var asked: Dictionary=lightning._in_cell(dn.sky_cells,int(cell.id))
			if asked.is_empty():print("SKYLAB no storm to strike in")
			else:
				# Point the camera at the strike itself, then wait for the first stroke.
				_aim("toward",atan2(asked.direction.x,asked.direction.y))
				asked.bolt=true
				lightning._begin(asked)
				while not lightning._strike.is_empty() and float(lightning._strike.t)<.064:await process_frame
				await _shoot("%s/%s-%skm-strike.png" % [out,tag,km_text])
				print("SKYLAB strike %.1f km, thunder after %.0f s, veil %.2f" % [asked.distance/1000.0,Cells.thunder_delay(asked.distance),asked.veil])
				for i in 60:await process_frame
		if args.has("gpu"):await _gpu("%s-%skm" % [tag,km_text])
	quit()

func _shoot(file: String) -> void:
	for i in 3:await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(file)
	print("SKYLAB -> ",ProjectSettings.globalize_path(file))

func _aim(view: String,bearing: float) -> void:
	var yaw:=bearing+(PI if view=="away" else 0.0)
	var pitch:=deg_to_rad(60.0 if view=="up" else 6.0)
	var d:=Vector3(sin(yaw)*cos(pitch),sin(pitch),cos(yaw)*cos(pitch))
	cam.look_at(cam.position+d,Vector3.UP)

## The cell to look at: the most stormy (or the most rainy) alive over the railway's box.
func _find(field,clock: float,kind: String) -> Dictionary:
	var all: Array=field.cells_near(Vector2(35000.0,0.0),clock,260000.0)
	var best:={};var score:=-1.0
	for c: Dictionary in all:
		var s: float=(float(c.storm)*2.0+float(c.rain)) if kind=="storm" else float(c.rain)*float(c.radius)
		if float(c.rain)>.2 and s>score:score=s;best=c
	return best

## The weather at `place` as the writer would set it (the camera's sample), and the cells.
func _place(field,place: Vector2,clock: float) -> void:
	WeatherState.field=field;WeatherState.place=place
	WeatherState.cells=field.cells_near(place,clock,Field.CELLS_REACH);WeatherState.cells_clock=clock
	var s: Dictionary=field.sample(place,clock)
	WeatherState.rain=float(s.rain);WeatherState.darkness=float(s.darkness)
	# The look overhead: the rain's level, with the sky of the cloud overhead (it leads).
	var look:=Weather.blend(float(s.rain))
	var front:=Weather.blend(float(s.cloud))
	for key in Weather.LEAD_KEYS:look[key]=front[key]
	var cover: float=float(s.cover)
	if float(s.cloud)<.05:
		look.overcast=clampf((cover-.5)*1.6,0.0,.75);look.cover=cover;look.sun=lerpf(1.0,.3,look.overcast/.75)
	look.dark=float(s.darkness)
	_apply(look)
	# A fresh set of cells: no fading in from the last place.
	dn.sky_cells=Cells.new()
	dn.sky_material.set_shader_parameter("storm_cells",dn.sky_cells.texture)
	dn.sky_cells._work(WeatherState.cells,clock,place,clock,0.0)
	dn.sky_cells._image.set_data(Cells.WIDTH,Cells.ROWS,false,Image.FORMAT_RGBAF,dn.sky_cells._bytes)
	dn.sky_cells.texture.update(dn.sky_cells._image)
	dn.sky_cells.count=dn.sky_cells._count_next;dn.sky_cells.storms=dn.sky_cells._storms_next
	dn.sky_cells.strike_rate=dn.sky_cells._rate_next;dn.sky_cells.storms_clock=clock;dn.sky_cells.anchor=dn.sky_cells._anchor_next
	driver.look=look

func _look_fixed(level: String,clock: float) -> void:
	var look: Dictionary=Weather.preset(level).duplicate()
	WeatherState.rain=float(look.rain);WeatherState.darkness=float(look.dark)
	_apply(look)
	driver.look=look
	dn.update(clock,true)

func _apply(look: Dictionary) -> void:
	dn.weather=look
	var haze:={begin=1000.0,end=2050.0}
	if args.has("plain"):haze=preload("res://game/railway_render_budget.gd").haze(2200.0,true)
	var r:=Weather.haze_range_for(haze,float(look.fog),float(look.get("visibility",60000.0)),float(look.rain))
	dn.environment.fog_depth_begin=r.x;dn.environment.fog_depth_end=r.y

## GPU A/B: the sky with its cells and with none, toward the cell; and the main thread's tick.
func _gpu(tag: String) -> void:
	var rid:=root.get_viewport_rid()
	var results:={}
	for mode in ["cells","none","cells"]:
		dn.sky_material.set_shader_parameter("cell_count",Cells.SLOTS if mode=="cells" else 0)
		for i in 20:await process_frame
		var gpu:=[]
		for i in 200:
			await RenderingServer.frame_post_draw
			gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
		gpu.sort()
		results[mode]=gpu[gpu.size()/2]
		print("SKYGPU %s %s gpu median %.3f ms p95 %.3f" % [tag,mode,gpu[gpu.size()/2],gpu[int(gpu.size()*.95)]])
	dn.sky_material.set_shader_parameter("cell_count",dn.sky_cells.count)
	# The air over the land (game/weather_air.gd): the veil pass on and off.
	if dn.get("air")!=null:
		for mode in ["air","no-air","air"]:
			dn.air.enabled=mode=="air"
			for i in 20:await process_frame
			var g2:=[]
			for i in 200:
				await RenderingServer.frame_post_draw
				g2.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
			g2.sort()
			print("SKYGPU %s %s gpu median %.3f ms p95 %.3f" % [tag,mode,g2[g2.size()/2],g2[int(g2.size()*.95)]])
		dn.air.enabled=true
	# The main thread's part: tick every frame for 300 frames (uploads ten times a second).
	var costs:=[]
	var worst:=0
	for i in 300:
		await process_frame
		dn.update(dn._clock)
		costs.append(dn.sky_cells.cost_us);worst=maxi(worst,dn.sky_cells.cost_us)
	var total:=0
	for c in costs:total+=c
	print("SKYMAIN %s tick mean %.1f us, worst %d us" % [tag,float(total)/costs.size(),worst])

## A squall line or clump: the longest chain of rain cells, each within 25 km of the next.
func _line(field,clock: float,out: String) -> void:
	var all: Array=field.cells_near(Vector2(35000.0,0.0),clock,260000.0)
	var rainy:=[]
	for c: Dictionary in all:
		if float(c.rain)>.25:rainy.append(c)
	var best:=[]
	for start: Dictionary in rainy:
		var chain:=[start];var used:={start.id:true}
		while true:
			var tail: Dictionary=chain[-1];var next:={};var nd:=INF
			for c: Dictionary in rainy:
				if used.has(c.id):continue
				var d:=Vector2(c.centre).distance_to(tail.centre)
				if d<25000.0 and d<nd:nd=d;next=c
			if next.is_empty():break
			chain.append(next);used[next.id]=true
		if chain.size()>best.size():best=chain
	if best.size()<3:print("SKYLAB no line of three cells at this time");return
	var a: Vector2=best[0].centre;var b: Vector2=best[-1].centre
	var along:=(b-a).normalized();var side:=Vector2(-along.y,along.x)
	var mid:=(a+b)*.5
	var half_w:=0.0
	for c: Dictionary in best:
		print("SKYLAB line cell %d at (%.1f, %.1f) km, %.1f x %.1f km, rain %.2f, storm %.2f, top %.0f m" % [c.id,c.centre.x/1000,c.centre.y/1000,float(c.get("length",c.radius))*.002,float(c.get("width",c.radius))*.002,c.rain,c.storm,c.top])
		half_w=maxf(half_w,absf((Vector2(c.centre)-mid).dot(side))+float(c.radius))
	var tag:="%s-%s-line" % [str(args.get("preset","ghat_storms")),str(args.get("time","15:00")).replace(":","")]
	var spots:=[["side",mid+side*(half_w+10000.0),mid],["end",b+along*(float(best[-1].radius)+10000.0),mid]]
	for spot in spots:
		var place: Vector2=spot[1]
		_place(field,place,clock)
		dn.update(clock,true)
		for i in 12:await process_frame
		dn.update(clock+.001,true)
		for i in 30:await process_frame
		var bearing:=Cells.bearing(place,spot[2])
		print("SKYLAB line %s: at (%.1f, %.1f) km looking %.0f deg" % [spot[0],place.x/1000,place.y/1000,rad_to_deg(bearing)])
		_aim("toward",bearing)
		await _shoot("%s/%s-%s.png" % [out,tag,spot[0]])
