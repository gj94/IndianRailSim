extends RefCounted
## Bigger towns on the night sky (docs/day-night.md "Towns on the night sky"). Presentation only.
##
## A low warm dome stands over each bigger town, from the towns the game knows (game/day_night.gd `towns`):
## where it is from here, and how strong, go in a small texture whose contents change; the sky's material
## never does. The shape is in game/shaders/town_glow.gdshaderinc.
const MOST := 8
const FAR := 32000.0          # m: seen no further
const EVERY := 400            # ms

var texture: ImageTexture
var _image := Image.create_empty(MOST,1,false,Image.FORMAT_RGBAF)
var _told := -1000000
var _dark := true

func _init() -> void:
	_image.fill(Color(0,0,0,0))
	texture=ImageTexture.create_from_image(_image)

## How big a town is for the sky, 0..1, from its weight (platforms): halts and villages none.
static func size_of(weight: float) -> float:
	return smoothstep(.30,1.0,weight)

## Lamps by the hour: shops and houses go dark late, streets stay.
static func by_hour(hour: float) -> float:
	var h:=fposmod(hour+12.0,24.0) # 12 = midnight
	return lerpf(1.0,.55,smoothstep(10.0,13.0,h)*(1.0-smoothstep(16.5,17.5,h)))

## Two strengths of one town `far` metres off: x its glow in the air (more in haze), y on the cloud's underside
## (more the more closed and low the cloud is; rain between dims both).
static func strength(weight: float,far: float,hour: float,look: Dictionary) -> Vector2:
	var closed:=smoothstep(.45,1.0,float(look.get("overcast",0.0)))
	var haze:=clampf((float(look.get("haze",1.0))-1.0)/2.0,0.0,1.0)
	var rain:=clampf(float(look.get("rain",0.0)),0.0,1.0)
	var town:=size_of(weight)*by_hour(hour)*(1.0-smoothstep(FAR*.6,FAR,far))*exp(-far*rain/9000.0)
	return Vector2(town*lerpf(.6,1.0,haze)*lerpf(1.0,.7,closed),town*closed)

## [dx km, dz km, in the air, on the cloud] of the strongest, strongest first.
static func nearest(eye: Vector3,towns: PackedVector3Array,hour: float,look: Dictionary) -> Array[Vector4]:
	var all: Array[Vector4]=[]
	for t in towns:
		var way:=Vector2(t.x-eye.x,t.y-eye.z);var far:=way.length()
		if far>=FAR:continue
		var s:=strength(t.z,far,hour,look)
		if s.x>.002:all.append(Vector4(way.x*.001,way.y*.001,s.x,s.y))
	all.sort_custom(func(a: Vector4,b: Vector4)->bool:return _felt(a)>_felt(b))
	if all.size()>MOST:all.resize(MOST)
	return all

static func _felt(t: Vector4) -> float:
	return (t.z+t.w)/(4.0+Vector2(t.x,t.y).length())

## Every update of the light; does nothing by day.
func follow(eye: Vector3,towns: PackedVector3Array,night: float,hour: float,look: Dictionary,force: bool=false) -> void:
	if night<=.001:
		if not _dark:_dark=true;_image.fill(Color(0,0,0,0));texture.update(_image)
		return
	var now:=Time.get_ticks_msec()
	if not force and now-_told<EVERY:return
	_told=now;_dark=false
	var near:=nearest(eye,towns,hour,look)
	for i in MOST:
		var t: Vector4=near[i] if i<near.size() else Vector4.ZERO
		_image.set_pixel(i,0,Color(t.x,t.y,t.z,t.w))
	texture.update(_image)
