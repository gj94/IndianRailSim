extends RefCounted
## The scenery's tables for the railway into Chennai (docs/chennai/scenery.md). Most tables of the scenery are one file
## for all lines: gates, road courses and heights, bridges, lakes. That railway's rows stand beside each of them in a file
## of their own, <name>-chennai.json, read only with the switch `chennai_line` on: with it off nothing here is opened and the
## shared files are read as ever.
## Most readers ask `more()` themselves. The road files' fingerprints (tools/verify-road-surfaces.mjs) cover the scripts
## that read roads, so those scripts stay untouched and `add()` fills their tables before the first tile is built.
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const SHIFTS := "res://assets/models/scenery/road-shifts.json"
const DECKS := "res://assets/models/scenery/road-decks.json"
const WORKS := "res://assets/models/scenery/crossing-works.json"
const SURFACES := "res://assets/models/scenery/road-surfaces.json"
static var _added := false
static var _lock := Mutex.new()

static func on() -> bool: return Kerala.branch_lines and Kerala.chennai_line

static func beside(path: String) -> String: return path.get_basename() + "-chennai." + path.get_extension()

## The rows beside this file: {} with the switch off or where there are none.
static func more(path: String) -> Dictionary:
	if not on() or not FileAccess.file_exists(beside(path)): return {}
	var data = JSON.parse_string(FileAccess.get_file_as_string(beside(path)))
	return data if data is Dictionary else {}

## The gates of all lines that are built. `path`: level_crossing_view.gd sites_path(). A gate whose track a newer line has
## laid anew stands in both files under one id: the newer line's row holds.
static func gates(path: String) -> Array:
	var data = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	var rows: Array = data.get("crossings", []) if data is Dictionary else []
	var own: Array = more(preload("res://game/level_crossing_view.gd").PATH).get("crossings", [])
	return rows if own.is_empty() else rows.filter(func(row): return not _has(own, row.id)) + own

static func _has(rows: Array, id) -> bool: return rows.any(func(row): return row.id == id)

## Called once the railway is in `geo` and before anything asks for a tile (coastal_station_sites.gd build): on the main thread.
static func add(geo) -> void:
	if not on(): return
	if geo != null and not geo.has_meta("chennai_roads"):
		geo.set_meta("chennai_roads", true)
		if geo.road_profiles == null: geo.road_profiles = preload("res://game/geographic_road_profiles.gd").new()
		heights(geo.road_profiles)
	_lock.lock()
	var first := not _added
	_added = true
	_lock.unlock()
	if not first: return
	const Shifts := preload("res://game/road_shifts.gd")
	const Banks := preload("res://game/crossing_banks.gd")
	Shifts._table(); Shifts.decks()
	# (The map's own lines, as road_shifts.gd: to compare, and for the list of the gates, which is made from them.)
	var plain := OS.get_environment("TRAIN_GAME_NO_ROAD_SHIFTS") == "1"
	var course := {} if plain else more(SHIFTS)
	Shifts._mutex.lock()
	# (A tile of that railway takes the place of the shared one with all its roads, so its row does too.)
	Shifts._tiles.merge(course.get("tiles", {}), true); Shifts._corners.merge(course.get("corners", {}), true)
	for row: Dictionary in ({} if plain else more(DECKS)).get("decks", []):
		var middle := Vector2(row.line[0][0] + row.line[-1][0], row.line[0][1] + row.line[-1][1]) * .5
		Shifts._decks.get_or_add(Vector2i(floori(middle.x / 512.0), floori(middle.y / 512.0)), []).append(row)
	Shifts._mutex.unlock()
	var bins: Dictionary = Banks.bins(); var works: Dictionary = Banks.works(); var dug := more(WORKS)
	for kind: String in ["under", "moved", "dropped", "dug"]:
		if dug.has(kind): works[kind] = works.get(kind, []) + dug[kind]
	var gates_more: Array = more(preload("res://game/level_crossing_view.gd").PATH).get("crossings", [])
	# (The bank up to a gate that these rows replace goes with it.)
	const Gates := preload("res://game/level_crossing_view.gd")
	var shared = JSON.parse_string(FileAccess.get_file_as_string(Gates.sites_path())) if FileAccess.file_exists(Gates.sites_path()) else {}
	var old: Dictionary = Banks.index(shared.get("crossings", []).filter(func(row): return _has(gates_more, row.id)))
	for key in old:
		bins[key] = bins.get(key, []).filter(func(bank): return not old[key].any(func(o): return o.path == bank.path))
	var own: Dictionary = Banks.index(gates_more); Banks._dig(own, dug.get("dug", []))
	for key in own:
		if bins.has(key): bins[key].append_array(own[key])
		else: bins[key] = own[key]

## The heights of that railway's roads, into a set of profiles as geographic_road_profiles.gd made it.
static func heights(profiles) -> void:
	var data := more(SURFACES)
	if not data.is_empty(): profiles._read(data)
