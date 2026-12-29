extends RefCounted
## The railway as the checks of a custom service need it (docs/custom-service.md): every road of
## every station (length, the ways it is worked, where a train stands on it, whether it has a
## platform and how long a train it holds), and from each road the fastest track to the roads of
## the next stations. Read from the sim's own railway; no station is named here.
##
## The build works it out and packs it (tools/prepare_railway.gd, data/prepared/custom_roads.bin).
## Without that file, from the project folder, it is worked out once and kept in user://.
##
## The same model as the timetable builder's (tools/tt_builder/check/network.gd, which is not in
## the package), less what only its own checks read. tests/test_custom_service.gd compares them.
const VERSION := 1
const Berth := preload("res://sim/berth_clearance.gd")
const Railway := preload("res://sim/prepared_railway.gd")
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const FILE := "res://data/prepared/custom_roads.bin"
const KEPT := "user://custom_roads.bin"
const PART := "roads"
## The fastest route between two roads: by time at the limits, at most this fast.
const ROUTE_SPEED := 130.0 / 3.6
## No route from one station road to the next is longer than this.
const SEARCH_METRES := 150000.0

static var _kept := {}
static var _kept_key := ""
static var _lock := Mutex.new()

static func key(stamped: bool = not Railway.packaged()) -> String:
	return "%d:%s" % [VERSION, Railway.key(true, Railway.SOURCES, stamped)]

## The model: from memory, the build's file, this PC's own copy, or (seconds) from the railway.
## Any thread.
static func model() -> Dictionary:
	_lock.lock()
	var wanted := key()
	if _kept.is_empty() or _kept_key != wanted:
		_kept_key = wanted
		for path: String in [FILE, KEPT]:
			_kept = Railway.read(path, wanted).get(PART, {})
			if not _kept.is_empty(): break
		if _kept.is_empty():
			_kept = from_world(Kerala.build(true))
			Railway.write(KEPT, [wanted], {PART: _kept})
	var out := _kept
	_lock.unlock()
	return out

static func from_world(w: RailWorld) -> Dictionary:
	const Board := preload("res://game/station_board.gd")
	var g: TrackGraph = w.graph
	var stations := {}
	var roads := {}
	var road_station := {}
	var order := []
	for st: Dictionary in w.stations:
		var code: String = st.code
		order.append(code)
		stations[code] = {code = code, name = str(st.name), line = str(st.get("line", "")), north = bool(st.get("north", false)), major = bool(st.get("major", false)),
			halt = bool(st.get("through_halt", false)), open = bool(st.get("passenger_open", true)), cabin = bool(st.get("cabin", false)),
			roads = Array(st.platform_tracks).map(func(r): return str(r))}
		for r: String in st.platform_tracks:
			if road_station.has(r):continue
			road_station[r] = code
			var e: Dictionary = g.edges[r]
			var detail: Dictionary = st.platform_details.get(r, {})
			var passenger: Vector2 = Berth.limits(w, r, true)
			var plain: Vector2 = Berth.limits(w, r, false)
			var face: bool = float(detail.get("platform_width", 0.0)) > 0.0 and not bool(detail.get("storage", false)) and bool(st.get("passenger_open", true))
			roads[r] = {station = code, length = float(e.length), dirs = int(e.allowed_dir),
				lo = passenger.x, hi = passenger.y, plo = plain.x, phi = plain.y, face = face and passenger.y > passenger.x,
				number = Board.platform_number(st, r)}
	# Timed limits (the sim applies them by the clock: RailWorld.apply_timed_limits).
	var timed := []
	var timed_of := {}
	for i in w.timed_limits.size():
		var z: Dictionary = w.timed_limits[i]
		timed.append({id = str(z.id), variants = z.variants.map(func(v): return {from = float(v.from), to = float(v.to), limit = float(v.limit)})})
		for id: String in z.edges:timed_of[id] = i
	var edges := {}
	var add_edge := func(id: String) -> void:
		if edges.has(id):return
		var e: Dictionary = g.edges[id]
		edges[id] = [float(e.length), float(e.get("static_limit", e.speed_limit)), float(e.get("base_limit", e.speed_limit)), int(timed_of.get(id, -1))]
	for r: String in roads:add_edge.call(r)
	var links := {}
	for r: String in roads:
		for d in [1, -1]:
			if not g.allows(r, d):continue
			var found := _explore(w, r, d, road_station)
			for link: Array in found:
				for id: String in link[2]:add_edge.call(id)
			links[r + "|" + str(d)] = found
	return {order = order, stations = stations, roads = roads, edges = edges, links = links, timed = timed}

## The fastest track route from road r (leaving it running d) to every station
## road reached before any other station's road: [[to_road, to_dir, [edges], [dirs]], ...].
static func _explore(w: RailWorld, r: String, d: int, road_station: Dictionary) -> Array:
	var g: TrackGraph = w.graph
	var best := {}
	var back := {}
	var heap: Array = []
	var start := r + "|" + str(d)
	var found := []
	_push(heap, [0.0, 0.0, r, d])
	best[start] = 0.0
	var here: String = road_station[r]
	while not heap.is_empty():
		var item: Array = _pop(heap)
		var key := "%s|%d" % [item[2], item[3]]
		if item[0] > float(best.get(key, INF)):continue
		if key != start and road_station.has(item[2]):
			if road_station[item[2]] == here and item[2] == r:continue
			var path := []
			var dirs := []
			var at: String = back.get(key, "")
			while at != "" and at != start:
				path.push_front(at.get_slice("|", 0))
				dirs.push_front(int(at.get_slice("|", 1)))
				at = back.get(at, "")
			found.append([str(item[2]), int(item[3]), path, dirs])
			continue
		if item[1] > SEARCH_METRES:continue
		var node := g.exit_node(item[2], item[3])
		var outs := []
		if g.switches.has(node):
			var sw: Dictionary = g.switches[node]
			outs = [sw.normal, sw.reverse] if item[2] == sw.trunk else [sw.trunk]
		else:
			for e: String in g.nodes[node].edges:
				if e != item[2]:outs.append(e)
		for e: String in outs:
			if w.depots.has(e):continue
			var dd := 1 if g.edges[e].a == node else -1
			if not g.allows(e, dd):continue
			var next_key := "%s|%d" % [e, dd]
			var edge: Dictionary = g.edges[e]
			var cost: float = item[0] + float(edge.length) / minf(ROUTE_SPEED, maxf(1.0, float(edge.get("static_limit", edge.speed_limit))))
			if cost < float(best.get(next_key, INF)):
				best[next_key] = cost
				back[next_key] = key
				_push(heap, [cost, item[1] + float(edge.length), e, dd])
	return found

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

# --- reading ----------------------------------------------------------------

## An edge's limit (m/s) at a clock time (seconds; < 0: as built), as
## RailWorld.apply_timed_limits sets it.
static func edge_limit(m: Dictionary, id: String, clock: float = -1.0) -> float:
	var e: Array = m.edges[id]
	if clock < 0.0 or int(e[3]) < 0:return float(e[1])
	var minute := fposmod(clock / 60.0, 1440.0)
	var limit: float = e[2]
	for v: Dictionary in m.timed[int(e[3])].variants:
		var inside: bool = (minute >= v.from and minute < v.to) if v.from <= v.to else (minute >= v.from or minute < v.to)
		if inside:return minf(limit, float(v.limit))
	return limit

## Where a train of `length` stands on road r facing d (its head; Berth.marker).
static func marker(m: Dictionary, r: String, d: int, length: float) -> float:
	var road: Dictionary = m.roads[r]
	var lo: float = road.lo if road.face else road.plo
	var hi: float = road.hi if road.face else road.phi
	return (lo + hi) * .5 + d * length * .5

## The middle of a road's berth (where a passing train is timed).
static func centre(m: Dictionary, r: String) -> float:
	var road: Dictionary = m.roads[r]
	return ((road.lo + road.hi) if road.face else (road.plo + road.phi)) * .5

## Room for a stopping train (Berth.capacity) on road r.
static func capacity(m: Dictionary, r: String, passenger: bool = true) -> float:
	var road: Dictionary = m.roads[r]
	return maxf(0.0, (road.hi - road.lo) if passenger else (road.phi - road.plo))

static func allows(m: Dictionary, r: String, d: int) -> bool:
	var dirs: int = m.roads[r].dirs
	return dirs == 0 or dirs == d

## Distance along road r from where a train running d enters it to position s.
static func from_entry(m: Dictionary, r: String, d: int, s: float) -> float:
	return s if d > 0 else float(m.roads[r].length) - s

static func link_length(m: Dictionary, link: Array) -> float:
	var total := 0.0
	for id: String in link[2]:total += float(m.edges[id][0])
	return total
