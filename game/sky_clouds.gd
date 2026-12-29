extends Node
## Fair-weather clouds with bodies that drift, and their shadows (docs/day-night.md "Clouds with
## bodies"). Presentation only.
##
## One map (assets/sky/cloud_map.res) says where cumulus stands, repeated every 20 km; it moves with the
## air, and each cloud on it grows, stands and goes in shreds once in LIFE seconds, at its own moment.
## Everything reads that map, so everything agrees:
##   - the picture of the sky (game/shaders/sky_cloud_bake.gdshader): walked through once for the whole
##     sky, a few strips a frame, into one of three pictures. The sky shows the last two, each moved on by
##     how far the air and the eye have gone since it was made, and fades from one to the next. So the sky
##     costs two reads a pixel and the walk the same little every frame, at any size of window;
##   - the sun at the camera (`sunlit`, multiplied into its energy by game/day_night.gd);
##   - the shadows on the land away from the camera (game/shaders/sky_cloud_shade.gdshader).
## Under a closed sky (overcast, rain, storm) none of it is seen: nothing is walked, no shadow is drawn.
##
## The sky's own material is never touched from here: a change to it would make the engine draw the sky's
## light on the world anew. What moves goes in shader globals (sky_cloud_*, project.godot).
const WeatherState := preload("res://game/weather_state.gd")
const Driver := preload("res://game/weather_driver.gd")
const TILE := 20000.0
const FLOOR := 900.0
const LIFE := 1500.0            # a cloud's life, s of railway clock
const SIZE := Vector2i(4096,512)
const STRIP := 16               # px
const EVERY := 3.0              # s between two pictures
const HASTE := 350.0            # m the map may go by in one picture: in fast-forward they are made sooner
const STALE := 4000.0           # m: a picture from further off would shear, so it is dropped
const JUMP := 120.0             # the clock moving further than this in one step is a skip, not time passing
const SHADE_AHEAD := 46.0       # sorted among the transparent things just before the rain's veil (weather_air.gd, 45)

var enabled := true
## How much of the sun comes through at the camera, 0..1.
var sunlit := 1.0
## Cumulus cover and height now (see `amounts`), and how much of the picture is shown (0 none).
var cover := 0.0
var grow := 1.0
var tower := 0.0
var sheet := 0.0
var shown := 0.0
## The eye on the map of clouds, and the air's way since the clock was 0 (both within the tile).
var map_at := Vector2.ZERO
var drift := Vector2.ZERO
var life := 0.0
var cost_us := 0

var _views: Array[SubViewport] = []
var _rects: Array[ColorRect] = []
var _mats: Array[ShaderMaterial] = []
var _keys := [{},{},{}]         # {at, life} of each picture
var _older := 0
var _newer := 1
var _making := -1
var _done := 0.0                # strips drawn of the one being made
var _begun := 0
var _fade := 1.0
var _have := 0                  # pictures finished since the last jump
var _quick := true
var _clock := -INF
var _bytes: PackedByteArray
var _shade: MeshInstance3D
var _shade_mat: ShaderMaterial
var _warm := 4
var _wait := 0.0

static var _map: Image
static var _map_texture: ImageTexture
static var _noise: ImageTexture3D
static var _sheets: ImageTexture

static func _load() -> void:
	if _map!=null:return
	_map=load("res://assets/sky/cloud_map.res")
	_map_texture=ImageTexture.create_from_image(_map)
	_sheets=ImageTexture.create_from_image(load("res://assets/sky/cloud_sheets.res"))
	var tall: Image=load("res://assets/sky/cloud_noise.res")
	var raw:=tall.get_data();var slices: Array[Image]=[]
	for z in 128:slices.append(Image.create_from_data(128,128,false,Image.FORMAT_R8,raw.slice(z*16384,(z+1)*16384)))
	_noise=ImageTexture3D.new();_noise.create(Image.FORMAT_R8,128,128,128,false,slices)

func _init(sky: ShaderMaterial) -> void:
	name="SkyClouds"
	process_mode=Node.PROCESS_MODE_ALWAYS
	enabled=OS.get_environment("TRAIN_GAME_CLOUDS")!="0"
	_load()
	_bytes=_map.get_data()
	for k in 3:
		var view:=SubViewport.new();view.name="Sky%d" % k
		view.size=SIZE;view.disable_3d=true;view.use_hdr_2d=true;view.transparent_bg=true
		view.render_target_clear_mode=SubViewport.CLEAR_MODE_NEVER
		view.render_target_update_mode=SubViewport.UPDATE_DISABLED
		view.gui_disable_input=true;view.snap_2d_transforms_to_pixel=true
		var mat:=ShaderMaterial.new();mat.shader=preload("res://game/shaders/sky_cloud_bake.gdshader")
		mat.set_shader_parameter("cloud_map",_map_texture);mat.set_shader_parameter("cloud_noise",_noise)
		mat.set_shader_parameter("size",Vector2(SIZE))
		var rect:=ColorRect.new();rect.material=mat;rect.size=Vector2(STRIP,SIZE.y);rect.mouse_filter=Control.MOUSE_FILTER_IGNORE
		view.add_child(rect);add_child(view)
		_views.append(view);_rects.append(rect);_mats.append(mat)
		sky.set_shader_parameter("cloud_sky_%s" % "abc"[k],view.get_texture())
	sky.set_shader_parameter("cloud_sheets",_sheets)
	_shade=MeshInstance3D.new();_shade.name="CloudShade"
	var quad:=QuadMesh.new();quad.size=Vector2.ONE;_shade.mesh=quad
	_shade_mat=ShaderMaterial.new();_shade_mat.shader=preload("res://game/shaders/sky_cloud_shade.gdshader")
	_shade_mat.set_shader_parameter("cloud_map",_map_texture)
	_shade.material_override=_shade_mat
	_shade.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;_shade.gi_mode=GeometryInstance3D.GI_MODE_DISABLED
	_shade.extra_cull_margin=16384.0;_shade.custom_aabb=AABB(-Vector3.ONE,Vector3.ONE*2.0);_shade.ignore_occlusion_culling=true
	_shade.visible=false
	add_child(_shade)

# --- What the weather makes of it (pure; tests/test_sky_clouds.gd) ----------------------------------

## Cumulus over the hours, 0..1: next to none at dawn, built up by noon, most in mid-afternoon, flattening
## out towards evening; a few stay the night.
static func by_hour(hour: float) -> float:
	var h:=fposmod(hour,24.0)
	return .30+.70*smoothstep(7.0,12.5,h)*(1.0-smoothstep(16.5,20.5,h))

## From a look (game/weather.gd): {cover: cumulus 0..1, grow: how high it gets (1 = a fair day's), tower:
## 0..1 how many shoot up, sheet: 0..1 the broken sheet of cloud above it, seen: 0..1 how far any of it
## is seen past the grey deck}. More cover first means more and bigger cumulus, then a sheet that closes.
static func amounts(look: Dictionary,hour: float,storm: float=0.0) -> Dictionary:
	var c:=clampf(float(look.get("cover",.45)),0.0,1.0)
	var deck:=clampf(float(look.get("overcast",0.0)),0.0,1.0)
	var rain:=clampf(float(look.get("rain",0.0)),0.0,1.0)
	var day:=by_hour(hour)
	var seen:=(1.0-smoothstep(.40,.72,deck))*(1.0-smoothstep(.02,.20,rain))
	return {cover=(.06+1.05*c*(1.0-.45*smoothstep(.55,1.0,c)))*lerpf(.45,1.0,day),grow=lerpf(.45,1.0,day)*lerpf(.75,1.15,c),
		tower=clampf(smoothstep(.40,.75,c)*.6*smoothstep(11.0,15.0,hour)*(1.0-smoothstep(18.0,21.0,hour))+storm*.6,0.0,1.0),
		sheet=smoothstep(.40,.98,c),seen=seen}

## The body of a cloud from the map's four numbers (as cloud_body in sky_cloud_shape.gdshaderinc).
static func body_of(m: Vector4,now: float,cover_: float) -> float:
	var age:=fposmod(now+m.y,1.0)
	var grown:=smoothstep(0.0,.30,age)*(1.0-smoothstep(.55,1.0,age))*smoothstep(0.0,.15,cover_*1.15-m.z)
	return maxf(m.x-1.0+grown,0.0)

static func sun_through(body: float) -> float:
	var b:=maxf(body-.2,0.0)
	return lerpf(.14,1.0,exp(-9.0*b*b/(b+.12)))

## How fast the air up there goes: with the showers when there are any, else from the wind on the ground,
## which it leads by a few metres a second.
static func air_speed(look: Dictionary) -> Vector2:
	var flow:=Vector2.ZERO;var n:=0.0
	if WeatherState.field!=null:
		for c: Dictionary in WeatherState.cells:flow+=Vector2(c.get("velocity",Vector2.ZERO));n+=1.0
	if n>0.0:return flow/n
	return Driver.WIND_TOWARDS.normalized()*(5.0+1.8*float(look.get("wind",1.5)))

## The map at a place on it (metres), read between its points as the card reads it.
func map_value(at: Vector2) -> Vector4:
	var u:=fposmod(at.x/TILE,1.0)*1024.0-.5;var v:=fposmod(at.y/TILE,1.0)*1024.0-.5
	var i:=floori(u);var j:=floori(v);var fu:=u-i;var fv:=v-j
	var out:=Vector4.ZERO
	for q in 2:for p in 2:
		var o:=(((j+q)&1023)*1024+((i+p)&1023))*4
		out+=Vector4(_bytes[o],_bytes[o+1],_bytes[o+2],_bytes[o+3])*((fu if p==1 else 1.0-fu)*(fv if q==1 else 1.0-fv)/255.0)
	return out

## The sun's light on the land at a place of the map (cloud_shadow in the shaders).
func light_at(at: Vector2) -> float:
	var sum:=0.0
	for i in 4:sum+=sun_through(body_of(map_value(at+Vector2((i&1)*2-1,(i>>1)*2-1)*SOFT),life,cover))
	return sum*.25
const SOFT := 65.0

## From the land up to where the cloud is that stands before the sun, in plan.
static func to_cloud(sun: Vector3) -> Vector2:
	return Vector2(sun.x,sun.z)/maxf(sun.y,.10)*(FLOOR+120.0)

## A low sun shines in under the clouds and through many of them: single shadows are lost.
static func shadow_share(sun: Vector3) -> float:
	return smoothstep(.06,.24,sun.y)

# --- Every frame (game/day_night.gd) ---------------------------------------------------------------

## `eye` on the map (the floating origin added back). Returns nothing; read `sunlit`.
func follow(clock: float,eye: Vector3,look: Dictionary,sun: Vector3,hour: float) -> void:
	var began:=Time.get_ticks_usec()
	var step:=clock-_clock
	var speed:=air_speed(look)
	if _clock==-INF or absf(step)>JUMP:
		drift=speed*fposmod(clock,86400.0);_quick=true;_have=0;_making=-1
	else:drift+=speed*step
	drift=Vector2(fposmod(drift.x,TILE),fposmod(drift.y,TILE))
	_clock=clock
	life=fposmod(clock/LIFE,1.0)
	map_at=Vector2(fposmod(eye.x-drift.x,TILE),fposmod(eye.z-drift.y,TILE))
	_eye_up=clampf(eye.y,2.0,600.0)
	var a:=amounts(look,hour,WeatherState.storm if WeatherState.field!=null else 0.0)
	cover=a.cover;grow=a.grow;tower=a.tower;sheet=a.sheet
	var wanted: float=a.seen if enabled and cover>.02 else 0.0
	_seen=wanted
	var share:=shadow_share(sun)*wanted
	sunlit=1.0
	if share>.001:
		_here=light_at(map_at+to_cloud(sun))
		sunlit=lerpf(1.0,_here,share)
	_share=share;_sun=sun
	cost_us=Time.get_ticks_usec()-began
var _seen := 0.0
var _eye_up := 5.0
var _share := 0.0
var _here := 1.0
var _sun := Vector3.UP

func _process(delta: float) -> void:
	if _clock==-INF:return
	var began:=Time.get_ticks_usec()
	var went:=_apart(map_at,_was).length();_was=map_at
	# Another view (from the cab to high up, say): the picture for the old one would stand wrong and then show double.
	if _have>0 and not _quick and leapt(went,_eye_up-_was_up):_quick=true;_making=-1;_fade=1.0
	_was_up=_eye_up
	_every=lerpf(_every,pace(went/maxf(delta,.001)),.2)
	if _have>0 and _apart(map_at,_keys[_newer].at).length()>STALE:_quick=true;_have=0;_making=-1
	if _seen>.001 or _making>=0:_make(delta)
	# Nothing is shown before a picture of now is finished; it comes and goes over seconds.
	if not _quick:shown=move_toward(shown,_seen if _have>0 else 0.0,delta/3.0)
	if shown<=0.0 and _seen<=0.0:_have=0 # what was made is old by the time it opens again
	if _have>0 and _fade<1.0:_fade=minf(_fade+delta/_every,1.0)
	for k in 3:
		var w:=0.0
		if _have>0:w=_fade if k==_newer else (1.0-_fade if k==_older and _have>1 else 0.0)
		var off:=Vector2.ZERO
		if w>0.0:off=_apart(map_at,_keys[k].at)
		RenderingServer.global_shader_parameter_set(GLOBALS[k],Vector4(off.x,off.y,w,_eye_up if k==0 else 0.0))
	RenderingServer.global_shader_parameter_set(&"sky_cloud_air",Vector4(map_at.x,map_at.y,shown,sheet if enabled else 0.0))
	_shadow(delta)
	cost_us+=Time.get_ticks_usec()-began
const GLOBALS: Array[StringName] = [&"sky_cloud_a",&"sky_cloud_b",&"sky_cloud_c"]

var _was := Vector2.ZERO
var _was_up := 5.0
var _every := EVERY

## The eye was put somewhere else in this frame; it did not go there (fast-forward goes some 50 m).
static func leapt(along: float,up: float) -> bool:
	return along>500.0 or absf(up)>40.0

## Seconds from one picture to the next when the map goes by at `speed` m/s (wind and train, times fast-forward).
static func pace(speed: float) -> float:
	return clampf(HASTE/maxf(speed,1.0),.4,EVERY)

## The shorter way from b to a on the map, which repeats.
static func _apart(a: Vector2,b: Vector2) -> Vector2:
	return Vector2(wrapf(a.x-b.x,-TILE*.5,TILE*.5),wrapf(a.y-b.y,-TILE*.5,TILE*.5))

## Draws the next strips of the picture being made, or begins the next one.
func _make(delta: float) -> void:
	var total:=float(SIZE.x)/STRIP
	if _making<0:
		if _fade<1.0 and _have>1:return
		if _seen<=.001:return
		_making=3-_older-_newer;_done=0.0
		_keys[_making]={at=map_at,life=life}
		var m:=_mats[_making]
		m.set_shader_parameter("map_at",map_at);m.set_shader_parameter("life",life)
		m.set_shader_parameter("cover",cover);m.set_shader_parameter("grow",grow);m.set_shader_parameter("tower",tower)
		m.set_shader_parameter("sun",_sun);m.set_shader_parameter("eye_height",_eye_up)
	# (After a jump in six frames; else over most of the time the last two take to change places.)
	var n:=total/6.0 if _quick else maxf(total*minf(delta,.1)/(_every*.95),.5)
	var from:=floori(_done);_done=minf(_done+n,total)
	var to:=floori(_done)
	var view:=_views[_making]
	if to>from:
		_rects[_making].position.x=from*STRIP;_rects[_making].size.x=(to-from)*STRIP
		view.render_target_update_mode=SubViewport.UPDATE_ONCE
		_drew=_making;_drew_at=Engine.get_frames_drawn()
	if _done>=total:
		_older=_newer;_newer=_making;_making=-1
		_have=mini(_have+1,2);_fade=1.0 if _have<2 or _quick else 0.0
		if _quick:_quick=false;shown=_seen # after a jump of the clock: there at once

func _shadow(delta: float) -> void:
	var cam:=get_viewport().get_camera_3d()
	if _warm>0:
		# Drawn, and thrown away, for the first frames, so that its pipeline is there before a shadow is.
		_warm-=1;_shade_mat.set_shader_parameter("warm",_warm>0);_shade.visible=_warm>0
		if cam!=null:_shade.global_position=cam.global_position-cam.global_basis.z*SHADE_AHEAD
		return
	var on:=_share*lit>.02 and cam!=null
	if _shade.visible!=on:_shade.visible=on
	if not on:return
	_shade.global_position=cam.global_position-cam.global_basis.z*SHADE_AHEAD
	var up:=to_cloud(_sun)
	var part:=_share*lit*SUN_SHARE
	_shade_mat.set_shader_parameter("where",Vector4(map_at.x,map_at.y,life,cover))
	_shade_mat.set_shader_parameter("light",Vector4(up.x,up.y,part,1.0-part+part*_here))
	_wait-=delta
	if _wait<=0.0 and haze!=null:
		_wait=.5
		_shade_mat.set_shader_parameter("haze_range",Vector4(haze.fog_depth_begin,haze.fog_depth_end,haze.fog_depth_curve,haze.fog_density))
## The sun's share of the light on open land with a high sun and a clear sky (set by eye).
const SUN_SHARE := .66
## How strong the sun is under this weather, 0..1, and the haze (game/day_night.gd).
var lit := 1.0
var haze: Environment

func set_enabled(on: bool) -> void:
	enabled=on

## For the tools that measure: the graphics card's ms for the strips of the last frame, 0 when none were drawn.
func bake_ms() -> float:
	if not _measured:
		_measured=true
		for v in _views:RenderingServer.viewport_set_measure_render_time(v.get_viewport_rid(),true)
	var now:=Engine.get_frames_drawn()
	return RenderingServer.viewport_get_measured_render_time_gpu(_views[_drew].get_viewport_rid()) if _drew>=0 and now-_drew_at<=2 else 0.0
var _measured := false
var _drew := -1
var _drew_at := -10
