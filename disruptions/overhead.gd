extends RefCounted
## The overhead line, for the kinds that take its power away (kinds/power_trip.gd,
## storm_trips.gd, wires_damaged.gd): which track goes dead together, how electric trains get
## along without power, and how they start again one after the other when it is back.
## docs/disruptions/power.md.
##
## A kind calls off() and on() (or shrink()), and tick() every second. All that is
## remembered lies in run.data, which is saved:
##   why, where      words for people
##   coast           electric trains that roll without power: id -> {how, name, signal, station, looked}
##   stood           electric trains at a stand without power: id -> {since, told}
##   queue, next     those still to be started, in order, and when the next one may
##   recalled        signals whose road is being taken back: id -> true
const Places := preload("res://disruptions/places.gd")
const Frames := preload("res://sim/line_frames.gd")
const Depot := preload("res://sim/depot_workings.gd")

## What the driver's line voltmeter shows with the wire alive (25 kV, 50 Hz).
const LINE_KV := 25.0
## The line is fed in lengths of at least this many metres. Assumed (about the distance
## of real supply control posts): one at each station that is this far from the last.
const FEED := 12000.0
## Between two trains that start again after the power is back, seconds, and the longest
## the last one waits for its turn.
const GAP := 20.0
const LONGEST_WAIT := 180.0
## A train is taken to roll only this share of the way it should, so that one that
## means to reach a place does.
const SURE := .85
const LOOK_AGAIN := 30.0
## Passengers of a train that stands are told first after, and then every (seconds).
const FIRST_WORD := 60.0
const NEXT_WORD := 240.0

const STAND := "No line voltage: the power is off %s. Hold the train with its brake, open the main breaker and lower the pantograph. Do not start until you are told."
const WAIT_TURN := "The line voltage is back. Raise the pantograph, close the main breaker and wait: trains start one after the other."

# --- which track goes dead together ------------------------------------------------

## The length of line that is fed as one, around `edge`: {edges, where}. Real supply posts
## divide the line every ten to twenty kilometres, where the wire has an insulated gap
## outside a station; the map has none (docs/night-effects.md), so they are put by rule:
## going up the chainage of a line, just beyond the home signal of the first station
## with points that is FEED or more from the last post. Both lines of a double line,
## and the stations between two posts, are one length; another line that joins at a
## junction is fed on its own.
static func feed(w: RailWorld, edge: String) -> Dictionary:
	if not w.graph.edges[edge].has("chainage_start") or w.stations.is_empty() or not w.stations[0].has("s"): return _feed_by_track(w, edge)
	var line := Frames.slot(w.graph.edges[edge].chainage_start)
	var stops: Array = w.stations.filter(func(st): return Frames.slot(st.s) == line and not st.get("through_halt", false) and st.platform_tracks.size() > 1)
	stops.sort_custom(func(a, b): return a.s < b.s)
	var at := _middle(w, edge)
	# The posts next to it, by their stations; each is up to NEAR_POST beyond its station, so
	# where that leaves a doubt the place itself is worked out (it takes some milliseconds).
	var from := -INF
	var to := INF
	var first: Dictionary = {} if stops.is_empty() else stops[0]
	var last: Dictionary = {} if stops.is_empty() else stops[-1]
	var post: float = 0.0 if stops.is_empty() else float(stops[0].s)
	var before := {}
	for i in range(1, stops.size() - 1):
		if stops[i].s - post < FEED or stops[-1].s - stops[i].s < FEED / 2.0: continue
		post = stops[i].s
		if post + NEAR_POST < at:
			before = {st = stops[i], next = stops[i + 1]}
			continue
		var limit := _beyond_station(w, stops[i], stops[i + 1]) if post < at + NEAR_POST else INF
		if limit < at:
			before = {}
			from = limit; first = stops[i]
			continue
		to = limit if limit < INF else _beyond_station(w, stops[i], stops[i + 1])
		last = stops[i]
		break
	if not before.is_empty():
		from = _beyond_station(w, before.st, before.next); first = before.st
	var edges := []
	for id: String in w.graph.edges:
		var e: Dictionary = w.graph.edges[id]
		if not e.has("chainage_start") or Frames.slot(e.chainage_start) != line: continue
		var middle := _middle(w, id)
		if middle > from and middle <= to: edges.append(id)
	return {edges = edges, where = Places.words(w, edge) if first.is_empty() or first == last else "between %s and %s" % [first.name, last.name]}
const NEAR_POST := 5000.0

static func _middle(w: RailWorld, edge: String) -> float:
	return (float(w.graph.edges[edge].chainage_start) + float(w.graph.edges[edge].chainage_end)) / 2.0

## The chainage where the wire is parted beyond a station: the far end of the track its
## outermost home signal on that side stands on (or of its longest road).
static func _beyond_station(w: RailWorld, st: Dictionary, next: Dictionary) -> float:
	var end := -INF
	for road: String in st.platform_tracks: end = maxf(end, maxf(w.graph.edges[road].chainage_start, w.graph.edges[road].chainage_end))
	var most: float = minf(end + 3000.0, (end + float(next.s)) / 2.0)
	var platforms := end
	for id: String in w.graph.edges:
		var e: Dictionary = w.graph.edges[id]
		if not e.has("chainage_start"): continue
		var far: float = maxf(e.chainage_start, e.chainage_end)
		if far <= platforms or far <= end or far > most: continue
		# A signal worked by the dispatcher, passed on the way towards the station.
		var towards := -1 if e.chainage_end > e.chainage_start else 1
		if w._signals_on.get(w._key(id, towards), []).any(func(sid): return not w.is_automatic(sid)): end = far
	return end

## On a made-up railway without chainages: everything joined to `edge` as far as the roads of
## the next stations, those included.
static func _feed_by_track(w: RailWorld, edge: String) -> Dictionary:
	var found := {edge: true}
	var open := [edge]
	while not open.is_empty() and found.size() < 400:
		var at: String = open.pop_front()
		if at != edge and is_road(w, at): continue
		for dir in [-1, 1]:
			for way: Dictionary in Places.exits(w, at, dir):
				if found.has(way.edge): continue
				found[way.edge] = true
				open.append(way.edge)
	return {edges = found.keys(), where = Places.words(w, edge)}

## A road of a station that has points (a halt on the plain line is part of the line).
static func is_road(w: RailWorld, edge: String) -> bool:
	var own := Places.station(w, edge)
	return not own.is_empty() and not own.get("through_halt", false)

## One track of the line between two stations with points, halts on it included, in order:
## the length that can be cut out on its own.
static func track_between(w: RailWorld, edge: String) -> Array:
	var result := [edge]
	for side in [-1, 1]:
		var at := edge
		var dir: int = side
		for _i in 400:
			if w.graph.switches.has(w.graph.exit_node(at, dir)): break
			var on := Places.exits(w, at, dir)
			if on.size() != 1 or on[0].edge in result or is_road(w, on[0].edge): break
			at = on[0].edge; dir = on[0].dir
			if side < 0: result.push_front(at)
			else: result.append(at)
	return result

## Such a track in words: "between A and B", the stations with points at its ends.
static func ends_in_words(w: RailWorld, track: Array) -> String:
	var names := []
	for side in [0, -1]:
		var open := []
		for dir in [-1, 1]:
			for way: Dictionary in Places.exits(w, track[side], dir):
				if way.edge not in track: open.append(way)
		var seen := {}
		while not open.is_empty() and seen.size() < 60:
			var at: Dictionary = open.pop_front()
			if seen.has(at.edge) or at.edge in track: continue
			seen[at.edge] = true
			if is_road(w, at.edge):
				var name := str(Places.station(w, at.edge).name)
				if name not in names: names.append(name)
				break
			open.append_array(Places.exits(w, at.edge, at.dir))
	return Places.words(w, track[0]) if names.size() < 2 else "between %s and %s" % names

## The other track of a double line at the middle of `edge`, as track_between() gives it; [] on
## a single line, or where the two run more than BESIDE metres apart.
const BESIDE := 60.0
static func track_beside(w: RailWorld, edge: String) -> Array:
	var here := w.graph.position(edge, w.graph.edges[edge].length / 2.0)
	var own := track_between(w, edge)
	var best := ""
	var least := BESIDE
	for id: String in w.graph.edges:
		var e: Dictionary = w.graph.edges[id]
		if e.length < 300.0 or id in own or w.depots.has(id) or is_road(w, id): continue
		# How far along it the place opposite is: by the chainages, or for a made-up line by its ends.
		var a: Vector3 = w.graph.nodes[e.a].pos
		var along: Vector3 = w.graph.nodes[e.b].pos - a
		var share: float = (here - a).dot(along) / maxf(1.0, along.length_squared())
		if e.has("chainage_start"):
			if not w.graph.edges[edge].has("chainage_start") or Frames.slot(e.chainage_start) != Frames.slot(w.graph.edges[edge].chainage_start): continue
			share = (_middle(w, edge) - e.chainage_start) / (e.chainage_end - e.chainage_start)
		if share < 0.0 or share > 1.0: continue
		var d := w.graph.position(id, share * e.length).distance_to(here)
		if d < least: least = d; best = id
	return [] if best.is_empty() else track_between(w, best)

# --- switching off and on ------------------------------------------------------------

## The power goes off over `edges`. No electric train is let in from outside until the
## trains inside have started again. `why` ends a sentence.
static func off(run, edges: Array, why: String, where: String) -> void:
	run.data.merge({coast = {}, stood = {}, queue = [], next = 0.0, recalled = {}, kept = {}, told = 0}, false)
	run.data.why = why
	run.data.where = where
	run.data.queue = [] # who had not started yet stands where he stood
	run.lift("dead")
	run.cut_overhead(edges, why)
	run.close(edges, why, "electric")

## The power is back, but for `still` (a damaged length that has been cut out). Trains that run
## have it at once; those that stand are started one after the other: first those on the
## line, where they are in the way, the foremost first, then those in stations.
## `open`: electric trains are let in again after that.
static func on(run, still: Array = [], open: bool = true) -> void:
	var w: RailWorld = run.world()
	run.lift("dead")
	run.cut_overhead(still, run.data.why)
	run.data.open = open
	run.data.queue = []
	for id: String in run.data.stood.keys():
		var t: Train = w.trains.get(id)
		if t != null and not t.path.is_empty() and t.path[0].edge in still: continue
		if t == null or not run.states("unreliable", id) or _dwells(w, t):
			_free(run, id)
			run.data.stood.erase(id)
			continue
		run.data.queue.append(id)
		if run.states("standing", id): run.stand(id, "it waits for its turn to start: the power is back, but not all trains may start at once")
		run.tell(["driver"], WAIT_TURN, id, "info")
	run.data.queue.sort_custom(func(a, b): return _before(w, a, b))
	run.data.gap = minf(GAP, LONGEST_WAIT / maxi(1, run.data.queue.size()))
	run.data.next = run.now() + run.data.gap / 2.0

## Whether every train that stood has been started.
static func settled(run) -> bool: return run.state.effects.dead.is_empty() and run.data.queue.is_empty()

static func _before(w: RailWorld, a: String, b: String) -> bool:
	var x := _place_in_line(w, w.trains[a])
	var y := _place_in_line(w, w.trains[b])
	for i in x.size():
		if x[i] != y[i]: return x[i] < y[i]
	return a < b

static func _place_in_line(w: RailWorld, t: Train) -> Array:
	var e: Dictionary = w.graph.edges[t.path[0].edge]
	var ahead := 0.0
	if e.has("chainage_start"): ahead = lerpf(e.chainage_start, e.chainage_end, t.head_s / maxf(1.0, e.length)) * signf((e.chainage_end - e.chainage_start) * t.path[0].dir)
	return [1.0 if is_road(w, t.path[0].edge) else 0.0, -ahead]

# --- the second's work ---------------------------------------------------------------

## Every simulated second, from the kind's tick(), after off().
static func tick(run) -> void:
	var w: RailWorld = run.world()
	var now: float = run.now()
	# A road that has been taken back is free for others from here.
	for sid: String in run.data.recalled.keys():
		var sig: Dictionary = w.signals[sid]
		if not sig.route.is_empty() and sig.owner.is_empty(): continue
		run.lift("shut", run.data.recalled[sid])
		run.data.recalled.erase(sid)
	var dead: Dictionary = run.state.effects.dead
	var here := {}
	var looked := false
	if not dead.is_empty():
		for t: Train in w.active_trains():
			if t.path.is_empty() or not dead.has(t.path[0].edge) or not Places.electric(t): continue
			here[t.id] = true
			if t.speed > .001: looked = _roll(run, w, t, not looked) or looked
			else: _stand(run, w, t)
	for id: String in run.data.coast.keys():
		if here.has(id): continue
		# On live wire again (or gone from the railway).
		run.data.coast.erase(id)
		_free(run, id)
		if w.trains.has(id): run.tell(["driver"], "The line voltage is back. Close the main breaker and take power again.", id, "clear")
	for id: String in run.data.stood.keys():
		if here.has(id) or id in run.data.queue: continue
		run.data.stood.erase(id)
		_free(run, id)
	if not run.data.queue.is_empty() and now >= run.data.next:
		var id: String = run.data.queue.pop_front()
		run.data.next = now + run.data.gap
		run.data.stood.erase(id)
		_free(run, id)
		run.tell(["driver"], "You may start again when the signal allows it.", id, "clear")
		run.tell(["passengers"], "The power is back. The train goes on as soon as the line is clear.", id, "clear")
	if run.data.queue.is_empty() and run.data.get("open", false) and dead.is_empty(): run.lift("closed")
	_tell_passengers(run, w, now)

## A train without power that still rolls: where it can get to, and stopping there.
static func _roll(run, w: RailWorld, t: Train, may_look: bool) -> bool:
	if run.data.stood.erase(t.id): _free(run, t.id)
	var c: Dictionary = run.data.coast.get(t.id, {})
	var looks: bool = may_look and not c.get("stopping", false) and (c.is_empty() or run.now() - c.looked >= LOOK_AGAIN)
	if looks:
		var plan := outlook(w, t, run.state.effects.dead)
		plan.looked = run.now()
		if c.is_empty() or c.how != plan.how or c.name != plan.name: run.tell(["driver"], told(plan), t.id)
		c = plan
		run.data.coast[t.id] = c
	if c.is_empty() or not t.automatic or c.how not in ["station", "signal"]: return looks
	# Its driver stops it there, clear of the points; no road is kept for it beyond.
	var ns := w.next_signal(t)
	if ns.is_empty() or w.signals[ns.id].edge != t.path[0].edge: return looks
	if ns.id != c.signal_id if c.how == "signal" else Places.station(w, t.path[0].edge).get("code", "") != c.station: return looks
	c.stopping = true
	run.unreliable(t.id, run.data.why)
	_take_back(run, w, t)
	if ns.distance <= t.speed * t.speed + 30.0: run.stand(t.id, run.data.why)
	return looks

## A train at a stand without power: held by its brake if it would be off now, and given no
## road. (One whose passengers are still changing trains stands in any case.)
static func _stand(run, w: RailWorld, t: Train) -> void:
	if t.service_complete and not Depot.active(t): return
	run.data.coast.erase(t.id)
	if not run.data.stood.has(t.id):
		run.data.stood[t.id] = {since = run.now(), told = run.now() + FIRST_WORD}
		run.tell(["driver"], STAND % run.data.where, t.id)
	run.unreliable(t.id, run.data.why)
	if _dwells(w, t): return
	if t.automatic: run.stand(t.id, run.data.why)
	else: run.lift("standing", t.id)
	_take_back(run, w, t)

static func _dwells(w: RailWorld, t: Train) -> bool: return t.timetable != null and t.timetable.at_stop and not t.timetable.complete() and w.clock_seconds() < t.timetable.release_time()

static func _free(run, id: String) -> void:
	run.lift("standing", id)
	run.lift("unreliable", id)

## The roads set ahead of a train that cannot take them are given back, for others: by
## saying for a moment that their first track is shut, which is how the base takes a
## road back (never with a train too close to stop).
static func _take_back(run, w: RailWorld, t: Train) -> void:
	var sid: String = w.next_signal(t).get("id", "")
	for _i in 6:
		if sid.is_empty() or not w.signals.has(sid) or w.is_automatic(sid): return
		var sig: Dictionary = w.signals[sid]
		if sig.route.is_empty() or not sig.owner.is_empty(): return
		if not run.data.recalled.has(sid) and not run.states("shut", sig.route[0].edge):
			run.data.recalled[sid] = sig.route[0].edge
			run.block(sig.route[0].edge, run.data.why)
		sid = sig.destination

## Track that running trains come to soon, as Places.track_ahead(), but no further than each
## train's next call: then the ways are known already, and pick() is quick.
static func track_ahead(w: RailWorld, ctx: Dictionary, nearest: float, farthest: float) -> Array:
	var rows := []
	for t: Train in Places.some(w, ctx):
		var call: Dictionary = t.timetable.stop_ahead()
		var far: float = minf(farthest, Places.metres_to(w, t, call))
		if nearest <= 0.0: rows.append({edge = t.path[0].edge, train = t.id})
		for row: Dictionary in Places.way_ahead(w, t, far):
			if row.signal_id.is_empty() and row.distance >= nearest: rows.append({edge = row.edge, train = t.id})
	return rows

# --- rolling without power ------------------------------------------------------------

## Metres a train rolls without power from this speed, on the level as all track is for the
## simulation (Train.running_resistance).
static func reach(t: Train) -> float:
	var still := .006
	var air: float = .00004 * t.drag_factor
	return log(1.0 + air * t.speed * t.speed / still) / (2.0 * air)

## Where a train that rolls without power gets to: {how, name, metres, signal_id, station}.
## how: "through" (as far as live wire), "call" (its next booked stop comes first),
## "station" (not through: the last station it reaches, clear of the points), "signal" (no
## station either: the last signal it reaches, before the points beyond it), "stand" (nothing).
static func outlook(w: RailWorld, t: Train, dead: Dictionary) -> Dictionary:
	var far := reach(t) * SURE
	var plan := {how = "stand", name = "", metres = far, signal_id = "", station = ""}
	# No further than its next call, where it stops anyway (and beyond which every look costs a search).
	var call: Dictionary = {} if t.timetable == null or t.timetable.complete() else t.timetable.stop_ahead()
	var to_call: float = INF if call.is_empty() or call.get("boundary", "") == "exit" else Places.metres_to(w, t, call)
	for row: Dictionary in Places.way_ahead(w, t, minf(minf(far, 25000.0), to_call)):
		if row.signal_id.is_empty():
			if not dead.has(row.edge): return {how = "through", name = "", metres = row.distance, signal_id = "", station = ""}
		elif is_road(w, row.edge):
			var st := Places.station(w, row.edge)
			plan = {how = "station", name = str(st.name), metres = row.distance, signal_id = row.signal_id, station = str(st.code)}
		elif plan.how != "station": plan = {how = "signal", name = row.signal_id, metres = row.distance, signal_id = row.signal_id, station = ""}
	if to_call <= far: return {how = "call", name = str(call.name), metres = to_call, signal_id = "", station = ""}
	return plan

## The same in words for the driver.
static func told(plan: Dictionary) -> String:
	var km := "%.1f km" % (plan.metres / 1000.0)
	match plan.how:
		"through": return "No line voltage. Shut off and open the main breaker. The wire is live again in %s: let the train roll there." % km
		"call": return "No line voltage. Shut off, open the main breaker and roll on to your stop at %s." % plan.name
		"station": return "No line voltage. Shut off and open the main breaker. The train will not reach live wire: roll on to %s (%s) and stop at the signal there, clear of the points." % [plan.name, km]
		"signal": return "No line voltage. Shut off and open the main breaker. The train will not reach a station: stop at signal %s (%s), clear of any points." % [plan.name, km]
	return "No line voltage. Shut off and open the main breaker. The train will roll about %s: do not stop over points." % km

# --- people -------------------------------------------------------------------------

static func _tell_passengers(run, w: RailWorld, now: float) -> void:
	for id: String in run.data.stood:
		var row: Dictionary = run.data.stood[id]
		if now < row.told or id in run.data.queue or not w.trains.has(id): continue
		row.told = now + NEXT_WORD
		var minutes := roundi((now - row.since) / 60.0)
		run.tell(["passengers"], "The train stands because the power in the overhead line is off. Lights and fans run on the coaches' batteries. Please stay on the train." if minutes < 3 else
			"The power is still off %s. We have stood here for %d minutes. The train goes on as soon as the power is back." % [run.data.where, minutes], id, "info")
	# Trains kept out at a station before the dead line.
	if int(now) % 30 != 0: return
	var states: Dictionary = w.dispatcher().states
	for id: String in run.data.kept.keys():
		if not w.trains.has(id) or w.trains[id].speed > .1: run.data.kept.erase(id)
	for id: String in kept_out(run):
		if now < float(run.data.kept.get(id, now)): continue
		if not run.data.kept.has(id): run.tell(["driver"], "You wait here: the overhead line ahead is without power %s." % run.data.where, id, "info")
		run.data.kept[id] = now + NEXT_WORD
		run.tell(["passengers"], "The train waits here: the overhead line ahead is without power %s." % run.data.where, id, "info")

## The electric trains that wait outside because the line ahead is closed to them.
static func kept_out(run) -> Array:
	var w: RailWorld = run.world()
	var ids := []
	if run.state.effects.closed.is_empty(): return ids
	var states: Dictionary = w.dispatcher().states
	for t: Train in w.active_trains():
		if t.speed > .1 or run.data.stood.has(t.id) or not states.has(t.id): continue
		if str(states[t.id].reason).contains(run.data.why) or states[t.id].get("alternatives", []).any(func(o): return str(o.get("reason", "")).contains(run.data.why)): ids.append(t.id)
	return ids

## Who is on the dead line, for the desk: {electric: [ids], diesel: [ids]}.
static func trains_on(w: RailWorld, edges: Array) -> Dictionary:
	var found := {electric = [], diesel = []}
	var on := {}
	for edge in edges: on[edge] = true
	for t: Train in w.active_trains():
		if t.path.any(func(seg): return on.has(seg.edge)): found["electric" if Places.electric(t) else "diesel"].append(t.id)
	return found

static func listed(w: RailWorld, edges: Array) -> String:
	var on := trains_on(w, edges)
	if on.electric.is_empty() and on.diesel.is_empty(): return "No train is there."
	return ("Electric trains there: %s." % ", ".join(on.electric) if not on.electric.is_empty() else "No electric train is there.") + ("" if on.diesel.is_empty() else " Diesels, which go on: %s." % ", ".join(on.diesel))

# --- for screens ----------------------------------------------------------------------

## What the line voltmeter in a cab shows, kV: 0 under dead wire, -1 in a diesel (it has none).
static func line_kv(w: RailWorld, t: Train) -> float:
	if not Places.electric(t): return -1.0
	return 0.0 if w.disruptions != null and not t.path.is_empty() and w.disruptions.dead.has(t.path[0].edge) else LINE_KV

## What the driver of this train should do now, for a card that stays on the screen ("" when
## there is nothing to do); every change of it is also a notice.
static func advice(w: RailWorld, t: Train) -> String: return advised(w, t).get("text", "")

## The same with the disruption it comes from: {run: its number, text}, or {}.
static func advised(w: RailWorld, t: Train) -> Dictionary:
	if w.disruptions == null: return {}
	for run in w.disruptions.active_runs():
		if not run.data.has("queue"): continue # (no dead line of ours)
		if t.id in run.data.queue: return {run = run.number(), text = WAIT_TURN}
		if run.data.stood.has(t.id): return {run = run.number(), text = STAND % run.data.where}
		if run.data.coast.has(t.id): return {run = run.number(), text = told(run.data.coast[t.id])}
	return {}

## Whether this train stands with its pantograph lowered for want of power (for its picture and sounds).
static func lowered(w: RailWorld, t: Train) -> bool:
	return w.disruptions != null and t.speed <= .001 and line_kv(w, t) == 0.0

## Where the line is dead now, for the desk's map and list: [{number, kind, title, where, stage,
## edges, standing: [ids], rolling: [ids], diesel: [ids], kept_out: [ids], to_start: [ids]}].
static func dead_now(w: RailWorld) -> Array:
	var rows := []
	if w.disruptions == null: return rows
	for run in w.disruptions.active_runs():
		if not run.data.has("queue"): continue # (no dead line of ours)
		var edges: Array = run.state.effects.dead.keys()
		rows.append({number = run.number(), kind = run.state.kind, title = run.kind().title(), where = run.data.where, stage = run.stage, edges = edges, standing = run.data.stood.keys(),
			rolling = run.data.coast.keys(), diesel = trains_on(w, edges).diesel, kept_out = kept_out(run), to_start = run.data.queue.duplicate()})
	return rows
