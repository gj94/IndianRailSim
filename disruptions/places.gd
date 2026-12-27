extends RefCounted
## Finding a place for a disruption by general rules, on whatever railway is built: no
## station, line or train is named anywhere. All answers are in an order fixed by the
## layout and the trains, so a choice from a seeded RandomNumberGenerator repeats.
const Frames := preload("res://sim/line_frames.gd")
const Stock := preload("res://sim/stock/ported_stock.gd")

## Signals that running trains come to soon, so that somebody meets the failure:
## [{signal_id, train, distance}], each signal once, with its first train. `ctx`: what
## kind.pick() was given; ahead of its train, or without one of SOME trains it draws (the
## way of every train on the railway takes too long to look at in one step of the game).
## `nearest`, `farthest`: metres from the train. `sort`: "station" (worked by the
## dispatcher), "automatic", or "" for both.
static func signals_ahead(w: RailWorld, ctx: Dictionary, nearest: float = 1500.0, farthest: float = 15000.0, sort: String = "") -> Array:
	var found := {}
	for t: Train in some(w, ctx):
		for ahead: Dictionary in way_ahead(w, t, farthest):
			if ahead.distance < nearest or ahead.signal_id.is_empty(): continue
			if sort == ("station" if w.is_automatic(ahead.signal_id) else "automatic"): continue
			if not found.has(ahead.signal_id) or ahead.distance < found[ahead.signal_id].distance:
				found[ahead.signal_id] = {signal_id = ahead.signal_id, train = t.id, distance = ahead.distance}
	return _in_order(found)

## Track that running trains come to soon, the same way: [{edge, dir, train, distance}], each
## edge once.
static func track_ahead(w: RailWorld, ctx: Dictionary, nearest: float = 1500.0, farthest: float = 15000.0) -> Array:
	var found := {}
	for t: Train in some(w, ctx):
		for ahead: Dictionary in way_ahead(w, t, farthest):
			if ahead.distance < nearest or not ahead.signal_id.is_empty(): continue
			if not found.has(ahead.edge) or ahead.distance < found[ahead.edge].distance:
				found[ahead.edge] = {edge = ahead.edge, dir = ahead.dir, train = t.id, distance = ahead.distance}
	return _in_order(found)

## Trains in service, by id: all, or the one asked for.
static func running(w: RailWorld, train: String = "") -> Array:
	var trains := w.active_trains().filter(func(t): return (train.is_empty() or t.id == train) and t.timetable != null and not t.service_complete and not t.path.is_empty())
	trains.sort_custom(func(a, b): return a.id < b.id)
	return trains

## A few of the trains in service, drawn by ctx.rng; only ctx.train when it names one.
const SOME := 4
static func some(w: RailWorld, ctx: Dictionary) -> Array:
	var trains := running(w, ctx.get("train", ""))
	var drawn := []
	while not trains.is_empty() and drawn.size() < SOME: drawn.append(trains.pop_at(ctx.rng.randi_range(0, trains.size() - 1)))
	return drawn

static func _in_order(found: Dictionary) -> Array:
	var keys := found.keys(); keys.sort()
	return keys.map(func(key): return found[key])

## The way a train goes from here through its next calls, by the track it can take, not by how
## the points lie now: rows {edge, dir, distance: metres to its near end, signal_id: ""} for
## each edge it comes to, and {edge, dir, distance, signal_id} for each signal, in order,
## up to `farthest` metres. Not followed past a call where the train turns.
static func way_ahead(w: RailWorld, t: Train, farthest: float) -> Array:
	var rows := []
	var edge: String = t.path[0].edge
	var dir: int = t.path[0].dir
	var from: float = t.head_s
	var gone := 0.0
	var stops: Array = t.timetable.stops
	var call: int = t.timetable.index + (1 if t.timetable.at_stop else 0)
	var road := []
	for _i in 200:
		var here := []
		for sid: String in w._signals_on.get(w._key(edge, dir), []):
			var d: float = (w.signals[sid].s - from) * dir
			if d >= 0.0 and gone + d <= farthest: here.append({edge = edge, dir = dir, distance = gone + d, signal_id = sid})
		here.sort_custom(func(a, b): return a.distance < b.distance)
		rows.append_array(here)
		var turns := false
		while call < stops.size() and stops[call].block == edge:
			turns = turns or stops[call].get("reverse", false)
			call += 1
			road = []
		if turns or call >= stops.size(): break
		gone += absf(w.graph.exit_s(edge, dir) - from)
		if gone > farthest: break
		if road.is_empty(): road = _road(w, edge, dir, stops[call]).duplicate()
		if road.is_empty(): break
		var next: Dictionary = road.pop_front()
		edge = next.edge; dir = next.dir; from = w.graph.entry_s(edge, dir)
		rows.append({edge = edge, dir = dir, distance = gone, signal_id = ""})
	return rows

## The edges an edge leads on to in one direction, whatever the points: [{edge, dir}].
static func exits(w: RailWorld, edge: String, dir: int) -> Array:
	var node := w.graph.exit_node(edge, dir)
	var ways: Array
	if w.graph.switches.has(node):
		var sw: Dictionary = w.graph.switches[node]
		ways = [sw.normal, sw.reverse] if edge == sw.trunk else [sw.trunk]
	else: ways = w.graph.nodes[node].edges.filter(func(e): return e != edge)
	return ways.map(func(e): return {edge = e, dir = 1 if w.graph.edges[e].a == node else -1})

## The shortest way from this edge to `stop`: [{edge, dir}] after this one, the stop's own last; [] when there is
## none. A search forward that ends at the stop, not RailWorld's distances: those are solved for the whole
## railway at once, tens of milliseconds for each stop, and the dispatcher's own are thrown out by them. A
## pure function of the track (so what is kept changes no answer).
static func _road(w: RailWorld, edge: String, dir: int, stop: Dictionary) -> Array:
	var kept: Dictionary = w.disruptions.roads if w.disruptions != null else {}
	var name := "%s|%d|%s|%d" % [edge, dir, stop.block, stop.direction]
	if kept.has(name): return kept[name]
	var start := [edge, dir]; var goal := [stop.block, stop.direction]
	var gone := {start: 0.0}; var before := {}; var open := [start]; var done := {}
	while not open.is_empty() and not done.has(goal):
		var nearest := 0
		for i in range(1, open.size()):
			if gone[open[i]] < gone[open[nearest]]: nearest = i
		var at: Array = open.pop_at(nearest)
		done[at] = true
		for way: Dictionary in exits(w, at[0], at[1]):
			var on := [way.edge, way.dir]
			if done.has(on) or not w.graph.allows(way.edge, way.dir): continue
			var there: float = gone[at] + (w.graph.edges[at[0]].length if at != start else 0.0)
			if there >= gone.get(on, INF): continue
			if not gone.has(on): open.append(on)
			gone[on] = there; before[on] = at
	var road := []
	if before.has(goal):
		var at := goal
		while at != start:
			road.push_front({edge = at[0], dir = at[1]})
			at = before[at]
	if kept.size() >= 512: kept.clear()
	kept[name] = road
	return road

## Metres from the front of a train to `stop`, a call of its timetable, along that way; INF when there is none.
static func metres_to(w: RailWorld, t: Train, stop: Dictionary) -> float:
	var edge: String = t.path[0].edge
	var dir: int = t.path[0].dir
	if edge == stop.block and dir == stop.direction: return maxf(0.0, (stop.s - t.head_s) * dir) if (stop.s - t.head_s) * dir >= -1.1 else INF
	var road := _road(w, edge, dir, stop)
	if road.is_empty(): return INF
	var gone := absf(w.graph.exit_s(edge, dir) - t.head_s)
	for i in road.size() - 1: gone += w.graph.edges[road[i].edge].length
	return gone + absf(stop.s - w.graph.entry_s(stop.block, stop.direction))

## The station a road belongs to ({} on the line between stations).
static func station(w: RailWorld, edge: String) -> Dictionary:
	return Frames.platform_station(w, edge) if not w.stations.is_empty() and w.stations[0].has("platform_tracks") else {}

## The plain line an edge lies in: every edge joined to it end to end, up to the next points,
## buffer or station road at each side, in order (one track: the other track of a double
## line is a section of its own). [edge] alone for a station's road.
static func section(w: RailWorld, edge: String) -> Array:
	var result := [edge]
	if not station(w, edge).is_empty(): return result
	for side in [-1, 1]:
		var at := edge
		var dir: int = side
		for _i in 400:
			if w.graph.switches.has(w.graph.exit_node(at, dir)): break
			var on := exits(w, at, dir)
			if on.size() != 1 or on[0].edge in result or not station(w, on[0].edge).is_empty(): break
			at = on[0].edge; dir = on[0].dir
			if side < 0: result.push_front(at)
			else: result.append(at)
	return result

## The single line an edge is part of, through its stations and on to where trains have a track each way: all
## its edges, or [] on a double line.
static func single_line(w: RailWorld, edge: String) -> Array:
	var seen := {}
	var double := func(id): return not w.single_line_sections.has(id) and w.graph.edges[id].length > 250.0 and station(w, id).is_empty()
	var open := [] if double.call(edge) else [edge]
	while not open.is_empty():
		var at: String = open.pop_back()
		if seen.has(at): continue
		seen[at] = true
		for dir in [1, -1]:
			for way: Dictionary in exits(w, at, dir):
				if not seen.has(way.edge) and not double.call(way.edge): open.append(way.edge)
	return seen.keys()

## The codes of the stations nearest an edge: its own, or the nearest one to each side of it.
static func stations_near(w: RailWorld, edge: String) -> Array:
	var own := station(w, edge)
	if not own.is_empty(): return [own.code]
	var found := []
	for side in [-1, 1]:
		var open := [{edge = edge, dir = side}]
		var seen := {edge: true}
		while not open.is_empty() and seen.size() < 400:
			var at: Dictionary = open.pop_front()
			var st := station(w, at.edge)
			if not st.is_empty():
				if st.code not in found: found.append(st.code)
				break
			for way: Dictionary in exits(w, at.edge, at.dir):
				if seen.has(way.edge): continue
				seen[way.edge] = true
				open.append(way)
	return found

## A place in words: "at Kollam", "between Kollam and Perinad".
static func words(w: RailWorld, edge: String) -> String:
	var names := stations_near(w, edge).map(func(code): return str(Frames.by_code(w, code).name))
	if names.is_empty(): return "on the line"
	if names.size() == 1: return ("near " if station(w, edge).is_empty() else "at ") + names[0]
	return "between %s and %s" % names

## With these edges out of use, and these points stuck as they lie, is there still another
## road through every station they touch, the same way? False for the line between stations:
## there is no way round it, so what happens there must clear by itself, and soon.
static func keeps_a_way(w: RailWorld, edges: Array, stuck: Array = []) -> bool:
	for edge: String in edges:
		var st := station(w, edge)
		if st.is_empty(): return false
		var way: int = w.graph.edges[edge].allowed_dir
		if not st.platform_tracks.any(func(r): return r not in edges and (w.graph.edges[r].allowed_dir == 0 or w.graph.edges[r].allowed_dir == way)): return false
	for node: String in stuck:
		var sw: Dictionary = w.graph.switches[node]
		# Stuck lying for the way off the main, the main is cut.
		if sw.reversed: return false
	return true

## Whether a place keeps clear of the ones other runs have: another station, other track,
## another train.
static func clear_of(w: RailWorld, place: Dictionary, runs: Array) -> bool:
	var mine := touches(w, place)
	for r in runs:
		var theirs := touches(w, r.state.place)
		for key in mine:
			if theirs.has(key): return false
	return true

static func touches(w: RailWorld, place: Dictionary) -> Dictionary:
	var result := {}
	var edges: Array = place.get("edges", []).duplicate()
	if place.has("edge"): edges.append(place.edge)
	if w.signals.has(place.get("signal_id", "")): edges.append(w.signals[place.signal_id].edge)
	if w.graph.switches.has(place.get("points", "")): edges.append(w.graph.switches[place.points].trunk)
	if place.has("train"): result["train " + str(place.train)] = true
	if place.has("station"): result["station " + str(place.station)] = true
	for edge: String in edges:
		if result.has(edge): continue # the same plain line as one before
		var st := station(w, edge)
		if not st.is_empty(): result["station " + str(st.code)] = true
		for part: String in section(w, edge): result[part] = true
	return result

## Whether a train takes its power from the overhead line: every multiple unit but the DEMU
## (its driving cars carry their own diesel engines), and every locomotive here that is
## not one of the diesels.
static func electric(t: Train) -> bool:
	var kind := t.stock_kind.trim_prefix("ported:")
	if kind not in Stock.CHOICES: return true
	return not Stock.formation(kind, t.rake_profile).any(func(car): return car.model in Stock.DIESELS or car.model.begins_with("ir_demu"))
