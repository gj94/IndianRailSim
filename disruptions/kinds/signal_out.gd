extends "res://disruptions/kind.gd"
## A signal goes out: it shows no light at all, and a signal without a light counts as
## danger. The one before it shows yellow, but by night nobody sees the dark signal itself until
## the headlight finds it, so drivers creep up to it looking for it. At a station a man is
## then sent out with a lamp: once he stands there, a train that comes up slowly is shown
## past without stopping.
##
## Indian practice: a signal out is treated as at its most restrictive; hand signals are shown at the
## foot of a defective signal. Assumed: how far off a dark signal is seen, and the times.
const Places := preload("res://disruptions/places.gd")
const Working := preload("res://disruptions/signal_working.gd")
const LOOKING := 40.0             # km/h by night from LOOKS_FROM metres, until it is found
const LOOKS_FROM := 900.0
const WAIT := 45.0                # until leave is given at a station: its road can be seen to be set

func id() -> String: return "signal_out"
func title() -> String: return "Signal without a light"

func pick(w: RailWorld, ctx: Dictionary) -> Dictionary:
	var signals := Places.signals_ahead(w, ctx, 2000.0, 10000.0)
	if signals.is_empty(): return {}
	var chosen: String = signals[ctx.rng.randi_range(0, signals.size() - 1)].signal_id
	return {signal_id = chosen, where = Places.words(w, w.signals[chosen].edge)}

func minutes(rng: RandomNumberGenerator) -> float: return rng.randf_range(10.0, 25.0)

func begin(run) -> void:
	var w: RailWorld = run.world()
	var sid: String = run.place.signal_id
	run.data.called = Working.called(w, sid)
	run.hold_signal(sid, "it shows no light")
	run.data.looking = {}
	if w.is_automatic(sid):
		run.stage = "a lamp is on its way"
		run.tell(["desk"], "The %s shows no light. Drivers must take it for danger, stop, and go on slowly by themselves. A new lamp is on its way." % run.data.called)
	else:
		run.stage = "a man with a lamp is walking out"
		run.data.posted = run.now() + (300.0 if Working.sort(w, sid) != "starter" else 180.0)
		run.tell(["desk"], "The %s shows no light. Drivers must take it for danger and stop. A man with a hand lamp is walking out to it, about %s; then trains can pass it slowly without stopping." % [run.data.called, Working.minutes_words(run.data.posted - run.now())])
	run.tell(["passengers"], "Trains %s are running late because of a signal that has gone out." % run.place.where)

func tick(run) -> void:
	var w: RailWorld = run.world()
	var sid: String = run.place.signal_id
	var night := Working.dark_hours(w)
	if run.data.get("posted", INF) <= run.now() and run.stage != "a man with a hand lamp stands there":
		run.stage = "a man with a hand lamp stands there"
		run.hold_signal(sid, "it shows no light; trains are waved past slowly")
		Working.tell_again(run)
		run.tell(["desk"], "A man with a hand lamp stands at signal %s: trains pass it at %d km/h without stopping, once their road is set." % [sid, roundi(Working.CAUTION * 3.6)], "", "info")
	var posted: bool = run.stage == "a man with a hand lamp stands there"
	Working.follow(run, [sid], func(s, _t):
		if posted: return "Signal %s ahead shows no light, and a man with a hand lamp stands there. Come up to it at %d km/h: he shows you past when your road is set; else stop." % [s, roundi(Working.CAUTION * 3.6)]
		if night: return "The last signal was yellow, and no light shows ahead: signal %s must be out. Look for it in the headlight, at %d km/h at most. Without a light it counts as danger: stop before it, and wait there for leave to pass." % [s, roundi(LOOKING)]
		return "No light where signal %s should be. A signal without a light counts as danger: stop before it, and wait there for leave to pass." % s, Working.DARK_FROM)
	for request in Working.queue(run, func(_r): return 1.0 if posted else ((120.0 if night else 60.0) if w.is_automatic(sid) else WAIT)):
		Working.let_past(run, request)
	var creeping := {}
	for row: Dictionary in Working.coming(run, [sid]):
		if posted and Working.wave_past(run, row.train, sid, row.distance): continue
		if night and row.train.automatic and row.distance < LOOKS_FROM and row.distance > 30.0 and w.signals[sid].route.is_empty() and not row.train.timetable.at_stop:
			creeping[row.train.id] = true
			run.limit_train(row.train.id, LOOKING)
	for train: String in run.data.looking.keys():
		if not creeping.has(train): run.lift("train_speed", train)
	run.data.looking = creeping

func can_end(run) -> bool: return Working.met(run) or run.now() >= run.ends_at() + Working.MEET

func end(run) -> void:
	Working.allow_all(run)
	run.tell(["desk"], "The %s has its light again." % run.data.called, "", "clear")
	for row in Working.coming(run, [run.place.signal_id]):
		run.tell(["driver"], "Signal %s has its light again: go by what it shows." % run.place.signal_id, row.train.id, "clear")
