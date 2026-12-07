extends RefCounted
## game/scenery_regions.gd: which region a map position is in (docs/regional-scenery.md).

const Regions := preload("res://game/scenery_regions.gd")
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

func test_walayar_is_tamil_nadu_and_kanjikode_is_not():
	Kerala.todays_railway(false)
	# Walayar station stands just west of the border on the map's alignment; its
	# east end and Ettimadai are in Tamil Nadu.
	var wra := _station("palakkad", "WRA")
	var etmd := _station("palakkad", "ETMD")
	var kjkd := _station("palakkad", "KJKD")
	var east := _main(70200, 0)
	if Regions.tamil_nadu(east.x, east.y) < .99: return "Walayar east (s 70.2 km) tamil_nadu %f" % Regions.tamil_nadu(east.x, east.y)
	if Regions.tamil_nadu(etmd.x, etmd.y) < .99: return "Ettimadai tamil_nadu %f" % Regions.tamil_nadu(etmd.x, etmd.y)
	if Regions.tamil_nadu(kjkd.x, kjkd.y) != 0.0: return "Kanjikode tamil_nadu %f" % Regions.tamil_nadu(kjkd.x, kjkd.y)
	var west := _main(68000, 0)
	if Regions.tamil_nadu(west.x, west.y) > .01: return "Walayar west (s 68 km) tamil_nadu %f" % Regions.tamil_nadu(west.x, west.y)
	var mid := Regions.tamil_nadu(wra.x, wra.y)
	var cbe := _station("palakkad", "CBE")
	if Regions.tamil_nadu(cbe.x, cbe.y) < .99: return "Coimbatore tamil_nadu %f" % Regions.tamil_nadu(cbe.x, cbe.y)
	if not Regions.on_new_lines(wra.x, wra.y) or not Regions.on_new_lines(kjkd.x, kjkd.y): return "on_new_lines false at WRA/KJKD"
	print("  WRA tamil_nadu %.2f" % mid)
	return true

func test_forest_kinds_from_ghat_json():
	Kerala.todays_railway(false)
	var p := _main(66000, 150)
	if Regions.forest_kind(p.x, p.y) != "kerala_deciduous": return "s 66 km: '%s'" % Regions.forest_kind(p.x, p.y)
	if Regions.ghat_forest(p.x, p.y) < .99: return "s 66 km ghat_forest %f" % Regions.ghat_forest(p.x, p.y)
	var q := _main(76000, -200)
	if Regions.forest_kind(q.x, q.y) != "tn_dry_scrub": return "s 76 km: '%s'" % Regions.forest_kind(q.x, q.y)
	if Regions.forest_clearance(p.x, p.y) < 10.0: return "clearance %f" % Regions.forest_clearance(p.x, p.y)
	var pgt := _station("palakkad", "PGT")
	if Regions.ghat_forest(pgt.x, pgt.y) != 0.0: return "Palakkad Jn in the ghat forest"
	if Regions.dry_plain(pgt.x, pgt.y) < .3: return "Palakkad Jn dry_plain %f" % Regions.dry_plain(pgt.x, pgt.y)
	if Regions.polygon_kind("a315622734") != "kerala_deciduous": return "polygon kind"
	return true

func test_teak_country_at_nilambur():
	Kerala.todays_railway(false)
	var nil := _station("nilambur", "NIL")
	if Regions.teak_country(nil.x, nil.y) < .99: return "Nilambur teak_country %f" % Regions.teak_country(nil.x, nil.y)
	var srr := _main(1500, 0)
	if Regions.teak_country(srr.x, srr.y) != 0.0: return "Shoranur teak_country"
	return true

func test_old_map_is_untouched():
	Kerala.todays_railway(false)
	var places := {ERS = _station("", "ERS"), QLN = _station("", "QLN"), KYJ = _station("", "KYJ"),
		KTYM = _station("kottayam", "KTYM"), CLT = _station("kozhikode", "CLT")}
	for code: String in places:
		var p: Vector2 = places[code]
		if p.x == INF: return "no station " + code
		if Regions.tamil_nadu(p.x, p.y) != 0.0 or Regions.ghat_forest(p.x, p.y) != 0.0 \
			or Regions.forest_kind(p.x, p.y) != "" or Regions.teak_country(p.x, p.y) != 0.0 \
			or Regions.dry_plain(p.x, p.y) != 0.0 or Regions.on_new_lines(p.x, p.y):
			return code + " is not plain coast"
	# With the new lines switched off nothing anywhere is a new region.
	Kerala.todays_railway(true)
	var wra := _station("palakkad", "WRA")
	if Regions.tamil_nadu(wra.x, wra.y) != 0.0 or Regions.on_new_lines(wra.x, wra.y): return "WRA with today's railway"
	return true

const Flora := preload("res://game/regional_flora.gd")

func test_flora_field_empty_on_the_coast():
	Kerala.todays_railway(false)
	for code in ["ERS", "QLN", "KYJ"]:
		var p := _station("", code)
		if not Flora.field(Vector3(floorf(p.x / 512) * 512, 0, floorf(p.y / 512) * 512)).is_empty(): return code + " has a regional field"
	var p := _station("kozhikode", "CLT")
	if not Flora.field(Vector3(floorf(p.x / 512) * 512, 0, floorf(p.y / 512) * 512)).is_empty(): return "CLT has a regional field"
	return true

func test_flora_ghat_clearance_and_dry_country():
	Kerala.todays_railway(false)
	# A tile on the forest stretch at s 66 km: nothing tall inside the clearance,
	# forest species beyond it.
	var p := _main(66000, 0)
	var origin := Vector3(floorf(p.x / 512) * 512, 0, floorf(p.y / 512) * 512)
	var f := Flora.field(origin)
	if f.is_empty(): return "no field in the ghat"
	var local := Vector3(p.x - origin.x, 0, p.y - origin.z)
	var r := RandomNumberGenerator.new(); r.seed = 7
	var forest_kinds := 0
	for i in 200:
		var near := Flora.swap(f, r, local, {kind = "coconut_palm", scale = Vector3.ONE}, "near", 8.0)
		if not near.is_empty(): return "a tree in the clearance: " + str(near)
		var far := Flora.swap(f, r, local, {kind = "coconut_palm", scale = Vector3.ONE}, "near", 40.0)
		if far.get("kind", "") in [Flora.TEAK, Flora.NEEM, Flora.BAMBOO, "rain_tree"]: forest_kinds += 1
		if far.get("kind", "") == "coconut_palm": return "a coconut in the Kerala ghat forest"
	if forest_kinds < 150: return "only %d forest trees of 200" % forest_kinds
	# Tamil Nadu: coconuts mostly gone (palmyra, neem, scrub or open ground instead).
	var q := _station("palakkad", "ETMD")
	var o2 := Vector3(floorf(q.x / 512) * 512, 0, floorf(q.y / 512) * 512)
	var g := Flora.field(o2)
	var coconuts := 0
	for i in 400:
		var pick := Flora.swap(g, r, Vector3(256, 0, 256), {kind = "coconut_palm", scale = Vector3.ONE}, "near", 60.0, 0)
		if pick.get("kind", "") == "coconut_palm": coconuts += 1
	if coconuts > 40: return "%d coconuts of 400 at Ettimadai" % coconuts
	return true
