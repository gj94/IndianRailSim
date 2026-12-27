extends RefCounted
## What the short drives need to know of the map (docs/disruptions/drives.md): the stations with
## their heights, the sections between them with their tracks, and the long bridges. Read from
## the installed layout, never from a list of places, so a new line is known as soon as it is
## built. Plain values: nothing here needs a railway to be running.
##
## {stations: {code: {name, s, height, place}}, links: {code: [{to, tracks, metres, line}]},
##  bridges: [{from, to}]}   (s, from, to: metres on the line's own axis)
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const Frames := preload("res://sim/line_frames.gd")
## A section ends at the edge of each station's yard: the two half yards it leaves out.
const YARDS := 1000.0

static func installed() -> Dictionary:
	var merged := Kerala.merged()
	var bridges: Array = merged.get("bridges", []).duplicate()
	var own = JSON.parse_string(FileAccess.get_file_as_string(Kerala.ROOT + "structures.json"))
	if own is Dictionary: bridges.append_array(own.get("bridges", []))
	return from(merged.route.stations, merged.route.sections, bridges)

static func from(stations: Array, sections: Array, bridges: Array) -> Dictionary:
	var map := {stations = {}, links = {}, bridges = []}
	for st: Dictionary in stations:
		map.stations[st.code] = {name = str(st.name), s = float(st.s), height = float(st.get("height", 0.0)), place = _place(st)}
		map.links[st.code] = []
	for section: Dictionary in sections:
		if not map.stations.has(section.a) or not map.stations.has(section.b): continue
		# One track of a pair that parts (a "one way" single) meets nobody: it counts as double.
		var tracks := 2 if int(section.get("one_way", 0)) != 0 else int(section.tracks)
		var metres := absf(float(section.end) - float(section.start)) + YARDS
		var line := str(section.get("line", ""))
		if line.is_empty() and float(section.start) < 0.0: line = "north"
		for ends in [[section.a, section.b], [section.b, section.a]]:
			map.links[ends[0]].append({to = ends[1], tracks = tracks, metres = metres, line = line})
	for bridge: Dictionary in bridges:
		map.bridges.append({from = float(bridge.start), to = float(bridge.end)})
	return map

## Where it is on the ground, x east and z south (the weather's frame).
static func _place(st: Dictionary) -> Vector2:
	var point = st.get("point")
	return Vector2(float(point[0]), float(point[1])) if point is Array and point.size() > 1 else Vector2.INF

static func code_of(map: Dictionary, name: String) -> String:
	if not map.has("codes"):
		map.codes = {}
		for code: String in map.stations:
			if not map.codes.has(map.stations[code].name): map.codes[map.stations[code].name] = code
	return map.codes.get(name, "")

## The stations a train passes from `a` to `b` when it covers `metres`: the shortest way, or []
## when that is not the way the timetable measures (a ring, a line not in the map).
static func way(map: Dictionary, a: String, b: String, metres: float) -> Array:
	if not map.links.has(a) or not map.links.has(b): return []
	var known: Dictionary = map.get_or_add("ways", {})
	var key := "%s %s %d" % [a, b, roundi(metres / 500.0)]
	if known.has(key): return known[key]
	var reached := {}; reached[a] = 0.0
	var before := {}; var open := {}; open[a] = 0.0
	while not open.is_empty():
		var here := ""
		for code: String in open:
			if here.is_empty() or open[code] < open[here]: here = code
		open.erase(here)
		if here == b: break
		if reached[here] > metres * 1.3 + 5000.0: continue
		for link: Dictionary in map.links[here]:
			var there: float = reached[here] + link.metres
			if there < reached.get(link.to, INF): reached[link.to] = there; before[link.to] = here; open[link.to] = there
	var found := []
	if reached.has(b) and absf(reached[b] - metres) < 3000.0 + metres * .1:
		var code := b
		while code != a: found.push_front(code); code = before[code]
		found.push_front(a)
	known[key] = found
	return found

static func link(map: Dictionary, a: String, b: String) -> Dictionary:
	for l: Dictionary in map.links.get(a, []):
		if l.to == b: return l
	return {}

## The lines that meet at a station: the stations next to it.
static func ways_out(map: Dictionary, code: String) -> int:
	var next := {}
	for l: Dictionary in map.links.get(code, []): next[l.to] = true
	return next.size()

## Bridges between two neighbours, longest first: [metres].
static func bridges_between(map: Dictionary, a: String, b: String) -> Array:
	var from: float = map.stations[a].s; var to: float = map.stations[b].s
	if Frames.slot(from) != Frames.slot(to): return []
	var found := []
	for bridge: Dictionary in map.bridges:
		if bridge.from >= minf(from, to) and bridge.to <= maxf(from, to): found.append(bridge.to - bridge.from)
	found.sort(); found.reverse()
	return found
