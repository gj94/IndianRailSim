extends RefCounted
## The walls of the roads sunk under a railway bridge (docs/road-shifts.md, "Gates at railway bridges"): concrete
## retaining walls along both sides of the ramps, as beside the limited-height subways of Indian Railways, and a low
## parapet where the road lies beside the stream it shares the opening with. The rows are in crossing-works.json
## (game/crossing_banks.gd works()). Drawn into each tile's own batch, on the worker that builds it. The earth behind them: backfill.gd. Render only.
const Banks := preload("res://game/crossing_banks.gd")
const Mass := preload("res://game/rail_bridge_mass.gd")
const Bridges := preload("res://game/rail_bridge_works.gd")
const TILE := 512.0
const IN := 2.0           # m from the edge of the level floor in to the wall's face
const LEAST := .4          # the land stands this far over the road before it needs a wall
const OVER := .2           # a wall's top over the land behind it
const PARAPET := .7
const STREAM_NEAR := 13.0
const BEHIND := 4.2        # m behind the face where the land has its own height again
static var _tiles := {}
static var _of = null      # the works they are made from
static var _lock := Mutex.new()

## Tile -> its sunk roads' rows.
static func tiles() -> Dictionary:
	var works := Banks.works()
	_lock.lock()
	if _of == null or not is_same(_of, works):
		_of = works; _tiles = {}
		for row: Dictionary in works.get("dug", []):
			if row.kind != "road": continue
			for p: Array in row.cut:
				var key := Vector2i(floori(p[0] / TILE), floori(p[1] / TILE))
				if not _tiles.has(key): _tiles[key] = []
				if not _tiles[key].has(row): _tiles[key].append(row)
	_lock.unlock()
	return _tiles

## The walls of one sunk road: [{a, b (their tops), foot (two), out (to the road), back (two heights of the land), low}].
## `ground`: the height of the land at x, z.
static func walls(row: Dictionary, works: Dictionary, ground: Callable) -> Array:
	var out := []; var path: Array = row.cut; var bed := _bed(row, works)
	var others: Array = works.dug.filter(func(r: Dictionary) -> bool: return _same(r, row) and r != row and r.kind == "road")
	var streams: Array = works.dug.filter(func(r: Dictionary) -> bool: return _same(r, row) and r.kind == "stream")
	for side: float in [-1.0, 1.0]:
		var last := {}
		for i in path.size():
			var here := Vector2(path[i][0], path[i][1]); var before := Vector2(path[maxi(0, i - 1)][0], path[maxi(0, i - 1)][1]); var after := Vector2(path[mini(path.size() - 1, i + 1)][0], path[mini(path.size() - 1, i + 1)][1])
			var r := (after - before).normalized(); r = Vector2(-r.y, r.x) * side
			var at := here + r * (float(row.half) - IN); var far := here + r * (float(row.half) - IN + BEHIND)
			var road: float = path[i][2]; var land: float = ground.call(far.x, far.y); var now := {}
			var under := _under(bed, at)
			var water := streams.any(func(s: Dictionary) -> bool: return _near(s.cut, at) < STREAM_NEAR and _near(s.cut, at) < _near(s.cut, here))
			if others.all(func(o: Dictionary) -> bool: return _near(o.cut, at) > float(o.half) - IN - .3):
				if not under and land - road > LEAST: now = {top = maxf(land + OVER, road + (PARAPET if water else 0.0)), low = false, land = land}
				elif water: now = {top = road + PARAPET, low = true, land = minf(land, road)}
			if not now.is_empty():
				now.merge({at = at, road = road, r = r})
				if not last.is_empty() and (last.at as Vector2).distance_to(at) < 8.0:
					out.append({a = Vector3(last.at.x, last.top, last.at.y), b = Vector3(at.x, now.top, at.y), foot = [last.road - .8, road - .8], out = -(last.r + r).normalized(), sides = [last.r, r], back = [last.land, land if not now.low else now.land], low = now.low and last.low})
			last = now
	return out

## Of the same opening ("gate" and "gate/another road").
static func _same(a: Dictionary, b: Dictionary) -> bool: return str(a.id).get_slice("/", 0) == str(b.id).get_slice("/", 0)

static func _bed(row: Dictionary, works: Dictionary) -> Dictionary:
	for u: Dictionary in works.under:
		if u.id == row.id: return Bridges.row({start = float(u.start)}).get("parsed", {})
	return {}

static func _under(bed: Dictionary, p: Vector2) -> bool:
	if bed.is_empty(): return false
	var q := Bridges._place(bed, p)
	return q.a > -.5 and q.a < float(bed.long) + .5 and q.b > -float(bed.wide[0]) + 1.5 and q.b < float(bed.wide[1]) - 1.5

static func _near(cut: Array, p: Vector2) -> float:
	var best := INF
	for i in range(1, cut.size()):
		best = minf(best, p.distance_squared_to(Geometry2D.get_closest_point_to_segment(p, Vector2(cut[i - 1][0], cut[i - 1][1]), Vector2(cut[i][0], cut[i][1]))))
	return sqrt(best)

## This tile's walls, once.
static func draw(c) -> void:
	if c.has_meta("subway_walls"): return
	c.set_meta("subway_walls", true)
	var key := Vector2i(roundi(c.origin.x / TILE), roundi(c.origin.z / TILE)); var rows: Array = tiles().get(key, [])
	for row: Dictionary in rows:
		for w: Dictionary in walls(row, Banks.works(), c.geo.ground_at):
			var middle: Vector3 = (w.a + w.b) * .5
			if Vector2i(floori(middle.x / TILE), floori(middle.z / TILE)) != key: continue
			var a: Vector3 = w.a - c.origin; var b: Vector3 = w.b - c.origin; var out := Vector3(w.out.x, 0, w.out.y)
			Mass.wall(c.batch, a, b, w.foot[0] - c.origin.y, w.foot[1] - c.origin.y, out, .3 if w.low else .45, Mass.CONCRETE, minf(w.foot[0], w.foot[1]) + .8 - c.origin.y, false, true, true, true, false)

## The 8 m cells of the terrain that need its 2 m grid: along the sunk roads and the streams beside them.
static func cells() -> Dictionary:
	var out := {}
	for row: Dictionary in Banks.works().get("dug", []):
		for i in range(1, row.cut.size()):
			var a := Vector2(row.cut[i - 1][0], row.cut[i - 1][1]); var b := Vector2(row.cut[i][0], row.cut[i][1]); var r := (b - a).normalized().orthogonal()
			var n := -8.0
			while n <= 8.0:
				var q := (a + b) * .5 + r * n; out[Vector2i(floori(q.x / 8), floori(q.y / 8))] = true; n += 4.0
	return out
