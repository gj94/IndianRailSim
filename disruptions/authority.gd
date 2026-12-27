extends RefCounted
## Requests somebody must answer before a train does something out of the ordinary: the
## player, at the desk or in the cab, or by itself the automatic dispatcher when nobody
## has (so AI trains get through every disruption with the player doing nothing).
##
## "pass_signal" is the base's own: a train standing at a signal that a disruption keeps
## at danger asks to pass it. "Given" is not a green light and gives nothing away: the
## dispatcher decides as always which road the train may have and when, and the
## interlocking still wants the track beyond clear of trains, the points set and locked
## and no other road in the way (RailWorld.set_route); only the failure itself is left out
## of account. The signal shows red all the while, and the train runs at CAUTION_KMH until
## it is over the points beyond (a signal of a station) or at the next signal (an
## automatic one).
##
## Indian practice: the station master hands the driver a written authority to pass a
## defective stop signal; at an automatic signal the driver waits (a minute by day, two by
## night) and goes on by himself, slowly, ready to stop. Assumed: 15 km/h for both, about
## a minute for the station to give the authority, and that the automatic block beyond is
## clear of trains (the real rule lets a driver follow another train in at sight).
const Working := preload("res://disruptions/signal_working.gd")
const PASS := "pass_signal"
const CAUTION_KMH := 15.0
const WAIT := 60.0           # till the automatic dispatcher answers
const WAIT_NIGHT := 120.0    # at an automatic signal by night
const ASK_AGAIN := 120.0     # after a refusal
const OTHER_WAY := 180.0     # a train still standing has not been given the other way round
const NEAR := 500.0          # a train this near the signal stands at it
## {number, what, run (0: the base's), train, signal_id, text, asked, due, answer: "", "given"
## or "refused", by, data}
var requests: Array = []
var _next := 1
var _control: WeakRef

func _init(owner) -> void: _control = weakref(owner)

func ask(run: int, what: String, train: String, signal_id: String, text: String, wait: float, data: Dictionary = {}) -> int:
	for r: Dictionary in requests:
		if r.run == run and r.what == what and r.train == train and r.signal_id == signal_id: return r.number
	var control = _control.get_ref()
	var now: float = control.world().clock_seconds()
	requests.append({number = _next, what = what, run = run, train = train, signal_id = signal_id, text = text, asked = now, due = now + wait, answer = "", by = "", data = data})
	_next += 1
	control.feed.say(now, run, control.kind_of(run), ["driver", "desk"], text, train, "warn")
	return _next - 1

## The requests nobody has answered, for a screen: all, or one train's.
func open(train: String = "") -> Array:
	return requests.filter(func(r): return r.answer.is_empty() and (train.is_empty() or r.train == train))

## The player's answer. {ok, reason}.
func answer(number: int, give: bool, by: String = "player") -> Dictionary:
	for r: Dictionary in requests:
		if r.number != number: continue
		if not r.answer.is_empty(): return {ok = false, reason = "Already answered"}
		_answer(r, give, by)
		return {ok = true, reason = ""}
	return {ok = false, reason = "This request is no longer open"}

func _answer(r: Dictionary, give: bool, by: String) -> void:
	var control = _control.get_ref()
	var now: float = control.world().clock_seconds()
	r.answer = "given" if give else "refused"
	r.by = by
	if r.what != PASS:
		control.answered(r)
	elif give:
		control.feed.say(now, r.run, control.kind_of(r.run), ["driver", "desk"], "%s may pass signal %s at danger with caution, at %d km/h at most, once its road is set." % [r.train, r.signal_id, roundi(CAUTION_KMH)], r.train, "info")
	else:
		control.feed.say(now, r.run, control.kind_of(r.run), ["driver"], "%s: wait at signal %s." % [r.train, r.signal_id], r.train, "info")
		r.due = now + ASK_AGAIN

## Once a simulated second. `stuck`: some signal is kept at danger, or some track shows occupied.
func update(w: RailWorld, stuck: bool) -> void:
	if requests.is_empty() and not stuck: return
	var control = _control.get_ref()
	var now := w.clock_seconds()
	if stuck:
		for t: Train in w.active_trains():
			var sid := _stands_at_failure(w, control, t)
			if sid.is_empty() or requests.any(func(r): return r.what == PASS and r.train == t.id and r.signal_id == sid): continue
			var hour := fposmod(now, 86400.0) / 3600.0
			ask(control.run_at(sid), PASS, t.id, sid, "%s stands at signal %s, which stays at danger (%s). May it pass with caution?" % [t.id, sid, control.why_red(sid, true)],
				WAIT_NIGHT if w.is_automatic(sid) and (hour < 6.0 or hour > 18.5) else WAIT)
	for r: Dictionary in requests.duplicate():
		if r.what != PASS:
			if not r.answer.is_empty() or control.run(r.run) == null or not (r.train.is_empty() or w.trains.has(r.train)): requests.erase(r)
			elif now >= r.due: _answer(r, true, "dispatcher")
			continue
		var t: Train = w.trains.get(r.train)
		if t == null or _stands_at_failure(w, control, t) != r.signal_id:
			requests.erase(r) # gone past, given another road, or the failure is over
			continue
		if r.answer.is_empty() and now >= r.due: _answer(r, true, "dispatcher")
		elif r.answer == "refused" and now >= r.due:
			r.answer = ""; r.asked = now; r.due = now + WAIT
			control.feed.say(now, r.run, control.kind_of(r.run), ["driver", "desk"], r.text, r.train, "warn")
		if r.answer == "given" and Working.quickly(w, func(): return _let_past(w, control, t, r.signal_id)): requests.erase(r)

## The signal a disruption keeps at danger in front of a train that stands at it ready to
## go on, or "".
func _stands_at_failure(w: RailWorld, control, t: Train) -> String:
	if t.speed > .1 or t.emergency or t.timetable == null or t.timetable.missed_stop or control.standing.has(t.id): return ""
	if t.service_complete and not preload("res://sim/depot_workings.gd").active(t): return ""
	if t.timetable.at_stop and w.clock_seconds() < t.timetable.release_time(): return ""
	var ahead := w.next_signal(t)
	if ahead.is_empty() or ahead.distance > NEAR or not w.signals[ahead.id].route.is_empty(): return ""
	if not t.timetable.at_stop:
		# Its next call lies before the signal: it is not that far yet.
		var call: Dictionary = t.timetable.stop_ahead()
		if not call.is_empty() and w._stop_distance(t.path[0].edge, t.path[0].dir, t.head_s, call, []) < ahead.distance: return ""
	return ahead.id if not control.why_red(ahead.id, w.dispatcher().waited_seconds(w, t) >= OTHER_WAY).is_empty() else ""

## Set the road beyond the signal as if it worked, if the dispatcher and the interlocking
## agree. True when it is set.
func _let_past(w: RailWorld, control, t: Train, sid: String) -> bool:
	var engine = w.dispatcher()
	var sig: Dictionary = w.signals[sid]
	control.lifted = sid
	# Every plan leaves out a road that shows occupied: this train is to have it after all.
	var future = engine.future_clearances
	var left_out: Dictionary = future.blocked.duplicate()
	for option: Dictionary in w.route_options(sid):
		for e: Dictionary in option.edges:
			if control.shows.has(e.edge) and not control.shut.has(e.edge) and not control.avoid.has(e.edge): future.blocked.erase(e.edge)
	if w.is_automatic(sid):
		var options := w.route_options(sid)
		if options.size() == 1: w.set_route(sid, options[0].destination)
	else:
		var held = engine.inhibited_signals.get(sid)
		engine.inhibited_signals.erase(sid)
		var decided: Dictionary = engine._evaluate(w, t, true)
		# A train the dispatcher does not route (the player's, dispatching by hand): the road it would get.
		if sig.route.is_empty() and decided.status == "ready" and not t.automatic and t.id != engine.manual_service and not str(decided.destination).is_empty():
			w.set_route(sid, decided.destination)
		if held != null: engine.inhibited_signals[sid] = held
	control.lifted = ""
	future.blocked = left_out
	if sig.route.is_empty(): return false
	control.passing[sid] = t.id
	control.caution[t.id] = {signal_id = sid, speed = CAUTION_KMH / 3.6, until = t.odometer + _caution_metres(w, t, sid)}
	return true

## Metres from here to where the caution ends: the whole train over the last points of the
## road; for an automatic signal, or a road without points, just before the next signal.
func _caution_metres(w: RailWorld, t: Train, sid: String) -> float:
	var sig: Dictionary = w.signals[sid]
	var gone: float = w.next_signal(t).distance + absf(w.graph.exit_s(sig.edge, sig.dir) - sig.s)
	var over_points := -1.0
	for r: Dictionary in sig.route:
		if not str(r.switch).is_empty(): over_points = gone
		gone += w.graph.edges[r.edge].length
	if over_points >= 0.0 and not w.is_automatic(sid): return over_points + t.length
	var beyond: Dictionary = w.signals.get(sig.destination, {})
	return gone - (absf(w.graph.exit_s(beyond.edge, beyond.dir) - beyond.s) + 50.0 if not beyond.is_empty() else 0.0)

func save() -> Dictionary: return {requests = requests.duplicate(true), next = _next}
func restore(saved: Dictionary) -> void:
	requests = saved.requests.duplicate(true)
	_next = saved.next
