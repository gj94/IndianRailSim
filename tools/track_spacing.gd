extends RefCounted
## Can two trains on neighbouring tracks touch? Every track of the railway against every other: how far
## the centre lines are apart, less two of the widest bodies and what they throw out on a curve.
##
## Two trains can be side by side wherever the interlocking lets both be: not on the same edge, and
## not both within the fouling distance of the same points (rail_world.gd _train_near_switch: a train holds
## the points while any of it is within `clearance` of them, on an edge that ends there).
##   tools/check_track_spacing.gd prints it; tests/test_track_fouling.gd holds the list to it.
const STEP := 5.0          # metres between the places looked at
const CELL := 6.0
const LOOK := 5.0          # centre lines further apart are not asked
const LONG := 23.54        # an LHB coach's body, and between its bogies: the longest of the stock
const PIVOTS := 14.9
const OVER := 3.0          # one line this far above the other: a flyover
const Stock := preload("res://sim/stock/ported_stock.gd")
const SWAY := preload("res://sim/track_fouling.gd").MARGIN   # what each body needs beside it

## Half the widest body in service (game/train_body_profiles.gd and what it takes in). The suburban EMU,
## 3.66 m, old and new (ported_stock.gd WIDE_HALF), is left out: no service runs one (tests/test_track_fouling.gd), and the margin lets one pass all others.
static func half_width() -> float:
	var most := 0.0
	for source in ["train_body_profiles", "train_body_units", "train_body_lhb", "train_body_loco_shapes"]:
		var bodies: Dictionary = (load("res://game/%s.gd" % source) as GDScript).get_script_constant_map()
		for name: String in bodies:
			var value = bodies[name]
			if not value is Dictionary or name == "EMU" or name.begins_with("CHENNAI_"): continue
			var shapes := [value]
			for model in value:
				if not Stock.WIDE_HALF.has(str(model)): shapes.append(value[model])
			for shape in shapes:
				if not shape is Dictionary or not shape.has("section"): continue
				# A front or a nose is a section along the body, not across it: those run to 8 m and more.
				var wide := 0.0
				for p in shape.section: wide = maxf(wide, float(p[1]))
				if wide < 2.0: most = maxf(most, wide)
	return most

## {pairs: [{a, b, s, t, apart, need, at}] the tightest place of each two edges with less than `below` metres
## to spare, tightest first; samples}. `graph`: sim/track_graph.gd.
static func measure(graph, below: float) -> Dictionary:
	var bodies := 2.0 * (half_width() + SWAY)
	var names: Array[String] = []
	var at := PackedVector2Array(); var way := PackedVector2Array(); var high := PackedFloat32Array()
	var on := PackedInt32Array(); var along := PackedFloat32Array(); var thrown := PackedFloat32Array()
	var grid := {}
	for id: String in graph.edges:
		var e: Dictionary = graph.edges[id]
		var number := names.size(); names.append(id)
		var count := maxi(1, ceili(e.length / STEP))
		var before := Vector2.ZERO
		for i in count + 1:
			var s: float = e.length * i / count
			var p: Vector3 = graph.position(id, s)
			var d: Vector3 = graph.tangent(id, s, 1)
			var flat := Vector2(d.x, d.z).normalized()
			var bend: float = 0.0 if i == 0 else absf(before.angle_to(flat)) / (e.length / count)
			before = flat
			var index := at.size()
			at.append(Vector2(p.x, p.z)); way.append(flat); high.append(p.y); on.append(number); along.append(s)
			# The ends swing out, the middle in: the greater of the two (a kink in the drawing is no curve).
			thrown.append((LONG * LONG - PIVOTS * PIVOTS) / 8.0 * minf(bend, 1.0 / 170.0))
			var key := (floori(p.x / CELL) + (1 << 24)) * (1 << 26) + floori(p.z / CELL) + (1 << 24)
			var list = grid.get(key)
			if list == null: grid[key] = [index]
			else: list.append(index)
	var worst := {}
	for key: int in grid:
		var mine: Array = grid[key]
		for dx in [0, 1]:
			for dz in [-1, 0, 1]:
				if dx == 0 and dz < 0: continue
				var other = grid.get(key + dx * (1 << 26) + dz)
				if other == null: continue
				for i: int in mine:
					for j: int in other:
						if on[i] == on[j] or (dx == 0 and dz == 0 and j <= i): continue
						var gap := at[j] - at[i]
						if gap.length_squared() > LOOK * LOOK * 1.6 or absf(high[i] - high[j]) > OVER: continue
						if absf(gap.dot(way[i])) > STEP * .55: continue
						var apart := absf(gap.dot(way[i].orthogonal()))
						var need := bodies + thrown[i] + thrown[j]
						if apart - need >= below: continue
						var a := names[on[i]]; var b := names[on[j]]
						var pair := a + "|" + b if a < b else b + "|" + a
						if worst.has(pair) and worst[pair].apart - worst[pair].need <= apart - need: continue
						if _held(graph, a, along[i], b, along[j]): continue
						# `free`: at least one of the two may be there without holding any points at all.
						worst[pair] = {a = a, b = b, s = along[i], t = along[j], apart = apart, need = need, at = at[i],
							free = not (_near_points(graph, a, along[i]) and _near_points(graph, b, along[j]))}
	var pairs := worst.values()
	pairs.sort_custom(func(x, y): return x.apart - x.need < y.apart - y.need)
	return {pairs = pairs, samples = at.size(), half = half_width()}

static func _near_points(graph, id: String, s: float) -> bool:
	var e: Dictionary = graph.edges[id]
	return (graph.switches.has(e.a) and s < float(graph.switches[e.a].clearance)) or (graph.switches.has(e.b) and e.length - s < float(graph.switches[e.b].clearance))

## Both places within the fouling distance of the same points, or the one line where two edges meet.
static func _held(graph, a: String, s: float, b: String, t: float) -> bool:
	var ea: Dictionary = graph.edges[a]; var eb: Dictionary = graph.edges[b]
	for end in [[ea.a, s], [ea.b, ea.length - s]]:
		for other in [[eb.a, t], [eb.b, eb.length - t]]:
			if end[0] != other[0]: continue
			var zone: float = float(graph.switches[end[0]].clearance) if graph.switches.has(end[0]) else STEP * 2.0
			if end[1] < zone and other[1] < zone: return true
	return false

## Two coaches passing on edges `a` and `b` about `s` and `t`, each on its own bogies: the least room between the
## two bodies (below 0: they are in each other), over every place of the one against the other.
static func passing(graph, a: String, s: float, b: String, t: float, half: float) -> float:
	var least := INF
	var way := 1.0 if graph.tangent(a, s, 1).dot(graph.tangent(b, t, 1)) > 0.0 else -1.0
	for i in range(-15, 16, 3):
		var one := _coach(graph, a, s + i, half)
		if one.is_empty(): continue
		for k in range(-24, 25, 3):
			var two := _coach(graph, b, t + way * (i + k), half)
			if not two.is_empty(): least = minf(least, _room(one, two))
	return least

static func _coach(graph, edge: String, middle: float, half: float) -> PackedVector2Array:
	var length: float = graph.edges[edge].length
	if middle - PIVOTS * .5 < 0.0 or middle + PIVOTS * .5 > length: return PackedVector2Array()
	var p: Vector3 = graph.position(edge, middle - PIVOTS * .5); var q: Vector3 = graph.position(edge, middle + PIVOTS * .5)
	var a := Vector2(p.x, p.z); var b := Vector2(q.x, q.z)
	var along := (b - a).normalized() * LONG * .5; var across := along.normalized().orthogonal() * (half + SWAY); var c := (a + b) * .5
	return PackedVector2Array([c - along - across, c + along - across, c + along + across, c - along + across])

static func _room(one: PackedVector2Array, two: PackedVector2Array) -> float:
	var into := Geometry2D.intersect_polygons(one, two)
	if not into.is_empty():
		# How deep: the narrow way across what they share.
		var across := (one[3] - one[0]).normalized(); var low := INF; var top := -INF
		for p: Vector2 in into[0]: low = minf(low, p.dot(across)); top = maxf(top, p.dot(across))
		return -(top - low)
	var least := INF
	for i in 4:
		for j in 4:
			for pair in [[one[i], two[j], two[(j + 1) % 4]], [two[i], one[j], one[(j + 1) % 4]]]:
				least = minf(least, (pair[0] as Vector2).distance_to(Geometry2D.get_closest_point_to_segment(pair[0], pair[1], pair[2])))
	return least
