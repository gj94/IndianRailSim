extends RefCounted
## Tracks that come so close, or cross, that two trains would touch, though they share no points
## (27 Dec 2026). The interlocking of a RailWorld knows such places from set_fouls: a route over one
## of the two tracks is refused while the other is taken there, and the other way round, for every
## train alike. Taken: a route is set over it, or a train stands on it, or can come onto it from
## where it is without asking for a route (the place is between it and its next signal).
## Only the metres of the place count, not the whole of the two tracks: two trains stand on the two
## roads of a station whose tracks touch at one end.
##
## A row: {a, a0, a1, b, b0, b1}: edges and metres along them (as TrackGraph.position), the whole
## stretch where a body on the one could touch a body on the other.
##
## A row with `wide` (sim/track_fouling.gd `wide`) is a place where only a train wider than the rest
## (sim/stock/ported_stock.gd WIDE_HALF) could touch another. It counts if one of the two trains is that
## wide; a train that is not known counts as wide. Such rows only ever add a refusal: the other places are
## asked as if these were not there.
const Stock := preload("res://sim/stock/ported_stock.gd")
const Close := preload("res://sim/track_fouling.gd")
const WIDE := 6   # (a place of `index` with more fields than this is one for wide trains)

## By edge: [[from, to, other edge, from, to, signals on the other with the place beyond them], ...];
## by signal: those places on its own edge that lie beyond it. A place for wide trains has `true` after it.
static func index(w, rows: Array) -> Dictionary:
	var on := {}; var beyond := {}
	for r: Dictionary in rows:
		for side in [[r.a, r.a0, r.a1, r.b, r.b0, r.b1], [r.b, r.b0, r.b1, r.a, r.a0, r.a1]]:
			var starters := []
			for dir in [1, -1]:
				for sid: String in w._signals_on.get(w._key(side[3], dir), []):
					if after(side[4], side[5], dir, w.signals[sid].s): starters.append(sid)
			var place := [float(side[1]), float(side[2]), str(side[3]), float(side[4]), float(side[5]), starters]
			if r.get("wide", false): place.append(true)
			if not on.has(side[0]): on[side[0]] = []
			on[side[0]].append(place)
			for dir in [1, -1]:
				for sid: String in w._signals_on.get(w._key(side[0], dir), []):
					if not after(side[1], side[2], dir, w.signals[sid].s): continue
					if not beyond.has(sid): beyond[sid] = []
					beyond[sid].append(place)
	var made := {on = on, beyond = beyond, as_one = _as_one(w, on)}
	if rows.any(func(r): return r.get("wide", false)): made.wide = true
	return made

## Roads of one station that can hold only one train between them (station_roads): each with the first
## of its group. The dispatcher counts a group as one road (way_out, station_full, the matching of
## trains to roads, the forecast's taken roads), or it would promise two trains what the
## interlocking gives to one. A place that trains only pass needs none of this: like a set of
## points it is free again in a moment. (Not the places for wide trains: which trains will come is not known here.)
static func _as_one(w, on: Dictionary) -> Dictionary:
	var first := {}
	for pair in station_roads(w, on):
		var a: String = first.get(pair[1], pair[1]); var b: String = first.get(pair[2], pair[2])
		first[pair[1]] = a; first[pair[2]] = a
		if a == b: continue
		for road: String in first:
			if first[road] == b: first[road] = a
	return first

## The automatic signals whose block holds such a place. They would set their own route again behind
## each train and keep the other track shut for good, so set_fouls makes them signals that are cleared
## by a route, as a home signal is: for a train that comes, and shut again behind it.
static func to_be_cleared(w) -> Array:
	return w.automatic_signals.filter(func(sid):
		if w._fouls.beyond.has(sid): return true
		return w.route_options(sid).any(func(o): return not places(w, w.signals[sid], o.edges).is_empty()))

## Whether the metres from..to lie wholly beyond `s` for a train running `dir`.
static func after(from: float, to: float, dir: int, s: float) -> bool:
	return from >= s if dir > 0 else to <= s

## The places a route from `sig` along `edges` runs through.
static func places(w, sig: Dictionary, edges: Array) -> Array:
	var fouls: Dictionary = w._fouls
	var found: Array = fouls.beyond.get(sig.id, []).duplicate()
	var on: Dictionary = fouls.on
	for i in edges.size():
		var here = on.get(edges[i].edge)
		if here == null: continue
		if i < edges.size() - 1: found.append_array(here); continue
		for place in here:
			if not _past_end(w, edges[i], place[0], place[1]): found.append(place)
	return found

## Whether the metres lie past the signal at which a route ending on `last` ends.
static func _past_end(w, last: Dictionary, from: float, to: float) -> bool:
	var ends: Array = w._signals_on.get(w._key(last.edge, last.dir), [])
	return not ends.is_empty() and after(from, to, last.dir, w.signals[ends[0]].s)

## The train a route from `sig` would be for, as far as that is known: the one before it on its edge,
## or the one whose route leads there. It is never in its own way: it may lie on both tracks.
static func asker(w, sig: Dictionary) -> String:
	var id: String = str(w.occupancy().get(sig.edge, ""))
	if w.trains.has(id):
		var t: Train = w.trains[id]
		if t.path[0].edge == sig.edge and t.path[0].dir == sig.dir and (sig.s - t.head_s) * sig.dir >= 0.0: return id
	var holder: String = w.route_holder(sig.edge)
	return "" if holder.is_empty() or w.signals[holder].destination != sig.id else str(w.signals[holder].owner)

## Who has the other track at `place`: {} if nobody, else {route} or {train}, for a route from
## `sig_id` asked for train `me` ("" if not known).
static func taken(w, place: Array, sig_id: String, me: String) -> Dictionary:
	if place.size() > WIDE: return _taken_wide(w, place, sig_id, me)
	var other: String = place[2]
	var holder: String = w.route_holder(other)
	if not holder.is_empty() and not _own(w, holder, sig_id, me):
		var last: Dictionary = w.signals[holder].route[-1]
		if last.edge != other or not _past_end(w, last, place[3], place[4]): return {route = holder}
	for sid: String in place[5]:
		if not w.signals[sid].route.is_empty() and not _own(w, sid, sig_id, me): return {route = sid}
	var id: String = str(w.occupancy().get(other, ""))
	if id.is_empty() or id == me or not w.trains.has(id): return {}
	return {train = id} if reaches(w, w.trains[id], other, place[3], place[4]) else {}

## The same at a place for wide trains: every route and train on the other track is looked at, not the first alone, and
## counts if it is wide or the asking train is. `anyone`: whatever their width.
static func _taken_wide(w, place: Array, sig_id: String, me: String, anyone: bool = false) -> Dictionary:
	var other: String = place[2]
	# (`asker` may name one of several before the signal: its own routes are known by it, the width is that of the nearest.)
	var next: String = bound(w, sig_id) if w.signals.has(sig_id) else me
	if me.is_empty(): me = next
	var all := anyone or is_wide(w, next)
	var holder: String = w.route_holder(other)
	if not holder.is_empty() and not _own(w, holder, sig_id, me) and (all or is_wide(w, bound(w, holder))):
		var last: Dictionary = w.signals[holder].route[-1]
		if last.edge != other or not _past_end(w, last, place[3], place[4]): return {route = holder}
	for sid: String in place[5]:
		if not w.signals[sid].route.is_empty() and not _own(w, sid, sig_id, me) and (all or is_wide(w, bound(w, sid))): return {route = sid}
	if not w.occupancy().has(other): return {}
	for t: Train in w.active_trains():
		if t.id != me and (all or is_wide(w, t.id)) and t.path.any(func(p): return p.edge == other) and reaches(w, t, other, place[3], place[4]): return {train = t.id}
	return {}

## Whether a train is wider than the list of close tracks is made for. One that is not known is.
static var _kinds := {}   # stock_kind -> bool
static func is_wide(w, id: String) -> bool:
	if not w.trains.has(id): return true
	var kind: String = w.trains[id].stock_kind
	var known = _kinds.get(kind)
	if known == null:
		# (A kind that is not ported is the game's first MEMU, which is narrow. A ported one the stock does not list is not known.)
		var choice := kind.trim_prefix("ported:")
		known = kind.begins_with("ported:") and (choice not in Stock.CHOICES or Stock.half_width(choice) > Close.HALF)
		var more := _kinds.duplicate(); more[kind] = known; _kinds = more # (never written in place: a forecast on another thread may read it)
	return known

## The train a signal's route is for: the one that took it; else the next to come, which is the nearest before the signal
## on its own edge, or the one for which the route that leads there is. "" if none is found.
static func bound(w, sid: String) -> String:
	for i in 32:
		var sig: Dictionary = w.signals[sid]
		if not sig.route.is_empty() and not str(sig.owner).is_empty(): return str(sig.owner)
		if w.occupancy().has(sig.edge):
			var found := ""; var nearest := INF
			for t: Train in w.active_trains():
				if t.path.is_empty() or t.path[0].edge != sig.edge or t.path[0].dir != sig.dir: continue
				var off: float = (sig.s - t.head_s) * sig.dir
				if off >= 0.0 and off < nearest: nearest = off; found = t.id
			if not found.is_empty(): return found
		var before: String = w.route_holder(sig.edge)
		if before.is_empty() or w.signals[before].destination != sid: return ""
		sid = before
	return ""

## The first of these that keeps a route from `sig` along `edges` out: {} or {route} or {train, edge}.
static func first(w, sig: Dictionary, edges: Array) -> Dictionary:
	var here := places(w, sig, edges)
	if here.is_empty(): return _beyond_for_wide(w, sig, edges[-1])
	var me := asker(w, sig)
	for place in here:
		var by := taken(w, place, sig.id, me)
		if not by.is_empty():
			by.edge = place[2]
			return by
	return _beyond_for_wide(w, sig, edges[-1])

## A wide train may be led to a signal whose route was set for a narrow one that then went another way, with another narrow
## one let in beside it. So the places on the routes that already lead on from the end of this one are asked too.
static func _beyond_for_wide(w, sig: Dictionary, last: Dictionary) -> Dictionary:
	if not w._fouls.has("wide"): return {}
	var me := bound(w, sig.id)
	if not is_wide(w, me): return {}
	for i in 32:
		var ends: Array = w._signals_on.get(w._key(last.edge, last.dir), [])
		if ends.is_empty(): return {}
		var next: Dictionary = w.signals[ends[0]]
		if next.route.is_empty() or not str(next.owner).is_empty(): return {}
		var by := _wide_taken_on(w, next, me)
		if not by.is_empty(): return by
		last = next.route[-1]
	return {}

## Who has the other track at a place for wide trains on the route set at `sig`, whatever the width: {} or as `first`.
static func _wide_taken_on(w, sig: Dictionary, me: String) -> Dictionary:
	for place in places(w, sig, sig.route):
		if place.size() <= WIDE: continue
		var by := _taken_wide(w, place, sig.id, me, true)
		if not by.is_empty():
			by.edge = place[2]
			return by
	return {}

## A route is let in beside another at a place for wide trains because both are for narrow ones. If the train of one leaves the
## map before it has used its route, the next to come may be wide, or is not known. So whenever the trains on the map are
## others than before (or a save was loaded), such a route is taken back: first those for nobody known, then those for a wide
## train. Nobody is running up to it: the train that is gone stood between. A new route is asked for as any other.
static func drop_left_open(w) -> void:
	if w._active_trains == w._wide_seen: return
	w._wide_seen = w._active_trains.duplicate()
	for known in [false, true]:
		for sig: Dictionary in w.routed_signals():
			if sig.route.is_empty() or not str(sig.owner).is_empty() or not places(w, sig, sig.route).any(func(p): return p.size() > WIDE): continue
			var id := bound(w, sig.id)
			if id.is_empty() == known or not is_wide(w, id) or _wide_taken_on(w, sig, id).is_empty(): continue
			sig.cleared = false; sig.route = []; sig.destination = ""; sig.cancel_pending = false
			w._claims_dirty = true
			w._native_signal(sig)

## A route of the asking train itself, still behind it or leading to the signal that asks.
static func _own(w, holder: String, sig_id: String, me: String) -> bool:
	var sig: Dictionary = w.signals[holder]
	return holder == sig_id or sig.destination == sig_id or not me.is_empty() and sig.owner == me

## Whether `t` is within the metres from..to of `edge`, or comes there before its next signal.
static func reaches(w, t: Train, edge: String, from: float, to: float) -> bool:
	if on_it(w, t, edge, from, to): return true
	var head: Dictionary = t.path[0]
	if head.edge != edge or not (from > t.head_s if head.dir > 0 else to < t.head_s): return false
	for sid: String in w._signals_on.get(w._key(edge, head.dir), []):
		var s: float = w.signals[sid].s
		if (s - t.head_s) * head.dir >= 0.0 and after(from, to, head.dir, s): return false
	return true

## Whether t may change ends where it stands: not while another has the other track at a place it
## could then run onto without asking for a route (one behind it, before the first signal that way).
## Its driver asks again; a route across is free again once its train has passed.
static func may_turn(w, t: Train) -> bool:
	if w._fouls.is_empty() or t.path.is_empty(): return true
	var tail: Dictionary = t.locate_behind(w.graph, t.length)
	if tail.is_empty(): return true
	if not _leaves_none_open(w, t): return false
	if not w._fouls.on.has(tail.edge): return true
	var turned := Train.new(t.id, 0.0)
	turned.path = [{edge = tail.edge, dir = -int(tail.dir)}]; turned.head_s = float(tail.s)
	for place in w._fouls.on[tail.edge]:
		if reaches(w, turned, tail.edge, place[0], place[1]) and not taken(w, place, "", t.id).is_empty(): return false
	return true

## A route set before a narrow train may have been let in beside another narrow one, at a place for wide trains. If its train
## turned away from it, the next to come could be a wide one (as in drop_left_open): false while there is another on such a
## place. (Once it has turned, the route is for nobody known, and keeps the place as one for a wide train does.)
static func _leaves_none_open(w, t: Train) -> bool:
	if not w._fouls.get("wide", false) or is_wide(w, t.id): return true
	var edge: String = t.path[0].edge; var dir: int = t.path[0].dir; var s: float = t.head_s
	for i in 32:
		var next := ""; var nearest := INF
		for sid: String in w._signals_on.get(w._key(edge, dir), []):
			var off: float = (w.signals[sid].s - s) * dir
			if off >= 0.0 and off < nearest: nearest = off; next = sid
		if next.is_empty(): return true
		var sig: Dictionary = w.signals[next]
		if sig.route.is_empty() or not str(sig.owner).is_empty(): return true
		if not _wide_taken_on(w, sig, t.id).is_empty(): return false
		var last: Dictionary = sig.route[-1]
		edge = last.edge; dir = last.dir; s = w.graph.entry_s(edge, dir)
	return true

## Whether some of `t` is within the metres from..to of `edge`.
static func on_it(w, t: Train, edge: String, from: float, to: float) -> bool:
	var left: float = t.length
	for i in t.path.size():
		var seg: Dictionary = t.path[i]
		var start: float = t.head_s if i == 0 else w.graph.exit_s(seg.edge, seg.dir)
		var covered: float = minf(left, t._available_behind(w.graph, i))
		var end: float = start - seg.dir * covered
		if seg.edge == edge and minf(start, end) <= to and maxf(start, end) >= from: return true
		left -= covered
	return false

## What the rule can only answer by keeping a track shut, for the map to mend:
## `stand`: a train of LENGTH standing at a platform, up to its signal, keeps the other track shut;
## `wait`: the same for one that waits before a signal elsewhere;
## `automatic`: a place in the block of a signal that still sets its own route (to_be_cleared; none is left
## once set_fouls has run).
## [[edge, from, to, other, from, to, signal], ...]. `wide`: the places for wide trains instead of the others.
const LENGTH := 620.0
static func check(w, wide: bool = false) -> Dictionary:
	var stand := []; var wait := []; var automatic := []
	for sid: String in to_be_cleared(w):
		for o in w.route_options(sid):
			for place in places(w, w.signals[sid], o.edges).filter(func(p): return (p.size() > WIDE) == wide): automatic.append([w.signals[sid].edge, 0.0, 0.0] + place.slice(2, 5) + [sid])
	var platforms := {}
	for st: Dictionary in w.stations:
		for road: String in st.platform_tracks: platforms[road] = str(st.code)
	for edge: String in w._fouls.on:
		for place in w._fouls.on[edge]:
			if (place.size() > WIDE) != wide: continue
			var sid := _kept(w, edge, place[0], place[1], platforms.has(edge))
			if not sid.is_empty(): (stand if platforms.has(edge) else wait).append([edge] + place.slice(0, 5) + [sid])
	return {stand = stand, wait = wait, automatic = automatic}

## The signal at which a train of LENGTH, standing on `edge` as trains stand there, is or can come
## where the metres from..to are; "" if there is none.
static func _kept(w, edge: String, from: float, to: float, platform: bool) -> String:
	for dir in [1, -1]:
		for sid: String in w._signals_on.get(w._key(edge, dir), []):
			var s: float = w.signals[sid].s
			var tail: float = s - dir * LENGTH
			if platform:
				var room: Vector2 = preload("res://sim/berth_clearance.gd").limits(w, edge, true)
				if room.y <= room.x: room = preload("res://sim/berth_clearance.gd").limits(w, edge, false) # no face there
				tail = (room.x + room.y) * .5 - dir * minf(LENGTH, room.y - room.x) * .5
			if from < maxf(s, tail) and to > minf(s, tail): return sid
	return ""

## Pairs of roads of one station that cannot both hold such a train: [[code, a, b], ...].
static func station_roads(w, on: Dictionary) -> Array:
	var out := []; var said := {}
	for st: Dictionary in w.stations:
		for a: String in st.platform_tracks:
			for place in on.get(a, []):
				if place.size() > WIDE: continue
				var b: String = place[2]
				if b not in st.platform_tracks or said.has(a + "|" + b) or said.has(b + "|" + a): continue
				if not _kept(w, a, place[0], place[1], true).is_empty() and not _kept(w, b, place[3], place[4], true).is_empty():
					said[a + "|" + b] = true
					out.append([st.code, a, b])
	return out
