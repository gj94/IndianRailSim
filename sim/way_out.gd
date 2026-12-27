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
const MAX_POSITIONS := 400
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
		var place: Dictionary = here if x == t else _place(w, planner, _way(w, planner, x))
		if place.is_empty() or not part.stations.has(place.station): continue
		var steps := _way_on(w, planner, part, x, place)
		if steps.is_empty(): continue
		if place.has("road"): result.append([x.id, part.stations[place.station], _bits(w, place.station, [place.road]), -1, 0, steps, 0])
		else: result.append([x.id, -1, 0, part.sections[place.section], 1 if place.dir > 0 else 2, steps, 0])
	return result

static func _bits(w, code: String, roads: Array) -> int:
	var bits := 0
	var all: Array = Frames.by_code(w, code).platform_tracks
	for road: String in roads: bits |= 1 << all.find(road)
	return bits

## The stations x still has to come through from `place` on, each [section, the way that would
## be against it there, station, roads it can use]; the one it is running into first (section
## -1: it is on it already), not the one it stands at. [] when it needs none.
func _way_on(w, planner, part: Dictionary, x: Train, place: Dictionary) -> Array:
	var tt = x.timetable
	var last := str(tt.stops[-1].block)
	# A train that turns round on the way is not followed past the turn.
	var turns: bool = tt.has_method("reverses") and tt.reverses()
	var key := "%s|%d|%s|%s|%s|%s" % [x.id, tt.get_instance_id(), last, turns, place.get("road", place.get("section", "")), place.station]
	if _steps.has(key): return _steps[key]
	if _steps.size() > 1024: _steps.clear()
	var steps := []
	# Empty stock bound for a depot needs no road at the depot's station (some depots leave the
	# line before it), and none at all where the depot is not further on (it lies on the lead
	# out of the station it stands at: the Central's south depot).
	var to_depot: bool = last.contains("_DEPOT")
	last = last.get_slice("_DEPOT", 0) if to_depot else last.get_slice("_P", 0)
	var at: String = place.station
	if not place.has("road"): steps.append([-1, 0, part.stations[at], _roads(w, planner, x, at)])
	var seen := {at: true}
	while at != last and not turns:
		var on := _onward(w, planner, x, at)
		if on.is_empty() or seen.has(on[2]): break
		seen[on[2]] = true
		steps.append([part.sections[on[0]], 3 - int(on[1]), part.stations[on[2]], _roads(w, planner, x, on[2])])
		at = on[2]
	if to_depot:
		if at == last: steps.pop_back()
		else: steps = []
	_steps[key] = steps
	return steps

## The single section x takes out of station `code`, the way it runs on it and the station at
## its far end; [] when it leaves the single line there. Where a train goes and which roads
## can take it do not change on the way there: asked once for each train and station.
var _legs := {}
func _onward(w, planner, x: Train, code: String) -> Array:
	var key := "%s|%d|%s" % [x.id, x.timetable.get_instance_id(), code]
	if _legs.has(key): return _legs[key]
	if _legs.size() > 4096: _legs.clear()
	var st := Frames.by_code(w, code)
	var section: String = planner.onward_section(w, x, st)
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

var _usable := {}
func _roads(w, planner, x: Train, code: String) -> int:
	var key := "%s|%d|%s|%s" % [x.id, x.timetable.get_instance_id(), code, x.timetable.stops[-1].block]
	if _usable.has(key): return _usable[key]
	if _usable.size() > 4096: _usable.clear()
	var st := Frames.by_code(w, code)
	var roads: Array = planner._receiving_roads(w, x, st, x.path[0].edge, x.path[0].dir, st.platform_tracks)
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
	var seen := {}
	var found := _search(part, left, seen)
	stats.longest = maxi(stats.longest, seen.size())
	if found: return true
	if seen.size() >= MAX_POSITIONS:
		stats.given_up += 1
		return true
	_stuck = left.map(func(row): return row[0])
	return false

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

## The positions with the fewest trains still shut in first: most often one train has to go
## one station on, and the rest run out. `seen`: the positions looked at.
static func _search(part: Dictionary, first: Array, seen: Dictionary) -> bool:
	var open := []
	open.resize(first.size() + 1)
	open[first.size()] = [first]
	seen[_key(first)] = true
	while seen.size() < MAX_POSITIONS:
		var trains := []
		for waiting in open:
			if waiting != null and not waiting.is_empty():
				trains = waiting.pop_front()
				break
		if trains.is_empty(): return false
		var held := _held(part, trains)
		for i: int in trains.size():
			var row: Array = trains[i]
			var step: Array = row[5][row[6]]
			var free: int = step[3] & ~held[0][step[2]]
			if free == 0 or (step[0] >= 0 and held[1][step[0]] & step[1] != 0): continue
			while free != 0:
				var road: int = free & -free
				free &= ~road
				var after := trains.duplicate()
				after[i] = [row[0], step[2], road, -1, 0, row[5], row[6] + 1]
				var left := _run_out(part, after)
				if left.is_empty(): return true
				var key := _key(left)
				if seen.has(key): continue
				seen[key] = true
				if open[left.size()] == null: open[left.size()] = []
				open[left.size()].append(left)
	return false

static func _key(trains: Array) -> Array:
	return trains.map(func(row): return [row[0], row[2], row[6]])
