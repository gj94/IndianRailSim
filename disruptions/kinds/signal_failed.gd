extends "res://disruptions/kind.gd"
## A stop signal fails to danger: a home, a starter or an automatic one. Trains stop at it,
## get leave to pass (authority.gd) and go on slowly. Meanwhile the maintainer comes, and
## asks the dispatcher for the signal to himself: nobody passes for a few minutes, then it
## works again; or it is refused him, trains keep passing, and he takes longer between them.
##
## Indian practice: a signal is given to the maintainer against a disconnection memo and
## taken back against a reconnection memo. Assumed: how long he takes.
const Places := preload("res://disruptions/places.gd")
const Working := preload("res://disruptions/signal_working.gd")
const WORK := [150.0, 240.0]      # seconds with the signal to himself
const BETWEEN_TRAINS := 9.0       # minutes when it is refused him
const NOT_FOUND := .25            # the first look does not mend it
const WAITS_FOR_A_GAP := 240.0    # he asks when no train is near, after this long all the same
# Until the leave is there: walked out to a home signal, handed over at a starter.
const WAIT := {home = 80.0, starter = 40.0, stop = 80.0}

func id() -> String: return "signal_failed"
func title() -> String: return "Signal failure"
func weight(_w: RailWorld) -> float: return 1.5

func pick(w: RailWorld, ctx: Dictionary) -> Dictionary:
	# Two in three at a station, where the dispatcher has a say, when there is one.
	var sorts := ["station", "automatic"] if ctx.rng.randf() < .67 else ["automatic", "station"]
	for sort in sorts:
		var signals := Places.signals_ahead(w, ctx, 2000.0, 10000.0, sort)
		if signals.is_empty(): continue
		var chosen: String = signals[ctx.rng.randi_range(0, signals.size() - 1)].signal_id
		return {signal_id = chosen, where = Places.words(w, w.signals[chosen].edge)}
	return {}

func minutes(rng: RandomNumberGenerator) -> float: return rng.randf_range(12.0, 24.0)

func begin(run) -> void:
	var sid: String = run.place.signal_id
	run.data.called = Working.called(run.world(), sid)
	run.hold_signal(sid, "it has failed")
	run.stage = "the maintainer is on his way"
	run.data.at_signal = run.now() + (run.ends_at() - run.now()) * .6
	run.end_in((run.ends_at() - run.now()) / 60.0 + 30.0) # a backstop: the maintainer ends it
	run.tell(["desk"], "The %s has failed and stays at danger. The maintainer is on his way, about %s. Trains stop there and ask for leave to pass it.%s" % [run.data.called, Working.minutes_words(run.data.at_signal - run.now()),
		" A train can also be given another road, whose starter works." if Working.sort(run.world(), sid) == "starter" else ""])
	run.tell(["passengers"], "Trains %s are running late because of a signal failure." % run.place.where)

func tick(run) -> void:
	var w: RailWorld = run.world()
	var sid: String = run.place.signal_id
	Working.follow(run, [sid], func(s, _t): return "The %s has failed and stays at danger. Stop before it, and wait there for leave to pass." % Working.called(w, s))
	var kept := Working.queue(run, func(_r): return WAIT.get(Working.sort(w, sid), 0.0) if not w.is_automatic(sid) else (120.0 if Working.dark_hours(w) else 60.0))
	match run.stage:
		"the maintainer is on his way":
			if run.now() >= run.data.at_signal + (0.0 if Working.met(run) else Working.MEET): _arrive(run)
		"the maintainer waits for the signal": _ask_for_it(run, sid)
		"the maintainer has the signal":
			if run.now() < run.data.done: return # nobody is let past: the queue is kept
			if run.data.has("looked") or run.chance() >= NOT_FOUND:
				run.finish()
			else:
				run.data.looked = true
				run.stage = "the maintainer is on his way"
				run.data.at_signal = run.now() + 300.0
				run.tell(["desk"], "The maintainer has not found the fault yet. Signal %s stays at danger, trains may pass it as before; he fetches a part and asks once more." % sid)
	for request in kept: Working.let_past(run, request)

func _arrive(run) -> void:
	run.stage = "the maintainer waits for the signal"
	run.data.since = run.now()

## He wants a gap: no train standing at the signal or coming to it, none just let past.
func _ask_for_it(run, sid: String) -> void:
	if run.data.get("granted", false):
		# Whoever was let past before he had it goes first.
		if run.world().signals[sid].route.is_empty() or not run.world().signals[sid].owner.is_empty(): _work(run)
		return
	if run.data.has("asked"): return
	if Working.near(run, sid) and run.now() - run.data.since < WAITS_FOR_A_GAP: return
	var coming: Array = Working.coming(run, [sid])
	var train := _somebody(run, coming)
	if train.is_empty(): # nobody runs: he need not ask
		_work(run)
		return
	run.data.asked = true
	run.ask("signal_to_maintainer", train, "The maintainer at signal %s asks to have it to himself for about %s: no train may pass it meanwhile, then it should work again. Refused, he works between trains and needs about %d minutes. May he have it?" % [sid, Working.minutes_words(WORK[1]), roundi(BETWEEN_TRAINS)], 60.0)
	run.control().feed.rows[-1].to = ["desk"] # no driver's business, though it has a train's name on it

## The base keeps a request only with a train that exists: the first one it matters to.
func _somebody(run, coming: Array) -> String:
	if not coming.is_empty(): return coming[0].train.id
	var trains := Places.running(run.world())
	return "" if trains.is_empty() else trains[0].id

func answered(run, request: Dictionary) -> void:
	run.data.erase("asked")
	if run.stage != "the maintainer waits for the signal": return
	if request.answer == "given":
		run.data.granted = true
		return
	run.stage = "the maintainer works between trains"
	run.end_in(BETWEEN_TRAINS)
	run.tell(["desk"], "The maintainer works at signal %s between trains, for about %d minutes." % [run.place.signal_id, roundi(BETWEEN_TRAINS)])

func _work(run) -> void:
	run.data.erase("granted")
	run.stage = "the maintainer has the signal"
	run.data.done = run.now() + lerpf(WORK[0], WORK[1], run.chance())
	run.hold_signal(run.place.signal_id, "the maintainer is working on it")
	run.tell(["desk"], "The maintainer has signal %s to himself for about %s. No train passes it until then." % [run.place.signal_id, Working.minutes_words(run.data.done - run.now())], "", "info")

func end(run) -> void:
	Working.allow_all(run)
	run.tell(["desk"], "The %s works again." % run.data.called, "", "clear")
	for row in Working.coming(run, [run.place.signal_id]):
		run.tell(["driver"], "Signal %s works again: go by what it shows." % run.place.signal_id, row.train.id, "clear")
