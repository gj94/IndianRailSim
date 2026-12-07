extends RefCounted
## The timetable builder's catalogue: stations, their platforms and lines, the links
## between neighbouring stations, and the stock (docs/tt-builder.md, "The catalogue").
##
## load() reads a cached JSON file. The cache is keyed on a hash of the railway's
## sources (sim/, the route data without its scenery tiles and elevation, and the
## builder itself); only when that changes is the railway built again
## (catalogue_build.gd, about 10 s). A warm load reads no simulation script.
##
## Preloaded by path (no class_name), so it stays out of the game's class cache.

const CACHE_DIR := "user://tt_builder"
const CACHE_FILE := "catalogue.json"
const BUILDER := "res://tools/tt_builder/core/catalogue_build.gd"
## What the cache key hashes: every .gd/.json/.csv file under these, except the
## folders named in SKIP (scenery only; they do not change stations or track).
const SOURCES := ["res://sim", "res://data/routes/kerala_coast", "res://tools/tt_builder/core/catalogue_build.gd"]
const SKIP := ["tiles", "elevation"]
const EXTENSIONS := ["gd", "json", "csv"]

var ok := false
var error := ""
## How this catalogue was had: {path, key, built (true when the railway was built
## for it), key_ms, read_ms, build_ms, total_ms}.
var info := {}
var data := {}
var _by_code := {}
var _out := {} # "code|dir" -> [[to code, to dir, length_m, run_s, line], ...]
var _search := [] # [[code, lowercase code, lowercase name, name words, 0 (passenger) or 1]]
var _stocks := {}

## The catalogue, from the cache when it is current, otherwise built (and cached).
## `cache_dir`: where the cache lives (user://tt_builder unless given; tests use
## their own). `rebuild`: build even when the cache is current.
static func load(cache_dir: String = "", rebuild: bool = false) -> RefCounted:
	var began := Time.get_ticks_usec()
	var catalogue = new()
	var directory := CACHE_DIR if cache_dir.is_empty() else cache_dir
	var path := directory.path_join(CACHE_FILE)
	var key := source_key()
	catalogue.info = {path = path, key = key, built = false, key_ms = (Time.get_ticks_usec() - began) / 1000.0}
	var read_from := Time.get_ticks_usec()
	if not rebuild and FileAccess.file_exists(path):
		var cached = JSON.parse_string(FileAccess.get_file_as_string(path))
		if cached is Dictionary and cached.get("key", "") == key and cached.get("format", "") == "ttb-catalogue/1":
			catalogue._take(cached)
	catalogue.info.read_ms = (Time.get_ticks_usec() - read_from) / 1000.0
	if not catalogue.ok:
		var build_from := Time.get_ticks_usec()
		var built: Dictionary = ResourceLoader.load(BUILDER).build()
		catalogue.info.build_ms = (Time.get_ticks_usec() - build_from) / 1000.0
		catalogue.info.built = true
		if not built.ok:
			catalogue.error = built.error
			return catalogue
		built.data.key = key
		catalogue._take(built.data)
		# Written beside it and moved into place, so another process reading the
		# cache meanwhile never sees half a file.
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
		var partial := "%s.%d.tmp" % [path, OS.get_process_id()]
		var file := FileAccess.open(partial, FileAccess.WRITE)
		if file == null:catalogue.info.cache_error = "The catalogue cache could not be written to " + path
		else:
			file.store_string(JSON.stringify(built.data, "\t"))
			file.close()
			if DirAccess.rename_absolute(partial, path) != OK:
				DirAccess.remove_absolute(partial)
				catalogue.info.cache_error = "The catalogue cache could not be written to " + path
	catalogue.info.total_ms = (Time.get_ticks_usec() - began) / 1000.0
	return catalogue

## SHA-256 over "path sha256" lines of every source file (see SOURCES), and the
## engine version.
static func source_key() -> String:
	var lines := PackedStringArray()
	for root: String in SOURCES:
		if root.get_extension() in EXTENSIONS:lines.append("%s %s" % [root, FileAccess.get_sha256(root)])
		else:_walk(root, lines)
	lines.sort()
	lines.append("engine " + Engine.get_version_info().string)
	return "\n".join(lines).sha256_text()

static func _walk(path: String, lines: PackedStringArray) -> void:
	var dir := DirAccess.open(path)
	if dir == null:return
	for name in dir.get_files():
		if name.get_extension() in EXTENSIONS:lines.append("%s %s" % [path.path_join(name), FileAccess.get_sha256(path.path_join(name))])
	for name in dir.get_directories():
		if name not in SKIP:_walk(path.path_join(name), lines)

func _take(source: Dictionary) -> void:
	data = source
	_by_code.clear(); _out.clear(); _search.clear(); _stocks.clear()
	for st: Dictionary in data.get("stations", []):
		_by_code[st.code] = st
		for platform: Dictionary in st.platforms:
			platform.dirs = platform.dirs.map(func(d): return int(d))
			platform.numbers = platform.numbers.map(func(n): return int(n))
			platform.number = int(platform.number)
		var name: String = _fold(st.name)
		_search.append([st.code, st.code.to_lower(), name, Array(name.split(" ", false)), 0 if st.get("passenger", true) else 1])
	for link: Dictionary in data.get("links", []):
		link.from_dir = int(link.from_dir); link.to_dir = int(link.to_dir)
		var key: String = link.from + "|" + str(link.from_dir)
		if not _out.has(key):_out[key] = []
		_out[key].append([link.to, link.to_dir, float(link.length_m), float(link.run_s), str(link.get("line", ""))])
	for stock: Dictionary in data.get("stocks", []):
		_stocks[stock.id] = stock
		for rake: Dictionary in stock.rakes:rake.cars = int(rake.cars)
	for klass: Dictionary in data.get("classes", []):klass.priority = int(klass.priority)
	ok = not _by_code.is_empty()
	if not ok:error = "The catalogue has no stations"

static func _fold(text: String) -> String:
	var out := ""
	for c in text.to_lower():
		out += c if (c >= "a" and c <= "z") or (c >= "0" and c <= "9") else " "
	return " ".join(out.split(" ", false))

## Every station, in the railway's order: {code, name, platforms: [{id, label,
## length_m, through, ...}], lines: [line ids], ...} (docs/tt-builder.md lists every key).
func stations() -> Array:
	return data.get("stations", [])

## A station by code, or {}.
func station(code: String) -> Dictionary:
	return _by_code.get(code, {})

## A platform of a station by its id, or {}.
func platform(code: String, id: String) -> Dictionary:
	for p: Dictionary in station(code).get("platforms", []):
		if p.id == id:return p
	return {}

## The lines: [{id, name}].
func lines() -> Array:
	return data.get("lines", [])

## Station codes matching `text` for a search-as-you-type picker, best first: the
## code itself, codes beginning with it, names beginning with it, then names where
## every word typed begins a word of the name (or the code), then names containing
## it; within each, stations open to passengers before cabins, then by name. Case
## and punctuation are ignored. Empty text gives nothing.
func find(text: String) -> Array:
	var query := _fold(text)
	if query.is_empty():return []
	var words := Array(query.split(" ", false))
	var tiers := [[], [], [], [], []]
	var compact := query.replace(" ", "")
	for row: Array in _search:
		var tier := -1
		if row[1] == compact:tier = 0
		elif row[1].begins_with(compact):tier = 1
		elif row[2].begins_with(query):tier = 2
		elif words.all(func(w): return row[1].begins_with(w) or row[3].any(func(n): return n.begins_with(w))):tier = 3
		elif row[2].contains(query):tier = 4
		if tier >= 0:tiers[tier].append(row)
	var result := []
	for tier: Array in tiers:
		tier.sort_custom(func(a, b): return a[2] < b[2] if a[4] == b[4] else a[4] < b[4])
		for row: Array in tier:result.append(row[0])
	return result

## The stock: [{id, label, kind, rakes: [{id, label, length_m, max_kmh, cars}],
## length_m, max_kmh, reversible, class, base}].
func stocks() -> Array:
	return data.get("stocks", [])

func stock(id: String) -> Dictionary:
	return _stocks.get(id, {})

## Service classes: [{id, label, priority, speed_kmh}].
func classes() -> Array:
	return data.get("classes", [])

## Links between neighbouring stations: [{from, from_dir, to, to_dir, length_m, run_s, line}].
func links() -> Array:
	return data.get("links", [])

## The shortest way from one station to another, through `via` in order, without
## changing direction except at a via station written with a trailing "!" (a
## reversing call, e.g. "SRR!"). {ok, stations: [codes in order, passed ones
## included], length_m, error}, and `dirs` (running direction at each station,
## +1 increasing chainage; where it turns round, the direction it arrives in),
## `run_s` (at line speed), `reverses` (codes). `from_dir`: leave the first
## station running this way (0: either); `to_dir`: arrive at the last so.
func path(from_code: String, to_code: String, via := [], from_dir: int = 0, to_dir: int = 0) -> Dictionary:
	var fail := func(reason: String): return {ok = false, stations = [], length_m = 0.0, error = reason, dirs = [], run_s = 0.0, reverses = []}
	var targets := []
	for raw in via:targets.append([str(raw).trim_suffix("!"), str(raw).ends_with("!")])
	targets.append([to_code, false])
	for code in [from_code] + targets.map(func(t): return t[0]):
		if not _by_code.has(code):return fail.call("Unknown station " + str(code))
	# Dijkstra over (layer, station, direction): layer = via stations reached so far.
	var last := targets.size()
	var dist := {}
	var back := {}
	var heap := []
	for d in ([1, -1] if from_dir == 0 else [from_dir]):
		var start := _state(0, from_code, d)
		dist[start] = 0.0
		_push(heap, [0.0, 0, from_code, d])
	var found := ""
	while not heap.is_empty():
		var top: Array = _pop(heap)
		var layer: int = top[1]; var code: String = top[2]; var d: int = top[3]
		var key := _state(layer, code, d)
		if top[0] > dist.get(key, INF):continue
		if layer == last:
			if to_dir == 0 or d == to_dir:
				found = key; break
			continue
		var moves := []
		# Reaching this layer's target moves to the next layer (turning round there if asked).
		if code == targets[layer][0]:
			moves.append([layer + 1, code, -d if targets[layer][1] else d, 0.0])
		for link: Array in _out.get(code + "|" + str(d), []):
			moves.append([layer, link[0], link[1], link[2]])
		for m: Array in moves:
			var next := _state(m[0], m[1], m[2])
			var cost: float = top[0] + m[3]
			if cost < dist.get(next, INF):
				dist[next] = cost; back[next] = key
				_push(heap, [cost, m[0], m[1], m[2]])
	if found.is_empty():
		return fail.call("No way from %s to %s%s without turning round" % [from_code, to_code, (" via " + ", ".join(via)) if not via.is_empty() else ""])
	var states := [found]
	while back.has(states[0]):states.push_front(back[states[0]])
	var codes := []; var dirs := []; var reverses := []
	var run := 0.0
	var leaving := 0
	for k in states.size():
		var parts: PackedStringArray = states[k].split("|")
		var code: String = parts[1]; var d := int(parts[2])
		if not codes.is_empty() and codes[-1] == code:
			if leaving != d:reverses.append(code)
			leaving = d
			continue
		if not codes.is_empty():run += _link_seconds(codes[-1], leaving, code, d)
		codes.append(code); dirs.append(d); leaving = d
	return {ok = true, stations = codes, length_m = snappedf(float(dist[found]), 1.0), error = "", dirs = dirs, run_s = run, reverses = reverses}

func _link_seconds(a: String, da: int, b: String, db: int) -> float:
	for link: Array in _out.get(a + "|" + str(da), []):
		if link[0] == b and link[1] == db:return link[3]
	return 0.0

static func _state(layer: int, code: String, d: int) -> String:
	return "%d|%s|%d" % [layer, code, d]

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
