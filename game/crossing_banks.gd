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
static var _lock := Mutex.new()

## Tile -> [{path: PackedVector3Array, half}].
static func bins() -> Dictionary:
	if _loaded: return _bins
	_lock.lock()
	if not _loaded:
		var path: String = preload("res://game/level_crossing_view.gd").sites_path()
		var data = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
		_bins = index(data.get("crossings", []) if data is Dictionary else [])
		_loaded = true
	_lock.unlock()
	return _bins

## The banks of these rows instead of the file's (the tool that writes it; tests). null: the file's again.
static func use(rows) -> void:
	_lock.lock()
	_bins = index(rows) if rows != null else {}
	_loaded = rows != null
	_lock.unlock()

static func index(rows: Array) -> Dictionary:
	var out := {}
	for row: Dictionary in rows:
		for line: Array in row.get("banks", []) + row.get("cuts", []):
			var path := PackedVector3Array()
			for p: Array in line: path.append(Vector3(p[0], p[2], p[1]))
			if path.size() < 2: continue
			var bank := {path = path, half = float(row.width) * .5 + SHOULDER, cut = row.get("cuts", []).has(line)}
			var box := Rect2(path[0].x, path[0].z, 0, 0)
			for p in path: box = box.expand(Vector2(p.x, p.z))
			box = box.grow(bank.half + 30.0)
			for x in range(floori(box.position.x / TILE), floori(box.end.x / TILE) + 1):
				for z in range(floori(box.position.y / TILE), floori(box.end.y / TILE) + 1):
					var key := Vector2i(x, z)
					if not out.has(key): out[key] = []
					out[key].append(bank)
	return out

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
			height = minf(height, road + beside * CUT_SIDE) if bank.cut else maxf(height, road - beside * SIDE)
	return height
