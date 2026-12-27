extends RefCounted
## Finds the day's short drives (docs/disruptions/drives.md): a stretch of one service between
## two calls, 20 to 45 minutes long, begun from a recorded state of the day, with a purpose.
## Rules only: no train, station or line is named here, so another day or a longer map gives
## its own list. Reads plain values (drive_day.gd, drive_map.gd) and changes nothing.
const Map := preload("res://persistence/drive_map.gd")
const Daylight := preload("res://sim/daylight.gd")
const Clock := preload("res://sim/world_clock.gd")
const Weather := preload("res://game/weather_field.gd") # pure and deterministic, like the rest

## Raised when a rule changes: a list kept from the older rules is made again.
const RULES := 2

# --- The stretch ---------------------------------------------------------------------------
const SHORTEST := 1200.0           # from leaving the first call to reaching the last
const LONGEST := 2700.0            # and from taking over
const BEST := 1800.0               # half an hour is what the player asked for
const WORTH_IT := -3.5             # less than this, and it is only more of what is listed already
## The railway is run on under the AI from the recorded state to the moment of taking over:
## each second of this is about a twentieth of a second of loading.
const LEAD := 90.0
const TAKE_OVER := 75.0            # taken over this long before the train left, at a stand
const TAKE_OVER_LEAST := 30.0
const ORIGIN_WAIT := 150.0         # and at its first station no longer than this
const LATE_START := 180.0          # a train already later than this is no fair start
const STANDING := 260.0            # nor one that stands longer than this for no purpose
# --- The purposes -----------------------------------------------------------------------------
const GET_CLEAR := 150.0           # in the loop at least this long before the other passes
const LONG_WAIT := 660.0           # and no longer than this
const MANY_STOPS := 6
const STOP_EVERY := 330.0          # seconds between calls, on average, of a stopping train
const FAST := 85.0 / 3.6           # average, m/s
const CLIMB := 90.0                # metres of height between the ends
const BRIDGES := 550.0             # metres on long bridges
const LONG_BRIDGE := 150.0
const BUSY_WINDOW := 900.0         # trains calling within so long of the arrival
const BUSY := 7
const JUNCTION_WAYS := 3
const DARK := -8.0                 # the sun below the horizon by this many degrees
const RAINS := ["widespread", "changing", "coast"] # the weather map's own choices, tried in turn
const RAIN_TRIES := 16
const RAIN_SHARE := .5             # of the way in the rain
# --- What is asked --------------------------------------------------------------------------------
const ARRIVE_SPARE := [120.0, 240.0] # least, and for each hour, as the journey report allows a good driver
const CLEAR_SPARE := [30.0, 240.0]   # least and most given beyond the made day's own arrival,
const CLEAR_BEFORE := 60.0           # and always this long before the other train

## The kinds in the order they are shown, and how many of each are wanted.
const KINDS := {
	loop = ["Let the express by", 7], crossing = ["Crossings on single line", 7], overtake = ["Overtaking", 5],
	junction = ["Busy junctions", 4], stopping = ["Stopping trains", 6], fast = ["Fast runs", 5],
	climb = ["Hills and high ground", 4], bridges = ["Long bridges", 4], night = ["By night", 4], dawn = ["Dawn and dusk", 4],
	rain = ["In the rain", 4]}
## Those with a failure on the way are made of the others afterwards (drive_troubles.gd); shown first.
const Troubles := preload("res://persistence/drive_troubles.gd")

## The name of a drive's kind, for its page.
static func kind_name(id: String) -> String:
	return Troubles.NAME if id == Troubles.KIND else str(KINDS[id][0]) if KINDS.has(id) else "Short drive"
const TRAINS := {vb = "Vande Bharat", superfast = "superfast", mail = "express", local = "passenger train"}

var day := {}
var map := {}
var _events := {}                  # service -> its crossings and overtakes
var _calls_at := {}                # station name -> sorted times trains call there
var _clocks := PackedFloat64Array()

func _init(the_day: Dictionary, the_map: Dictionary) -> void:
	day = the_day; map = the_map
	for state: Dictionary in day.states: _clocks.append(state.clock)
	for event: Dictionary in day.events:
		for id in [event.a, event.b]: _events.get_or_add(id, []).append(event)
	for id: String in day.services:
		for call: Dictionary in day.services[id].calls:
			if not call.edge: _calls_at.get_or_add(call.name, []).append(call.arr)
	for name: String in _calls_at: _calls_at[name].sort()

## The day's drives, in the order they are shown. `spare`: so many times the wanted number of
## each kind, for a build that keeps only those it has proved.
func find(spare: float = 1.0) -> Array:
	var found := {}
	for kind: String in KINDS: found[kind] = []
	var ids: Array = day.services.keys(); ids.sort()
	for id: String in ids: _stretches(day.services[id], found)
	return _choose(found, spare)

# --- Every stretch of a service -----------------------------------------------------------------------

func _stretches(s: Dictionary, found: Dictionary) -> void:
	for i in s.calls.size() - 1:
		var start := _start(s, i)
		if start.is_empty(): continue
		for j in range(i + 1, s.calls.size()):
			var running: float = s.calls[j].arr - s.calls[i].dep
			if s.calls[j].arr - start.clock > LONGEST: break
			if running < SHORTEST: continue
			var span := _span(s, i, j, start)
			if span.is_empty(): continue
			for kind: String in KINDS:
				var drive: Dictionary = call("_" + kind, s, span)
				if not drive.is_empty(): found[kind].append(_whole(s, span, kind, drive))

## Where the train is taken over: standing at call `i`, its people nearly all aboard.
func _start(s: Dictionary, i: int) -> Dictionary:
	var call: Dictionary = s.calls[i]
	if i == 0:
		if call.edge: return {} # from beyond the map a train comes in running, not standing
		if call.dep - call.booked_dep > LATE_START: return {}
		var from: float = maxf(s.start_clock, call.dep - ORIGIN_WAIT)
		if from - s.start_clock <= LEAD: return {state = "start", from = s.start_clock, clock = from}
	elif call.edge or call.dep - call.booked_dep > LATE_START: return {}
	var at := _clocks.bsearch(call.dep - TAKE_OVER_LEAST, false) - 1
	if at < 0: return {}
	var ready: float = maxf(call.arr + 10.0 if i > 0 else s.start_clock, call.dep - TAKE_OVER)
	var clock: float = maxf(_clocks[at], ready)
	if clock - _clocks[at] > LEAD or clock > call.dep - TAKE_OVER_LEAST: return {}
	return {state = day.states[at].id, from = _clocks[at], clock = clock}

## What is known of the stretch from call i to call j.
func _span(s: Dictionary, i: int, j: int, start: Dictionary) -> Dictionary:
	var a: Dictionary = s.calls[i]; var b: Dictionary = s.calls[j]
	var span := {i = i, j = j, start = start, running = b.arr - a.dep, metres = b.metres - a.metres, stops = 0, longest_stand = 0.0, path = [], known = true}
	for k in range(i + 1, j + 1):
		var call: Dictionary = s.calls[k]
		if not call.edge: span.stops += 1
		if k < j and call.dep - call.arr > span.longest_stand: span.longest_stand = call.dep - call.arr; span.stand = k
		var from := Map.code_of(map, s.calls[k - 1].name); var to := Map.code_of(map, call.name)
		var way := Map.way(map, from, to, call.metres - s.calls[k - 1].metres)
		if way.is_empty(): span.known = span.known and call.edge; continue
		span.path.append_array(way if span.path.is_empty() else way.slice(1))
	if b.edge and span.stops == 0 and j == i + 1 and span.running < SHORTEST: return {}
	return span

func _events_in(s: Dictionary, span: Dictionary, kind: String) -> Array:
	var from: float = s.calls[span.i].dep; var to: float = s.calls[span.j].arr
	return _events.get(s.id, []).filter(func(e): return e.kind == kind and e.time > from and float(e.get("cleared", e.time)) < to)

static func _other(e: Dictionary, id: String) -> String:
	return e.b if e.a == id else e.a

## The call of the stretch at which the train stood while `e` happened there, or -1.
func _standing(s: Dictionary, span: Dictionary, e: Dictionary) -> int:
	for k in range(span.i + 1, span.j):
		var call: Dictionary = s.calls[k]
		if call.edge or call.arr > e.time or call.dep < float(e.get("cleared", e.time)): continue
		if Map.code_of(map, call.name) == str(e.station) or call.name == str(e.location): return k
	return -1

# --- The kinds: {score, words...} or {} where the stretch is not one -----------------------------------------

## Standing in the loop, clear of the main line, while a faster train goes by.
func _loop(s: Dictionary, span: Dictionary) -> Dictionary:
	return _held(s, span, _events_in(s, span, "overtake").filter(func(e): return e.overtaker != s.id), false)

## A meeting on single line for which this train stands.
func _crossing(s: Dictionary, span: Dictionary) -> Dictionary:
	return _held(s, span, _events_in(s, span, "crossing").filter(func(e): return _single_at(span, str(e.station))), true)

## The way of this very train is single on one side of the station at least.
func _single_at(span: Dictionary, code: String) -> bool:
	var k: int = span.path.find(code)
	return k > 0 and k + 1 < span.path.size() and (Map.link(map, span.path[k - 1], code).get("tracks", 2) == 1 or Map.link(map, code, span.path[k + 1]).get("tracks", 2) == 1)

func _held(s: Dictionary, span: Dictionary, events: Array, single: bool) -> Dictionary:
	var best := {}
	for e: Dictionary in events:
		var k := _standing(s, span, e)
		if k < 0: continue
		var call: Dictionary = s.calls[k]
		var clear: float = e.time - call.arr
		if clear < GET_CLEAR or call.dep - call.arr > LONG_WAIT: continue
		if call.arr - call.booked_arr > LATE_START: continue
		if span.has("stand") and span.stand != k and span.longest_stand > STANDING: continue
		var other: Dictionary = day.services.get(_other(e, s.id), {})
		if other.is_empty(): continue
		# Early enough on the way to have something to do before it, and something after.
		var before: float = call.arr - s.calls[span.i].dep
		if before < 360.0: continue
		var score := 1.0 + (.4 if _rank(other) > _rank(s) else 0.0) + (.3 if clear < 420.0 else 0.0) + minf(.3, before / 3600.0) - (.4 if single and call.dep - e.time > 240.0 else 0.0)
		var by := floorf(minf(call.arr + CLEAR_SPARE[1], e.time - CLEAR_BEFORE) / 60.0) * 60.0
		if by < call.arr + CLEAR_SPARE[0]: continue
		if best.is_empty() or score > best.score: best = {score = score, other = other.id, at = k, when = e.time, clear_by = by}
	if best.is_empty(): return best
	var where: String = s.calls[best.at].name; var by: Dictionary = day.services[best.other]
	if single:
		best.title = "Meet %s at %s" % [_short(by), where]
		best.words = "The line is single here. Be in the station at %s by %s, so that the %s coming the other way is not kept waiting; it is due through at about %s." % [where, _hhmm(best.clear_by), _train(by), _hhmm(best.when)]
	else:
		best.title = "Clear of the main line at %s" % where
		best.words = "The %s is coming up behind. Be standing in the loop at %s by %s; it is due past at about %s, and then the road is yours again." % [_train(by), where, _hhmm(best.clear_by), _hhmm(best.when)]
	return best

func _overtake(s: Dictionary, span: Dictionary) -> Dictionary:
	if span.longest_stand > STANDING: return {}
	var passed := _events_in(s, span, "overtake").filter(func(e): return e.overtaker == s.id and day.services.has(_other(e, s.id)))
	# Something to do on the way to it: not in the first minutes, nor at the very end.
	passed = passed.filter(func(e): return e.time - s.calls[span.i].dep > 240.0)
	if passed.is_empty(): return {}
	var first: Dictionary = passed[0]
	var other: Dictionary = day.services[_other(first, s.id)]
	var score := .8 + .5 * minf(passed.size(), 3)
	return {score = score, other = other.id, when = first.time, passed = passed.size(), place = str(first.location),
		title = "Past %s" % _short(other) if passed.size() == 1 else "Past %s slower trains" % _count(passed.size()).to_lower(),
		words = "The %s should be standing aside for you %s at about %s%s. Keep to your time, or it waits longer and so does all behind you." % [
			_train(other), _place(str(first.location)), _hhmm(first.time), "" if passed.size() == 1 else ", and %s more after it" % _count(passed.size() - 1).to_lower()]}

func _junction(s: Dictionary, span: Dictionary) -> Dictionary:
	var end: Dictionary = s.calls[span.j]
	if end.edge or span.longest_stand > STANDING: return {}
	if Map.ways_out(map, Map.code_of(map, end.name)) < JUNCTION_WAYS: return {}
	var calls: Array = _calls_at.get(end.name, [])
	var trains := calls.bsearch(end.arr + BUSY_WINDOW, false) - calls.bsearch(end.arr - BUSY_WINDOW)
	if trains < BUSY: return {}
	return {score = trains / 10.0, trains = trains, title = "Into a busy %s" % end.name,
		words = "%s trains call at %s in the half hour around your arrival. Watch for a slow signal on the way in, and be there by {by}." % [_count(trains), end.name]}

func _stopping(s: Dictionary, span: Dictionary) -> Dictionary:
	if span.stops < MANY_STOPS or span.running / span.stops > STOP_EVERY or span.longest_stand > STANDING or s.calls[span.j].edge: return {}
	return {score = .5 + span.stops / 12.0, title = "%s stops to %s" % [_count(span.stops), s.calls[span.j].name],
		words = "%s calls in %d minutes. Make every one, stop gently, and be at %s by {by}." % [_count(span.stops), roundi(span.running / 60.0), s.calls[span.j].name]}

func _fast(s: Dictionary, span: Dictionary) -> Dictionary:
	if not s.stock.begins_with("vb") or span.stops > 3 or span.longest_stand > STANDING: return {}
	var average: float = span.metres / span.running
	if average < FAST: return {}
	return {score = .5 + (average - FAST) / 5.0, title = "%s to %s, %d km at speed" % [s.calls[span.i].name, _end_name(s, span), roundi(span.metres / 1000.0)],
		words = "Vande Bharat: %d km in %d minutes, %d km/h on average%s. Run up to the limit, never over it, and be %s by {by}." % [roundi(span.metres / 1000.0), roundi(span.running / 60.0), roundi(average * 3.6), " without a stop on the way" if span.stops <= 1 else " with %s" % ("one stop on the way" if span.stops == 2 else "two stops on the way"), _there(s, span)]}

func _climb(s: Dictionary, span: Dictionary) -> Dictionary:
	if not span.known or span.path.size() < 2 or span.longest_stand > STANDING: return {}
	var rise: float = map.stations[span.path[-1]].height - map.stations[span.path[0]].height
	if absf(rise) < CLIMB: return {}
	if rise > 0.0:
		return {score = .5 + rise / 200.0, title = "The climb to %s" % _end_name(s, span),
			words = "The line rises %d m in %d km. Keep the train moving on the grade and be %s by {by}." % [roundi(rise), roundi(span.metres / 1000.0), _there(s, span)]}
	return {score = .5 - rise / 200.0, title = "Down to %s" % _end_name(s, span),
		words = "The line falls %d m in %d km. Hold the speed on the way down and be %s by {by}." % [roundi(-rise), roundi(span.metres / 1000.0), _there(s, span)]}

func _bridges(s: Dictionary, span: Dictionary) -> Dictionary:
	if not span.known or span.longest_stand > STANDING: return {}
	var total := 0.0; var longest := 0.0; var count := 0; var near := ""
	for k in range(1, span.path.size()):
		for metres: float in Map.bridges_between(map, span.path[k - 1], span.path[k]):
			if metres < LONG_BRIDGE: break
			total += metres; count += 1
			if metres > longest: longest = metres; near = "between %s and %s" % [map.stations[span.path[k - 1]].name, map.stations[span.path[k]].name]
	if total < BRIDGES or count < 2: return {}
	var light := Daylight.sample((s.calls[span.i].dep + s.calls[span.j].arr) * .5)
	if light.elevation < 3.0: return {} # to be looked at
	return {score = .4 + total / 1500.0, title = "%s long bridges to %s" % [_count(count), _end_name(s, span)],
		words = "%s long bridges on the way, the longest %d m, %s. Daylight all through; be %s by {by}." % [_count(count), roundi(longest / 10.0) * 10, near, _there(s, span)]}

func _light(s: Dictionary, span: Dictionary) -> Array:
	return [Daylight.sample(s.calls[span.i].dep).elevation, Daylight.sample(s.calls[span.j].arr).elevation]

func _night(s: Dictionary, span: Dictionary) -> Dictionary:
	var light := _light(s, span)
	if light[0] > DARK or light[1] > DARK or span.longest_stand > STANDING or span.stops < 2: return {}
	var hour := fposmod(s.calls[span.i].dep, 86400.0) / 3600.0
	return {score = 1.0 + (.4 if hour >= 23.0 or hour < 4.0 else 0.0) - absf(span.stops - 4.0) * .05, title = "%s to %s in the dark" % [s.calls[span.i].name, _end_name(s, span)],
		words = "Night all the way: signals, station lamps and your own headlight. %s to make, gently, and be %s by {by}." % [_plural(span.stops, "stop", true), _there(s, span)]}

func _dawn(s: Dictionary, span: Dictionary) -> Dictionary:
	var light := _light(s, span)
	if span.longest_stand > STANDING or span.stops < 1: return {}
	var up: bool = light[0] < -4.0 and light[1] > 1.0
	var down: bool = light[0] > 1.0 and light[1] < -4.0
	if not up and not down: return {}
	return {score = 1.0 + (.2 if up else 0.0) - absf(span.stops - 4.0) * .04, title = ("Daybreak on the way to %s" if up else "Nightfall on the way to %s") % _end_name(s, span),
		words = ("Away in the dark, there in daylight." if up else "Away in daylight, there in the dark.") + " %s to make, gently, and be %s by {by}." % [_plural(span.stops, "stop", true), _there(s, span)]}

## In the rain: any plain run, by day or night. Whether it can rain there and then is asked of
## the weather map once the drive is chosen (`_rained_on`).
func _rain(s: Dictionary, span: Dictionary) -> Dictionary:
	if not span.known or span.longest_stand > STANDING or span.stops < 2 or span.stops > 7 or s.stock.begins_with("vb"): return {}
	var light := _light(s, span)
	if (light[0] > DARK) != (light[1] > DARK): return {}
	return {score = 1.0 - absf(span.stops - 4.0) * .1 + (.15 if light[0] < DARK else 0.0), title = "Rain on the way to %s" % _end_name(s, span), path = span.path,
		words = "The weather map is set for this drive: {wet}. Look for the signals early, make %s gently, and be %s by {by}." % [_plural(span.stops, "stop"), _there(s, span)]}

## Gives a rain drive a weather with rain on its way at its hours, or says there is none.
func _rained_on(drive: Dictionary) -> bool:
	var places := PackedVector2Array(); var clocks := PackedFloat64Array()
	for code: String in drive.path:
		var place: Vector2 = map.stations[code].place
		if place != Vector2.INF: places.append(place)
	if places.size() < 2: return false
	for k in places.size(): clocks.append(lerpf(drive.leaves, drive.arrives, float(k) / (places.size() - 1)))
	var first := absi(hash(drive.id)) % 100000
	for preset: String in RAINS:
		if not Weather.has_preset(preset): continue
		var seed_value: int = Weather.find_seed(preset, {}, places, clocks, "rain", RAIN_TRIES, first).seed
		var share: float = Weather.make(preset, seed_value).forecast_run(places, clocks).rain_share
		if share < RAIN_SHARE: continue
		drive.weather = {preset = preset, seed = seed_value}
		var minutes: float = (drive.arrives - drive.leaves) / 60.0
		drive.words = drive.words.replace("{wet}", "rain all the way" if share > .95 else "rain for about %d of the %d minutes" % [roundi(share * minutes), roundi(minutes)])
		return true
	return false

# --- One drive, whole ------------------------------------------------------------------------------------------

func _whole(s: Dictionary, span: Dictionary, kind: String, found: Dictionary) -> Dictionary:
	var a: Dictionary = s.calls[span.i]; var b: Dictionary = s.calls[span.j]
	var late: float = maxf(ARRIVE_SPARE[0], ARRIVE_SPARE[1] * span.running / 3600.0)
	var by := _minute(maxf(b.arr, b.booked_arr) + late)
	var goals := []
	if found.has("clear_by"): goals.append({kind = "clear", call = found.at, name = s.calls[found.at].name, by = found.clear_by})
	goals.append({kind = "arrive", call = span.j, by = by})
	if kind in ["stopping", "night", "dawn", "rain"]: goals.append({kind = "stops"})
	if kind == "fast": goals.append({kind = "speed"})
	goals.append({kind = "signals"})
	var drive := {
		id = "%s-%d-%d-%s" % [s.id, span.i, span.j, kind], kind = kind, title = found.title, words = str(found.words).replace("{by}", _hhmm(by)),
		service = s.id, train = s.name, stock = s.stock, cars = s.cars, category = s.category,
		from = a.name, to = b.name if not b.edge else "the edge of the map", first = span.i, last = span.j, edge = b.edge,
		state = span.start.state, state_clock = span.start.from, clock = span.start.clock, leaves = a.dep, arrives = b.arr,
		minutes = roundi((b.arr - span.start.clock) / 60.0), km = snappedf(span.metres / 1000.0, .1), stops = span.stops, line = _line(span),
		weather = {}, goals = goals, promise = {},
		## Something that goes wrong on the way (drive_troubles.gd): empty is none.
		disruption = {}}
	if found.has("other"): drive.promise = {kind = "overtake" if kind != "crossing" else "crossing", other = found.other, when = found.when, by_you = kind == "overtake", at = found.get("at", -1)}
	if found.has("path"): drive.path = found.path
	drive.score = found.score - absf(span.running - BEST) / 3000.0 - (span.start.clock - span.start.from) / 600.0
	return drive

## The line most of the way runs on, to spread the list over the map.
func _line(span: Dictionary) -> String:
	var metres := {}
	for k in range(1, span.path.size()):
		var l := Map.link(map, span.path[k - 1], span.path[k])
		if not l.is_empty(): metres[l.line] = metres.get(l.line, 0.0) + l.metres
	var most := ""
	for line: String in metres:
		if metres[line] > metres.get(most, -1.0): most = line
	return most

# --- The choice ----------------------------------------------------------------------------------------------------

## The best of every kind, spread: another train, another rake, another line, another part of
## the day and another place are worth more than a little more of the same.
func _choose(found: Dictionary, spare: float) -> Array:
	var chosen := []
	var used := {}
	var wanted := {}
	for kind: String in KINDS: wanted[kind] = ceili(KINDS[kind][1] * spare)
	# In turn, one of each kind at a time, so that no kind takes all the good trains.
	var going := true
	while going:
		going = false
		for kind: String in KINDS:
			if wanted[kind] <= 0: continue
			var best := {}; var value := -INF
			for drive: Dictionary in found[kind]:
				var worth: float = drive.score - _taken(drive, used)
				if worth > value: value = worth; best = drive
			if best.is_empty() or value < WORTH_IT: wanted[kind] = 0; continue
			going = true
			if kind == "rain" and not _rained_on(best):
				found[kind].erase(best)
				continue
			best.erase("path")
			wanted[kind] -= 1
			best.pick = chosen.size() # the order of choosing, best first
			chosen.append(best)
			for mark: Array in _marks(best): used[mark[0]] = used.get(mark[0], 0.0) + mark[1]
			found[kind] = found[kind].filter(func(d): return d.service != best.service)
	var order: Array = KINDS.keys()
	chosen.sort_custom(func(a, b): return order.find(a.kind) < order.find(b.kind) if a.kind != b.kind else a.clock < b.clock)
	return chosen

static func _marks(drive: Dictionary) -> Array:
	var band := int(fposmod(drive.clock, 86400.0) / 7200.0)
	return [["train " + drive.service, 3.0], ["rake " + drive.stock, .22], ["line " + drive.line, .16], ["hour %d" % band, .2],
		["to " + drive.to + " " + drive.kind, .8], ["to " + drive.to, .25], ["from " + drive.from, .25], ["kind %s hour %d" % [drive.kind, band], .3],
		["kind %s rake %s" % [drive.kind, drive.stock], .25], ["kind %s line %s" % [drive.kind, drive.line], .25], ["other " + str(drive.promise.get("other", "")) if not drive.promise.is_empty() else "none", .4 if not drive.promise.is_empty() else 0.0]]

static func _taken(drive: Dictionary, used: Dictionary) -> float:
	var total := 0.0
	for mark: Array in _marks(drive): total += used.get(mark[0], 0.0)
	return total

# --- Words -----------------------------------------------------------------------------------------------------------

const NUMBERS := ["No", "One", "Two", "Three", "Four", "Five", "Six", "Seven", "Eight", "Nine", "Ten", "Eleven", "Twelve"]

static func _count(n: int) -> String:
	return NUMBERS[n] if n < NUMBERS.size() else str(n)

static func _plural(n: int, word: String, first: bool = false) -> String:
	return "%s %s" % [_count(n) if first else _count(n).to_lower(), word if n == 1 else word + "s"]

static func _rank(s: Dictionary) -> int:
	return ["local", "mail", "superfast", "vb"].find(s.category)

## A time on the minute, as a railwayman gives it.
static func _minute(clock: float) -> float:
	return ceilf(clock / 60.0) * 60.0

static func _hhmm(clock: float) -> String:
	return Clock.format_time(clock).left(5)

## "Night Mail (M001)": without its route, when it has a name of its own.
static func _train(s: Dictionary) -> String:
	var own: String = s.name.trim_prefix("%s–%s " % [s.origin, s.destination])
	return "%s (%s)" % [own if own.contains(" ") else s.name, s.id]

static func _short(s: Dictionary) -> String:
	return "the %s %s" % [TRAINS.get(s.category, "train"), s.id]

static func _place(location: String) -> String:
	return location.left(1).to_lower() + location.substr(1) if location.begins_with("Between") else "at " + location

static func _end_name(s: Dictionary, span: Dictionary) -> String:
	return "the edge of the map" if s.calls[span.j].edge else s.calls[span.j].name

static func _there(s: Dictionary, span: Dictionary) -> String:
	return "off the map" if s.calls[span.j].edge else "at " + s.calls[span.j].name
