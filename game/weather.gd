extends RefCounted
## Presentation-only weather (graphics setting). Never touches the railway,
## timetables or adhesion. Each preset scales the day-night lighting:
##   cover    sky cumulus coverage (day_night_sky.gdshader cloud_cover)
##   overcast grey sky veil, sun disc, stars and moon hidden
##   sun      direct sunlight (and moonlight) multiplier
##   ambient  sky ambient multiplier (overcast skies are bright and shadowless)
##   fog      distance-haze range multiplier (<1 = thicker)
##   haze     volumetric (near) haze density multiplier
##   wet      ground/road wetness when it has rained a while (the writer eases towards it)
##   rain     rain rate 0..1 (WeatherState.rain_for)
##   dark     cloud darkening 0..1: the deck and everything it lights (WeatherState.darkness)
##   wind     mean wind at ground level, m/s (gusts come on top)
##   gusty    how strong the gusts are, 0..1 of the mean wind again
##   strikes  lightning strikes a minute (sheet and bolts, mostly far off)
## The levels and how they look: docs/weather.md. The writer: game/weather_driver.gd.
const PRESETS := {
	"clear":    {cover=.45,overcast=0.0,sun=1.0, ambient=1.0, fog=1.0, haze=1.0,wet=0.0, rain=0.0, dark=0.0, wind=1.5, gusty=.3, strikes=0.0},
	"hazy":     {cover=.30,overcast=.25,sun=.80, ambient=1.05,fog=.62, haze=1.8,wet=0.0, rain=0.0, dark=0.0, wind=1.0, gusty=.2, strikes=0.0},
	"overcast": {cover=.95,overcast=.75,sun=.30, ambient=1.25,fog=.70, haze=1.4,wet=.15, rain=0.0, dark=.08, wind=2.5, gusty=.4, strikes=0.0},
	"light":    {cover=1.0,overcast=.90,sun=.20, ambient=1.15,fog=.58, haze=1.7,wet=.85, rain=.25, dark=.20, wind=3.0, gusty=.45,strikes=0.0},
	"medium":   {cover=1.0,overcast=.96,sun=.13, ambient=1.05,fog=.46, haze=2.1,wet=1.0, rain=.50, dark=.36, wind=4.5, gusty=.55,strikes=0.0},
	"heavy":    {cover=1.0,overcast=1.0,sun=.08, ambient=.95, fog=.34, haze=2.7,wet=1.0, rain=.75, dark=.54, wind=6.5, gusty=.65,strikes=.35},
	"stormy":   {cover=1.0,overcast=1.0,sun=.05, ambient=.85, fog=.26, haze=3.3,wet=1.0, rain=1.0, dark=.70, wind=10.0,gusty=.85,strikes=4.0},
}
## The menu's values, in order. "changing" is the monsoon as it comes: showers that build,
## pass and come back over minutes (shower_rain), from a dry overcast lull to a storm.
const NAMES := ["clear","hazy","overcast","light","medium","heavy","stormy","changing"]
const LABELS := ["Clear","Humid haze","Overcast","Light rain","Medium rain","Heavy rain","Stormy","Monsoon (changing)"]
## Rain levels in order of rain rate; blend() walks along them.
const RAIN_STEPS := ["overcast","light","medium","heavy","stormy"]

## Old names still read: "monsoon" (until 8 Dec 2026, one heavy downpour) is Heavy rain.
static func canonical(name: String) -> String:
	var n := name.to_lower()
	if n=="monsoon":return "heavy"
	return n if n in NAMES else "clear"

## The preset of a level. "changing" gives the blend for the rain falling now.
static func preset(name: String) -> Dictionary:
	var n:=canonical(name)
	if n=="changing":return blend(preload("res://game/weather_state.gd").rain)
	return PRESETS[n]

## The look of rain at rate `rain` (0 a dry overcast lull .. 1 a storm), between the levels.
static func blend(rain: float) -> Dictionary:
	var r:=clampf(rain,0.0,1.0)*4.0
	var i:=mini(int(r),3)
	var a: Dictionary=PRESETS[RAIN_STEPS[i]];var b: Dictionary=PRESETS[RAIN_STEPS[i+1]]
	return mix(a,b,r-i)

static func mix(a: Dictionary,b: Dictionary,t: float) -> Dictionary:
	var out:={}
	for key in a:out[key]=lerpf(float(a[key]),float(b.get(key,a[key])),t)
	return out

## The level a rain rate reads as (changing weather), with a little hysteresis around `now`
## so a shower hovering on a boundary does not flip the level back and forth.
static func level_for_rain(rain: float,now: String="") -> String:
	var bounds:=[.05,.36,.62,.87] # overcast | light | medium | heavy | stormy
	var index:=0
	for b in bounds:if rain>=b:index+=1
	var current:=RAIN_STEPS.find(now)
	if current>=0 and absi(current-index)==1:
		var edge: float=bounds[mini(current,index)]
		if absf(rain-edge)<.03:return now
	return RAIN_STEPS[index]

## Monsoon (changing): the rain rate at railway clock `clock` (seconds). A pure function
## of the clock, so a save, a time skip or fast-forward meet the same showers. Every
## 13-minute cell may hold a shower (most do): it builds over a minute or two, holds, and
## dies away; the strongest of the neighbouring cells' showers is what falls. Between
## showers there are dry lulls under the cloud, and now and then a drizzle.
static func shower_rain(clock: float) -> float:
	const CELL:=780.0
	var k:=int(floor(clock/CELL))
	var rain:=0.0
	for j in range(k-2,k+2):
		var h1:=_hash(j*3+1);var h2:=_hash(j*3+2);var h3:=_hash(j*3+3)
		if h1<.18:continue # a cell with no shower
		var centre:=(j+.5+(h2-.5)*.8)*CELL
		var half:=150.0+h3*420.0 # 5 to 19 minutes from first drops to the last
		var u:=absf(clock-centre)/half
		if u>=1.0:continue
		# Peak: mostly medium to heavy, a storm one shower in six, a light one in five.
		var peak:=.30+.62*pow(_hash(j*3+7),.8)
		if _hash(j*3+11)>.83:peak=.9+.1*_hash(j*3+13)
		var shape:=1.0-smoothstep(.45,1.0,u) # builds and dies over the outer half
		rain=maxf(rain,peak*shape)
	var drizzle:=.08*smoothstep(.55,.9,_hash(int(floor(clock/300.0))+917))
	return maxf(rain,drizzle)

static func _hash(n: int) -> float:
	var h:=(n*374761393+668265263)&0x7fffffff
	h=((h^(h>>13))*1274126177)&0x7fffffff
	return float(h^(h>>16))/2147483647.0

## Apply to the running game: lighting, distance haze, wetness and rain. The writer node
## (game/weather_driver.gd, "Weather" under the game) then eases everything each frame.
static func apply(game, name: String, haze: Dictionary) -> void:
	var n:=canonical(name)
	if game==null or not (game is Node) or not game.is_inside_tree():
		# Menus and tools: no journey. Ground and roads take the level's wetness at once.
		var w:=preset(n)
		RenderingServer.global_shader_parameter_set("weather_wetness",float(w.wet) if w.rain>0 else 0.0)
		return
	var driver=game.get_node_or_null("Weather")
	if driver==null:
		driver=preload("res://game/weather_driver.gd").new();driver.name="Weather";driver.game=game
		game.add_child(driver)
	driver.choose(n,haze)

## Distance-haze range for the weather (graphics_options applies it; the writer moves it
## with the rain in changing weather).
static func haze_range(haze: Dictionary, name: String) -> Vector2:
	return haze_range_for(haze,float(preset(name).fog))

static func haze_range_for(haze: Dictionary, f: float) -> Vector2:
	return Vector2(haze.begin*f,lerpf(haze.begin*f+200.0,haze.end,f))
