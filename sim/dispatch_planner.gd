extends RefCounted
## Route alternatives and downstream admission. Topology is cached, occupation isn't.
const Policy := preload("res://sim/priority_dispatch.gd")
const Resources := preload("res://sim/dispatch_resources.gd")
const Precedence := preload("res://sim/precedence.gd")
const Frames := preload("res://sim/line_frames.gd")
const Reversal := preload("res://sim/reversal.gd")
const SideLine := preload("res://sim/side_line.gd")
const MAX_EXIT_LOOKAHEAD := 8
## How far ahead (s) a higher-category opposing train is protected on a single line.
const HIGHER_HORIZON := 900.0
## A train standing this long for a road across a single line is "blocked" for
## the unblocker rule below (seconds).
const UNBLOCK_AFTER := 300.0
## mutual_lock: a far-station train leaving within this many seconds ends the lock.
const LOCK_CLEARS_WITHIN := 180.0
var _section_ends := {}
var _section_extents := {}
var _outbound_sections := {}
var _evaluating := false
var _claim_cache := {}
var _approach_cache := {}
## Each train's _committed_routes, and the routed signals' routes by owner in the
## order routed_signals() lists them, kept while what they are made from cannot
## change (perf, exact; 5 Dec 2026: on the new day one candidates() call asked for
## the committed routes of every running train several times over, each walking
## every routed signal, and a slice decides up to eleven trains: steps of 20-70 ms).
## They read the train's approach chain and next signal, the signals' routes,
## owners and aspects, occupancy and the points: nothing moves inside a dispatcher
## slice (RailWorld.dispatch_memo) and every signal write there counts in
## `_memo_writes`, which also moves on at each slice, so with the memos on they are
## kept for `_committed_writes` == `_memo_writes`. Otherwise only inside one
## candidates() call (_evaluating), which sets, releases or hands over no route
## (as _claim_cache and _approach_cache already rely on).
## The same holds for _exit_segments.
var _committed_cache := {}
var _owned_routes = null
var _segments_cache := {}
var _committed_writes := -1

## Whether the answers above may be kept now (and those of an earlier slice or
## after a signal write are dropped).
func _kept(w) -> bool:
	if w._memo_on:
		if _committed_writes!=w._memo_writes:
			_clear_kept();_committed_writes=w._memo_writes
		return true
	return _evaluating

## For a caller that goes through many trains while nothing changes, outside the dispatcher's
## slice (services entering: WayOut.shut_in): what _committed_routes reads is kept in between.
func begin_kept(w) -> void:
	if w._memo_on or _evaluating:return
	_clear_kept();_claim_cache.clear();_approach_cache.clear();_evaluating=true;_keeping=true
func end_kept(_w) -> void:
	if not _keeping:return
	_clear_kept();_claim_cache.clear();_approach_cache.clear();_evaluating=false;_keeping=false
var _keeping := false

func _clear_kept() -> void:
	_committed_cache.clear();_owned_routes=null;_segments_cache.clear()

## For each station a single line in t's path and committed routes runs to, the
## first such segment in that order ({code: segment}): the one the walks of
## path+committed below stop at for that station (perf, exact; kept as
## _committed_routes is, see _kept).
func _exit_segments(w,t: Train) -> Dictionary:
	var kept:=_kept(w)
	if kept:
		var known=_segments_cache.get(t.id)
		if known!=null:return known
	var result:={}
	for segment in t.path+_committed_routes(w,t):
		var section: String=w.single_line_sections.get(segment.edge,"")
		if section.is_empty():continue
		var code=_exit_station(w,section,segment.dir).get("code","")
		if not result.has(code):result[code]=segment
	if kept:_segments_cache[t.id]=result
	return result

## The trains a walk over every train's path and committed routes can concern (perf,
## exact; 26 Dec 2026). A decision asked each of some ninety running trains for its
## committed routes, only to find the few with a single line to one station, or a road
## of it, among them: 2 to 6 ms of a step of the dispatcher, and again after every route
## it set. The native mirror now names those few (RailTrack.trains_through) in the order
## of active_trains(): every train the walk could take anything from, perhaps one or two
## more, never fewer. The walks below are unchanged and still decide; the trains left out
## are ones they passed over without a trace. Only while the slice's memos are on (mirror
## live, nothing moves); otherwise every train, as before.
var _masks := {}
var _masks_core := 0
var _near_lists := {}
var _near_writes := -1

## Those with a road of `st`, or a single line that runs to it.
func trains_near(w, st: Dictionary) -> Array:
	if not w._memo_on: return _through_at_entry(w, _mask(w, "station|" + str(st.code), [st.code], [])) if w._entering else w.active_trains()
	return _trains_through(w, _mask(w, "station|" + str(st.code), [st.code], []), null)

## Those anywhere on a connected part of the single lines (way_out.gd): on a road of one of
## `codes`, or on a single line that runs to one or is one of `sections`; and `also`, whose
## place the caller is about to change.
func trains_on_part(w, key: String, codes: Array, sections: Array, also: Train) -> Array:
	if not w._memo_on: return _through_at_entry(w, _mask(w, "part|" + key, codes, sections)) if w._entering else w.active_trains()
	return _trains_through(w, _mask(w, "part|" + key, codes, sections), also)

## The same while services enter (28 Dec 2026: a start at Shoranur walked all 124 trains, 0.45 s):
## the mirror still has the railway as it was just before. Since then no train has moved and no
## route has changed; trains have only left it, or come onto it, and those are added.
func _through_at_entry(w, mask: int) -> Array:
	var before := {}
	for x: Train in w._active_trains: before[x.id] = false
	for i in w._core.trains_through(mask, w._memo_writes, 25000.0 if w._native_geographic else 5000.0):
		before[w._active_trains[i].id] = true
	return w.active_trains().filter(func(x): return before.get(x.id, true))

func _mask(w, key: String, codes: Array, sections: Array) -> int:
	if w._core.get_instance_id() != _masks_core:_places(w)
	var known = _masks.get(key)
	if known != null: return known
	var edges := PackedStringArray(); var dirs := PackedInt32Array()
	for code: String in codes:
		for state: Array in _states_at.get(code, []):
			edges.append(state[0]); dirs.append(state[1])
	for section: String in sections:
		for id: String in _states_on.get(section, []):
			edges.append(id); dirs.append(0)
	_masks[key] = w._core.add_mask(edges, dirs)
	return _masks[key]

## The platform roads of `st` alone.
func _roads_mask(w, st: Dictionary) -> int:
	if w._core.get_instance_id() != _masks_core:_places(w)
	var known = _masks.get("roads|" + str(st.code))
	if known != null: return known
	var dirs := PackedInt32Array(); dirs.resize(st.platform_tracks.size())
	_masks["roads|" + str(st.code)] = w._core.add_mask(PackedStringArray(st.platform_tracks), dirs)
	return _masks["roads|" + str(st.code)]

## For a new mirror: the edges of each single line, and by station its roads and the
## single-line edges that run to it, each with the direction (0: both). Layout only.
var _states_at := {}
var _states_on := {}
func _places(w) -> void:
	_masks_core = w._core.get_instance_id(); _masks.clear(); _near_writes = -1
	_states_at.clear(); _states_on.clear()
	w._core.set_gates(PackedStringArray(gates(w).keys()))
	var put := func(code: String, id: String, dir: int) -> void:
		if not _states_at.has(code): _states_at[code] = []
		_states_at[code].append([id, dir])
	for id: String in w.single_line_sections:
		var section: String = w.single_line_sections[id]
		if section.is_empty(): continue
		if not _states_on.has(section): _states_on[section] = []
		_states_on[section].append(id)
		for dir in [1, -1]:put.call(_exit_station(w, section, dir).get("code", ""), id, dir)
	for st: Dictionary in w.stations:
		for road: String in st.platform_tracks:put.call(st.code, road, 0)

## Works out, before play, what the decisions ask of the layout the first time a train
## comes to each place (game/simulation_warmup.gd; 26 Dec 2026: first questions made steps
## of 10 to 40 ms in the first minutes of a journey). Layout only: the same answers
## whenever they are made. The distances' own cache is left as it was found: which stop
## came first to a key of it is part of the railway's history.
func warm(w) -> void:
	if w._core == null or not w._mirror_fits(): return
	_places(w)
	var was_new: bool = w._route_distances == null or w._route_distances.cache.is_empty()
	const Berths := preload("res://sim/receiving_berths.gd")
	for st: Dictionary in w.stations:
		_mask(w, "station|" + str(st.code), [st.code], [])
		_roads_mask(w, st)
		for dir in [1, -1]:_outbound_single(w, st, dir)
	if not _network(w): return
	for st: Dictionary in w.stations:
		for row: Array in _ends_by_station(w).get(st.code, []):Berths.arrival_direction(w, st, row[0], row[2])
		var part: Dictionary = way_out._part(w, self, st.code)
		if not part.is_empty():_mask(w, "part|" + str(part.key), part.stations.keys(), part.sections.keys())
	preload("res://sim/yard_turn.gd").warm(w)
	if was_new and w._route_distances != null:w._route_distances.cache.clear()

## The same tables for another planner of the same railway (future_clearance.gd's).
func share_layout(other) -> void:
	for table: String in ["_section_ends", "_section_extents", "_outbound_sections", "_adjacent_cache", "_station_ends", "_station_ends_key", "_gates", "_gates_key"]:other.set(table, get(table))

func _trains_through(w, mask: int, also: Train) -> Array:
	if _near_writes != w._memo_writes:
		_near_writes = w._memo_writes; _near_lists.clear()
	var kept = _near_lists.get(mask) if also == null else null
	if kept != null: return kept
	var active: Array = w.active_trains()
	var found: PackedInt32Array = w._core.trains_through(mask, w._memo_writes, 25000.0 if w._native_geographic else 5000.0)
	if also != null:
		var own := active.find(also)
		if own >= 0 and not found.has(own): found.insert(found.bsearch(own), own)
	var result: Array = []
	result.resize(found.size())
	for i in found.size(): result[i] = active[found[i]]
	if also == null: _near_lists[mask] = result
	return result

func candidates(w, t: Train, signal_id: String, platform: String = "") -> Array:
	var result: Array = []
	if t.timetable == null: return result
	_evaluating=true;_claim_cache.clear();_approach_cache.clear()
	if not w._memo_on:_clear_kept()
	var stop: Dictionary = t.timetable.stop_ahead()
	var booked_station: Dictionary=Policy.station(w,stop.block)
	var flexible_terminal: bool=w.scenery.get("geographic",false) and booked_station.get("platform_details",{}).get(stop.block,{}).get("platform_width",0)>0
	var options: Array = w.route_options(signal_id)
	_siblings = options; _siblings_at = signal_id
	# (A third line beside the double line, worked both ways: sim/side_line.gd.)
	var beside: bool = w.dispatcher().rules.get("third_line", true) and SideLine.any(w)
	var preferred: Dictionary = Policy.choose_platform(w, t, options, stop, signal_id)
	# The booked call's station code, read once (perf, exact: the walk below asked
	# Policy.station for it again for every option; `stop` is not written in it).
	var booked_code = booked_station.get("code", "")
	var starts := {} if options.is_empty() or preload("res://sim/depot_starts.gd").positioning(t) else preload("res://sim/depot_starts.gd").start_roads(w, Policy.station_ahead(w, options))
	for option in options:
		var last: Dictionary = option.edges[-1]
		var st: Dictionary = Policy.station(w, last.edge)
		var goal := stop.duplicate()
		var changes_stop := false
		var reason := ""
		var cost: float = option.cost * .001
		var hold := {}
		var future = w.dispatcher().future_clearances
		var promised: String=future.assigned(t,st.get("code",""))
		var stopping: bool = not st.is_empty() and last.edge in st.get("platform_tracks", []) and booked_code == st.code
		if not st.is_empty() and preload("res://sim/berth_clearance.gd").capacity(w,last.edge,stopping)<t.length:
			# A cabin's running road: the room towards its own signal (berth_clearance.room_toward).
			if stopping or not (st.get("cabin",false) and preload("res://sim/berth_clearance.gd").room_toward(w,last.edge,last.dir)>=t.length or preload("res://sim/berth_clearance.gd").passes(w,st,last.edge,last.dir,t.length)):
				reason="Formation is too long to wait clear of signals and points on this road"
		if stopping:
			if st.get("platform_details", {}).get(last.edge, {}).get("platform_width", 1) <= 0: reason = "No passenger platform on this road"
			if preload("res://sim/berth_clearance.gd").capacity(w,last.edge) < t.length: reason = "Formation is too long for this road's clear platform length"
		if stopping and (flexible_terminal or t.timetable.index < t.timetable.stops.size()-1 or platform==last.edge):
			goal.block = last.edge
			goal.s = preload("res://sim/berth_clearance.gd").marker(w,t,last.edge,last.dir)
			changes_stop = true
			if not platform.is_empty() and last.edge != platform: reason = "Operator assigned " + platform
		elif not platform.is_empty() and stopping and last.edge != platform:
			reason = "Operator assigned " + platform
		if stopping and reason.is_empty():reason=preload("res://sim/berth_clearance.gd").reason(w,t,last.edge,goal.s,last.dir)
		# An empty rake out of a depot takes only the platform chosen for it.
		if stopping and reason.is_empty() and t.depot.get("phase","")=="positioning" and (preferred.is_empty() or preferred.option.destination!=option.destination):
			reason="Empty rake from the depot waits for a free platform"
		var distance: float = w._stop_distance(last.edge, last.dir, w.graph.entry_s(last.edge, last.dir), goal, [])
		# A plain loop, not a lambda per road (perf; the same test, stopping at the
		# same first match).
		for r in option.edges:
			if r.edge == goal.block and r.dir == goal.direction:
				distance = 0.0
				break
		# Every road leads to every call round the map: a way there must be a way for this
		# train (RailWorld._leads). At Nagercoil Jn a train for Tovalai found its line taken for
		# a moment and was sent round by Shoranur, 565 km (24 Dec 2026).
		var leads: bool = distance == 0.0 or (is_finite(distance) and w._leads(t, last.edge, last.dir, w.graph.entry_s(last.edge, last.dir), goal))
		if is_inf(distance): reason = "Cannot reach next call: " + stop.name
		elif not leads: reason = "That way to %s is %.0f km, round the map" % [stop.name, distance / 1000.0]
		var following_index: int=t.timetable.index+(1 if t.timetable.at_stop else 0)+1
		if stopping and following_index>=t.timetable.stops.size() and not preload("res://sim/turnround.gd").ends_on(w,t,st,last.edge,last.dir,option.edges):
			reason="Terminal platform must preserve the outgoing running line for depot clearance"
		if stopping and following_index<t.timetable.stops.size():
			var following: Dictionary=t.timetable.stops[following_index]
			# A reversing call: the following call is reached the other way, from where
			# the train's new head will stand (sim/reversal.gd).
			if Reversal.is_reversal(stop):
				if not Reversal.serves(w,t,last.edge,last.dir,following):reason="Road cannot reverse towards following call: "+following.name
			elif not w._leads(t,last.edge,last.dir,w.graph.entry_s(last.edge,last.dir),following):
				# An empty rake waits for one of the roads that do; its reason says so (several
				# lines only: the new day's audits read "cannot reach" as a wrong road taken).
				reason=("Empty rake from the depot waits for a platform that leads to " if t.depot.get("phase","")=="positioning" and _network(w) else "Road cannot reach following call: ")+following.name
		if beside and reason.is_empty(): reason = SideLine.strays(w, t, option, options, stop)
		# A call booked on the real platforms (`platforms`): another road only when
		# none of them can be had soon (each holds a train standing there).
		# (Nor the road a planned crossing has promised it: refused its booked road by the plan and
		# the promised one here, it stood for good. Rule plan_platform.)
		if stopping and reason.is_empty() and stop.has("platforms") and not (promised==last.edge and w.dispatcher().rules.get("plan_platform",false)) and not Policy.real_platform(st,last.edge,stop.platforms) and not (preferred.get("off_main",false) and preferred.option.destination==option.destination) and _booked_platform_ahead(w,t,st,stop,options):
			reason="Waiting for a booked platform (PF %s)" % ", ".join(stop.platforms.map(func(n):return str(n)))
		cost += distance * .00001
		if beside: cost += SideLine.cost(w, self, t, option)
		if starts.has(last.edge) and last.edge != str(stop.block): cost += preload("res://sim/depot_starts.gd").START_COST
		if not preferred.is_empty() and preferred.option.destination == option.destination:
			cost -= 1000
			hold = preferred.hold
		var physical: String = w.route_reason(signal_id, option.destination)
		if physical.is_empty() and w.disruptions != null: physical = w.disruptions.refuses_train(t, option)
		if not promised.is_empty() and last.edge!=promised: reason="Planned crossing platform: "+promised
		var protected: String=future.section_reason(w,t,option)
		if not protected.is_empty():reason=protected
		var blockers: Array = []
		# Whom it waits for, where one of the rules above keeps it: a wait nobody is named for is a
		# wait no ring is seen by (DispatchEngine._reconcile_waits, WayOut._ring).
		if not reason.is_empty() and leads:
			if not protected.is_empty() or reason.begins_with("Planned crossing platform"): blockers = future.partners(t)
			elif reason.begins_with("Waiting for a booked platform") or reason.begins_with("Empty rake from the depot waits for a"): blockers = _on_roads(w, t, st, stop.get("platforms", []) if reason.begins_with("Waiting") else [])
		if not physical.is_empty() and reason.is_empty():
			reason = physical
			blockers = Resources.blockers(w, signal_id, option)
		var admission := {}
		if reason.is_empty():
			admission = admission_reason(w, t, option)
			if not admission.is_empty():
				reason = admission.reason
				blockers = admission.get("blockers", [])
		# A junction onto a single line out on plain line ahead (several lines only):
		# the train leaves here only with the junction's route set for it too.
		var gate := {}
		if reason.is_empty() and not gates(w).is_empty():
			gate = gate_ahead(w, t, option)
			if not gate.is_empty():
				var refused := gate_reason(w, t, gate)
				if not refused.is_empty():
					reason = refused.reason
					blockers = refused.get("blockers", [])
					gate = {}
		var entry := {destination=option.destination, option=option, cost=cost,
			stop=goal if changes_stop else {}, hold=hold, reason=reason, blockers=blockers,
			eligible=leads, available=reason.is_empty()}
		if not gate.is_empty(): entry.gate = gate
		result.append(entry)
	_evaluating=false;_claim_cache.clear();_approach_cache.clear();_siblings=[]
	if not w._memo_on:_clear_kept()
	result.sort_custom(func(a,b): return a.cost < b.cost if a.cost != b.cost else a.destination < b.destination)
	return result

## Junction gates (several lines only; docs/new-line-dispatch.md): a controlled
## signal out on plain line, not at a station's roads, whose routes run onto a
## single line (Punkunnam's junction home MGK_PNQ_U7-H onto the Guruvayur branch).
## A train waiting there stands within the junction's points' clearance and fouls
## the way off the single line, so it must not come up to it unless the junction
## route can be set for it at once: it is decided at the controlled signal before
## (Thrissur's starters) and both routes are set together. {signal: section}; empty
## on a railway of the coast and Kottayam lines (no frame network). Topology only.
var _gates := {}
var _gates_key: Array = []
var _gate_calls := {}

const _NO_GATES := {}
func gates(w) -> Dictionary:
	# Today's railway (no frame network): none, at once (this is asked on hot paths).
	var frames = w.scenery.get("frames")
	if frames == null or frames.is_empty() or not frames[0].has("net"): return _NO_GATES
	var key: Array = [w.graph.edges.size(), w.signals.size(), w.single_line_sections.size()]
	if key == _gates_key: return _gates
	_gates_key = key
	_gates = {}
	_gate_calls = {}
	for sid: String in w.signals:
		if w.is_automatic(sid): continue
		var sig: Dictionary = w.signals[sid]
		if w.single_line_sections.has(sig.edge) or not Frames.platform_station(w, sig.edge).is_empty(): continue
		for option in w.route_options(sid):
			for e in option.edges:
				var section: String = w.single_line_sections.get(e.edge, "")
				if not section.is_empty():
					_gates[sid] = section
					break
			if _gates.has(sid): break
	return _gates

## The gate a route option leads up to through automatic signals only, when the
## train is bound onto its single line there: {signal, destination, option,
## section, entry, chain (the roads from here up to the gate)}, or {}.
func gate_ahead(w, t: Train, option: Dictionary) -> Dictionary:
	var g := gates(w)
	var d: String = option.destination
	var chain: Array = option.edges.duplicate()
	for _i in 16:
		if g.has(d) or not w.signals.has(d) or not w.is_automatic(d): break
		var options: Array = w.route_options(d)
		if options.size() != 1: return {}
		chain.append_array(options[0].edges)
		d = options[0].destination
	if not g.has(d): return {}
	var into := _gate_option(w, t, d)
	if into.is_empty(): return {}
	var result: Dictionary = into.duplicate()
	result.chain = chain
	return result

## The route from gate `x` onto its single line that takes t to its first call
## beyond the gate, when no route from it that stays off the single line can: {}
## otherwise (not bound there). Kept per train, gate, call and place.
func _gate_option(w, t: Train, x: String) -> Dictionary:
	var tt = t.timetable
	if tt == null or t.path.is_empty(): return {}
	# (The very place of its head, not the metre: a call can lie within it.)
	var key := [t.id, tt.get_instance_id(), x, tt.index, tt.at_stop, t.path[0].edge, int(t.path[0].dir), t.head_s, tt.stops[mini(tt.index + (1 if tt.at_stop else 0), tt.stops.size() - 1)].block]
	if _gate_calls.has(key): return _gate_calls[key]
	if _gate_calls.size() > 512: _gate_calls.clear()
	var result := {}
	var sig: Dictionary = w.signals[x]
	var to_gate: float = w._stop_distance(t.path[0].edge, t.path[0].dir, t.head_s, {block = sig.edge, direction = sig.dir, s = sig.s}, [])
	var call := {}
	if is_finite(to_gate):
		for i in range(tt.index + (1 if tt.at_stop else 0), tt.stops.size()):
			var stop: Dictionary = tt.stops[i]
			var d: float = w._stop_distance(t.path[0].edge, t.path[0].dir, t.head_s, stop, [])
			if is_inf(d) or d > to_gate:
				call = stop
				break
	if not call.is_empty():
		var section: String = _gates[x]
		var avoids := false
		for option in w.route_options(x):
			var last: Dictionary = option.edges[-1]
			var reaches := false
			for e in option.edges:
				if e.edge == call.block and e.dir == int(call.direction): reaches = true
			if not reaches: reaches = w._leads(t, last.edge, last.dir, w.graph.entry_s(last.edge, last.dir), call)
			if not reaches: continue
			var entry := {}
			for e in option.edges:
				if w.single_line_sections.get(e.edge, "") == section:
					entry = e
					break
			if entry.is_empty(): avoids = true
			elif result.is_empty(): result = {at = x, destination = option.destination, option = option, section = section, entry = entry}
		if avoids: result = {}
	_gate_calls[key] = result
	return result

## Why the train may not run up to the gate now, or {}: the roads up to it hold
## another train, the junction route cannot be set (the single line is in use the
## other way, its first block is occupied), or the single line cannot admit it
## (no road for it beyond: admission_reason for the junction route).
func gate_reason(w, t: Train, gate: Dictionary) -> Dictionary:
	var occ: Dictionary = w.occupancy()
	for e in gate.chain:
		var holder: String = occ.get(e.edge, "")
		if not holder.is_empty() and holder != t.id:
			return {reason = "Expect a wait: %s is between here and the junction at %s" % [holder, gate.at], blockers = [{train = holder, kind = "junction_approach", resource = gate.at}]}
	var physical: String = w.route_reason(gate.at, gate.destination)
	if not physical.is_empty():
		var blockers: Array = Resources.blockers(w, gate.at, gate.option)
		return {reason = "Expect a wait for the junction at %s: %s" % [gate.at, physical], blockers = blockers}
	var admission := admission_reason(w, t, gate.option)
	if not admission.is_empty():
		return {reason = "Expect a wait for the junction at %s: %s" % [gate.at, admission.reason], blockers = admission.get("blockers", [])}
	return {}

## The junction route a train has been given ahead of it (set with its approach,
## above): the gate's route, when every route from the train's next signal up to
## the gate is set, held by no other train and no other train stands on it.
func gate_committed(w, t: Train) -> Array:
	var g := gates(w)
	if g.is_empty() or t.path.is_empty(): return []
	var ns: Dictionary = w.next_signal(t)
	if ns.is_empty(): return []
	var occ: Dictionary = w.occupancy()
	var s: String = ns.id
	for _i in 16:
		var sig: Dictionary = w.signals[s]
		var route: Array = sig.route
		var onward: String = sig.destination
		if route.is_empty() and w.is_automatic(s) and not g.has(s):
			# An automatic signal at danger (the block beyond still occupied).
			var options: Array = w.route_options(s)
			if options.size() != 1: return []
			route = options[0].edges
			onward = options[0].destination
		if route.is_empty() or sig.owner not in ["", t.id]: return []
		for e in route:
			if occ.get(e.edge, t.id) != t.id: return []
		if g.has(s): return route
		if not w.signals.has(onward): return []
		s = onward
	return []

## A railway of several lines (a frame network): the rules below apply only there,
## so the coast and Kottayam lines are dispatched exactly as before.
static func _network(w) -> bool:
	var frames: Array = w.scenery.get("frames", [])
	return not frames.is_empty() and frames[0].has("net")

## The coast's own single lines south of Ernakulam (Ernakulam-Ambalappuzha,
## Thiruvananthapuram-Eraniel) and their stations: the several-lines rules
## (keep_crossing_road, alternate, other_side_road, station_count) are not applied
## there, and the planned successions (future_clearance.gd) still are, so those
## lines are dispatched as before on a railway of several lines too. With them
## the new day's first trials stood 45 minutes and more there (keep a road at
## Ezhupunna, a road kept at Kazhakuttam and Murukkumpuzha; 5 Dec 2026).
static var _old_memo := {}
static func old_coast_section(w, section: String) -> bool:
	var key := "%d|%s" % [w.get_instance_id(), section]
	if _old_memo.has(key): return _old_memo[key]
	var old := false
	for e: String in w.single_line_sections:
		if w.single_line_sections[e] != section: continue
		var s := float(w.graph.edges[e].get("chainage_start", 0.0))
		old = Frames.slot(s) == 0 and s >= 0.0
		break
	_old_memo[key] = old
	return old
static func old_coast_station(st: Dictionary) -> bool:
	return not st.is_empty() and not st.has("line") and float(st.get("s", -1.0)) >= 0.0

## t is on (or has a route over) a single line whose far end, its way, is st.
func _in_section_to(w, t: Train, st: Dictionary) -> bool:
	for seg in t.path + _committed_routes(w, t):
		var section: String = w.single_line_sections.get(seg.edge, "")
		if not section.is_empty() and _exit_station(w, section, seg.dir).get("code", "") == st.code: return true
	return false

## Rule alternate (several lines only): a single line is worked in turn. A train
## about to enter it waits while a train for the other way has waited longer for
## it, standing ready at its station or before its junction; but never longer than
## ALTERNATE_LIMIT of its own wait, so a train held for a reason of its own cannot
## hold the line for ever. Without it the trains from one end took the line each
## time it cleared (Guruvayur's starters behind one another while a Thrissur train
## waited three hours, 5-minute stress trial).
const ALTERNATE_LIMIT := 1800.0
## True while _alternate asks whether another train could take the line now (_could_take).
var _asking_turn := false
func _alternate(w, t: Train, section: String, entry_dir: int, at: Dictionary = {}) -> Dictionary:
	if _asking_turn: return {}
	var engine = w.dispatcher()
	var mine: float = engine.waited_seconds(w, t)
	if mine >= ALTERNATE_LIMIT: return {}
	for o: Train in w.active_trains():
		if o == t or o.service_complete or o.timetable == null or o.path.is_empty() or absf(o.speed) > .1: continue
		if o.timetable.at_stop and w.clock_seconds() < o.timetable.release_time(): continue
		if engine.waited_seconds(w, o) <= mine: continue
		var ns: Dictionary = w.next_signal(o)
		if ns.is_empty() or w.is_automatic(ns.id) or not w.signals[ns.id].route.is_empty(): continue
		var here: Dictionary = Policy.station(w, o.path[0].edge)
		var bound: bool = not here.is_empty() and onward_section(w, o, here) == section
		# Its ways onto the line from here: [entry, the route to judge it by, the roads up to the line].
		var ways: Array = []
		for option in w.route_options(ns.id):
			var entry := {}
			var before: Array = []
			for e in option.edges:
				if w.single_line_sections.get(e.edge, "") == section: entry = e; break
				before.append(e)
			if not entry.is_empty() and bound:
				ways.append([entry, option, before])
				continue
			if not gates(w).is_empty():
				var gate := gate_ahead(w, o, option)
				if not gate.is_empty() and gate.section == section:
					ways.append([gate.entry, gate.option, gate.chain])
					continue
			# Or into a station from which it goes on into the single line (a cabin
			# whose one road the line feeds: Ernakulam D cabin). Not where it calls
			# first: it takes its turn when it is ready to leave there (an empty rake
			# from Ernakulam's depot for a Kottayam train is not waiting for the leg).
			var into: Dictionary = Policy.station(w, option.edges[-1].edge)
			if not into.is_empty() and into.get("code", "") != here.get("code", "") and not _calls_next_at(o, into) and onward_section(w, o, into) == section:
				for a: Dictionary in _adjacent_sections(w, into):
					if a.section == section: ways.append([{edge = a.edge, dir = -int(a.dir)}, option, option.edges])
		if ways.is_empty() or int(ways[0][0].dir) == entry_dir: continue
		# Only when it can be received at this train's station while this train is
		# still there: otherwise this train's leaving is what lets it come.
		var mine_at: Dictionary = at if not at.is_empty() else Policy.station(w, t.path[0].edge)
		if not mine_at.is_empty() and not _room_for_another(w, t, mine_at, section): continue
		# And only when the line is all it waits for (_could_take).
		if not ways.any(func(way): return _could_take(w, t, o, way[1], way[2])): continue
		return {reason = "Expect a wait: %s has waited longer for the single line the other way" % o.id, blockers = [{train = o.id, kind = "alternate", resource = section}]}
	return {}

## The next call of t is at st.
static func _calls_next_at(t: Train, st: Dictionary) -> bool:
	var tt = t.timetable
	if tt == null or tt.stops.is_empty(): return false
	var i: int = tt.index + (1 if tt.at_stop else 0)
	return i < tt.stops.size() and Frames.call_code(tt.stops[i]) == st.get("code", "")

## Rule alternate asks this of the train o it would make t wait for: given the
## single line now, o could take it. It stands first on its side (no other train
## standing on the roads `before` the line on its route) and nothing but its turn holds it
## back: admission_reason for `option` without the turn-taking itself. A train
## that yields to t by precedence, one held at its platform for an overtake (a
## DEMU stood 9 minutes at D cabin's home for a starter at Ernakulam Jn that was
## waiting there for a Vande Bharat to pass it), one with no road at the far end (the roads
## there are taken by t and the trains with it), one kept out to keep a road, or
## one behind another train is not waiting for the line: t waiting for it is a
## stand-off, each held for the other (Shoranur's Thrissur leg: a superfast gave
## precedence to a Vande Bharat that was held in turn for it, 20 minutes each;
## Ernakulam's Kottayam leg: starters held in turn for a train at D cabin that had
## no platform until they left, 30 minutes; 5 December 2026).
func _could_take(w, t: Train, o: Train, option: Dictionary, before: Array) -> bool:
	# Held where it stands for an overtake or a crossing (or by the operator): not ready.
	if w.dispatch_holds.has(o.id) or str(w.dispatcher().states.get(o.id, {}).get("status", "")) == "held": return false
	var occ: Dictionary = w.occupancy()
	for e in before:
		var holder: String = occ.get(e.edge, "")
		# A train standing in its way; one moving across it will clear.
		if not holder.is_empty() and holder != o.id and holder != t.id and w.trains.has(holder) and absf(w.trains[holder].speed) < .1: return false
	_asking_turn = true
	var refused := admission_reason(w, o, option)
	_asking_turn = false
	return refused.is_empty()

## A faced road of st, other than t's, that a train off `section` could be
## received on now: not occupied, not in a locked route, not promised.
func _room_for_another(w, t: Train, st: Dictionary, section: String) -> bool:
	var occ: Dictionary = w.occupancy()
	var future = w.dispatcher().future_clearances
	for road: String in _receivers(w, st, section):
		if occ.has(road) or not w.route_holder(road).is_empty() or not future.owner(road).is_empty(): continue
		if t.path.any(func(p): return p.edge == road): continue
		return true
	return false

## Rule other_side_road (several lines only): at a double-line station a train
## running through may take a road on the other line's side only while another
## road on that side stays free for the other line's trains. Tripunithura (two
## roads) held two trains for Ernakulam on both, so trains for Kottayam queued
## back on the Down line to D cabin, whose single leg those two were waiting
## for (10-minute stress trial, 5 December 2026).
const OTHER_SIDE_REACH := 15000.0
func _other_side_kept(w, t: Train, st: Dictionary, last: Dictionary) -> Dictionary:
	if Policy._single_both(w, st) or t.timetable == null: return {}
	var detail: Dictionary = st.get("platform_details", {}).get(last.edge, {})
	var lane: String = str(detail.get("lane", ""))
	var own: String = "D" if int(last.dir) == 1 else "U"
	if lane not in ["D", "U"] or lane == own: return {}
	if Frames.call_code(t.timetable.stops[-1]) == st.code or Reversal.out_direction(t, st, int(last.dir)) != int(last.dir): return {}
	# Only where its own side can be reached at all (D cabin's single leg feeds one lane).
	var reachable := false
	for road: String in st.platform_tracks:
		if str(st.platform_details.get(road, {}).get("lane", "")) != own or not w.graph.allows(road, int(last.dir)): continue
		if w._reaches(t.path[0].edge, t.path[0].dir, t.head_s, {block = road, direction = int(last.dir), s = w.graph.edges[road].length * .5}):
			reachable = true
			break
	if not reachable: return {}
	# Rule serving_side (8 Dec 2026): and only where a road of its own side could serve
	# it at all, taken or not: long enough, faced where it calls, leading on to its next
	# call. Shoranur (pack t4): a long Nilambur train off the Thrissur leg can use only
	# road 1, the Down main (the Up side does not lead to the branch, roads 4 and 6 are
	# too short); kept off it for a Down train that was itself kept off road 1 for it, it
	# stood on the leg, which locked the leg for the trains waiting to leave over it.
	if w.dispatcher().rules.get("serving_side", false) and not _own_side_serves(w, t, st, own): return {}
	# Only while a train of that line is on its way here (within OTHER_SIDE_REACH).
	var coming := false
	for o: Train in w.active_trains():
		if o == t or o.service_complete or o.timetable == null or o.path.is_empty(): continue
		for road: String in st.platform_tracks:
			if str(st.platform_details.get(road, {}).get("lane", "")) != lane or not w.graph.allows(road, -int(last.dir)): continue
			if w._stop_distance(o.path[0].edge, o.path[0].dir, o.head_s, {block = road, direction = -int(last.dir), s = w.graph.edges[road].length * .5}, []) < OTHER_SIDE_REACH:
				coming = true
				break
		if coming: break
	if not coming: return {}
	var calls := false
	for i in range(t.timetable.index, t.timetable.stops.size()):
		if Frames.call_code(t.timetable.stops[i]) == st.code: calls = true; break
	var occ: Dictionary = w.occupancy()
	var future = w.dispatcher().future_clearances
	for road: String in st.platform_tracks:
		if road == last.edge or str(st.platform_details.get(road, {}).get("lane", "")) != lane: continue
		if occ.has(road) or not w.route_holder(road).is_empty() or not future.owner(road).is_empty(): continue
		# A road too short for a train like this one is no road kept, nor one without a
		# platform face where this one calls (Ottapalam's 1 and 2 are faceless mains).
		if preload("res://sim/berth_clearance.gd").capacity(w, road, calls) < t.length: continue
		if calls and float(st.platform_details.get(road, {}).get("platform_width", 0.0)) <= 0.0: continue
		return {}
	return {reason = "Expect a wait before %s: its last road on the other line's side is kept for that line's trains" % st.name, blockers = _coming_on(w, t, st, lane, -int(last.dir))}

## The trains _other_side_kept keeps a road for: named, so that a ring they and t may stand in
## is seen (way_out.opens, DispatchEngine._reconcile_waits). Walked only at a refusal.
func _coming_on(w, t: Train, st: Dictionary, lane: String, dir: int) -> Array:
	var roads: Array = st.platform_tracks.filter(func(r): return str(st.platform_details.get(r, {}).get("lane", "")) == lane and w.graph.allows(r, dir))
	var coming := []
	for o: Train in w.active_trains():
		if o == t or o.service_complete or o.timetable == null or o.path.is_empty(): continue
		if roads.any(func(r): return w._stop_distance(o.path[0].edge, o.path[0].dir, o.head_s, {block = r, direction = dir, s = w.graph.edges[r].length * .5}, []) < OTHER_SIDE_REACH):
			coming.append({train = o.id, kind = "other_side", resource = st.code})
	return coming

## Rule serving_side: some road of `lane` at st could receive t from where it is now
## (receiving_berths.roads: fit, face, its way on), whether or not it is free now.
func _own_side_serves(w, t: Train, st: Dictionary, lane: String) -> bool:
	var roads: Array = st.platform_tracks.filter(func(r): return str(st.platform_details.get(r, {}).get("lane", "")) == lane and not st.platform_details.get(r, {}).get("storage", false))
	return not _receiving_roads(w, t, st, t.path[0].edge, t.path[0].dir, roads).is_empty()

## Rule station_count (several lines only): a train enters a single line towards
## st only while the trains that will stand at st together - those on its roads or
## with a route onto them, and those on or with a route over a single line into it
## - are fewer than its roads (faced ones where it has any; a cabin's all). A
## count, not a matching: it cannot be talked round by a claim with a wrong set of
## roads (Shoranur at a 5-minute headway: seven trains for its six faced roads, the
## seventh waiting at the Thrissur leg's home inside the points' clearance).
func station_full(w, t: Train, st: Dictionary) -> Dictionary:
	var faced: bool = st.platform_tracks.any(func(r): return float(st.platform_details.get(r, {}).get("platform_width", 0.0)) > 0.0)
	var roads: Array = st.platform_tracks.filter(func(r): return not st.platform_details.get(r, {}).get("storage", false) and (not faced or float(st.platform_details.get(r, {}).get("platform_width", 0.0)) > 0.0))
	# Rule roads_agree (27 Dec 2026): for a train that does not call at st, its roads without a
	# platform too where they hold it. way_out.gd counts on them; refused here for ever, they
	# locked Muthalamada and Minatchipuram (way_out.opens).
	if faced and w.dispatcher().rules.get("roads_agree", false) and not t.timetable.stops.slice(t.timetable.index).any(func(s): return Frames.call_code(s) == st.code):
		roads = st.platform_tracks.filter(func(r): return r in roads or (not st.platform_details.get(r, {}).get("storage", false) and preload("res://sim/berth_clearance.gd").capacity(w, r, false) >= t.length))
	if w.disruptions != null: roads = w.disruptions.usable(roads)
	var occ: Dictionary = w.occupancy()
	var there := {}
	for road: String in roads:
		var holder: String = occ.get(road, "")
		if not holder.is_empty() and holder != t.id: there[holder] = true
		var routed: String = w.route_holder(road)
		if not routed.is_empty() and holder.is_empty():
			var owner: String = w.signals[routed].owner if w.signals.has(routed) else ""
			# A route set ahead without an owner yet is some train's too.
			if owner.is_empty(): there["route:" + road] = true
			elif owner != t.id: there[owner] = true
	for other: Train in trains_near(w, st):
		if other == t or there.has(other.id) or other.service_complete or other.path.is_empty(): continue
		for seg in other.path + _committed_routes(w, other):
			if seg.edge in roads:
				there.erase("route:" + seg.edge)
				there[other.id] = true
				break
			var section: String = w.single_line_sections.get(seg.edge, "")
			if not section.is_empty() and _exit_station(w, section, seg.dir).get("code", "") == st.code:
				there[other.id] = true
				break
	var room: int = roads.size()
	var one: Dictionary = w._fouls.get("as_one", {})
	if not one.is_empty():
		var apart := {}
		for road: String in roads: apart[one.get(road, road)] = true
		room = apart.size()
	if there.size() + 1 <= room: return {}
	return {reason = "Expect a wait before %s: every road there is taken or promised" % st.name,
		blockers = there.keys().map(func(id): return {train = id, kind = "receiving_capacity", resource = st.code})}

## Another free road of st that t could be received on and that, taken instead of
## `road`, leaves a road for every claim (those of the trains behind it included).
## Rule another_open (27 Dec 2026): a road that t may in fact have now, by the interlocking and by
## the rules, where that is known (candidates). M061 stood 12 min north of Shoranur for a road
## that other rules kept from it.
var _siblings: Array = []
var _siblings_at := ""
var _asking_another := false
func _another_road_keeps(w, t: Train, st: Dictionary, claims: Array, road: String) -> bool:
	if _asking_another: return false
	var occ: Dictionary = w.occupancy()
	for other: String in st.platform_tracks:
		if other == road or occ.has(other) or not w.route_holder(other).is_empty(): continue
		if not _can_berth(claims + [{id = t.id, roads = [other]}]): continue
		if _receiving_roads(w, t, st, t.path[0].edge, t.path[0].dir, [other]).is_empty(): continue
		if w.dispatcher().rules.get("another_open", false) and not _open_to(w, t, other): continue
		return true
	return false

func _open_to(w, t: Train, road: String) -> bool:
	for option: Dictionary in _siblings:
		if option.edges[-1].edge != road: continue
		if not w.route_reason(_siblings_at, option.destination).is_empty(): return false
		_asking_another = true
		var refused := _admission_checks(w, t, option)
		_asking_another = false
		return refused.is_empty()
	return true

## Claims at st without those of trains following t on the single line it runs on
## into st (same section, same way): t arrives first.
func _not_following(w, t: Train, st: Dictionary, claims: Array) -> Array:
	var mine := {}
	for seg in t.path + _committed_routes(w, t):
		var section: String = w.single_line_sections.get(seg.edge, "")
		if not section.is_empty() and _exit_station(w, section, seg.dir).get("code", "") == st.code: mine[section] = seg.dir
	if mine.is_empty(): return claims
	return claims.filter(func(c):
		var other: Train = w.trains.get(c.id)
		if other == null or other.path.is_empty(): return true
		for seg in other.path:
			var section: String = w.single_line_sections.get(seg.edge, "")
			if mine.has(section) and int(mine[section]) == int(seg.dir): return false
		return true)

## Rule keep_crossing_road (several lines only; docs/new-line-dispatch.md). At a
## station at the end of a single line S, the trains there that go on into S may
## between them hold all but one of the roads a train coming off S can be
## received on: one is always left for it. With every single section entered only
## with a road kept for it at its far end (admission_reason), a train in a section
## can always arrive; one waiting at a station waits for the trains ahead of it its
## way, a queue that ends where the line ends, where the same rule keeps a road
## for arrivals. So two stations can never fill with trains facing each other
## (Melattur and Vaniyambalam, both roads each, at a 10-minute headway), and a
## terminus never fills with starters while a train for it is out on the line.
## t would take one of `roads` at st and leave it running `out` (its way out:
## the other way from a reversing call). {} when it may.
func keep_crossing_road(w, t: Train, st: Dictionary, out: int, roads: Array) -> Dictionary:
	if t.timetable == null or Frames.call_code(t.timetable.stops[-1]) == st.code: return {}
	var section := onward_section(w, t, st)
	if section.is_empty(): return {}
	var receivers := _receivers(w, st, section)
	if receivers.size() < 2: return {}
	var own: Array = roads.filter(func(r): return r in receivers)
	# A road that cannot receive from S is no road kept for its trains.
	if own.size() < roads.size() or own.is_empty(): return {}
	var claims: Array = [{id = t.id, roads = own}]
	var blockers: Array = []
	for other: Train in trains_near(w, st):
		if other == t or other.service_complete or other.timetable == null or other.path.is_empty(): continue
		if Frames.call_code(other.timetable.stops[-1]) == st.code: continue
		var at_road := ""
		for seg in other.path:
			if seg.edge in st.platform_tracks: at_road = seg.edge; break
		var candidates: Array = []
		if not at_road.is_empty():
			if at_road not in receivers: continue
			candidates = [at_road]
			if onward_section(w, other, st) != section: continue
		else:
			# Coming to st: on a single line into it, or with a route into its roads.
			var into := {}
			for seg in other.path + _committed_routes(w, other):
				if seg.edge in st.platform_tracks: into = seg; break
				var s2: String = w.single_line_sections.get(seg.edge, "")
				if not s2.is_empty() and _exit_station(w, s2, seg.dir).get("code", "") == st.code:
					into = {edge = seg.edge, dir = _arrival_dir(w, float(w.graph.edges[seg.edge].get("chainage_start", 0.0)), st, seg.dir)}
					break
			if into.is_empty(): continue
			if onward_section(w, other, st) != section: continue
			candidates = [into.edge] if into.edge in receivers else receivers
		claims.append({id = other.id, roads = candidates})
		blockers.append({train = other.id, kind = "crossing_road", resource = st.code})
	# Room for one more: a train off S.
	claims.append({id = "", roads = receivers})
	if _can_berth(claims): return {}
	if w.dispatcher().rules.get("keep_if_coming", false) and w.dispatcher().rules.get("way_out", false) and not _one_comes_off(w, st, section): return {}
	return {reason = "Expect a wait before %s: keep a road there for trains coming off the single line" % st.name, blockers = blockers}

## Rule keep_if_coming (27 Dec 2026): the road is kept only while a train could come for it:
## one whose own way leads over the section towards st (booked_way.gd) and that can be there
## within KEEP_AHEAD at its best speed. Kept with none in sight, it forbade every overtake at a
## crossing station of two roads: S041, booked to pass L036 at Kollengode, stood 10 min at the
## station before with nobody coming the other way, and then L036 14 min behind it at the next.
## Two trains facing the same line can still not be shut in: every admission, theirs and that of
## each train that comes later, also asks whether some order gets all of them past each other
## (way_out.gd), so the later one waits where it can be passed.
const KEEP_AHEAD := 1200.0
func _one_comes_off(w, st: Dictionary, section: String) -> bool:
	var towards := 0; var gate := ""
	for a: Dictionary in _adjacent_sections(w, st):
		if a.section == section: towards = int(a.dir); gate = a.edge
	if towards == 0: return true
	var goal := {block = gate, direction = towards, s = w.graph.exit_s(gate, towards)}
	# (Asked only where a train would otherwise wait, and the way is kept with each train.)
	for o: Train in w.active_trains():
		if o.service_complete or o.timetable == null or o.path.is_empty() or booked_way.over(w, o, section) != towards: continue
		var metres: float = w._stop_distance(o.path[0].edge, o.path[0].dir, o.head_s, goal, [])
		if is_inf(metres): return true # it has to turn back first: no telling when
		var stands: float = maxf(0.0, o.timetable.release_time() - w.clock_seconds()) if o.timetable.at_stop else 0.0
		if stands + metres / maxf(o.max_speed, 5.0) < KEEP_AHEAD: return true
	return false

## Roads of st a train coming off single section `section` can be received on.
func _receivers(w, st: Dictionary, section: String) -> Array:
	for a: Dictionary in _adjacent_sections(w, st):
		if a.section == section: return a.receivers if w.disruptions == null else w.disruptions.usable(a.receivers)
	return []

## The single sections that end at st, each {section, edge, dir, receivers}: its
## road nearest st, the direction on it towards st, and the roads of st a train
## off it can be received on. Topology only, kept per station.
var _adjacent_cache := {}
## Every single-line edge and direction a movement may take, by the code of the
## station its section runs to that way: {code: [[edge, section, dir], ...]} in
## the order of single_line_sections, then 1 before -1. Layout only, kept while
## the graph has the same edges.
var _station_ends := {}
var _station_ends_key := -1
func _ends_by_station(w) -> Dictionary:
	if _station_ends_key == w.graph.edges.size(): return _station_ends
	_station_ends = {}; _station_ends_key = w.graph.edges.size()
	for id: String in w.single_line_sections:
		var section: String = w.single_line_sections[id]
		for dir in [1, -1]:
			if not w.graph.allows(id, dir): continue
			var code = _exit_station(w, section, dir).get("code", "")
			if not _station_ends.has(code): _station_ends[code] = []
			_station_ends[code].append([id, section, dir])
	return _station_ends
func _adjacent_sections(w, st: Dictionary) -> Array:
	var key: String = st.code + "|" + str(w.graph.edges.size())
	if _adjacent_cache.has(key): return _adjacent_cache[key]
	var by_section := {}
	# A cabin has no platform face at all: every road of it counts.
	var faced: bool = st.platform_tracks.any(func(r): return float(st.platform_details.get(r, {}).get("platform_width", 0.0)) > 0.0)
	# Perf (exact): only the single-line edges and directions whose section runs to
	# st, in the order the walk over every one of them meets them (_ends_by_station).
	for row: Array in _ends_by_station(w).get(st.code, []):
		var id: String = row[0]; var section: String = row[1]; var dir: int = row[2]
		var found: Array = []
		var nearest := INF
		for road: String in st.platform_tracks:
			# Roads with a platform face (a train off the line that calls or ends here
			# needs one; Nilambur Road's two faceless sidings are no road for it).
			if st.platform_details.get(road, {}).get("storage", false) or (faced and float(st.platform_details.get(road, {}).get("platform_width", 0.0)) <= 0.0): continue
			for d in [1, -1]:
				if not w.graph.allows(road, d): continue
				var middle := {block = road, direction = d, s = w.graph.edges[road].length * .5}
				var reach: float = w._stop_distance(id, dir, w.graph.entry_s(id, dir), middle, [])
				# (Not one it comes to from the other side, round the map.)
				if is_finite(reach) and not w._only_round(id, dir, middle):
					if road not in found: found.append(road)
					nearest = minf(nearest, reach)
		# The section's road nearest the station (the others reach it through it).
		if nearest < float(by_section.get(section, {}).get("nearest", INF)):
			by_section[section] = {section = section, edge = id, dir = dir, receivers = found, nearest = nearest}
	var result: Array = by_section.values()
	_adjacent_cache[key] = result
	return result

## The single section ending at st that t runs out on after st, or "": the one
## out of which its next call beyond st is nearest, when that is no further than
## the way from st's own roads (a way that does not take the section is shorter).
## "" when its journey ends at st. Kept per train, call and station.
## So it must not hang on where t is when it is first asked: a railway loaded from a save asks
## anew. What lies before st and what beyond is measured from the call t made last, not from
## its head; before its first call a train on st's roads has only calls beyond st. (Of an
## express running through Madurai East, once its head was past the middle of the road, the
## answer was "": loaded there, the road it was kept for was given away.)
## `made`: a call t has just made at st counts as here (way_out.gd: it stands or moves there still).
var _onward_cache := {}
func onward_section(w, t: Train, st: Dictionary, made: bool = false) -> String:
	var tt = t.timetable
	if tt == null or t.path.is_empty(): return ""
	var key: String = "%s|%d|%d|%s|%s" % [t.id, tt.get_instance_id(), tt.index, tt.at_stop, st.code] + ("+" if made else "")
	key += "|" + str(tt.stops[mini(tt.index + (1 if tt.at_stop else 0), tt.stops.size() - 1)].block)
	if tt.index == 0 and not tt.at_stop: key += "|%s|%d" % [t.path[0].edge, int(t.path[0].dir)]
	if _onward_cache.has(key): return _onward_cache[key]
	if _onward_cache.size() > 2048: _onward_cache.clear()
	var result := ""
	var adjacent := _adjacent_sections(w, st)
	var next := {}
	if not adjacent.is_empty():
		var calls_here := -1
		for i in range(tt.index, tt.stops.size()):
			if Frames.call_code(tt.stops[i]) == st.code: calls_here = i; break
		if calls_here < 0 and made and tt.index > 0 and Frames.call_code(tt.stops[tt.index - 1]) == st.code: calls_here = tt.index - 1
		if calls_here >= 0:
			if calls_here + 1 < tt.stops.size(): next = tt.stops[calls_here + 1]
		else:
			# Not calling here: its first call beyond st.
			var last: int = tt.index if tt.at_stop else tt.index - 1
			var from := Reversal.leaving(tt.stops[last]) if last >= 0 else {block = t.path[0].edge, direction = int(t.path[0].dir), s = t.head_s}
			var to_station := INF
			if last < 0 and t.path.any(func(seg): return seg.edge in st.platform_tracks): to_station = 0.0
			else: for road: String in st.platform_tracks:
				for d in [1, -1]:
					if w.graph.allows(road, d): to_station = minf(to_station, w._stop_distance(from.block, from.direction, from.s, {block = road, direction = d, s = w.graph.edges[road].length * .5}, []))
			for i in range(tt.index + (1 if tt.at_stop else 0), tt.stops.size()):
				var d: float = w._stop_distance(from.block, from.direction, from.s, tt.stops[i], [])
				if is_finite(d) and d < to_station: continue
				next = tt.stops[i]
				break
	if not next.is_empty():
		var direct := INF
		for road: String in st.platform_tracks:
			for d in [1, -1]:
				if w.graph.allows(road, d): direct = minf(direct, w._stop_distance(road, d, w.graph.entry_s(road, d), next, []))
		var best := INF
		for a: Dictionary in adjacent:
			var out: int = -int(a.dir)
			if not w.graph.allows(a.edge, out): continue
			var via: float = w._stop_distance(a.edge, out, w.graph.entry_s(a.edge, out), next, [])
			if is_finite(via) and via <= direct + 1.0 and via < best:
				best = via
				result = a.section
	_onward_cache[key] = result
	return result

## The trains on the passenger roads of st, or bound for them by a route set; `platforms`: only on these.
func _on_roads(w, t: Train, st: Dictionary, platforms: Array) -> Array:
	var occ: Dictionary = w.occupancy(); var names := {}; var routed := []
	for road: String in st.get("platform_tracks", []):
		if float(st.get("platform_details", {}).get(road, {}).get("platform_width", 0.0)) <= 0.0 or (not platforms.is_empty() and not Policy.real_platform(st, road, platforms)): continue
		var id: String = str(occ.get(road, ""))
		if not id.is_empty() and id != t.id and w.trains.has(id): names[id] = road
		elif not w.route_holder(road).is_empty(): routed.append(road)
	return names.keys().map(func(id): return {train = id, kind = "platform", resource = names[id]}) + _bound_for(w, t, st, routed)

## The trains for which a route is set onto these roads of st. The route may be set before its train
## has come to it (it has no owner yet): then the train whose approach it is.
func _bound_for(w, t: Train, st: Dictionary, roads: Array) -> Array:
	var names := {}
	if not roads.is_empty():
		for other: Train in trains_near(w, st):
			if other == t or other.path.is_empty(): continue
			for e in _committed_routes(w, other):
				if e.edge in roads: names[other.id] = e.edge; break
	return names.keys().map(func(id): return {train = id, kind = "receiving_road", resource = names[id]})

## A road of the call's booked platforms that one of these routes leads to and
## that will be free soon: it fits the train, a reversing call can turn back on
## it, and no train stands on it (one still moving in or out of it clears it).
func _booked_platform_ahead(w, t: Train, st: Dictionary, stop: Dictionary, options: Array) -> bool:
	var occupancy: Dictionary = w.occupancy()
	var following_index: int = t.timetable.index + (1 if t.timetable.at_stop else 0) + 1
	for option in options:
		var last: Dictionary = option.edges[-1]
		if last.edge not in st.get("platform_tracks", []) or not Policy.real_platform(st, last.edge, stop.platforms): continue
		if preload("res://sim/berth_clearance.gd").capacity(w, last.edge) < t.length: continue
		if Reversal.is_reversal(stop) and following_index < t.timetable.stops.size() and not Reversal.serves(w, t, last.edge, last.dir, t.timetable.stops[following_index]): continue
		var holder: String = occupancy.get(last.edge, "")
		if not holder.is_empty() and holder != t.id and w.trains[holder].speed < .1: continue
		if not w.dispatcher().future_clearances.owner(last.edge) in ["", t.id]: continue
		if w.disruptions != null and not (w.disruptions.refuses("", option) + w.disruptions.refuses_train(t, option)).is_empty(): continue
		return true
	return false

## Rule section_release (8 Dec 2026): a train standing on a single line at the home
## of the station it runs into holds that line for every train either way. Once it
## has stood SECTION_RELEASE_AFTER there, the station's preferences (a road kept for
## the other line's trains, another road that keeps those of the trains behind, exits
## and escape roads kept) no longer keep it out. What stays: the roads of trains
## admitted into other single lines (the matching), the interlocking, and candidates'
## own refusals (a road too short, without a face, or not leading on to its next call).
## A preference that waits for a train the standing train blocks is a stand-off.
const SECTION_RELEASE_AFTER := 300.0
func _section_release(w, t: Train, arrival: Dictionary) -> bool:
	if not w.dispatcher().rules.get("section_release", false) or t.path.is_empty() or absf(t.speed) > .1: return false
	var section: String = w.single_line_sections.get(t.path[0].edge, "")
	if section.is_empty() or _exit_station(w, section, t.path[0].dir).get("code", "") != arrival.get("code", ""): return false
	return w.dispatcher().waited_seconds(w, t) >= SECTION_RELEASE_AFTER

## Why t may not take this route yet, or {}: the checks below, then the whole question they
## stand for (way_out.gd): never into a road that leaves some trains with no way out at all.
func admission_reason(w, t: Train, option: Dictionary) -> Dictionary:
	var refused := _admission_checks(w, t, option)
	if not w.dispatcher().rules.get("way_out", false) or not w.scenery.get("geographic", false): return refused
	if refused.is_empty(): return way_out.reason(w, self, t, option)
	return {} if w.dispatcher().rules.get("open_ring", false) and way_out.opens(w, self, t, option, str(refused.get("reason", ""))) else refused
var way_out := preload("res://sim/way_out.gd").new()
var booked_way := preload("res://sim/booked_way.gd").new()

func _admission_checks(w, t: Train, option: Dictionary) -> Dictionary:
	if not w.scenery.get("geographic", false): return {}
	# A local depot entrance leaves the corridor before its next receiving
	# station. Ordinary interlocking still protects the shared throat/approach.
	if w.depots.has(option.edges[-1].edge):
		if preload("res://sim/depot_workings.gd").active(t) and option.edges[-1].edge==t.depot.road:
			# Several lines only: not over a single line a late train's rake is waiting to
			# come out over the other way (_late_rake_first; a depot on the same lead).
			if _network(w):
				for entry in option.edges:
					var over: String=w.single_line_sections.get(entry.edge,"")
					if over.is_empty() or t.path.any(func(p):return w.single_line_sections.get(p.edge,"")==over):continue
					var rake:=_late_rake_first(w,t,over,entry)
					if not rake.is_empty():return rake
			return {}
		return {reason="Depot road reserved for an assigned empty-stock working",blockers=[]}
	# Recheck the actual platform at the home signal. A choice made here must
	# not consume the escape road protected when entering the approach.
	var last: Dictionary=option.edges[-1]
	var arrival: Dictionary=Policy.station(w,last.edge)
	if not arrival.is_empty() and not arrival.get("through_halt",false):
		# Rule section_release (below): a train standing on the single line into it.
		var released:=_section_release(w,t,arrival)
		# Admission into either approach already reserves compatible capacity.
		# Assigning an individual road must preserve that matching: a through
		# train cannot consume the last passenger face while leaving only a
		# non-platform main for an opponent already inside the single section.
		# An exclusive succession plan already proves an ordered vacancy. Do
		# not count its incoming train and the current vacater as simultaneous
		# occupants of two berths; the opponent must arrive before either moves.
		var future=w.dispatcher().future_clearances
		if future.assigned(t,arrival.code).is_empty():
			var claims:=_station_claims(w,arrival).filter(func(c):return c.id!=t.id)
			# Several lines only: trains behind this one on the single line it is on
			# cannot arrive before it; holding it for their berths holds them too.
			# But it takes a road that leaves theirs whenever one does (Shoranur: two trains
			# off the Thrissur leg took the roads the third, behind them, was admitted for).
			var several: bool=_network(w) and not old_coast_station(arrival)
			if several and not _can_berth(claims+[{id=t.id,roads=[last.edge]}]):
				if not released and _another_road_keeps(w,t,arrival,claims,last.edge):
					return {reason="Expect a wait: another road at "+arrival.name+" keeps the roads of the trains behind",
						blockers=claims.map(func(c):return {train=c.id,kind="receiving_capacity",resource=arrival.code})}
				claims=_not_following(w,t,arrival,claims)
			if not _can_berth(claims+[{id=t.id,roads=[last.edge]}]):
				# Unless receiving this train is the only thing that can free a
				# berth here (R72: the Turavur standstill of 30 Nov 2026).
				# Not with several lines: there every admission keeps the train's road
				# (no road is taken from a train out on a single line for it), and a
				# train waiting at a leg's home can foul the standing train's way out
				# (Shoranur's legs meet at one set of points 60 m from each home).
				if not several and _frees_a_standing_train(w,t,arrival,claims,last.edge):return {}
				return {reason="Preserve a compatible receiving road at "+arrival.name+" for admitted services",
					blockers=claims.map(func(c):return {train=c.id,kind="receiving_capacity",resource=arrival.code})}
			# Several lines only: a train already on the single line into st was admitted
			# with its road and its way on kept (keep_crossing_road); holding it at the
			# home for the trains beyond only strands it in the section (Vaniyambalam).
			var admitted: bool=several and _in_section_to(w,t,arrival)
			var protected_exits:={} if admitted or released else _preserve_arrival_exits(w,t,arrival,[last.edge])
			if not protected_exits.is_empty():return protected_exits
		var exit_check:={} if released or (_network(w) and not old_coast_station(arrival) and _in_section_to(w,t,arrival)) else _escape_capacity(w,t,arrival,Reversal.out_direction(t,arrival,last.dir),[last.edge])
		if not exit_check.is_empty():return exit_check
		# Several lines only: a train coming to a station from which it goes on
		# into a single line keeps a road there for the trains coming off it,
		# unless it is already on a single line into the station (admitted).
		if _network(w) and not old_coast_station(arrival) and not _in_section_to(w,t,arrival):
			var keep:=keep_crossing_road(w,t,arrival,Reversal.out_direction(t,arrival,last.dir),[last.edge])
			if not keep.is_empty():return keep
			# In turn already on the way into a station whose roads the single line
			# beyond feeds (Ernakulam D cabin: the leg's one road), not only at its end.
			# Not where it calls first (Ernakulam Jn): there it takes its turn as it leaves.
			var onward:="" if _calls_next_at(t,arrival) else onward_section(w,t,arrival)
			if not onward.is_empty() and not t.path.any(func(p):return p.edge in arrival.platform_tracks):
				for a: Dictionary in _adjacent_sections(w,arrival):
					if a.section!=onward:continue
					var turn:=_alternate(w,t,onward,-int(a.dir),arrival)
					if not turn.is_empty():return turn
		if _network(w) and not old_coast_station(arrival) and not released:
			var side:=_other_side_kept(w,t,arrival,last)
			if not side.is_empty():return side
	# An empty rake out of a depot over a single line's access gives way there to the
	# trains about to use it (_rake_gives_way).
	if preload("res://sim/depot_starts.gd").positioning(t) and w.depots.has(t.path[0].edge):
		var way:=_rake_gives_way(w,t,option)
		if not way.is_empty():return way
	for entry in option.edges:
		var section: String = w.single_line_sections.get(entry.edge, "")
		if section.is_empty() or t.path.any(func(p): return w.single_line_sections.get(p.edge, "") == section): continue
		var destination := _exit_station(w, section, entry.dir)
		if destination.is_empty(): continue
		var future = w.dispatcher().future_clearances
		if future.admission(t,section):continue
		if _network(w) and not old_coast_section(w,section):
			var turn:=_alternate(w,t,section,int(entry.dir))
			if not turn.is_empty():return turn
		# Several lines only: empty stock gives the line to a late train's rake (below).
		if _network(w) and preload("res://sim/depot_workings.gd").active(t):
			var rake:=_late_rake_first(w,t,section,entry)
			if not rake.is_empty():return rake
		var precedence:=_yield_single_line(w,t,section,entry,destination) if w.dispatcher().rules.precedence else {}
		if not precedence.is_empty():return precedence
		var occupancy: Dictionary = w.occupancy()
		var blocked: Array = []
		var available: Array = []
		var approaches := {}
		var arrive: int = _arrival_dir(w, float(w.graph.edges[entry.edge].get("chainage_start", 0.0)), destination, entry.dir)
		# Only tested with has(): the route index answers per road (Job D).
		for road: String in destination.platform_tracks:
			var holder: String = w.route_holder(road)
			if not holder.is_empty(): approaches[road] = holder
		for road: String in destination.platform_tracks:
			if not future.owner(road).is_empty() and future.owner(road)!=t.id:
				if w.trains.has(future.owner(road)):blocked.append({train=future.owner(road),kind="planned_crossing",resource=road})
				continue
			if not w.graph.allows(road, arrive): continue
			# A cabin's running road: the room towards its own signal (berth_clearance.room_toward).
			if preload("res://sim/berth_clearance.gd").capacity(w,road,false)<t.length and not (destination.get("cabin",false) and preload("res://sim/berth_clearance.gd").room_toward(w,road,arrive)>=t.length): continue
			var goal := {block=road, direction=arrive, s=preload("res://sim/berth_clearance.gd").marker(w,t,road,arrive,false)}
			if not w._reaches(entry.edge, entry.dir, w.graph.entry_s(entry.edge, entry.dir), goal): continue
			if occupancy.has(road) and occupancy[road] != t.id:
				blocked.append({train=occupancy[road], kind="receiving_road", resource=road})
			elif not approaches.has(road): available.append(road)
		var own_roads:=_receiving_roads(w,t,destination,entry.edge,entry.dir,available,arrive)
		if _network(w) and not old_coast_section(w,section) and not own_roads.is_empty():
			var full:=station_full(w,t,destination)
			if not full.is_empty():return full
			var keep:=keep_crossing_road(w,t,destination,Reversal.out_direction(t,destination,arrive),own_roads)
			if not keep.is_empty():return keep
		var exit_check:=_escape_capacity(w,t,destination,Reversal.out_direction(t,destination,arrive),own_roads)
		if not exit_check.is_empty():return exit_check
		var protected_exits:=_preserve_arrival_exits(w,t,destination,own_roads)
		if not protected_exits.is_empty():return protected_exits
		# Capacity means a road this particular service can use. A through main
		# without a passenger face cannot receive a booked station call.
		if own_roads.is_empty():
			return {reason="Expect a wait before %s: no free platform suitable for this service" % destination.name,blockers=blocked+_bound_for(w,t,destination,approaches.keys())}
		# Avoid admitting a train into a single line whose receiving station is
		# full. It would otherwise prevent an opposing occupant from departing.
		if available.is_empty():
			return {reason="Receiving roads at %s are occupied or committed; wait before entering %s" % [destination.code, section], blockers=blocked+_bound_for(w,t,destination,approaches.keys())}
		if w.dispatcher().rules.get("unblocker",true):
			var unblocker:=_yield_to_unblocker(w,t,section,entry,destination,available,own_roads)
			if not unblocker.is_empty():return unblocker
		# Following trains already inside the single section need a berth first.
		var claims: Array=[{id=t.id,roads=own_roads}]
		for other: Train in trains_near(w,destination):
			if other == t: continue
			if not future.assigned(other,destination.code).is_empty():continue # its exclusive berth is already removed from available
			if destination.platform_tracks.any(func(r): return occupancy.get(r, "") == other.id):continue
			var committed: Array=_committed_routes(w,other)
			# An already committed receiving platform is excluded from available,
			# so its owner must not also consume a second berth in this count.
			if committed.any(func(p):return p.edge in destination.platform_tracks):continue
			# Include BOTH approaches to the receiving station. Opposing trains
			# can enter different single sections while competing for one platform.
			for segment in other.path+committed:
				var other_section: String=w.single_line_sections.get(segment.edge,"")
				if other_section.is_empty(): continue
				if _exit_station(w,other_section,segment.dir).get("code","")!=destination.code: continue
				var roads:=_receiving_roads(w,other,destination,segment.edge,segment.dir,available,_arrival_dir(w,float(w.graph.edges[segment.edge].get("chainage_start",0.0)),destination,segment.dir))
				# Not one that stands outside the station waiting for t itself to come in
				# (_waits_for_us): it would wait for t while t waited for it.
				if _waits_for_us(w,t,other,destination,segment,roads):break
				claims.append({id=other.id,roads=roads})
				blocked.append({train=other.id,kind="receiving_capacity",resource=destination.code})
				break
		if not _can_berth(claims):
			return {reason="Expect a wait before %s: the remaining platforms are reserved for approaching services" % destination.name, blockers=blocked+_bound_for(w,t,destination,approaches.keys())}
		if w.dispatcher().rules.get("mutual_lock",false):
			var lock:=_fills_both_ends(w,t,destination,entry.edge,entry.dir,available.size()-claims.size())
			if not lock.is_empty():return lock
	return {}

## An empty rake whose way from the depot to its platform runs over a single line's
## access (Thiruvananthapuram Central's south depot, RailWorld._station_move) waits
## while a train is about to use that access: one at the station that can leave
## over the line within RAKE_GIVE_WAY, or one on the line due in within it. Since
## the depot's moves are no longer refused by the line's direction, a rake took the
## access in the minute before a late mail's departure (M029, 15:08 in a replay of
## the normal day: 20 minutes late). Not a rake whose train is itself due within
## RAKE_OWN_TIME, or past its time.
const RAKE_GIVE_WAY := 180.0
const RAKE_OWN_TIME := 300.0
func _rake_gives_way(w,t: Train,option: Dictionary) -> Dictionary:
	if t.timetable==null or w.clock_seconds()>t.timetable.departure-RAKE_OWN_TIME:return {}
	var last: Dictionary=option.edges[-1]
	var st: Dictionary=Policy.station(w,last.edge)
	if st.is_empty():return {}
	var sections:={}
	for e in option.edges:
		var section: String=w.single_line_sections.get(e.edge,"")
		if not section.is_empty():sections[section]=true
	if sections.is_empty():return {}
	var now: float=w.clock_seconds()
	for o: Train in w.active_trains():
		if o==t or o.timetable==null or o.service_complete or o.path.is_empty() or preload("res://sim/depot_starts.gd").positioning(o):continue
		var due:=false
		if o.path[0].edge in st.platform_tracks:
			# (Not for one that cannot take the line now: a train in it the other way.)
			var onward:=onward_section(w,o,st)
			if o.timetable.at_stop and o.timetable.release_time()-now<RAKE_GIVE_WAY and sections.has(onward):
				var locks: Dictionary=w.single_line_directions()
				due=not locks.has(onward) or int(locks[onward])==int(o.path[0].dir)
		else:
			for p in o.path:
				var section: String=w.single_line_sections.get(p.edge,"")
				if sections.has(section) and _exit_station(w,section,p.dir).get("code","")==st.code:
					due=Policy.eta(w,o,st.s)<RAKE_GIVE_WAY
					break
		if due:
			return {reason="Expect a wait: %s (%s) uses the depot's way out first" % [o.service_name,o.id],
				blockers=[{train=o.id,kind="rake_gives_way",resource=st.code}]}
	return {}

## A train standing on a single line short of st (`segment` its road there) whose
## way into st is refused because the trains at the station beyond need st's roads
## to come away, t among them (_escape_capacity). Counting its claim on st's last
## road against t holds each for the other: Thiruvananthapuram South (Nemom), two
## roads between two single lines, 7 Dec 2026 (the retiming pass's trials t1-t3 at
## 14:13 and the delayed day): V003 stood at its home "to preserve a crossing
## platform for opposing services at Balaramapuram", while V008 and L068 stood at
## Balaramapuram because "the remaining platforms are reserved for approaching
## services" (V003's). t taking the road lets the train standing at st go on to
## Balaramapuram, and V003 then has a road and a way on.
func _waits_for_us(w,t: Train,other: Train,st: Dictionary,segment: Dictionary,roads: Array) -> bool:
	if absf(other.speed)>.1 or other.timetable==null:return false
	var arrive: int=_arrival_dir(w,float(w.graph.edges[segment.edge].get("chainage_start",0.0)),st,segment.dir)
	var own: Array=roads if not roads.is_empty() else st.platform_tracks
	var check:=_escape_capacity(w,other,st,Reversal.out_direction(other,st,arrive),own)
	return check.get("blockers",[]).any(func(b):return b.get("train","")==t.id)

## An empty working about to run over a single line waits while the rake of a
## train that is due stands in a depot whose way out runs over that line the
## other way, with a platform free for it (several lines only; the new day, 6
## Dec 2026). Thiruvananthapuram Central's south depot comes out over the single
## line to Nemom. With the depot's roads taken (rakes waiting to come out, rakes
## just stabled) the locals that ended at the Central ran empty to Nemom's depot,
## one behind another over the single line, with the trains booked that way
## among them: the line stayed set southwards for 16 minutes (09:46-10:02) while
## the rake of M092 (09:40 to Ernakulam) stood in the depot with all five
## platforms empty. Empty stock has no passengers to keep waiting: the rake comes
## out first. Not for a rake more than RAKE_FIRST_LIMIT late: something else
## keeps that one in (the empty workings had waited 18 minutes themselves, so a
## limit on their own wait would have let them go).
const RAKE_FIRST_LIMIT := 1800.0
## A rake still in its depot this long before its train's booked departure is due.
## (600 s since 7 Dec 2026, was 300: at Thiruvananthapuram Central the locals that
## ended ran into the south depot over its one lead in the minutes before a rake's
## train was due, L021 at 15:24 ahead of M050's rake for 15:30, which left 13
## minutes late; the depot's lead takes about five minutes a move.)
const RAKE_DUE := 600.0
func _late_rake_first(w,t: Train,section: String,entry: Dictionary) -> Dictionary:
	const Berth:=preload("res://sim/berth_clearance.gd")
	var occ: Dictionary=w.occupancy()
	for r: Train in w.active_trains():
		if r==t or r.depot.get("phase","")!="positioning" or r.timetable==null or r.timetable.stops.size()<2:continue
		if w.clock_seconds()<r.timetable.departure-RAKE_DUE or w.clock_seconds()>r.timetable.departure+RAKE_FIRST_LIMIT or absf(r.speed)>.1:continue
		if r.path.size()!=1 or not w.depots.has(r.path[0].edge):continue
		var exit: String=r.path[0].edge+"-X"
		if not w.signals.has(exit) or not w.signals[exit].route.is_empty():continue
		for option in w.route_options(exit):
			var opposed:=false
			for e in option.edges:
				if w.single_line_sections.get(e.edge,"")==section and int(e.dir)!=int(entry.dir):opposed=true;break
			if not opposed:continue
			# A platform it could have now: free, long enough, leading to its next call.
			var last: Dictionary=option.edges[-1]
			var st: Dictionary=Policy.station(w,last.edge)
			if st.is_empty() or float(st.get("platform_details",{}).get(last.edge,{}).get("platform_width",0.0))<=0.0:continue
			if occ.has(last.edge) or not w.route_holder(last.edge).is_empty():continue
			if not Berth.fits(w,r,last.edge,Berth.marker(w,r,last.edge,last.dir),last.dir):continue
			if not w._reaches(last.edge,last.dir,w.graph.entry_s(last.edge,last.dir),r.timetable.stops[1]):continue
			return {reason="Expect a wait: the rake of %s comes out of the depot over %s first" % [r.id,section],
				blockers=[{train=r.id,kind="rake_first",resource=section}]}
	return {}

## Job C (1 Dec 2026): two stations joined by a single line are not both filled
## with trains waiting for each other. Entering a single line is refused when the
## train would take the receiving station's last road while the next station on,
## across the following single line, has no road free and holds a train waiting
## to come the other way, and every train at the receiving station is heading on
## towards it. Neither station could then move until a train leaves one of them
## in the other direction (Cherthala and Vayalar, 15:36 to 15:58 on the K1 +10 min
## day: 22 minutes for four trains). The train waits where it is instead.
## Trains other than t inside a single line whose far end, in the sense along, is st.
func _heading_into(w,t: Train,st: Dictionary,along: int) -> int:
	var count:=0
	for o: Train in w.active_trains():
		if o==t or o.path.is_empty() or o.path[0].edge in st.platform_tracks:continue
		for seg in o.path:
			var section: String=w.single_line_sections.get(seg.edge,"")
			if section.is_empty():continue
			var sense:=_chainage_sense(w,seg.edge,seg.dir)
			if sense==along and _exit_station(w,section,sense).get("code","")==st.code:count+=1
			break
	return count

## +1 or -1: the way along the station order a movement on this road runs; 0 when
## the road has no chainage extent to tell.
static func _chainage_sense(w,edge: String,dir: int) -> int:
	var e: Dictionary=w.graph.edges[edge]
	var d: float=float(e.get("chainage_end",0.0))-float(e.get("chainage_start",0.0))
	if absf(d)<1.0:return 0
	return dir if d>0 else -dir

func _fills_both_ends(w,t: Train,destination: Dictionary,edge: String,dir: int,free_after: int) -> Dictionary:
	if free_after>0 or t.timetable==null:return {}
	if Frames.call_code(t.timetable.stops[-1])==destination.code:return {}
	# Station order runs with chainage; a road's own direction need not.
	var along:=_chainage_sense(w,edge,dir)
	if along==0:return {}
	if Frames.tracks_beyond(w,destination,along)!=1:return {}
	var beyond: Dictionary=Frames.neighbour(w,destination,along)
	while not beyond.is_empty() and beyond.get("through_halt",false):beyond=Frames.neighbour(w,beyond,along)
	if beyond.is_empty():return {}
	var occ: Dictionary=w.occupancy()
	for road: String in destination.platform_tracks:
		var id: String=occ.get(road,"")
		if id.is_empty() or id==t.id:continue
		var o: Train=w.trains[id]
		if _chainage_sense(w,o.path[0].edge,o.path[0].dir)!=along or o.service_complete or o.timetable==null:return {}
		if Frames.call_code(o.timetable.stops[-1])==destination.code:return {}
	var future=w.dispatcher().future_clearances
	var routed:={}
	for road: String in beyond.platform_tracks:
		if not w.route_holder(road).is_empty():routed[road]=true
	# Trains already in the single line towards beyond will take a road there.
	var free:=-_heading_into(w,t,beyond,along)
	var waiting:=[]
	for road: String in beyond.platform_tracks:
		var id: String=occ.get(road,"")
		if id.is_empty():
			if not routed.has(road) and future.owner(road).is_empty():free+=1
			continue
		var o: Train=w.trains[id]
		# A train at beyond heading on, away from destination, that leaves within
		# a few minutes frees a road there: no standstill, only a short wait.
		if _chainage_sense(w,o.path[0].edge,o.path[0].dir)==along and (o.timetable==null or not o.timetable.at_stop or Policy.dwell_left(w,o,beyond)<=LOCK_CLEARS_WITHIN):return {}
		if _chainage_sense(w,o.path[0].edge,o.path[0].dir)==-along and not o.service_complete and o.timetable!=null and Frames.call_code(o.timetable.stops[-1])!=beyond.code:waiting.append(o)
	if waiting.is_empty() or free>0:return {}
	return {reason="Expect a wait before %s: %s and %s would both be full with trains waiting for each other" % [destination.name,destination.name,beyond.name],
		blockers=waiting.map(func(o):return {train=o.id,kind="receiving_capacity",resource=destination.code})}

## Vande Bharat precedence on a single line: keep a lower-category train in its
## loop when a VB approaching from the other end would
## otherwise have to wait for it to clear the section. Only advisory: it
## withholds a route request, never clears or overrides protection.
func _yield_single_line(w,t: Train,section: String,entry: Dictionary,destination: Dictionary) -> Dictionary:
	if t.timetable==null or not t.automatic:return {}
	var dir: int=entry.dir
	var origin:=_exit_station(w,section,-dir)
	if origin.is_empty():return {}
	# A train sidelined past its category budget runs on; the higher train
	# then waits at the far loop in the ordinary way.
	# Count any continuous wait here, not only time after a booked call:
	# a non-stopping train held at a signal must also reach its budget.
	var waited:=maxf(Policy.ready_wait(w,t,origin.code),w.dispatcher().waited_seconds(w,t))
	if waited>=Precedence.hold_budget(t.dispatch_priority):return {}
	# When this train would have its whole length clear of the far end.
	var own_clear:=Policy.eta(w,t,destination.s)+t.length/maxf(5.0,t.max_speed*.5)+60.0
	var occ: Dictionary=w.occupancy()
	for o: Train in w.active_trains():
		if o==t or o.service_complete or o.timetable==null or o.emergency:continue
		# Vande Bharat only: on a busy single line, holds for every higher
		# category add up into long chains (full R48 day). Other categories
		# still pass slower trains through the ordinary overtake logic.
		if Precedence.tier(o.dispatch_priority)!="vb" or not Precedence.outranks(o.dispatch_priority,t.dispatch_priority):continue
		if o.path[0].dir!=-dir:continue
		# Its own way leads over this line towards us (booked_way.gd), not just a place on
		# its axis: L252 stood 12 min at Gomangalam for a Vande Bharat south of Thrissur.
		if _network(w) and booked_way.over(w,o,section)!=-dir:continue
		# Already inside or committed to this section: the direction lock rules.
		if (o.path+_committed_routes(w,o)).any(func(p):return w.single_line_sections.get(p.edge,"")==section):continue
		var at: float=preload("res://sim/line_frames.gd").seen(w.scenery.get("frames",[]),Policy.chainage(w,o),destination.s)
		# At the far station (anywhere in its yard) or beyond it.
		if (at-destination.s)*dir<-float(destination.get("yard_half",50.0)):continue
		# It must actually continue through this section toward origin.
		var last: Dictionary=o.timetable.stops[-1]
		var e: Dictionary=w.graph.edges[last.block]
		var last_s: float=preload("res://sim/line_frames.gd").seen(w.scenery.get("frames",[]),lerpf(e.get("chainage_start",0),e.get("chainage_end",0),last.s/e.length),origin.s)
		if (last_s-origin.s)*-dir<-10:continue
		var o_eta:=Policy.eta(w,o,destination.s)
		if is_inf(o_eta) or o_eta>HIGHER_HORIZON or o_eta>=own_clear:continue
		# Holding is only useful if the higher train can be received here.
		var free: Array=origin.platform_tracks.filter(func(r):return not occ.has(r) and w.dispatcher().future_clearances.owner(r) in ["",o.id])
		var for_o:=_receiving_roads(w,o,origin,entry.edge,-dir,free)
		if for_o.is_empty():continue
		# Only where the station keeps a spare road after receiving o: holding
		# a train at a two-road crossing station fills it completely and, on a
		# busy single line, chains into gridlock (full R48 day, 24 Nov 2026).
		if free.size()<2:continue
		# Don't trap a higher-category train following this one: each such
		# follower due here soon needs its own free road besides one for o.
		if _traps_follower(w,t,origin,dir,free,for_o,o_eta):continue
		return {reason="Wait at %s: %s (%s) has precedence through %s" % [origin.name,o.service_name,o.id,section],
			blockers=[{train=o.id,kind="precedence",resource=section}]}
	return {}

## The Cherthala-Vayalar wait (delayed day, 1 Dec 2026). A train s stands at the
## far station waiting for a road at this one; every road it could use here is
## occupied, one of them by u, which itself waits to cross to the far station.
## A road frees there and both t and u could take it, but not both. If t takes
## it (it usually outranks u), u stays, s stays, and the far station fills
## again: s waited 63 minutes. So t waits here and u goes first: u's leaving
## frees s, t's does not. Bounded by t's own category hold budget.
func _yield_to_unblocker(w,t: Train,section: String,entry: Dictionary,destination: Dictionary,available: Array,own_roads: Array) -> Dictionary:
	if t.timetable==null or not t.automatic:return {}
	var dir: int=entry.dir
	var origin:=_exit_station(w,section,-dir)
	if origin.is_empty():return {}
	if w.dispatcher().waited_seconds(w,t)>=Precedence.hold_budget(t.dispatch_priority):return {}
	var occ: Dictionary=w.occupancy()
	for s: Train in w.active_trains():
		if s==t or s.timetable==null or s.service_complete or absf(s.speed)>.1:continue
		if s.path[0].edge not in destination.platform_tracks or s.path[0].dir!=-dir:continue
		if _outbound_single(w,destination,-dir)!=section:continue
		if w.dispatcher().waited_seconds(w,s)<UNBLOCK_AFTER:continue
		# Its journey goes on through this section.
		if Frames.call_code(s.timetable.stops[-1])==destination.code:continue
		var suitable:=_receiving_roads(w,s,origin,s.path[0].edge,-dir,origin.platform_tracks)
		if suitable.is_empty() or suitable.any(func(r):return not occ.has(r)):continue
		# This train's own departure frees one of them: nothing to yield for.
		if suitable.any(func(r):return occ[r]==t.id):continue
		for road: String in suitable:
			var u: Train=w.trains.get(occ[road])
			if u==null or u==t or u.timetable==null or u.service_complete or absf(u.speed)>.1 or u.path[0].dir!=dir:continue
			if Frames.call_code(u.timetable.stops[-1])==origin.code:continue
			var for_u:=_receiving_roads(w,u,destination,entry.edge,dir,available)
			if for_u.is_empty():continue
			# Room for both: no choice to make.
			if _can_berth([{id=t.id,roads=own_roads},{id=u.id,roads=for_u}]):continue
			return {reason="Wait at %s: %s (%s) goes first, to free %s (%s) at %s" % [origin.name,u.service_name,u.id,s.service_name,s.id,destination.name],
				blockers=[{train=u.id,kind="unblocker",resource=section},{train=s.id,kind="standing",resource=destination.code}]}
	return {}

func _traps_follower(w,t: Train,origin: Dictionary,dir: int,free: Array,for_o: Array,o_eta: float) -> bool:
	var at:=Policy.chainage(w,t)
	var followers:=[]
	for f: Train in w.active_trains():
		if f==t or f.service_complete or f.timetable==null or f.path[0].dir!=dir:continue
		if f.dispatch_priority<=t.dispatch_priority:continue
		var f_at: float=preload("res://sim/line_frames.gd").seen(w.scenery.get("frames",[]),Policy.chainage(w,f),at)
		if (at-f_at)*dir<=0:continue # not behind this train
		if (preload("res://sim/line_frames.gd").seen(w.scenery.get("frames",[]),origin.s,at)-f_at)*dir<-50:continue # already past origin
		if Policy.eta(w,f,origin.s)>o_eta+600.0:continue # not due while t is held
		if not Policy._comes(w,f,origin):continue # on another line
		followers.append(f)
	if followers.is_empty():return false
	# Need one road for o and distinct roads for every follower.
	for road_o: String in for_o:
		var left: Array=free.filter(func(r):return r!=road_o)
		var ok:=true
		for f: Train in followers:
			var fits:=_receiving_roads(w,f,origin,f.path[0].edge,dir,left)
			if fits.is_empty():ok=false;break
			left.erase(fits[0])
		if ok:return false
	return true

func _receiving_roads(w,t: Train,st: Dictionary,edge: String,direction: int,free: Array,arrive: int=0) -> Array:
	return preload("res://sim/receiving_berths.gd").roads(w,t,st,edge,direction,free,arrive)

## The direction on a single line's far station's roads for a movement in
## `direction` along the line: the same, except where a further line joins that
## station with its sense reversed (LineFrames.sense; several lines only).
static func _arrival_dir(w, section_end: float, destination: Dictionary, direction: int) -> int:
	var frames: Array = w.scenery.get("frames", [])
	if frames.is_empty() or not frames[0].has("net") or Frames.slot(section_end) == Frames.slot(destination.s): return direction
	return Frames.sense(frames, section_end, destination.s, direction)

static func _can_berth(claims: Array) -> bool:
	# Bipartite matching: don't count a general-purpose road twice or allocate
	# the only suitable platform to a train with other usable choices.
	var assigned:={}
	for i in claims.size():
		if not _assign_berth(i,claims,assigned,{}): return false
	return true

## Of the railway being dispatched (DispatchEngine): roads that hold one train between them, sim/fouling.gd.
static var one_road := {}
static func _assign_berth(index: int,claims: Array,assigned: Dictionary,seen: Dictionary) -> bool:
	for road in claims[index].roads:
		if not one_road.is_empty():road=one_road.get(road,road)
		if seen.has(road): continue
		seen[road]=true
		if not assigned.has(road) or _assign_berth(assigned[road],claims,assigned,seen):
			assigned[road]=index
			return true
	return false

func _exit_station(w, section: String, direction: int) -> Dictionary:
	var key := section + str(direction)
	if _section_ends.has(key): return _section_ends[key]
	# Every section's chainage extent from one pass over the single-line edges, the
	# first time any is asked for (perf, exact: the same minima and maxima over the
	# same edges; each section's own pass over all of them made the first second
	# of play on the new day stall, 5 Dec 2026).
	if _section_extents.is_empty():
		for id in w.single_line_sections:
			var e: Dictionary = w.graph.edges[id]
			var extent = _section_extents.get(w.single_line_sections[id])
			if extent == null:
				_section_extents[w.single_line_sections[id]] = [minf(INF, e.chainage_start), maxf(-INF, e.chainage_end)]
			else:
				extent[0] = minf(extent[0], e.chainage_start); extent[1] = maxf(extent[1], e.chainage_end)
	var extent: Array = _section_extents.get(section, [INF, -INF])
	var lo: float = extent[0]; var hi: float = extent[1]
	var best := {}; var distance := INF
	# With several lines (a frame network), a station on another axis is placed
	# where it is seen from the section (a single line leaving a junction ends at
	# the junction station); the coast and Kottayam lines alone are as before.
	var frames: Array = w.scenery.get("frames", [])
	var network: bool = not frames.is_empty() and frames[0].has("net")
	# A station on the section's own axis first: unfolded through a junction, a
	# station on another line can seem nearer than the one the track reaches
	# (Shoranur's two single legs both leave its east end).
	for own in ([true, false] if network else [false]):
		for st in w.stations:
			# A halt where a junction on plain line is (Punkunnam, the Guruvayur branch's)
			# receives the single line's trains: beyond it they run on the double line.
			if st.get("through_halt", false) and not st.get("plain_junction", false): continue
			var at: float = st.s
			if own and Frames.slot(at) != Frames.slot(lo): continue
			if network and Frames.slot(at) != Frames.slot(lo): at = Frames.seen(frames, at, lo if direction == -1 else hi)
			var d: float = at-hi if direction == 1 else lo-at
			if d >= -10 and d < distance: best = st; distance = d
		if not best.is_empty(): break
	_section_ends[key] = best
	return best

func _outbound_single(w,st: Dictionary,direction: int) -> String:
	var key: String=st.code+str(direction)
	if _outbound_sections.has(key):return _outbound_sections[key]
	var seen:={}
	for section: String in w.single_line_sections.values():
		if seen.has(section):continue
		seen[section]=true
		if _exit_station(w,section,-direction).get("code","")==st.code:
			_outbound_sections[key]=section
			return section
	_outbound_sections[key]=""
	return ""

func _road_owners(w,st: Dictionary) -> Dictionary:
	var result:={}
	var occupancy: Dictionary=w.occupancy()
	var future=w.dispatcher().future_clearances
	for road in st.platform_tracks:
		if occupancy.has(road):result[road]=occupancy[road]
		elif not future.owner(road).is_empty():result[road]=future.owner(road)
	if w._memo_on and w.dispatcher().inhibited_signals.is_empty():
		# The same walk in the mirror (RailTrack.routes_over: the routed signals in their
		# order, those of their roads that are st's), and the first train whose approach
		# chain has the signal (perf, exact).
		var reach: float=25000.0 if w._native_geographic else 5000.0
		var over: PackedInt32Array=w._core.routes_over(_roads_mask(w,st))
		for i in range(0,over.size(),2):
			var edge: String=w._core.edge_id(over[i+1])
			if result.has(edge):continue
			var owner: String=w.signals[w._native_signal_ids[over[i]]].owner
			if owner.is_empty():
				var first: int=w._core.first_approaching(over[i],w._memo_writes,reach)
				if first>=0:owner=w.active_trains()[first].id
			result[edge]=owner
		return result
	for sig in w.routed_signals():
		for part in sig.route:
			if part.edge not in st.platform_tracks or result.has(part.edge):continue
			var owner: String=sig.owner
			if owner.is_empty():
				for other: Train in w.active_trains():
					if approach_signals(w,other).any(func(a):return a.id==sig.id):
						owner=other.id;break
			result[part.edge]=owner
	return result

func _committed_routes(w,t: Train) -> Array:
	var kept:=_kept(w)
	if kept:
		var known=_committed_cache.get(t.id)
		if known!=null:return known
	var committed: Array=[]
	# Attribute a prepared home to the leading train across the whole clear
	# approach, not an anonymous reservation plus a second capacity claim.
	for ahead in approach_signals(w,t):
		var sig: Dictionary=w.signals[ahead.id]
		if sig.owner not in ["",t.id]:break
		committed.append_array(sig.route)
	# A junction route set for it ahead (gates; several lines only).
	if not gates(w).is_empty():committed.append_array(gate_committed(w,t))
	# Several lines only: the rest of a route it has already entered (its signal now
	# behind it, owned by it): a train in a throat whose route runs on over a single
	# line has its claim there before its head is on it (Shoranur A cabin). And wherever
	# things go wrong: on a made-up single line (tests/disruption_trial.gd) a train just past
	# its starter was taken for one still at the station, and another got its last road.
	if _network(w) or w.disruptions != null:
		if kept:
			if _owned_routes==null:
				_owned_routes={}
				for sig in w.routed_signals():
					var owned=_owned_routes.get(sig.owner)
					if owned==null:_owned_routes[sig.owner]=[sig.route]
					else:owned.append(sig.route)
			for route: Array in _owned_routes.get(t.id,[]):committed.append_array(route)
		else:
			for sig in w.routed_signals():
				if sig.owner==t.id:committed.append_array(sig.route)
	if kept:_committed_cache[t.id]=committed
	return committed

## The mirror's approach chain of t ([signal index, distance, ...]) when
## approach_signals(w, t) would make its list from exactly this chain and keep
## nothing (mirror live, no operator signal hold, not verifying, no evaluation in
## progress); null otherwise (perf: a caller that reads only a few entries need not
## have the list made, see DispatchEngine._prepare_approach).
func approach_chain(w,t: Train):
	if _evaluating or RailWorld.verify_native or not w.native_live() or not w.dispatcher().inhibited_signals.is_empty():return null
	return w._core.approach_signals(t.path[0].edge,t.path[0].dir,t.head_s,25000.0 if w._native_geographic else 5000.0,t.id)

## approach_signals' list made from a chain approach_chain gave.
func chain_list(w,chain: PackedFloat64Array) -> Array:
	var ahead: Array=[]
	for i in range(0,chain.size(),2):ahead.append({id=w._native_signal_ids[int(chain[i])],distance=chain[i+1]})
	return ahead

func approach_signals(w,t: Train) -> Array:
	if _evaluating and _approach_cache.has(t.id):return _approach_cache[t.id]
	# Native: the same chain from the track mirror (RailTrack.approach_signals).
	# An operator signal hold is not in the mirror, so that case stays script.
	if w.native_live() and w.dispatcher().inhibited_signals.is_empty():
		var chain: PackedFloat64Array=w._core.approach_signals(t.path[0].edge,t.path[0].dir,t.head_s,25000.0 if w._native_geographic else 5000.0,t.id)
		var ahead: Array=[]
		for i in range(0,chain.size(),2):ahead.append({id=w._native_signal_ids[int(chain[i])],distance=chain[i+1]})
		if RailWorld.verify_native:
			w._native_live=false
			var held: bool=_evaluating;_evaluating=false
			if approach_signals(w,t)!=ahead:w._native_mismatch("approach_signals "+t.id)
			_evaluating=held
			w._native_live=true
		if _evaluating:_approach_cache[t.id]=ahead
		return ahead
	var result: Array=[]
	var next: Dictionary=w.next_signal(t)
	var seen:={}
	var occ: Dictionary=w.occupancy()
	for _i in 64:
		if next.is_empty() or seen.has(next.id):break
		seen[next.id]=true
		var sig: Dictionary=w.signals[next.id]
		if sig.owner not in ["",t.id]:break
		result.append(next)
		if not w.is_automatic(next.id):break
		if w.dispatcher().inhibited_signals.has(next.id):break
		if not sig.cleared or sig.route.is_empty() or not sig.owner.is_empty():break
		if sig.route.any(func(p):return occ.has(p.edge) or (p.switch!="" and w.graph.switches[p.switch].reversed!=p.reversed)):break
		if not w.signals.has(sig.destination):break
		var destination: Dictionary=w.signals[sig.destination]
		# Signals sit before edge ends. Include that remaining distance too.
		var distance: float=next.distance+absf(w.graph.exit_s(sig.edge,sig.dir)-sig.s)
		if destination.edge==sig.edge:
			distance=next.distance+(destination.s-sig.s)*sig.dir
		else:
			for entry in sig.route:
				distance+=absf((destination.s if entry.edge==destination.edge else w.graph.exit_s(entry.edge,entry.dir))-w.graph.entry_s(entry.edge,entry.dir))
				if entry.edge==destination.edge:break
		if distance<=next.distance:break
		next={id=sig.destination,distance=distance}
	if _evaluating:_approach_cache[t.id]=result
	return result

func _station_claims(w,st: Dictionary) -> Array:
	# Alternatives are read-only. Never retain occupation across candidate calls
	# because the dispatcher may grant a route to another service between them.
	if _evaluating and _claim_cache.has(st.code):return _claim_cache[st.code]
	var owners:=_road_owners(w,st)
	var claims:=[]
	var known:={}
	for road in owners:
		var id: String=owners[road] if not str(owners[road]).is_empty() else "reserved:"+road
		if known.has(id):continue
		known[id]=true
		claims.append({id=id,roads=[road]})
	for other: Train in trains_near(w,st):
		if known.has(other.id):continue
		# A train already admitted into either approach owns capacity even before
		# a particular platform has been selected at its home signal: the first
		# segment of its path and committed routes on a single line that runs to st.
		var segment=_exit_segments(w,other).get(st.code)
		if segment==null:continue
		claims.append({id=other.id,roads=_receiving_roads(w,other,st,segment.edge,segment.dir,st.platform_tracks)})
		known[other.id]=true
	if _evaluating:_claim_cache[st.code]=claims
	return claims

## A train stands at this station and its only way out is the single line this
## train is already on, coming towards it. Holding this train outside to keep a
## road for someone else then stops all three for good: the standing train
## cannot leave until this one is inside. So it is received, the standing
## train departs behind it, and its road frees for the other arrival.
func _frees_a_standing_train(w,t: Train,st: Dictionary,claims: Array,road: String) -> bool:
	if t.path.is_empty():return false
	var held:=""
	for segment in t.path:
		var section: String=w.single_line_sections.get(segment.edge,"")
		if not section.is_empty() and _exit_station(w,section,segment.dir).get("code","")==st.code:held=section;break
	if held.is_empty():return false
	for claim in claims:
		var other: Train=w.trains.get(claim.id)
		if other==null or other.path.is_empty() or absf(other.speed)>.1:continue
		if other.path[0].edge not in st.platform_tracks or other.path[0].dir==t.path[0].dir:continue
		# It has more of its journey to run, out through that section.
		if other.timetable==null or Frames.call_code(other.timetable.stops[-1])==st.code:continue
		if _outbound_single(w,st,other.path[0].dir)!=held:continue
		var rest: Array=claims.filter(func(c):return c.id!=claim.id)
		if _can_berth(rest+[{id=t.id,roads=[road]}]):return true
	return false

func _preserve_arrival_exits(w,t: Train,st: Dictionary,roads: Array) -> Dictionary:
	# A new berth must not remove the crossing space an already admitted
	# service needs at its next station. Check its escape with this candidate's
	# actual road, replacing (rather than duplicating) any flexible old claim.
	if roads.is_empty():return {}
	var proposed:={id=t.id,roads=roads}
	var claims:=_station_claims(w,st)
	var admitted:=claims.any(func(c):return c.id==t.id)
	for claim in claims:
		if claim.id==t.id:continue
		var other: Train=w.trains.get(claim.id)
		if other==null or other.path.is_empty():continue
		var check:=_escape_capacity(w,other,st,Reversal.out_direction(other,st,other.path[0].dir),claim.roads,proposed)
		if check.is_empty():continue
		# An admitted approach already consumes a compatible receiving berth.
		# Do not strand it outside the home for an onward restriction that
		# exists with its current flexible claim too: stopping here can itself
		# block the opponent's departure. Still reject a road choice that
		# creates a new restriction, and check this arrival's own exit below.
		if admitted and not _escape_capacity(w,other,st,Reversal.out_direction(other,st,other.path[0].dir),claim.roads).is_empty():continue
		return {reason="Preserve the onward crossing route for "+other.id+" at "+st.name,
			blockers=[{train=other.id,kind="onward_capacity",resource=st.code}]+check.get("blockers",[])}
	return {}

## Trains standing at st, running against `direction`, that can go to the
## station t is leaving. t frees a berth there by departing: either it stands
## at that station now, or it has already left it into the single line towards
## st. The judgement must be the same in both states, or t could be admitted
## into the section and then refused at st's home signal, locking the line.
func _vacating(w,t: Train,st: Dictionary,direction: int,here: Array) -> Dictionary:
	var result:={}
	var section:=_outbound_single(w,st,-direction)
	if section.is_empty():return result
	var behind:=_exit_station(w,section,-direction)
	if behind.is_empty():return result
	var at_behind: bool=t.timetable!=null and t.timetable.at_stop and t.path[0].edge in behind.platform_tracks
	var in_section: bool=t.path.all(func(p):return w.single_line_sections.get(p.edge,"")==section or p.edge in behind.platform_tracks or p.edge in st.platform_tracks or not w.single_line_sections.has(p.edge))
	in_section=in_section and t.path.any(func(p):return w.single_line_sections.get(p.edge,"")==section)
	if not at_behind and not in_section:return result
	var occ: Dictionary=w.occupancy()
	var behind_claims:=_station_claims(w,behind).filter(func(c):return c.id!=t.id)
	for claim in here:
		var h: Train=w.trains.get(claim.id)
		if h==null or h==t or h.path[0].dir!=-direction:continue
		if h.path[0].edge not in st.platform_tracks:continue # standing here, not approaching
		var free: Array=behind.platform_tracks.filter(func(r):return not occ.has(r) or occ[r]==t.id)
		var roads:=_receiving_roads(w,h,behind,h.path[0].edge,-direction,free)
		if roads.is_empty():continue
		if _can_berth(behind_claims.filter(func(c):return c.id!=h.id)+[{id=h.id,roads=roads}]):result[h.id]=true
	return result

## `leaving_first`: a train at st known to be gone before t comes (a planned crossing's opponent).
func _escape_capacity(w,t: Train,st: Dictionary,direction: int,own_roads: Array,proposed: Dictionary={},depth: int=0,leaving_first: String="") -> Dictionary:
	if own_roads.is_empty():return {}
	# An empty-stock working whose depot is at this station leaves the corridor here.
	# Rule stock_escape (8 Dec 2026): one that runs on over the single line beyond to a
	# depot further on is a train on that line like any other (y1, delayed day: an empty
	# rake for the Nagercoil depot took Thiruvananthapuram South's second road beside a
	# train for Balaramapuram, whose two roads held two trains coming the other way).
	if preload("res://sim/depot_workings.gd").active(t):
		if not w.dispatcher().rules.get("stock_escape",false) or str(t.depot.get("road","")).begins_with(str(st.code)+"_"):return {}
	var future=w.dispatcher().future_clearances
	if not future.assigned(t,st.code).is_empty():return {} # exclusive, checked escape transaction
	# A terminating service clears to its local depot, not the next station.
	if t.timetable==null or Frames.call_code(t.timetable.stops[-1])==st.code:return {}
	var section:=_outbound_single(w,st,direction)
	if section.is_empty():return {}
	var next:=_exit_station(w,section,direction)
	if next.is_empty():return {}
	# A proposed arrival may itself be leaving the next station. Its departure
	# releases that old berth; physical routes still protect the move and tail.
	var proposed_id: String=proposed.get("id","")
	var claims:=_station_claims(w,next).filter(func(c):return c.id!=t.id and c.id!=proposed_id)
	if claims.is_empty():return {}
	var next_roads:=_receiving_roads(w,t,next,own_roads[0],direction,next.platform_tracks)
	if next_roads.is_empty():return {} # route compatibility is handled by candidates
	var onward:={id=t.id,roads=next_roads}
	if _can_berth(claims+[onward]):return {}
	# Same-direction traffic can normally leave away from our receiving
	# station. It cannot do so while an admitted opponent occupies that single
	# approach: assuming its berth will clear would create a four-train cycle.
	var away_section:=_outbound_single(w,next,direction)
	var away_blocked:=false
	if not away_section.is_empty():
		for claim in claims:
			var arriving: Train=w.trains.get(claim.id)
			if arriving==null or arriving.path[0].dir==direction:continue
			if (arriving.path+_committed_routes(w,arriving)).any(func(p):return w.single_line_sections.get(p.edge,"")==away_section):
				# Unless the trains claiming next, that opponent among them, all have a
				# road there once the proposed arrival has left it: then the opponent comes
				# in and clears the approach (_waits_for_us: Nemom, the southbound local
				# that left for Balaramapuram makes the road the Vande Bharat comes in on).
				if not proposed_id.is_empty() and _can_berth(claims):continue
				away_blocked=true;break
	# A same-direction occupant is not an assured vacancy when the next yard
	# already blocks its onward crossing. Follow this queue monotonically in
	# its running direction; bounded uncertainty must not invent an exit.
	var blocked_away:={}
	if not away_blocked:
		for claim in claims:
			var other: Train=w.trains.get(claim.id)
			if other==null or other.path[0].dir!=direction:continue
			if depth>=MAX_EXIT_LOOKAHEAD:
				blocked_away[other.id]=[{train=other.id,kind="exit_lookahead",resource=next.code}]
				continue
			var onward_check:=_escape_capacity(w,other,next,direction,claim.roads,{},depth+1)
			if not onward_check.is_empty():blocked_away[other.id]=onward_check.get("blockers",[])
	var opposing:=claims.filter(func(c):return away_blocked or blocked_away.has(c.id) or not w.trains.has(c.id) or w.trains[c.id].path[0].dir!=direction)
	if _can_berth(opposing+[onward]):return {}
	var here:=_station_claims(w,st).filter(func(c):return c.id!=t.id and c.id!=proposed_id and (leaving_first.is_empty() or c.id!=leaving_first))
	here.append({id=t.id,roads=own_roads})
	if not proposed.is_empty():here.append(proposed)
	var blockers: Array=[]
	for claim in opposing:
		var other: Train=w.trains.get(claim.id)
		if other==null or other.path[0].dir==direction:continue
		var remaining:=opposing.filter(func(c):return c.id!=other.id)
		if not _can_berth(remaining+[onward]):continue
		var escape:=_receiving_roads(w,other,st,other.path[0].edge,-direction,st.platform_tracks)
		if _can_berth(here+[{id=other.id,roads=escape}]):return {}
		# Exchange (R62): a train standing at st in the opponent's direction is
		# bound for the station t is leaving, where t's departure frees a berth
		# for it. Once t arrives it leaves, so it does not hold st indefinitely.
		var leaving:=_vacating(w,t,st,direction,here)
		if not leaving.is_empty() and _can_berth(here.filter(func(c):return not leaving.has(c.id))+[{id=other.id,roads=escape}]):return {}
		blockers.append({train=other.id,kind="exit_capacity",resource=next.code})
	if blockers.is_empty():
		if blocked_away.is_empty():return {} # no proved opposing cycle
		for id in blocked_away:
			blockers.append({train=id,kind="downstream_exit_capacity",resource=next.code})
			blockers.append_array(blocked_away[id])
		return {reason="Expect a wait before "+st.name+": preserve downstream crossing capacity beyond "+next.name,blockers=blockers}
	return {reason="Expect a wait before %s: preserve a crossing platform for opposing services at %s" % [st.name,next.name],blockers=blockers}

## Signals whose locked route can hold `road` (perf; topology only): every
## signal from which a route can run onto `road`, in either direction. A route is
## a walk from its signal (RailWorld._walk_routes: set_route copies one of the
## walks route_options keeps, a release only cuts it short), and a walk enters
## no further edge after one with a signal facing its way. So walking back from
## `road` through the edges that meet at each node, past those with no signal
## facing the way of travel, reaches every such signal; the switch blades and
## one-way roads that a walk must also respect are not checked, so the list may
## name more signals than can hold `road`, never fewer (none for a road that is
## not an edge: no walk runs onto one). Kept per road while the layout is the same
## size (edges, nodes, switches, signals).
var _road_signals := {}
var _road_signals_key: Array = []
func road_signals(w, road: String) -> Array:
	var key: Array=[w.graph.edges.size(),w.graph.nodes.size(),w.graph.switches.size(),w.signals.size()]
	if key!=_road_signals_key:
		_road_signals={};_road_signals_key=key
	var known=_road_signals.get(road)
	if known!=null:return known
	if not w.graph.edges.has(road):return []
	var found:={}
	var seen:={}
	var queue:=[[road,1],[road,-1]]
	while not queue.is_empty():
		var state: Array=queue.pop_back()
		var edge: String=state[0];var dir: int=state[1]
		if seen.has(edge+"|"+str(dir)):continue
		seen[edge+"|"+str(dir)]=true
		var node: String=w.graph.entry_node(edge,dir)
		for other: String in w.graph.nodes[node].edges:
			if other==edge:continue
			for along: int in [1,-1]:
				if w.graph.exit_node(other,along)!=node:continue
				var here: Array=w._signals_on.get(w._key(other,along),[])
				if here.is_empty():queue.append([other,along])
				else:
					for sid: String in here:found[sid]=true
	var result: Array=found.keys()
	_road_signals[road]=result
	return result
