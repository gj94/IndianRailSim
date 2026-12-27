extends RefCounted
## Routes a service's calls over the road-level model (network.gd): the roads it
## stands or passes on at each call, the way it runs through each, and the
## track between, the fastest at the train's own top speed. Then the speed-limit
## pieces of each run from one stop to the next, for running.gd.
const Network := preload("res://tools/tt_builder/check/network.gd")
## Turning back at a call costs this much in the search, so it is chosen only
## when the next call cannot be reached running on.
const REVERSE_COST := 4000.0
## Calls further apart than this (by time at line speed) are not routed.
const SEARCH_SECONDS := 6 * 3600.0

## calls: [{station, road ("" = any road of the station), stop (bool), any
## (bool: any road, even one without a platform, for a stop)}].
## Returns {ok, error, error_call, calls: [{road, dir_in, dir_out, reverse}],
## hops: [[[road, dir, to_road, to_dir, link index], ...] for each pair of calls],
## notes: [{call, kind, message}]}.
## `train` (optional) sharpens the choice of roads: how hard it brakes and
## pulls (see _cost).
static func plan(m: Dictionary, calls: Array, length: float, vmax: float, train: Train = null) -> Dictionary:
	var notes := []
	var p := {vmax = vmax, length = length, k = 6.0}
	if train != null:
		var saved := train.speed
		train.speed = vmax * .5
		var pull := maxf(.05, train.traction_acceleration() - train.running_resistance())
		train.speed = saved
		p.k = 1.0 / (train.service_decel * .45) + 1.0 / pull
	if calls.size() < 2:return {ok = false, error = "A service needs at least two calls", error_call = 0, notes = notes}
	var candidates := []
	for k in calls.size():
		var c: Dictionary = calls[k]
		var code: String = str(c.get("station", ""))
		if not m.stations.has(code):
			return {ok = false, error = "Unknown station %s" % code, error_call = k, notes = notes}
		candidates.append(_candidates(m, code, str(c.get("road", "")), bool(c.get("stop", false)) and not bool(c.get("any", false)), length))
	# Layer 0: every road and way out at the first call.
	var layer := {}
	for r: String in candidates[0]:
		for d in [1, -1]:
			if Network.allows(m, r, d):layer["%s|%d" % [r, d]] = {cost = 0.0, road = r, dir_in = 0, dir_out = d, prev = "", hops = []}
	var layers := [layer]
	for k in range(1, calls.size()):
		var targets := {}
		for r: String in candidates[k]:targets[r] = true
		var arrived := _search(m, layer, targets, p, bool(calls[k - 1].get("stop", false)) or k == 1, bool(calls[k].get("stop", false)) or k == calls.size() - 1)
		if arrived.is_empty():
			return {ok = false, error = "No route from %s to %s" % [calls[k - 1].station, calls[k].station], error_call = k, notes = notes}
		var next := {}
		var last := k == calls.size() - 1
		for key: String in arrived:
			var a: Dictionary = arrived[key]
			var options := [a.dir_in]
			if not last and bool(calls[k].get("stop", false)) and Network.allows(m, a.road, -int(a.dir_in)):options.append(-int(a.dir_in))
			for out: int in options:
				var state := "%s|%d" % [a.road, out]
				var cost: float = a.cost + (REVERSE_COST if out != a.dir_in else 0.0)
				if cost < float(next.get(state, {}).get("cost", INF)):
					next[state] = {cost = cost, road = a.road, dir_in = a.dir_in, dir_out = out, prev = a.prev, hops = a.hops}
		layer = next
		layers.append(layer)
	# The best way through, back from the last call.
	var best := ""
	for state: String in layer:
		if best.is_empty() or layer[state].cost < layer[best].cost:best = state
	var chosen := []
	var hops := []
	var at := best
	for k in range(calls.size() - 1, -1, -1):
		var s: Dictionary = layers[k][at]
		chosen.push_front({road = s.road, dir_in = s.dir_in, dir_out = s.dir_out, reverse = k > 0 and k < calls.size() - 1 and s.dir_out != s.dir_in})
		if k > 0:hops.push_front(s.hops)
		at = s.prev
	return {ok = true, error = "", error_call = -1, calls = chosen, hops = hops, notes = notes}

## Roads a call may use: the one asked for, else those that suit it.
static func _candidates(m: Dictionary, code: String, road: String, stop: bool, length: float) -> Array:
	var roads: Array = m.stations[code].roads
	if not road.is_empty() and road in roads:return [road]
	if not stop:return roads
	var fit := roads.filter(func(r): return m.roads[r].face and Network.capacity(m, r) >= length - .001)
	if not fit.is_empty():return fit
	var faced := roads.filter(func(r): return m.roads[r].face)
	return faced if not faced.is_empty() else roads

## Multi-source search from a layer's states to any road in `targets`.
## Returns {"road|dir": {cost, road, dir_in, prev (the layer state), hops}}.
## from_stop / to_stop: the train stands at the layer's calls / the targets.
static func _search(m: Dictionary, layer: Dictionary, targets: Dictionary, p: Dictionary, from_stop: bool, to_stop: bool) -> Dictionary:
	var heap: Array = []
	var best := {}
	var back := {}
	# The search's bound is on this run between two calls, not on the journey so far (a
	# Madurai-Mangaluru service that changes ends at Nagercoil was "no route" at Alappuzha).
	var least := INF
	for state: String in layer:least = minf(least, float(layer[state].cost))
	for state: String in layer:
		var s: Dictionary = layer[state]
		var seed_key := "@" + state
		# Out of the road: from its middle (a stop) or through all of it (a pass).
		var limit := minf(p.vmax, maxf(1.0, Network.edge_limit(m, s.road)))
		var cost: float = s.cost + float(m.roads[s.road].length) * (.5 if from_stop else 1.0) / limit
		if from_stop and limit < p.vmax:cost += p.length * (1.0 / limit - 1.0 / p.vmax)
		if cost < float(best.get(seed_key, INF)):
			best[seed_key] = cost
			Network._push(heap, [cost, seed_key, s.road, s.dir_out])
	var arrived := {}
	var bound := INF
	while not heap.is_empty():
		var item: Array = Network._pop(heap)
		if item[0] > float(best.get(item[1], INF)) or item[0] > bound:continue
		var key: String = item[1]
		var road: String = item[2]
		var dir: int = item[3]
		if not key.begins_with("@") and targets.has(road):
			if not arrived.has(key):
				var hops := []
				var origin := ""
				var at := key
				while true:
					var b: Array = back[at]
					hops.push_front(b[1])
					if str(b[0]).begins_with("@"):
						origin = str(b[0]).substr(1)
						break
					at = b[0]
				arrived[key] = {cost = item[0], road = road, dir_in = dir, prev = origin, hops = hops}
				if bound == INF:bound = item[0] + 1800.0
			continue
		if item[0] - least > SEARCH_SECONDS:continue
		var links: Array = m.links.get("%s|%d" % [road, dir], [])
		for i in links.size():
			var link: Array = links[i]
			var to: String = link[0]
			var to_dir: int = link[1]
			var through := _cost(m, link[2], minf(p.vmax, maxf(1.0, Network.edge_limit(m, road))), p)
			var cost: float = item[0] + float(through[0])
			if targets.has(to):
				# Into the road it calls at: to its middle, or to where it is timed passing.
				cost += float(_cost(m, [to], float(through[1]), p)[0]) * (.5 if to_stop else 0.0) + _drop(float(through[1]), minf(p.vmax, maxf(1.0, Network.edge_limit(m, to))), p) * (0.0 if to_stop else 1.0)
			else:
				cost += float(_cost(m, [to], float(through[1]), p)[0])
			var next_key := "%s|%d" % [to, to_dir]
			if cost < float(best.get(next_key, INF)):
				best[next_key] = cost
				back[next_key] = [key, [road, dir, to, to_dir, i]]
				Network._push(heap, [cost, next_key, to, to_dir])
	return arrived

## Seconds over a list of edges entered at `limit` (m/s), at their limits, with
## what each lower limit costs besides: braking down to it and speeding up again
## (p.k seconds per m/s of the drop, by half the speed) and holding it until the
## tail has passed. [seconds, the last limit]. Only to choose between routes.
static func _cost(m: Dictionary, edges: Array, limit: float, p: Dictionary) -> Array:
	var total := 0.0
	var previous := limit
	for id: String in edges:
		var e: Array = m.edges[id]
		var here := minf(p.vmax, maxf(1.0, float(e[1])))
		total += float(e[0]) / here + _drop(previous, here, p)
		previous = here
	return [total, previous]

static func _drop(from: float, to: float, p: Dictionary) -> float:
	if to >= from - .5:return 0.0
	return (from - to) * (from - to) / (2.0 * from) * float(p.k) + float(p.length) * (1.0 / to - 1.0 / from)

## The speed-limit pieces of a run from call `a` to call `b` of a plan, for
## running.gd: {pieces, end_x, marks (head positions of the calls a..b, the
## first 0), road_from, zone_from, edges: [[edge, dir, from_x]], length_m}.
## stop_a / stop_b: the train stands at a / b (else it is timed through the
## road's middle). clock: the time of day for timed limits (< 0: as built).
static func pieces(m: Dictionary, p: Dictionary, a: int, b: int, length: float, stop_a: bool, stop_b: bool, clock: float = -1.0) -> Dictionary:
	var out := []
	var walked := []
	var r0: String = p.calls[a].road
	var d0: int = p.calls[a].dir_out
	var s0: float = Network.marker(m, r0, d0, length) if stop_a else Network.centre(m, r0)
	var to_exit: float = float(m.roads[r0].length) - s0 if d0 > 0 else s0
	var lim0 := Network.edge_limit(m, r0, clock)
	out.append([-length - 1.0, 0.0, lim0])
	out.append([0.0, to_exit, lim0])
	walked.append([r0, d0, -(float(m.roads[r0].length) - to_exit)])
	var x := to_exit
	var marks := [0.0]
	var end_x := x
	var road_from := INF
	var final_road := r0
	for k in range(a, b):
		var hops: Array = p.hops[k]
		for h in hops.size():
			var hop: Array = hops[h]
			var link: Array = m.links["%s|%d" % [hop[0], hop[1]]][hop[4]]
			for i in link[2].size():
				var id: String = link[2][i]
				var len_e: float = m.edges[id][0]
				out.append([x, x + len_e, Network.edge_limit(m, id, clock)])
				walked.append([id, int(link[3][i]), x])
				x += len_e
			var road: String = hop[2]
			var dir: int = hop[3]
			var len_r: float = m.roads[road].length
			var lim_r := Network.edge_limit(m, road, clock)
			walked.append([road, dir, x])
			if h == hops.size() - 1 and k + 1 == b:
				var s_end: float = Network.marker(m, road, dir, length) if stop_b else Network.centre(m, road)
				var into := Network.from_entry(m, road, dir, s_end)
				out.append([x, x + into, lim_r])
				# Beyond the end (a timed pass): the rest of the road, so the
				# train's tail and the limits just ahead are as they are.
				if not stop_b:out.append([x + into, x + len_r, lim_r])
				road_from = x
				end_x = x + into
				marks.append(end_x)
				final_road = road
			else:
				if h == hops.size() - 1:marks.append(x + Network.from_entry(m, road, dir, Network.centre(m, road)))
				out.append([x, x + len_r, lim_r])
				x += len_r
	var zone := maxf(900.0, float(m.roads[final_road].length) + 250.0)
	return {pieces = out, end_x = end_x, marks = marks, road_from = road_from, zone_from = end_x - zone, edges = walked, length_m = end_x}

## The fastest run over `calls` (all of them from the first to the last), its
## end roads tried in turn where the calls leave them open (stops only: a pass
## takes the planner's road): first each road at the start with the planner's
## at the end, then each at the end with the best start. plan()'s estimate
## can rank roads with a slow turnout wrongly; the physics cannot.
## {ok, plan, pc, r} (pc and r as pieces() and running.gd run() give them).
static func fastest(m: Dictionary, calls: Array, t: Train, stop_a: bool, stop_b: bool, clock: float = -1.0) -> Dictionary:
	var Running := preload("res://tools/tt_builder/check/running.gd")
	var spec: Array = calls.duplicate(true)
	var last := spec.size() - 1
	var best := {}
	var try := func(work: Array) -> void:
		var p := plan(m, work, t.length, t.max_speed, t)
		if not p.ok:return
		var pc := pieces(m, p, 0, last, t.length, stop_a, stop_b, clock)
		var r := Running.run(t, pc.pieces, pc.end_x, stop_a, stop_b, pc.marks, pc.road_from, pc.zone_from)
		if best.is_empty() or float(r.seconds) < float(best.r.seconds) - 1e-6:
			best.clear()
			best.merge({ok = true, plan = p, pc = pc, r = r})
	try.call(spec)
	if best.is_empty():return {ok = false}
	for end: int in [0, last]:
		var open := str(calls[end].get("road", "")).is_empty() and (stop_a if end == 0 else stop_b)
		if not open:continue
		var chosen: String = best.plan.calls[end].road
		for road: String in _candidates(m, str(spec[end].station), "", true, t.length):
			if road == chosen:continue
			var work: Array = spec.duplicate(true)
			work[end].road = road
			# Keep the other end on its best road.
			var other: int = last - int(end)
			if str(calls[other].get("road", "")).is_empty():work[other].road = best.plan.calls[other].road
			try.call(work)
	return best
