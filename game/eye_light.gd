extends Node
## Eyes that adapt (docs/day-night.md "Eyes that adapt"). Presentation only.
##
## The exposure of the picture follows where the eye is and how light it is there: a little up inside a cab or
## coach by day, half a stop up in a tunnel, a touch up while a cloud's shadow passes, and well up for
## the half hour round sunrise and sunset. It is worked
## out from what the game knows; the picture itself is never read back from the graphics card. Into the light it
## settles within about a second, into the dark over some four. In the open by day, and at night, it is what it
## always was (1.0): the nights are as dark as docs/night.md made them.
const WeatherState := preload("res://game/weather_state.gd")
const MOST := .5          # stops: never more than this
const INSIDE := .18       # in a cab or coach by day
const TUNNEL := .5
const SHADE := .10        # under a passing cloud
const DUSK := .42         # sun on the horizon or just under it: the eye still sees verge and ballast
const INTO_LIGHT := .40   # s: time constants
const INTO_DARK := 1.5
const JUMP := 60.0        # m: the eye was put somewhere else, it did not go there

var environment: Environment
var day_night             # game/day_night.gd (its state, eye and clouds)
## Stops above the plain exposure now.
var stops := 0.0
var _at := Vector3(INF,INF,INF)
var _told := 0.0
static var enabled := OS.get_environment("TRAIN_GAME_EYES")!="0"

func _init(env: Environment=null,follower=null) -> void:
	name="EyeLight";environment=env;day_night=follower
	process_mode=Node.PROCESS_MODE_ALWAYS

## What the eye settles at, in stops. `day` 0..1 the daylight outside, `dusk` 0..1 (see `dusk_of`),
## `inside` in a cab or coach, `tunnel` 0..1, `sunlit` 0..1 how much of the sun a passing cloud lets through.
static func wanted(day: float,dusk: float,inside: bool,tunnel: float,sunlit: float=1.0) -> float:
	var open:=(INSIDE if inside else 0.0)*day+SHADE*(1.0-sunlit)*day+DUSK*dusk
	return clampf(lerpf(open,maxf(open,TUNNEL*maxf(day,dusk)),clampf(tunnel,0.0,1.0)),0.0,MOST)

## 1 with the sun about a degree under the horizon, 0 from 6 degrees up and from 6 down: the night is not lifted.
static func dusk_of(elevation: float) -> float:
	return smoothstep(-6.0,-1.5,elevation)*(1.0-smoothstep(-.5,6.0,elevation))

## A step of `delta` seconds towards it: fast into the light, slow into the dark.
static func adapted(now: float,want: float,delta: float) -> float:
	return lerpf(want,now,exp(-delta/(INTO_DARK if want>now else INTO_LIGHT)))

## In a cab, a driver's or passenger's seat, or walking through a coach (as weather_rain.gd `_shelter`).
static func is_inside(cam: Camera3D) -> bool:
	if cam==null:return false
	return cam.get("mode") in [1,2] or (cam.get("mode")==4 and not cam.get_meta("on_platform",false)) or cam.get_meta("eye_inside",false)

func _process(delta: float) -> void:
	if environment==null or day_night==null or day_night.state.is_empty():return
	var s: Dictionary=day_night.state
	var want:=0.0
	if enabled:
		want=wanted(s.daylight*(1.0-float(s.get("clock_night",s.night))),dusk_of(s.elevation),is_inside(get_viewport().get_camera_3d()),WeatherState.shelter,day_night.clouds.sunlit if day_night.clouds!=null else 1.0)
	if day_night.eye.distance_squared_to(_at)>JUMP*JUMP:stops=want
	else:stops=adapted(stops,want,minf(delta,.1))
	_at=day_night.eye
	if absf(stops-_told)>.002 or (stops==0.0 and _told!=0.0):
		_told=stops;environment.tonemap_exposure=pow(2.0,stops)
