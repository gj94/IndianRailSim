extends Node3D
## Lightning in a storm (Stormy, now and then in Heavy rain, and in the storms of changing
## weather; docs/weather.md). Presentation only.
##
## A strike is a few return strokes in a fraction of a second, as real lightning flickers:
## a faint leader, a bright first stroke, one to three more 40-120 ms apart, a fading glow.
## Most strikes are far off (2-10 km) and inside the cloud: sheet lightning lights a patch
## of the cloud deck and, faintly, everything. One in three shows a channel to the ground.
## The rain between dims what reaches the eye (through_rain), not the thunder.
## What it does, for a few frames only:
##  - one DirectionalLight3D (no shadow, kept out of global illumination) from the strike's
##    side of the sky lights the land, the trains, the rain and the haze;
##  - day_night.gd lifts the ambient light a little (cab interiors flash through the glass);
##  - an additive dome just inside the far plane (game/shaders/weather_lightning_sky.gdshader)
##    lights the cloud around the strike and draws the channel; the sky's own cached
##    cubemap is not touched, so a flash costs no sky redraw;
##  - WeatherState.lightning gets the strike (the thunder: `distance` / 343 m/s later),
##    WeatherState.flash the flash now.
##
## With weather over the map (WeatherState.field) lightning belongs to the cells: strikes
## happen inside cells with a storm, at a place inside the cell, at a rate that follows the
## cell's storm (game/weather_sky_cells.gd strikes_a_minute), so the flash, the lit cloud and
## the channel stand in the storm's true bearing at its true distance, and the thunder comes
## from there that much later. A storm 20-40 km off at night is a silent flicker in its cloud
## on the horizon (the dome lights only that cell's cloud; thunder is not heard that far).
const WeatherState := preload("res://game/weather_state.gd")
const Cells := preload("res://game/weather_sky_cells.gd")
const WeatherAir := preload("res://game/weather_air.gd")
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

## The dome and the flash's light are drawn (dark, adding nothing) for the first frames after
## the weather starts, so their shaders and pipelines are ready before the first strike.
var _warm := 3

func _warm_up() -> void:
	var cam:=get_viewport().get_camera_3d()
	_warm-=1
	if cam==null or _warm<=0:
		dome.visible=false;light.visible=false;light.light_energy=0.0
		if cam==null:_warm=0
		return
	material.set_shader_parameter("sheet",0.0);material.set_shader_parameter("bolt",0.0)
	dome.global_transform=Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*cam.far*.9),cam.global_position)
	dome.visible=true
	light.light_energy=0.0;light.visible=true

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
	var cells=_cells()
	var rate: float=0.0
	if cells!=null:rate=float(cells.strike_rate)*(1.0-WeatherState.shelter*.6)
	elif driver!=null:rate=float(driver.look.get("strikes",0.0))*(1.0-WeatherState.shelter*.6)
	if not _forced.is_empty():
		_begin(_forced.pop_front())
	elif not paused and rate>0.0 and _strike.is_empty() and _rng.randf()<1.0-exp(-real*rate/60.0):
		_begin({})
	if _warm>0:
		_warm_up()
		return
	var now:=Time.get_ticks_msec()
	while not WeatherState.lightning.is_empty() and now-int(WeatherState.lightning[0].at)>30000:
		WeatherState.lightning.pop_front()
	# Nothing to show (the usual case, and always in clear weather): touch nothing.
	if _strike.is_empty() and not light.visible and not dome.visible:
		WeatherState.flash=0.0
		return
	_show()

## The sky's cells while the weather is over the map and the sky shows them; null otherwise.
func _cells():
	if WeatherState.field==null:return null
	var dn=driver._day_night() if driver!=null else null
	var cells=dn.get("sky_cells") if dn!=null else null
	return cells if cells!=null and int(cells.count)>0 else null

## A strike inside one of the storm cells, picked by their rates: where, how far, which way.
## `only` a cell's id (pictures): strike in that one.
func _in_cell(cells,only: int=-1) -> Dictionary:
	var total: float=float(cells.strike_rate)
	if (total<=0.0 and only<0) or cells.storms.is_empty():return {}
	var pick:=_rng.randf()*total
	var cell: Dictionary=cells.storms[-1]
	for c: Dictionary in cells.storms:
		if only>=0:
			if int(c.id)==only:cell=c;break
			continue
		pick-=float(c.rate)
		if pick<=0.0:cell=c;break
	if only>=0 and int(cell.id)!=only:return {}
	var game=driver.game if driver!=null else null
	var clock: float=game.world.clock_seconds() if game!=null and game.get("world")!=null else float(cells.storms_clock)
	var moved:=cell.duplicate()
	moved.centre=Vector2(cell.centre)+Vector2(cell.velocity)*clampf(clock-float(cells.storms_clock),-30.0,30.0)
	var point:=Cells.strike_point(moved,_rng)
	var place: Vector2=WeatherState.place
	var to:=point-place
	var distance:=maxf(to.length(),150.0)
	var direction:=to/to.length() if to.length()>1.0 else Vector2.from_angle(_rng.randf()*TAU)
	# The rain the flash shines through: the camera's own over its first few kilometres, and
	# the storm's own from the strike out of its cell.
	var through:=WeatherState.rain*minf(distance,3000.0)+float(cell.rain)*Cells.chord_inside(point,place,moved.centre,float(cell.radius))*.7
	# The cloud lit from inside shows over the rain, not through it: only the camera's own rain
	# dims it. A storm 30 km off at night lights up its whole cloud on the horizon.
	var sky:=clampf(pow(9000.0/distance,.6),.3,1.0)*exp(-WeatherState.rain*minf(distance,3000.0)*RAIN_VEIL)
	return {direction=direction,distance=distance,veil=exp(-through*RAIN_VEIL),cell=moved,place=place,sky=sky,anchor=cells.anchor}

func _begin(asked: Dictionary) -> void:
	var cam:=get_viewport().get_camera_3d()
	if cam==null:return
	if asked.is_empty():
		var cells=_cells()
		if cells!=null:
			asked=_in_cell(cells)
			if asked.is_empty():return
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
	# (Fixed levels place strikes within 10 km, above the floor; the map's storms reach 60 km.)
	var brightness:=clampf(pow(2200.0/distance,.8),.05,1.0)
	# What reaches the eye through the rain between: a bolt 8 km off in a downpour is a dull
	# glow in the cloud, not a crisp line. The thunder keeps the full brightness.
	var veil: float=float(asked.veil) if asked.has("veil") else through_rain(distance,WeatherState.rain)
	var pulses:=[[0.0,.12,.07]] # the stepped leader's faint glow
	var at:=.055+_rng.randf()*.03
	var strokes:=1+_rng.randi_range(0,3)
	for i in strokes:
		pulses.append([at,1.0 if i==0 else _rng.randf_range(.45,.9),_rng.randf_range(.022,.05)])
		at+=_rng.randf_range(.04,.12)
	pulses.append([.06,.22,.22+.2*_rng.randf()]) # continuing current: the slow afterglow
	if not bolt: # sheet lightning: softer, longer, flickering through the cloud
		for p in pulses:p[2]*=2.2
	_strike={t=0.0,pulses=pulses,end=at+.9,direction=direction,distance=distance,bolt=bolt,brightness=brightness*veil,veil=veil,seed=_rng.randf()*100.0,
		top=atan2(1300.0,distance),spread=clampf(1500.0/distance,.22,.9),bottom=0.0,glow_top=atan2(1300.0,distance)*.8,land=1.0,cell=null}
	if asked.has("cell"):
		# In a cell: the channel from its base (over the curved earth) to the ground, which a
		# far strike has below the horizon; the glow fills that cell's cloud up to near its top.
		var cell: Dictionary=asked.cell
		var top: float=float(cell.top)
		_strike.top=maxf(Cells.elevation(distance,Cells.CLOUD_BASE*1.5),.004)
		_strike.bottom=minf(Cells.elevation(distance,0.0),0.0)
		_strike.glow_top=maxf(Cells.elevation(distance,top*.75),_strike.top)
		_strike.spread=clampf(asin(clampf(maxf(float(cell.core),float(cell.radius)*.5)/distance,0.0,1.0)),.04,.9)
		# A far flash lights the cloud, hardly the land: light on the ground falls off faster.
		_strike.land=clampf(3000.0/distance,0.0,1.0)
		_strike.cell=_cell_vectors(cell,Vector2(asked.place))
		_strike.anchor=asked.get("anchor",Vector2.ZERO)
		# The dome's cloud glow by its own brightness (see _in_cell), not the land's.
		_strike.sheet_gain=float(asked.sky)/maxf(float(_strike.brightness),.001)
	strikes+=1
	WeatherState.lightning.append({at=Time.get_ticks_msec(),distance=distance,direction=direction,brightness=brightness,bolt=bolt})
	if OS.is_debug_build() and "--weather-log" in OS.get_cmdline_user_args():
		print("WEATHER strike %s %.0f m bright %.2f towards (%.2f, %.2f)" % ["bolt" if bolt else "sheet",distance,brightness,direction.x,direction.y])

## The struck cell as the dome's shader takes it (weather_sky_cells.gdshaderinc), relative
## to `place`.
static func _cell_vectors(cell: Dictionary,place: Vector2) -> Array:
	var rel:=Vector2(cell.centre)-place
	var ahead:=Cells.cloud_offset(Vector2(cell.velocity),float(cell.radius))
	var core_at:=rel+Vector2(cell.get("core_off",Vector2.ZERO))
	return [Vector4(rel.x,rel.y,Cells._value(cell,"length"),Cells._value(cell,"width")),
		Vector4(float(cell.rain),float(cell.storm),float(cell.top),1.0),
		Vector4((-1.0 if bool(cell.get("sheet",false)) else 1.0)*fposmod(float(cell.id)*.6180339887,1.0)*97.0-(1.0 if bool(cell.get("sheet",false)) else 0.0),ahead.x,ahead.y,float(cell.core)),
		Vector4(Cells._heading(cell),core_at.x,core_at.y,Cells.cloud_scale(1.0))]

## How much of a strike `distance` metres off shows through rain at rate `rain` (0..1).
const RAIN_VEIL := .0004
static func through_rain(distance: float,rain: float) -> float:
	return exp(-distance*clampf(rain,0.0,1.0)*RAIN_VEIL)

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
	var land: float=float(_strike.get("land",1.0)) if not _strike.is_empty() else 1.0
	WeatherState.flash=clampf(flash*open*land,0.0,1.0)
	# The rain round the strike lights up (game/weather_air.gd's veils).
	if not _strike.is_empty() and flash>.003:
		var sd: Vector2=Vector2(_strike.direction)*float(_strike.distance)
		WeatherAir.strike=Vector4(sd.x,sd.y,flash*open,0.0)
	elif WeatherAir.strike.z!=0.0:WeatherAir.strike=Vector4.ZERO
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
	light.light_energy=flash*lerpf(1.25,.9,day)*open*indoors*land
	dome.global_transform=Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*cam.far*.9),cam.global_position)
	material.set_shader_parameter("strike_dir",Vector3(d.x,0.0,d.y))
	material.set_shader_parameter("sheet",flash*float(_strike.get("sheet_gain",1.0))*lerpf(1.0,.35,day)*open)
	material.set_shader_parameter("spread",float(_strike.spread))
	var channel:=0.0
	if bool(_strike.bolt):
		channel=envelope(_strike.pulses,_strike.t)
		channel=clampf(channel*1.6,0.0,2.2)*clampf(4500.0/float(_strike.distance),.35,1.0)*float(_strike.veil)
	material.set_shader_parameter("bolt",channel*open)
	material.set_shader_parameter("bolt_top",float(_strike.top))
	material.set_shader_parameter("bolt_bottom",float(_strike.bottom))
	material.set_shader_parameter("glow_top",float(_strike.glow_top))
	material.set_shader_parameter("seed",float(_strike.seed))
	var cell=_strike.cell
	material.set_shader_parameter("cell_on",cell!=null)
	if cell!=null:
		material.set_shader_parameter("cell_g",cell[0])
		material.set_shader_parameter("cell_p",cell[1])
		material.set_shader_parameter("cell_q",cell[2])
		material.set_shader_parameter("cell_r",cell[3])
		material.set_shader_parameter("cell_anchor",_strike.get("anchor",Vector2.ZERO))
		material.set_shader_parameter("deck_cover",float(dn.weather.get("overcast",0.0)) if dn!=null else 0.0)
