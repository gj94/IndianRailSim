extends RefCounted
## Eyes that adapt (game/eye_light.gd): exposure from where the eye is, never from the picture.
const Eye := preload("res://game/eye_light.gd")
const Daylight := preload("res://sim/daylight.gd")

func _at(s: Dictionary,inside: bool,tunnel: float,sunlit: float=1.0) -> float:
	return Eye.wanted(s.daylight*(1.0-s.night),Eye.dusk_of(s.elevation),inside,tunnel,sunlit)

func test_open_day_and_night_are_as_they_were():
	if Eye.wanted(1.0,0.0,false,0.0)!=0.0:return "the open by day changed"
	for inside in [false,true]:for tunnel in [0.0,1.0]:
		for h in [19.0,20.5,22.0,2.0,5.0,5.6]:
			var s:=Daylight.sample(h*3600.0)
			if _at(s,inside,tunnel)>.02:return "the night was lifted at %.1f h: %.2f" % [h,_at(s,inside,tunnel)]
	return true

func test_darker_places_open_the_eye_and_never_over_half_a_stop():
	var open:=Eye.wanted(1,0,false,0);var shade:=Eye.wanted(1,0,false,0,.2);var cab:=Eye.wanted(1,0,true,0);var bore:=Eye.wanted(1,0,true,1)
	if not (open<shade and shade<cab and cab<bore):return "order %s" % str([open,shade,cab,bore])
	for h in 96:
		var s:=Daylight.sample(h*900.0)
		for inside in [false,true]:for tunnel in [0.0,.5,1.0]:for sunlit in [0.0,1.0]:
			var e:=_at(s,inside,tunnel,sunlit)
			if e<0.0 or e>.5:return "%.2f stops at %.2f h" % [e,s.hour]
	return true

func test_the_day_brings_no_jump():
	var last:=0.0
	for m in 1441:
		var s:=Daylight.sample(m*60.0)
		var e:=_at(s,true,0)
		if absf(e-last)>.05:return "%.3f at minute %d" % [e-last,m]
		last=e
	var dawn:=_at(Daylight.sample(6.25*3600.0),true,0)
	return true if dawn>.35 else "at 06:15 the land stays black: %.2f" % dawn

func test_fast_into_the_light_slow_into_the_dark():
	var out:=.5;var into:=0.0
	for i in 60:out=Eye.adapted(out,0.0,1.0/60.0);into=Eye.adapted(into,.5,1.0/60.0)
	if out>.06:return "a second after the mouth it still glares: %.2f" % out
	if into>.30 or into<.15:return "a second into the bore: %.2f" % into
	# The same after a second at any frame rate, and never past the goal.
	var slow:=.5
	for i in 10:slow=Eye.adapted(slow,0.0,.1)
	return absf(slow-out)<.001 and Eye.adapted(.5,0.0,100.0)>=0.0

func test_it_sets_the_picture_and_a_jump_of_the_eye_is_at_once():
	var view:=preload("res://game/world_view.gd").new()
	view.world=RailWorld.new();view.root=Node3D.new();view._build_environment()
	var dn=view.day_night
	var eye=dn.eyes
	(Engine.get_main_loop() as SceneTree).root.add_child(view.root)
	dn.eye=Vector3(1,2,3);dn.update(43200.0,true)
	var State:=preload("res://game/weather_state.gd");var was: float=State.shelter
	State.shelter=1.0
	eye._process(.016)
	var at_once: float=eye.stops
	State.shelter=0.0
	eye._process(.016)
	var after: float=eye.stops
	State.shelter=was
	var exposure: float=eye.environment.tonemap_exposure
	view.root.free()
	if absf(at_once-.5)>.01:return "put into a tunnel it should be there: %.2f" % at_once
	return after<.5 and after>.4 and absf(exposure-pow(2.0,after))<.01
