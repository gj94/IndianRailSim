extends RefCounted
## Presentation-only clock follower. Owns no world and never advances simulation.
const Daylight := preload("res://sim/daylight.gd")
const WeatherState := preload("res://game/weather_state.gd")
var environment: Environment
var sun: DirectionalLight3D
var moon: DirectionalLight3D
var sky_material: ShaderMaterial
var state: Dictionary={}
var updates:=0
var windows:=preload("res://game/night_windows.gd").new()
var _clock:=-INF
var _wall:=-1000000
var _sky_clock:=-INF
var light_updates:=0
var weather:=preload("res://game/weather.gd").preset("clear")
var far_lamps: Node3D
## The rain cells round the camera in the sky (game/weather_sky_cells.gd), with weather over
## the map; idle with a fixed level.
var sky_cells:=preload("res://game/weather_sky_cells.gd").new()
var _cell_count_shown:=0
## The air over the land: rain veils, mist, the rainbow (game/weather_air.gd).
var air: Node3D
## With cells in the sky the deck overhead keeps this share of the weather's darkening: the
## cells' own bases draw the rest, so looking out from under a storm the sky beyond is lighter.
const DECK_DARK_SHARE:=.35
## Gloom 0..1 from the weather's darkness above Stormy's, and lamps 0..1 (see update()).
var gloom:=0.0
var lamps:=0.0
var _lamps_latched:=false
## Lamps by gloom, with hysteresis: they come on when the darkness passes LAMPS_ON (the
## light of a dusk in Heavy rain), go off again only below LAMPS_OFF, and in between follow
## the darkness up to full at .85 (a peak storm's core is .94).
const LAMPS_ON:=.72
const LAMPS_OFF:=.62
static func lamp_level(dark: float,on: bool) -> float:
	if dark>=LAMPS_ON or (on and dark>LAMPS_OFF):return clampf((dark-.55)/.30,.2,1.0)
	return 0.0
## Clouds that drift, their light and shadow (game/sky_clouds.gd).
var clouds: Node
## Bigger towns on the night sky (game/town_glow.gd).
var town_glow:=preload("res://game/town_glow.gd").new()
## The exposure of the picture by where the eye is (game/eye_light.gd).
var eyes: Node
## The deck's darkening shown now (the sky's `darkness`).
var deck_dark:=0.0

func _init(env: Environment, daylight: DirectionalLight3D, parent: Node3D) -> void:
	environment=env;sun=daylight
	sky_material=env.sky.sky_material
	# Set once: later the texture's contents change, never the material (the cubemap stays cached).
	sky_material.set_shader_parameter("storm_cells",sky_cells.texture)
	sky_material.set_shader_parameter("town_sky",town_glow.texture)
	moon=DirectionalLight3D.new();moon.name="Moonlight"
	moon.light_color=MOON_COLOUR
	moon.shadow_enabled=false
	moon.set_meta("no_night_shadow",true)
	parent.add_child(moon)
	# The lamps of trains too far away to be drawn (one batch; it binds itself
	# to the running game).
	far_lamps=preload("res://game/far_train_lights.gd").new()
	parent.add_child(far_lamps)
	clouds=preload("res://game/sky_clouds.gd").new(sky_material)
	clouds.haze=environment
	parent.add_child(clouds)
	eyes=preload("res://game/eye_light.gd").new(environment,self)
	parent.add_child(eyes)
	# Rain seen falling on the land far off (game/weather_air.gd): hidden without cells.
	air=preload("res://game/weather_air.gd").new(self)
	parent.add_child(air)

## TRAIN_GAME_AIR_LOG=1: print any update that took over a millisecond, with what ran.
var _log:=OS.get_environment("TRAIN_GAME_AIR_LOG")=="1"

func update(clock: float,force: bool=false) -> bool:
	if not _log:return _update(clock,force)
	var t0:=Time.get_ticks_usec()
	var sky_before:=updates
	var r:=_update(clock,force)
	var us:=Time.get_ticks_usec()-t0
	if us>1000:print("AIRSLOW day_night %d us (cells tick %d us, sky params %s, cells %d)" % [us,sky_cells.cost_us,str(updates!=sky_before),_cell_count_shown])
	return r

func _update(clock: float,force: bool=false) -> bool:
	sky_cells.tick(clock)
	# Cells come into the sky or the last one has faded: the one material change this needs.
	var cells_now:=sky_cells.count
	if cells_now!=_cell_count_shown:
		_cell_count_shown=cells_now
		sky_material.set_shader_parameter("cell_count",cells_now)
		force=true
	if not force and clock==_clock:
		clouds.follow(clock,eye,weather,state.sun,state.hour) # the eye moves on in a pause too
		return false
	_clock=clock;light_updates+=1
	state=Daylight.sample(clock)
	# Gloom: under a peak storm noon falls to the light of deep dusk (under the thickest cloud
	# well under 1 % of direct sun). `dark` above Stormy's .70 (the weather field's peak storms
	# reach .92-.95) takes the land's light down towards that, smoothly; and the things that
	# light up at night come on by gloom as well as by the clock: lamps from about a Heavy-rain
	# dusk, fully under a peak storm. `state.night` is what lamp, window and glow consumers read:
	# it becomes max(night by the clock, lamps by gloom); the sky's own night (stars, moon, its
	# night colours) stays with the clock (`state.clock_night`).
	# The land's light under a storm is the weather's (game/weather_field.gd's gloom gives the
	# look dark .94, sun .005, ambient .30 at a peak storm's core): it is not darkened again
	# here. `gloom` here only gives the deck back its full darkening.
	var dark_now: float=float(weather.get("dark",0.0))
	gloom=smoothstep(.62,.95,dark_now)
	lamps=lamp_level(dark_now,_lamps_latched)
	_lamps_latched=lamps>0.0
	state.clock_night=state.night
	state.night=maxf(float(state.night),lamps)
	# Direct light follows every changed simulation clock. Throttling this
	# together with the expensive sky made stationary shadows jump every 5 s.
	sun.basis=Basis.looking_at(-state.sun,Vector3.UP)
	# Atmospheric transmittance: a low sun is weaker and deep orange, a high
	# sun is bright, slightly warm white. Shade stays cooler (sky ambient).
	var elevation: float=state.elevation
	var strength:=smoothstep(-.8,9.0,elevation)*lerpf(.45,1.0,smoothstep(2.0,35.0,elevation))
	# What stands before it: a passing cloud dims it here, and its shadow lies on the land elsewhere.
	clouds.lit=clampf(strength*float(weather.sun),0.0,1.0)
	clouds.follow(clock,eye,weather,state.sun,state.hour)
	sun.light_energy=SUN_PEAK*strength*float(weather.sun)*clouds.sunlit;sun.visible=sun.light_energy>.0001
	sun.light_color=sun_colour(elevation)
	# What the sunlit ground beside them throws in under the station roofs (shaders/roof_bounce.gdshaderinc).
	var thrown: float=ROOF_BOUNCE*sun.light_energy*maxf(sin(deg_to_rad(elevation)),0.0)*(1.0-clampf(float(weather.get("rain",0.0))*2.0,0.0,1.0))
	if absf(thrown-_thrown)>.0005 or force:
		_thrown=thrown
		RenderingServer.global_shader_parameter_set("train_roof_bounce",Vector3(1.0,.88,.74)*thrown)
	# The moon keeps its phase: it lags the sun by its age, so it is not always
	# full and opposite the sun (survey, 3 December 2026). Light follows the lit
	# fraction and fades as the moon sets.
	moon_dir=moon_direction(clock)
	moon_lit=moon_illumination(clock)
	var moon_up:=smoothstep(-.02,.14,moon_dir.y)
	# One lamp for the two weak lights of the night: the moon, and under a closed deck the towns' light off the cloud,
	# straight down. It has no shadow, so it can stand for both at once: its direction and colour lean to the stronger.
	var by_moon: float=MOON_PEAK*moon_lit*moon_up*float(state.clock_night)*float(weather.sun)
	var town:=town_light(eye) if float(state.clock_night)>0.0 else 0.0
	var by_cloud: float=CLOUD_PEAK*town*float(state.clock_night)*smoothstep(.5,1.0,float(weather.overcast))
	var share:=by_cloud/maxf(by_cloud+by_moon,1e-5)
	moon.basis=Basis.looking_at(-moon_dir.lerp(Vector3(.02,1.0,.02),share).normalized(),Vector3.UP)
	moon.light_color=MOON_COLOUR.lerp(CLOUD_COLOUR,share)
	moon.light_specular=1.0-share
	moon.light_energy=by_moon+by_cloud;moon.visible=moon.light_energy>.0001
	town_glow.follow(eye,towns,state.clock_night,state.hour,weather,force)
	# Keep sky radiance/window materials cached; moving the sun does not need
	# to rebuild their cubemap every frame. Skips/load still apply immediately.
	var now:=Time.get_ticks_msec()
	if not force and absf(clock-_sky_clock)<300.0:
		if absf(clock-_sky_clock)<5.0 or now-_wall<500:return false
	_sky_clock=clock;_wall=now;updates+=1
	windows.update(state.night,state.hour)
	sky_material.set_shader_parameter("sun_direction",state.sun)
	sky_material.set_shader_parameter("moon_direction",moon_dir)
	sky_material.set_shader_parameter("moon_light",moon_lit)
	sky_material.set_shader_parameter("daylight",state.daylight)
	sky_material.set_shader_parameter("twilight",state.twilight)
	sky_material.set_shader_parameter("night",state.clock_night)
	sky_material.set_shader_parameter("cloud_cover",float(weather.cover))
	sky_material.set_shader_parameter("overcast",float(weather.overcast))
	var dark: float=float(weather.get("dark",0.0))
	# (Under a peak storm the deck overhead is the storm's own base: all of the darkening.)
	deck_dark=dark*(lerpf(DECK_DARK_SHARE,1.0,gloom) if _cell_count_shown>0 else 1.0)
	sky_material.set_shader_parameter("darkness",deck_dark)
	sky_material.set_shader_parameter("open_overcast",open_overcast(clock))
	sky_material.set_shader_parameter("town_light",town)
	# Reflections and ambient light take all of a peak storm's cells (half in ordinary rain).
	sky_material.set_shader_parameter("cell_cubemap_share",lerpf(.5,1.0,gloom))
	var tint:=sun_colour(state.elevation)
	sky_material.set_shader_parameter("sun_tint",Vector3(tint.r,tint.g,tint.b))
	RenderingServer.global_shader_parameter_set("train_night_glow",1.8*state.night)
	preload("res://game/train_night_lights.gd").set_night(state.night)
	_ambient_energy=lerpf(NIGHT_AMBIENT,DAY_AMBIENT,state.daylight)*lerpf(1.0,float(weather.ambient),state.daylight)
	# With global illumination on, the engine takes that in place of the ambient light within some 130 m of the eye, so
	# the grey light that stands for the sun in rain (game/weather.gd) has to be given to it too.
	var gi: float=GI_ENERGY*lerpf(1.0,maxf(float(weather.ambient)/1.15,1.0),smoothstep(0.0,.25,float(weather.get("rain",0.0)))*float(state.daylight))
	if absf(environment.sdfgi_energy-gi)>.002:environment.sdfgi_energy=gi
	# Tropical midday is crisp: firmer contrast and fuller colour by clear day,
	# gentler at night so dark ground is not crushed to black.
	var clear: float=state.daylight*(1.0-float(weather.overcast))
	# Warm bounce from sunlit ground and laterite into shade: sky-only ambient
	# left canopy and shed shade cold blue-grey (survey KTYM/TVC at 11:00).
	_ambient_colour=GROUND_BOUNCE*clampf(strength,0.0,1.0)
	_ambient_sky=1.0-BOUNCE_SHARE*clear*smoothstep(0.0,1.0,strength)
	_apply_ambient()
	environment.adjustment_contrast=lerpf(1.0,DAY_CONTRAST,clear)
	environment.adjustment_saturation=lerpf(1.0,DAY_SATURATION,clear)
	# Night distance haze is near-black blue: a lighter one left a pale patch
	# wherever the view opened down the line to the horizon (R63 playtest).
	# By day a clear blue-grey that only builds with distance, not a milky veil.
	var haze:=Color(.016,.022,.036).lerp(Color(.62,.72,.84),state.daylight)
	haze=haze.lerp(Color(.86,.55,.34),state.twilight*.45*state.daylight*(1.0-float(weather.overcast)))
	# Under a rain deck the distance fades into the deck's own grey at the horizon (the sky
	# shader's deck: darker with the cloud, paler where rain hangs low).
	haze=haze.lerp(Color(.62,.65,.68)*maxf(state.daylight,.03)*(1.0-.42*dark),float(weather.overcast)*.8)
	environment.fog_light_color=haze
	# The scatter glow belongs to the sun; the moon must not light a halo in the
	# distance fog, and the night sky is too dark to tint it much.
	environment.fog_sun_scatter=.25*state.daylight
	# With cells in the sky the distance takes more of the sky's colour in its own direction
	# (from the cached cubemap): the land under a storm's wall darkens, the land under a
	# bright sky stays light.
	environment.fog_aerial_perspective=lerpf(.2,.4,state.daylight)+(.25 if _cell_count_shown>0 else 0.0)
	# Thicker humid air at night and at dawn makes beams and lamp halos read.
	# By clear day it stays thin: .0016 put a 23% white veil over everything
	# beyond the 160 m volume and made noon read as overcast.
	environment.volumetric_fog_density=(lerpf(.0045,.0007,state.daylight)+.002*state.twilight)*float(weather.haze)
	environment.volumetric_fog_ambient_inject=lerpf(0.0,.15,state.daylight)
	# Global illumination lights the haze by day (sunlit air). At night its
	# coarse probe grid put pale blobs in the mist over open track and a milky
	# veil around the headlight's pool (R63 playtest), so it fades out.
	environment.volumetric_fog_gi_inject=.6*state.daylight
	return true

## The deck where no cell's cloud is (the sky's `open_overcast`): the weather field's background
## cover round the camera as the writer turns it into a look (the preset's dry level under thin
## cloud, overcast under thick). 1 without cells (nothing changes).
func open_overcast(clock: float) -> float:
	var field=WeatherState.field
	if field==null or _cell_count_shown<=0:return 1.0
	var Weather:=preload("res://game/weather.gd")
	var cover: float=field.background_cover(WeatherState.place,clock)
	var dry: String=str(field._p.get("dry","clear")) if field.get("_p")!=null else "clear"
	var dry_oc: float=float(Weather.PRESETS.get(dry,Weather.PRESETS.clear).overcast)
	return lerpf(dry_oc,float(Weather.PRESETS.overcast.overcast),smoothstep(.3,.95,cover))

## The light of the towns under a cloud deck (the sky's `town_light`), 0..1: some everywhere, for coastal Kerala is one
## long village, and more near a station, by its platforms. Both are guesses.
var eye:=Vector3.ZERO                # the camera on the map, set by world_view.gd
var towns:=PackedVector3Array()      # x, z, weight of each station
const TOWN_EVERYWHERE:=.4
const TOWN_REACH:=3500.0
static func town_weight(platforms: int) -> float:
	return clampf(platforms/6.0,.15,1.0)

func town_light(at: Vector3) -> float:
	var most:=0.0
	for t in towns:
		var d:=Vector2(t.x-at.x,t.y-at.z).length_squared()/(TOWN_REACH*TOWN_REACH)
		if d<9.0:most=maxf(most,t.z*exp(-d))
	return lerpf(TOWN_EVERYWHERE,1.0,most)

## A lightning flash (game/weather_lightning.gd), 0..1, on top of the ambient light: the
## cloud lit from inside lights everything from everywhere for a few frames, cab interiors
## through their glass too. The flash's own directional light does the rest.
var flash:=0.0
var _ambient_energy:=0.42
var _ambient_colour:=Color.BLACK
var _ambient_sky:=1.0
const FLASH_COLOUR:=Color(.70,.77,.95)

func set_flash(amount: float) -> void:
	if amount==flash:return
	flash=amount
	_apply_ambient()

func _apply_ambient() -> void:
	if flash<=0.0:
		environment.ambient_light_energy=_ambient_energy
		environment.ambient_light_color=_ambient_colour
		environment.ambient_light_sky_contribution=_ambient_sky
		return
	var f:=clampf(flash,0.0,1.0)
	environment.ambient_light_energy=_ambient_energy
	environment.ambient_light_sky_contribution=_ambient_sky*(1.0-.75*f)
	environment.ambient_light_color=_ambient_colour+FLASH_COLOUR*(f*.55/maxf(_ambient_energy,.05))

const SUN_PEAK:=2.4
## Full-moon light. Was .22 at every night, which read every field and the
## ballast clearly at 22:00 without the headlight.
const MOON_PEAK:=.11
const MOON_COLOUR:=Color(.64,.73,.91)
## The towns' light off a closed cloud deck, on the land (28 December 2026). Without it the open line in the rain was
## black: the night sky alone gives the ground less than one step of 255. A guess, set by eye: ground 3 to 8 of 255.
const CLOUD_PEAK:=.075
const CLOUD_COLOUR:=Color(1.0,.90,.78)
const DAY_AMBIENT:=.8
const GI_ENERGY:=1.3   # as world_view.gd sets it up
const NIGHT_AMBIENT:=.55
const DAY_CONTRAST:=1.1
const GROUND_BOUNCE:=Color(.47,.37,.25)
const BOUNCE_SHARE:=.35
## Of the sun's light on level ground, what arrives under a station roof off floor, track and the wall opposite.
static var ROOF_BOUNCE:=0.0 if OS.get_environment("TRAIN_GAME_NO_ROOF_BOUNCE")=="1" else .075   # (0 for comparisons)
var _thrown:=-1.0
const DAY_SATURATION:=1.08
## Moon age in days (0 new, 14.77 full) at clock 0 of the first day: a waxing
## gibbous evening moon that sets around 01:40, so the small hours are dark.
## It ages one day per day of clock, so later days show other phases.
const MOON_AGE:=9.0
const SYNODIC_MONTH:=29.53
var moon_dir:=Vector3.DOWN
var moon_lit:=0.0

static func moon_age(clock: float) -> float:
	return fposmod(MOON_AGE+clock/Daylight.DAY,SYNODIC_MONTH)

## Lit fraction of the disc, 0 at new moon, 1 at full.
static func moon_illumination(clock: float) -> float:
	return (1.0-cos(TAU*moon_age(clock)/SYNODIC_MONTH))*.5

## The moon follows the sun's path a phase-dependent time behind it (rises
## later each day); full moon stands opposite the sun.
static func moon_direction(clock: float) -> Vector3:
	var lag:=moon_age(clock)/SYNODIC_MONTH*Daylight.DAY
	return Daylight.sample(clock-lag).sun

## Sunlight colour after the atmosphere, by solar elevation in degrees.
static func sun_colour(elevation: float) -> Color:
	var stops:=[[-1.0,Color(1.0,.36,.12)],[2.0,Color(1.0,.47,.20)],[6.0,Color(1.0,.62,.36)],[12.0,Color(1.0,.75,.53)],
		[22.0,Color(1.0,.85,.69)],[40.0,Color(1.0,.93,.83)],[70.0,Color(1.0,.97,.92)]]
	if elevation<=stops[0][0]:return stops[0][1]
	for i in range(1,stops.size()):
		if elevation<=stops[i][0]:
			var t: float=(elevation-stops[i-1][0])/(stops[i][0]-stops[i-1][0])
			return (stops[i-1][1] as Color).lerp(stops[i][1],smoothstep(0.0,1.0,t))
	return stops[-1][1]

func bind_scenery(library,extras: Array=[]) -> void:
	windows.bind(library,extras)
	windows.update(state.get("night",0.0),state.get("hour",12.0))
