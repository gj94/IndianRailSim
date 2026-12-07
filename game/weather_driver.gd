extends Node3D
## The weather's writer (docs/weather.md): one node, "Weather" under the game, made by
## game/weather.gd when the graphics options are applied. Every frame it moves the weather
## on and writes WeatherState (level, rain, wind and gusts, wetness, puddles, darkness,
## lightning, flash, shelter), then drives what this part draws: the sky and light through
## day_night.gd, the rain (game/weather_rain.gd), lightning (game/weather_lightning.gd) and
## the distance haze. Presentation only: it reads the railway's clock and the camera, and
## never anything the simulation decides with.
##
## Time: showers, wetness and puddles follow the railway clock (fast-forward dries the
## platform faster, a pause holds it); the rain's look, wind, gusts and lightning follow
## the wall clock, so they stay natural at any game speed.
const WeatherState := preload("res://game/weather_state.gd")
const Weather := preload("res://game/weather.gd")
const Tunnels := preload("res://game/geographic_tunnels.gd")
var game
var choice := "clear"
var haze := {}
## The preset shown now (eased towards the choice, or the changing weather's blend).
var look: Dictionary = Weather.PRESETS.clear.duplicate()
## The camera's velocity, world m/s (rain streaks are drawn relative to it).
var camera_velocity := Vector3.ZERO
var rain_view
var lightning
var _started := false
var _last_eye := Vector3.ZERO
var _last_origin := Vector3.ZERO
var _have_eye := false
var _wall := 0.0
var _shown := {}
var _shelter_check := 0.0
var _shelter_target := 0.0
var _wetness_param := -1.0
var _forced_at := -1.0
var _haze_at := -1.0
var _last_clock := -INF
var _settled := false
var _look_dirty := true
var _blend_wait := 0.0
## Development: the cost of this node's frame on the main thread (µs), for --weather-ab.
var cost_us := 0

## The player's choice (graphics_options.apply, the dev launcher). The first choice of a
## journey starts the weather already in its stride: ground wet, puddles formed. Later
## changes ease in: rain builds over half a minute, the ground wets over a minute or two.
func choose(name: String, haze_range: Dictionary) -> void:
	choice=Weather.canonical(name)
	_settled=false;_look_dirty=true
	haze=haze_range
	WeatherState.choice=choice
	if not _started:
		_started=true
		snap()

## Jump straight to the weather of the choice (a journey's start, a level forced for A/B).
func snap() -> void:
	_settled=false;_look_dirty=true
	var target:=_target_rain()
	WeatherState.rain=target
	look=Weather.blend(target) if choice=="changing" else Weather.preset(choice).duplicate()
	WeatherState.set_level(_level(target))
	var wet:=_wet_target(target)
	WeatherState.wetness=wet
	WeatherState.puddles=_puddle_target(target,wet)
	WeatherState.darkness=float(look.dark)
	WeatherState.lightning.clear()
	_apply_look(true)

func _ready() -> void:
	process_priority=-10 # before the readers' own _process
	lightning=preload("res://game/weather_lightning.gd").new()
	lightning.name="Lightning";lightning.driver=self
	add_child(lightning)
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--weather-capture=") or argument.begins_with("--weather-ab="):
			var capture=preload("res://game/weather_capture.gd").new()
			capture.game=game;capture.driver=self
			add_child(capture)
			break

func _target_rain() -> float:
	if choice=="changing":return Weather.shower_rain(_clock())
	return float(Weather.PRESETS[choice].rain)

func _level(rain: float) -> String:
	if choice=="changing":return Weather.level_for_rain(rain,WeatherState.level)
	return choice

func _clock() -> float:
	if game!=null and game.get("world")!=null:return game.world.clock_seconds()
	return 0.0

func _process(delta: float) -> void:
	var began:=Time.get_ticks_usec()
	var real:=minf(delta,.1)
	_wall+=real
	var paused: bool=game!=null and bool(game.get("paused"))
	var scale: float=float(game.get("time_scale")) if game!=null and game.get("time_scale")!=null else 1.0
	var sim:=0.0 if paused else real*scale
	# A time skip (or a load) moves the railway clock far in one frame: the weather is then
	# in the stride it would have had, as at a journey's start.
	var clock:=_clock()
	if _last_clock>-INF and absf(clock-_last_clock)>120.0:snap()
	_last_clock=clock
	# Rain: a level change builds or eases off over about half a minute; showers in changing
	# weather are already smooth, so they are followed closely.
	var target:=_target_rain()
	var ease:=1.0-exp(-real/(1.5 if choice=="changing" else 7.0))
	WeatherState.rain=lerpf(WeatherState.rain,target,ease)
	if absf(WeatherState.rain-target)<.002:WeatherState.rain=target
	var rain:=WeatherState.rain
	WeatherState.set_level(_level(rain))
	# The look: the changing weather's blend (a few times a second; showers are slow), or
	# easing to the choice's preset and then left alone (no work once it has arrived).
	if choice=="changing":
		_blend_wait-=real
		if _blend_wait<=0.0:
			_blend_wait=.2
			look=Weather.blend(rain);_look_dirty=true
	elif not _settled:
		var goal: Dictionary=Weather.PRESETS[choice]
		var arrived:=true
		for key in goal:
			var v:=lerpf(float(look[key]),float(goal[key]),ease)
			if absf(v-float(goal[key]))>.0005:arrived=false
			look[key]=v
		if arrived:
			for key in goal:look[key]=float(goal[key])
			_settled=true
		_look_dirty=true
	WeatherState.darkness=float(look.dark)
	_wind(real)
	_wet(sim,rain)
	_camera(real)
	_shelter(real)
	_apply_look(false)
	if rain_view==null and (rain>0.0 or target>0.0):
		rain_view=preload("res://game/weather_rain.gd").new()
		rain_view.name="WeatherRain";rain_view.driver=self;rain_view.game=game
		add_child(rain_view)
	cost_us=Time.get_ticks_usec()-began

## Wind from the west-south-west, the south-west monsoon's direction on the Kerala coast
## (+x east, -z north), wandering 25 degrees either way over minutes. Gusts come and go
## over seconds: a gust is half again to twice the mean wind in a storm.
const WIND_TOWARDS := Vector2(.88,-.47)
func _wind(real: float) -> void:
	var t:=_wall
	var wander:=deg_to_rad(25.0)*(_noise(t/170.0+3.7)*2.0-1.0)
	var dir:=WIND_TOWARDS.rotated(wander)
	var swell:=_noise(t/5.5)*.65+_noise(t/1.7+11.0)*.35
	var gust:=smoothstep(.42,.86,swell)*float(look.gusty)
	WeatherState.gust=gust
	WeatherState.wind=dir*float(look.wind)*(1.0+1.15*gust)

## Smooth 1-D value noise, 0..1.
static func _noise(x: float) -> float:
	var i:=floorf(x);var f:=x-i
	f=f*f*(3.0-2.0*f)
	return lerpf(_h(int(i)),_h(int(i)+1),f)

static func _h(n: int) -> float:
	var h:=(n*1103515245+12345)&0x7fffffff
	h=((h^(h>>15))*2246822519)&0x7fffffff
	return float(h^(h>>13))/2147483647.0

## Wetness rises within a minute or two of rain (faster in a downpour), and dries over a
## quarter of an hour by day, longer at night. Puddles need a few minutes of medium rain or
## more to form, and take longer than the ground to go. Railway time.
func _wet(sim: float,rain: float) -> void:
	if sim<=0.0:return
	var night: float=_night()
	var wet:=WeatherState.wetness
	var goal:=_wet_target(rain)
	if goal>wet:wet=lerpf(wet,goal,1.0-exp(-sim/lerpf(80.0,22.0,clampf(rain*1.4,0,1))))
	else:wet=lerpf(wet,goal,1.0-exp(-sim/lerpf(700.0,1500.0,night)))
	WeatherState.wetness=clampf(wet,0,1)
	var pud:=WeatherState.puddles
	var pgoal:=_puddle_target(rain,wet)
	if pgoal>pud:pud=lerpf(pud,pgoal,1.0-exp(-sim/lerpf(420.0,110.0,clampf(rain,0,1))))
	else:pud=lerpf(pud,pgoal,1.0-exp(-sim/lerpf(1500.0,2600.0,night)))
	WeatherState.puddles=clampf(minf(pud,wet),0,1)

func _wet_target(rain: float) -> float:
	if rain>.03:return maxf(float(look.wet),.6+.4*rain)
	return float(look.wet) if float(look.rain)<=0.0 else 0.0

static func _puddle_target(rain: float,wet: float) -> float:
	return smoothstep(.12,.9,rain)*wet

func _night() -> float:
	var dn=_day_night()
	return float(dn.state.get("night",0.0)) if dn!=null and not dn.state.is_empty() else 0.0

func _day_night():
	return game.wv.get("day_night") if game!=null and game.get("wv")!=null else null

## The camera's velocity from its movement (corrected for the floating origin's jumps),
## smoothed over a few frames.
func _camera(real: float) -> void:
	var cam: Camera3D=game.get("cam") if game!=null else null
	if cam==null or not cam.is_inside_tree() or real<=0.0:return
	var origin: Vector3=game.wv.coordinate_origin if game.get("wv")!=null and game.wv.get("coordinate_origin")!=null else Vector3.ZERO
	var eye: Vector3=cam.global_position+origin
	if _have_eye:
		var v:=(eye-_last_eye)/real
		if v.length()>150.0:v=camera_velocity # a jump (teleport, view change), not motion
		camera_velocity=camera_velocity.lerp(v,1.0-exp(-real/.08))
	_have_eye=true;_last_eye=eye;_last_origin=origin

## In a tunnel: rain, its curtain and the windshield's rain stop.
func _shelter(real: float) -> void:
	_shelter_check-=real
	if _shelter_check<=0.0:
		_shelter_check=.25
		_shelter_target=1.0 if _in_tunnel() else 0.0
	WeatherState.shelter=move_toward(WeatherState.shelter,_shelter_target,real*1.4)

func _in_tunnel() -> bool:
	if Tunnels._boxes.is_empty() or not _have_eye:return false
	var p:=Vector2(_last_eye.x,_last_eye.z)
	for box: Rect2 in Tunnels._boxes:
		if box.grow(4.0).has_point(p):
			var wv=game.get("wv") if game!=null else null
			if wv!=null and wv.has_method("terrain_height"):
				var ground: float=wv.terrain_height(_last_eye.x-_last_origin.x,_last_eye.z-_last_origin.z)+_last_origin.y
				return _last_eye.y<ground-3.0
			return true
	return false

## Sky, light and haze for the look, and the ground's wetness. The sky's shader parameters
## change only when the look has moved enough to see (day_night.gd caches the sky).
func _apply_look(force: bool) -> void:
	if absf(WeatherState.wetness-_wetness_param)>.002 or force:
		_wetness_param=WeatherState.wetness
		RenderingServer.global_shader_parameter_set("weather_wetness",_wetness_param)
	var dn=_day_night()
	# The distance haze follows the look and the night (it closes in less at night); checked
	# twice a second, and set only when it moves (graphics_options sets it on any change too).
	if dn!=null and not haze.is_empty() and dn.environment!=null and (force or _wall-_haze_at>.5):
		_haze_at=_wall
		# At night only lamps show far off, and lamps carry through rain further than the dark
		# land does: the haze closes in less (a signal 800 m off still shows).
		var f: float=lerpf(float(look.fog),sqrt(float(look.fog)),.75*_night())
		var r:=Weather.haze_range_for(haze,f)
		if force or absf(dn.environment.fog_depth_end-r.y)>1.0 or absf(dn.environment.fog_depth_begin-r.x)>1.0:
			dn.environment.fog_depth_begin=r.x;dn.environment.fog_depth_end=r.y
	if not _look_dirty and not force:return
	var changed:=force
	for key in look:
		if absf(float(look[key])-float(_shown.get(key,-99.0)))>.004:changed=true;break
	if _settled and choice!="changing":_look_dirty=false
	if not changed and not (_settled and _shown!=look):return
	_shown=look.duplicate()
	if dn!=null:
		dn.weather=_shown
		# Paused (the Graphics menu), the clock stands and day_night would not redraw: a
		# change made there shows as it eases in, at most twice a second.
		var paused: bool=bool(game.get("paused"))
		if game.get("world")!=null and (force or (paused and _wall-_forced_at>.5)):
			_forced_at=_wall
			dn.update(game.world.clock_seconds(),true)
