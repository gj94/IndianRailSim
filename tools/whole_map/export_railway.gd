extends SceneTree
## The railway for the checks that run without Godot (tools/whole_map/day_quality.py):
##   TRAIN_GAME_NATIVE_CORE=1 <godot> --headless --path . --script res://tools/whole_map/export_railway.gd
## writes tools/whole_map/railway.json (or --out=<file>): every station with its kind, roads, faces and room, and from
## each road, each way it is worked, the quickest track to the roads of the next stations (metres,
## seconds at the track's limits up to 110 km/h, the single-line sections on it). Needed again only
## when the map or the signals change: the file carries the railway's signature, as every pack does,
## and day_quality.py says when the two differ. Names no station.
const Network := preload("res://tools/tt_builder/check/network.gd")
const Build := preload("res://tools/tt_builder/core/catalogue_build.gd")
const Physics := preload("res://tools/timetables/physics_booking.gd")
const Overtakes := preload("res://tools/timetables/kerala_overtakes.gd")
const Stock := preload("res://sim/stock/ported_stock.gd")
const CAP := 110.0 / 3.6

func _initialize() -> void: call_deferred("run")

static func station_of(m: Dictionary, road: String) -> String:
	for code: String in m.stations:
		if road in m.stations[code].roads: return code
	return ""

func run() -> void:
	var to := "res://tools/whole_map/railway.json"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="): to = arg.trim_prefix("--out=")
	var w: RailWorld = Build.shipped_world()
	var m := Network.from_world(w)
	var majors := Physics.majors(m)
	var planned := {}
	for st: Dictionary in Overtakes.world_stations(w): planned[st.code] = st
	var stations := []
	for code: String in m.order:
		var st: Dictionary = m.stations[code]
		var p: Dictionary = planned[code]
		var roads := []
		for r: String in st.roads:
			var road: Dictionary = m.roads[r]
			roads.append({id = r, face = road.face, room = roundi(Network.capacity(m, r, road.face)), dirs = road.dirs, lane = road.lane, length = roundi(road.length)})
		stations.append({code = code, name = st.name, line = st.line, s = roundi(st.s), kind = "major" if majors.has(code) else str(p.kind), open = st.open, cabin = st.cabin,
			depot = st.depot, loop = p.pass_loop, own_loops = {"1": p.own_loops[1], "-1": p.own_loops[-1]}, shared = p.shared, roads = roads})
	var links := {}
	# Limits that go by the clock: for each pair of neighbouring stations they lie between, the least time over it in
	# each of their hours, {"A>B": [{from, to (minutes of the day), seconds}]}.
	var timed := {}
	for key: String in m.links:
		var out := []
		for link: Array in m.links[key]:
			var metres := 0.0
			var seconds := 0.0
			var sections := []
			for i in link[2].size():
				var e: Array = m.edges[link[2][i]]
				metres += float(e[0]); seconds += float(e[0]) / clampf(float(e[1]), 1.0, CAP)
				if not str(e[4]).is_empty() and str(e[4]) not in sections: sections.append(str(e[4]))
			var track: Array = link[2].map(func(id): return m.edges[id]) + [m.edges[link[0]]]
			var zones := track.map(func(e): return int(e[3])).filter(func(i): return i >= 0)
			if not zones.is_empty():
				var pair: String = station_of(m, key.get_slice("|", 0)) + ">" + station_of(m, link[0])
				var rows: Array = m.timed[zones[0]].variants.map(func(v): return {from = v.from, to = v.to, seconds = track.reduce(func(sum, e):
					return sum + float(e[0]) / clampf(minf(float(e[2]), float(v.limit)) if int(e[3]) >= 0 else float(e[1]), 1.0, CAP), 0.0)})
				if not timed.has(pair): timed[pair] = rows
				for i in rows.size(): timed[pair][i].seconds = snappedf(minf(timed[pair][i].seconds, rows[i].seconds), .1)
			var last: Array = m.edges[link[0]]
			metres += float(last[0]); seconds += float(last[0]) / clampf(float(last[1]), 1.0, CAP)
			if not str(last[4]).is_empty() and str(last[4]) not in sections: sections.append(str(last[4]))
			out.append([link[0], link[1], roundi(metres), snappedf(seconds, .1), sections])
		links[key] = out
	# Tracks that carry trains without a station road at the end: the map's edges.
	var portals := {}
	for id: String in w.graph.edges:
		if "_PORTAL_" in id: portals[id] = {dirs = int(w.graph.edges[id].allowed_dir), length = roundi(w.graph.edges[id].length)}
	# Every train the fleet can make: how long it is and how fast it may run.
	var rakes := {}
	for stock: String in Stock.CHOICES:
		for rake: String in Stock.profiles(stock):
			var t := Train.new("x", 1.0)
			Stock.configure(t, stock, rake)
			rakes[stock + "|" + rake] = {length = roundi(t.length), kmh = roundi(t.max_speed * 3.6)}
	var doc := {signature = m.signature, stations = stations, links = links, portals = portals, rakes = rakes, timed = timed}
	var f := FileAccess.open(to, FileAccess.WRITE)
	f.store_string(JSON.stringify(doc, "", false))
	f.close()
	print("RAILWAY %d stations, %d links from roads, signature %s" % [stations.size(), links.size(), str(m.signature).left(12)])
	quit(0)
