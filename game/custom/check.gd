extends RefCounted
## The quick check of a custom service (docs/custom-service.md): are its stops connected in this
## order, can its times be kept with every signal green, is the start platform free, does the
## train fit there. Times that cannot be kept come back later, with the stands kept. Other
## trains, and the platforms at later stops, are the dispatcher's and are not looked at.
## Plain data in and out; no railway is built. Any thread.
##
## A plan: {id, name, rake (consists.gd), type, priority (0: the type's), road ("": any free
## platform), stops: [{code, arr, stand}]}. `arr` is in minutes from 00:00 of the first day and may
## run past midnight, -1 for "as soon as can be"; for the start it is the departure.
const Rules := preload("res://game/custom/rules.gd")
const Consists := preload("res://game/custom/consists.gd")
const Roads := preload("res://game/custom/road_model.gd")
const Routing := preload("res://game/custom/routing.gd")
const Running := preload("res://game/custom/running.gd")
const Start := preload("res://game/custom/start_roads.gd")
const Reversal := preload("res://sim/reversal.gd")

const GOOD := "good"
const CHANGED := "changed"   # it works, with a change the player is shown
const BAD := "bad"
const WAITS := "waits"       # not looked at, something before it is missing

## {ok, train_fits, route, times, start: {state, text, offers: [{text, set}]}, stops: [{code, name,
## road, direction, reverse, arr, dep, stand, asked, least, km}], km, minutes, green}.
## An offer's `set`: {dep} or {road} or {insert, at}.
static func look(m: Dictionary, plan: Dictionary, day: Dictionary) -> Dictionary:
	var out := {ok = false, stops = [], km = 0.0, minutes = 0, green = 0.0}
	for part in ["fits", "route", "times", "start"]: out[part] = {state = WAITS, text = "", offers = []}
	var row := Consists.find(str(plan.get("rake", "")))
	var stops: Array = plan.get("stops", [])
	if row.is_empty(): return _say(out, "fits", BAD, "Choose a train.")
	var fault := _stops_fault(m, stops)
	if not fault.is_empty(): return _say(out, "route", BAD if stops.size() >= 2 else WAITS, fault)
	var t := Consists.train(row)
	var first := str(stops[0].code)
	var departure := float(stops[0].arr) * 60.0
	var calls := stops.map(func(s): return {station = str(s.code), road = "", stop = true})
	# The way through all of it, from whichever platform suits best.
	var way := Routing.plan(m, calls, t.length, t.max_speed, t)
	if not way.ok:
		out.route = _no_way(m, calls, int(way.error_call), t)
		return out
	var road := str(plan.get("road", ""))
	if m.roads.get(road, {}).get("station", "") != first: road = ""
	if road.is_empty(): road = _free_road(m, calls, way, t, day, departure)
	calls[0].road = road
	var label := platform(m, road)
	if Roads.capacity(m, road) < t.length:
		_say(out, "fits", BAD, "%s is too short: the train is %d m, it holds %d m." % [label, ceili(t.length), int(Roads.capacity(m, road))])
		out.fits.offers = _other_platforms(m, calls, road, t, day, departure)
	else: _say(out, "fits", GOOD, "%d m, %s holds it." % [ceili(t.length), label.to_lower()])
	if road != way.calls[0].road:
		way = Routing.plan(m, calls, t.length, t.max_speed, t)
		if not way.ok:
			_say(out, "route", BAD, "There is no way from %s to %s." % [label.to_lower(), m.stations[calls[1].station].name])
			out.route.offers = _other_platforms(m, calls, road, t, day, departure)
			return out
	var turns: Array = range(1, stops.size() - 1).filter(func(i): return way.calls[i].reverse).map(func(i): return m.stations[calls[i].station].name)
	_say(out, "route", GOOD, "All stops connected." + ("" if turns.is_empty() else " The train turns round at %s." % " and ".join(turns)))
	_times(out, m, plan, way, t)
	_start(out, m, calls, road, t, day, departure)
	out.ok = [out.fits, out.route, out.times, out.start].all(func(p): return p.state in [GOOD, CHANGED])
	return out

static func _say(out: Dictionary, part: String, state: String, text: String) -> Dictionary:
	out[part].state = state; out[part].text = text
	return out

static func platform(m: Dictionary, road: String) -> String:
	return "Platform %d" % int(m.roads[road].number)

static func hhmm(minutes: float) -> String:
	var n := int(minutes)
	return "%02d:%02d" % [posmod(n / 60, 24), posmod(n, 60)]

## Where a journey can start or end: a station with signals and a platform.
static func terminal(m: Dictionary, code: String) -> bool:
	return callable(m, code) and not m.stations[code].halt

static func callable(m: Dictionary, code: String) -> bool:
	return m.stations.has(code) and m.stations[code].open and not m.stations[code].cabin and m.stations[code].roads.any(func(r): return m.roads[r].face)

static func _stops_fault(m: Dictionary, stops: Array) -> String:
	if stops.is_empty(): return "Choose where the journey starts."
	for s: Dictionary in stops:
		if not callable(m, str(s.code)): return "There is no station %s on this map." % s.code
	if m.stations[str(stops[0].code)].halt: return "%s is a halt without signals. Start at a station." % m.stations[str(stops[0].code)].name
	if stops.size() < 2: return "Add the stop where the journey ends."
	if stops.size() > Rules.MOST_STOPS: return "At most %d stops." % Rules.MOST_STOPS
	if m.stations[str(stops[-1].code)].halt: return "%s is a halt without signals. End at a station." % m.stations[str(stops[-1].code)].name
	for i in range(1, stops.size()):
		if stops[i].code == stops[i - 1].code: return "%s is there twice in a row." % m.stations[str(stops[i].code)].name
	return ""

## The service's name: the player's, or its two ends.
static func title(m: Dictionary, plan: Dictionary) -> String:
	if not str(plan.get("name", "")).is_empty(): return plan.name
	var stops: Array = plan.get("stops", [])
	if stops.size() < 2 or not m.stations.has(stops[0].code) or not m.stations.has(stops[-1].code): return "New service"
	return "%s to %s" % [short(m.stations[stops[0].code].name), short(m.stations[stops[-1].code].name)]

static func short(name: String) -> String:
	return name.replace(" Junction", " Jn").replace(" Central", "")

# --- the way -------------------------------------------------------------------

## Why call `k` cannot be reached from the one before, and where the train could turn instead.
static func _no_way(m: Dictionary, calls: Array, k: int, t: Train) -> Dictionary:
	var a: String = m.stations[calls[k - 1].station].name; var b: String = m.stations[calls[k].station].name
	var upto := calls.slice(0, k + 1).duplicate(true)
	upto[k].any = true
	if Routing.plan(m, upto, t.length, t.max_speed, t).ok:
		return {state = BAD, text = "%s has no platform for trains from %s." % [b, a], offers = []}
	var alone: bool = Routing.plan(m, calls.slice(k - 1, k + 1), t.length, t.max_speed, t).ok
	var text := ("To go on to %s the train would have to turn round at %s, and cannot there." % [b, a]) if alone else "There is no way from %s to %s without turning round." % [a, b]
	var best := ""; var least := INF
	for code: String in m.order:
		if not m.stations[code].major or not terminal(m, code) or code in [calls[k - 1].station, calls[k].station]: continue
		var with := calls.slice(0, k) + [{station = code, road = "", stop = true}] + [calls[k]]
		var way := Routing.plan(m, with, t.length, t.max_speed, t)
		if not way.ok: continue
		var far := metres(m, way)
		if far < least: least = far; best = code
	var offers := []
	if not best.is_empty():
		offers.append({text = "Add %s, turn there (%d min)" % [m.stations[best].name, int(Reversal.default_minutes(t))], set = {insert = best, at = k}})
	return {state = BAD, text = text, offers = offers}

static func metres(m: Dictionary, way: Dictionary) -> float:
	var total := 0.0
	for hops: Array in way.hops:
		for hop: Array in hops:
			total += Roads.link_length(m, m.links["%s|%d" % [hop[0], hop[1]]][hop[4]]) + float(m.roads[hop[2]].length)
	return total

# --- times ----------------------------------------------------------------------

static func _times(out: Dictionary, m: Dictionary, plan: Dictionary, way: Dictionary, t: Train) -> void:
	var stops: Array = plan.stops
	var start := Running.horn_seconds() + Running.ramp_seconds()
	var clock := float(stops[0].arr)
	var moved := 0; var longer := 0
	for i in stops.size():
		var call: Dictionary = way.calls[i]
		var made := {code = str(stops[i].code), name = m.stations[str(stops[i].code)].name, road = call.road, direction = int(call.dir_in if i > 0 else call.dir_out),
			reverse = bool(call.reverse), asked = int(stops[i].arr), least = 0, km = 0.0, arr = int(clock), stand = 0, asked_stand = int(stops[i].get("stand", 0))}
		if i > 0:
			var pc := Routing.pieces(m, way, i - 1, i, t.length, true, true, clock * 60.0)
			var run := Running.run(t, pc.pieces, pc.end_x, true, true, pc.marks, pc.road_from, pc.zone_from)
			var seconds := float(run.seconds) + start
			made.least = maxi(1, ceili(seconds * Rules.SPARE / 60.0 - 1e-6))
			made.km = float(pc.end_x) / 1000.0
			out.km += made.km; out.green += seconds / 60.0
			var soonest := int(clock) + int(made.least)
			made.arr = maxi(soonest, made.asked)
			if made.asked >= 0 and made.asked < soonest: moved += 1
		if i > 0 and i < stops.size() - 1:
			made.stand = clampi(made.asked_stand, 1, Rules.MOST_STAND)
			if made.reverse and made.stand < int(Reversal.default_minutes(t)): made.stand = int(Reversal.default_minutes(t)); longer += 1
		made.dep = made.arr + made.stand
		clock = float(made.dep)
		out.stops.append(made)
	out.minutes = int(out.stops[-1].arr) - int(out.stops[0].arr)
	var said := []
	if moved > 0: said.append("%s later: the train cannot be there sooner." % ("1 arrival moved" if moved == 1 else "%d arrivals moved" % moved))
	if longer > 0: said.append("Longer stand to turn the train round.")
	if out.minutes > Rules.LONGEST: _say(out, "times", BAD, "The journey takes more than a day.")
	elif said.is_empty(): _say(out, "times", GOOD, "Can be kept with every signal green.")
	else: _say(out, "times", CHANGED, " ".join(said))

# --- the start platform -----------------------------------------------------------

static func _fitting(m: Dictionary, code: String, t: Train) -> Array:
	return m.stations[code].roads.filter(func(r): return m.roads[r].face and Roads.capacity(m, r) >= t.length)

## The planner's own platform if it is free, else the first other that is and leads the right way.
static func _free_road(m: Dictionary, calls: Array, way: Dictionary, t: Train, day: Dictionary, departure: float) -> String:
	var own := str(way.calls[0].road)
	if Start.in_the_way(day, own, departure).is_empty(): return own
	for offer: Dictionary in _other_platforms(m, calls, own, t, day, departure, 1): return offer.set.road
	return own

static func _other_platforms(m: Dictionary, calls: Array, but: String, t: Train, day: Dictionary, departure: float, most: int = 2) -> Array:
	var offers := []
	for road: String in _fitting(m, calls[0].station, t):
		if offers.size() >= most: break
		if road == but or not Start.in_the_way(day, road, departure).is_empty(): continue
		var from := calls.duplicate(true); from[0].road = road
		if Routing.plan(m, from, t.length, t.max_speed, t).ok: offers.append({text = "Use " + platform(m, road).to_lower(), set = {road = road}})
	return offers

static func _start(out: Dictionary, m: Dictionary, calls: Array, road: String, t: Train, day: Dictionary, departure: float) -> void:
	var label := platform(m, road)
	if departure < 0.0 or departure >= 86400.0 or Start.state_before(day.clocks, departure) < 0.0:
		_say(out, "start", BAD, "The journey can start between 00:02 and 23:59."); return
	var row := Start.in_the_way(day, road, departure)
	if row.is_empty():
		var until := Start.free_until(day, road, departure)
		_say(out, "start", GOOD, "%s is free%s." % [label, "" if until - departure > 7200.0 else " until %s" % hhmm(until / 60.0)])
		return
	if row[0] > departure: _say(out, "start", BAD, "%s is needed for %s at %s." % [label, row[2], hhmm(row[0] / 60.0)])
	else: _say(out, "start", BAD, "%s is taken by %s, %s to %s." % [label, row[2], hhmm(row[0] / 60.0), hhmm(ceilf(row[1] / 60.0))] if is_finite(row[1]) else "%s is taken by %s." % [label, row[2]])
	var next := Start.next_free(day, road, departure)
	if next > 0.0: out.start.offers.append({text = "Leave at " + hhmm(next / 60.0), set = {dep = int(next / 60.0)}})
	out.start.offers.append_array(_other_platforms(m, calls, road, t, day, departure))

# --- what the game is given ----------------------------------------------------------

## The timetable (sim/timetable.gd) of a plan that was looked at.
static func timetable(result: Dictionary) -> Dictionary:
	var from: int = result.stops[0].arr
	var stops := []
	for s: Dictionary in result.stops:
		stops.append({name = s.name, block = s.road, direction = s.direction, minutes_from_origin = float(s.arr - from), dwell_minutes = float(s.stand)})
		if s.reverse: stops[-1].reverse = true
	return {departure = "%02d:%02d" % [from / 60, from % 60], day = 1, stops = stops}

## The journey as the front page and the weather step take one (persistence/service_briefing.gd).
static func row(m: Dictionary, plan: Dictionary, result: Dictionary) -> Dictionary:
	var calls := []; var far := 0.0
	for s: Dictionary in result.stops:
		far += float(s.km) * 1000.0
		calls.append({name = s.name, arrival = s.arr * 60.0, departure = s.dep * 60.0, distance_m = far})
	return {id = str(plan.id), name = title(m, plan), stock = Consists.find(str(plan.rake)).stock, departure = calls[0].departure, duration = result.minutes * 60.0,
		origin = result.stops[0].name, destination = result.stops[-1].name, stops = calls.size(), calls = calls, distance_m = far,
		average_kmh = far / maxf(60.0, result.minutes * 60.0) * 3.6, plan = plan.duplicate(true)}
