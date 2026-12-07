extends SceneTree
## Job C Stage 2, step A (1 December 2026): which depot roads can reach which
## platform roads, both ways, on the track as built. Read only: it changes nothing.
##
## For every station where a shipped service starts or ends, and every depot road
## registered for a station (RailWorld.depots), it searches the track for the
## shortest forward movement (no reversal):
##   depot -> platform: leaving the depot road away from its buffer, arriving on
##                      the platform road in each direction;
##   platform -> depot: leaving the platform road in each direction, arriving on
##                      the depot road towards its buffer (today's empty working).
## A movement may run against a one-way road (a running line signalled for one
## direction only); the metres run that way are reported, not forbidden. When no
## forward movement exists, one reversal on a non-platform road is tried and its
## place reported.
##
##   --out=res://.local/depot-audit.json   (also prints a summary)
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const AGAINST_WEIGHT := 20.0 # a metre against the signalled direction counts as 20
const LIMIT := 20000.0

var w: RailWorld

func _initialize() -> void:call_deferred("run")

func option(name: String, fallback: String = "") -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--" + name + "="):return arg.trim_prefix("--" + name + "=")
	return fallback

func run() -> void:
	w = Kerala.build_traffic()
	for sid: String in w.signals:
		var sg: Dictionary = w.signals[sid]
		var key: String = str(sg.edge) + str(sg.dir)
		if not signal_index.has(key):signal_index[key] = []
		signal_index[key].append(sid)
	var pack: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(option("pack", "res://art/timetables/kerala-coast-overtakes-v2.json")))
	# Services starting and ending on the map, by station, road and direction.
	var starts := {}; var ends := {}
	for s: Dictionary in pack.services:
		var stops: Array = s.stops
		var first: Dictionary = stops[0]; var last: Dictionary = stops[-1]
		if not str(first.block).contains("PORTAL"):_count(starts, str(first.block), int(first.direction))
		if not str(last.block).contains("PORTAL"):_count(ends, str(last.block), int(last.direction))
	var depot_roads := {}
	for road: String in w.depots:
		var code: String = w.depots[road].station
		if not depot_roads.has(code):depot_roads[code] = []
		depot_roads[code].append(road)
	var codes := {}
	for road in starts:codes[road.get_slice("_P", 0)] = true
	for road in ends:codes[road.get_slice("_P", 0)] = true
	for code in depot_roads:codes[code] = true
	var report := {}
	var order := codes.keys(); order.sort()
	for code: String in order:
		var st: Dictionary = {}
		for s in w.stations:
			if s.code == code:st = s
		if st.is_empty():continue
		var row := {name = st.name, platform_roads = st.platform_tracks, depot_roads = depot_roads.get(code, []), starts = {}, ends = {}, out = [], back = []}
		for road in starts:
			if road.get_slice("_P", 0) == code:row.starts[road] = starts[road]
		for road in ends:
			if road.get_slice("_P", 0) == code:row.ends[road] = ends[road]
		for depot: String in row.depot_roads:
			var leave := _leaving_dir(depot)
			for platform: String in st.platform_tracks:
				for d in [1, -1]:
					row.out.append(_describe(depot, platform, d, _search(depot, leave, platform, d)))
					row.back.append(_describe(platform, depot, -leave, _search(platform, d, depot, -leave), d))
		report[code] = row
		_print_row(code, row)
	var out := option("out", "res://.local/depot-audit.json")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out.get_base_dir()))
	var f := FileAccess.open(out, FileAccess.WRITE); f.store_string(JSON.stringify(report, "\t")); f.close()
	print("AUDIT written ", out)
	quit()

func _count(table: Dictionary, road: String, dir: int) -> void:
	var key := road + (" +" if dir > 0 else " -")
	table[key] = int(table.get(key, 0)) + 1

## The direction that leaves a depot road away from its buffer stop.
func _leaving_dir(road: String) -> int:
	var e: Dictionary = w.graph.edges[road]
	var at_b: int = w.graph.nodes[e.b].edges.size()
	return -1 if at_b <= 1 else 1

## Shortest forward movement from leaving `from` in `from_dir` to entering `to`
## in `to_dir`. Returns {} or {length, against, against_roads, reversal}.
func _search(from: String, from_dir: int, to: String, to_dir: int) -> Dictionary:
	var best := _dijkstra(from, from_dir, to, to_dir, false)
	if not best.is_empty():return best
	return _dijkstra(from, from_dir, to, to_dir, true)

func _dijkstra(from: String, from_dir: int, to: String, to_dir: int, allow_reversal: bool) -> Dictionary:
	# State: edge, dir, reversals used. Cost: metres, plus AGAINST_WEIGHT per metre against.
	var start := {edge = from, dir = from_dir, rev = 0, cost = 0.0, length = 0.0, against = 0.0, roads = [], reversal = "", path = [{edge = from, dir = from_dir}]}
	var open: Array = [start]
	var done := {}
	while not open.is_empty():
		var bi := 0
		for i in open.size():
			if open[i].cost < open[bi].cost:bi = i
		var cur: Dictionary = open.pop_at(bi)
		var key := "%s|%d|%d" % [cur.edge, cur.dir, cur.rev]
		if done.has(key):continue
		done[key] = true
		if cur.edge == to and cur.dir == to_dir and cur.edge != from:
			return {length = cur.length, against = cur.against, against_roads = cur.roads, reversal = cur.reversal, signals = _signals_on(cur.path)}
		if cur.length > LIMIT:continue
		for nxt: Dictionary in _successors(cur.edge, cur.dir):
			var e: Dictionary = w.graph.edges[nxt.edge]
			var against: float = 0.0 if w.graph.allows(nxt.edge, nxt.dir) else float(e.length)
			var roads: Array = cur.roads.duplicate()
			if against > 0.0 and not nxt.edge in roads:roads.append(nxt.edge)
			open.append({edge = nxt.edge, dir = nxt.dir, rev = cur.rev, cost = cur.cost + e.length + against * AGAINST_WEIGHT,
				length = cur.length + e.length, against = cur.against + against, roads = roads, reversal = cur.reversal, path = cur.path + [nxt]})
		# One reversal, on a road that is not a passenger platform.
		if allow_reversal and cur.rev == 0 and cur.edge != from and not cur.edge.contains("_P"):
			open.append({edge = cur.edge, dir = -cur.dir, rev = 1, cost = cur.cost + 2000.0, length = cur.length + float(w.graph.edges[cur.edge].length),
				against = cur.against, roads = cur.roads, reversal = cur.edge, path = cur.path + [{edge = cur.edge, dir = -cur.dir}]})
	return {}

## Signals passed in the direction of travel along a path, in order: the move is
## under signals only if one stands at its start and each covers the next part.
func _signals_on(path: Array) -> Array:
	var result := []
	for step: Dictionary in path:
		for sid: String in signal_index.get(step.edge + str(step.dir), []):result.append(sid)
	return result

var signal_index := {}

## Every edge reachable from leaving `edge` in `dir`, whatever the points are set to.
func _successors(edge: String, dir: int) -> Array:
	var n := w.graph.exit_node(edge, dir)
	var outs: Array = []
	if w.graph.switches.has(n):
		var sw: Dictionary = w.graph.switches[n]
		outs = [sw.normal, sw.reverse] if edge == sw.trunk else [sw.trunk]
	else:
		for e in w.graph.nodes[n].edges:
			if e != edge:outs.append(e)
	var result := []
	for out in outs:
		result.append({edge = out, dir = 1 if w.graph.edges[out].a == n else -1})
	return result

func _describe(from: String, to: String, dir: int, found: Dictionary, leaving: int = 0) -> Dictionary:
	return {from = from, to = to, dir = dir, leaving = leaving, ok = not found.is_empty(), length = found.get("length", 0.0),
		against = found.get("against", 0.0), against_roads = found.get("against_roads", []), reversal = found.get("reversal", ""), signals = found.get("signals", []),
		first_signal_on = _first_signal_edge(found)}

func _first_signal_edge(found: Dictionary) -> String:
	var sig: Array = found.get("signals", [])
	return "" if sig.is_empty() else str(w.signals[sig[0]].edge)

func _print_row(code: String, row: Dictionary) -> void:
	print("STATION %s %s depots=%d platforms=%d starts=%s ends=%s" % [code, row.name, row.depot_roads.size(), row.platform_roads.size(), str(row.starts), str(row.ends)])
	for kind in ["out", "back"]:
		for r: Dictionary in row[kind]:
			var tag := "OK" if r.ok and r.against == 0 and r.reversal == "" else ("AGAINST %.0f m %s" % [r.against, str(r.against_roads)] if r.ok and r.reversal == "" else ("REVERSE at %s, against %.0f m" % [r.reversal, r.against] if r.ok else "NONE"))
			print("  %s %s -> %s dir %+d: %s (%.0f m)" % [kind, r.from, r.to, r.dir, tag, r.length])
