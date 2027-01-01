extends RefCounted
## The timetable builder's catalogue, made from the railway itself (the slow path:
## the whole Kerala railway is built, about 5 s). catalogue.gd keeps the result in a
## cache and calls this only when the railway's sources have changed
## (docs/tt-builder.md, "The catalogue").
##
## Stations come from RailWorld.stations, platforms from their platform roads, links
## between neighbouring stations from a walk over the track graph, and stock from
## sim/stock/ported_stock.gd. Nothing here changes the railway or any game state;
## the Kerala layout's line switches are set to the shipped railway's for the build
## and put back afterwards.

## Bump when the catalogue's contents change shape (it is part of the cache key).
const VERSION := 1
## A walk out of a station gives up beyond this (no two neighbours are further apart).
const WALK_LIMIT_M := 90000.0
## Line ids: the station's own `line`, the north continuation and the coast line.
const LINE_NAMES := {
	"north": "Kozhikode - Shoranur - Ernakulam",
	"coast": "Ernakulam - Alappuzha - Thiruvananthapuram - Nagercoil",
	"kottayam": "Ernakulam - Kottayam - Kayamkulam",
	"palakkad": "Shoranur - Palakkad - Coimbatore",
	"nilambur": "Shoranur - Nilambur",
	"guruvayur": "Thrissur - Guruvayur",
}
const LINE_ORDER := ["north", "coast", "kottayam", "palakkad", "nilambur", "guruvayur"]
## Service classes as the game's timetables use them (tools/timetables/kerala_overtakes.gd
## PRIORITIES and SPEED_CAP; sim/precedence.gd tiers).
const CLASSES := [
	{id = "local", label = "Passenger / MEMU", priority = 30, speed_kmh = 110.0},
	{id = "mail", label = "Mail / Express", priority = 55, speed_kmh = 110.0},
	{id = "superfast", label = "Superfast", priority = 75, speed_kmh = 110.0},
	{id = "vande_bharat", label = "Vande Bharat", priority = 95, speed_kmh = 130.0},
]
## Stock kinds by family, as the shipped day books them.
const KINDS := {
	"vb8": "vande_bharat", "vb16": "vande_bharat", "vb8o": "vande_bharat", "vb16o": "vande_bharat",
	"memu3": "memu", "demu": "memu", "emu": "memu", "emu_chn": "memu",
	"icf": "mail", "icf_wdm3a": "mail", "icf_wdm3d": "mail", "icf_wag9": "mail", "lhb_wag9": "mail",
	"lhb_wap5": "superfast", "tejas": "superfast", "humsafar": "superfast", "garibrath": "superfast",
}
const KIND_CLASS := {memu = "local", mail = "mail", express = "mail", superfast = "superfast", vande_bharat = "vande_bharat"}

## The Kerala layout's switches that change which railway is built.
const SWITCHES := ["branch_lines", "north_line", "palakkad_line", "nilambur_line", "guruvayur_line",
	"shoranur_chord", "ernakulam_chord", "kayamkulam_junction", "dindigul_line", "pollachi_line", "chennai_line", "mapped_loops", "test_lines"]

## The shipped railway, built as the shipped day plays on it (boundary network).
static func shipped_world() -> RailWorld:
	return on_shipped_railway(func(): return load("res://sim/layouts/kerala_coast.gd").build(true))

## Calls `work` with the Kerala layout switched to the shipped railway (every
## further line on), puts the switches back and returns what `work` returned.
static func on_shipped_railway(work: Callable):
	var Kerala = load("res://sim/layouts/kerala_coast.gd")
	var saved := {}
	for name: String in SWITCHES:saved[name] = Kerala.get(name)
	Kerala.todays_railway(false)
	Kerala.branch_lines = true
	Kerala.north_line = true
	Kerala.test_lines = []
	var result = work.call()
	for name: String in SWITCHES:Kerala.set(name, saved[name])
	return result

## {ok, data, error}: the catalogue's contents (catalogue.gd's cache file).
static func build(w: RailWorld = null) -> Dictionary:
	var began := Time.get_ticks_msec()
	if w == null:w = shipped_world()
	if w == null or w.stations.is_empty():return {ok = false, data = {}, error = "The railway could not be built"}
	var road_station := {}
	for st: Dictionary in w.stations:
		for road: String in st.platform_tracks:road_station[road] = str(st.code)
	var stations := []
	for st: Dictionary in w.stations:stations.append(_station(w, st))
	var links := _links(w, road_station)
	var own := {}
	for row: Dictionary in stations:own[row.code] = row.line
	var lines_of := {}
	for row: Dictionary in stations:lines_of[row.code] = {row.line: true}
	for link: Dictionary in links:
		link.line = _link_line(own[link.from], own[link.to])
		lines_of[link.from][link.line] = true
		lines_of[link.to][link.line] = true
	for row: Dictionary in stations:
		row.lines = LINE_ORDER.filter(func(id): return lines_of[row.code].has(id))
	var lines := []
	for id: String in LINE_ORDER:
		if stations.any(func(row): return row.line == id):lines.append({id = id, name = LINE_NAMES[id]})
	return {ok = true, error = "", data = {format = "ttb-catalogue/1", version = VERSION, engine = Engine.get_version_info().string,
		build_ms = Time.get_ticks_msec() - began, lines = lines, stations = stations, links = links, stocks = stocks(), classes = CLASSES.duplicate(true)}}

static func _own_line(st: Dictionary) -> String:
	if st.get("north", false):return "north"
	var line := str(st.get("line", ""))
	return "coast" if line.is_empty() else line

## A link between two stations belongs to the branch line where it meets the trunk
## (north and coast), else to the line both are on.
static func _link_line(a: String, b: String) -> String:
	var trunk := ["north", "coast"]
	if a == b:return a
	if a in trunk and b in trunk:return "north"
	if a in trunk:return b
	if b in trunk:return a
	return b

static func _station(w: RailWorld, st: Dictionary) -> Dictionary:
	const Board := preload("res://game/station_board.gd")
	const Berth := preload("res://sim/berth_clearance.gd")
	var platforms := []
	for road: String in st.platform_tracks:
		var detail: Dictionary = st.platform_details.get(road, {})
		var numbers: Array = detail.get("platform_numbers", []).map(func(n): return int(n))
		var faced: bool = float(detail.get("platform_width", 0.0)) > 0.0
		var number: int = Board.platform_number(st, road)
		var label := ("Platform " + "/".join(numbers.map(func(n): return str(n)))) if not numbers.is_empty() else "Platform %d" % number
		if not faced:label = "Road %d (no platform)" % number
		var dirs := []
		for d in [1, -1]:
			if w.graph.allows(road, d):dirs.append(d)
		var through := true
		for d in dirs:
			if _exits(w.graph, road, d).is_empty():through = false
		# A passenger call fits only on a road with a platform face, at a station open
		# to passengers (sim/berth_clearance.gd: Timetable stops are passenger stops).
		platforms.append({id = road, label = label, length_m = snappedf(Berth.capacity(w, road, true), .1),
			room_m = snappedf(Berth.capacity(w, road, false), .1), through = through,
			platform = faced, main = str(detail.get("service", "")) == "main", numbers = numbers, number = number,
			lane = str(detail.get("lane", "")), dirs = dirs, storage = bool(detail.get("storage", false))})
	var kind := "station"
	if st.get("cabin", false):kind = "cabin"
	elif st.get("through_halt", false):kind = "halt"
	return {code = str(st.code), name = str(st.name), line = _own_line(st), lines = [], kind = kind,
		passenger = bool(st.get("passenger_open", true)) and not st.get("cabin", false), halt = bool(st.get("through_halt", false)),
		lat = float(st.get("lat", 0.0)), lon = float(st.get("lon", 0.0)), platforms = platforms}

## The edges a train can move onto out of `edge` running `dir` (any setting of the
## points), as sim/route_distances.gd indexes them.
static func _exits(g: TrackGraph, edge: String, dir: int) -> Array:
	var node := g.exit_node(edge, dir)
	var out := []
	var candidates: Array = g.nodes[node].edges
	if g.switches.has(node):
		var sw: Dictionary = g.switches[node]
		candidates = [sw.normal, sw.reverse] if edge == sw.trunk else [sw.trunk]
	for other: String in candidates:
		if other == edge:continue
		var travel := 1 if g.edges[other].a == node else -1
		if g.allows(other, travel):out.append([other, travel])
	return out

## Neighbouring stations: from every platform road, each way it can be run, the
## first platform road of another station reached over the track (shortest), as
## {from, from_dir, to, to_dir, length_m, run_s}. Directions are running directions
## on the station's platform roads (+1: from the road's `a` end to its `b` end,
## which is increasing chainage on every station of the railway). `length_m` is
## from the middle of a road to the middle of the next station's; `run_s` the time
## to run it at the line's speed limits.
static func _links(w: RailWorld, road_station: Dictionary) -> Array:
	var g: TrackGraph = w.graph
	var best := {}
	for road: String in road_station:
		var here: String = road_station[road]
		for d in [1, -1]:
			if not g.allows(road, d):continue
			var half: float = g.edges[road].length * .5
			var seen := {}
			var heap: Array = []
			_push(heap, [half, half / maxf(1.0, g.edges[road].speed_limit), road, d])
			while not heap.is_empty():
				var top: Array = _pop(heap)
				var key: String = top[2] + "|" + str(top[3])
				if seen.has(key):continue
				seen[key] = true
				if top[0] > WALK_LIMIT_M:break
				for step: Array in _exits(g, top[2], top[3]):
					var edge: Dictionary = g.edges[step[0]]
					var other: String = road_station.get(step[0], "")
					if other == here:continue
					if not other.is_empty():
						var m: float = top[0] + edge.length * .5
						var s: float = top[1] + edge.length * .5 / maxf(1.0, edge.speed_limit)
						var id := "%s|%d|%s|%d" % [here, d, other, step[1]]
						if not best.has(id) or m < best[id].length_m:
							best[id] = {from = here, from_dir = d, to = other, to_dir = step[1], length_m = m, run_s = s}
						continue
					_push(heap, [top[0] + edge.length, top[1] + edge.length / maxf(1.0, edge.speed_limit), step[0], step[1]])
	var links := []
	for id: String in best:
		var link: Dictionary = best[id]
		link.length_m = snappedf(link.length_m, 1.0); link.run_s = snappedf(link.run_s, 1.0)
		links.append(link)
	links.sort_custom(func(a, b): return [a.from, a.from_dir, a.to] < [b.from, b.from_dir, b.to] if a.from != b.from or a.from_dir != b.from_dir or a.to != b.to else a.to_dir < b.to_dir)
	return links

static func stocks() -> Array:
	const Stock := preload("res://sim/stock/ported_stock.gd")
	var rows := []
	for id: String in Stock.CHOICES:
		var rakes := []
		for profile: String in Stock.profiles(id):
			var t := Train.new("probe", 1)
			Stock.configure(t, id, profile)
			var cars: int = Stock.formation(id, profile).size()
			# ported_stock's "fixed" label names the Vande Bharat; every one-rake family has it.
			var label := str(Stock.RAKE_LABELS.get(profile, profile))
			if profile == "fixed":label = "Fixed Vande Bharat formation" if KINDS.get(id, "") == "vande_bharat" else "Fixed formation"
			rakes.append({id = profile, label = "%s, %d m" % [label, int(round(t.length))], length_m = snappedf(t.length, .1),
				max_kmh = snappedf(t.max_speed * 3.6, .1), cars = cars})
		var kind: String = KINDS.get(id, "express")
		var row := {id = id, label = str(Stock.LABELS.get(id, id)), kind = kind, base = Stock.base(id), rakes = rakes,
			length_m = rakes[0].length_m, max_kmh = rakes[0].max_kmh, reversible = _reversible(id)}
		row["class"] = KIND_CLASS.get(kind, "mail")
		rows.append(row)
	return rows

static func _reversible(id: String) -> bool:
	var t := Train.new("probe", 1)
	preload("res://sim/stock/ported_stock.gd").configure(t, id)
	return t.can_change_ends

static func _push(heap: Array, value: Array) -> void:
	heap.append(value)
	var i := heap.size() - 1
	while i > 0:
		var parent := (i - 1) / 2
		if heap[parent][0] <= value[0]:break
		heap[i] = heap[parent]
		i = parent
	heap[i] = value

static func _pop(heap: Array) -> Array:
	var result: Array = heap[0]
	var tail: Array = heap.pop_back()
	if heap.is_empty():return result
	var i := 0
	while i * 2 + 1 < heap.size():
		var child := i * 2 + 1
		if child + 1 < heap.size() and heap[child + 1][0] < heap[child][0]:child += 1
		if tail[0] <= heap[child][0]:break
		heap[i] = heap[child]
		i = child
	heap[i] = tail
	return result
