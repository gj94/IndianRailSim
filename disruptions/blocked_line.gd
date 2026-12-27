extends "res://disruptions/chaos_kind.gd"
## One track of a double line is blocked for a while, and clear again: what the chaos kinds track work, rockfall
## and tree share (docs/chaos-core.md). Nothing is let in: trains wait at the station before, or at the
## signal before it when they are past that; the other track works as usual. Then, for some kinds, trains go over
## the place slowly. All of it is over within Chaos.CAP.
##
## A kind says its lengths, its words and its rows; everything else is here. run.data: since (when the stage
## began), opens (clock), guards (the signals a train is stopped at before it).
const Lineside := preload("res://disruptions/lineside.gd")
const SlowOrders := preload("res://disruptions/slow_orders.gd")
const Fracture := preload("res://disruptions/kinds/rail_fracture.gd")
const Frames := preload("res://sim/line_frames.gd")
const LocalWeather := preload("res://disruptions/local_weather.gd")
const KMH := 20.0
## It stays shut this long at the most, also when the player's own train is still on its way (minutes),
const SHUT_MOST := 20.0
## and not less than this, however long he has waited.
const SHUT_LEAST := 6.0
const FLAG := 90.0           # metres before the place at which a man stands with a flag

func shut_minutes() -> Array: return [8.0, 18.0]
## [0, 0]: line speed as soon as it is open.
func slow_minutes() -> Array: return [6.0, 12.0]
func metres(rng: RandomNumberGenerator) -> float: return rng.randf_range(60.0, 120.0)
## Whether this very place, `s` metres along the edge, suits the kind: not on a bridge or in a tunnel.
func suits(w: RailWorld, edge: String, s: float, _how: Dictionary) -> bool: return Lineside.on_structure(w, edge, s, 80.0).is_empty()

# --- the place --------------------------------------------------------------------------

func site(w: RailWorld, leg: Dictionary, rng: RandomNumberGenerator, how: Dictionary) -> Dictionary:
	var e: Dictionary = w.graph.edges[leg.edge]
	if e.allowed_dir == 0 or e.length <= 250.0: return {}
	var fit := closable(w, leg.edge)
	if fit.is_empty(): return {}
	var s := 0.0
	for _try in 4:
		s = e.length * rng.randf_range(.3, .7)
		if suits(w, leg.edge, s, how): break
		s = -1.0
	if s < 0.0: return {}
	var tracks := Lineside.tracks_beside(w, leg.edge, s)
	var side: int = preload("res://disruptions/chaos.gd").side_of(w, leg.edge, tracks)
	var like: Dictionary = how.get("like", {})
	var shut := shut_minutes(); var slow := slow_minutes()
	var place := {edge = leg.edge, s = s, dir = int(leg.dir), metres = metres(rng), side = side if side != 0 else (1 if rng.randf() < .5 else -1), seed = rng.randi(),
		held_at = fit.held_at, where = fit.where, towards = fit.towards}
	if like.is_empty():
		# What must be over soon takes the shorter half of its lengths.
		var most: float = how.get("most", 30.0)
		place.shut = rng.randf_range(shut[0], shut[1]); place.slow = rng.randf_range(slow[0], slow[1])
		if place.shut + place.slow > most:
			place.slow = clampf(most - shut[0], minf(slow[0], most * .3), slow[1]) if slow[1] > 0.0 else 0.0
			place.shut = maxf(5.0, most - place.slow)
	else: place.shut = like.shut; place.slow = like.slow
	place.minutes = place.shut + place.slow
	place.lasts = place.shut
	return place

## Where trains wait when this track is shut (rail_fracture.gd place_at), or {}: worked out once for each piece, from the
## layout alone.
static func closable(w: RailWorld, edge: String) -> Dictionary:
	if not w.graph.has_meta("chaos_closable"): w.graph.set_meta("chaos_closable", {})
	var known: Dictionary = w.graph.get_meta("chaos_closable")
	if not known.has(edge): known[edge] = Fracture.place_at(w, edge)
	return known[edge]

## The signals a train can come to this piece of track from.
static func guards(w: RailWorld, edge: String) -> Array:
	return w.dispatcher()._planner.road_signals(w, edge).filter(func(sid): return w.route_options(sid).any(func(o): return o.edges.any(func(e): return e.edge == edge)))

func hinders(w: RailWorld, place: Dictionary) -> String:
	if w.occupancy().has(place.edge): return "a train is on it"
	for sid: String in guards(w, place.edge):
		var sig: Dictionary = w.signals[sid]
		if not sig.route.is_empty() and sig.route.any(func(e): return e.edge == place.edge):
			if not str(sig.owner).is_empty(): return "a train is running to it"
			if w._approach_locked(sid) or (w.cab != null and w.active_trains().any(func(t): return w.cab.too_near(w, t, sid))): return "a train could not stop before it any more"
	# The queue needs a road at the station before.
	var st := Frames.by_code(w, place.held_at)
	var occupied := w.occupancy()
	if not st.platform_tracks.any(func(r): return not occupied.has(r) and w.graph.allows(r, place.dir) and w.route_holder(r).is_empty()): return "no road is free at %s" % st.name
	return ""

# --- its course -----------------------------------------------------------------------------

func minutes(rng: RandomNumberGenerator) -> float: return rng.randf_range(shut_minutes()[0] + slow_minutes()[0], minf(Chaos.CAP, shut_minutes()[1] + slow_minutes()[1]))
## When a train may go again: what everybody who waits wants to know.
func expected(run) -> float: return maxf(run.data.get("opens", run.now()), run.now()) if run.stage == "shut" else maxf(run.ends_at(), run.now())

## Words, for the kind to say: why trains wait (the end of a sentence), what the desk is told at the start, when it opens
## and at the end; what those waiting are told.
func why() -> String: return "the line is blocked"
func said_shut(_run) -> String: return ""
func said_open(_run) -> String: return ""
func said_over(_run) -> String: return ""
func waits_for(run) -> String: return "We are waiting: %s. We go on as soon as it is clear." % why()

static func held_name(run) -> String: return str(Frames.by_code(run.world(), run.place.held_at).name)
static func about(seconds: float) -> String: return "about %d minutes" % maxi(1, roundi(seconds / 60.0))

func begin(run) -> void:
	var p: Dictionary = run.place
	var d: Dictionary = run.data
	run.stage = "shut"
	d.since = run.now()
	d.opens = run.now() + float(p.shut) * 60.0
	d.first = d.opens
	d.guards = guards(run.world(), p.edge)
	run.end_in(minf(Chaos.CAP, float(p.shut) + float(p.slow)))
	run.block(p.edge, why())
	run.close([p.edge], why())
	run.tell(["desk"], said_shut(run))
	run.tell(["passengers"], "Trains towards %s are held because %s. They go on in %s." % [p.towards, why(), about(d.opens - run.now())])

func tick(run) -> void:
	var d: Dictionary = run.data
	if run.stage == "shut":
		# Soon the player's own train is there: it is to meet it, so it may take a little longer, once. When he is held the time that was
		# said stays, or comes nearer, once, so that he does not wait too long.
		if run.now() >= d.opens:
			var later := Chaos.longer(run, 240.0, run.state.began + SHUT_MOST * 60.0)
			if later > 0.0: _opens_at(run, later, "takes a little longer")
		var enough := Chaos.enough(run)
		if enough > 0.0 and maxf(enough, run.state.began + SHUT_LEAST * 60.0) < d.opens - 30.0: _opens_at(run, maxf(enough, run.state.began + SHUT_LEAST * 60.0), "goes faster than was thought")
		if run.now() >= d.opens: open(run)
	elif run.now() >= run.ends_at():
		var later := Chaos.longer(run, 480.0, run.state.began + Chaos.CAP * 60.0)
		if later > 0.0: run.state.ends = later

func _opens_at(run, clock: float, how: String) -> void:
	run.data.opens = clock
	run.state.ends = minf(run.state.began + Chaos.CAP * 60.0, clock + float(run.place.slow) * 60.0)
	run.tell(["desk"], "The work %s %s: trains towards %s go on at about %s." % [run.place.where, how, run.place.towards, Chaos.time(clock)])
	run.tell(["passengers"], "Trains towards %s go on at about %s." % [run.place.towards, Chaos.time(clock)], "", "info")

func open(run) -> void:
	run.lift("shut"); run.lift("closed")
	if float(run.place.slow) <= 0.0 and not run.data.get("early", false):
		run.finish()
		return
	run.stage = "slow"
	run.data.since = run.now()
	run.end_in(minf(maxf(float(run.place.slow), slow_minutes()[0]), Chaos.CAP - run.lasted() / 60.0))
	run.limit_speed([run.place.edge], KMH)
	run.tell(["desk"], said_open(run), "", "info")
	run.tell(["passengers"], "Trains towards %s are running again, slowly at first." % run.place.towards, "", "info")

## A train has stood for long enough (chaos.gd STOOD): the line opens, or runs at line speed when it was open.
func open_early(run) -> void:
	if run.stage == "shut": open(run)
	else: run.finish()

func can_end(run) -> bool: return run.stage == "slow"

func end(run) -> void:
	run.tell(["desk"], said_over(run), "", "clear")
	run.tell(["passengers"], "Trains towards %s run normally again." % run.place.towards, "", "clear")

# --- what is to be seen ------------------------------------------------------------------------

func sight(w: RailWorld, run, event: Dictionary, row: Dictionary) -> void:
	if run == null: return
	row.stage = run.stage
	row.since = run.data.since
	row.until = run.data.opens if run.stage == "shut" else run.ends_at()
	row.flags = flags(w, event.place, row, "red" if run.stage == "shut" else "green")
	row.boards = boards(run.control().chaos, w, event, [event.place.edge], KMH) if slow_minutes()[1] > 0.0 else []

func ready(chaos, w: RailWorld, event: Dictionary) -> void:
	if slow_minutes()[1] > 0.0: boards(chaos, w, event, [event.place.edge], KMH)

## How much of what lies on the track is gone, 0 to 1: by the time it was thought to take.
static func cleared(run) -> float:
	return clampf(run.lasted() / maxf(1.0, float(run.place.shut) * 60.0), 0.0, 1.0) if run != null and run.stage == "shut" else 1.0

## A man with a flag before the place, one for each way trains run on each track of it.
static func flags(w: RailWorld, place: Dictionary, row: Dictionary, shows: String) -> Array:
	var found := []
	var tracks: Dictionary = place.get("tracks", {place.edge: place.s})
	for edge: String in tracks:
		for dir: int in [1, -1]:
			if not w.graph.allows(edge, dir) or (place.dir != 0 and dir != place.dir): continue
			var s: float = tracks[edge] - dir * (row.metres * .5 + FLAG)
			found.append({edge = edge, s = clampf(s, 2.0, w.graph.edges[edge].length - 2.0), dir = dir, shows = shows})
	return found

## The boards of a speed limit for a while, worked out once: caution 1 200 m before, the speed, and the end.
static func boards(chaos, w: RailWorld, event: Dictionary, edges: Array, kmh: float) -> Array:
	var kept: Dictionary = chaos.kept(event) if chaos != null else {}
	var name := "boards %d" % roundi(kmh)
	if not kept.has(name):
		kept[name] = SlowOrders.boards(w, edges, kmh).map(func(b): return {edge = b.edge, s = b.s, dir = b.dir, board = "end" if b.kind == "termination" else b.kind, kmh = roundi(kmh)})
	return kept[name].duplicate(true)
