extends RefCounted
## The bank at a bridge's end (docs/flyover-works.md).
## At a bridge's end the bank's flat formation, 14 m to each side, stopped in an upright face of earth. Here the bank
## narrows towards the bridge to what its tracks need, falls 1 in 1.5 beside them, and a wall stands across its end
## as long as the step is, its top falling with the bank. Where a road, a track or a wide yard stands on the bank, it stays
## as high as it is and a level wall holds it, with gaps where a road runs through. Rows: tools/build_bridge_end_banks.gd.
const FILE := "res://assets/open_trackside/works/bridge_ends.json"
const Works := preload("res://game/flyover_works.gd")
const Beds := preload("res://game/rail_bridge_works.gd")
const Mass := preload("res://game/rail_bridge_mass.gd")
const SIDE := 1.5        # metres out for one down
const FULL := 12.0       # m from the bridge over which the bank is fully narrowed
const REACH := 34.0      # m from the bridge where the ordinary formation begins again
const BEHIND := 3.0      # as in flyover_works.gd
const FADE := 12.0       # m over which the lowered bank goes over into the land beside it
const CELL := 32.0
static var _bins := {}
static var _hills: Array = []  # [middle, half length, the line's heading there]
static var _loaded := false
static var _lock := Mutex.new()

static func bins() -> Dictionary:
	if _loaded: return _bins
	_lock.lock()
	if not _loaded:
		if OS.get_environment("TRAIN_GAME_BRIDGE_ENDS") != "0" and FileAccess.file_exists(FILE):
			var file: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FILE))
			_bins = index(file.ends)
			for h: Array in file.get("hills", []): _hills.append([Vector2(h[0], h[1]), float(h[2]), Vector2(h[3], h[4])])
		_loaded = true
	_lock.unlock()
	return _bins

## These rows instead of the file's (the tool that writes it, tests); null: the file's again.
static func use(rows) -> void:
	_lock.lock(); _bins = index(rows) if rows != null else {}; _loaded = rows != null; _lock.unlock()

## For a test: the bins as they are, and back again.
static func swap(bins_now: Dictionary) -> Dictionary:
	var had := bins()
	_lock.lock(); _bins = bins_now; _lock.unlock()
	return had

## {at: face on the line's middle, chain, u: landwards, r: to the right of u, top, sides: [[from, floor, length, step, wide, [[top, foot], ...]] or null, ...]}: metres from the line's
## middle to the wall, the ground before it, its length, the step it holds, how far beyond `from` the bank is
## lowered, and the wall's top and foot at even steps along it.
## walls: [[first, last, floor, [[top, foot], ...]], ...] level walls, in metres along r from the line's middle.
static func index(rows: Array) -> Dictionary:
	var out := {}
	for row: Dictionary in rows:
		var u := Vector2(row.u[0], row.u[1])
		var end := {at = Vector2(row.at[0], row.at[1]), chain = float(row.chain), u = u, r = Vector2(-u.y, u.x), top = float(row.top), sides = row.sides, walls = row.get("walls", [])}
		var wide := 0.0
		for side in row.sides:
			if side != null: wide = maxf(wide, float(side[0]) + float(side[4]))
		for wall: Array in end.walls: wide = maxf(wide, maxf(absf(wall[0]), absf(wall[1])) + 1.0)
		var box := Rect2(end.at, Vector2.ZERO)
		for a: float in [-1.0, REACH]:
			for b: float in [-wide, wide]: box = box.expand(end.at + u * a + end.r * b)
		for x in range(floori(box.position.x / CELL), floori(box.end.x / CELL) + 1):
			for z in range(floori(box.position.y / CELL), floori(box.end.y / CELL) + 1):
				var key := Vector2i(x, z)
				if not out.has(key): out[key] = []
				out[key].append(end)
	return out

## `natural`: the land's own height where the caller has it (a worker that may not ask `geo` for it).
static func ground(geo, x: float, z: float, height: float, natural: float = NAN) -> float:
	height = Beds.ground(x, z, height)   # the hollow under the bridge
	var ends = bins().get(Vector2i(floori(x / CELL), floori(z / CELL)))
	if ends == null: return height
	for end: Dictionary in ends:
		var p: Vector2 = Vector2(x, z) - end.at
		var a: float = p.dot(end.u); var b: float = p.dot(end.r)
		if a < 0.0 or a > REACH: continue
		if a < BEHIND:
			for wall: Array in end.walls:
				if b > float(wall[0]) and b < float(wall[1]): height = minf(height, float(wall[2]))
		var side = end.sides[0 if b < 0.0 else 1]
		if side == null: continue
		var out := absf(b) - float(side[0])
		if out <= 0.0 or out > float(side[4]): continue
		if a < BEHIND and out < float(side[2]): height = minf(height, float(side[1])); continue
		var bank: float = maxf(float(end.top) - out / SIDE, geo.height_at(x, z) if is_nan(natural) else natural)
		height = minf(height, lerpf(bank, height, maxf(smoothstep(FULL, REACH, a), smoothstep(float(side[4]) - FADE, float(side[4]), out))))
	return height

## Paths and streams of a tile (its corner at `origin`) without the metres where one would hang down a wall: it ends at
## the wall's foot and goes on behind the pitching.
static func clipped(features: Array, origin: Vector3) -> Array:
	var corner := Vector2(origin.x, origin.z); var near := {}
	for x in range(floori(corner.x / CELL), floori(corner.x / CELL) + 16):
		for z in range(floori(corner.y / CELL), floori(corner.y / CELL) + 16):
			for end: Dictionary in bins().get(Vector2i(x, z), []): near[end] = true
	bins()
	var hills := _hills.filter(func(h: Array) -> bool: return Rect2(corner, Vector2(512, 512)).grow(60.0).has_point(h[0]))
	if near.is_empty() and hills.is_empty(): return features
	var rings := []; var over := []
	# A stream over a tunnel's mouth would lie on the track in the cutting: it ends at the cutting's edge.
	for h: Array in hills:
		var r := Vector2(-h[2].y, h[2].x); var ring := PackedVector2Array()
		for p: Array in [[-1, -1], [-1, 1], [1, 1], [1, -1]]: ring.append(h[0] - corner + h[2] * p[0] * h[1] + r * p[1] * 34.0)
		over.append(ring)
	for end: Dictionary in near:
		for k in 2:
			if end.sides[k] == null: continue
			var s := -1.0 if k == 0 else 1.0; var ring := PackedVector2Array()
			for p: Array in [[-.4, -1.0], [-.4, 1.0], [BEHIND + 2.4, 1.0], [BEHIND + 2.4, -1.0]]:
				ring.append(end.at - corner + end.u * p[0] + end.r * s * (float(end.sides[k][0]) + (float(end.sides[k][2]) if p[1] > 0.0 else 0.0) + p[1]))
			rings.append(ring)
		for wall: Array in end.walls:
			var ring := PackedVector2Array()
			for p: Array in [[-.4, wall[0] - .5], [-.4, wall[1] + .5], [BEHIND + 2.4, wall[1] + .5], [BEHIND + 2.4, wall[0] - .5]]: ring.append(end.at - corner + end.u * p[0] + end.r * p[1])
			rings.append(ring)
	var out := []
	for f: Dictionary in features:
		if f.geometry.get("type", "") != "LineString" or not (f.kind == "stream" or f.kind == "road" and str(f.get("tags", {}).get("highway", "")) in ["path", "footway", "steps"]): out.append(f); continue
		var lines := [PackedVector2Array(f.geometry.coordinates.map(func(c: Array) -> Vector2: return Vector2(c[0], c[1])))]
		var cut := false
		for ring: PackedVector2Array in rings + (over if f.kind == "stream" else []):
			var next := []
			for line: PackedVector2Array in lines:
				if Geometry2D.intersect_polyline_with_polygon(line, ring).is_empty(): next.append(line); continue
				cut = true; next.append_array(Geometry2D.clip_polyline_with_polygon(line, ring))
			lines = next
		if not cut: out.append(f); continue
		for line: PackedVector2Array in lines:
			var part := f.duplicate(); part.geometry = {type = "LineString", coordinates = Array(line).map(func(p: Vector2) -> Array: return [p.x, p.y])}
			out.append(part)
	return out

static func cells() -> Dictionary:
	var out := Beds.cells(); var seen := {}
	for ends: Array in bins().values():
		for end: Dictionary in ends:
			if seen.has(end): continue
			seen[end] = true
			for k in 2:
				if end.sides[k] == null: continue
				var s := -1.0 if k == 0 else 1.0
				for a in range(-2, int(FULL) + 5, 2):
					for b in range(0, ceili(float(end.sides[k][2])) + 5, 2):
						var p: Vector2 = end.at + end.u * a + end.r * s * (float(end.sides[k][0]) + b)
						out[Vector2i(floori(p.x / 8), floori(p.y / 8))] = true
			for wall: Array in end.walls:
				for a in range(-2, int(BEHIND) + 5, 2):
					for b in range(floori(wall[0]) - 2, ceili(wall[1]) + 3, 2):
						var p: Vector2 = end.at + end.u * a + end.r * b
						out[Vector2i(floori(p.x / 8), floori(p.y / 8))] = true
	return out

## The end near a chainage, or {}.
static func at(p: Vector2, chain: float) -> Dictionary:
	for end: Dictionary in bins().get(Vector2i(floori(p.x / CELL), floori(p.y / CELL)), []):
		if absf(end.chain - chain) < 4.0: return end
	return {}

## Whether the end has its long wall to the left and to the right of `right` (then the bridge draws no short one there).
static func walled(end: Dictionary, right: Vector3) -> Array:
	if end.is_empty(): return [false, false]
	var has := [end.sides[0] != null, end.sides[1] != null]
	for wall: Array in end.walls:
		if minf(absf(wall[0]), absf(wall[1])) < 6.0: has[0 if float(wall[0]) < 0.0 else 1] = true
	if Vector2(right.x, right.z).dot(end.r) < 0.0: has.reverse()
	return has

## `colour`: the wall's stone or concrete, as the abutment's.
static func draw(batch, end: Dictionary, origin: Vector3, colour: Color = Mass.CONCRETE) -> void:
	for k in 2:
		var side = end.sides[k]
		if side == null: continue
		var s := -1.0 if k == 0 else 1.0
		_stretch(batch, end, s * float(side[0]), s * (float(side[0]) + float(side[2])), side[5], origin, colour)
	for wall: Array in end.walls: _stretch(batch, end, wall[0], wall[1], wall[3], origin, colour)

static func _stretch(batch, end: Dictionary, first: float, last: float, heights: Array, origin: Vector3, colour: Color) -> void:
	var rows := []; var front := Vector3(-end.u.x, 0, -end.u.y); var n := heights.size()
	for i in n:
		var q: Vector2 = end.at + end.r * lerpf(first, last, float(i) / (n - 1))
		rows.append(Vector3(q.x - origin.x, float(heights[i][0]) + .3 - origin.y, q.y - origin.z))
		if i == 0: continue
		var a: float = float(heights[i - 1][1]) - origin.y; var b: float = float(heights[i][1]) - origin.y
		Mass.wall(batch, rows[i - 1], rows[i], a - .9, b - .9, front, .8, colour, minf(a, b), false, true, i == 1, i == n - 1)
		# Earth over the metres behind the wall where the ground keeps back.
		# Its last metre and a half goes down into the earth: no edge stands over the ground.
		var sheet := []
		for strip: Array in [[.3, 0.0], [BEHIND + 2.0, 0.0], [BEHIND + 3.5, .8]]:
			var line := []
			for m: int in [i - 1, i]:
				var at: Vector3 = rows[m]
				line.append(Vector3(at.x + end.u.x * strip[0], maxf(float(heights[m][0]), float(heights[m][1]) + .1) + .05 - strip[1] - origin.y, at.z + end.u.y * strip[0]))
			sheet.append(line)
		Mass.pitching(batch, sheet, Mass.earth(end.at))
