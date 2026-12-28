extends RefCounted
## Structured resource diagnostics for the desk and wait-for graph.
## RailWorld.route_reason/set_route remains the authoritative interlocking.

## Perf (exact): nothing changes during one call, so work whose answer is already
## known is not done again. A single-line section met again in the same direction
## names the same trains, whose rows are all listed already (a row is listed once),
## so its trains are not looked at again; and each train's next signal is found
## once, when an unowned conflicting route first asks, not once per such route.
static func blockers(w, signal_id: String, option: Dictionary) -> Array:
	# Nobody reads the list (RailWorld._blockers_unused): finding none is the same.
	if w._blockers_unused: return []
	var result: Array = []
	var occupancy: Dictionary = w.occupancy()
	var seen := {}
	var lines := {}
	var ahead: Array = []
	# The route of the signal itself, kept until the train that ran over it is clear.
	if w.signals.has(signal_id) and not w.signals[signal_id].route.is_empty() and not str(w.signals[signal_id].owner).is_empty():
		_add(result, seen, w.signals[signal_id].owner, "reserved", signal_id)
	if not w._fouls.is_empty(): _fouling(w, signal_id, option, result, seen)
	for entry in option.edges:
		if occupancy.has(entry.edge):
			_add(result, seen, occupancy[entry.edge], "occupied", entry.edge)
		var section: String = w.single_line_sections.get(entry.edge, "")
		if w.native_live():
			# Fast path: the mirror names the trains inside this point's clearance
			# zone in one call. Off a single line with none near, no train can add
			# a row, so the pass over every train is skipped; otherwise the same
			# pass in the same order, asking the list instead of each train.
			var trains: Array = w.active_trains()
			var near: PackedInt32Array = w._core.trains_near_point(entry.switch) if entry.switch != "" else PackedInt32Array()
			if RailWorld.verify_native and entry.switch != "":
				w._native_verify_near(entry.switch, near)
			var single := false
			if not section.is_empty():
				var line := section + ":" + str(entry.dir)
				single = not lines.has(line)
				lines[line] = true
			if single or not near.is_empty():
				# The path test as a plain loop, not a lambda per train (perf; the
				# same first match, so the same single row).
				var sections: Dictionary = w.single_line_sections
				var entry_dir = entry.dir
				for index in trains.size():
					var t: Train = trains[index]
					if single:
						for p in t.path:
							if sections.get(p.edge, "") == section and p.dir != entry_dir:
								_add(result, seen, t.id, "single_line", section)
								break
					if near.has(index):
						if not w._train_waiting_before_point(t,entry.switch,signal_id):
							_add(result, seen, t.id, "point_clearance", entry.switch)
		else:
			for t: Train in w.active_trains():
				if not section.is_empty() and t.path.any(func(p): return w.single_line_sections.get(p.edge, "") == section and p.dir != entry.dir):
					_add(result, seen, t.id, "single_line", section)
				if entry.switch != "" and w._train_near_switch(t, entry.switch):
					if not w._train_waiting_before_point(t,entry.switch,signal_id):
						_add(result, seen, t.id, "point_clearance", entry.switch)
		for sig in w.conflicting_signals(entry,signal_id):
			var owner: String = sig.owner
			if owner.is_empty():
				var trains: Array = w.active_trains()
				if ahead.is_empty() and not trains.is_empty():
					for t: Train in trains: ahead.append(w.next_signal(t))
				var distance := INF
				for k in trains.size():
					var ns: Dictionary = ahead[k]
					if not ns.is_empty() and ns.id == sig.id and ns.distance < distance:
						owner = trains[k].id; distance = ns.distance
			_add(result, seen, owner, "reserved", sig.id)
	return result

## The trains on or bound over a track too close beside the route (sim/fouling.gd).
static func _fouling(w, signal_id: String, option: Dictionary, result: Array, seen: Dictionary) -> void:
	var sig: Dictionary = w.signals[signal_id]
	var places: Array = w.Fouling.places(w, sig, option.edges)
	if places.is_empty(): return
	var me: String = w.Fouling.asker(w, sig)
	for place in places:
		var by: Dictionary = w.Fouling.taken(w, place, signal_id, me)
		if by.has("train"): _add(result, seen, by.train, "fouling", place[2])
		elif by.has("route"):
			var owner: String = w.signals[by.route].owner
			if owner.is_empty():
				# The train that will take it: the nearest with that signal next.
				var distance := INF
				for t: Train in w.active_trains():
					var ns: Dictionary = w.next_signal(t)
					if not ns.is_empty() and ns.id == by.route and ns.distance < distance:
						owner = t.id; distance = ns.distance
			_add(result, seen, owner, "reserved", by.route)

static func _add(rows: Array, seen: Dictionary, train: String, kind: String, resource: String) -> void:
	var key := train + ":" + kind + ":" + resource
	if seen.has(key): return
	seen[key] = true
	rows.append({train=train, kind=kind, resource=resource})

static func cycles(dependencies: Dictionary) -> Array:
	# Small service graph: deterministic reachability components, including only
	# services whose every possible road is blocked (not merely one busy road).
	var result: Array = []
	var consumed := {}
	var ids: Array = dependencies.keys().map(func(id):return str(id)); ids.sort()
	for id in ids:
		if consumed.has(id): continue
		var reachable := _reachable(dependencies, id)
		var group: Array = []
		for other in ids:
			if reachable.has(other) and _reachable(dependencies, other).has(id): group.append(other)
		if group.size() < 2: continue
		for other in group: consumed[other] = true
		result.append(group)
	return result

static func _reachable(edges: Dictionary, start: String) -> Dictionary:
	var seen := {}
	var pending: Array = edges.get(start, []).duplicate()
	while not pending.is_empty():
		var id: String = pending.pop_back()
		if seen.has(id): continue
		seen[id] = true
		pending.append_array(edges.get(id, []))
	return seen
