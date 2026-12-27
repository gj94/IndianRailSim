extends "res://disruptions/kind.gd"
## A signal post loses its power: every signal it works around its station goes out and its
## points no longer move from the panel. Men go out and wind the points over by hand, and
## the station lets one train move at a time: leave to pass the signal without a light, once
## the points lie for it. The player's answers set the order; without any it is first come first served,
## but nobody waits for a train that cannot go yet. Then the generator runs and all is well.
##
## Indian practice: with the interlocking out, points are cranked by hand, clamped and padlocked,
## and each movement gets a written authority. Assumed: one gang, and the times below.
const Places := preload("res://disruptions/places.gd")
const Working := preload("res://disruptions/signal_working.gd")
const MOST_SIGNALS := 14          # a bigger yard could not be worked by hand by one gang
const WALK := 45.0                # seconds to the first points
const WIND := 50.0                # and for each pair wound over and clamped
const SETTLE := 40.0              # to look over points that lie right already
const LOOK_EVERY := 3.0
const TURN_LIMIT := 900.0         # a movement that hangs does not keep the others for longer

func id() -> String: return "post_dark"
func title() -> String: return "Signal post without power"
func weight(_w: RailWorld) -> float: return .7

func pick(w: RailWorld, ctx: Dictionary) -> Dictionary:
	var tried := {}
	var ahead := Places.track_ahead(w, ctx, 2500.0, 12000.0)
	while not ahead.is_empty():
		var st := Places.station(w, ahead.pop_at(ctx.rng.randi_range(0, ahead.size() - 1)).edge)
		if st.is_empty() or tried.has(st.code): continue
		tried[st.code] = true
		var post := worked_from(w, st)
		if post.signals.size() < 2 or post.points.is_empty() or post.signals.size() > MOST_SIGNALS: continue
		return {station = st.code, name = st.name, signals = post.signals, points = post.points, edges = Array(st.platform_tracks).duplicate()}
	return {}

## The signals and points of the post of one station: {signals, points}: the signals on its roads, the
## home signals that lead into them, and an advance starter beyond.
static func worked_from(w: RailWorld, st: Dictionary) -> Dictionary:
	var signals := []
	for road: String in st.platform_tracks:
		for dir in [1, -1]:
			for sid: String in w._signals_on.get(w._key(road, dir), []):
				if not w.is_automatic(sid) and sid not in signals: signals.append(sid)
			# Outwards from the road's end to the first signal that leads in.
			var open := [{edge = road, dir = -dir}]
			var seen := {road: true}
			while not open.is_empty() and seen.size() < 60:
				var at: Dictionary = open.pop_front()
				for way: Dictionary in Places.exits(w, at.edge, at.dir):
					if seen.has(way.edge) or way.edge in st.platform_tracks: continue
					seen[way.edge] = true
					var inward: Array = w._signals_on.get(w._key(way.edge, -way.dir), [])
					if inward.is_empty():
						if Places.station(w, way.edge).is_empty(): open.append(way)
						continue
					for sid: String in inward:
						if w.is_automatic(sid) or sid in signals: continue
						if w.route_options(sid).any(func(o): return o.edges.any(func(e): return e.edge in st.platform_tracks)): signals.append(sid)
	for sid: String in signals.duplicate():
		for option in w.route_options(sid):
			var on: String = option.destination
			if not w.signals.has(on) or w.is_automatic(on) or on in signals: continue
			if not Places.station(w, w.signals[on].edge).is_empty(): continue
			if w.route_options(on).any(func(o): return o.edges.any(func(e): return not Places.station(w, e.edge).is_empty())): continue
			signals.append(on)
	signals.sort()
	var points := []
	for sid: String in signals:
		for option in w.route_options(sid):
			for e in option.edges:
				if not str(e.switch).is_empty() and e.switch not in points: points.append(e.switch)
	points.sort()
	return {signals = signals, points = points}

func minutes(rng: RandomNumberGenerator) -> float: return rng.randf_range(15.0, 30.0)

func begin(run) -> void:
	for sid in run.place.signals: run.hold_signal(sid, "the signal post at %s has no power" % run.place.name)
	_clamp(run)
	run.stage = "the points are worked by hand"
	run.data.turn = {}
	run.data.look = 0.0
	run.tell(["desk"], "The signal post at %s has lost its power: %d signals are out and the points must be wound by hand. One train moves at a time, in the order you give them leave. The generator should run in about %s." % [run.place.name, run.place.signals.size(), Working.minutes_words(run.ends_at() - run.now())])
	run.tell(["passengers"], "Trains wait longer at %s: the signals there have no power, and each train is let through by hand." % run.place.name)

func _clamp(run) -> void:
	for node in run.place.points: run.stick_points(node, "no power at %s, they are clamped and wound by hand" % run.place.name, true)

func tick(run) -> void:
	var w: RailWorld = run.world()
	Working.follow(run, run.place.signals, func(s, t): return "The signals at %s are out: the post has no power. Stop before signal %s, and wait there for leave to pass. The points are wound by hand, one train at a time." % [run.place.name, s] \
		if Working.first_time(run, "post", t.id) else "Signal %s is out too. Stop before it, and wait there for leave to go on." % s)
	var kept := Working.queue(run, func(r): return 30.0 if Working.sort(w, r.signal_id) == "starter" else 60.0)
	var turn: Dictionary = run.data.turn
	if not turn.is_empty():
		_go_on(run, w, turn, kept)
		if not run.data.turn.is_empty(): return
	if run.now() < run.data.look or kept.is_empty(): return
	run.data.look = run.now() + LOOK_EVERY
	for r: Dictionary in kept:
		var road := Working.road_for(run, r, run.place.points)
		if road.is_empty(): continue
		run.data.turn = {train = r.train, signal_id = r.signal_id, step = "winding", wound = road.wind, began = run.now(),
			until = run.now() + (SETTLE if road.wind.is_empty() else WALK + WIND * road.wind.size())}
		run.stage = "the points are looked over for %s" % r.train if road.wind.is_empty() else "%d sets of points are wound over for %s" % [road.wind.size(), r.train]
		run.tell(["desk", "driver"], "%s is next at %s, past signal %s: %s, about %s." % [r.train, run.place.name, r.signal_id, "its points lie right and are looked over" if road.wind.is_empty() else "%s of points wound over by hand for it" % ("one set" if road.wind.size() == 1 else "%d sets" % road.wind.size()), Working.minutes_words(run.data.turn.until - run.now())], r.train, "info")
		return

func _go_on(run, w: RailWorld, turn: Dictionary, kept: Array) -> void:
	var t: Train = w.trains.get(turn.train)
	var waiting := kept.filter(func(r): return r.train == turn.train and r.signal_id == turn.signal_id)
	if t == null or t.lifecycle != "active" or run.now() - turn.began > TURN_LIMIT: return _over(run)
	match turn.step:
		"winding":
			if waiting.is_empty(): return _over(run) # it no longer asks
			if run.now() < turn.until: return
			var road := Working.road_for(run, waiting[0], run.place.points)
			if road.is_empty():
				# Another movement (one that had its road before) is in the way for now.
				if run.now() - turn.until > 60.0: _over(run)
				return
			var more: Array = road.wind.filter(func(node): return node not in turn.wound)
			if not more.is_empty(): # the dispatcher has thought better of it: another road
				turn.wound = turn.wound + more
				turn.until = run.now() + WIND * more.size()
				return
			# Free to move for this one road: every other signal of the post is held.
			run.lift("points")
			turn.step = "leave"
			turn.until = run.now() + 20.0
		"leave":
			if waiting.is_empty(): return _over(run)
			if Working.let_past(run, waiting[0]):
				_clamp(run)
				turn.step = "moving"
				run.stage = "%s is let through" % turn.train
			elif run.now() > turn.until: # not possible after all: to the back of the queue
				waiting[0].data.since = run.now()
				_over(run)
		"moving":
			var sig: Dictionary = w.signals[turn.signal_id]
			var gone: bool = w.next_signal(t).get("id", "") != turn.signal_id
			# Its tail is over the points; or it has come to a stand further on (at the platform).
			if gone and (sig.owner != t.id or not sig.route.any(func(e): return not str(e.switch).is_empty()) or t.speed < .05): _over(run)

func _over(run) -> void:
	_clamp(run)
	run.data.turn = {}
	run.stage = "the points are worked by hand"

func can_end(run) -> bool: return Working.met(run) or run.now() >= run.ends_at() + Working.MEET

func end(run) -> void:
	Working.allow_all(run)
	run.tell(["desk"], "The signal post at %s has its power back: signals and points work again." % run.place.name, "", "clear")
	for row in Working.coming(run, run.place.signals):
		run.tell(["driver"], "The signals at %s work again: go by what they show." % run.place.name, row.train.id, "clear")
