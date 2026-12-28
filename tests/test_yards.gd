extends RefCounted
## Yards worked by a shunting move that reverses in a headshunt (docs/yards.md,
## sim/shunt.gd): Ernakulam Jn's coaching yard (with the Ernakulam chord) and
## Shoranur Jn's yard roads (with the Palakkad line). Layout pinned to the mapped
## track (OSM, Geofabrik Southern Zone 1 October 2026; data/routes/kerala_coast/
## yards/*.json made by tools/maps/yards.py), the move in and out, a conflicting
## arrival, and the native driver against the script's.
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const Frames := preload("res://sim/line_frames.gd")
const Berth := preload("res://sim/berth_clearance.gd")
const Shunt := preload("res://sim/shunt.gd")
const Trial := preload("res://sim/trial_services.gd")
const Snapshot := preload("res://sim/world_snapshot.gd")
const Branches := preload("res://tests/test_branches.gd")
const ALL := ["palakkad_line", "nilambur_line", "shoranur_chord", "guruvayur_line", "ernakulam_chord"]
## Mapped points on each way (world x, z); Shoranur's yard roads moved 5.8 m with
## the station (station_overrides/SRR.json).
const PIT_A := [Vector2(-478.97, -593.26), Vector2(-453.09, -470.98), Vector2(-427.82, -348.57), Vector2(-401.44, -226.40)] # 640552570
const PIT_B := [Vector2(-450.90, -484.74), Vector2(-433.19, -401.61), Vector2(-414.43, -313.59), Vector2(-395.68, -225.56)] # 285881579
const ERS_NECK_END := Vector2(-238.83, 811.09) # 640487681's dead end
const SRR_ROADS := [[Vector2(-3201.97, -87653.19), Vector2(-3039.58, -87607.62), Vector2(-2872.76, -87577.06), Vector2(-2700.47, -87549.00)], # 373560594
	[Vector2(-3184.33, -87640.00), Vector2(-3054.78, -87605.33), Vector2(-2917.63, -87579.48), Vector2(-2779.76, -87556.77)], # 514576191
	[Vector2(-3184.63, -87633.89), Vector2(-3078.87, -87606.38), Vector2(-2971.91, -87582.63), Vector2(-2858.56, -87564.11)]] # 514576201
const SRR_NECK := [Vector2(-1992.05, -87112.03), Vector2(-2025.83, -87252.52), Vector2(-2098.17, -87377.15), Vector2(-2209.79, -87468.99)] # 827738580
static var _worlds := {}

## (The shunting move is on by default, `Kerala.shunt_moves`, unless TRAIN_GAME_SHUNT_MOVES=0:
## on for these cases' railways, off when `moves` is false; back to the default after.)
static func _switches(names: Array, moves: bool = true) -> void:
	Branches.switches(names)
	Kerala.shunt_moves = moves if not names.is_empty() else Kerala.shunt_moves_default()

static func _world(key: String) -> RailWorld:
	if not _worlds.has(key):
		_switches(ALL if key == "ALL" else ([] if key.is_empty() else [key]))
		_worlds[key] = Kerala.build(true)
		_switches([])
	return _worlds[key]

static func _fresh(names: Array) -> RailWorld:
	_switches(names)
	var w := Kerala.build(false)
	_switches([])
	w.dispatcher().rules.depot_starts = true
	return w

static func _nearest(w: RailWorld, p: Vector2, edges: Array) -> float:
	var best := INF
	for id: String in edges:
		var e: Dictionary = w.graph.edges[id]
		var s := 0.0
		while s <= float(e.length):
			var q: Vector3 = w.graph.position(id, s)
			best = minf(best, Vector2(q.x, q.z).distance_to(p))
			s += 1.0
	return best

static func _reach(w: RailWorld, from: String, dir: int, to: String, to_dir: int) -> bool:
	return not Trial.route(w, from, dir, to, to_dir).is_empty()

func test_no_yard_on_todays_railway():
	var w := _world("")
	if w.scenery.has("shunt_yards"): return "A shunting yard with the switches off"
	for id: String in w.graph.edges:
		if "_DEPOT_CY_" in id or "_DEPOT_SY_" in id or "TANDEM" in id: return "Yard track with the switches off: " + id
	for road: String in w.depots:
		if w.depots[road].get("shunt", false): return "Yard road with the switches off: " + road
	if Frames.by_code(w, "SRR").platform_tracks.size() != 7 or Frames.by_code(w, "ERS").platform_tracks.size() != 6: return "Today's stations changed"
	# Shoranur's yard needs the real single east end: not with the Nilambur branch alone.
	var n := _world("nilambur_line")
	if n.scenery.has("shunt_yards") or Frames.by_code(n, "SRR").platform_tracks.size() != 10: return "Shoranur's yard without the Palakkad line"
	return true

## Ernakulam Jn's coaching yard: two pit lines between PF5 and PF6 on their mapped
## lines, the tandem turnout at PF5/PF6's south end, the headshunt beside the
## Alappuzha line; the east side's ladder at the yard line's pitch.
func test_ernakulam_coaching_yard_is_the_mapped_one():
	var w := _world("ernakulam_chord")
	var yard: Dictionary = w.scenery.get("shunt_yards", {}).get("ERS", {})
	if yard.is_empty() or yard.roads != ["ERS_DEPOT_CY_ROAD_1", "ERS_DEPOT_CY_ROAD_2"] or yard.neck != "ERS_DEPOT_CY_NECK" or yard.stock != "hauled": return "Yard %s" % [yard]
	var lengths := {ERS_DEPOT_CY_ROAD_1 = 708.4, ERS_DEPOT_CY_ROAD_2 = 665.0, ERS_DEPOT_CY_NECK = 645.3, ERS_DEPOT_CY_LEAD = 95.8}
	for id: String in lengths:
		if not w.graph.edges.has(id) or absf(float(w.graph.edges[id].length) - float(lengths[id])) > 1.0: return "%s is %.1f m, not %.1f" % [id, float(w.graph.edges.get(id, {}).get("length", 0.0)), lengths[id]]
	for p: Vector2 in PIT_A:
		var d := _nearest(w, p, ["ERS_DEPOT_CY_ROAD_1"])
		if d > 1.2: return "Pit line 640552570 is %.2f m from road 1 at %s" % [d, p]
	for p: Vector2 in PIT_B:
		var d := _nearest(w, p, ["ERS_DEPOT_CY_ROAD_2"])
		if d > 1.0: return "Pit spine 285881579 is %.2f m from road 2 at %s" % [d, p]
	# The headshunt runs on the mapped yard line's own line (4.5 m east of the Alappuzha line).
	var end := _nearest(w, ERS_NECK_END, ["ERS_DEPOT_CY_NECK"])
	if end > 0.5: return "The mapped headshunt's end is %.2f m from the game's" % end
	if absf(float(w.graph.nodes.ERS_DEPOT_CY_NE.lateral) + 4.5) > .01 or absf(float(w.graph.nodes.ERS_DEPOT_CY_NE.chainage) - 2201.0) > .1: return "Headshunt end %s" % [w.graph.nodes.ERS_DEPOT_CY_NE]
	# Every rake of the day fits: the roads, and the neck clear of its turnout.
	for id in ["ERS_DEPOT_CY_ROAD_1", "ERS_DEPOT_CY_ROAD_2", "ERS_DEPOT_CY_NECK"]:
		if Berth.capacity(w, id, false) < 566.0: return "%s holds only %.0f m" % [id, Berth.capacity(w, id, false)]
	for road: String in yard.roads:
		var entry: Dictionary = w.depots[road]
		if not entry.get("shunt", false) or not entry.get("mapped", false) or int(entry.direction) != -1 or entry.neck != yard.neck or not w.signals.has(road + "-X"): return "Road %s %s" % [road, entry]
	if not w.signals.has("ERS_DEPOT_CY_NECK-X") or int(w.signals["ERS_DEPOT_CY_NECK-X"].dir) != -1: return "No exit signal on the headshunt"
	# Connections: the tandem at PF5/PF6's south end, the pit lines' turnout, the neck off the east side's lead.
	var expect := {ERS_RU2 = ["ERS_LADDER_RU2", ["ERS_P6", "ERS_TANDEM_R"], 195.0], ERS_RT = ["ERS_TANDEM_R", ["ERS_DEPOT_CY_LEAD", "ERS_P7"], 100.0],
		ERS_DEPOT_CY_G1 = ["ERS_DEPOT_CY_LEAD", ["ERS_DEPOT_CY_ROAD_1", "ERS_DEPOT_CY_ROAD_2"], 45.0], ERS_DEPOT_CY_NJ = ["ERS_RLEAD_U_N", ["ERS_RLEAD_U", "ERS_DEPOT_CY_NECK"], 55.0]}
	for node: String in expect:
		var sw: Dictionary = w.graph.switches.get(node, {})
		if sw.is_empty() or sw.trunk != expect[node][0] or [sw.normal, sw.reverse] != expect[node][1] or absf(float(sw.clearance) - float(expect[node][2])) > .01: return "Turnout %s %s" % [node, sw]
	# The east side's ladder: PF5 and PF6 from +288 to +1,200 (the mapped yard line's links +278/+338 and joints +980..+1,135).
	# Its north end is the mapped throat's (tests/test_ernakulam_throat.gd): the PF3 and PF4 turnouts at their mapped chainages.
	for c in [["ERS_LU0", 153.1], ["ERS_LU1", 216.4], ["ERS_LU2", 288.0], ["ERS_RU2", 1200.0], ["ERS_RU1", 1326.0], ["ERS_RU0", 1398.0], ["ERS_RU", 1536.0], ["ERS_RT", 1180.0]]:
		if absf(float(w.graph.nodes[c[0]].chainage) - float(c[1])) > .1: return "%s at %.1f" % [c[0], float(w.graph.nodes[c[0]].chainage)]
	if absf(float(w.graph.edges.ERS_P6.length) - 911.8) > 1.0 or absf(float(w.graph.edges.ERS_P7.length) - 893.8) > 1.0: return "PF5 %.1f m, PF6 %.1f m" % [float(w.graph.edges.ERS_P6.length), float(w.graph.edges.ERS_P7.length)]
	# The reconstructed south fan stands west of the line, clear of the headshunt.
	if float(w.graph.nodes.ERS_DEPOT_RK_G0.lateral) < 70.0: return "The south stabling fan is on the headshunt's side"
	# Every east-side platform road reaches the neck running on south, the west side's do not;
	# from the neck every yard road and every east-side platform is reached the other way.
	for n in [2, 4, 5, 6, 7]:
		if not _reach(w, "ERS_P%d" % n, 1, yard.neck, 1): return "PF road %d does not reach the headshunt" % n
		if not _reach(w, yard.neck, -1, "ERS_P%d" % n, -1): return "The headshunt does not reach PF road %d" % n
	for n in [1, 3]:
		if _reach(w, "ERS_P%d" % n, 1, yard.neck, 1): return "West road %d reaches the headshunt" % n
	for road: String in yard.roads:
		if not _reach(w, yard.neck, -1, road, -1) or not _reach(w, road, 1, yard.neck, 1): return "No way between the headshunt and " + road
		if _reach(w, "ERS_P6", 1, road, -1) or _reach(w, "ERS_P6", -1, road, -1): return road + " is reached without the headshunt"
	# The moves never touch the Alappuzha single line.
	for road: String in yard.roads:
		for part: Dictionary in Trial.route(w, yard.neck, -1, road, -1) + Trial.route(w, "ERS_P4", 1, yard.neck, 1):
			if part.edge in ["ERS_RLEAD_U", "ERS_RSTEM", "ERS_RLEAD_D"] or w.single_line_sections.has(part.edge): return "A shunt runs over " + part.edge
	return true

## Shoranur Jn's yard roads south of the Up main on their mapped lines, entered
## from the east; the east headshunt beside the Thrissur leg at its mapped place.
func test_shoranur_yard_is_the_mapped_one():
	var w := _world("ALL")
	var yard: Dictionary = w.scenery.get("shunt_yards", {}).get("SRR", {})
	if yard.is_empty() or yard.roads != ["SRR_DEPOT_SY_ROAD_1", "SRR_DEPOT_SY_ROAD_2", "SRR_DEPOT_SY_ROAD_3"] or yard.neck != "SRR_DEPOT_SY_NECK" or yard.stock != "any": return "Yard %s" % [yard]
	var lengths := {SRR_DEPOT_SY_ROAD_1 = 540.0, SRR_DEPOT_SY_ROAD_2 = 435.1, SRR_DEPOT_SY_ROAD_3 = 441.8, SRR_DEPOT_SY_NECK = 594.6, SRR_DEPOT_SY_LEAD = 191.7}
	for id: String in lengths:
		if not w.graph.edges.has(id) or absf(float(w.graph.edges[id].length) - float(lengths[id])) > 1.0: return "%s is %.1f m, not %.1f" % [id, float(w.graph.edges.get(id, {}).get("length", 0.0)), lengths[id]]
	# (Road 3: on the mapped track, its corners eased as every mapped yard edge's are, docs/track-kinks.md.)
	var allowed := [1.6, 1.2, 0.7]
	for i in 3:
		for p: Vector2 in SRR_ROADS[i]:
			var d := _nearest(w, p, [yard.roads[i]])
			if d > float(allowed[i]): return "Yard road %d is %.2f m from the mapped one at %s" % [i + 1, d, p]
	for p: Vector2 in SRR_NECK:
		var d := _nearest(w, p, ["SRR_DEPOT_SY_NECK"])
		if d > 0.6: return "Headshunt 827738580 is %.2f m from the game's at %s" % [d, p]
	# A MEMU and the day's passenger rake fit road 1; multiple units all three and the neck.
	# (The headshunt from its mapped turnout, 599 m out: 595 m, the mapped 93 + 502 m.)
	if Berth.capacity(w, "SRR_DEPOT_SY_ROAD_1", false) < 470.0 or Berth.capacity(w, "SRR_DEPOT_SY_ROAD_2", false) < 370.0 or Berth.capacity(w, "SRR_DEPOT_SY_ROAD_3", false) < 370.0 or Berth.capacity(w, yard.neck, false) < 440.0:
		return "Capacities %s" % [yard.roads.map(func(r): return Berth.capacity(w, r, false))]
	var expect := {SRR_DEPOT_SY_YJ = ["SRR_RLEAD_U_X", ["SRR_RLEAD_U_F", "SRR_DEPOT_SY_LEAD"], 65.0], SRR_DEPOT_SY_NJ = ["SRR_RLEAD_U_W", ["SRR_RLEAD_U", "SRR_DEPOT_SY_NECK"], 65.0],
		SRR_DEPOT_SY_G1 = ["SRR_DEPOT_SY_LEAD", ["SRR_DEPOT_SY_ROAD_1", "SRR_DEPOT_SY_LADDER"], 45.0], SRR_DEPOT_SY_G2 = ["SRR_DEPOT_SY_LADDER", ["SRR_DEPOT_SY_ROAD_2", "SRR_DEPOT_SY_ROAD_3"], 45.0]}
	for node: String in expect:
		var sw: Dictionary = w.graph.switches.get(node, {})
		if sw.is_empty() or sw.trunk != expect[node][0] or [sw.normal, sw.reverse] != expect[node][1] or absf(float(sw.clearance) - float(expect[node][2])) > .01: return "Turnout %s %s" % [node, sw]
	# The unconnected storage roads are gone; the platform roads are as they were.
	var srr := Frames.by_code(w, "SRR")
	if srr.platform_tracks != ["SRR_P1", "SRR_P2", "SRR_P4", "SRR_P5", "SRR_P6", "SRR_P8"]: return "Shoranur's roads %s" % [srr.platform_tracks]
	for n in [2, 5]:
		if not _reach(w, "SRR_P%d" % n, 1, yard.neck, 1) or not _reach(w, yard.neck, -1, "SRR_P%d" % n, -1): return "Up-side road %d and the headshunt" % n
	for n in [1, 4, 6, 8]:
		if _reach(w, "SRR_P%d" % n, 1, yard.neck, 1): return "Down-side road %d reaches the headshunt" % n
	for road: String in yard.roads:
		if not _reach(w, yard.neck, -1, road, -1) or not _reach(w, road, 1, yard.neck, 1): return "No way between the headshunt and " + road
		for part: Dictionary in Trial.route(w, yard.neck, -1, road, -1) + Trial.route(w, "SRR_P5", 1, yard.neck, 1):
			if part.edge in ["SRR_RLEAD_U", "SRR_PSTEM", "SRR_RLEAD_D"] or w.single_line_sections.has(part.edge): return "A shunt runs over " + part.edge
	return true

func test_no_tracks_overlap_at_the_yards():
	var w := _world("ALL")
	var check := Branches.new()
	for place in ["ERS_RT", "ERS_DEPOT_CY_NE", "SRR_DEPOT_SY_G1", "SRR_DEPOT_SY_NE"]:
		var p: Vector3 = w.graph.nodes[place].pos
		var result = check._overlaps(w, Vector2(p.x, p.z), 2500.0)
		if result is String: return place + ": " + result
	return true

## What the scenario below leaves behind: enough to tell two runs apart.
static func _digest(w: RailWorld) -> Array:
	var rows := []
	for id: String in w.trains:
		var t: Train = w.trains[id]
		rows.append([id, t.lifecycle, t.path.map(func(p): return "%s%d" % [p.edge, p.dir]), t.head_s, t.speed, t.odometer, t.status, t.cab_end,
			t.timetable.index, t.timetable.at_stop, t.timetable.actual_arrivals, t.timetable.actual_departures, str(t.depot.get("road", "")), str(t.depot.get("phase", ""))])
	rows.append(w.clock_seconds())
	return rows

## Ernakulam Jn, 08:00-10:00: two expresses from the north end there and go into the
## coaching yard by the headshunt; a third starts northbound out of the yard; a
## stopping train from the Alappuzha line arrives across the east side while the
## shunting goes on, and one leaves for it. `short`: one express in from Ernakulam
## Town, one out, 45 minutes' worth. (A2 leaves at 08:59, not 08:34 as before the
## mapped north throat: its rake comes out of the yard at D for platform 3 twenty
## minutes before, across the leg's track and the ladder, and at 08:17 that was the
## moment E1's road was chosen: with the east side shut E1 was given platform 1,
## which has no way to the headshunt.)
static func _ernakulam_scenario(short: bool = false) -> RailWorld:
	var w := _fresh(["ernakulam_chord"])
	w.clock_start = 8.0 * 3600.0
	var specs := [["E1", "lhb", [["AWY", 1], ["ERN", 1], ["ERS", 1]], "08:00", false], ["E2", "icf", [["AWY", 1], ["ERN", 1], ["ERS", 1]], "08:12", true],
		["E3", "lhb", [["ERS", -1], ["ERN", -1], ["AWY", -1]], "09:25", true],
		["A1", "memu3", [["TUVR", -1], ["KUMM", -1], ["ERS", -1, "", [4]]], "08:05", true],
		["A2", "memu3", [["ERS", 1, "", [3]], ["KUMM", 1], ["TUVR", 1]], "08:59", true]]
	if short: specs = [["E1", "lhb", [["ERN", 1], ["ERS", 1]], "08:00", false], ["E3", "lhb", [["ERS", -1], ["ERN", -1]], "08:42", true],
		["A1", "memu3", [["KUMM", -1], ["ERS", -1, "", [4]]], "08:08", true], ["S1", "lhb", [["ERS", 1], ["KUMM", 1]], "08:38", true]]
	for s: Array in specs:
		if Trial.service(w, s[0], s[1], s[2], s[3], 60.0, s[4]) == null: return null
	return w

func test_rakes_shunt_in_and_out_at_ernakulam():
	if not RailWorld.native_core: return "Run with TRAIN_GAME_NATIVE_CORE=1"
	var w := _ernakulam_scenario()
	if w == null: return "No service"
	var r := Trial.audit(w, 2.0 * 3600.0, .5)
	if not r.events.is_empty(): return "Events: " + str(r.events.slice(0, 3))
	for id in ["E1", "E2"]:
		var t: Train = w.trains[id]
		if not str(t.depot.get("road", "")).begins_with("ERS_DEPOT_CY_ROAD_"): return "%s stabled on %s (%s)" % [id, t.depot.get("road", ""), t.status]
		if not r.edges[id].has("ERS_DEPOT_CY_NECK"): return id + " never ran into the headshunt"
		if t.lifecycle != "stored": return "%s is %s" % [id, t.lifecycle]
		for e: String in r.edges[id]:
			if e in ["ERS_RLEAD_U", "ERS_RSTEM"] or w.single_line_sections.has(e): return "%s ran over %s" % [id, e]
	if w.trains.E1.depot.road == w.trains.E2.depot.road: return "Both rakes on one road"
	# E3 may come out from 08:55, when the headshunt is done with E1 and E2. (Leaving at 09:10 it
	# found the headshunt free only for seconds, or not at all, by how the other trains ran, and
	# then rightly came out of the depot on the other side.)
	var e3: Dictionary = r.edges.E3
	if not e3.keys().any(func(e): return str(e).begins_with("ERS_DEPOT_CY_ROAD_")) or not e3.has("ERS_DEPOT_CY_NECK"): return "E3 did not come out of the yard by the headshunt"
	var tt = w.trains.E3.completed_timetable if w.trains.E3.completed_timetable != null else w.trains.E3.timetable
	if tt.stops.size() != 3 or not str(tt.stops[0].block).begins_with("ERS_P") or tt.stops[0].direction != -1: return "E3's timetable %s" % [tt.stops.map(func(s): return s.block)]
	if tt.actual_departures[0] < 0 or tt.actual_departures[0] - tt.departure > 90.0: return "E3 left %.0f s late" % (tt.actual_departures[0] - tt.departure)
	if not w.trains.E3.service_complete: return "E3 did not finish: " + w.trains.E3.status
	if w.trains.E3.cab_end != 1: return "E3's locomotive is at the wrong end"
	# The trains of the Alappuzha line were not kept waiting by the shunting.
	for id in ["A1", "A2"]:
		if not w.trains[id].service_complete: return id + " did not finish: " + w.trains[id].status
	if float(r.longest.get("A1", {}).get("seconds", 0.0)) > 240.0: return "A1 waited %.0f s at %s" % [r.longest.A1.seconds, r.longest.A1.at]
	var a2 = w.trains.A2.completed_timetable if w.trains.A2.completed_timetable != null else w.trains.A2.timetable
	if float(a2.actual_departures[0]) - float(a2.departure) > 240.0: return "A2 left %.0f s late" % (float(a2.actual_departures[0]) - float(a2.departure))
	if w.depot_reservations.size() > 0 and r.stabled.size() == r.trains: return "Reservations left: %s" % [w.depot_reservations]
	return true

## The same 45 minutes three ways on the native core: the native driver, the
## script's driver, and the script checking every native answer.
func test_native_and_script_agree_on_the_shunting_move():
	if not RailWorld.native_core: return "Run with TRAIN_GAME_NATIVE_CORE=1"
	var keep := [RailWorld.native_driver, RailWorld.verify_native, RailWorld.native_mismatches]
	var runs := []
	var problem := ""
	for mode in ["native", "script", "verify"]:
		RailWorld.native_driver = mode == "native"
		RailWorld.verify_native = mode == "verify"
		RailWorld.native_mismatches = 0
		var w := _ernakulam_scenario(true)
		w.dispatcher().enabled = true
		for i in int(45.0 * 60.0 / .5): w.step(.5)
		if mode == "verify" and RailWorld.native_mismatches != 0: problem = "%d native answers differ from the script's" % RailWorld.native_mismatches
		if mode == "native" and RailWorld.native_moves == 0: problem = "The native driver moved nothing"
		runs.append(_digest(w))
	RailWorld.native_driver = keep[0]; RailWorld.verify_native = keep[1]; RailWorld.native_mismatches = keep[2]
	if not problem.is_empty(): return problem
	for k in [1, 2]:
		for i in runs[0].size():
			if str(runs[0][i]) != str(runs[k][i]): return "Run %d differs from the native driver's: %s against %s" % [k, str(runs[k][i]).substr(0, 300), str(runs[0][i]).substr(0, 300)]
	# The move was in it, both ways: one rake in the yard, the other out of it at its platform.
	var rows := {}
	for row in runs[0]:
		if row is Array: rows[row[0]] = row
	if not str(rows.E1[12]).begins_with("ERS_DEPOT_CY_ROAD_") or rows.E1[13] != "stabled": return "E1 is not in the yard after 45 minutes: %s" % [rows.E1]
	if rows.E3[13] != "" or rows.E3[7] != 1 or rows.E3[11].size() != 2 or float(rows.E3[11][0]) < 0.0: return "E3 has not left from its platform after 45 minutes: %s" % [rows.E3]
	return true

## A save made while a rake is coming out through the headshunt carries its service.
func test_a_rake_coming_out_survives_a_save():
	if not RailWorld.native_core: return "Run with TRAIN_GAME_NATIVE_CORE=1"
	var w := _fresh(["ernakulam_chord"])
	w.clock_start = 8.0 * 3600.0
	if Trial.service(w, "E3", "lhb", [["ERS", -1], ["ERN", -1], ["AWY", -1]], "08:40", 60.0, true) == null: return "No service"
	w.dispatcher().enabled = true
	var t: Train = w.trains.E3
	for i in 4000:
		w.step(.5)
		if Shunt.coming_out(t) and t.path[0].edge == "ERS_DEPOT_CY_NECK": break
	if not Shunt.coming_out(t): return "E3 never came out through the headshunt: " + t.status
	_switches(["ernakulam_chord"])
	var loaded: Dictionary = Snapshot.restore(Snapshot.capture(w))
	_switches([])
	if not loaded.ok: return "Not restored: " + str(loaded.get("reason", ""))
	var w2: RailWorld = loaded.world
	var r := Trial.audit(w2, 2.0 * 3600.0, .5)
	var t2: Train = w2.trains.E3
	if not r.events.is_empty(): return "Events: " + str(r.events.slice(0, 3))
	var tt = t2.completed_timetable if t2.completed_timetable != null else t2.timetable
	if not t2.service_complete or tt.stops.size() != 3 or not str(tt.stops[0].block).begins_with("ERS_P") or tt.actual_departures[0] < 0: return "E3 after the save: " + t2.status
	return true

## On by default (since 6 Dec 2026, docs/yards.md "In the day"); switched off
## (TRAIN_GAME_SHUNT_MOVES=0, `Kerala.shunt_moves = false`) the yards' track is laid and
## nothing uses it. No yard is listed, the hooks in the dispatcher, the depot starts and
## the empty-stock workings do nothing, and the rakes of the two scenarios below stable on
## and start from the stabling they had before the yards (never a yard road, the
## headshunts or the yards' leads).
func test_the_shunting_move_is_on_by_default_and_can_be_switched_off():
	if not RailWorld.native_core: return "Run with TRAIN_GAME_NATIVE_CORE=1"
	if Kerala.shunt_moves != (OS.get_environment("TRAIN_GAME_SHUNT_MOVES") != "0"): return "Kerala.shunt_moves is %s by default" % Kerala.shunt_moves
	Branches.switches(ALL)
	var on := Kerala.build(false)
	Branches.switches([])
	if Kerala.shunt_moves and not on.scenery.get("shunt_yards", {}).has("ERS"): return "No yard listed by default"
	_switches(ALL, false)
	var w := Kerala.build(false)
	_switches([])
	w.dispatcher().rules.depot_starts = true
	if w.scenery.has("shunt_yards"): return "A yard is listed with the switch off"
	for id in ["SRR_DEPOT_SY_NECK", "SRR_DEPOT_SY_ROAD_1", "ERS_DEPOT_CY_NECK", "ERS_DEPOT_CY_ROAD_1"]:
		if not w.graph.edges.has(id): return "Yard track not laid: " + id
	for road in ["SRR_DEPOT_SY_ROAD_1", "ERS_DEPOT_CY_ROAD_1"]:
		if not w.depots.get(road, {}).get("shunt", false): return road + " is an ordinary stabling road"
	const Shunt := preload("res://sim/shunt.gd")
	w.clock_start = 8.0 * 3600.0
	for s: Array in [["S1", "memu3", [["PTB", 1], ["SRR", 1]], "08:00", true], ["S2", "memu3", [["SRR", -1], ["PTB", -1]], "09:00", true],
			["E1", "icf", [["AWY", 1], ["ERS", 1]], "08:00", true], ["E2", "icf", [["ERS", -1], ["AWY", -1]], "09:30", true]]:
		if Trial.service(w, s[0], s[1], s[2], s[3], 60.0, s[4]) == null: return "No service " + str(s[0])
	for id: String in w.trains:
		var t: Train = w.trains[id]
		var st: Dictionary = Frames.platform_station(w, t.timetable.stops[0].block)
		if not Shunt.offer(w, t).is_empty() or Shunt.wait(w, t) or Shunt.keep_side(w, t, st) or Shunt.try_start(w, t, st, int(t.timetable.stops[0].direction), {}): return "A shunting hook answers for " + id
	var r := Trial.audit(w, 3.0 * 3600.0, .5)
	if not r.events.is_empty(): return "Events: " + str(r.events.slice(0, 3))
	for id: String in w.trains:
		var t: Train = w.trains[id]
		if not t.service_complete: return "%s did not finish: %s" % [id, t.status]
		for e: String in r.edges[id]:
			if "_DEPOT_SY_" in e or "_DEPOT_CY_" in e: return "%s ran over %s" % [id, e]
		if t.depot.has("neck") or t.depot.has("service") or w.depots.get(str(t.depot.get("road", "")), {}).get("shunt", false): return "%s: %s" % [id, t.depot]
	# The rakes that end go to ordinary stabling roads, as before the yards.
	for id in ["S1", "E1"]:
		var road: String = str(w.trains[id].depot.get("road", ""))
		if not w.depots.has(road) or w.depots[road].get("shunt", false): return "%s stabled on %s (%s)" % [id, road, w.trains[id].status]
	return true

## Shoranur: a MEMU from Kozhikode ends on the Up side and goes into the yard by
## the east headshunt; a MEMU for Kozhikode comes out of it.
func test_rakes_shunt_in_and_out_at_shoranur():
	if not RailWorld.native_core: return "Run with TRAIN_GAME_NATIVE_CORE=1"
	var w := _fresh(ALL)
	w.clock_start = 8.0 * 3600.0
	for s: Array in [["S1", "memu3", [["PTB", 1], ["SRR", 1]], "08:00", true], ["S2", "memu3", [["SRR", -1], ["PTB", -1]], "09:00", true],
			["T1", "memu3", [["TCR", -1], ["WKI", -1], ["SRR", -1]], "08:02", true]]:
		if Trial.service(w, s[0], s[1], s[2], s[3], 60.0, s[4]) == null: return "No service " + str(s[0])
	var r := Trial.audit(w, 2.5 * 3600.0, .5)
	if not r.events.is_empty(): return "Events: " + str(r.events.slice(0, 3))
	var s1: Train = w.trains.S1
	if not str(s1.depot.get("road", "")).begins_with("SRR_DEPOT_SY_ROAD_") or not r.edges.S1.has("SRR_DEPOT_SY_NECK"): return "S1 stabled on %s (%s)" % [s1.depot.get("road", ""), s1.status]
	for e: String in r.edges.S1:
		if e in ["SRR_RLEAD_U", "SRR_PSTEM"] or (w.single_line_sections.has(e) and e.begins_with("SRR_")): return "S1 ran over " + e
	var e2: Dictionary = r.edges.S2
	if not e2.keys().any(func(e): return str(e).begins_with("SRR_DEPOT_SY_ROAD_")) or not e2.has("SRR_DEPOT_SY_NECK"): return "S2 did not come out of the yard by the headshunt"
	var tt = w.trains.S2.timetable
	if tt.actual_departures[0] < 0 or tt.actual_departures[0] - tt.departure > 90.0: return "S2 left %.0f s late" % (tt.actual_departures[0] - tt.departure)
	if not w.trains.S2.service_complete or not w.trains.T1.service_complete: return "Not finished: %s / %s" % [w.trains.S2.status, w.trains.T1.status]
	# The train off the single Thrissur leg was not kept waiting by the shunting.
	if float(r.longest.get("T1", {}).get("seconds", 0.0)) > 240.0: return "T1 waited %.0f s at %s" % [r.longest.T1.seconds, r.longest.T1.at]
	return true

## A rake coming out of a yard runs a working of its own whose departure is when it
## was put on the yard road; the dispatcher orders it among the depot rakes by its
## train's booked departure (dispatch_engine._rake_priority), not as a train late
## since the working began.
func test_a_rake_coming_out_is_ordered_by_its_trains_departure():
	var w := _fresh(["ernakulam_chord"])
	w.clock_start = 8.0 * 3600.0
	var t := Trial.service(w, "E3", "lhb", [["ERS", -1], ["ERN", -1]], "08:30", 60.0, true)
	if t == null: return "No service"
	var now := w.clock_seconds()
	# As Shunt._start_out leaves it: the working began now, its train is due in 15 minutes.
	t.depot = {phase = "positioning", shunt = true, neck = "ERS_DEPOT_CY_NECK", service = {departure = now + 900.0}, priority = t.dispatch_priority}
	t.timetable.departure = now
	t.dispatch_priority = preload("res://sim/depot_starts.gd").EMPTY_PRIORITY
	var p: float = w.dispatcher()._rake_priority(w, t, 15.0)
	if p >= 20.0: return "Ranked %.2f, as a train already due" % p
	# Once its train is due it takes the train's place.
	t.depot.service.departure = now - 300.0
	if w.dispatcher()._rake_priority(w, t, 15.0) < float(t.depot.priority): return "A rake late for its train is not ranked as its train"
	return true

## While a shunting move is under way a rake out of a depot holds out for a platform
## on its own side only while it can still reach one in time: until 11 minutes before
## its train (Shunt.KEEP_SIDE_UNTIL; it was 6, and M063's rake reached its platform at
## its booked departure in the first day trial).
func test_a_rake_holds_out_for_its_own_side_only_while_there_is_time():
	var w := _fresh(["ernakulam_chord"])
	w.clock_start = 8.0 * 3600.0
	var mover := Trial.service(w, "E1", "lhb", [["ERS", -1], ["ERN", -1]], "08:40", 60.0, false)
	var t := Trial.service(w, "E2", "lhb", [["ERS", -1], ["ERN", -1]], "08:10", 60.0, true)
	if mover == null or t == null: return "No service"
	mover.lifecycle = "active"
	mover.depot = {phase = "working", neck = "ERS_DEPOT_CY_NECK", shunt = true}
	var st: Dictionary = Frames.platform_station(w, t.timetable.stops[0].block)
	var now := w.clock_seconds()
	t.timetable.departure = now + 900.0
	if not Shunt.keep_side(w, t, st): return "No hold with 15 minutes in hand"
	t.timetable.departure = now + 600.0
	if Shunt.keep_side(w, t, st): return "Held out 10 minutes before its train"
	return true

## A rake out of a depot leaves alone a platform road from which a train due before
## its own starts (depot_starts.kept_for_start): at Shoranur the Nilambur trains
## start only from the platform 1 road, and the rake of a later train for Coimbatore
## that came out onto it made L213 13 minutes late (both full-day trials).
func test_a_depot_rake_leaves_an_earlier_starters_road_alone():
	var w := _fresh(ALL)
	w.clock_start = 8.0 * 3600.0
	var n := Trial.service(w, "N1", "memu3", [["SRR", -1], ["VDKS", 1]], "08:10", 60.0, true)
	var c := Trial.service(w, "C1", "memu3", [["SRR", -1], ["PTB", -1]], "08:20", 60.0, true)
	if n == null or c == null: return "No service %s %s" % [n, c]
	var road: String = n.timetable.stops[0].block
	const DepotStarts := preload("res://sim/depot_starts.gd")
	if not DepotStarts.kept_for_start(w, road, c): return "%s is not kept from a later train's rake" % road
	if DepotStarts.kept_for_start(w, road, n): return "%s is kept from its own train" % road
	var st: Dictionary = Frames.platform_station(w, road)
	if road in DepotStarts._free_platforms(w, st, c, {}): return "%s offered to the later train's rake" % road
	# Not when the earlier train is more than KEEP_FOR away.
	n.timetable.departure = w.clock_seconds() + DepotStarts.KEEP_FOR + 60.0
	c.timetable.departure = n.timetable.departure + 600.0
	if DepotStarts.kept_for_start(w, road, c): return "Kept for a train %.0f s away" % (n.timetable.departure - w.clock_seconds())
	return true

## A train that stops at Ernakulam Jn is given another platform than the one a rake
## coming out of the yard is running to, when another will do (Shunt.TARGET_COST):
## the rake has only the roads that hold it and reach the headshunt. In the first
## day trial M013 and L088 took the two platforms the rake of M093 could use, it
## stood in the headshunt 15 minutes, and with the neck held the rake of M103 left
## the south fan 19.7 minutes late.
func test_an_arrival_leaves_a_rake_its_platform():
	var w := _fresh(["ernakulam_chord"])
	w.clock_start = 8.0 * 3600.0
	var t := Trial.service(w, "T1", "memu3", [["KUMM", -1], ["ERS", -1], ["ERN", -1]], "08:10", 60.0, false)
	var r := Trial.service(w, "R1", "lhb", [["ERS", -1], ["ERN", -1]], "08:40", 60.0, true)
	if t == null or r == null: return "No service"
	var stop: Dictionary = t.timetable.stops[1]
	# The home signal from the Alappuzha line (Thrippunithura side).
	var sig := "ERS_TNU_M0-NH"
	if not w.signals.has(sig): sig = ""
	if sig.is_empty(): return "No home signal from the south"
	const Policy := preload("res://sim/priority_dispatch.gd")
	var first: Dictionary = Policy.choose_platform(w, t, w.route_options(sig), stop, sig)
	if first.is_empty(): return "No platform for T1 at " + sig
	var road: String = first.option.edges[-1].edge
	# The rake of R1 coming out of the yard for that road.
	var exit: Dictionary = w.signals["ERS_DEPOT_CY_ROAD_1-X"]
	w.place_train(r, "ERS_DEPOT_CY_ROAD_1", float(exit.s) - int(exit.dir) * Berth.SIGNAL_MARGIN, int(exit.dir))
	r.lifecycle = "active"
	r.depot = {phase = "positioning", shunt = true, neck = "ERS_DEPOT_CY_NECK", service = {departure = w.clock_seconds() + 1800.0}}
	r.timetable.stops = [{block = "ERS_DEPOT_CY_ROAD_1", direction = -1, s = 100.0}, {block = "ERS_DEPOT_CY_NECK", direction = 1, s = 100.0}, {block = road, direction = -1, s = float(stop.get("s", 0.0))}]
	if not Shunt.targets(w, "ERS").has(road): return "The rake's platform is not listed"
	var second: Dictionary = Policy.choose_platform(w, t, w.route_options(sig), stop, sig)
	if second.is_empty(): return "No platform for T1 beside the rake's"
	if second.option.edges[-1].edge == road: return "T1 still given %s, the rake's platform" % road
	return true

## A locomotive-hauled train that leaves Ernakulam Jn southwards (towards the
## headshunt) comes out of the coaching yard when the yard at D has no road for its
## rake (as at 09:40 in the merged day, when M069 left 20 min late): drawn into the
## neck, propelled into its platform with its locomotive at the south end, it turns
## round where it stands and leaves with the locomotive leading (Shunt.try_start
## `turn`). With a road free at D it starts from there as before.
func test_a_southbound_express_comes_out_of_the_yard():
	if not RailWorld.native_core: return "Run with TRAIN_GAME_NATIVE_CORE=1"
	var w := _fresh(["ernakulam_chord"])
	w.clock_start = 8.0 * 3600.0
	if Trial.service(w, "S1", "lhb", [["ERS", 1], ["KUMM", 1], ["TUVR", 1]], "08:40", 60.0, true) == null: return "No service"
	var st: Dictionary = Frames.by_code(w, "ERS")
	if not Shunt._depot_has_room(w, w.trains.S1, st, 1, {}): return "No road at D for the rake to start with"
	for road: String in preload("res://sim/depot_starts.gd").exits(w, "ERS", 1): w.depot_reservations[road] = "X"
	var r := Trial.audit(w, 1.5 * 3600.0, .5)
	if not r.events.is_empty(): return "Events: " + str(r.events.slice(0, 3))
	var e: Dictionary = r.edges.S1
	if not e.keys().any(func(x): return str(x).begins_with("ERS_DEPOT_CY_ROAD_")) or not e.has("ERS_DEPOT_CY_NECK"): return "S1 did not come out of the yard: %s" % [e.keys().filter(func(x): return str(x).begins_with("ERS_"))]
	for x: String in e:
		if x.begins_with("ERS_DEPOT_LY_") or x.begins_with("ERS_YARD_"): return "S1 ran over " + x
	var t: Train = w.trains.S1
	var tt = t.completed_timetable if t.completed_timetable != null else t.timetable
	if tt.stops[0].direction != 1 or not str(tt.stops[0].block).begins_with("ERS_P"): return "S1's origin %s" % [tt.stops[0]]
	if tt.actual_departures[0] < 0 or tt.actual_departures[0] - tt.departure > 90.0: return "S1 left %.0f s late" % (tt.actual_departures[0] - tt.departure)
	if t.cab_end != 1: return "S1's locomotive is at the wrong end"
	if not t.service_complete: return "S1 did not finish: " + t.status
	return true
