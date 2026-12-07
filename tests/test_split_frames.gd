extends RefCounted
## Frames across the Walayar ghat's split legs (docs/rest-of-map.md, "Frames across
## split legs"): with the Palakkad line on, positions on line B (split slots 7, 8,
## 9) and positions seen from them must be where the track puts them. The truth is
## the along-track distance through the graph: the sum of the chainage lengths of
## the edges a train runs over (only in directions the edges allow), from an
## observer to a position ahead of it. `seen` must give it from both ends:
## (seen(B, A) - A) = +d and (seen(A, B) - B) = -d.
const Frames := preload("res://sim/line_frames.gd")
const Rest := preload("res://tests/test_rest_of_map.gd")
const TOLERANCE := 5.0

static var _report := {}

## Positions to compare: samples along every edge of the split axes and of the
## Palakkad line's Down lane and Down platform roads from Palakkad to Coimbatore,
## and positions on the chord (slot 5). [edge, dir, x].
static func _samples(w: RailWorld) -> Array:
	var out := []
	var ids: Array = w.graph.edges.keys()
	ids.sort()
	var i := 0
	for id: String in ids:
		var e: Dictionary = w.graph.edges[id]
		if not e.has("chainage_start"): continue
		var cs: float = e.chainage_start; var ce: float = e.chainage_end
		var k := Frames.slot(cs)
		var dir := 1 if w.graph.allows(id, 1) else -1
		if not w.graph.allows(id, dir): continue
		var take := false
		if k in [7, 8, 9]: take = true
		elif k == 2:
			var local := cs - Frames.SLOT_BASE * 2
			# The ghat and beyond: Palakkad Jn (about 40 km) to Coimbatore, Down only.
			if local > 38000.0 and local < 100000.0 and dir == 1 and (cs < ce) and absf(ce - cs) > 50.0: take = i % 3 == 0
			i += 1
		elif k == 5 and dir == 1 and absf(ce - cs) > 100.0: take = true
		if not take: continue
		var length := absf(ce - cs)
		if length < 20.0: continue
		for t in [.3, .7] if length > 400.0 else [.5]:
			out.append([id, dir, lerpf(cs, ce, t)])
	return out

## Along-track distance from (edge, dir, x) to the entry of every (edge|dir) within
## `radius`, using chainage lengths. Returns {key: distance to the entry}.
static func _reach(w: RailWorld, edge: String, dir: int, x: float, radius: float) -> Dictionary:
	var g: TrackGraph = w.graph
	var best := {}
	var heap := []
	var e0: Dictionary = g.edges[edge]
	var exit_c: float = e0.chainage_end if dir == 1 else e0.chainage_start
	_push(heap, [absf(exit_c - x), edge, dir, true])
	while not heap.is_empty():
		var item: Array = _pop(heap)
		var cost: float = item[0]
		if cost > radius: break
		var id: String = item[1]; var d: int = item[2]
		if not item[3]:
			var key := "%s|%d" % [id, d]
			if best.has(key): continue
			best[key] = cost
			cost += _len(g.edges[id])
		var node := g.exit_node(id, d)
		var outs := []
		if g.switches.has(node):
			var sw: Dictionary = g.switches[node]
			outs = [sw.normal, sw.reverse] if id == sw.trunk else [sw.trunk]
		else:
			for e: String in g.nodes[node].edges:
				if e != id: outs.append(e)
		for e: String in outs:
			var nd := 1 if g.edges[e].a == node else -1
			if not g.allows(e, nd): continue
			if best.has("%s|%d" % [e, nd]): continue
			_push(heap, [cost, e, nd, false])
	return best

static func _len(e: Dictionary) -> float:
	if e.has("chainage_start"): return absf(float(e.chainage_end) - float(e.chainage_start))
	return float(e.length)

static func _push(heap: Array, item: Array) -> void:
	heap.append(item)
	var i := heap.size() - 1
	while i > 0:
		var p := (i - 1) / 2
		if heap[p][0] <= heap[i][0]: break
		var t = heap[p]; heap[p] = heap[i]; heap[i] = t; i = p

static func _pop(heap: Array) -> Array:
	var top: Array = heap[0]
	var last: Array = heap.pop_back()
	if heap.is_empty(): return top
	heap[0] = last
	var i := 0
	while true:
		var l := 2 * i + 1; var r := l + 1; var m := i
		if l < heap.size() and heap[l][0] < heap[m][0]: m = l
		if r < heap.size() and heap[r][0] < heap[m][0]: m = r
		if m == i: break
		var t = heap[m]; heap[m] = heap[i]; heap[i] = t; i = m
	return top

## Errors of `seen` against the track, grouped "observer slot>target slot":
## {group: [worst metres, pairs, worst case]}.
static func measure(w: RailWorld) -> Dictionary:
	var frames: Array = Frames.of(w)
	var samples := _samples(w)
	var groups := {}
	for a: Array in samples:
		var reach := _reach(w, a[0], a[1], a[2], 40000.0)
		for b: Array in samples:
			if Frames.slot(a[2]) == Frames.slot(b[2]): continue
			var key := "%s|%d" % [b[0], b[1]]
			if not reach.has(key): continue
			var e: Dictionary = w.graph.edges[b[0]]
			var entry: float = e.chainage_start if b[1] == 1 else e.chainage_end
			var d: float = reach[key] + absf(b[2] - entry)
			# Ahead of a, and a behind b (a's direction of travel is a[1] on its axis).
			var ahead: float = (Frames.seen(frames, b[2], a[2]) - a[2]) * a[1]
			var behind: float = (Frames.seen(frames, a[2], b[2]) - b[2]) * b[1]
			_note(groups, "%d>%d" % [Frames.slot(a[2]), Frames.slot(b[2])], absf(ahead - d), "%s@%.0f sees %s@%.0f: %.0f, track %.0f" % [a[0], a[2], b[0], b[2], ahead, d])
			_note(groups, "%d>%d" % [Frames.slot(b[2]), Frames.slot(a[2])], absf(behind + d), "%s@%.0f sees %s@%.0f: %.0f, track -%.0f" % [b[0], b[2], a[0], a[2], behind, d])
	return groups

static func _note(groups: Dictionary, group: String, err: float, what: String) -> void:
	if not groups.has(group): groups[group] = [0.0, 0, ""]
	var g: Array = groups[group]
	g[1] += 1
	if err >= g[0]: g[0] = err; g[2] = what

## Stations on two axes (`lane_axis`, Walayar's Down roads on line B): the distance a
## train on the Down line gets for the station (Frames.station_s) against the track to
## the middle of the station's Down main road. {code: [worst, pairs, case]}.
static func measure_stations(w: RailWorld) -> Dictionary:
	var frames: Array = Frames.of(w)
	var samples := _samples(w)
	var groups := {}
	for code in ["KJKD", "WRA", "ETMD", "MDKI", "PGT"]:
		var st := Frames.by_code(w, code)
		var road: String = preload("res://sim/trial_services.gd").road(w, code, "D")
		var e: Dictionary = w.graph.edges[road]
		# The station's point on that road (its roads need not be centred on it:
		# Kanjikode's stand 200 m west of the node, where the mapped loops are).
		var mid: float = float(st.lane_axis.D.s) if st.has("lane_axis") and st.lane_axis.has("D") else float(st.s)
		for a: Array in samples:
			if a[1] != 1: continue
			var reach := _reach(w, a[0], a[1], a[2], 40000.0)
			var key := road + "|1"
			var d := INF
			if reach.has(key): d = reach[key] + absf(mid - float(e.chainage_start))
			elif a[0] == road: continue
			else:
				# Behind: from the road to the observer.
				var back := _reach(w, road, 1, mid, 40000.0)
				var k2 := "%s|%d" % [a[0], a[1]]
				if not back.has(k2): continue
				var ea: Dictionary = w.graph.edges[a[0]]
				d = -(back[k2] + absf(a[2] - float(ea.chainage_start)))
			var s: float = Frames.station_s(st, a[2], frames, a[1])
			# Both on the host axis: chainage there follows line A (a gap, docs/rest-of-map.md).
			if Frames.slot(s) == Frames.slot(a[2]): continue
			var seen: float = Frames.seen(frames, s, a[2]) - a[2]
			_note(groups, code, absf(seen - d), "%s@%.0f sees %s: %.0f, track %.0f" % [a[0], a[2], code, seen, d])
	return groups

func test_frames_through_the_split_legs_follow_the_track():
	var w := Rest.world("PNC")
	var groups := measure(w)
	var keys: Array = groups.keys(); keys.sort()
	var worst := 0.0; var where := ""
	for k: String in keys:
		print("  split frames %s: worst %.2f m over %d pairs (%s)" % [k, groups[k][0], groups[k][1], groups[k][2]])
		if groups[k][0] > worst: worst = groups[k][0]; where = k + " " + groups[k][2]
	if worst > TOLERANCE: return "Worst %.1f m: %s" % [worst, where]
	return true

func test_a_station_on_two_axes_is_seen_where_its_roads_are():
	var w := Rest.world("PNC")
	var groups := measure_stations(w)
	var worst := 0.0; var where := ""
	for k: String in groups:
		print("  station %s: worst %.2f m over %d (%s)" % [k, groups[k][0], groups[k][1], groups[k][2]])
		if groups[k][0] > worst: worst = groups[k][0]; where = k + " " + groups[k][2]
	if worst > TOLERANCE: return "Worst %.1f m: %s" % [worst, where]
	return true

## The schematic map draws line B on the Palakkad line's strip, between the two
## stations of each leg.
func test_line_b_is_drawn_between_its_stations():
	var w := Rest.world("PNC")
	var frames: Array = Frames.of(w)
	var coast_end := 300000.0
	for line: Dictionary in w.scenery.lines:
		for split: Dictionary in line.get("splits", []):
			var a := Frames.strip(frames, coast_end, Frames.by_code(w, split.a).s)
			var b := Frames.strip(frames, coast_end, Frames.by_code(w, split.b).s)
			for t in [0.0, .25, .5, .75, 1.0]:
				var x: float = Frames.strip(frames, coast_end, float(split.base) + t * float(split.length))
				if x < a - 1000.0 or x > b + 1000.0: return "Leg %d at %.2f drawn at %.0f, %s-%s %.0f-%.0f" % [split.slot, t, x, split.a, split.b, a, b]
	# No strip of its own: the strips end where the lines' do.
	var lines_only := frames.filter(func(f): return not f.has("split"))
	if Frames.strip_end(frames, coast_end) != Frames.strip_end(lines_only, coast_end): return "Split legs have strips of their own"
	return true