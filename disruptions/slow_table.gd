extends RefCounted
## What the slow stretches in force cost each train, for the estimates that know a train
## only by its cruising speed: when it is where (DispatchPrediction: overtakes, crossings,
## whom to hold for whom) and the arrival the player is shown (ServiceProgress). The long
## forecast of overtakes (DispatchForecast) reads every limit itself and needs none of this.
##
## Made from the limits all disruptions state together (control.edge_speed), so it holds for
## any kind that limits track. Pure: the same railway gives the same answers whenever asked, so
## nothing here is saved.
const Places := preload("res://disruptions/places.gd")
const Distances := preload("res://sim/route_distances.gd")
const MARGIN := .4 # an AI driver keeps this much below a limit (AutomaticControl.LIMIT_MARGIN)
const FAR := 1.0e8

## 0 while no stretch is slow; another number each time they change.
var version := 0
## One for each way a slow stretch is run: {track: [{edge, dir}], length, limits: [m/s], own: [m/s], stop}.
var rows: Array = []
var _versions := 0
var _on_way := {} # train id -> {table, rows}
var _distances: RefCounted

## `slow`: edge -> m/s, as stated; `own`: edge -> the edge's own limit.
func build(w: RailWorld, slow: Dictionary, own: Dictionary) -> void:
	rows.clear(); _on_way.clear()
	var edges := slow.keys().filter(func(e): return slow[e] < own.get(e, w.graph.edges[e].speed_limit))
	edges.sort()
	for track: Array in tracks(w, edges):
		var row := {track = track, length = 0.0, limits = [], own = [], stop = {}}
		for part: Dictionary in track:
			row.length += float(w.graph.edges[part.edge].length)
			row.limits.append(float(slow[part.edge]))
			row.own.append(float(own.get(part.edge, w.graph.edges[part.edge].speed_limit)))
		row.stop = start_of(w, track)
		rows.append(row)
	if rows.is_empty(): version = 0
	else:
		_versions += 1
		version = _versions

## Every way `edges` are run through without a break: [[{edge, dir}, ...] in running order]. A
## single line gives one each way.
static func tracks(w: RailWorld, edges: Array) -> Array:
	var set_of := {}
	for edge: String in edges: set_of[edge] = true
	var found := []
	for edge: String in edges:
		for dir in [1, -1]:
			if not w.graph.allows(edge, dir): continue
			if _next_in(w, set_of, edge, -dir, true).size() > 0: continue # not its beginning
			var track := [{edge = edge, dir = dir}]
			for _i in edges.size():
				var next := _next_in(w, set_of, track[-1].edge, track[-1].dir, false)
				if next.is_empty() or track.any(func(p): return p.edge == next.edge): break
				track.append(next)
			found.append(track)
	return found

static func _next_in(w: RailWorld, set_of: Dictionary, edge: String, dir: int, backwards: bool) -> Dictionary:
	for way: Dictionary in Places.exits(w, edge, dir):
		if set_of.has(way.edge) and w.graph.allows(way.edge, -way.dir if backwards else way.dir): return way
	return {}

## The beginning of a track, as a place distances are measured to (half a metre in).
static func start_of(w: RailWorld, track: Array) -> Dictionary:
	var first: Dictionary = track[0]
	return {block = first.edge, direction = first.dir, s = w.graph.entry_s(first.edge, first.dir) + first.dir * .5}

## Metres along the shortest way over the rails from a place to `stop` ({block, direction, s}).
## A table of its own: RailWorld's holds 96 stops, which the trains' next calls fill.
func distance(w: RailWorld, edge: String, dir: int, s: float, stop: Dictionary) -> float:
	if _distances == null or _distances.graph != w.graph:
		_distances = Distances.new(w.graph)
		var theirs = w._route_distances
		if theirs != null:
			# What leads where is the same for both: made once.
			theirs.current_cache()
			_distances.incoming = theirs.incoming; _distances.revision = theirs.revision
			_distances._nodes = theirs._nodes; _distances._edges = theirs._edges; _distances._switches = theirs._switches
	_distances.mirror = w._core
	_distances.mirror_live = w._core != null and RailWorld.native_core and not RailWorld.verify_native
	return _distances.distance(edge, dir, s, stop)

## The slow stretches on the way of a train's timetable: [{row, call: the stop it comes before,
## left: metres from its beginning to that stop}].
func on_way(w: RailWorld, t: Train) -> Array:
	var tt = t.timetable
	if tt == null or rows.is_empty(): return []
	var kept = _on_way.get(t.id)
	if kept != null and is_same(kept.table, tt) and kept.count == tt.stops.size(): return kept.rows
	var found := []
	for row: Dictionary in rows: found.append_array(legs(w, tt, row))
	_on_way[t.id] = {table = tt, count = tt.stops.size(), rows = found}
	return found

## Where timetable `tt` runs over the track of `row`: a call from which its beginning can be
## reached, and which it lies on the way from to the next one.
func legs(w: RailWorld, tt, row: Dictionary) -> Array:
	var found := []
	var stops: Array = tt.stops
	var before := INF
	for i in stops.size():
		var to_it := INF
		if i < stops.size() - 1:
			var from: Dictionary = stops[i]
			var turns: bool = from.get("reverse", false)
			to_it = distance(w, from.block, int(from.depart_direction) if turns else int(from.direction), float(from.depart_s) if turns else float(from.s), row.stop)
		# It was still ahead at the call before, and is not (or is further off) now.
		if i > 0 and is_finite(before) and (not is_finite(to_it) or to_it > before - 1.0):
			var last: Dictionary = stops[i - 1]
			var turned: bool = last.get("reverse", false)
			var whole := distance(w, last.block, int(last.depart_direction) if turned else int(last.direction), float(last.depart_s) if turned else float(last.s), stops[i])
			var left := distance(w, row.stop.block, row.stop.direction, row.stop.s, stops[i])
			# Not where the train leaves the line for another before it comes there. (Roads
			# through a station differ by some metres.)
			if is_finite(left) and is_finite(whole) and absf(before + left - whole) < 60.0: found.append({row = row, call = i, left = left})
		before = to_it
	return found

## Seconds the slow stretch adds to the run of a train that would otherwise do `cruise` m/s, for the
## last `share` of it (1: all of it still ahead). With its braking and picking up again, and the
## whole train clear of it first.
static func loss(row: Dictionary, t: Train, cruise: float, edges: Dictionary, share: float = 1.0) -> float:
	var seconds := 0.0
	var slowest := INF; var usual := 0.0
	for i in row.track.size():
		var length: float = edges[row.track[i].edge].length
		var v := maxf(1.0, minf(cruise, row.own[i]))
		var slow := maxf(1.0, minf(v, row.limits[i] - MARGIN))
		seconds += length * (1.0 / slow - 1.0 / v)
		if i == row.track.size() - 1: seconds += t.length * (1.0 / slow - 1.0 / v)
		slowest = minf(slowest, slow); usual = maxf(usual, v)
	seconds *= clampf(share, 0.0, 1.0)
	var fall := usual - slowest
	if fall > .1:
		if share >= 1.0: seconds += fall * fall / (2.0 * usual * maxf(.1, t.service_decel * .45))
		seconds += fall * fall / (2.0 * usual * maxf(.08, t.max_accel * .5))
	return seconds

## DispatchPrediction.remaining_calls: the slow stretches among the calls from number `first`
## on, each as one more row at its place along the train's axis with the seconds it adds.
func into(w: RailWorld, t: Train, first: int, cruise: float, places: PackedFloat64Array, adds: PackedFloat64Array) -> Array:
	var mine := on_way(w, t).filter(func(leg): return leg.call >= first)
	if mine.is_empty(): return [places, adds]
	var direction: int = t.path[0].dir
	mine.sort_custom(func(a, b): return a.call < b.call if a.call != b.call else a.left > b.left)
	var all_places := PackedFloat64Array(); var all_adds := PackedFloat64Array()
	var k := 0
	for i in places.size():
		while k < mine.size() and mine[k].call == first + i:
			# At its end: the estimate counts it until the train has been through it.
			all_places.append(places[i] - direction * maxf(0.0, mine[k].left - mine[k].row.length))
			all_adds.append(loss(mine[k].row, t, cruise, w.graph.edges))
			k += 1
		all_places.append(places[i]); all_adds.append(adds[i])
	return [all_places, all_adds]

## Seconds the slow stretches still ahead add before the train's next call (or, standing at
## one, the call after it).
func before_next_call(w: RailWorld, t: Train, cruise: float) -> float:
	var tt = t.timetable
	if tt == null or t.path.is_empty(): return 0.0
	var next: int = tt.index + (1 if tt.at_stop else 0)
	var seconds := 0.0
	for leg: Dictionary in on_way(w, t):
		if leg.call != next: continue
		var share := ahead_share(w, t, leg.row)
		if share > 0.0: seconds += loss(leg.row, t, cruise, w.graph.edges, share)
		# Its front is past the end: the last coaches still have to be.
		elif t.path.any(func(seg): return seg.edge == leg.row.track[-1].edge): seconds += loss(leg.row, t, cruise, w.graph.edges, .001)
	return seconds

## How much of the stretch the train still has before it: 1 all, 0 none.
func ahead_share(w: RailWorld, t: Train, row: Dictionary) -> float:
	var head: Dictionary = t.path[0]
	for i in row.track.size():
		if row.track[i].edge != head.edge or row.track[i].dir != head.dir: continue
		var left: float = absf(w.graph.exit_s(head.edge, head.dir) - t.head_s)
		for j in range(i + 1, row.track.size()): left += w.graph.edges[row.track[j].edge].length
		return minf(.999, left / row.length)
	return 1.0 if is_finite(distance(w, head.edge, head.dir, t.head_s, row.stop)) else 0.0
