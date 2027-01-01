extends RefCounted
## Line A of the Palakkad-Nagercoil extension (docs/extension-plan.md): Nagercoil Jn -
## Tirunelveli - Madurai - Dindigul Jn - a portal beyond Tamaraipadi, from the mapped track
## (tools/maps/dindigul_line.py plan), with the Nagercoil bypass. On by default since
## 22 December 2026 (Kerala.dindigul_line); with it off the railway ends at Nagercoil Jn.
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const Frames := preload("res://sim/line_frames.gd")
const Pack := preload("res://sim/service_pack.gd")
const Berth := preload("res://sim/berth_clearance.gd")
const Trial := preload("res://sim/trial_services.gd")
const Boundary := preload("res://sim/boundary_services.gd")
const Network := preload("res://tools/tt_builder/check/network.gd")
static var _world: RailWorld

## The railway of the 733-train day: every further line on, line A and line B among them, but not the
## one into Chennai, which begins where the portal beyond Tamaraipadi is.
static func on() -> void:
	Kerala.todays_railway(false); Kerala.chennai_line = false

static func off() -> void:
	Kerala.todays_railway()

func world() -> RailWorld:
	if _world == null:
		on(); _world = Kerala.build(true); off()
	return _world

func _st(w: RailWorld, code: String) -> Dictionary:
	return Frames.by_code(w, code)

func _road(w: RailWorld, code: String, lane: String) -> String:
	var st := _st(w, code)
	for road: String in st.platform_tracks:
		if st.platform_details[road].lane == lane and not st.platform_details[road].get("storage", false): return road
	return st.platform_tracks[0]

func _reach(w: RailWorld, from: String, from_dir: int, to: String, to_dir: int) -> float:
	return w._stop_distance(from, from_dir, w.graph.edges[from].length * .5, {block=to, direction=to_dir, s=w.graph.edges[to].length * .5}, [])

func test_the_line_is_built_with_the_others_and_its_switch_leaves_it_out():
	if Kerala.switch_on("dindigul_line"): return "dindigul_line is on with today's railway"
	Kerala.todays_railway(false)
	if not Kerala.switch_on("dindigul_line"): return "dindigul_line is off with the shipped railway"
	Kerala.dindigul_line = false
	var w := Kerala.build(true)
	off()
	if w.scenery.lines.any(func(l): return str(l.id) in ["dindigul", "nagercoil_bypass"]): return "Line A built with its switch off"
	if not _st(w, "TEN").is_empty() or not _st(w, "NBPA").is_empty(): return "Line A's stations on the railway without it"
	if w.graph.edges.has("NCJ_TXOVER") or not w.graph.nodes.has("NCJ_LD") or absf(float(w.graph.nodes.NCJ_LD.chainage) - (float(_st(w, "NCJ").s) - 629.5)) > .5:
		return "Nagercoil Jn's north end is not today's"
	return true

func test_line_a_builds_with_its_stations_cabins_portal_and_depots():
	var w := world()
	var ids: Array = w.scenery.lines.map(func(l): return l.id)
	if not ("dindigul" in ids and "nagercoil_bypass" in ids): return "Lines " + str(ids)
	var codes: Array = w.stations.map(func(s): return s.code)
	var a: Array = codes.filter(func(c): return str(_st(w, c).get("line", "")) == "dindigul")
	if a.size() != 37 or a[0] != "NBPB" or a[1] != "THX" or a[-2] != "DG" or a[-1] != "TMP": return "Line A stations " + str(a)
	for c in ["TEN", "MEJ", "VPT", "MDU", "KQN", "DG"]:
		if not c in a: return "No " + c
	if codes.find("NBPA") != codes.find("NJT") + 1 or codes.find("NCJ") != codes.find("NBPA") + 1: return "NBPA not between NJT and NCJ"
	var slots: Array = Frames.of(w).map(func(f): return int(f.slot))
	for k in [11, 12, 13, 14]:
		if not k in slots: return "No frame for slot %d: %s" % [k, slots]
	var portals := Boundary.portals(w)
	for road in ["NCJ_PORTAL_D", "NCJ_PORTAL_U", "TMP_PORTAL_D", "TMP_PORTAL_U", "CLT_PORTAL_D", "CBE_PORTAL_D"]:
		if not portals.has(road): return "No portal " + road
	if portals.TMP_PORTAL_D.kind != "exit" or portals.TMP_PORTAL_U.kind != "entry": return "Tamaraipadi portal the wrong way"
	for c in ["TEN", "MDU"]:
		var roads: Array = w.depots.keys().filter(func(r): return str(r).begins_with(c + "_DEPOT_"))
		if roads.size() < 8: return "%s stabling %d roads" % [c, roads.size()]
		if not roads.any(func(r): return w.signals.has(str(r) + "-X")): return c + " has no depot exit signal"
	# Every line A station has its two running lines and at least one platform face each way.
	for c in a:
		var st := _st(w, c)
		if st.get("cabin", false): continue
		# On a road of the lane the direction runs on (the dispatcher receives a train there).
		for d in [1, -1]:
			var lane := "D" if d > 0 else "U"
			if not st.platform_tracks.any(func(r): return float(st.platform_details[r].platform_width) > 0 and w.graph.allows(r, d) and st.platform_details[r].lane == lane): return "%s has no platform face on its %s lane" % [c, lane]
	return true

func test_routes_over_line_a_the_bypass_and_the_splits():
	var w := world()
	var cases := [
		# Nagercoil Jn's Down-side roads to and from line A (the junction is at the Down fan).
		[_road(w, "NCJ", "D"), -1, _road(w, "THX", "D"), 1], [_road(w, "THX", "U"), -1, _road(w, "NCJ", "D"), 1],
		# The bypass, both ways, without Nagercoil Jn.
		[_road(w, "NJT", "D"), 1, _road(w, "THX", "D"), 1], [_road(w, "THX", "U"), -1, _road(w, "NJT", "U"), -1],
		# The whole line, both ways (through both splits).
		[_road(w, "THX", "D"), 1, _road(w, "TMP", "D"), 1], [_road(w, "TMP", "U"), -1, _road(w, "THX", "U"), -1],
		# Line A to Nagercoil Jn and on to its portal (Kanniyakumari), and back.
		[_road(w, "THX", "U"), -1, "NCJ_PORTAL_D", 1], ["NCJ_PORTAL_U", -1, _road(w, "THX", "D"), 1],
		# Tamaraipadi's portal out and in.
		[_road(w, "TMP", "D"), 1, "TMP_PORTAL_D", 1], ["TMP_PORTAL_U", -1, _road(w, "DG", "U"), -1]]
	for c in cases:
		if not is_finite(_reach(w, c[0], c[1], c[2], c[3])): return "No route %s (%d) to %s (%d)" % c
	# The bypass is shorter than reversing at Nagercoil Jn.
	var bypass := _reach(w, _road(w, "NJT", "D"), 1, _road(w, "THX", "D"), 1)
	if bypass > 14000.0: return "Nagercoil Town to Tovalai %.0f m by the bypass" % bypass
	# The line is as long as the mapped one (299.96 km of axis; the official NCJ - DG 291.90 km).
	var whole := _reach(w, _road(w, "THX", "D"), 1, _road(w, "DG", "D"), 1)
	if whole < 275000.0 or whole > 290000.0: return "Tovalai to Dindigul %.0f m" % whole
	return true

func test_the_timetable_checks_road_model_builds_with_line_a():
	var m := Network.from_world(world())
	if m.is_empty(): return "No model"
	var text := var_to_str(m.keys())
	var roads: Dictionary = m.get("roads", {})
	if roads.is_empty(): return "Model keys " + text
	var w := world()
	for c in ["THX", "TEN", "MDU", "DG", "TMP", "NBPA", "NBPB"]:
		for r: String in _st(w, c).platform_tracks:
			if not roads.has(r): return "Road %s of %s not in the model" % [r, c]
	# Runs from line A's roads to the next stations' roads, both ways and through the bypass.
	for c in [["TEN", "D", 1], ["TEN", "U", -1], ["NBPA", "D", 1], ["NBPB", "U", -1], ["DG", "D", 1]]:
		var found: Array = m.links.get(_road(w, c[0], c[1]) + "|" + str(c[2]), [])
		if found.is_empty(): return "No runs from %s %s" % [c[0], c[1]]
	return true

## A service over `calls` ([code or portal road, direction]), each call on the first road
## with a face (or the cabin's road) reachable from the call before and reaching the next.
func _service(w: RailWorld, id: String, calls: Array, departure: String, entry: bool = true, stock: String = "lhb") -> Dictionary:
	var t := Train.new(id, 1)
	var rake: String = preload("res://sim/stock/ported_stock.gd").profiles(stock)[0]
	preload("res://sim/stock/ported_stock.gd").configure(t, stock, rake)
	var stops := []
	var minutes := 0.0
	for i in calls.size():
		var code: String = calls[i][0]; var dir: int = calls[i][1]
		var portal := w.graph.edges.has(code)
		var candidates: Array = [code] if portal else _st(w, code).platform_tracks.filter(func(r):
			var d: Dictionary = _st(w, code).platform_details[r]
			return w.graph.allows(r, dir) and not d.get("storage", false) and float(d.platform_width) > 0 and Berth.capacity(w, r) >= t.length)
		# The road that makes the way in and on shortest (a road on the wrong side of a
		# junction reaches the next call only the long way round the railway).
		var chosen := ""; var reach := 0.0; var best := INF
		for r: String in candidates:
			var at := Berth.marker(w, t, r, dir)
			var into := 0.0
			if not stops.is_empty():
				into = w._stop_distance(stops[-1].block, stops[-1].direction, stops[-1].position_m, {block=r, direction=dir, s=at}, [])
				if is_inf(into): continue
			var onward := 0.0
			if i + 1 < calls.size():
				var nxt: String = calls[i + 1][0]; var nd: int = calls[i + 1][1]
				var goals: Array = [nxt] if w.graph.edges.has(nxt) else _st(w, nxt).platform_tracks.filter(func(o): return w.graph.allows(o, nd))
				onward = INF
				for o: String in goals:onward = minf(onward, w._stop_distance(r, dir, at, {block=o, direction=nd, s=w.graph.edges[o].length * .5}, []))
				if is_inf(onward): continue
			if into + onward < best:
				best = into + onward; chosen = r; reach = into
		if chosen.is_empty(): return {}
		if i > 0: minutes += reach / 1000.0 + (0.0 if i == 1 else 1.0)
		var stop := {name=code if portal else str(_st(w, code).name), block=chosen, direction=dir, dwell_minutes=0.0 if portal or i == 0 or i == calls.size() - 1 else 1.0,
			minutes_from_origin=snappedf(minutes, .1), position_m=Berth.marker(w, t, chosen, dir)}
		if portal: stop.boundary = "entry" if i == 0 else "exit"
		stops.append(stop)
	for s in stops: s.erase("position_m")
	return {id=id, name=id + " line A trial", stock=stock, rake=rake, scheduled_entry=entry, departure=departure, day=1, stops=stops,
		journey={origin=str(stops[0].name), destination=str(stops[-1].name), category="mail"}}

## Trains over the whole line both ways and over the bypass, one from beyond Tamaraipadi
## to Thiruvananthapuram Central and one to Kanniyakumari (out by Nagercoil Jn's portal),
## run by the dispatcher without events.
func test_trains_run_line_a_both_ways_over_the_bypass_and_through_the_portals():
	if not RailWorld.native_core: return "Run with TRAIN_GAME_NATIVE_CORE=1"
	var w := world()
	var plan := [
		["A1", [["TMP_PORTAL_U", -1], ["DG", -1], ["MDU", -1], ["TEN", -1], ["NJT", -1], ["TVC", -1]], "05:00"],
		["A2", [["TVC", 1], ["NJT", 1], ["TEN", 1], ["MDU", 1], ["DG", 1], ["TMP_PORTAL_D", 1]], "05:10"],
		["A3", [["TMP_PORTAL_U", -1], ["MDU", -1], ["TEN", -1], ["NCJ", 1], ["NCJ_PORTAL_D", 1]], "05:30"],
		# Standing at Nagercoil Jn from the start: a depot start there would put the rake on the
		# highest-numbered free platform, and only the Down side's roads reach line A
		# (docs/extension-plan.md, "Line A as built").
		["A4", [["NCJ", -1], ["TEN", 1], ["MDU", 1], ["DG", 1]], "05:20", false],
		["A5", [["DG", -1], ["MDU", -1], ["TEN", -1], ["NCJ", 1]], "05:40"]]
	var services := []
	for p in plan:
		var s := _service(w, p[0], p[1], p[2], p[3] if p.size() > 3 else true)
		if s.is_empty(): return "No service " + str(p[0])
		services.append(s)
	on()
	var built := Pack.build({format="train-game-services", version=1, layout="kerala_coast", boundary_network=true, layout_signature=Pack.signature(w),
		name="Line A trial", world_start="04:55", day=1, services=services})
	off()
	if not built.ok: return built.reason
	var r := Trial.audit(built.world, 9.0 * 3600.0, .5)
	if not r.events.is_empty(): return "Events: " + str(r.events.slice(0, 4))
	if r.finished.size() != r.trains: return "Finished %s of %d by %s; longest waits %s" % [r.finished, r.trains, r.clock, r.longest]
	if not r.overspeed.is_empty(): return "Overspeed: " + str(r.overspeed.slice(0, 3))
	# A1 and A2 ran over the bypass, A3 and A5 into Nagercoil Jn from line A.
	for id in ["A1", "A2"]:
		if not r.edges[id].keys().any(func(e): return str(e).begins_with("NBPA_NBPB")): return id + " did not take the bypass"
		if r.edges[id].keys().any(func(e): return str(e).begins_with("NCJ_P")): return id + " ran through Nagercoil Jn"
	for id in ["A3", "A5"]:
		if not r.edges[id].keys().any(func(e): return str(e).begins_with("NCJ_TLEAD")): return id + " did not come in by line A's junction"
	return true

## The day's planner (tools/timetables/kerala_overtakes.gd) finds line A's portal by its
## station and routes Nagercoil Town - Tovalai by the bypass, Nagercoil Jn - Tovalai by
## line A's junction (its JUNCTION_LINKS for the line, used only when it is built).
func test_the_planner_knows_line_a():
	const Overtakes := preload("res://tools/timetables/kerala_overtakes.gd")
	var w := world()
	if Overtakes.portal_of(w, "@TMP") != ["TMP", 1]: return "@TMP gives " + str(Overtakes.portal_of(w, "@TMP"))
	if Overtakes.portal_of(w, "@S") != ["NCJ", 1]: return "@S changed"
	var adj := Overtakes._station_graph(w)
	var codes: Array = w.stations.map(func(s): return s.code)
	var via: Array = Overtakes._shortest(adj, codes.find("NJT"), codes.find("THX")).map(func(i): return w.stations[i].code)
	if via != ["NJT", "NBPA", "NBPB", "THX"]: return "Nagercoil Town to Tovalai by " + str(via)
	via = Overtakes._shortest(adj, codes.find("NCJ"), codes.find("THX")).map(func(i): return w.stations[i].code)
	if via != ["NCJ", "NBPB", "THX"]: return "Nagercoil Jn to Tovalai by " + str(via)
	via = Overtakes._shortest(adj, codes.find("TVC"), codes.find("DG")).map(func(i): return w.stations[i].code)
	if "NCJ" in via or not "TEN" in via: return "Thiruvananthapuram to Dindigul by " + str(via)
	return true

## The stub lines built with line A (its companions; tools/maps/dindigul_line.py stubs): each
## from its junction station along the mapped branch to its first station and a portal
## beyond. Trains run out through each portal and in through it, by the dispatcher, without
## events; the planner names each portal by its station.
## [junction station, the stub's station, the stock]. Full-length trains; Madurai is laid
## whole from the map (its `plan`), so the Manamadurai trains call there on its east-side
## roads (docs/extension-plan.md 9g), and Tirunelveli too, so the Tenkasi trains call there
## on its west-side roads (9i).
const STUBS := {karur = ["DG", "KUTR", "lhb"], manamadurai = ["MDU", "MES", "lhb"], tuticorin = ["MEJ", "PYM", "lhb"],
	tiruchendur = ["TEN", "PCO", "lhb"], tenkasi = ["TEN", "TYT", "lhb"]}
func test_stub_lines_have_portals_and_trains_run_through_them_both_ways():
	if not RailWorld.native_core: return "Run with TRAIN_GAME_NATIVE_CORE=1"
	const Overtakes := preload("res://tools/timetables/kerala_overtakes.gd")
	var w := world()
	var ids: Array = w.scenery.lines.map(func(l): return str(l.id))
	var plan := []
	var k := 0
	for id: String in STUBS:
		if not id in ids: return "Stub %s not built: lines %s" % [id, ids]
		var line: Dictionary = w.scenery.lines[ids.find(id)]
		var j: String = STUBS[id][0]; var t: String = STUBS[id][1]
		if str(line.junctions[0].station) != j or line.codes != [t]: return "%s: %s %s" % [id, line.junctions[0].station, line.codes]
		if Overtakes.portal_of(w, "@" + t) != [t, 1]: return "@%s gives %s" % [t, Overtakes.portal_of(w, "@" + t)]
		# The train runs to the junction station along line A in the sense that leaves by the throat.
		var sense: int = -1 if str(line.junctions[0].throat) == "L" else 1
		# (a station with signals: a service cannot start at a halt)
		var prev: Dictionary = Frames.neighbour(w, _st(w, j), -sense)
		while prev.get("through_halt", false): prev = Frames.neighbour(w, prev, -sense)
		var before: String = prev.code
		var out_calls: Array = [[before, sense], [j, sense], [t, 1], [t + "_PORTAL_D", 1]]
		var in_calls: Array = [[t + "_PORTAL_U", -1], [t, -1], [j, -sense], [before, -sense]]
		plan.append(["O%d" % k, out_calls, "%02d:%02d" % [(300 + k * 10) / 60, (300 + k * 10) % 60], STUBS[id][2]])
		plan.append(["I%d" % k, in_calls, "%02d:%02d" % [(390 + k * 10) / 60, (390 + k * 10) % 60], STUBS[id][2]])
		k += 1
	var services := []
	for p in plan:
		var s := _service(w, p[0], p[1], p[2], true, p[3])
		if s.is_empty(): return "No service %s %s" % [p[0], p[1]]
		services.append(s)
	on()
	var built := Pack.build({format="train-game-services", version=1, layout="kerala_coast", boundary_network=true, layout_signature=Pack.signature(w),
		name="Line A stubs trial", world_start="04:55", day=1, services=services})
	off()
	if not built.ok: return built.reason
	var r := Trial.audit(built.world, 4.0 * 3600.0, .5)
	if not r.events.is_empty(): return "Events: " + str(r.events.slice(0, 4))
	if r.finished.size() != r.trains: return "Finished %s of %d by %s; longest waits %s" % [r.finished, r.trains, r.clock, r.longest]
	if not r.overspeed.is_empty(): return "Overspeed: " + str(r.overspeed.slice(0, 3))
	return true

## Madurai laid whole from the mapped track (its `plan`, tools/maps/dindigul_line.py
## station_plan, docs/extension-plan.md 9g): roads with a platform and room for the longest
## train (565 m) between their starters, from which a train leaves towards Tirunelveli
## (Tirupparankundram), towards Dindigul (Koodal Nagar) and onto the Manamadurai stub, and on
## which one arrives from each.
func test_madurai_is_laid_whole_and_full_length_trains_call_from_every_side():
	var w := world()
	var mdu := _st(w, "MDU")
	if not mdu.has("plan"): return "Madurai is not laid as a plan"
	var longest := 565.0
	var full: Array = mdu.platform_tracks.filter(func(r): return float(mdu.platform_details[r].platform_width) > 0 and Berth.capacity(w, r) >= longest)
	if full.size() < 4: return "Roads for a full-length train: %s" % [full]
	# [station, the direction on Madurai's roads leaving for it, and arriving from it]
	for side in [["TDN", -1, 1], ["KON", 1, -1], ["MES", -1, 1]]:
		var other := _st(w, side[0])
		var out_ok := false; var in_ok := false
		for r in full:
			for o in other.platform_tracks:
				for od in [-1, 1]:
					if w.graph.allows(r, side[1]) and w.graph.allows(o, od) and _reach(w, r, side[1], o, od) < 20000.0: out_ok = true
					if w.graph.allows(o, od) and w.graph.allows(r, side[2]) and _reach(w, o, od, r, side[2]) < 20000.0: in_ok = true
		if not (out_ok and in_ok): return "%s: leaving %s, arriving %s on the full-length roads %s" % [side[0], out_ok, in_ok, full]
	return true

## Nagercoil Jn reaches line A from every road (docs/extension-plan.md 9i): the junction is
## at the Down fan and a crossover from the Up lane just outside its fan comes onto the
## Down lane before the joint (`cross_from_other`). Every road leaving towards
## Thiruvananthapuram reaches Tirunelveli by line A (about 74 km, not round the coast),
## a train from the Kanniyakumari portal too, and a train standing on an Up-side road runs
## out over the crossover onto line A.
func test_every_nagercoil_road_and_the_kanniyakumari_portal_reach_line_a():
	if not RailWorld.native_core: return "Run with TRAIN_GAME_NATIVE_CORE=1"
	var w := world()
	var ncj := _st(w, "NCJ")
	var ten := _st(w, "TEN")
	var far := func(from: String, from_dir: int, from_s: float) -> float:
		var best := INF
		for o: String in ten.platform_tracks:
			if w.graph.allows(o, 1): best = minf(best, w._stop_distance(from, from_dir, from_s, {block=o, direction=1, s=w.graph.edges[o].length * .5}, []))
		return best
	for r: String in ncj.platform_tracks:
		if not w.graph.allows(r, -1): continue
		var d: float = far.call(r, -1, w.graph.edges[r].length * .5)
		if d > 80000.0: return "%s reaches Tirunelveli only by %.0f m" % [r, d]
	var from_portal: float = far.call("NCJ_PORTAL_U", -1, 10.0)
	if from_portal > 85000.0: return "From the Kanniyakumari portal %.0f m" % from_portal
	# (a sixteen-car Vande Bharat: the Up-side loops hold about 490 m between their starters)
	var s := _service(w, "N5", [["NCJ", -1], ["TEN", 1]], "05:00", false, "vb16")
	if s.is_empty(): return "No service"
	s.stops[0].block = "NCJ_P5"
	on()
	var built := Pack.build({format="train-game-services", version=1, layout="kerala_coast", boundary_network=true, layout_signature=Pack.signature(w),
		name="Nagercoil Up side", world_start="04:55", day=1, services=[s]})
	off()
	if not built.ok: return built.reason
	var r := Trial.audit(built.world, 2.0 * 3600.0, .5)
	if not r.events.is_empty(): return "Events: " + str(r.events.slice(0, 4))
	if not "N5" in r.finished: return "Not finished by %s" % r.clock
	if not r.edges.N5.has("NCJ_TXOVER"): return "Did not cross over: %s" % [r.edges.N5.keys().slice(0, 8)]
	return true

## Tirunelveli laid whole from the mapped track (its `plan`, 9i): every road takes the
## longest train (565 m) between its starters, leaving towards Nagercoil and towards Madurai
## and arriving from both; the Tenkasi stub is reached from more than one of them.
func test_tirunelveli_is_laid_whole_and_takes_full_length_trains_both_ways():
	var w := world()
	var ten := _st(w, "TEN")
	if not ten.has("plan"): return "Tirunelveli is not laid as a plan"
	var full: Array = ten.platform_tracks.filter(func(r): return float(ten.platform_details[r].platform_width) > 0 and Berth.capacity(w, r) >= 565.0)
	if full.size() < 4: return "Full-length roads: %s" % [full]
	for side in [["MP", -1, 1], ["TAY", 1, -1]]:
		var other := _st(w, side[0])
		for want in [side[1], side[2]]:
			var roads := full.filter(func(r):
				if not w.graph.allows(r, want): return false
				for o: String in other.platform_tracks:
					for od in [-1, 1]:
						if not w.graph.allows(o, od): continue
						var d: float = _reach(w, r, want, o, od) if want == side[1] else _reach(w, o, od, r, want)
						if d < 20000.0: return true
				return false)
			if roads.size() < 2: return "%s %+d: only %s" % [side[0], want, roads]
	var to_tenkasi := full.filter(func(r):
		for o: String in _st(w, "TYT").platform_tracks:
			if w.graph.allows(r, -1) and w.graph.allows(o, 1) and _reach(w, r, -1, o, 1) < 20000.0: return true
		return false)
	if to_tenkasi.size() < 2: return "Full-length roads to Tenkasi: %s" % [to_tenkasi]
	return true

## The Tamil Nadu look (game/scenery_regions.gd): with line A off, exactly today's (the
## straight border at Walayar, only near the Palakkad line); with it on, Tamil Nadu by its
## mapped border (data/terrain/tamil_nadu.json): Kanniyakumari district on the coast
## (Nagercoil Town, Nagercoil Jn), all of line A and its stubs, Coimbatore; not Kerala.
func test_the_tamil_nadu_look_follows_the_mapped_border_only_with_line_a():
	const Regions := preload("res://game/scenery_regions.gd")
	Kerala.todays_railway(false)
	Kerala.dindigul_line = false; Kerala.pollachi_line = false
	var today := Kerala.build(true)
	var at := func(w: RailWorld, code: String) -> Vector3: return _st(w, code).origin
	var before := {}
	for code in ["TVC", "NJT", "NCJ", "PGT", "CBE", "ERS"]:
		var p: Vector3 = at.call(today, code)
		before[code] = Regions.tamil_nadu(p.x, p.z)
	off()
	if before.NJT != 0.0 or before.NCJ != 0.0 or before.TVC != 0.0: return "Today's look changed: %s" % before
	var w := world()
	on()
	var want := {TVC = 0.0, ERS = 0.0, PGT = 0.0, NJT = 1.0, NCJ = 1.0, CBE = 1.0, TEN = 1.0, MDU = 1.0, DG = 1.0, PCO = 1.0, KUTR = 1.0}
	var got := {}
	for code in want:
		var p: Vector3 = at.call(w, code)
		got[code] = Regions.tamil_nadu(p.x, p.z)
	var country: float = Regions.tamil_country(at.call(w, "NJT").x, at.call(w, "NJT").z)
	off()
	Regions.tamil_nadu(0.0, 0.0) # back to today's data for the tests after this one
	for code in want:
		if absf(float(got[code]) - float(want[code])) > .01: return "With line A, %s is %.2f Tamil Nadu (want %.0f): %s" % [code, got[code], want[code], got]
	if country < .99: return "Nagercoil Town's houses are not Tamil Nadu's: %.2f" % country
	return true
