extends "res://disruptions/kinds/signal_failed.gd"
## A signal on the player's way stays at red (signal_failed.gd), out on the line or before a station, and all of it is over within
## Chaos.CAP. The maintainer is there two minutes before the player's train, or within a minute of its stopping: it never stands before a
## signal at which nobody works. By the seed it is let past while he goes on working, or the signal is mended while it stands there; three
## to six minutes after it stopped, a time that is said and kept. Other trains are let past as at any failed signal (docs/chaos-core.md).
const Chaos := preload("res://disruptions/chaos.gd")
const Lineside := preload("res://disruptions/lineside.gd")
const READY := 480.0          # seconds he works when nobody's wait has set another time
const COMES := 17.0 * 60.0   # he is there by then, whoever has met it
const AHEAD := 120.0         # he is there so long before the player's train,
const WALK := 90.0           # but not sooner than this after it has failed,
const HURRY := 45.0          # or this long after the train has stopped
const THERE := 60.0          # and has been there so long before anybody waits for less
const WAITS := [180.0, 340.0]
const AFTER := 200.0         # he works on for so long when the train has been let past
const WAY := "the maintainer is on his way"
const BETWEEN := "the maintainer works between trains"

func id() -> String: return "chaos_signal"
func title() -> String: return "Signal stuck at red"
func what() -> String: return "signal"
func weight(_w: RailWorld) -> float: return 0.0
func odds(_w: RailWorld, _how: Dictionary) -> float: return 1.0
func longest() -> float: return Chaos.CAP * 60.0
func pick(w: RailWorld, ctx: Dictionary) -> Dictionary: return preload("res://disruptions/chaos_kind.gd").ahead(self, w, ctx, 2000.0)

func site(w: RailWorld, leg: Dictionary, rng: RandomNumberGenerator, how: Dictionary) -> Dictionary:
	var here: Array = w._signals_on.get(w._key(leg.edge, leg.dir), []).filter(func(sid): return not w.route_options(sid).is_empty())
	if here.is_empty(): return {}
	var sid: String = here[rng.randi_range(0, here.size() - 1)]
	var s: float = w.signals[sid].s
	var side: int = Chaos.side_of(w, leg.edge, Lineside.tracks_beside(w, leg.edge, clampf(s, 1.0, w.graph.edges[leg.edge].length - 1.0)))
	var like: Dictionary = how.get("like", {})
	var minutes := minf(float(how.get("most", 30.0)), rng.randf_range(12.0, 24.0)) if like.is_empty() else float(like.minutes)
	return {signal_id = sid, edge = leg.edge, s = s, dir = int(leg.dir), metres = 6.0, side = side if side != 0 else (-1 if leg.dir > 0 else 1), seed = rng.randi(), where = Places.words(w, leg.edge), minutes = minutes, lasts = minutes}

func hinders(w: RailWorld, place: Dictionary) -> String:
	if w._approach_locked(place.signal_id) or (w.cab != null and w.active_trains().any(func(t): return w.cab.too_near(w, t, place.signal_id))): return "a train could not stop before it any more"
	return ""

func begin(run) -> void:
	var w: RailWorld = run.world()
	var d: Dictionary = run.data
	var sid: String = run.place.signal_id
	d.called = Working.called(w, sid)
	d.merge({since = run.now(), seen = "failed", guards = [sid], there = -1.0, stopped = -1.0, leave_at = -1.0, gone = false, mends = run.chance() < .5, waits = lerpf(WAITS[0], WAITS[1], run.chance())}, true)
	run.hold_signal(sid, "it has failed")
	run.stage = WAY
	var left := INF
	if run.control().chaos != null:
		var chaos = run.control().chaos.whose(run.number())
		var event: Dictionary = chaos.of(run.number())
		if not event.is_empty(): left = chaos.due(w, event.at)
	d.at_signal = run.now() + (clampf(left - AHEAD, WALK, COMES) if is_finite(left) else minf(COMES, (run.ends_at() - run.now()) * .6))
	run.state.ends = d.at_signal + READY
	run.tell(["desk"], "The %s has failed and stays at danger. The maintainer is on his way, about %s. Trains stop there and ask for leave to pass it.%s" % [d.called, Working.minutes_words(d.at_signal - run.now()),
		" A train can also be given another road, whose starter works." if Working.sort(w, sid) == "starter" else ""])
	run.tell(["passengers"], "Trains %s are running late because of a signal failure." % run.place.where)

func tick(run) -> void:
	var w: RailWorld = run.world()
	var d: Dictionary = run.data
	var sid: String = run.place.signal_id
	var now: float = run.now()
	Working.follow(run, [sid], func(s, _t): return "The %s has failed and stays at danger. Stop before it, and wait there for leave to pass." % Working.called(w, s))
	var own: String = run.control().chaos.whose(run.number()).service if run.control().chaos != null else ""
	for r: Dictionary in Working.requests(run):
		if r.train == own and r.signal_id == sid: _stops(run, r)
	if run.stage == WAY and (now >= d.at_signal or (d.stopped >= 0.0 and now >= d.stopped + HURRY)): _arrive(run)
	var kept := Working.queue(run, func(_r): return WAIT.get(Working.sort(w, sid), 0.0) if not w.is_automatic(sid) else (120.0 if Working.dark_hours(w) else 60.0))
	for request in kept:
		# (Also when the desk has given him leave at once: the men have to be there, and to stand clear.)
		if request.train == own and (d.there < 0.0 or now < d.there + THERE): continue
		if Working.let_past(run, request) and request.train == own: d.gone = true # (what was said of the signal stays true)
	if now >= run.ends_at():
		var later := Chaos.longer(run, 600.0, run.state.began + 1500.0)
		if later > 0.0: run.state.ends = later

## He stops before it: from now on everybody is told one time, and it is kept.
func _stops(run, request: Dictionary) -> void:
	var d: Dictionary = run.data
	if d.stopped < 0.0:
		d.stopped = run.now()
		var there: float = d.there if d.there >= 0.0 else minf(d.at_signal, run.now() + HURRY)
		d.leave_at = minf(maxf(run.now() + d.waits, there + THERE), run.state.began + longest() - 60.0)
		run.state.ends = d.leave_at if d.mends else minf(d.leave_at + AFTER, run.state.began + longest())
		if d.mends: run.tell(["desk"], "Signal %s should work again at about %s." % [run.place.signal_id, Chaos.time(d.leave_at)], "", "info")
		elif request.answer.is_empty(): run.tell(["desk"], "The work at signal %s takes longer: %s gets leave to pass it at about %s." % [run.place.signal_id, request.train, Chaos.time(d.leave_at)], "", "info")
	if request.answer.is_empty() and not request.data.has("wait"):
		request.data.wait = true
		request.due = d.leave_at + (5.0 if d.mends else 0.0)

func _arrive(run) -> void:
	var d: Dictionary = run.data
	d.there = run.now(); d.seen = "mending"; d.since = run.now()
	run.stage = BETWEEN
	run.tell(["desk"], "The maintainer is at signal %s and works on it. Trains may pass it as before, one at a time." % run.place.signal_id, "", "info")

func answered(_run, _request: Dictionary) -> void: pass
func can_end(run) -> bool: return run.stage != WAY
func open_early(run) -> void: run.finish()
## When the train before it goes on; else when it works again.
func expected(run) -> float:
	var d: Dictionary = run.data
	return maxf(run.now(), d.leave_at if d.leave_at >= 0.0 and not d.gone else run.ends_at())

func sight(_w: RailWorld, run, event: Dictionary, row: Dictionary) -> void:
	row.signal_id = event.place.signal_id
	row.leave = false
	if run == null: return
	row.stage = run.data.seen
	row.since = run.data.since
	row.until = maxf(row.clock, run.ends_at() if row.stage == "mending" else run.data.at_signal)
	row.leave = run.control().passing.has(event.place.signal_id)
