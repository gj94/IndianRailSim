extends RefCounted
## Reverse shortest paths over directed track states. Topology, never point state,
## determines reachability; interlocking still determines permission to move.
var graph: TrackGraph
var incoming := {}
var cache := {}
var revision := ""
## RailWorld's native track mirror (tools/native/railcore), when it has one.
## While `mirror_live` a new stop is solved natively and cached as a packed
## array of distances by state; the result equals _solve's dictionary.
var mirror: RefCounted
var mirror_live := false

func _init(g: TrackGraph) -> void:
	graph = g

func _key(edge: String, direction: int) -> String:
	return edge + "|" + str(direction)

## Perf (exact): the graph sizes `revision` was last made from. Only
## current_cache() writes `revision`, so the same sizes give the same text and
## formatting it again on every call is skipped.
var _nodes := -1
var _edges := -1
var _switches := -1
## Perf (exact): cache keys already formatted, by block, direction and marker (a
## pure function of the three). A zero or non-finite marker is formatted every
## time: as a float key 0.0 and -0.0 are the same, as text they are not.
var _targets := {}

## The cache as distance() finds it, after its version check. RailWorld's
## native driver (RailTrack.drive_tail) looks stops up and adds them there with
## the same keys and eviction, so both keep one history.
func current_cache() -> Dictionary:
	var nodes := graph.nodes.size(); var edges := graph.edges.size(); var switches := graph.switches.size()
	if nodes == _nodes and edges == _edges and switches == _switches:return cache
	_nodes = nodes; _edges = edges; _switches = switches
	var version := "%d:%d:%d" % [nodes,edges,switches]
	if version != revision:
		revision = version
		_index()
		cache.clear();_ways.clear();_tracks.clear()
	return cache

## "%s|%d|%.6f" % [stop.block, stop.direction, stop.s].
func _target(stop: Dictionary) -> String:
	var s = stop.s
	if s == 0.0 or not is_finite(s):return "%s|%d|%.6f" % [stop.block,stop.direction,s]
	var by_block = _targets.get(stop.block)
	if by_block == null:
		by_block = {}
		_targets[stop.block] = by_block
	var by_direction = by_block.get(stop.direction)
	if by_direction == null:
		by_direction = {}
		by_block[stop.direction] = by_direction
	var target = by_direction.get(s)
	if target == null:
		target = "%s|%d|%.6f" % [stop.block,stop.direction,s]
		by_direction[s] = target
	return target

func distance(edge: String, direction: int, from_s: float, stop: Dictionary) -> float:
	current_cache()
	if edge == stop.block and direction == stop.direction:
		var ahead: float = (stop.s-from_s)*direction
		return maxf(0.0,ahead) if ahead >= -1.1 else INF
	var target := _target(stop)
	if not cache.has(target):
		if cache.size() >= 96: cache.clear()
		var solved=_solve_native(stop) if mirror_live and mirror!=null else null
		cache[target] = solved if solved!=null else _solve(stop)
	var entry_distance: float
	var kept=cache[target]
	if kept is PackedFloat64Array and kept.size()==1:
		# Asked before only whether it can be reached (reaches): solve it now, from
		# where the stop stood then, as that question used to.
		var first: Dictionary={block=stop.block,direction=stop.direction,s=kept[0]}
		var solved=_solve_native(first) if mirror_live and mirror!=null else null
		kept=solved if solved!=null else _solve(first)
		cache[target]=kept
	if kept is PackedFloat64Array:entry_distance=mirror.solved_entry(kept,edge,direction)
	else:entry_distance=kept.get(_key(edge,direction),INF)
	return entry_distance - absf(from_s-graph.entry_s(edge,direction))

## How much longer than the track between two places (turning round allowed) a way may be
## and still be a way to go there. The lines form rings, and on a ring every station can be
## reached from everywhere, one way or the other: at Nagercoil Jn a train for Tovalai, 9.7 km
## on, "could reach its next call" by Thiruvananthapuram, Shoranur, Pollachi and Madurai too,
## and was sent round (565 km, 388 min late, 24 December 2026). A way that is this much longer
## is a journey round the map, not a road for a train: driving it takes about as long as the longest
## wait anywhere is allowed to be (half an hour at 80 to 100 km/h), so waiting for the
## right way is never worse. On this map nothing lies near it: of 1,046 legs booked from call to
## call none is more than 4 km longer than the track, and at every station on the way every
## road out that leads round is at least 105 km longer (docs/whole-map/dispatch.md).
const WAY_ROUND := 45000.0

## Whether the stop is ahead by a way that is not round the map (WAY_ROUND). Topology only.
##
## Perf (26 Dec 2026): most questions of the dispatcher are only that, one for each road of
## a station, and each needed the distances of the whole map to a marker placed for the
## train's own length. The answer does not depend on where on its block the stop is, so
## the mirror finds it once for each block and direction. The cache is left as distance() would leave it
## (the same keys, the same emptying, the same stop first at a key): in place of the
## distances the stop's own position, solved if they are ever wanted.
func reaches(edge: String, direction: int, from_s: float, stop: Dictionary) -> bool:
	if edge == stop.block and direction == stop.direction:
		return (stop.s-from_s)*direction >= -1.1
	if not mirror_live or mirror == null or RailWorld.verify_native or not mirror.knows_edge(stop.block):
		if not is_finite(distance(edge,direction,from_s,stop)):return false
		return _kind(edge,direction,stop) == 1
	current_cache()
	var target := _target(stop)
	if not cache.has(target):
		if cache.size() >= 96: cache.clear()
		cache[target] = PackedFloat64Array([stop.s])
	return _kind(edge,direction,stop) == 1

## Whether the stop can be reached, but only by a way round the map.
func only_round(edge: String, direction: int, stop: Dictionary) -> bool:
	if edge == stop.block and direction == stop.direction:return false
	current_cache()
	return _kind(edge,direction,stop) == 2

## 0 no way, 1 a way, 2 only a way round (RailTrack.way_kind).
func _kind(edge: String, direction: int, stop: Dictionary) -> int:
	if mirror_live and mirror != null and _native_kinds() and mirror.knows_edge(stop.block):
		var kind: int = mirror.way_kind(edge,direction,stop.block,stop.direction,WAY_ROUND)
		if RailWorld.verify_native and kind != _script_kind(edge,direction,stop):
			RailWorld.native_mismatches+=1
			push_error("Native way kind differs from the script for %s from %s" % [stop.block,edge])
		return kind
	return _script_kind(edge,direction,stop)

## A library built before 26 December 2026 evening does not have it.
static var _has_kinds := -1
static func _native_kinds() -> bool:
	if _has_kinds < 0:_has_kinds = int(ClassDB.class_has_method(&"RailTrack",&"way_kind"))
	return _has_kinds == 1

## The script's: the ways to each block and direction from its entry, and the plain track
## to it from every node, both kept while the layout stays the same (current_cache).
var _ways := {}
var _tracks := {}
func _script_kind(edge: String, direction: int, stop: Dictionary) -> int:
	var target := _key(stop.block,stop.direction)
	if not _ways.has(target):
		_ways[target] = _solve({block=stop.block,direction=stop.direction,s=graph.entry_s(stop.block,stop.direction)})
	var way: float = _ways[target].get(_key(edge,direction),INF)
	if is_inf(way):return 0
	if way <= WAY_ROUND:return 1
	if not _tracks.has(stop.block):_tracks[stop.block] = _track_to(stop.block)
	return 2 if way > _tracks[stop.block].get(graph.entry_node(edge,direction),INF)+WAY_ROUND else 1

## Metres of track from every node to the nearer end of a block, whatever way it is run.
func _track_to(block: String) -> Dictionary:
	var road: Dictionary = graph.edges[block]
	var metres := {road.a:0.0,road.b:0.0}
	var heap: Array = [[0.0,road.a],[0.0,road.b]]
	while not heap.is_empty():
		var best: Array = _pop(heap)
		if best[0] > metres[best[1]]: continue
		for id: String in graph.nodes[best[1]].edges:
			var e: Dictionary = graph.edges[id]
			var other: String = e.b if e.a == best[1] else e.a
			var candidate: float = best[0]+e.length
			if candidate < metres.get(other,INF):
				metres[other] = candidate
				_push(heap,[candidate,other])
	return metres

## The native solve, or null when the mirror does not know the block.
func _solve_native(stop: Dictionary):
	var solved: PackedFloat64Array=mirror.solve_stop(stop.block,stop.direction,stop.s)
	if solved.is_empty():return null
	if RailWorld.verify_native:
		var scripted:=_solve(stop);var reached:=0
		for value in solved:reached+=int(not is_inf(value))
		var same:=reached==scripted.size()
		for key: String in scripted:
			if mirror.solved_entry(solved,key.get_slice("|",0),int(key.get_slice("|",1)))!=scripted[key]:same=false
		if not same:
			RailWorld.native_mismatches+=1
			if RailWorld.native_mismatches<=20:push_error("Native stop distances differ from the script for "+str(stop.block))
	return solved

func _index() -> void:
	incoming.clear()
	for id in graph.edges:
		for direction in [-1,1]:
			if not graph.allows(id,direction): continue
			var node := graph.exit_node(id,direction)
			var exits: Array = graph.nodes[node].edges.duplicate()
			if graph.switches.has(node):
				var sw: Dictionary = graph.switches[node]
				exits = [sw.normal,sw.reverse] if id == sw.trunk else [sw.trunk]
			for other in exits:
				if other == id: continue
				var travel := 1 if graph.edges[other].a == node else -1
				if not graph.allows(other,travel): continue
				var key := _key(other,travel)
				if not incoming.has(key): incoming[key] = []
				incoming[key].append([_key(id,direction),graph.edges[id].length])

func _solve(stop: Dictionary) -> Dictionary:
	var target := _key(stop.block,stop.direction)
	var initial: float = absf(stop.s-graph.entry_s(stop.block,stop.direction))
	var distances := {target:initial}
	var heap: Array = [[initial,target]]
	while not heap.is_empty():
		var best: Array = _pop(heap)
		if best[0] > distances[best[1]]: continue
		for previous in incoming.get(best[1],[]):
			var candidate: float = best[0]+previous[1]
			if candidate < distances.get(previous[0],INF):
				distances[previous[0]] = candidate
				_push(heap,[candidate,previous[0]])
	return distances

func _push(heap: Array, value: Array) -> void:
	heap.append(value)
	var i := heap.size()-1
	while i > 0:
		var parent := (i-1)/2
		if heap[parent][0] <= value[0]: break
		heap[i] = heap[parent]
		i = parent
	heap[i] = value

func _pop(heap: Array) -> Array:
	var result: Array = heap[0]
	var tail: Array = heap.pop_back()
	if heap.is_empty(): return result
	var i := 0
	while i*2+1 < heap.size():
		var child := i*2+1
		if child+1 < heap.size() and heap[child+1][0] < heap[child][0]: child += 1
		if tail[0] <= heap[child][0]: break
		heap[i] = heap[child]
		i = child
	heap[i] = tail
	return result
