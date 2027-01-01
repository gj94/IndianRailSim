extends RefCounted
## The rules that the shared tests ask of bridges, gates, banks and roads, asked again with the railway into Chennai built and
## the rows of its own files (game/scenery_tables.gd) beside the shared ones. The shared tests' own text is run: `_merged` reads a
## table with those rows, and the switch is on wherever they build the whole railway.
const HEAD := """
const _Tables := preload(\"res://game/scenery_tables.gd\")
static func _merged(path: String):
	var data = JSON.parse_string(FileAccess.get_file_as_string(path)); var more: Dictionary = _Tables.more(path)
	for row in more.get("crossings", []): # (a gate that stands in both holds as the newer file has it: scenery_tables.gd gates())
		data.crossings = data.crossings.filter(func(old): return old.id != row.id)
	for key in more:
		if more[key] is Array: data[key] = data.get(key, []) + more[key]
		elif more[key] is Dictionary: data[key] = data.get(key, {}).merged(more[key], true)
	return data
static func _profiles():
	var profiles = preload(\"res://game/geographic_road_profiles.gd\").new(); _Tables.heights(profiles); return profiles
"""
const TESTS := {
	"test_road_bridges.gd": ["no_pier_stands", "piers_stand_along", "a_deck_over", "girders_clear", "footbridges_clear", "houses_keep_off"],
	"test_rail_bridges.gd": ["every_bridge", "no_pier", "land_lies_under", "no_track_loses", "outside_a_hollow", "climb_the_abutment", "on_its_ledge", "floats_or_drowns", "never_overlap"],
	"test_bridge_end_banks.gd": ["rows_fit", "every_path", "tracks_keep", "stand_clear", "roads_that_end"],
	"test_subways.gd": ["no_level_crossing", "headroom", "stream_beside"],
	"test_level_crossings.gd": ["shipped", "wing_wall"],
	"test_road_shifts.gd": ["every_drawn_road", "corners_touch"],
	"test_crossing_dressing.gd": ["shipped", "bridge_boards", "underpass_gauges"],
}
## Where this railway needs more of a rule than the shared test says: [old text, new text].
const CHANGES := {
	"test_rail_bridges.gd": [
		# In Trichy the Karur line crosses the two carriageways of a main road so aslant that no pier finds room: one span of 55 m
		# (a standard open girder of 61 m would do it).
		["c - last > 48.0", "c - last > 56.0"],
		# Four tracks side by side on two bridges aslant: the hollow begins where the last of them is on its deck (`inner`).
		["var p := Vector3(line[i][0], line[i][1], line[i][2])\n", "var p := Vector3(line[i][0], line[i][1], line[i][2]); var far := float(i) / (line.size() - 1) * float(span.end - span.start)\n\t\t\tif far < row.bed.inner[0] + .5 or far > span.end - span.start - row.bed.inner[1] - .5: continue\n"]],
}

func _ask(file: String):
	const Kerala := preload("res://sim/layouts/kerala_coast.gd")
	Kerala.todays_railway(false); Kerala.chennai_line = true
	var text := FileAccess.get_file_as_string("res://tests/" + file).replace("\r\n", "\n")
	text = text.replace("JSON.parse_string(FileAccess.get_file_as_string(", "_merged((").replace("; Kerala.chennai_line = false", "").replace("todays_railway(false)", "todays_railway(false); preload(\"res://sim/layouts/kerala_coast.gd\").chennai_line = true")
	text = text.replace("preload(\"res://game/geographic_road_profiles.gd\").new()", "_profiles()").replace("geo.install_railway(w)", "geo.install_railway(w); _Tables.add(geo)")
	text = text.replace("extends RefCounted\n", "extends RefCounted\n" + HEAD)
	for change: Array in CHANGES.get(file, []):
		if not text.contains(change[0]): return "%s has no %s any more" % [file, change[0]]
		text = text.replace(change[0], change[1])
	var script := GDScript.new(); script.source_code = text
	if script.reload() != OK: return file + " no longer fits: " + str(TESTS[file])
	preload("res://game/rail_bridge_works.gd").use(null)   # (an earlier test may have read them with the switch off)
	var asked := 0; var faults := []
	for method: Dictionary in script.get_script_method_list():
		if not method.name.begins_with("test_") or not TESTS[file].any(func(part): return method.name.contains(part)): continue
		Kerala.todays_railway(false); Kerala.chennai_line = true
		var said = script.new().call(method.name); asked += 1
		if said is not bool or not said: faults.append("%s: %s" % [method.name, str(said).left(400)])
	Kerala.todays_railway(true); preload("res://game/rail_bridge_works.gd").use(null)
	if asked < TESTS[file].size(): faults.append("only %d of its tests found" % asked)
	return true if faults.is_empty() else "\n  ".join(faults)

func test_road_bridges(): return _ask("test_road_bridges.gd")
func test_rail_bridges(): return _ask("test_rail_bridges.gd")
func test_bridge_ends(): return _ask("test_bridge_end_banks.gd")
func test_sunk_roads(): return _ask("test_subways.gd")
func test_gates(): return _ask("test_level_crossings.gd")
func test_road_courses(): return _ask("test_road_shifts.gd")
func test_dressing(): return _ask("test_crossing_dressing.gd")
