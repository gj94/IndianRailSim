extends RefCounted
## What is lost at a station while points are stuck as they lie, and what still works: from
## the track alone, on whatever is built. control.gd asks it so that no plan of the
## dispatcher counts on a road a train could not get into, or not get out of again; kinds ask
## it for a place that leaves every way through the station a road, and for the words.
const Places := preload("res://disruptions/places.gd")
const Berth := preload("res://sim/berth_clearance.gd")
const Reversal := preload("res://sim/reversal.gd")

## Every signal a road over the points can be set from.
static func over(w: RailWorld, node: String) -> Array:
	var found := {}
	var sw: Dictionary = w.graph.switches[node]
	for edge: String in [sw.trunk, sw.normal, sw.reverse]:
		for sid: String in w.dispatcher()._planner.road_signals(w, edge):
			if not found.has(sid) and w.route_options(sid).any(func(o): return o.edges.any(func(e): return e.switch == node)): found[sid] = true
	var ids := found.keys(); ids.sort()
	return ids

## Whether this way needs one of the points to lie the other way. `lie`: points -> reversed.
static func against(option: Dictionary, lie: Dictionary) -> bool:
	for e: Dictionary in option.edges:
		if lie.has(e.switch) and lie[e.switch] != e.reversed: return true
	return false

## What `lie` takes away: {into: {"road|direction": true}, a road no train running that way
## can get to any more; out: {"road|direction": true}, a road on which some way on is cut}.
static func lost(w: RailWorld, lie: Dictionary) -> Dictionary:
	var result := {into = {}, out = {}}
	var reached := {}
	var signals := {}
	for node: String in lie:
		for sid: String in over(w, node): signals[sid] = true
	for sid: String in signals:
		var sig: Dictionary = w.signals[sid]
		if not Places.station(w, sig.edge).is_empty():
			if w.route_options(sid).any(func(o): return against(o, lie)): result.out["%s|%d" % [sig.edge, sig.dir]] = true
		else:
			for o: Dictionary in w.route_options(sid):
				var last: Dictionary = o.edges[-1]
				if Places.station(w, last.edge).is_empty(): continue
				var key := "%s|%d" % [last.edge, last.dir]
				if against(o, lie): result.into[key] = true
				else: reached[key] = true
	for key in reached: result.into.erase(key)
	return result

## Whether train t, coming to `road` running `dir` and leaving it running `out`, can neither
## get in nor on: `gone` is what lost() gave. A train that ends its run there only needs to get in.
static func useless(w: RailWorld, t: Train, road: String, dir: int, out: int, lie: Dictionary, gone: Dictionary) -> bool:
	if gone.into.has("%s|%d" % [road, dir]): return true
	if not gone.out.has("%s|%d" % [road, out]) or t.timetable == null: return false
	var following := after(w, t, road)
	if following.is_empty(): return false
	return not leads_on(w, road, out, following, lie)

## Whether some way out of a station's road leads on to a call with the points as they lie.
## (True where none did before either: that is no fault of the points.)
static func leads_on(w: RailWorld, road: String, out: int, following: Dictionary, lie: Dictionary) -> bool:
	var any := false
	for sid: String in w._signals_on.get(w._key(road, out), []):
		for o: Dictionary in w.route_options(sid):
			if not leads_to(w, o, following): continue
			if not against(o, lie): return true
			any = true
	return not any

static func leads_to(w: RailWorld, option: Dictionary, call: Dictionary) -> bool:
	for e: Dictionary in option.edges:
		if e.edge == call.block and e.dir == int(call.direction): return true
	var last: Dictionary = option.edges[-1]
	# Onto a road beside the booked one: it calls there instead. (No way leads from the one to the
	# other but round the map, and that is none.)
	if last.dir == int(call.direction):
		var tracks: Array = Places.station(w, last.edge).get("platform_tracks", [])
		if last.edge in tracks and call.block in tracks: return true
	return w._reaches(last.edge, last.dir, w.graph.entry_s(last.edge, last.dir), call)

## The first call of t beyond the station of `road` ({}: it ends there).
static func after(w: RailWorld, t: Train, road: String) -> Dictionary:
	var tt = t.timetable
	var code: String = Places.station(w, road).get("code", "")
	for i in range(tt.index, tt.stops.size()):
		if Places.station(w, tt.stops[i].block).get("code", "") != code: continue
		return tt.stops[i + 1] if i + 1 < tt.stops.size() else {}
	return tt.stop_ahead()

## With these points stuck and these roads out of use, can every train still get through
## every station they belong to as it could before: from each signal outside, over a road
## long enough (and with a platform, where there was one), out again to each signal beyond?
## False too where a way does not go through a station at all (points out on the line).
static func every_way_stays(w: RailWorld, lie: Dictionary, without: Array = []) -> bool:
	var need := 0.0
	for t: Train in w.trains.values(): need = maxf(need, t.length)
	var stations := {}
	for road: String in without:
		# A halt's road, run through without a signal on it, is plain line: no way round it.
		for sid: String in w.dispatcher()._planner.road_signals(w, road):
			for o: Dictionary in w.route_options(sid):
				if o.edges.slice(0, -1).any(func(e): return e.edge == road): return false
	for road: String in without: stations[Places.station(w, road).get("code", "")] = Places.station(w, road)
	for node: String in lie:
		for sid: String in over(w, node):
			var st := Places.station(w, w.signals[sid].edge)
			if st.is_empty():
				# Out on the line: a road that is no station's must not be cut.
				for o: Dictionary in w.route_options(sid):
					st = Places.station(w, o.edges[-1].edge)
					if st.is_empty() and against(o, lie): return false
					if not st.is_empty(): stations[st.code] = st
			else: stations[st.code] = st
	stations.erase("")
	if stations.is_empty(): return false
	for st: Dictionary in stations.values():
		var ways := {} # "from|to" -> [ways before, with a platform, ways after, with a platform]
		for road: String in st.platform_tracks:
			var faced := Berth.capacity(w, road) >= need
			if not faced and Berth.capacity(w, road, false) < need: continue
			for dir in [1, -1]:
				var from := {}
				for sid: String in w.dispatcher()._planner.road_signals(w, road):
					if w.signals[sid].edge == road: continue
					for o: Dictionary in w.route_options(sid):
						if o.edges[-1].edge == road and o.edges[-1].dir == dir: from[sid] = road not in without and not against(o, lie)
				for sid: String in w._signals_on.get(w._key(road, dir), []):
					for o: Dictionary in w.route_options(sid):
						var open := not against(o, lie)
						for start: String in from:
							var way := start + "|" + str(o.destination)
							if not ways.has(way): ways[way] = [0, 0, 0, 0]
							for k in [0, 1] if faced else [0]:
								ways[way][k] += 1
								if from[start] and open: ways[way][2 + k] += 1
		for way in ways.values():
			if way[2] == 0 or (way[1] > 0 and way[3] == 0): return false
	return true

## How many calls the trains on the railway have booked within `seconds` of which
## test.call(stop) says true: what a failure would be met by.
static func calls_booked(w: RailWorld, seconds: float, test: Callable) -> int:
	var found := 0
	var now := w.clock_seconds()
	for t: Train in Places.running(w):
		var tt = t.timetable
		for i in range(tt.index + (1 if tt.at_stop else 0), tt.stops.size()):
			if tt.planned_arrival(i) > now + seconds: break
			if test.call(tt.stops[i]): found += 1
	return found

## One of `rows` [weight, value], drawn by weight; null of none.
static func drawn(rows: Array, rng: RandomNumberGenerator):
	var total := 0.0
	for row in rows: total += row[0]
	var mark := rng.randf() * total
	for row in rows:
		mark -= row[0]
		if mark <= 0.0: return row[1]
	return rows[-1][1] if not rows.is_empty() else null

# --- words -------------------------------------------------------------------------------

## "platform 2", "platforms 1 and 2" for a road with one on each side, or "road 5" where there is none.
static func name_of(w: RailWorld, road: String) -> String: return names(w, [road])

## "platforms 1, 2 and 4 and road 3".
static func names(w: RailWorld, roads: Array) -> String:
	var platforms := {}
	var plain := {}
	for road: String in roads:
		var detail: Dictionary = Places.station(w, road).get("platform_details", {}).get(road, {})
		var number := int(road.get_slice("_P", 1))
		if float(detail.get("platform_width", 1.0)) <= 0.0: plain[number] = true
		else:
			for n in detail.get("platform_numbers", [number]): platforms[int(n)] = true
	var said := []
	for row in [["platform", platforms.keys()], ["road", plain.keys()]]:
		row[1].sort()
		if not row[1].is_empty(): said.append(row[0] + ("s " if row[1].size() > 1 else " ") + listed(row[1]))
	return " and ".join(said)

static func listed(words: Array) -> String:
	words = words.map(func(word): return str(word))
	return ", ".join(words.slice(0, -1)) + " and " + words[-1] if words.size() > 1 else words[0]

## The name of the place a way leads to, or with `back` comes from, outside the station: the
## nearest station that way, "the depot", or "".
static func towards(w: RailWorld, code: String, edge: String, dir: int, back: bool = false) -> String:
	if w.depots.has(edge): return "the depot"
	var open := [{edge = edge, dir = dir}]
	var seen := {edge: true}
	while not open.is_empty() and seen.size() < 200:
		var at: Dictionary = open.pop_front()
		if w.depots.has(at.edge): return "the depot"
		var st := Places.station(w, at.edge)
		if not st.is_empty() and st.code != code: return str(st.name)
		for way: Dictionary in Places.exits(w, at.edge, at.dir):
			if seen.has(way.edge) or not w.graph.allows(way.edge, -way.dir if back else way.dir): continue
			seen[way.edge] = true
			open.append(way)
	return ""

## What stuck points take away at a station, in whole sentences for the desk.
static func told(w: RailWorld, lie: Dictionary) -> String:
	var into := {}; var out := {}
	for node: String in lie:
		for sid: String in over(w, node):
			var sig: Dictionary = w.signals[sid]
			var here := Places.station(w, sig.edge)
			for o: Dictionary in w.route_options(sid):
				var last: Dictionary = o.edges[-1]
				if here.is_empty():
					var st := Places.station(w, last.edge)
					if st.is_empty(): continue
					var from := towards(w, st.code, sig.edge, -sig.dir, true)
					var row: Array = into.get_or_add(from, [{}, {}])
					row[1 if against(o, lie) else 0][last.edge] = true
				elif against(o, lie):
					var to := towards(w, here.code, last.edge, last.dir)
					if not to.is_empty(): out.get_or_add(to, {})[sig.edge] = true
	var said := []
	for from: String in into:
		var cut: Array = into[from][1].keys().filter(func(r): return not into[from][0].has(r))
		if cut.is_empty(): continue
		var open: Array = into[from][0].keys()
		said.append("Trains from %s cannot get to %s%s." % [from if not from.is_empty() else "the line", names(w, cut), "; %s can still be reached" % names(w, open) if not open.is_empty() else ""])
	for to: String in out: said.append("No way out to %s from %s." % [to, names(w, out[to].keys())])
	return " ".join(said)
