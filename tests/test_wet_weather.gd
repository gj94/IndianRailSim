extends RefCounted
## Wet weather (docs/wet-weather.md): the drip edges the station builders hand over, the
## drips' pool, the globals the wet surfaces read, and the train shaders' wet hook.
## Presentation only: nothing here touches the railway or the timetable.
const Edges := preload("res://game/weather_drip_edges.gd")
const Civil := preload("res://game/station_platform_civil.gd")
const Bands := preload("res://game/station_platform_bands.gd")
const MeshBuilder := preload("res://game/geographic_mesh.gd")
const Drips := preload("res://game/weather_drips.gd")
const Wet := preload("res://game/weather_wet.gd")
static var _world

func world():
	if _world == null: _world = preload("res://sim/layouts/kerala_coast.gd").build()
	return _world

func _station(code: String) -> Dictionary:
	return world().stations.filter(func(s): return s.code == code)[0]

func test_platform_sheds_hand_over_their_eaves_at_the_right_height():
	Edges.clear()
	var st := _station("SRTL")
	var origin := Vector3(floorf(st.origin.x / 256) * 256, 0, floorf(st.origin.z / 256) * 256)
	var g = world().graph
	for face in Bands.faces(st):
		Civil.shelters(MeshBuilder.new(), g, st, face, origin)
	var edges := Edges.near(st.origin, 600.0)
	if edges.is_empty(): return "Cherthala's sheds handed over no eaves"
	var eaves := 0
	for e: Array in edges:
		var a: Vector3 = e[0]; var b: Vector3 = e[1]
		var fall: float = e[3]
		# Eaves at the tie beam (6.30 m over the datum), falling 5.04 m to the floor or ~6.5 m to the track bed.
		if fall < 4.9 or fall > 6.6: return "Eave fall %.2f m" % fall
		if a.distance_to(b) > 12.5: return "Eave piece %.1f m long" % a.distance_to(b)
		if (e[2] as Vector3).y != 0.0 or absf((e[2] as Vector3).length() - 1.0) > .01: return "Outward direction not horizontal and unit"
		if absf(a.y - (g.position(st.platform_tracks[0], 1.0).y + Civil.TIE)) > 3.0: return "Eave at %.1f m, far from the tie beam" % a.y
		eaves += int(e[4] == Edges.EAVE or e[4] == Edges.EDGE or e[4] == Edges.GUTTER)
	if eaves < 8: return "Only %d eave pieces" % eaves
	# Built a second time (the station streamed out and back in): nothing doubles.
	var before := Edges.count("station:SRTL")
	for face in Bands.faces(st):
		Civil.shelters(MeshBuilder.new(), g, st, face, origin)
	if Edges.count("station:SRTL") != before: return "Rebuilding doubled the eaves: %d -> %d" % [before, Edges.count("station:SRTL")]
	return true

func test_drip_edges_are_found_only_near_the_eye():
	Edges.clear()
	Edges.add("t", Vector3(0, 6, 0), Vector3(8, 6, 0), Vector3(0, 0, 1), 5.0, Edges.EAVE)
	Edges.add("t", Vector3(500, 6, 0), Vector3(508, 6, 0), Vector3(0, 0, 1), 5.0, Edges.EAVE)
	if Edges.near(Vector3(4, 1.7, 10), 48.0).size() != 1: return "Expected the near eave only"
	if Edges.near(Vector3(4, 1.7, 10), 1000.0).size() != 2: return "Expected both eaves in 1 km"
	Edges.add("t", Vector3(0, 6, 0), Vector3(8, 6, 0), Vector3(0, 0, 1), .1, Edges.EAVE)
	if Edges.count("t") != 2: return "A fall under 0.3 m (or a repeat) must not be added"
	Edges.clear()
	return true

func test_water_off_roofs_reads_more_as_the_rain_gets_heavier():
	# Light rain: drips only; steady: a sparse curtain; a downpour: a broken sheet off an
	# unguttered eave. Gutters hold till a downpour; spouts and shoes run from a shower.
	var light := Drips.sheet_data(Edges.EAVE, .25, 0.0)
	var steady := Drips.sheet_data(Edges.EAVE, .55, 0.0)
	var heavy := Drips.sheet_data(Edges.EAVE, .75, 0.0)
	var storm := Drips.sheet_data(Edges.EAVE, 1.0, 0.0)
	if light.r > 0.0: return "A curtain in light rain (%.2f)" % light.r
	if not (steady.r > .05 and steady.r < heavy.r and heavy.r < storm.r and storm.r > .95): return "Curtain amounts %.2f %.2f %.2f" % [steady.r, heavy.r, storm.r]
	if Drips.sheet_data(Edges.GUTTER, .25, 0.0).r > 0.0: return "A gutter brimming over in light rain"
	if Drips.sheet_data(Edges.GUTTER, .55, 0.0).r <= .1: return "A gutter's lip should bead in steady rain"
	if Drips.sheet_data(Edges.GUTTER, 1.0, 0.0).r < .5: return "A gutter should brim over in a downpour"
	if Drips.sheet_data(Edges.SHOE, .3, 0.0).r < .3 or Drips.sheet_data(Edges.SHOE, .3, 0.0).a != 2.0: return "A downpipe's shoe should pour a rope in a shower"
	# A deeper roof brings the curtain on sooner.
	if Drips.sheet_data(Edges.EAVE, .6, 4.0).r <= Drips.sheet_data(Edges.EAVE, .6, 1.5).r: return "Catchment ignored"
	var mesh := Drips.mesh_of_sheet()
	var verts: int = (mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	if verts != (Drips.SHEET_COLUMNS + 1) * (Drips.SHEET_ROWS + 1 + 4): return "Sheet mesh vertices %d" % verts
	return true

func test_major_sheds_have_downpipes_and_floors_know_their_eaves():
	Edges.clear()
	var st := _station("KTYM")
	var origin := Vector3(floorf(st.origin.x / 256) * 256, 0, floorf(st.origin.z / 256) * 256)
	for face in Bands.faces(st):
		Civil.shelters(MeshBuilder.new(), world().graph, st, face, origin)
	var shoes := 0
	for e: Array in Edges.near(st.origin, 800.0):
		if e[4] == Edges.SHOE:
			shoes += 1
			if absf(float(e[3]) - .34) > .01 or float(e[5]) <= 0.0: return "A shoe's fall or catchment"
	Edges.clear()
	if shoes < 10: return "Only %d downpipe shoes at Kottayam" % shoes
	for face in Bands.faces(st):
		var code := Civil.eaves_code(st, face)
		if code <= .5 or code >= 1.0: return "A major station's face: guttered eaves (%.2f)" % code
		if face.island != (code - .5 >= .25): return "Island flag in the eaves code (%.2f)" % code
		if absf(fposmod(code, .25) * 64.0 - float(face.platform_width)) > .3: return "Width in the eaves code (%.2f)" % code
	return true

func test_people_in_the_open_put_umbrellas_up_and_fold_them_under_cover():
	var U := preload("res://game/weather_umbrellas.gd")
	var st := _station("ERS")
	var g = world().graph
	var road: String = st.platform_tracks[0]
	var mid: float = g.edges[road].length * .5
	var face: Dictionary = Bands.face(st, road)
	if face.is_empty(): return "No face at Ernakulam's first road"
	var centre: float = 2.02 + float(face.platform_width) * (1.0 if face.island else .5)
	if not U.covered(g, st, road, mid, centre): return "The middle of the shed should be covered"
	if U.covered(g, st, road, mid + 300.0, centre): return "300 m past the middle is the open platform"
	var u = U.new()
	u._ready()
	var counts := Vector2i.ZERO
	# In the first second nobody has an umbrella up yet; they open one after another.
	counts = Vector2i.ZERO
	for id in range(1, 41): counts = u._hold(id * 7919, Vector3(id, 0, 0), 0.0, .6, false, .1, false, counts.x, counts.y, id % 9, id)
	if counts.x > 0: return "Umbrellas up at once as the rain came (%d)" % counts.x
	for id in range(1, 41): u._since[id * 7919] = -100.0
	for i in 120:
		counts = Vector2i.ZERO
		for id in range(1, 41): counts = u._hold(id * 7919, Vector3(id, 0, 0), 0.0, .6, false, .1, false, counts.x, counts.y, id % 9, id)
	var open_rain := counts
	for i in 120:
		counts = Vector2i.ZERO
		for id in range(1, 41): counts = u._hold(id * 7919, Vector3(id, 0, 0), 0.0, .6, true, .1, false, counts.x, counts.y, id % 9, id)
	var covered := counts
	u.free()
	if open_rain.x < 20: return "Only %d of 40 people in the open put an umbrella up" % open_rain.x
	if covered.x + covered.y > 0: return "Umbrellas still up under the roof after 12 s"
	return true

func test_drip_mesh_has_every_lane_and_drop():
	var mesh := Drips.mesh_of_lanes()
	var arrays := mesh.surface_get_arrays(0)
	var quads := Drips.LANES * (Drips.DROPS + 1)
	if (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() != quads * 4: return "Vertex count"
	if (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size() != quads * 6: return "Index count"
	# The shader's DROPS constant must match the script's.
	var code: String = (load("res://game/shaders/weather_drip.gdshader") as Shader).code
	if not ("const float DROPS = %d.0;" % Drips.DROPS) in code: return "weather_drip.gdshader DROPS differs from weather_drips.gd"
	return true

func test_drips_draw_nothing_when_dry_and_cap_the_pool():
	var d = Drips.new()
	d._ready()
	d.update(.016, 0.0, 0.0, Vector2.ZERO)
	var dry: bool = d.static_count == 0 and d.coach_count == 0
	# A 200 m eave in a storm: 25 segments of 8 m, each with every lane pouring.
	var n: int = d._segments(d.static_mm, 0, Drips.MAX_STATIC, Vector3.ZERO, Vector3(200, 0, 0), Vector3(0, 0, 1), 5.0, Edges.EAVE, 1.0, 1.0)
	var capped: int = d._segments(d.static_mm, 0, 10, Vector3.ZERO, Vector3(200, 0, 0), Vector3(0, 0, 1), 5.0, Edges.EAVE, 1.0, 1.0)
	d.free()
	if not dry: return "Drips drawn in dry weather"
	if n != 25: return "A 200 m eave should be 25 segments of 8 m, got %d" % n
	if capped != 10: return "The pool limit was not kept (%d)" % capped
	var storm := Drips.lane_data(8.0, Edges.EAVE, 1.0, 1.0)
	if storm.a < 40.0 or storm.a > Drips.LANES: return "Lanes on an 8 m storm eave: %.0f" % storm.a
	if storm.g < .9: return "A storm should pour in streams off a sheet eave (flow %.2f)" % storm.g
	var light := Drips.lane_data(8.0, Edges.EAVE, .25, 1.0)
	if light.g > 0.0 or light.a > 30.0 or light.r >= storm.r: return "Light rain should drip, sparsely and slowly (flow %.2f, lanes %.0f)" % [light.g, light.a]
	var moving := Drips.lane_data(8.0, Edges.CANTRAIL, 1.0, 0.0)
	if moving.a > 0.0: return "A coach running fast should not drip from its gutters"
	return true

func test_globals_follow_the_override_and_carry_the_origin():
	var node = Wet.new()
	node.override = Vector3(.8, .5, .75)
	node.wv = {coordinate_origin = Vector3(2048, 0, -4096)}
	var water: Vector4 = node.water_global()
	var state: Vector3 = node.state()
	node.free()
	if not water.is_equal_approx(Vector4(.5, .75, 2048, -4096)): return "weather_water %s" % water
	if not state.is_equal_approx(Vector3(.8, .5, .75)): return "Override not kept: %s" % state
	return true

func test_every_train_shader_goes_through_the_wet_hook():
	# Each generated train shader closes with the AO call the macro reroutes (train_occlusion.gdshaderinc).
	var include: String = FileAccess.get_file_as_string("res://game/shaders/train_occlusion.gdshaderinc")
	if not "#define train_ambient_visibility(v) train_wet_visibility(" in include: return "The wet hook macro is missing"
	if "float train_ambient_visibility(" in include: return "The function cannot carry the macro's name"
	var checked := 0
	for folder in DirAccess.get_directories_at("res://assets/models/ported"):
		var dir := "res://assets/models/ported/%s/shaders" % folder
		if not DirAccess.dir_exists_absolute(dir): continue
		for file in DirAccess.get_files_at(dir):
			if not file.ends_with(".gdshader"): continue
			var text := FileAccess.get_file_as_string(dir + "/" + file)
			if not "train_occlusion" in text: continue
			checked += 1
			if not "AO = train_ambient_visibility(COLOR.rg);" in text: return file + " has no AO call to wet"
			for name in ["author_position", "author_normal"]:
				if not ("varying vec3 " + name) in text: return file + " lacks " + name
	if checked < 150: return "Only %d train shaders found" % checked
	return true

func test_wet_shaders_skip_their_work_in_clear_weather():
	# Clear weather costs nothing new: every wet block sits behind weather_wetness > 0.
	for path in ["geographic_ground.gdshaderinc", "ground.gdshader", "scenery_road.gdshader", "station_surface.gdshader", "station_boundary.gdshader",
			"station_furniture.gdshader", "kerala_station_building.gdshader", "track_ballast.gdshader", "track_concrete.gdshader",
			"track_rail.gdshader", "track_shoulder.gdshader", "fleet_surface.gdshader", "road_vehicle.gdshader", "train_wet.gdshaderinc"]:
		var text := FileAccess.get_file_as_string("res://game/shaders/" + path)
		# (land_wet.gdshaderinc includes it.)
		if not "weather_wet.gdshaderinc" in text and not "land_wet.gdshaderinc" in text: return path + " does not include weather_wet.gdshaderinc"
		if not ("weather_wetness>0.0" in text or "weather_wetness > 0.0" in text or "weather_wetness<=0.0" in text or "weather_ground_any()>0.0" in text or "weather_ground_any() > 0.0" in text): return path + " has no dry early-out"
	return true

## Rain on open water: backwaters, ponds and flooded paddy ring and go matte in rain, and do
## nothing new in clear weather. The surfaces that call the include keep their entry points.
func test_open_water_takes_the_rain_only_in_the_wet():
	# (The open water's shader is an include since 9 Dec 2026, shared with its flood margins.)
	for path in ["geographic_water.gdshaderinc", "paddy_water.gdshader", "kerala_paddy.gdshader"]:
		var text := FileAccess.get_file_as_string("res://game/shaders/" + path)
		if not "weather_wet.gdshaderinc" in text: return path + " does not include weather_wet.gdshaderinc"
		if not "wet_rain_on_water(" in text: return path + " has no rain on its water"
		if not ("weather_wetness>0.0" in text or "weather_wetness > 0.0" in text or "weather_ground_any()>0.0" in text or "weather_ground_any() > 0.0" in text): return path + " has no dry early-out"
	for path in ["geographic_water.gdshader", "geographic_water_margin.gdshader"]:
		if not "geographic_water.gdshaderinc" in FileAccess.get_file_as_string("res://game/shaders/" + path): return path + " does not include geographic_water.gdshaderinc"
	var include := FileAccess.get_file_as_string("res://game/shaders/weather_wet.gdshaderinc")
	for signature in ["vec2 wet_ripples(vec2 xz, float rain, float time)", "vec2 wet_puddle(vec2 xz, float gather, vec2 stretch)",
			"float wet_darkening(float porosity)", "vec3 wet_water_normal(vec2 slope, mat4 view_matrix)", "float wet_puddle_ambient(float water)",
			"vec3 wet_light_reflections(vec3 view_pos, vec3 view_normal, mat4 view_matrix, float roughness)"]:
		if not signature in include: return "weather_wet.gdshaderinc lost " + signature
	# The fine rings (5 and 7 a metre) and the bubbles of heavy rain are in the puddles' ripples.
	if not "wet_bubbles(" in include or not "per_metre=layer==0?5.0:7.0" in include: return "No fine rings or bubbles in wet_ripples"
	return true

func test_vehicle_insides_stay_dry():
	var Finish := preload("res://game/train_material_finish.gd")
	for role in ["wap7_CABV02_ART_gauge_bp.png", "wap7_CABV02_Instrument cover glass", "icf_sl_Blue passenger upholstery", "lhb_3a_Warm_FRP_liners", "icf_sl_Speckled nonslip lino"]:
		if Finish.outside(role): return role + " would get wet inside the vehicle"
	for role in ["icf_sl_ICF blue enamel", "wap7_Livery red", "lhb_3a_Lower_body_light_grey", "icf_sl_Painted steel roof softly weathered", "vb_dtc_Body_white"]:
		if not Finish.outside(role): return role + " is outside but kept dry"
	var include: String = FileAccess.get_file_as_string("res://game/shaders/train_wet.gdshaderinc")
	if not "uniform bool train_wet_outside" in include or not "!train_wet_outside" in include: return "train_wet.gdshaderinc ignores train_wet_outside"
	return true

func test_reflections_keep_the_brightest_sources_ahead():
	var Reflections := preload("res://game/weather_reflections.gd")
	var found := []
	# 40 lamps along the view, each farther; 5 behind the eye; the 16 nearest ahead must win.
	for i in 40:
		Reflections._offer_at(found, Vector3.ZERO, Vector3(0, 0, -1), Vector3(0, 6, -10.0 - i * 5.0), Color(1, .9, .7) * 9.0, .45, 220.0, null)
	for i in 5:
		Reflections._offer_at(found, Vector3.ZERO, Vector3(0, 0, -1), Vector3(0, 6, 5.0 + i), Color(1, .9, .7) * 9.0, .45, 220.0, null)
	if found.size() != Reflections.MAX: return "Kept %d sources" % found.size()
	for entry: Dictionary in found:
		if entry.at.z > 0.0: return "A lamp behind the eye was kept"
		if entry.at.z < -10.0 - 15 * 5.0 - .1: return "A far lamp beat a nearer one: %s" % entry.at
	return true

## A standing Vande Bharat's gutters stop where its nose slopes away: at roof height over the
## nose they poured from the air in front of the windscreen (7 Dec 2026). Coaches and boxy
## locomotives keep a gutter along nearly their whole length.
func test_no_gutter_over_a_sloping_nose():
	var d = Drips.new()
	var vb: Array = d._box_of(null, {model = "vb_dtc", pitch = 24.0})
	var coach: Array = d._box_of(null, {model = "lhb_3a", pitch = 24.0})
	var wap7: Array = d._box_of(null, {model = "wap7", pitch = 20.0})
	d.free()
	if vb.size() < 7 or float(vb[6]) < 2.5: return "vb_dtc: no nose (%s)" % str(vb)
	if float(coach[6]) != 0.0 or float(wap7[6]) != 0.0: return "A nose on a coach or a WAP-7: %s %s" % [coach[6], wap7[6]]
	# The gutter begins behind the driver: the cab eye of the Vande Bharat is 9.39 m ahead of its centre.
	var start: float = -(float(vb[1]) - float(vb[6]))
	if start < -9.0: return "vb_dtc gutter starts %.1f m ahead of the centre, over the windscreen" % -start
	return true

## Roof and gutter water follows the rain now: up within seconds, gone about two minutes after a
## storm stops, however long the ground stays wet.
func test_roof_runoff_follows_the_rain_and_drains_after_it():
	var d = Drips.new()
	if absf(d.runoff(.1, .6, 1.0) - .6) > .01: d.free(); return "the first look takes the rain as it is"
	for i in 200: d.runoff(.1, 1.0, 1.0)
	var storm: float = d.runoff(.1, 1.0, 1.0)
	if storm < .95: d.free(); return "20 s into a storm the roofs pour: %.2f" % storm
	for i in 300: d.runoff(.1, .2, 1.0)
	var eased: float = d.runoff(.1, .2, 1.0)
	if eased > .5: d.free(); return "30 s after the storm eased to light rain the roofs still pour: %.2f" % eased
	for i in 1200: d.runoff(.1, .2, 1.0)
	if absf(d.runoff(.1, .2, 1.0) - .2) > .02: d.free(); return "in steady light rain the roofs run at the rain's rate"
	for i in 200: d.runoff(.1, 1.0, 1.0)
	for i in 300: d.runoff(.1, 0.0, 1.0)
	var after: float = d.runoff(.1, 0.0, 1.0)
	if after < .15 or after > .45: d.free(); return "30 s after a storm stops the roofs still drain, less: %.2f" % after
	for i in 900: d.runoff(.1, 0.0, 1.0)
	var late: float = d.runoff(.1, 0.0, 1.0)
	d.free()
	if late >= .02: return "two minutes after the rain the roofs still run on a wet ground: %.3f" % late
	return true

## The ballast's standing water exists for the user to choose by (23 Dec 2026) and ships off: his
## rule is no puddles or rings on ballast and sleepers (test_land_wet.gd holds the rule itself).
func test_the_track_beds_standing_water_ships_off():
	if not "const bool TRACK_STANDING_WATER = false;" in FileAccess.get_file_as_string("res://game/shaders/track_water.gdshaderinc"): return "switched on"
	return true if "if(TRACK_STANDING_WATER &&" in FileAccess.get_file_as_string("res://game/shaders/track_ballast.gdshader") else "the ballast's water is not behind its switch"

## Plain things made outside the shared materials (signal posts, boards, bridge paint) get wet and dry back exactly.
func test_plain_things_soak_and_dry():
	const Soak := preload("res://game/weather_soak.gd")
	var post := StandardMaterial3D.new(); post.albedo_color = Color(.6, .5, .4); post.roughness = .7
	var stone := StandardMaterial3D.new(); stone.albedo_color = Color(.6, .5, .4); stone.roughness = .9
	Soak.add(post, .1); Soak.add_all({stone = stone, lamp = StandardMaterial3D.new()}, .3, {stone = .7, lamp = null})
	Soak.update(1.0)
	if post.roughness > .2 or stone.roughness > .4: return "not glossy: %.2f, %.2f" % [post.roughness, stone.roughness]
	if stone.albedo_color.r >= post.albedo_color.r or post.albedo_color.r >= .6: return "stone should soak darker than paint"
	var late := StandardMaterial3D.new(); late.roughness = .8; Soak.add(late, .1)
	if late.roughness > .2: return "one made in the rain is dry"
	Soak.update(0.0)
	return true if post.albedo_color.is_equal_approx(Color(.6, .5, .4)) and is_equal_approx(stone.roughness, .9) and is_equal_approx(late.roughness, .8) else "not dry again"

## A dry roof takes the first rain itself: a drizzle hardly drips off it, light rain after minutes, a storm at once.
func test_a_dry_roof_takes_the_first_rain():
	var began := {}
	for rain: float in [.08, .25, .75, 1.0]:
		var d = Drips.new(); d.runoff(1.0, 0.0, 0.0)
		for second in 1200:
			if d.runoff(1.0, rain, 1.0) > rain * .5: began[rain] = second; break
		d.free()
	if began.has(.08): return "twenty minutes of drizzle run off the roof"
	if began[.25] < 180 or began[.25] > 700: return "light rain drips after %d s" % began[.25]
	if began[.75] > 60 or began[1.0] > 25: return "heavy rain runs after %d s, a storm after %d s" % [began[.75], began[1.0]]
	return true

## What long rain put into stone outlasts its shine; paint dries with the film.
func test_stone_stays_dark_after_the_film():
	const Soak := preload("res://game/weather_soak.gd")
	var stone := StandardMaterial3D.new(); stone.albedo_color = Color(.6, .6, .6); stone.roughness = .9
	var paint := StandardMaterial3D.new(); paint.albedo_color = Color(.6, .6, .6); paint.roughness = .9
	Soak.apply(stone, .65, 0.0, 1.0); Soak.apply(paint, .1, 0.0, 1.0)
	if stone.albedo_color.r > .5 or not is_equal_approx(stone.roughness, .9): return "stone %.2f, %.2f" % [stone.albedo_color.r, stone.roughness]
	return true if is_equal_approx(paint.albedo_color.r, .6) else "wet paint without a film"

## The side of a car a wet floor mirrors is the one that faces the camera.
func test_the_side_of_a_train_stands_beside_a_wet_floor():
	const Standing := preload("res://game/weather_standing.gd")
	var sides := Standing.walls(Transform3D(Basis(), Vector3(10, 2, 0)), 12.0, Vector3(16, 4, 0))
	if sides.size() != 1: return "%d sides" % sides.size()
	var ends: Color = sides[0][0]; var heights: Color = sides[0][1]
	if absf(ends.r - 11.6) > .01 or absf(ends.b - 11.6) > .01 or absf(absf(ends.g - ends.a) - 24.0) > .01: return str(ends)
	if heights.r < 2.5 or heights.g < 5.5 or heights.a != 1.0: return str(heights)
	return true if Standing.walls(Transform3D(), 12.0, Vector3(0, 2, 0)).size() == 2 else "from inside both sides stand"
