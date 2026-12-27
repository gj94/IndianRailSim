extends RefCounted
## Speed held down on a stretch of line for a time ("caution order"): what every kind that
## does so shares. A kind keeps one order in run.data.order (made by `order()`) and calls
## `hold()` with the speed it wants, every second: the limit comes into force on each track
## as soon as no train is so near that it would be caught by it, and is taken off at once.
##
## The driver is told three ways, all from the same order:
## - the list handed over at the start and for each train he takes (`list()`, and a notice);
## - a reminder some kilometres before each place (`tell_drivers()`);
## - the boards beside the track (`boards()`), which a screen draws.
## He may speed up when the last coach is off the stretch: the limit is the one of every piece of
## track the train stands on (RailWorld.speed_limit_for), as everywhere in the game.
##
## Indian practice, as in docs/speed-boards.md (Southern Railway GR/SR, chapter XV): a
## caution indicator 1 200 m before, the speed indicator 30 m before the stretch, the
## termination indicator (T/P) where the longest passenger train is clear of it.
const Places := preload("res://disruptions/places.gd")
const SlowTable := preload("res://disruptions/slow_table.gd")
const Boards := preload("res://sim/track_speed_boards.gd")
const Clock := preload("res://sim/world_clock.gd")
const SPEED_BOARD := 30.0
const CAUTION_BOARD := Boards.CAUTION_DISTANCE
## A driver has to have had the caution board before him: no limit begins nearer than this.
const NOTICE := 1500.0
const REMIND := 6000.0
const NEAR := 6000.0

# --- places ----------------------------------------------------------------------

## The plain line of a railway: pieces of track between stations, long and fast enough that
## a slow order means something. In a fixed order. (Kept with the graph: the search of the shipped
## map would show at midnight, when the next day's orders are drawn.)
static func plain(w: RailWorld) -> Array:
	if not w.graph.has_meta("plain_line"):
		var found := w.graph.edges.keys().filter(func(id): return is_plain(w, id))
		found.sort()
		w.graph.set_meta("plain_line", found)
	return w.graph.get_meta("plain_line")

static func is_plain(w: RailWorld, id: String, shortest: float = 250.0, fastest_kmh: float = 60.0) -> bool:
	var e: Dictionary = w.graph.edges[id]
	return e.length >= shortest and e.speed_limit >= fastest_kmh / 3.6 - .001 and not w.depots.has(id) and not "_DEPOT" in id \
		and not w.graph.nodes[e.a].edges.size() < 2 and not w.graph.nodes[e.b].edges.size() < 2 and Places.station(w, id).is_empty()

## The piece `id` and its neighbours along the same track, until it is about `metres` long.
static func stretch(w: RailWorld, id: String, metres: float) -> Array:
	var line := Places.section(w, id)
	var from := line.find(id); var to := from
	var long: float = w.graph.edges[id].length
	while long < metres:
		var after: String = line[to + 1] if to + 1 < line.size() else ""
		if after.is_empty() or not is_plain(w, after, 100.0, 40.0): break
		to += 1; long += w.graph.edges[after].length
	while long < metres:
		var ahead: String = line[from - 1] if from > 0 else ""
		if ahead.is_empty() or not is_plain(w, ahead, 100.0, 40.0): break
		from -= 1; long += w.graph.edges[ahead].length
	return line.slice(from, to + 1)

## The other tracks beside these pieces: the second track of a double line has the same rain.
static func beside(w: RailWorld, edges: Array) -> Array:
	var found := []
	var e: Dictionary = w.graph.edges[edges[0]]
	if not e.has("chainage_start"): return found
	var low := INF; var high := -INF
	for id: String in edges:
		var x: Dictionary = w.graph.edges[id]
		low = minf(low, minf(x.chainage_start, x.chainage_end)); high = maxf(high, maxf(x.chainage_start, x.chainage_end))
	var here := w.graph.position(edges[0], e.length * .5)
	for id: String in w.graph.edges:
		var x: Dictionary = w.graph.edges[id]
		if id in edges or not x.has("chainage_start") or maxf(x.chainage_start, x.chainage_end) <= low + 50.0 or minf(x.chainage_start, x.chainage_end) >= high - 50.0: continue
		# (The same chainage can be another line's.)
		if is_plain(w, id, 100.0, 40.0) and w.graph.position(id, x.length * .5).distance_to(here) < high - low + x.length + 100.0: found.append(id)
	found.sort()
	return found

## "between A and B, km 34.2 to 35.0" (the kilometres where the line has them).
static func where(w: RailWorld, edges: Array) -> String:
	var words := Places.words(w, edges[edges.size() / 2])
	var km := kilometres(w, edges)
	return words + (", km %.1f to %.1f" % km if not km.is_empty() else "")

## On its own line's axis: the line's first kilometre is where it begins.
static func kilometres(w: RailWorld, edges: Array) -> Array:
	var low := INF; var high := -INF
	for id: String in edges:
		var e: Dictionary = w.graph.edges[id]
		if not e.has("chainage_start"): return []
		low = minf(low, minf(e.chainage_start, e.chainage_end)); high = maxf(high, maxf(e.chainage_start, e.chainage_end))
	var line := floorf((low + 20000.0) / 400000.0) * 400000.0 if low >= 380000.0 else 0.0
	return [absf(low - line) / 1000.0, absf(high - line) / 1000.0]

# --- one order -----------------------------------------------------------------------

## What a kind keeps in run.data.order. `why` follows "30 km/h between A and B: ". `boarded`: boards stand
## beside the track (a planned order); without, the driver has only the paper and the notices.
static func order(edges: Array, kmh: float, why: String, place: String, until: float, boarded: bool = true) -> Dictionary:
	return {edges = edges.duplicate(), kmh = kmh, why = why, where = place, until = until, boarded = boarded, on = {}, told = {}}

## Hold the stretch to `kmh` from now on (0: line speed again). True when that is in force on
## all of it. Slower only where no train would be caught by it; faster at once.
static func hold(run, kmh: float) -> bool:
	var o: Dictionary = run.data.order
	var w: RailWorld = run.world()
	if kmh <= 0.0:
		for edge: String in o.edges: run.lift("edge_speed", edge)
		o.on.clear()
		return true
	o.kmh = kmh
	var all := true
	var wants: Array = o.edges.filter(func(edge): return o.on.get(edge, 0.0) != kmh)
	if wants.is_empty(): return true
	for track: Array in SlowTable.tracks(w, wants):
		var slower := track.filter(func(p): return o.on.get(p.edge, INF) > kmh)
		if not slower.is_empty() and not _tracks_clear(run, track, kmh):
			all = false
			for p: Dictionary in track: wants.erase(p.edge)
	for edge: String in wants:
		run.limit_speed([edge], kmh)
		o.on[edge] = kmh
	return all

static func _tracks_clear(run, track: Array, kmh: float) -> bool:
	return first_in_the_way(run.world(), run.control().slow, track, kmh / 3.6).is_empty()

## A train that a limit of `limit` m/s beginning now on this track would catch: on it and
## faster, or too near to have had the caution board before it and to brake as usual. "" none.
static func first_in_the_way(w: RailWorld, table, track: Array, limit: float) -> String:
	var stop := SlowTable.start_of(w, track)
	var from := w.graph.position(stop.block, stop.s)
	for t: Train in w.active_trains():
		if t.path.is_empty() or t.speed <= limit - SlowTable.MARGIN: continue
		if t.path.any(func(seg): return track.any(func(p): return p.edge == seg.edge)): return t.id
		var need := maxf(NOTICE, (t.speed * t.speed - limit * limit) / (2.0 * t.service_decel * .45) + t.speed * 6.0 + 200.0)
		if w.graph.position(t.path[0].edge, t.head_s).distance_to(from) > need: continue
		if table.distance(w, t.path[0].edge, t.path[0].dir, t.head_s, stop) < need: return t.id
	return ""

# --- the driver ------------------------------------------------------------------------

## Every slow order there is, for the paper handed to a driver and for the desk: rows {run, kind,
## where, why, kmh, from, until (railway clock), in_force, edges}, `train` "" all, else those on
## the rest of its way, in the order it comes to them, with `ahead`: metres (0 on it).
static func list(w: RailWorld, train: String = "") -> Array:
	var found := []
	if w.disruptions == null: return found
	var t: Train = w.trains.get(train)
	for r in w.disruptions.runs:
		var o: Dictionary = r.data.get("order", r.place.get("order", {}))
		if o.is_empty(): continue
		var row := {run = r.number(), kind = r.state.kind, where = o.where, why = o.why, kmh = o.kmh, boarded = o.boarded, from = r.state.starts, until = o.get("until", r.state.ends), in_force = not o.get("on", {}).is_empty(), edges = o.edges}
		if t != null:
			row.ahead = ahead(w, t, o.edges)
			if not is_finite(row.ahead): continue
		found.append(row)
	if t != null: found.sort_custom(func(a, b): return a.ahead < b.ahead if a.ahead != b.ahead else a.run < b.run)
	return found

## The order that holds this train down where it is now, with any part of it (the row's `kmh`, `why` and
## `where`, as in list()), or {}: for a report that says which limit was broken.
static func under(w: RailWorld, t: Train) -> Dictionary:
	if w.disruptions == null or w.disruptions.edge_speed.is_empty(): return {}
	var lowest := {}
	for r in w.disruptions.runs:
		var o: Dictionary = r.data.get("order", {})
		if o.is_empty() or not t.path.any(func(seg): return o.on.has(seg.edge)): continue
		if lowest.is_empty() or o.kmh < lowest.kmh: lowest = {kmh = o.kmh, why = o.why, where = o.where, run = r.number()}
	return lowest

## Metres from the train's front to a stretch on the rest of its booked way (0: it is on it,
## with any part of it), or INF.
static func ahead(w: RailWorld, t: Train, edges: Array) -> float:
	if t.path.is_empty() or t.timetable == null: return INF
	if t.path.any(func(seg): return seg.edge in edges): return 0.0
	var table = w.disruptions.slow
	var nearest := INF
	var next: int = t.timetable.index + (1 if t.timetable.at_stop else 0)
	for track: Array in SlowTable.tracks(w, edges):
		var row := {track = track, stop = SlowTable.start_of(w, track)}
		if not table.legs(w, t.timetable, row).any(func(leg): return leg.call >= next): continue
		var d: float = table.distance(w, t.path[0].edge, t.path[0].dir, t.head_s, row.stop)
		if is_finite(d) and d >= 0.0: nearest = minf(nearest, d)
	return nearest

## One order in words: "30 km/h between A and B, km 34.2 to 35.0: track renewal (06:00 to 14:00)".
static func words(row: Dictionary) -> String:
	return "%d km/h %s: %s (%s to %s)" % [roundi(row.kmh), row.where, row.why, Clock.format_time(row.from).left(5), Clock.format_time(row.until).left(5)]

## Tell the drivers at the controls: the order when they take their train, again some
## kilometres before the place, and when the whole train is off it. (An AI driver reads the limits
## themselves.) Call it from tick(); it looks every five seconds.
static func tell_drivers(run) -> void:
	var o: Dictionary = run.data.get("order", run.place.get("order", {}))
	var w: RailWorld = run.world()
	if o.is_empty() or not o.has("told") or int(w.time) % 5 != 0: return
	for t: Train in w.active_trains():
		if t.automatic or t.timetable == null or t.service_complete: continue
		var told: int = o.told.get(t.id, 0)
		if told == 4: continue
		var d := ahead(w, t, o.edges)
		if told == 3:
			if d > 0.0:
				run.tell(["driver"], "Your last coach is off the slow stretch. Line speed again.", t.id, "clear")
				o.told[t.id] = 4
			continue
		if d == 0.0 and not o.on.is_empty(): o.told[t.id] = 3; continue
		if not is_finite(d) or run.state.starts > t.timetable.planned_arrival(t.timetable.stops.size() - 1) + 1800.0: continue # (it is home before that begins)
		var row := {kmh = o.kmh, where = o.where, why = o.why, from = run.state.starts, until = o.until}
		if told == 0:
			run.tell(["driver"], "Caution order for your journey: %s." % words(row), t.id, "info")
			o.told[t.id] = 1
		elif told == 1 and d < REMIND and not o.on.is_empty():
			run.tell(["driver"], "In %.1f km: %d km/h, %s. %s, and keep to it until your last coach is past the end." % [d / 1000.0, roundi(o.kmh), o.why, "Begin to slow at the caution board, 1.2 km before it" if o.boarded else "There are no boards: begin to slow 1.5 km before it"], t.id)
			o.told[t.id] = 2

## Where the boards of a stretch stand, in the shape of TrackSpeedBoards.build(), so that the
## same view can draw them: [{kind, edge, s, dir, limit (m/s), route, source, clearance, temporary}].
## `kind`: "caution" 1 200 m before the speed board, "speed" 30 m before the stretch, "termination"
## where the longest train there is has its last coach off it. `dir`: the way of the trains they
## speak to; they stand on the left of the track. One set for each way each track is run. A
## caution board where another line comes in within the 1 200 m stands on both.
static func boards(w: RailWorld, edges: Array, kmh: float) -> Array:
	var found := []
	var g := w.graph
	var clearance := Boards.clearance_length(w)
	for track: Array in SlowTable.tracks(w, edges):
		var first: Dictionary = track[0]; var last: Dictionary = track[-1]
		var start := g.entry_s(first.edge, first.dir)
		for at: Dictionary in Boards.walk(g, first.edge, start, first.dir, SPEED_BOARD + CAUTION_BOARD, false): found.append(_board("caution", at, 0.0, first.edge))
		for at: Dictionary in Boards.walk(g, first.edge, start, first.dir, SPEED_BOARD, false): found.append(_board("speed", at, kmh / 3.6, first.edge))
		for at: Dictionary in Boards.walk(g, last.edge, g.exit_s(last.edge, last.dir), last.dir, clearance, true):
			var board := _board("termination", at, g.edges[at.edge].speed_limit, last.edge)
			board.clearance = clearance
			found.append(board)
	return found

static func _board(kind: String, at: Dictionary, limit: float, source: String) -> Dictionary:
	return {kind = kind, edge = at.edge, s = at.s, dir = at.dir, limit = limit, route = "", source = source, temporary = true}
