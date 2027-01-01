extends RefCounted
## Where two trains on two tracks would touch, for every two tracks of the railway: what the
## interlocking locks against each other, what the planner keeps apart, and what the check of the map
## reads (docs/whole-map/game.md "Tracks that foul each other"). One list for all three.
##
##   of(graph) -> [{a, a0, a1, b, b0, b1, apart}, ...]
##
## a < b are edge ids, a0..a1 and b0..b1 metres along them (graph.position(id, s)): a train with any part
## of it within a0..a1 and one with any part within b0..b1 can touch. Two places on the same two edges
## are two rows. `apart`: metres between the centre lines at the tightest. The metres are for bodies: what
## they swing out on a curve and the step of the search are in them, nothing is to be added.
##
## Left out: what the points keep apart already, two places both within the fouling distance of the
## same points (rail_world.gd _train_near_switch), and where one line runs on from edge to edge.
##
## Stored with the map (`data/routes/kerala_coast/fouling/<key>.json`, tools/build_track_fouling.gd) under
## a key of the tracks' own geometry: with another map or other switches the key is another, and the list is
## worked out here instead. It can be missing, never of another railway.
##
##   wide(graph) -> the same rows, each with `wide` = true: where a body wider than HALF (ported_stock.gd
## WIDE_HALF, the suburban EMUs) could touch another and `of` does not say so already. Such a place counts only
## if one of the two trains is that wide (sim/fouling.gd). `both(graph)`: the one list after the other. Stored
## beside the first as `<key>-wide.json`. No train and no station is named: tests/test_wide_trains.gd holds
## WIDE_BODY to the stock.
const DIR := "res://data/routes/kerala_coast/fouling/"
const HALF := 1.645        # half the widest body in service, an LHB-type coach (tests/test_track_fouling.gd holds it)
const MARGIN := .15        # and what each needs beside it: gutters, handles, its sway on the springs
const LONG := 23.54        # an LHB coach's body and between its bogies: the longest of the stock
const PIVOTS := 14.9
const WIDE_BODY := [1.829, 20.726, 14.63]   # the widest stock there is: half its width, body, between its bogies (RDSO 0096)
const OVER := 3.0          # one track this far above the other: a flyover
const COARSE := 10.0
const FINE := 2.5
const CELL := 8.0
const WIDE := 4.7          # centre lines further apart than this are never looked at closely
const PAD := 5.0

static var _known := {}    # key -> rows
static var _lock := Mutex.new()

static func of(graph) -> Array: return _of(graph, key(graph), false)

static func wide(graph) -> Array: return _of(graph, key(graph) + "-wide", true)

static func both(graph) -> Array:
	var name := key(graph)
	return _of(graph, name, false) + _of(graph, name + "-wide", true)

static func _of(graph, name: String, for_wide: bool) -> Array:
	_lock.lock()
	var found = _known.get(name)
	_lock.unlock()
	if found != null: return found
	var rows = _stored(name)
	if rows == null: rows = measure_wide(graph) if for_wide else measure(graph)
	_lock.lock(); _known[name] = rows; _lock.unlock()
	return rows

static func _stored(name: String) -> Variant:
	if not FileAccess.file_exists(DIR + name + ".json"): return null
	var data = JSON.parse_string(FileAccess.get_file_as_string(DIR + name + ".json"))
	if not data is Dictionary or str(data.get("key", "")) != name: return null
	if name.ends_with("-wide"):
		if data.get("body") != WIDE_BODY: return null
		return data.rows.map(func(r): return {a = r[0], a0 = r[1], a1 = r[2], b = r[3], b0 = r[4], b1 = r[5], apart = r[6], wide = true})
	return data.rows.map(func(r): return {a = r[0], a0 = r[1], a1 = r[2], b = r[3], b0 = r[4], b1 = r[5], apart = r[6]})

## The tracks in short: every edge's name, ends, length and nine points of it, every points' fouling distance.
static func key(graph) -> String:
	var parts := PackedStringArray(["fouling 2 %s %s" % [HALF, MARGIN]])
	for id: String in graph.edges:
		var e: Dictionary = graph.edges[id]
		var pts: PackedVector3Array = e.points; var n := pts.size() - 1
		var line := "%s|%s|%s|%.2f" % [id, e.a, e.b, e.length]
		for i in 9:
			var p := pts[n * i / 8]
			line += "|%.1f,%.1f,%.1f" % [p.x, p.y, p.z]
		parts.append(line)
	for id: String in graph.switches: parts.append("%s|%.2f" % [id, float(graph.switches[id].clearance)])
	parts.sort()
	return "\n".join(parts).sha256_text().left(24)

## What two bodies of WIDE_BODY need and today's list does not hold from end to end. Two such bodies need more than
## any other two, on every curve of the game (of 170 m and more): one list does for every pair with a wide train in it.
static func measure_wide(graph) -> Array:
	var had := {}
	for r: Dictionary in measure(graph): had.get_or_add(r.a + "|" + r.b, []).append(r)
	var out := measure(graph, WIDE_BODY).filter(func(r): return not had.get(r.a + "|" + r.b, []).any(func(q): return q.a0 <= r.a0 and r.a1 <= q.a1 and q.b0 <= r.b0 and r.b1 <= q.b1))
	for r: Dictionary in out: r.wide = true
	return out

## `body`: half the width, the length and the distance between the bogies of both bodies.
static func measure(graph, body: Array = [HALF, LONG, PIVOTS]) -> Array:
	var names: Array[String] = []
	var x := PackedFloat32Array(); var z := PackedFloat32Array(); var y := PackedFloat32Array()
	var wx := PackedFloat32Array(); var wz := PackedFloat32Array(); var bent := PackedFloat32Array()
	var on := PackedInt32Array(); var start := PackedInt32Array(); var gap := PackedFloat32Array()
	var after := PackedInt32Array(); var head := {}
	for id: String in graph.edges:
		var e: Dictionary = graph.edges[id]
		var number := names.size(); names.append(id)
		start.append(x.size())
		var length: float = e.length
		var count := maxi(1, ceili(length / COARSE)); var step := length / count
		gap.append(step)
		var pts: PackedVector3Array = e.points; var cum: PackedFloat32Array = e.cum
		var k := 0; var last := pts.size() - 2
		var px := 0.0; var pz := 0.0
		for i in count + 1:
			var s := step * i
			while k < last and float(cum[k + 1]) < s: k += 1
			var p := pts[k]; var q := pts[k + 1]
			var u := clampf((s - float(cum[k])) / maxf(1e-6, float(cum[k + 1]) - float(cum[k])), 0.0, 1.0)
			var ax := p.x + (q.x - p.x) * u; var az := p.z + (q.z - p.z) * u
			var dx := q.x - p.x; var dz := q.z - p.z; var d := sqrt(dx * dx + dz * dz)
			if d > 1e-6: dx /= d; dz /= d
			bent.append(0.0 if i == 0 else absf(px * dz - pz * dx) / step)
			px = dx; pz = dz
			var index := x.size()
			x.append(ax); z.append(az); y.append(p.y + (q.y - p.y) * u); wx.append(dx); wz.append(dz); on.append(number)
			var cell := (floori(ax / CELL) + 16777216) * 67108864 + floori(az / CELL) + 16777216
			after.append(head.get(cell, -1)); head[cell] = index
	# Which two tracks come near each other, and where.
	var close := {}
	for cell: int in head:
		for beside: int in [cell, cell + 1, cell + 67108863, cell + 67108864, cell + 67108865]:
			var first: int = head.get(beside, -1)
			if first < 0: continue
			var i: int = head[cell]
			while i >= 0:
				var j: int = after[i] if beside == cell else first
				while j >= 0:
					if on[i] != on[j]:
						var gx := x[j] - x[i]; var gz := z[j] - z[i]
						if absf(gx * wz[i] - gz * wx[i]) < WIDE and absf(gx * wx[i] + gz * wz[i]) < COARSE * .8 and absf(y[i] - y[j]) < OVER:
							var one := i if names[on[i]] < names[on[j]] else j
							var two := j if one == i else i
							var pair := on[one] * 1048576 + on[two]
							if close.has(pair): close[pair].append(one); close[pair].append(two)
							else: close[pair] = [one, two]
					j = after[j]
				i = after[i]
	var out := []
	for pair: int in close:
		var a: int = pair / 1048576; var b: int = pair % 1048576
		_rows(out, graph, names[a], names[b], close[pair], start[a], start[b], gap[a], gap[b], bent, body)
	out.sort_custom(func(p, q): return p.a < q.a if p.a != q.a else (p.b < q.b if p.b != q.b else p.a0 < q.a0))
	return out

## What a coach throws out about sample `i` of an edge's `first`..`last`: its ends outward or its middle inward,
## the greater, by the sharpest curve under it. (Sharper than 170 m is a kink in the drawing, no curve.)
static func _swing(bent: PackedFloat32Array, i: int, first: int, last: int, body: Array) -> float:
	var most := 0.0
	for k in range(maxi(first, i - 1), mini(last, i + 2) + 1): most = maxf(most, bent[k])
	return (body[1] * body[1] - body[2] * body[2]) / 8.0 * minf(most, 1.0 / 170.0)

static func _rows(out: Array, graph, a: String, b: String, hits: Array, a0: int, b0: int, ga: float, gb: float, bent: PackedFloat32Array, body: Array) -> void:
	var ea: Dictionary = graph.edges[a]; var eb: Dictionary = graph.edges[b]
	var na := roundi(ea.length / ga); var nb := roundi(eb.length / gb)
	# Steps of FINE along a that lie by a hit, each with where b is.
	var asked := {}
	for h in range(0, hits.size(), 2):
		var s: float = (int(hits[h]) - a0) * ga; var t: float = (int(hits[h + 1]) - b0) * gb
		for i in range(floori((s - COARSE) / FINE), ceili((s + COARSE) / FINE) + 1):
			if i < 0 or i > ceili(ea.length / FINE): continue
			asked[i] = Vector2(t, t) if not asked.has(i) else Vector2(minf(asked[i].x, t), maxf(asked[i].y, t))
	var steps := asked.keys(); steps.sort()
	var there := {}; var found := []
	for i: int in steps:
		var s := minf(i * FINE, ea.length)   # (the last step is the edge's end)
		var p: Vector3 = graph.position(a, s); var way: Vector3 = graph.tangent(a, s, 1)
		var flat := Vector2(way.x, way.z).normalized()
		var need: float = 2.0 * (body[0] + MARGIN) + _swing(bent, a0 + clampi(roundi(s / ga), 0, na), a0, a0 + na, body)
		var lo := INF; var hi := -INF; var least := INF
		for j in range(floori((asked[i].x - COARSE * 1.5) / FINE), ceili((asked[i].y + COARSE * 1.5) / FINE) + 1):
			if j < 0 or j > ceili(eb.length / FINE): continue
			var t := minf(j * FINE, eb.length)
			var q = there.get(j)
			if q == null: q = graph.position(b, t); there[j] = q
			var gx: float = q.x - p.x; var gz: float = q.z - p.z
			if absf(gx * flat.x + gz * flat.y) > FINE * .55 or absf(q.y - p.y) > OVER: continue
			var apart := absf(gx * flat.y - gz * flat.x)
			if apart > need + _swing(bent, b0 + clampi(roundi(t / gb), 0, nb), b0, b0 + nb, body): continue
			if _held(graph, ea, s, eb, t): continue
			lo = minf(lo, t); hi = maxf(hi, t); least = minf(least, apart)
		if is_finite(lo): found.append([s, s, lo, hi, least])
	var runs := []
	for r: Array in found:
		var near: bool = not runs.is_empty() and r[0] - runs[-1][1] <= PAD * 2.0 and r[2] - runs[-1][3] <= PAD * 2.0 and runs[-1][2] - r[3] <= PAD * 2.0
		if near:
			var u: Array = runs[-1]
			u[1] = r[0]; u[2] = minf(u[2], r[2]); u[3] = maxf(u[3], r[3]); u[4] = minf(u[4], r[4])
		else: runs.append(r)
	for r: Array in runs:
		out.append({a = a, a0 = maxf(0.0, r[0] - PAD), a1 = ceilf(minf(ea.length, r[1] + PAD) * 10.0) / 10.0,
			b = b, b0 = maxf(0.0, r[2] - PAD), b1 = ceilf(minf(eb.length, r[3] + PAD) * 10.0) / 10.0, apart = snappedf(r[4], .01)})

## Both places within the fouling distance of the same points, or by a joint where one track runs on.
static func _held(graph, ea: Dictionary, s: float, eb: Dictionary, t: float) -> bool:
	for i in 2:
		var n: String = ea.a if i == 0 else ea.b
		for j in 2:
			if n != (eb.a if j == 0 else eb.b): continue
			var zone: float = float(graph.switches[n].clearance) if graph.switches.has(n) else COARSE
			if (s if i == 0 else ea.length - s) < zone and (t if j == 0 else eb.length - t) < zone: return true
	return false

## The rows that would close a road of a station for as long as a train stands on the one beside it: more
## than 100 m of two station roads. A fault of the map, never something to lock.
static func roads_too_close(rows: Array) -> Array:
	var road := RegEx.create_from_string("^[A-Z]+_P\\d+$")
	return rows.filter(func(r): return minf(r.a1 - r.a0, r.b1 - r.b0) > 100.0 and road.search(r.a) != null and road.search(r.b) != null)

## Whether a place on an edge is within the fouling distance of any points at all: a train there holds them.
static func by_points(graph, id: String, s: float) -> bool:
	var e: Dictionary = graph.edges[id]
	return (graph.switches.has(e.a) and s < float(graph.switches[e.a].clearance)) or (graph.switches.has(e.b) and e.length - s < float(graph.switches[e.b].clearance))
