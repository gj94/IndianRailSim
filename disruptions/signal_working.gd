extends RefCounted
## Working trains past signals that have failed: what the signal kinds (signal_failed,
## signal_out, section_signals_out, post_dark) share, and what a driver is told. It adds
## to the base's authority (authority.gd), which it does not replace:
##
## - an answer "given" may be kept until the train's turn comes (QUEUED): one train at a
##   time over points worked by hand, or into a stretch without signals;
## - an authority may cover several signals in a row, or be shown to a train that is
##   still rolling up slowly (a man with a lamp at the signal);
## - the driver hears that a signal ahead of him has failed, and when his caution is over;
## - card(): what the driver has to do now, in words and numbers, for a screen.
##
## Every road is still set by RailWorld.set_route with all its checks: nothing here can
## put a train onto occupied track, over points that lie wrong or against another road.
const Places := preload("res://disruptions/places.gd")
const Frames := preload("res://sim/line_frames.gd")
const Clock := preload("res://sim/world_clock.gd")
## A request answered "given" whose turn has not come. The base leaves such an answer alone:
## it shows it as answered and sets no road for it.
const QUEUED := "queued"
const PASS := "pass_signal"
const CAUTION := 15.0 / 3.6
const TOLD_FROM := 3000.0 # metres before the signal at which its driver is told
const DARK_FROM := 1000.0 # and before one that shows no light, when he misses it

# --- words ------------------------------------------------------------------------

static func sort(w: RailWorld, sid: String) -> String:
	if w.is_automatic(sid): return "automatic"
	var edge: String = w.signals[sid].edge
	if not Places.station(w, edge).is_empty(): return "starter"
	return "home" if not _entered(w, sid).is_empty() else "stop"

## The station a signal leads into.
static func _entered(w: RailWorld, sid: String) -> Dictionary:
	for option in w.route_options(sid):
		for e in option.edges:
			var st := Places.station(w, e.edge)
			if not st.is_empty(): return st
	return {}

## "the home signal of Kollam (KFI_QLN_D3-H)": a signal in words, with the name on its post.
static func called(w: RailWorld, sid: String) -> String:
	match sort(w, sid):
		"automatic": return "automatic signal %s %s" % [sid, Places.words(w, w.signals[sid].edge)]
		"starter": return "starter signal %s %s" % [sid, Places.words(w, w.signals[sid].edge)]
		"home": return "home signal %s of %s" % [sid, _entered(w, sid).name]
	return "signal %s %s" % [sid, Places.words(w, w.signals[sid].edge)]

static func dark_hours(w: RailWorld) -> bool:
	var hour := fposmod(w.clock_seconds(), 86400.0) / 3600.0
	return hour < 6.0 or hour > 18.5

static func minutes_words(seconds: float) -> String:
	var n := maxi(1, roundi(seconds / 60.0))
	return "a minute" if n == 1 else "%d minutes" % n

# --- where the trains are ------------------------------------------------------------

## The track a train comes over to a signal, `metres` back: {edge: [dir, metres from
## the edge's far end to the signal]}. Kept in run.data, so nobody looks along the way of every
## train every second.
static func behind(w: RailWorld, sid: String, metres: float = TOLD_FROM) -> Dictionary:
	var sig: Dictionary = w.signals[sid]
	var found := {sig.edge: [sig.dir, -absf(w.graph.exit_s(sig.edge, sig.dir) - sig.s)]}
	var open := [{edge = sig.edge, dir = sig.dir, gone = absf(sig.s - w.graph.entry_s(sig.edge, sig.dir))}]
	while not open.is_empty():
		var at: Dictionary = open.pop_front()
		if at.gone > metres: continue
		for way: Dictionary in Places.exits(w, at.edge, -at.dir):
			if found.has(way.edge) or not w.graph.allows(way.edge, -way.dir): continue
			found[way.edge] = [-way.dir, at.gone]
			open.append({edge = way.edge, dir = -way.dir, gone = at.gone + w.graph.edges[way.edge].length})
	return found

## The trains whose next signal is one of `sids`, nearest first: [{train, signal_id, distance}].
static func coming(run, sids: Array) -> Array:
	var w: RailWorld = run.world()
	if not run.data.has("behind"): run.data.behind = {}
	var rows := []
	for sid: String in sids:
		if not run.data.behind.has(sid): run.data.behind[sid] = behind(w, sid)
		var way: Dictionary = run.data.behind[sid]
		for t: Train in w.active_trains():
			if t.path.is_empty() or t.timetable == null: continue
			var on = way.get(t.path[0].edge)
			if on == null or on[0] != t.path[0].dir: continue
			var ahead := w.next_signal(t)
			if ahead.get("id", "") == sid: rows.append({train = t, signal_id = sid, distance = ahead.distance})
	rows.sort_custom(func(a, b): return a.distance < b.distance if a.distance != b.distance else a.train.id < b.train.id)
	return rows

## Whether any train is on its way to `sid` within TOLD_FROM metres, other signals between or not.
static func near(run, sid: String) -> bool:
	if not run.data.has("behind"): run.data.behind = {}
	if not run.data.behind.has(sid): run.data.behind[sid] = behind(run.world(), sid)
	var way: Dictionary = run.data.behind[sid]
	for t: Train in run.world().active_trains():
		if t.path.is_empty() or t.service_complete: continue
		var on = way.get(t.path[0].edge)
		if on != null and on[0] == t.path[0].dir: return true
	return false

## Once for each train and signal: true the first time.
static func first_time(run, what: String, key: String) -> bool:
	if not run.data.has("told"): run.data.told = {}
	var mark := what + "|" + key
	if run.data.told.has(mark): return false
	run.data.told[mark] = true
	return true

## Whether a driver has come upon the failure yet: one that is mended before anybody meets it
## is no use to the player, so the kinds wait for the first train, for some minutes (MEET).
static func met(run) -> bool: return run.data.get("met", false)
const MEET := 600.0

## Something has changed at the signal: the drivers coming to it are told again.
static func tell_again(run) -> void:
	for mark: String in run.data.get("told", {}).keys():
		if mark.begins_with("driver|"): run.data.told.erase(mark)

## Tell the driver of each train coming to one of `sids`, once, and its passengers when it stands
## there; tell the driver when his caution is over. `words`: Callable(signal, train) -> what
## the driver reads. `within`: metres before the signal. Once a second, from kind.tick().
static func follow(run, sids: Array, words: Callable, within: float = TOLD_FROM) -> void:
	var w: RailWorld = run.world()
	var control = run.control()
	for row: Dictionary in coming(run, sids):
		if row.distance > within or not w.signals[row.signal_id].route.is_empty(): continue
		var t: Train = row.train
		if t.service_complete: continue
		if first_time(run, "driver", t.id + "|" + row.signal_id):
			run.data.met = true
			run.tell(["driver"], words.call(row.signal_id, t), t.id)
	for r: Dictionary in requests(run):
		var t: Train = run.train(r.train)
		if t != null and first_time(run, "passengers", t.id): run.tell(["passengers"], "%s a signal that has failed. We go on slowly as soon as we have leave to pass it." % ("We cannot leave yet: ahead of us is" if t.timetable != null and t.timetable.at_stop else "We are standing at"), t.id)
	# From the moment he may pass until the base takes the speed limit off again.
	if not run.data.has("cautioned"): run.data.cautioned = {}
	for sid: String in sids:
		if control.passing.has(sid): run.data.cautioned[control.passing[sid]] = true
	for id: String in run.data.cautioned.keys():
		if control.caution.has(id): continue
		run.data.cautioned.erase(id)
		run.tell(["driver"], "Caution over: the whole train is clear. Normal speed again, by the signals.", id, "clear")

# --- turns --------------------------------------------------------------------------------

## The requests to pass a signal that this run keeps at danger, in the order they were made.
static func requests(run) -> Array:
	return run.control().authority.requests.filter(func(r): return r.what == PASS and r.run == run.number())

## Hold the requests of this run that have been answered "given" back until allow(): the
## queue, first come first served: in the order the player answered, or asked if nobody
## did. `wait`: Callable(request) -> seconds until the automatic dispatcher answers. `quietly`:
## without the base's words for its answer (the kind has its own, with another speed).
static func queue(run, wait: Callable = Callable(), quietly: bool = false) -> Array:
	var authority = run.control().authority
	var now: float = run.now()
	_waits(run, wait)
	for r: Dictionary in requests(run):
		if r.answer.is_empty() and now >= r.due:
			if quietly: r.merge({answer = "given", by = "dispatcher"}, true)
			else: authority._answer(r, true, "dispatcher")
		if r.answer != "given": continue
		r.answer = QUEUED
		if not r.data.has("since"): r.data.since = now
	var rows := requests(run).filter(func(r): return r.answer == QUEUED)
	rows.sort_custom(func(a, b): return a.data.since < b.data.since if a.data.since != b.data.since else a.number < b.number)
	return rows

## Set how long the automatic dispatcher takes to answer, once for each request.
static func _waits(run, wait: Callable) -> void:
	if not wait.is_valid(): return
	for r: Dictionary in requests(run):
		if r.data.has("wait"): continue
		r.data.wait = true
		if r.answer.is_empty(): r.due = r.asked + float(wait.call(r))

## Let the train of a request past its signal now, if the dispatcher has a road for it and the
## interlocking agrees; the request is then done with. True when its road is set.
static func let_past(run, request: Dictionary) -> bool:
	var control = run.control()
	var t: Train = run.train(request.train)
	if t == null: return false
	if not quickly(run.world(), func(): return control.authority._let_past(run.world(), control, t, request.signal_id)): return false
	control.authority.requests.erase(request)
	return true

## The dispatcher's judgement of a train is made for the middle of a step, where the native core
## answers for the track and answers are kept: some 2 ms. Asked at the start of a step, as here,
## the script works everything out: a quarter of a second for one train on the whole railway. So
## the core is brought to life for the question, as RailWorld.step does it a moment later. The
## answers are the same.
static func quickly(w: RailWorld, question: Callable):
	if not w.native_core or w._core == null or w._native_live or w.verify_native or w._cache_occupancy: return question.call()
	w._active_trains = w.active_trains()
	w._cached_occupancy = w.occupancy()
	var relisted: bool = w._claims_dirty or not w._route_order_plain
	if relisted:
		w._claims_dirty = true
		w._route_signals.clear()
		for sig: Dictionary in w.signals.values():
			if not sig.route.is_empty(): w._route_signals[sig.id] = sig
		w._route_order_plain = true
	w._cache_occupancy = true
	w._native_begin(w._core.signal_stamp(), relisted)
	if w._native_live: w.dispatch_memo(true)
	var answer = question.call()
	w.dispatch_memo(false)
	w._native_live = false
	w._cache_occupancy = false
	return answer

static func allow(request: Dictionary) -> void: request.answer = "given"
## Nobody waits for his turn any more (at the end of a run: another may hold the same signal).
static func allow_all(run) -> void:
	for r: Dictionary in requests(run):
		if r.answer == QUEUED: allow(r)

## The road the dispatcher would give this train at its signal now, if the signal and the
## points `nodes` worked: {destination, wind: [the points that lie wrong for it]}, or {} when
## there is none for it yet. Only asks: nothing is set.
static func road_for(run, request: Dictionary, nodes: Array) -> Dictionary:
	var control = run.control()
	var w: RailWorld = run.world()
	var engine = w.dispatcher()
	var sid: String = request.signal_id
	var t: Train = w.trains.get(request.train)
	if t == null or w.is_automatic(sid): return {}
	var stuck: Dictionary = control.points
	control.points = stuck.duplicate()
	for node: String in nodes: control.points.erase(node)
	control.lifted = sid
	var held = engine.inhibited_signals.get(sid)
	engine.inhibited_signals.erase(sid)
	var decided: Dictionary = quickly(w, func(): return engine._evaluate(w, t, false))
	if held != null: engine.inhibited_signals[sid] = held
	control.lifted = ""
	control.points = stuck
	if decided.status != "ready" or str(decided.destination).is_empty(): return {}
	for option in w.route_options(sid):
		if option.destination != decided.destination: continue
		var wind := []
		for e: Dictionary in option.edges:
			if not str(e.switch).is_empty() and w.graph.switches[e.switch].reversed != e.reversed: wind.append(e.switch)
		return {destination = decided.destination, wind = wind}
	return {}

## Let a train that has leave pass on beyond the first signal without standing at each of the next:
## the roads at `sids`, in order, set as far as the track is clear.
static func set_on(run, id: String, sids: Array) -> void:
	var control = run.control()
	var w: RailWorld = run.world()
	for sid: String in sids:
		var sig: Dictionary = w.signals[sid]
		if not sig.route.is_empty():
			if sig.owner.is_empty(): control.passing[sid] = id
			continue
		var options := w.route_options(sid)
		if options.size() != 1: return
		control.lifted = sid
		var done: Dictionary = w.set_route(sid, options[0].destination)
		control.lifted = ""
		if not done.ok: return
		control.passing[sid] = id

## Shown a hand signal by a man at the signal: a train that rolls up to it at no more than
## the caution speed is let past without standing first. True when its road is set.
static func wave_past(run, t: Train, sid: String, distance: float) -> bool:
	var w: RailWorld = run.world()
	if distance > 120.0 or t.speed < .1 or t.speed > CAUTION or t.emergency or t.service_complete or t.timetable == null or t.timetable.at_stop: return false
	if not w.signals[sid].route.is_empty() or run.control().standing.has(t.id): return false
	return quickly(w, func(): return run.control().authority._let_past(w, run.control(), t, sid))

# --- for screens ---------------------------------------------------------------------------

## How a signal looks because of a disruption: "dark" (no light at all), "failed" (red), or
## "" (as RailWorld.aspect says).
static func look(w: RailWorld, sid: String) -> String:
	if w.disruptions == null or not w.disruptions.signals.has(sid): return ""
	for r in w.disruptions.runs:
		if r.phase == "active" and r.states("signals", sid) and r.state.kind in ["signal_out", "section_signals_out", "post_dark"]: return "dark"
	return "failed"

## What the driver of train `id` has to do because of a signal, or {}:
## {state: "ahead", "waiting", "refused", "turn", "road_set" or "caution"; signal_id; title;
## text; kmh: the most he may run (0: he must stand); metres: to the signal, or to where the caution
## ends; due: the clock when an answer comes by itself}. Works for every kind that uses the base's
## authority. Asked by a screen, a few times a second; changes nothing.
static func card(w: RailWorld, id: String) -> Dictionary:
	var control = w.disruptions
	var t: Train = w.trains.get(id)
	if control == null or t == null or t.lifecycle != "active" or t.path.is_empty(): return {}
	var ahead := w.next_signal(t)
	if control.caution.has(id) and control.caution[id].until > t.odometer:
		var c: Dictionary = control.caution[id]
		var kmh := roundi(c.speed * 3.6)
		var left := maxf(0.0, c.until - t.odometer)
		if ahead.get("id", "") == c.signal_id:
			return {state = "road_set", signal_id = c.signal_id, title = "Pass signal %s" % c.signal_id, kmh = kmh, metres = ahead.distance, due = 0.0,
				text = "You have leave to pass it although it is not clear, and your road is set. %d km/h at most, ready to stop short of anything on the line, for %s." % [kmh, _metres(left)]}
		return {state = "caution", signal_id = c.signal_id, title = "Caution, %d km/h" % kmh, kmh = kmh, metres = left, due = 0.0,
			text = "Run at %d km/h at most for another %s, ready to stop. Then normal speed again." % [kmh, _metres(left)]}
	if ahead.is_empty(): return {}
	var why: String = control.why_red(ahead.id) if w.signals[ahead.id].route.is_empty() else ""
	if why.is_empty(): return {}
	var dark := look(w, ahead.id) == "dark"
	for r: Dictionary in control.authority.requests:
		if r.train != id or r.what != PASS or r.signal_id != ahead.id: continue
		var title := "Wait at signal %s" % ahead.id
		match r.answer:
			"": return {state = "waiting", signal_id = ahead.id, title = title, kmh = 0, metres = ahead.distance, due = r.due,
				text = ("Stand, then go on by yourself at %s at the latest, slowly." if w.is_automatic(ahead.id) else "The station has been asked for leave to pass it. Answer by %s at the latest.") % Clock.format_time(r.due)}
			"refused": return {state = "refused", signal_id = ahead.id, title = title, kmh = 0, metres = ahead.distance, due = r.due, text = "Leave to pass it was refused for now. It is asked again at %s." % Clock.format_time(r.due)}
			_:
				var run = control.run(r.run)
				return {state = "turn", signal_id = ahead.id, title = title, kmh = 0, metres = ahead.distance, due = 0.0,
					text = "You have leave to pass it, once your road is set%s." % (": " + run.stage if run != null and not run.stage.is_empty() else "")}
	# (Nobody sees from far off that a signal has no light.)
	if ahead.distance > (DARK_FROM if dark else TOLD_FROM): return {}
	var held = control.run(control.run_at(ahead.id))
	if held != null and str(held.place.get("train", "")) == id:
		return {state = "ahead", signal_id = ahead.id, title = "Stop before signal %s" % ahead.id, kmh = 0, metres = ahead.distance, due = 0.0,
			text = "It is kept at danger for your train. Stop before it, in %s, and stay there." % _metres(ahead.distance)}
	return {state = "ahead", signal_id = ahead.id, title = "Stop before signal %s" % ahead.id, kmh = 0, metres = ahead.distance, due = 0.0,
		text = ("It shows no light, and a signal without a light counts as danger. " if dark else "It has failed and stays at danger. ") + "Stop before it, in %s, and wait for leave to pass." % _metres(ahead.distance)}

static func _metres(metres: float) -> String:
	return "%.1f km" % (metres / 1000.0) if metres >= 1000.0 else "%d m" % (ceili(metres / 10.0) * 10)
