extends RefCounted
## Things that go wrong on one railway (docs/disruptions/base.md). RailWorld.disruptions
## holds one of these only when the player chose them; without, that is null and the
## railway runs exactly as it did before there were any.
##
## Once a simulated second, at the start of RailWorld.step, before anything moves:
## disruptions are drawn, their kinds (kinds/*.gd) develop them, their effects are put
## together, and the railway is made to follow. RailWorld asks refuses() before a road is
## set; the rest is state the simulation and its native core obey already (a signal
## without a road, an edge's or a train's speed limit, a train's power, its emergency
## brake, the dispatcher's own marks for a held signal and a held train).
const Run := preload("res://disruptions/run.gd")
const Registry := preload("res://disruptions/registry.gd")
const Feed := preload("res://disruptions/feed.gd")
const Authority := preload("res://disruptions/authority.gd")
const Places := preload("res://disruptions/places.gd")
const Engines := preload("res://disruptions/engines.gd")
const Roads := preload("res://disruptions/roads.gd")
const Snapshot := preload("res://sim/world_snapshot.gd")
const Reversal := preload("res://sim/reversal.gd")
const EdgeLimits := preload("res://disruptions/edge_limits.gd")
const SlowTable := preload("res://disruptions/slow_table.gd")
const Chaos := preload("res://disruptions/chaos.gd")
const VERSION := 1
const TICK := 1.0
## The day is cut into slots of SLOT seconds of its clock. The seed and the slot's number
## alone say whether one begins in it, when, and which: so a day repeats exactly, from
## whatever time it is joined. `share` of the slots have one (few: about one in 2.5 hours;
## bad: about two an hour); never more than `most` at once.
const SLOT := 1200.0
const MODES := {none = {share = 0.0, most = 0}, few = {share = .14, most = 1}, bad = {share = .65, most = 4}, one = {share = 0.0, most = 1}, chaos = {share = 0.0, most = 1}}
## So many draws one after the other are of different kinds.
const ROUND := 8
## The train at the player's own controls. So often a place is looked for ahead of it first, else he would
## hardly ever meet anything on a railway with a hundred trains; and in so many of the slots his own
## engine fails (kind.own_fault), not again within REST seconds.
const NEAR := {few = .6, bad = .4}
const OWN := {few = .05, bad = .1}
const REST := 7200.0
## How often a costly kind (kind.heavy) is drawn with "a few", beside its weight.
const SELDOM := .4
## What the player reads for each choice.
const CHOICES := {none = "None", few = "A few", bad = "A bad day"}
## The mark this puts in the dispatcher's own tables, where an operator's is `true`.
const MARK := "disruption"
## An AI train stopped by a safety stop is let go after this long at a stand: nobody else would.
const RECOVER := 30.0
const KEEP_OVER := 50

var mode := "none"
var rng_seed := 0
var only: Array = [] # kinds that may be drawn; empty: all
var own_train := false # the engine of the train at the player's own controls may fail too
var runs: Array = [] # run.gd: waiting, warned and active
var roads := {} # ways along the track, worked out once (places.gd _road); not saved
var over: Array = [] # {number, kind, place, began, ended} of those that are over
var feed := Feed.new()
var authority: RefCounted
## The weather disruptions go by when it is not the journey's own: local_weather.gd.
var weather := {}
## What slow stretches cost each train (slow_table.gd), for the dispatcher's estimates and the player's.
var slow := SlowTable.new()
## The chaos on the way of the service the player chose (chaos.gd), or null: only in the mode "chaos".
var chaos: RefCounted

# The effects of all runs together, as run.gd states them (Run.EFFECTS).
var signals := {}
var points := {}
var by_hand := {} # points that do not work but are wound over for a train that wants it
var shows := {}
var shut := {}
var closed := {}
var avoid := {}
var edge_speed := {}
var train_speed := {}
var train_rank := {}
var train_power := {}
var dead := {}
var standing := {}
var unreliable := {}

## The signal a train is being let past at this moment (authority.gd), else "".
var lifted := ""
var passing := {} # signal -> the train let past it on an authority, until it has passed
var caution := {} # train -> {signal_id, speed, until: its odometer there}
# What was changed on the railway, to put it back.
var _trains := {} # id -> {max_speed, max_power, since: clock of its last lower speed}: its own
var _ranks := {} # id -> [its own dispatch priority, the one given it here]
var _edges := {} # edge -> its own limit
var _braked := {} # train -> true: its brake was put on here
var _stopped := {} # AI train -> clock: seen at a stand after a safety stop
var _withdraw: Array = [] # signals whose road is to be taken back
var _forecast_due := {} # edges whose limit the forecast has to be told
var _forecast_all := false
var _edge_limits := EdgeLimits.new()
var _changed := false
var _next := 0.0
var _slot := -1
var _own_slot := -1
var _day := -1
var _count := 0
var _onward := {} # signal -> the edges beyond it up to the next one the dispatcher works
var _lie := {} # stuck points -> how they lie (true: reversed)
var _gone := {} # what they cut off (roads.gd lost()); empty: no points are stuck
var _world: WeakRef

func _init(w: RailWorld) -> void:
	_world = weakref(w)
	authority = Authority.new(self)

func world() -> RailWorld: return _world.get_ref()

# --- choosing --------------------------------------------------------------------

## Choose what goes wrong on `w` from now on. options: {mode: "none", "few", "bad" or
## "one", seed: int, kinds: [ids that may be drawn; none given: all], own_train: the player's own
## engine may fail too, now and then (false)}; for "one" also
## {kind: id} and, if wanted, {place: what its pick() would give, train: find a place ahead
## of this train, after: seconds, minutes: how long}; without a kind none begins until start(). `weather`: the
## weather to go by instead of the journey's ({preset, seed, tuning}; local_weather.gd). {ok, reason}. "none" puts the
## railway back in order. "chaos" (docs/chaos-core.md): {level: one of Chaos.ORDER, service: id, seed}; level "off" is the same as "none".
static func choose(w: RailWorld, options: Dictionary) -> Dictionary:
	var wanted: String = options.get("mode", "none")
	if not MODES.has(wanted): return {ok = false, reason = "Unknown choice: " + wanted}
	if wanted == "chaos":
		if not Chaos.LEVELS.has(options.get("level", "off")): return {ok = false, reason = "Unknown level of chaos: " + str(options.level)}
		if options.get("level", "off") == "off": wanted = "none"
	for id in Array(options.get("kinds", [])) + ([options.kind] if wanted == "one" and options.has("kind") else []):
		if Registry.kind(str(id)) == null: return {ok = false, reason = "Unknown kind of disruption: " + str(id)}
	if wanted == "none":
		if w.disruptions != null:
			w.disruptions.close()
			w.disruptions = null
		return {ok = true, reason = ""}
	if w.disruptions == null: w.disruptions = load("res://disruptions/control.gd").new(w)
	var c = w.disruptions
	if c.mode != wanted or c.rng_seed != int(options.get("seed", 0)): c._day = -1
	c.mode = wanted
	c.rng_seed = int(options.get("seed", 0))
	c.only = Array(options.get("kinds", [])).duplicate()
	c.own_train = bool(options.get("own_train", false))
	c.weather = options.get("weather", {}).duplicate(true)
	c._next = w.time
	c._slot = -1
	c._own_slot = floori(w.clock_seconds() / SLOT) # not as soon as the journey begins
	c.chaos = null
	if wanted == "chaos":
		c.chaos = Chaos.new(c)
		var wrong: String = c.chaos.begin(w, str(options.get("service", "")), options)
		if not wrong.is_empty():
			choose(w, {mode = "none"})
			return {ok = false, reason = wrong}
	if wanted != "one" or not options.has("kind"): return {ok = true, reason = ""} # (start() says which later)
	return c.start(options.kind, options)

## Start one now, or options.after seconds from now, as choose() does for "one".
func start(kind_id: String, options: Dictionary = {}) -> Dictionary:
	var kind = Registry.kind(kind_id)
	if kind == null: return {ok = false, reason = "Unknown kind of disruption: " + kind_id}
	var w := world()
	var rng := _rng([rng_seed, "one", kind_id, _count])
	var place: Dictionary = options.get("place", {})
	if place.is_empty(): place = kind.pick(w, {rng = rng, train = str(options.get("train", "")), control = self})
	if place.is_empty(): return {ok = false, reason = "No sensible place for it on the railway now"}
	var made = _add(kind, place, w.clock_seconds() + float(options.get("after", 0.0)), rng, float(options.get("minutes", 0.0)))
	if chaos != null and kind_id in Chaos.KINDS: chaos.adopt(made)
	return {ok = true, reason = "", run = made}

func _add(kind, place: Dictionary, starts: float, rng: RandomNumberGenerator, minutes: float = 0.0, warned: float = -1.0):
	_count += 1
	var lasts: float = minutes if minutes > 0.0 else kind.minutes(rng)
	if warned < 0.0: warned = kind.warning(rng) * 60.0
	var made := Run.new(self, Run.fresh(_count, kind.id(), place.duplicate(true), starts, starts - warned if warned > 0.0 else -1.0, starts + lasts * 60.0, rng.randi()))
	runs.append(made)
	return made

static func _rng(parts: Array) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = "|".join(parts.map(func(p): return str(p))).hash()
	rng.randi() # the first numbers of neighbouring seeds are alike
	return rng

func _draw(w: RailWorld) -> void:
	var rules: Dictionary = MODES[mode]
	if rules.share <= 0.0: return
	var now := w.clock_seconds()
	var day := floori(now / 86400.0)
	if day != _day:
		_day = day
		_draw_day(w, day, now)
	var slot := floori(now / SLOT)
	if own_train and slot != _own_slot: _draw_own(w, slot, now)
	if slot == _slot: return
	var rng := _rng([rng_seed, slot])
	var hit: bool = rng.randf() < rules.share
	var at: float = (slot + rng.randf()) * SLOT
	if hit and now < at: return # its time comes later in this slot
	_slot = slot
	if not hit or now > at + 2.0 * TICK or _full(): return
	# The next in turn; where it has no sensible place now, the one after.
	var near := own_id(w) if rng.randf() < NEAR[mode] else ""
	for kind in turns(w, slot):
		for train in ([near, ""] if not near.is_empty() and kind.own_fault().is_empty() else [""]):
			var place: Dictionary = kind.pick(w, {rng = rng, train = train, control = self})
			if place.is_empty() or not _fits(w, kind, place): continue
			var warned: float = kind.warning(rng) * 60.0
			_add(kind, place, now + warned, rng, 0.0, warned)
			return

func _full() -> bool: return runs.filter(func(r): return r.kind().counts()).size() >= MODES[mode].most

## The train at the player's own controls (engines.gd own()), or "".
static func own_id(w: RailWorld) -> String:
	for t: Train in w.active_trains():
		if Engines.own(w, t): return t.id
	return ""

## His own engine: at a moment of the slot, or as soon after it as the train runs. The same draw is made
## until then.
func _draw_own(w: RailWorld, slot: int, now: float) -> void:
	var rng := _rng([rng_seed, "own", slot])
	var hit: bool = rng.randf() < OWN.get(mode, 0.0)
	if hit and now < (slot + rng.randf()) * SLOT: return
	var id := own_id(w) if hit else ""
	if not hit or _full() or (over + runs.map(func(r): return r.state)).any(func(r): return r.place.get("train", "-") == id and r.began > now - REST):
		_own_slot = slot
		return
	for kind in turns(w, slot):
		if id.is_empty() or mode not in kind.own_fault(): continue
		var place: Dictionary = kind.pick(w, {rng = rng, train = id, control = self})
		if place.is_empty() or not _fits(w, kind, place): continue
		_own_slot = slot
		_add(kind, place, now, rng)
		return

## Whether a disruption at `place` leaves enough of the railway free beside those going on.
func _fits(w: RailWorld, kind, place: Dictionary) -> bool:
	if not Places.clear_of(w, place, runs): return false
	if not kind.heavy(): return true
	var near := runs.filter(func(r): return r.kind().heavy())
	if near.is_empty(): return true
	var line := {}
	for edge in _edges_at(w, place):
		if not line.has(edge): line.merge(_as_keys(Places.single_line(w, edge)))
	return line.is_empty() or not near.any(func(r): return _edges_at(w, r.place).any(func(edge): return line.has(edge)))

static func _as_keys(ids: Array) -> Dictionary:
	var found := {}
	for id in ids: found[id] = true
	return found

static func _edges_at(w: RailWorld, place: Dictionary) -> Array:
	var t: Train = w.trains.get(str(place.get("train", "")))
	return Places.touches(w, place).keys().filter(func(key): return w.graph.edges.has(key)) + (t.path.map(func(p): return p.edge) if t != null else [])

## The kinds in the order they are tried in `slot`. The draws of a day go through rounds of ROUND: in
## each the kinds are shuffled, the heavier sooner (kind.weight), and each draw takes the next. So a
## day has variety, no kind comes twice in a round, and one with a small weight has its day too.
## From the seed, the slot and the hour's weights alone.
func turns(w: RailWorld, slot: int) -> Array:
	var day := floori(slot * SLOT / 86400.0)
	var before := 0
	for past in range(roundi(day * 86400.0 / SLOT), slot):
		if _rng([rng_seed, past]).randf() < MODES[mode].share: before += 1
	var rows := []
	for kind in Registry.kinds().values():
		var heavy: float = kind.weight(w) if only.is_empty() or kind.id() in only else 0.0
		if mode == "few" and kind.heavy(): heavy *= SELDOM
		if heavy > 0.0: rows.append([pow(_rng([rng_seed, "turn", day, before / ROUND, kind.id()]).randf(), 1.0 / heavy), kind])
	rows.sort_custom(func(a, b): return a[0] > b[0])
	var order := rows.map(func(row): return row[1])
	var turn := before % ROUND % maxi(1, order.size())
	return order.slice(turn) + order.slice(0, turn)

## What the kinds know from the beginning of a day (kind.for_the_day), joined late: what is over
## is left out, what goes on begins now.
func _draw_day(w: RailWorld, day: int, now: float) -> void:
	for kind in Registry.kinds().values():
		if not (only.is_empty() or kind.id() in only): continue
		var rng := _rng([rng_seed, "day", day, kind.id()])
		for row: Dictionary in kind.for_the_day(w, rng, mode):
			var number := rng.randi() # drawn for every one, so that one left out changes no other
			var starts: float = day * 86400.0 + row.starts
			if starts + row.minutes * 60.0 <= now + 600.0 or not _fits(w, kind, row.place): continue
			var made := Run.new(self, Run.fresh(_count + 1, kind.id(), row.place.duplicate(true), starts, now, starts + row.minutes * 60.0, number))
			_count += 1
			runs.append(made)

# --- the second's work -------------------------------------------------------------

func run(number: int):
	for r in runs:
		if r.state.number == number: return r
	return null

func kind_of(number: int) -> String:
	var r = run(number)
	return r.state.kind if r != null else ""

## The disruptions going on now, for a screen (run.gd: place, stage, kind().title(), ends_at()).
func active_runs() -> Array: return runs.filter(func(r): return r.phase == "active")

## RailWorld.step calls it first thing, before anything moves in the step.
func advance() -> void:
	var w := world()
	if w.time + .000001 < _next: return
	_next = w.time + TICK
	if w._core == null: _forget_mirror(w) # the limits by the hour have just changed
	_edge_limits.prepare(w)
	_draw(w)
	if chaos != null: chaos.step(w)
	for r in runs.duplicate(): _live(w, r)
	if _changed or runs.any(func(r): return r.changed): _merge(w)
	_follow(w)
	authority.update(w, not signals.is_empty() or not shows.is_empty())

func _live(w: RailWorld, r) -> void:
	var now := w.clock_seconds()
	var kind = r.kind()
	if r.phase == "waiting" and r.state.warns >= 0.0 and now >= r.state.warns:
		r.state.phase = "warned"
		kind.warn(r)
	if r.phase != "active":
		if now < r.state.starts:
			if r.phase == "warned": kind.notice(r)
			return
		r.state.phase = "active"
		r.state.began = now
		kind.begin(r)
	else: kind.tick(r)
	if (now >= r.state.ends and (r.state.finished or kind.can_end(r))) or r.lasted() >= kind.longest():
		kind.end(r)
		r.state.phase = "over"
		runs.erase(r)
		_changed = true
		over.append({number = r.state.number, kind = r.state.kind, place = r.state.place, began = r.state.began, ended = now})
		if over.size() > KEEP_OVER: over.pop_front()
		if chaos != null: chaos.ended(r)

func answered(request: Dictionary) -> void:
	var r = run(request.run)
	if r != null: r.kind().answered(r, request)

## All runs' effects in one set of tables: the first to state a thing says why; of speeds
## and power the lowest counts.
func _merge(w: RailWorld) -> void:
	_changed = false
	for name: String in Run.EFFECTS: get(name).clear()
	for r in runs:
		r.changed = false
		for name: String in Run.EFFECTS:
			var table: Dictionary = get(name)
			var mine: Dictionary = r.state.effects[name]
			for key in mine:
				if name in ["edge_speed", "train_speed", "train_rank", "train_power"]: table[key] = minf(table.get(key, INF), mine[key])
				elif name == "standing" and table.has(key): table[key] = [table[key][0], table[key][1] or mine[key][1]]
				elif not table.has(key): table[key] = mine[key]
	# Roads the dispatcher plans no train onto (FutureClearance.owner: every plan asks it).
	var future = w.dispatcher().future_clearances
	future.blocked.clear()
	for table: Dictionary in [avoid, shut, shows]:
		for edge in table: future.blocked[edge] = true
	_lie.clear(); _gone = {}
	for r in runs:
		for node: String in r.state.effects.points:
			if not r.states("by_hand", node): _lie[node] = w.graph.switches[node].reversed
	if not _lie.is_empty(): _gone = Roads.lost(w, _lie)
	# Where the dispatcher has worked out which roads a train can use (sim/way_out.gd): afresh.
	w.dispatcher()._planner.way_out.forget()
	# Roads already set over what has failed are taken back once no train is close.
	_withdraw.clear()
	if not (signals.is_empty() and shows.is_empty() and shut.is_empty()):
		for sig: Dictionary in w.signals.values():
			if sig.route.is_empty() or passing.has(sig.id): continue
			if signals.has(sig.id) or sig.route.any(func(e): return shows.has(e.edge) or shut.has(e.edge) or shut.has(e.switch)): _withdraw.append(sig.id)
	_limit_edges(w)

func _follow(w: RailWorld) -> void:
	var engine = w.dispatcher()
	for sid: String in passing.keys():
		if w.signals[sid].route.is_empty() or not w.signals[sid].owner.is_empty(): passing.erase(sid)
	for sid: String in _withdraw.duplicate():
		var sig: Dictionary = w.signals[sid]
		# With its train past it the road is run through as it is.
		if sig.route.is_empty() or not sig.owner.is_empty(): _withdraw.erase(sid)
		elif not w._approach_locked(sid) and not (w.cab != null and w.active_trains().any(func(t): return w.cab.too_near(w, t, sid))):
			w.set_signal(sid, false)
			_withdraw.erase(sid)
	_marks(engine.inhibited_signals, signals)
	_hold_trains(w, engine)
	if _forecast_all or not _forecast_due.is_empty(): _tell_forecast(w, engine)

## A table of the dispatcher's of held things: ours in it are those of `wanted`; an
## operator's are his.
static func _marks(table: Dictionary, wanted: Dictionary) -> void:
	for key in table.keys():
		if table[key] is String and not wanted.has(key): table.erase(key)
	for key in wanted:
		if not table.has(key): table[key] = MARK

func _hold_trains(w: RailWorld, engine) -> void:
	for id: String in caution.keys():
		if not w.trains.has(id) or w.trains[id].odometer >= caution[id].until: caution.erase(id)
	# Speed and power.
	var speed := train_speed.duplicate()
	var power := train_power.duplicate()
	for id: String in caution: speed[id] = minf(speed.get(id, INF), caution[id].speed)
	if not dead.is_empty():
		for t: Train in w.active_trains():
			if dead.has(t.path[0].edge) and Places.electric(t): power[t.id] = 0.0
	for id: String in standing:
		# As good as nothing (a saved train's limit must be above 0): an AI driver brakes to a stand.
		if w.trains.has(id) and w.trains[id].automatic: speed[id] = .001
	for id: String in _trains.keys():
		if w.trains.has(id) and (speed.has(id) or power.has(id)): continue
		if w.trains.has(id):
			w.trains[id].max_speed = _trains[id].max_speed
			w.trains[id].max_power = _trains[id].max_power
		_trains.erase(id)
	for id: String in speed.merged(power):
		var t: Train = w.trains.get(id)
		if t == null: continue
		if not _trains.has(id): _trains[id] = {max_speed = t.max_speed, max_power = t.max_power}
		if speed.get(id, INF) < t.max_speed: _trains[id].since = w.clock_seconds()
		var top: float = minf(_trains[id].max_speed, speed.get(id, INF))
		var pull: float = _trains[id].max_power * minf(1.0, power.get(id, 1.0))
		if t.max_speed != top: t.max_speed = top
		if t.max_power != pull: t.max_power = pull
	# Its place among the others, given once: another it gets after that (from the desk, as empty stock) stays.
	for id: String in _ranks.keys():
		if train_rank.has(id) and w.trains.has(id): continue
		if w.trains.has(id) and w.trains[id].dispatch_priority == _ranks[id][1]: w.trains[id].dispatch_priority = _ranks[id][0]
		_ranks.erase(id)
	for id: String in train_rank:
		var t: Train = w.trains.get(id)
		var rank := int(train_rank.get(id))
		if t == null or t.dispatch_priority <= rank or (_ranks.has(id) and _ranks[id][1] <= rank): continue
		var own: int = _ranks[id][0] if _ranks.has(id) and t.dispatch_priority == _ranks[id][1] else t.dispatch_priority
		_ranks[id] = [own, rank]
		t.dispatch_priority = rank
	# At a stand.
	for id: String in standing:
		var t: Train = w.trains.get(id)
		if t == null or t.emergency or not (standing[id][1] or t.speed < .05): continue
		t.emergency = true
		_braked[id] = true
	for id: String in _braked.keys():
		if standing.has(id): continue
		var t: Train = w.trains.get(id)
		if t != null and t.speed > .01: continue
		if t != null: t.emergency = false
		_braked.erase(id)
	# Not counted on: the operator's own hold on a train is what every plan of the dispatcher asks.
	var unsure := unreliable.duplicate()
	unsure.merge(standing)
	_marks(engine.operator_holds, unsure)
	if not unsure.is_empty():
		for id: String in w.dispatch_holds.keys():
			if not unsure.has(w.dispatch_holds[id].get("other", "")): continue
			w.dispatch_holds.erase(id)
			engine._advisory_release_until[id] = w.time + 120.0
	# A safety stop nobody would release (the player releases his own train's).
	for id: String in _stopped.keys():
		if not w.trains.has(id) or not w.trains[id].emergency: _stopped.erase(id)
	for t: Train in w.active_trains():
		if not t.emergency or not t.automatic or t.speed > .01 or standing.has(t.id) or _braked.has(t.id) or t.cab.has("incident"): continue
		if not _stopped.has(t.id): _stopped[t.id] = w.clock_seconds()
		elif w.clock_seconds() - _stopped[t.id] >= RECOVER:
			t.emergency = false
			feed.say(w.clock_seconds(), 0, "", ["desk"], "%s has released its brake after a safety stop." % t.id, t.id)

## Speed limits on track: the edges' own, which every driver, the look-ahead, the native
## mirror and the forecasts read (edge_limits.gd tells those two).
func _limit_edges(w: RailWorld) -> void:
	if edge_speed.is_empty() and _edges.is_empty(): return
	# The layout's signature reads the limits: work it out while they are the layout's own.
	if _edges.is_empty(): Snapshot.kept_signature(w)
	var altered := []
	for edge: String in _edges.keys():
		if edge_speed.has(edge): continue
		w.graph.edges[edge].speed_limit = _edges[edge]
		_edges.erase(edge)
		altered.append(edge)
	for edge: String in edge_speed:
		if not _edges.has(edge): _edges[edge] = w.graph.edges[edge].speed_limit
		var limit: float = minf(_edges[edge], edge_speed[edge])
		if w.graph.edges[edge].speed_limit == limit: continue
		w.graph.edges[edge].speed_limit = limit
		altered.append(edge)
	if altered.is_empty(): return
	_edge_limits.tell_mirror(w, altered)
	if w._core == null: _forget_mirror(w)
	for edge: String in altered: _forecast_due[edge] = true
	slow.build(w, edge_speed, _edges)

## The native mirror is made anew in this step; till then nothing can read the distances to
## stops it has solved, which are kept in its own form (sim/route_distances.gd).
static func _forget_mirror(w: RailWorld) -> void:
	w._core = null
	if w.native_core: w._route_distances = null

## RailWorld.apply_timed_limits has just written the limits of the edges of its zones.
func limits_reset() -> void:
	var w := world()
	_edge_limits.timed_limits_changed()
	_forecast_all = true
	for edge: String in _edges:
		if not w.graph.edges[edge].has("base_limit"): continue
		_edges[edge] = w.graph.edges[edge].speed_limit
		w.graph.edges[edge].speed_limit = minf(_edges[edge], edge_speed.get(edge, INF))
	slow.build(w, edge_speed, _edges)

## The forecast keeps its own copy of the limits: brought up to date when no forecast is
## being made from it.
func _tell_forecast(w: RailWorld, engine) -> void:
	var worker = engine.predictive._worker
	if worker != null:
		if worker.busy(): return
		_edge_limits.tell_forecast(w, _forecast_due.keys(), _forecast_all)
	_forecast_due.clear()
	_forecast_all = false

## The lowest speed (m/s) a disruption holds this one train to, whatever track it is on, else INF: with
## RailWorld.speed_limit_for the limit its driver has to keep. (Track limits are the track's own.)
func train_limit(id: String) -> float:
	var limit: float = minf(train_speed.get(id, INF), caution[id].speed if caution.has(id) else INF)
	return limit

## The limit (m/s) a piece of track has without disruptions: for the boards that always stand there.
func own_limit(edge: String) -> float: return _edges.get(edge, world().graph.edges[edge].speed_limit)

## The clock when that speed last became lower: a driver needs a moment to come down to it.
func train_limit_since(id: String) -> float: return _trains.get(id, {}).get("since", -INF)

# --- what the railway asks -----------------------------------------------------------

## Why the road `option` from signal `sig_id` may not be set, or "" (RailWorld._route_reason).
## The interlocking's own checks come after it.
func refuses(sig_id: String, option: Dictionary) -> String:
	if sig_id != lifted:
		if signals.has(sig_id): return "Signal %s stays at danger: %s" % [sig_id, signals[sig_id]]
		if not shows.is_empty():
			for e: Dictionary in option.edges:
				if shows.has(e.edge): return "The track beyond %s shows occupied: %s" % [sig_id, shows[e.edge]]
	if shut.is_empty() and points.is_empty(): return ""
	var w := world()
	for e: Dictionary in option.edges:
		if shut.has(e.edge): return "The track beyond %s is blocked: %s" % [sig_id, shut[e.edge]]
		if shut.has(e.switch): return "Points %s cannot be passed: %s" % [e.switch, shut[e.switch]]
		if points.has(e.switch) and w.graph.switches[e.switch].reversed != e.reversed: return "Points %s cannot be moved: %s" % [e.switch, points[e.switch]]
	return ""

## Why train t may not be sent on over `option` (DispatchPlanner.candidates): it leads onto
## track closed to it, looking on through automatic signals to the next one the dispatcher
## works. Not for a train that is on such track already. Or it ends on a road the train could
## not leave its way over stuck points.
func refuses_train(t: Train, option: Dictionary) -> String:
	if not _gone.is_empty():
		var last: Dictionary = option.edges[-1]
		if cut_off(t, last.edge, last.dir):
			return "No way on from %s: %s" % [Roads.name_of(world(), last.edge), points.get(_lie.keys()[0], "points do not move")]
	if closed.is_empty() or t.path.any(func(seg): return closed.has(seg.edge)): return ""
	for e: Dictionary in option.edges + _beyond(option.destination):
		if closed.has(e.edge) and (closed[e.edge][1] != "electric" or Places.electric(t)): return "The line ahead is closed: " + str(closed[e.edge][0])
	return ""

## Those of a station's `roads` that train t, arriving there running `dir`, can get to and out
## of again over stuck points; all of them when that leaves none (sim/receiving_berths.gd:
## every plan for a single line asks it).
func reachable(t: Train, roads: Array, dir: int) -> Array:
	if _gone.is_empty() or roads.is_empty(): return roads
	var left := roads.filter(func(r): return not cut_off(t, r, dir))
	return left if not left.is_empty() else roads

## Whether stuck points keep train t, arriving at a station's road running `dir`, from getting
## onto it or out of it again.
func cut_off(t: Train, road: String, dir: int) -> bool:
	if _gone.is_empty(): return false
	var st := Places.station(world(), road)
	return not st.is_empty() and Roads.useless(world(), t, road, dir, Reversal.out_direction(t, st, dir), _lie, _gone)

## Those of a station's roads a train could stand on now: none out of use, nor one that cannot
## be reached by trains running `dir` (0: any).
func usable(roads: Array, dir: int = 0) -> Array:
	return roads.filter(func(r): return not (shut.has(r) or shows.has(r) or avoid.has(r)) and (_gone.is_empty() or dir == 0 or not _gone.into.has("%s|%d" % [r, dir])))

func _beyond(signal_id: String) -> Array:
	if _onward.has(signal_id): return _onward[signal_id]
	var w := world()
	var edges := []
	var at := signal_id
	for _i in 32:
		if not w.signals.has(at) or not w.is_automatic(at): break
		var options := w.route_options(at)
		if options.size() != 1: break
		edges.append_array(options[0].edges)
		at = options[0].destination
	_onward[signal_id] = edges
	return edges

## Whether a signal looks red whatever its road: it has failed, or a train is being let past
## it on an authority (RailWorld.aspect).
func keeps_red(sid: String) -> bool: return signals.has(sid) or passing.has(sid)

## Why a signal stays at danger through a failure an authority gets a train past, or "". `anyway`:
## also when another way round is open, which for some reason no train is given.
func why_red(sid: String, anyway: bool = false) -> String:
	if signals.has(sid): return signals[sid]
	if shows.is_empty(): return ""
	var why := ""
	for option in world().route_options(sid):
		# Another way round is open: the dispatcher takes that.
		if not anyway and world().route_reason(sid, option.destination).is_empty(): return ""
		for e: Dictionary in option.edges:
			if shows.has(e.edge): why = shows[e.edge]
	return why

## The run that keeps this signal at danger (0: none does).
func run_at(sid: String) -> int:
	for r in runs:
		if r.states("signals", sid): return r.state.number
	for r in runs:
		for option in world().route_options(sid):
			if option.edges.any(func(e): return r.states("shows", e.edge)): return r.state.number
	return 0

## What a train, or the signal ahead of it, waits for because of a disruption, in plain
## words, or "" (DispatchEngine._evaluate gives it to the desk).
func reason(train: String, signal_id: String = "") -> String:
	if standing.has(train): return standing[train][0]
	if unreliable.has(train): return unreliable[train]
	if signals.has(signal_id): return "Signal %s stays at danger: %s" % [signal_id, signals[signal_id]]
	return ""

# --- saving --------------------------------------------------------------------------

## End them all at once and put everything back.
func close() -> void:
	runs.clear()
	chaos = null
	authority.requests.clear()
	caution.clear()
	var w := world()
	_merge(w)
	_follow(w)
	for id: String in _braked: # still moving when it was let go
		if w.trains.has(id): w.trains[id].emergency = false

func checkpoint() -> Dictionary:
	var result := {version = VERSION, mode = mode, seed = rng_seed, only = only.duplicate(), own_train = own_train, count = _count, slot = _slot, own_slot = _own_slot, next = _next,
		runs = runs.map(func(r): return r.state.duplicate(true)), over = over.duplicate(true), feed = feed.rows.duplicate(true), said = feed.said,
		authority = authority.save(), passing = passing.duplicate(), caution = caution.duplicate(true), trains = _trains.duplicate(true), ranks = _ranks.duplicate(true), day = _day, weather = weather.duplicate(true),
		braked = _braked.duplicate(), stopped = _stopped.duplicate(), withdraw = _withdraw.duplicate()}
	if chaos != null: result.chaos = chaos.save()
	return result

## A railway's disruptions from a save, onto the world just made from it. "" or why not.
static func restore(w: RailWorld, saved) -> String:
	const BAD := "The disruptions in this save are damaged"
	if not saved is Dictionary: return BAD
	if saved.get("version") != VERSION: return "The disruptions in this save are of another version"
	for key in ["runs", "over", "feed", "only", "withdraw"]:
		if not saved.get(key) is Array: return BAD
	for key in ["authority", "passing", "caution", "trains", "braked", "stopped"]:
		if not saved.get(key) is Dictionary: return BAD
	for key in ["seed", "count", "slot", "said"]:
		if not saved.get(key) is int: return BAD
	if not MODES.has(saved.get("mode")) or not saved.get("next") is float: return BAD
	if not saved.authority.get("requests") is Array or not saved.authority.get("next") is int: return BAD
	for state in saved.runs:
		if not state is Dictionary or not state.get("effects") is Dictionary or not state.get("place") is Dictionary: return BAD
		if Registry.kind(str(state.get("kind"))) == null: return "This save has a disruption this version of the game does not know: " + str(state.get("kind"))
	for sid in saved.passing:
		if not w.signals.has(sid): return BAD
	for id in saved.trains:
		if not w.trains.has(id): return BAD
	if saved.mode == "chaos":
		var wrong := Chaos.wrong(w, saved.get("chaos"), saved.runs)
		if not wrong.is_empty(): return wrong
	w.disruptions = load("res://disruptions/control.gd").new(w)
	if saved.mode == "chaos": _roads_first(w, saved)
	w.disruptions.rewind(saved)
	return ""

## The roads from a signal are worked out once, and which is the quickest goes by the limits of that moment
## (RailWorld.route_options): here before the limits are lowered, as on the railway that was saved.
static func _roads_first(w: RailWorld, saved: Dictionary) -> void:
	for state: Dictionary in saved.runs:
		for edge: String in state.get("effects", {}).get("edge_speed", {}):
			for sid: String in w.dispatcher()._planner.road_signals(w, edge): w.route_options(sid)

## To another moment of the same railway, whose trains, signals and dispatcher are already as
## they were then (a save, above; sim/skip_history.gd).
func rewind(saved: Dictionary) -> void:
	mode = saved.mode; rng_seed = saved.seed; only = saved.only.duplicate()
	own_train = bool(saved.get("own_train", false))
	_count = saved.count; _slot = saved.slot; _next = saved.next
	runs = saved.runs.map(func(state):
		var kept: Dictionary = state.duplicate(true)
		for name in Run.EFFECTS:
			if not kept.effects.has(name): kept.effects[name] = {}
		return Run.new(self, kept))
	over = saved.over.duplicate(true)
	feed.rows = saved.feed.duplicate(true); feed.said = saved.said
	authority.restore(saved.authority)
	passing = saved.passing.duplicate(); caution = saved.caution.duplicate(true)
	_trains = saved.trains.duplicate(true); _braked = saved.braked.duplicate(); _stopped = saved.stopped.duplicate()
	_ranks = saved.get("ranks", {}).duplicate(true); _day = saved.get("day", -1); _own_slot = saved.get("own_slot", -1); weather = saved.get("weather", {}).duplicate(true)
	chaos = null
	if saved.get("chaos") is Dictionary:
		chaos = Chaos.new(self)
		chaos.restore(saved.chaos)
		chaos.ready_all(world())
	_merge(world())
	_withdraw = saved.withdraw.duplicate()
