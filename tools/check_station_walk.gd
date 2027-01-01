extends SceneTree
## Walks every station of the whole map on foot, without a window (docs/walking.md):
##   godot --headless --path . --script res://tools/check_station_walk.gd
##   ... -- --part=1/2            the first half of the stations (two at once: about ten minutes)
##   ... -- --stations=ERS,TCR    only these
## From the middle of each platform face it goes to both ends and down the ramps, over an island
## to its other face, to the way across (the footbridge's stair, its deck, or the foot crossing)
## and to the station's front, in steps of a walk; each has to arrive. Prints one line for each
## place it could not reach, and a summary; exit 1 if there is any.
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const Walk := preload("res://game/station_walk.gd")
const GRID := .4             # a step of the search
const CELL := .25            # places this close count as one
const LIMIT := 25000

var failed := []
var steepest := 0.0
var stopped := Vector3.ZERO  # how near the last walk() came

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var part := Vector2i(1, 1); var only := []
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--part="): part = Vector2i(int(a.get_slice("=", 1).get_slice("/", 0)), int(a.get_slice("/", 1)))
		if a.begins_with("--stations="): only = Array(a.get_slice("=", 1).split(","))
	var began := Time.get_ticks_msec()
	Kerala.todays_railway(false)
	var w = Kerala.build(true)
	var geo = preload("res://game/geographic_data.gd").new(w.scenery.route)
	geo.install_railway(w)
	preload("res://game/station_calls.gd").know(w)
	geo.station_sites = preload("res://game/station_building_places.gd").build(w, geo)
	print("WALK railway in %.1f s" % ((Time.get_ticks_msec() - began) * .001))
	var count := 0; var faces := 0; var built := 0.0; var longest := 0.0; var fronts := 0
	for i in w.stations.size():
		var st: Dictionary = w.stations[i]
		if not only.is_empty() and st.code not in only: continue
		if only.is_empty() and i % part.y != part.x - 1: continue
		var t := Time.get_ticks_usec()
		var net = Walk.build(w, st, geo)
		var ms := (Time.get_ticks_usec() - t) * .001
		built += ms; longest = maxf(longest, ms)
		count += 1; faces += net.navs.size()
		var bad := visit(net)
		if net.entrance.is_finite(): fronts += 1
		if not only.is_empty(): print("%s: %d faces, %d floors, %d walls, made in %.0f ms" % [st.code, net.navs.size(), net._part.size(), net._wall.size() / 6, ms])
		for line: String in bad:
			print("WALK %s %s" % [st.code, line]); failed.append(st.code + " " + line)
	print("WALK %d stations, %d faces, %d with a front; %d places not reached; steepest way %.2f in 1; surface made in %.0f ms on average, %.0f at most; %.0f s in all" % [count, faces, fronts, failed.size(), steepest, built / maxi(count, 1), longest, (Time.get_ticks_msec() - began) * .001])
	quit(1 if not failed.is_empty() else 0)

func visit(net) -> Array:
	var out := []
	if net.navs.is_empty(): return out
	var middles := []
	for nav in net.navs:
		var middle := near(net, nav.point(Vector2((nav.start + nav.end) * .5, 2.02 + minf(1.0, nav.width * .5)), net.origin))
		middles.append(middle)
		var name := "%s side %d" % [nav.edge, int(nav.side)]
		if not middle.is_finite(): out.append(name + ": nowhere to stand in the middle"); continue
		for end in 2:
			var s: float = nav.start + .5 if end == 0 else nav.end - .5
			var place := near(net, nav.point(Vector2(s, 2.02 + minf(1.0, nav.width * .5)), net.origin))
			if not reach(net, nav, middle, place): out.append("%s: %s end (%s) not reached; %s" % [name, ["low", "high"][end], place, why(net)])
	for k in range(net.parts.size()):
		var part: Dictionary = net.parts[k]
		if part.kind != "ramp": continue
		for i in net.navs.size():
			var nav = net.navs[i]
			if nav.edge != part.edge or int(nav.side) != int(part.side) or not middles[i].is_finite(): continue
			for foot: Vector3 in part.get("feet", []):
				if not walk(net, near(net, nav.point(Vector2(clampf(preload("res://game/station_platform_bands.gd").closest_s(nav.graph, nav.edge, foot + net.origin), nav.start + .5, nav.end - .5), 2.02 + minf(1.0, nav.width * .5)), net.origin)), near(net, foot)): out.append("%s: ramp to %s not walked; %s" % [nav.edge, foot, why(net)])
	# Everything on foot from the first face: by the island, the bridge, the crossing.
	var known := {}
	for i in net.navs.size(): known[i] = i
	for i in net.navs.size():
		for j in i:
			if known[i] == known[j] or not middles[i].is_finite() or not middles[j].is_finite(): continue
			# (Two platforms back to back need not lie side by side: the place on one nearest the other.)
			if near_face(net, net.navs[i], middles[j]) < 1.0 and walk(net, middles[j], beside(net, net.navs[i], middles[j]), 900): join(known, i, j)
	for points: Array in net.ways():
		# Each way: the places it has in order; then which faces reach its ends.
		var whole := true
		for k in range(1, points.size()):
			if not walk(net, near(net, points[k - 1]), near(net, points[k])): out.append("the way across breaks between %s and %s" % [points[k - 1] + net.origin, points[k] + net.origin]); whole = false
			elif not walk(net, near(net, points[k]), near(net, points[k - 1])): out.append("the way across cannot be walked back at %s" % (points[k] + net.origin)); whole = false
		if not whole: continue
		var first := -1
		for foot: Vector3 in [points[0], points[-1]]:
			for i in net.navs.size():
				if not middles[i].is_finite(): continue
				if first >= 0 and known[i] == known[first]: continue
				if near_face(net, net.navs[i], foot) > 14.0: continue
				if reach(net, net.navs[i], middles[i], near(net, foot)):
					if first < 0: first = i
					else: join(known, i, first)
	for i in net.navs.size():
		if known[i] != known[0]: out.append("%s side %d not reached from %s" % [net.navs[i].edge, int(net.navs[i].side), net.navs[0].edge])
	if net.entrance.is_finite():
		for pair: Array in [[net.gate, net.entrance]] + net.fronts:
			var reached := false; var nearest := INF; var last := "no platform by its gate %s" % (pair[0] + net.origin)
			for i in net.navs.size():
				if not middles[i].is_finite() or reached or near_face(net, net.navs[i], pair[0]) > 14.0: continue
				reached = reach(net, net.navs[i], middles[i], near(net, pair[0])) and walk(net, near(net, pair[0]), near(net, pair[1])) and walk(net, near(net, pair[1]), near(net, pair[0]))
				if not reached and Vector2(stopped.x - pair[1].x, stopped.z - pair[1].z).length() < nearest: nearest = Vector2(stopped.x - pair[1].x, stopped.z - pair[1].z).length(); last = why(net)
			if not reached: out.append("the station's front not reached: %s; gate %s, front %s" % [last, pair[0], pair[1]])
	else: out.append("no front to walk to")
	return out

## From the middle of a face to a place by it: along the platform in stages (a line that falls
## three metres in its length led the search off to whatever lies low), then there.
func reach(net, nav, middle: Vector3, to: Vector3) -> bool:
	if not to.is_finite(): return false
	return staged(net, nav, middle, to, [2.5, 1.7 + nav.width, 2.02 + nav.width * .5, 3.0]) or staged(net, nav, middle, to, [1.7 + nav.width, 2.02 + nav.width * .5, 3.0, 2.5])

func staged(net, nav, middle: Vector3, to: Vector3, laterals: Array) -> bool:
	var Bands := preload("res://game/station_platform_bands.gd")
	var s: float = Bands.closest_s(nav.graph, nav.edge, middle + net.origin)
	var goal: float = clampf(Bands.closest_s(nav.graph, nav.edge, to + net.origin), nav.start + .5, nav.end - .5)
	var at := middle
	while absf(goal - s) > 45.0:
		s += signf(goal - s) * 40.0
		# (A place among waiting people and their bags may be a pocket: then another across the platform.)
		var on := false
		for lateral: float in laterals:
			var next := near(net, nav.point(Vector2(s, lateral), net.origin))
			if walk(net, at, next, 6000) and walk(net, next, at, 6000): at = next; on = true; break
		if not on: return false
	return walk(net, at, to)

func why(net) -> String:
	var u: Dictionary = net.under(stopped)
	if u.get("nav") == null and not net.navs.is_empty(): u.place = "beside " + ", ".join(net.navs.map(func(nav): return "%s %.1f" % [nav.edge, preload("res://game/station_platform_bands.gd").closest_s(nav.graph, nav.edge, stopped + net.origin)]))
	return "stopped at %s on %s %s" % [stopped, u.get("kind", "nothing"), u.get("place", "")]

func join(known: Dictionary, i: int, j: int) -> void:
	var from: int = known[i]; var to: int = known[j]
	for k in known:
		if known[k] == from: known[k] = to

func beside(net, nav, at: Vector3) -> Vector3:
	var s := preload("res://game/station_platform_bands.gd").closest_s(nav.graph, nav.edge, at + net.origin)
	return near(net, nav.point(Vector2(clampf(s, nav.start + .5, nav.end - .5), 2.02 + minf(1.0, nav.width * .5)), net.origin))

func near_face(net, nav, at: Vector3) -> float:
	var s := preload("res://game/station_platform_bands.gd").closest_s(nav.graph, nav.edge, at + net.origin)
	var p: Vector3 = nav.point(Vector2(clampf(s, nav.start, nav.end), 2.02 + nav.width * .5), net.origin)
	return maxf(0.0, Vector2(p.x - at.x, p.z - at.z).length() - nav.width * .5)

## The nearest place to stand to `at`, at about its height.
func near(net, at: Vector3) -> Vector3:
	if not at.is_finite(): return at
	for ring in 30:
		for k in maxi(1, ring * 5):
			var o := Vector2.from_angle(TAU * k / maxi(1, ring * 5)) * ring * .25
			var p: Vector3 = net.stand(at.x + o.x, at.z + o.y, at.y)
			if p.is_finite(): return p
	return Vector3.INF

## Whether a walker gets from a to b: best first, a place looked at only when its turn comes.
func walk(net, a: Vector3, b: Vector3, limit: int = LIMIT) -> bool:
	if not a.is_finite() or not b.is_finite(): return false
	var seen := {}
	var heap := [[0.0, a, a]]
	var tries := 0
	stopped = a; var least := INF
	while not heap.is_empty() and tries < limit:
		var item: Array = pop(heap)
		tries += 1
		var p: Vector3 = item[1]; var from: Vector3 = item[2]
		if p != from:
			# The step there as the walker takes it, along whatever stands in the way.
			var q: Vector3 = net.move(from, Vector2(p.x - from.x, p.z - from.z))
			var key := Vector3i(roundi(q.x / CELL), roundi(q.z / CELL), roundi(q.y / .5))
			if seen.has(key): continue
			seen[key] = true
			steepest = maxf(steepest, absf(q.y - from.y) / maxf(.08, Vector2(q.x - from.x, q.z - from.z).length()))
			p = q
			var left := Vector2(p.x - b.x, p.z - b.z).length()
			if left < least: least = left; stopped = p
		if Vector2(p.x - b.x, p.z - b.z).length() < GRID * 1.1 and absf(p.y - b.y) < .5: return true
		for k in 8:
			var d := Vector2.from_angle(TAU * k / 8.0) * GRID * (1.0 if k % 2 == 0 else 1.4142)
			var n := Vector3(p.x + d.x, p.y, p.z + d.y)
			if seen.has(Vector3i(roundi(n.x / CELL), roundi(n.z / CELL), roundi(n.y / .5))): continue
			push(heap, [Vector2(n.x - b.x, n.z - b.z).length() + absf(n.y - b.y) * 12.0, n, p])
	return false

func push(heap: Array, item: Array) -> void:
	heap.append(item)
	var i := heap.size() - 1
	while i > 0:
		var up := (i - 1) / 2
		if heap[up][0] <= item[0]: break
		heap[i] = heap[up]; i = up
	heap[i] = item

func pop(heap: Array) -> Array:
	var top: Array = heap[0]; var last: Array = heap.pop_back()
	if heap.is_empty(): return top
	var i := 0
	while true:
		var c := i * 2 + 1
		if c >= heap.size(): break
		if c + 1 < heap.size() and heap[c + 1][0] < heap[c][0]: c += 1
		if heap[c][0] >= last[0]: break
		heap[i] = heap[c]; i = c
	heap[i] = last
	return top
