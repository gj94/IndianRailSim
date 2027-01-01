extends RefCounted
## A third line beside a double line, worked both ways and joined to the stations at its two ends (a line
## file with `parallel`, `tracks: 1` and `junctions`; docs/chennai/engine.md, "Three tracks"). Between those
## stations a train has two ways. The one along its own line comes first; the third is taken
## where a slower train on ahead would hold this one up before the next station with points, and
## only when the interlocking and the single line's rules would let it in at once. A railway without such a line
## is not touched: `any` is false.
const Frames := preload("res://sim/line_frames.gd")
const Policy := preload("res://sim/priority_dispatch.gd")
## What it must save: the turnouts at both ends cost about half a minute.
const WORTH := 90.0
## Below the choice of a platform (1000 in DispatchPlanner.candidates), above every length of route.
const GAIN := 500.0

## What the layout says of its lines, kept while its list of them is the same: [that list, the single-line sections that are such a
## third line, the tracks of crossovers between two pairs, the slots of the pairs beside another]. Finished before it is put here
## and never written afterwards: another railway may be asked on another thread (a forecast, a journey being loaded).
static var _kept := [null, {}, {}, {}]

static func _known(w) -> Array:
	var lines = w.scenery.get("lines")
	if lines == null: return [null, {}, {}, {}]
	var kept := _kept
	if is_same(lines, kept[0]): return kept
	var found := {}; var crossings := {}; var beside := {}
	for line: Dictionary in lines:
		for id: String in line.get("crossings", []): crossings[id] = true
		if not line.has("parallel") or line.get("junctions", []).size() < 2: continue
		if not line.get("codes", []).is_empty(): beside[int(line.slot)] = true
		for id: String in w.single_line_sections:
			if Frames.slot(float(w.graph.edges[id].chainage_start)) == int(line.slot): found[w.single_line_sections[id]] = true
	kept = [lines, found, crossings, beside]; _kept = kept
	return kept

## The single-line sections that are such a third line.
static func sections(w) -> Dictionary: return _known(w)[1]

static func any(w) -> bool:
	var kept := _known(w)
	return not kept[1].is_empty() or not kept[2].is_empty()

## Why this route is not for `t`: it leaves the train's pair over a crossover between two pairs
## although its next call is not on the other one, and another route there leads on without. Else "".
## Without this an express was put among the suburban trains whenever its own next block was taken.
static func strays(w, t: Train, option: Dictionary, options: Array, stop: Dictionary) -> String:
	var crossings: Dictionary = _known(w)[2]
	if not _crosses(crossings, option): return ""
	var last: String = option.edges[-1].edge
	if not w.graph.edges[last].has("chainage_start") or not w.graph.edges[stop.block].has("chainage_start"): return ""
	if Frames.slot(float(w.graph.edges[last].chainage_start)) == Frames.slot(float(w.graph.edges[stop.block].chainage_start)): return ""
	for other: Dictionary in options:
		if _crosses(crossings, other): continue
		var end: Dictionary = other.edges[-1]
		if w._leads(t, end.edge, end.dir, w.graph.entry_s(end.edge, end.dir), {block = stop.block, direction = stop.direction, s = stop.get("position_m", w.graph.edges[stop.block].length * .5)}): return "Keeps to its own pair of tracks"
	return ""

static func _crosses(crossings: Dictionary, option: Dictionary) -> bool:
	for part: Dictionary in option.edges:
		if crossings.has(part.edge): return true
	return false

## What is added to the cost of a route: -GAIN for the way over the third line where it saves WORTH or more.
static func cost(w, planner, t: Train, option: Dictionary) -> float:
	var third := sections(w)
	for part: Dictionary in option.edges:
		var section: String = w.single_line_sections.get(part.edge, "")
		if section.is_empty() or not third.has(section): continue
		return -GAIN if held_up(w, t, planner._exit_station(w, section, part.dir), part.dir) >= WORTH else 0.0
	return 0.0

## The slots of the pairs that run beside another double line (`parallel` with two tracks: Chennai's suburban pair).
static func _pairs(w) -> Dictionary: return _known(w)[3]

## `t` and `other` go on from here by different pairs side by side: the next call of one, and only of one, is on the pair
## beside the main one. Neither can catch the other there, so neither is held for the other (Tambaram: EMUs for the
## suburban pair stood up to 17 minutes for an express to Egmore, which went by the other pair).
static func other_pair(w, t: Train, other: Train, st: Dictionary) -> bool:
	var pairs := _pairs(w)
	if pairs.is_empty(): return false
	var a := _next_slot(w, t, st); var b := _next_slot(w, other, st)
	return a >= 0 and b >= 0 and a != b and (pairs.has(a) or pairs.has(b))

## The slot of the line the next call beyond `st` is on; -1 without one.
static func _next_slot(w, t: Train, st: Dictionary) -> int:
	if t.timetable == null: return -1
	for i in range(t.timetable.index, t.timetable.stops.size()):
		var stop: Dictionary = t.timetable.stops[i]
		if Frames.call_code(stop) == str(st.get("code", "")): continue
		var e: Dictionary = w.graph.edges.get(stop.block, {})
		return Frames.slot(float(e.chainage_start)) if e.has("chainage_start") else -1
	return -1

## Seconds `t` would lose behind the trains on ahead of it on its own line before it reaches `to`.
static func held_up(w, t: Train, to: Dictionary, dir: int) -> float:
	if to.is_empty() or t.path[0].dir != dir: return 0.0
	var mine := Policy.eta(w, t, to.s)
	if is_inf(mine): return 0.0
	var frames: Array = w.scenery.get("frames", [])
	var third := sections(w)
	var at := Policy.chainage(w, t)
	var end: float = Frames.seen(frames, to.s, at)
	var most := 0.0
	for o: Train in w.active_trains():
		if o == t or o.service_complete or o.path[0].dir != dir: continue
		if third.has(w.single_line_sections.get(o.path[0].edge, "")): continue
		var there: float = Frames.seen(frames, Policy.chainage(w, o), at)
		if (there - at) * dir <= 0.0 or (end - there) * dir <= 0.0: continue
		# Standing at a station with points it is passed there: this train goes first.
		var st := Policy.station(w, o.path[0].edge)
		if not st.is_empty() and not st.get("through_halt", false) and o.timetable != null and o.timetable.at_stop: continue
		most = maxf(most, Policy.eta(w, o, to.s) + o.length / maxf(5.0, o.max_speed * .5) + 60.0 - mine) if is_finite(Policy.eta(w, o, to.s)) else most
	return most
