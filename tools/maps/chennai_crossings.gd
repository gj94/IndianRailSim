extends "res://tools/maps/build_level_crossings.gd"
## The gates of the railway into Chennai by build_level_crossings.gd's own rules, into files of their own beside the shared
## ones (game/scenery_tables.gd), which stay as they are:
##   <godot> --headless --path . --script res://tools/maps/chennai_crossings.gd
##       the map's crossings over those tracks -> data/terrain/level_crossings-chennai.json
##   ... -- --course=<road-course-report.json>
##       the same on the roads as they are drawn -> assets/models/scenery/level-crossings-chennai.json, which the game reads
##   ... -- --replaced
##       only the shared file's gates whose track this railway has laid anew (replaced() below), into both files
## docs/chennai/scenery.md has the order of the steps.
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const Tables := preload("res://game/scenery_tables.gd")
const TILES := "res://data/routes/kerala_chennai/index.json"
const LINE := "res://data/routes/kerala_coast/lines/%s.json"

## The slots of that railway: its lines, their companions and split legs.
static func slots() -> Dictionary:
	var out := {}; var files := ["villupuram"]
	for id in files:
		var line: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(LINE % id))
		out[int(line.slot)] = str(id)
		for split: Dictionary in line.get("splits", []): out[int(split.slot)] = str(id)
		for more in line.get("companions", []):
			if not more in files: files.append(more)
	return out

static func slot_of(s: float) -> int: return 0 if s < 380000.0 else floori((s + 20000.0) / 400000.0)

static func save(path: String, data: Dictionary) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(data)); file.close()

## The shared file's gates whose own track this railway has laid anew at another height: they stand in its file too, under the
## same id and number, and are taken from there (scenery_tables.gd gates()). Without this the gate and its road's bank stay at
## the height of the track that is gone, over the new one.
func replaced(geo, shared: Array) -> Array:
	var out := []
	for row: Dictionary in shared:
		var y: float = rail_height(index, row)
		if is_nan(y) or absf(y - float(row.point[1])) <= HEIGHT_OFF: continue
		var new: Dictionary = row.duplicate(true)
		new.km = snappedf(float(geo.nearest_rail(float(row.point[0]), float(row.point[2])).get("s", 0.0)) * .001, .01)
		print("CHENNAI_CROSSINGS %s: its track lies %+.2f m off, taken over" % [row.id, y - float(row.point[1])])
		out.append(new)
	return out

func run() -> void:
	var began := Time.get_ticks_msec()
	Kerala.chennai_line = true
	var world: RailWorld = Kerala.build()
	var geo = preload("res://game/geographic_data.gd").new(world.scenery.route)
	var course := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--course="): course = arg.trim_prefix("--course=")
	geo.install_railway(world)
	var sites_at = preload("res://game/coastal_station_sites.gd").build(world, geo)
	geo.station_sites = sites_at; profiles = geo.road_profiles
	clearance = preload("res://game/scenery_clearance.gd").new(world.graph)
	index = Boards.new(world.graph)
	if "--replaced" in OS.get_cmdline_user_args():
		for path: String in [OUT, DRAWN]:
			var file: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Tables.beside(path)))
			var again: Array = _finish(world, geo, sites_at, replaced(geo, JSON.parse_string(FileAccess.get_file_as_string(path)).crossings))
			for row: Dictionary in again: row.line = _line_of(world, row)
			var taken := again.map(func(row): return row.id)
			file.crossings = file.crossings.filter(func(row): return not row.id in taken) + again
			for row: Dictionary in file.crossings:
				for key in ["tracks", "number"]:
					if row.has(key): row[key] = int(row[key])
			save(Tables.beside(path), file)
		quit(); return
	var ours := slots(); var rows := []; var data := {source = SOURCE}
	if course == "":
		var keys: Array = JSON.parse_string(FileAccess.get_file_as_string(TILES)).scenery_tiles.map(func(k): return Vector2i(int(k[0]), int(k[1])))
		rows = _scan(world, geo, sites_at, keys, true).filter(func(row): return ours.has(slot_of(float(row.km) * 1000.0)))
	else:
		var turns: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(course)).crossings
		var works: Dictionary = Tables.more(Tables.WORKS); var moved := {}; var gone := {}
		for row: Dictionary in works.get("moved", []): moved[row.id] = row
		for row: Dictionary in works.get("under", []) + works.get("dropped", []): gone[row.id] = true
		rows = JSON.parse_string(FileAccess.get_file_as_string(Tables.beside(OUT))).crossings.filter(func(row): return not gone.has(row.id))
		var added := "res://tools/maps/added_gates-chennai.json"
		if FileAccess.file_exists(added): rows.append_array(JSON.parse_string(FileAccess.get_file_as_string(added)).added)
		for row: Dictionary in rows:
			if not row.has("km"): _new_row(geo, row)
			if moved.has(row.id): row.point = moved[row.id].point.duplicate(); row.track = moved[row.id].track.duplicate()
			if not turns.has(row.id): continue
			var before := absf(Vector2(row.road[0], row.road[1]).cross(Vector2(row.track[0], row.track[1])))
			row.road = turns[row.id][0]
			row.span = snappedf(float(row.span) * before / absf(Vector2(row.road[0], row.road[1]).cross(Vector2(row.track[0], row.track[1]))), .01)
	# (Where line A's own tracks are crossed, line A's gate is in the shared file.)
	var shared: Array = JSON.parse_string(FileAccess.get_file_as_string(OUT if course == "" else DRAWN)).crossings
	rows = rows.filter(func(row): return not shared.any(func(o): return Vector2(o.point[0], o.point[2]).distance_to(Vector2(row.point[0], row.point[2])) < 20.0))
	rows = _finish(world, geo, sites_at, rows + replaced(geo, shared))
	# (Numbers go on after the shared file's, so no two gates have one.)
	var first: int = JSON.parse_string(FileAccess.get_file_as_string(DRAWN)).crossings.reduce(func(most, row): return maxi(most, int(row.get("number", 0))), 0)
	for i in rows.size():
		rows[i].tracks = int(rows[i].tracks); rows[i].line = _line_of(world, rows[i])
		if not shared.any(func(row): return row.id == rows[i].id): rows[i].number = first + i + 1
	data.crossings = rows
	save(Tables.beside(OUT if course == "" else DRAWN), data)
	var on := {}
	for row: Dictionary in rows: on[row.line] = int(on.get(row.line, 0)) + 1
	print("CHENNAI_CROSSINGS %d gates %s in %.1f s" % [rows.size(), on, (Time.get_ticks_msec() - began) * .001])
	quit()
