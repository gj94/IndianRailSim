extends RefCounted
## Read-only: the stations ahead of a train, the road it takes through each, and the
## roads with a platform face at each, laid out as the driver sees them. For the
## driver's card only; never authority to move, and nothing in the railway is changed.
##
## The way ahead is followed as the points lie for as long as the signals are off for
## this train ("set"). Past the first signal still at danger the road is not known
## yet, so the shortest way to the next booked stop is followed and the row is marked
## as not set: a booked road for a stop, an expected one for a station run through.
const MAX_EDGES := 2400
const BEYOND_THE_STOP := 150      # pieces of track followed past the next stop
const WALK_EVERY_MS := 1000       # the way ahead is followed once a second
const MAX_MARKS_A_SIDE := 6
const Feathers := preload("res://sim/route_feathers.gd")
var _indexed_for: RailWorld
var _roads := {}          # platform road -> its station
var _walked := {}         # the last walk: {key, world, when, rows}
## The game (main.gd) calls work() every frame: a walk made again for the same situation
## is then spread over a few frames (26 Dec 2026: 3.4 ms in one frame of each second made
## that frame 18 ms among frames of 11). Off, every walk is made whole.
var spread := false
const WORK_USEC := 400
var _walking := {}        # a walk begun and not finished

func _index(world: RailWorld) -> void:
	if _indexed_for == world and not _roads.is_empty(): return
	_indexed_for = world
	_roads.clear()
	for station: Dictionary in world.stations:
		for road: String in station.get("platform_tracks", []): _roads[road] = station

## {here = row or {}, rows = [row...], late_seconds, dwell_seconds}. A row is
## {code, name, stop, route_set, distance_m, road, face, roads = [{number, own, face}...]}
## with `roads` in order from the driver's left to right. `rows` runs to the second
## booked stop ahead, with every station run through on the way.
func ahead(world: RailWorld, train: Train, progress: Dictionary = {}) -> Dictionary:
	var result := {here = {}, rows = []}
	if train == null or train.path.is_empty(): return result
	_index(world)
	var graph := world.graph
	var tt = train.timetable
	var stops: Array = tt.stops if tt != null and not tt.complete() else []
	var target := -1
	if not stops.is_empty(): target = (tt.index + 1 if tt.at_stop else tt.index)
	if target >= stops.size(): target = -1
	var cur: Dictionary = train.path[0]
	var from_s: float = train.head_s
	var last_code := ""
	var found := 0
	if _roads.has(cur.edge):
		var station: Dictionary = _roads[cur.edge]
		last_code = station.code
		if tt != null and tt.at_stop:
			result.here = _row(world, station, cur.edge, cur.dir, true, true, 0.0)
		elif target >= 0 and _is_stop(cur, stops[target]) and (float(stops[target].s) - from_s) * cur.dir >= -1.1:
			# Already on the platform road, running in to the stopping point.
			result.rows.append(_row(world, station, cur.edge, cur.dir, true, true, maxf(0.0, (float(stops[target].s) - from_s) * cur.dir)))
			target += 1; found = 1
	if tt != null and not tt.complete():
		var clock := world.clock_seconds()
		if tt.at_stop: result.dwell_seconds = tt.release_time() - clock
		var next: int = mini(tt.index + 1, tt.stops.size() - 1) if tt.at_stop else tt.index
		var estimate: float = progress.get("estimated_seconds", INF)
		if is_finite(estimate) and str(progress.get("held", "")).is_empty(): result.late_seconds = clock + estimate - tt.planned_arrival(next)
	# Following the track is the costly part (a millisecond or so for an express with
	# 60 km to its next stop), so it is done once a second, or at once when the train
	# arrives, leaves or is swapped; in between the last answer stands. What needs to
	# tick (the countdown, the lateness) was worked out above.
	var walk := "%s|%d|%s|%d" % [train.id, tt.index if tt != null else -1, tt != null and tt.at_stop, result.rows.size()]
	var now := Time.get_ticks_msec()
	var known: bool = _walked.get("key", "") == walk and _walked.get("world") == world
	if not known or (now - int(_walked.when) >= WALK_EVERY_MS and _walking.is_empty()):
		_walking = {key = walk, world = world, when = now, train = train, stops = stops, target = target, cur = cur, from_s = from_s,
			last_code = last_code, found = found, rows = result.rows, next_signal = {}, laid = true, travelled = 0.0,
			beyond = BEYOND_THE_STOP, visited = {}, pieces = 0}
		if not known or not spread: _follow(_walking, 0)
	result.rows = _walked.rows
	_feather(world, _walked.next_signal, result)
	return result

## Every frame: goes on with a walk that was begun.
func work() -> void:
	if not _walking.is_empty(): _follow(_walking, Time.get_ticks_usec() + WORK_USEC)

## Follows the way ahead until it is known, or until the clock reads `until` (0: to the end).
func _follow(walk: Dictionary, until: int) -> void:
	var world: RailWorld = walk.world
	var train: Train = walk.train
	var graph := world.graph
	var stops: Array = walk.stops
	var target: int = walk.target
	var cur: Dictionary = walk.cur
	var from_s: float = walk.from_s
	var last_code: String = walk.last_code
	var found: int = walk.found
	var result := {rows = walk.rows}
	var next_signal: Dictionary = walk.next_signal # the first signal ahead: {id, edge, distance_m}
	var laid: bool = walk.laid
	var travelled: float = walk.travelled
	var beyond: int = walk.beyond
	var visited: Dictionary = walk.visited
	for piece in range(int(walk.pieces), MAX_EDGES):
		if until > 0 and Time.get_ticks_usec() >= until:
			walk.merge({target = target, cur = cur, from_s = from_s, last_code = last_code, found = found, next_signal = next_signal,
				laid = laid, travelled = travelled, beyond = beyond, pieces = piece}, true)
			return
		if found >= 2 or (target < 0 and result.rows.size() >= 3): break
		if target >= stops.size(): break
		if found == 1:
			# The stop after next is usually far off: look a little way for it, then
			# take it from the timetable instead.
			beyond -= 1
			if beyond < 0: break
		if laid or next_signal.is_empty():
			var nearest_here := INF
			for id: String in world._signals_on.get(world._key(cur.edge, cur.dir), []):
				var sig: Dictionary = world.signals[id]
				var ahead_m: float = (float(sig.s) - from_s) * cur.dir
				if ahead_m < 0.0: continue
				if ahead_m < nearest_here and (next_signal.is_empty() or next_signal.get("edge") == cur.edge):
					nearest_here = ahead_m
					next_signal = {id = id, edge = cur.edge, distance_m = travelled + ahead_m}
				if laid and (not sig.cleared or str(sig.owner) not in ["", train.id]): laid = false
		travelled += absf(graph.exit_s(cur.edge, cur.dir) - from_s)
		var onward := _step(world, cur, laid, stops[target] if target >= 0 else {})
		if onward.is_empty(): break
		var key := str(onward.edge) + "|" + str(onward.dir)
		if visited.has(key): break
		visited[key] = true
		cur = onward
		from_s = graph.entry_s(cur.edge, cur.dir)
		var stopping: bool = target >= 0 and _is_stop(cur, stops[target])
		var length: float = graph.edges[cur.edge].length
		var far: float = travelled + (absf(float(stops[target].s) - from_s) if stopping else length * .5)
		if _roads.has(cur.edge):
			var station: Dictionary = _roads[cur.edge]
			if station.code != last_code:
				last_code = station.code
				result.rows.append(_row(world, station, cur.edge, cur.dir, stopping, laid, far))
			elif stopping and not result.rows.is_empty():
				result.rows[-1].stop = true
		elif stopping:
			# A booked stop away from any platform road (a depot or a siding).
			result.rows.append({code = "", name = str(stops[target].name), stop = true, route_set = laid, distance_m = far, road = 0, face = false, roads = []})
		if stopping:
			target += 1; found += 1
	if found == 1 and target >= 0 and target < stops.size():
		var later: Dictionary = _booked(world, train, stops[target])
		if not later.is_empty(): result.rows.append(later)
	_walked = {key = walk.key, world = world, when = walk.when, rows = result.rows, next_signal = next_signal}
	_walking = {}

## The junction route indicator lit on the first signal ahead, if any, as
## result.feather = {side, position, distance_m}. Read live: it lights as the
## signal clears, between the once-a-second walks.
func _feather(world: RailWorld, next_signal: Dictionary, result: Dictionary) -> void:
	if next_signal.is_empty(): return
	var lit: Dictionary = Feathers.lit(world, str(next_signal.id))
	if lit.is_empty(): return
	result.feather = {side = str(lit.side), position = int(lit.position), distance_m = float(next_signal.distance_m)}

## The stop after next when it is too far to follow the track to: the booked road,
## from the timetable.
func _booked(world: RailWorld, train: Train, stop: Dictionary) -> Dictionary:
	_index(world)
	var head: Dictionary = train.path[0]
	var distance: float = world._stop_distance(head.edge, head.dir, train.head_s, stop, [])
	if not is_finite(distance): return {}
	if _roads.has(stop.block): return _row(world, _roads[stop.block], stop.block, int(stop.direction), true, false, distance)
	return {code = "", name = str(stop.name), stop = true, route_set = false, distance_m = distance, road = 0, face = false, roads = []}

func _is_stop(segment: Dictionary, stop: Dictionary) -> bool:
	return segment.edge == stop.block and int(segment.dir) == int(stop.direction)

## The next piece of track: as the points lie while the way is set, otherwise the
## leg of a facing set of points that is nearer the stop being made for.
func _step(world: RailWorld, cur: Dictionary, laid: bool, stop: Dictionary) -> Dictionary:
	var graph := world.graph
	var lying := graph.next(cur.edge, cur.dir)
	if laid or stop.is_empty(): return lying
	var node: String = graph.exit_node(cur.edge, cur.dir)
	if not graph.switches.has(node): return lying
	var points: Dictionary = graph.switches[node]
	if points.trunk != cur.edge: return lying
	var best := {}
	var nearest := INF
	for leg: String in [points.normal, points.reverse]:
		var travel := 1 if graph.edges[leg].a == node else -1
		if not graph.allows(leg, travel): continue
		var distance: float = world._stop_distance(leg, travel, graph.entry_s(leg, travel), stop, [])
		if distance < nearest - .5:
			nearest = distance
			best = {edge = leg, dir = travel}
	return lying if best.is_empty() else best

func _row(world: RailWorld, station: Dictionary, road: String, dir: int, stop: bool, laid: bool, distance: float) -> Dictionary:
	var details: Dictionary = station.get("platform_details", {})
	var marks: Array = []
	var own := {}
	for other: String in station.get("platform_tracks", []):
		var detail: Dictionary = details.get(other, {})
		var face: bool = float(detail.get("platform_width", 3.43)) > 0.0
		if not face and other != road: continue
		var across: float = float(detail.get("offset", world.graph.edges[other].get("lateral", 0.0)))
		# Across the line, positive is to the right of a train running with the chainage.
		var mark := {number = _number(other, detail), own = other == road, face = face, across = across * dir}
		if mark.own: own = mark
		marks.append(mark)
	marks.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.across < b.across)
	var at := marks.find(own)
	if at >= 0:
		marks = marks.slice(maxi(0, at - MAX_MARKS_A_SIDE), at + MAX_MARKS_A_SIDE + 1)
	return {code = str(station.get("code", "")), name = str(station.get("name", "")), stop = stop, route_set = laid, distance_m = distance,
		road = int(own.get("number", 0)), face = bool(own.get("face", false)), roads = marks}

func _number(road: String, detail: Dictionary) -> int:
	if detail.has("road"): return int(detail.road)
	var tail := road.get_slice("_P", 1)
	return int(tail) if tail.is_valid_int() else 0
