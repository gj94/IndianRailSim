extends RefCounted
## What was worked out beforehand for every bridge that carries the railway (docs/rail-bridges.md): where its piers
## stand clear of the roads below, how they are turned to the river, how deep its girders may be; and the hollow
## under it. The land below a bridge was the survey's 32 m grid, often higher than the deck: it is lowered here to
## a bed with pitched slopes up to the abutments, that goes over into the land on both sides.
## Rows: tools/build_rail_bridges.gd.
const FILE := "res://assets/open_trackside/works/rail_bridges.json"
const CELL := 32.0
const SEAT := 1.5        # m of level ground before an abutment
const SLOPE := 1.5       # its pitched slope: metres along for one down
static var _decks := {}  # 500 m of chainage -> [[start, end, row]]
static var _wet := {}    # depots' roads that cross water on a bridge -> its level
static var _rows := {}   # the bridge's first chainage, whole metres -> row
static var _bins := {}
static var _loaded := false
static var _lock := Mutex.new()

static func _load() -> void:
	if _loaded: return
	_lock.lock()
	if not _loaded:
		if OS.get_environment("TRAIN_GAME_RAIL_BRIDGES") != "0" and FileAccess.file_exists(FILE): _take(JSON.parse_string(FileAccess.get_file_as_string(FILE)).bridges + _lowered(preload("res://game/scenery_tables.gd").more(FILE).get("bridges", [])))
		_loaded = true
	_lock.unlock()

## The piers stand in the river as it is drawn: its level beside the railway was lowered here and there (water_levels.gd).
static func _lowered(rows: Array) -> Array:
	var levels: Dictionary = preload("res://game/scenery_tables.gd").more(preload("res://game/water_levels.gd").RIVERS).get("bridges", {})
	for row: Dictionary in rows:
		if row.get("water") != null: row.water = minf(float(row.water), float(levels.get(str(roundi(row.start)), row.water)))
	return rows

## These rows instead of the file's (the tool that writes it, tests); null: the file's again.
static func use(rows) -> void:
	_lock.lock(); _take(rows if rows != null else []); _loaded = rows != null; _lock.unlock()

## For a test: the hollows as they are, and back again.
static func swap(bins: Dictionary) -> Dictionary:
	_load()
	var had := _bins
	_lock.lock(); _bins = bins; _lock.unlock()
	return had

static func _take(rows: Array) -> void:
	var by := {}; var bins := {}; var decks := {}; var wet := {}
	for row: Dictionary in rows:
		by[roundi(row.start)] = row
		for id: String in row.get("over", {}): wet[id] = float(row.over[id])
		if not row.has("drop"):
			for key in range(floori(float(row.start) / 500.0), floori(float(row.end) / 500.0) + 1): decks[key] = decks.get(key, []) + [[float(row.start), float(row.end), row]]
		if not row.has("bed"): continue
		var b: Dictionary = row.bed; var line := PackedVector3Array(); var at := PackedFloat64Array(); var run := 0.0
		for p: Array in b.line:
			if not line.is_empty(): run += Vector2(line[-1].x, line[-1].z).distance_to(Vector2(p[0], p[2]))
			line.append(Vector3(p[0], p[1], p[2])); at.append(run)
		var bed := {line = line, at = at, long = run, wide = b.wide, reach = b.reach, face = float(b.face), deep = float(b.deep), inner = b.get("inner", [0.0, 0.0]), slant = tan(float(row.get("turn", 0.0))), roads = []}
		for r: Array in b.get("roads", []): bed.roads.append([Vector3(r[0], r[1], r[2]), Vector3(r[3], r[4], r[5]), float(r[6])])
		row.parsed = bed
		var far := maxf(float(b.wide[0]) + float(b.reach[0]), float(b.wide[1]) + float(b.reach[1]))
		for i in range(1, line.size()):
			var box := Rect2(line[i - 1].x, line[i - 1].z, 0, 0).expand(Vector2(line[i].x, line[i].z)).grow(far)
			for x in range(floori(box.position.x / CELL), floori(box.end.x / CELL) + 1):
				for z in range(floori(box.position.y / CELL), floori(box.end.y / CELL) + 1):
					var key := Vector2i(x, z)
					if not bins.has(key): bins[key] = []
					if not bins[key].has(bed): bins[key].append(bed)
	_rows = by; _bins = bins; _decks = decks; _wet = wet

## The row of a bridge, or {}.
static func row(span: Dictionary) -> Dictionary:
	_load()
	return _rows.get(roundi(float(span.get("start", INF))), {}) if span.has("start") else {}

## How far to the right of the bridge's line a place lies.
static func offset(row_: Dictionary, p: Vector3) -> float:
	return _place(row_.parsed, Vector2(p.x, p.z)).b if row_.has("parsed") else 0.0

## Whether this chainage lies on a bridge.
static func carried(chain: float) -> bool:
	_load()
	for d: Array in _decks.get(floori(chain / 500.0), []):
		if chain > d[0] and chain < d[1]: return true
	return false

## The row of the bridge at this chainage, or {}.
static func over(chain: float) -> Dictionary:
	_load()
	for d: Array in _decks.get(floori(chain / 500.0), []):
		if chain > d[0] and chain < d[1]: return d[2]
	return {}

## How near the next track must be to lie on the same deck as this one, on its left (0) and right (1): JOIN; where the
## two come together on this bridge, WIDE all along it, so that no bit of railing or walkway stands between them.
const JOIN := 6.6
const WIDE := 9.0
static func limit(row_: Dictionary, eid: String, side: int) -> float:
	return WIDE if row_.has("meet") and row_.meet.has(eid) and row_.meet[eid][side] else JOIN

## A depot's roads beside the line have no bridge: they lie on the ground. The one that leads there leaves the line on it.
## One that crosses the river beside the line has its bridge.
static func on_bank(eid: String) -> bool:
	if "_DEPOT_" not in eid or "_ACCESS" in eid: return false
	_load()
	return not _wet.has(eid)

## The river's level under such a road, or null: the ground there is asked for as if it lay on a bank.
static func afloat(eid: String):
	_load()
	return _wet.get(eid)

## A bridge guessed from a mapped stream that runs above the line, over a cutting's edge: there is none.
static func dropped(span: Dictionary) -> bool: return row(span).has("drop")

## The level of the water under a bridge, or null: mapped water only (a stream lies on its bed).
static func water(span: Dictionary):
	var r := row(span)
	return span.get("water_height") if r.is_empty() else r.get("water")

static func bins() -> Dictionary:
	_load()
	return _bins

## Where a place lies on a bridge's bed: {a (metres from the first abutment), b (to the right of the line), y (the rails)}.
static func _place(bed: Dictionary, p: Vector2) -> Dictionary:
	var best := INF; var out := {}; var line: PackedVector3Array = bed.line
	for i in range(1, line.size()):
		var a := Vector2(line[i - 1].x, line[i - 1].z); var ab := Vector2(line[i].x, line[i].z) - a; var long := ab.length()
		var u := ab / maxf(.001, long); var t := (p - a).dot(u)
		# (before the first and after the last stretch the line runs straight on)
		if i > 1: t = maxf(0.0, t)
		if i < line.size() - 1: t = minf(long, t)
		var d := p.distance_squared_to(a + u * t)
		if d < best: best = d; out = {a = float(bed.at[i - 1]) + t, b = (p - a - u * t).dot(Vector2(-u.y, u.x)), y = lerpf(line[i - 1].y, line[i].y, clampf(t / maxf(.001, long), 0.0, 1.0))}
	return out

## The ground at x, z in place of `height`.
static func ground(x: float, z: float, height: float) -> float:
	var beds = bins().get(Vector2i(floori(x / CELL), floori(z / CELL)))
	if beds == null: return height
	for bed: Dictionary in beds:
		var q := _place(bed, Vector2(x, z)); var k := 0 if q.b < 0.0 else 1
		var out: float = absf(q.b) - float(bed.wide[k]); var reach: float = float(bed.reach[k])
		if out >= reach: continue
		var a: float = q.a - (signf(q.b) * out * float(bed.slant) if out > 0.0 else 0.0)
		var inside: float = minf(a - float(bed.inner[0]), float(bed.long) - float(bed.inner[1]) - a)
		if inside <= 0.0: continue
		var y: float = q.y - minf(float(bed.deep), float(bed.face) + maxf(0.0, inside - SEAT) / SLOPE)
		if y >= height:
			# The land lies lower than the hollow would, by an abutment's foot: a road there may still lie lower.
			if not bed.roads.is_empty(): height = minf(height, _ledge(bed.roads, Vector2(x, z), height))
			continue
		var land := height
		height = lerpf(y, height, smoothstep(0.0, reach, out)) if out > 0.0 else y
		if not bed.roads.is_empty(): height = minf(land, _ledge(bed.roads, Vector2(x, z), height))
	return height

## A road through the hollow beside the stream lies on ground of its own, half a metre wider than it on each side:
## the bed is deeper than the road, and an abutment's slope would cover it.
static func _ledge(roads: Array, p: Vector2, height: float) -> float:
	for road: Array in roads:
		var a := Vector2(road[0].x, road[0].z); var ab := Vector2(road[1].x, road[1].z) - a
		var t := clampf((p - a).dot(ab) / maxf(.0001, ab.length_squared()), 0.0, 1.0)
		var beside: float = maxf(0.0, p.distance_to(a + ab * t) - float(road[2]) - .5) / SLOPE; var level := lerpf(road[0].y, road[1].y, t) - .07
		height = clampf(height, level - beside, level + beside)
	return height

## The most a stream's water may stand at x, z: in the hollow under a bridge 0.3 m over its bed, for the ribbon lies
## on the ground and climbed the bank beside an abutment. INF away from a bridge.
static func flood(x: float, z: float) -> float:
	var beds = bins().get(Vector2i(floori(x / CELL), floori(z / CELL))); var level := INF
	if beds == null: return level
	for bed: Dictionary in beds:
		var q := _place(bed, Vector2(x, z)); var k := 0 if q.b < 0.0 else 1
		var out: float = maxf(0.0, absf(q.b) - float(bed.wide[k])); var reach: float = float(bed.reach[k])
		if out >= reach or q.a < -8.0 or q.a > float(bed.long) + 8.0: continue
		var half: float = (float(bed.long) - float(bed.inner[0]) - float(bed.inner[1])) * .5
		var deep: float = minf(float(bed.deep), float(bed.face) + maxf(0.0, half - SEAT) / SLOPE)
		level = minf(level, q.y - deep + .3 + 12.0 * smoothstep(0.0, reach, out))
	return level

## The 8 m cells of the terrain that need its 2 m grid.
static func cells() -> Dictionary:
	var out := {}; var seen := {}
	for beds: Array in bins().values():
		for bed: Dictionary in beds:
			if seen.has(bed.line): continue
			seen[bed.line] = true
			var line: PackedVector3Array = bed.line
			for road: Array in bed.roads:
				var from := Vector2(road[0].x, road[0].z); var to := Vector2(road[1].x, road[1].z); var beside: Vector2 = (to - from).normalized().orthogonal() * (float(road[2]) + 1.5)
				for m in ceili(from.distance_to(to) / 4.0) + 1:
					for q: Vector2 in [from.move_toward(to, m * 4.0) - beside, from.move_toward(to, m * 4.0), from.move_toward(to, m * 4.0) + beside]: out[Vector2i(floori(q.x / 8), floori(q.y / 8))] = true
			for i in range(1, line.size()):
				var a := Vector2(line[i - 1].x, line[i - 1].z); var b := Vector2(line[i].x, line[i].z); var r := (b - a).normalized().orthogonal() * -1.0
				for m in ceili(a.distance_to(b) / 4.0) + 1:
					var along := (float(bed.at[i - 1]) + m * 4.0)
					# (a long bridge's middle has no slopes)
					if minf(along, float(bed.long) - along) > float(bed.deep) * SLOPE + 8.0: continue
					var p := a.move_toward(b, m * 4.0)
					var n := -float(bed.wide[0]) - minf(6.0, bed.reach[0])
					while n <= float(bed.wide[1]) + minf(6.0, bed.reach[1]):
						var q := p + r * n; out[Vector2i(floori(q.x / 8), floori(q.y / 8))] = true; n += 4.0
	return out
