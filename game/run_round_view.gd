extends RefCounted
## A locomotive running round its rake, drawn (docs/reversing.md, "Rendering of a
## run-round"). The simulation reverses a hauled train at its call in one step: the path
## turns, the head is now at the old tail, the leading cab is kept (the locomotive "has
## run round") and the call's dwell holds the train for the run-round time. Nothing moves
## a locomotive over the next road; this plan is what the view draws in that time:
##
##   uncouple (the rake stands where it came in) -> the locomotive runs on, clear of the
##   points ahead -> reverses over a crossover onto another road, back past the whole
##   rake -> crosses back behind it -> sets back onto the old tail end and couples ->
##   the train eases back the locomotive's length, to where the simulation has it.
##
## Found here on the track graph (any setting of the points, either way along a road, as
## shunting moves are made); no road is reserved and other trains are not stopped. A
## road with another train on it is used only when there is no other way round.
## Positions are the view's: relative to its coordinate origin.

## Metres the locomotive's leading end runs past a node before it may reverse: its own
## length and the clearance of the points behind it.
const CLEAR_BEYOND := 14.0
const MOST_REVERSALS := 3
const SEARCH_REACH := 6000.0      # metres of shunting, at most
const SEARCH_STEPS := 6000
## Speeds (m/s): a light engine on station roads, coupling and the set-back after it.
const RUN_SPEED := 4.2            # 15 km/h
const ACCELERATION := .22
const COUPLE_SPEED := .7
const UNCOUPLE := 90.0            # s: the guard and shunter uncouple, the driver walks over
const CHANGE_CAB := 30.0          # s: at each reversal
const COUPLED := 75.0             # s: couple, hoses on, before the set-back
const SETTLE := 30.0              # s: after the set-back (brake continuity test follows)

var legs: Array = []              # each: {segs: [{edge, dir, from_s, to_s, u0, len}], length}
var loco_length := 20.0
var setback := 20.0               # the coach block's start from the head: the locomotive's place
var times: Array = []             # [{kind, begin, end, leg, u_from, u_to}]
var duration := 0.0
var graph: TrackGraph

## Plans the run-round of `t` (just turned: its head at the old tail). `loco_length`:
## the locomotive's body; `setback`: where the coaches begin behind it (its length
## with the front buffer overhang); `available`: seconds the call allows. `blocked`:
## edge ids with another train on them. Null when there is no way round.
static func plan(g: TrackGraph, t: Train, loco_length: float, setback: float, available: float, blocked: Dictionary = {}) -> RefCounted:
	var p = new()
	p.graph = g
	p.loco_length = loco_length
	p.setback = setback
	if not p._search(t, blocked):return null
	p._timeline(available)
	return p

# ---- the way round ----

## The train's own path as chain segments from distance `a` to `b` behind its head
## (b > a), in the direction of increasing distance (the old direction of travel).
static func path_segments(g: TrackGraph, t: Train, a: float, b: float) -> Array:
	var out := []
	var x := 0.0
	for i in t.path.size():
		var seg: Dictionary = t.path[i]
		var from_s: float = t.head_s if i == 0 else g.exit_s(seg.edge, seg.dir)
		var avail: float = absf(from_s - g.entry_s(seg.edge, seg.dir))
		var lo := maxf(a, x)
		var hi := minf(b, x + avail)
		if hi > lo + .001:
			out.append({edge = seg.edge, dir = -int(seg.dir), from_s = from_s - seg.dir * (lo - x), to_s = from_s - seg.dir * (hi - x)})
		x += avail
		if x >= b:break
	return out

## The edges a vehicle can take through `node` coming off `edge`, whatever the points
## are set to: a switch's trunk to either leg and a leg to the trunk; through a plain
## node (or a diamond) the edge that runs on most nearly straight.
func _onward(edge: String, node: String) -> Array:
	if graph.switches.has(node):
		var sw: Dictionary = graph.switches[node]
		if edge == sw.trunk:return [sw.normal, sw.reverse]
		if edge == sw.normal or edge == sw.reverse:return [sw.trunk]
		return []
	var others: Array = graph.nodes[node].edges.filter(func(e): return e != edge)
	if others.size() <= 1:return others
	var way := _leaving(edge, node)
	var best := ""; var straightest := -2.0
	for e: String in others:
		var on: float = _leaving(e, node).dot(-way)
		if on > straightest:straightest = on; best = e
	return [best]

## Unit direction along `edge` away from `node`.
func _leaving(edge: String, node: String) -> Vector3:
	var e: Dictionary = graph.edges[edge]
	var dir := 1 if e.a == node else -1
	var s: float = graph.entry_s(edge, dir)
	return graph.tangent(edge, clampf(s + dir * .5, 0.0, e.length), dir)

func _search(t: Train, blocked: Dictionary) -> bool:
	var length: float = t.length
	# The rake: every edge of the path except where the locomotive stood (the old head end).
	var rake := {}
	for seg in path_segments(graph, t, 0.0, length - setback):rake[seg.edge] = true
	var start_segs := path_segments(graph, t, length - setback, length)
	if start_segs.is_empty():return false
	var start: Dictionary = start_segs[-1]               # where the old head stands, facing on
	var goal_edge: String = t.path[0].edge
	var goal_dir: int = -int(t.path[0].dir)              # coming back onto the rake
	# Dijkstra over (edge, dir, reversals): the leading end enters `edge` moving `dir`.
	var best := {}
	var open: Array = []
	var first_run: float = absf(graph.exit_s(start.edge, start.dir) - float(start.to_s))
	for nxt in _onward(start.edge, graph.exit_node(start.edge, start.dir)):
		_push(open, best, {edge = nxt, dir = _dir_from(nxt, graph.exit_node(start.edge, start.dir)), k = 0, cost = first_run, back = null, rev = false})
	var steps := 0
	while not open.is_empty() and steps < SEARCH_STEPS:
		steps += 1
		var here: Dictionary = open.pop_front()
		if here.cost > SEARCH_REACH:break
		var key := "%s|%d|%d" % [here.edge, here.dir, here.k]
		if best.get(key, INF) < here.cost - .001:continue
		var e: Dictionary = graph.edges[here.edge]
		if here.edge == goal_edge and here.dir == goal_dir and here.k >= 1:
			return _build(t, start_segs, here)
		var penalty := 4000.0 if blocked.has(here.edge) else 0.0
		if rake.has(here.edge):continue
		# On along the edge and through its far node.
		var node := graph.exit_node(here.edge, here.dir)
		for nxt in _onward(here.edge, node):
			_push(open, best, {edge = nxt, dir = _dir_from(nxt, node), k = here.k, cost = here.cost + e.length + penalty, back = here, rev = false})
		# Or stop clear of the node behind and go back the other way.
		if here.k < MOST_REVERSALS and e.length >= loco_length + CLEAR_BEYOND:
			var reach := loco_length + CLEAR_BEYOND
			var entry := graph.entry_node(here.edge, here.dir)
			for nxt in _onward(here.edge, entry):
				_push(open, best, {edge = nxt, dir = _dir_from(nxt, entry), k = here.k + 1, cost = here.cost + reach * 2.0 + 60.0 + penalty, back = here, rev = true, reach = reach})
	return false

func _dir_from(edge: String, node: String) -> int:
	return 1 if graph.edges[edge].a == node else -1

static func _push(open: Array, best: Dictionary, item: Dictionary) -> void:
	var key := "%s|%d|%d" % [item.edge, item.dir, item.k]
	if best.get(key, INF) <= item.cost:return
	best[key] = item.cost
	var at := open.bsearch_custom(item, func(a, b): return a.cost < b.cost)
	open.insert(at, item)

## The legs from the found chain of states.
func _build(t: Train, start_segs: Array, goal: Dictionary) -> bool:
	var chain := []
	var item = goal
	while item != null:
		chain.push_front(item)
		item = item.back
	# Leg 1 begins with the locomotive where it stood, its trailing end loco_length back.
	var leg: Array = start_segs.duplicate(true)
	leg.append({edge = start_segs[-1].edge, dir = start_segs[-1].dir, from_s = start_segs[-1].to_s, to_s = graph.exit_s(start_segs[-1].edge, start_segs[-1].dir)})
	for i in chain.size():
		var state: Dictionary = chain[i]
		var last := i == chain.size() - 1
		var next_rev: bool = not last and chain[i + 1].rev
		if last:
			# Onto the head edge, up to the rake, and on by the set-back.
			var head_s: float = t.head_s
			leg.append({edge = state.edge, dir = state.dir, from_s = graph.entry_s(state.edge, state.dir), to_s = head_s})
			leg.append_array(path_segments(graph, t, 0.0, setback))
			legs.append(_finish(leg))
		elif next_rev:
			# In to the reversing point, then the next leg starts from there, the other way.
			var reach: float = chain[i + 1].reach
			var stop: float = graph.entry_s(state.edge, state.dir) + state.dir * reach
			leg.append({edge = state.edge, dir = state.dir, from_s = graph.entry_s(state.edge, state.dir), to_s = stop})
			legs.append(_finish(leg))
			leg = [{edge = state.edge, dir = -int(state.dir), from_s = stop, to_s = graph.entry_s(state.edge, state.dir)}]
		else:
			leg.append({edge = state.edge, dir = state.dir, from_s = graph.entry_s(state.edge, state.dir), to_s = graph.exit_s(state.edge, state.dir)})
	return not legs.is_empty()

func _finish(segs: Array) -> Dictionary:
	var u := 0.0
	var out := []
	for seg: Dictionary in segs:
		var span := absf(float(seg.to_s) - float(seg.from_s))
		if span < .001:continue
		var kept := seg.duplicate()
		kept.u0 = u; kept.len = span
		out.append(kept)
		u += span
	return {segs = out, length = u}

# ---- when ----

func _timeline(available: float) -> void:
	var fixed := UNCOUPLE + CHANGE_CAB * (legs.size() - 1) + COUPLED + SETTLE + setback / COUPLE_SPEED
	# A long way round in a short turn: run faster (never above 30 km/h), so it is done a
	# minute before the turn's time is up.
	var speed := RUN_SPEED
	while speed < 8.3:
		var running := 0.0
		for i in legs.size():running += _run_time(legs[i].length - loco_length - (setback if i == legs.size() - 1 else 0.0), speed)
		if fixed + running <= available - 60.0:break
		speed += .4
	var clock := UNCOUPLE
	times.clear()
	times.append({kind = "stand", begin = 0.0, end = UNCOUPLE, leg = 0, u_from = loco_length, u_to = loco_length})
	for i in legs.size():
		var last := i == legs.size() - 1
		var u_to: float = legs[i].length - (setback if last else 0.0)
		var run := _run_time(u_to - loco_length, speed)
		times.append({kind = "run", begin = clock, end = clock + run, leg = i, u_from = loco_length, u_to = u_to, speed = speed})
		clock += run
		if not last:
			times.append({kind = "stand", begin = clock, end = clock + CHANGE_CAB, leg = i + 1, u_from = loco_length, u_to = loco_length})
			clock += CHANGE_CAB
		else:
			times.append({kind = "coupled", begin = clock, end = clock + COUPLED, leg = i, u_from = u_to, u_to = u_to})
			clock += COUPLED
			var back := setback / COUPLE_SPEED
			times.append({kind = "setback", begin = clock, end = clock + back, leg = i, u_from = u_to, u_to = legs[i].length})
			clock += back
	duration = clock + SETTLE

static func _run_time(distance: float, speed: float) -> float:
	var ramp := speed / ACCELERATION
	if distance < speed * ramp:return 2.0 * sqrt(maxf(0.0, distance) / ACCELERATION)
	return distance / speed + ramp

## Distance covered after `t` seconds of a run of `distance` taking `total` (eased in and out).
static func _covered(t: float, total: float, distance: float, speed: float) -> float:
	if total <= 0.0:return distance
	var ramp := minf(speed / ACCELERATION, total * .5)
	var top := ACCELERATION * ramp
	if t <= ramp:return .5 * ACCELERATION * t * t
	if t >= total - ramp:
		var left := total - t
		return distance - .5 * ACCELERATION * left * left
	return .5 * ACCELERATION * ramp * ramp + top * (t - ramp)

## Where things are `elapsed` seconds after the turn: {leg, u (the locomotive's leading
## end along the leg), setback (0..1: how far the coupled train has eased back), done}.
func at(elapsed: float) -> Dictionary:
	if elapsed >= duration or times.is_empty():return {done = true, leg = legs.size() - 1, u = legs[-1].length, setback = 1.0}
	for phase: Dictionary in times:
		if elapsed > phase.end:continue
		var into := clampf(elapsed - phase.begin, 0.0, phase.end - phase.begin)
		var u: float = phase.u_from
		var eased := 0.0
		match phase.kind:
			"run":u = phase.u_from + _covered(into, phase.end - phase.begin, phase.u_to - phase.u_from, phase.speed)
			"setback":
				var f := into / maxf(.01, phase.end - phase.begin)
				eased = smoothstep(0.0, 1.0, f)
				u = lerpf(phase.u_from, phase.u_to, eased)
		return {done = false, leg = phase.leg, u = u, setback = eased, coupled = phase.kind in ["coupled", "setback"]}
	return {done = false, leg = legs.size() - 1, u = legs[-1].length, setback = 1.0, coupled = true}

## A point `u` metres along leg `leg`, relative to `origin`.
func point(leg: int, u: float, origin: Vector3) -> Vector3:
	var segs: Array = legs[leg].segs
	u = clampf(u, 0.0, legs[leg].length)
	for seg: Dictionary in segs:
		if u <= seg.u0 + seg.len or seg == segs[-1]:
			var s: float = float(seg.from_s) + float(seg.dir) * minf(u - seg.u0, seg.len)
			return graph.position_relative(seg.edge, s, origin)
	return Vector3.ZERO

## The edges of the way round, for tests and checks.
func edges() -> Array:
	var out := []
	for leg in legs:
		for seg in leg.segs:
			if out.is_empty() or out[-1] != seg.edge:out.append(seg.edge)
	return out
