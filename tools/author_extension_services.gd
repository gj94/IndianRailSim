extends SceneTree
## Adds the services of the Madurai and Pollachi lines (tools/timetables/kerala_extension.gd)
## to a finished day without touching it: every train of the day's pack is laid down in the
## path planner exactly as the pack books it, and only the new trains are planned, in
## precedence order, round them and round each other. Writes a CANDIDATE pack (never the
## installed one) and prints the plan.
##   <godot> --headless --path . --script res://tools/author_extension_services.gd --
##       [--pack=res://art/timetables/kerala-round-the-clock.json] [--output=res://art/timetables/kerala-extension-candidate.json]
##       [--only]  the new trains alone in the output (trials of the new lines by themselves)
##       [--extend]  the expresses that end beyond Nagercoil today carried on to Madurai,
##                 Tirunelveli and beyond Dindigul too (EXTENDED); north of Nagercoil unchanged
##       [--not-from-nagercoil]  without the trains between Nagercoil Jn and Tirunelveli: the
##                 dispatcher of 24 Dec 2026 can send those round the whole ring (tools/ring_guard.gd)
##       [--plan=<file>]  the planner's overtakes, conflicts and log
## docs/extension-plan.md, section 13.
const Gen := preload("res://tools/timetables/kerala_overtakes.gd")
const Day := preload("res://tools/timetables/kerala_long_haul.gd")
const More := preload("res://tools/timetables/kerala_extension.gd")
const Clock := preload("res://sim/world_clock.gd")
const Pack := preload("res://sim/service_pack.gd")
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const INSTALLED := "res://art/timetables/kerala-round-the-clock.json"
var pack_path := INSTALLED
var output := "res://art/timetables/kerala-extension-candidate.json"
var plan_path := ""
var only := false
var extend := false
var not_from_nagercoil := false
var stands := []   # Nagercoil Jn's roads: [road, from, until, service]

func _initialize() -> void:call_deferred("run")

func fail(reason: String) -> void:
	printerr(reason); quit(1)

func run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--pack="):pack_path = arg.trim_prefix("--pack=")
		elif arg.begins_with("--output="):output = arg.trim_prefix("--output=")
		elif arg.begins_with("--plan="):plan_path = arg.trim_prefix("--plan=")
		elif arg == "--only":only = true
		elif arg == "--extend":extend = true
		elif arg == "--not-from-nagercoil":not_from_nagercoil = true
		else:return fail("Unknown argument " + arg)
	if output == INSTALLED:return fail("The candidate is never written over the installed pack")
	if extend and not_from_nagercoil:return fail("--extend is all about Nagercoil")
	if not (Kerala.dindigul_line and Kerala.pollachi_line):return fail("Both new lines must be on")
	var began := Time.get_ticks_msec()
	var pack: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(pack_path))
	var w: RailWorld = Kerala.build(true)
	if pack.layout_signature != Pack.signature(w):return fail("The pack is of another railway")
	# The day's definitions as tools/author_round_the_clock_timetable.gd sets them, then ours.
	Gen.pattern_override = Day.PATTERN
	Gen.extra_pattern = Day.EXTRA_PATTERN
	Gen.terminals = Day.TERMINALS
	Gen.planner_tuning = Day.PLANNER.duplicate()
	Gen.via_kottayam = true
	Gen.north_services = true
	Gen.pinned = false
	Gen.booking = Day.BOOKING.duplicate(true)
	var variant: Dictionary = Day.CAPACITY[Day.DAY_CAPACITY]
	for key in variant.get("planner", {}):Gen.booking.planner[key] = variant.planner[key]
	var first_new: int = Day.ROUTES.size() + variant.routes.size()
	Gen.routes = Day.ROUTES + Array(variant.routes) + More.ROUTES.map(func(r):return r.slice(0, 9))
	Gen.general_terminals = Day.GENERAL_TERMINALS.duplicate()
	Gen.general_terminals.merge(More.GENERAL_TERMINALS)
	Gen.more_links = More.LINKS
	var planner = Gen.planner_for(w)
	var codes: Array = w.stations.map(func(s):return s.code)
	for p: Array in More.SINGLE_PAIRS:
		var a: int = codes.find(p[0]); var b: int = codes.find(p[1])
		planner.pair_single["%d|%d" % [mini(a, b), maxi(a, b)]] = true
	# The booker and the planner's settings, as kerala_overtakes.plan() makes them.
	var model: Dictionary = preload("res://tools/tt_builder/check/network.gd").model(true)
	if model.get("signature", "") != Pack.signature(w):return fail("The railway's road model is of another railway")
	var booker = Gen.PhysicsBooking.new(w, model, float(Gen.booking.allowance))
	booker.mode = str(Gen.booking.get("mode", "replace"))
	planner.booker = booker
	for key in Gen.booking.planner:planner.set(key, Gen.booking.planner[key])
	var majors: Dictionary = Gen.PhysicsBooking.majors(model)
	for st: Dictionary in planner.stations:
		if majors.has(st.code):st.kind = "major"
		elif st.kind == "major":st.kind = "loop" if bool(st.get("pass_loop", false)) else "wayside"
		if st.kind == "wayside" and int(st.total) < 2:st.kind = "halt"
	# The numbers every row takes: ours start after the last of the day's.
	var rows: Array = Gen.definitions()
	var labels := {}
	Gen.routes = Gen.routes.slice(0, first_new)
	var own := {}
	for row in Gen.definitions():own[row.id] = true
	var by_id := {}
	for s: Dictionary in pack.services:by_id[s.id] = s
	# 1. The day as it is.
	var worst := 0.0; var worst_at := ""; var laid := 0
	for row: Dictionary in rows:
		if not own.has(row.id) or not by_id.has(row.id):continue
		var request: Dictionary
		if row.pattern == "route":
			var r := Gen._route_entry(w, row)
			if not r.ok:return fail(r.reason)
			request = Gen._route_request(r.entry, 0.0)
		else:request = Gen._request(Gen._entry(w, row), 0.0)
		Gen._with_sim(request, row)
		var s: Dictionary = by_id[row.id]
		request.departure = Clock.parse_time(s.departure)
		var nodes: Array = planner._nodes(request)
		for n in nodes:
			if n.station >= 0:n.call = false; n.dwell = 0.0
		var at := []; var k := 0
		for stop: Dictionary in s.stops:
			var code := str(stop.block).get_slice("_P", 0)
			var portal := str(stop.block).contains("_PORTAL_")
			while k < nodes.size() and not (nodes[k].station < 0 if portal else (nodes[k].station >= 0 and codes[nodes[k].station] == code)):k += 1
			if k == nodes.size():return fail("%s: %s is not on its way" % [row.id, stop.block])
			nodes[k].call = true; nodes[k].dwell = float(stop.dwell_minutes) * 60.0
			at.append(k); k += 1
		var plan: Dictionary = planner._times(request, nodes, {}, 0.0)
		for x in at.size():
			var off: float = absf(plan.arr[at[x]] - request.departure - float(s.stops[x].minutes_from_origin) * 60.0)
			if off > worst:worst = off; worst_at = "%s at %s" % [row.id, s.stops[x].name]
		planner._store(request, {plan=plan, holds={}, shift=0.0, slot=0.0, nodes=nodes, resolved=true, log=[]})
		laid += 1
	print("LAID %d of %d services of the day; times worked out again within %.0f s of the pack (%s), %.0f s" % [laid, pack.services.size(), worst, worst_at, (Time.get_ticks_msec() - began) / 1000.0])
	if laid != pack.services.size():return fail("Services of the pack the definitions do not have")
	# 2. The new trains, by precedence.
	var entries := []
	var stock := {}
	for row: Dictionary in rows:
		if own.has(row.id):continue
		if not_from_nagercoil and row.route.has("NCJ"):continue
		row.optional = false
		var mine: Array = More.ROUTES.filter(func(r):return r[1] == row.label and r.size() > 9 and (r[5].has(row.departure) or r[6].has(row.departure)))
		if not mine.is_empty():row.stock = mine[0][9]
		var r := Gen._route_entry(w, row)
		if not r.ok:return fail(r.reason)
		_prepare(w, r.entry)
		entries.append(r.entry)
	if extend:
		for s: Dictionary in pack.services:
			for stop: Dictionary in s.stops:
				if str(stop.block).begins_with("NCJ_P") and not str(stop.block).contains("PORTAL"):
					var came := Clock.parse_time(s.departure) + float(stop.minutes_from_origin) * 60.0
					stands.append([stop.block, came, came + float(stop.dwell_minutes) * 60.0, s.id])
		for x: Array in More.EXTENDED:
			var s: Dictionary = by_id[x[0]]
			var inward: bool = str(s.stops[0].block).begins_with("NCJ_PORTAL")
			var route: Array = x[2].duplicate()
			if not inward:route.reverse()
			var mine: Dictionary = rows.filter(func(r):return r.id == x[0])[0]
			var row := {id=x[0] + "x", category=x[1], pattern="route", label="", route=route, stops=x[3], direction=1, origin="NCJ", destination="NCJ",
				departure=s.departure, stock=mine.stock, booked=mine.booked, phase=1, optional=false, carries=x[0], inward=inward}
			var r := Gen._route_entry(w, row)
			if not r.ok:return fail(r.reason)
			_prepare(w, r.entry)
			entries.append(r.entry)
	entries.sort_custom(Gen._precedence)
	var added := []
	var longer := {}
	var log_from: int = planner.log.size()
	for e: Dictionary in entries:
		var request := Gen._route_request(e, Clock.parse_time(e.row.departure))
		Gen._with_sim(request, e.row)
		if e.row.has("carries"):
			var why := _extend(w, planner, e, request, by_id[e.row.carries])
			if not why.is_empty():return fail(why)
			longer[e.row.id] = by_id[e.row.carries]
			continue
		var p: Dictionary = planner.add(request)
		if p.is_empty():
			print("DROPPED %s %s: held too long at one call" % [e.row.id, e.row.departure]); continue
		var made := Gen.route_service(w, e, p)
		if not made.ok:
			print("NO ROAD ", made.reason)
			planner.planned.pop_back()
			continue
		var s: Dictionary = made.data
		_platforms(w, s, p.nodes)
		added.append(s)
		for stop: Dictionary in s.stops:
			if str(stop.block).begins_with("NCJ_P") and not str(stop.block).contains("PORTAL"):
				var came := Clock.parse_time(s.departure) + float(stop.minutes_from_origin) * 60.0
				stands.append([stop.block, came, came + float(stop.dwell_minutes) * 60.0, s.id])
		var booked := 0.0; var longest := 0.0; var place := ""
		for i in p.holds:
			if int(i) > 0:
				booked += p.holds[i]
				if p.holds[i] > longest:longest = p.holds[i]; place = planner._code(p.nodes[i].station)
		print("NEW %s asked %s leaves %s ends %s  %d stops, held %.0f min (longest %.0f %s)  %s" % [s.id, e.row.departure, s.departure, _hhmm(p.arr[-1]), s.stops.size(), booked / 60.0, longest / 60.0, place, s.name])
	for f in booker.failed:print("NOT ROUTED ", f)
	for u in planner.unresolved:print("UNRESOLVED ", u.train, " ", u.conflict)
	var fresh := {}
	for s in added:fresh[s.id] = s
	for id in longer:fresh[id] = longer[id]
	var passes := 0
	var overtakes: Array = planner.overtakes()
	for o: Dictionary in overtakes:
		if not fresh.has(o.passed) and not fresh.has(o.passer):continue
		if not fresh.has(o.passed):print("PASSES A TRAIN OF THE DAY ", o); continue
		passes += 1
		for stop: Dictionary in fresh[o.passed].stops:
			if str(stop.block).get_slice("_P", 0) == str(o.station):
				if not stop.has("passers"):stop.passers = []
				var passer := str(o.passer).trim_suffix("x")
				if passer not in stop.passers:stop.passers.append(passer)
				break
	if not plan_path.is_empty():FileAccess.open(plan_path, FileAccess.WRITE).store_string(JSON.stringify({overtakes=overtakes.filter(func(o):return fresh.has(o.passed)), unresolved=planner.unresolved, log=planner.log.slice(log_from)}, " "))
	# 3. The pack: the day's services as they are, ours after them.
	var before: int = pack.services.size()
	pack.services = added + longer.values() if only else pack.services + added
	pack.services.sort_custom(func(a, b):return a.id.naturalnocasecmp_to(b.id) < 0 if a.id != "K1" and b.id != "K1" else a.id == "K1")
	pack.provenance.notice = str(pack.provenance.notice).replace("of %d services" % before, "of %d services" % pack.services.size()).replace("and the Shoranur and Ernakulam chords", "the Shoranur and Ernakulam chords, and the lines to Tirunelveli, Madurai, Dindigul and Pollachi")
	var checked: Dictionary = Pack.build(pack)
	if not checked.ok:return fail(checked.reason)
	FileAccess.open(output, FileAccess.WRITE).store_string(JSON.stringify(checked.data, "\t") + "\n")
	print("AUTHORED %s services=%d new=%d overtakes booked among them=%d unresolved=%d in %.0f s" % [output, pack.services.size(), added.size(), passes, planner.unresolved.size(), (Time.get_ticks_msec() - began) / 1000.0])
	quit()

## One express of the day carried on beyond Nagercoil Jn: the new part is planned to arrive
## there in time to change ends before the day's own departure (inward), or to leave when it
## has changed ends after the day's own arrival; the rest of the train is not touched.
func _extend(w: RailWorld, planner, e: Dictionary, request: Dictionary, s: Dictionary) -> String:
	const Reversal := preload("res://sim/reversal.gd")
	const Berth := preload("res://sim/berth_clearance.gd")
	var inward: bool = e.row.inward
	var start := Clock.parse_time(s.departure)
	var at: int = s.stops.find_custom(func(x):return str(x.block).begins_with("NCJ_P") and not str(x.block).contains("PORTAL"))
	var here: Dictionary = s.stops[at]
	var arrives: float = start + float(here.minutes_from_origin) * 60.0
	var leaves: float = arrives + float(here.dwell_minutes) * 60.0
	var turn: float = (Reversal.default_minutes(e.train) + 2.0) * 60.0
	request.slots = [0]
	request.departure = floorf((leaves - turn - 7200.0) / 60.0) * 60.0 if inward else ceilf((arrives + turn) / 60.0) * 60.0
	var best: Dictionary = {}
	if inward:
		var least := INF; var tried := {}
		for attempt in 16:
			if request.departure < 0.0:break
			var got: Dictionary = planner._choose(request)
			tried[request.departure] = true
			var spare: float = leaves - turn - float(got.plan.arr[-1])
			if spare >= 0.0 and got.resolved and spare < least:least = spare; best = got; best.asked = request.departure
			if least < 420.0:break
			request.departure += floorf(spare / 60.0) * 60.0
			while tried.has(request.departure):request.departure -= 180.0
		if best.is_empty():return s.id + ": no way in time for its departure from Nagercoil"
		request.departure = best.asked; best.erase("asked")
	else:best = planner._choose(request)
	var p: Dictionary = planner._store(request, best)
	var made := Gen.route_service(w, e, p)
	if not made.ok:return made.reason
	var part: Array = made.data.stops
	_platforms(w, made.data, p.nodes)
	var turned: Dictionary = here.duplicate(true)
	turned.reverse = true
	# The day's own road if the train can change ends on it and it is free so long; else
	# the first that is, among those it can come in on and go on from.
	var before: Dictionary = part[-2] if inward else s.stops[at - 1]
	var after: Dictionary = s.stops[at + 1] if inward else part[1]
	var from: float = p.arr[-1] if inward else arrives
	var until: float = leaves if inward else p.dep[0]
	var road := ""
	for clear in [180.0, 0.0, -INF]:
		for c: String in [here.block] + w.stations.filter(func(x):return x.code == "NCJ")[0].platform_tracks:
			if not (w.graph.allows(c, 1) and w.graph.allows(c, -1)) or Berth.capacity(w, c) < e.train.length:continue
			if w.stations.filter(func(x):return x.code == "NCJ")[0].platform_details[c].platform_width <= 0:continue
			var marker := Berth.marker(w, e.train, c, 1)
			if is_inf(w._stop_distance(before.block, int(before.direction), float(before.position_m), {block=c, direction=1, s=marker}, [])):continue
			if is_inf(w._stop_distance(c, -1, marker - e.train.length, {block=after.block, direction=int(after.direction), s=float(after.position_m)}, [])):continue
			if stands.any(func(x):return x[0] == c and x[3] != s.id and x[1] < until + clear and x[2] > from - clear):continue
			road = c; turned.block = c; turned.position_m = marker; break
		if not road.is_empty():break
	if road.is_empty():return s.id + ": no road at Nagercoil to change ends on"
	stands.append([road, from, until, s.id])
	if inward:
		turned.direction = 1
		var first: float = p.dep[0]
		turned.minutes_from_origin = snappedf((p.arr[-1] - first) / 60.0, .1)
		turned.dwell_minutes = snappedf((leaves - first) / 60.0 - turned.minutes_from_origin, .1)
		var later: Array = s.stops.slice(at + 1)
		for x in later:x.minutes_from_origin = snappedf(float(x.minutes_from_origin) + (start - first) / 60.0, .1)
		s.stops = part.slice(0, -1) + [turned] + later
		s.departure = made.data.departure
	else:
		turned.dwell_minutes = snappedf((p.dep[0] - arrives) / 60.0, .1)
		for x in part:x.minutes_from_origin = snappedf(float(x.minutes_from_origin) + (p.dep[0] - start) / 60.0, .1)
		s.stops = s.stops.slice(0, at) + [turned] + part.slice(1)
	# A train that starts or ends at a station on the map is named for it, as the others are.
	var far: Dictionary = s.stops[0] if inward else s.stops[-1]
	if str(far.get("boundary", "")).is_empty():
		var end := "origin" if inward else "destination"
		s.name = str(s.name).replace(str(s.journey.origin) + "–" + str(s.journey.destination), "%s–%s" % ([far.name, s.journey.destination] if inward else [s.journey.origin, far.name]))
		s.journey[end] = far.name
	print("LONGER %s %s leaves %s ends %s, at Nagercoil %s for %.0f min on %s, %d stops  %s" % [s.id, "from" if inward else "to", s.departure, _hhmm(p.arr[-1]) if not inward else "as before", _hhmm(from), turned.dwell_minutes, turned.block, s.stops.size(), s.name])
	return ""

## The call before a stub's portal, and the expresses' stands (kerala_extension.gd).
func _prepare(w: RailWorld, e: Dictionary) -> void:
	var nodes: Array = e.gnodes
	if nodes[-1].station < 0:
		var gate: Dictionary = nodes[-2]
		if str(w.stations[gate.station].code) in More.GATES and not gate.call:
			gate.call = true; gate.dwell = 60.0
	if str(e.row.category) in ["mail", "superfast"]:
		for i in range(1, nodes.size() - 1):
			if nodes[i].station >= 0 and nodes[i].call:nodes[i].dwell = maxf(nodes[i].dwell, float(More.STANDS.get(str(w.stations[nodes[i].station].code), 0.0)))

## The platforms a stop keeps to where only some lead on.
func _platforms(w: RailWorld, s: Dictionary, nodes: Array) -> void:
	var way: Array = nodes.map(func(n):return "" if n.station < 0 else str(w.stations[n.station].code))
	for rule: Array in More.ONLY_FROM:
		var at: int = way.find(rule[0]); var other: int = way.find(rule[1])
		if at < 0 or other < 0 or absi(at - other) != 1:continue
		for stop: Dictionary in s.stops:
			if str(stop.block).get_slice("_P", 0) == rule[0] and not str(stop.block).contains("_PORTAL_"):stop.platforms = rule[2]

func _hhmm(s: float) -> String:
	return "%02d:%02d" % [int(s / 3600.0), int(fposmod(s, 3600.0) / 60.0)]
