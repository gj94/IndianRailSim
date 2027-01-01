extends RefCounted
## The earth and the walls where one line passes over another (Podanur's flyover; docs/flyover-works.md).
## The ground beside a track was the nearest track's own formation: where a line 8 m up runs beside one below, the
## land stepped from one to the other in a raw upright face. Here the upper line stands on a bank of its own, 1 in 2,
## as wide as one track needs; where the lower tracks or a road leave no room for the slope a wall holds it, and
## walls stand across the bank at the bridge's ends. The rows are worked out by tools/build_flyover_works.gd.
const FILE := "res://assets/open_trackside/works/flyover_works.json"
const Earthworks := preload("res://game/geographic_earthworks.gd")
const Mass := preload("res://game/rail_bridge_mass.gd")
const HALF := 4.6           # m of level top each side of the upper track
const SIDE := 2.0           # the bank's slope: metres out for one down
const TRACK_ROOM := 4.8     # m from the middle of a lower track to a wall
const ROAD_ROOM := 1.2      # m from a carriageway's edge to a wall
const BEHIND := 3.0         # m behind a wall's face where the ground may first rise: its 2 m grid must not show in front
const REACH := 50.0         # m from the upper track that this ground reaches
const TAPER := 40.0         # m at each end over which it goes over into the ordinary formation
const BED := .15            # the formation under a track's own height
const CELL := 32.0
const THICK := .8           # a wall's thickness at the top

static var _works: Array = []
static var _bins := {}
static var _loaded := false
static var _lock := Mutex.new()

## [{high: [Vector3], at: [chainage], low: [{line: [Vector3], at}], roads: [{line: [Vector2], half}], from, to, open: [from, to], solid: [[from, to]], walls, covers}]
static func works() -> Array:
	if _loaded: return _works
	_lock.lock()
	if not _loaded:
		var data = JSON.parse_string(FileAccess.get_file_as_string(FILE)) if FileAccess.file_exists(FILE) else null
		_take((data.works if data is Dictionary else []) + preload("res://game/scenery_tables.gd").more(FILE).get("works", []))
		_loaded = true
	_lock.unlock()
	return _works

## These rows instead of the file's (the tool that writes it, tests); null: the file's again.
static func use(rows) -> void:
	_lock.lock()
	_take(rows if rows != null else [])
	_loaded = rows != null
	_lock.unlock()

static func _take(rows: Array) -> void:
	var made := []; var bins := {}
	for row: Dictionary in rows:
		var w := {from = float(row.from), to = float(row.to), open = row.open, solid = row.solid, walls = row.get("walls", []), covers = row.get("covers", []), blocks = []}
		var high := _line(row.high)
		w.high = high[0]; w.at = high[1]; w.low = []
		for low: Array in row.low:
			var line := _line(low)
			w.low.append({line = line[0], at = line[1]})
			for i in range(1, line[0].size()): w.blocks.append([Vector2(line[0][i - 1].x, line[0][i - 1].z), Vector2(line[0][i].x, line[0][i].z), TRACK_ROOM])
		for road: Array in row.roads:
			for i in range(2, road.size()): w.blocks.append([Vector2(road[i - 1][0], road[i - 1][1]), Vector2(road[i][0], road[i][1]), float(road[0]) + ROAD_ROOM])
		made.append(w)
		for p: Vector3 in w.high:
			for x in range(floori((p.x - REACH - 8.0) / CELL), floori((p.x + REACH + 8.0) / CELL) + 1):
				for z in range(floori((p.z - REACH - 8.0) / CELL), floori((p.z + REACH + 8.0) / CELL) + 1): bins[Vector2i(x, z)] = w
	_works = made; _bins = bins

static func _line(rows: Array) -> Array:
	var points := PackedVector3Array(); var at := PackedFloat64Array()
	for p: Array in rows: points.append(Vector3(p[0], p[1], p[2])); at.append(p[3])
	return [points, at]

## The nearest place of a line: {d, y, s, foot}.
static func beside(line: PackedVector3Array, at: PackedFloat64Array, p: Vector2) -> Dictionary:
	var best := INF; var index := 0; var weight := 0.0; var foot := Vector2.ZERO
	for i in range(1, line.size()):
		var a := Vector2(line[i - 1].x, line[i - 1].z); var ab := Vector2(line[i].x, line[i].z) - a
		var t := clampf((p - a).dot(ab) / maxf(.0001, ab.length_squared()), 0.0, 1.0)
		var d := p.distance_squared_to(a + ab * t)
		if d < best: best = d; index = i; weight = t; foot = a + ab * t
	return {d = sqrt(best), y = lerpf(line[index - 1].y, line[index].y, weight), s = lerpf(at[index - 1], at[index], weight), foot = foot}

## The ground at x, z in place of `height` (geographic_data.gd _made_ground).
## `natural`: the land's own height where the caller has it (a worker that may not ask `geo`; roads' cuttings are left out).
static func ground(geo, x: float, z: float, height: float, natural: float = NAN) -> float:
	works()
	var w = _bins.get(Vector2i(floori(x / CELL), floori(z / CELL)))
	if w == null: return height
	var p := Vector2(x, z)
	var h := beside(w.high, w.at, p)
	var part := share(w, h)
	if part <= 0.0: return height
	var y := base(geo, w, p, h, natural)
	return lerpf(height, maxf(y, bank(w, p, h, BEHIND)), part)

static func share(w: Dictionary, h: Dictionary) -> float:
	return smoothstep(w.from, w.from + TAPER, h.s) * (1.0 - smoothstep(w.to - TAPER, w.to, h.s)) * (1.0 - smoothstep(REACH - 10.0, REACH, h.d))

## The land without the upper line: the lower tracks' formation and the cutting of a road under the bridge.
static func base(geo, w: Dictionary, p: Vector2, h: Dictionary, natural: float = NAN) -> float:
	var low := {d = INF}
	for line: Dictionary in w.low:
		var b := beside(line.line, line.at, p)
		if b.d < low.d: low = b
	var y: float = Earthworks.grade(geo.height_at(p.x, p.y) if is_nan(natural) else natural, {distance = low.d, height = low.y, s = low.s, bridge = false}, Earthworks.half_width(geo.formation_bins, low.s), Earthworks.cut_half_width(geo.formation_bins, low.s))
	if not is_nan(natural): return y
	return Earthworks.underpass(geo, p.x, p.y, {distance = h.d, height = h.y, s = h.s, bridge = true}, y)

## The top of the upper line's bank, -INF where there is none: at the bridge, and from a wall `behind` metres in.
static func bank(w: Dictionary, p: Vector2, h: Dictionary, behind: float) -> float:
	if h.s > float(w.open[0]) - behind and h.s < float(w.open[1]) + behind: return -INF
	var out := maxf(0.0, h.d - half(w, h.s))
	if out > 24.0: return -INF
	var box := Rect2(p, Vector2.ZERO).expand(h.foot)
	for block: Array in w.blocks:
		var room: float = float(block[2]) + behind
		if not box.grow(room).intersects(Rect2(block[0], Vector2.ZERO).expand(block[1]), true): continue
		var pair := Geometry2D.get_closest_points_between_segments(p, h.foot, block[0], block[1])
		if pair[0].distance_squared_to(pair[1]) < room * room: return -INF
	return float(h.y) - BED - out / SIDE

## Wider at the ends, where the ordinary formation takes over.
static func half(w: Dictionary, s: float) -> float:
	return lerpf(Earthworks.RUNNING_HALF_WIDTH, HALF, smoothstep(w.from, w.from + TAPER, s) * (1.0 - smoothstep(w.to - TAPER, w.to, s)))

## The 8 m cells of the terrain that need its 2 m grid (geographic_formation_support.gd).
static func cells() -> Dictionary:
	var out := {}
	for w: Dictionary in works():
		for p: Vector3 in w.high:
			for x in range(floori((p.x - 32.0) / 8.0), floori((p.x + 32.0) / 8.0) + 1):
				for z in range(floori((p.z - 32.0) / 8.0), floori((p.z + 32.0) / 8.0) + 1): out[Vector2i(x, z)] = true
	return out

## The works whose own walls close this place of the upper line (chainage), or {}.
static func at(chain: float) -> Dictionary:
	for w: Dictionary in works():
		if chain > float(w.from) and chain < float(w.to): return w
	return {}

# --- drawing -------------------------------------------------------------------

## The walls and what lies on the bank behind them, of the piece from..to (chainage) of the upper line.
static func draw(batch, from: float, to: float, origin: Vector3) -> void:
	for w: Dictionary in works():
		if to < float(w.from) or from > float(w.to): continue
		for wall: Dictionary in w.walls:
			for i in range(1, wall.points.size()):
				var s: float = wall.points[i][4]
				if s >= from and s < to: _wall(batch, wall.points[i - 1], wall.points[i], float(wall.back), origin, i)
		for c: Array in w.covers:
			if c[6] < from or c[6] >= to: continue
			var step: float = c[7]
			var p := [Vector3(c[0], c[2], c[1]), Vector3(c[0] + step, c[3], c[1]), Vector3(c[0] + step, c[4], c[1] + step), Vector3(c[0], c[5], c[1] + step)]
			var n: Vector3 = (p[3] - p[0]).cross(p[1] - p[0]).normalized()
			Mass.face(batch, p.map(func(v: Vector3) -> Vector3: return v - origin), n if n.y > 0 else -n, Mass.STONE * Color(.8, .84, .74, 1.0), float(c[2]) - origin.y, Mass.NO_FOOT)
		for solid: Array in w.solid: _solid(batch, w, maxf(from, solid[0]), minf(to, solid[1]), float(solid[2]) - .8 - origin.y, origin)

## One length of wall: a and b are [x, z, top, foot, chainage]; the earth lies to the side `back` (1: right of a to b).
static func _wall(batch, a: Array, b: Array, back: float, origin: Vector3, k: int) -> void:
	var p := Vector3(a[0], 0, a[1]) - Vector3(origin.x, 0, origin.z); var q := Vector3(b[0], 0, b[1]) - Vector3(origin.x, 0, origin.z)
	var along := (q - p).normalized(); var inward := along.cross(Vector3.UP) * back
	var ta := Vector3.UP * (float(a[2]) + .25 - origin.y); var tb := Vector3.UP * (float(b[2]) + .25 - origin.y)
	var fa := Vector3.UP * (float(a[3]) - .8 - origin.y); var fb := Vector3.UP * (float(b[3]) - .8 - origin.y)
	var ground := minf(float(a[3]), float(b[3])) - origin.y
	# (upright: a wall beside a track below has no room to lean)
	Mass.wall(batch, p + ta, q + tb, fa.y, fb.y, -inward, THICK, Mass.CONCRETE, ground, false, true, true, true, false)
	# Weep holes in rows (the streaks are the material's).
	var basis := Basis(along, Vector3.UP, along.cross(Vector3.UP).normalized())
	var middle := (p + q) * .5 - inward * .015
	var foot := (float(a[3]) + float(b[3])) * .5 - origin.y; var top := (float(a[2]) + float(b[2])) * .5 - origin.y
	var y := foot + 1.0 + .5 * (k % 2)
	while y < top - .7:
		Mass.block(batch, middle + Vector3.UP * y, Vector3(.09, .09, .05), basis, Mass.DARK, Mass.NO_FOOT, false, false)
		y += 2.0

## Two bridges a few metres apart: masonry from one to the other, not a sliver of earth between four walls.
static func _solid(batch, w: Dictionary, from: float, to: float, foot: float, origin: Vector3) -> void:
	if to - from < .1: return
	var parts := maxi(1, ceili((to - from) / 2.5))
	var before := []
	for k in parts + 1:
		var s := lerpf(from, to, float(k) / parts)
		var p := place(w, s) - origin; var ahead := place(w, s + .5) - origin
		var side := Vector3(ahead.x - p.x, 0, ahead.z - p.z).normalized().cross(Vector3.UP) * 4.2
		var now := [p - side - Vector3.UP * .02, p + side - Vector3.UP * .02, foot]
		if not before.is_empty():
			Mass.face(batch, [before[0], now[0], now[1], before[1]], Vector3.UP, Mass.CONCRETE, before[0].y, Mass.NO_FOOT)
			for i in 2:
				var a: Vector3 = before[i]; var b: Vector3 = now[i]
				Mass.face(batch, [a, b, Vector3(b.x, foot, b.z), Vector3(a.x, foot, a.z)], side.normalized() * (1.0 if i == 1 else -1.0), Mass.CONCRETE, a.y, foot + .8)
				var rail := side.normalized() * (.2 if i == 0 else -.2)
				for up: float in [.55, 1.1]: batch.beam("metal", a + rail + Vector3.UP * up, b + rail + Vector3.UP * up, .06)
				batch.beam("metal", a + rail, a + rail + Vector3.UP * 1.1, .065)
				Mass.bar(batch, a - Vector3.UP * .15, b - Vector3.UP * .15, .3, .3, Mass.CONCRETE)
		before = now

static func place(w: Dictionary, s: float) -> Vector3:
	var i := clampi((w.at as PackedFloat64Array).bsearch(s), 1, w.at.size() - 1)
	return (w.high[i - 1] as Vector3).lerp(w.high[i], (s - w.at[i - 1]) / maxf(.001, w.at[i] - w.at[i - 1]))
