extends RefCounted
## The land in the rain (docs/wet-weather.md "The land in the rain"): the terrain, lineside,
## track bed, ghat rock, paddy and plants take the ground water map place by place, behind the
## dry early-out, with the dear parts on High and up only.

const SHADERS := "res://game/shaders/"

func _text(name: String) -> String:
	return FileAccess.get_file_as_string(SHADERS + name)

func test_every_land_surface_reads_the_map_behind_the_dry_early_out():
	for name in ["geographic_ground.gdshaderinc", "track_shoulder.gdshader", "track_ballast.gdshader",
			"track_concrete.gdshader", "track_rail.gdshader", "ghat_rock.gdshader", "kerala_paddy.gdshader"]:
		var text := _text(name)
		if text.is_empty(): return name + " is missing"
		if not ("weather_ground_any()>0.0" in text or "weather_ground_any() > 0.0" in text): return name + " has no dry early-out on the map"
		if not ("weather_ground(" in text or "land_water(" in text or "ground_wetness_lit(" in text): return name + " does not read the ground water map"
		if "if(weather_wetness>0.0)" in text or "if (weather_wetness > 0.0)" in text: return name + " still gates on the camera's wetness"
	return true

func test_the_carpet_and_the_ground_flood_together():
	# A pool goes on under the plants only while both ask the same function for the low places.
	var carpet := _text("verge_carpet.gdshader")
	if not "if (land_weather_on()" in carpet: return "the carpet's water has no dry early-out"
	for name in ["verge_carpet.gdshader", "geographic_ground.gdshaderinc"]:
		if not "land_verge_gather(" in _text(name): return name + " does not take the verge's low places from land_verge_gather"
		if not "carpet_drain(" in _text(name): return name + " does not take the side drain from carpet_drain"
	return true

func test_plants_get_wet_from_the_map_without_weather_wet():
	# Plant shaders have uniforms called albedo / roughness: they include only land_plant.
	for name in ["scenery_foliage.gdshader", "scenery_scanned_leaf.gdshader", "scenery_frond.gdshader",
			"scenery_banana.gdshader", "scenery_sway.gdshader", "scenery_palette.gdshader", "scenery_impostor.gdshaderinc"]:
		var text := _text(name)
		if not "land_plant.gdshaderinc" in text: return name + " does not include land_plant.gdshaderinc"
		if "shaders/land_wet.gdshaderinc\"" in text: return name + " includes land_wet (its parameter names clash with plant uniforms)"
		if not "land_plant_wet(" in text: return name + " does not take the plant's wetness"
	var plant := _text("land_plant.gdshaderinc")
	if not "weather_ground_any()" in plant: return "land_plant_wet has no dry early-out"
	return true

func test_dear_parts_need_high_detail():
	var ground := _text("geographic_ground.gdshaderinc")
	for needle in ["face_rock>0.0 && eye_distance<face_reach && weather_detail>=1.0",
			"slope_s>.12 && face<.5 && weather_detail>=1.0", "weather_detail>=1.0 ? land_runoff("]:
		if not needle in ground: return "ground: no detail gate: " + needle
	var rock := _text("ghat_rock.gdshader")
	if not "face_near > 0.0 && weather_detail >= 1.0" in rock: return "ghat rock: face flow not gated on detail"
	return true

func test_no_water_stands_on_the_track_bed():
	# The user's rule: ballast and sleepers look wet, but no puddles, rings or splashes on them.
	for name in ["track_ballast.gdshader", "track_concrete.gdshader", "track_rail.gdshader"]:
		var text := _text(name)
		for forbidden in ["wet_puddle(", "land_puddle", "wet_ripples"]:
			if forbidden in text: return name + " draws standing water (" + forbidden + ")"
	return true

func test_the_include_keeps_its_helpers():
	var inc := _text("land_wet.gdshaderinc")
	for signature in ["float land_wetness(vec2 xz, vec4 g, float gather, float footprint)",
			"vec3 land_puddle_depth(vec2 xz, float gather, float supply)",
			"vec4 land_runoff(vec2 xz, vec2 down, float amount, float speed, float time, float footprint)",
			"vec4 land_face_flow(vec2 xz, float y, vec3 n, float amount, float time, float footprint)",
			"vec3 land_muddy_water(float froth)"]:
		if not signature in inc: return "land_wet.gdshaderinc lost " + signature
	return true

func test_ghat_drain_floors_carry_their_downhill_direction():
	var text := FileAccess.get_file_as_string("res://game/ghat_earthworks.gd")
	if not "var code:=2.0+PI+atan2(run.z,run.x)" in text: return "drain floor direction not written"
	if not "drain_dir - 2.0 - PI" in _text("ghat_rock.gdshader"): return "ghat_rock does not decode the drain direction"
	return true
