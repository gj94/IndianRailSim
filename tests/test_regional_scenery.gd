extends RefCounted
## The Palakkad gap and the Tamil Nadu side (docs/palakkad-gap-scenery.md): the
## region weights by position along the line, the wind farms, the distant dry plain,
## and the coast left exactly as it was.

const Regions := preload("res://game/scenery_regions.gd")
const Flora := preload("res://game/regional_flora.gd")
const Horizon := preload("res://game/geographic_horizon.gd")
const Wind := preload("res://game/wind_turbines.gd")
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const LINES := "res://data/routes/kerala_coast/lines/"

static func _station(file: String, code: String) -> Vector2:
	var path := "res://data/routes/kerala_coast/route.json" if file == "" else LINES + file + ".json"
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	for station: Dictionary in data.stations:
		if station.code == code: return Vector2(float(station.point[0]), float(station.point[1]))
	return Vector2(INF, INF)

## A point on the Palakkad line's main axis at chainage s, `side` metres to its left.
static func _main(s: float, side: float) -> Vector2:
	var line: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(LINES + "palakkad.json"))
	var c: Array = line.chainage
	for i in range(1, c.size()):
		if float(c[i]) >= s:
			var a := Vector2(line.alignment[i - 1][0], line.alignment[i - 1][2])
			var b := Vector2(line.alignment[i][0], line.alignment[i][2])
			var p := a.lerp(b, (s - float(c[i - 1])) / maxf(.001, float(c[i]) - float(c[i - 1])))
			return p + (b - a).normalized().orthogonal() * side
	return Vector2(INF, INF)

func test_the_gap_dries_out_gradually_along_the_line():
	Kerala.todays_railway(false)
	var pgt := _station("palakkad", "PGT")
	var kjkd := _station("palakkad", "KJKD")
	var wra := _station("palakkad", "WRA")
	var etmd := _station("palakkad", "ETMD")
	if Regions.gap(pgt.x, pgt.y) > .01: return "Palakkad Jn gap %.2f" % Regions.gap(pgt.x, pgt.y)
	var at_kjkd := Regions.gap(kjkd.x, kjkd.y)
	if at_kjkd < .25 or at_kjkd > .6: return "Kanjikode gap %.2f (between Kerala and Tamil Nadu)" % at_kjkd
	if Regions.gap(wra.x, wra.y) < .8: return "Walayar gap %.2f" % Regions.gap(wra.x, wra.y)
	if Regions.gap(etmd.x, etmd.y) < .99: return "Ettimadai gap %.2f" % Regions.gap(etmd.x, etmd.y)
	# No step anywhere: every kilometre a little more, never a jump of more than 0.1.
	var last := 0.0
	for km in range(44, 80):
		var p := _main(km * 1000.0, 120.0)
		var g := Regions.gap(p.x, p.y)
		if g < last - .001: return "gap falls at %d km (%.3f after %.3f)" % [km, g, last]
		if g - last > .1: return "gap jumps at %d km (%.3f after %.3f)" % [km, g, last]
		last = g
	return true

func test_tamil_houses_arrive_before_the_border_but_signs_keep_to_the_state():
	Kerala.todays_railway(false)
	var kjkd := _station("palakkad", "KJKD")
	var before := _main(66000, 300)
	var border := _main(69300, 0)
	var etmd := _station("palakkad", "ETMD")
	if Regions.tamil_country(kjkd.x, kjkd.y) > .05: return "Kanjikode houses already Tamil: %.2f" % Regions.tamil_country(kjkd.x, kjkd.y)
	var mid := Regions.tamil_country(before.x, before.y)
	if mid < .2 or mid > .55: return "s 66 km tamil_country %.2f" % mid
	if Regions.tamil_country(border.x, border.y) < .45: return "border tamil_country %.2f" % Regions.tamil_country(border.x, border.y)
	if Regions.tamil_country(etmd.x, etmd.y) < .99: return "Ettimadai tamil_country %.2f" % Regions.tamil_country(etmd.x, etmd.y)
	# The state itself (signs, station style) is unchanged: Kerala up to the border.
	if Regions.tamil_nadu(before.x, before.y) != 0.0: return "s 66 km counted as Tamil Nadu"
	return true

func test_the_coast_is_unchanged():
	Kerala.todays_railway(false)
	var places := {ERS = _station("", "ERS"), QLN = _station("", "QLN"), TCR = _station("kozhikode", "TCR"),
		SRR = _station("kozhikode", "SRR"), KTYM = _station("kottayam", "KTYM"), CLT = _station("kozhikode", "CLT")}
	for code: String in places:
		var p: Vector2 = places[code]
		if p.x == INF: return "no station " + code
		if Regions.gap(p.x, p.y) != 0.0 or Regions.tamil_country(p.x, p.y) != 0.0: return code + " has a gap weight"
		if not Flora.field(Vector3(floorf(p.x / 512) * 512, 0, floorf(p.y / 512) * 512)).is_empty(): return code + " has a regional field"
	# The distant dry plain is tinted nowhere within the far clip of any coast,
	# Kottayam or Kozhikode line point: the coast's horizon is drawn as before.
	var coast := []
	for file: String in ["", "kottayam", "kozhikode"]:
		var path := "res://data/routes/kerala_coast/route.json" if file == "" else LINES + file + ".json"
		var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
		var points: Array = data.alignment
		for i in range(0, points.size(), 50):
			coast.append(Vector2(float(points[i][0]), float(points[i][points[i].size() - 1])))
	var nearest := INF
	for x in range(int(Horizon.DRY_WEST), 100000, 1024):
		for z in range(-136000, -60000, 1024):
			if Horizon.dry_country(x, z, 0.0) <= 0.0: continue
			for c: Vector2 in coast: nearest = minf(nearest, c.distance_to(Vector2(x, z)))
	const FAR := 45000.0 # railway_render_budget.gd HORIZON_FAR
	if nearest < FAR: return "a dry-tinted horizon point %.0f m from a coast line" % nearest
	# Horizon tiles away from the gap come out exactly as before.
	var n := 9
	var raw := PackedInt32Array(); raw.resize(n * n)
	for i in n * n: raw[i] = 500 + (i * 37) % 300
	var plain := Horizon.mesh(raw, n, 128.0, 1).surface_get_arrays(0)
	var coastal := Horizon.mesh(raw, n, 128.0, 1, Vector2(-2000, -60000)).surface_get_arrays(0)
	if plain[Mesh.ARRAY_COLOR] != coastal[Mesh.ARRAY_COLOR] or plain[Mesh.ARRAY_VERTEX] != coastal[Mesh.ARRAY_VERTEX]:
		return "a coast horizon tile changed"
	# With the new lines off (the R101 map) no turbine and no tint at all.
	Kerala.todays_railway(true)
	if Wind.wanted(): return "wind farms on today's railway"
	return true

func test_the_distant_plain_is_dry_east_of_kanjikode_and_the_ghats_stay_green():
	var cbe := _station("palakkad", "CBE")
	if Horizon.dry_country(cbe.x, cbe.y, 415.0) < .95: return "Coimbatore's plain %.2f" % Horizon.dry_country(cbe.x, cbe.y, 415.0)
	if Horizon.dry_country(55000.0, -104000.0, 900.0) != 0.0: return "the Palghat hills tinted dry"
	var pgt := _station("palakkad", "PGT")
	if Horizon.dry_country(pgt.x, pgt.y, 80.0) != 0.0: return "Palakkad tinted (the near scenery does it there)"
	var green := Horizon.colour(400.0, 1.0, false, .5)
	var dry := Horizon.dry_colour(green, 1.0, 1.0)
	if not (dry.r > green.r and dry.g < green.g * 1.1): return "dry colour not browner: %s -> %s" % [green, dry]
	return true

func test_wind_farms_stand_clear_of_the_line_and_turn_west():
	Kerala.todays_railway(false)
	if not Wind.wanted(): return "no wind farms with the Palakkad line on"
	var sites := Wind.sites()
	if sites.size() < 60 or sites.size() > 200: return "%d turbines" % sites.size()
	var farms := {}
	for site: Dictionary in sites:
		farms[site.farm] = farms.get(site.farm, 0) + 1
		var base: Vector3 = site.base
		for hit: Dictionary in Regions.locate(base.x, base.z):
			if float(hit.d) < (500.0 if site.farm == "kanjikode" else Wind.CLEAR_OF_LINE): return "%s turbine %.0f m from the line" % [site.farm, hit.d]
		var t: Transform3D = site.transform
		var facing := (t.basis * Vector3.BACK).normalized() # the rotor's local +z
		if facing.x > -.95: return "%s rotor not facing west: %s" % [site.farm, facing]
		if t.origin.y - base.y < 25.0: return "%s hub only %.0f m up" % [site.farm, t.origin.y - base.y]
	if farms.get("kanjikode", 0) != 9: return "Kanjikode has %d turbines, KSEB's farm nine" % farms.get("kanjikode", 0)
	# Sites are deterministic.
	if Wind.sites()[5].transform != sites[5].transform: return "sites differ between calls"
	return true

func test_turbine_mesh_has_rotor_tower_and_lamp_parts():
	var mesh := Wind.turbine_mesh()
	var arrays := mesh.surface_get_arrays(0)
	var parts := {}
	for uv: Vector2 in arrays[Mesh.ARRAY_TEX_UV]: parts[int(uv.x)] = parts.get(int(uv.x), 0) + 1
	for part in [0, 1, 2, 3]:
		if not parts.has(part): return "part %d missing" % part
	if arrays[Mesh.ARRAY_VERTEX].size() > 600: return "%d vertices a turbine" % arrays[Mesh.ARRAY_VERTEX].size()
	# Every triangle faces out (Godot draws clockwise-wound faces): the nacelle's.
	var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]; var nn: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	for i in range(0, v.size(), 3):
		if int(uvs[i].x) != 0: continue
		var cross := (v[i + 1] - v[i]).cross(v[i + 2] - v[i])
		if cross.dot(nn[i]) > 0.0: return "nacelle triangle %d wound the wrong way" % (i / 3)
	return true

func test_dry_country_trees_gather_in_clumps_with_open_fields_between():
	var open := 0; var clumped := 0
	for i in 400:
		var o := Flora.open_fields(Vector2(60000 + i * 97.0, -100000 + i * 53.0))
		if o > .7: open += 1
		if o < .3: clumped += 1
	if open < 60 or clumped < 60: return "open %d, clumped %d of 400: not patchy" % [open, clumped]
	return true
