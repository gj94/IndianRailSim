extends RefCounted
const Cycle:=preload("res://sim/daylight.gd")

func test_sun_rises_east_sets_west_and_night_has_no_sun():
	var dawn:=Cycle.sample((Cycle.NOON-6)*3600)
	var dusk:=Cycle.sample((Cycle.NOON+6)*3600)
	var noon:=Cycle.sample(Cycle.NOON*3600)
	var midnight:=Cycle.sample(0)
	return dawn.sun.x>.99 and dusk.sun.x<-.99 and absf(dawn.elevation)<.001 and absf(dusk.elevation)<.001 and noon.sun_energy==1.55 and noon.night==0 and midnight.sun_energy==0 and midnight.night==1 and midnight.moon_energy>0

func test_clock_wrap_and_days_repeat_without_a_midnight_jump():
	for seconds in [0,24000,43200,67500,86399]:
		if Cycle.sample(seconds)!=Cycle.sample(seconds+86400*3):return "Day rollover changed the lighting"
	var before:=Cycle.sample(86399.9);var after:=Cycle.sample(86400.1)
	return before.sun.distance_to(after.sun)<.0001 and absf(before.night-after.night)<.0001

func test_loaded_world_clock_reproduces_night_and_the_next_morning():
	var w:=preload("res://sim/layouts/traffic_service.gd").build()
	for clock in [22*3600,86400+7*3600]:
		w.time=clock-w.clock_start
		var saved:=preload("res://sim/world_snapshot.gd").capture(w)
		var loaded:=preload("res://sim/world_snapshot.gd").restore(saved)
		if not loaded.ok:return loaded.reason
		if Cycle.sample(loaded.world.clock_seconds())!=Cycle.sample(w.clock_seconds()):return "Saved clock changed the sky"
	return true

func test_twilight_is_continuous_and_bounded_through_a_whole_day():
	var previous:=Cycle.sample(0)
	for second in range(60,86401,60):
		var value:=Cycle.sample(second)
		for key in ["daylight","night","twilight","warmth"]:
			if value[key]<0 or value[key]>1 or absf(value[key]-previous[key])>.09:return "Abrupt lighting transition: "+key
		if not value.sun.is_finite() or absf(value.sun.length()-1)>.00001:return false
		previous=value
	return true

func scene() -> Dictionary:
	var view:=preload("res://game/world_view.gd").new()
	view.world=RailWorld.new();view.root=Node3D.new();view._build_environment()
	return {view=view,root=view.root}

func test_paused_clock_caches_sky_and_clock_jump_applies_immediately():
	var s:=scene();var cycle=s.view.day_night
	cycle.update(12*3600,true)
	var before: int=cycle.updates
	for i in 100:cycle.update(12*3600)
	var ok: bool=cycle.updates==before and cycle.sun.visible and not cycle.moon.visible
	cycle.update(23*3600) # Large clock jumps bypass the normal refresh throttle.
	ok=ok and not cycle.sun.visible and cycle.moon.visible and cycle.state.night==1
	cycle.update(8*3600,true) # Loading an earlier save is equally immediate.
	ok=ok and cycle.sun.visible and not cycle.moon.visible
	s.root.free();return ok

func test_graphics_changes_preserve_shadow_free_moon_and_night_fog():
	var s:=scene();var cycle=s.view.day_night
	cycle.update(23*3600,true)
	var fog: Color=cycle.environment.fog_light_color
	var options:=preload("res://game/graphics_options.gd").new();options.preset("High");options.apply_tree(s.root)
	var ok: bool=not cycle.moon.shadow_enabled and cycle.sun.shadow_enabled and cycle.environment.fog_light_color==fog
	options.set_option("shadows",0);options.apply_tree(s.root)
	cycle.update(8*3600,true)
	ok=ok and not cycle.sun.shadow_enabled and not cycle.moon.shadow_enabled
	s.root.free();return ok

func test_station_light_budget_day_switch_streaming_and_origin_shift():
	var w:=RailWorld.new()
	w.stations=[{name="Test",code="TEST",origin=Vector3.ZERO,platforms=[Rect2(-400,-7,800,6),Rect2(-400,2,800,6)]}]
	var root:=Node3D.new();var pool:=preload("res://game/station_lighting.gd").new(w,root)
	pool.update(Vector3.ZERO,Vector3.ZERO,1,Callable(),true)
	var count: int=pool.active_lights
	var position: Vector3=pool.lights[0].position
	var ok: bool=count>0 and count<=pool.MAX_LIGHTS and pool.visible_fixtures<=pool.MAX_FIXTURES and pool.lights.all(func(light):return not light.shadow_enabled)
	var origin:=Vector3(100000,0,50000)
	pool.update(Vector3.ZERO,origin,1,Callable(),true)
	ok=ok and pool.lights[0].position==position-origin and pool.active_lights==count
	pool.update(Vector3.ZERO,origin,0,Callable(),true)
	ok=ok and pool.active_lights==0 and pool.lights.all(func(light):return not light.visible)
	pool.update(Vector3.ZERO,origin,1,func(_code):return false,true)
	ok=ok and pool.active_lights==0 and pool.visible_fixtures==0
	root.free();return ok

func test_detailed_route_fixtures_follow_canopies_and_platforms():
	var w:=preload("res://sim/layouts/kerala_coast.gd").build_traffic()
	var root:=Node3D.new();var pool:=preload("res://game/station_lighting.gd").new(w,root)
	var sites:=0
	for group in pool.groups:
		for site in group.sites:
			sites+=1
			if not site.position.is_finite() or site.position.distance_to(group.origin)>700:
				root.free();return "Fixture outside station: "+group.code
	var observer: Vector3=w.stations[0].origin
	pool.update(observer,Vector3.ZERO,1,Callable(),true)
	var ok: bool=sites>100 and pool.active_lights>0 and pool.active_lights<=pool.MAX_LIGHTS
	root.free();return ok

func test_direct_shadow_light_moves_between_cached_sky_updates():
	var s:=scene();var cycle=s.view.day_night
	cycle.update(16*3600,true)
	var sky_updates: int=cycle.updates
	var previous: Basis=cycle.sun.basis
	var ok:=true
	for frame in range(1,121):
		var clock:=16*3600+frame/30.0
		cycle.update(clock)
		var expected:=Basis.looking_at(-Cycle.sample(clock).sun,Vector3.UP)
		if cycle.sun.basis==previous or not cycle.sun.basis.is_equal_approx(expected):ok=false
		previous=cycle.sun.basis
	ok=ok and cycle.updates==sky_updates
	var light_updates: int=cycle.light_updates
	for i in 20:cycle.update(16*3600+4.0)
	ok=ok and cycle.light_updates==light_updates
	s.root.free();return ok

func test_moon_has_phases_and_moonlight_follows_them():
	const Phase:=preload("res://game/day_night.gd")
	var lit:=[]
	for day in 30:lit.append(Phase.moon_illumination(day*86400.0+22*3600))
	if lit.max()<.97 or lit.min()>.03:return "No full and new moon within a month"
	var full_clock:=5*86400.0+23*3600 # moon age about 15 days
	var full_sun: Vector3=Cycle.sample(full_clock).sun
	if Phase.moon_direction(full_clock).dot(-full_sun)<.99:return "Full moon not opposite the sun"
	if Phase.moon_direction(22*3600).dot(-Cycle.sample(22*3600).sun)>.9:return "First evening moon is still full"
	var s:=scene();var cycle=s.view.day_night
	cycle.update(full_clock,true)
	var full_light: float=cycle.moon.light_energy
	cycle.update(20*86400.0+23*3600,true) # a thin moon, or none up
	var thin_light: float=cycle.moon.light_energy
	s.root.free()
	if full_light<.08 or full_light>.12:return "Full moonlight %.3f outside .08-.12" % full_light
	return true if thin_light<full_light*.5 else "Moonlight ignores the phase"

func test_towns_light_the_cloud_and_open_country_keeps_a_little():
	var Cycle:=preload("res://game/day_night.gd")
	if Cycle.town_weight(2)>=Cycle.town_weight(6):return "a large station gives more light than a halt"
	var root:=Node3D.new()
	var env:=Environment.new();env.sky=Sky.new();env.sky.sky_material=ShaderMaterial.new()
	var sun:=DirectionalLight3D.new();root.add_child(sun)
	var cycle=Cycle.new(env,sun,root)
	cycle.towns.append(Vector3(1000,2000,1.0))
	var over: float=cycle.town_light(Vector3(1000,0,2000));var far: float=cycle.town_light(Vector3(90000,0,2000))
	root.free()
	if absf(over-1.0)>.001:return "full light over a large station: %f"%over
	return true if far>0.0 and far<.5 else "some light in open country: %f"%far

## What the sunlit ground throws in under the station roofs: by day only, weaker under cloud, nothing in rain, at dusk
## and at night (those hours stay as dark as they were).
func test_the_ground_lights_the_shade_by_day_only():
	var Cycle:=preload("res://game/day_night.gd");var Weather:=preload("res://game/weather.gd")
	var root:=Node3D.new();var env:=Environment.new();env.sky=Sky.new();env.sky.sky_material=ShaderMaterial.new()
	var sun:=DirectionalLight3D.new();root.add_child(sun);var cycle=Cycle.new(env,sun,root);var got:={}
	for row: Array in [["noon",12.5,"clear"],["morning",9.0,"clear"],["cloud",12.5,"overcast"],["rain",12.5,"heavy"],["dusk",18.4,"clear"],["night",22.0,"clear"]]:
		cycle.weather=Weather.preset(row[2]);cycle.update(row[1]*3600.0,true);got[row[0]]=cycle._thrown
	root.free()
	print("  bounce ",got)
	if got.noon<.08 or got.morning<=0.0 or got.morning>=got.noon:return "by day: %s"%got
	if got.cloud>got.noon*.6:return "as light under cloud as in the sun: %s"%got
	return true if got.rain<.002 and got.dusk<.004 and got.night<.0005 else "lighter than it was in rain, at dusk or at night: %s"%got
