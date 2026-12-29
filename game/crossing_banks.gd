extends RefCounted
## A road's own bank up to a level crossing whose line was raised over the land beside it. The railway's bank has
## steep sides, and a road laid on them falls metres within its last car lengths. Here the ground itself rises
## evenly along the road, so the road, the side roads, the traffic and the houses all stand on it.
## Where the railway lies in a cutting the road has a cutting of its own (`cuts`): the ground beside the crossing stood
## up to 5 m over the rails and the road dropped down it within a car's length.
## The rows are in the sites file (`banks`: [[x, z, height], ...] along the road, one list for each side that
## has a bank), written by tools/maps/build_level_crossings.gd. Read once, shared by the builder threads.
const TILE := 512.0
const SHOULDER := 1.0       # m beside the road, level with it
const SIDE := 1.0 / 6.0     # the bank's sides: gentle, a side road can climb them
const CUT_SIDE := .6        # the sides of a road's cutting: red earth stands steeper

static var _bins := {}
static var _loaded := false
static var _loops := false   # the railway they were read for: without its mapped loops it has other gates
static var _lock := Mutex.new()

## Tile -> [{path: PackedVector3Array, half}].
static func bins() -> Dictionary:
	var loops: bool = preload("res://sim/layouts/kerala_coast.gd").mapped_loops
	if _loaded and (_loops == loops or _given): return _bins
	_lock.lock()
	if not _loaded or _loops != loops and not _given:
		var path: String = preload("res://game/level_crossing_view.gd").sites_path()
		var data = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
		var bins_now := index(data.get("crossings", []) if data is Dictionary else [])
		_dig(bins_now, works().get("dug", []))
		_bins = bins_now; _loops = loops; _loaded = true
	_lock.unlock()
	return _bins

## The banks of these rows instead of the file's (the tool that writes it; tests). null: the file's again.
static func use(rows) -> void:
	_lock.lock()
	_bins = index(rows) if rows != null else {}
	_loaded = rows != null; _given = _loaded
	_works = {}
	_lock.unlock()

## The gates that stood on railway bridges (tools/maps/gates_at_bridges.py): `under`, the roads that now run below;
## `dug`, how deep those roads, the streets that join them and the stream beside them lie. The railway without its
## mapped loops has the gates of its own file.
const WORKS := "res://assets/models/scenery/crossing-works.json"
static var _works := {}      # with the mapped loops or without (bool) -> the file
static var _given := false   # the banks are those of use()
static func works() -> Dictionary:
	var loops: bool = preload("res://sim/layouts/kerala_coast.gd").mapped_loops
	_lock.lock()
	if not _works.has(loops):
		var data = JSON.parse_string(FileAccess.get_file_as_string(WORKS)) if loops and FileAccess.file_exists(WORKS) else null
		_works[loops] = data if data is Dictionary else {}
	var found: Dictionary = _works[loops]
	_lock.unlock()
	return found

## Whether this way has a cutting of its own under a railway bridge near this place.
static func sunk(way: String, at: Vector2) -> bool:
	for row: Dictionary in works().get("under", []):
		if row.way == way and at.distance_to(Vector2(row.point[0], row.point[2])) < 40.0: return true
	return false

static func _dig(out: Dictionary, rows: Array) -> void:
	for row: Dictionary in rows:
		var path := PackedVector3Array()
		for p: Array in row.cut: path.append(Vector3(p[0], p[2], p[1]))
		if path.size() > 1: _put(out, {path = path, half = float(row.half), cut = true, side = float(row.side), row = row})

static func index(rows: Array) -> Dictionary:
	var out := {}
	for row: Dictionary in rows:
		for line: Array in row.get("banks", []) + row.get("cuts", []):
			var path := PackedVector3Array()
			for p: Array in line: path.append(Vector3(p[0], p[2], p[1]))
			if path.size() < 2: continue
			_put(out, {path = path, half = float(row.width) * .5 + SHOULDER, cut = row.get("cuts", []).has(line), side = CUT_SIDE})
	return out

static func _put(out: Dictionary, bank: Dictionary) -> void:
	var path: PackedVector3Array = bank.path; var box := Rect2(path[0].x, path[0].z, 0, 0)
	for p in path: box = box.expand(Vector2(p.x, p.z))
	box = box.grow(bank.half + 30.0)
	for x in range(floori(box.position.x / TILE), floori(box.end.x / TILE) + 1):
		for z in range(floori(box.position.y / TILE), floori(box.end.y / TILE) + 1):
			var key := Vector2i(x, z)
			if not out.has(key): out[key] = []
			out[key].append(bank)

## The ground at x, z with the banks of its tile on it, and dug down to its roads' cuttings.
static func raise(banks: Array, x: float, z: float, height: float) -> float:
	var p := Vector2(x, z)
	for bank: Dictionary in banks:
		var path: PackedVector3Array = bank.path
		for i in range(1, path.size()):
			var a := Vector2(path[i - 1].x, path[i - 1].z); var ab := Vector2(path[i].x, path[i].z) - a
			var t := clampf((p - a).dot(ab) / maxf(.0001, ab.length_squared()), 0.0, 1.0)
			var beside := maxf(0.0, p.distance_to(a + ab * t) - float(bank.half))
			var road := lerpf(path[i - 1].y, path[i].y, t)
			height = minf(height, road + beside * float(bank.side)) if bank.cut else maxf(height, road - beside * SIDE)
	return height
