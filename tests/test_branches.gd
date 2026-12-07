extends RefCounted
## The Guruvayur branch (M3) and the Ernakulam chord (M4) on the mapped track
## (docs/guruvayur-line.md, docs/ernakulam-chord.md), behind Kerala.guruvayur_line
## and Kerala.ernakulam_chord: each alone, both, and both with the Palakkad line,
## the Nilambur branch and the Shoranur chord. The switches stay off.
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const Frames := preload("res://sim/line_frames.gd")
const Snapshot := preload("res://sim/world_snapshot.gd")
const Trial := preload("res://sim/trial_services.gd")
const COMBINATIONS := {G = ["guruvayur_line"], E = ["ernakulam_chord"], GE = ["guruvayur_line", "ernakulam_chord"],
	ALL = ["palakkad_line", "nilambur_line", "shoranur_chord", "guruvayur_line", "ernakulam_chord"]}
const GE_SIGNATURE := "a7103499ce3db7cdff57f735ca14eb0bb8fc6a31d7e7a5a17cbeca6bac573c1d"
const ALL_SIGNATURE := "3f943902ddd1cffbceb8df86ede59b4b865051a7a12d78cde3662766453a8073"
## Mapped points (OSM, Geofabrik Southern Zone 1 October 2026; world x, z).
const MAPPED := {
	pnq_turnout = Vector2(-9730.041, -63365.458), pnq_xover_up = Vector2(-9727.515, -63343.283), pnq_xover_down = Vector2(-9700.491, -63208.764),
	guv_nw_join = Vector2(-28060.82, -70325.586), guv_buffer = Vector2(-28092.408, -70368.919), node_AMLR = Vector2(-13750.744, -65800.253),
	c1_turnout = Vector2(-794.907, -1883.652), c2_turnout = Vector2(-755.059, -1687.551), xover_east = Vector2(-782.491, -1820.431),
	xover_west = Vector2(-800.498, -1886.494), leg_turnout = Vector2(-617.243, -1049.411), node_ERSD = Vector2(738.733, -1476.469),
	x664_up = Vector2(135.901, -1561.909), x664_leg = Vector2(48.267, -1555.184), x670_up = Vector2(195.71, -1554.679), x670_down = Vector2(287.353, -1548.492)}
## Ernakulam Jn's roads as mapped (station_overrides/ERS.json): road -> [lateral, platform number (0 none)].
const ERS_ROADS := {1: [0.0, 1], 2: [-14.1, 2], 3: [-8.5, 0], 4: [-30.3, 3], 5: [-34.7, 4], 6: [-48.7, 5], 7: [-66.1, 6]}
static var _worlds := {}
static var _errors := {}

class Errors extends Logger:
	var count := 0
	var first := ""
	func _log_error(function: String, file: String, line: int, code: String, rationale: String, editor_notify: bool, error_type: int, script_backtraces: Array[ScriptBacktrace]) -> void:
		if error_type == ERROR_TYPE_WARNING: return
		count += 1
		if first.is_empty(): first = "%s %s:%d %s" % [rationale if not rationale.is_empty() else code, file, line, function]
	func _log_message(_message: String, _error: bool) -> void:
		pass

static func switches(names: Array) -> void:
	Kerala.palakkad_line = "palakkad_line" in names
	Kerala.nilambur_line = "nilambur_line" in names
	Kerala.shoranur_chord = "shoranur_chord" in names
	Kerala.guruvayur_line = "guruvayur_line" in names
	Kerala.ernakulam_chord = "ernakulam_chord" in names

## The railway of a combination (boundary portals), built once; the switches are
## off again afterwards. "" is today's railway.
static func world(key: String) -> RailWorld:
	if not _worlds.has(key):
		var errors := Errors.new()
		OS.add_logger(errors)
		switches(COMBINATIONS.get(key, []))
		_worlds[key] = Kerala.build(true)
		switches([])
		OS.remove_logger(errors)
		_errors[key] = "" if errors.count == 0 else "%d errors, first: %s" % [errors.count, errors.first]
	return _worlds[key]

static func _at(w: RailWorld, node: String) -> Vector2:
	var p: Vector3 = w.graph.nodes[node].pos
	return Vector2(p.x, p.z)

func test_switches_are_off_by_default():
	for name in ["guruvayur_line", "ernakulam_chord"]:
		if Kerala.switch_on(name): return name + " is on"
	return true

func test_every_combination_builds():
	var expect := {G = ["kottayam", "guruvayur"], E = ["kottayam", "ernakulam_chord", "ernakulam_chord_up"],
		GE = ["kottayam", "guruvayur", "ernakulam_chord", "ernakulam_chord_up"],
		ALL = ["kottayam", "palakkad", "nilambur", "guruvayur", "shoranur_chord", "ernakulam_chord", "ernakulam_chord_up"]}
	for key in COMBINATIONS:
		var w := world(key)
		if not _errors[key].is_empty(): return key + ": " + _errors[key]
		var ids: Array = w.scenery.lines.map(func(l): return l.id)
		if ids != expect[key]: return "%s lines %s" % [key, ids]
	return true

## The Guruvayur branch as mapped: the turnout on the Up (west) line, the
## crossover to the Down line, Punkunnam a through halt, Amala Nagar a halt
## without a loop, Guruvayur's three roads, its fan and buffers where mapped.
func test_guruvayur_positions_are_the_mapped_ones():
	var w := world("G")
	var checks := [["PNQ_GJ", MAPPED.pnq_turnout, 0.5], ["PNQ_GX0", MAPPED.pnq_xover_up, 3.5], ["GUV_RD", MAPPED.guv_nw_join, 1.5], ["GUV_BUFFER_D", MAPPED.guv_buffer, 1.5]]
	for c in checks:
		var d: float = _at(w, c[0]).distance_to(c[1])
		if d > c[2]: return "%s %.2f m from the mapped point" % [c[0], d]
	if absf(float(w.graph.nodes.PNQ_GJ.chainage) + 75955.4) > .5 or w.graph.nodes.PNQ_GJ.lateral != 0.0: return "Turnout not on the Up line at -75955.4"
	# The crossover's Down end stands 15 m clear of Punkunnam's road end, 32 m
	# north of the mapped one (docs/guruvayur-line.md).
	var down_end: float = _at(w, "PNQ_GX1").distance_to(MAPPED.pnq_xover_down)
	if down_end < 28.0 or down_end > 37.0: return "Crossover Down end %.1f m from the mapped one" % down_end
	var pnq := Frames.by_code(w, "PNQ")
	if not pnq.through_halt or pnq.platform_tracks.size() != 2: return "Punkunnam is not the through halt it is"
	var amlr := Frames.by_code(w, "AMLR")
	if not amlr.through_halt or amlr.platform_tracks.size() != 1 or amlr.get("class", "") != "halt": return "Amala Nagar is not a halt without a loop"
	if Vector2(amlr.origin.x, amlr.origin.z).distance_to(MAPPED.node_AMLR) > 15.0: return "Amala Nagar %.1f m from its node" % Vector2(amlr.origin.x, amlr.origin.z).distance_to(MAPPED.node_AMLR)
	var guv := Frames.by_code(w, "GUV")
	if guv.platform_tracks.size() != 3 or not guv.get("stable_in_place", false): return "Guruvayur roads %s" % [guv.platform_tracks]
	if w.graph.edges.has("GUV_DEPOT_RD_ROAD1") or w.graph.edges.has("GUV_DEPOT_LM_ROAD1"): return "A reconstructed stabling fan at Guruvayur"
	# Controlled signals into the junction from every side.
	for sid in ["MGK_PNQ_D5-H", "MGK_PNQ_U7-H", "PNQ_AMLR_M0-NH"]:
		if not w.signals.has(sid) or w.is_automatic(sid): return sid + " is not a controlled signal"
	return true

## The chord and the Kottayam line's north end as mapped.
func test_ernakulam_positions_are_the_mapped_ones():
	var w := world("E")
	# Chainage on the coast axis exactly; the game's tracks lie about 5 m east of
	# the mapped ones here (its coast axis), Ernakulam Jn's east road 6 m.
	# With the chord the coast axis north of Ernakulam Jn is the mapped Up main (its
	# chainage scaled 0.4 % there), so C's turnouts and crossover are where mapped.
	var checks := [["ERS_C1J", -909.2, MAPPED.c1_turnout, 1.0], ["ERS_C2J", -708.2, MAPPED.c2_turnout, 1.5], ["ERS_C2X0", -844.4, MAPPED.xover_east, 1.5],
		["ERS_C2X1", -913.1, MAPPED.xover_west, 1.0], ["ERS_KJ", -53.1, MAPPED.leg_turnout, 0.5]]
	for c in checks:
		if absf(float(w.graph.nodes[c[0]].chainage) - c[1]) > .5: return "%s at %.1f, mapped %.1f" % [c[0], w.graph.nodes[c[0]].chainage, c[1]]
		var d: float = _at(w, c[0]).distance_to(c[2])
		if d > c[3]: return "%s %.2f m from the mapped point" % [c[0], d]
	var ersd := Frames.by_code(w, "ERSD")
	if ersd.is_empty() or ersd.passenger_open or not ersd.get("cabin", false) or ersd.get("line", "") != "kottayam": return "D cabin"
	# D cabin at its mapped node (the node is in the yard, 68 m south of the line).
	var dk := Vector2(ersd.origin.x, ersd.origin.z).distance_to(MAPPED.node_ERSD)
	if dk < 60.0 or dk > 75.0: return "D cabin %.1f m from its node" % dk
	# The Kottayam line beyond the re-laid end is today's line, 312.7 m nearer.
	var today := world("")
	for code in ["TRTR", "KTYM", "MVLK"]:
		var a := Frames.by_code(today, code); var b := Frames.by_code(w, code)
		if absf(float(b.s) - float(a.s) + 312.662) > .05 or b.origin.distance_to(a.origin) > .05: return "%s moved: %.3f m along, %.3f m in space" % [code, float(b.s) - float(a.s), b.origin.distance_to(a.origin)]
	# The leg is single and Ernakulam's reconstructed north stabling fans (east: across
	# the chord; west: on the real main line) are gone.
	if not w.single_line_sections.has("ERS_ERSD_M0") or w.graph.edges.has("ERS_DEPOT_LU_ROAD1") or w.graph.edges.has("ERS_DEPOT_LD_ROAD1"): return "Leg or north fans"
	for sid in ["ERN_ERS_D0-H", "ERN_ERS_U1-H", "ERSC_ERSD_U_M0-NH"]:
		if not w.signals.has(sid) or w.is_automatic(sid): return sid + " is not a controlled signal"
	return true

## Mapped points (world x, z) of the main line north of Ernakulam Jn (OSM ways
## 743768356 west/Up and 747371312 east/Down), abreast coast -1,000 .. -3,300, and
## how far today's coast axis is from the Up main there.
const NORTH_MAIN := [[Vector2(-818.73, -1974.74), Vector2(-813.97, -1975.7), 5.3], [Vector2(-975.96, -2759.14), Vector2(-971.26, -2760.09), 4.7],
	[Vector2(-1192.58, -3306.27), Vector2(-1187.58, -3308.47), 90.5], [Vector2(-1366.11, -3513.1), Vector2(-1362.6, -3516.1), 125.1],
	[Vector2(-1553.4, -3731.61), Vector2(-1549.93, -3735.29), 104.2], [Vector2(-1744.16, -3978.03), Vector2(-1740.22, -3981.31), 68.6]]
## Mapped points of Ernakulam Jn's yard line (640487681, at 5/15/25/35 % of it from
## D) and of the four D yard roads the game builds (49015814 at 85 %, 640533716,
## 640533722, 640487692 at half way), with the tolerance (m).
const YARD_LINE := [[Vector2(22.69, -1546.84), 2.0], [Vector2(-264.13, -1463.13), 1.0], [Vector2(-541.8, -1369.61), 1.0], [Vector2(-601.15, -1287.43), 1.0],
	[Vector2(-623.20, -1219.58), 1.0], [Vector2(-627.66, -1187.48), 1.0], [Vector2(-622.92, -1105.91), 1.0], [Vector2(-564.12, -852.63), 1.0], [Vector2(-518.02, -732.09), 1.0]]
## The Kottayam leg's mapped track near Ernakulam Jn (way 640487672): the leg leaves its own track since the mapped north throat.
const LEG_LINE := [Vector2(-617.24, -1049.41), Vector2(-634.52, -1143.89), Vector2(-632.33, -1204.62), Vector2(-607.69, -1289.92), Vector2(-560.97, -1359.22), Vector2(-493.65, -1415.70)]
const YARD_ROADS := [Vector2(452.71, -1512.16), Vector2(793.82, -1478.55), Vector2(827.6, -1486.62), Vector2(891.47, -1493.29)]

## Nearest distance (plan) from p to any of `edges`' polylines.
static func _nearest(w: RailWorld, p: Vector2, edges: Array) -> float:
	var best := INF
	for id: String in edges:
		var pts: PackedVector3Array = w.graph.edges[id].points
		for k in pts.size() - 1:
			var a := Vector2(pts[k].x, pts[k].z); var b := Vector2(pts[k + 1].x, pts[k + 1].z)
			best = minf(best, p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b)))
	return best

## The main line north of Ernakulam Jn on the mapped track (the Up line on the west
## main, the Down line on the east main), where the game's curve round its west
## stabling fan was up to 125 m off; Ernakulam Town on it; Idappally and beyond
## where they were, in chainage and in space.
func test_main_line_north_of_ernakulam_is_the_mapped_one():
	var w := world("E")
	var today := world("")
	var running: Array = w.graph.edges.keys().filter(func(id): return "_DEPOT_" not in id and (id.begins_with("ERN_ERS_") or id.begins_with("IPL_ERN_") or id.begins_with("ERN_P")))
	var old_running: Array = today.graph.edges.keys().filter(func(id): return "_DEPOT_" not in id and (id.begins_with("ERN_ERS_") or id.begins_with("IPL_ERN_") or id.begins_with("ERN_P")))
	for row: Array in NORTH_MAIN:
		for k in 2:
			var d := _nearest(w, row[k], running)
			if d > 1.3: return "%s main %.2f m from the mapped track at %s" % ["Up" if k == 0 else "Down", d, row[k]]
		var before := _nearest(today, row[0], old_running)
		if absf(before - float(row[2])) > 1.5 and before > 1.5: return "Today's Up main %.1f m from %s (expected %.1f)" % [before, row[0], row[2]]
	for code in ["IPL", "KLMR", "AWY", "ERS"]:
		var a := Frames.by_code(today, code); var b := Frames.by_code(w, code)
		if float(a.s) != float(b.s) or a.origin.distance_to(b.origin) > .01: return "%s moved: %.3f m along, %.3f m in space" % [code, float(b.s) - float(a.s), b.origin.distance_to(a.origin)]
	return true

## Ernakulam Jn's yard (docs/ernakulam-chord.md, "The yard"): the yard line from a
## turnout on the leg's lead along the leg to D and four roads of the marshalling
## yard there, on the mapped tracks; stabling with exit signals; the reconstructed
## north fans gone, the south (Kottayam line) fan kept.
func test_the_yard_at_ernakulam_is_the_mapped_one():
	var w := world("E")
	var roads: Array = w.depots.keys().filter(func(r): return r.begins_with("ERS_DEPOT_LY_ROAD_"))
	if roads.size() != 4: return "Yard roads %s" % [roads]
	for r: String in roads:
		if not w.depots[r].get("mapped", false) or int(w.depots[r].direction) != -1 or not w.signals.has(r + "-X"): return "Yard road " + r
		if preload("res://sim/berth_clearance.gd").capacity(w, r, false) < 460.0: return "%s holds only %.0f m" % [r, preload("res://sim/berth_clearance.gd").capacity(w, r, false)]
	for p: Vector2 in YARD_ROADS:
		var d := _nearest(w, p, roads)
		if d > 1.0: return "No yard road within 1 m of %s (%.2f m)" % [p, d]
	# The yard line is its own track from platform 5's road through the throat to D (tests/test_ernakulam_throat.gd).
	var lead: Array = ["ERS_DEPOT_LY_LEAD0", "ERS_YARD_Y0", "ERS_YARD_Y1", "ERS_YARD_Y2", "ERS_YARD_Y3", "ERS_YARD_Y4"]
	for row: Array in YARD_LINE:
		var d := _nearest(w, row[0], lead)
		if d > float(row[1]): return "Yard line %.2f m from the mapped one at %s" % [d, row[0]]
	for p: Vector2 in LEG_LINE:
		var d := _nearest(w, p, ["ERS_KLEAD", "ERS_ERSD_M0"])
		if d > 1.5: return "The leg is %.2f m from the mapped one at %s" % [d, p]
	# It hangs from its own node in the throat, beyond the crossover to the leg's track; nothing of it on the leg.
	if w.graph.edges["ERS_DEPOT_LY_LEAD0"].b != "ERS_YARD_N" or w.graph.nodes.has("ERS_DEPOT_LY_J"): return "Yard line's end %s" % [w.graph.edges["ERS_DEPOT_LY_LEAD0"].b]
	var sw: Dictionary = w.graph.switches.get("ERS_XY2", {})
	if sw.is_empty() or sw.trunk != "ERS_YARD_Y0" or sw.normal != "ERS_YARD_Y1" or sw.reverse != "ERS_XOVER_L2": return "Yard crossover %s" % [sw]
	if w.graph.edges.has("ERS_DEPOT_LD_ROAD1") or not w.graph.edges.has("ERS_DEPOT_RK_ROAD1"): return "Reconstructed fans"
	if w.scenery.get("turn_yards", {}).get("ERS", []) != roads: return "Turn yards %s" % [w.scenery.get("turn_yards", {})]
	if world("").scenery.has("turn_yards"): return "A turn yard with the switches off"
	return true

## Trains that end at Ernakulam Jn stable in its yard: one from the north and one
## off the Kottayam leg (both change ends at their platform and run back out to the
## yard), one from the south (straight on); a service that starts there later comes
## out of the yard to its platform.
func test_terminating_trains_at_ernakulam_use_the_yard():
	if not RailWorld.native_core: return "Run with TRAIN_GAME_NATIVE_CORE=1"
	switches(COMBINATIONS.E)
	var w := Kerala.build(false)
	switches([])
	w.clock_start = 8.0 * 3600.0
	w.dispatcher().rules.depot_starts = true
	var specs := [["Y1", [["AWY", 1], ["ERN", 1], ["ERS", 1, "", [2]]], "08:00", false], ["Y2", [["KTYM", -1], ["TRTR", -1], ["ERS", 1, "", [4]]], "08:05", true],
		["Y3", [["KUMM", -1], ["ERS", -1]], "08:10", true], ["Y4", [["ERS", 1], ["KUMM", 1]], "09:40", true]]
	for s: Array in specs:
		if Trial.service(w, s[0], "vb8", s[1], s[2], 60.0, s[3]) == null: return "No service " + s[0]
	var r := Trial.audit(w, 3.0 * 3600.0, .5)
	if not r.events.is_empty(): return "Events: " + str(r.events.slice(0, 3))
	if r.stabled.size() != r.trains: return "Stabled %s of %d by %s; longest waits %s" % [r.stabled, r.trains, r.clock, r.longest]
	for id in ["Y1", "Y2", "Y3"]:
		var road: String = str(w.trains[id].depot.get("road", ""))
		if not road.begins_with("ERS_DEPOT_LY_ROAD_"): return "%s stabled on %s" % [id, road]
		if not r.edges[id].has("ERS_DEPOT_LY_LEAD0"): return id + " never ran on the yard line"
	if not r.edges.Y4.keys().any(func(e): return str(e).begins_with("ERS_DEPOT_LY_ROAD_")): return "Y4 did not come out of the yard: " + str(r.edges.Y4.keys().slice(0, 6))
	return true

## D cabin's west end as mapped: the leg joins the Up track through crossover
## 640487664, crossover 640487670 takes the Up track to the Down just east of where
## the tracks meet (both within 1.5 m of their mapped ends); the cabin's roads begin
## beyond it. Ernakulam Jn's roads at their mapped laterals with the real platform
## numbers (today's are 8 m apart).
func test_d_cabin_and_ernakulam_roads_are_the_mapped_ones():
	var w := world("E")
	for c in [["ERSD_X664", MAPPED.x664_up], ["ERSD_LM", MAPPED.x664_leg], ["ERSD_X670U", MAPPED.x670_up], ["ERSD_X670D", MAPPED.x670_down]]:
		var d: float = _at(w, c[0]).distance_to(c[1])
		if d > 1.5: return "%s %.2f m from the mapped point" % [c[0], d]
	for e in ["ERSD_LJOIN", "ERSD_XOVER_C"]:
		if not w.graph.edges.has(e): return "No " + e
	for n in ["ERSD_X664", "ERSD_X670U", "ERSD_X670D"]:
		if not w.graph.switches.has(n): return n + " is not a switch"
	if w.graph.edges.has("ERSD_LLEAD_U"): return "The leg still runs into D cabin's fan"
	if float(w.graph.nodes.ERSD_LU.chainage) < float(w.graph.nodes.ERSD_X670D.chainage) + 20.0: return "D cabin's roads begin before the crossover"
	var ers := Frames.by_code(w, "ERS")
	for road: int in ERS_ROADS:
		var detail: Dictionary = ers.platform_details.get("ERS_P%d" % road, {})
		if detail.is_empty() or absf(float(detail.offset) - float(ERS_ROADS[road][0])) > .05: return "ERS road %d %s" % [road, detail]
		var pf: int = ERS_ROADS[road][1]
		if (pf == 0) != (float(detail.platform_width) <= 0.0) or (pf > 0 and Array(detail.get("platform_numbers", [])).map(func(v): return int(v)) != [pf]): return "ERS road %d platform %s" % [road, detail]
	if Frames.by_code(world(""), "ERS").platform_tracks.size() != 6: return "Today's Ernakulam Jn changed"
	return true

func _route(w: RailWorld, a: Array, b: Array) -> Array:
	return Trial.route(w, a[0], a[1], b[0], b[1])

func test_routes_over_the_branch_and_the_chord():
	var w := world("GE")
	var road := func(code: String, lane: String) -> String: return Trial.road(w, code, lane)
	var cases := {
		"TCR-GUV": [[road.call("TCR", "U"), -1], ["GUV_P1", 1], ["PNQ_GLEAD", "AMLR_P1"]],
		"GUV-TCR": [["GUV_P1", -1], [road.call("TCR", "D"), 1], ["PNQ_GLEAD", "PNQ_GXOVER"]],
		"AWY-chord-KTYM": [[road.call("AWY", "D"), 1], [road.call("KTYM", "D"), 1], ["ERS_C1LEAD", "ERSC_ERSD_D_M0", "ERSD_CDLEAD"]],
		"KTYM-chord-AWY": [[road.call("KTYM", "U"), -1], [road.call("AWY", "U"), -1], ["ERSD_CULEAD", "ERSC_ERSD_U_M0", "ERS_C2XOVER"]],
		"ERS-KTYM": [["ERS_P2", -1], [road.call("KTYM", "D"), 1], ["ERS_KLEAD", "ERS_ERSD_M0"]],
		"KTYM-ERS": [[road.call("KTYM", "U"), -1], ["ERS_P2", 1], ["ERS_ERSD_M0", "ERS_KLEAD"]]}
	var ers := Frames.by_code(w, "ERS")
	for name in cases:
		var c: Array = cases[name]
		var path := _route(w, c[0], c[1])
		if path.is_empty(): return "No route " + name
		for e in c[2]:
			if not path.any(func(p): return p.edge == e): return "%s does not run over %s" % [name, e]
		if "chord" in name:
			for p in path:
				var e: String = p.edge
				if e in ers.platform_tracks or e.begins_with("ERS_X") or e.begins_with("ERS_K") or e.begins_with("ERS_LADDER"): return "%s touches Ernakulam Jn at %s" % [name, e]
	return true

func test_frames_agree_across_the_new_axes():
	if not preload("res://sim/native_core.gd").available(): return "The native core is not built"
	var w := world("ALL")
	var frames: Array = Frames.of(w)
	var slots: Array = frames.map(func(f): return int(f.slot))
	if slots != [1, 2, 3, 4, 5, 6, 7, 8, 9, 10]: return "Frame slots " + str(slots)
	var rng := RandomNumberGenerator.new(); rng.seed = 2027
	var sample := func(k: int) -> float:
		if k == 0: return rng.randf_range(-190000.0, 277000.0)
		var f := Frames.frame_of_slot(frames, k)
		return float(f.base) + rng.randf_range(0.0, float(f.length))
	var all := [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10]
	for i in 4000:
		var x: float = sample.call(all[rng.randi_range(0, all.size() - 1)]); var from: float = sample.call(all[rng.randi_range(0, all.size() - 1)])
		for d in [1, -1]:
			if Frames.sense(frames, from, x, Frames.sense(frames, x, from, d)) != d: return "sense round trip %f %f" % [x, from]
	var track = ClassDB.instantiate("RailTrack")
	var xs := PackedFloat64Array(); var rows := PackedFloat64Array(); var offsets := PackedInt32Array([0])
	for i in 400:
		var x: float = sample.call(all[rng.randi_range(0, all.size() - 1)])
		xs.append(x); rows.append_array(PackedFloat64Array([x, x, 1.0, 200.0, 0.0, 30.0, .5, -1.0])); offsets.append(0)
	track.set_arrivals(rows, offsets, PackedFloat64Array(), PackedFloat64Array(), Frames.packed(frames))
	for j in 60:
		var from: float = sample.call(all[rng.randi_range(0, all.size() - 1)])
		var out: PackedFloat64Array = track.arrivals(from, from)
		for i in xs.size():
			if out[xs.size() + i] != Frames.seen(frames, xs[i], from): return "native %f against %f (x %f from %f)" % [out[xs.size() + i], Frames.seen(frames, xs[i], from), xs[i], from]
	# Seen from Thrissur, Guruvayur lies ahead to the north (against the coast
	# chainage, the branch leaving Punkunnam's north side); D cabin seen from
	# Aluva lies ahead to the south, beyond the chord or the Kottayam junction.
	var tcr: float = Frames.by_code(w, "TCR").s
	var guv: float = Frames.seen(frames, Frames.by_code(w, "GUV").s, tcr)
	if not (guv < tcr - 20000.0 and guv > tcr - 26000.0): return "Seen from TCR: GUV %.0f" % (guv - tcr)
	var awy: float = Frames.by_code(w, "AWY").s
	var ersd: float = Frames.seen(frames, Frames.by_code(w, "ERSD").s, awy)
	if not (ersd > awy + 15000.0 and ersd < awy + 21000.0): return "Seen from AWY: ERSD %.0f" % (ersd - awy)
	return true

## The new tracks keep apart (centres at least 4 m) except where they are joined (within three edges:
## a turnout cut into a junction's lead, the Ernakulam yard's, adds one).
func test_no_tracks_overlap_at_the_junctions():
	var w := world("ALL")
	# Each single line is its own group (the branch, named at a halt, once joined the
	# Nilambur branch's group before it in the list).
	if w.single_line_sections.get("PNQ_AMLR_M0", "") != "PNQ_single" or w.single_line_sections.get("AMLR_GUV_M0", "") != "PNQ_single": return "Guruvayur single-line group %s" % w.single_line_sections.get("PNQ_AMLR_M0", "")
	for place in ["PNQ_GJ", "ERS_C2X0", "ERSD_LD", "GUV_LD"]:
		var p: Vector3 = w.graph.nodes[place].pos
		var result = _overlaps(w, Vector2(p.x, p.z), 3500.0)
		if result is String: return place + ": " + result
	return true

func _overlaps(w: RailWorld, centre: Vector2, radius: float):
	var cell := 8.0
	var bins := {}
	for id: String in w.graph.edges:
		var pts: PackedVector3Array = w.graph.edges[id].points
		if Vector2(pts[0].x, pts[0].z).distance_to(centre) > radius and Vector2(pts[-1].x, pts[-1].z).distance_to(centre) > radius: continue
		for k in pts.size():
			var key := Vector2i(floori(pts[k].x / cell), floori(pts[k].z / cell))
			if not bins.has(key): bins[key] = []
			bins[key].append([id, pts[k]])
	var near := {}
	var worst := {}
	for key: Vector2i in bins:
		for dx in [-1, 0, 1]:
			for dz in [-1, 0, 1]:
				var other: Vector2i = key + Vector2i(dx, dz)
				if not bins.has(other): continue
				for a in bins[key]:
					for b in bins[other]:
						if a[0] >= b[0]: continue
						if Vector2(a[1].x - b[1].x, a[1].z - b[1].z).length() >= 4.0: continue
						var pair: String = a[0] + "|" + b[0]
						if near.has(pair): continue
						if _joined(w, a[0], b[0], 3): near[pair] = true; continue
						worst[pair] = minf(worst.get(pair, INF), Vector2(a[1].x - b[1].x, a[1].z - b[1].z).length())
	if worst.is_empty(): return true
	var keys: Array = worst.keys(); keys.sort_custom(func(p, q): return worst[p] < worst[q])
	return "%d pairs closer than 4 m, e.g. %s" % [worst.size(), ", ".join(keys.slice(0, 4).map(func(p): return "%s %.1f m" % [p, worst[p]]))]

func _joined(w: RailWorld, a: String, b: String, hops: int) -> bool:
	var frontier := {a: true}
	for i in hops:
		var next := {}
		for e: String in frontier:
			for n in [w.graph.edges[e].a, w.graph.edges[e].b]:
				for other: String in w.graph.nodes[n].edges:
					if other == b: return true
					next[other] = true
		frontier = next
	return false

## Trains on both under the dispatcher: Thrissur and Ernakulam to Guruvayur and
## back, the north to Kottayam by the chord and back, Ernakulam Jn to Kottayam
## and back over the leg. No SPAD, no collision, nobody stuck.
func test_trains_run_over_the_branch_and_the_chord():
	if not RailWorld.native_core: return "Run with TRAIN_GAME_NATIVE_CORE=1"
	switches(COMBINATIONS.GE)
	var w := Kerala.build(false)
	switches([])
	w.clock_start = 8.0 * 3600.0
	var specs := [["G1", [["TCR", -1], ["PNQ", -1], ["AMLR", 1], ["GUV", 1]], "08:00"], ["G2", [["GUV", -1], ["PNQ", 1], ["TCR", 1]], "08:05"],
		["G3", [["ERS", -1], ["TCR", -1], ["GUV", 1]], "08:20"], ["E1", [["AWY", 1], ["ERN", 1], ["TRTR", 1], ["KTYM", 1]], "08:00"],
		["E2", [["KTYM", -1], ["TRTR", -1], ["ERN", -1], ["AWY", -1]], "08:02"], ["E3", [["ERS", -1], ["TRTR", 1], ["KTYM", 1]], "08:10"],
		["E4", [["KTYM", -1], ["TRTR", -1], ["ERS", 1]], "08:15"]]
	for i in specs.size():
		if Trial.service(w, specs[i][0], "vb8", specs[i][1], specs[i][2], 60.0, i > 0) == null: return "No service " + specs[i][0]
	var r := Trial.audit(w, 3.0 * 3600.0, .5)
	if not r.events.is_empty(): return "Events: " + str(r.events.slice(0, 3))
	if r.finished.size() != r.trains or r.stabled.size() != r.trains: return "Finished %s, stabled %s of %d by %s; longest waits %s" % [r.finished, r.stabled, r.trains, r.clock, r.longest]
	if not r.overspeed.is_empty(): return "Overspeed: " + str(r.overspeed.slice(0, 3))
	var must := {G1 = "PNQ_GLEAD", G2 = "PNQ_GXOVER", G3 = "PNQ_GLEAD", E1 = "ERSC_ERSD_D_M0", E2 = "ERSC_ERSD_U_M0", E3 = "ERS_ERSD_M0", E4 = "ERS_KLEAD"}
	for id in must:
		if not r.edges[id].has(must[id]): return "%s never ran over %s" % [id, must[id]]
	for id in ["E1", "E2"]:
		for e: String in r.edges[id]:
			if e.begins_with("ERS_P") or e.begins_with("ERS_X") or e.begins_with("ERS_K"): return "%s ran through Ernakulam Jn (%s)" % [id, e]
	return true

func test_the_railway_signatures_are_pinned():
	var ge := Snapshot.signature(world("GE"))
	if ge != GE_SIGNATURE: return "Guruvayur + chord signature " + ge
	var all := Snapshot.signature(world("ALL"))
	if all != ALL_SIGNATURE: return "All-on signature " + all
	return true
