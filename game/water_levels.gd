extends RefCounted
## One level for one lake: the map draws a lake in pieces, and each had the level of its own lowest ground
## (tools/maps/water_levels.py; docs/road-shifts.md). Read by road_shifts.gd for every tile and by geographic_data.gd for
## the bridges.
const PATH := "res://assets/open_trackside/works/water_levels.json"
static var _levels := {}
static var _read := false
static var _lock := Mutex.new()

static func levels() -> Dictionary:
	if _read: return _levels
	_lock.lock()
	if not _read:
		if FileAccess.file_exists(PATH): _levels = JSON.parse_string(FileAccess.get_file_as_string(PATH)).levels
		_read = true
	_lock.unlock()
	return _levels

static func tile(features: Array) -> void:
	for f: Dictionary in features:
		if f.kind == "water" and levels().has(f.get("id")): f.water_height = float(_levels[f.id])

static func bridges(spans: Array) -> void:
	for span: Dictionary in spans:
		if span.get("water_height") == null: continue
		for source in span.get("sources", []):
			if levels().has(str(source)): span.water_height = float(_levels[str(source)])
