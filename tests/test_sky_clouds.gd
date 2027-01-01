extends RefCounted
## Fair-weather clouds with bodies (game/sky_clouds.gd, docs/day-night.md "Clouds with bodies").
const Clouds := preload("res://game/sky_clouds.gd")
const Weather := preload("res://game/weather.gd")
const WeatherState := preload("res://game/weather_state.gd")

func _view() -> Dictionary:
	var view:=preload("res://game/world_view.gd").new()
	view.world=RailWorld.new();view.root=Node3D.new();view._build_environment()
	return {view=view,root=view.root,dn=view.day_night}

func test_cover_follows_the_weather_and_the_hour():
	var noon:=func(level: String)->Dictionary:return Clouds.amounts(Weather.PRESETS[level],12.5)
	if noon.call("clear").seen<.99 or noon.call("clear").cover<.3:return "a clear day has cumulus"
	if noon.call("hazy").cover>=noon.call("clear").cover:return "hazy air has less of it"
	# Under a closed sky none of it is seen, so nothing is drawn and nothing throws a shadow.
	for level in ["overcast","light","medium","heavy","stormy"]:
		if noon.call(level).seen>.001:return level+" should hide the cumulus"
	# The broken sheet closes with the cover, never the other way.
	var before:=-1.0
	for i in 21:
		var s: float=Clouds.amounts({cover=i/20.0},12.5).sheet
		if s<before-1e-6:return "the sheet opened as the cover grew"
		before=s
	# Dawn has less than noon, and it is built up and gone without a jump.
	var last: Dictionary=Clouds.amounts(Weather.PRESETS.clear,0.0)
	for m in range(1,24*60+1):
		var a: Dictionary=Clouds.amounts(Weather.PRESETS.clear,fposmod(m/60.0,24.0))
		for key in a:if absf(float(a[key])-float(last[key]))>.02:return "%s jumps at %d min" % [key,m]
		last=a
	return Clouds.amounts(Weather.PRESETS.clear,6.25).cover<noon.call("clear").cover*.7

func test_a_cloud_grows_stands_and_goes():
	var m:=Vector4(.8,.0,.1,.5) # a middling place in a cloud whose life begins now
	var most:=0.0;var last:=Clouds.body_of(m,0.0,.6)
	if last>0.0:return "born with a body"
	for i in range(1,1001):
		var b:=Clouds.body_of(m,i/1000.0,.6)
		if absf(b-last)>.01:return "the body jumps"
		most=maxf(most,b);last=b
	if absf(most-.8)>.01 or last>.001:return "most %.2f end %.2f" % [most,last]
	if Clouds.body_of(Vector4(.8,.0,.9,.5),.4,.3)>0.0:return "a cloud of high rank needs more cover"
	return true

func test_the_sun_goes_behind_a_cloud_and_comes_out_slowly():
	var s:=_view();var dn=s.dn
	WeatherState.field=null
	dn.weather=Weather.PRESETS.clear.duplicate();dn.eye=Vector3(1000,5,2000)
	var clock:=43200.0;dn.update(clock,true)
	var low:=1.0;var high:=0.0;var last: float=dn.clouds.sunlit;var worst:=0.0;var when:=""
	for i in 7200: # two hours, a second at a time
		clock+=1.0;dn.update(clock)
		var now: float=dn.clouds.sunlit
		if absf(now-last)>worst:
			worst=absf(now-last);when="%d s, %.2f to %.2f, map %s life %.3f" % [i,last,now,str(dn.clouds.map_value(dn.clouds.map_at+Clouds.to_cloud(dn.state.sun))),dn.clouds.life]
		last=now;low=minf(low,now);high=maxf(high,now)
		if absf(dn.sun.light_energy-dn.SUN_PEAK*dn.clouds.lit*now)>.001:s.root.free();return "the sun does not follow"
	s.root.free()
	if high<.999 or low>.5:return "in two hours no shadow passed (%.2f..%.2f)" % [low,high]
	if worst>.12:return "the light jumped by %.2f in a second (%s)" % [worst,when]
	return true

func test_no_cloud_shadow_under_a_closed_sky_or_at_night():
	var s:=_view();var dn=s.dn
	WeatherState.field=null
	for level in ["overcast","stormy"]:
		dn.weather=Weather.PRESETS[level].duplicate()
		for i in 60:
			dn.update(43200.0+i*20.0,true)
			if dn.clouds.sunlit!=1.0:s.root.free();return "a cumulus shadow under "+level
	dn.weather=Weather.PRESETS.clear.duplicate()
	dn.update(79200.0,true)
	var ok: bool=dn.clouds.sunlit==1.0
	s.root.free();return ok

func test_the_air_goes_with_the_wind_and_a_pause_holds_it():
	var s:=_view();var c=s.dn.clouds
	WeatherState.field=null
	var way:=Clouds.air_speed(Weather.PRESETS.clear)
	if way.length()<4.0 or way.length()>16.0:return "speed %.1f" % way.length()
	if way.normalized().dot(preload("res://game/weather_driver.gd").WIND_TOWARDS.normalized())<.999:return "not the game's wind"
	var sun:=Vector3(.2,.9,.1).normalized()
	c.follow(43200.0,Vector3.ZERO,Weather.PRESETS.clear,sun,12.0)
	var at: Vector2=c.map_at
	c.follow(43200.0,Vector3.ZERO,Weather.PRESETS.clear,sun,12.0)
	if c.map_at!=at:s.root.free();return "clouds moved in a pause"
	c.follow(43210.0,Vector3.ZERO,Weather.PRESETS.clear,sun,12.0)
	var moved:=Clouds._apart(at,c.map_at)
	s.root.free()
	return moved.distance_to(way*10.0)<.1

func test_the_map_repeats_without_a_seam():
	var s:=_view();var c=s.dn.clouds
	var ok:=true
	for i in 40:
		var y:=i*487.0
		ok=ok and c.map_value(Vector2(-1.0,y)).distance_to(c.map_value(Vector2(1.0,y)))<.25 and c.map_value(Vector2(3.0,y)).is_equal_approx(c.map_value(Vector2(3.0+Clouds.TILE,y)))
	s.root.free();return ok

func test_fast_forward_makes_the_pictures_sooner():
	if Clouds.pace(8.0+40.0)!=Clouds.EVERY:return "a fast train at normal speed costs more"
	return true if Clouds.pace(32.0*8.0)<1.5 and Clouds.pace(1e6)>=.4 else "in fast-forward the clouds shear"

func test_another_view_gets_its_own_picture():
	return true if Clouds.leapt(0.0,300.0) and Clouds.leapt(900.0,0.0) and not Clouds.leapt(50.0,3.0) else "a cut to another view is not seen as one"
