extends RefCounted
## Rain water on train bodies seen from outside (game/train_water_model.gd,
## game/weather_train_water.gd, the body shaders).
const Model := preload("res://game/train_water_model.gd")

func test_rivulets_slant_back_with_speed():
	if absf(Model.slant(0.0)) > .001: return "still air: water runs straight down"
	var at60 := rad_to_deg(atan(Model.slant(60.0 / 3.6)))
	var at130 := rad_to_deg(atan(Model.slant(130.0 / 3.6)))
	if at60 < 10.0 or at60 > 20.0: return "about 15 degrees at 60 km/h, got %.1f" % at60
	if at130 < 40.0 or at130 > 50.0: return "about 45 degrees at 130 km/h, got %.1f" % at130
	if Model.slant(-20.0) != -Model.slant(20.0): return "the slant follows the air's direction"
	if Model.slant(500.0) > Model.SLANT_MAX: return "the slant is capped"
	return true

func test_running_water_follows_the_rain():
	var light := Model.coverage(.25); var heavy := Model.coverage(.75); var storm := Model.coverage(1.0)
	if light > .4: return "light rain leaves scattered rivulets, got %.2f" % light
	if heavy < .8: return "a downpour covers the side, got %.2f" % heavy
	if not (light < heavy and heavy <= storm): return "more rain, more running water"
	return true

func test_beads_go_at_speed():
	if Model.beads(0.0) < .99: return "beads sit on a standing train"
	if Model.beads(90.0 / 3.6) > .01: return "no beads at 90 km/h"
	if Model.beads(60.0 / 3.6) > Model.beads(40.0 / 3.6): return "fewer beads the faster the air"
	return true

func test_corner_spouts_carry_the_roof():
	if absf(Model.mm_per_hour(.75) - 25.0) > .01: return "heavy rain is 25 mm an hour"
	var drips := Model.corner_flow(.25); var pour := Model.corner_flow(1.0)
	if drips < .008 or drips > .02: return "light rain: about 13 ml a second a corner, got %.3f l" % drips
	if pour < .25 or pour > .4: return "a cloudburst: about 0.3 l a second a corner, got %.2f l" % pour
	return true

func test_body_shaders_take_the_air():
	for path in ["res://game/shaders/train_wet.gdshaderinc", "res://game/shaders/fleet_surface.gdshader"]:
		var text := FileAccess.get_file_as_string(path)
		if not "instance uniform vec4 train_air : instance_index(14)" in text: return path + " has no train_air instance uniform"
		if not "train_streams.gdshaderinc" in text: return path + " does not draw the vehicle's own water"
	if not "36.0,1.7" in FileAccess.get_file_as_string("res://game/shaders/train_streams.gdshaderinc"): return "the running water does not hold the model's slant sum"
	return true

func test_nothing_is_written_in_dry_weather():
	var node: Node = preload("res://game/weather_train_water.gd").new()
	node.game = {train_views = {}}
	node.update(.1, 0.0)
	var written: int = node.written
	node.free()
	if written != 0: return "dry weather should write nothing"
	return true
