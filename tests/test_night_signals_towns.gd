extends RefCounted
## Night pass 2, 5 December 2026: aspects keep their colour at night, stations and
## crossings read from afar by glow points (no extra real lights), town rooms vary.
const Asset := preload("res://game/signal_asset.gd")
const Lighting := preload("res://game/station_lighting.gd")

func test_night_aspects_keep_their_colour():
	Asset.prepare()
	# Under AgX a red above about .8 (unshaded albedo) reads orange, yellow and green
	# go pale above about 1.2; at night no white is mixed into the centre.
	var ok:=Asset.lenses.size()==3
	var limits:=[1.2,1.2,.85]
	for k in Asset.lenses.size():
		var m: ShaderMaterial=Asset.lenses[k]
		var level: float=m.get_shader_parameter("night_level")
		var white: float=m.get_shader_parameter("night_white")
		ok=ok and level>.6 and level<=limits[k] and white==0.0
	# Red is the dimmest by level, but its hue must stay red: no green in its colour.
	var red: Color=Asset.COLOURS[2]
	ok=ok and red.g<.2 and red.b<.15
	return ok

func test_signal_lens_day_formula_unchanged():
	# By day the lens is what it was: the night terms fade out with night_k.
	var code: String=load("res://game/signal_lens.gdshader").code
	# (Since 8 December 2026 the lit core burns above the level by night_boost, and a little by day.)
	return code.contains("night_level*mix(1.0,night_boost,core), night_k)") and code.contains("mix(0.22, night_white, night_k)")

func test_street_lights_are_glow_points_only():
	var root:=Node3D.new()
	var w:=RailWorld.new()
	var lighting=Lighting.new(w,root)
	var lights_before: int=lighting.lights.size()
	lighting.add_crossings()
	var street:=0
	for group in lighting.groups:
		for site in group.sites:
			if site.kind=="street":street+=1
	var first: Vector3=Vector3.ZERO
	for group in lighting.groups:
		if not group.sites.is_empty():first=group.origin;break
	lighting.update(first+Vector3(0,5,200),Vector3.ZERO,1.0,Callable(),true)
	# No street site takes a real light; glows are drawn in the one existing batch.
	var ok: bool=street>200 and lighting.lights.size()==lights_before and lighting.active_lights==0
	ok=ok and lighting.visible_glows>0 and lighting.visible_fixtures==0 and lighting.visible_posts==0
	ok=ok and lighting.glows.multimesh.use_colors
	root.free()
	return ok if ok else "street %d, lights %d, glows %d" % [street,lighting.active_lights,lighting.visible_glows]

func test_far_station_glow_holds_a_visible_point():
	var code: String=load("res://game/shaders/night_point_glow.gdshader").code
	# The far floor is .45 of the near strength (the old glow fell to a sixth).
	return code.contains(".45, 1.0)") and code.contains("fog_disabled") and code.contains("blend_add")

func test_town_rooms_vary_and_half_are_cool():
	var ok:=true
	for path in ["res://game/shaders/scenery_architecture.gdshader","res://game/shaders/night_window.gdshader","res://game/shaders/scenery_impostor.gdshaderinc"]:
		var code: String=load(path).code
		ok=ok and not code.contains("step(.83") and code.contains("step(.5,fract(home_seed*5.71+")
	var cool:=0
	for i in 200:
		var c: Color=preload("res://game/residential_lighting.gd").warmth(float(i)/199.0)
		if c.b>c.r:cool+=1
	return ok and cool>70 and cool<130
