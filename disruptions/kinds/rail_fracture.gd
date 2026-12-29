extends "res://disruptions/kind.gd"
## The keyman has found what may be a cracked rail on one line of a double line. Nothing runs
## over it until the trackmen have looked; trains that way are kept at the station before,
## behind each other on their own side, and the other line works as usual. Then, clamped, the
## rail carries trains slowly, and those held go one after another. For the new rail the
## trackmen need the line once more: the desk is asked when to give it, best once
## the queue is gone. After that, a few trains more go slowly, and it is over.
##
## Trains are not sent the wrong way over the other line: plain line is signalled one way
## only here (TrackGraph.allowed_dir), and no interlocking would let them.
## Never on a single line, nor where trains would wait on the roads of a crossing station: a
## queue there would hold the other way too.
const Places := preload("res://disruptions/places.gd")
const Roads := preload("res://disruptions/roads.gd")
const CLAMPED_KMH := 20.0
const NEW_RAIL_KMH := 30.0
const LONGEST_BATCH := 1500.0

func id() -> String: return "rail_fracture"
func title() -> String: return "Cracked rail"
func weight(_w: RailWorld) -> float: return .7

func pick(w: RailWorld, ctx: Dictionary) -> Dictionary:
	var tracks := Places.track_ahead(w, ctx, 3000.0, 20000.0).filter(func(a): return w.graph.edges[a.edge].allowed_dir != 0 and Places.station(w, a.edge).is_empty() and w.graph.edges[a.edge].length > 250.0)
	# Most often where many trains are booked from the station before.
	var fair := []
	while not tracks.is_empty() and fair.size() < 3:
		var ahead: Dictionary = tracks.pop_at(ctx.rng.randi_range(0, tracks.size() - 1))
		var place := place_at(w, ahead.edge)
		if place.is_empty(): continue
		fair.append([.1 + pow(Roads.calls_booked(w, 3000.0, func(stop): return stop.direction == ahead.dir and preload("res://sim/line_frames.gd").call_code(stop) == place.held_at), 2), place])
	return Roads.drawn(fair, ctx.rng) if not fair.is_empty() else {}

## {} when trains could not wait there out of the way of others.
static func place_at(w: RailWorld, edge: String) -> Dictionary:
	var kept_at := held_at(w, edge)
	if kept_at.size() != 1: return {}
	var st: Dictionary = preload("res://sim/line_frames.gd").by_code(w, kept_at[0])
	var planner = w.dispatcher()._planner
	if st.platform_tracks.size() < 2 or not w.single_line_sections.is_empty() and not planner._adjacent_sections(w, st).is_empty(): return {}
	var to: String = Roads.towards(w, st.code, edge, w.graph.edges[edge].allowed_dir)
	return {edge = edge, held_at = st.code, where = Places.words(w, edge), towards = to if not to.is_empty() else "the next station"}

## The stations whose starters let trains out towards this edge: looking back over automatic
## signals ("": a signal out on the line does).
static func held_at(w: RailWorld, edge: String) -> Array:
	var open := [edge]
	var seen := {}
	var found := {}
	while not open.is_empty() and seen.size() < 64:
		var at: String = open.pop_back()
		for sid: String in w.dispatcher()._planner.road_signals(w, at):
			if seen.has(sid) or not w.route_options(sid).any(func(o): return o.edges.any(func(e): return e.edge == at)): continue
			seen[sid] = true
			if w.is_automatic(sid): open.append(w.signals[sid].edge)
			else: found[Places.station(w, w.signals[sid].edge).get("code", "")] = true
	return found.keys() if not found.has("") else []

func minutes(rng: RandomNumberGenerator) -> float: return rng.randf_range(50.0, 70.0)

func begin(run) -> void:
	run.stage = "nothing passes"
	run.data.next = run.now() + 540.0 + 360.0 * run.chance()
	run.data.false_alarm = run.chance() < .2
	_shut(run, "the rail may be cracked")
	run.tell(["desk"], "The keyman reports what may be a cracked rail %s, on the line towards %s. Nothing runs over it until the trackmen have looked, in about %d minutes. Trains towards %s are held at %s or before; the line the other way works as usual." % [run.place.where, run.place.towards, roundi((run.data.next - run.now()) / 60.0), run.place.towards, _held(run)])
	run.tell(["passengers"], "Trains towards %s are held because a rail has to be looked at. They go on in about a quarter of an hour." % run.place.towards)

static func _held(run) -> String: return str(preload("res://sim/line_frames.gd").by_code(run.world(), run.place.held_at).name)

func _shut(run, why: String) -> void:
	run.block(run.place.edge, why)
	run.close([run.place.edge], why)

func _open(run, kmh: float) -> void:
	run.lift("shut"); run.lift("closed")
	run.limit_speed([run.place.edge], kmh)

func tick(run) -> void:
	var now: float = run.now()
	var lasted: float = now - run.data.get("since", now)
	match run.stage:
		"nothing passes":
			if now < run.data.next: return
			if run.data.false_alarm:
				run.finish()
				return
			_next(run, "trains pass slowly")
			_open(run, CLAMPED_KMH)
			run.tell(["desk"], "The rail %s is cracked. The trackmen have clamped it: trains towards %s may go one after another, at %d km/h over it. For the new rail they will need the line once more, for about ten minutes." % [run.place.where, run.place.towards, roundi(CLAMPED_KMH)], "", "info")
			run.tell(["passengers"], "Trains towards %s are running again, slowly at first." % run.place.towards, "", "info")
		"trains pass slowly":
			if now < run.data.get("again", 0.0) or lasted < 300.0 or int(now) % 5 != 0: return
			if lasted < LONGEST_BATCH and _any_coming(run): return
			run.data.again = now + 60.0
			run.ask("work", "", "The trackmen are ready to put in the new rail %s. May they have the line towards %s for about ten minutes?" % [run.place.where, run.place.towards], 45.0)
		"new rail":
			# The work begins when the last train is off it.
			if run.data.next < 0.0:
				if run.world().occupancy().has(run.place.edge) or not run.world().route_holder(run.place.edge).is_empty(): return
				run.data.next = now + 480.0 + 180.0 * run.chance()
			if now < run.data.next: return
			_next(run, "last trains slowly")
			_open(run, NEW_RAIL_KMH)
			run.end_in(12.0)
			run.tell(["desk"], "The new rail %s is in. Trains towards %s run again, at %d km/h over it for the first ones." % [run.place.where, run.place.towards, roundi(NEW_RAIL_KMH)], "", "info")

func _next(run, stage: String) -> void:
	run.stage = stage
	run.data.since = run.now()

## Whether a train is on the way to it from the station before, or stands ready to come.
func _any_coming(run) -> bool:
	var w: RailWorld = run.world()
	var control = run.control()
	for t: Train in w.active_trains():
		if t.path.any(func(seg): return seg.edge == run.place.edge): return true
		var ahead := w.next_signal(t)
		if ahead.is_empty(): continue
		for option: Dictionary in w.route_options(ahead.id):
			if not (option.edges + control._beyond(option.destination)).any(func(e): return e.edge == run.place.edge): continue
			if not w.is_automatic(ahead.id) and (t.timetable == null or not Roads.leads_to(w, option, t.timetable.stop_ahead())): continue
			if t.timetable != null and t.timetable.at_stop and t.timetable.release_time() > w.clock_seconds() + 60.0: continue
			return true
	return false

func answered(run, request: Dictionary) -> void:
	if run.stage != "trains pass slowly": return
	if request.answer != "given":
		run.data.again = run.now() + 300.0
		return
	_next(run, "new rail")
	run.data.next = -1.0
	_shut(run, "a new rail is being put in")
	run.tell(["desk"], "The trackmen have the line %s. Trains towards %s are held at %s or before, for about ten minutes." % [run.place.where, run.place.towards, _held(run)])
	run.tell(["passengers"], "Trains towards %s are held again for about ten minutes, while a new rail is put in." % run.place.towards)

func can_end(run) -> bool: return run.stage == "last trains slowly"

func end(run) -> void:
	if run.data.false_alarm: run.tell(["desk"], "The trackmen have looked at the rail %s: a mark, no crack. Trains towards %s run as usual again." % [run.place.where, run.place.towards], "", "clear")
	else: run.tell(["desk"], "The line %s is sound again. Trains towards %s run at full speed." % [run.place.where, run.place.towards], "", "clear")
	run.tell(["passengers"], "Trains towards %s run normally again." % run.place.towards, "", "clear")
