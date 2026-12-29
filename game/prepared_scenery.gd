extends RefCounted
## The scenery's own calculations over the whole railway, as the build left them
## (docs/load-time.md): the ground beside every track, station sites, where roads and
## planting may not go, speed boards, the overhead line's supports, signals' places,
## kilometre posts and the rest of the lineside, the track's sections. They were three
## threads and eight to ten seconds at every start; none depends on the service or the
## time, only on the railway and on the day's timetable (which stations are quiet, how
## long a train is): `day` in the file says which day it was made with.
## make() is the one place that works them out; geographic_world.gd takes them from
## here, or runs its own lanes when there is no copy that fits.
const Railway := preload("res://sim/prepared_railway.gd")
const FILE := "res://data/prepared/scenery.bin"
const SOURCES := ["res://game", "res://data/terrain", "res://assets/models/scenery", "res://assets/open_trackside/works"] # the third: road heights, which the overhead line's supports keep out of
const GeoData := preload("res://game/geographic_data.gd")
const Native := preload("res://sim/native_core.gd")
const Calls := preload("res://game/station_calls.gd")

static func key(stamped: bool) -> String:
	return Railway.key(true, Railway.SOURCES + SOURCES, stamped)

## What of the day's trains goes into the scenery's places.
static func day(w: RailWorld) -> Array:
	Calls.know(w)
	var quiet := []
	for st: Dictionary in w.stations:
		if Calls.quiet(w.graph, st): quiet.append(str(st.code))
	return [preload("res://sim/track_speed_boards.gd").clearance_length(w), quiet]

# --- reading ahead ------------------------------------------------------------

## Read on a thread from the moment Home is up (launch.gd): it is there when a journey
## begins. One copy at a time; a journey takes it for its own.
static var _thread: Thread
static var _found := {}
static var _lock := Mutex.new()
static func begin() -> void:
	_lock.lock(); _begin(); _lock.unlock()
static func _begin() -> void:
	if _thread != null or not _found.is_empty() or Railway.off or not Native.scenery() or not FileAccess.file_exists(FILE): return
	var stamp := key(not Railway.packaged())
	_thread = Thread.new()
	_thread.start(func() -> Dictionary: return Railway.read(FILE, stamp))

static func _collect() -> Dictionary:
	begin()
	if _thread != null:
		_found = _thread.wait_to_finish(); _thread = null
	var out := _found
	_found = {}
	return out

## Whether the thread is still reading (the loading screen keeps moving meanwhile).
static func reading() -> bool: return _thread != null and _thread.is_alive()

## At exit: a thread left running is an error.
static func finish() -> void:
	if _thread != null: _thread.wait_to_finish(); _thread = null
	_found = {}

## The parts for this railway, or {}.
static func take(w: RailWorld) -> Dictionary:
	if not w.has_meta(Railway.META) or not w.scenery.get("boundary_network", false): finish(); return {}
	var parts := _collect()
	if parts.is_empty() or parts.places.day != day(w): return {}
	return parts

# --- the parts ----------------------------------------------------------------

## The terrain data with the railway in it. `geo.station_sites` and what follows it are set too.
static func geo_of(w: RailWorld, parts: Dictionary):
	var geo = GeoData.new(w.scenery.route, parts.ground)
	geo.ground_rows = parts.rows.ground
	geo.formation_support = preload("res://game/geographic_formation_support.gd").new()
	geo.formation_support.restore(parts.rows.support)
	geo.station_sites = parts.places.sites
	geo.road_reservations = preload("res://game/geographic_road_reservations.gd").new()
	geo.road_reservations.cells = parts.reservations.cells; geo.road_reservations.count = parts.reservations.count
	geo._native_ground()
	return geo

static func clearance_of(parts: Dictionary):
	var clearance = preload("res://game/geographic_scenery_occupancy.gd").new()
	clearance.restore(parts.rows.clearance)
	return clearance

## Works everything out, exactly as geographic_world.gd's lanes do.
static func make(w: RailWorld) -> Dictionary:
	var stamp := day(w)
	var geo = GeoData.new(w.scenery.route)
	geo.install_railway(w)
	geo.station_sites = preload("res://game/coastal_station_sites.gd").build(w, geo)
	geo.road_reservations = preload("res://game/geographic_road_reservations.gd").new(w, geo.station_sites)
	var clearance = preload("res://game/vegetation_clearance.gd").build(w)
	var boards = preload("res://game/track_speed_board_view.gd").new(w, clearance)
	add_boards(clearance, boards)
	var wires = preload("res://game/geographic_ohe_layout.gd").new(w)
	geo.vegetation_clearance = clearance
	var lineside = preload("res://game/lineside_furniture_view.gd").new(w, geo, clearance)
	var state: Dictionary = lineside.state().duplicate(true)
	add_lineside(clearance, lineside)
	preload("res://game/vegetation_clearance.gd").add_backs(clearance, w)
	const SignalPlace := preload("res://game/signal_post_place.gd")
	geo._native_ground()
	var ground := {}
	for name: String in GeoData.FIXED: ground[name] = geo.get(name)
	return {ground = ground,
		rows = {ground = geo.ground_rows, support = geo.formation_support.state(), clearance = clearance.state()},
		reservations = {cells = geo.road_reservations.cells, count = geo.road_reservations.count},
		places = {day = stamp, sites = geo.station_sites, boards = boards.jobs, wires = wires.state(), lineside = state,
			signals = SignalPlace.placements(w.graph, SignalPlace.index(w.graph), w.signals),
			corridor = preload("res://game/railway_render_budget.gd").corridor_tiles(geo.segments)},
		track = track_sections(w)}

static func add_boards(clearance, boards) -> void:
	for board in boards.jobs:
		var p := Vector2(board.point.x, board.point.z)
		clearance.add_road(p, p, 1.2)

static func add_lineside(clearance, lineside) -> void:
	for item in lineside.jobs:
		var p := Vector2(item.point.x, item.point.z)
		clearance.add_road(p, p, 1.0)

## The track's 256 m sections, and which stand in each 512 m cell.
static func track_sections(world: RailWorld) -> Dictionary:
	var jobs := []; var index := {}
	for eid in world.graph.edges:
		var edge: Dictionary = world.graph.edges[eid]
		for start in range(0, ceili(edge.length), 256):
			var end := minf(start + 256, edge.length)
			var p := world.graph.position(eid, (start + end) * .5)
			var nodes: Array = []
			# Each point assembly belongs to the last/first chunk of its trunk.
			for node in [edge.a, edge.b]:
				if not world.graph.switches.has(node) or world.graph.switches[node].trunk != eid: continue
				if (node == edge.a and start == 0) or (node == edge.b and end >= edge.length): nodes.append(node)
			var cell := Vector2i(floori(p.x / 512), floori(p.z / 512))
			if not index.has(cell): index[cell] = []
			index[cell].append(jobs.size())
			jobs.append({id = "track:" + eid + ":" + str(start), kind = "track", edge = eid, start = float(start), end = end, nodes = nodes, point = p})
	return {jobs = jobs, index = index}
