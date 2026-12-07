extends Node3D
## Lightning in a storm (Stormy, now and then in Heavy rain, and in the storms of changing
## weather; docs/weather.md). Presentation only.
##
## A strike is a few return strokes in a fraction of a second, as real lightning flickers:
## a faint leader, a bright first stroke, one to three more 40-120 ms apart, a fading glow.
## Most strikes are far off (2-10 km) and inside the cloud: sheet lightning lights a patch
## of the cloud deck and, faintly, everything. One in three shows a channel to the ground.
## What it does, for a few frames only:
##  - one DirectionalLight3D (no shadow, kept out of global illumination) from the strike's
##    side of the sky lights the land, the trains, the rain and the haze;
##  - day_night.gd lifts the ambient light a little (cab interiors flash through the glass);
##  - an additive dome just inside the far plane (game/shaders/weather_lightning_sky.gdshader)
##    lights the cloud around the strike and draws the channel; the sky's own cached
##    cubemap is not touched, so a flash costs no sky redraw;
##  - WeatherState.lightning gets the strike (the thunder: `distance` / 343 m/s later),
##    WeatherState.flash the flash now.
const WeatherState := preload("res://game/weather_state.gd")
var driver
var light: DirectionalLight3D
var dome: MeshInstance3D
var material: ShaderMaterial
var strikes := 0
var _rng := RandomNumberGenerator.new()
var _strike := {}
var _t := 0.0
## Development (--weather-strike-at=<s> and the capture tool): a strike now, in a direction
## (Vector2 world x/z from the camera; ZERO = where the camera looks), at a distance.
var _forced := []

func _ready() -> void:
	_rng.seed=int(Time.get_ticks_usec())
	light=DirectionalLight3D.new();light.name="LightningFlash"
	light.shadow_enabled=false
	light.set_meta("no_night_shadow",true)
	light.light_bake_mode=Light3D.BAKE_DISABLED
	light.sky_mode=DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	light.light_color=Color(.80,.86,1.0)
	light.light_specular=.6
	light.light_volumetric_fog_energy=.7
	light.visible=false
	add_child(light)
	dome=MeshInstance3D.new();dome.name="LightningSky"
	var sphere:=SphereMesh.new();sphere.radius=1.0;sphere.height=2.0;sphere.radial_segments=48;sphere.rings=24
	dome.mesh=sphere
	material=ShaderMaterial.new();material.shader=preload("res://game/shaders/weather_lightning_sky.gdshader")
	dome.material_override=material
	dome.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	dome.gi_mode=GeometryInstance3D.GI_MODE_DISABLED
	dome.extra_cull_margin=16384.0
	dome.visible=false
	add_child(dome)

## A strike now (development and pictures): `direction` world x/z from the camera (ZERO:
## straight ahead of the camera), `distance` metres, `bolt` a channel to the ground.
func force(direction: Vector2=Vector2.ZERO,distance: float=3000.0,bolt: bool=true) -> void:
	_forced.append({direction=direction,distance=distance,bolt=bolt})

## Main-thread cost of the last frame (µs), for --weather-ab.
var cost_us := 0

func _process(delta: float) -> void:
	var began:=Time.get_ticks_usec()
	_frame(delta)
	cost_us=Time.get_ticks_usec()-began

func _frame(delta: float) -> void:
	var real:=minf(delta,.1)
	_t+=real
	var game=driver.game if driver!=null else null
	var paused: bool=game!=null and bool(game.get("paused"))
	var rate: float=float(driver.look.get("strikes",0.0))*(1.0-WeatherState.shelter*.6) if driver!=null else 0.0
	if not _forced.is_empty():
		_begin(_forced.pop_front())
	elif not paused and rate>0.0 and _strike.is_empty() and _rng.randf()<1.0-exp(-real*rate/60.0):
		_begin({})
	var now:=Time.get_ticks_msec()
	while not WeatherState.lightning.is_empty() and now-int(WeatherState.lightning[0].at)>30000:
		WeatherState.lightning.pop_front()
	# Nothing to show (the usual case, and always in clear weather): touch nothing.
	if _strike.is_empty() and not light.visible and not dome.visible:
		WeatherState.flash=0.0
		return
	_show()

func _begin(asked: Dictionary) -> void:
	var cam:=get_viewport().get_camera_3d()
	if cam==null:return
	var direction: Vector2=asked.get("direction",Vector2.ZERO)
	if asked.has("direction") and direction==Vector2.ZERO:
		var look:=-cam.global_basis.z
		direction=Vector2(look.x,look.z)
	if direction.length()<.01:direction=Vector2.from_angle(_rng.randf()*TAU)
	direction=direction.normalized()
	# Mostly far: two strikes in three beyond 3 km; one in twenty within a kilometre.
	var distance: float=asked.get("distance",0.0)
	if distance<=0.0:
		distance=lerpf(450.0,1200.0,_rng.randf()) if _rng.randf()<.05 else 1500.0+8500.0*pow(_rng.randf(),1.4)
	var bolt: bool=asked.get("bolt",_rng.randf()<.34)
	var brightness:=clampf(pow(2200.0/distance,.8),.12,1.0)
	var pulses:=[[0.0,.12,.07]] # the stepped leader's faint glow
	var at:=.055+_rng.randf()*.03
	var strokes:=1+_rng.randi_range(0,3)
	for i in strokes:
		pulses.append([at,1.0 if i==0 else _rng.randf_range(.45,.9),_rng.randf_range(.022,.05)])
		at+=_rng.randf_range(.04,.12)
	pulses.append([.06,.22,.22+.2*_rng.randf()]) # continuing current: the slow afterglow
	if not bolt: # sheet lightning: softer, longer, flickering through the cloud
		for p in pulses:p[2]*=2.2
	_strike={t=0.0,pulses=pulses,end=at+.9,direction=direction,distance=distance,bolt=bolt,brightness=brightness,seed=_rng.randf()*100.0,
		top=atan2(1300.0,distance),spread=clampf(1500.0/distance,.22,.9)}
	strikes+=1
	WeatherState.lightning.append({at=Time.get_ticks_msec(),distance=distance,direction=direction,brightness=brightness,bolt=bolt})
	if OS.is_debug_build() and "--weather-log" in OS.get_cmdline_user_args():
		print("WEATHER strike %s %.0f m bright %.2f towards (%.2f, %.2f)" % ["bolt" if bolt else "sheet",distance,brightness,direction.x,direction.y])

static func envelope(pulses: Array,t: float) -> float:
	var e:=0.0
	for p in pulses:
		var dt: float=t-float(p[0])
		if dt<0.0:continue
		e+=float(p[1])*smoothstep(0.0,.006,dt)*exp(-dt/float(p[2]))
	return minf(e,1.4)

func _show() -> void:
	var flash:=0.0
	if not _strike.is_empty():
		_strike.t+=minf(get_process_delta_time(),.1)
		flash=envelope(_strike.pulses,_strike.t)*float(_strike.brightness)
		if _strike.t>float(_strike.end):_strike={};flash=0.0
	var open:=1.0-WeatherState.shelter
	WeatherState.flash=clampf(flash*open,0.0,1.0)
	# From inside a cab or coach the flash comes in through the glass: the shadowless light
	# and the ambient lift would light the inside as brightly as the open (they have no roof),
	# so they are turned down there; the sky, the bolt and the lit rain outside stay as they are.
	var inside: bool=driver!=null and driver.rain_view!=null and bool(driver.rain_view.camera_inside)
	var indoors:=.4 if inside else 1.0
	var dn=driver._day_night() if driver!=null else null
	if dn!=null and dn.has_method("set_flash"):dn.set_flash(WeatherState.flash*(.3 if inside else 1.0))
	var on:=flash>.003
	light.visible=on
	dome.visible=on or (not _strike.is_empty())
	if not dome.visible:return
	var cam:=get_viewport().get_camera_3d()
	if cam==null:return
	var d: Vector2=_strike.direction
	# The flash comes from the strike's side of the sky, high: the cloud base it lights.
	var from:=Vector3(d.x*.55,.80,d.y*.55).normalized()
	light.basis=Basis.looking_at(-from,Vector3.UP if absf(from.y)<.99 else Vector3.FORWARD)
	var day: float=dn.state.get("daylight",0.0) if dn!=null and not dn.state.is_empty() else 0.0
	light.light_energy=flash*lerpf(1.25,.9,day)*open*indoors
	dome.global_transform=Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*cam.far*.9),cam.global_position)
	material.set_shader_parameter("strike_dir",Vector3(d.x,0.0,d.y))
	material.set_shader_parameter("sheet",flash*lerpf(1.0,.35,day)*open)
	material.set_shader_parameter("spread",float(_strike.spread))
	var channel:=0.0
	if bool(_strike.bolt):
		channel=envelope(_strike.pulses,_strike.t)
		channel=clampf(channel*1.6,0.0,2.2)*clampf(4500.0/float(_strike.distance),.35,1.0)
	material.set_shader_parameter("bolt",channel*open)
	material.set_shader_parameter("bolt_top",float(_strike.top))
	material.set_shader_parameter("seed",float(_strike.seed))
