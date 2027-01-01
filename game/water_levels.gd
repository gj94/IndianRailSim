extends RefCounted
## One level for one lake: the map draws a lake in pieces, and each had the level of its own lowest ground
## (tools/maps/water_levels.py; docs/road-shifts.md). Read by road_shifts.gd for every tile and by geographic_data.gd for
## the bridges.
const PATH := "res://assets/open_trackside/works/water_levels.json"
## The wide rivers of the line into Chennai, beside the railway: one level a tile, and no step of metres between two
## (tools/maps/river_levels.py): {way: {"<level in the map data>:<points of the outline>": level}}.
const RIVERS := "res://assets/open_trackside/works/river_levels.json"
static var _levels := {}
static var _rivers := {}
static var _read := false
static var _lock := Mutex.new()

static func levels() -> Dictionary:
	if _read: return _levels
	_lock.lock()
	if not _read:
		if FileAccess.file_exists(PATH): _levels = JSON.parse_string(FileAccess.get_file_as_string(PATH)).levels
		_levels.merge(preload("res://game/scenery_tables.gd").more(PATH).get("levels", {}), true)
		_rivers = preload("res://game/scenery_tables.gd").more(RIVERS).get("rivers", {})
		_read = true
	_lock.unlock()
	return _levels

static func tile(features: Array) -> void:
	for f: Dictionary in features:
		if f.kind != "water": continue
		if levels().has(f.get("id")): f.water_height = float(_levels[f.id])
		elif _rivers.has(f.get("id")):
			# (Never twice: the table knows a piece by the level in the map data.)
			if f.has("water_height_mapped"): continue
			var key := "%s:%d" % [_text(float(f.get("water_height", 0.0))), (f.geometry.coordinates[0] as Array).size()]
			f.water_height_mapped = float(f.get("water_height", 0.0))
			f.water_height = float(_rivers[f.id].get(key, f.water_height_mapped))

static func bridges(spans: Array) -> void:
	for span: Dictionary in spans:
		if span.get("water_height") == null: continue
		for source in span.get("sources", []):
			if levels().has(str(source)): span.water_height = float(_levels[str(source)])

## 66.9 as "66.9" and 64.0 as "64", as the table writes them.
static func _text(level: float) -> String:
	return String.num(level, 3).trim_suffix(".0")
