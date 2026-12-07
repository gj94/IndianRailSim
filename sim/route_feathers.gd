extends RefCounted
## Junction route indicators ("feathers"): which way a set route diverges.
##
## Display only. Nothing here moves points, sets routes or changes aspects; it
## reads the route a signal has set and the track geometry.
##
## Indian Railways practice: a row of white lamps above the signal head, lit only
## when the signal is off and the route leaves the straight road at facing points.
## It stays dark for the straight road. The feather describes the first facing
## point along the route set to reverse (the turnout's diverging road), on the
## side the train turns to. When one signal reads over diverging points at
## different places to the same side, the nearest takes position 1 (45 degrees),
## the next position 2, then 3 (game convention: steeper with distance).
## Routes that share their first divergence share a feather; telling those apart
## (platform 2 or 3) is a theatre indicator's job, not the feather's.

const MAX_POSITION := 3
const SAMPLE_METRES := 40.0

## The feather a route from `sig_id` to `destination` would show when cleared:
## {} for the straight road, otherwise {side = "left"/"right", position = 1..3,
## switch = the diverging point, distance = metres from the signal to it}.
static func for_route(w, sig_id: String, destination: String) -> Dictionary:
	return _table(w, sig_id).get(destination, {})

## The feather lit now: only while the signal is off and its route diverges.
static func lit(w, sig_id: String) -> Dictionary:
	if not w.signals.has(sig_id):return {}
	var sig: Dictionary = w.signals[sig_id]
	if sig.route.is_empty() or sig.destination == "":return {}
	if w.aspect(sig_id) == RailWorld.Aspect.RED:return {}
	return for_route(w, sig_id, sig.destination)

## The feather arms a signal needs, built once: [{side, position}], none for a
## signal whose routes all keep to the straight road.
static func arms(w, sig_id: String) -> Array:
	var out := []
	for f in _table(w, sig_id).values():
		if f.is_empty():continue
		var arm := {side = f.side, position = f.position}
		if not arm in out:out.append(arm)
	return out

## Every route of one signal mapped to its feather (straight roads included as {}).
static func _table(w, sig_id: String) -> Dictionary:
	var cache: Dictionary = w._feather_cache
	if cache.has(sig_id):return cache[sig_id]
	var table := {}
	var by_side := {left = [], right = []}
	for option in w.route_options(sig_id):
		var first := _first_divergence(w, sig_id, option.edges)
		table[option.destination] = first
		if not first.is_empty() and not by_side[first.side].any(func(d):return d.switch == first.switch):
			by_side[first.side].append(first)
	for side in by_side:
		var points: Array = by_side[side]
		points.sort_custom(func(a,b):return a.distance < b.distance or (a.distance == b.distance and a.switch < b.switch))
		var rank := {}
		for i in points.size():rank[points[i].switch] = mini(i + 1, MAX_POSITION)
		for destination in table:
			var f: Dictionary = table[destination]
			if not f.is_empty() and f.side == side:f.position = rank[f.switch]
	# Only geographic layouts keep a fixed topology (the route options cache too).
	if w.scenery.get("geographic", false):cache[sig_id] = table
	return table

static func _first_divergence(w, sig_id: String, edges: Array) -> Dictionary:
	var g: TrackGraph = w.graph
	var sig: Dictionary = w.signals[sig_id]
	# Metres from the signal to the end of its own road, then each road after.
	var distance: float = absf(g.exit_s(sig.edge, sig.dir) - float(sig.s))
	for entry in edges:
		var sw_id: String = entry.switch
		if sw_id != "":
			var sw: Dictionary = g.switches[sw_id]
			# Facing: the train arrives on the trunk and leaves on a branch.
			if entry.edge != sw.trunk and entry.edge == sw.reverse:
				return {side = side_of(g, sw_id), position = 1, switch = sw_id, distance = distance}
		distance += float(g.edges[entry.edge].length)
	return {}

## Which side the reverse road leaves the normal road on, for a train running
## from the trunk through the point: "left" or "right" (plan view, +Y up).
static func side_of(g: TrackGraph, sw_id: String) -> String:
	var sw: Dictionary = g.switches[sw_id]
	var rev := _branch_sample(g, sw_id, sw.reverse)
	var nor := _branch_sample(g, sw_id, sw.normal)
	var heading: Vector3 = (rev.far - rev.near) + (nor.far - nor.near)
	heading.y = 0.0
	var left := Vector3.UP.cross(heading.normalized())
	var apart: Vector3 = rev.far - nor.far
	apart.y = 0.0
	return "left" if apart.dot(left) > 0.0 else "right"

static func _branch_sample(g: TrackGraph, node: String, edge_id: String) -> Dictionary:
	var e: Dictionary = g.edges[edge_id]
	var dir := 1 if e.a == node else -1
	var start := g.entry_s(edge_id, dir)
	var reach := minf(SAMPLE_METRES, float(e.length))
	return {near = g.position(edge_id, start), far = g.position(edge_id, start + dir * reach)}
