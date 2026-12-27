extends "res://disruptions/kinds/points_stuck.gd"
## Points on the player's way stay as they lie (points_stuck.gd), and lie against him: the road he is booked on cannot be reached, or
## not be left. So he gets another platform, or waits while they are wound over, or goes at 15 km/h over points clamped by hand; one of
## them always (docs/chaos-core.md). All of it is over within Chaos.CAP, also in the middle of the winding: the points move only at the
## end of that, when no road is set over them and no train is near, so there is nothing to be undone.
##
## Not at a station with a single line at it: trains that wait for a crossing there need every road.
const Chaos := preload("res://disruptions/chaos.gd")
const Lineside := preload("res://disruptions/lineside.gd")
const Reversal := preload("res://sim/reversal.gd")
const Frames := preload("res://sim/line_frames.gd")
## Only the trials set it (tools/chaos_run.gd --single-too): whether it would be safe where single lines meet.
static var single_too := false
const GONE_BY := 28.0 * 60.0
const SEEN := {"stuck": "stuck", "worked by hand": "by_hand", "being wound over": "winding"}

func id() -> String: return "chaos_points"
func title() -> String: return "Points stuck"
func what() -> String: return "points"
func weight(_w: RailWorld) -> float: return 0.0
func odds(_w: RailWorld, _how: Dictionary) -> float: return .9
func longest() -> float: return Chaos.CAP * 60.0
func minutes(rng: RandomNumberGenerator) -> float: return rng.randf_range(15.0, 27.0)
func walk(run) -> float: return 180.0 + 120.0 * run.chance()

## By name, with no service it is meant for (the lock-up tool): any points that will do for points_stuck, by this one's rules.
func pick(w: RailWorld, ctx: Dictionary) -> Dictionary:
	for _try in 6:
		var place := super(w, ctx)
		if place.is_empty() or not _roomy(w, place.station): continue
		return _place(w, place, w.graph.switches[place.points].reversed, ctx.rng, minutes(ctx.rng))
	return {}

# --- the place --------------------------------------------------------------------------

## The pieces of the way it may be put at: those that are run to their end, with points there.
func on(w: RailWorld, leg: Dictionary) -> bool:
	return absf(leg.from + leg.dir * leg.length - w.graph.exit_s(leg.edge, leg.dir)) < 1.0 and w.graph.switches.has(_node(w, leg))

static func _node(w: RailWorld, leg: Dictionary) -> String: return w.graph.edges[leg.edge].b if leg.dir > 0 else w.graph.edges[leg.edge].a

func site(w: RailWorld, leg: Dictionary, rng: RandomNumberGenerator, how: Dictionary) -> Dictionary:
	var t: Train = w.trains.get(how.get("train", ""))
	if t == null or t.timetable == null: return {}
	var node := _node(w, leg)
	var known := _known(w, node)
	if known.is_empty(): return {}
	for call: int in [leg.call, leg.call - 1]:
		if call < 1 or call >= t.timetable.stops.size() - 1: continue # (not where it begins or ends)
		if Places.station(w, t.timetable.stops[call].block).get("code", "") != known.station: continue
		for lie: bool in [false, true]:
			if not _stays(w, node, lie) or not _cuts_off(w, t, call, node, lie): continue
			var like: Dictionary = how.get("like", {})
			var place := _place(w, known, lie, rng, minf(float(how.get("most", 30.0)), minutes(rng)) if like.is_empty() else float(like.minutes))
			place.merge({edge = leg.edge, s = w.graph.exit_s(leg.edge, leg.dir), dir = int(leg.dir), train = t.id, call = call, road = str(t.timetable.stops[call].block)}, true)
			return place
	return {}

func _place(w: RailWorld, known: Dictionary, lie: bool, rng: RandomNumberGenerator, long: float) -> Dictionary:
	var sw: Dictionary = w.graph.switches[known.points]
	var tracks := {}
	for edge: String in [sw.trunk, sw.normal, sw.reverse]: tracks[edge] = 0.0 if w.graph.edges[edge].a == known.points else float(w.graph.edges[edge].length)
	var trunk: String = sw.trunk
	var inside := clampf(tracks[trunk], 1.0, maxf(1.0, w.graph.edges[trunk].length - 1.0))
	var side: int = Chaos.side_of(w, trunk, Lineside.tracks_beside(w, trunk, inside))
	return {points = known.points, station = known.station, where = known.where, lie = lie, edge = trunk, s = tracks[trunk], dir = int(w.graph.edges[trunk].allowed_dir), metres = 12.0,
		side = side if side != 0 else (1 if rng.randf() < .5 else -1), seed = rng.randi(), tracks = tracks, minutes = long, lasts = long}

## Points of a station with more than two roads and double line on every side: {points, station, where}, or {}. From the layout, once.
static func _known(w: RailWorld, node: String) -> Dictionary:
	var all := _kept(w)
	if not all.has(node):
		var place := place_at(w, node)
		all[node] = place if not place.is_empty() and _roomy(w, place.station) else {}
	return all[node]

static func _kept(w: RailWorld) -> Dictionary:
	if not w.graph.has_meta("chaos_points"): w.graph.set_meta("chaos_points", {})
	return w.graph.get_meta("chaos_points")

static func _roomy(w: RailWorld, code: String) -> bool:
	var st: Dictionary = Frames.by_code(w, code)
	return st.platform_tracks.size() > 2 and (single_too or w.single_line_sections.is_empty() or w.dispatcher()._planner._adjacent_sections(w, st).is_empty())

## Roads.every_way_stays(), once for each way they can lie.
static func _stays(w: RailWorld, node: String, lie: bool) -> bool:
	var all := _kept(w)
	var key := "%s|%s" % [node, lie]
	if not all.has(key): all[key] = Roads.every_way_stays(w, {node: lie})
	return all[key]

static func _lost(w: RailWorld, node: String, lie: bool) -> Dictionary:
	var all := _kept(w)
	var key := "%s?%s" % [node, lie]
	if not all.has(key): all[key] = Roads.lost(w, {node: lie})
	return all[key]

## Whether train t cannot use the road it is booked on at that call while the points lie so.
static func _cuts_off(w: RailWorld, t: Train, call: int, node: String, lie: bool) -> bool:
	var stop: Dictionary = t.timetable.stops[call]
	var st := Places.station(w, stop.block)
	if st.is_empty(): return false
	return Roads.useless(w, t, stop.block, int(stop.direction), Reversal.out_direction(t, st, int(stop.direction)), {node: lie}, _lost(w, node, lie))

## They have to be free to lie against him: they went over for somebody, and do not come back.
func hinders(w: RailWorld, place: Dictionary) -> String:
	var t: Train = w.trains.get(place.get("train", ""))
	if t == null or t.timetable == null: return "its train is not there"
	if t.timetable.index > place.call or not _cuts_off(w, t, place.call, place.points, place.lie): return "they are not in the train's way any more"
	if not _free(w, place.points): return "a train is on its way over them"
	return ""

# --- its course -----------------------------------------------------------------------------

func begin(run) -> void:
	var sw: Dictionary = run.world().graph.switches[run.place.points]
	if sw.reversed != run.place.lie and _free(run.world(), run.place.points): sw.reversed = run.place.lie
	super(run)
	run.data.merge({since = run.now(), was = run.stage}, true)
	# The road he had until now: from here on he is told of every other (platforms.gd).
	var t: Train = run.world().trains.get(run.place.get("train", ""))
	if t != null and t.timetable != null and run.place.has("call"): run.data.booked = {t.id: [str(t.timetable.stops[run.place.call].block), true]}

func tick(run) -> void:
	if run.now() >= run.ends_at():
		var later := Chaos.longer(run, 600.0, run.state.began + GONE_BY)
		if later > 0.0: run.state.ends = later
	super(run)
	var d: Dictionary = run.data
	if d.was != run.stage: d.was = run.stage; d.since = run.now()

## Not begun any more when they are mended before that is done.
func _too_late(run) -> bool: return run.now() + WIND > run.ends_at()
func _ask(run) -> void:
	if run.now() + WIND + 45.0 <= run.ends_at(): super(run)
func order(run) -> Dictionary:
	if run.stage == "worked by hand" and _too_late(run): return {ok = false, reason = "The points are mended before that would be done"}
	return super(run)
func answered(run, request: Dictionary) -> void:
	if request.answer != "given" or not _too_late(run): super(run, request)

func waits_for(_run) -> String: return "We are waiting because a set of points ahead does not move. It is being seen to; we go on in a few minutes."
func open_early(run) -> void: run.finish()
func expected(run) -> float:
	return maxf(run.now(), float(run.data.until) if run.stage == "being wound over" else run.ends_at())

func sight(w: RailWorld, run, event: Dictionary, row: Dictionary) -> void:
	row.points = event.place.points; row.wound = 0.0; row.clamped = false
	if run == null: return
	var d: Dictionary = run.data
	row.stage = SEEN.get(run.stage, "stuck")
	row.since = d.since
	row.until = maxf(row.clock, d.get("man", row.clock) if row.stage == "stuck" else (d.until if row.stage == "winding" else run.ends_at()))
	row.clamped = row.stage != "stuck" and w.graph.switches[event.place.points].reversed != d.get("lie", event.place.lie)
	if row.stage == "winding": row.wound = clampf(1.0 - (d.until - row.clock) / WIND, 0.0, 1.0)
