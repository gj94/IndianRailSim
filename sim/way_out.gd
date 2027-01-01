extends RefCounted
## The question behind the single-line admission checks (dispatch_planner.admission_reason),
## asked whole: after this move, is there still an order in which every train on the
## connected single lines can get out? docs/new-day.md, "The K1 +15 standstill".
##
## The checks before it look at one or two stations ahead and assume that some train will
## make room. Where two of them count on the same road each is right alone and together they
## are not: Eraniel's one free road was M054's way out of Palliyadi, L026 had been let into
## Palliyadi on the strength of it, and M079 was given it (18:06:36, K1 held 15 minutes).
##
## The railway is taken as roads at stations joined by single sections. A train stands on a
## road, or is on a section and will come in at its far end. It may go on to a free road it
## can use at its next station when no train is on the section the other way; at the end of the
## single line, or of its run, it is gone. Everything not known (what comes from the double
## lines, times, depots) counts in favour of the move, so a move is refused only when no order
## exists at all. A day that no such move stops runs exactly as without this check.
const Frames := preload("res://sim/line_frames.gd")
## Positions looked at before giving up without an answer (the move is then allowed).
const MAX_POSITIONS := 1200
## Answers so far, for the trials and tests: questions asked, settled by running trains out one
## after another, searched, given up, refused; positions of the longest search; microseconds.
var stats := {asked = 0, plain = 0, searched = 0, given_up = 0, refused = 0, longest = 0, usec = 0, slowest = 0}
## Each train refused at a station: "train station" -> [first clock, last clock, the trains
## that would have had no way out].
var refusals := {}
var _parts := {}
var _steps := {}

## {} when some order remains (or none did before the move either), else why not.
func reason(w, planner, t: Train, option: Dictionary) -> Dictionary:
	var here := _place(w, planner, option.edges)
	if here.is_empty(): return {}
	var part := _part(w, planner, str(here.station))
	if part.is_empty(): return {}
	var began := Time.get_ticks_usec()
	stats.asked += 1
	var refused := {}
	var trains := _trains(w, planner, part, t, here)
	if not _order(part, trains):
		# Not made worse by this move: whatever is wrong was so before it.
		if _order(part, _trains(w, planner, part, t, _place(w, planner, _way(w, planner, t)))):
			stats.refused += 1
			var note := "%s %s" % [t.id, here.station]
			if not refusals.has(note): refusals[note] = [w.clock_seconds(), 0.0, _stuck.duplicate()]
			refusals[note][1] = w.clock_seconds()
			var st := Frames.by_code(w, str(here.station))
			refused = {reason = "Expect a wait before %s: its last free road is the way out for trains beyond" % st.name,
				blockers = _stuck.map(func(id): return {train = id, kind = "way_out", resource = st.code})}
	var spent := Time.get_ticks_usec() - began
	stats.usec += spent
	stats.slowest = maxi(stats.slowest, spent)
	return refused

## Rule start_way_out (27 Dec 2026): may a train that begins its run at a platform be put
## there? No route is asked for that, so the question above never was: X5 for Nilambur Road was
## stood on road 1 at Shoranur, the only one that takes trains off that branch, with ten trains
## on it and an order for them that began there (tools/loops_lockup.gd, seed 540: all stood for
## good). It is not on the railway yet and in nobody's way: it takes another road, or waits, and
## the others come off. The same for the platform a rake comes out of a depot or yard for.
## On `road` (or where it is booked to stand): the trains it would shut in, [] when none.
func shut_in(w, planner, t: Train, road: String = "") -> Array:
	var rules: Dictionary = w.dispatcher().rules
	if not rules.get("start_way_out", false) or not rules.get("way_out", false) or not w.scenery.get("geographic", false): return []
	var here := _place(w, planner, t.path) if road.is_empty() else {station = road.get_slice("_P", 0), road = road}
	if here.is_empty(): return []
	var part := _part(w, planner, str(here.station))
	if part.is_empty(): return []
	# Nothing changes while the trains are gone through: what is read of all signals is read once
	# (perf, exact; DispatchPlanner._kept, as for the choice of a route).
	planner.begin_kept(w)
	var others := _trains(w, planner, part, null, {}).filter(func(row): return row[0] != t.id)
	planner.end_kept(w)
	var row := _row(w, planner, part, t, here)
	if row.is_empty() or _order(part, others + [row]): return []
	var stuck: Array = _stuck.filter(func(id): return id != t.id)
	# Not for a line that has no order without it either.
	if not _order(part, others): return []
	stats.refused += 1
	return stuck

## Rule open_ring (27 Dec 2026): may t go although a check refuses it, because the refusals
## themselves have locked the line? The checks before this one count more narrowly than the
## railway is: road 3 at Muthalamada has no platform, so no train was sent there while two
## stood on the others (station_full), not even one that does not call. The question above
## knew that road, found an order and let two trains into Muthalamada against two at
## Minatchipuram; the order began with the very move the check forbade, and all stood for good
## (tools/loops_lockup.gd, Palakkad Town to Pollachi, seed 6).
## So where trains have stood RING_WAIT each refused for another of them, in a ring, one may go
## when an order for all remains after its move, found and not only given up looking for. Each
## such move is a step of an order, and leaves one: they come out of it. The interlocking and
## the points are asked for the route as always.
const RING_WAIT := 120.0
## Each move let through so: "train station" -> [first clock, the check that had
## refused it, the ring as {train: [where it stood, what it was told]}].
var openings := {}
func opens(w, planner, t: Train, option: Dictionary, refused: String = "") -> bool:
	var ring := _ring(w, t)
	if ring.is_empty(): return false
	var here := _place(w, planner, option.edges)
	if here.is_empty(): return false
	var part := _part(w, planner, str(here.station))
	if part.is_empty(): return false
	var given_up: int = stats.given_up
	if not _order(part, _trains(w, planner, part, t, here)) or stats.given_up != given_up: return false
	var note := "%s %s" % [t.id, here.station]
	if not openings.has(note): openings[note] = [w.clock_seconds(), refused, ring]
	return true

## Every train t waits for, and every one those wait for, stands refused too, and t is one of
## those waited for: {train: [where, why]}, or {}. (By what the dispatcher last said of each.)
func _ring(w, t: Train) -> Dictionary:
	var states: Dictionary = w.dispatcher().states
	var open := [t.id]
	var seen := {}
	var back := false
	while not open.is_empty():
		var id: String = open.pop_back()
		if seen.has(id): continue
		var x: Train = w.trains.get(id)
		if x == null or x.lifecycle != "active" or absf(x.speed) > .1 or w.dispatcher().waited_seconds(w, x) < RING_WAIT: return {}
		var blockers: Array = states.get(id, {}).get("blockers", [])
		if blockers.is_empty() or x.path.is_empty(): return {}
		seen[id] = [x.path[0].edge, states[id].reason]
		for b: Dictionary in blockers:
			if b.train == t.id: back = true
			open.append(b.train)
	return seen if back else {}

## Trains no order could get out, of the last question answered no.
var _stuck: Array = []

## The stations and sections joined to `code` by single lines, numbered: {stations: {code: n},
## sections: {section: n}}; {} where no single line ends. Topology only.
func _part(w, planner, code: String) -> Dictionary:
	var layout := "%d|%d|" % [w.get_instance_id(), w.graph.edges.size()]
	if _parts.has(layout + code): return _parts[layout + code]
	var part := {stations = {}, sections = {}}
	var open := [code]
	while not open.is_empty():
		var at: String = open.pop_back()
		if part.stations.has(at): continue
		part.stations[at] = part.stations.size()
		for a: Dictionary in planner._adjacent_sections(w, Frames.by_code(w, at)):
			if not part.sections.has(a.section): part.sections[a.section] = part.sections.size()
			for dir in [1, -1]:
				var end: String = planner._exit_station(w, a.section, dir).get("code", "")
				if not end.is_empty() and not part.stations.has(end): open.append(end)
	part.key = layout + code # for the planner's list of the trains on it
	# One and the same for all its stations: the numbers are its own.
	for at: String in part.stations: _parts[layout + at] = {} if part.sections.is_empty() else part
	return _parts[layout + code]

## The road a train is on, with every route set for it.
func _way(w, planner, t: Train) -> Array:
	var way: Array = t.path.duplicate()
	way.reverse()
	return way + planner._committed_routes(w, t)

## Where a way ends: {station, road} on a station's road, {station, section, dir} on a single
## section towards `station`; {} on neither.
func _place(w, planner, way: Array) -> Dictionary:
	for i in range(way.size() - 1, -1, -1):
		var edge: String = way[i].edge
		var section: String = w.single_line_sections.get(edge, "")
		if not section.is_empty():
			var end: String = planner._exit_station(w, section, int(way[i].dir)).get("code", "")
			return {} if end.is_empty() else {station = end, section = section, dir = int(way[i].dir)}
		if edge.contains("_P") and edge.get_slice("_P", 1).is_valid_int():
			return {station = edge.get_slice("_P", 0), road = edge}
	return {}

## Every train on this part: [id, station and road it stands on (-1 and 0 on a section), the
## section it is on and the way it runs on it (-1 and 0 on a road), its steps, how many of
## them are behind it]. Stations and sections by their numbers (_part), the roads of a
## station as bits, a way as 1 or 2. `t` stands where the move would take it. A train that
## needs no further station is left out: it is gone when it moves.
func _trains(w, planner, part: Dictionary, t: Train, here: Dictionary) -> Array:
	var result := []
	for x: Train in planner.trains_on_part(w, part.key, part.stations.keys(), part.sections.keys(), t):
		if x.path.is_empty() or x.timetable == null: continue
		if x.service_complete and x.depot.get("phase", "") != "working": continue
		var row := _row(w, planner, part, x, here if x == t else _place(w, planner, _way(w, planner, x)))
		if not row.is_empty(): result.append(row)
	return result

func _row(w, planner, part: Dictionary, x: Train, place: Dictionary) -> Array:
	if place.is_empty() or not part.stations.has(place.station): return []
	var steps := _way_on(w, planner, part, x, place)
	if steps.is_empty(): return []
	if place.has("road"): return [x.id, part.stations[place.station], _bits(w, place.station, [place.road]), -1, 0, steps, 0]
	return [x.id, -1, 0, part.sections[place.section], 1 if place.dir > 0 else 2, steps, 0]

static func _bits(w, code: String, roads: Array) -> int:
	var bits := 0
	var all: Array = Frames.by_code(w, code).platform_tracks
	# (Roads that hold one train between them are one: sim/fouling.gd.)
	var one: Dictionary = w._fouls.get("as_one", {})
	for road: String in roads: bits |= 1 << all.find(one.get(road, road))
	return bits

## The stations x still has to come through from `place` on, each [section, the way that would
## be against it there, station, roads it can use]; the one it is running into first (section
## -1: it is on it already), not the one it stands at. [] when it needs none.
func _way_on(w, planner, part: Dictionary, x: Train, place: Dictionary) -> Array:
	var working = x.timetable
	var tt = working
	# A train that turns round on the way is followed to the call after the turn; once round, all the way.
	var turn := _turn(tt)
	var last := str(tt.stops[-1].block)
	var key := "%s|%d|%s|%s|%s|%s|%s" % [x.id, tt.get_instance_id(), last, turn, place.get("road", place.get("section", "")), place.station, _call_made(x)]
	if _steps.has(key): return _steps[key]
	if _steps.size() > 1024: _steps.clear()
	# A rake coming out of a yard through its headshunt runs a working of its own that ends at
	# the platform; it stands there for the service it brings, and is followed as that.
	if preload("res://sim/shunt.gd").coming_out(x):
		tt = _service(x)
		x.timetable = tt
		turn = _turn(tt)
		last = str(tt.stops[-1].block)
	if turn >= 0: last = str(tt.stops[turn + 1].block)
	var steps := []
	# Empty stock bound for a depot needs no road at the depot's station (some depots leave the
	# line before it), and none at all where the depot is not further on (it lies on the lead
	# out of the station it stands at: the Central's south depot).
	var to_depot: bool = last.contains("_DEPOT")
	last = last.get_slice("_DEPOT", 0) if to_depot else last.get_slice("_P", 0)
	var at: String = place.station
	if not place.has("road"): steps.append([-1, 0, part.stations[at], _roads(w, planner, x, at)])
	var seen := {at: true}
	while at != last:
		var on := _onward(w, planner, x, at)
		if on.is_empty() or seen.has(on[2]): break
		seen[on[2]] = true
		steps.append([part.sections[on[0]], 3 - int(on[1]), part.stations[on[2]], _roads(w, planner, x, on[2])])
		at = on[2]
	if to_depot:
		if at == last: steps.pop_back()
		else: steps = []
	x.timetable = working
	_steps[key] = steps
	return steps

## The next call at which the train still has to turn round, -1 for none.
static func _turn(tt) -> int:
	if tt.has_method("reverses") and tt.reverses():
		for i in range(tt.index, tt.stops.size() - 1):
			if preload("res://sim/reversal.gd").is_reversal(tt.stops[i]): return i
	return -1

## The service a rake is coming out of a yard for: only what the ways are read from.
static func _service(x: Train) -> RefCounted:
	var service := preload("res://sim/timetable.gd").new()
	service.departure = x.depot.service.departure
	service.stops = x.depot.service.stops
	return service

## The single section x takes out of station `code`, the way it runs on it and the station at
## its far end; [] when it leaves the single line there. Where a train goes and which roads
## can take it do not change on the way there: asked once for each train and station between one
## call and the next. (Not once for all: a train can come through a station twice, and a railway
## loaded from a save must be told the same as the one that ran on.)
var _legs := {}
## How far x has come with its calls, and the road of the next, which the dispatcher may change: for what is kept of its way.
static func _call_made(x: Train) -> String:
	var tt = x.timetable
	var next: int = mini(tt.index + (1 if tt.at_stop else 0), tt.stops.size() - 1)
	return "%d|%s|%s" % [tt.index, tt.at_stop, tt.stops[next].block] + ("" if tt.at_stop or tt.index > 0 else "|%s|%d" % [x.path[0].edge, int(x.path[0].dir)])
func _onward(w, planner, x: Train, code: String) -> Array:
	var key := "%s|%d|%s|%s" % [x.id, x.timetable.get_instance_id(), code, _call_made(x)]
	if _legs.has(key): return _legs[key]
	if _legs.size() > 4096: _legs.clear()
	var st := Frames.by_code(w, code)
	var section: String = planner.onward_section(w, x, st, true)
	var leg := []
	if not section.is_empty():
		for a: Dictionary in planner._adjacent_sections(w, st):
			if a.section != section: continue
			var next: String = planner._exit_station(w, section, -int(a.dir)).get("code", "")
			if not next.is_empty(): leg = [section, 1 if int(a.dir) < 0 else 2, next]
			break
	_legs[key] = leg
	return leg

## What a train can use has changed (disruptions/control.gd: points stuck, or free again).
func forget() -> void:
	_steps.clear(); _usable.clear()

## Asked from the call it made last, not from where it happens to be when it is first asked.
var _usable := {}
func _roads(w, planner, x: Train, code: String) -> int:
	var tt = x.timetable
	var last: int = tt.index if tt.at_stop else tt.index - 1
	var from: Dictionary = {block = x.path[0].edge, direction = int(x.path[0].dir)}
	if last >= 0: from = preload("res://sim/reversal.gd").leaving(tt.stops[last])
	var key := "%s|%d|%s|%s|%s" % [x.id, tt.get_instance_id(), code, tt.stops[-1].block, _call_made(x)]
	if _usable.has(key): return _usable[key]
	if _usable.size() > 4096: _usable.clear()
	var st := Frames.by_code(w, code)
	var roads: Array = planner._receiving_roads(w, x, st, from.block, int(from.direction), st.platform_tracks)
	# None found is a question this cannot answer, not a station without a road for it.
	if roads.is_empty(): roads = st.platform_tracks
	if w.disruptions != null:
		var open: Array = w.disruptions.usable(roads)
		if not open.is_empty(): roads = open
	_usable[key] = _bits(w, code, roads)
	return _usable[key]

## Is there an order in which all of them get out? Trains that can run all the way over free
## roads go first: one that is gone is in nobody's way, so letting it go never spoils an order.
## Only what is left is searched, a station at a time.
func _order(part: Dictionary, trains: Array) -> bool:
	var left := _run_out(part, trains)
	if left.is_empty():
		stats.plain += 1
		return true
	stats.searched += 1
	# A train that waits asks the same again and again: long answers are kept.
	var question := [part.get("key", ""), left]
	var size: int = _long.get(question, 0)
	var found := size > 0
	if size == 0:
		var seen := {}
		found = _search(part, left, seen)
		size = seen.size()
		stats.longest = maxi(stats.longest, size)
		if size >= LONG:
			if _long.size() > 256: _long.clear()
			_long[question] = size if found else -size
	size = absi(size)
	if found: return true
	if size >= MAX_POSITIONS:
		stats.given_up += 1
		return true
	_stuck = left.map(func(row): return row[0])
	return false

## Questions that took LONG positions or more: [part, trains] -> how many, negative where there was no order.
const LONG := 60
var _long := {}

## What the trains hold: the taken roads of each station, and the ways trains run on each section.
static func _held(part: Dictionary, trains: Array) -> Array:
	var roads := PackedInt32Array(); roads.resize(part.stations.size())
	var ways := PackedInt32Array(); ways.resize(part.sections.size())
	for row: Array in trains:
		if row[1] >= 0: roads[row[1]] |= row[2]
		else: ways[row[3]] |= row[4]
	return [roads, ways]

## The trains left when each that can has run right out.
static func _run_out(part: Dictionary, trains: Array) -> Array:
	var left := trains.duplicate()
	var held := _held(part, left)
	var roads: PackedInt32Array = held[0]; var ways: PackedInt32Array = held[1]
	var again := true
	while again:
		again = false
		for i in range(left.size() - 1, -1, -1):
			var row: Array = left[i]
			var steps: Array = row[5]
			var out := true
			for k in range(row[6], steps.size()):
				var step: Array = steps[k]
				if step[3] & ~roads[step[2]] == 0 or (step[0] >= 0 and ways[step[0]] & step[1] != 0):
					out = false; break
			if not out: continue
			left.remove_at(i)
			if row[1] >= 0: roads[row[1]] &= ~int(row[2])
			else:
				# (Another may be on the section behind it.)
				ways[row[3]] = 0
				for o: Array in left:
					if o[3] == row[3]: ways[row[3]] |= o[4]
			again = true
	return left

## The positions with the fewest trains still shut in first, and of those the latest found: most often
## one train has to go one station on, and the rest run out. `seen`: the positions looked at.
## Two things keep them few without missing an order (27 Dec 2026: the dense Nilambur branch gave up at 400):
## roads that the same trains can use are one and the same (_alike), and a position in which some train
## could not get out even if nobody who can move at all were in its way is not followed (_shut).
static func _search(part: Dictionary, first: Array, seen: Dictionary, limit: int = MAX_POSITIONS) -> bool:
	var alike := _alike(part, first)
	seen[_key(first, alike)] = true
	if _shut(part, first): return false
	var open := []
	open.resize(first.size() + 1)
	open[first.size()] = [first]
	while seen.size() < limit:
		var trains := []
		for waiting in open:
			if waiting != null and not waiting.is_empty():
				trains = waiting.pop_back()
				break
		if trains.is_empty(): return false
		var held := _held(part, trains)
		for i: int in trains.size():
			var row: Array = trains[i]
			var step: Array = row[5][row[6]]
			var free: int = step[3] & ~held[0][step[2]]
			if free == 0 or (step[0] >= 0 and held[1][step[0]] & step[1] != 0): continue
			var tried := 0
			while free != 0:
				var road: int = free & -free
				free &= ~road
				var kind: int = alike[step[2]].get(road, road)
				if tried & kind != 0: continue
				tried |= kind
				var after := trains.duplicate()
				after[i] = [row[0], step[2], road, -1, 0, row[5], row[6] + 1]
				var left := _run_out(part, after)
				if left.is_empty(): return true
				var key := _key(left, alike)
				if seen.has(key): continue
				seen[key] = true
				if _shut(part, left): continue
				if open[left.size()] == null: open[left.size()] = []
				open[left.size()].append(left)
	return false

## By station, for each road some train still has to come through on: the first road that the very same
## trains can use. Which of them a train stands on makes no difference to anybody.
static func _alike(part: Dictionary, trains: Array) -> Array:
	var users := []
	for i in part.stations.size(): users.append({})
	for i in trains.size():
		var steps: Array = trains[i][5]
		for k in range(trains[i][6], steps.size()):
			var at: Dictionary = users[steps[k][2]]
			var roads: int = steps[k][3]
			while roads != 0:
				var road: int = roads & -roads
				roads &= ~road
				at[road] = int(at.get(road, 0)) | (1 << i)
	var alike := []
	for at: Dictionary in users:
		var first := {}; var as_one := {}
		for road: int in at:
			if not first.has(at[road]): first[at[road]] = road
			as_one[road] = first[at[road]]
		alike.append(as_one)
	return alike

## Is some train shut in whatever the order? Every train goes on as far as it can, and one that has once
## moved is in nobody's way any more. That is more room than there ever is: who is stuck so, is stuck.
static func _shut(part: Dictionary, trains: Array) -> bool:
	var held := _held(part, trains)
	var roads: PackedInt32Array = held[0]; var ways: PackedInt32Array = held[1]
	var left := trains.duplicate()
	var at := left.map(func(row): return row[6])
	var again := true
	while again:
		again = false
		for i in range(left.size() - 1, -1, -1):
			var row: Array = left[i]
			var steps: Array = row[5]
			var k: int = at[i]
			while k < steps.size() and steps[k][3] & ~roads[steps[k][2]] != 0 and (steps[k][0] < 0 or ways[steps[k][0]] & steps[k][1] == 0): k += 1
			if k == at[i]: continue
			again = true
			if at[i] == row[6]:
				if row[1] >= 0: roads[row[1]] &= ~int(row[2])
				else:
					# (Another may be on the section behind it.)
					ways[row[3]] = 0
					for j in left.size():
						if j != i and left[j][3] == row[3] and at[j] == left[j][6]: ways[row[3]] |= left[j][4]
			at[i] = k
			if k == steps.size(): left.remove_at(i); at.remove_at(i)
	return not left.is_empty()

static func _key(trains: Array, alike: Array) -> Array:
	return trains.map(func(row): return [row[0], alike[row[1]].get(row[2], row[2]) if row[1] >= 0 else 0, row[6]])
