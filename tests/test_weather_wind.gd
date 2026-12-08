extends RefCounted
## Wind in the vegetation (docs/weather.md): the weather driver hands the wind, the gust
## and a phase to the shaders through the `weather_wind` global; the palms, bananas,
## foliage, scanned leaves and paddy read it. Presentation only.
const Driver := preload("res://game/weather_driver.gd")
const Weather := preload("res://game/weather.gd")
const WeatherState := preload("res://game/weather_state.gd")
const SHADERS := ["res://game/shaders/scenery_frond.gdshader", "res://game/shaders/scenery_banana.gdshader",
	"res://game/shaders/scenery_foliage.gdshader", "res://game/shaders/scenery_scanned_leaf.gdshader",
	"res://game/shaders/kerala_paddy.gdshader", "res://game/shaders/scenery_palette.gdshader",
	"res://game/shaders/scenery_sway.gdshader"]
const Library := preload("res://game/scenery_library.gd")

static func _function(code: String, name: String) -> String:
	code = code.replace("\r", "")
	var start := code.find("vec3 " + name + "(")
	if start < 0: return ""
	return code.substr(start, code.find("\n}\n", start) - start)

func test_moving_parts_share_one_bend():
	# Leaflets and midribs (frond / palette), and a plant's surfaces (sway / palette), must
	# move by the same function, or they come apart at the tips.
	var frond := FileAccess.get_file_as_string("res://game/shaders/scenery_frond.gdshader")
	var palette := FileAccess.get_file_as_string("res://game/shaders/scenery_palette.gdshader")
	var sway := FileAccess.get_file_as_string("res://game/shaders/scenery_sway.gdshader")
	if _function(frond, "frond_wind") == "" or _function(frond, "frond_wind") != _function(palette, "frond_wind"):
		return "frond_wind() differs between scenery_frond and scenery_palette"
	if _function(sway, "plant_sway") == "" or _function(sway, "plant_sway") != _function(palette, "plant_sway"):
		return "plant_sway() differs between scenery_sway and scenery_palette"
	return true

func test_each_palm_bends_about_its_own_crown():
	for model in Library.PALM_CROWNS:
		var mesh: Mesh = load("res://assets/models/trackside/batched/KL_LS_%s.res" % model)
		Library.tune_mesh("tf3_KL_LS_" + model, mesh)
		var fronds := 0
		var midribs := 0
		for s in mesh.get_surface_count():
			var mat := mesh.surface_get_material(s)
			if not mat is ShaderMaterial: continue
			var path: String = mat.shader.resource_path
			if path.ends_with("scenery_frond.gdshader"):
				fronds += 1
				if mat.get_shader_parameter("frond_crown") != Library.PALM_CROWNS[model]: return "%s fronds bend about %s" % [model, mat.get_shader_parameter("frond_crown")]
			elif path.ends_with("scenery_palette.gdshader"):
				midribs += 1
				if not mat.get_shader_parameter("frond_wind_on"): return "%s midribs do not move" % model
				if mat.get_shader_parameter("frond_crown") != Library.PALM_CROWNS[model]: return "%s midribs bend about %s" % [model, mat.get_shader_parameter("frond_crown")]
		if fronds == 0 or midribs == 0: return "%s: %d frond and %d midrib materials" % [model, fronds, midribs]
	return true

func test_wind_global_is_declared_as_a_vec4():
	var setting = ProjectSettings.get_setting("shader_globals/weather_wind")
	if setting == null: return "project.godot declares no weather_wind shader global"
	if str(setting.type) != "vec4": return "weather_wind is a %s, expected vec4" % setting.type
	return true

func test_every_vegetation_shader_reads_the_wind():
	var phase_rate := RegEx.create_from_string("ph\\s*\\*\\s*([0-9.]+)")
	for path: String in SHADERS:
		var code := FileAccess.get_file_as_string(path)
		if not code.contains("global uniform vec4 weather_wind"): return "%s does not declare weather_wind" % path
		if code.count("weather_wind") < 3: return "%s barely uses the wind" % path
		# The driver wraps the phase at 1000 turns: every rate must be in tenths so the
		# wrap is a whole number of turns (no jump an hour into a journey).
		for m in phase_rate.search_all(code):
			var rate := float(m.get_string(1))
			if absf(rate * 10.0 - roundf(rate * 10.0)) > 1e-4: return "%s: phase rate %s is not in tenths" % [path, m.get_string(1)]
	return true

func test_phase_runs_on_without_a_jump_when_the_wind_changes():
	var driver: Node = Driver.new()
	var saved_wind: Vector2 = WeatherState.wind
	var saved_gust: float = WeatherState.gust
	driver.look = Weather.PRESETS.clear.duplicate()
	var dt := 1.0 / 60.0
	var last := 0.0
	var failure = true
	for i in 1200:
		# Calm to a storm and back, abruptly, every two seconds.
		driver.look.wind = 10.0 if (i / 120) % 2 == 1 else 1.5
		driver.look.gusty = .85 if (i / 120) % 2 == 1 else .3
		driver._wall += dt
		driver._wind(dt)
		var phase: float = driver.get_meta(&"wind_phase", 0.0)
		var step := phase - last
		# (The phase runs with the level's own wind and its gusts, not with the lulls between
		# blows that the rain follows since 8 December 2026.)
		var expected := dt * (.82 + .12 * float(driver.look.wind) * (1.0 + 1.15 * WeatherState.gust))
		if absf(step - expected) > 1e-4:
			failure = "Phase stepped %.5f at frame %d, expected %.5f" % [step, i, expected]
			break
		last = phase
	# Calm clear weather: the phase runs at about the old TIME rate (1 rad/s).
	driver.look = Weather.PRESETS.clear.duplicate()
	driver._wind(1.0)
	var calm_rate := .82 + .12 * float(driver.look.wind) * (1.0 + 1.15 * WeatherState.gust)
	if failure is bool and (calm_rate < .95 or calm_rate > 1.1): failure = "Calm phase rate %.2f, not about 1" % calm_rate
	# The wrap at 1000 turns is a whole number of turns for any tenth rate.
	driver.set_meta(&"wind_phase", TAU * 1000.0 - .001)
	driver._wind(dt)
	var wrapped: float = driver.get_meta(&"wind_phase")
	if failure is bool and (wrapped < 0.0 or wrapped > .1): failure = "Phase did not wrap at 1000 turns: %.4f" % wrapped
	driver.free()
	WeatherState.wind = saved_wind
	WeatherState.gust = saved_gust
	return failure
