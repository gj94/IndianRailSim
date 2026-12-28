extends SceneTree
## Works out the banks and walls where a line passes over another (game/flyover_works.gd) from the railway as it is
## built, and writes assets/open_trackside/works/flyover_works.json. Again after any change to those tracks:
##   <godot> --headless --path . --script res://tools/build_flyover_works.gd
const Over := preload("res://game/rail_over_rail.gd")
const Works := preload("res://game/flyover_works.gd")
const Earthworks := preload("res://game/geographic_earthworks.gd")
const MERGE := 25.0     # m between two bridges below which masonry fills the gap
const APART := 62.0     # m between the two lines' middles from which their ordinary formations no longer meet
const LEAST := .4       # m: a lower step needs no wall
var geo
var w: Dictionary

func _initialize() -> void: call_deferred("run")

func run() -> void:
	OS.set_environment("TRAIN_GAME_SIGNAL_SIDES", "1")
	var world = preload("res://sim/layouts/kerala_coast.gd").build(true)
	Works.use([])
	geo = preload("res://game/geographic_data.gd").new(world.scenery.route)
	geo.install_railway(world)
	var by := {}
	for place: Dictionary in Over.find(world.graph):
		if not by.has(place.over): by[place.over] = []
		by[place.over].append(place)
	var rows := []
	for id: String in by: rows.append(_row(world.graph, id, by[id]))
	var file := FileAccess.open(Works.FILE, FileAccess.WRITE)
	file.store_string(JSON.stringify({generator = "tools/build_flyover_works.gd", works = rows}) + "\n")
	file.close()
	for row: Dictionary in rows:
		print("WORKS %s: %.0f m, %d walls, %d covers" % [row.over, row.to - row.from, row.walls.size(), row.covers.size()])
		for wall: Dictionary in row.walls:
			var most := 0.0
			for p: Array in wall.points: most = maxf(most, p[2] - p[3])
			print("   wall of %d pieces beside %s, %.1f m at most, from %.0f,%.0f" % [wall.points.size() - 1, wall.beside, most, wall.points[0][0], wall.points[0][1]])
	quit()

func _path(graph, id: String, from: float, to: float) -> Array:
	var e: Dictionary = graph.edges[id]; var out := []
	var n := maxi(1, ceili((to - from) / 5.0))
	for k in n + 1:
		var s := clampf(lerpf(from, to, float(k) / n), 0.0, e.length)
		var p: Vector3 = graph.position(id, s)
		out.append([snappedf(p.x, .001), snappedf(p.y, .001), snappedf(p.z, .001), snappedf(lerpf(e.chainage_start, e.chainage_end, s / e.length), .001)])
	return out

func _row(graph, id: String, places: Array) -> Dictionary:
	var e: Dictionary = graph.edges[id]
	var row := {over = id, under = places.map(func(p: Dictionary) -> String: return p.under), low = [], roads = [], walls = [], covers = []}
	var middle: float = places[0].s; var scale: float = (e.chainage_end - e.chainage_start) / e.length
	for p: Dictionary in places: row.low.append(_path(graph, p.under, maxf(0, p.t - 260.0), minf(graph.edges[p.under].length, p.t + 260.0)))
	# As far each way as the two lines are too near for both slopes, and the taper.
	var ends := [middle, middle]
	for way: int in [0, 1]:
		var step := 5.0 if way == 1 else -5.0
		while ends[way] > 5.0 and ends[way] < e.length - 5.0:
			var p: Vector3 = graph.position(id, ends[way]); var near := INF
			for low: Array in row.low:
				var line := Works._line(low); near = minf(near, Works.beside(line[0], line[1], Vector2(p.x, p.z)).d)
			if near > APART: break
			ends[way] += step
		ends[way] = clampf(ends[way] + signf(step) * Works.TAPER, 0.0, e.length)
	row.high = _path(graph, id, maxf(0, ends[0] - 20.0), minf(e.length, ends[1] + 20.0))
	row.from = e.chainage_start + ends[0] * scale; row.to = e.chainage_start + ends[1] * scale
	# The bridge over the tracks, and any other so near that no bank stands between.
	var at: float = e.chainage_start + middle * scale
	var spans: Array = geo.bridges.filter(func(s: Dictionary) -> bool: return s.end > row.from and s.start < row.to)
	spans.sort_custom(func(a, b): return a.start < b.start)
	var open := []
	for s: Dictionary in spans:
		if at >= s.start - 1.0 and at <= s.end + 1.0: open = [s.start, s.end]
	assert(not open.is_empty(), "no bridge where %s passes over" % id)
	row.solid = []
	for again in 3:
		for s: Dictionary in spans:
			if s.end < open[0] and open[0] - s.end < MERGE: row.solid.append([s.end, open[0]]); open[0] = s.start
			elif s.start > open[1] and s.start - open[1] < MERGE: row.solid.append([open[1], s.start]); open[1] = s.end
	row.open = open
	_roads(row)
	w = _take(row)
	for part: Array in row.solid:
		var foot := INF
		for k in 7:
			var p := Works.place(w, lerpf(part[0], part[1], k / 6.0)); foot = minf(foot, _base(Vector2(p.x, p.z)))
		part.append(snappedf(foot, .01))
	for k in 2: _face(row, float(open[k]), -1.0 if k == 0 else 1.0)
	for low: Array in row.low:
		var line := PackedVector2Array()
		for p: Array in low: line.append(Vector2(p[0], p[2]))
		for side in [-1.0, 1.0]: _along(row, line, Works.TRACK_ROOM, side, "track")
	for road: Array in row.roads:
		var line := PackedVector2Array()
		for i in range(1, road.size()): line.append(Vector2(road[i][0], road[i][1]))
		for side in [-1.0, 1.0]: _along(row, line, float(road[0]) + Works.ROAD_ROOM, side, "road")
	_cover(row)
	row.from = snappedf(row.from, .001); row.to = snappedf(row.to, .001)
	return row

func _take(row: Dictionary) -> Dictionary:
	Works.use([row]); var made: Dictionary = Works.works()[0]; Works.use([])
	return made

## Roads near enough to be under the bridge or at the bank's foot, on the map tiles.
func _roads(row: Dictionary) -> void:
	var high := Works._line(row.high)
	var seen := {}
	for p: Vector3 in high[0]:
		for x in range(floori((p.x - 40) / 512), floori((p.x + 40) / 512) + 1):
			for z in range(floori((p.z - 40) / 512), floori((p.z + 40) / 512) + 1): seen[Vector2i(x, z)] = true
	for key: Vector2i in seen:
		for f: Dictionary in geo.tile(key).get("features", []):
			var tags: Dictionary = f.get("tags", {}); var kind := str(tags.get("highway", ""))
			if f.kind != "road" or f.geometry.type != "LineString" or kind in Earthworks.UNDERPASS_SKIP or str(tags.get("bridge", "no")) != "no": continue
			var road := [float(Earthworks.ROAD_WIDTHS.get(kind.trim_suffix("_link"), 4.5)) * .5]
			var least := INF
			for c: Array in f.geometry.coordinates:
				road.append([snappedf(c[0] + key.x * 512, .01), snappedf(c[1] + key.y * 512, .01)])
			for i in range(2, road.size()):
				var a := Vector2(road[i - 1][0], road[i - 1][1]); var b := Vector2(road[i][0], road[i][1])
				for k in ceili(a.distance_to(b) / 4.0) + 1: least = minf(least, Works.beside(high[0], high[1], a.move_toward(b, k * 4.0)).d)
			if least < 26.0: row.roads.append(road)

func _base(p: Vector2) -> float: return Works.base(geo, w, p, Works.beside(w.high, w.at, p))

## [top, foot, chainage] of a wall at p, or [] where none is needed.
func _need(p: Vector2, at_face := NAN) -> Array:
	var h := Works.beside(w.high, w.at, p)
	if is_finite(at_face): h.s = at_face
	if Works.share(w, h) < .02: return []
	var top := Works.bank(w, p, h, -.03)
	var foot := _base(p)
	if top - foot < LEAST: return []
	return [snappedf(top, .01), snappedf(foot, .01), snappedf(h.s, .01)]

func _close(row: Dictionary, run: Array, back: float, beside: String) -> void:
	if run.size() < 3: return
	# Every fourth half metre, and both ends.
	var points := []
	for i in run.size():
		if i % 4 == 0 or i == run.size() - 1: points.append(run[i])
	row.walls.append({beside = beside, back = back, points = points})

## The wall across the bank at a bridge's end; `way`: which way along the line the earth lies.
func _face(row: Dictionary, s: float, way: float) -> void:
	var p := Works.place(w, s); var q := Works.place(w, s + .5)
	var along := Vector2(q.x - p.x, q.z - p.z).normalized(); var right := Vector2(-along.y, along.x)
	var run := []
	for sign in [-1.0, 1.0]:
		var part := []
		for k in 80:
			var at: Vector2 = Vector2(p.x, p.z) + right * sign * k * .5
			var need := _need(at, s + way * .1)
			if need.is_empty(): break
			# The foot: the lowest ground within a metre and a half in front.
			for ahead in [.7, 1.5]: need[1] = minf(need[1], _base(at - along * way * ahead))
			part.append([snappedf(at.x, .01), snappedf(at.y, .01)] + need.slice(0, 2) + [snappedf(s, .01)])
		if sign < 0: part.reverse(); part.pop_back()
		run.append_array(part)
	# (`back` is to the right of the wall's own way: Vector3 cross UP turns x, z to -z, x.)
	_close(row, run, 1.0 if way < 0 else -1.0, "bridge")

func _along(row: Dictionary, line: PackedVector2Array, room: float, side: float, beside: String) -> void:
	var run := []; var back := side
	for i in range(1, line.size()):
		var a := line[i - 1]; var b := line[i]
		if a.is_equal_approx(b): continue
		var along := (b - a).normalized(); var out := Vector2(-along.y, along.x) * side
		var n := ceili(a.distance_to(b) / .5)
		for k in n:
			var p := a.lerp(b, float(k) / n) + out * room
			var need := _need(p) if Works.beside(w.high, w.at, p).d < Works.REACH else []
			if need.is_empty():
				_close(row, run, back, beside); run = []
			else: run.append([snappedf(p.x, .01), snappedf(p.y, .01)] + need)
	_close(row, run, back, beside)

## Stone pitching on the bank behind the walls, over the metres where the ground keeps back.
func _cover(row: Dictionary) -> void:
	const STEP := .5
	var asked := {}
	for wall: Dictionary in row.walls:
		for i in range(1, wall.points.size()):
			var a := Vector2(wall.points[i - 1][0], wall.points[i - 1][1]); var b := Vector2(wall.points[i][0], wall.points[i][1])
			for k in 3:
				var c := a.lerp(b, k * .5)
				for x in range(floori((c.x - 7.5) / STEP), floori((c.x + 7.5) / STEP) + 1):
					for z in range(floori((c.y - 7.5) / STEP), floori((c.y + 7.5) / STEP) + 1): asked[Vector2i(x, z)] = true
	var tops := {}
	for key: Vector2i in asked:
		var c := []; var h := {}
		for o: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
			var at: Vector2i = key + o
			if not tops.has(at):
				var p := Vector2(at) * STEP; h = Works.beside(w.high, w.at, p)
				var top := Works.bank(w, p, h, .1) if Works.share(w, h) > .5 else -INF
				# It ends by going under the ground, not in a row of teeth.
				var sunk := maxf(0.0, _to_wall(row, p) - 5.8) * .5
				tops[at] = [top - sunk if top > _base(p) - .05 else -INF, h.s]
			c.append(tops[at][0])
		if c.min() == -INF: continue
		row.covers.append([key.x * STEP, key.y * STEP] + c.map(func(v: float) -> float: return snappedf(v + .03, .01)) + [snappedf(tops[key][1], .01), STEP])

func _to_wall(row: Dictionary, p: Vector2) -> float:
	var best := INF
	for wall: Dictionary in row.walls:
		for i in range(1, wall.points.size()):
			var a := Vector2(wall.points[i - 1][0], wall.points[i - 1][1]); var b := Vector2(wall.points[i][0], wall.points[i][1])
			best = minf(best, p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b)))
	return best
