extends RefCounted
## Ernakulam Jn's north throat as mapped (docs/ernakulam-junction.md), built with
## Kerala.ernakulam_chord: the two mains 4.5 m apart, the Kottayam leg's own track,
## the yard line, the five mapped crossovers and the link to platform 1's road,
## the ladder to platforms 3 to 5. Positions against the mapped points (OSM,
## Geofabrik Southern Zone 1 October 2026; world x, z), what reaches what, and
## trains over it on the native core.
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const Trial := preload("res://sim/trial_services.gd")
const Berth := preload("res://sim/berth_clearance.gd")
const Kinks := preload("res://tools/track_kinks.gd")
## Crossover: [north node, south node, mapped north end, mapped south end, mapped length, OSM way].
const XOVERS := {
	ERS_XOVER_L5 = ["ERS_XW5", "ERS_XE5", Vector2(-660.871, -1214.034), Vector2(-641.569, -1141.882), 74.7, 514137862],
	ERS_XOVER_L4 = ["ERS_XE4", "ERS_KJ", Vector2(-639.560, -1132.876), Vector2(-617.243, -1049.411), 86.4, 640487655],
	ERS_XOVER_L3 = ["ERS_XW3", "ERS_XE3", Vector2(-634.456, -1089.069), Vector2(-616.198, -1020.529), 70.9, 640487657],
	ERS_XOVER_L2 = ["ERS_XY2", "ERS_XA2", Vector2(-618.794, -1087.471), Vector2(-609.389, -1011.741), 76.3, 514137861],
	ERS_XOVER_L1 = ["ERS_XA1", "ERS_XE1", Vector2(-607.729, -1002.160), Vector2(-594.454, -915.353), 87.8, 640487660],
	ERS_XOVER_L0 = ["ERS_LD", "ERS_XW0", Vector2(-592.992, -908.867), Vector2(-579.310, -821.752), 88.2, 514137867]}
## Node: [coast chainage, lateral].
const NODES := {ERS_XW5 = [-223.4, 0.0], ERS_XE5 = [-148.6, -4.5], ERS_XE4 = [-139.3, -4.5], ERS_KJ = [-53.1, -9.8], ERS_XW3 = [-95.4, 0.0],
	ERS_XE3 = [-24.6, -4.5], ERS_XY2 = [-90.7, -16.2], ERS_XA2 = [-14.6, -9.8], ERS_XA1 = [-4.9, -9.8], ERS_XE1 = [82.9, -4.5], ERS_LD = [89.6, -4.5],
	ERS_XW0 = [177.6, 0.0], ERS_LU = [89.7, -9.8], ERS_LU0 = [153.1, -16.0], ERS_LU1 = [216.4, -28.3], ERS_LUY = [277.5, -42.8], ERS_LU2 = [288.0, -44.6]}
## The ladder's mapped turnouts: PF3/PF4 (node 1008213472), PF4/link (5023748868), the link on the yard line (2895201370).
const LADDER := {ERS_LU0 = [Vector2(-570.775, -848.515), 2.5], ERS_LU1 = [Vector2(-544.254, -789.176), 0.5], ERS_LUY = [Vector2(-518.016, -732.091), 0.5]}
const SWITCHES := {
	ERS_XW5 = ["ERS_XLD2", "ERS_XLD1", "ERS_XOVER_L5"], ERS_XE5 = ["ERS_XLU3", "ERS_XLU4", "ERS_XOVER_L5"], ERS_XE4 = ["ERS_XLU3", "ERS_XLU2", "ERS_XOVER_L4"],
	ERS_KJ = ["ERS_XLA2", "ERS_KLEAD", "ERS_XOVER_L4"], ERS_XW3 = ["ERS_XLD1", "ERS_XLD0", "ERS_XOVER_L3"], ERS_XE3 = ["ERS_XLU1", "ERS_XLU2", "ERS_XOVER_L3"],
	ERS_XY2 = ["ERS_YARD_Y0", "ERS_YARD_Y1", "ERS_XOVER_L2"], ERS_XA2 = ["ERS_XLA1", "ERS_XLA2", "ERS_XOVER_L2"], ERS_XA1 = ["ERS_XLA1", "ERS_XLA0", "ERS_XOVER_L1"],
	ERS_XE1 = ["ERS_XLU0", "ERS_XLU1", "ERS_XOVER_L1"], ERS_LD = ["ERS_XLU0", "ERS_P3", "ERS_XOVER_L0"], ERS_XW0 = ["ERS_P1", "ERS_XLD0", "ERS_XOVER_L0"],
	ERS_LU = ["ERS_XLA0", "ERS_P2", "ERS_LADDER_LU0"], ERS_LU0 = ["ERS_LADDER_LU0", "ERS_LADDER_LU1", "ERS_P4"], ERS_LU1 = ["ERS_LADDER_LU1", "ERS_LADDER_LU2", "ERS_P5"],
	ERS_LUY = ["ERS_LADDER_LU3", "ERS_YARD_Y4", "ERS_LADDER_LU2"], ERS_LU2 = ["ERS_LADDER_LU3", "ERS_P6", "ERS_P7"]}
static var _world: RailWorld

static func switches(on: bool) -> void:
	Kerala.palakkad_line = false; Kerala.nilambur_line = false; Kerala.shoranur_chord = false; Kerala.guruvayur_line = false
	Kerala.ernakulam_chord = on

static func world() -> RailWorld:
	if _world == null:
		switches(true)
		_world = Kerala.build(true)
		switches(false)
	return _world

static func _at(w: RailWorld, node: String) -> Vector2:
	var p: Vector3 = w.graph.nodes[node].pos
	return Vector2(p.x, p.z)

func test_the_nodes_stand_at_their_mapped_chainages():
	var w := world()
	for id: String in NODES:
		if not w.graph.nodes.has(id): return "No node " + id
		var n: Dictionary = w.graph.nodes[id]
		if absf(float(n.chainage) - float(NODES[id][0])) > .06 or absf(float(n.lateral) - float(NODES[id][1])) > .06: return "%s at %.1f / %.1f" % [id, n.chainage, n.lateral]
	# The two mains: 4.5 m apart from where the line arrives to the last crossover
	# (mapped 3.9 to 5.1 m), the west one straight into platform 1's road.
	for e: String in ["ERS_XLU4", "ERS_XLU3", "ERS_XLU2", "ERS_XLU1", "ERS_XLU0"]:
		for p: Vector3 in w.graph.edges[e].points:
			var best := INF
			for o: String in ["ERS_XLD2", "ERS_XLD1", "ERS_XLD0"]:
				var pts: PackedVector3Array = w.graph.edges[o].points
				for k in pts.size() - 1: best = minf(best, Geometry2D.get_closest_point_to_segment(Vector2(p.x, p.z), Vector2(pts[k].x, pts[k].z), Vector2(pts[k + 1].x, pts[k + 1].z)).distance_to(Vector2(p.x, p.z)))
			if absf(best - 4.5) > .05: return "%s is %.2f m from the west main" % [e, best]
	if w.graph.edges["ERS_XLD0"].b != "ERS_XW0" or w.graph.edges["ERS_P1"].a != "ERS_XW0": return "The west main does not run into platform 1's road"
	if w.graph.edges["ERS_XLU0"].b != "ERS_LD" or w.graph.edges["ERS_P3"].a != "ERS_LD": return "The east main does not run into the through line"
	# The line beyond arrives at the throat's outer nodes; the old ladder is gone.
	if w.graph.edges["ERN_ERS_U1"].b != "ERS_XWN" or w.graph.edges["ERN_ERS_D3"].b != "ERS_XEN": return "The mains do not arrive at the throat"
	for gone: String in ["ERS_KSTEM", "ERS_DEPOT_LY_J", "ERS_KLEAD_LEG", "ERS_XLD1X"]:
		if w.graph.nodes.has(gone) or w.graph.edges.has(gone): return gone + " is still there"
	return true

func test_each_crossover_is_where_and_as_long_as_mapped():
	var w := world()
	for id: String in XOVERS:
		var x: Array = XOVERS[id]
		if not w.graph.edges.has(id): return "No crossover " + id
		var e: Dictionary = w.graph.edges[id]
		if e.a != x[0] or e.b != x[1]: return "%s runs %s to %s" % [id, e.a, e.b]
		# The tracks are laid straight and parallel where the mapped ones wander by up to 0.9 m.
		for k in 2:
			var d: float = _at(w, x[k]).distance_to(x[2 + k])
			if d > 1.0: return "%s: %s is %.2f m from the mapped end" % [id, x[k], d]
		if absf(float(e.length) - float(x[4])) > .5: return "%s is %.1f m, mapped %.1f" % [id, e.length, x[4]]
		if absf(float(e.speed_limit) * 3.6 - 30.0) > .1: return "%s at %.0f km/h" % [id, e.speed_limit * 3.6]
	for id: String in LADDER:
		var d: float = _at(w, id).distance_to(LADDER[id][0])
		if d > float(LADDER[id][1]): return "%s is %.2f m from the mapped turnout" % [id, d]
	return true

func test_every_set_of_points_faces_as_mapped():
	var w := world()
	for id: String in SWITCHES:
		var sw: Dictionary = w.graph.switches.get(id, {})
		if sw.is_empty(): return id + " is not a switch"
		if [sw.trunk, sw.normal, sw.reverse] != SWITCHES[id]: return "%s: %s" % [id, [sw.trunk, sw.normal, sw.reverse]]
	# No node of the throat has more than three tracks, and none is left to chance.
	for id: String in w.graph.nodes:
		if not id.begins_with("ERS_"): continue
		var n: int = w.graph.nodes[id].edges.size()
		if n > 3: return "%s has %d tracks" % [id, n]
		if n == 3 and not w.graph.switches.has(id): return id + " is a fork without points"
	return true

## A way over the track without reversing, with every set of points as it can be set.
static func _reaches(w: RailWorld, from: String, from_dir: int, to: String, to_dir: int) -> bool:
	return not Trial.route(w, from, from_dir, to, to_dir).is_empty()

func test_every_road_is_reached_from_every_line_and_reaches_it():
	var w := world()
	var roads: Array = Frames_roads(w)
	if roads.size() != 7: return "Roads %s" % [roads]
	# Into the station: the east (southbound) main, the Kottayam leg, the yard line from D.
	var entries := {"the east main": ["ERN_ERS_D3", 1], "the Kottayam leg": ["ERS_ERSD_M0", -1], "the yard line": ["ERS_DEPOT_LY_LEAD0", 1]}
	for name: String in entries:
		for road: String in roads:
			if not _reaches(w, entries[name][0], entries[name][1], road, 1): return "%s does not reach %s" % [name, road]
	# Out of it northwards: the west (northbound) main, the leg, the yard line.
	var exits := {"the west main": ["ERN_ERS_U1", -1], "the Kottayam leg": ["ERS_ERSD_M0", 1], "the yard line": ["ERS_DEPOT_LY_LEAD0", -1]}
	for name: String in exits:
		for road: String in roads:
			if not _reaches(w, road, -1, exits[name][0], exits[name][1]): return "%s does not reach %s" % [road, name]
	# The yard line runs from platforms 5 and 6 to D without touching the leg's track.
	for road: String in ["ERS_P6", "ERS_P7"]:
		var way: Array = Trial.route(w, road, -1, "ERS_DEPOT_LY_LEAD0", -1)
		for part: Dictionary in way:
			if str(part.edge).begins_with("ERS_XLA") or str(part.edge) in ["ERS_KLEAD", "ERS_XOVER_L2", "ERS_XOVER_L4"]: return "%s to the yard runs over %s" % [road, part.edge]
	return true

static func Frames_roads(w: RailWorld) -> Array:
	return preload("res://sim/line_frames.gd").by_code(w, "ERS").platform_tracks

## A yard move and a Kottayam-leg move are set at the same time; so are an arrival
## from the north into platforms 2 to 5 and a departure from the through line.
func test_moves_the_real_throat_makes_together_can_be_set_together():
	switches(true)
	var w := Kerala.build(false)
	switches(false)
	var pairs := [[["ERS-N6", "ERS_DEPOT_LY_ROAD_1", "ERS_YARD_Y1"], ["ERS-N2", "ERS_ERSD_M0", "ERS_KLEAD"]],
		[["ERS-N7", "ERS_DEPOT_LY_ROAD_2", "ERS_YARD_Y1"], ["ERS_ERSD_M0-NH", "ERS_P4", "ERS_KLEAD"]],
		[["ERN_ERS_D3-H", "ERS_P2", "ERS_XOVER_L4"], ["ERS-N3", "ERN_ERS_U1", "ERS_XOVER_L3"]],
		[["ERN_ERS_D3-H", "ERS_P3", "ERS_XLU1"], ["ERS-N1", "ERN_ERS_U1", "ERS_XLD0"]]]
	for pair: Array in pairs:
		var set := []
		for move: Array in pair:
			if not w.signals.has(move[0]): return "No signal " + str(move[0])
			var found := {}
			for option: Dictionary in w.route_options(move[0]):
				var edges: Array = option.edges.map(func(p): return str(p.edge))
				if edges.has(move[1]) and edges.has(move[2]): found = option
				elif str(w.signals.get(option.destination, {}).get("edge", "")) == move[1] and edges.has(move[2]): found = option
			if found.is_empty(): return "No route from %s to %s over %s" % move
			var result: Dictionary = w.set_route(move[0], found.destination)
			if not result.ok: return "%s to %s beside %s: %s" % [move[0], move[1], set, result.reason]
			set.append(move[0])
		for id: String in set: w.set_signal(id, false)
	return true

## Platforms, berths and benches are centred on a road's middle: every road's
## middle stays at the station, whatever turnout it begins at.
func test_the_platforms_stay_where_the_station_is():
	var w := world()
	var st: Dictionary = preload("res://sim/line_frames.gd").by_code(w, "ERS")
	for road: String in st.platform_tracks:
		var e: Dictionary = w.graph.edges[road]
		var middle: float = (float(e.chainage_start) + float(e.chainage_end)) * .5
		var want: float = float(st.s) - (10.0 if road == "ERS_P7" else 0.0)
		if absf(middle - want) > .6: return "%s's middle at %.1f, the station at %.1f" % [road, middle, st.s]
		if float(st.platform_details[road].get("platform_width", 0.0)) > 0.0 and Berth.capacity(w, road) < {"ERS_P6": 479.0, "ERS_P7": 460.0}.get(road, 600.0): return "%s holds %.0f m" % [road, Berth.capacity(w, road)]
	# Platforms 5 and 6 as the yards work left them.
	if absf(float(w.graph.edges["ERS_P6"].length) - 911.8) > 1.0 or absf(float(w.graph.edges["ERS_P7"].length) - 893.8) > 1.0: return "PF5/PF6 %.1f, %.1f m" % [w.graph.edges["ERS_P6"].length, w.graph.edges["ERS_P7"].length]
	return true

func test_nothing_laid_turns_at_a_point():
	var w := world()
	var worst := 0.0
	var where := ""
	for k: Dictionary in Kinks.survey(w, .5):
		var ours: bool = str(k.edge).begins_with("ERS_X") or str(k.edge).begins_with("ERS_LADDER_L") or str(k.edge).begins_with("ERS_YARD_") or (str(k.edge).begins_with("ERS_P") and float(k.z) < -500.0) or str(k.edge) == "ERS_KLEAD"
		if not ours: continue
		var limit: float = 1.0 if str(k.group) == "running" else 1.5
		if float(k.degrees) > limit: return "%.2f degrees on %s %s at (%.0f, %.0f)" % [k.degrees, k.edge, k.to, k.x, k.z]
		if float(k.degrees) > worst:
			worst = k.degrees; where = k.edge
	return true

func test_todays_railway_has_no_throat():
	switches(false)
	var w := Kerala.build(true)
	for id: String in ["ERS_XW5", "ERS_LUY", "ERS_YARD_N", "ERS_P1_J"]:
		if w.graph.nodes.has(id): return id + " on today's railway"
	if not w.graph.edges.has("ERS_XOVER_L0") or not w.graph.edges.has("ERS_XOVER_L1") or w.graph.edges.has("ERS_XOVER_L2"): return "Today's two crossovers"
	if w.graph.edges["ERS_P1"].a != "ERS_LD" or w.graph.edges["ERS_P3"].a != "ERS_LD" or w.graph.edges["ERS_P2"].a != "ERS_LU": return "Today's fans"
	return true

## A Kottayam-line train into platform 1 and out of it again, a train for Kottayam
## out of platform 3, and a multiple unit that ends on platform 5 and goes up the
## yard line to D while they run: no SPAD, nobody stuck, each over its own tracks.
func test_kottayam_trains_use_platform_one_and_the_yard_line_is_its_own():
	if not RailWorld.native_core: return "Run with TRAIN_GAME_NATIVE_CORE=1"
	switches(true)
	var w := Kerala.build(false)
	switches(false)
	w.clock_start = 8.0 * 3600.0
	var specs := [["K1", [["KTYM", -1], ["TRTR", -1], ["ERS", 1, "", [1]]], "08:00"],
		["K2", [["ERS", -1, "", [1]], ["TRTR", 1], ["KTYM", 1]], "08:02"],
		["K3", [["ERS", -1, "", [3]], ["TRTR", 1], ["KTYM", 1]], "08:20"],
		["Y1", [["TUVR", -1], ["KUMM", -1], ["ERS", -1, "", [5]]], "08:00"]]
	for i in specs.size():
		if Trial.service(w, specs[i][0], "vb8", specs[i][1], specs[i][2], 60.0, i > 0) == null: return "No service " + str(specs[i][0])
	var r := Trial.audit(w, 2.5 * 3600.0, .5)
	if not r.events.is_empty(): return "Events: " + str(r.events.slice(0, 3))
	if r.finished.size() != r.trains or r.stabled.size() != r.trains: return "Finished %s, stabled %s of %d by %s; longest waits %s" % [r.finished, r.stabled, r.trains, r.clock, r.longest]
	if not r.overspeed.is_empty(): return "Overspeed: " + str(r.overspeed.slice(0, 3))
	var must := {K1 = ["ERS_KLEAD", "ERS_XOVER_L1", "ERS_XOVER_L0", "ERS_P1"], K2 = ["ERS_P1", "ERS_XOVER_L0", "ERS_XOVER_L1", "ERS_KLEAD"],
		K3 = ["ERS_P4", "ERS_LADDER_LU0", "ERS_KLEAD"], Y1 = ["ERS_P6", "ERS_YARD_Y1", "ERS_DEPOT_LY_LEAD0"]}
	for id: String in must:
		for e: String in must[id]:
			if not r.edges[id].has(e): return "%s never ran over %s (%s)" % [id, e, r.edges[id].keys().filter(func(x): return str(x).begins_with("ERS_"))]
	for e: String in r.edges["Y1"]:
		if e.begins_with("ERS_XLA") or e == "ERS_KLEAD" or e == "ERS_XOVER_L2": return "The yard move ran over " + e
	return true

## With the shunting move switched off (Kerala.shunt_moves = false; it is on by
## default): locomotive-hauled rakes that end at Ernakulam Jn from the north have a home
## as before the yards (the yard at D by the yard line, or the south fan), and one that
## starts northbound comes out to its platform in time. Nothing runs empty to another station.
func test_hauled_rakes_have_a_home_without_the_shunting_move():
	if not RailWorld.native_core: return "Run with TRAIN_GAME_NATIVE_CORE=1"
	switches(true)
	Kerala.shunt_moves = false
	var w := Kerala.build(false)
	Kerala.shunt_moves = Kerala.shunt_moves_default()
	switches(false)
	if w.scenery.has("shunt_yards"): return "A shunting yard is listed with the move off"
	w.clock_start = 8.0 * 3600.0
	var specs := [["E1", "lhb", [["AWY", 1], ["ERN", 1], ["ERS", 1]], "08:00"], ["E2", "icf", [["AWY", 1], ["ERN", 1], ["ERS", 1]], "08:12"],
		["E3", "lhb", [["ERS", -1], ["ERN", -1], ["AWY", -1]], "09:10"], ["K1", "lhb", [["KTYM", -1], ["TRTR", -1], ["ERS", 1]], "08:05"]]
	for i in specs.size():
		if Trial.service(w, specs[i][0], specs[i][1], specs[i][2], specs[i][3], 60.0, i > 0) == null: return "No service " + str(specs[i][0])
	var r := Trial.audit(w, 2.5 * 3600.0, .5)
	if not r.events.is_empty(): return "Events: " + str(r.events.slice(0, 3))
	if r.finished.size() != r.trains or r.stabled.size() != r.trains: return "Finished %s, stabled %s of %d by %s; longest waits %s" % [r.finished, r.stabled, r.trains, r.clock, r.longest]
	for id: String in ["E1", "E2", "K1"]:
		var road: String = str(w.trains[id].depot.get("road", ""))
		if not road.begins_with("ERS_DEPOT_LY_") and not road.begins_with("ERS_DEPOT_RK_"): return "%s stabled on %s" % [id, road]
		for e: String in r.edges[id]:
			if e.begins_with("ERS_DEPOT_CY_"): return "%s ran over %s" % [id, e]
	var tt = w.trains.E3.completed_timetable if w.trains.E3.completed_timetable != null else w.trains.E3.timetable
	if tt.actual_departures[0] < 0 or tt.actual_departures[0] - tt.departure > 240.0: return "E3 left %.0f s late" % (tt.actual_departures[0] - tt.departure)
	return true
