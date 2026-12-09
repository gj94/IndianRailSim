extends Node3D
## Spray and mist thrown up by trains at speed in medium rain and heavier (docs/weather.md),
## for the trains running near the camera (your own, from head out, and those passing a
## platform or you). Presentation only.
##
## Each bogie of the cars nearest the camera throws water off the wheels and the wet rail:
## a mist that starts at rail level, is dragged along behind the train for a moment, spreads,
## rises a little and drifts away on the wind. GPU particles, one system per train (at most
## three trains), emitted from the bogie points passed in each frame
## (game/shaders/weather_spray.gdshader, weather_spray_draw.gdshader). Lit like the rain, so
## by night it shows only where lamps or a headlight light it.
const WeatherState := preload("res://game/weather_state.gd")
const MAX_TRAINS := 3
const POINTS := 32
const AMOUNT := 900
const RANGE := 260.0
var rain
var _pool: Array[GPUParticles3D] = []
var _draws: Array[ShaderMaterial] = []
var _process_materials: Array[ShaderMaterial] = []
var _scan := 0.0
var _chosen := []                 # train views spraying now
var _last := {}                   # view id -> [position, time] of its first car (velocity)
var _velocity := {}
var _stopped: Array[float] = [-1.0,-1.0,-1.0]

func _ready() -> void:
	top_level=true
	var process_shader:=preload("res://game/shaders/weather_spray.gdshader")
	var draw_shader:=preload("res://game/shaders/weather_spray_draw.gdshader")
	for i in MAX_TRAINS:
		var p:=GPUParticles3D.new();p.name="Spray%d" % i
		p.amount=AMOUNT
		p.lifetime=1.6
		p.explosiveness=0.0
		p.fixed_fps=0
		p.interpolate=false
		p.local_coords=false
		p.draw_order=GPUParticles3D.DRAW_ORDER_VIEW_DEPTH
		var m:=ShaderMaterial.new();m.shader=process_shader
		p.process_material=m
		var quad:=QuadMesh.new();quad.size=Vector2.ONE
		var d:=ShaderMaterial.new();d.shader=draw_shader
		quad.material=d
		p.draw_pass_1=quad
		p.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		p.gi_mode=GeometryInstance3D.GI_MODE_DISABLED
		p.top_level=true
		p.emitting=false;p.visible=false
		add_child(p)
		_pool.append(p);_draws.append(d);_process_materials.append(m)

## Main-thread cost of the last frame (µs), for --weather-ab.
var cost_us := 0

func _process(delta: float) -> void:
	var began:=Time.get_ticks_usec()
	_frame(delta)
	cost_us=Time.get_ticks_usec()-began

func _frame(delta: float) -> void:
	var game=rain.game if rain!=null else null
	var cam:=get_viewport().get_camera_3d()
	var strength:=smoothstep(.35,.9,WeatherState.rain)*clampf(WeatherState.wetness*1.2,0,1)*(1.0-WeatherState.shelter)
	if game==null or cam==null or strength<=.01 or not rain.parts.spray:
		if _pool.any(func(p):return p.visible):
			for i in MAX_TRAINS:_stop(i,Time.get_ticks_msec()*.001)
		return
	_scan-=delta
	if _scan<=0.0:
		_scan=.3
		_chosen=_choose(game,cam.global_position)
	var now:=Time.get_ticks_msec()*.001
	for i in MAX_TRAINS:
		var p:=_pool[i]
		if i>=_chosen.size():
			_stop(i,now)
			continue
		var view=_chosen[i]
		# A train's view can be freed between two scans: its spray stops, and the next
		# scan chooses again.
		if not is_instance_valid(view) or view.cars.is_empty() or not view.cars.all(func(c):return is_instance_valid(c)):
			_stop(i,now)
			continue
		var info:=_points(view,cam.global_position,now)
		var speed: float=info.velocity.length()
		var k:=strength*smoothstep(7.0,28.0,speed)
		if k<=.01 or info.count==0:
			_stop(i,now)
			continue
		p.visible=true;p.emitting=true;_stopped[i]=-1.0
		p.global_position=info.centre
		p.visibility_aabb=AABB(Vector3(-info.reach,-6,-info.reach),Vector3(info.reach*2.0,16,info.reach*2.0))
		var m:=_process_materials[i]
		m.set_shader_parameter("points",info.points)
		m.set_shader_parameter("sides",info.sides)
		m.set_shader_parameter("count",info.count)
		m.set_shader_parameter("train_velocity",info.velocity)
		m.set_shader_parameter("wind",Vector3(WeatherState.wind.x,0,WeatherState.wind.y))
		m.set_shader_parameter("strength",k)
		var d:=_draws[i]
		d.set_shader_parameter("sky_light",rain._sky_light())
		d.set_shader_parameter("ambient_gain",lerpf(.12,.6,rain._daylight()))

## A system that stops emitting stays drawn while its mist drifts off (its lifetime).
func _stop(i: int,now: float) -> void:
	var p:=_pool[i]
	p.emitting=false
	if _stopped[i]<0.0:_stopped[i]=now
	if now-_stopped[i]>p.lifetime+.2:p.visible=false

## The drawn trains within range, nearest first: your own first when it is near.
func _choose(game,eye: Vector3) -> Array:
	var views: Dictionary=game.get("train_views") if game.get("train_views")!=null else {}
	var found:=[]
	for id in views:
		var view=views[id]
		if view==null or not ("cars" in view) or view.cars.is_empty():continue
		var car=view.cars[0]
		if not is_instance_valid(car):continue
		var d: float=(car as Node3D).global_position.distance_to(eye)
		var length: float=float(view.cars.size())*22.0
		if d>RANGE+length:continue
		found.append([d,view])
	found.sort_custom(func(a,b):return a[0]<b[0])
	var out:=[]
	for f in found.slice(0,MAX_TRAINS):out.append(f[1])
	return out

## Bogie points of the cars nearest the camera, and the train's velocity (from its first
## car's movement; a jump of the floating origin is not movement).
func _points(view,eye: Vector3,now: float) -> Dictionary:
	var cars: Array=view.cars
	var near:=[]
	for i in cars.size():
		var car=cars[i]
		if not is_instance_valid(car):continue
		near.append([(car as Node3D).global_position.distance_squared_to(eye),i])
	near.sort_custom(func(a,b):return a[0]<b[0])
	var points:=PackedVector4Array();var sides:=PackedVector4Array()
	var centre:=Vector3.ZERO;var reach:=10.0
	for entry in near.slice(0,POINTS/2):
		var i: int=entry[1]
		var here: Vector3=(cars[i] as Node3D).global_position
		var other: Vector3=(cars[i+1] as Node3D).global_position if i+1<cars.size() and is_instance_valid(cars[i+1]) else (cars[i-1] as Node3D).global_position if i>0 else here+Vector3.FORWARD
		var along:=(other-here) if i+1<cars.size() else (here-other)
		var spacing:=maxf(along.length(),8.0)
		along=along.normalized() if along.length()>.01 else Vector3.FORWARD
		var side:=along.cross(Vector3.UP).normalized()
		for s in [-.36,.36]:
			var at: Vector3=here+along*spacing*float(s)
			points.append(Vector4(at.x,at.y,at.z,0.0))
			sides.append(Vector4(side.x,side.y,side.z,0.0))
			centre+=at
	var count:=points.size()
	if count>0:centre/=count
	for p in points:reach=maxf(reach,Vector3(p.x,p.y,p.z).distance_to(centre)+12.0)
	while points.size()<POINTS:points.append(Vector4.ZERO);sides.append(Vector4.ZERO)
	var key=view.get_instance_id() if view is Object else hash(view)
	var first: Vector3=(cars[0] as Node3D).global_position
	var v: Vector3=_velocity.get(key,Vector3.ZERO)
	if _last.has(key):
		var dt: float=now-float(_last[key][1])
		if dt>.001:
			var step: Vector3=(first-_last[key][0])/dt
			if step.length()<120.0:v=v.lerp(step,clampf(dt/.15,0,1))
	_last[key]=[first,now];_velocity[key]=v
	return {points=points,sides=sides,count=count,centre=centre,reach=reach,velocity=v}
