extends RefCounted
## Podanur Jn and Kanjikode against the mapped track (docs/palakkad-line-junctions.md,
## 6 December 2026). Podanur: the Down main on the middle road and the Up main on the
## east road, 4.24 m apart (it had stood on the Pollachi line's road, 24.29 m off, with
## 318 m crossovers); the west roads and the far east road as loops. Kanjikode: the
## loop between the mains belongs to the Up line (line A), as mapped. And trains work
## them: through trains on the mains at line speed, an overtake in each lane's loop, a
## move across both crossovers, a westbound overtake in Kanjikode's loop.
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const Trial := preload("res://sim/trial_services.gd")
const Frames := preload("res://sim/line_frames.gd")
## Mapped tracks beside the platforms (OpenStreetMap 2026-10-01, game x/z), a point
## about every 40 m: road -> [OSM way, lane, lateral from the axis, face side, points].
const PODANUR := {
	PTJ_P1 = [949367648, "D", 0.0, -1, [[75502.7, -110950.9], [75462.6, -110877.9], [75422.5, -110804.9], [75382.4, -110731.8]]],
	PTJ_P2 = [949367646, "U", 4.24, 1, [[75492.7, -110925.4], [75451.5, -110849.8], [75410.2, -110774.2], [75389.6, -110736.4]]],
	PTJ_P3 = [128974493, "U", 17.93, -1, [[75407.2, -110739.5], [75448.3, -110814.8], [75489.4, -110890.1], [75509.9, -110927.7]]],
	PTJ_P4 = [550735697, "D", -24.29, 1, [[75379.1, -110777.9], [75417.1, -110844.8], [75459.1, -110922.6], [75480.0, -110961.5]]],
	PTJ_P5 = [128964731, "D", -29.54, -1, [[75482.4, -110976.0], [75425.8, -110872.6], [75383.0, -110795.0], [75357.5, -110749.9]]]}
const KANJIKODE := {
	KJKD_P1 = [891304503, "D", -9.69, 0, [[49531.6, -92496.4], [49643.3, -92484.2], [49750.6, -92477.8], [49804.9, -92475.3]]],
	KJKD_P2 = [891304501, "U", 0.0, 1, [[49823.5, -92464.7], [49686.7, -92472.0], [49572.1, -92481.4], [49519.7, -92488.6]]],
	KJKD_P3 = [635702909, "U", -5.25, 0, [[49515.0, -92494.0], [49607.4, -92482.4], [49691.6, -92476.5], [49810.9, -92471.0]]],
	KJKD_P4 = [635702906, "D", -15.07, -1, [[49818.2, -92479.6], [49688.4, -92485.7], [49580.3, -92495.4], [49514.2, -92504.1]]]}
static var _plain: RailWorld

static func _switches(on: bool) -> void:
	Kerala.palakkad_line = on; Kerala.nilambur_line = on; Kerala.shoranur_chord = on
	Kerala.guruvayur_line = on; Kerala.ernakulam_chord = on

## The railway with every further line on; `fresh` for a run of its own.
static func _world(fresh: bool = false) -> RailWorld:
	if not fresh and _plain != null: return _plain
	_switches(true)
	var w := Kerala.build(false)
	_switches(false)
	if not fresh: _plain = w
	return w

static func _distance(p: Vector2, line: PackedVector3Array) -> float:
	var best := INF
	for i in line.size() - 1:
		var a := Vector2(line[i].x, line[i].z); var b := Vector2(line[i + 1].x, line[i + 1].z)
		var t := clampf((p - a).dot(b - a) / maxf((b - a).length_squared(), 1e-9), 0.0, 1.0)
		best = minf(best, p.distance_to(a.lerp(b, t)))
	return best

## Every road of `roads` on its lane, at its lateral, with its face, on its mapped way.
func _roads_as_mapped(w: RailWorld, code: String, roads: Dictionary):
	var st := Frames.by_code(w, code)
	if st.platform_tracks.size() != roads.size(): return "%s has roads %s" % [code, st.platform_tracks]
	for road: String in roads:
		var want: Array = roads[road]
		var detail: Dictionary = st.platform_details.get(road, {})
		if detail.is_empty(): return "No road " + road
		if int(detail.osm_way) != want[0] or str(detail.lane) != want[1] or absf(float(detail.offset) - want[2]) > .01 or int(detail.platform_side) != want[3]:
			return "%s is way %d, lane %s, %.2f m, face %d" % [road, int(detail.osm_way), detail.lane, float(detail.offset), int(detail.platform_side)]
		for q: Array in want[4]:
			var off := _distance(Vector2(q[0], q[1]), w.graph.edges[road].points)
			if off > 1.5: return "%s runs %.2f m from its mapped track (way %d)" % [road, off, want[0]]
	return true

func test_podanur_roads_stand_on_the_mapped_roads():
	var w := _world()
	var result = _roads_as_mapped(w, "PTJ", PODANUR)
	if result is String: return result
	var st := Frames.by_code(w, "PTJ")
	# Roads 1 and 2 are the running lines; the mains are the mapped 4.24 m apart.
	var mains: float = absf(float(w.graph.nodes.PTJ_LU.lateral) - float(w.graph.nodes.PTJ_LD.lateral))
	if absf(mains - 4.24) > .01: return "Mains %.2f m apart" % mains
	for road in ["PTJ_P1", "PTJ_P2"]:
		if absf(w.graph.edges[road].speed_limit * 3.6 - 110.0) > .1: return "%s at %.0f km/h" % [road, w.graph.edges[road].speed_limit * 3.6]
	# The roads keep 1,040 m beyond the ladder to the west road and stand 100 m north of
	# the station node (the mapped platforms: 150 m south to 400 m north of it).
	var south: float = st.s - float(w.graph.nodes.PTJ_LD.chainage); var north: float = float(w.graph.nodes.PTJ_RD.chainage) - st.s
	if absf(south - 736.0) > .1 or absf(north - 936.0) > .1: return "Fans %.0f m south and %.0f m north of the node" % [south, north]
	for road in ["PTJ_P4", "PTJ_P5"]:
		if absf(w.graph.edges[road].length - 1040.0) > 5.0: return "%s is %.0f m" % [road, w.graph.edges[road].length]
	return true

## The mapped crossovers are 75 to 96 m long between tracks 5 to 6 m apart
## (633680000/1 south, 633680012-16 north); the game's had been 318 m.
func test_podanur_crossovers_are_the_mapped_length():
	var w := _world()
	var st := Frames.by_code(w, "PTJ")
	for id in ["PTJ_XOVER_L0", "PTJ_XOVER_L1", "PTJ_XOVER_R0", "PTJ_XOVER_R1"]:
		var e: Dictionary = w.graph.edges[id]
		if e.length < 90.0 or e.length > 105.0: return "%s is %.0f m" % [id, e.length]
		if absf(e.speed_limit * 3.6 - 30.0) > .1: return "%s at %.0f km/h" % [id, e.speed_limit * 3.6]
		for node in [e.a, e.b]:
			var at: float = float(w.graph.nodes[node].chainage) - st.s
			# South of the platforms' ladders, and at the north end short of the Noyyal
			# bridge (1,339 m from the node; the mapped north crossovers end at 1,071 m).
			if at > -740.0 and at < 940.0: return "%s stands in the roads (%.0f m)" % [id, at]
			if at < -1000.0 or at > 1200.0: return "%s stands %.0f m from the node" % [id, at]
	return true

## A through train keeps its own main without points set against it, and every
## road is reached from both lines.
func test_podanur_routes():
	var w := _world()
	var down := (Trial.route(w, "MDKI_PTJ_D7", 1, "PTJ_P1", 1) + Trial.route(w, "PTJ_P1", 1, "PTJ_CBE_D1", 1)).map(func(p): return p.edge)
	var up := (Trial.route(w, "PTJ_CBE_U1", -1, "PTJ_P2", -1) + Trial.route(w, "PTJ_P2", -1, "MDKI_PTJ_U7", -1)).map(func(p): return p.edge)
	if "PTJ_CBE_D1" not in down or "MDKI_PTJ_U7" not in up: return "Through routes %s / %s" % [down, up]
	for e: String in down + up:
		if "XOVER" in e or "LADDER" in e: return "A through route takes " + e
	for road: String in PODANUR:
		for from in [["MDKI_PTJ_D7", 1, "PTJ_CBE_D1"], ["PTJ_CBE_U1", -1, "MDKI_PTJ_U7"]]:
			if Trial.route(w, from[0], from[1], road, from[1]).is_empty(): return "%s not reached from %s" % [road, from[0]]
			if Trial.route(w, road, from[1], from[2], from[1]).is_empty(): return "%s does not reach %s" % [road, from[2]]
	return true

func test_kanjikode_middle_loop_is_the_up_lines():
	var w := _world()
	var result = _roads_as_mapped(w, "KJKD", KANJIKODE)
	if result is String: return result
	# Joined to the Up main's fans at both ends, between the mains.
	var loop: Dictionary = w.graph.edges.KJKD_P3
	if loop.a != "KJKD_LU" or loop.b != "KJKD_RU": return "Road 3 runs %s to %s" % [loop.a, loop.b]
	# From line A (westbound) straight into it and out towards Palakkad, no crossover.
	var route := Trial.route(w, "KJKD_WRA_U0", -1, "KJKD_P3", -1) + Trial.route(w, "KJKD_P3", -1, "PGT_KJKD_U11", -1)
	if route.is_empty(): return "No westbound route through road 3"
	for part in route:
		if "XOVER" in part.edge: return "The westbound route through road 3 takes " + part.edge
	return true

## Kanjikode's east crossovers (mapped 635702904/5, 231 to 515 m east of the node): the
## Down line's points stand before line B leaves the main axis (720 m east), the Up
## line's on line A. The roads stand 30 m west of the node and the platforms (640 m
## about the middle of their roads) end short of the level crossing 372 m west of it.
func test_kanjikode_has_its_east_crossovers():
	var w := _world()
	var st := Frames.by_code(w, "KJKD")
	var west: float = st.s - float(w.graph.nodes.KJKD_LU.chainage); var east: float = float(w.graph.nodes.KJKD_RU.chainage) - st.s
	if absf(west - 550.0) > .1 or absf(east - 490.0) > .1: return "Fans %.0f m west and %.0f m east of the node" % [west, east]
	for road in ["KJKD_P2", "KJKD_P4"]:
		var span := preload("res://sim/berth_clearance.gd").platform_span(w, road)
		var platform_west: float = float(w.graph.edges[road].chainage_start) + span.x - st.s
		if platform_west < -372.0 + 15.0: return "%s's platform reaches %.0f m west: over the level crossing at 372 m" % [road, -platform_west]
	var leaves: float = float(w.graph.nodes.KJKD_WRA_DSPLIT0.alias.s) - st.s
	for id in ["KJKD_XOVER_R0", "KJKD_XOVER_R1", "KJKD_XOVER_L0", "KJKD_XOVER_L1"]:
		if not w.graph.edges.has(id): return "No " + id
		var e: Dictionary = w.graph.edges[id]
		# Mapped: 148 and 121 m east, 146 and 80 m west, between tracks 9.7 m apart.
		if e.length < 110.0 or e.length > 150.0: return "%s is %.0f m" % [id, e.length]
		if absf(e.speed_limit * 3.6 - 30.0) > .1: return "%s at %.0f km/h" % [id, e.speed_limit * 3.6]
	for node in ["KJKD_XRD0", "KJKD_XRD1"]:
		var at: float = float(w.graph.nodes[node].chainage) - st.s
		if at < 490.0 or at > leaves - 40.0: return "%s stands %.0f m east (line B leaves at %.0f m)" % [node, at, leaves]
	# From line A (westbound) into the Down side's platform loop, and from the Up
	# main eastwards onto line B.
	var into := Trial.route(w, "KJKD_WRA_U0", -1, "KJKD_P4", -1).map(func(p): return p.edge)
	if "KJKD_XOVER_R1" not in into: return "Line A to road 4: %s" % [into]
	var out := Trial.route(w, "KJKD_P2", 1, "KJKD_WRA_D1", 1).map(func(p): return p.edge)
	if "KJKD_XOVER_R0" not in out: return "Road 2 to line B: %s" % [out]
	return true

## Runs `w` and returns, per train, the edges it ran over, its lowest speed with its
## head on each watched road, and when it finished.
func _run(w: RailWorld, hours: float, watch: Array) -> Dictionary:
	w.dispatcher().enabled = true
	var seen := {}; var lowest := {}; var done := {}
	var elapsed := 0.0
	while elapsed < hours * 3600.0:
		w.step(.5); elapsed += .5
		var all := true
		for t: Train in w.trains.values():
			if not t.service_complete: all = false
			elif not done.has(t.id): done[t.id] = elapsed
			if t.lifecycle != "active": continue
			if not seen.has(t.id): seen[t.id] = {}
			for part in t.path: seen[t.id][part.edge] = true
			var head: String = t.path[0].edge
			if head in watch: lowest[t.id + ":" + head] = minf(lowest.get(t.id + ":" + head, INF), t.speed * 3.6)
		if all: break
	return {seen = seen, lowest = lowest, done = done, events = w.events.map(func(e): return "%s %s %s" % [e.kind, e.train, e.text])}

func test_trains_work_podanur_and_kanjikode():
	if not RailWorld.native_core: return "Run with TRAIN_GAME_NATIVE_CORE=1"
	var w := _world(true)
	w.clock_start = 9.0 * 3600.0
	var services := [
		# Through trains each way, not calling.
		["D1", [["MDKI", 1], ["CBE", 1]], "09:00"], ["U1", [["CBE", -1], ["MDKI", -1]], "09:00"],
		# A Down train calling in the west loop (road 4) is overtaken by one behind it.
		["D2", [["MDKI", 1], ["PTJ", 1, "", [4]], ["CBE", 1]], "09:20"], ["D3", [["MDKI", 1], ["CBE", 1]], "09:23"],
		# An Up train booked across to the island's east face (road 1): both crossovers.
		["U2", [["CBE", -1], ["PTJ", -1, "", [1]], ["MDKI", -1]], "09:40"],
		# An Up train calling in the Up loop (road 3) is overtaken by one behind it.
		["U3", [["CBE", -1], ["PTJ", -1, "", [3]], ["MDKI", -1]], "10:00"], ["U4", [["CBE", -1], ["MDKI", -1]], "10:03"],
		# Westbound down the ghat: one calls at Kanjikode (the Up main has the face),
		# the one behind it runs round it through the loop between the mains.
		["W1", [["WRA", -1], ["KJKD", -1], ["PGT", -1]], "09:00"], ["W2", [["WRA", -1], ["PGT", -1]], "09:03"],
		# Eastbound from Kanjikode's Up main (road 2) over the east crossover onto line B.
		["E1", [["PGT", 1], ["KJKD", 1, "", [2]], ["WRA", 1]], "10:00"]]
	for s in services:
		if Trial.service(w, s[0], "vb8", s[1], s[2], 60.0, s[2] != "09:00") == null: return "No service " + s[0]
	var booked := {D2 = "PTJ_P4", U2 = "PTJ_P1", U3 = "PTJ_P3", W1 = "KJKD_P2", E1 = "KJKD_P2"}
	for id: String in booked:
		if w.trains[id].timetable.stops[1].block != booked[id]: return "%s booked on %s" % [id, w.trains[id].timetable.stops[1].block]
	var r := _run(w, 2.5, ["PTJ_P1", "PTJ_P2"])
	if not r.events.is_empty(): return "Events: " + str(r.events.slice(0, 3))
	if r.done.size() != services.size(): return "Finished %s of %d" % [r.done.keys(), services.size()]
	# Through trains: their own main, no points road, line speed (110 km/h) all the way.
	for pair in [["D1", "PTJ_P1"], ["U1", "PTJ_P2"], ["D3", "PTJ_P1"], ["U4", "PTJ_P2"]]:
		var edges: Array = r.seen[pair[0]].keys().filter(func(e): return e.begins_with("PTJ_") and not e.begins_with("PTJ_CBE"))
		if pair[1] not in edges or edges.any(func(e): return "XOVER" in e or "LADDER" in e or (e.begins_with("PTJ_P") and e != pair[1])): return "%s ran over %s" % [pair[0], edges]
		var low: float = r.lowest.get(pair[0] + ":" + pair[1], 0.0)
		if low < 105.0: return "%s ran through %s at %.1f km/h" % [pair[0], pair[1], low]
	# Overtakes in the loops, one each way.
	if r.done.D3 >= r.done.D2: return "D3 did not overtake D2 (%.0f s, %.0f s)" % [r.done.D3, r.done.D2]
	if r.done.U4 >= r.done.U3: return "U4 did not overtake U3 (%.0f s, %.0f s)" % [r.done.U4, r.done.U3]
	for pair in [["D2", ["PTJ_LADDER_LD0", "PTJ_P4", "PTJ_LADDER_RD0"]], ["U3", ["PTJ_P3"]], ["U2", ["PTJ_XOVER_R1", "PTJ_P1", "PTJ_XOVER_L0"]]]:
		for e: String in pair[1]:
			if not r.seen[pair[0]].has(e): return "%s did not run over %s" % [pair[0], e]
	# Kanjikode: the westbound train behind takes the loop and gets ahead.
	if not r.seen.W2.has("KJKD_P3") or r.seen.W2.has("KJKD_P2"): return "W2 ran through Kanjikode over %s" % [r.seen.W2.keys().filter(func(e): return e.begins_with("KJKD_P"))]
	if r.seen.W2.keys().any(func(e): return e.begins_with("KJKD_XOVER")): return "W2 took a crossover at Kanjikode"
	for e in ["KJKD_XOVER_L1", "KJKD_P2", "KJKD_XOVER_R0", "KJKD_WRA_D1"]:
		if not r.seen.E1.has(e): return "E1 did not run over %s: %s" % [e, r.seen.E1.keys().filter(func(x): return x.begins_with("KJKD_"))]
	if r.done.W2 >= r.done.W1: return "W2 did not overtake W1 at Kanjikode (%.0f s, %.0f s)" % [r.done.W2, r.done.W1]
	return true
