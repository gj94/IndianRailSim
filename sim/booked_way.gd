extends RefCounted
## Where a train's booked way leads: the stations and single lines between it and its last
## call, by the track itself (26 December 2026, docs/whole-map/dispatch.md).
##
## The dispatcher's older rules ask who is coming here from positions on one axis
## (line_frames.gd) and the direction of running. On a railway of one line that is the same
## thing. Where lines join, and all the more where they form a ring, a train on another line
## stands somewhere on that axis too, running one way or the other: a local waited 12 min on the
## Pollachi line for a Vande Bharat between Thrissur and Ernakulam. So a rule that makes a train
## wait for another asks here as well: does its way lead through this station, over this line?
##
## The way from one call to the next is the shortest over the track; it depends on the layout
## alone and is kept for each pair of calls, and joined for each train until its next call
## changes. Before its first call it begins where the train is, and is joined anew on each
## stretch of track: else a railway loaded from a save has another way than the one that ran on.
const Reversal := preload("res://sim/reversal.gd")
const Frames := preload("res://sim/line_frames.gd")

var _names: Array = [] # by place number: a station's code, or [a single line]
var _numbers := {} # edge -> place number
var _layout := ""
var _core := 0
var _legs := {}
var _trains := {}

## t's way from its last call on leads through (or to) the station.
func comes_to(w, t: Train, code: String) -> bool:
	return _of(w, t).stations.has(code)

## The direction (+1, -1) in which t's way runs over a single line, 0 when it does not.
func over(w, t: Train, section: String) -> int:
	return _of(w, t).lines.get(section, 0)

func _of(w, t: Train) -> Dictionary:
	var tt = t.timetable
	if tt == null or tt.stops.is_empty() or t.path.is_empty(): return _NOWHERE
	var first: int = mini(tt.index + (1 if tt.at_stop else 0), tt.stops.size() - 1)
	var next: Dictionary = tt.stops[first]
	var kept = _trains.get(t.id)
	if kept != null and is_same(kept.table, tt) and kept.first == first and kept.count == tt.stops.size() and kept.road == next.block and kept.sense == int(next.direction) and (first > 0 or kept.on == t.path[0].edge): return kept
	var way := {table = tt, first = first, count = tt.stops.size(), road = next.block, sense = int(next.direction), on = t.path[0].edge, stations = {}, lines = {}}
	for i in range(first, tt.stops.size()):
		var from: Dictionary = {block = t.path[0].edge, direction = int(t.path[0].dir)}
		if i > 0: from = Reversal.leaving(tt.stops[i - 1])
		var leg := _leg(w, str(from.block), int(from.direction), tt.stops[i])
		way.stations.merge(leg.stations)
		way.lines.merge(leg.lines)
	if _trains.size() > 1024: _trains.clear()
	_trains[t.id] = way
	return way

const _NOWHERE := {stations = {}, lines = {}}

## The stations and single lines on the way from a road run in a direction to a stop.
func _leg(w, edge: String, dir: int, stop: Dictionary) -> Dictionary:
	_number(w)
	var key := "%s|%d|%s|%d" % [edge, dir, stop.block, int(stop.direction)]
	var kept = _legs.get(key)
	if kept != null: return kept
	var leg := {stations = {}, lines = {}}
	for place: int in _on_way(w, edge, dir, stop):
		var name = _names[place >> 1]
		if name is String: leg.stations[name] = true
		elif not leg.lines.has(name[0]): leg.lines[name[0]] = 1 if place & 1 else -1
	_legs[key] = leg
	return leg

func _number(w) -> void:
	var layout := "%d|%d|%d" % [w.get_instance_id(), w.graph.edges.size(), w.single_line_sections.size()]
	if layout != _layout:
		_layout = layout; _core = 0
		_names.clear(); _numbers.clear(); _legs.clear(); _trains.clear()
		var known := {}
		var roads := {}
		for st: Dictionary in w.stations:
			for road: String in st.platform_tracks: roads[road] = st.code
		for edge: String in w.graph.edges:
			var section: String = w.single_line_sections.get(edge, "")
			var code: String = roads.get(edge, "") if section.is_empty() else ""
			if section.is_empty() and code.is_empty(): continue
			var name := "line|" + section if not section.is_empty() else code
			if not known.has(name):
				known[name] = _names.size()
				_names.append([section] if not section.is_empty() else code)
			_numbers[edge] = known[name]
	if w._core == null or w._core.get_instance_id() == _core or not w._mirror_fits() or not _native(): return
	_core = w._core.get_instance_id()
	var places := PackedInt32Array()
	for edge: String in w.graph.edges: places.append(_numbers.get(edge, -1))
	w._core.set_places(places)

static var _has := -1
static func _native() -> bool:
	if _has < 0: _has = int(ClassDB.class_has_method(&"RailTrack", &"places_on_way"))
	return _has == 1

## The mirror's answer, or the same walk here (tests, before the mirror is made).
func _on_way(w, edge: String, dir: int, stop: Dictionary) -> PackedInt32Array:
	if _core != 0 and w._core != null and w._core.get_instance_id() == _core and w._mirror_fits():
		return w._core.places_on_way(edge, dir, stop.block, int(stop.direction))
	return walked(w, edge, dir, stop)

func walked(w, edge: String, dir: int, stop: Dictionary) -> PackedInt32Array:
	_number(w)
	var result := PackedInt32Array()
	var goal := {block = str(stop.block), direction = int(stop.direction), s = w.graph.entry_s(stop.block, int(stop.direction))}
	var distances := preload("res://sim/route_distances.gd").new(w.graph)
	distances.current_cache()
	var ways: Dictionary = distances._solve(goal)
	var at := {edge = edge, dir = dir}
	var last := -1
	if not ways.has("%s|%d" % [edge, dir]): return result
	for _i in w.graph.edges.size() * 2:
		var place: int = _numbers.get(at.edge, -1) * 2 + (1 if at.dir > 0 else 0)
		if place >= 0 and place != last:
			last = place; result.append(place)
		if at.edge == goal.block and at.dir == goal.direction: break
		var best := {}
		var least := INF
		for on: Dictionary in _exits(w, at.edge, at.dir):
			var way: float = ways.get("%s|%d" % [on.edge, on.dir], INF)
			if way < least: least = way; best = on
		if best.is_empty(): break
		at = best
	return result

static func _exits(w, edge: String, dir: int) -> Array:
	var node: String = w.graph.exit_node(edge, dir)
	var others: Array = w.graph.nodes[node].edges
	if w.graph.switches.has(node):
		var sw: Dictionary = w.graph.switches[node]
		others = [sw.normal, sw.reverse] if edge == sw.trunk else [sw.trunk]
	var found := []
	for other: String in others:
		if other == edge: continue
		var travel := 1 if w.graph.edges[other].a == node else -1
		if w.graph.allows(other, travel): found.append({edge = other, dir = travel})
	return found
