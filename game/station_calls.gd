extends RefCounted
## Which stations no train of the loaded day calls at (docs/platform-life.md, "Stations with
## no trains"). They are open but quiet: their staff, two people sheltering at most, no
## waiting crowd, sellers, trolleys, porters or rank of autos.
##
## Read from the timetables of the railway's own trains, all of the day's: those still to
## enter, those running and those stabled (they stay in world.trains). Never a list of names:
## a station gets its people when a day with a call there is loaded. A station whose
## next train is hours away has its calls and is not quiet.
##
## Settled once for each railway, on the main thread before the scenery's builders start: the
## people drawn, the walker's map and the umbrellas are made at different times, on different
## threads, and must agree. A railway with no timetable (tools, tests, a fleet drive) is not
## known, and every station of it has its people.
const KEEP := 4
static var _lock := Mutex.new()
static var _known := {}   # the track graph's instance id -> {code: true} of its quiet stations

## Settles `world`'s quiet stations, once (main thread: it reads the trains).
static func know(world) -> void:
	if world == null: return
	var key: int = world.graph.get_instance_id()
	_lock.lock()
	var have: bool = _known.has(key)
	_lock.unlock()
	if have: return
	var roads := {}
	for train in world.trains.values():
		var timetable = train.timetable if train.timetable != null else train.completed_timetable
		if timetable == null or preload("res://sim/stock/ported_stock.gd").light_engine(train.stock_kind): continue # an engine alone calls for nobody
		for stop: Dictionary in timetable.stops: roads[stop.block] = true
	if roads.is_empty(): return
	var quiet_ones := {}
	for station: Dictionary in world.stations:
		var tracks: Array = station.get("platform_tracks", [])
		if not tracks.any(func(road): return roads.has(road)): quiet_ones[str(station.code)] = true
	_lock.lock()
	while _known.size() >= KEEP: _known.erase(_known.keys()[0])
	_known[key] = quiet_ones
	_lock.unlock()

## Does no train of the day call here? Any thread; false on a railway not known.
static func quiet(graph, station: Dictionary) -> bool:
	if graph == null: return false
	_lock.lock()
	var found: bool = _known.get(graph.get_instance_id(), {}).has(str(station.get("code", "")))
	_lock.unlock()
	return found
