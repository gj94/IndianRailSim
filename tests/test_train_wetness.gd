extends RefCounted
## A train's water history (game/train_wetness.gd): how its bodies wet, run, pour and dry.
const W := preload("res://game/train_wetness.gd")

func _run(c: PackedFloat32Array, seconds: float, rain: float, on := 0.0, speed := 0.0, cover := 0.0, roofed := 0.0, sun := 0.0, night := 0.0, dt := 1.0) -> PackedFloat32Array:
	var t := 0.0
	while t < seconds - .001:
		W.step(c, dt, rain, on, speed, cover, 0.0, roofed, sun, night, 0.0); t += dt
	return c

func test_rain_wets_roof_then_windward_then_lee():
	var c := _run(W.fresh(), 20.0, .8, 4.0)
	if not (c[W.ROOF] > c[W.FILM_P] and c[W.FILM_P] > c[W.FILM_N] + .1): return "roof %.2f, windward %.2f, lee %.2f after 20 s" % [c[W.ROOF], c[W.FILM_P], c[W.FILM_N]]
	c = _run(c, 160.0, .8, 4.0)
	if c[W.FILM_P] < .95 or c[W.RUN_P] < .6: return "streaming after three minutes, film %.2f run %.2f" % [c[W.FILM_P], c[W.RUN_P]]
	return true

func test_it_builds_over_minutes_and_with_the_rain():
	var a := _run(W.fresh(), 15.0, 1.0)[W.RUN_P]; var b := _run(W.fresh(), 60.0, 1.0)[W.RUN_P]; var c := _run(W.fresh(), 240.0, 1.0)[W.RUN_P]
	if not (a < .2 and b > a + .2 and c > b + .1): return "running water grows: %.2f %.2f %.2f" % [a, b, c]
	if _run(W.fresh(), 600.0, .25)[W.RUN_P] > .35: return "light rain never sheets"
	return true

func test_it_runs_on_and_then_dries():
	var c := _run(W.fresh(), 600.0, 1.0)
	_run(c, 120.0, 0.0)
	if c[W.RUN_P] < .12 or c[W.FILM_P] < .95: return "still running two minutes after: run %.2f film %.2f" % [c[W.RUN_P], c[W.FILM_P]]
	var standing := _run(c.duplicate(), 600.0, 0.0)
	var running := _run(c.duplicate(), 600.0, 0.0, 0.0, 28.0)
	var sunny := _run(c.duplicate(), 600.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.0)
	if not (running[W.FILM_P] < standing[W.FILM_P] and sunny[W.FILM_P] < standing[W.FILM_P]): return "air and sun dry it sooner"
	if standing[W.FILM_P] < .1: return "a standing train is still damp after twelve minutes"
	if _run(c, 7200.0, 0.0)[W.FILM_P] > 0.0: return "dry in the end"
	return true

func test_shelter_keeps_the_platform_side_dry():
	var c := _run(W.fresh(), 300.0, 1.0, 0.0, 0.0, 1.0)
	if c[W.FILM_P] > .01 or c[W.RUN_P] > .01 or c[W.FILM_N] < .9 or c[W.ROOF] < .9: return "platform side %.2f, far side %.2f" % [c[W.FILM_P], c[W.FILM_N]]
	c = _run(W.fresh(), 300.0, 1.0, 0.0, 0.0, 0.0, 1.0)
	if c[W.ROOF] > 0.0 or c[W.FILM_N] > 0.0: return "nothing falls in a tunnel"
	var under := W.shelter([[1.0, [[100.0, 112.0, 124.0]]]], 112.0, 10.0)
	if under != Vector2(1, 0): return "a car within the shed: %s" % under
	if absf(W.shelter([[-1.0, [[100.0, 112.0]]]], 94.0, 10.0).y - .5) > .01: return "half under it"
	return true

func test_braking_sends_the_cab_roofs_water_down_the_windscreen():
	var Glass := preload("res://game/glass_drops.gd")
	var still := Glass.new(); var braked := Glass.new()
	braked.roof_pour = 1.0
	for k in 60: still.step(1.0 / 30.0); braked.step(1.0 / 30.0)
	if still.n != 0: return "a dry glass stays dry"
	if braked.n < 10: return "runs from the top edge: %d" % braked.n
	return true

func test_any_step_gives_the_same_history():
	var fine := _run(W.fresh(), 600.0, .7, 2.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.0)
	var coarse := _run(W.fresh(), 600.0, .7, 2.0, 0.0, 0.0, 0.0, 0.0, 0.0, 30.0)
	for i in [W.FILM_P, W.FILM_N, W.ROOF, W.POOL, W.WASH_P]:
		if absf(fine[i] - coarse[i]) > .05: return "amount %d: %.3f by seconds, %.3f by half minutes" % [i, fine[i], coarse[i]]
	var skipped := W.fresh(); W.step(skipped, 7200.0, 1.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0)
	for i in W.SIZE:
		if not is_finite(skipped[i]) or skipped[i] < 0.0 or skipped[i] > 1.0: return "a time skip stays in range"
	return true

func test_the_roof_pours_forward_on_braking_and_back_on_starting():
	var t := W.new()
	for k in 40: t.tip(.05, -.7, 1.0)
	if t.pour_front < .3 or t.pour_rear > 0.0: return "braking pours off the front: %.2f %.2f" % [t.pour_front, t.pour_rear]
	t = W.new()
	for k in 40: t.tip(.05, .5, 1.0)
	if t.pour_rear < .15 or t.pour_front > 0.0: return "starting pours off the rear"
	var dry := W.new()
	for k in 40: dry.tip(.05, -.7, 0.0)
	if dry.pour_front > 0.0: return "a dry roof pours nothing"
	# It runs out in a long brake and swings back after the stop.
	t = W.new()
	var most := 0.0
	for k in 200: t.tip(.05, -.7, 1.0); most = maxf(most, t.pour_front)
	if t.pour_front > most * .8: return "a long brake empties it: %.2f of %.2f" % [t.pour_front, most]
	var back := 0.0
	for k in 60: t.tip(.05, 0.0, 1.0); back = maxf(back, t.tilt)
	if back <= 0.05: return "it swings back at the stop"
	return true

func test_the_body_shaders_compile():
	for path in ["door_cut_body", "fleet_surface", "train_roof_mist", "train_body_drop", "train_body_fall"]:
		var shader: Shader = load("res://game/shaders/%s.gdshader" % path)
		if shader == null or RenderingServer.get_shader_parameter_list(shader.get_rid()).is_empty() and path != "train_roof_mist": return path + " does not compile"
	return true
