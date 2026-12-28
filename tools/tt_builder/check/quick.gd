extends RefCounted
## The instant checks of a ttb/1 document (checker.gd quick): each service
## routed over the road-level model of the sim's railway (network.gd,
## routing.gd), its running times against the technical minimum of its own
## stock (running.gd), its dwells against the sim's passenger exchange
## (dwell.gd), its platforms, and the services against each other: platforms
## used twice at once, opposing trains on a single line, and trains due into a
## block before the one ahead has cleared it. docs/tt-builder-check.md has the
## rules and their reasons.
const Network := preload("res://tools/tt_builder/check/network.gd")
const Routing := preload("res://tools/tt_builder/check/routing.gd")
const Running := preload("res://tools/tt_builder/check/running.gd")
const Dwell := preload("res://tools/tt_builder/check/dwell.gd")
const Stock := preload("res://sim/stock/ported_stock.gd")
const Reversal := preload("res://sim/reversal.gd")
const Clock := preload("res://sim/world_clock.gd")
const DepotWorkings := preload("res://sim/depot_workings.gd")
const Lifecycle := preload("res://sim/service_lifecycle.gd")
const AutoControl := preload("res://sim/automatic_control.gd")
const Export := preload("res://tools/tt_builder/core/export_game.gd")
const Catalogue := preload("res://tools/tt_builder/core/catalogue.gd")

## Recovery margin on the technical minimum running time (a share of it): the
## time a train can make up when it runs late.
const MARGIN := .07
## How far under the minimum running time a booking may be before it is an
## error (below: "no margin"). Lone trains on the native core ran within 5.2 s
## and 0.8% of the minimum (81 legs); in the shipped day's full traffic 45 of
## 6896 legs ran up to 8.3 s and 2.8% under it (docs/tt-builder-check.md).
const TOLERANCE_SECONDS := 10.0
const TOLERANCE_SHARE := .03
## A dwell shorter than the passengers need by this much is reported at that
## stop; smaller shortfalls are added up for the whole service.
const DWELL_SHORT_SECONDS := 15.0
const DWELL_TOTAL_SECONDS := 30.0
## A run this many times the recommended time, and this much longer, is far
## too slow.
const SLOW_SHARE := 1.5
const SLOW_SECONDS := 600.0
## Under this between one train leaving a platform road and the next arriving,
## the next one's route cannot be set in time.
const PLATFORM_GAP := 120.0
## A rake made ready at its platform is there only Lifecycle.PREPARATION before it leaves. Another train that
## can be there less than this long after the departure has the road set for it first, and the start waits it out.
const START_BEFORE := 330.0
## A rake out of the depot is on its way to the platform for about this long (measured in a day run).
const DEPOT_RUN := 300.0
## The same between opposing trains on a single line.
const SINGLE_GAP := 60.0
## Suggested times are whole minutes.
const ROUND := 60.0

static var _runs := {}
static var _plans := {}
static var _catalogue: RefCounted

## The core catalogue, read once (for the stock's class and rakes).
static func catalogue() -> RefCounted:
	if _catalogue == null:_catalogue = Catalogue.load()
	return _catalogue

static func finding(service: String, call_index: int, severity: String, kind: String, message: String, suggestion = {}, detail: Dictionary = {}) -> Dictionary:
	return {service = service, call_index = call_index, severity = severity, kind = kind, message = message, suggestion = suggestion, detail = detail}

static func run(doc: Dictionary, cat = null) -> Array:
	var out := []
	var services = doc.get("services")
	if not services is Array:
		out.append(finding("", -1, "error", "document", "The document has no list of services."))
		return out
	if not Network.ready() and Network.building():
		out.append(finding("", -1, "info", "model_loading", "The railway is still being read; the checks of running times, platforms and conflicts follow in a few seconds."))
		return out
	var m := Network.model(true)
	if cat == null:cat = catalogue()
	var views := []
	var ids := {}
	for i in services.size():
		views.append(_view(m, cat, services[i], i, ids, out))
	for v: Dictionary in views:
		if not v.routed:continue
		_call_checks(m, v, out)
		_running_checks(m, v, out)
		_dwell_checks(m, v, out)
	var routed := views.filter(func(v): return v.routed)
	_platform_checks(m, routed, out)
	_single_line_checks(m, routed, out)
	_headway_checks(m, routed, out)
	var order := {}
	for v: Dictionary in views:order[v.id] = v.index
	var rank := {error = 0, warn = 1, info = 2}
	out.sort_custom(func(a, b):
		var ia: int = order.get(a.service, -1)
		var ib: int = order.get(b.service, -1)
		if ia != ib:return ia < ib
		if a.call_index != b.call_index:return a.call_index < b.call_index
		return rank.get(a.severity, 3) < rank.get(b.severity, 3))
	return out

# --- one service --------------------------------------------------------------

## A service as the checks see it. Faults in the document itself (unknown
## stations, stock or platforms, missing or misordered times, ...) are
## Document.validate()'s to report (tools/tt_builder/core/document.gd); here a
## service with one is only noted as not checked.
static func _view(m: Dictionary, cat, s, index: int, ids: Dictionary, out: Array) -> Dictionary:
	var v := {index = index, id = "", routed = false}
	if not s is Dictionary:return v
	var id := str(s.get("id", ""))
	v.id = id if not id.is_empty() else "#%d" % (index + 1)
	v.name = str(s.get("name", v.id))
	var skip := func(why: String) -> Dictionary:
		out.append(finding(v.id, -1, "info", "not_checked", "%s is not checked for running times, platforms and conflicts until %s." % [v.id, why]))
		return v
	if id.is_empty() or ids.has(id):return skip.call("it has an id of its own")
	ids[id] = true
	var stock := str(s.get("stock", ""))
	if stock not in Stock.CHOICES:return skip.call("its train is one of the game's stock")
	v.stock = stock
	# The train as the export makes it for the game (export_game.gd): its class
	# sets the speed cap (110 km/h, a Vande Bharat 130, or its own speed_kmh,
	# never above the stock's), its rake the length and mass.
	var klass: String = Export.service_class(s, cat)
	v.rake = Export.service_rake(s, cat)
	var top: float = Running.train_for(stock, 0.0, v.rake).max_speed * 3.6
	v.cap = clampf(float(s.get("speed_kmh", Export.SPEED_KMH.get(klass, 110.0))), 5.0, top)
	v.train = Running.train_for(stock, v.cap, v.rake)
	var calls = s.get("calls")
	if not calls is Array or calls.size() < 2:return skip.call("it has a first and a last call")
	v.calls = calls
	var n: int = calls.size()
	var fatal := false
	var spec := []
	var t_in := []
	var t_out := []
	var stop := []
	for k in n:
		var c = calls[k]
		if not c is Dictionary:return skip.call("its calls are put right")
		var code := str(c.get("station", ""))
		var platform := str(c.get("platform", ""))
		# A first or last call marked as a pass is checked as the stop it must be.
		var passing: bool = bool(c.get("pass", false)) and k > 0 and k < n - 1
		if not m.stations.has(code):fatal = true
		elif not platform.is_empty() and platform not in m.stations[code].roads:platform = ""
		var arr := float(c.get("arr", -1))
		var dep := float(c.get("dep", -1))
		var a := -1.0
		var d := -1.0
		if k == 0:
			a = dep
			d = dep
		elif k == n - 1:
			a = arr
			d = arr
		elif passing:
			a = dep if dep >= 0 else arr
			d = a
		else:
			a = arr
			d = dep
			if dep < arr:fatal = true
		if a < 0 or d < 0:fatal = true
		if k > 0 and a >= 0 and t_out[k - 1] >= 0 and a < t_out[k - 1]:fatal = true
		if k > 0 and code == spec[k - 1].station:fatal = true
		spec.append({station = code, road = platform, stop = not passing})
		t_in.append(a)
		t_out.append(d)
		stop.append(not passing)
	if fatal:return skip.call("its stations and times are put right")
	v.spec = spec
	v.t_in = t_in
	v.t_out = t_out
	v.stop = stop
	var t: Train = v.train
	var plan_key := "%s|%.3f|%.4f" % [JSON.stringify(spec), t.length, t.max_speed]
	var plan: Dictionary = _plans.get(plan_key, {})
	if plan.is_empty():
		plan = Routing.plan(m, spec, t.length, t.max_speed, t)
		if _plans.size() > 4096:_plans.clear()
		_plans[plan_key] = plan
	if not plan.ok:
		_route_failure(m, v, plan, out)
		return v
	v.plan = plan
	# The runs from each stop to the next (passes timed on the way).
	v.runs = []
	var a := 0
	for b in range(1, n):
		if not stop[b]:continue
		v.runs.append(_run(m, v, a, b))
		a = b
	v.routed = true
	return v

## The minimum run from stop a to stop b of a service, memoized.
static func _run(m: Dictionary, v: Dictionary, a: int, b: int) -> Dictionary:
	var t: Train = v.train
	var clock: float = v.t_out[a]
	var key := PackedStringArray([v.stock, v.rake, str(t.max_speed), _timed_state(m, clock)])
	for k in range(a, b + 1):
		var c: Dictionary = v.plan.calls[k]
		key.append("%s%d%d" % [c.road, c.dir_in, c.dir_out])
		if k < b:
			for hop: Array in v.plan.hops[k]:key.append("%s%d>%d" % [hop[0], hop[1], hop[4]])
	var text := "|".join(key)
	var kept = _runs.get(text)
	if kept == null:
		var pc := Routing.pieces(m, v.plan, a, b, t.length, true, true, clock)
		var r := Running.run(t, pc.pieces, pc.end_x, true, true, pc.marks, pc.road_from, pc.zone_from)
		kept = {pc = pc, r = r, start = Running.horn_seconds() + Running.ramp_seconds()}
		kept.sections = _sections(m, kept)
		kept.blocks = _blocks(m, kept, t)
		if _runs.size() > 20000:_runs.clear()
		_runs[text] = kept
	return {a = a, b = b, pc = kept.pc, r = kept.r, start = kept.start, sections = kept.sections, blocks = kept.blocks, memo = kept}

## The single-line sections a run crosses: [{section, edge, dir, from_x, to_x,
## autos (block signals on it), dirs ({edge: dir}), from_code, to_code}].
static func _sections(m: Dictionary, run: Dictionary) -> Array:
	var out := []
	var current := ""
	var entry := {}
	var last_code := ""
	for e: Array in run.pc.edges:
		var id: String = e[0]
		if m.roads.has(id):
			if not entry.is_empty() and entry.to_code.is_empty():entry.to_code = m.roads[id].station
			last_code = m.roads[id].station
		var section: String = m.edges[id][4] if m.edges.has(id) else ""
		if section != current:
			current = section
			if not section.is_empty():
				entry = {section = section, edge = id, dir = int(e[1]), from_x = float(e[2]), to_x = float(e[2]), autos = 0, dirs = {}, from_code = last_code, to_code = ""}
				out.append(entry)
		if not section.is_empty():
			entry.to_x = float(e[2]) + float(m.edges[id][0])
			entry.dirs[id] = int(e[1])
			for sig: Array in m.signals.get("%s|%d" % [id, int(e[1])], []):
				if sig[1]:entry.autos += 1
	return out

## The block signals of a run's plain line: [[x, sighting x, next signal x, key]],
## the sighting point where its driver must see the signal clear not to brake.
static func _blocks(m: Dictionary, run: Dictionary, t: Train) -> Array:
	var sigs := []
	for e: Array in run.pc.edges:
		var id: String = e[0]
		if m.roads.has(id) and float(e[2]) < 0.0:continue
		for sig: Array in m.signals.get("%s|%d" % [id, int(e[1])], []):
			var x: float = float(e[2]) + float(sig[0])
			if x > 0.0 and x < float(run.pc.end_x):sigs.append([x, bool(sig[1]) and not m.roads.has(id), "%s|%d|%.0f" % [id, int(e[1]), float(sig[0])]])
	sigs.sort_custom(func(p, q): return p[0] < q[0])
	var comfort: float = t.service_decel * AutoControl.COMFORT_FRACTION
	var out := []
	for i in range(sigs.size() - 1):
		if not sigs[i][1]:continue
		var x: float = sigs[i][0]
		var speed := _speed_at(run, x)
		var sighting := speed * speed / (2.0 * comfort) + speed * AutoControl.ANTICIPATION_SECONDS + 6.0
		out.append([x, maxf(0.0, x - sighting), float(sigs[i + 1][0]), sigs[i][2]])
	return out

## The variants of the timed limits in force at a clock time ("" when none).
static func _timed_state(m: Dictionary, clock: float) -> String:
	if m.timed.is_empty():return ""
	var minute := fposmod(clock / 60.0, 1440.0)
	var parts := PackedStringArray()
	for z: Dictionary in m.timed:
		var on := -1
		for i in z.variants.size():
			var w: Dictionary = z.variants[i]
			if (minute >= w.from and minute < w.to) if w.from <= w.to else (minute >= w.from or minute < w.to):
				on = i
				break
		parts.append(str(on))
	return ",".join(parts)

static func _route_failure(m: Dictionary, v: Dictionary, plan: Dictionary, out: Array) -> void:
	var t: Train = v.train
	var asked := []
	for k in v.spec.size():
		if not str(v.spec[k].road).is_empty():asked.append(k)
	if not asked.is_empty():
		var free: Array = v.spec.map(func(c): return {station = c.station, road = "", stop = c.stop})
		var open := Routing.plan(m, free, t.length, t.max_speed, t)
		if open.ok:
			for k: int in asked:
				var one := free.duplicate(true)
				one[k].road = v.spec[k].road
				if Routing.plan(m, one, t.length, t.max_speed, t).ok:continue
				var road: String = v.spec[k].road
				out.append(finding(v.id, k, "error", "platform_unreachable", "%s: %s at %s cannot be reached from the previous call or does not lead on to the next one%s; %s can." % [v.id, _road_label(m, road), _name(m, v.spec[k].station), _direction_note(m, road), _road_label(m, open.calls[k].road)], {platform = open.calls[k].road}))
			return
	# A stop where no platform serves the way the train runs (a halt with a
	# platform on one line only): routed over every road, it gets through.
	var anywhere: Array = v.spec.map(func(c): return {station = c.station, road = c.road, stop = c.stop, any = true})
	var through := Routing.plan(m, anywhere, t.length, t.max_speed, t)
	if through.ok:
		var n: int = v.spec.size()
		var reported := 0
		for k in n:
			if not v.spec[k].stop or not str(v.spec[k].road).is_empty() or not m.stations[v.spec[k].station].open:continue
			var road: String = through.calls[k].road
			if m.roads[road].face and Network.capacity(m, road) >= t.length - .001:continue
			var way: int = through.calls[k].dir_out if k == 0 else through.calls[k].dir_in
			var served := false
			for r: String in m.stations[v.spec[k].station].roads:
				if m.roads[r].face and Network.capacity(m, r) >= t.length - .001 and Network.allows(m, r, way):served = true
			if served:continue
			var running := "starting" if k == 0 else ("arriving" if k == n - 1 else "running")
			out.append(finding(v.id, k, "error", "station_no_platform", "%s: %s has no platform for a train of this length %s this way; it can only pass there." % [v.id, _name(m, v.spec[k].station), running], {"pass": true} if k > 0 and k < n - 1 else {}))
			reported += 1
		if reported > 0:return
	var k: int = maxi(1, int(plan.error_call))
	out.append(finding(v.id, k, "error", "no_route", "%s: no track route from %s to %s that this train can take running on (a train cannot turn back at a pass)." % [v.id, _name(m, v.spec[k - 1].station), _name(m, v.spec[k].station)]))

static func _direction_note(m: Dictionary, road: String) -> String:
	var dirs: int = m.roads[road].dirs
	return "" if dirs == 0 else " (it is worked one way only)"

# --- calls: platforms, origins, reversals ------------------------------------

static func _call_checks(m: Dictionary, v: Dictionary, out: Array) -> void:
	var t: Train = v.train
	var n: int = v.spec.size()
	for k in n:
		var code: String = v.spec[k].station
		var road: String = v.plan.calls[k].road
		var asked := not str(v.spec[k].road).is_empty()
		if not v.stop[k]:continue
		var info: Dictionary = m.roads[road]
		if not info.face:
			# A platform road without a face, or a station closed to passengers,
			# is Document.validate()'s (no_platform, no_passengers).
			if not asked and m.stations[code].open:
				out.append(finding(v.id, k, "error", "station_no_platform", "%s: %s has no passenger platform this train can use; it can only pass." % [v.id, _name(m, code)], {"pass": true} if k > 0 and k < n - 1 else {}))
			continue
		var room := Network.capacity(m, road)
		if room < t.length - .001:
			var better := _suitable(m, code, t.length)
			var text := "%s: %s at %s holds a train of %.0f m; this %s is %.0f m long." % [v.id, _road_label(m, road), _name(m, code), room, Stock.LABELS.get(v.stock, v.stock), t.length]
			if better.is_empty() and not asked:text += " No platform there is long enough."
			out.append(finding(v.id, k, "error", "platform_short", text, {platform = better} if not better.is_empty() else {}, {room_m = room, train_m = t.length}))
		if v.plan.calls[k].reverse:
			var minutes := Reversal.default_minutes(t)
			var dwell: float = v.t_out[k] - v.t_in[k]
			if dwell < minutes * 60.0 - .5:
				out.append(finding(v.id, k, "error", "reversal_time", "%s: the train turns back at %s and needs at least %d minutes there to %s; %s are booked." % [v.id, _name(m, code), roundi(minutes), "change ends" if t.can_change_ends else "run the locomotive round", _duration(dwell)], {dep = _up(v.t_in[k] + minutes * 60.0)}, {minimum_s = minutes * 60.0}))
			else:
				out.append(finding(v.id, k, "info", "reverses", "%s turns back at %s (%s)." % [v.id, _name(m, code), "changes ends" if t.can_change_ends else "the locomotive runs round"]))

## A road of the station a stopping train of `length` can use ("" if none).
static func _suitable(m: Dictionary, code: String, length: float) -> String:
	for r: String in m.stations[code].roads:
		if m.roads[r].face and Network.capacity(m, r) >= length - .001:return r
	return ""

# --- running times ------------------------------------------------------------

## Seconds from leaving call k to reaching call k+1 at the technical minimum.
static func minimum_between(v: Dictionary, k: int) -> float:
	for run: Dictionary in v.runs:
		if k >= run.a and k < run.b:
			var marks: Array = run.r.marks
			return float(marks[k + 1 - run.a]) - float(marks[k - run.a]) + (run.start if k == run.a else 0.0)
	return 0.0

static func _running_checks(m: Dictionary, v: Dictionary, out: Array) -> void:
	var n: int = v.spec.size()
	for k in n - 1:
		var minimum := minimum_between(v, k)
		var booked: float = v.t_in[k + 1] - v.t_out[k]
		# Before calling it too fast: the stops' other roads, where they are left
		# to the dispatcher, may be quicker than the ones the routing estimate chose.
		if booked < minimum - maxf(TOLERANCE_SECONDS, minimum * TOLERANCE_SHARE):
			minimum = minf(minimum, _fastest_between(m, v, k))
		var recommended := ceilf(minimum * (1.0 + MARGIN))
		var from := _name(m, v.spec[k].station)
		var to := _name(m, v.spec[k + 1].station)
		var detail := {minimum_s = minimum, recommended_s = recommended, booked_s = booked}
		var target := _up(v.t_out[k] + recommended)
		var suggestion := _arrival_suggestion(v, k + 1, target)
		var tolerance := maxf(TOLERANCE_SECONDS, minimum * TOLERANCE_SHARE)
		if booked < minimum - tolerance:
			out.append(finding(v.id, k + 1, "error", "run_too_fast", "%s: %s from %s to %s is booked; this %s needs at least %s (its technical minimum on this route), and with a %d%% recovery margin %s: due %s." % [v.id, _duration(booked), from, to, Stock.LABELS.get(v.stock, v.stock), _duration(minimum), roundi(MARGIN * 100), _duration(recommended), _clock(target)], suggestion, detail))
		elif booked < recommended - .5:
			var against := ("only %s over the technical minimum %s" % [_duration(booked - minimum), _duration(minimum)]) if booked >= minimum else ("%s under the technical minimum %s, within the checks' accuracy" % [_duration(minimum - booked), _duration(minimum)])
			out.append(finding(v.id, k + 1, "info", "run_no_margin", "%s: %s from %s to %s is %s; the train cannot make up lost time there (%d%% margin: %s)." % [v.id, _duration(booked), from, to, against, roundi(MARGIN * 100), _duration(recommended)], suggestion, detail))
		elif booked > recommended * SLOW_SHARE and booked - recommended > SLOW_SECONDS:
			out.append(finding(v.id, k + 1, "warn", "run_too_slow", "%s: %s from %s to %s is booked; the train needs only %s (%s with a %d%% margin), so it will wait about %s on the way or arrive early." % [v.id, _duration(booked), from, to, _duration(minimum), _duration(recommended), roundi(MARGIN * 100), _duration(booked - recommended)], suggestion, detail))

static func _fastest_between(m: Dictionary, v: Dictionary, k: int) -> float:
	for run: Dictionary in v.runs:
		if k < run.a or k >= run.b:continue
		# Under the limits of the hour in which it starts and, where a limit by the clock changes on
		# the way, of the hour in which it arrives. Once for each run and hour (kept with it).
		var least := INF
		for clock: float in [v.t_out[run.a], v.t_in[run.b]]:
			var name := "fastest " + _timed_state(m, clock)
			if not run.memo.has(name):
				var made := Routing.fastest(m, v.spec.slice(run.a, run.b + 1), v.train, true, true, clock)
				run.memo[name] = made.r.marks if made.ok else []
			var marks: Array = run.memo[name]
			if not marks.is_empty():least = minf(least, float(marks[k + 1 - run.a]) - float(marks[k - run.a]) + (run.start if k == run.a else 0.0))
		return least
	return INF

## Times for call k so that it is due at `at`, keeping its dwell.
static func _arrival_suggestion(v: Dictionary, k: int, at: float) -> Dictionary:
	var c: Dictionary = v.calls[k]
	if not v.stop[k]:
		var s := {}
		if float(c.get("dep", -1)) >= 0:s.dep = at
		if float(c.get("arr", -1)) >= 0 or s.is_empty():s.arr = at
		return s
	var s := {arr = at}
	if k < v.spec.size() - 1:s.dep = at + maxf(0.0, v.t_out[k] - v.t_in[k])
	return s

# --- dwells -------------------------------------------------------------------

static func _dwell_checks(m: Dictionary, v: Dictionary, out: Array) -> void:
	var n: int = v.spec.size()
	var stops := []
	var major := []
	for k in n:
		if not v.stop[k]:continue
		stops.append(k)
		major.append(bool(m.stations[v.spec[k].station].major))
	var exchange := Dwell.exchanges(v.id, v.stock, major, v.rake)
	var lost := []
	for i in stops.size():
		var k: int = stops[i]
		var needs: float = exchange[i]
		var code: String = v.spec[k].station
		if i == 0:
			# Boarding at the origin begins a minute before the departure.
			if needs > 60.5:
				out.append(finding(v.id, k, "info", "origin_boarding", "%s: boarding at %s takes about %s and begins a minute before departure, so the train leaves about %s late." % [v.id, _name(m, code), _duration(needs), _duration(needs - 60.0)], {}, {exchange_s = needs}))
			continue
		if k == n - 1:continue
		var dwell: float = v.t_out[k] - v.t_in[k]
		if dwell < needs - .5:lost.append([k, needs - dwell])
		if dwell < needs - DWELL_SHORT_SECONDS:
			var kind := "major station" if major[i] else "station"
			out.append(finding(v.id, k, "warn", "dwell_short", "%s: %s at %s is booked; passengers need about %s to get off and on this %s at this %s, so it will leave about %s late." % [v.id, _duration(dwell), _name(m, code), _duration(needs), Stock.LABELS.get(v.stock, v.stock), kind, _duration(needs - dwell)], {dep = _up(v.t_in[k] + needs)}, {exchange_s = needs, dwell_s = dwell}))
	# Many stops a few seconds short add up.
	var total := 0.0
	for row: Array in lost:total += float(row[1])
	if total >= DWELL_TOTAL_SECONDS and not lost.any(func(row): return float(row[1]) >= DWELL_SHORT_SECONDS):
		out.append(finding(v.id, int(lost[0][0]), "info", "dwells_short", "%s: at %d stops passengers need a little longer than the booked dwell; together the train loses about %s." % [v.id, lost.size(), _duration(total)], {}, {lost_s = total, stops = lost.map(func(row): return int(row[0]))}))

# --- platforms ---------------------------------------------------------------

## When service v holds the road of call k: [from, to] (clock seconds).
static func _holding(m: Dictionary, v: Dictionary, k: int) -> Vector2:
	var n: int = v.spec.size()
	var t: Train = v.train
	var code: String = v.spec[k].station
	var from: float = v.t_in[k]
	var to: float = v.t_out[k]
	var arriving := _run_ending(v, k)
	var leaving := _run_starting(v, k)
	if not v.stop[k]:
		var run := _run_through(v, k)
		var j: int = k - run.a
		var x: float = run.pc.marks[j]
		var entry := _road_entry(run, x)
		return Vector2(v.t_in[k] - (_t_at(run, x) - _t_at(run, entry)), v.t_out[k] + (_t_at(run, minf(run.pc.end_x, entry + float(m.roads[v.plan.calls[k].road].length) + t.length)) - _t_at(run, x)))
	if not arriving.is_empty():from = v.t_in[k] - (float(arriving.r.seconds) - _t_at(arriving, arriving.pc.road_from))
	if k == 0:
		var in_at := float(v.calls[0].get("edge_arr", -1))
		if in_at >= 0.0:
			# Come in from beyond the map: on the road from when it runs in, with no rake to make ready.
			from = in_at - float(m.roads[v.plan.calls[k].road].length) / maxf(1.0, minf(t.max_speed, Network.edge_limit(m, v.plan.calls[k].road)))
		else:
			var lead := float(m.stations[code].depot_lead[str(v.plan.calls[k].dir_out)])
			from = v.t_out[k] - (maxf(Lifecycle.PREPARATION, lead - DEPOT_RUN) if lead > 0.0 else Lifecycle.PREPARATION)
	if not leaving.is_empty():
		var first: Array = leaving.pc.pieces[1]
		to = v.t_out[k] + leaving.start + _t_at(leaving, minf(leaving.pc.end_x, float(first[1]) + t.length))
	if k == n - 1:
		var out_at := float(v.calls[k].get("edge_dep", -1))
		# On beyond the map: gone when its tail is off the road, with no rake to unload.
		if out_at >= 0.0:to = out_at + (float(m.roads[v.plan.calls[k].road].length) * .5 + t.length) / maxf(1.0, minf(t.max_speed, Network.edge_limit(m, v.plan.calls[k].road)))
		else:to = v.t_in[k] + DepotWorkings.UNLOAD_SECONDS + PLATFORM_GAP
	return Vector2(from, to)

static func _run_ending(v: Dictionary, k: int) -> Dictionary:
	for run: Dictionary in v.runs:
		if run.b == k:return run
	return {}

static func _run_starting(v: Dictionary, k: int) -> Dictionary:
	for run: Dictionary in v.runs:
		if run.a == k:return run
	return {}

static func _run_through(v: Dictionary, k: int) -> Dictionary:
	for run: Dictionary in v.runs:
		if k > run.a and k < run.b:return run
	return {}

## Head position where the run enters the road timed at x.
static func _road_entry(run: Dictionary, x: float) -> float:
	var entry := 0.0
	for e: Array in run.pc.edges:
		if float(e[2]) <= x + .001:entry = float(e[2])
	return entry

static func _platform_checks(m: Dictionary, views: Array, out: Array) -> void:
	var by_road := {}
	var by_station := {}
	for v: Dictionary in views:
		for k in v.spec.size():
			var hold := _holding(m, v, k)
			var road: String = v.plan.calls[k].road
			var code: String = v.spec[k].station
			var entry := {v = v, k = k, from = hold.x, to = hold.y, road = road}
			if not str(v.spec[k].road).is_empty():
				if not by_road.has(road):by_road[road] = []
				by_road[road].append(entry)
			if v.stop[k]:
				if not by_station.has(code):by_station[code] = []
				by_station[code].append(entry)
	for road: String in by_road:
		var list: Array = by_road[road]
		list.sort_custom(func(a, b): return a.from < b.from)
		for i in list.size():
			for j in range(i + 1, list.size()):
				var a: Dictionary = list[i]
				var b: Dictionary = list[j]
				if b.from >= a.to + PLATFORM_GAP:break
				if a.v == b.v:continue
				var code: String = b.v.spec[b.k].station
				var others := list.filter(func(e): return e.from < b.to + PLATFORM_GAP and e.to + PLATFORM_GAP > b.from).map(func(e): return e.road)
				var free := _free_road(m, code, b.v.train.length, b.v.stop[b.k], others, by_road, b.from, b.to)
				var suggestion := {platform = free} if not free.is_empty() else {}
				if b.from < a.to:
					out.append(finding(b.v.id, b.k, "error", "platform_clash", "%s: %s at %s is still held by %s from %s to %s when %s needs it from %s." % [b.v.id, _road_label(m, road), _name(m, code), a.v.id, _clock(a.from), _clock(a.to), b.v.id, _clock(b.from)], suggestion, {other = a.v.id}))
				else:
					out.append(finding(b.v.id, b.k, "warn", "platform_tight", "%s: %s at %s is free only %s before %s needs it (after %s); allow at least %s for the route to be set." % [b.v.id, _road_label(m, road), _name(m, code), _duration(b.from - a.to), b.v.id, a.v.id, _duration(PLATFORM_GAP)], suggestion, {other = a.v.id}))
	_starts_wanted(m, by_road, out)
	# More trains standing at a station at once than it has platforms.
	for code: String in by_station:
		var faces: int = m.stations[code].roads.filter(func(r): return m.roads[r].face).size()
		if faces == 0:continue
		var list: Array = by_station[code]
		list.sort_custom(func(a, b): return a.from < b.from)
		var reported := {}
		for i in list.size():
			var now: float = list[i].from
			var at_once := list.filter(func(e): return e.from <= now and e.to > now)
			if at_once.size() > faces and not reported.has(list[i].v.id):
				reported[list[i].v.id] = true
				out.append(finding(list[i].v.id, list[i].k, "warn", "station_full", "%s: at %s %d trains would stand at %s, which has %d platforms: %s." % [list[i].v.id, _clock(now), at_once.size(), _name(m, code), faces, ", ".join(at_once.map(func(e): return e.v.id))]))

## A start without a depot, and the next train on its road early: one with time in hand before the call comes
## when it can, and takes the road before the rake is on it (Kottayam, 27 Dec 2026: 16 min late).
static func _starts_wanted(m: Dictionary, by_road: Dictionary, out: Array) -> void:
	for road: String in by_road:
		var list: Array = by_road[road]
		for a: Dictionary in list:
			var code: String = a.v.spec[a.k].station
			if a.k != 0 or float(a.v.calls[0].get("edge_arr", -1)) >= 0.0 or float(m.stations[code].depot_lead[str(a.v.plan.calls[0].dir_out)]) > 0.0:continue
			for b: Dictionary in list:
				if b.v == a.v or b.k == 0 or b.v.t_in[b.k] <= a.v.t_out[0]:continue
				var soonest: float = minf(b.v.t_in[b.k], b.v.t_out[b.k - 1] + minimum_between(b.v, b.k - 1))
				var after: float = soonest - a.v.t_out[0]
				if after >= START_BEFORE:continue
				out.append(finding(a.v.id, 0, "warn", "start_road_wanted", "%s starts from %s at %s at %s, and %s, which has time in hand, can be on the same road %s: then it takes the road before the train for %s is made ready there. Start it from another platform, or allow %s." % [a.v.id, _road_label(m, road), _name(m, code), _clock(a.v.t_out[0]), b.v.id, ("only %s later" % _duration(after)) if after > 0.0 else "even sooner", a.v.id, _duration(START_BEFORE)], {}, {other = b.v.id, after_s = after}))
				break

static func _free_road(m: Dictionary, code: String, length: float, stopping: bool, taken: Array, by_road: Dictionary, from: float, to: float) -> String:
	for r: String in m.stations[code].roads:
		if r in taken:continue
		if stopping and (not m.roads[r].face or Network.capacity(m, r) < length - .001):continue
		var busy := false
		for e: Dictionary in by_road.get(r, []):
			if e.from < to + PLATFORM_GAP and e.to + PLATFORM_GAP > from:busy = true
		if not busy:return r
	return ""

# --- where a service is when ----------------------------------------------------

## Minimum-profile seconds at head position x of a run (from its first movement).
static func _t_at(run: Dictionary, x: float) -> float:
	var times: PackedFloat64Array = run.r.times
	var dx: float = run.r.dx
	var f := clampf(x, 0.0, float(run.pc.end_x)) / dx
	var i := mini(times.size() - 2, floori(f))
	return lerpf(times[i], times[i + 1], f - i)

## Booked clock time when the head of service v is at x on its run: the
## minimum profile stretched over each booked leg.
static func _clock_at(v: Dictionary, run: Dictionary, x: float) -> float:
	var marks: Array = run.pc.marks
	var j := 0
	while j < marks.size() - 2 and x > float(marks[j + 1]):j += 1
	var k: int = run.a + j
	var lead: float = run.start if j == 0 else 0.0
	var t0: float = float(run.r.marks[j]) - (0.0 if j == 0 else 0.0)
	var span: float = float(run.r.marks[j + 1]) - t0 + lead
	var booked: float = v.t_in[k + 1] - v.t_out[k]
	var part: float = (_t_at(run, x) - t0 + (lead if x > 0.0 else 0.0)) / maxf(1.0, span)
	return v.t_out[k] + clampf(part, 0.0, 1.0) * booked

## When the tail of v has passed head position x of run i (it stands at a stop
## until its departure; at the last stop, held for good).
static func _tail_clock(v: Dictionary, i: int, x: float) -> float:
	var run: Dictionary = v.runs[i]
	var t: Train = v.train
	var beyond: float = x + t.length
	if beyond <= float(run.pc.end_x):return _clock_at(v, run, beyond)
	if i + 1 >= v.runs.size():return INF
	var next: Dictionary = v.runs[i + 1]
	return _clock_at(v, next, minf(float(next.pc.end_x), beyond - float(run.pc.end_x)))

## The last timed call of a run at or before head position x.
static func _call_before(v: Dictionary, run: Dictionary, x: float) -> int:
	var marks: Array = run.pc.marks
	var j := 0
	while j < marks.size() - 1 and float(marks[j + 1]) <= x:j += 1
	return mini(run.a + j, run.b - 1)

# --- single lines -------------------------------------------------------------

static func _single_line_checks(m: Dictionary, views: Array, out: Array) -> void:
	var by_section := {}
	for v: Dictionary in views:
		for i in v.runs.size():
			var run: Dictionary = v.runs[i]
			for kept: Dictionary in run.sections:
				var entry := kept.duplicate()
				entry.v = v
				entry.enter = _clock_at(v, run, entry.from_x)
				entry.exit = _tail_clock(v, i, entry.to_x)
				if is_inf(entry.exit):entry.exit = entry.enter + 3600.0
				entry.call = _call_before(v, run, entry.from_x)
				if entry.from_code.is_empty():entry.from_code = v.spec[run.a].station
				if entry.to_code.is_empty():entry.to_code = v.spec[run.b].station
				if not by_section.has(entry.section):by_section[entry.section] = []
				by_section[entry.section].append(entry)
	var seen := {}
	for section: String in by_section:
		var list: Array = by_section[section]
		list.sort_custom(func(a, b): return a.enter < b.enter)
		for i in list.size():
			for j in range(i + 1, list.size()):
				var a: Dictionary = list[i]
				var b: Dictionary = list[j]
				if a.v == b.v:continue
				if b.enter >= a.exit + SINGLE_GAP:break
				var opposing: bool = a.dirs.has(b.edge) and int(a.dirs[b.edge]) != b.dir
				var pair := "%s|%s|%s" % [a.v.id, b.v.id, section]
				if seen.has(pair):continue
				seen[pair] = true
				var stretch := "%s and %s" % [_name(m, b.from_code), _name(m, b.to_code)]
				var hold := _up(a.exit + SINGLE_GAP)
				var suggestion := _hold_suggestion(b.v, b.call, hold)
				if opposing:
					if b.enter < a.exit:
						out.append(finding(b.v.id, b.call, "error", "single_line_meet", "%s and %s meet on the single line between %s (%s to %s); there is no crossing place there. %s must wait at %s until %s has come off it, about %s." % [b.v.id, a.v.id, stretch, _clock(maxf(a.enter, b.enter)), _clock(minf(a.exit, b.exit)), b.v.id, _name(m, b.v.spec[b.call].station), a.v.id, _clock(a.exit)], suggestion, {other = a.v.id}))
					else:
						out.append(finding(b.v.id, b.call, "warn", "single_line_tight", "%s enters the single line between %s only %s after %s has come off it the other way; allow %s." % [b.v.id, stretch, _duration(b.enter - a.exit), a.v.id, _duration(SINGLE_GAP)], suggestion, {other = a.v.id}))
				elif a.autos == 0 and b.enter < a.exit:
					out.append(finding(b.v.id, b.call, "error", "single_line_follow", "%s follows %s onto the single line between %s before %s has left it; the line has no block signals between the stations, so one train at a time." % [b.v.id, a.v.id, stretch, a.v.id], suggestion, {other = a.v.id}))

static func _hold_suggestion(v: Dictionary, k: int, at: float) -> Dictionary:
	if v.stop[k]:return {dep = maxf(at, v.t_out[k])}
	return {"pass": false, "arr": v.t_in[k], "dep": maxf(at, v.t_out[k])}

# --- headway ------------------------------------------------------------------

static func _headway_checks(m: Dictionary, views: Array, out: Array) -> void:
	var by_signal := {}
	for v: Dictionary in views:
		for i in v.runs.size():
			var run: Dictionary = v.runs[i]
			for block: Array in run.blocks:
				var entry := {v = v, run = i, x = block[0], head = _clock_at(v, run, block[0]), approach = _clock_at(v, run, block[1]),
					clear = _tail_clock(v, i, block[2]), call = _call_before(v, run, block[0])}
				if not by_signal.has(block[3]):by_signal[block[3]] = []
				by_signal[block[3]].append(entry)
	var worst := {}
	for key: String in by_signal:
		var list: Array = by_signal[key]
		if list.size() < 2:continue
		list.sort_custom(func(a, b): return a.head < b.head)
		for i in range(1, list.size()):
			var lead: Dictionary = list[i - 1]
			var follow: Dictionary = list[i]
			if lead.v == follow.v:continue
			var short: float = lead.clear - follow.head
			var checked: float = lead.clear - follow.approach
			if checked <= 0.0:continue
			var pair := "%s|%s|%d" % [follow.v.id, lead.v.id, follow.call]
			var row: Dictionary = worst.get(pair, {})
			if row.is_empty() or checked > row.checked:
				worst[pair] = {follow = follow, lead = lead, short = short, checked = checked}
	for pair: String in worst:
		var row: Dictionary = worst[pair]
		var follow: Dictionary = row.follow
		var lead: Dictionary = row.lead
		var v: Dictionary = follow.v
		var k: int = follow.call
		var stretch := "%s and %s" % [_name(m, v.spec[k].station), _name(m, v.spec[mini(k + 1, v.spec.size() - 1)].station)]
		var hold := _hold_suggestion(v, k, _up(v.t_out[k] + row.checked))
		if row.short > 0.0:
			out.append(finding(v.id, k, "error", "headway", "%s is due into a block between %s before %s has cleared it: %s too close. Run it at least %s later from %s." % [v.id, stretch, lead.v.id, _duration(row.short), _duration(row.checked), _name(m, v.spec[k].station)], hold, {other = lead.v.id, short_s = row.short}))
		else:
			out.append(finding(v.id, k, "warn", "headway_checked", "%s runs close behind %s between %s: it will see a restrictive signal and slow down. Run it about %s later from %s to run clear." % [v.id, lead.v.id, stretch, _duration(row.checked), _name(m, v.spec[k].station)], hold, {other = lead.v.id}))

static func _speed_at(run: Dictionary, x: float) -> float:
	var dx: float = run.r.dx
	var a := _t_at(run, maxf(0.0, x - dx))
	var b := _t_at(run, minf(float(run.pc.end_x), x + dx))
	return 2.0 * dx / maxf(.01, b - a)

# --- words --------------------------------------------------------------------

static func _name(m: Dictionary, code: String) -> String:
	return str(m.stations[code].name) if m.stations.has(code) else code

static func _road_label(m: Dictionary, road: String) -> String:
	var info: Dictionary = m.roads.get(road, {})
	if info.is_empty():return road
	if info.face and not info.numbers.is_empty():return "platform %s" % "/".join(info.numbers.map(func(n): return str(n)))
	return "road %d" % int(info.road)

static func _clock(seconds: float) -> String:
	var text := Clock.format_time(seconds)
	if text.ends_with(":00"):text = text.substr(0, 5)
	var day := Clock.day(seconds)
	return text if day <= 1 else "%s (+%dd)" % [text, day - 1]

static func _duration(seconds: float) -> String:
	var s := roundi(absf(seconds))
	if s < 60:return "%d s" % s
	if s % 60 == 0:return "%d min" % (s / 60)
	return "%d min %d s" % [s / 60, s % 60]

static func _up(seconds: float) -> float:
	return ceilf(seconds / ROUND - 1e-6) * ROUND
