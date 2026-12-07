extends RefCounted
## Sudden direction changes in the laid track (docs/track-kinks.md).
##
## Measures the built graph, not the data it was built from:
## - at every point inside an edge, the turn between the segment before and the
##   segment after it (plan view), and the radius that turn means over those two
##   segments;
## - at every node, for each edge the turn into its straightest continuation
##   (the other edge at the node that it runs into most nearly straight on);
## - at every point, the step in gradient (per mille) between the two segments.
##
## Geometry is read in double precision (an edge's own origin plus its local
## points), as the game lays track and poses trains. `float32 = true` reads the
## map-wide single-precision points instead, which is what the first survey on
## the main PC did: there a segment of a few millimetres has no direction, and
## turns of tens of degrees appear that are not in the track.
##
## Every edge has a class, with its own limit (LIMITS):
## - "running": plain line, platform roads, stems, shared depot accesses;
## - "turnout": junction leads, crossovers, ladders, turnout legs;
## - "yard": depot and yard roads and their fans and leads.
## A joint is held to the stricter class of the two edges that meet.
## Other builders add their roads by id (YARD_MARKS, TURNOUT_MARKS) or by setting
## `kink_class` on the edge.

const YARD_MARKS := ["_DEPOT_", "_YARD_", "_SHUNT", "_STORAGE"]
const TURNOUT_MARKS := ["XOVER", "_LADDER_", "LEAD", "TURN_", "_FAN"]
## The largest turn at one point, in degrees, and the smallest radius over 20 m, by class.
## Running lines: 1 degree at a 2.5 m sample is a 143 m radius; the sharpest
## mapped curve kept is about 250 m (0.57 degrees a sample), so a degree is a
## corner, not a curve. Turnouts: a 1 in 8.5 turnout curves at 221 m; leads laid
## to reach a mapped track in a mapped length are held to 1.5 degrees (95 m).
## Yards: the reconstructed stabling fans curve at 70 to 120 m: 2.5 degrees (57 m).
const LIMITS := {running = 1.0, turnout = 1.5, yard = 2.5}
## At a joint a mapped yard keeps its turnouts as they are mapped, two straight
## tracks parting at the crossing's angle (1 in 12 is 4.8 degrees); everywhere
## else a turnout is laid leaving along its line, and the joint is held to the
## same limit as a point.
const JOINT_LIMITS := {running = 1.0, turnout = 1.5, yard = 4.8}
const CLASSES := ["running", "turnout", "yard"]
## Points closer together than this are one point (no direction between them).
const SAME_POINT := 0.02
## A joint's directions are taken over at least this length of each edge.
const JOINT_REACH := 0.5

static func edge_class(id: String, e: Dictionary) -> String:
	if e.has("kink_class"): return str(e.kink_class)
	if "_DEPOT_" in id and id.ends_with("_ACCESS"): return "running"
	if bool(e.get("depot", false)) or bool(e.get("yard", false)): return "yard"
	for mark: String in YARD_MARKS:
		if mark in id: return "yard"
	for mark: String in TURNOUT_MARKS:
		if mark in id: return "turnout"
	return "running"

static func stricter(a: String, b: String) -> String:
	return a if CLASSES.find(a) <= CLASSES.find(b) else b

## An edge's points as [x, y, z] doubles, points closer than SAME_POINT merged.
static func points(e: Dictionary, float32: bool = false) -> Array:
	var out := []
	if e.has("local_points") and not float32:
		var o: Array = e.metric_origin
		for p: Vector3 in e.local_points:
			out.append([float(o[0]) + float(p.x), float(o[1]) + float(p.y), float(o[2]) + float(p.z)])
	else:
		for p: Vector3 in e.points: out.append([float(p.x), float(p.y), float(p.z)])
	if float32: return out
	var kept := [out[0]]
	for i in range(1, out.size()):
		var q: Array = kept[-1]
		if Vector2(out[i][0] - q[0], out[i][2] - q[2]).length() < SAME_POINT and i < out.size() - 1: continue
		kept.append(out[i])
	if kept.size() > 2 and Vector2(kept[-1][0] - kept[-2][0], kept[-1][2] - kept[-2][2]).length() < SAME_POINT: kept.remove_at(kept.size() - 2)
	return kept

static func _turn(u: Vector2, v: Vector2) -> float:
	return absf(rad_to_deg(u.angle_to(v)))

## Direction (plan) in which an edge leaves a node, over at least JOINT_REACH.
static func _leaving(pts: Array, from_a: bool) -> Vector2:
	var n := pts.size()
	var o: Array = pts[0] if from_a else pts[n - 1]
	var d := Vector2.ZERO
	for k in range(1, n):
		var p: Array = pts[k] if from_a else pts[n - 1 - k]
		d = Vector2(p[0] - o[0], p[2] - o[2])
		if d.length() >= JOINT_REACH: break
	return d

## Every turn over `least` degrees: [{kind: "point"|"joint", edge, to, node, index,
## degrees, radius, grade_step, x, z, class}], sharpest first.
static func survey(w: RailWorld, least: float = 1.0, float32: bool = false) -> Array:
	var found := []
	var cache := {}
	var ids: Array = w.graph.edges.keys()
	ids.sort()
	for id: String in ids:
		var e: Dictionary = w.graph.edges[id]
		var pts := points(e, float32)
		cache[id] = pts
		var kind := edge_class(id, e)
		for i in range(1, pts.size() - 1):
			var u := Vector2(pts[i][0] - pts[i - 1][0], pts[i][2] - pts[i - 1][2])
			var v := Vector2(pts[i + 1][0] - pts[i][0], pts[i + 1][2] - pts[i][2])
			if u.length() < 1e-9 or v.length() < 1e-9: continue
			var turn := _turn(u, v)
			if turn <= least: continue
			found.append({kind = "point", edge = id, to = "", node = "", index = i, degrees = turn,
				radius = (u.length() + v.length()) * .5 / deg_to_rad(turn), x = pts[i][0], z = pts[i][2], group = kind})
	var nodes: Array = w.graph.nodes.keys()
	nodes.sort()
	for nid: String in nodes:
		var edges: Array = w.graph.nodes[nid].edges
		if edges.size() < 2: continue
		var leaving := {}
		for id: String in edges: leaving[id] = _leaving(cache[id], w.graph.edges[id].a == nid)
		for id: String in edges:
			var best := INF; var onto := ""
			for other: String in edges:
				if other == id: continue
				var turn := _turn(-leaving[id], leaving[other])
				if turn < best:
					best = turn; onto = other
			# Each joint of two edges once (the lower id reports it); a third edge reports its own.
			if best <= least or (edges.size() == 2 and id > onto): continue
			var at: Array = cache[id][0] if w.graph.edges[id].a == nid else cache[id][-1]
			found.append({kind = "joint", edge = id, to = onto, node = nid, index = -1, degrees = best,
				radius = (leaving[id].length() + leaving[onto].length()) * .5 / deg_to_rad(best), x = at[0], z = at[2],
				group = stricter(edge_class(id, w.graph.edges[id]), edge_class(onto, w.graph.edges[onto]))})
	found.sort_custom(func(a, b): return a.degrees > b.degrees)
	return found

## Sudden changes of gradient: steps over `least` per mille between two segments
## of an edge or across a joint of two edges. [{edge, to, node, permille, x, z, class}].
static func grade_steps(w: RailWorld, least: float = 5.0) -> Array:
	var found := []
	var ids: Array = w.graph.edges.keys()
	ids.sort()
	var ends := {}
	for id: String in ids:
		var e: Dictionary = w.graph.edges[id]
		var pts := points(e)
		var grades := []
		for i in range(1, pts.size()):
			var run := Vector2(pts[i][0] - pts[i - 1][0], pts[i][2] - pts[i - 1][2]).length()
			grades.append((pts[i][1] - pts[i - 1][1]) / maxf(run, 1e-6) * 1000.0 if run >= JOINT_REACH else NAN)
		var kind := edge_class(id, e)
		var last := NAN
		for i in grades.size():
			if is_nan(grades[i]): continue
			if not is_nan(last) and absf(grades[i] - last) > least:
				found.append({edge = id, to = "", node = "", permille = absf(grades[i] - last), x = pts[i][0], z = pts[i][2], group = kind})
			last = grades[i]
		var usable: Array = grades.filter(func(g): return not is_nan(g))
		if not usable.is_empty(): ends[id] = [usable[0], usable[-1]]
	for nid: String in w.graph.nodes:
		var edges: Array = w.graph.nodes[nid].edges
		if edges.size() != 2 or not ends.has(edges[0]) or not ends.has(edges[1]): continue
		# Gradient running away from the node along each edge; a straight grade through gives g and -g.
		var away := []
		for id: String in edges:
			var from_a: bool = w.graph.edges[id].a == nid
			away.append(ends[id][0] if from_a else -ends[id][1])
		var step := absf(away[0] + away[1])
		if step <= least: continue
		var p: Vector3 = w.graph.nodes[nid].pos
		found.append({edge = edges[0], to = edges[1], node = nid, permille = step, x = p.x, z = p.z,
			group = stricter(edge_class(edges[0], w.graph.edges[edges[0]]), edge_class(edges[1], w.graph.edges[edges[1]]))})
	found.sort_custom(func(a, b): return a.permille > b.permille)
	return found

## Sharpest sustained curve: the smallest circumradius through three points
## `chord` metres apart along each edge, where it is under `under` metres.
## [{edge, s, radius, x, z, class}], one (the sharpest) per edge.
static func tight_curves(w: RailWorld, under: float, chord: float = 10.0) -> Array:
	var found := []
	var ids: Array = w.graph.edges.keys()
	ids.sort()
	for id: String in ids:
		var e: Dictionary = w.graph.edges[id]
		if float(e.length) < 2.0 * chord + 1.0: continue
		var worst := INF; var at := 0.0
		var s := chord
		while s <= float(e.length) - chord:
			# Relative to the edge's origin: the map-wide Vector3 would lose the millimetres.
			var a := _local(w, id, s - chord); var b := _local(w, id, s); var c := _local(w, id, s + chord)
			var p := Vector2(b.x - a.x, b.z - a.z); var q := Vector2(c.x - a.x, c.z - a.z)
			var area := absf(p.cross(q)) * .5
			if area > 1e-7:
				var radius := p.length() * Vector2(c.x - b.x, c.z - b.z).length() * q.length() / (4.0 * area)
				if radius < worst:
					worst = radius; at = s
			s += 2.5
		if worst < under:
			var where := w.graph.position(id, at)
			found.append({edge = id, s = at, radius = worst, x = where.x, z = where.z, group = edge_class(id, e)})
	found.sort_custom(func(a, b): return a.radius < b.radius)
	return found

## A position along an edge relative to the edge's own origin (full precision).
static func _local(w: RailWorld, id: String, s: float) -> Vector3:
	var e: Dictionary = w.graph.edges[id]
	if not e.has("local_points"): return w.graph.position(id, s)
	var i: int = w.graph._segment_index(e, s)
	var length: float = e.cum[i + 1] - e.cum[i]
	return e.local_points[i].lerp(e.local_points[i + 1], clampf((s - e.cum[i]) / length, 0, 1) if length > 0 else 0.0)

## Counts over each of `steps` degrees: {class: [n, ...]}.
static func counts(found: Array, steps: Array = [1.0, 3.0, 5.0, 10.0]) -> Dictionary:
	var out := {}
	for kind: String in CLASSES: out[kind] = steps.map(func(_s): return 0)
	for k: Dictionary in found:
		for i in steps.size():
			if k.degrees > steps[i]: out[k.group][i] += 1
	return out

## The turns over their class's limit.
static func over_limit(found: Array) -> Array:
	return found.filter(func(k): return k.degrees > float((JOINT_LIMITS if k.kind == "joint" else LIMITS)[k.group]))
