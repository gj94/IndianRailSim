extends RefCounted
## Services and an audit for trying out lines (docs/rest-of-map.md): a train
## calling at stations given by code and direction, each call booked on the
## first road with a platform face that the train can reach from the call
## before (as Kerala.build_traffic books them), and a route search over the
## track. Used by tests/test_rest_of_map.gd and tools/trial_new_lines.gd; the
## game itself does not use it.
const Frames := preload("res://sim/line_frames.gd")
const Stock := preload("res://sim/stock/ported_stock.gd")
const Berth := preload("res://sim/berth_clearance.gd")

## A service `id` of `stock` departing at `departure` ("HH:MM"), calling at
## `calls` ([code, direction]); run times are booked at `kmh` plus a minute a
## call. Returns the train, placed at its first call (scheduled when
## `scheduled`), or null when a call cannot be reached.
static func service(w: RailWorld, id: String, stock: String, calls: Array, departure: String, kmh: float = 60.0, scheduled: bool = false, day: int = 1) -> Train:
	var t := Train.new(id, 1)
	Stock.configure(t, stock, "")
	var stops := []
	var minutes := 0.0
	for i in calls.size():
		var st := Frames.by_code(w, str(calls[i][0]))
		if st.is_empty(): return null
		var dir: int = int(calls[i][1])
		# [code, direction, "R"]: the train reverses at this call (sim/reversal.gd);
		# [code, direction, "R" or "", [numbers]]: booked on those platforms.
		var reverse: bool = calls[i].size() > 2 and str(calls[i][2]) == "R"
		var platforms: Array = calls[i][3] if calls[i].size() > 3 else []
		var block := ""
		var reach := 0.0
		for candidate: String in st.platform_tracks:
			var detail: Dictionary = st.platform_details[candidate]
			if detail.get("storage", false) or not w.graph.allows(candidate, dir): continue
			if reverse and not w.graph.allows(candidate, -dir): continue
			if not platforms.is_empty() and not detail.get("platform_numbers", [int(candidate.get_slice("_P", 1))]).any(func(n): return int(n) in platforms): continue
			if float(detail.get("platform_width", 0.0)) <= 0.0 and not st.get("cabin", false): continue
			var goal := {block = candidate, direction = dir, s = Berth.marker(w, t, candidate, dir)}
			if not stops.is_empty():
				# On from the previous call (the sense may change through a junction), or
				# after a reversal there, the other way.
				var previous: Dictionary = stops[-1]
				if previous.get("reverse", false):
					reach = w._stop_distance(previous.block, -int(previous.direction), previous.position_m - int(previous.direction) * t.length, goal, [])
				else:
					reach = w._stop_distance(previous.block, previous.direction, previous.position_m, goal, [])
					if is_inf(reach): reach = w._stop_distance(previous.block, -int(previous.direction), previous.position_m, goal, [])
				if is_inf(reach): continue
			# The call after this one must be reachable from it too (out the other way
			# from a reversal).
			if i + 1 < calls.size():
				if reverse:
					var marker: float = Berth.marker(w, t, candidate, dir)
					if not _reaches_from(w, t, candidate, -dir, marker - dir * t.length, str(calls[i + 1][0])): continue
				elif not _reaches(w, t, candidate, dir, str(calls[i + 1][0])): continue
			block = candidate; break
		if block.is_empty(): return null
		var dwell := 0.0 if i == 0 else (preload("res://sim/reversal.gd").default_minutes(t) if reverse else 1.0)
		if i > 0: minutes += reach / 1000.0 / kmh * 60.0 + float(stops[-1].dwell_minutes if not stops.is_empty() and i > 1 else 1.0)
		stops.append({name = st.name, block = block, direction = dir, minutes_from_origin = snappedf(minutes, .1), dwell_minutes = dwell,
			position_m = Berth.marker(w, t, block, dir)})
		if reverse: stops[-1].reverse = true
		if not platforms.is_empty(): stops[-1].platforms = platforms
	t.path = [{edge = stops[0].block, dir = stops[0].direction}]
	w.trains[id] = t
	var result := w.set_timetable(id, {name = id, departure = departure, day = day, stops = stops})
	if not result.ok:
		w.trains.erase(id)
		return null
	w.place_train(t, stops[0].block, stops[0].position_m, stops[0].direction)
	t.automatic = true
	t.controller = -1.0
	if scheduled:
		t.lifecycle = "scheduled"
		t.status = "Scheduled"
	return t

static func _reaches(w: RailWorld, t: Train, road: String, dir: int, code: String) -> bool:
	var st := Frames.by_code(w, code)
	for candidate: String in st.platform_tracks:
		if st.platform_details[candidate].get("storage", false): continue
		for d in [dir, -dir]:
			if not w.graph.allows(candidate, d): continue
			var goal := {block = candidate, direction = d, s = Berth.marker(w, t, candidate, d)}
			if is_finite(w._stop_distance(road, dir, w.graph.edges[road].length * .5, goal, [])): return true
	return false

## Every reversing call of every train (docs/reversing.md): where, which way in
## and out, when, how long it stood against the reversal time, and whether it
## reversed as booked: [{train, station, road, platforms, arrive_direction,
## depart_direction, arrived, departed, stood_minutes, minutes, cab, ok, problem}].
static func reversal_audit(w: RailWorld) -> Array:
	var rows := []
	for t: Train in w.trains.values():
		var tt = t.completed_timetable if t.completed_timetable != null else t.timetable
		if tt == null: continue
		for i in tt.stops.size():
			var stop: Dictionary = tt.stops[i]
			if not stop.get("reverse", false): continue
			var st := preload("res://sim/priority_dispatch.gd").station(w, stop.block)
			var detail: Dictionary = st.get("platform_details", {}).get(stop.block, {})
			var arrived: float = tt.actual_arrivals[i]
			var departed: float = tt.actual_departures[i]
			var row := {train = t.id, station = st.get("code", "?"), road = stop.block, platforms = detail.get("platform_numbers", [stop.block.get_slice("_P", 1)]),
				arrive_direction = int(stop.arrive_direction), depart_direction = int(stop.depart_direction),
				arrived = "-" if arrived < 0 else preload("res://sim/world_clock.gd").format_time(arrived),
				departed = "-" if departed < 0 else preload("res://sim/world_clock.gd").format_time(departed),
				stood_minutes = (departed - arrived) / 60.0 if arrived >= 0 and departed >= 0 else -1.0, minutes = float(stop.reverse_minutes), cab = t.cab_end, ok = true, problem = ""}
			if not stop.get("reversed", false): row.ok = false; row.problem = "did not reverse"
			elif departed < 0: row.ok = false; row.problem = "did not leave"
			elif departed - arrived < float(stop.reverse_minutes) * 60.0 - .5: row.ok = false; row.problem = "left before the reversal time"
			elif not (w.graph.allows(stop.block, 1) and w.graph.allows(stop.block, -1)): row.ok = false; row.problem = "road not worked both ways"
			rows.append(row)
	return rows

## A call at station `code` can be reached from (road, dir, s).
static func _reaches_from(w: RailWorld, t: Train, road: String, dir: int, s: float, code: String) -> bool:
	var st := Frames.by_code(w, code)
	for candidate: String in st.platform_tracks:
		if st.platform_details[candidate].get("storage", false): continue
		for d in [1, -1]:
			if not w.graph.allows(candidate, d): continue
			var goal := {block = candidate, direction = d, s = Berth.marker(w, t, candidate, d)}
			if is_finite(w._stop_distance(road, dir, s, goal, [])): return true
	return false

## Shortest route over the track from (edge, dir) to (edge, dir), by length, with
## every set of points free to be set: [{edge, dir}], or [] when there is none.
static func route(w: RailWorld, from: String, from_dir: int, to: String, to_dir: int) -> Array:
	var g: TrackGraph = w.graph
	var best := {}
	var back := {}
	var start := "%s|%d" % [from, from_dir]
	best[start] = 0.0
	var open := [[0.0, from, from_dir]]
	while not open.is_empty():
		var k := 0
		for i in open.size():
			if open[i][0] < open[k][0]: k = i
		var item: Array = open[k]; open.remove_at(k)
		var key := "%s|%d" % [item[1], item[2]]
		if item[0] > best.get(key, INF): continue
		if item[1] == to and item[2] == to_dir:
			var path := []
			var at := key
			while at != "":
				var parts := at.split("|")
				path.push_front({edge = parts[0], dir = int(parts[1])})
				at = back.get(at, "")
			return path
		var node := g.exit_node(item[1], item[2])
		var outs := []
		if g.switches.has(node):
			var sw: Dictionary = g.switches[node]
			outs = [sw.normal, sw.reverse] if item[1] == sw.trunk else [sw.trunk]
		else:
			for e: String in g.nodes[node].edges:
				if e != item[1]: outs.append(e)
		for e: String in outs:
			var d := 1 if g.edges[e].a == node else -1
			if not g.allows(e, d): continue
			var next_key := "%s|%d" % [e, d]
			var cost: float = item[0] + float(g.edges[e].length)
			if cost < best.get(next_key, INF):
				best[next_key] = cost; back[next_key] = key
				open.append([cost, e, d])
	return []

## A platform road of a station that a train in `dir` can use, with a face.
static func road(w: RailWorld, code: String, lane: String) -> String:
	var st := Frames.by_code(w, code)
	for r: String in st.platform_tracks:
		var detail: Dictionary = st.platform_details[r]
		if detail.lane == lane and not detail.get("storage", false): return r
	return st.platform_tracks[0]

## Runs `w` with its dispatcher for up to `seconds`, `dt` at a time, and returns
## an audit: finished services, events (SPAD, safety, warnings), each train's
## longest stand outside a call, the highest speed seen on each timed zone, and
## overspeed beyond the limit in force.
static func audit(w: RailWorld, seconds: float, dt: float = 0.5) -> Dictionary:
	w.dispatcher().enabled = true
	var zone_edges := {}
	for z: Dictionary in w.timed_limits:
		for e: String in z.edges: zone_edges[e] = z.id
	var waits := {}
	var longest := {}
	var top := {}
	var overspeed := []
	var edges_seen := {}
	var elapsed := 0.0
	var last_move := 0.0
	var off_station := {}
	var off_single := {}
	while elapsed < seconds:
		w.step(dt)
		elapsed += dt
		var all_done := true
		for t: Train in w.trains.values():
			if not edges_seen.has(t.id): edges_seen[t.id] = {}
			# Done: the service ran and its empty stock is stabled (or it left the map).
			if not preload("res://sim/depot_workings.gd").finished(w, t): all_done = false
			if t.lifecycle != "active": continue
			for part in t.path: edges_seen[t.id][part.edge] = true
			var head: String = t.path[0].edge
			if zone_edges.has(head):
				var zid: String = zone_edges[head] + ":" + w.timed_variant(zone_edges[head])
				top[zid] = maxf(top.get(zid, 0.0), t.speed * 3.6)
			var limit := w.speed_limit_for(t)
			# A lower limit coming into force finds trains above it: they brake down
			# (not counted for the first two minutes).
			if t.speed > limit + .5 and overspeed.size() < 20 and w.clock_seconds() - w.timed_changed_at > 120.0:
				overspeed.append("%s %.1f km/h over %.0f on %s at %s" % [t.id, t.speed * 3.6, limit * 3.6, head, w.clock_text()])
			# Standing, other than for a booked call's dwell (a train kept at a call
			# beyond its booked departure is waiting).
			var standing: bool = t.speed < .05 and not (t.timetable != null and t.timetable.at_stop and w.clock_seconds() < t.timetable.release_time()) and not preload("res://sim/depot_workings.gd").finished(w, t)
			if t.speed >= .05: last_move = elapsed
			waits[t.id] = waits.get(t.id, 0.0) + dt if standing else 0.0
			if waits[t.id] > float(longest.get(t.id, {}).get("seconds", 0.0)):
				longest[t.id] = {seconds = waits[t.id], at = head, clock = w.clock_text()}
			# A wait away from any station's roads (out on a running line or a single
			# section): the dispatcher should hold trains at stations instead.
			if standing and Frames.platform_station(w, head).is_empty() and not w.depots.has(head) and waits[t.id] > float(off_station.get("seconds", 0.0)):
				off_station = {train = t.id, seconds = waits[t.id], at = head, clock = w.clock_text()}
			# The same on a single line (a section or a cabin's leg): never justified for long.
			if standing and w.single_line_sections.has(head) and waits[t.id] > float(off_single.get("seconds", 0.0)):
				off_single = {train = t.id, seconds = waits[t.id], at = head, clock = w.clock_text()}
		if all_done: break
	var finished := []
	var stabled := []
	for t: Train in w.trains.values():
		if t.service_complete: finished.append(t.id)
		if preload("res://sim/depot_workings.gd").finished(w, t): stabled.append(t.id)
	return {finished = finished, stabled = stabled, trains = w.trains.size(), events = w.events.map(func(e): return "%s %s %s" % [e.kind, e.train, e.text]),
		longest = longest, top_speed = top, overspeed = overspeed, edges = edges_seen, clock = w.clock_text(), elapsed = elapsed,
		last_move = last_move, off_station = off_station, off_single = off_single, waits = waits}
