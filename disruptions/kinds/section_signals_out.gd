extends "res://disruptions/kind.gd"
## The automatic signals on a stretch of line between two stations all go out. Nothing
## there shows a driver the train in front any more, so one train at a time is let in: it
## waits at the first signal without a light, gets leave for the whole stretch at once, and runs to
## the first signal that works at 25 km/h without stopping at the others. The next follows
## when it is out. On a single line the signals of both directions are out.
##
## Indian practice: with the automatic signals of a section failed for long, a train is
## given a written authority for the whole of it and runs at 25 km/h at most. Assumed: that it
## is given at the first failed signal, and that one train at a time is let in.
const Places := preload("res://disruptions/places.gd")
const Working := preload("res://disruptions/signal_working.gd")
const SPEED := 25.0
const LEAST := 2                  # signals in a row
const MOST := 5
const LONGEST := 5000.0           # metres

func id() -> String: return "section_signals_out"
func title() -> String: return "Signals out between stations"
func weight(_w: RailWorld) -> float: return .8

func pick(w: RailWorld, ctx: Dictionary) -> Dictionary:
	var signals := Places.signals_ahead(w, ctx, 2000.0, 12000.0, "automatic")
	while not signals.is_empty():
		var first: String = signals.pop_at(ctx.rng.randi_range(0, signals.size() - 1)).signal_id
		var way := stretch(w, first)
		if way.signals.size() < LEAST: continue
		var ways := [way]
		if w.single_line_sections.has(w.signals[first].edge):
			var back := _against(w, way)
			if not back.is_empty(): ways.append(back)
		var edges := []
		for one in ways:
			for edge in one.edges:
				if edge not in edges: edges.append(edge)
		return {ways = ways, edges = edges, where = Places.words(w, w.signals[first].edge)}
	return {}

## The automatic signals from `first` on, one after the other, the blocks beyond them and
## how far it is from the first to the first one that works: {signals, edges, metres, next}.
static func stretch(w: RailWorld, first: String) -> Dictionary:
	var way := {signals = [], edges = [], metres = 0.0, next = first}
	while way.signals.size() < MOST and w.is_automatic(way.next):
		var options := w.route_options(way.next)
		if options.size() != 1 or not w.signals.has(options[0].destination): break
		var sig: Dictionary = w.signals[way.next]
		var beyond: Dictionary = w.signals[options[0].destination]
		if options[0].edges.any(func(e): return not str(e.switch).is_empty()) or beyond.id in way.signals: break
		var gone := absf(w.graph.exit_s(sig.edge, sig.dir) - sig.s)
		for e in options[0].edges: gone += w.graph.edges[e.edge].length
		gone -= absf(w.graph.exit_s(beyond.edge, beyond.dir) - beyond.s)
		if way.signals.size() >= LEAST and way.metres + gone > LONGEST: break
		way.signals.append(sig.id)
		way.edges.append_array(options[0].edges.map(func(e): return e.edge))
		way.metres += gone
		way.next = beyond.id
	return way

## The signals the other way on the same single track: {} when there are none.
static func _against(w: RailWorld, way: Dictionary) -> Dictionary:
	for i in range(way.signals.size() - 1, -1, -1):
		var over: Array = w.route_options(way.signals[i])[0].edges
		for k in range(over.size() - 1, -1, -1):
			for sid: String in w._signals_on.get(w._key(over[k].edge, -over[k].dir), []):
				if not w.is_automatic(sid): continue
				var back := stretch(w, sid)
				# Only what lies on the same stretch.
				while not back.signals.is_empty() and w.signals[back.signals[-1]].edge not in way.edges: back = _shorter(w, back)
				return back if not back.signals.is_empty() else {}
	return {}

static func _shorter(w: RailWorld, way: Dictionary) -> Dictionary:
	var kept: Array = way.signals.slice(0, -1)
	var result := {signals = [], edges = [], metres = 0.0, next = way.signals[-1]}
	if kept.is_empty(): return result
	result.signals = kept
	for sid in kept:
		var sig: Dictionary = w.signals[sid]
		var option: Dictionary = w.route_options(sid)[0]
		var beyond: Dictionary = w.signals[option.destination]
		result.metres += absf(w.graph.exit_s(sig.edge, sig.dir) - sig.s) - absf(w.graph.exit_s(beyond.edge, beyond.dir) - beyond.s)
		for e in option.edges:
			result.metres += w.graph.edges[e.edge].length
			result.edges.append(e.edge)
	return result

func minutes(rng: RandomNumberGenerator) -> float: return rng.randf_range(15.0, 30.0)

func begin(run) -> void:
	var w: RailWorld = run.world()
	var count := 0
	for way in run.place.ways:
		for sid in way.signals: run.hold_signal(sid, "the signals here are out")
		count += way.signals.size()
	run.stage = "one train at a time is let through"
	run.data.inside = {}
	run.tell(["desk"], "%d automatic signals %s are out: a cable has failed. One train at a time passes the stretch, %s long, at %d km/h; the next waits at the first signal without a light until it is through. Electricians are on their way." % [count, run.place.where, Working._metres(run.place.ways[0].metres), roundi(SPEED)])
	run.tell(["passengers"], "Trains %s are running late: the signals there have failed, and trains can only follow each other slowly." % run.place.where)

func _signals(run) -> Array:
	var all := []
	for way in run.place.ways: all.append_array(way.signals)
	return all

func tick(run) -> void:
	var w: RailWorld = run.world()
	var control = run.control()
	Working.follow(run, _signals(run), func(s, _t): return "The signals %s are out. Stop before %s, the first without a light. You will get leave for the whole stretch there." % [run.place.where, s])
	var kept := Working.queue(run, func(_r): return 120.0 if Working.dark_hours(w) else 60.0, true)
	var occupied := w.occupancy()
	for way in run.place.ways:
		# The leave holds for all the signals of the stretch, and to its end.
		for id: String in run.data.inside.keys():
			var t := run.train(id) as Train
			var on: Dictionary = run.data.inside[id]
			if on.way != way.signals[0]: continue
			if t == null or t.lifecycle != "active" or t.odometer >= on.until:
				run.data.inside.erase(id)
				continue
			# (Only from the next one on: behind the train they are for the one after it.)
			var next: int = way.signals.find(w.next_signal(t).get("id", ""))
			if next >= 0: Working.set_on(run, id, way.signals.slice(next))
		# A train that has just been let past its first signal.
		for i in way.signals.size():
			var id: String = control.passing.get(way.signals[i], "")
			if id.is_empty() or run.data.inside.has(id): continue
			var t := run.train(id) as Train
			var metres := _left(w, way, i)
			var ahead := w.next_signal(t)
			var until: float = t.odometer + metres + (ahead.distance if ahead.get("id", "") == way.signals[i] else 0.0) - 50.0
			run.data.inside[id] = {way = way.signals[0], until = until}
			control.caution[id] = {signal_id = way.signals[i], speed = SPEED / 3.6, until = until}
			run.tell(["driver"], "Leave to pass %s and the signals beyond it, all without a light, as far as %s: %s at %d km/h at most, ready to stop. Do not stop at the signals between." % [way.signals[i], way.next, Working._metres(metres), roundi(SPEED)], id, "info")
	for request in kept:
		if _room(run, request, occupied): Working.let_past(run, request)

## Metres from signal number `i` of a stretch to its end.
static func _left(w: RailWorld, way: Dictionary, i: int) -> float:
	var rest := way
	if i > 0: rest = _shorter(w, {signals = way.signals.slice(i) + [way.next]})
	return rest.metres

## No other train between this one's signal and the end of the stretch.
static func _room(run, request: Dictionary, occupied: Dictionary) -> bool:
	var w: RailWorld = run.world()
	for way in run.place.ways:
		var i: int = way.signals.find(request.signal_id)
		if i < 0: continue
		for sid in way.signals.slice(i):
			for e in w.route_options(sid)[0].edges:
				if occupied.has(e.edge) and occupied[e.edge] != request.train: return false
	return true

func can_end(run) -> bool: return Working.met(run) or run.now() >= run.ends_at() + Working.MEET

func end(run) -> void:
	Working.allow_all(run)
	# Whoever is inside is by the next signal again, which now shows him what is ahead.
	for id: String in run.data.inside:
		var c: Dictionary = run.control().caution.get(id, {})
		if c.is_empty(): continue
		var ahead: Dictionary = run.world().next_signal(run.train(id))
		if not ahead.is_empty(): c.until = minf(c.until, run.train(id).odometer + maxf(0.0, ahead.distance - 50.0))
	run.tell(["desk"], "The signals %s have their lights again." % run.place.where, "", "clear")
	for row in Working.coming(run, _signals(run)):
		run.tell(["driver"], "The signals %s have their lights again: go by what they show." % run.place.where, row.train.id, "clear")
