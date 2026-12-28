extends RefCounted
## The railway as the timetable checks need it, taken from the sim's own build
## (sim/layouts/kerala_coast.gd) and cached, so that no check has to build the
## railway (about 5 s) again.
##
## The model is road-level: every road of every station (its platform tracks:
## length, speed limit, the directions it is worked, where a train stands on it,
## whether it has a platform face and how long a train it holds), and for each
## road and direction the fastest track route from that road to each road of
## the next stations reached (the edges between, with their lengths, speed
## limits, timed limits, single-line section and the signals facing the train).
## Everything is read from the sim's railway; nothing names a station.
##
## The railway is always the shipped one (every further line on, as
## tools/tt_builder/core/catalogue_build.gd shipped_world() builds it), whatever
## a test or tool switched. Cache: user://tt_builder/check/network-<key>.bin
## (TTB_CHECK_CACHE overrides the folder), keyed on a hash of the sim's sources
## and the railway's data. It is never written in the project.
const VERSION := 4
const Berth := preload("res://sim/berth_clearance.gd")
## The fastest route between two roads: by time at the limits, at most this fast.
const ROUTE_SPEED := 130.0 / 3.6
## No route from one station road to the next is longer than this.
const SEARCH_METRES := 150000.0

static var _model: Dictionary = {}
static var _key := ""
static var _thread: Thread
static var _mutex := Mutex.new()
static var _building := false
static var last_build_seconds := 0.0

static func cache_dir() -> String:
	var custom := OS.get_environment("TTB_CHECK_CACHE")
	return custom if not custom.is_empty() else "user://tt_builder/check"

## The sim's railway sources (hashed for the cache key).
static func sources() -> PackedStringArray:
	var files := PackedStringArray()
	_walk("res://sim", ["gd"], files)
	var root := "res://data/routes/kerala_coast"
	for name in DirAccess.get_files_at(root):
		if name.get_extension() == "json":files.append(root.path_join(name))
	for sub in ["lines", "station_overrides", "line_overrides", "yards"]:
		if DirAccess.dir_exists_absolute(root.path_join(sub)):_walk(root.path_join(sub), ["json"], files)
	files.append("res://tools/tt_builder/check/network.gd")
	files.append("res://tools/tt_builder/core/catalogue_build.gd")
	files.sort()
	return files

static func _walk(path: String, extensions: Array, out: PackedStringArray) -> void:
	for name in DirAccess.get_files_at(path):
		if name.get_extension() in extensions:out.append(path.path_join(name))
	for name in DirAccess.get_directories_at(path):_walk(path.path_join(name), extensions, out)


## The cache key of the railway as this process would build it.
static func key() -> String:
	var lines := PackedStringArray([str(VERSION), Engine.get_version_info().string])
	for path in sources():lines.append(path + " " + FileAccess.get_sha256(path))
	return "\n".join(lines).sha256_text()

## The model, from memory, the cache or (when `build`) by building the railway.
## Empty when there is none and `build` is false.
static func model(build: bool = true) -> Dictionary:
	_mutex.lock()
	var ready := not _model.is_empty() and _key == _session_key()
	var kept := _model
	_mutex.unlock()
	if ready:return kept
	var wanted := _session_key()
	var path := cache_dir().path_join("network-%s.bin" % wanted.substr(0, 24))
	var loaded := _read(path, wanted)
	if loaded.is_empty() and build:
		var began := Time.get_ticks_msec()
		loaded = from_world(preload("res://tools/tt_builder/core/catalogue_build.gd").shipped_world())
		loaded.key = wanted
		last_build_seconds = (Time.get_ticks_msec() - began) * .001
		_write(path, loaded)
	if loaded.is_empty():return {}
	_mutex.lock()
	_model = loaded
	_key = wanted
	_mutex.unlock()
	return loaded

static var _session := ""
## The key, worked out once a session.
static func _session_key() -> String:
	if _session.is_empty():_session = key()
	return _session

static func ready() -> bool:
	_mutex.lock()
	var answer := not _model.is_empty() and _key == _session
	_mutex.unlock()
	if answer:_join(false)
	return answer

## Loads or builds the model on a thread; ready() turns true when it is there
## (and then joins the thread), or finish() waits for it.
static func prepare_async() -> void:
	_mutex.lock()
	var busy := _building
	_building = true
	_mutex.unlock()
	if busy:return
	_join(true)
	_session_key()
	_thread = Thread.new()
	_thread.start(func():
		model(true)
		_mutex.lock()
		_building = false
		_mutex.unlock())

static func building() -> bool:
	_mutex.lock()
	var answer := _building
	_mutex.unlock()
	if not answer:_join(false)
	return answer

## Waits for prepare_async()'s thread to end (an app calls it before it quits).
static func finish() -> void:
	_join(true)

## Joins the preparing thread: always (wait), or only once it has ended.
static func _join(wait: bool) -> void:
	var thread := _thread
	if thread == null or (not wait and thread.is_alive()):return
	if not thread.is_started():
		_thread = null
		return
	thread.wait_to_finish()
	if _thread == thread:_thread = null

static func forget() -> void:
	_mutex.lock()
	_model = {}
	_key = ""
	_mutex.unlock()

static func _read(path: String, wanted: String) -> Dictionary:
	if not FileAccess.file_exists(path):return {}
	var f := FileAccess.open_compressed(path, FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	if f == null:return {}
	var data = f.get_var(false)
	f.close()
	if not data is Dictionary or data.get("version") != VERSION or data.get("key") != wanted:return {}
	return data

static func _write(path: String, data: Dictionary) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var temporary := path + ".%d.tmp" % OS.get_process_id()
	var f := FileAccess.open_compressed(temporary, FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD)
	if f == null:return
	f.store_var(data)
	f.close()
	DirAccess.rename_absolute(temporary, path)

# --- building ---------------------------------------------------------------

## Seconds before departure a rake leaves the depot for a train that sets out each way
## ("1", "-1"); 0 where no depot road leads out that way (the train is made ready at its platform).
static func _depot_leads(w: RailWorld, code: String) -> Dictionary:
	var Starts := preload("res://sim/depot_starts.gd")
	var out := {}
	for d in [1, -1]:
		var exits: Array = Starts.exits(w, code, d)
		out[str(d)] = 0.0 if exits.is_empty() else float(Starts.leads(w, exits)[0])
	return out

static func from_world(w: RailWorld) -> Dictionary:
	var g: TrackGraph = w.graph
	var stations := {}
	var roads := {}
	var road_station := {}
	var order := []
	for st: Dictionary in w.stations:
		var code: String = st.code
		order.append(code)
		stations[code] = {code = code, name = str(st.name), s = float(st.s), line = str(st.get("line", "")), major = bool(st.get("major", false)),
			halt = bool(st.get("through_halt", false)), open = bool(st.get("passenger_open", true)), cabin = bool(st.get("cabin", false)),
			depot = preload("res://sim/depot_starts.gd").depot_station(w, code), depot_lead = _depot_leads(w, code), roads = Array(st.platform_tracks).map(func(r): return str(r))}
		for r: String in st.platform_tracks:
			if road_station.has(r):continue
			road_station[r] = code
			var e: Dictionary = g.edges[r]
			var detail: Dictionary = st.platform_details.get(r, {})
			var passenger: Vector2 = Berth.limits(w, r, true)
			var plain: Vector2 = Berth.limits(w, r, false)
			var face: bool = float(detail.get("platform_width", 0.0)) > 0.0 and not bool(detail.get("storage", false)) and bool(st.get("passenger_open", true))
			var numbers: Array = Array(detail.get("platform_numbers", [])).map(func(x): return int(x))
			if numbers.is_empty() and face:numbers = [int(r.get_slice("_P", 1))] if r.get_slice("_P", 1).is_valid_int() else []
			roads[r] = {station = code, length = float(e.length), dirs = int(e.allowed_dir),
				lo = passenger.x, hi = passenger.y, plo = plain.x, phi = plain.y, face = face and passenger.y > passenger.x,
				numbers = numbers, lane = str(detail.get("lane", "")), service = str(detail.get("service", "")),
				road = int(detail.get("road", 0))}
	# Timed limits (the sim applies them by the clock: RailWorld.apply_timed_limits).
	var timed := []
	var timed_of := {}
	for i in w.timed_limits.size():
		var z: Dictionary = w.timed_limits[i]
		timed.append({id = str(z.id), variants = z.variants.map(func(v): return {from = float(v.from), to = float(v.to), limit = float(v.limit)})})
		for id: String in z.edges:timed_of[id] = i
	var edges := {}
	var signals := {}
	var add_edge := func(id: String) -> void:
		if edges.has(id):return
		var e: Dictionary = g.edges[id]
		edges[id] = [float(e.length), float(e.get("static_limit", e.speed_limit)), float(e.get("base_limit", e.speed_limit)), int(timed_of.get(id, -1)), str(w.single_line_sections.get(id, ""))]
		for d in [1, -1]:
			var on: Array = w._signals_on.get(id + "|" + str(d), [])
			if on.is_empty():continue
			# [distance from where a train running d enters the edge, automatic block signal]
			var at := []
			for sid: String in on:at.append([absf(float(w.signals[sid].s) - g.entry_s(id, d)), w.automatic_signals.has(sid)])
			at.sort_custom(func(p, q): return p[0] < q[0])
			signals[id + "|" + str(d)] = at
	for r: String in roads:add_edge.call(r)
	var links := {}
	for r: String in roads:
		for d in [1, -1]:
			if not g.allows(r, d):continue
			var found := _explore(w, r, d, road_station)
			for link: Array in found:
				for id: String in link[2]:add_edge.call(id)
			links[r + "|" + str(d)] = found
	# What a service file for this railway must carry (sim/service_pack.gd).
	var signature: String = preload("res://sim/service_pack.gd").signature(w)
	return {version = VERSION, key = "", order = order, stations = stations, roads = roads, edges = edges, signals = signals, links = links, timed = timed,
		signature = signature, built = Time.get_datetime_string_from_system(true)}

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
