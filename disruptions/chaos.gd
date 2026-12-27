extends RefCounted
## Chaos on the way of one service (docs/chaos-core.md): how many things go wrong, where, of which kind and
## when, all drawn once from a seed when the player has chosen. control.gd holds one of these only in
## the mode "chaos"; a chaos kind (kinds/chaos_*.gd) does the rest as any other disruption.
##
## The plan is drawn from the booked times. When one begins is decided on the way: so many minutes before the
## service's own train gets there, by where that train really is, so that a late train meets it too. Just before,
## the place is looked at again: where trains could not wait safely it goes to the next place on the way, and
## after ten minutes of that it is dropped. Better one too few than a locked railway.
##
## `events` is all there is, plain rows, saved whole with the places they may go to. What is to be seen is made
## fresh from them (scenes()) and never saved.
const Places := preload("res://disruptions/places.gd")
const Registry := preload("res://disruptions/registry.gd")
const Lineside := preload("res://disruptions/lineside.gd")
const LocalWeather := preload("res://disruptions/local_weather.gd")

## One for so many hours of booked running time.
const LEVELS := {off = {hours = 0.0, words = "Off"}, light = {hours = 4.5, words = "Light"}, steady = {hours = 3.0, words = "Steady"}, full = {hours = 1.5, words = "Full chaos"}}
const ORDER := ["off", "light", "steady", "full"]
## Minutes between two of them at least, by level.
const APART := {off = 90.0, light = 90.0, steady = 90.0, full = 60.0}
const KINDS := ["chaos_cattle", "chaos_flood", "chaos_points", "chaos_rockfall", "chaos_signal", "chaos_tree", "chaos_works"]
const FIRST := 10.0          # none in the first so many minutes of the journey,
const LAST := 12.0           # nor in the last
const SHORT := 45.0          # a journey under this has one at most, which is over in
const SHORT_LASTS := 15.0    # so many minutes
## Whatever happens, no train is hindered for longer than this by one of them, slow running included (minutes).
const CAP := 30.0
## It begins at least so many minutes before the train gets there, at most two thirds of what it lasts.
const LEAD := 4.0
## The train waits so many minutes at most: the aim.
const WAIT := 12.0
## Another place is looked for so many minutes further on.
const FURTHER := 10.0
const OTHERS := 5
## A train held by one of them that has stood so long opens the line (minutes).
const STOOD := 25.0
const LOOK := 5              # seconds between two looks at who is held
const SEEN := 2400.0         # what is left of one is to be seen for so long after it
const NEAR := 3000.0
const TRIES := 14
const STATES := ["waiting", "begun", "over", "dropped"]

var level := "off"
var service := ""
var seed := 0
var planned := 0
## [{part, kind, place, state (STATES), at: metres along the way of the service, booked: clock, lead: seconds,
## others: [{place, at, booked}], number: of its run, began, ended (-1), held: {train: clock}, early, met, waited, why, data}]
var events: Array = []
## Metres along its way to each call of the service, and where its train was last.
var calls: Array = []
var been := 0.0

var _control: WeakRef
var _kept := {} # place of an event -> what scenes() needs and is worked out once (ready()); not saved

func _init(owner) -> void: _control = weakref(owner)
func control(): return _control.get_ref()

# --- how many -------------------------------------------------------------------------

## What the start page says of a level, for a service of so many minutes' booked running time.
static func about(minutes: float, for_level: String) -> String:
	if not LEVELS.has(for_level) or LEVELS[for_level].hours <= 0.0 or minutes <= 0.0: return ""
	var many: float = minutes / 60.0 / LEVELS[for_level].hours
	if minutes < SHORT: many = minf(many, 1.0)
	if for_level == "full": many = maxf(many, 1.0)
	if many < .8: return "Perhaps one on this service"
	return "About %d on this service" % roundi(many) if roundi(many) > 1 else "About one on this service"

static func count(minutes: float, for_level: String, rng: RandomNumberGenerator) -> int:
	var many: float = minutes / 60.0 / LEVELS[for_level].hours
	var number := floori(many) + (1 if rng.randf() < many - floorf(many) else 0)
	if minutes < SHORT: number = mini(number, 1)
	if for_level == "full": number = maxi(number, 1)
	# No more than have room between them.
	return mini(number, maxi(1, floori((minutes - FIRST - LAST) / APART[for_level]) + 1))

# --- drawing it -----------------------------------------------------------------------

func _rng(parts: Array) -> RandomNumberGenerator: return control()._rng(["chaos", seed, service] + parts)

## Draw the chaos of `id` from now on. `options`: {level, seed, empty: no events (for put())}. "" or why not.
func begin(w: RailWorld, id: String, options: Dictionary) -> String:
	level = str(options.get("level", "off")); seed = int(options.get("seed", 0)); service = id
	var t: Train = w.trains.get(id)
	if t == null or t.timetable == null: return "There is no service %s on this railway" % id
	var tt = t.timetable
	var legs := way(w, tt)
	calls = calls_on(legs, tt)
	been = 0.0
	been = progress(w)
	if bool(options.get("empty", false)) or LEVELS[level].hours <= 0.0 or not is_finite(been): return ""
	var from: float = tt.planned_departure(0) if been <= 0.0 else booked(tt, been)
	var last: float = tt.planned_arrival(tt.stops.size() - 1)
	var minutes := (last - from) / 60.0
	if minutes <= 0.0: return ""
	var rng := _rng(["how many"])
	planned = count(minutes, level, rng)
	var weather := LocalWeather.now(control().weather)
	var short := minutes < SHORT
	var first := minf(FIRST, minutes * .2) * 60.0
	var end := last - minf(LAST, minutes * .35) * 60.0 # the latest start
	var gap: float = APART[level] * 60.0
	var free := maxf(0.0, end - from - first - (planned - 1) * gap)
	var before := -INF
	var kind := ""
	for part in planned:
		rng = _rng(["event", part])
		# As many equal parts as there are events, one in each, and never nearer than the gap.
		var from_here := maxf(from + first + free * (part + rng.randf()) / planned + part * gap, before + gap)
		var row := _draw(w, legs, rng, {earliest = maxf(from + first, before + gap), from = from_here, until = end - (planned - 1 - part) * gap, last = last, before = kind, weather = weather, train = id, most = SHORT_LASTS if short else CAP})
		row.part = part
		events.append(row)
		if row.state == "dropped": continue
		before = row.booked - row.lead
		kind = row.kind
	return ""

static func _event(kind: String, place: Dictionary) -> Dictionary:
	return {part = 0, kind = kind, place = place, state = "waiting", at = 0.0, booked = 0.0, lead = 0.0, others = [], number = 0, began = -1.0, ended = -1.0, held = {}, early = false, met = -1.0, waited = -1.0, why = "", data = {}}

## One event that begins between how.from and how.until by the booked times: the kind by weight among those with
## a place there, then the place.
func _draw(w: RailWorld, legs: Array, rng: RandomNumberGenerator, how: Dictionary) -> Dictionary:
	var order := []
	how.rain = _rain(w, legs, how)
	for id: String in KINDS:
		var kind = Registry.kind(id)
		if kind == null: continue
		var heavy: float = kind.odds(w, how)
		if heavy > 0.0: order.append([pow(rng.randf(), 1.0 / heavy), kind])
	order.sort_custom(func(a, b): return a[0] > b[0])
	var tries := [[how.from, minf(how.until, how.from + 900.0), false], [how.from, how.until, false], [how.earliest, how.until, false], [how.from, how.until, true], [how.earliest, how.until, true]]
	for look: Array in tries:
		for row: Array in order:
			var kind = row[1]
			if (kind.id() == how.before) != look[2]: continue
			var near := legs.filter(func(leg): return fits(w, kind, leg) and leg.clock >= look[0] + LEAD * 60.0 and leg.clock <= minf(how.last - 90.0, look[1] + CAP * 40.0))
			for _try in TRIES:
				if near.is_empty(): break
				var leg: Dictionary = near.pop_at(rng.randi_range(0, near.size() - 1))
				var place: Dictionary = kind.site(w, leg, rng, how)
				if place.is_empty(): continue
				var event := _event(kind.id(), place)
				_put_at(event, leg, place)
				event.lead = lead_of(place, rng)
				var starts: float = event.booked - event.lead
				if starts < look[0] or starts > look[1]: continue
				event.others = _others(w, kind, legs, event, rng, how)
				return event
	var none := _event("", {})
	none.state = "dropped"; none.why = "no place for it on the way"
	return none

## The pieces of the way a kind may be put on: plain line, if it does not say otherwise (points are at stations).
static func fits(w: RailWorld, kind, leg: Dictionary) -> bool: return kind.on(w, leg) if kind.has_method("on") else leg.open

## The heaviest rain on this part of the way at the time (LocalWeather.rain: 0 to 1).
static func _rain(w: RailWorld, legs: Array, how: Dictionary) -> float:
	var most := 0.0
	if not LocalWeather.can_rain(how.weather): return most
	var near := legs.filter(func(leg): return leg.clock >= how.from and leg.clock <= how.from + 1200.0)
	for i in range(0, near.size(), maxi(1, near.size() / 4)):
		var p := w.graph.position(near[i].edge, near[i].from)
		most = maxf(most, LocalWeather.rain(how.weather, Vector2(p.x, p.z), near[i].clock))
	return most

static func _put_at(row: Dictionary, leg: Dictionary, place: Dictionary) -> void:
	var on: float = absf(place.s - leg.from)
	row.at = leg.at + on
	row.booked = leg.clock + leg.takes * on / maxf(1.0, leg.length)

## Seconds before the train gets there: it meets the rest of it only.
static func lead_of(place: Dictionary, rng: RandomNumberGenerator) -> float:
	var most := maxf(LEAD, place.lasts * 2.0 / 3.0)
	return rng.randf_range(clampf(place.lasts - WAIT, LEAD, most), most) * 60.0

## Where it goes when the place will not do: of the same kind, a little further each.
func _others(w: RailWorld, kind, legs: Array, event: Dictionary, rng: RandomNumberGenerator, how: Dictionary) -> Array:
	var found := []
	var after: float = event.booked + 45.0
	for leg: Dictionary in legs:
		if found.size() >= OTHERS or leg.clock > minf(event.booked + FURTHER * 60.0, how.last - 90.0): break
		if not fits(w, kind, leg) or leg.at <= event.at or leg.clock < after: continue
		var place: Dictionary = kind.site(w, leg, rng, how.merged({like = event.place}))
		if place.is_empty(): continue
		var row := {place = place}
		_put_at(row, leg, place)
		found.append(row)
		after = row.booked + 60.0
	return found

# --- the way of the service --------------------------------------------------------------

## The booked way of a timetable: [{edge, dir, from: where it is entered, at: metres from the first call to there,
## length: of it that is run, clock: booked there, takes: seconds, call: the next one, open: plain line}].
static func way(w: RailWorld, tt) -> Array:
	var legs := []
	var gone := 0.0
	for i in tt.stops.size() - 1:
		var a: Dictionary = tt.stops[i]; var b: Dictionary = tt.stops[i + 1]
		var turned: bool = a.get("reverse", false)
		var dir := int(a.get("depart_direction", -a.direction)) if turned else int(a.direction)
		var s := float(a.get("depart_s", a.s)) if turned else float(a.s)
		var pieces := [{edge = a.block, dir = dir, from = s, length = absf(w.graph.exit_s(a.block, dir) - s)}]
		var road := Places._road(w, a.block, dir, b)
		if a.block == b.block and dir == b.direction: pieces[0].length = absf(b.s - s)
		elif road.is_empty(): continue # (a way nobody finds is left out: nothing is put there)
		for on: Dictionary in road:
			var enters := w.graph.entry_s(on.edge, on.dir)
			pieces.append({edge = on.edge, dir = on.dir, from = enters, length = w.graph.edges[on.edge].length if on.edge != b.block else absf(b.s - enters)})
		var long := 0.0
		for piece: Dictionary in pieces: long += piece.length
		var leaves: float = tt.planned_departure(i)
		var takes: float = tt.planned_arrival(i + 1) - leaves
		var run := 0.0
		for piece: Dictionary in pieces:
			var e: Dictionary = w.graph.edges[piece.edge]
			piece.merge({at = gone + run, clock = leaves + takes * run / maxf(1.0, long), takes = takes * piece.length / maxf(1.0, long), call = i + 1, open = e.length > 150.0 and piece.length >= e.length - 1.0 and Places.station(w, piece.edge).is_empty()})
			run += piece.length
			legs.append(piece)
		gone += long
	return legs

static func calls_on(legs: Array, tt) -> Array:
	var found := []
	found.resize(tt.stops.size()); found.fill(0.0)
	for leg: Dictionary in legs: found[leg.call] = leg.at + leg.length
	for i in range(1, found.size()): found[i] = maxf(found[i], found[i - 1])
	return found

## The clock at which the timetable has its train `at` metres along its way.
func booked(tt, at: float) -> float:
	for i in range(1, calls.size()):
		if at <= calls[i]:
			var share: float = clampf((at - calls[i - 1]) / maxf(1.0, calls[i] - calls[i - 1]), 0.0, 1.0)
			return lerpf(tt.planned_departure(i - 1), tt.planned_arrival(i), share)
	return tt.planned_arrival(calls.size() - 1)

func train(w: RailWorld) -> Train: return w.trains.get(service)

## Metres its train has come along that way, whatever roads it was given; INF when it has arrived.
func progress(w: RailWorld) -> float:
	var t := train(w)
	if t == null or t.timetable == null or t.service_complete or t.timetable.stops.size() != calls.size(): return INF
	if t.lifecycle != "active" or t.path.is_empty(): return 0.0 if t.lifecycle == "scheduled" else INF
	var tt = t.timetable
	if tt.at_stop: return calls[tt.index]
	if tt.index >= calls.size(): return INF
	var left := Places.metres_to(w, t, tt.stops[tt.index])
	return maxf(been, calls[tt.index] - left) if is_finite(left) else been

## Seconds until its train should be `at` metres along its way, from where it is now; 0: it is past it.
func due(w: RailWorld, at: float) -> float:
	if at <= been: return 0.0
	var t := train(w)
	if t == null or t.timetable == null: return INF
	var tt = t.timetable
	var clock := w.clock_seconds()
	var here := been
	var i: int = tt.index + (1 if tt.at_stop else 0)
	if tt.at_stop: clock = maxf(clock, tt.release_time())
	while i < calls.size():
		var run: float = tt.planned_arrival(i) - tt.planned_departure(i - 1)
		var long := maxf(1.0, calls[i] - calls[i - 1])
		if at <= calls[i]: return clock + run * (at - here) / long - w.clock_seconds()
		clock += run * (calls[i] - here) / long
		clock = maxf(tt.planned_departure(i), clock + tt.stand_seconds(i))
		here = calls[i]
		i += 1
	return INF

# --- on the way ----------------------------------------------------------------------------

## Once a simulated second (control.advance), before the disruptions are developed.
func step(w: RailWorld) -> void:
	var here := progress(w)
	if is_finite(here): been = here
	var second := int(w.time)
	for event: Dictionary in events:
		if event.state != "begun": continue
		var run = control().run(event.number)
		if run == null: continue
		_meet(w, event)
		if second % LOOK == 0: _who(w, event, run)
	for event: Dictionary in events:
		if event.state == "waiting":
			if not is_finite(here): _drop(event, "the train has arrived")
			else: _maybe(w, event)
			break # one after the other
	if second % LOOK == 0 and _last_began() >= 0.0: _roll_on(w)
	for event: Dictionary in events:
		if event.state in ["begun", "over"] and not over_and_gone(event, w.clock_seconds()): _close_by(w, event)

## Once a train has braked on its way into a station, its driver never goes faster than he did then before it stands at the platform
## (sim/automatic_control.gd arrival_target). Held at a signal before the station he starts afresh only after a complete stand: if the
## road is set just before that, he creeps in at walking pace, twenty minutes over the last kilometres. Trains are held at such
## signals by chaos all the time, so from its first event on one that creeps far from its berth with a clear signal starts afresh too.
const CREEPS := 5.0          # m/s
const FAR := 150.0           # metres to the berth
static func _roll_on(w: RailWorld) -> void:
	for t: Train in w.active_trains():
		var held: Dictionary = t.station_approach
		if held.is_empty() or not t.automatic or t.speed > CREEPS or held.ceiling > CREEPS or held.get("restarting", false): continue
		if t.path.is_empty() or t.emergency or t.timetable == null or t.timetable.at_stop: continue
		var berth := w._stop_distance(t.path[0].edge, t.path[0].dir, t.head_s, t.timetable.stop_ahead(), [])
		if berth < FAR: continue
		var ahead := w.next_signal(t)
		if not ahead.is_empty() and ahead.distance < berth and w.is_red(ahead.id): continue # (it is braking for that one)
		held.restarting = true
		held.ceiling = t.max_speed

func _drop(event: Dictionary, why: String) -> void:
	event.state = "dropped"; event.why = why; event.others = []

func _last_began() -> float:
	var last := -INF
	for event: Dictionary in events: last = maxf(last, event.began)
	return last

## Is it time, and may it be here?
func _maybe(w: RailWorld, event: Dictionary) -> void:
	var left := due(w, event.at)
	if left <= event.lead + 60.0: ready(w, event) # (a part each second, well before anybody looks)
	if left > event.lead: return
	var c = control()
	var why := ""
	if left < LEAD * 60.0 or event.at <= been: why = "the train is too near"
	elif busy(w, event): why = "something else goes on"
	elif w.clock_seconds() < _last_began() + APART[level] * 60.0: why = "too soon after the last"
	else: why = Registry.kind(event.kind).hinders(w, event.place)
	if why.is_empty():
		_start(w, event)
		return
	event.why = why
	if left >= LEAD * 60.0: return # tried again next second
	if event.others.is_empty(): _drop(event, why)
	else: event.merge(event.others.pop_front(), true)

func _start(w: RailWorld, event: Dictionary) -> void:
	var c = control()
	var run = c._add(Registry.kind(event.kind), event.place, w.clock_seconds(), _rng(["run", events.find(event)]), float(event.place.get("minutes", 0.0)), 0.0)
	event.merge({state = "begun", number = run.number(), began = w.clock_seconds(), others = [], why = ""}, true)

## A run of a chaos kind that was asked for by name (control.start) is one of the journey's too.
func adopt(run) -> void:
	if events.any(func(e): return e.number == run.number()): return
	var event := _event(run.state.kind, run.state.place)
	event.merge({part = events.size(), state = "begun", number = run.number(), began = run.state.starts, at = INF}, true)
	events.append(event)

## For developers, tests and pictures: one of `kind_id` begins now, some `metres` ahead of train `id` ("": the
## service's own). {ok, reason, number, place, metres}. (To have only these: choose() with `empty = true`.)
func put(kind_id: String, id: String = "", metres: float = 4000.0) -> Dictionary:
	var c = control()
	var w: RailWorld = c.world()
	var kind = Registry.kind(kind_id)
	if kind == null or kind_id not in KINDS: return {ok = false, reason = "Unknown kind of chaos: " + kind_id}
	if id.is_empty(): id = service
	var t: Train = w.trains.get(id)
	if t == null or t.timetable == null or t.service_complete: return {ok = false, reason = "%s is not on its way" % id}
	var legs := way(w, t.timetable)
	var far := calls_on(legs, t.timetable)
	var tt = t.timetable
	var here: float = far[tt.index]
	if not tt.at_stop and not t.path.is_empty():
		var left := Places.metres_to(w, t, tt.stops[tt.index])
		if is_finite(left): here -= left
	var rng := _rng(["put", events.size()])
	var why := "no place for it"
	for leg: Dictionary in legs:
		if not fits(w, kind, leg) or leg.at + leg.length < here + metres or leg.at > here + metres + 30000.0: continue
		var place: Dictionary = kind.site(w, leg, rng, {weather = {}, most = CAP, train = id})
		if place.is_empty(): continue
		var event := _event(kind_id, place)
		_put_at(event, leg, place)
		if event.at < here + metres: continue
		why = kind.hinders(w, place)
		if not why.is_empty(): continue
		var ahead: float = event.at - here
		if id != service: event.at = INF # nobody waits for the service's own train there
		event.part = events.size()
		events.append(event)
		_start(w, event)
		while not ready(w, event): pass
		_close_by(w, event)
		return {ok = true, reason = "", number = event.number, place = place, metres = ahead}
	return {ok = false, reason = "Nowhere within 30 km ahead of %s: %s" % [id, why]}

## Has its train got to it, and how long has it waited there?
func _meet(w: RailWorld, event: Dictionary) -> void:
	var t := train(w)
	if t == null: return
	if event.met < 0.0 and is_finite(event.at) and been >= event.at: event.met = w.clock_seconds()
	if event.held.has(service) and event.waited < 0.0: event.waited = event.held[service]

## Whose event a run is, and whether one of anybody's stands in the way of a new one: there is one chaos in play; the trial of
## a day with many services' (tools/chaos_many.gd) says otherwise.
func whose(_number: int): return self
func busy(_w: RailWorld, _event: Dictionary) -> bool: return not control().runs.is_empty()

func of(number: int) -> Dictionary:
	for event: Dictionary in events:
		if event.number == number and number > 0: return event
	return {}

## control._live: a run is over.
func ended(run) -> void:
	var event := of(run.number())
	if event.is_empty(): return
	event.state = "over"; event.ended = run.now()
	event.data = {since = run.data.get("since", event.began)}
	var kind = run.kind()
	if kind.has_method("left"): event.data.merge(kind.left(run), true)

## Whether the service's train is still coming to this run's place and should be there within `seconds`: a kind
## may last a little longer for it.
static func awaited(run, seconds: float) -> bool:
	if run.control().chaos == null: return false
	var chaos = run.control().chaos.whose(run.number())
	var event: Dictionary = chaos.of(run.number())
	if event.is_empty() or event.met >= 0.0 or not is_finite(event.at): return false
	return chaos.due(run.world(), event.at) <= seconds

## It should be over now, but the service's own train is still coming and should be there within `seconds`: the clock until which it
## lasts instead, `latest` at most; -1: it ends now. Asked for once in each stage, so that what everybody was told is true from then on; never
## for a train it holds already, which has met it.
static func longer(run, seconds: float, latest: float) -> float:
	if not awaited(run, seconds) or run.data.get("longer", "") == run.stage: return -1.0
	var chaos = run.control().chaos.whose(run.number())
	var event: Dictionary = chaos.of(run.number())
	if event.held.has(chaos.service): return -1.0
	var clock: float = minf(latest, run.now() + chaos.due(run.world(), event.at) + 120.0)
	if clock < run.now() + 30.0: return -1.0
	run.data.longer = run.stage
	return clock

## The clock at which its train, held since a moment ago, has waited WAIT; -1: it is not held, or that was asked before.
static func enough(run) -> float:
	var chaos = run.control().chaos
	if chaos == null or run.data.has("met_at"): return -1.0
	chaos = chaos.whose(run.number())
	var event: Dictionary = chaos.of(run.number())
	if event.is_empty() or event.met >= 0.0 or not event.held.has(chaos.service): return -1.0
	run.data.met_at = run.now()
	return run.now() + WAIT * 60.0

static func time(clock: float) -> String: return preload("res://sim/world_clock.gd").format_time(clock).left(5)

## Seconds its train has waited because of this run (0: it does not).
static func waits(run) -> float:
	if run.control().chaos == null: return 0.0
	var chaos = run.control().chaos.whose(run.number())
	var event: Dictionary = chaos.of(run.number())
	return run.now() - event.held[chaos.service] if not event.is_empty() and event.met < 0.0 and event.held.has(chaos.service) else 0.0

# --- who is held -----------------------------------------------------------------------------

## The trains event `number` holds now, by id.
func holds(number: int) -> Array:
	var c = control()
	var run = c.run(number)
	return held_by(c.world(), run) if run != null and run.phase == "active" else []

## The trains that ought to move and stand because of `run`, and those that stand behind one of them.
static func held_by(w: RailWorld, run) -> Array:
	var c = run.control()
	var words := []
	for effect in ["signals", "shows", "shut", "closed", "points"]:
		for why in run.state.effects[effect].values():
			var text := str(why[0]) if why is Array else str(why)
			if text not in words: words.append(text)
	var found := {}
	for id: String in run.state.effects.standing: found[id] = true
	for r: Dictionary in c.authority.requests:
		if r.run == run.number() and not str(r.train).is_empty() and r.what == "pass_signal": found[r.train] = true
	if run.data.get("on", false): # animals: who stands before them, by himself too
		for id: String in run.data.get("trains", {}):
			if w.trains.has(id) and w.trains[id].speed < .1 and run.data.trains[id].get("seen", false) and run.data.trains[id].state == "warned": found[id] = true
	var others := []
	var states: Dictionary = w.dispatcher().states
	var guards: Array = run.data.get("guards", [])
	for t: Train in w.active_trains():
		if t.speed >= .1 or found.has(t.id) or t.path.is_empty() or t.timetable == null or t.service_complete: continue
		if t.timetable.at_stop and w.clock_seconds() < t.timetable.release_time(): continue
		var state: Dictionary = states.get(t.id, {})
		var said := str(state.get("reason", ""))
		if words.any(func(why): return why in said) or (not guards.is_empty() and w.next_signal(t).get("id", "") in guards): found[t.id] = true
		else: others.append([t.id, state])
	if not found.is_empty():
		for _round in 4:
			var more := false
			for row: Array in others:
				if found.has(row[0]): continue
				var behind: bool = found.has(str(w.dispatch_holds.get(row[0], {}).get("other", "")))
				for blocker: Dictionary in row[1].get("blockers", []): behind = behind or found.has(str(blocker.get("train", "")))
				if behind: found[row[0]] = true; more = true
			if not more: break
	var ids := found.keys(); ids.sort()
	return ids

## Keeps the list of those held, tells their passengers, and opens the line when one has stood too long.
func _who(w: RailWorld, event: Dictionary, run) -> void:
	if run.phase != "active": return
	var now := w.clock_seconds()
	var ids := held_by(w, run)
	var kind = run.kind()
	var standing: Dictionary = event.data.get_or_add("standing", {})
	for id: String in standing.keys():
		if id not in ids: standing.erase(id)
	for id: String in ids:
		if not standing.has(id): standing[id] = now
		if not event.held.has(id):
			event.held[id] = now
			if kind.has_method("waits_for"): run.tell(["passengers"], kind.waits_for(run), id, "info")
		if not event.early and now - standing[id] >= STOOD * 60.0 and kind.has_method("open_early"):
			event.early = true
			run.tell(["desk"], "%s has stood for %d minutes. Cleared early: the line opens %s." % [id, roundi(STOOD), run.place.where], "", "info")
			kind.open_early(run)

# --- for the desk, the report and the picture ---------------------------------------------------

func account() -> Dictionary:
	var rows := []
	for event: Dictionary in events:
		if event.began < 0.0: continue
		rows.append({run = event.number, kind = event.kind, title = Registry.kind(event.kind).title(), where = str(event.place.get("where", "")), began = event.began, ended = event.ended, held = event.held.keys(), early = event.early})
	return {level = level, planned = planned, came = rows.size(), dropped = events.filter(func(e): return e.state == "dropped").size(), events = rows}

## What is to be seen now (docs/chaos-contract.md): one plain row for each that has begun, and for forty minutes
## after. Changes nothing.
func scenes() -> Array:
	var c = control()
	var w: RailWorld = c.world()
	var now := w.clock_seconds()
	var rows := []
	for event: Dictionary in events:
		if event.state not in ["begun", "over"] or event.began > now or over_and_gone(event, now): continue
		var run = c.run(event.number)
		var kind = Registry.kind(event.kind)
		if event.state == "begun" and (run == null or run.phase != "active"): continue
		var p: Dictionary = event.place
		var row := {number = event.number, what = kind.what(), stage = "after", clock = now, since = event.ended, until = -1.0, edge = p.edge, s = float(p.s), dir = int(p.dir), metres = float(p.get("herd", p.metres)), side = int(p.side), seed = int(p.seed),
			near = INF, on = false, flags = [], boards = []}
		_traffic(w, event, row)
		kind.sight(w, run, event, row)
		rows.append(row)
	return rows

## `near` and `on`: the front of the nearest train that comes to it, and whether one is on it.
func _traffic(w: RailWorld, event: Dictionary, row: Dictionary) -> void:
	while not ready(w, event): pass
	var kept := kept(event)
	if not kept.has("close"): _close_by(w, event)
	for t: Train in kept.close:
		if t.lifecycle != "active" or t.path.is_empty(): continue
		var head: Dictionary = t.path[0]
		var from = kept.leading[head.dir].get(head.edge)
		if from != null:
			var metres: float = from - absf(t.head_s - w.graph.entry_s(head.edge, head.dir))
			if metres >= 0.0 and metres <= NEAR: row.near = minf(row.near, metres)
		if row.on: continue
		for seg: Dictionary in t.path:
			if kept.spans.has(seg.edge) and covers(w, t, seg.edge, kept.spans[seg.edge][0], kept.spans[seg.edge][1]): row.on = true

## What scenes() keeps of an event: by its place, since a planned one may still get another.
func kept(event: Dictionary) -> Dictionary:
	var p: Dictionary = event.place
	return _kept.get_or_add("%s|%s|%.2f|%.2f" % [event.kind, p.get("edge", ""), p.get("s", 0.0), p.get("metres", 0.0)], {})

## Works out the next thing scenes() needs of an event; true when nothing is left. A part a second in the minute before it begins,
## all of them behind the loading screen of a save, so that no reading has to (up to 5 ms).
func ready(w: RailWorld, event: Dictionary) -> bool:
	var kept := kept(event)
	if kept.get("ready", false): return true
	var p: Dictionary = event.place
	var tracks: Dictionary = p.get("tracks", {p.edge: float(p.s)})
	if not kept.has("leading"):
		kept.leading = {1: {}, -1: {}} # by the way trains run: edge -> metres from where it is entered
		var all := Lineside.leading(w, tracks, NEAR)
		for key: String in all: kept.leading[int(key.get_slice("|", 1))][key.get_slice("|", 0)] = all[key]
	elif not kept.has("spans"): kept.spans = _spans(w, tracks, float(p.get("herd", p.metres)) * .5)
	else:
		kept.ready = true
		var kind = Registry.kind(event.kind)
		if kind.has_method("ready"): kind.ready(self, w, event) # (boards; a kind that extends another disruption has none)
	return kept.get("ready", false)

func ready_all(w: RailWorld) -> void:
	for event: Dictionary in events:
		if event.state not in ["begun", "over"] or over_and_gone(event, w.clock_seconds()): continue
		while not ready(w, event): pass
		_close_by(w, event)

## The few trains a reading has to look at: those on track that leads to it or on it. Once a second.
func _close_by(w: RailWorld, event: Dictionary) -> void:
	var kept := kept(event)
	if not kept.has("leading") or not kept.has("spans"): return
	var close := []
	for t: Train in w.trains.values():
		if t.lifecycle != "active" or t.path.is_empty(): continue
		if kept.leading[t.path[0].dir].has(t.path[0].edge) or t.path.any(func(seg): return kept.spans.has(seg.edge)): close.append(t)
	kept.close = close

static func over_and_gone(event: Dictionary, now: float) -> bool: return event.ended >= 0.0 and now > event.ended + SEEN

## The track of a place: {edge: [from, to]}, on to the next piece where it reaches over the end of one.
static func _spans(w: RailWorld, tracks: Dictionary, half: float) -> Dictionary:
	var found := {}
	for edge: String in tracks:
		var long: float = w.graph.edges[edge].length
		found[edge] = [tracks[edge] - half, tracks[edge] + half]
		for dir in [1, -1]:
			var over: float = half - absf(w.graph.exit_s(edge, dir) - tracks[edge])
			if over <= 0.0: continue
			for next: Dictionary in Places.exits(w, edge, dir):
				if tracks.has(next.edge): continue
				var from: float = w.graph.entry_s(next.edge, next.dir)
				found[next.edge] = [minf(from, from + next.dir * over), maxf(from, from + next.dir * over)]
	return found

## Whether any part of a train is on a piece of track between two places along it.
static func covers(w: RailWorld, t: Train, edge: String, low: float, high: float) -> bool:
	var left := t.length
	for i in t.path.size():
		var seg: Dictionary = t.path[i]
		var front: float = t.head_s if i == 0 else w.graph.exit_s(seg.edge, seg.dir)
		var long := minf(left, t._available_behind(w.graph, i))
		if seg.edge == edge and minf(front, front - seg.dir * long) < high and maxf(front, front - seg.dir * long) > low: return true
		left -= long
		if left <= 0.0: return false
	return false

## The side of the track (1: the right-hand one of the edge's own direction) away from the tracks beside it;
## 0: there are some on both, or none.
static func side_of(w: RailWorld, edge: String, tracks: Dictionary) -> int:
	var here := w.graph.position(edge, tracks[edge])
	var right := w.graph.tangent(edge, tracks[edge], 1).cross(Vector3.UP).normalized()
	var on := {}
	for other: String in tracks:
		if other != edge: on[signi(roundi((w.graph.position(other, tracks[other]) - here).dot(right) * 10.0))] = true
	return 0 if on.has(1) == on.has(-1) else (-1 if on.has(1) else 1)

# --- saving ------------------------------------------------------------------------------------

func save() -> Dictionary:
	return {level = level, service = service, seed = seed, planned = planned, events = events.duplicate(true), calls = calls.duplicate(), been = been}

func restore(saved: Dictionary) -> void:
	level = saved.level; service = saved.service; seed = saved.seed; planned = saved.planned
	events = saved.events.duplicate(true); calls = saved.calls.duplicate(); been = saved.been
	_kept.clear()

## "" when this is the chaos of a save of railway `w`, else what is wrong with it.
static func wrong(w: RailWorld, saved, runs: Array) -> String:
	const BAD := "The chaos in this save is damaged: "
	if not saved is Dictionary: return BAD + "it is missing"
	if not saved.get("level") is String or not LEVELS.has(saved.level): return BAD + "unknown level"
	if not saved.get("service") is String or not w.trains.has(saved.service): return BAD + "its service is not on this railway"
	if not saved.get("seed") is int or not saved.get("planned") is int or not saved.get("been") is float: return BAD + "a number is missing"
	if not saved.get("calls") is Array or not saved.get("events") is Array: return BAD + "a list is missing"
	if not saved.calls.all(func(at): return at is float and is_finite(at)): return BAD + "the way of its service"
	for event in saved.events:
		if not event is Dictionary or event.get("state") not in STATES: return BAD + "an event has no state"
		if event.state == "dropped": continue
		if event.get("kind") not in KINDS or Registry.kind(event.kind) == null: return "This save has a chaos this version of the game does not know: " + str(event.get("kind"))
		for key in ["at", "booked", "lead", "began", "ended", "met", "waited"]:
			if not event.get(key) is float: return BAD + "an event has no " + key
		if not event.get("number") is int or not event.get("held") is Dictionary or not event.get("others") is Array or not event.get("data") is Dictionary: return BAD + "an event is not whole"
		for row in [event] + event.others:
			if not row is Dictionary or not row.get("place") is Dictionary: return BAD + "an event has no place"
			var p: Dictionary = row.place
			if not w.graph.edges.has(p.get("edge", "")) or not (p.get("s") is float and p.get("metres") is float and p.get("lasts") is float) or not (p.get("dir") is int and p.get("side") is int and p.get("seed") is int): return BAD + "a place is not on this railway"
			if p.has("points") and not w.graph.switches.has(p.points): return BAD + "a set of points is not on this railway"
			if p.has("signal_id") and not w.signals.has(p.signal_id): return BAD + "a signal is not on this railway"
		if event.state == "begun" and not runs.any(func(state): return state.get("number") == event.number): return BAD + "what goes on now is missing"
	return ""
