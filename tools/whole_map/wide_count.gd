extends RefCounted
## How often the rule for wide trains (sim/fouling.gd, the second list of close tracks) makes itself felt while a railway runs:
## who is kept waiting at a place that is shut for that rule only, by whom and how long; and which routes were taken back because
## the train they were set for has gone (seen if the route was there at the last look, up to EVERY before). Looks on, changes nothing. tools/whole_map/watch_wide.gd runs a day with it.
const F := preload("res://sim/fouling.gd")
const EVERY := 10.0 # simulated seconds between two looks

var kept := {}   # "train|signal|by" -> {from, seconds, track, reasons}
var backs := []  # [time, signal, the train that has gone]
var forbidden := {} # what must never be: "BODIES|train|train|track", "ROUTE|signal|train|by|track" -> [first seen, looks]
var met := {}    # trains with a wide one at such a place, told apart as they come: how many times the rule was asked at all
var looks := 0
var spent := 0    # microseconds in all looks
var _wide_routes := {}
var _next := -INF
var _open := {}  # signal with a route at a wide place that names no train -> the train it is for, at the last look
var _there := {} # trains running at the last look

func look(w: RailWorld) -> void:
	var now: float = w.clock_seconds()
	var gone := false
	for id: String in _there:
		if not w.trains.has(id) or w.trains[id].lifecycle != "active": gone = true; break
	if now < _next and not gone: return
	if gone:
		for sid: String in _open:
			var who: String = _open[sid]
			if _there.has(who) and (not w.trains.has(who) or w.trains[who].lifecycle != "active") and w.signals[sid].route.is_empty(): backs.append([w.clock_text(), sid, who])
	_there = {}
	for t: Train in w.active_trains(): _there[t.id] = true
	if now < _next: return
	_next = now + EVERY; looks += 1
	if w._fouls.is_empty(): return # no two tracks of this railway lie close
	var began := Time.get_ticks_usec()
	_open = {}
	for sig: Dictionary in w.routed_signals():
		if sig.route.is_empty() or not str(sig.owner).is_empty() or not _has_wide(w, sig): continue
		var who: String = F.bound(w, sig.id)
		if who != "": _open[sig.id] = who
	_waits(w)
	_forbidden(w)
	spent += Time.get_ticks_usec() - began

## Whether a place for wide trains lies on the route set at `sig`. It hangs on the track alone, so it is kept.
func _has_wide(w: RailWorld, sig: Dictionary) -> bool:
	var key := "%s>%s" % [sig.id, sig.destination]
	if not _wide_routes.has(key): _wide_routes[key] = F.places(w, sig, sig.route).any(func(p): return p.size() > F.WIDE)
	return _wide_routes[key]

func _waits(w: RailWorld) -> void:
	for id: String in w.dispatcher().states:
		var state: Dictionary = w.dispatcher().states[id]
		if str(state.get("status", "")) != "blocked" or not w.trains.has(id) or w.trains[id].speed > .1 or not w.signals.has(str(state.get("signal_id", ""))): continue
		var sig: Dictionary = w.signals[state.signal_id]
		var by := {}
		for a: Dictionary in state.get("alternatives", []):
			if not a.has("option"): continue
			for place: Array in F.places(w, sig, a.option.edges):
				if place.size() <= F.WIDE: continue
				var taken: Dictionary = F.taken(w, place, sig.id, id)
				if not taken.is_empty(): by[str(taken.get("train", F.bound(w, taken.route) if taken.has("route") else ""))] = str(place[2])
		for who: String in by:
			var key := "%s|%s|%s" % [id, sig.id, who]
			if not kept.has(key): kept[key] = {from = w.clock_text(), seconds = 0.0, track = by[who], reasons = {}}
			kept[key].seconds += EVERY
			kept[key].reasons[str(state.get("reason", "")).left(80)] = true

## What the rule forbids, looked for by itself: two trains at a place for wide trains at once, one of them wide, by where their
## bodies are; and a route over such a place that nobody has taken yet, for a train or beside one that is wide, with the other
## track taken.
func _forbidden(w: RailWorld) -> void:
	var on: Dictionary = w._fouls.on
	var bodies := {} # edge -> trains
	for t: Train in w.active_trains():
		for seg: Dictionary in t.path:
			if not bodies.has(seg.edge): bodies[seg.edge] = {}
			bodies[seg.edge][t.id] = t
	for edge: String in bodies:
		for place: Array in on.get(edge, []):
			if place.size() <= F.WIDE: continue
			for t: Train in bodies[edge].values():
				if not F.on_it(w, t, edge, place[0], place[1]): continue
				if F.is_wide(w, t.id): met["%s|%s|%s" % [t.id, edge, place[2]]] = true
				for o: Train in bodies.get(place[2], {}).values():
					if t.id < o.id and (F.is_wide(w, t.id) or F.is_wide(w, o.id)) and F.on_it(w, o, place[2], place[3], place[4]): _seen(w, "BODIES|%s|%s|%s" % [t.id, o.id, edge])
	for sid: String in _open:
		var sig: Dictionary = w.signals[sid]
		for place: Array in F.places(w, sig, sig.route):
			if place.size() <= F.WIDE: continue
			var by: Dictionary = F.taken(w, place, sid, _open[sid])
			if not by.is_empty(): _seen(w, "ROUTE|%s|%s|%s|%s" % [sid, _open[sid], by.get("train", by.get("route", "")), place[2]])

func _seen(w: RailWorld, what: String) -> void:
	if not forbidden.has(what): forbidden[what] = [w.clock_text(), 0]
	forbidden[what][1] += 1

func told() -> PackedStringArray:
	var rows := kept.keys(); rows.sort_custom(func(a, b): return kept[a].seconds > kept[b].seconds or (kept[a].seconds == kept[b].seconds and a < b))
	var who := {}
	for k: String in rows: who[k.get_slice("|", 0)] = true
	var out := PackedStringArray(["WIDE %d looks (%.1f s); %d trains kept waiting where a wide train has part in it, %d waits, the longest %.1f min; %d routes taken back, their train gone; %d passages of a wide train at such a place, %d times what the rule forbids" % [looks, spent * 1e-6, who.size(), rows.size(), 0.0 if rows.is_empty() else kept[rows[0]].seconds / 60.0, backs.size(), met.size(), forbidden.size()]])
	for k: String in rows.slice(0, 40): out.append("WIDE WAIT %s from %s, %d s, beside %s: %s" % [k, kept[k].from, kept[k].seconds, kept[k].track, " / ".join(kept[k].reasons.keys())])
	for b: Array in backs.slice(0, 40): out.append("WIDE BACK %s %s, was for %s" % b)
	for k: String in forbidden.keys().slice(0, 40): out.append("WIDE FORBIDDEN %s from %s, %d looks" % [k, forbidden[k][0], forbidden[k][1]])
	return out
