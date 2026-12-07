extends RefCounted
## The Ernakulam–Kottayam–Kayamkulam line (R71): a second line with its own
## chainage axis, joined to the coast line at two station throats.
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const Frames := preload("res://sim/line_frames.gd")
const Snapshot := preload("res://sim/world_snapshot.gd")
static var _world: RailWorld

func world() -> RailWorld:
	if _world == null: _world = Kerala.build(true)
	return _world

func _reach(w: RailWorld, from: String, from_dir: int, to: String, to_dir: int) -> float:
	return w._stop_distance(from, from_dir, w.graph.edges[from].length * .5, {block=to, direction=to_dir, s=w.graph.edges[to].length * .5}, [])

func test_coast_alone_is_the_r70_railway():
	# Turning the line off must give exactly the railway that R70 shipped.
	Kerala.branch_lines = false
	var w := Kerala.build(true)
	Kerala.branch_lines = true
	if w.stations.size() != 56: return "Coast station count changed: %d" % w.stations.size()
	if Snapshot.signature(w) != "3636e1f3a006e51f71a924e7e367c98f9f7efb438ac7cd0933be36c0bd3a231e": return "Coast-only railway differs from R70 as changed in R89 (depot exit signals, Dhanuvachapuram's loop an island)"
	return true

func test_line_has_its_stations_in_order_on_its_own_axis():
	var w := world()
	var codes: Array = w.stations.filter(func(s): return s.has("line")).map(func(s): return s.code)
	if codes != ["TRTR","KFE","MNTT","KPTM","PVRD","VARD","KDTY","KRPP","ETM","KFQ","KTYM","CGV","CGY","TRVL","CNGR","CYN","MVLK"]: return "Stations " + str(codes)
	var previous := Kerala.LINE_BASE
	for st in w.stations:
		if not st.has("line"): continue
		if st.s <= previous: return "Chainage not increasing at " + st.code
		previous = st.s
	var length: float = w.scenery.lines[0].length
	if length < 110000 or length > 116000: return "Line length %.0f m" % length
	return true

func test_register_platform_counts_are_built():
	var w := world()
	var expected := {TRTR=2, KFE=2, MNTT=2, KPTM=2, PVRD=3, VARD=3, KDTY=2, KRPP=2, ETM=3, KFQ=2, KTYM=6, CGV=3, CGY=3, TRVL=5, CNGR=3, CYN=2, MVLK=3}
	for st in w.stations:
		if not expected.has(st.code): continue
		var faces: int = preload("res://sim/platform_faces.gd").entries(st).size()
		if faces != expected[st.code]: return "%s has %d platform faces" % [st.code, faces]
		for road: String in st.platform_tracks:
			if preload("res://sim/berth_clearance.gd").capacity(w, road) < 570: return "Amrit Bharat rake does not fit " + road
	return true

func test_every_platform_at_both_junctions_reaches_the_line():
	var w := world()
	# Ernakulam: the line leaves northwards (coast direction -1) and arrives southwards.
	var ers: Dictionary = w.stations.filter(func(s): return s.code == "ERS")[0]
	for road: String in ers.platform_tracks:
		if ers.platform_details[road].get("storage", false): continue
		if not is_finite(_reach(w, road, -1, "TRTR_P1", 1)): return road + " cannot leave for Tripunithura"
		if not is_finite(_reach(w, "TRTR_P2", -1, road, 1)): return road + " cannot be reached from Tripunithura"
	var kyj: Dictionary = w.stations.filter(func(s): return s.code == "KYJ")[0]
	for road: String in kyj.platform_tracks:
		if kyj.platform_details[road].get("storage", false): continue
		if not is_finite(_reach(w, "MVLK_P1", 1, road, 1)): return road + " cannot be reached from Mavelikara"
		if not is_finite(_reach(w, road, -1, "MVLK_P2", -1)): return road + " cannot leave for Mavelikara"
	return true

func test_through_route_lengths():
	var w := world()
	var via: float = _reach(w, "ERS_P1", -1, "KTYM_P1", 1) + _reach(w, "KTYM_P1", 1, "KYJ_P1", 1)
	var coast: float = _reach(w, "ERS_P1", 1, "KYJ_P1", 1)
	if via < 113000 or via > 118000: return "Via Kottayam %.0f m" % via
	if coast < 99000 or coast > 102000: return "Via Alappuzha %.0f m" % coast
	# No way from the line to the main line north without reversing at Ernakulam.
	if is_finite(_reach(w, "TRTR_P2", -1, "ERN_P2", -1)): return "The line reaches Ernakulam Town directly"
	return true

func test_double_line_keeps_left_hand_running():
	var w := world()
	for id: String in w.graph.edges:
		if not (id.begins_with("TRTR_KFE_") or id.begins_with("ERS_TRTR_") or id.begins_with("MVLK_KYJ_")): continue
		var e: Dictionary = w.graph.edges[id]
		var down: bool = "_D" in id.trim_prefix(id.get_slice("_", 0) + "_" + id.get_slice("_", 1))
		if e.allowed_dir != (1 if down else -1): return id + " allows direction %d" % e.allowed_dir
	return true

func test_frames_measure_distance_through_the_junctions():
	var w := world()
	var frames: Array = Frames.of(w)
	if frames.is_empty(): return "No chainage frames"
	var ers: float = w.stations.filter(func(s): return s.code == "ERS")[0].s
	var kyj: float = w.stations.filter(func(s): return s.code == "KYJ")[0].s
	var ktym: float = w.stations.filter(func(s): return s.code == "KTYM")[0].s
	# From Ernakulam, Kottayam lies ahead of a train leaving northwards (-1).
	var ahead: float = (Frames.seen(frames, ktym, ers) - ers) * -1
	var real: float = _reach(w, "ERS_P1", -1, "KTYM_P1", 1)
	if absf(ahead - real) > 600: return "Ernakulam to Kottayam %.0f m against %.0f m of track" % [ahead, real]
	# From Kottayam, Kayamkulam and Kollam lie ahead in direction 1.
	ahead = Frames.seen(frames, kyj, ktym) - ktym
	real = _reach(w, "KTYM_P1", 1, "KYJ_P1", 1)
	if absf(ahead - real) > 600: return "Kottayam to Kayamkulam %.0f m against %.0f m of track" % [ahead, real]
	# From south of Kayamkulam, Kottayam lies ahead of a northbound train.
	var qln: float = w.stations.filter(func(s): return s.code == "QLN")[0].s
	ahead = (Frames.seen(frames, ktym, qln) - qln) * -1
	real = _reach(w, "QLN_P2", -1, "KTYM_P2", -1)
	if absf(ahead - real) > 600: return "Kollam to Kottayam %.0f m against %.0f m of track" % [ahead, real]
	# Same-line positions are untouched.
	if Frames.seen(frames, 5000.0, 90000.0) != 5000.0 or Frames.seen(frames, ktym, ktym + 10.0) != ktym: return "Same-line chainage changed"
	if Frames.seen([], ktym, ers) != ktym: return "Frames must be the identity without a second line"
	return true

func test_curves_post_limits_and_no_curve_tighter_than_250_metres():
	var w := world()
	var slowest := INF
	for z in w.scenery.curve_zones:
		if z.from >= Kerala.LINE_BASE: slowest = minf(slowest, z.limit)
	if slowest < 65.0: return "A curve on the line is posted at %.0f km/h" % slowest
	if slowest > 100.0: return "No curve restrictions found on the line"
	return true

func test_shipped_day_runs_services_on_both_lines():
	var day: Dictionary = preload("res://sim/service_pack.gd").decode(FileAccess.get_file_as_string("res://art/timetables/kerala-coast-overtakes-v2.json"))
	if not day.ok: return day.reason
	var via := 0; var coast := 0; var both := 0
	for t: Train in day.world.trains.values():
		var blocks: Array = t.timetable.stops.map(func(s): return str(s.block).get_slice("_P", 0))
		var k: bool = "KTYM" in blocks; var a: bool = "ALLP" in blocks
		if k: via += 1
		if a: coast += 1
		if k and "QLN" in blocks: both += 1
	if via < 40: return "Only %d services call at Kottayam" % via
	if coast < 60: return "Only %d services call at Alappuzha" % coast
	if both < 20: return "Only %d services run via Kottayam and on to Kollam" % both
	return true
