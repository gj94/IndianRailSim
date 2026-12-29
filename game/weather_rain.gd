extends Node3D
## The rain you see (docs/weather.md), made by game/weather_driver.gd behind the loading screen.
## Presentation only.
##  - Drops: two boxes of GPU particles that travel with the camera, a dense near one
##    (about 26 m across) and a sparse far one (90 m) hollow where the near one is. Drops
##    live in world space and wrap round their box (game/shaders/weather_rain_drops.gdshader).
##    Each is drawn as a lit streak along its velocity relative to the camera
##    (weather_rain_streak.gdshader): slanted by the wind, swinging with gusts, stretched
##    into lines rushing past a fast train, seen at night only where light falls on it.
##  - A heightfield collider over the camera's surroundings (re-taken as the camera moves
##    on) stops drops on the ground, platforms, canopies, roofs and the hill over a tunnel,
##    and tells the splash probes where the surface is.
##  - Splashes (weather_rain_splash.gdshader, weather_splash_draw.gdshader) on whatever
##    faces the sky near the camera.
##  - The rain curtain: a world fog volume (weather_rain_curtain.gdshader) adds sheets of
##    rain to the volumetric haze in medium rain and heavier.
##  - Spray and mist thrown up by trains at speed: game/weather_spray.gd.
## Inside a cab or a coach the rain stops at the vehicle's own outline (no drop falls
## through the cab), so it shows through the windscreen and the windows right up to them.
const PoolJob := preload("res://game/pool_job.gd")
const WeatherState := preload("res://game/weather_state.gd")
const NEAR := 32000
const FAR := 30000
const SPLASHES := 5200
## A splash lives SPLASH_LIFE of its slot's SPLASH_CYCLE seconds, within SPLASH_RADIUS of the eye.
const SPLASH_LIFE := .30
const SPLASH_CYCLE := .42
const SPLASH_RADIUS := 13.0
const NEAR_HALF := Vector3(13.0,10.0,13.0)
const FAR_HALF := Vector3(34.0,20.0,34.0)
## The collider: 84 m square, 64 m tall; re-taken when the camera is 14 m from its middle.
const FIELD_SIZE := Vector3(84.0,64.0,84.0)
const FIELD_STEP := 14.0
## Render layer of the rain's particles (bit 20): the collider acts on these alone.
const LAYER := 1 << 19
var driver
var game
var near: GPUParticles3D
var far: GPUParticles3D
var splashes: GPUParticles3D
var field: GPUParticlesCollisionHeightField3D
var curtain: FogVolume
var spray
var beams
var streak_near: ShaderMaterial
var streak_far: ShaderMaterial
var splash_draw: ShaderMaterial
var drops_near: ShaderMaterial
var drops_far: ShaderMaterial
var splash_probe: ShaderMaterial
var curtain_material: ShaderMaterial
var _drift := Vector3.ZERO
## Rain through temporal AA (game/weather_rain_taa.gd), on the camera's compositor.
var taa_pass
## The windows that mirror a lit coach (game/night_mirror.gd) mark their pixels for it too, in the dry as well.
static var marks_wanted := false
var _marks := false
var _taa_camera: Camera3D
var _field_at := Vector3(INF,INF,INF)
var _boxes := {}
var _off := false
## The camera is in a cab or a coach (lightning lights the inside less: game/weather_lightning.gd).
var camera_inside := false
## Development: switch parts off for A/B (--weather-parts=near,far,splash,curtain,spray).
static var parts := {near=true,far=true,splash=true,curtain=true,spray=true,beams=true}
## Development: `--weather-tune=light_gain=6,exposure=.03` overrides streak and splash shader
## parameters for this run (tuning by eye; tools/weather_look.gd).
var _tune := {}
## The streaks' light gain: a raindrop is a little lens, so in lamp or beam light it glints
## far brighter than the lit ground beside it (the gain), but never blows out (the shader
## saturates it).
const LIGHT_GAIN := 14.0

func _ready() -> void:
	top_level=true
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--weather-tune="):
			for pair in argument.trim_prefix("--weather-tune=").split(",",false):
				var kv:=pair.split("=")
				if kv.size()==2:_tune[kv[0]]=str_to_var(kv[1])
		if argument.begins_with("--weather-taa-debug"):
			taa_pass=preload("res://game/weather_rain_taa.gd").new();taa_pass.debug=2 if argument.ends_with("=alpha") else 1
		if argument.begins_with("--weather-parts="):
			var on:=argument.trim_prefix("--weather-parts=").split(",",false)
			for key in parts:parts[key]=key in on
	var drops:=preload("res://game/shaders/weather_rain_drops.gdshader")
	var streak:=preload("res://game/shaders/weather_rain_streak.gdshader")
	drops_near=_material(drops);drops_far=_material(drops)
	streak_near=_material(streak);streak_far=_material(streak)
	near=_particles("RainNear",NEAR,drops_near,streak_near,NEAR_HALF)
	far=_particles("RainFar",FAR,drops_far,streak_far,FAR_HALF)
	streak_far.set_shader_parameter("hollow_half",NEAR_HALF)
	streak_far.set_shader_parameter("drop_width",.0024)
	field=GPUParticlesCollisionHeightField3D.new();field.name="RainField"
	field.size=FIELD_SIZE
	field.resolution=GPUParticlesCollisionHeightField3D.RESOLUTION_512
	field.update_mode=GPUParticlesCollisionHeightField3D.UPDATE_MODE_WHEN_MOVED
	field.follow_camera_enabled=false
	field.cull_mask=LAYER
	field.heightfield_mask=0xFFFFF & ~preload("res://game/geographic_mesh.gd").LIGHT_ONLY_LAYER
	field.top_level=true
	add_child(field)
	splash_probe=_material(preload("res://game/shaders/weather_rain_splash.gdshader"))
	splash_draw=_material(preload("res://game/shaders/weather_splash_draw.gdshader"))
	splashes=_particles("RainSplashes",SPLASHES,splash_probe,splash_draw,Vector3(16,40,16))
	splashes.lifetime=SPLASH_CYCLE
	splashes.explosiveness=0.0
	splashes.randomness=0.0
	curtain=FogVolume.new();curtain.name="RainCurtain"
	curtain.shape=RenderingServer.FOG_VOLUME_SHAPE_WORLD
	curtain_material=_material(preload("res://game/shaders/weather_rain_curtain.gdshader"))
	curtain.material=curtain_material
	curtain.visible=false
	add_child(curtain)
	spray=preload("res://game/weather_spray.gd").new();spray.name="RainSpray";spray.rain=self
	add_child(spray)
	beams=preload("res://game/weather_beams.gd").new();beams.name="RainBeams";beams.rain=self
	add_child(beams)

static func _material(shader: Shader) -> ShaderMaterial:
	var m:=ShaderMaterial.new();m.shader=shader
	return m

func _particles(title: String,amount: int,process: ShaderMaterial,draw: ShaderMaterial,half: Vector3) -> GPUParticles3D:
	var p:=GPUParticles3D.new();p.name=title
	p.amount=amount
	p.lifetime=600.0
	p.explosiveness=1.0
	p.fixed_fps=0
	p.interpolate=false
	p.local_coords=false
	p.draw_order=GPUParticles3D.DRAW_ORDER_INDEX
	p.process_material=process
	p.collision_base_size=.02
	p.visibility_aabb=AABB(-half-Vector3.ONE*4.0,(half+Vector3.ONE*4.0)*2.0)
	p.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.gi_mode=GeometryInstance3D.GI_MODE_DISABLED
	p.layers=1|LAYER
	p.top_level=true
	var quad:=QuadMesh.new();quad.size=Vector2.ONE
	quad.material=draw
	p.draw_pass_1=quad
	add_child(p)
	return p

## Main-thread cost of the last frame (µs), for --weather-ab.
var cost_us := 0

func _process(_delta: float) -> void:
	var began:=Time.get_ticks_usec()
	_frame(_delta)
	cost_us=Time.get_ticks_usec()-began

func _frame(_delta: float) -> void:
	var cam:=get_viewport().get_camera_3d()
	var rain:=WeatherState.rain*(1.0-WeatherState.shelter)
	var on:=rain>.004 and cam!=null
	# Dry: everything was put away the first dry frame; nothing to do until it rains again.
	if marks_wanted or _marks:_marks=marks_wanted;_taa(cam,on or marks_wanted)
	if not on and _off:return
	_off=not on
	_taa(cam,on or marks_wanted)
	for p in [near,far,splashes]:p.emitting=on
	near.visible=on and parts.near;far.visible=on and parts.far;splashes.visible=on and parts.splash and rain>.05
	field.visible=on and not _unseen()
	if not on:
		curtain.visible=false
		return
	var eye:=cam.global_position
	var v: Vector3=driver.camera_velocity
	var flat_v:=Vector3(v.x,0,v.z)
	var lead:=(flat_v*.1).limit_length(4.0)
	var wind: Vector2=WeatherState.wind
	# Rain by rate: drizzle falls slowly in small drops; a storm's big drops fast.
	var fall:=lerpf(5.2,9.6,clampf(rain,0,1))
	var width:=lerpf(.0010,.0024,pow(clampf(rain,0,1),1.3))
	var exposure:=lerpf(.020,.031,clampf(rain,0,1)) # fast big drops draw longer lines
	for m in [streak_near,streak_far]:m.set_shader_parameter("exposure",exposure)
	var taa_gain:=1.0
	var day: float=_daylight()
	var ambient:=lerpf(.10,.55,day)
	var sky:=_sky_light()
	for m in [streak_near,streak_far,splash_draw]:m.set_shader_parameter("sky_light",sky)
	# The boxes sit a little ahead of where the camera looks: rain behind the eye is unseen.
	var look_dir:=-cam.global_basis.z;look_dir.y=0
	look_dir=look_dir.normalized() if look_dir.length()>.01 else Vector3.FORWARD
	var near_centre:=eye+lead+look_dir*4.0+Vector3(0,NEAR_HALF.y-6.0,0)
	var far_centre:=eye+lead+look_dir*24.0+Vector3(0,FAR_HALF.y-12.0,0)
	_drops(near,drops_near,streak_near,near_centre,NEAR_HALF,rain,fall,wind,v,width,taa_gain,ambient)
	_drops(far,drops_far,streak_far,far_centre,FAR_HALF,rain*.9,fall,wind,v,width*1.3,taa_gain,ambient)
	streak_far.set_shader_parameter("hollow_centre",near_centre)
	_field(eye,flat_v)
	_splashes(cam,eye,flat_v,rain,taa_gain,ambient)
	_shelter(cam)
	_curtain(eye,rain,wind,fall)
	for key in _tune:
		for m in [streak_near,streak_far,splash_draw]:m.set_shader_parameter(key,_tune[key])

func _drops(p: GPUParticles3D,process: ShaderMaterial,draw: ShaderMaterial,centre: Vector3,half: Vector3,rain: float,fall: float,wind: Vector2,v: Vector3,width: float,taa_gain: float,ambient: float) -> void:
	p.global_position=centre
	process.set_shader_parameter("box_centre",centre)
	process.set_shader_parameter("box_half",half)
	process.set_shader_parameter("wind",wind)
	process.set_shader_parameter("gust",WeatherState.gust)
	process.set_shader_parameter("fall",fall)
	process.set_shader_parameter("density",drop_share(rain))
	process.set_shader_parameter("turbulence",lerpf(.15,.7,clampf(rain,0,1))*(1.0+WeatherState.gust))
	draw.set_shader_parameter("box_centre",centre)
	draw.set_shader_parameter("box_half",half)
	draw.set_shader_parameter("camera_velocity",v)
	draw.set_shader_parameter("drop_width",width)
	draw.set_shader_parameter("taa_gain",taa_gain)
	draw.set_shader_parameter("ambient_gain",ambient)
	# Under lamps every drop of a storm shone like a flake of snow: the more of them, the less each.
	draw.set_shader_parameter("light_gain",LIGHT_GAIN*lerpf(.7,.22,clampf(rain,0,1)))

## The collider is re-taken (a depth render from above) only when the camera has moved on
## 14 m from its middle, set ahead along the camera's way so it covers the rain in front, and
## once more when the loading screen lifts: the rain starts behind it, seconds before the station's
## roofs are there, and it then fell through them until the player had walked 14 m (23 Dec 2026).
var _field_early := false
var _field_nudge := 0.0
func _field(eye: Vector3,flat_v: Vector3) -> void:
	var loading:=_scenery_loading()
	var off:=eye-_field_at
	if Vector2(off.x,off.z).length()>FIELD_STEP or absf(off.y)>10.0 or (_field_early and not loading):
		_field_at=eye+flat_v.limit_length(40.0)*.35
		# Taken again only if it moves: 2 cm up or down where the camera stands still.
		_field_nudge=.02-_field_nudge
		field.global_position=_field_at+Vector3(0,FIELD_SIZE.y*.5-24.0+_field_nudge,0)
		_field_early=false
	if loading:_field_early=true

## Behind the loading screen the field is not taken at all until the scenery is in: it draws every
## roof and tree round the camera, and the renderer would stand still for each one it has no
## pipeline for yet (docs/first-start.md).
func _unseen() -> bool:
	var view=game.wv if game!=null and "wv" in game else null
	return view!=null and view.has_method("unseen") and view.unseen()

func _scenery_loading() -> bool:
	var view=game.wv if game!=null and "wv" in game else null
	return view!=null and "loading" in view and bool(view.loading) and not (view.has_method("unseen") and not view.unseen() and not preload("res://game/loading_curtain.gd").off)

## The track centre lines within reach of the splashes, for the probe to keep the track bed dry of
## them (rails, sleepers and ballast hold no standing water): from an index of the railway's
## segments (game/scenery_clearance.gd, made once on a worker), looked up four times a second.
const TRACK_SEGMENTS := 24
var _track_at := 0.0
var _track_buffer := PackedVector4Array()
var _track_index
var _track_task := -1
var _track_graph
func _make_track_index() -> void:
	_track_index = preload("res://game/scenery_clearance.gd").of(_track_graph)

func _exit_tree() -> void:
	if _track_task >= 0: PoolJob.wait_for_task_completion(_track_task); _track_task = -1

func _track_bed(centre: Vector3) -> void:
	var now := Time.get_ticks_msec() * .001
	if now - _track_at < .25: return
	_track_at = now
	var wv = game.get("wv") if game != null else null
	var world = game.get("world") if game != null else null
	if _track_index == null and _track_task < 0 and world != null and world.get("graph") != null:
		_track_graph = world.graph
		_track_task = PoolJob.add_task(_make_track_index, false, "rain splash track index")
	if _track_task >= 0 and PoolJob.is_task_completed(_track_task):
		PoolJob.wait_for_task_completion(_track_task); _track_task = -1
	var index = _track_index if _track_task < 0 else null
	if index == null or wv == null:
		splash_probe.set_shader_parameter("track_count", 0); return
	var origin: Vector3 = wv.coordinate_origin if wv.get("coordinate_origin") != null else Vector3.ZERO
	var here := Vector2(centre.x + origin.x, centre.z + origin.z)
	var reach := SPLASH_RADIUS + 3.0
	if _track_buffer.size() != TRACK_SEGMENTS: _track_buffer.resize(TRACK_SEGMENTS)
	var n := 0
	for i: int in index.candidates(Rect2(here - Vector2(reach, reach), Vector2(reach, reach) * 2.0)):
		var ends: Array = index.segment(i); var a: Vector2 = ends[0]; var b: Vector2 = ends[1]
		var ab := b - a
		var t := clampf((here - a).dot(ab) / maxf(ab.length_squared(), .0001), 0.0, 1.0)
		if here.distance_to(a + ab * t) > reach: continue
		_track_buffer[n] = Vector4(a.x - origin.x, a.y - origin.z, b.x - origin.x, b.y - origin.z)
		n += 1
		if n >= TRACK_SEGMENTS: break
	splash_probe.set_shader_parameter("track", _track_buffer)
	splash_probe.set_shader_parameter("track_count", n)

## The share of the drops falling at a rain rate. The rate itself is a level's step (light .25,
## medium .5, heavy .75, a storm 1), and rain falls about 2, 10, 35 and 100 mm/h in them: in even
## steps of drops, medium, heavy and a storm looked alike (23 Dec 2026).
static func drop_share(rain: float) -> float:
	return pow(clampf(rain,0.0,1.0),1.5)

## Drops the near rain lands on a square metre of ground a second at a rain rate: its drops
## (NEAR at full rate, by the rate) falling through its box at the rate's speed.
static func landings(rain: float) -> float:
	var r:=clampf(rain,0.0,1.0)
	var fall:=lerpf(5.2,9.6,r)
	return NEAR*drop_share(r)*fall/(2.0*NEAR_HALF.y)/(4.0*NEAR_HALF.x*NEAR_HALF.z)

## The share of the splash slots shown, so that as many splashes start on the ground round the eye
## as drops land there (each slot gives one splash every SPLASH_CYCLE seconds).
static func splash_share(rain: float) -> float:
	var capacity:=SPLASHES/SPLASH_CYCLE/(PI*SPLASH_RADIUS*SPLASH_RADIUS)
	return clampf(landings(rain)/capacity,0.0,1.0)

func _splashes(cam: Camera3D,eye: Vector3,flat_v: Vector3,rain: float,taa_gain: float,ambient: float) -> void:
	var forward:=-cam.global_basis.z;forward.y=0
	forward=forward.normalized() if forward.length()>.01 else Vector3.FORWARD
	var centre:=eye+forward*7.0+flat_v*.15
	splashes.global_position=centre
	splash_probe.set_shader_parameter("centre",centre)
	splash_probe.set_shader_parameter("radius",SPLASH_RADIUS)
	splash_probe.set_shader_parameter("probe_y",field.global_position.y-FIELD_SIZE.y*.5+.3)
	# (7 December 2026, the user of a night head-out view: "it seems like entire ground is full
	# of waters hence the bubbles". Every drop landing drew a crown 9-16 cm across with its
	# droplets, on grass and ballast as on a puddle, white in the headlight. A real crown is a
	# few centimetres and shows on hard wet surfaces: under half the size, half as many, dimmer.)
	# (8 December 2026, the user: "the ground has very few bubbles for the amount of drops falling.
	# They should be related": a splash for every drop the near rain lands, see splash_share.)
	splash_probe.set_shader_parameter("density",splash_share(rain))
	_track_bed(centre)
	splash_probe.set_shader_parameter("life",SPLASH_LIFE)
	splash_draw.set_shader_parameter("life",SPLASH_LIFE)
	splash_draw.set_shader_parameter("taa_gain",taa_gain)
	splash_draw.set_shader_parameter("ambient_gain",ambient)
	splash_draw.set_shader_parameter("light_gain",LIGHT_GAIN*.3)
	splash_draw.set_shader_parameter("splash_size",lerpf(.035,.065,clampf(rain,0,1)))

## No rain inside the vehicle the camera is in (a cab, a coach): its outline, from the
## car's own meshes, is passed to the streak and splash shaders.
func _shelter(cam: Camera3D) -> void:
	var box:={}
	var inside: bool=cam.get("mode") in [1,2] or (cam.get("mode")==4 and not cam.get_meta("on_platform",false))
	camera_inside=inside
	if inside and game!=null and game.get("tv")!=null:
		var eye:=cam.global_position
		for car in game.tv.cars:
			if not is_instance_valid(car):continue
			var local: Vector3=car.global_transform.affine_inverse()*eye
			if local.length()>16.0:continue # cheap first: only the car round the eye is measured
			var b: AABB=_car_box(car)
			if b.grow(.3).has_point(local):
				box={inverse=car.global_transform.affine_inverse(),centre=b.get_center(),half=b.size*.5}
				break
	for m in [streak_near,streak_far,splash_draw]:
		if box.is_empty():m.set_shader_parameter("shelter_half",Vector3.ZERO)
		else:
			m.set_shader_parameter("shelter_inverse",box.inverse)
			m.set_shader_parameter("shelter_centre",box.centre)
			m.set_shader_parameter("shelter_half",box.half)

func _car_box(car: Node3D) -> AABB:
	var id:=car.get_instance_id()
	if _boxes.has(id):return _boxes[id]
	var to_car:=car.global_transform.affine_inverse()
	var box:=AABB()
	var first:=true
	for node in car.find_children("*","MeshInstance3D",true,false):
		var mi: MeshInstance3D=node
		if mi.mesh==null:continue
		var b: AABB=(to_car*mi.global_transform)*mi.get_aabb()
		if b.size.length()>60.0:continue # a far-reaching helper, not the body
		box=b if first else box.merge(b)
		first=false
	if first:box=AABB(Vector3(-1.6,0,-11),Vector3(3.2,4.4,22))
	_boxes[id]=box
	if _boxes.size()>400:_boxes.clear()
	return box

## The curtain's extinction at its thickest by day, 1/m (.011 until 8 Dec 2026: a grey veil
## within the first hundred metres, thicker than the far distance).
const CURTAIN_DENSITY := .006

func _curtain(eye: Vector3,rain: float,wind: Vector2,fall: float) -> void:
	var heavy:=smoothstep(.35,1.0,rain)
	curtain.visible=parts.curtain and heavy>.01 and _volumetric()
	if not curtain.visible:return
	var dt:=get_process_delta_time()
	_drift-=Vector3(wind.x,-fall*.35,wind.y)*dt
	if _drift.length()>5000.0:_drift=Vector3.ZERO
	# Thin: the greying of a downpour belongs to the distance (the depth haze closes to the
	# level's visibility, game/weather.gd); the curtain only gives the near air its sheets.
	# At night a third of that, or it stands as grey domes round the lamps.
	curtain_material.set_shader_parameter("density",CURTAIN_DENSITY*heavy*lerpf(.35,1.0,_daylight()))
	curtain_material.set_shader_parameter("drift",_drift)
	curtain_material.set_shader_parameter("eye",eye)

## The camera's compositor carries the TAA pass; it runs only while it rains and temporal
## anti-aliasing (TAA or FSR 2) is on.
func _taa(cam: Camera3D,on: bool) -> void:
	if taa_pass==null:taa_pass=preload("res://game/weather_rain_taa.gd").new()
	if cam!=null and cam!=_taa_camera:
		if _taa_camera!=null and is_instance_valid(_taa_camera) and _taa_camera.compositor!=null:
			var old: Array=_taa_camera.compositor.compositor_effects
			old.erase(taa_pass);_taa_camera.compositor.compositor_effects=old
		_taa_camera=cam
		if cam.compositor==null:cam.compositor=Compositor.new()
		var effects: Array=cam.compositor.compositor_effects
		if not effects.has(taa_pass):effects.append(taa_pass);cam.compositor.compositor_effects=effects
	var vp:=get_viewport()
	var temporal: bool=vp.use_taa or vp.scaling_3d_mode==Viewport.SCALING_3D_MODE_FSR2
	taa_pass.enabled=on and temporal

## The sky's light falling on a drop: the haze colour (the horizon's light, from day_night)
## at the ambient light's strength.
func _sky_light() -> Vector3:
	var dn=driver._day_night() if driver!=null else null
	if dn==null or dn.environment==null:return Vector3.ZERO
	var c: Color=dn.environment.fog_light_color*dn.environment.ambient_light_energy
	return Vector3(c.r,c.g,c.b)

func _volumetric() -> bool:
	var dn=driver._day_night() if driver!=null else null
	return dn!=null and dn.environment!=null and dn.environment.volumetric_fog_enabled

func _daylight() -> float:
	var dn=driver._day_night() if driver!=null else null
	return float(dn.state.get("daylight",1.0)) if dn!=null and not dn.state.is_empty() else 1.0
