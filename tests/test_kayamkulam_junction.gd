extends RefCounted
## Kayamkulam Junction on its mapped track (docs/kayamkulam-junction.md), behind
## Kerala.kayamkulam_junction with the further lines: four through roads, a pair
## for each line, and a loop; the Kottayam pair on its own alignment into the
## station; the seven mapped crossovers north of the platforms and the two south;
## the single lead gone. Positions are held to the map (OSM, Geofabrik Southern
## Zone, 1 October 2026; world x, z).
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const Trial := preload("res://sim/trial_services.gd")
const Berth := preload("res://sim/berth_clearance.gd")
const Frames := preload("res://sim/line_frames.gd")
const Run := preload("res://tools/trial_kayamkulam.gd")
## The mapped switches: each crossover's two ends, the two south turnouts (RU, RD)
## and the loop's two (NL, SL).
const MAPPED := {N1E = Vector2(24392.8, 86113.0), N1W = Vector2(24361.8, 86184.8), N2K = Vector2(24440.1, 86000.8), N2C = Vector2(24404.3, 86081.4),
	N3E = Vector2(24450.0, 85986.5), N3K = Vector2(24468.8, 85924.8), N4K = Vector2(24472.5, 85914.7), N4C = Vector2(24492.0, 85843.2),
	N5K = Vector2(24485.5, 85879.0), N5E = Vector2(24521.6, 85793.2), N6E = Vector2(24495.0, 85834.9), N6W = Vector2(24519.9, 85753.0),
	N7W = Vector2(24540.1, 85533.8), N7E = Vector2(24547.8, 85612.5), X8U = Vector2(24056.5, 87024.5), X8D = Vector2(24026.7, 87119.6),
	X9D = Vector2(24022.5, 87130.1), X9U = Vector2(23986.1, 87214.3), RU = Vector2(24061.1, 87011.4), RD = Vector2(24044.1, 87072.3),
	NL = Vector2(24446.9, 85994.9), SL = Vector2(24109.0, 86930.6)}
## Crossover -> its two nodes (north of the platforms N1..N7, south S8, S9).
const CROSSOVERS := {N1 = ["N1E", "N1W"], N2 = ["N2K", "N2C"], N3 = ["N3K", "N3E"], N4 = ["N4C", "N4K"], N5 = ["N5E", "N5K"], N6 = ["N6W", "N6E"],
	N7 = ["N7W", "N7E"], S8 = ["X8U", "X8D"], S9 = ["X9D", "X9U"]}
## Road -> [lateral (west positive), lane, real platform, the line it belongs to, length, platform length].
const ROADS := {1: [0.0, "U", 3, "kottayam", 1143.0, 588.0], 2: [14.1, "D", 2, "", 957.0, 588.0], 3: [-5.5, "D", 4, "kottayam", 995.0, 639.0],
	4: [-19.5, "D", 5, "kottayam", 997.0, 639.0], 5: [18.7, "U", 1, "", 733.0, 593.0]}
## Points of the mapped Kottayam pair between the station and where the old link began (Up track, Down track).
const KOTTAYAM_UP := [Vector2(24607.4, 85563.9), Vector2(24917.0, 85026.4)]
const KOTTAYAM_DOWN := [Vector2(24726.2, 85367.3), Vector2(24887.5, 85087.8)]
static var _world: RailWorld
static var _errors := ""

class Errors extends Logger:
	var count := 0
	var first := ""
	func _log_error(function: String, file: String, line: int, code: String, rationale: String, editor_notify: bool, error_type: int, script_backtraces: Array[ScriptBacktrace]) -> void:
		if error_type == ERROR_TYPE_WARNING: return
		count += 1
		if first.is_empty(): first = "%s %s:%d %s" % [rationale if not rationale.is_empty() else code, file, line, function]
	func _log_message(_message: String, _error: bool) -> void:
		pass

static func world() -> RailWorld:
	if _world == null:
		var errors := Errors.new()
		OS.add_logger(errors)
		Kerala.todays_railway(false)
		_world = Kerala.build(true)
		Kerala.todays_railway(true)
		OS.remove_logger(errors)
		_errors = "" if errors.count == 0 else "%d errors, first: %s" % [errors.count, errors.first]
	return _world

static func _at(w: RailWorld, node: String) -> Vector2:
	var p: Vector3 = w.graph.nodes[node].pos
	return Vector2(p.x, p.z)

static func _nearest(w: RailWorld, p: Vector2, prefix: String) -> float:
	var best := INF
	for id: String in w.graph.edges:
		if not id.begins_with(prefix): continue
		var e: Dictionary = w.graph.edges[id]
		for k in int(e.length / 2.0) + 1:
			var q: Vector3 = w.graph.position(id, minf(e.length, k * 2.0))
			best = minf(best, Vector2(q.x, q.z).distance_to(p))
	return best

func test_it_builds_with_the_further_lines_and_not_without():
	var w := world()
	if not _errors.is_empty(): return _errors
	if not Frames.by_code(w, "KYJ").has("plan"): return "Kayamkulam has no plan with the further lines on"
	# Today's railway keeps the R101 station and its single lead.
	var today: RailWorld = Kerala.build(true)
	if Frames.by_code(today, "KYJ").has("plan") or not today.graph.edges.has("KYJ_KLEAD"): return "Today's railway changed at Kayamkulam"
	# The switch alone, without a further line, builds nothing (the plan is laid by their rules).
	Kerala.kayamkulam_junction = true
	var alone: RailWorld = Kerala.build(true)
	Kerala.kayamkulam_junction = false
	if not alone.graph.edges.has("KYJ_KLEAD"): return "The plan was built without a further line"
	return true

func test_the_single_lead_is_gone():
	var w := world()
	for id in ["KYJ_KLEAD", "KYJ_KSTEM", "KYJ_KTURN_D", "KYJ_KTURN_U", "KYJ_XOVER_L0", "KYJ_XOVER_L1", "KYJ_XOVER_R0", "KYJ_XOVER_R1", "KYJ_LADDER_LD0", "KYJ_LADDER_RD0"]:
		if w.graph.edges.has(id): return "%s is still built" % id
	for id in ["KYJ_KJ", "KYJ_KS", "KYJ_LD0", "KYJ_RD0"]:
		if w.graph.nodes.has(id): return "Node %s is still built" % id
	return true

func test_the_roads_are_the_mapped_ones():
	var w := world()
	var st := Frames.by_code(w, "KYJ")
	if st.platform_tracks != ["KYJ_P1", "KYJ_P2", "KYJ_P3", "KYJ_P4", "KYJ_P5"]: return "Roads %s" % str(st.platform_tracks)
	for number: int in ROADS:
		var want: Array = ROADS[number]
		var id := "KYJ_P%d" % number
		var detail: Dictionary = st.platform_details[id]
		if absf(float(detail.offset) - float(want[0])) > .35: return "%s stands at %.2f m, mapped %.1f" % [id, detail.offset, want[0]]
		if str(detail.lane) != want[1] or detail.platform_numbers != [float(want[2])] or str(detail.serves) != want[3]: return "%s is %s, platform %s, of '%s'" % [id, detail.lane, str(detail.platform_numbers), detail.serves]
		var e: Dictionary = w.graph.edges[id]
		if absf(e.length - float(want[4])) > 3.0: return "%s is %.1f m long, mapped %.0f" % [id, e.length, want[4]]
		if e.allowed_dir != 0: return "%s is not worked both ways" % id
		var span := Berth.platform_span(w, id)
		if absf(span.y - span.x - float(want[5])) > 3.0: return "%s has a %.1f m platform, mapped %.0f" % [id, span.y - span.x, want[5]]
		# Every road takes the longest train of the day (a 548 m express) at its platform.
		if Berth.capacity(w, id) < 548.0: return "%s holds only %.1f m" % [id, Berth.capacity(w, id)]
		# The track really is where the road says, at the middle of its platform.
		var mid: Vector3 = w.graph.position(id, (span.x + span.y) * .5)
		var apart := _nearest(w, Vector2(mid.x, mid.z), "KYJ_P1")
		if number != 1 and absf(apart - absf(float(want[0]))) > .6: return "%s is %.1f m from road 1" % [id, apart]
	# The four through roads run at line speed, the loop at a turnout's.
	for number in [1, 2, 3, 5]:
		if w.graph.edges["KYJ_P%d" % number].speed_limit * 3.6 < 100.0: return "Road %d is limited to %.0f km/h" % [number, w.graph.edges["KYJ_P%d" % number].speed_limit * 3.6]
	if w.graph.edges["KYJ_P4"].speed_limit * 3.6 > 31.0: return "The loop runs at %.0f km/h" % (w.graph.edges["KYJ_P4"].speed_limit * 3.6)
	# The pairs: the coast pair 4.6 m apart, the Kottayam pair 5.5 m, an island of 14 m between them.
	var z := func(n: int) -> float: return float(st.platform_details["KYJ_P%d" % n].offset)
	if absf(z.call(5) - z.call(2) - 4.6) > .2 or absf(z.call(1) - z.call(3) - 5.5) > .3 or absf(z.call(2) - z.call(1) - 14.1) > .4: return "Spacings %.2f, %.2f, %.2f" % [z.call(5) - z.call(2), z.call(1) - z.call(3), z.call(2) - z.call(1)]
	return true

func test_the_switches_stand_where_they_are_mapped():
	var w := world()
	for name: String in MAPPED:
		var node := "KYJ_" + name
		if not w.graph.nodes.has(node): return "No node " + node
		var off := _at(w, node).distance_to(MAPPED[name])
		if off > 1.6: return "%s is %.2f m from its mapped place" % [node, off]
		if not w.graph.switches.has(node): return "%s is not a switch" % node
		var clearance: float = w.graph.switches[node].clearance
		if clearance < 50.0 or clearance > 120.0: return "%s has a clearance of %.0f m" % [node, clearance]
	return true

func test_the_crossovers_are_the_mapped_ones():
	var w := world()
	for name: String in CROSSOVERS:
		var id := "KYJ_XOVER_" + name
		if not w.graph.edges.has(id): return "No crossover " + id
		var e: Dictionary = w.graph.edges[id]
		var ends := [e.a, e.b]
		for n: String in CROSSOVERS[name]:
			if "KYJ_" + n not in ends: return "%s does not end at %s" % [id, n]
			if w.graph.switches["KYJ_" + n].reverse != id: return "%s is not the diverging road at %s" % [id, n]
		if absf(e.speed_limit * 3.6 - 30.0) > .1: return "%s runs at %.0f km/h" % [id, e.speed_limit * 3.6]
		if absf(e.length - MAPPED[CROSSOVERS[name][0]].distance_to(MAPPED[CROSSOVERS[name][1]])) > 2.5: return "%s is %.1f m long" % [id, e.length]
	var count := 0
	for id: String in w.graph.edges:
		if id.begins_with("KYJ_XOVER_"): count += 1
	if count != 9: return "%d crossovers" % count
	return true

func test_the_kottayam_pair_runs_in_on_its_own_alignment():
	var w := world()
	for lane in ["D", "U"]:
		var node: String = "KYJ_K" + lane
		var into: Array = w.graph.nodes[node].edges.filter(func(e): return e.begins_with("MVLK_KYJ_" + lane))
		if into.size() != 1: return "The Kottayam %s line does not end at %s" % [lane, node]
		if w.graph.switches.has(node): return "%s is a switch: the line should run straight on" % node
	if absf(_at(w, "KYJ_KD").distance_to(_at(w, "KYJ_KU")) - 5.3) > .2: return "The pair is %.2f m apart where it meets the station" % _at(w, "KYJ_KD").distance_to(_at(w, "KYJ_KU"))
	for p: Vector2 in KOTTAYAM_UP:
		if _nearest(w, p, "MVLK_KYJ_U") > 1.5: return "The Up line is %.1f m from the mapped track" % _nearest(w, p, "MVLK_KYJ_U")
	for p: Vector2 in KOTTAYAM_DOWN:
		if _nearest(w, p, "MVLK_KYJ_D") > 2.0: return "The Down line is %.1f m from the mapped track" % _nearest(w, p, "MVLK_KYJ_D")
	# Straight in: Down to road 3 (platform 4), Up from road 1 (platform 3), no crossover.
	var mvlk_d := Trial.road(w, "MVLK", "D"); var mvlk_u := Trial.road(w, "MVLK", "U")
	var down := Trial.route(w, mvlk_d, 1, "KYJ_P3", 1)
	var up := Trial.route(w, "KYJ_P1", -1, mvlk_u, -1)
	if down.is_empty() or up.is_empty(): return "No route between Mavelikara and Kayamkulam"
	for path in [down, up]:
		for part: Dictionary in path:
			if "XOVER" in str(part.edge) or str(part.edge).begins_with("KYJ_TW"): return "The Kottayam line's own road is reached over %s" % part.edge
	# The frames: Kayamkulam seen from Mavelikara is as far as the track.
	var mvlk := Frames.by_code(w, "MVLK")
	var seen := Frames.seen(Frames.of(w), float(Frames.by_code(w, "KYJ").s), float(mvlk.s))
	var track := 0.0
	for part: Dictionary in down: track += float(w.graph.edges[part.edge].length)
	track -= float(w.graph.edges[mvlk_d].length) * .5 + float(w.graph.edges["KYJ_P3"].length) * .5
	if absf(absf(seen - float(mvlk.s)) - track) > 450.0: return "Kayamkulam is %.0f m from Mavelikara in the frames, %.0f m by track" % [absf(seen - float(mvlk.s)), track]
	return true

func test_the_coast_pair_and_every_road_from_every_line():
	var w := world()
	var had_d := Trial.road(w, "HAD", "D"); var had_u := Trial.road(w, "HAD", "U")
	var ocr_d := Trial.road(w, "OCR", "D"); var ocr_u := Trial.road(w, "OCR", "U")
	var mvlk_d := Trial.road(w, "MVLK", "D"); var mvlk_u := Trial.road(w, "MVLK", "U")
	# The coast Up line runs straight by road 5 (platform 1); the coast Down line by road 2
	# (platform 2) and the south crossover.
	var up := Trial.route(w, ocr_u, -1, "KYJ_P5", -1) + Trial.route(w, "KYJ_P5", -1, had_u, -1)
	if up.is_empty() or up.any(func(p): return "XOVER" in str(p.edge)): return "The coast Up line does not run straight by road 5"
	var down := Trial.route(w, had_d, 1, "KYJ_P2", 1) + Trial.route(w, "KYJ_P2", 1, ocr_d, 1)
	var over: Array = down.filter(func(p): return "KYJ_XOVER" in str(p.edge)).map(func(p): return p.edge)
	if over != ["KYJ_XOVER_S8"]: return "The coast Down line by road 2 runs over %s" % str(over)
	# Every road from and to each of the three lines, both ways.
	for number in 5:
		var road := "KYJ_P%d" % (number + 1)
		for from in [had_d, mvlk_d]:
			if Trial.route(w, from, 1, road, 1).is_empty(): return "%s cannot be reached from %s" % [road, from]
		if Trial.route(w, road, 1, ocr_d, 1).is_empty(): return "%s does not lead on to Ochira" % road
		if Trial.route(w, ocr_u, -1, road, -1).is_empty(): return "%s cannot be reached from Ochira" % road
		for to in [had_u, mvlk_u]:
			if Trial.route(w, road, -1, to, -1).is_empty(): return "%s does not lead on to %s" % [road, to]
	# The stabling fans stand clear of the Kottayam pair and hang off the coast lines.
	for group in ["LD", "LU", "RD", "RU"]:
		if not w.graph.nodes.has("KYJ_DEPOT_%s_J" % group): return "No stabling fan " + group
	if w.graph.nodes["KYJ_DEPOT_LU_J"].lateral < w.graph.nodes["KYJ_DEPOT_LD_J"].lateral: return "The north fans are on the wrong sides"
	if w.graph.nodes["KYJ_DEPOT_LU_G0"].lateral < 60.0 or w.graph.nodes["KYJ_DEPOT_LD_G0"].lateral > -60.0: return "The north fans do not stand either side of the line"
	return true

## An arrival from Kottayam, a departure to Kottayam and coast trains both ways,
## all moving inside station limits at once (the single lead took one Kottayam
## train at a time, across the coast line's throat).
func test_both_lines_trains_move_through_together():
	if not RailWorld.native_core: return "Run with TRAIN_GAME_NATIVE_CORE=1"
	var w: RailWorld = Run.world()
	if w == null: return "The services could not be booked"
	var booked := {KIN = "KYJ_P3", KOUT = "KYJ_P1", CUP = "KYJ_P5", CDN = "KYJ_P2"}
	for id: String in booked:
		if not w.trains[id].timetable.stops.any(func(s): return s.block == booked[id]): return "%s is not booked on %s" % [id, booked[id]]
	var r: Dictionary = Run.run(w, 1500.0)
	if not r.events.is_empty(): return "Events: " + str(r.events.slice(0, 3))
	for id: String in booked:
		if not r.edges.get(id, {}).has(booked[id]): return "%s did not use %s" % [id, booked[id]]
	# The two Kottayam trains never touch the coast pair, the coast Up train nothing else.
	for id in ["KIN", "KOUT"]:
		for e: String in r.edges[id]:
			if e.begins_with("KYJ_TW") or "XOVER" in e: return "%s ran over %s" % [id, e]
	for e: String in r.edges.CUP:
		if e.begins_with("KYJ_TE") or "XOVER" in e: return "The coast Up train ran over %s" % e
	var all: float = r.together.get("CDN+CUP+KIN+KOUT", 0.0)
	var three := 0.0
	for key: String in r.together:
		if "KIN" in key and "KOUT" in key and ("CUP" in key or "CDN" in key): three += float(r.together[key])
	if three < 30.0 or all < 15.0: return "An arrival from Kottayam, a departure to Kottayam and a coast train moved together for %.0f s, all four for %.0f s: %s" % [three, all, str(r.together)]
	return true
