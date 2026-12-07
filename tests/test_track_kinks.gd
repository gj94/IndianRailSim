extends RefCounted
## No sudden turns in the laid track (docs/track-kinks.md): over the whole built
## railway, with the five further lines and without them, no point of an edge and
## no joint of two edges turns more than its class allows (tools/track_kinks.gd:
## running lines and platform roads 1 degree; turnouts, crossovers, ladders and
## leads 1.5; yard and depot roads 2.5, their mapped turnouts 4.8), no running
## line curves sharper than the sharpest curve kept, and the single-precision
## points the map and the sound read show nothing over 3 degrees either.
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const Kinks := preload("res://tools/track_kinks.gd")

## The sharpest curve of a running line or platform road over 20 m (metres). The
## sharpest laid are Kollam's and Shoranur's platform roads (173 m and 187 m) and
## the Ernakulam chord (200 m); Indian broad gauge allows 175 m.
const RUNNING_RADIUS := 170.0

static var _worlds := {}

static func world(further: bool) -> RailWorld:
	if not _worlds.has(further):
		Kerala.todays_railway(not further)
		_worlds[further] = Kerala.build(true)
		Kerala.todays_railway()
	return _worlds[further]

static func _list(found: Array, most: int = 6) -> String:
	var lines := []
	for k: Dictionary in found.slice(0, most):
		lines.append("%.2f deg %s %s%s at (%.0f, %.0f)" % [k.degrees, k.group, k.edge, (" -> " + k.to) if k.kind == "joint" else " [%d]" % k.index, k.x, k.z])
	return "%d: %s" % [found.size(), "; ".join(lines)]

func _no_turn_over_its_limit(further: bool):
	var over := Kinks.over_limit(Kinks.survey(world(further), 1.0))
	return true if over.is_empty() else "turns over their limit, " + _list(over)

func test_the_railway_with_the_further_lines_has_no_sudden_turn():
	return _no_turn_over_its_limit(true)

func test_todays_railway_has_no_sudden_turn():
	return _no_turn_over_its_limit(false)

func _no_tight_running_curve(further: bool):
	var tight: Array = Kinks.tight_curves(world(further), RUNNING_RADIUS).filter(func(c): return c.group == "running")
	if tight.is_empty(): return true
	return "running lines curving under %.0f m: %s" % [RUNNING_RADIUS, ", ".join(tight.slice(0, 6).map(func(c): return "%s %.0f m" % [c.edge, c.radius]))]

func test_no_running_line_curves_sharper_than_the_sharpest_kept():
	for further in [true, false]:
		var result = _no_tight_running_curve(further)
		if result is String: return result
	return true

## The map-wide single-precision points (the dispatcher's map, track contacts and
## the sound read them) hold a direction only over a segment long enough: with
## the further lines no sample stands within END_GAP of a node, so nothing reads
## as a corner there. (The railway without them is kept bit for bit as it was.)
func test_single_precision_points_show_no_corner():
	var found := Kinks.survey(world(true), 3.0, true).filter(func(k): return k.group != "yard")
	return true if found.is_empty() else _list(found)

func test_no_edge_has_a_segment_too_short_to_have_a_direction():
	var w := world(true)
	for id: String in w.graph.edges:
		var e: Dictionary = w.graph.edges[id]
		if not e.has("local_points") or bool(e.get("depot", false)) or "_DEPOT_" in id: continue
		var cum: PackedFloat32Array = e.cum
		if cum.size() < 3: continue
		for i in range(1, cum.size()):
			if cum[i] - cum[i - 1] < .25: return "%s has a segment of %.3f m" % [id, cum[i] - cum[i - 1]]
	return true

## The measure itself: a corner in a straight edge is found, with its angle, and
## classed by the edge it is in; a turnout laid as a straight leaving at an angle
## is found at its joint.
func test_the_survey_finds_a_corner():
	var w := RailWorld.new()
	# A straight that turns 2 degrees at 20 m, then a turnout leaving at 4 degrees.
	var rise := tan(deg_to_rad(2.0))
	var bx := 100050.0; var bz := 50000.0 + 30.0 * rise
	w.graph.add_metric_node("A", [100000.0, 0.0, 50000.0])
	w.graph.add_metric_node("B", [bx, 0.0, bz])
	w.graph.add_metric_node("C", [bx + 50.0 * cos(deg_to_rad(6.0)), 0.0, bz + 50.0 * sin(deg_to_rad(6.0))])
	w.graph.add_metric_node("D", [bx + 50.0 * cos(deg_to_rad(2.0)), 0.0, bz + 50.0 * sin(deg_to_rad(2.0))])
	w.graph.add_metric_edge("A_B_D0", "A", "B", [[100020.0, 0.0, 50000.0], [100022.5, 0.0, 50000.0 + 2.5 * rise], [100025.0, 0.0, 50000.0 + 5.0 * rise]], 20.0)
	w.graph.add_metric_edge("X_LEAD", "B", "C", [], 20.0)
	w.graph.add_metric_edge("B_D_D1", "B", "D", [], 20.0)
	var found := Kinks.survey(w, 1.0)
	var point: Array = found.filter(func(k): return k.kind == "point" and k.edge == "A_B_D0")
	if point.is_empty() or absf(point[0].degrees - 2.0) > .01 or point[0].group != "running": return "the 2 degree corner: " + str(point)
	var joint: Array = found.filter(func(k): return k.kind == "joint" and k.edge == "X_LEAD")
	# A lead that meets a running line is held to the running line's limit there.
	if joint.size() != 1 or absf(joint[0].degrees - 4.0) > .01 or joint[0].group != "running": return "the 4 degree turnout: " + str(joint)
	if Kinks.over_limit(found).size() < 2: return "both are over their limits: " + str(Kinks.over_limit(found).size())
	return true

## A mapped alignment's corners are eased into the curve they stood for: the ends
## stay, nothing moves far, and no vertex is left sharper than the floor.
func test_a_mapped_polyline_is_eased_into_a_curve():
	# 300 m of a 400 m radius curve mapped as a polyline with a vertex every 30 m, sampled every 5 m.
	var alignment := []; var chainage := []
	var corners := []
	for k in 11: corners.append(Vector2(400.0 * sin(k * 30.0 / 400.0), 400.0 * (1.0 - cos(k * 30.0 / 400.0))))
	var s := 0.0
	for k in 10:
		var steps := 6
		for i in steps:
			var p: Vector2 = corners[k].lerp(corners[k + 1], i / float(steps))
			alignment.append([p.x, 10.0, p.y]); chainage.append(s + corners[k].distance_to(corners[k + 1]) * i / float(steps))
		s += corners[k].distance_to(corners[k + 1])
	alignment.append([corners[10].x, 10.0, corners[10].y]); chainage.append(s)
	var eased: Array = Kerala._ease_alignment("test:polyline", alignment, chainage)
	var points: Array = eased[0]
	if points.size() != alignment.size(): return "vertices: %d" % points.size()
	for end in [0, -1]:
		if Vector2(points[end][0] - alignment[end][0], points[end][2] - alignment[end][2]).length() > 1e-6: return "an end moved"
	var worst := INF; var moved := 0.0
	for i in range(1, points.size() - 1):
		var u := Vector2(points[i][0] - points[i - 1][0], points[i][2] - points[i - 1][2])
		var v := Vector2(points[i + 1][0] - points[i][0], points[i + 1][2] - points[i][2])
		var turn := absf(u.angle_to(v))
		if turn > 1e-9: worst = minf(worst, (u.length() + v.length()) * .5 / turn)
		moved = maxf(moved, Vector2(points[i][0] - alignment[i][0], points[i][2] - alignment[i][2]).length())
		if points[i][1] != 10.0: return "a height changed"
	# The polyline's corners turned 4.3 degrees each (a 67 m radius at a vertex).
	if worst < 250.0: return "sharpest vertex after easing: %.0f m" % worst
	if moved > .6: return "moved %.2f m" % moved
	# A curve already laid evenly is left exactly as it is.
	var even := []; var even_chain := []
	for i in 61:
		even.append([200.0 * sin(i * 5.0 / 200.0), 0.0, 200.0 * (1.0 - cos(i * 5.0 / 200.0))]); even_chain.append(i * 5.0)
	var kept: Array = Kerala._ease_alignment("test:even", even, even_chain)
	return true if kept[0] == even else "an even 200 m curve was changed"

## A lateral profile is a curve through its knots: no corner at a knot, flat at a
## flat end.
func test_a_lateral_profile_is_a_curve_through_its_knots():
	var curve: Array = Kerala._profile_curve([[0.0, 0.0], [25.0, 1.0], [50.0, 1.5], [75.0, 3.0], [100.0, 3.0]])
	for k in curve.size():
		if absf(Kerala._profile_at(curve, float(curve[k][0])) - [0.0, 1.0, 1.5, 3.0, 3.0][k]) > 1e-9: return "knot %d is not on the curve" % k
	if absf(float(curve[0][2])) > 1e-12 or absf(float(curve[-1][2])) > 1e-12: return "a flat end has a slope"
	for k in range(1, curve.size() - 1):
		var s: float = curve[k][0]
		var before := (Kerala._profile_at(curve, s) - Kerala._profile_at(curve, s - .001)) / .001
		var after := (Kerala._profile_at(curve, s + .001) - Kerala._profile_at(curve, s)) / .001
		if absf(before - after) > 1e-3: return "a corner at knot %d: %.4f, %.4f" % [k, before, after]
	if Kerala._profile_at([[0.0, 0.0], [10.0, 2.0]], 5.0) != 1.0: return "knots without slopes are joined by straight lines"
	return true

## Where a block ends on another axis it runs into the node itself, along the
## node's own line: every junction point of the further lines.
func test_track_runs_into_a_junction_point_along_its_own_line():
	var w := world(true)
	var checked := 0
	for id: String in w.graph.nodes:
		var n: Dictionary = w.graph.nodes[id]
		if not n.has("alias") or n.edges.size() < 2: continue
		checked += 1
		var at: Array = w.graph.metric_nodes[id]
		for eid: String in n.edges:
			var pts := Kinks.points(w.graph.edges[eid])
			var end: Array = pts[0] if w.graph.edges[eid].a == id else pts[-1]
			if Vector2(end[0] - at[0], end[2] - at[2]).length() > .002: return "%s does not end on %s" % [eid, id]
	return true if checked >= 15 else "junction points found: %d" % checked
