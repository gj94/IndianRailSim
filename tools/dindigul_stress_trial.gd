extends SceneTree
## A stress trial of line A (docs/extension-plan.md 9h): about two hours of made-up traffic
## over the whole line both ways (stopping trains, expresses, a Vande Bharat each way, trains
## over the Nagercoil bypass, to and from every portal, starts from the Tirunelveli and Madurai
## depots), run by the dispatcher with line A on. Not the operating day: its services are
## written here and nothing is sealed. Reports every train's waits (outside booked dwells),
## where it stood, the overtakes (one train passing another between two calls of both), and
## any stand-off (nothing moving while trains are unfinished).
##   TRAIN_GAME_NATIVE_CORE=1 godot --headless --path . --script res://tools/dindigul_stress_trial.gd [-- --hours=7]
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const Frames := preload("res://sim/line_frames.gd")
const Pack := preload("res://sim/service_pack.gd")
const Workings := preload("res://sim/depot_workings.gd")

var T: Object

func _stations(w: RailWorld, from: String, to: String) -> Array:
	var codes: Array = []
	for l in w.scenery.lines:
		if str(l.id) == "dindigul": codes = l.codes
	var a := codes.find(from); var b := codes.find(to)
	var out: Array = codes.slice(mini(a, b), maxi(a, b) + 1)
	if a > b: out.reverse()
	return out

func _all_stations(w: RailWorld, from: String, to: String, dir: int) -> Array:
	return _stations(w, from, to).map(func(c): return [c, dir])

func _init() -> void:
	var hours := 7.0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--hours="): hours = float(a.split("=")[1])
	T = load("res://tests/test_dindigul_line.gd").new()
	var w: RailWorld = T.world()
	var plan := [
		# Down (towards Dindigul)
		["D01 stopping TEN-MDU", "memu3", "05:00", false, _all_stations(w, "TEN", "MDU", 1)],
		["D02 express TVC-beyond DG (bypass)", "lhb", "05:05", true, [["TVC", 1], ["NJT", 1], ["TEN", 1], ["VPT", 1], ["MDU", 1], ["DG", 1], ["TMP_PORTAL_D", 1]]],
		["D03 Vande Bharat TEN-beyond DG", "vb16", "05:25", false, [["TEN", 1], ["VPT", 1], ["MDU", 1], ["DG", 1], ["TMP_PORTAL_D", 1]]],
		["D04 express Kanniyakumari-beyond DG", "lhb", "05:15", true, [["NCJ_PORTAL_U", -1], ["NCJ", -1], ["TEN", 1], ["KPM", 1], ["VPT", 1], ["MDU", 1], ["DG", 1], ["TMP_PORTAL_D", 1]]],
		["D05 express Tiruchendur-MDU-Karur", "lhb", "05:40", true, [["PCO_PORTAL_U", -1], ["PCO", -1], ["TEN", 1], ["MDU", 1], ["DG", 1], ["KUTR", 1], ["KUTR_PORTAL_D", 1]]],
		# (on beyond Dindigul: no depot there, so a train does not end there)
		["D06 stopping MDU-DG and on", "memu3", "05:30", false, _all_stations(w, "MDU", "DG", 1) + [["TMP_PORTAL_D", 1]]],
		["D07 Manamadurai-MDU-DG express", "lhb", "06:00", true, [["MES_PORTAL_U", -1], ["MES", -1], ["MDU", 1], ["DG", 1], ["TMP_PORTAL_D", 1]]],
		["D08 Tuticorin-MDU passenger", "demu", "06:10", true, [["PYM_PORTAL_U", -1], ["PYM", -1], ["MEJ", 1], ["KDU", 1], ["KPM", 1], ["VPT", 1], ["MDU", 1]]],
		["D09 express NCJ-MDU", "icf", "06:30", true, [["NCJ", -1], ["TEN", 1], ["MDU", 1]]],
		# Made possible by phase 6: Tirunelveli laid whole (full-length to Tenkasi) and
		# Nagercoil Jn's Up side reaching line A.
		["U11 express MDU-Tenkasi", "lhb", "06:05", true, [["MDU", -1], ["TEN", -1], ["TYT", 1], ["TYT_PORTAL_D", 1]]],
		["D11 express NCJ (standing, Up side)-DG", "lhb", "05:10", false, [["NCJ", -1], ["TEN", 1], ["MDU", 1], ["DG", 1], ["TMP_PORTAL_D", 1]]],
		# Up (towards Nagercoil)
		["U01 stopping DG-MDU", "memu3", "05:00", true, _all_stations(w, "DG", "MDU", -1)],
		["U02 express beyond DG-TVC (bypass)", "lhb", "05:10", true, [["TMP_PORTAL_U", -1], ["DG", -1], ["MDU", -1], ["VPT", -1], ["TEN", -1], ["NJT", -1], ["TVC", -1]]],
		["U03 Vande Bharat beyond DG-TEN", "vb16", "05:35", true, [["TMP_PORTAL_U", -1], ["DG", -1], ["MDU", -1], ["VPT", -1], ["TEN", -1]]],
		["U04 express beyond DG-Kanniyakumari", "lhb", "05:50", true, [["TMP_PORTAL_U", -1], ["DG", -1], ["MDU", -1], ["TEN", -1], ["NCJ", 1], ["NCJ_PORTAL_D", 1]]],
		["U05 stopping MDU-TEN", "memu3", "05:20", false, _all_stations(w, "MDU", "TEN", -1)],
		["U06 Karur-MDU-Manamadurai", "lhb", "06:00", true, [["KUTR_PORTAL_U", -1], ["KUTR", -1], ["DG", -1], ["MDU", -1], ["MES", 1], ["MES_PORTAL_D", 1]]],
		["U07 MDU-Tuticorin passenger", "demu", "06:20", true, [["MDU", -1], ["VPT", -1], ["KPM", -1], ["KDU", -1], ["MEJ", -1], ["PYM", 1], ["PYM_PORTAL_D", 1]]],
		["U08 TEN-Tenkasi passenger", "demu", "06:15", false, [["TEN", -1], ["TYT", 1], ["TYT_PORTAL_D", 1]]],
		["U09 express MDU-NCJ", "icf", "06:40", true, [["MDU", -1], ["TEN", -1], ["NCJ", 1]]],
		["U10 express Tenkasi-MDU", "lhb", "06:30", true, [["TYT_PORTAL_U", -1], ["TYT", -1], ["TEN", 1], ["MDU", 1]]]]
	var services := []
	var ids := {}
	for p in plan:
		var id: String = str(p[0]).split(" ")[0]
		var s: Dictionary = T._service(w, id, p[4], p[2], p[3], p[1])
		if s.is_empty():
			print("NO SERVICE ", p[0], " ", p[4]); quit(1); return
		if not bool(p[3]): _own_origin(w, s, services)
		s.name = str(p[0]); s.journey.category = "local" if str(p[1]) in ["memu3", "demu"] else ("vb" if str(p[1]).begins_with("vb") else "mail")
		# The booking: the test's helper books a minute a kilometre (60 km/h); a stopping train
		# is booked at 50 km/h, an express at 80, the Vande Bharat at 95 (dwells a minute).
		var kmh := 50.0 if s.journey.category == "local" else (95.0 if s.journey.category == "vb" else 80.0)
		var calls_before := 0
		for st in s.stops:
			var dwells := maxf(0.0, calls_before - 1.0)
			st.minutes_from_origin = snappedf((float(st.minutes_from_origin) - dwells) * 60.0 / kmh + dwells, .1)
			calls_before += 1
		print("BOOK %s %s" % [id, " ".join(s.stops.map(func(x): return "%s/%s%+d@%.0f" % [x.name, x.block, x.direction, x.minutes_from_origin]))])
		services.append(s); ids[id] = p
	T.on()
	var built := Pack.build({format="train-game-services", version=1, layout="kerala_coast", boundary_network=true, layout_signature=Pack.signature(w),
		name="Line A stress trial", world_start="04:55", day=1, services=services})
	T.off()
	if not built.ok:
		print("NOT BUILT ", built.reason); quit(1); return
	var r := _run(built.world, hours * 3600.0, 0.5)
	_report(built.world, r, ids)
	quit()

## A train standing at its first call from the start takes a road no other such train holds
## (the nearest the shortest way on, as the test's booking).
func _own_origin(w: RailWorld, s: Dictionary, services: Array) -> void:
	var held := services.filter(func(o): return not o.scheduled_entry).map(func(o): return o.stops[0].block)
	if not s.stops[0].block in held: return
	var first: Dictionary = s.stops[0]; var nxt: Dictionary = s.stops[1]
	var st: Dictionary = Frames.platform_station(w, first.block)
	var best := INF
	for r: String in st.platform_tracks:
		if r in held or not w.graph.allows(r, first.direction) or float(st.platform_details[r].platform_width) <= 0.0: continue
		var d: float = w._stop_distance(r, first.direction, w.graph.edges[r].length * .5, {block=nxt.block, direction=nxt.direction, s=w.graph.edges[nxt.block].length * .5}, [])
		if d < best: best = d; first.block = r

func _run(w: RailWorld, seconds: float, dt: float) -> Dictionary:
	w.dispatcher().enabled = true
	var elapsed := 0.0
	var waits := {}      # train -> current wait (s)
	var total := {}      # train -> total waiting (s)
	var stands := []     # [train, seconds, where, clock] for each wait over a minute
	var calls := {}      # train -> [[station code, clock s entering its roads]]
	var last_move := 0.0
	var standoff := {}
	var started := Time.get_ticks_msec()
	while elapsed < seconds:
		w.step(dt)
		elapsed += dt
		var all_done := true
		var moved := false
		for t: Train in w.trains.values():
			if not Workings.finished(w, t): all_done = false
			if t.lifecycle != "active": continue
			var head: String = t.path[0].edge
			var st: Dictionary = Frames.platform_station(w, head)
			if not st.is_empty():
				var seq: Array = calls.get(t.id, [])
				if seq.is_empty() or seq[-1][0] != st.code: seq.append([st.code, w.clock_seconds()])
				calls[t.id] = seq
			var standing: bool = t.speed < .05 and not (t.timetable != null and t.timetable.at_stop and w.clock_seconds() < t.timetable.release_time()) and not Workings.finished(w, t)
			if t.speed >= .05: moved = true
			if standing:
				waits[t.id] = waits.get(t.id, 0.0) + dt
				# A wait reaching ten minutes: where every other train is, to see what holds it.
				if waits[t.id] >= 600.0 and waits[t.id] < 600.0 + dt:
					print("HELD %s at %s %s; others: %s" % [t.id, head, w.clock_text(), ", ".join(w.trains.values().filter(func(o): return o != t and o.lifecycle == "active").map(func(o): return "%s %s %.0f km/h%s" % [o.id, o.path[0].edge, o.speed * 3.6, " (done)" if o.service_complete else ""]))])
				total[t.id] = total.get(t.id, 0.0) + dt
			else:
				if waits.get(t.id, 0.0) >= 60.0: stands.append([t.id, waits[t.id], str(st.get("code", head)), w.clock_text()])
				waits[t.id] = 0.0
		if moved: last_move = elapsed
		elif not all_done and elapsed - last_move > 1800.0 and standoff.is_empty():
			standoff = {clock = w.clock_text(), trains = w.trains.values().filter(func(t): return not Workings.finished(w, t)).map(func(t): return "%s on %s" % [t.id, t.path[0].edge if t.lifecycle == "active" else t.lifecycle])}
			break
		if all_done: break
	for id in waits:
		if waits[id] >= 60.0: stands.append([id, waits[id], "(still standing)", w.clock_text()])
	return {total = total, stands = stands, calls = calls, standoff = standoff, clock = w.clock_text(), events = w.events.map(func(e): return "%s %s %s" % [e.kind, e.train, e.text]),
		finished = w.trains.values().filter(func(t): return t.service_complete).map(func(t): return t.id), trains = w.trains.size(), wall = (Time.get_ticks_msec() - started) / 1000.0}

func _report(w: RailWorld, r: Dictionary, ids: Dictionary) -> void:
	print("STRESS clock %s, %d of %d finished, %.0f s of CPU" % [r.clock, r.finished.size(), r.trains, r.wall])
	print("EVENTS %d %s" % [r.events.size(), r.events.slice(0, 6)])
	print("STANDOFF ", r.standoff if not r.standoff.is_empty() else "none")
	var keys := ids.keys(); keys.sort()
	for id in keys:
		var seq: Array = r.calls.get(id, [])
		print("TRAIN %-4s %-40s waits %5.1f min  %s  path %s" % [id, ids[id][0], r.total.get(id, 0.0) / 60.0, "finished" if id in r.finished else "NOT FINISHED",
			" ".join(seq.map(func(c): return "%s@%s" % [c[0], _hhmm(c[1])]))])
	r.stands.sort_custom(func(a, b): return a[1] > b[1])
	for s in r.stands: print("WAIT %-4s %5.1f min at %s until %s" % [s[0], s[1] / 60.0, s[2], s[3]])
	# Overtakes: two trains with the same two calls in a row, in the other order at the second.
	var names: Array = r.calls.keys()
	for i in names.size():
		for j in names.size():
			if i == j: continue
			var a: Array = r.calls[names[i]]; var b: Array = r.calls[names[j]]
			var at_b := {}
			for c in b: at_b[c[0]] = c[1]
			for k in range(a.size() - 1):
				var x: String = a[k][0]; var y: String = a[k + 1][0]
				if not (at_b.has(x) and at_b.has(y)): continue
				# same sense: both reach x before y
				if at_b[x] > at_b[y]: continue
				if a[k][1] < at_b[x] and a[k + 1][1] > at_b[y]:
					print("OVERTAKE %s passed %s between %s and %s (%s, %s)" % [names[j], names[i], x, y, _hhmm(at_b[x]), _hhmm(at_b[y])])

func _hhmm(s: float) -> String:
	var m := int(s / 60.0)
	return "%02d:%02d" % [(m / 60) % 24, m % 60]
