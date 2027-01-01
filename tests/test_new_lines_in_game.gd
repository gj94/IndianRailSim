extends RefCounted
## The Madurai and Pollachi lines as the player meets them: named and drawn on every map
## screen, sensible with no trains, dressed as Tamil Nadu, and in the package
## (docs/dispatcher-map.md, docs/tamil-nadu-look.md, docs/extension-plan.md).
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const Words := preload("res://game/map_words.gd")
const PlanMap := preload("res://game/dispatch_plan_map.gd")
const Canvas := preload("res://game/dispatch_canvas.gd")
const Names := preload("res://game/station_board_names.gd")
const Board := preload("res://game/station_board.gd")
const Regions := preload("res://game/scenery_regions.gd")
const Field := preload("res://game/weather_field.gd")
static var _world: RailWorld

## The runner starts every test on the R101 map; the shipped one is put back after.
func _shipped() -> RailWorld:
	Kerala.todays_railway(false)
	if _world == null: _world = Kerala.build(true)
	return _world

func test_the_words_name_what_is_built():
	var w := _shipped()
	var text := Words.way(w)
	for place in ["Madurai", "Dindigul", "Pollachi", "Palani", "Coimbatore", "Kottayam"]:
		if not place in text: return "The railway's description leaves out " + place
	if "Madurai" not in Words.places() or "Madurai" not in Words.subtitle(): return "Home leaves Madurai out"
	for line: Dictionary in w.scenery.lines:
		if not Words.LINES.has(str(line.id).get_slice(":", 0)): return "No name for line " + str(line.id)
	# (The runner's railway is without the line into Chennai unless asked: the words follow the switch both ways.)
	var chennai := Kerala.chennai_line
	for on in [true, false]:
		Kerala.chennai_line = on
		if ("Chennai" in Words.subtitle()) != on or ("Chennai" in Words.places()) != on: Kerala.chennai_line = chennai; return "Chennai with its line %s: %s" % ["on" if on else "off", Words.subtitle()]
	Kerala.chennai_line = chennai
	if w.scenery.lines.any(func(line): return line.id == "villupuram") != ("Trichy" in text): return "Trichy in the railway's description: " + text
	var was := Kerala.dindigul_line
	Kerala.dindigul_line = false
	var off := "Madurai" in Words.subtitle() or "Madurai" in Words.places()
	Kerala.dindigul_line = was
	return "Madurai is named with its line off" if off else true

func test_every_big_station_is_named_on_the_whole_map():
	var w := _shipped()
	for s: Dictionary in w.stations:
		if s.get("major", false) and str(s.get("line", "")) in ["dindigul", "pollachi"] and s.code not in Canvas.KEY_STATIONS and s.code != "MEJ": return "%s is not named at the wide scales" % s.code
	var map = PlanMap.new()
	map.world = w
	map.size = Vector2(1600, 900)
	map._index()
	map.focus_station(-1)
	map._sync()
	var missing := ""
	for s: Dictionary in w.stations:
		var p := Vector2(s.origin.x, s.origin.z)
		if not Rect2(Vector2.ZERO, map.size).has_point(map._view * p): missing = s.code
	map.free()
	return "%s is off the whole-railway view" % missing if missing != "" else true

func test_the_border_is_the_ghats_side_of_tamil_nadu():
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PlanMap.BORDER))
	var stretches := PlanMap.border_stretches(data.rings)
	var points := 0
	for stretch: PackedVector2Array in stretches:
		for p in stretch:
			points += 1
			if p.x > 135000.0: return "The border runs to Tamil Nadu's own side at %s" % p
	return true if points > 200 else "Only %d points of border" % points

func test_a_station_with_no_trains_says_so():
	var w := _shipped()
	if not Board.rows(w, "MDU", "departures", 30000.0).is_empty(): return "Madurai has trains in a railway with none"
	var text := Board.empty_text(w, "MDU", 30000.0)
	return true if "No trains call" in text else "Madurai's board says: " + text

func test_boards_are_tamil_on_the_new_lines():
	var w := _shipped()
	for s: Dictionary in w.stations:
		if str(s.get("line", "")) not in Regions.EXTENSION or s.get("cabin", false) or not s.get("passenger_open", true): continue
		var local := Names.local(s)
		if local.is_empty(): return s.code + " has no name in the local script"
		if str(s.get("state", "")) != "TN": continue
		for c in local:
			var u := c.unicode_at(0)
			if u >= 0x0D00 and u <= 0x0D7F: return s.code + " has Malayalam on its board"
	return true

func test_the_plains_are_dry_and_the_coast_is_not():
	_shipped()
	for at: Array in [["Madurai", 199108, 3868], ["Tirunelveli", 155999, 135475], ["Dindigul", 185016, -44101]]:
		if Regions.sample(at[1], at[2]).dry < .5: return at[0] + " is not dry country"
	if Regions.sample(127176, 197195).dry > .3: return "Nagercoil turned dry"
	return true

## Six kilometres west of the line near Kayathar the free camera came to Kerala's coconut groves
## (22 December 2026): beyond the lines' own reach the plain is dry by its border and height.
func test_the_plain_is_dry_away_from_the_railway_too():
	_shipped()
	var far := Regions.sample(163500.0, 97500.0)
	if float(far.east) < .9 or float(far.coconut) > .1: return "6 km off the line near Kayathar: %s" % far
	for wet in [Vector2(20000, 20000), Vector2(118000, 185000)]:
		var s := Regions.sample(wet.x, wet.y)
		if float(s.east) > .05 or float(s.coconut) < .9: return "Kerala's side at %s turned dry: %s" % [wet, s]
	return true

func test_the_old_showers_are_the_same_with_the_line_on():
	Kerala.todays_railway(false)
	Kerala.dindigul_line = false
	var before := Field.make("scattered", 7)._generate(12)
	Kerala.dindigul_line = true
	var after := Field.make("scattered", 7)._generate(12)
	if after.slice(0, before.size()) != before: return "The showers of the old area moved"
	return true

func test_the_new_lines_files_are_in_the_package():
	var text := FileAccess.get_file_as_string("res://export_presets.cfg")
	var start := text.find("include_filter=\"") + 16
	var filters := text.substr(start, text.find("\"", start) - start).split(",")
	for path: String in ["data/routes/kerala_dindigul/index.json", "data/routes/kerala_pollachi/index.json", "data/terrain/tamil_nadu.json", "data/terrain/horizon/index.json",
			"data/routes/kerala_coast/lines/dindigul.json", "data/routes/kerala_coast/lines/podanur.json", "assets/models/scenery/road-surfaces-extension.json"]:
		if not FileAccess.file_exists("res://" + path): return "Missing " + path
		if not _packed(path, filters): return path + " is not in the package"
	for root: String in ["data/routes/kerala_dindigul", "data/routes/kerala_pollachi"]:
		for folder: String in ["tiles", "elevation"]:
			for file: String in DirAccess.get_files_at("res://%s/%s" % [root, folder]):
				if not _packed("%s/%s/%s" % [root, folder, file], filters): return "%s/%s/%s is not in the package" % [root, folder, file]
	return true

func _packed(path: String, filters: PackedStringArray) -> bool:
	for f in filters:
		if path.match(f.strip_edges()): return true
	return false

## A platform squeezed between two tracks a double line's width apart is a strip nobody could stand
## on (Minatchipuram 0.85 m until 26 December 2026): it belongs on the outer side.
func test_no_platform_is_squeezed_between_two_tracks():
	var w := _shipped()
	if not Kerala.switch_on("mapped_loops"): return true # the railway up to R130 has five
	var narrow := []
	for s: Dictionary in w.stations:
		if str(s.get("line", "")).is_empty() or s.get("cabin", false) or not s.get("passenger_open", true) or s.get("platform_tracks", []).is_empty(): continue
		for f: Dictionary in preload("res://game/station_platform_bands.gd").faces(s):
			if float(f.nominal_width) > 0.0 and float(f.platform_width) < 2.0: narrow.append("%s %.2f m" % [f.edge, f.platform_width])
	return true if narrow.is_empty() else "Too narrow to stand on: " + ", ".join(narrow)

## A halt whose loops are laid from the map is a station: its staff and sheds are a station's. Ernakulam
## Town, Edappally and Kallayi kept the mark of a halt, and nobody worked there.
func test_a_halt_with_its_loops_laid_is_no_halt() -> Variant:
	var w := _shipped()
	if not Kerala.switch_on("mapped_loops"): return true
	var wrong := []; var seen := 0
	for st: Dictionary in w.stations:
		if st.get("through_halt", true) or st.get("cabin", false): continue
		if not FileAccess.file_exists("res://data/routes/kerala_coast/station_overrides/%s.json" % st.code): continue
		seen += 1
		if st.get("halt", false): wrong.append(st.code)
	if seen < 30: return "Only %d stations laid from a file" % seen
	return true if wrong.is_empty() else "Still marked as halts: %s" % [wrong]
