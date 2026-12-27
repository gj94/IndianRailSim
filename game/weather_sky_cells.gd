extends RefCounted
## The rain cells in the sky (docs/weather.md "Sky, light and lightning"). Presentation only.
##
## With weather over the map (WeatherState.field, game/weather_field.gd) the sky shows where
## the weather is: each rain cell round the camera is a body of cloud in its true bearing, a
## tower low on the horizon far off, a dark wall with paler rain shafts under it nearer, its
## base overhead when you are under it (game/shaders/weather_sky_cells.gdshaderinc). Lightning
## strikes inside the cells with a storm (game/weather_lightning.gd reads `storms` here).
##
## Cost: nothing heavy on the main thread. Twenty times a second the main thread picks up the
## worker's finished result (a 13 x 5 float texture, uploaded without touching the sky's
## material, so the sky's cached cubemap is not re-rendered for it) and hands the worker the
## camera's place, the clock and the cells the weather's writer last published
## (WeatherState.cells, made on its own worker a couple of times a second). The worker moves
## them on by their own drift since then, fades cells in and out over a few seconds, keeps
## the nearest SLOTS and packs them far to near, relative to the camera. With no field it
## fades what was shown and then stops.
const PoolJob := preload("res://game/pool_job.gd")
const WeatherState := preload("res://game/weather_state.gd")
## Cells the sky shows, and the rows per cell. The texture is one texel wider: its last
## column holds what all the cells share (the noise anchor, the curtains' lean).
const SLOTS := 12
const ROWS := 5
const WIDTH := SLOTS+1
## The earth with the usual refraction, and the monsoon cloud base (as in the shader).
const EARTH_R := 8.5e6
const CLOUD_BASE := 750.0
const SOUND_SPEED := 343.0
const PACK_USEC := 50000
const FADE_SECONDS := 4.0
## The cloud is wider than the rain and pushed downwind, as in the field (its cloud comes
## over before the rain): radius x CLOUD_WIDER (half again inside the ragged rim's wander),
## centre CLOUD_AHEAD radii along the drift.
const CLOUD_WIDER := 1.35
const CLOUD_AHEAD := .35
## Lightning: strikes a minute from a cell at full storm (the south-west monsoon has little
## lightning: a fixed Stormy level is 1.3 a minute over the whole sky). Only the field's
## electric storms (storm .6-1) strike; its other deep cells (.1-.3) hardly ever.
const STORM_STRIKES := 1.4

var texture: ImageTexture
## Cells in the texture now (0 = nothing shown; the sky's cell_count).
var count := 0
## Storm cells for the lightning, picked up with the texture: [{id, centre (Vector2, map,
## at `storms_clock`), velocity, radius, core, rain, storm, top, presence}], and the summed
## strikes a minute of them all.
var storms: Array = []
var storms_clock := 0.0
var strike_rate := 0.0
## The noise anchor the sky uses now (the camera's map place less the air's drift; the
## lightning's glow uses it too, so it lights the cloud the sky draws).
var anchor := Vector2.ZERO
## Main-thread cost: the last frame's and a running mean (µs), for the report and the console.
var cost_us := 0
var cost_mean_us := 0.0

var _image: Image
var _task := -1
## This object, held while its task may run: the task's Callable holds only the object's id,
## so an owner dropping it at journey end would free it under the task (thread audit,
## 10 December 2026). Let go when the task is waited for (tick, finish).
var _task_self: RefCounted
var _last_start := -10000000
# Written by the worker only while its task runs; read on the main thread after it is done.
var _bytes := PackedByteArray()
var _count_next := 0
var _storms_next: Array = []
var _rate_next := 0.0
var _clock_next := 0.0
var _anchor_next := Vector2.ZERO
var _wall_prev := -1.0
var _live := {}
var _floats := PackedFloat32Array()
## The air's drift since the run began (m): the cloud's texture moves with it.
var _drift := Vector2.ZERO
var _drift_clock := -INF

func _init() -> void:
	_floats.resize(WIDTH*ROWS*4)
	_bytes=_floats.to_byte_array()
	_image=Image.create_from_data(WIDTH,ROWS,false,Image.FORMAT_RGBAF,_bytes)
	texture=ImageTexture.create_from_image(_image)

## Every frame (day_night.gd): picks up a finished result, and at most twenty times a second
## starts the next one. True when the texture changed.
func tick(clock: float) -> bool:
	var began:=Time.get_ticks_usec()
	var changed:=false
	if _task>=0:
		if not PoolJob.is_task_completed(_task):
			_cost(began);return false
		PoolJob.wait_for_task_completion(_task);_task=-1;_task_self=null
		_image.set_data(WIDTH,ROWS,false,Image.FORMAT_RGBAF,_bytes)
		texture.update(_image)
		count=_count_next;storms=_storms_next;strike_rate=_rate_next;storms_clock=_clock_next;anchor=_anchor_next
		changed=true
	var cells: Array=WeatherState.cells if WeatherState.field!=null else []
	if (cells.is_empty() and _live.is_empty() and count==0) or began-_last_start<PACK_USEC:
		_cost(began);return changed
	_last_start=began
	_task_self=self
	_task=PoolJob.add_task(_work.bind(cells,WeatherState.cells_clock,WeatherState.place,clock,began*1e-6),false,"Weather sky cells")
	_cost(began)
	return changed

## Wait for the worker (closing, tests).
func finish() -> void:
	if _task>=0:PoolJob.wait_for_task_completion(_task);_task=-1
	_task_self=null

func _cost(began: int) -> void:
	cost_us=Time.get_ticks_usec()-began
	cost_mean_us=lerpf(cost_mean_us,float(cost_us),.02)

## The worker's part (also called directly by tests).
## `cells` as WeatherField.cells_near gives them, made for clock `made`.
func _work(cells: Array, made: float, place: Vector2, clock: float, wall: float) -> void:
	var dt:=clampf(wall-_wall_prev,0.0,1.0) if _wall_prev>=0.0 else 10.0
	_wall_prev=wall
	# Cells published long ago (a time skip in progress) are not moved on that far.
	var drift:=clampf(clock-made,-30.0,30.0)
	var ease:=1.0-exp(-dt/1.5)
	var seen:={}
	for c: Dictionary in cells:
		if seen.size()>=SLOTS+4:break
		var id: int=int(c.get("id",0))
		seen[id]=true
		var centre: Vector2=c.centre+Vector2(c.get("velocity",Vector2.ZERO))*drift
		var s: Dictionary=_live.get(id,{})
		if s.is_empty():
			s={id=id,presence=0.0,seed=fposmod(float(id)*.6180339887,1.0)*97.0}
			for key in KEYS:s[key]=_value(c,key)
			s.heading=_heading(c);s.core_off=Vector2(c.get("core_centre",c.centre))-Vector2(c.centre)
			s.sheet=bool(c.get("sheet",false))
			_live[id]=s
		s.centre=centre;s.velocity=c.get("velocity",Vector2.ZERO);s.target=1.0
		for key in KEYS:s[key]=lerpf(float(s[key]),_value(c,key),ease)
		s.heading=lerp_angle(float(s.heading),_heading(c),ease)
		s.core_off=Vector2(s.core_off).lerp(Vector2(c.get("core_centre",c.centre))-Vector2(c.centre),ease)
	var gone:=[]
	for id in _live:
		var s: Dictionary=_live[id]
		if not seen.has(id):
			s.target=0.0
			s.centre=Vector2(s.centre)+Vector2(s.velocity)*dt
		s.presence=move_toward(float(s.presence),float(s.target),dt/FADE_SECONDS)
		s.near=maxf(Vector2(s.centre).distance_to(place)-float(s.radius),0.0)
		if float(s.presence)<=0.0 and float(s.target)<=0.0:gone.append(id)
	for id in gone:_live.erase(id)
	var shown:=_live.values()
	shown.sort_custom(func(a,b):return float(a.near)<float(b.near))
	if shown.size()>SLOTS:shown.resize(SLOTS)
	shown.reverse() # far to near: the sky lays nearer cloud over farther
	_floats.fill(0.0)
	var storms_now:=[]
	var rate:=0.0
	# The air drifts with the cells (their mean drift, weighted by how much they show).
	var flow:=Vector2.ZERO;var weight:=0.0
	for s: Dictionary in shown:
		flow+=Vector2(s.velocity)*float(s.presence)*float(s.radius);weight+=float(s.presence)*float(s.radius)
	if weight>0.0:flow/=weight
	var step:=clock-_drift_clock
	if _drift_clock>-INF and absf(step)<120.0:_drift+=flow*step
	_drift_clock=clock
	var anchor:=place-_drift
	var lean:=flow.normalized() if flow.length()>.1 else Vector2(.88,-.47)
	_put(SLOTS,0,Vector4(anchor.x,anchor.y,lean.x,lean.y))
	_anchor_next=anchor
	for i in shown.size():
		var s: Dictionary=shown[i]
		var rel: Vector2=Vector2(s.centre)-place
		_put(i,0,Vector4(rel.x,rel.y,float(s.length),float(s.width)))
		# A cloud still forming (or dying away) is thin.
		_put(i,1,Vector4(float(s.rain),float(s.storm),float(s.top),float(s.presence)*smoothstep(0.0,.4,float(s.cloud))))
		var ahead:=cloud_offset(Vector2(s.velocity),float(s.radius))
		# A sheet of steady rain (the field's `sheet`) is marked by a negative seed: a flat deck.
		_put(i,2,Vector4(-1.0-float(s.seed) if bool(s.get("sheet",false)) else float(s.seed),ahead.x,ahead.y,float(s.core)))
		var core_at:=rel+Vector2(s.core_off)
		_put(i,3,Vector4(float(s.heading),core_at.x,core_at.y,cloud_scale(float(s.cloud))))
		# The field's gloom (a peak storm's darkness, 0..1).
		_put(i,4,Vector4(float(s.gloom),0.0,0.0,0.0))
		if float(s.storm)>.02:
			var r:=strikes_a_minute(float(s.storm))*float(s.presence)
			rate+=r
			storms_now.append({id=s.id,centre=s.centre,velocity=s.velocity,radius=s.radius,core=s.core,rain=s.rain,storm=s.storm,top=s.top,presence=s.presence,rate=r,
				length=s.length,width=s.width,heading=s.heading,core_off=s.core_off,sheet=s.get("sheet",false)})
	_bytes=_floats.to_byte_array()
	_count_next=SLOTS if not shown.is_empty() else 0
	_storms_next=storms_now;_rate_next=rate;_clock_next=clock

const KEYS := ["radius","core","rain","storm","top","cloud","length","width","gloom"]

## A cell's value; the shape keys (game/weather_field.gd: `length`, `width` the ellipse's
## half-axes) fall back to its bounding radius for a round cell.
static func _value(c: Dictionary,key: String) -> float:
	if key=="length" or key=="width":return float(c.get(key,c.radius))
	if key=="gloom":return float(c.get(key,0.0))
	return float(c.get(key,1.0))

## The long axis (atan2(dx, dz)): the field's, or the drift's for a round cell.
static func _heading(c: Dictionary) -> float:
	if c.has("heading"):return float(c.heading)
	var v: Vector2=c.get("velocity",Vector2.ZERO)
	return atan2(v.x,v.y) if v.length()>.01 else 0.0

## The cloud's ellipse over the rain's as it builds (cloud 0..1); 0 before it has any.
static func cloud_scale(cloud: float) -> float:
	return 0.0 if cloud<=.01 else CLOUD_WIDER*lerpf(.45,1.0,clampf(cloud,0.0,1.0))

## The cloud's centre from the rain's: downwind, where the cell goes.
static func cloud_offset(velocity: Vector2,radius: float) -> Vector2:
	var v:=velocity.length()
	return velocity/v*CLOUD_AHEAD*radius if v>.01 else Vector2.ZERO


func _put(slot: int,row: int,v: Vector4) -> void:
	var at:=(row*WIDTH+slot)*4
	_floats[at]=v.x;_floats[at+1]=v.y;_floats[at+2]=v.z;_floats[at+3]=v.w

# --- The mapping (pure; tests/test_weather_sky.gd) -------------------------------------------

## Bearing of a map point from `place`, radians, atan2(dx, dz) (as the field's cells_near).
static func bearing(place: Vector2,point: Vector2) -> float:
	var d:=point-place
	return atan2(d.x,d.y)

## Apparent elevation (radians) of a point `height` m up, `distance` m off in plan, over a
## curved earth (refraction included), from an eye `eye` m up.
static func elevation(distance: float,height: float,eye: float=0.0) -> float:
	var d:=maxf(distance,1.0)
	return atan2(height-eye-d*d/(2.0*EARTH_R),d)

## Where a cell's cloud stands in the sky from `place` (cell as cells_near gives it): bearing,
## half its width (radians), the elevation of its top over the nearest part of its tower (the
## core's edge) and of its base over its near rim; inside the cell the base is overhead.
static func project(cell: Dictionary,place: Vector2) -> Dictionary:
	var centre: Vector2=cell.centre
	var d:=centre.distance_to(place)
	var radius: float=float(cell.radius)
	var inside:=d<radius
	var near:=maxf(d-radius,0.0)
	var tower:=maxf(d-float(cell.get("core",radius*.4)),1.0)
	return {bearing=bearing(place,centre),half_width=PI if inside else asin(clampf(radius/d,0.0,1.0)),
		top=elevation(tower,float(cell.top)),base=PI/2.0 if inside else elevation(near,CLOUD_BASE),
		inside=inside,distance=near}

## Strikes a minute from one cell at storm strength `storm` (0..1): none below a weak storm,
## a few a minute at the most.
static func strikes_a_minute(storm: float) -> float:
	return STORM_STRIKES*pow(smoothstep(.3,1.0,storm),1.5)

## A strike's place inside a storm cell: round its middle, mostly within the core.
static func strike_point(cell: Dictionary,rng: RandomNumberGenerator) -> Vector2:
	var r: float=maxf(float(cell.get("core",0.0)),float(cell.radius)*.35)*sqrt(rng.randf())*.9
	return Vector2(cell.centre)+Vector2.from_angle(rng.randf()*TAU)*r

## How long thunder takes to come `distance` m.
static func thunder_delay(distance: float) -> float:
	return distance/SOUND_SPEED

## Metres of the straight line from `from` towards `to` that lie inside the circle (centre,
## radius): the rain a flash shines through on its way out of its cell.
static func chord_inside(from: Vector2,to: Vector2,centre: Vector2,radius: float) -> float:
	var seg:=to-from
	var l:=seg.length()
	if l<1e-3:return 0.0
	var u:=seg/l
	var p:=(centre-from).dot(u)
	var perp2:=(centre-from).length_squared()-p*p
	if perp2>=radius*radius:return 0.0
	var h:=sqrt(radius*radius-perp2)
	return maxf(minf(p+h,l)-maxf(p-h,0.0),0.0)
