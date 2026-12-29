extends RefCounted
## The railway as the build left it (docs/load-time.md). Laying it out
## (Kerala.build: 6 s in the game, 16 s from the project folder), reading its signature
## and finding every signal's routes gives the same answer every time, so the build does
## it once (tools/prepare_railway.gd) and the game reads the result in a fraction of a
## second. Kerala.build() asks here first and lays the railway out itself when there is no
## copy, or not one of this railway: the key names the lines that are switched on, and
## from the project folder also every source file the layout is made from.
## tests/test_prepared_railway.gd: what is read back is what is laid out, field by field.
const FILE := "res://data/prepared/railway.bin"
const FORMAT := 4
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const Snapshot := preload("res://sim/world_snapshot.gd")
## Tables of the dispatcher's planner (dispatch_planner.gd), layout only, for warm().
const PLANNER := ["_gates","_gates_key","_station_ends","_station_ends_key","_adjacent_cache"]
## What a laid-out railway holds beyond an empty one. Its other caches are made again
## from these when first asked for (some hold the signals themselves). The route index and
## the set of automatic signals are kept as the laying out leaves them: with the native core
## the script's own index is not rebuilt, and some rules read it all the same.
const WORLD := ["signals","depots","stations","scenery","single_line_sections","foul_rows","_fouls","timed_limits","_signals_on",
	"_route_options_cache","_timed_routes","_route_topology_size","_automatic_eligible","_next_auto_update",
	"_claims_stamp","_edge_claims","_point_claims","_direction_claims","_section_claims","_section_directions","_automatic_set","_automatic_set_size"]
const GRAPH := ["nodes","edges","switches","metric_nodes"]
## On the prepared railway: its planner tables; the scenery's copy asks for it too.
const META := &"prepared_railway"
static var off := OS.get_environment("TRAIN_GAME_PREPARED") == "0"

static func switches(boundary_network: bool) -> Dictionary:
	var out := {boundary = boundary_network, branch = Kerala.branch_lines, north = Kerala.north_line, kyj = Kerala.kayamkulam_junction, mapped_loops = Kerala.mapped_loops,
		shunt = Kerala.shunt_moves, close = Kerala.close_tracks, loops = Kerala.capacity_loops, tests = Kerala.test_lines}
	for name: String in Kerala.EXTRA_LINES: out[name] = Kerala.switch_on(name)
	return out

## A packaged game trusts its own copy (the build made it from the same files). From the
## project folder the sources are part of the key, so an edit is never answered with
## yesterday's railway. (The map tiles are too many to look at: only their indexes are.)
static func packaged() -> bool: return OS.has_feature("template")

const SOURCES := ["res://sim", "res://sim/layouts", "res://data/routes/kerala_coast", "res://data/routes/kerala_coast/lines", "res://data/routes/kerala_coast/station_overrides", "res://data/routes/kerala_coast/line_overrides", "res://data/routes/kerala_coast/yards", "res://data/routes/kerala_coast/fouling"]
static func key(boundary_network: bool, folders: Array = SOURCES, stamped: bool = not packaged()) -> String:
	var parts := [FORMAT, Engine.get_version_info().string, switches(boundary_network)]
	if stamped: parts.append(stamps(folders))
	return JSON.stringify(parts).sha256_text()

static func stamps(folders: Array) -> Array:
	var out := []
	for folder: String in folders:
		for name: String in DirAccess.get_files_at(folder):
			if name.get_extension() in ["gd", "json", "csv"]:
				var path := folder.path_join(name)
				out.append([path, FileAccess.get_modified_time(path), FileAccess.get_size(path)])
	return out

# --- the file: a key, then parts of zstd-packed variants ----------------------

## `answers`: the keys it answers to (the project folder's and the packaged game's).
static func write(path: String, answers: Array, parts: Dictionary) -> int:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null: return FileAccess.get_open_error()
	file.store_pascal_string("|".join(answers))
	file.store_32(parts.size())
	for name: String in parts:
		var raw := var_to_bytes(parts[name])
		var small := raw.compress(FileAccess.COMPRESSION_ZSTD)
		file.store_pascal_string(name); file.store_64(raw.size()); file.store_64(small.size()); file.store_buffer(small)
	return OK

## The file's parts, or {} when it is missing or of another railway. Each part is
## unpacked on a thread of its own.
static func read(path: String, stamp: String) -> Dictionary:
	if not FileAccess.file_exists(path): return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or not stamp in file.get_pascal_string().split("|"): return {}
	var threads := []; var out := {}; var names := []; var boxes := []
	for i in file.get_32():
		names.append(file.get_pascal_string())
		var size := file.get_64()
		var small := file.get_buffer(file.get_64())
		var box := []; boxes.append(box)
		var thread := Thread.new(); threads.append(thread)
		thread.start(func() -> void: box.append(bytes_to_var(small.decompress(size, FileAccess.COMPRESSION_ZSTD))))
	for i in threads.size():
		(threads[i] as Thread).wait_to_finish()
		if boxes[i].is_empty() or boxes[i][0] == null: return {}
		out[names[i]] = boxes[i][0]
	return out

# --- the railway --------------------------------------------------------------

## `scenery.route` is a copy of the merged map's route with the same big tables inside
## (alignment, chainage, spans): those are stored once and put back by name.
static func parts_of(w: RailWorld) -> Dictionary:
	# A signal's routes are kept from the first question on, with their costs at the speed
	# limits of that moment, and some limits go by the time of day. So the railway holds the
	# routes asked for while it was laid out and no others; the rest are warm()'s, and only
	# those no such limit bears on.
	var laid: Dictionary = w._route_options_cache.duplicate(); var timed: Dictionary = w._timed_routes.duplicate()
	var steady := steady_routes(w, laid)
	w._route_options_cache = laid.duplicate(); w._timed_routes = timed.duplicate()
	var planner = w.dispatcher()._planner
	planner.gates(w)
	for st: Dictionary in w.stations: planner._adjacent_sections(w, st)
	var world := {}; var tables := {}; var graph := {}
	for name: String in WORLD: world[name] = w.get(name)
	world._route_options_cache = laid; world._timed_routes = timed
	var merged := Kerala.merged()
	world.scenery = w.scenery.duplicate()
	var shared := []; var own := {}
	for name in w.scenery.route:
		if merged.route.has(name) and is_same(merged.route[name], w.scenery.route[name]): shared.append(name)
		else: own[name] = w.scenery.route[name]
	world.scenery.route = own
	world.route_order = w.scenery.route.keys(); world.route_shared = shared
	world.frames_shared = is_same(w.scenery.get("frames"), merged.route.get("frames"))
	world.automatic_signals = Array(w.automatic_signals)
	for name: String in PLANNER: tables[name] = planner.get(name)
	tables.routes = steady
	for name: String in GRAPH: graph[name] = w.graph.get(name)
	return {world = world, nodes = {nodes = graph.nodes, switches = graph.switches, metric_nodes = graph.metric_nodes}, edges = {edges = graph.edges},
		merged = merged, planner = tables, signature = [Snapshot.signature(w)]}

## The routes of the signals not in `laid` that are the same at any hour: worked out with the
## limits as they are with no timed limit in force and once more with every one at its strictest. A stricter limit only
## makes a route dearer, so what is the same at both ends is the same in between.
static func steady_routes(w: RailWorld, laid: Dictionary) -> Dictionary:
	var found := []; var limits := {}
	for strict: bool in [false, true]:
		for zone: Dictionary in w.timed_limits:
			for id: String in zone.edges:
				if not limits.has(id): limits[id] = w.graph.edges[id].speed_limit
				if not strict: w.graph.edges[id].speed_limit = w.graph.edges[id].base_limit
				for variant: Dictionary in (zone.variants if strict else []): w.graph.edges[id].speed_limit = minf(w.graph.edges[id].speed_limit, variant.limit)
		w._route_options_cache = {}
		var all := {}
		for sid: String in w.signals:
			if not laid.has(sid): all[sid] = w.route_options(sid)
		found.append(all)
	for id: String in limits: w.graph.edges[id].speed_limit = limits[id]
	var out := {}
	for sid: String in found[0]:
		if var_to_bytes(found[0][sid]) == var_to_bytes(found[1][sid]): out[sid] = found[0][sid]
	return out

static func take(boundary_network: bool) -> RailWorld:
	if off: return null
	return of(read(FILE, key(boundary_network))) if FileAccess.file_exists(FILE) else null

static func of(parts: Dictionary) -> RailWorld:
	if parts.is_empty(): return null
	var w := RailWorld.new()
	for name: String in GRAPH: w.graph.set(name, (parts.edges if name == "edges" else parts.nodes)[name])
	Kerala.adopt_merged(parts.merged)
	var route := {}
	for name in parts.world.route_order: route[name] = parts.merged.route[name] if name in parts.world.route_shared else parts.world.scenery.route[name]
	parts.world.scenery.route = route
	if parts.world.frames_shared: parts.world.scenery.frames = parts.merged.route.frames
	for name: String in WORLD: w.set(name, parts.world[name])
	w.automatic_signals.assign(parts.world.automatic_signals)
	w.set_meta(META, parts.planner)
	w.set_meta(Snapshot.KEPT_SIGNATURE, parts.signature[0])
	return w

## The planner's tables, for a railway that came from the copy. False: work them out.
static func warm(w: RailWorld) -> bool:
	if not w.has_meta(META): return false
	var tables: Dictionary = w.get_meta(META); var planner = w.dispatcher()._planner
	for name: String in PLANNER: planner.set(name, tables[name])
	for sid: String in tables.routes:
		if not w._route_options_cache.has(sid): w._route_options_cache[sid] = tables.routes[sid]
	return true
