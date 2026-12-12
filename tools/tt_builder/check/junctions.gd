extends RefCounted
## Junction conflicts in a booked day (11 Dec 2026). The path planner
## (tools/timetables/path_planner.gd) books trains through a station as roads and
## headways; it does not see the pointwork two movements share. On a trial day
## the trains lost 30 hours a day at stations waiting for a junction or the line
## ahead to clear, two thirds of it at eight stations, a minute or four at a
## time, and a train those minutes late misses its booked overtake further on.
##
## This reads each service's route as the instant checks route it (quick.gd,
## with the platforms the day books) and lists every pair of services booked over
## the same piece of track near a station (within NEAR metres of a road, not a
## road itself, not a single-line section: those have their own checks) at the
## same time: from the head of one reaching it (LEAD seconds before, for the route
## being set) to its tail clearing it. Nothing names a station.
const Quick := preload("res://tools/tt_builder/check/quick.gd")
const Network := preload("res://tools/tt_builder/check/network.gd")

const NEAR := 1500.0
const LEAD := 0.0

## [{a, b, edge, station, opposing, a_in, a_out, b_in, b_out, b_call}]: b reaches
## the track while a still holds it. One row per pair and station (the longest).
static func run(doc: Dictionary, lead: float = LEAD, near: float = NEAR) -> Array:
	var m := Network.model(true)
	var cat = Quick.catalogue()
	var views := []
	var ids := {}
	var notes := []
	for i in doc.services.size():views.append(Quick._view(m, cat, doc.services[i], i, ids, notes))
	var by_edge := {}
	for v: Dictionary in views:
		if not v.routed:continue
		for i in v.runs.size():
			var run: Dictionary = v.runs[i]
			var edges: Array = run.pc.edges
			# Distance of each piece from the nearest road before or after it.
			var gap := []
			var code := []
			var since := 0.0
			var last := ""
			for e: Array in edges:
				var id: String = e[0]
				if m.roads.has(id):
					since = 0.0
					last = m.roads[id].station
					gap.append(0.0)
				else:
					gap.append(since)
					since += float(m.edges[id][0])
				code.append(last)
			var ahead := INF
			var next := ""
			for k in range(edges.size() - 1, -1, -1):
				var id: String = edges[k][0]
				if m.roads.has(id):
					ahead = 0.0
					next = m.roads[id].station
				else:
					ahead += float(m.edges[id][0])
					if ahead - float(m.edges[id][0]) < gap[k]:
						gap[k] = ahead - float(m.edges[id][0])
						code[k] = next
			for k in edges.size():
				var id: String = edges[k][0]
				if m.roads.has(id) or gap[k] > near or not str(m.edges[id][4]).is_empty():continue
				var x: float = float(edges[k][2])
				if x < 0.0:continue
				var enter: float = Quick._clock_at(v, run, x) - lead
				var leave: float = Quick._tail_clock(v, i, x + float(m.edges[id][0]))
				if is_inf(leave):leave = enter + 600.0
				if not by_edge.has(id):by_edge[id] = []
				by_edge[id].append({v = v, dir = int(edges[k][1]), enter = enter, leave = leave, code = code[k], call = Quick._call_before(v, run, x)})
	var best := {}
	for id: String in by_edge:
		var list: Array = by_edge[id]
		list.sort_custom(func(p, q): return p.enter < q.enter)
		for i in list.size():
			for j in range(i + 1, list.size()):
				var a: Dictionary = list[i]
				var b: Dictionary = list[j]
				if b.enter >= a.leave:break
				if a.v == b.v:continue
				var key := "%s|%s|%s" % [a.v.id, b.v.id, a.code]
				var over: float = minf(a.leave, b.leave) - b.enter
				if best.has(key) and best[key].over >= over:continue
				best[key] = {a = a.v.id, b = b.v.id, edge = id, station = a.code, opposing = a.dir != b.dir, over = over,
					a_in = a.enter, a_out = a.leave, b_in = b.enter, b_out = b.leave, b_call = b.call, a_call = a.call}
	return best.values()
