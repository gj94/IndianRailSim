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
const Auto := preload("res://sim/automatic_control.gd")
## Where two trains on two tracks would touch: the list the interlocking keeps.
const Fouling := preload("res://sim/track_fouling.gd")
## Speed caps of the classes (kerala_overtakes.gd SPEED_CAP).
const CAPS := [130.0, 110.0]

func _initialize() -> void:call_deferred("run")

func run() -> void:
	var out_path := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):out_path = arg.trim_prefix("--out=")
	var began := Time.get_ticks_msec()
	var w: RailWorld = Kerala.build(true)
	var m := Network.model(true)
	if m.signature != Pack.signature(w):
		printerr("The road model is of another railway"); quit(1); return
	print("railway and model %.1f s" % ((Time.get_ticks_msec() - began) * .001))
	Gen.more_links = More.LINKS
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
			open=bool(st.passenger_open), depot=Starts.depot_station(w, st.code), ends=ends, lead=lead, early=early, main={"1": Gen._main_road(st, 1), "-1": Gen._main_road(st, -1)},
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
					service_decel=t.service_decel, max_speed=t.max_speed, length=t.length, change_ends=t.can_change_ends, turn_minutes=Reversal.default_minutes(t), stops=stops}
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
	print("fouling %d places, %.1f s" % [fouling.size(), (Time.get_ticks_msec() - began) * .001])
	var data := {signature=m.signature, fouling=fouling, stations=stations, graph=graph, portals=portals, fleet=fleet, samples=samples,
		roads=m.roads, edges=m.edges, signals=m.signals, links=m.links, timed=m.timed,
		control={limit_margin=Auto.LIMIT_MARGIN, comfort=Auto.COMFORT_FRACTION, anticipation=Auto.ANTICIPATION_SECONDS, start=Running.horn_seconds() + Running.ramp_seconds()}}
	DirAccess.make_dir_recursive_absolute(out_path.get_base_dir())
	FileAccess.open(out_path, FileAccess.WRITE).store_string(JSON.stringify(data, "", true, true))
	print("EXPORTED %s: %d stations, %d roads, %d samples in %.1f s" % [out_path, stations.size(), m.roads.size(), samples.size(), (Time.get_ticks_msec() - began) * .001])
	quit()

## A portal: the station beside it, the way out, and its two roads as _portal_node reads them.
func _portal(w: RailWorld, at: Array) -> Dictionary:
	const Berth := preload("res://sim/berth_clearance.gd")
	var out := {station=at[0], out=int(at[1]), gate=More.GATES.has(at[0]), roads={}}
	for d in [1, -1]:
		var road := "%s_PORTAL_%s" % [at[0], "D" if d > 0 else "U"]
		if not w.graph.edges.has(road):continue
		var lim: Vector2 = Berth.limits(w, road, true)
		var e: Dictionary = w.graph.edges[road]
		out.roads[str(d)] = {road=road, middle=(lim.x + lim.y) * .5, length=float(e.length), from=float(e.chainage_start), to=float(e.chainage_end)}
	return out
