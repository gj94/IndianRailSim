extends "res://tools/loops_lockup.gd"
## Tries to lock up a full terminus (docs/whole-map/dispatch.md): more trains than it has roads, by chance,
## that end there and go to the depot, start there out of the depot, or call on the way through, so close
## together that rakes coming out, empties going in and trains running in want the same throat and the last
## free road. Every train must reach its last call, every empty its depot, and no safety rule be broken.
##   <godot> --headless --path . --script res://tools/terminus_lockup.gd -- --at=QLN --up=KYJ --down=VAK
##     [--from=0] [--to=5] [--trains=14] [--spread=30] [--rules=own_lead:1,...] [--say]
## Up trains leave the terminus for --up (direction -1), down trains for --down (1).

func once(seed_value: int) -> Dictionary:
	var rng := RandomNumberGenerator.new(); rng.seed = hash("terminus %d" % seed_value)
	Kerala.todays_railway(false)
	var w := Kerala.build(true)
	Trial.steady(w)
	for pair in _arg("rules").split(",", false): w.dispatcher().rules[pair.get_slice(":", 0)] = pair.get_slice(":", 1) == "1"
	w.clock_start = 9.5 * 3600.0
	var at := _arg("at", "QLN"); var side := {-1: _arg("up", "KYJ"), 1: _arg("down", "VAK")}
	var roads: Array = Frames.by_code(w, at).platform_tracks.filter(func(r): return float(Frames.by_code(w, at).platform_details[r].get("platform_width", 0.0)) > 0.0)
	var report := {ok = false, text = "", notes = [], main = 0, other = 0, free = 0, slow = 0, face = 0}
	var made := {start = 0, end = 0, call = 0}
	for i in int(_arg("trains", "14")):
		var kind: Array = KINDS[rng.randi_range(0, KINDS.size() - 1)]
		var dir := 1 if rng.randf() < .5 else -1
		# Two in five start here, two end here, one calls here on its way.
		var what: String = ["start", "start", "end", "end", "call"][rng.randi_range(0, 4)]
		var codes: Array = {start = [at, side[dir]], end = [side[-dir], at], call = [side[-dir], at, side[dir]]}[what]
		var calls: Array = codes.map(func(c): return _call(w, c, dir, kind[0]))
		# (Booked on any road it fits, not the first: several may be booked on one.)
		var k := codes.find(at)
		var fits: Array = roads.filter(func(r): return w.graph.allows(r, dir) and Berth.capacity(w, r) >= _lengths[kind[0]])
		var road: String = fits[rng.randi_range(0, fits.size() - 1)]
		if not calls[k].is_empty(): calls[k][3] = [int(road.get_slice("_P", 1))]
		var minute := rng.randi_range(0, int(_arg("spread", "30"))) + (20 if what == "start" else 0)
		var t: Train = null if calls.has([]) else Services.service(w, "%s%d" % [what.left(1).to_upper(), i], kind[0], calls, "10:%02d" % minute, kind[1], true)
		if t == null: report.notes.append("%s %s cannot be booked on %s" % [what, kind[0], road]); continue
		# (Its road is a wish, as in most of the day's bookings: a train bound to one that no empty can
		# leave for the depot by would stand outside for ever, whatever the dispatcher does.)
		for stop: Dictionary in t.timetable.stops: stop.erase("platforms")
		t.dispatch_priority = kind[2]; made[what] += 1
	w.dispatcher().enabled = true
	var seen: int = w._event_seq; var unsafe := []; var moved := {}; var full := 0; var rakes := {}; var longest := 0.0
	var limit := float(_arg("limit", "240")) * 60.0
	while w.time < limit:
		for i in int(1.0 / STEP): w.step(STEP)
		_nameless(w)
		for e: Dictionary in w.events:
			if e.seq > seen and e.kind in Trial.UNSAFE: unsafe.append(e.text)
		seen = w._event_seq
		var occupied: Dictionary = w.occupancy()
		if roads.all(func(r): return occupied.has(r)): full += 1
		for t: Train in w.active_trains():
			if t.depot.get("phase", "") == "positioning": rakes[t.id] = true
			if t.service_complete and _over(t): continue
			if t.service_complete and t.speed < .01 and Frames.call_code(t.completed_timetable.stops[-1] if t.completed_timetable != null else t.timetable.stops[-1]) != at:
				t.lifecycle = "stored"; t.path = [] # (done at the far end: taken off, as in loops_lockup)
				for held in w.dispatch_holds.keys():
					if held == t.id or w.dispatch_holds[held].get("other", "") == t.id: w.dispatch_holds.erase(held)
				continue
			if not moved.has(t.id) or absf(moved[t.id][0] - t.odometer) > .5: moved[t.id] = [t.odometer, w.clock_seconds()]
			longest = maxf(longest, w.clock_seconds() - moved[t.id][1])
		if w.trains.values().all(func(t): return t.service_complete and _over(t)): break
	var left := w.trains.values().filter(func(t): return not (t.service_complete and _over(t)))
	report.notes.append("%d started here, %d of them out of the depot, %d ended, %d called; every road taken %d min; longest stand %d min" % [made.start, rakes.size(), made.end, made.call, roundi(full / 60.0), roundi(longest / 60.0)])
	if not unsafe.is_empty(): report.text = "safety: " + "; ".join(unsafe.slice(0, 3))
	elif not left.is_empty(): report.text = "%d trains never done: %s\n%s" % [left.size(), left.map(func(t): return "%s %s %s" % [t.id, t.lifecycle, t.status]), Trial.told(Trial.waiting(w, moved, 0.0))]
	else: report.ok = true; report.text = "all done after %d min" % roundi(w.time / 60.0)
	for text in _nobody: print("%d NOBODY NAMED %d s, first %s: %s" % [seed_value, _nobody[text][0], _nobody[text][1], text])
	_nobody.clear()
	return report

## Its working is over: in the depot, or off the railway.
func _over(t: Train) -> bool:
	return t.lifecycle == "stored" or t.depot.get("phase", "") == "stabled"
