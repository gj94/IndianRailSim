extends SceneTree
## The railway and the fleet as the whole-map planner needs them (26 Dec 2026,
## docs/whole-map/planner.md): the timetable checks' road-level model
## (tools/tt_builder/check/network.gd), the stations with what the planner knows of
## them (kind, loops, the roads a train can start from or end on), the graph of
## stations with the junction links, the portals, and every stock and rake with its
## performance and the sim driver's own stop (running.gd stop_correction).
## tools/timetables/whole_map/plan.mjs reads the file. Nothing names a station here but
## the junction links the day's definitions already list.
##   <godot> --headless --path . --script res://tools/export_plan_model.gd -- --out=<file.json>
const Network := preload("res://tools/tt_builder/check/network.gd")
const Running := preload("res://tools/tt_builder/check/running.gd")
const Booking := preload("res://tools/timetables/physics_booking.gd")
const Gen := preload("res://tools/timetables/kerala_overtakes.gd")
const More := preload("res://tools/timetables/kerala_extension.gd")
const Stock := preload("res://sim/stock/ported_stock.gd")
const Pack := preload("res://sim/service_pack.gd")
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const Frames := preload("res://sim/line_frames.gd")
const Depots := preload("res://sim/depot_workings.gd")
const Starts := preload("res://sim/depot_starts.gd")
const Reversal := preload("res://sim/reversal.gd")
const Names := preload("res://sim/timetables/kerala_network.gd")
const Berth := preload("res://sim/berth_clearance.gd")
const Auto := preload("res://sim/automatic_control.gd")
## Where two trains on two tracks would touch: the list the interlocking keeps.
const Fouling := preload("res://sim/track_fouling.gd")
## Speed caps of the classes (kerala_overtakes.gd SPEED_CAP), and of the goods engines (settings.mjs CAP_OF).
const CAPS := [130.0, 110.0, 100.0]

func _initialize() -> void:call_deferred("run")

func run() -> void:
	var out_path := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):out_path = arg.trim_prefix("--out=")
	var began := Time.get_ticks_msec()
	var w: RailWorld = Kerala.build(true)
	# The kept model is of the railway as shipped; with a further line switched on, that of the railway just built.
	var m := Network.model(true)
	if m.signature != Pack.signature(w):m = Network.from_world(w)
	print("railway and model %.1f s" % ((Time.get_ticks_msec() - began) * .001))
	Gen.more_links = More.LINKS + joined(w, Gen.JUNCTION_LINKS + More.LINKS)
	for j: Array in Gen.more_links.slice(More.LINKS.size()):print("link %s - %s %.0f m, %d km/h, way %d/%d" % j)
	var majors := Booking.majors(m)
	var rows: Array = Gen.world_stations(w)
	var stations := []
	for i in w.stations.size():
		var st: Dictionary = w.stations[i]
		var row: Dictionary = rows[i]
		var kind := str(row.kind)
		if majors.has(st.code):kind = "major"
		elif kind == "major":kind = "loop" if bool(row.pass_loop) else "wayside"
		if kind == "wayside" and int(row.total) < 2:kind = "halt"
		var ends := {}
		for d in [1, -1]:
			var fit := []
			for r: String in st.platform_tracks:
				if st.platform_details[r].platform_width > 0 and w.graph.allows(r, d) and Depots.terminal_road_compatible(w, st, r, d):fit.append(r)
			ends[str(d)] = fit
		var lead := {}
		var early := {}
		for d in [1, -1]:
			var exits := Starts.exits(w, st.code, d)
			lead[str(d)] = float(Starts.leads(w, exits)[0]) if not exits.is_empty() else 0.0
			early[str(d)] = float(Starts.leads(w, exits)[1]) if not exits.is_empty() else 0.0
		stations.append({code=str(st.code), name=str(st.name), shown=Names.station_name(w, st.code), line=str(st.get("line", "")), s=float(st.s), kind=kind,
			pass_loop=bool(row.pass_loop), single_both=preload("res://sim/priority_dispatch.gd")._single_both(w, st), cabin=bool(st.get("cabin", false)), halt=bool(st.get("halt", false)), through_halt=bool(st.get("through_halt", false)),
			open=bool(st.passenger_open), depot=Starts.depot_station(w, st.code), ends=ends, yard=_yard(w, st), lead=lead, early=early, main={"1": Gen._main_road(st, 1), "-1": Gen._main_road(st, -1)},
			beyond={"1": Frames.tracks_beyond(w, st, 1), "-1": Frames.tracks_beyond(w, st, -1)}, roads=Array(st.platform_tracks),
			serves=Array(st.platform_tracks).map(func(r):return st.platform_details[r].get("serves", null)),
			storage=Array(st.platform_tracks).map(func(r):return bool(st.platform_details[r].get("storage", false)))})
	var adj: Dictionary = Gen._station_graph(w)
	var graph := []
	for i in w.stations.size():graph.append(adj[i])
	var portals := {}
	for token: String in Gen.PORTALS:portals[token] = _portal(w, Gen.PORTALS[token])
	var there: Dictionary = w.scenery.get("network_portals", {})
	for road: String in there:
		var p: Dictionary = there[road]
		if str(p.get("kind", "")) == "exit":portals["@" + str(p.station)] = _portal(w, [str(p.station), int(p.direction)])
	var fleet := {}
	for stock: String in Stock.CHOICES:
		for rake: String in Stock.profiles(stock):
			for cap: float in CAPS:
				var t := Running.train_for(stock, cap, rake)
				var stops := []
				for bucket in range(1, int(ceilf(t.max_speed * 2.0)) + 2):stops.append(Running.stop_correction(t, bucket * .5))
				fleet["%s|%s|%d" % [stock, rake, int(cap)]] = {stock=stock, rake=rake, cap=cap, mass=t.mass, max_power=t.max_power, max_accel=t.max_accel, drag_factor=t.drag_factor,
					service_decel=t.service_decel, max_speed=t.max_speed, length=t.length, change_ends=t.can_change_ends, turn_minutes=Reversal.default_minutes(t), wide=Stock.half_width(stock) > Fouling.HALF, stops=stops}
	print("fleet %d, %.1f s" % [fleet.size(), (Time.get_ticks_msec() - began) * .001])
	# Some booked runs, for the check that the planner's own running times are these.
	var samples := []
	var booker = Booking.new(w, m, .07)
	booker.set_slack({})
	var codes: Array = w.stations.map(func(s):return str(s.code))
	for way: Array in [["VAK","KVU","KZK","TVCN","TVC"], ["MDU","SDN","VPT"], ["PGT","PGTN","KLGD","POY"], ["ERS","TRTR"], ["TVC","NEM","BRAM","NYY"], ["CBE","PTJ"], ["NCJ","ERL"]]:
		var idx: Array = way.map(func(c):return codes.find(c))
		if idx.has(-1):continue
		var full := [idx[0]]
		for k in range(1, idx.size()):full.append_array(Gen._shortest(adj, idx[k - 1], idx[k]).slice(1))
		for key: String in ["lhb|express|110", "vb16|fixed|130", "memu3|fixed|110", "icf|passenger|110"]:
			var f: Dictionary = fleet[key]
			var t := Running.train_for(f.stock, f.cap, f.rake)
			for flags: Array in [[true, true], [false, true], [true, false]]:
				samples.append({train=key, stations=full, stop_a=flags[0], stop_b=flags[1], clock=36000.0, minimum=booker.minimum_run(t, Booking.train_key(t), full, flags[0], flags[1], 36000.0), signals=booker.signals(t, Booking.train_key(t), full, flags[0], flags[1], 36000.0)})
	# Tracks on which two trains would touch though no points join them, as the interlocking reads them.
	var fouling := Fouling.of(w.graph).map(func(r):return [r.a, r.a0, r.a1, r.b, r.b0, r.b1, r.apart])
	# The places that count only if one of the two trains is wide, where the railway has them.
	var fouling_wide := []
	if w._fouls.has("wide"): fouling_wide = Fouling.wide(w.graph).map(func(r):return [r.a, r.a0, r.a1, r.b, r.b0, r.b1, r.apart])
	print("fouling %d places, %d for wide trains, %.1f s" % [fouling.size(), fouling_wide.size(), (Time.get_ticks_msec() - began) * .001])
	var data := {signature=m.signature, fouling=fouling, fouling_wide=fouling_wide, stations=stations, graph=graph, portals=portals, fleet=fleet, samples=samples,
		roads=m.roads, edges=m.edges, signals=m.signals, links=m.links, timed=m.timed,
		control={limit_margin=Auto.LIMIT_MARGIN, comfort=Auto.COMFORT_FRACTION, anticipation=Auto.ANTICIPATION_SECONDS, start=Running.horn_seconds() + Running.ramp_seconds()}}
	DirAccess.make_dir_recursive_absolute(out_path.get_base_dir())
	FileAccess.open(out_path, FileAccess.WRITE).store_string(JSON.stringify(data, "", true, true))
	print("EXPORTED %s: %d stations, %d roads, %d samples in %.1f s" % [out_path, stations.size(), m.roads.size(), samples.size(), (Time.get_ticks_msec() - began) * .001])
	quit()

## Junction links of the lines whose stations no link in `known` names, read from the lines' own files: from the
## station a line leaves to its first station, and from its last to the one it runs into. The form of
## kerala_overtakes.gd JUNCTION_LINKS.
static func joined(w: RailWorld, known: Array) -> Array:
	var named := {}
	for j: Array in known:
		named[j[0]] = true
		named[j[1]] = true
	var on := {}
	for st: Dictionary in w.stations:
		var name := str(st.get("line", ""))
		if not on.has(name):on[name] = []
		on[name].append(str(st.code))
	# A station's place on its own line, as that line's junctions count it.
	var at := {}
	var lines := []
	for file in DirAccess.get_files_at("res://data/routes/kerala_coast/lines"):
		if not file.ends_with(".json"):continue
		var line: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/routes/kerala_coast/lines/" + file))
		lines.append(line)
		for st: Dictionary in line.get("stations", []):at[str(st.code)] = float(st.s)
	var out := []
	for line: Dictionary in lines:
		var codes: Array = on.get(str(line.get("id", "")), [])
		if codes.is_empty() or not line.get("junctions") is Array or codes.any(func(c):return named.has(c)):continue
		for j: Dictionary in line.junctions:
			var other := str(j.station)
			if not at.has(other):continue
			var kmh := float(line.get("line_speed_kmh", 60.0))
			if str(j.get("kind", "")) != "continues":kmh = minf(kmh, 60.0)
			var side := absf(float(j.other_s) - at[other])
			if str(j.end) == "start":out.append([other, codes[0], side + at[codes[0]], kmh, int(j.heading), 1])
			else:out.append([codes[-1], other, side + float(line.length_m) - at[codes[-1]], kmh, 1, int(j.heading)])
	return out

## The ways of empty rakes between a station's platforms and the roads its rakes stand on: {start, end}, each
## {way: {platform road: [{at, room, stock, edges}]}}, the one the game takes first in front. `at` is the depot or yard
## road, `room` the longest rake it holds, `stock` "any", "hauled" or "units", `edges` the track between
## [[edge, way], ...]. As depot_starts.gd, depot_workings.gd, yard_turn.gd and shunt.gd choose them, on an empty railway.
func _yard(w: RailWorld, st: Dictionary) -> Dictionary:
	var code := str(st.code)
	var start := {"1": {}, "-1": {}}
	var end := {"1": {}, "-1": {}}
	if not Starts.depot_station(w, code) and not bool(st.get("stable_in_place", false)):return {start=start, end=end}
	var neck: Dictionary = w.scenery.get("shunt_yards", {}).get(code, {})
	var turn: Array = w.scenery.get("turn_yards", {}).get(code, [])
	var turn_from: Array = w.scenery.get("turn_from", {}).get(code, [])
	var room := func(road: String) -> float:return Berth.capacity(w, road, false)
	for r: String in st.platform_tracks:
		if float(st.platform_details[r].platform_width) <= 0.0:continue
		for d: int in [1, -1]:
			if not w.graph.allows(r, d):continue
			var out := []
			var into := []
			if not neck.is_empty():
				var nd := int(neck.neck_direction)
				var from_neck := _way(w, str(neck.neck), -nd, r, -nd)
				var to_neck := _way(w, r, d, str(neck.neck), nd)
				for yard: String in neck.roads:
					var away := _way(w, yard, int(w.signals[yard + "-X"].dir), str(neck.neck), nd)
					# A unit comes out by the neck only where it goes on the way it is set back.
					if not from_neck.is_empty() and not away.is_empty() and (d == -nd or str(neck.get("stock", "any")) == "hauled"):
						out.append({at=yard, room=minf(room.call(yard), room.call(str(neck.neck))), stock=str(neck.get("stock", "any")), edges=away + from_neck})
					var back := _way(w, str(neck.neck), -nd, yard, int(w.depots[yard].direction))
					if not to_neck.is_empty() and not back.is_empty():
						into.append({at=yard, room=minf(room.call(yard), room.call(str(neck.neck))), stock=str(neck.get("stock", "any")), edges=to_neck + back})
			var ahead := []
			for depot: String in w.depots:
				var entry: Dictionary = w.depots[depot]
				if entry.station != code or entry.get("shunt", false):continue
				var way := _way(w, r, d, depot, int(entry.direction))
				if not way.is_empty():ahead.append({at=depot, room=room.call(depot), stock="any", edges=way})
			if not turn.is_empty() and (turn_from.is_empty() or r in turn_from):
				for yard: String in turn:
					var way := _way(w, r, -d, yard, int(w.depots[yard].direction))
					if not way.is_empty() and w.graph.allows(r, -d):into.append({at=yard, room=room.call(yard), stock="any", edges=way})
			into.append_array(_nearest(w, ahead))
			var starts := []
			for depot: String in Starts.exits(w, code, d):
				for option: Dictionary in w.route_options(depot + "-X"):
					if option.edges[-1].edge == r and int(option.edges[-1].dir) == d:
						starts.append({at=depot, room=room.call(depot), stock="any", edges=option.edges.map(func(e):return [e.edge, int(e.dir)])})
			out.append_array(_nearest(w, starts))
			if bool(st.get("stable_in_place", false)):into.push_front({at=r, room=1e5, stock="any", edges=[]})
			if not out.is_empty():start[str(d)][r] = out
			if not into.is_empty():end[str(d)][r] = into
	for part: Dictionary in [start, end]:
		for d: String in part:
			for r: String in part[d]:
				for x: Dictionary in part[d][r]:x.metres = _metres(w, x.edges)
	return {start=start, end=end}

func _metres(w: RailWorld, way: Array) -> float:return way.reduce(func(sum, e):return sum + float(w.graph.edges[e[0]].length), 0.0)
func _nearest(w: RailWorld, ways: Array) -> Array:
	ways.sort_custom(func(a, b):
		var x := _metres(w, a.edges)
		var y := _metres(w, b.edges)
		return x < y if x != y else str(a.at) < str(b.at))
	return ways

## The track from one road, running `d`, to another run `to_d`: from signal to signal, the least cost. [] where there is
## none within the station (WAY_MOST).
const WAY_MOST := 12000.0
func _way(w: RailWorld, from: String, d: int, to: String, to_d: int) -> Array:
	var cost := {"%s|%d" % [from, d]: 0.0}
	var ways := {"%s|%d" % [from, d]: []}
	var done := {}
	while true:
		var at := ""
		for key: String in cost:
			if not done.has(key) and (at.is_empty() or cost[key] < cost[at]):at = key
		if at.is_empty() or cost[at] > WAY_MOST:return []
		if at == "%s|%d" % [to, to_d]:return ways[at]
		done[at] = true
		for sig: String in w._signals_on.get(at, []):
			for option: Dictionary in w.route_options(sig):
				var last: Dictionary = option.edges[-1]
				var key := "%s|%d" % [last.edge, int(last.dir)]
				var c: float = cost[at] + option.cost
				if cost.has(key) and cost[key] <= c:continue
				cost[key] = c
				ways[key] = ways[at] + option.edges.map(func(e):return [e.edge, int(e.dir)])
	return []

## A portal: the station beside it, the way out, and its two roads as _portal_node reads them.
func _portal(w: RailWorld, at: Array) -> Dictionary:
	var out := {station=at[0], out=int(at[1]), gate=More.GATES.has(at[0]), roads={}}
	for d in [1, -1]:
		var road := "%s_PORTAL_%s" % [at[0], "D" if d > 0 else "U"]
		if not w.graph.edges.has(road):continue
		var lim: Vector2 = Berth.limits(w, road, true)
		var e: Dictionary = w.graph.edges[road]
		out.roads[str(d)] = {road=road, middle=(lim.x + lim.y) * .5, length=float(e.length), from=float(e.chainage_start), to=float(e.chainage_end), reach=_reach(w, str(at[0]), road, d, d == int(at[1]))}
	return out


## The roads of the station that track joins with a portal's road: those a train can come to from it, or (`away`) leave by it.
func _reach(w: RailWorld, code: String, road: String, d: int, away: bool) -> Array:
	var roads := []
	for st: Dictionary in w.stations:
		if str(st.code) == code: roads = Array(st.platform_tracks)
	var found := []
	var open := [[road, -d if away else d]]
	var seen := {}
	while not open.is_empty():
		var at: Array = open.pop_back()
		if seen.has(at): continue
		seen[at] = true
		if at[0] in roads:
			if not at[0] in found: found.append(at[0])
			continue
		if seen.size() > 400: break
		var node: String = w.graph.exit_node(at[0], at[1])
		var ways: Array = w.graph.nodes[node].edges.filter(func(e): return e != at[0])
		if w.graph.switches.has(node):
			var sw: Dictionary = w.graph.switches[node]
			ways = [sw.normal, sw.reverse] if at[0] == sw.trunk else [sw.trunk]
		for e: String in ways:
			var dir := 1 if w.graph.edges[e].a == node else -1
			if w.graph.allows(e, -dir if away else dir): open.append([e, dir])
	found.sort()
	return found
