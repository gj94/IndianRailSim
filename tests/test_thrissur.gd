extends RefCounted
## Thrissur on the mapped track (docs/punkunnam-junction.md, "Thrissur"; 6 Dec 2026).
## The mapped station (OpenStreetMap, 1 October 2026 extract) has the Down main
## beside platform 1 on the east and every other road west of it: the Up main and
## the loop either side of island 2/3, platform 4's road, a goods road and a yard
## road. The game's Thrissur stood one track spacing east of that, with a loop east
## of platform 1 where nothing is mapped. Built from station_overrides/TCR.json
## with any further line on; without them the R101 station is untouched.
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const Trial := preload("res://sim/trial_services.gd")
const Berth := preload("res://sim/berth_clearance.gd")
const Depot := preload("res://sim/depot_workings.gd")
const ALL := ["palakkad_line", "nilambur_line", "shoranur_chord", "guruvayur_line", "ernakulam_chord"]

## Points on the mapped tracks: [what, metres south of Thrissur's station node, x, z,
## the game's edge there, how near it must pass (m)]. Mains 1 m (1.2 m where the
## surveyed axis changes track, 310 to 70 m north of the node); north of it the
## mapped mains are 5.5 to 6.1 m apart, the game's 5.0 to 5.3; the mapped loop spreads
## from 17.5 to 21 m off the Down main along the island, the game's is straight.
const MAPPED := [
	["Down main", -700, -9788.0, -61431.9, "TCR_XLD1", 1.2], ["Down main", -575, -9767.0, -61308.3, "TCR_XLD1", 1.2],
	["Down main", -450, -9752.8, -61184.1, "TCR_P1", 1.0], ["Down main", -325, -9737.9, -61059.8, "TCR_P1", 1.0],
	["Down main", -200, -9739.2, -60934.4, "TCR_P1", 1.2], ["Down main", -75, -9765.6, -60812.2, "TCR_P1", 1.0],
	["Down main", 50, -9796.1, -60691.0, "TCR_P1", 1.0], ["Down main", 175, -9827.2, -60569.9, "TCR_P1", 1.0],
	["Down main", 300, -9857.9, -60448.7, "TCR_P1", 1.0], ["Down main", 425, -9887.9, -60327.3, "TCR_P1", 1.0],
	["Down main", 550, -9920.2, -60206.7, "TCR_P1", 1.0], ["Down main", 600, -9932.3, -60158.1, "TCR_P1", 1.0],
	["Down main", 750, -9969.4, -60012.8, "TCR_P1", 1.0], ["Down main", 900, -10005.5, -59867.1, "TCR_XRD0", 1.0],
	["Up main", -605, -9776.6, -61337.3, "TCR_XLU0", 1.0], ["Up main", -510, -9764.5, -61243.1, "TCR_P2", 1.0],
	["Up main", -415, -9753.0, -61148.8, "TCR_P2", 1.0], ["Up main", -320, -9741.8, -61054.4, "TCR_P2", 1.0],
	["Up main", -290, -9739.6, -61024.5, "TCR_P2", 1.0], ["Up main", -170, -9748.5, -60905.5, "TCR_P2", 1.0],
	["Up main", -50, -9776.7, -60789.2, "TCR_P2", 1.0], ["Up main", 70, -9806.0, -60672.9, "TCR_P2", 1.0],
	["Up main", 190, -9835.3, -60556.4, "TCR_P2", 1.0], ["Up main", 310, -9864.5, -60440.1, "TCR_P2", 1.0],
	["Up main", 430, -9893.8, -60323.7, "TCR_P2", 1.0], ["Up main", 550, -9925.0, -60207.8, "TCR_P2", 1.0],
	["Up main", 600, -9937.6, -60159.4, "TCR_P2", 1.0], ["Up main", 700, -9961.5, -60062.3, "TCR_P2", 1.0],
	["Up main", 800, -9986.4, -59965.5, "TCR_P2", 1.0], ["loop", -60, -9786.3, -60801.9, "TCR_P3", 1.0],
	["loop", 95, -9824.7, -60651.8, "TCR_P3", 1.0], ["loop", 250, -9864.0, -60501.8, "TCR_P3", 2.0],
	["loop", 405, -9902.2, -60351.6, "TCR_P3", 3.0], ["loop", 560, -9942.8, -60202.2, "TCR_P3", 4.5],
	["road 4", 310, -9898.7, -60448.5, "TCR_P4", 1.0], ["road 4", 380, -9916.0, -60380.7, "TCR_P4", 1.0],
	["road 4", 450, -9933.4, -60313.3, "TCR_P4", 1.0], ["road 5", 330, -9908.4, -60430.3, "TCR_P5", 1.0],
	["road 5", 410, -9928.3, -60353.0, "TCR_P5", 1.0], ["road 5", 490, -9948.3, -60276.0, "TCR_P5", 1.0],
	["yard road", 260, -9911.9, -60503.5, "TCR_P6", 1.5], ["yard road", 360, -9936.9, -60406.7, "TCR_P6", 1.0],
	["yard road", 460, -9961.3, -60310.3, "TCR_P6", 1.0]]

static func _switches(names: Array) -> void:
	Kerala.palakkad_line = "palakkad_line" in names
	Kerala.nilambur_line = "nilambur_line" in names
	Kerala.shoranur_chord = "shoranur_chord" in names
	Kerala.guruvayur_line = "guruvayur_line" in names
	Kerala.ernakulam_chord = "ernakulam_chord" in names

static var _built: RailWorld
## The railway with every further line on, without trains (kept between tests).
static func _railway() -> RailWorld:
	if _built == null:
		_switches(ALL)
		_built = Kerala.build(false)
		_switches([])
	return _built

## A fresh one for running trains.
static func _world(clock: String = "08:00") -> RailWorld:
	_switches(ALL)
	var w := Kerala.build(false)
	_switches([])
	w.clock_start = (float(clock.get_slice(":", 0)) * 60.0 + float(clock.get_slice(":", 1))) * 60.0
	return w

static func _tcr(w: RailWorld) -> Dictionary:
	return w.stations.filter(func(s): return s.code == "TCR")[0]

## Nearest the edge's laid track passes to a plan point.
static func _near(w: RailWorld, id: String, x: float, z: float) -> float:
	var e: Dictionary = w.graph.edges[id]
	var at := Vector2(x, z)
	var best := INF
	var before: Vector3 = w.graph.position(id, 0.0)
	var s := 2.0
	while s <= e.length + 2.0:
		var p: Vector3 = w.graph.position(id, minf(s, e.length))
		var a := Vector2(before.x, before.z); var b := Vector2(p.x, p.z)
		best = minf(best, at.distance_to(Geometry2D.get_closest_point_to_segment(at, a, b)))
		before = p; s += 2.0
	return best

func test_every_road_lies_on_its_mapped_track():
	var w := _railway()
	for m: Array in MAPPED:
		if not w.graph.edges.has(m[4]): return "no edge %s" % m[4]
		var d := _near(w, m[4], m[2], m[3])
		if d > float(m[5]): return "%s %d m south of the node: %s passes %.2f m from the mapped track (limit %.1f)" % [m[0], m[1], m[4], d, m[5]]
	return true

func test_every_road_but_the_down_main_is_west_of_it():
	var st := _tcr(_railway())
	var details: Dictionary = st.platform_details
	if st.platform_tracks != ["TCR_P1", "TCR_P2", "TCR_P3", "TCR_P4", "TCR_P5", "TCR_P6"]: return "roads %s" % [st.platform_tracks]
	# Laterals from the Up main (the axis, moved onto it): west is positive.
	var want := {TCR_P1 = -5.0, TCR_P2 = 0.0, TCR_P3 = 12.5, TCR_P4 = 35.3, TCR_P5 = 40.2, TCR_P6 = 61.9}
	for road: String in want:
		if absf(float(details[road].offset) - float(want[road])) > .01: return "%s at %.1f" % [road, details[road].offset]
		if road != "TCR_P1" and float(details[road].offset) <= float(details.TCR_P1.offset): return "%s is not west of the Down main" % road
	if details.TCR_P1.lane != "D" or details.TCR_P1.service != "main": return "P1 is not the Down main"
	for road in ["TCR_P2", "TCR_P3", "TCR_P4"]:
		if details[road].lane != "U": return "%s is not on the Up side" % road
	if st.platform_details.values().filter(func(r): return r.lane == "D").size() != 1: return "a second road on the Down side"
	return true

func test_platform_faces_are_the_mapped_four():
	var w := _railway()
	var st := _tcr(w)
	# road -> [platform number, side (-1 east of the road, 1 west)]
	var want := {TCR_P1 = [1, -1], TCR_P2 = [2, 1], TCR_P3 = [3, -1], TCR_P4 = [4, -1]}
	var faces := 0
	for road: String in st.platform_tracks:
		var detail: Dictionary = st.platform_details[road]
		if not want.has(road):
			if float(detail.platform_width) > 0.0 or not detail.get("storage", false): return "%s should be a road without a platform" % road
			continue
		if float(detail.platform_width) <= 0.0: return "%s has no platform" % road
		if detail.platform_numbers.map(func(n): return int(n)) != [want[road][0]]: return "%s is platform %s" % [road, detail.platform_numbers]
		var sides: Array = detail.get("platform_sides", [detail.platform_side])
		if sides.map(func(v): return int(v)) != [want[road][1]]: return "%s has its face on side %s" % [road, sides]
		faces += sides.size()
	if faces != 4: return "%d faces" % faces
	# The faces stand where the mapped platforms do: 1 from 208 m north to 482 m south
	# of the node, 2/3 from 124 m north to 533 m south (the game's are 640 m).
	for road in ["TCR_P1", "TCR_P2", "TCR_P3", "TCR_P4"]:
		var span := Berth.platform_span(w, road)
		var e: Dictionary = w.graph.edges[road]
		var from: float = e.chainage_start + span.x - st.s; var to: float = e.chainage_start + span.y - st.s
		if absf(from + 180.0) > 10.0 or absf(to - 460.0) > 10.0: return "%s's platform from %.0f to %.0f m" % [road, from, to]
	return true

func test_road_lengths():
	var w := _railway()
	var st := _tcr(w)
	# The mains between the points of the loops; the loops between their own points
	# (1,040 m along the axis, a little less on the inside of the curve).
	for check in [["TCR_P1", 1365.0], ["TCR_P2", 1365.0], ["TCR_P3", 1040.0], ["TCR_P4", 1040.0], ["TCR_P5", 280.0], ["TCR_P6", 270.0]]:
		if absf(w.graph.edges[check[0]].length - float(check[1])) > 10.0: return "%s is %.1f m" % [check[0], w.graph.edges[check[0]].length]
	# A full-length express (LHB, 548 m) fits every platform road.
	var t := Train.new("X", 1)
	preload("res://sim/stock/ported_stock.gd").configure(t, "lhb", "")
	for road in ["TCR_P1", "TCR_P2", "TCR_P3", "TCR_P4"]:
		if Berth.capacity(w, road) < t.length: return "%s holds %.0f m, the express is %.0f" % [road, Berth.capacity(w, road), t.length]
	# The loop's points: 542.5 m north and 822.5 m south of the node (mapped 237 and 772).
	for check in [["TCR_LU", -542.5], ["TCR_RU", 822.5], ["TCR_LU0", -380.0], ["TCR_RU0", 660.0]]:
		if absf(w.graph.nodes[check[0]].chainage - st.s - float(check[1])) > .1: return "%s at %.1f" % [check[0], w.graph.nodes[check[0]].chainage - st.s]
	# The mains at the curve's 85 km/h, as before; the line to Ollur at line speed up
	# to the 80 km/h curve 1,910 m south of the node and again beyond it.
	if absf(w.graph.edges.TCR_P1.speed_limit * 3.6 - 85.0) > .1 or absf(w.graph.edges.TCR_P2.speed_limit * 3.6 - 85.0) > .1: return "the mains' limit changed"
	var slow := 0.0
	for id: String in w.graph.edges:
		if not id.begins_with("TCR_OLR_"): continue
		var e: Dictionary = w.graph.edges[id]
		if e.chainage_end > st.s + 3300.0 or e.speed_limit * 3.6 > 129.0: continue
		if e.chainage_start < st.s + 1900.0 or e.chainage_end > st.s + 2330.0: return "%s is restricted from %.0f to %.0f m" % [id, e.chainage_start - st.s, e.chainage_end - st.s]
		slow += e.length
	if slow > 2.0 * 420.0: return "%.0f m restricted on the two lines for a 350 m curve" % slow
	# North: at line speed up to the 100 km/h curve 1,030 m north of the node.
	if w.graph.edges.PNQ_TCR_U0.speed_limit * 3.6 < 129.0 or w.graph.edges.PNQ_TCR_D0_C0.speed_limit * 3.6 < 129.0: return "the line from Punkunnam is restricted before the curve"
	return true

func test_crossovers_are_the_mapped_three():
	var w := _railway()
	var g = w.graph
	if not g.edges.has("TCR_XOVER_L0") or not g.edges.has("TCR_XOVER_L1") or not g.edges.has("TCR_XOVER_R0"): return "a mapped crossover is missing"
	if g.edges.has("TCR_XOVER_R1"): return "the south end has a crossover onto the Down main that is not mapped"
	# [crossover, its Down-main end, its Up-main end, which end is further north]
	for check in [["TCR_XOVER_L1", "TCR_XLD1", "TCR_XLU1", "D"], ["TCR_XOVER_L0", "TCR_XLD0", "TCR_XLU0", "U"], ["TCR_XOVER_R0", "TCR_XRD0", "TCR_XRU0", "U"]]:
		var e: Dictionary = g.edges[check[0]]
		if [e.a, e.b] != [check[1], check[2]] and [e.a, e.b] != [check[2], check[1]]: return "%s joins %s and %s" % [check[0], e.a, e.b]
		var down: float = g.nodes[check[1]].chainage; var up: float = g.nodes[check[2]].chainage
		if (down < up) != (check[3] == "D"): return "%s runs the wrong way across" % check[0]
		for node in [check[1], check[2]]:
			if not g.switches.has(node): return "%s is not a turnout" % node
	# The south crossover ends short of the level crossing 989 m south of the node
	# (mapped: it ends at 893 m), which the two mains cross as plain track.
	var st := _tcr(w)
	if g.nodes.TCR_XRD0.chainage - st.s > 969.0: return "the south crossover reaches the level crossing"
	# The joints left where the unmapped crossover would stand are plain track.
	for node in ["TCR_XRD1", "TCR_XRU1"]:
		if g.switches.has(node) or g.nodes[node].edges.size() != 2: return "%s is a turnout" % node
	return true

## Whether a train standing on `from` can run `dir` to a stand on `road`.
static func _reach(w: RailWorld, from: String, dir: int, road: String) -> bool:
	var t := Train.new("X", 1)
	preload("res://sim/stock/ported_stock.gd").configure(t, "vb8", "")
	var goal := {block = road, direction = dir, s = Berth.marker(w, t, road, dir)}
	return not is_inf(w._stop_distance(from, dir, w.graph.edges[from].length * .5, goal, []))

func test_which_roads_each_line_reaches():
	var w := _railway()
	# From the north on the Down line: every platform (2 to 4 over the north crossover).
	for road in ["TCR_P1", "TCR_P2", "TCR_P3", "TCR_P4"]:
		if not _reach(w, "PNQ_P1", 1, road): return "%s cannot be reached from the north" % road
	# From the south on the Up line: 2 to 4, not platform 1 (no mapped crossover).
	for road in ["TCR_P2", "TCR_P3", "TCR_P4"]:
		if not _reach(w, "OLR_P2", -1, road): return "%s cannot be reached from the south" % road
	if _reach(w, "OLR_P2", -1, "TCR_P1"): return "platform 1 is reached from the south"
	# Out again: south onto the Down line from every platform, north onto the Up line from every platform.
	for road in ["TCR_P1", "TCR_P2", "TCR_P3", "TCR_P4"]:
		if not _reach(w, road, 1, "OLR_P1"): return "no way south from %s" % road
		if not _reach(w, road, -1, "PNQ_P2"): return "no way north from %s" % road
	return true

func test_the_axis_leaves_and_rejoins_the_surveyed_line():
	_switches([])
	var old := Kerala.build(false)
	var w := _railway()
	var st := _tcr(w); var before := _tcr(old)
	# The station point: 5 m west of the surveyed point, on the mapped Up main.
	var moved: float = Vector2(st.origin.x - before.origin.x, st.origin.z - before.origin.z).length()
	if absf(moved - 5.0) > .05: return "the station point moved %.2f m" % moved
	# Outside the knots (310 m north to 1,880 m south of the node) nothing moved.
	for id in ["PNQ_P1", "PNQ_P2", "OLR_P1", "OLR_P2", "MGK_P2"]:
		for s in [0.0, w.graph.edges[id].length]:
			if w.graph.position(id, s).distance_to(old.graph.position(id, s)) > .001: return "%s moved" % id
	# No curve restriction where the axis moves across.
	for id: String in w.graph.edges:
		if not id.begins_with("TCR_") or "DEPOT" in id: continue
		var e: Dictionary = w.graph.edges[id]
		if maxf(e.chainage_start, e.chainage_end) < st.s + 1900.0 and e.get("restriction", "") == "curve": return "%s has a curve restriction" % id
	return true

func test_todays_railway_keeps_its_thrissur():
	_switches([])
	var w := Kerala.build(false)
	var st := _tcr(w)
	if st.platform_tracks != ["TCR_P1", "TCR_P2", "TCR_P3", "TCR_P4"]: return "roads %s" % [st.platform_tracks]
	if absf(float(st.platform_details.TCR_P4.offset) + 17.8) > .01 or absf(float(st.platform_details.TCR_P1.offset) + 5.3) > .01: return "today's roads moved"
	if not w.graph.edges.has("TCR_XOVER_R1"): return "today's south crossover is gone"
	return true

## Runs and checks as tests/test_new_line_dispatch.gd does: no event, nobody
## standing long off a station, nobody stuck at the end.
static func _run(w: RailWorld, hours: float, off_limit: float = 1200.0, stand_limit: float = 3600.0):
	var r: Dictionary = Trial.audit(w, hours * 3600.0, .5)
	if not r.events.is_empty(): return "events: %s" % r.events.slice(0, 3)
	if float(r.off_station.get("seconds", 0.0)) > off_limit: return "stood %.0f s off a station: %s at %s" % [r.off_station.seconds, r.off_station.train, r.off_station.at]
	for t: Train in w.trains.values():
		if t.lifecycle == "active" and not Depot.finished(w, t) and float(r.waits.get(t.id, 0.0)) > stand_limit:
			return "%s stood %.0f s at %s: %s" % [t.id, r.waits[t.id], t.path[0].edge, w.dispatch_notices.get(t.id, t.status)]
	return r

## Runs `hours` in one-minute slices and notes each platform road of Thrissur a
## train's head stood or ran on: train id -> [roads]. A failure string as _run.
static func _roads_used(w: RailWorld, hours: float):
	var used := {}
	var finished := []
	var order := [] # trains in the order they left Thrissur's roads
	var on := {}
	for slice in int(hours * 60.0):
		var r = _run(w, 1.0 / 60.0)
		if r is String: return r
		finished = r.finished
		for t: Train in w.trains.values():
			var here: bool = not t.path.is_empty() and str(t.path[0].edge).begins_with("TCR_P")
			if on.get(t.id, false) and not here and t.id not in order: order.append(t.id)
			on[t.id] = here
			if not here: continue
			if not used.has(t.id): used[t.id] = []
			if t.path[0].edge not in used[t.id]: used[t.id].append(t.path[0].edge)
	return {used = used, finished = finished, order = order}

func test_through_expresses_keep_the_mains():
	var w := _world()
	var down := Trial.service(w, "XD", "lhb", [["SRR", 1], ["TCR", 1], ["ERN", 1]], "08:00", 70.0, false)
	var up := Trial.service(w, "XU", "lhb", [["ERN", -1], ["TCR", -1], ["WKI", -1]], "08:00", 70.0, false)
	if down == null or up == null: return "not bookable"
	var r = _roads_used(w, 2.2)
	if r is String: return r
	for id in ["XD", "XU"]:
		if id not in r.finished: return "%s did not finish: %s" % [id, w.trains[id].status]
	if r.used.get("XD", []) != ["TCR_P1"]: return "the Down express used %s" % [r.used.get("XD", [])]
	if r.used.get("XU", []) != ["TCR_P2"]: return "the Up express used %s" % [r.used.get("XU", [])]
	return true

## A stopping train from the south makes way at Thrissur for an express behind it:
## it stands on a loop (platform 3 or 4) and the express takes the Up main.
func test_an_up_train_is_overtaken_on_a_loop():
	var w := _world()
	var slow := Trial.service(w, "SLOW", "memu3", [["OLR", -1], ["TCR", -1], ["PNQ", -1], ["MGK", -1], ["WKI", -1]], "08:11", 45.0, false)
	var fast := Trial.service(w, "FAST", "vb8", [["CKI", -1], ["SRR", -1]], "08:00", 90.0, false)
	if slow == null or fast == null: return "not bookable"
	slow.dispatch_priority = 20; fast.dispatch_priority = 95
	var r = _roads_used(w, 2.0)
	if r is String: return r
	for id in ["SLOW", "FAST"]:
		if id not in r.finished: return "%s did not finish: %s" % [id, w.trains[id].status]
	if r.used.get("FAST", []) != ["TCR_P2"]: return "the express used %s" % [r.used.get("FAST", [])]
	var loop: Array = r.used.get("SLOW", [])
	if loop.size() != 1 or loop[0] not in ["TCR_P3", "TCR_P4"]: return "the stopping train used %s" % [loop]
	if r.order.find("FAST") < 0 or r.order.find("FAST") > r.order.find("SLOW"): return "left Thrissur in the order %s" % [r.order]
	return true

## Guruvayur trains at Thrissur: one starts north from a platform there; one from
## Guruvayur arrives on the Down line, changes ends at
## Thrissur and goes back (a reversing call).
func test_guruvayur_trains_start_and_reverse_at_thrissur():
	var w := _world()
	var out := Trial.service(w, "G1", "vb8", [["TCR", -1], ["PNQ", -1], ["AMLR", 1], ["GUV", 1]], "08:00", 60.0, false)
	var back := Trial.service(w, "G2", "vb8", [["GUV", -1], ["AMLR", -1], ["PNQ", 1], ["TCR", 1, "R"], ["PNQ", -1], ["AMLR", 1], ["GUV", 1]], "08:25", 60.0, false)
	if out == null or back == null: return "not bookable"
	var first: String = out.timetable.stops[0].block
	if first not in ["TCR_P1", "TCR_P2", "TCR_P3", "TCR_P4"]: return "the Guruvayur train starts from %s" % first
	var r = _run(w, 2.5)
	if r is String: return r
	for id in ["G1", "G2"]:
		if id not in r.finished: return "%s did not finish: %s" % [id, w.trains[id].status]
	var rows := Trial.reversal_audit(w)
	if rows.size() != 1 or not rows[0].ok: return "reversal %s" % [rows]
	return true

## The Down side has the main alone, as mapped: a stopping train from the north
## makes way by crossing to a west platform over the north crossover (the mapped
## Down-to-Up one), the express runs through on the Down main, and the stopping
## train regains the Down line over the south crossover.
func test_a_down_train_is_overtaken_across_the_station():
	var w := _world()
	var slow := Trial.service(w, "SLOW", "memu3", [["MGK", 1], ["PNQ", 1], ["TCR", 1], ["OLR", 1], ["PUK", 1], ["IJK", 1]], "08:16", 45.0, false)
	var fast := Trial.service(w, "FAST", "vb8", [["SRR", 1], ["CKI", 1]], "08:00", 90.0, false)
	if slow == null or fast == null: return "not bookable"
	slow.dispatch_priority = 20; fast.dispatch_priority = 95
	# Rule vb_close would keep SLOW at its start until FAST has gone by, and nothing
	# would be overtaken at Thrissur: this test is of the station's roads.
	w.dispatcher().rules.vb_close = false
	var r = _roads_used(w, 1.6)
	if r is String: return r
	for id in ["SLOW", "FAST"]:
		if id not in r.finished: return "%s did not finish: %s" % [id, w.trains[id].status]
	if r.used.get("FAST", []) != ["TCR_P1"]: return "the express used %s" % [r.used.get("FAST", [])]
	var road: Array = r.used.get("SLOW", [])
	if road.size() != 1 or road[0] not in ["TCR_P2", "TCR_P3", "TCR_P4"]: return "the stopping train used %s" % [road]
	if r.order != ["FAST", "SLOW"]: return "left Thrissur in the order %s" % [r.order]
	return true

## A train from Guruvayur that ends at Thrissur stables there, not down the line
## (the south-east fan is kept for platform 1; the north-east one is not built).
func test_a_train_ending_at_thrissur_stables_there():
	var w := _world()
	if w.depots.keys().any(func(k): return str(k).begins_with("TCR_DEPOT_LD")): return "the north-east fan is built"
	var down := Trial.service(w, "C", "icf", [["GUV", -1], ["TCR", 1]], "08:00", 60.0, false)
	var up := Trial.service(w, "N", "memu3", [["CKI", -1], ["TCR", -1]], "08:00", 60.0, false)
	if down == null or up == null: return "not bookable"
	var r = _run(w, 1.5)
	if r is String: return r
	for id in ["C", "N"]:
		if id not in r.finished: return "%s did not finish: %s" % [id, w.trains[id].status]
		var at: String = w.trains[id].path[0].edge
		if not at.begins_with("TCR_DEPOT_"): return "%s stabled on %s" % [id, at]
	return true
