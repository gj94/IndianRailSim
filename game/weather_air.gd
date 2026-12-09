extends MeshInstance3D
## The air over the land in changing weather (docs/weather.md "The air over the land").
## Presentation only.
##
## Rain falling on the land far off: one full-screen pass (game/shaders/weather_air_veil.gdshader)
## after the opaque world lays grey veils of rain over the land, from the depth buffer and the
## rain cells the sky draws (game/weather_sky_cells.gd's texture, the same data, so the veil
## carries on into the sky's own curtains above the land). Only with weather over the map and
## cells in the sky; with a fixed level or clear weather it is hidden and costs nothing.
##
## Main thread: the shader's parameters a few times a second (the flash every frame of a
## strike); nothing is allocated per frame.
const WeatherState := preload("res://game/weather_state.gd")
const WeatherGround := preload("res://game/weather_ground.gd")

## A lightning flash for the veils: (x, z of the strike from the camera, m; brightness now; -).
## Written by game/weather_lightning.gd while a strike shows.
static var strike := Vector4.ZERO
## True while the veils are drawn with weather over the map: they then carry the rain's
## extinction along every ray, place by place. The weather's writer (game/weather_driver.gd)
## may then leave the rain out of the depth haze's range and say so with `haze_released`;
## until it does, the veil leaves out the camera's own rain's share of the haze.
static var owns_rain := false
static var haze_released := false
## The hand-over (on since 9 Dec 2026, after picture pairs at Kottayam and the kole fields, day
## and night with a headlight: the core as closed as the depth haze made it or more, nothing near
## the eye, nothing in the beam). --weather-air-own=0 turns it off (as does the driver's
## TRAIN_GAME_HAZE_HANDOVER=0).
static var hand_over := true

var day_night
## Where the node stands in front of the camera: the distance it is sorted at among the
## transparent things (it is drawn over the whole screen wherever it stands).
const SORT_AHEAD := 45.0
var material: ShaderMaterial
var _wait := 0.0
var _strike_shown := false
var _cells_texture: Texture2D
var _probe := "--weather-air-probe" in OS.get_cmdline_user_args()
## Off for tests and comparisons (--weather-air=0).
var enabled := true

func _init(dn) -> void:
	day_night=dn
	name="WeatherAir"
	var quad:=QuadMesh.new();quad.size=Vector2.ONE
	mesh=quad
	material=ShaderMaterial.new()
	material.shader=preload("res://game/shaders/weather_air_veil.gdshader")
	# Among the transparent things at their own priority (0, as the rain's), sorted by distance:
	# the node stands SORT_AHEAD in front of the camera (see _process), so the veil is drawn
	# after the far scenery that fades by distance (tree batches fading by visibility range are
	# drawn with the transparent things) and before the near rain, its splashes and the glass.
	material.render_priority=0
	material.set_shader_parameter("storm_cells",dn.sky_cells.texture)
	material_override=material
	cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gi_mode=GeometryInstance3D.GI_MODE_DISABLED
	# Drawn wherever the camera is (the vertex shader puts it over the screen).
	extra_cull_margin=16384.0
	custom_aabb=AABB(Vector3(-1,-1,-1),Vector3(2,2,2))
	ignore_occlusion_culling=true
	visible=false
	if "--weather-air=0" in OS.get_cmdline_user_args() or OS.get_environment("TRAIN_GAME_AIR")=="0":enabled=false
	if OS.get_environment("TRAIN_GAME_AIR_AB")!="":_ab_start=Time.get_ticks_msec()*.001+OS.get_environment("TRAIN_GAME_AIR_AB").to_float()
	if "--weather-air-own=0" in OS.get_cmdline_user_args():hand_over=false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--weather-air-debug"):material.set_shader_parameter("debug",int(a.get_slice("=",1)) if "=" in a else 1)

## TRAIN_GAME_AIR_AB=<seconds>: from then, the GPU cost of the veil pass: 12 rounds of 90 frames
## with it off, then on; prints AIRAB (median GPU ms of the last 70 frames of each round).
## TRAIN_GAME_AIR=0 turns it off for a whole run.
var _ab_start := -1.0
var _ab_frames := 0
var _ab := {off = [], on = []}
var _ab_timing
var _ab_sky := OS.get_environment("TRAIN_GAME_AIR_AB_SKY")=="1"
func _ab_step() -> bool:
	if _ab_timing == null: _ab_timing = preload("res://game/render_telemetry.gd").new()
	if Time.get_ticks_msec() * .001 < _ab_start: return false
	var rid := get_viewport().get_viewport_rid()
	if _ab_frames == 0: RenderingServer.viewport_set_measure_render_time(rid, true)
	var off := (_ab_frames / 90) % 2 == 0
	# TRAIN_GAME_AIR_AB_SKY=1: the sky's cells go off with the veil (the whole of the air's cost).
	if _ab_sky and _ab_frames % 90 == 0:
		day_night.sky_material.set_shader_parameter("cell_count",0 if off else int(day_night._cell_count_shown))
		var gpu: float = _ab_timing.sample(rid).x
		if gpu > 0.0: (_ab.off if off else _ab.on).append(gpu)
	_ab_frames += 1
	if _ab_frames >= 24 * 90:
		var a: Array = _ab.off; var b: Array = _ab.on
		a.sort(); b.sort()
		if not a.is_empty() and not b.is_empty():
			print("AIRAB%s gpu veil off %.3f ms (p90 %.3f)  on %.3f ms (p90 %.3f)  +%.3f ms  rain %.2f cells %d" % [" (veil and sky cells)" if _ab_sky else "",a[a.size() / 2], a[int(a.size() * .9)], b[b.size() / 2], b[int(b.size() * .9)], float(b[b.size() / 2]) - float(a[a.size() / 2]), WeatherState.rain, int(day_night._cell_count_shown)])
		_ab_start = -1.0
		if _ab_sky:day_night.sky_material.set_shader_parameter("cell_count",int(day_night._cell_count_shown))
		return false
	return off

## Frames left of the warm-up: the pass is drawn (discarding everything) for the first frames,
## so its pipeline is built at load and not when the first storm comes into view.
var _warm := 4

## TRAIN_GAME_AIR_LOG=1: print any frame where this node's work took over a millisecond.
var _log := OS.get_environment("TRAIN_GAME_AIR_LOG")=="1"

func _process(delta: float) -> void:
	if not _log:
		_step(delta);return
	var t0:=Time.get_ticks_usec()
	_step(delta)
	var us:=Time.get_ticks_usec()-t0
	if us>1000:print("AIRSLOW air node %d us (visible %s, cells %d)" % [us,str(visible),int(day_night._cell_count_shown)])

func _step(delta: float) -> void:
	if _warm>0:
		_warm-=1
		material.set_shader_parameter("warm",_warm>0)
		if _warm>0:
			visible=true
			var c0:=get_viewport().get_camera_3d()
			if c0!=null:global_position=c0.global_position-c0.global_basis.z*SORT_AHEAD
			return
	var count: int=int(day_night._cell_count_shown) if day_night!=null else 0
	# With cells in the sky (rain far off), or after rain (mist over the wet land, cloud on the
	# hills: the ground water map's soaked soil at the camera).
	var after: Color=WeatherGround.here
	# The Performance preset has no veils (game/weather_ground.gd detail: 0 Performance .. 1.5 Epic).
	# Nothing in a dry spell: only with rain falling within RAIN_REACH of the camera (the veils),
	# or wet ground round it (mist, steam, low cloud); cloud alone does not draw the pass.
	_reach_wait-=delta
	if _reach_wait<=0.0:
		_reach_wait=.5;_rain_near=rain_in_reach()
	# (Wet ground alone would bring it on for mist and steam: those are off for now,
	# weather_air.gdshaderinc AIR_GROUND_MIST / AIR_STEAM / AIR_HILL_CLOUD, so it does not.)
	var on:=enabled and WeatherState.field!=null and (_rain_near or (AFTER_RAIN and (after.g>.15 or after.r>.2))) and float(WeatherGround.detail)>.25
	if _ab_start>=0.0 and _ab_step():on=false
	if visible!=on:visible=on
	owns_rain=on and hand_over
	if not on:return
	var cam:=get_viewport().get_camera_3d()
	if cam!=null:global_position=cam.global_position-cam.global_basis.z*SORT_AHEAD
	# The flash every frame it lasts; the rest a few times a second.
	if strike.z>0.0 or _strike_shown:
		material.set_shader_parameter("strike",strike)
		_strike_shown=strike.z>0.0
	_wait-=delta
	if _wait>0.0:return
	_wait=.2
	refresh(count)
	if _probe:probe(30000.0)

## Rain this far from the camera (15 km: beyond it the land in view is not under it) (the edge of a cell's rain) brings the veils on.
const RAIN_REACH := 15000.0
## Mist, steam and hill cloud after rain (off until seen right; see the shader's switches).
const AFTER_RAIN := false
var _rain_near := false
var _reach_wait := 0.0

## True when the camera is in rain or a cell with rain lies within RAIN_REACH.
func rain_in_reach() -> bool:
	if WeatherState.rain>.01:return true
	for c in WeatherState.cells:
		if float(c.get("rain",0.0))>.05 and float(c.get("distance",INF))<RAIN_REACH:return true
	return false

## The light and haze the veils take (also called by the look tools after a jump in time).
func refresh(count: int) -> void:
	var st: Dictionary=day_night.state
	if st.is_empty():return
	var look: Dictionary=day_night.weather
	var sun: Vector3=st.sun
	var e: float=float(st.elevation)
	var overcast:=float(look.get("overcast",0.0))
	material.set_shader_parameter("cell_count",count)
	# (The look tools swap the sky's cells for their own.)
	if day_night.sky_cells.texture!=_cells_texture:
		_cells_texture=day_night.sky_cells.texture
		material.set_shader_parameter("storm_cells",_cells_texture)
	material.set_shader_parameter("sun_direction",sun)
	var tint: Color=day_night.sun_colour(e)
	material.set_shader_parameter("sun_tint",Vector3(tint.r,tint.g,tint.b))
	material.set_shader_parameter("deck_light",zenith_light(e,sun.y)*lerpf(1.0,.70,overcast))
	material.set_shader_parameter("sunny",smoothstep(-.05,.10,sun.y)*float(st.daylight)*(1.0-.88*overcast))
	material.set_shader_parameter("camera_sigma",.0033*pow(clampf(WeatherState.rain,0.0,1.0),1.6)*(1.0-WeatherState.shelter))
	material.set_shader_parameter("camera_gloom",float(day_night.gloom))
	material.set_shader_parameter("night_reach",lerpf(1.0,1.0/1.5,float(st.night)))
	material.set_shader_parameter("haze_depth",0.0 if haze_released and owns_rain else 1.0)
	var env: Environment=day_night.environment
	material.set_shader_parameter("haze_range",Vector4(env.fog_depth_begin,env.fog_depth_end,env.fog_depth_curve,env.fog_density))
	material.set_shader_parameter("haze_colour",env.fog_light_color)
	material.set_shader_parameter("horizon_colour",horizon_sky(e,sun.y,overcast,float(day_night.deck_dark),float(st.clock_night)))

## Development (--weather-air-probe): the rain along the camera's forward bearing out to `reach`,
## worked out as the shader does from the cells' texture, printed.
func probe(reach: float) -> void:
	var cam:=get_viewport().get_camera_3d()
	if cam==null:return
	var f:=-cam.global_basis.z;var hn:=Vector2(f.x,f.z).normalized()
	var fl: PackedFloat32Array=day_night.sky_cells._floats
	var W:=13
	var count: int=int(day_night._cell_count_shown)
	var total:=0.0;var lines:=[]
	for i in count:
		var p:=Vector4(fl[(1*W+i)*4],fl[(1*W+i)*4+1],fl[(1*W+i)*4+2],fl[(1*W+i)*4+3])
		var g:=Vector4(fl[(0*W+i)*4],fl[(0*W+i)*4+1],fl[(0*W+i)*4+2],fl[(0*W+i)*4+3])
		var r:=Vector4(fl[(3*W+i)*4],fl[(3*W+i)*4+1],fl[(3*W+i)*4+2],fl[(3*W+i)*4+3])
		if p.w<=.002 or p.x<=.005:continue
		var sh:=sin(r.x);var ch:=cos(r.x)
		var fr:=func(v: Vector2)->Vector2:return Vector2(v.x*sh+v.y*ch,v.x*ch-v.y*sh)
		var o2: Vector2=fr.call(-Vector2(g.x,g.y))/Vector2(g.z,g.w)
		var dr: Vector2=fr.call(hn)/Vector2(g.z,g.w)
		var ar:=dr.dot(dr);var tr:=-o2.dot(dr)/ar;var cr:=o2+dr*tr;var e2:=cr.dot(cr)
		if e2>=1.0:continue
		var hh:=sqrt((1.0-e2)/ar);var s0:=maxf(tr-hh,140.0);var s1:=minf(tr+hh,reach)
		if s1<=s0:continue
		var u0:=s0-tr;var u1:=s1-tr
		var len:=(1.0-e2)*(u1-u0)-ar*(u1*u1*u1-u0*u0*u0)/3.0
		var tau:=.0033*pow(p.x,1.6)*.45*len*p.w
		total+=tau
		lines.append("cell %d at (%.0f,%.0f) half %.0fx%.0f rain %.2f presence %.2f chord %.0f-%.0f tau %.2f" % [i,g.x,g.y,g.z,g.w,p.x,p.w,s0,s1,tau])
	print("AIRPROBE bearing (%.2f, %.2f) cells %d tau to %.0f m: %.2f (without the cores)" % [hn.x,hn.y,count,reach,total])
	for l in lines:print("AIRPROBE   ",l)

## The sky just over the horizon as day_night_sky.gdshader draws it (its deck, with the rain's
## ragged scud and paler shafts at their mean): far rain fades into it, as the sky's own
## curtains do, so a hill under a far shower goes into the same grey as the sky above it.
static func horizon_sky(e: float,sun_y: float,overcast: float,dark: float,night: float) -> Vector3:
	var h_day:=Vector3(.64,.77,.92);var h_gold:=Vector3(.62,.66,.74);var h_set:=Vector3(.30,.25,.33)
	var h_civ:=Vector3(.06,.055,.10);var h_night:=Vector3(.010,.016,.030)
	var a:=smoothstep(14.0,32.0,e);var b:=smoothstep(1.5,12.0,e);var c:=smoothstep(-4.0,1.5,e);var d:=smoothstep(-12.0,-4.0,e)
	var clear:=h_night.lerp(h_civ,d).lerp(h_set,c).lerp(h_gold,b).lerp(h_day,a)
	var lum:=zenith_light(e,sun_y)
	var deck:=Vector3(.58,.61,.64)*clampf(lum*1.35,0.0,1.2)*.80
	if dark>0.0:
		deck*=1.0-dark*(.66+.26*.3)
		deck*=1.0+dark*.92*(.45+.6*.5)
		deck*=Vector3(.97,.99,1.02)
	deck=deck.lerp(clear*(1.0-.6*dark),night*.7)
	return clear.lerp(deck,overcast*.87)

## The clear zenith's brightness (the sky shader's clear_sky straight up, its mean channel):
## the light under the deck that the rain and cloud take their greys from.
static func zenith_light(e: float,sun_y: float) -> float:
	var z_day:=Vector3(.13,.31,.80);var z_gold:=Vector3(.17,.30,.60);var z_set:=Vector3(.07,.11,.27)
	var z_civ:=Vector3(.018,.032,.085);var z_night:=Vector3(.0025,.0045,.012)
	var t_day:=Vector3(.92,.95,.98);var t_gold:=Vector3(1.45,.95,.55);var t_set:=Vector3(1.35,.48,.17)
	var t_civ:=Vector3(.36,.13,.07);var t_night:=Vector3(.010,.016,.030)
	var a:=smoothstep(14.0,32.0,e);var b:=smoothstep(1.5,12.0,e);var c:=smoothstep(-4.0,1.5,e);var d:=smoothstep(-12.0,-4.0,e)
	var zenith:=z_night.lerp(z_civ,d).lerp(z_set,c).lerp(z_gold,b).lerp(z_day,a)
	var toward:=t_night.lerp(t_civ,d).lerp(t_set,c).lerp(t_gold,b).lerp(t_day,a)
	var mu:=maxf(sun_y,0.0)
	var col:=zenith+toward*(pow(mu,12.0)*.35+pow(mu,180.0)*1.6)*smoothstep(-6.0,0.0,e)
	return (col.x+col.y+col.z)*.33
