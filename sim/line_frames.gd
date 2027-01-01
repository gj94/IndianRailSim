extends RefCounted
## Chainage frames for a railway of several lines joined at junctions.
##
## Every line has its own chainage axis: the coast line 0–280 km, the second
## line from `base` onwards. Positions on different axes cannot be subtracted.
## `seen` re-expresses a position on the axis of an observer, so that
## `(seen(x, from) - from) * direction` is the distance ahead of the observer
## through the junction that joins them. Pure arithmetic: safe on worker threads.
##
## A frame is {base, length, north, south}: the line's axis starts at `base` and
## is `length` long; `north` and `south` are the coast chainages of its two
## junction points. At the north junction the line runs on from the coast line
## in the opposite sense (it leaves Ernakulam northwards); at the south junction
## in the same sense. With no frames every function is the identity.
##
## Several lines (docs/rest-of-map.md, M0). Every line is on its own axis in a
## slot (`slot()`); a frame of a railway with more lines than the coast and
## Kottayam also carries `slot` and `net`, the compiled link network (`network()`)
## that `seen`, `sense` and `side` read, and that the native core reads as the
## same numbers (RailTrack::frame_seen). A position on another axis is seen through
## the fewest junction links between the two axes, unfolded onto the observer's
## axis: beyond a junction the other line continues the observer's axis. Where
## lines form a ring those links may be ones no train could take without turning
## back, or the long way round: then it is seen the shortest way a train can run
## ("ways", below). A train's own calls lie along its booked route (`calls_seen`). A railway
## of the coast and the Kottayam line alone keeps the four-number frame above (the
## network gives the same answers to the bit: tests/test_several_lines.gd).

## The slot of a chainage: 0 for the coast axis (with its continuation north,
## below zero), k >= 1 for the line whose axis starts at 400 km * k.
static func slot(s: float) -> int:
	return 0 if s < 380000.0 else int(floor((s + 20000.0) / 400000.0))

const SLOT_BASE := 400000.0

static func on_line(frames: Array, x: float) -> bool:
	if frames.is_empty(): return false
	if frames[0].has("net"): return x >= 380000.0
	return x >= float(frames[0].base) - 20000.0

## `direction` (+1/-1, on `from`'s axis; 0 none given): only ways that leave `from`
## in that direction (the route of fewest links when there is none). `round`: a position behind on the same axis
## is looked for round a ring (ERS to KYJ leaving northwards, by Kottayam).
static func seen(frames: Array, x: float, from: float, direction: int = 0, round: bool = false) -> float:
	if frames.is_empty(): return x
	var f: Dictionary = frames[0]
	if f.has("net"): return _seen_net(f.net, x, from, direction, round)
	var limit: float = float(f.base) - 20000.0
	var x_on: bool = x >= limit
	if x_on == (from >= limit): return x
	if not x_on:
		# A coast position seen from the second line.
		if x >= float(f.south): return float(f.base) + float(f.length) + (x - float(f.south))
		return float(f.base) - absf(x - float(f.north))
	# A position on the second line seen from the coast.
	var along: float = x - float(f.base)
	if from >= float(f.south): return float(f.south) - (float(f.length) - along)
	return float(f.north) - along

## Direction of travel along `from`'s axis that corresponds to `direction` on
## x's own axis. Only the north junction reverses the sense.
static func sense(frames: Array, x: float, from: float, direction: int) -> int:
	if frames.is_empty(): return direction
	var f: Dictionary = frames[0]
	if f.has("net"):
		if f.net[0] == -2.0 and slot(x) != slot(from):
			var split := _sense_split(f.net, x, from)
			if split[0]: return direction
			x = split[1]; from = split[2]
		var way := _way(f.net, x, from, 0, false)
		if way >= 0: return direction if f.net[way + 1] * f.net[way + 4] > 0.0 else -direction
		var route := _route(f.net, x, from)
		if route.is_empty(): return direction
		return direction if -f.net[route[0] + 2] * f.net[route[1] + 5] > 0.0 else -direction
	var limit: float = float(f.base) - 20000.0
	var x_on: bool = x >= limit
	if x_on == (from >= limit): return direction
	var coast: float = from if x_on else x
	return direction if coast >= float(f.south) else -direction

## Where a train's remaining calls lie on its own axis: each one the booked way on
## from the call before it, leaving that call as booked, not the shortest way from
## the train (round a ring, or beyond a reversal, the two differ). `at` and
## `direction`: the train's chainage and way of running; `calls`: [chainage,
## direction the train leaves it in, whether it turns there] in order. While the
## calls stay on the train's own axis they are exactly their chainages.
## It depends on `at` through side() alone.
static func calls_seen(frames: Array, at: float, direction: int, calls: Array) -> PackedFloat64Array:
	var places := PackedFloat64Array()
	var network: bool = not frames.is_empty() and frames[0].has("net")
	var place := at; var from := at; var way := direction; var sense_here := direction
	for i in calls.size():
		var x: float = calls[i][0]
		if network:
			var next := seen(frames, x, from, way, i > 0)
			# Taken as it is where nothing is added to it: at + (next - at) is rounded
			# differently from one metre to the next, and tables are kept by side().
			place = next if place == from and (next == x or sense_here * way == 1) else place + sense_here * (next - from) * way
		else: place = seen(frames, x, at)
		places.append(place)
		from = x; way = calls[i][1]
		if calls[i][2]: sense_here = -sense_here
	return places

## What calls_seen reads of a train's position `from`, as a key: which link points
## of its axis it has on either side (the dispatcher keeps tables by it, with the
## train's direction). What seen() reads of `from` for a position elsewhere on a
## ring also depends on that position, so nothing else may be kept by this key.
static func side(frames: Array, from: float) -> int:
	if frames.is_empty(): return 0
	var f: Dictionary = frames[0]
	if not f.has("net"): return (1 if from >= float(f.base) - 20000.0 else 0) + (2 if from >= float(f.south) else 0)
	var n: PackedFloat64Array = f.net
	var o := slot(from)
	var slots := int(n[1])
	if o >= slots: return o * 1024
	var at := int(n[2 + 2 * slots + o])
	var key := 0
	for j in int(n[at]):
		if from >= n[at + 1 + j]: key += 1
	return o * 1024 + key

## The frames as numbers for the native core (RailTrack::set_arrivals): the
## Kottayam frame's four, or the compiled network.
static func packed(frames: Array) -> PackedFloat64Array:
	if frames.is_empty(): return PackedFloat64Array()
	var f: Dictionary = frames[0]
	if f.has("net"): return f.net
	return PackedFloat64Array([float(f.base), float(f.length), float(f.north), float(f.south)])

## The frame of a line by slot, or {}.
static func frame_of_slot(frames: Array, k: int) -> Dictionary:
	for f: Dictionary in frames:
		if int(f.get("slot", slot(float(f.base)))) == k: return f
	return {}

# --- the link network -------------------------------------------------------
# Layout of the packed network (n), shared with RailTrack::frame_seen:
#   n[0] = -1 (marker; a Kottayam frame packs as [base, length, north, south])
#   n[1] = S, the number of slots (0 .. S-1)
#   n[2 + 2k], n[3 + 2k] = base and length of slot k (0, 0 for the coast)
#   n[2 + 2S + k] = offset of slot k's side thresholds: [count, t1, t2, ...]
#   n[2 + 3S + o*S + t] = offset of the route from axis o to axis t, or -1
#   (o = t: the offset of the ways from the axis back to itself, or -1)
#   route: [W, H, hop 0, ..., hop H-1]; hop: [m, decide, m links of 6 numbers];
#   W = offset of the ways from o to t, or -1
#   link: near kind, near point, near out, far kind, far point, far out
# A side's kind: 0 a point on that axis (a station throat, or where a split
# lane leaves or rejoins), distance |x - point|; 1 the start of the line on that
# axis, distance x - base; 2 its end, distance length - (x - base). `out` is the
# direction along that axis leading out through the link. A hop with several
# links (a line with both ends on one other line) takes the one whose point on
# the axis they hang on is the last at or below the position there (decide 1:
# the observer's, 2: the target's; on an axis between, fixed when compiled).
#
# Ways. A train leaves an axis through a link outwards and runs on, on the next
# axis, away from the link; it does not turn back. A route of fewest links is
# built without asking that: on the coast at Thrissur the Palakkad line's own link
# (Shoranur's east end) faces the other way, and the line was seen folded back
# through it, Palakkad Jn 11.6 km behind a train with 75 km to run to it by the
# chord. So each pair of axes that a ring joins another way also lists the ways a
# train can run, whatever their links:
#   ways: [count, usable, ways of 5 numbers: near point, near out, metres
#   between the two points, far point, direction of running on the far axis]
# A way serves a position when the observer is on the inner side of its near point
# and the position beyond its far point (TURN_SLACK allows for the length of a
# station's throat; none against a route a train can run). The route of fewest links stays the choice while a train can
# run it and no way is more than WAY_MARGIN shorter; a way is chosen when it is, or
# when the route needs a turn and the way is not more than WAY_MARGIN longer (a
# position reached only right round the map keeps its place by the junction). The
# first `usable` ways are those that can win so; the rest serve only queries with a
# direction. Of two ways leaving and arriving alike, one that serves no more
# positions and is no shorter is left out. Split legs are not axes of their own here:
# their positions are read on their host's axis (below).
const TURN_SLACK := 700.0
const WAY_MARGIN := 40000.0

## Compiles the link network of a railway's lines:
## lines = [{slot, base, length, links: [{end: "start"|"end", slot, s, out}]}],
## `s` a chainage on the other axis (slot), `out` +1 or -1 along that axis.
static func network(lines: Array) -> PackedFloat64Array:
	var slots := 1
	for l: Dictionary in lines: slots = maxi(slots, int(l.slot) + 1)
	var bases := []; bases.resize(slots); bases.fill(0.0)
	var lengths := []; lengths.resize(slots); lengths.fill(0.0)
	var present := {0: true}
	for l: Dictionary in lines:
		bases[int(l.slot)] = float(l.base); lengths[int(l.slot)] = float(l.length); present[int(l.slot)] = true
	var links := []
	var neighbours := {}
	var groups := {}
	for k in present: neighbours[k] = []
	for l: Dictionary in lines:
		var k := int(l.slot)
		if l.has("split"):
			var host := int(l.split.host)
			if not groups.has(host): groups[host] = []
			groups[host].append({slot = k, base = float(l.base), length = float(l.length), diverge = float(l.split.diverge), converge = float(l.split.converge)})
		for link: Dictionary in l.get("links", []):
			var start: bool = str(link.end) == "start"
			var other := int(link.slot)
			if not present.has(other) or other == k: continue
			if str(link.end) == "point":
				# A crossover between two lines side by side: from a place on the other axis (`s`) onto
				# this one at `at`. `own_out`: the way out of this axis through it; `shut`: the way no
				# train takes over it, "out" of this axis or "in" (kerala_coast.gd _merge_pairs).
				links.append({a = k, b = other, ak = 0.0, ap = float(link.at), ao = float(link.own_out), bp = float(link.s), bo = float(link.out), shut = str(link.get("shut", ""))})
			else: links.append({a = k, b = other, ak = 1.0 if start else 2.0, ap = float(l.base) if start else float(l.base) + float(l.length),
				ao = -1.0 if start else 1.0, bp = float(link.s), bo = float(link.out)})
			if other not in neighbours[k]: neighbours[k].append(other)
			if k not in neighbours[other]: neighbours[other].append(k)
	for k in neighbours: neighbours[k].sort()
	var routes := {}
	var thresholds := {}
	for o: int in present:
		thresholds[o] = []
		# Fewest links: breadth first, lower slots first.
		var parent := {o: -1}
		var queue := [o]
		while not queue.is_empty():
			var u: int = queue.pop_front()
			for v: int in neighbours[u]:
				if parent.has(v): continue
				parent[v] = u; queue.append(v)
		for t: int in parent:
			if t <= o: continue # the way back is the same route, reversed (below)
			var axes := [t]
			while axes[0] != o: axes.push_front(parent[axes[0]])
			var hops := []
			for i in axes.size() - 1:
				var u: int = axes[i]; var v: int = axes[i + 1]
				var set := []
				var decide := 0
				for link: Dictionary in links:
					if link.a == u and link.b == v:
						set.append([link.ak, link.ap, link.ao, 0.0, link.bp, link.bo])
						if set.size() == 1: decide = 2
					elif link.a == v and link.b == u:
						set.append([0.0, link.bp, link.bo, link.ak, link.ap, link.ao])
						if set.size() == 1: decide = 1
				if set.size() == 1: decide = 0
				var at := 1 if decide == 1 else 4
				set.sort_custom(func(p, q): return p[at] < q[at])
				hops.append({links = set, decide = decide})
			# A decision on an axis between two hops is fixed by the neighbouring
			# hop's point on that axis.
			for i in hops.size():
				if hops[i].decide == 1 and i > 0: _fix(hops[i], hops[i - 1].links[0][4], 1)
			for i in range(hops.size() - 1, -1, -1):
				if hops[i].decide == 2 and i < hops.size() - 1: _fix(hops[i], hops[i + 1].links[0][1], 4)
			routes[o * slots + t] = hops
			var back := []
			for hop: Dictionary in hops:
				back.push_front({decide = [0, 2, 1][hop.decide], links = hop.links.map(func(l: Array) -> Array: return l.slice(3) + l.slice(0, 3))})
			routes[t * slots + o] = back
	# Every link point of an axis is a side threshold on it, and so is where a way through
	# it ends to serve (calls_seen).
	for link: Dictionary in links:
		for value: float in [link.bp, link.bp + link.bo * TURN_SLACK]:
			if value not in thresholds[link.b]: thresholds[link.b].append(value)
		if link.ak == 0.0:
			for value: float in [link.ap, link.ap + link.ao * TURN_SLACK]:
				if value not in thresholds[link.a]: thresholds[link.a].append(value)
	var ways := _compile_ways(lines, links, routes, slots)
	# A host observer sees a split leg's positions from its nearer end: the middle
	# of each leg's stretch is a side threshold on the host.
	for host: int in groups:
		if not thresholds.has(host): continue
		for leg: Dictionary in groups[host]:
			var mid: float = (float(leg.diverge) + float(leg.converge)) * .5
			if mid not in thresholds[host]: thresholds[host].append(mid)
	var n := PackedFloat64Array([-1.0, float(slots)])
	for k in slots: n.append_array([bases[k], lengths[k]])
	var table := n.size()
	n.resize(table + slots + slots * slots)
	for i in range(table, n.size()): n[i] = -1.0
	for k in slots:
		var list: Array = thresholds.get(k, [])
		list.sort()
		n[table + k] = float(n.size())
		n.append(float(list.size()))
		for value in list: n.append(value)
	for key: int in routes:
		n[table + slots + key] = float(n.size())
		var hops: Array = routes[key]
		n.append(-1.0)
		n.append(float(hops.size()))
		for hop: Dictionary in hops:
			n.append(float(hop.links.size())); n.append(float(hop.decide))
			for link: Array in hop.links: n.append_array(PackedFloat64Array(link))
	for key: int in ways:
		var o := key / slots; var t := key % slots
		n[table + slots + key if o == t else int(n[table + slots + key])] = float(n.size())
		n.append(float(ways[key].list.size())); n.append(float(ways[key].usable))
		for way: Array in ways[key].list: n.append_array(PackedFloat64Array(way))
	if not groups.is_empty(): _pack_groups(n, groups, table)
	return n

## The ways between axes (see above): {o * slots + t: {list, usable}}, for pairs with a
## way that is not their route of fewest links.
static func _compile_ways(lines: Array, links: Array, routes: Dictionary, slots: int) -> Dictionary:
	var legs := {}
	var extent := {0: [-SLOT_BASE, SLOT_BASE]}
	for l: Dictionary in lines:
		if l.has("split"): legs[int(l.slot)] = true
		extent[int(l.slot)] = [float(l.base), float(l.base) + float(l.length)]
	# Every link run each way: from axis `a` at `p` outwards `out`, onto `b` at `q` running `run`.
	var runs := []
	for link: Dictionary in links:
		if legs.has(link.a) or legs.has(link.b): continue
		runs.append({a = link.a, p = link.ap, out = link.ao, b = link.b, q = link.bp, run = -link.bo, shut = link.get("shut", "") == "out"})
		runs.append({a = link.b, p = link.bp, out = link.bo, b = link.a, q = link.ap, run = -link.ao, shut = link.get("shut", "") == "in"})
	var found := {}
	for i in runs.size():
		if runs[i].shut: continue
		# Shortest from leaving through run i to arriving through every other.
		var cost := []; cost.resize(runs.size()); cost.fill(INF)
		var done := {}
		cost[i] = 0.0
		while true:
			var u := -1
			for k in runs.size():
				if not done.has(k) and cost[k] < INF and (u < 0 or cost[k] < cost[u]): u = k
			if u < 0: break
			done[u] = true
			for k in runs.size():
				# On along the axis reached, never back through the same link.
				if done.has(k) or runs[k].shut or runs[k].a != runs[u].b or runs[k].out != runs[u].run or (k ^ 1) == u: continue
				var on: float = (runs[k].p - runs[u].q) * runs[k].out
				if on < -TURN_SLACK: continue
				cost[k] = minf(cost[k], cost[u] + absf(on))
		for k in runs.size():
			if cost[k] == INF: continue
			var key: int = runs[i].a * slots + runs[k].b
			if not found.has(key): found[key] = []
			found[key].append([runs[i].p, runs[i].out, cost[k], runs[k].q, runs[k].run])
	var result := {}
	for key: int in found:
		var o := key / slots; var t := key % slots
		if o != t and not routes.has(key): continue
		var kept := []
		for j in found[key].size():
			var w: Array = found[key][j]
			var beaten := false
			for k in found[key].size():
				var v: Array = found[key][k]
				if k == j or v[1] != w[1] or v[4] != w[4]: continue
				if v[1] * v[0] < w[1] * w[0] or v[4] * v[3] > w[4] * w[3]: continue
				var gain: float = _reach(w) - _reach(v)
				if gain > 0.0 or (gain == 0.0 and k < j): beaten = true; break
			if not beaten: kept.append(w)
		if o == t:
			result[key] = {list = kept, usable = 0}
			continue
		# The route of fewest links itself is no other way; one that cannot win over it
		# within WAY_MARGIN anywhere is for queries with a direction only.
		var hops: Array = routes[key]
		var first := []; var rest := []
		for w: Array in kept:
			if hops[0].links.size() == 1 and hops[-1].links.size() == 1 and w[0] == hops[0].links[0][1] and w[3] == hops[-1].links[0][4]: continue
			var wins: bool = hops[0].links.size() > 1 or hops[-1].links.size() > 1
			if not wins:
				var p: float = hops[0].links[0][1]; var q: float = hops[-1].links[0][4]
				var inner := 0.0
				for h in range(1, hops.size()): inner += absf(hops[h - 1].links[0][4] - hops[h].links[0][1])
				for from: float in [w[0] + w[1] * TURN_SLACK, extent[o][0] if w[1] > 0.0 else extent[o][1]]:
					for x: float in [w[3] - w[4] * TURN_SLACK, extent[t][1] if w[4] > 0.0 else extent[t][0]]:
						if absf(w[0] - from) + w[2] + absf(x - w[3]) < absf(p - from) + inner + absf(x - q) + WAY_MARGIN: wins = true
			(first if wins else rest).append(w)
		if not (first + rest).is_empty(): result[key] = {list = first + rest, usable = first.size()}
	return result

## A way's length but for where the observer and the position stand.
static func _reach(way: Array) -> float:
	return way[1] * way[0] + way[2] - way[4] * way[3]

## The way (offset of its record) by which x is seen from `from`, or -1: by the route
## of fewest links.
static func _way(n: PackedFloat64Array, x: float, from: float, direction: int, round: bool) -> int:
	var o := slot(from); var t := slot(x)
	var slots := int(n[1])
	if o >= slots or t >= slots: return -1
	var r := int(n[2 + 3 * slots + o * slots + t])
	if r < 0: return -1
	var w := r
	var limit := INF
	var slack := TURN_SLACK
	var count := 0
	if o == t:
		if not round or direction == 0 or (x - from) * direction >= -TURN_SLACK: return -1
		count = int(n[w])
	else:
		w = int(n[r])
		if w < 0: return -1
		count = int(n[w + 1]) if direction == 0 else int(n[w])
		if count == 0: return -1
		var route := _route(n, x, from)
		var near: int = route[0]; var far: int = route[1]
		var length: float = absf(n[near + 1] - from) + float(route[2]) + absf(x - n[far + 4])
		var runs: bool = route[4] and (n[near + 1] - from) * n[near + 2] >= -TURN_SLACK and (n[far + 4] - x) * n[far + 5] >= -TURN_SLACK
		if runs: length = (n[near + 1] - from) * n[near + 2] + float(route[2]) + (n[far + 4] - x) * n[far + 5]
		if runs: slack = 0.0 # against a route that runs, a way must run outright
		if direction == 0: limit = length - WAY_MARGIN if runs else length + WAY_MARGIN
		elif runs and n[near + 2] * direction > 0.0: limit = length - WAY_MARGIN
	var best := -1
	for j in count:
		var at := w + 2 + 5 * j
		if direction != 0 and n[at + 1] * direction < 0.0: continue
		var before: float = (n[at] - from) * n[at + 1]
		var beyond: float = (x - n[at + 3]) * n[at + 4]
		if before < -slack or beyond < -slack: continue
		var cost: float = before + n[at + 2] + beyond
		if cost < limit: limit = cost; best = at
	return best

# --- split legs (the ghat's line B) ------------------------------------------
# A split leg (`split: {diverge, converge}` in network()'s lines) carries one lane
# of its host line on its own axis between two host points, D (diverge) and C
# (converge). That lane runs through the legs and the host stretches between them
# as one track: its along-track coordinate (the "chain") is the host chainage up
# to the first leg, then each leg adds its own length instead of the host's
# (delta = length - (C - D)). Consecutive legs meeting at a station (C of one = D
# of the next, Walayar) chain leg to leg. A position on a leg, and any position
# seen from one, is compared on the chain; a host position inside a leg's stretch
# (beside it, on the other lane) counts as at the nearer end of the leg (its
# middle `mid` decides). The packed network then starts with -2 and its last
# number is the offset of the group table:
#   [G, per group: host slot, m, H0, m legs of 7 numbers: slot, base, D, C, mid,
#    delta, K], legs in order of D; K = base - chain(D), so a position p on the leg
#    is at chain p - K, which is also where on the host axis it is taken to stand
#    for the links of other lines (the legs' deltas are far below WAY_MARGIN).
#    H0 is the first D.

static func _pack_groups(n: PackedFloat64Array, groups: Dictionary, table: int) -> void:
	var slots := int(n[1])
	n[0] = -2.0
	var hosts: Array = groups.keys(); hosts.sort()
	var at := n.size()
	n.append(float(hosts.size()))
	for h: int in hosts:
		var legs: Array = groups[h]
		legs.sort_custom(func(a, b): return a.diverge < b.diverge)
		n.append(float(h)); n.append(float(legs.size())); n.append(float(legs[0].diverge))
		var deltas := []
		for leg: Dictionary in legs:
			var mid: float = (float(leg.diverge) + float(leg.converge)) * .5
			var delta: float = float(leg.length) - (float(leg.converge) - float(leg.diverge))
			# chain(D) = D + the deltas of the legs before it.
			var chain: float = float(leg.diverge)
			for pair: Array in deltas:
				if float(leg.diverge) >= pair[0]: chain += pair[1]
			deltas.append([mid, delta])
			n.append_array(PackedFloat64Array([float(leg.slot), float(leg.base), float(leg.diverge), float(leg.converge), mid, delta, float(leg.base) - chain]))
	n.append(float(at))

## The group offset and the legs' records of axis k, as [group, record] (record -1
## for the group's host), or [] when k is neither a leg nor a host of one.
static func _member(n: PackedFloat64Array, g: int, k: int) -> int:
	var m := int(n[g + 1])
	for j in m:
		if int(n[g + 3 + 7 * j]) == k: return g + 3 + 7 * j
	return -1

## The deltas of the legs whose middle lies at or below host position y.
static func _delta(n: PackedFloat64Array, g: int, y: float) -> float:
	var m := int(n[g + 1])
	var acc := 0.0
	for j in m:
		if y >= n[g + 3 + 7 * j + 4]: acc += n[g + 3 + 7 * j + 5]
	return acc

## seen() when x or `from` is on a split leg, else NAN.
static func _seen_split(n: PackedFloat64Array, x: float, from: float, direction: int) -> float:
	var o := slot(from); var t := slot(x)
	var g := int(n[n.size() - 1]) + 1
	for q in int(n[g - 1]):
		var m := int(n[g + 1])
		var h := int(n[g])
		var i := _member(n, g, o); var j := _member(n, g, t)
		if i >= 0 or j >= 0:
			if i < 0 and o != h: return _seen_links(n, x - n[j + 6], from, direction, false)
			var cx: float
			if j >= 0: cx = x - n[j + 6]
			elif t == h: cx = x + _delta(n, g, x)
			else:
				var y := _seen_links(n, x, from - n[i + 6] if i >= 0 else n[g + 2], direction, false)
				cx = y + _delta(n, g, y)
			if i >= 0: return cx + n[i + 6]
			return cx - _delta(n, g, from)
		g += 3 + 7 * m
	return NAN

## sense() when x or `from` is on a split leg: [handled, x, from] to read the links
## with (a position on a leg, seen or seeing, as its chain on the host axis).
static func _sense_split(n: PackedFloat64Array, x: float, from: float) -> Array:
	var o := slot(from); var t := slot(x)
	var g := int(n[n.size() - 1]) + 1
	for q in int(n[g - 1]):
		var m := int(n[g + 1])
		var h := int(n[g])
		var i := _member(n, g, o); var j := _member(n, g, t)
		if i >= 0 or j >= 0:
			if (i >= 0 or o == h) and (j >= 0 or t == h): return [true]
			if j >= 0: return [false, x - n[j + 6], from]
			return [false, x, from - n[i + 6]]
		g += 3 + 7 * m
	return [false, x, from]

static func _fix(hop: Dictionary, y: float, at: int) -> void:
	var chosen: Array = hop.links[0]
	for link: Array in hop.links:
		if y >= link[at]: chosen = link
	hop.links = [chosen]; hop.decide = 0

## The links a position x is seen through from `from`: [near record, far record,
## distance between them on the axes passed, hops, whether a train runs on between
## them without turning back], or [] for the same axis or none.
static func _route(n: PackedFloat64Array, x: float, from: float) -> Array:
	var o := slot(from); var t := slot(x)
	if o == t: return []
	var slots := int(n[1])
	if o >= slots or t >= slots: return []
	var r := int(n[2 + 3 * slots + o * slots + t])
	if r < 0: return []
	var hops := int(n[r + 1])
	var p := r + 2
	var runs := true
	var near := -1; var far := -1
	var inner := 0.0
	for h in hops:
		var m := int(n[p]); var record := p + 2
		if m > 1:
			var decide := int(n[p + 1])
			var y: float = from if decide == 1 else x
			var at: int = 1 if decide == 1 else 4
			var chosen := 0
			for j in m:
				if y >= n[record + 6 * j + at]: chosen = j
			record += 6 * chosen
		if h == 0: near = record
		else:
			inner += absf(n[far + 4] - n[record + 1])
			runs = runs and n[far + 5] * n[record + 2] < 0.0 and (n[record + 1] - n[far + 4]) * n[record + 2] >= -TURN_SLACK
		far = record
		p += 2 + 6 * m
	return [near, far, inner, hops, runs]

static func _seen_net(n: PackedFloat64Array, x: float, from: float, direction: int, round: bool) -> float:
	if n[0] == -2.0 and slot(x) != slot(from):
		var split := _seen_split(n, x, from, direction)
		if not is_nan(split): return split
	return _seen_links(n, x, from, direction, round)

static func _seen_links(n: PackedFloat64Array, x: float, from: float, direction: int, round: bool) -> float:
	var way := _way(n, x, from, direction, round)
	if way >= 0: return n[way] + n[way + 1] * (n[way + 2] + n[way + 4] * (x - n[way + 3]))
	var route := _route(n, x, from)
	if route.is_empty(): return x
	var far: int = route[1]
	var kind := int(n[far + 3])
	var t := slot(x)
	var d: float
	if kind == 0: d = absf(x - n[far + 4])
	elif kind == 1: d = x - n[2 + 2 * t]
	else: d = n[3 + 2 * t] - (x - n[2 + 2 * t])
	var near: int = route[0]
	if int(route[3]) > 1: d = float(route[2]) + d
	return n[near + 1] + n[near + 2] * d

## Where a station stands for a train at `from`: its `s`, except for a station
## whose Down roads stand on a split leg (`lane_axis`, Walayar on line B): there
## for a train on a split leg, or (direction given, on `from`'s axis) one running
## the Down way, i.e. up the host's chainage, which takes the Down line.
static func station_s(station: Dictionary, from: float, frames: Array, direction: int = 0) -> float:
	if not station.has("lane_axis") or not station.lane_axis.has("D"): return float(station.s)
	var down: float = float(station.lane_axis.D.s)
	if slot(from) == slot(down) or (not frames.is_empty() and frames[0].has("net") and _on_leg(frames[0].net, from)): return down
	if direction != 0 and sense(frames, from, float(station.s), direction) > 0: return down
	return float(station.s)

## Whether `from` is on a split leg.
static func _on_leg(n: PackedFloat64Array, from: float) -> bool:
	if n[0] != -2.0: return false
	var g := int(n[n.size() - 1]) + 1
	for q in int(n[g - 1]):
		if _member(n, g, slot(from)) >= 0: return true
		g += 3 + 7 * int(n[g + 1])
	return false

static func of(w) -> Array:
	return w.scenery.get("frames", [])

## Tracks of the section beyond a station in a direction along its own line
## (1 single, 2 double); 0 where the line ends or another line begins.
static func tracks_beyond(w, station: Dictionary, direction: int) -> int:
	if station.has("adjacent_tracks"): return station.adjacent_tracks.R if direction > 0 else station.adjacent_tracks.L
	var sections: Array = w.scenery.route.sections
	if sections.is_empty() or not sections[0].has("a"):
		# Layouts that only list sections in station order.
		var index: int = position(w, station) + (0 if direction > 0 else -1)
		return int(sections[index].tracks) if index >= 0 and index < sections.size() else 0
	for section: Dictionary in sections:
		if section.get("line", "") != station.get("line", ""): continue
		if (section.a if direction > 0 else section.b) == station.code: return int(section.tracks)
	return 0

## Next station along the same line, or {} at its end.
static func neighbour(w, station: Dictionary, direction: int) -> Dictionary:
	var index: int = position(w, station) + direction
	if index < 0 or index >= w.stations.size(): return {}
	var next: Dictionary = w.stations[index]
	return next if next.get("line", "") == station.get("line", "") else {}

## Where the station lists are looked up by code and by platform road (perf: the
## dispatcher asks hundreds of times a simulated second, and each walk compared
## up to all 107 stations). A layout's stations are fixed once it is built, so the
## index is kept while `w.stations` is the same array of the same size. It is
## built and read on the main thread only: other threads (forecast workers, a
## time skip's trial) walk the list, so none reads it while the main thread
## builds one for another world. It is built only for a list whose every station
## has a code and a list of platform roads, where the walks below cannot fail; for
## any other list every lookup walks. Every answer is checked against the list
## itself, and anything not found walks the list as before, so each lookup
## returns exactly what the walk returns.
static var _index := {}

static func station_index(w) -> Dictionary:
	var stepping := false
	var here := OS.get_thread_caller_id()
	if here != OS.get_main_thread_id():
		if here != _stepping: return {}
		stepping = true
	var stations: Array = w.stations
	var index: Dictionary = _index_stepping if stepping else _index
	if not index.is_empty() and is_same(index.stations, stations) and int(index.size) == stations.size():
		return index if index.usable else {}
	var by_code := {}
	var by_road := {}
	var usable := true
	for i in stations.size():
		var st = stations[i]
		if not st is Dictionary or not st.has("code") or not st.get("platform_tracks") is Array:
			usable = false
			break
		if not by_code.has(st.code): by_code[st.code] = i
		for road in st.platform_tracks:
			if not by_road.has(road): by_road[road] = i
	index = {stations = stations, size = stations.size(), usable = usable, by_code = by_code, by_road = by_road}
	if stepping: _index_stepping = index
	else: _index = index
	return index if usable else {}

## The game steps the railway on a thread of its own (main.gd _step_loop), which says so
## here once: it then keeps an index of its own. Without one every question for a station
## walked them all, in the game and nowhere else (26 Dec 2026: half as many dear steps
## again as the same railway stepped on the main thread by the tools).
static var _stepping := -1
static var _index_stepping := {}
static func stepping_here() -> void:
	_index_stepping = {}
	_stepping = OS.get_thread_caller_id()

## w.stations.find(station). The first station with its code is the only one
## that can equal it (equal dictionaries have equal codes), so when that is this
## very dictionary it is the answer; otherwise the list is searched.
static func position(w, station: Dictionary) -> int:
	var index := station_index(w)
	if not index.is_empty():
		var i: int = index.by_code.get(station.get("code"), -1)
		if i >= 0 and is_same(w.stations[i], station): return i
	return w.stations.find(station)

## The first station whose code is `code`, as a walk over w.stations finds it,
## or {} when none has it.
static func by_code(w, code: String) -> Dictionary:
	var index := station_index(w)
	if not index.is_empty():
		var i: int = index.by_code.get(code, -1)
		if i >= 0:
			var st: Dictionary = w.stations[i]
			if st.get("code") == code: return st
	for st in w.stations:
		if st.code == code: return st
	return {}

## The station a timetable stop is a call at, "" for a timing point at the edge of the map
## (`boundary`): PCO_PORTAL_D begins like Palayankottai's roads and is none of them. A train
## that passed Palayankottai without a call was taken to stop there, on a road the portal
## does not have, and waited for ever at Tirunelveli (24 Dec 2026).
static func call_code(stop: Dictionary) -> String:
	return "" if stop.has("boundary") else str(stop.get("block", "")).get_slice("_P", 0)

## The first station with `road` among its platform roads, as a walk over
## w.stations finds it, or {} when none has it.
static func platform_station(w, road: String) -> Dictionary:
	var index := station_index(w)
	if not index.is_empty():
		var i: int = index.by_road.get(road, -1)
		if i >= 0:
			var st: Dictionary = w.stations[i]
			if road in st.get("platform_tracks", []): return st
	for st in w.stations:
		if road in st.platform_tracks: return st
	return {}

## Kilometres from Ernakulam Junction along the position's own line.
static func km(scenery: Dictionary, x: float) -> float:
	if x >= 380000.0:
		var k := slot(x)
		for line: Dictionary in scenery.get("lines", []):
			if slot(float(line.base)) == k: return (x - float(line.base) + float(line.get("km_offset", 0.0))) / 1000.0
	var stations: Array = scenery.get("route", {}).get("stations", [])
	# Measured from the first station of the original coast line (Ernakulam);
	# the continuation north of it counts outwards from the same point.
	for station: Dictionary in stations:
		if not station.get("north", false): return absf(x - float(station.s)) / 1000.0 if x < float(station.s) and stations[0].get("north", false) else (x - float(station.s)) / 1000.0
	return x / 1000.0

## A single strip for schematic maps: the second line follows the coast line
## after a short gap, instead of 120 km of empty chainage; each further line
## (in slot order) follows the one before it.
static func strip(frames: Array, coast_end: float, x: float) -> float:
	if frames.is_empty() or x < float(frames[0].base) - 20000.0: return x
	var k := slot(x)
	var before := 0.0
	for f: Dictionary in frames:
		# A split leg (line B) is drawn on its host line's strip, spread over the
		# host stretch between where it leaves and rejoins.
		if f.has("split"):
			if slot(float(f.base)) == k:
				var along: float = (x - float(f.base)) / float(f.length)
				return strip(frames, coast_end, lerpf(float(f.split.diverge), float(f.split.converge), along))
			continue
		if slot(float(f.base)) == k:
			var at: float = x - float(f.base) + coast_end + STRIP_GAP
			return at + before if before != 0.0 else at
		before += float(f.length) + STRIP_GAP
	return x

## Where a line's strip starts (strip of its base), and the total strip length.
static func strip_start(frames: Array, coast_end: float, k: int) -> float:
	var at := coast_end + STRIP_GAP
	for f: Dictionary in frames:
		if f.has("split"): continue
		if slot(float(f.base)) == k: return at
		at += float(f.length) + STRIP_GAP
	return at

static func strip_end(frames: Array, coast_end: float) -> float:
	if frames.is_empty(): return coast_end
	var at := coast_end
	for f: Dictionary in frames:
		if not f.has("split"): at += STRIP_GAP + float(f.length)
	return at
const STRIP_GAP := 6000.0
