extends Node
## The water in the crowns near the camera, and how clouded over they are (docs/trees.md "Under cloud and in the rain").
## Published to the leaf, frond, bark and far-tree shaders as one global, `crown_weather` (game/shaders/crown_wet.gdshaderinc):
##   x  how far the sky has taken over from the sun, 0..1 (by day; at night the lamps light a crown)
##   y  how wet the leaves are, 0..1: minutes behind the ground, the upper leaves first
##   z  how much water the crown holds, 0..1: it hangs lower, and lets the rain through only when it is nearly full
##   w  how far the water has run down the trunk, 0..1: from the top; it dries last
## All 0 on a dry sunny day. The rain is that at the camera; how it differs from place to place is on the ground water map
## (game/weather_ground.gd), which the shaders read as well. Railway time, so fast-forward fills and drains crowns faster.
const WeatherState := preload("res://game/weather_state.gd")
const WeatherGround := preload("res://game/weather_ground.gd")
const EVERY := .25        # seconds between two looks
const SKIP := 120.0       # the clock moved by more: the rain of the last hours is gone through again
const HISTORY := 7200.0
const HISTORY_STEP := 30.0
var wv
## (leaves, crown, trunk, how wet the earth under a crown has become against open ground)
static var now := Vector4.ZERO
static var cloud := 0.0
## What the ground shaders withhold under a crown (game/shaders/crown_shelter.gdshaderinc): 1 dry .. 0 .. -1 it drips on.
static var shelter := 0.0
## A picture tool's own `now`; x < 0: none.
static var forced := Vector4(-1,0,0,0)
var _wet                  # game/weather_wet.gd: the weather now
var _wait := 0.0
var _clock := -INF
var _told := Vector4.ZERO
var _field = null
var _known := false

static func attach(view,root: Node) -> Node:
	var node: Node=load("res://game/crown_water.gd").new()
	node.wv=view;node.name="CrownWater";root.add_child(node)
	node.add_child(preload("res://game/crown_shelter.gd").new())
	return node

## One step of `dt` seconds under rain `rain`; `sun` 0..1 dries the leaves faster.
static func step_point(state: Vector4,rain: float,dt: float,sun: float) -> Vector4:
	var leaves:=state.x;var crown:=state.y;var trunk:=state.z;var under:=state.w
	if rain>.02:
		# Drops darken a leaf here and there, then all of them: one to four minutes.
		leaves+=(maxf(clampf(.45+rain*1.4,0.0,1.0),leaves)-leaves)*(1.0-exp(-dt/lerpf(110.0,60.0,clampf(rain/.6,0.0,1.0))))
		crown+=(1.0-crown)*(1.0-exp(-dt*rain*leaves/75.0))
		trunk+=(1.0-trunk)*(1.0-exp(-dt*smoothstep(.35,.85,crown)*sqrt(rain)/170.0))
		# The first rain stays in the crown; then more and more of it comes through.
		under+=(1.0-under)*(1.0-exp(-dt*smoothstep(.35,.85,crown)*rain/60.0))
	else:
		leaves=maxf(leaves*exp(-dt/lerpf(1100.0,480.0,sun)),minf(crown*1.2,leaves))
		crown*=exp(-dt/lerpf(620.0,430.0,sun))
		trunk*=exp(-dt/lerpf(4200.0,2400.0,sun))
		under*=exp(-dt/12600.0) # (as the soil dries: earth that stayed dry keeps its edge till all of it is dry)
	if leaves<.004:leaves=0.0
	if crown<.004:crown=0.0
	if trunk<.004:trunk=0.0
	if under<.05 and crown==0.0 and trunk==0.0:under=0.0
	return Vector4(leaves,crown,trunk,under)

## The rain of the last hours at a place, gone through step by step.
static func history(field,place: Vector2,clock: float) -> Vector4:
	var windows:=PackedFloat64Array()
	var cells: PackedFloat64Array=field._touching(place,clock-HISTORY,clock,windows)
	if cells.is_empty():return Vector4.ZERO
	var count:=int(HISTORY/HISTORY_STEP)
	var series: PackedFloat64Array=field._rain_series(place,cells,windows,clock-HISTORY+HISTORY_STEP*.5,HISTORY_STEP,count)
	var state:=Vector4.ZERO
	for k in count:
		if state!=Vector4.ZERO or series[k]>0.0:state=step_point(state,series[k],HISTORY_STEP,0.0)
	return state

## A weather with no history (a fixed level): as after ten minutes of it, or some minutes after the rain.
static func settled(rain: float,wet: float) -> Vector4:
	if rain<=.02:return Vector4(wet*.6,wet*.4,wet*.6,1.0) if wet>0.0 else Vector4.ZERO
	var state:=Vector4.ZERO
	for k in 40:state=step_point(state,rain,15.0,0.0)
	return state

## How far the sky has taken over from the sun: `strength` of the sun 0..1, `height` its sine.
static func clouded(strength: float,height: float) -> float:
	return (1.0-clampf(strength*1.25,0.0,1.0))*smoothstep(0.0,.2,height)

static func tell(value: Vector4) -> void:RenderingServer.global_shader_parameter_set("crown_weather",value)

func _exit_tree() -> void:
	now=Vector4.ZERO;cloud=0.0;shelter=0.0;tell(Vector4.ZERO)

func _process(delta: float) -> void:
	_wait-=delta
	if _wait>0.0:return
	_wait=EVERY
	var strength:=1.0;var height:=0.0
	var dn=wv.get(&"day_night") if wv!=null else null
	if dn!=null and dn.get(&"sun")!=null and not (dn.state as Dictionary).is_empty():
		height=(dn.state.get("sun",Vector3.UP) as Vector3).normalized().y
		strength=clampf(dn.sun.light_energy/dn.SUN_PEAK,0.0,1.0) if dn.sun.visible else 0.0
	cloud=clouded(strength,height)
	if _wet==null:_wet=get_parent().get_node_or_null("WeatherWet")
	var weather: Vector3=_wet.state() if _wet!=null else Vector3(WeatherState.wetness,WeatherState.puddles,WeatherState.rain)
	if forced.x>=0.0:now=forced
	else:_step(strength,weather)
	var drips:=now.y*now.w if weather.z<=.02 else 0.0
	var want:=(1.0-now.w)-drips if now!=Vector4.ZERO else 0.0
	shelter=want if absf(want-shelter)>1.2 or forced.x>=0.0 else move_toward(shelter,want,EVERY*.05)
	var value:=Vector4(cloud,now.x,now.y,now.z)
	if (value-_told).length()<.003 and (value!=Vector4.ZERO or _told==Vector4.ZERO):return
	_told=value;tell(value)

func _step(sun: float,weather: Vector3) -> void:
	var clock: float=wv.world.clock_seconds() if wv!=null and wv.get("world")!=null and wv.world!=null else -1.0
	var dt:=clock-_clock if clock>=0.0 and _clock>-INF else EVERY
	_clock=clock if clock>=0.0 else -INF
	if dt==0.0:dt=EVERY # (a picture tool's clock stands)
	if not _known or WeatherState.field!=_field or dt<0.0 or dt>SKIP:
		_known=true;_field=WeatherState.field
		now=history(_field,WeatherState.place,clock) if _field!=null and clock>=0.0 else settled(weather.z,weather.x)
		return
	if weather.z<=.02 and now==Vector4.ZERO:return
	while dt>0.0:
		now=step_point(now,weather.z,minf(dt,10.0),sun);dt-=10.0
