class_name RailWorld
extends RefCounted
## The whole simulation: track, switches, signals, trains. Call step(dt).
##
## Signals sit near the exit end of an edge and protect the block beyond it:
## every edge up to and including the next edge that carries a signal in the
## same direction (or up to a buffer stop).
##
## set_route chooses the next signal / buffer and aligns and locks its points.
## No other route may reserve the same block or throat. The signal returns to
## red on passage. Points release after tail clearance; occupancy continues to
## protect berths after their entrance route releases. No scene-tree dependencies.

enum Aspect { RED, YELLOW, GREEN }
const Clock := preload("res://sim/world_clock.gd")
const Timetable := preload("res://sim/timetable.gd")
const Depot := preload("res://sim/depot_workings.gd")
const Passengers := preload("res://sim/passenger_service.gd")
const AutomaticControl := preload("res://sim/automatic_control.gd")
const ParallelLookahead := preload("res://sim/parallel_lookahead.gd")
const NativeCore := preload("res://sim/native_core.gd")

var graph := TrackGraph.new()
var signals := {}        # route sections are immutable paths, independent of later point settings
var trains := {}         # id -> Train
var depots: Dictionary = {} # dedicated off-main stabling roads; not passenger platforms
var depot_reservations: Dictionary = {} # road -> empty-stock service
var time := 0.0
var clock_start := 8.0 * 3600.0 # absolute world seconds at scenario start, day 1
var protection := true   # emergency intervention before passing a red signal
var stations: Array = [] # layout data for rendering: {code, name, platforms: [Rect2 in x/z], building}
var automatic_signals: Array[String] = [] # fixed plain-line block signals; never station routes
var scenery: Dictionary = {} # geographic/layout metadata consumed by rendering
## Places where two tracks that share no points come too close for two trains (sim/fouling.gd),
## as given to set_fouls, and by edge and signal. Layout only. Empty: nothing is asked.
const Fouling := preload("res://sim/fouling.gd")
var foul_rows: Array = []
var _fouls: Dictionary = {}
var _wide_seen: Array = [] # the active trains as Fouling.drop_left_open last saw them (transient; only with places for wide trains)
var single_line_sections: Dictionary = {} # edge -> direction-locked section between passing places
## Time-of-day speed limits (the Walayar ghat's elephant limits): [{id, variants:
## [{variant, from, to (minutes of the day), limit, goods (m/s)}], edges}], from the
## layout. Empty on every railway without such a zone: then nothing below runs.
var timed_limits: Array = []
var _timed_state: Array = []
var timed_changed_at := -INF # clock time a timed limit last changed (not its first setting)
var dispatch_notices: Dictionary = {} # advisory text; never grants or withholds authority
var dispatch_holds: Dictionary = {}
var dispatch_history: Array = []
## The train whose doors the player works (passenger_service.gd, docs/doors.md);
## set by the game each frame, "" for none. Not saved.
var door_control_train := ""
## The cab equipment of a train driven by hand: its real brake and its protection
## (game/cab_protection.gd, put here by the game; docs/disruptions/brakes.md). Null, or for a
## train it does not `takes`, nothing below differs from a railway without it. Not saved;
## its state is each train's own `cab`.
var cab = null
var _dispatcher # Lazy world-owned engine; its back-reference is weak.
## What goes wrong on this railway (disruptions/control.gd, docs/disruptions/base.md). Null
## unless the player chose it, and then nothing that asks it runs.
var disruptions

func dispatcher():
	if _dispatcher == null: _dispatcher=load("res://sim/dispatch_engine.gd").new(self)
	return _dispatcher

var events: Array = []   # {seq, t (elapsed), clock (absolute), kind, text, train}
var _event_seq := 0
var _signals_on := {}    # "edge|dir" -> [signal ids]
var _next_auto_update := 0.0
var _route_distances
var _route_options_cache := {}
## The signals in it with a route over a track with a limit by the hour (_forget_timed_routes).
var _timed_routes := {}
var _route_topology_size := -1
## Automatic signals whose single route moves no points, by the route options
## they were judged from (Job D: judged once, not twice a second).
var _automatic_eligible := {}
var _automatic_sections_cache := {}
## Train id -> [release time, at origin, status text] for trains dwelling.
var _dwell_status := {}
var _feather_cache := {} # route_feathers.gd: display only, same lifetime as the route options cache
var profile_enabled := false
## AI driver decisions (look-ahead and controller) run every this many 0.05 s
## slices for a moving train well clear of its nearest stop point; movement and
## protection still run every slice. 1 = every slice. The window is 0.2 s of
## simulated time: at the game's 1/60 s slices that is twelve slices, not four.
var lookahead_reuse_slices := 4
## Within this many metres of a stop point, or below 2 m/s, decide every slice.
const DECIDE_EVERY_SLICE_WITHIN := 400.0
var lookahead_stats := {reused=0,computed=0,cached=0}
var profile_usec := {}
var _cached_occupancy := {}
var _cache_occupancy := false
var _active_trains: Array = []
var _route_signals := {}
var _claims_dirty := true
## The route index is rebuilt only when a route changed. `_claims_stamp` is a
## fingerprint of every locked route as it stood when the index was built; a
## step that finds the same fingerprint keeps the index. `_route_order_plain`
## is false while routes set during a step sit at the end of `_route_signals`:
## the next step puts them back in signal order first, exactly as a full
## rebuild every step used to.
var _claims_stamp := -1
var _route_order_plain := false
## Test aid: compare the kept index with a fresh one at every use.
static var verify_route_index := false
static var route_index_mismatches := 0
static var route_index_rebuilds := 0
static var route_index_kept := 0
## Job D (fast-forward): every route change made through the world sets
## `_claims_dirty`, and every signal change it makes is copied to the native
## mirror. So with nothing dirty the step takes its fingerprints from the index
## and the mirror instead of reading all 1,521 signals (about 9 ms per simulated
## second at x16). Code that changes signals without the world's methods calls
## `native_invalidate()`, as a restored state does, or turns this off.
## Whoever writes route, cleared, owner or cancel_pending of one signal must call
## `_native_signal(sig)` (or `native_invalidate()`) at once: since 27 Dec 2026 no step
## reads the signals again after a route change, so a write nobody passed on stays
## unnoticed until the next full copy. `verify_signal_trust` finds such a write.
static var trust_signal_writes := true
## Test aid: on every trusted step, read the signals anyway and count the steps
## where the fingerprints differ from those the step trusted.
static var verify_signal_trust := false
static var signal_trust_mismatches := 0
static var signal_trust_steps := 0
var _edge_claims := {}
var _point_claims := {}
var _direction_claims := {}
var _section_claims := {}
var _section_directions := {}
var _next_service_entry := 0.0
var _within_step := false
var _step_route_directions := {}
var _automatic_set := {}
var _automatic_set_size := -1
var _auto_direction_snapshot: Dictionary = {}
var _updating_automatic := false
## 0 = original serial work, 1 = serial preparation control, 2+ = real CPU pool.
## Kept separate from saves: execution strategy must never change world state.
var simulation_workers := requested_simulation_workers()
var trace_parallel := false
var parallel_threads := {}
var parallel_batches := 0
var _parallel_lookahead
var _point_revision := 0
## Native track mirror (tools/native/railcore, docs/native-core-brief.md). Off by
## default: the script below is the reference and every native answer equals it.
## `_native_live` is true only inside step(), while the mirror is known to match
## the script's signals, occupancy and route claims.
static var native_core := NativeCore.requested()
## Route options cost running time (true) or plain length (false, the rule before
## 1 December 2026; kept for before/after counts with tools/count_loop_passes.gd).
static var route_cost_by_time := true
const ROUTE_REFERENCE_SPEED := 100.0 / 3.6
## Test aid: compute every native answer in script too and count differences.
static var verify_native := NativeCore.verify_requested()
static var native_mismatches := 0
## The automatic driver's decision and the move of every train in the native
## library while the mirror is live (RailTrack.drive_tail / step_train; Kerala
## Round the Clock fast-forward, 4 Dec 2026): the same arithmetic in the same
## order on the script's own Train and dictionaries, so the day is the same call
## for call. Not with verify_native or prepared parallel look-ahead. On unless
## TRAIN_GAME_NATIVE_DRIVER=0 (the script driver, for A/B proofs).
static var native_driver := OS.get_environment("TRAIN_GAME_NATIVE_DRIVER") != "0"
static var native_moves := 0 # trains moved by the native step (test aid)
## RouteDistances' cache for the native driver, version-checked once a step.
var _native_distances := {}
var _core: RefCounted
var _native_live := false
## True while services enter: the mirror is out of use but still shows the railway as it was
## just before (DispatchPlanner._through_at_entry).
var _entering := false
var _native_topology := -1
var _native_resync := true
var _native_signal_ids := PackedStringArray()
var _native_geographic := false
## While true the route index lives only in the mirror: the script's five claim
## dictionaries are not rebuilt, and `_script_index_stale` says they are behind.
var _native_index := false
var _script_index_stale := false

static func requested_simulation_workers() -> int:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--simulation-workers="):
			return clampi(int(arg.trim_prefix("--simulation-workers=")),0,mini(8,maxi(1,OS.get_processor_count()-2)))
	return 0


# --- building ---------------------------------------------------------------

## A signal `offset` metres before the exit end of `edge`, facing trains moving in `dir`.
func add_signal(id: String, edge: String, dir: int, offset: float = 10.0) -> void:
	_route_options_cache.clear();_feather_cache.clear();_automatic_dicts_key=-1
	var s := graph.exit_s(edge, dir) - dir * offset
	signals[id] = {id = id, edge = edge, dir = dir, s = s, cleared = false, route = [],
		destination = "", owner = "", cancel_pending = false}
	var key := _key(edge, dir)
	if not _signals_on.has(key):
		_signals_on[key] = []
	_signals_on[key].append(id)


## Puts `train` with its head at `s` on `edge`, facing `dir`; the body trails
## back along the track following current switch settings.
func place_train(train: Train, edge: String, s: float, dir: int) -> void:
	train.path = [{edge = edge, dir = dir}]
	train.head_s = s
	var covered := absf(s - graph.entry_s(edge, dir))
	var cur := {edge = edge, dir = dir}
	while covered < train.length:
		var back := graph.next(cur.edge, -cur.dir)
		if back.is_empty():
			break
		cur = {edge = back.edge, dir = -back.dir}
		train.path.append(cur)
		covered += graph.edges[cur.edge].length
	train._trim_tail(graph)
	trains[train.id] = train


# --- queries ----------------------------------------------------------------

func clock_seconds() -> float:
	return clock_start + time

func clock_text() -> String:
	return Clock.format_time(clock_seconds())

func clock_day() -> int:
	return Clock.day(clock_seconds())

## Atomic assignment: invalid data never replaces an existing working.
func set_timetable(train_id: String, definition: Dictionary) -> Dictionary:
	if not trains.has(train_id):
		return {ok = false, reason = "Unknown train " + train_id}
	var train: Train = trains[train_id]
	if train.speed > 0.01:
		return {ok = false, reason = "Stop the train before assigning a timetable"}
	var schedule := Timetable.new()
	var result := schedule.configure(definition, self, train)
	if not result.ok:
		return result
	# Rule recover_holds: calls with single line on either side keep their whole
	# booked dwell when late (sim/timetable.gd stand_seconds).
	var frames := preload("res://sim/line_frames.gd")
	for stop: Dictionary in schedule.stops:
		# Railways whose stations list their roads (the Kerala map); others have no single line to mark.
		if stations.is_empty() or not stations[0].has("platform_tracks") or not scenery.has("route"):break
		var st: Dictionary = frames.platform_station(self, str(stop.block))
		if not st.is_empty() and (frames.tracks_beyond(self, st, 1) == 1 or frames.tracks_beyond(self, st, -1) == 1):stop.single_line = true
	train.timetable = schedule
	train.completed_timetable=null
	for road in depot_reservations.keys():
		if depot_reservations[road]==train_id:depot_reservations.erase(road)
	train.depot.clear()
	train.passengers.clear()
	train.destination = schedule.stops[-1].name
	train.service_complete = false
	return result

## edge id -> train id, for every occupied edge.
func _index_route_claims() -> void:
	if _native_live and _native_index:
		if _claims_dirty:
			route_index_rebuilds += 1
			_claims_stamp=_core.rebuild_index(false)
			_claims_dirty=false
			_script_index_stale=true
		return
	if _cache_occupancy and not _claims_dirty and not _script_index_stale:
		if verify_route_index:_verify_route_index()
		return
	# Between two steps the claims are made from the signals and `_claims_dirty` goes down, but the
	# step's list of routes stays as it was: the next step lists them again, or a route the dispatcher
	# set for the player just now would be missing there.
	if not _cache_occupancy and _claims_dirty:_route_order_plain=false
	_edge_claims.clear();_point_claims.clear();_direction_claims.clear();_section_claims.clear();_section_directions.clear()
	_ensure_automatic_index()
	var stamp := 0
	route_index_rebuilds += 1
	for sig in routed_signals():
		stamp += _route_stamp(sig)
		for road in sig.route:
			_edge_claims[road.edge]=sig.id
			if road.switch!="": _point_claims[road.switch]=sig.id
			_direction_claims[road.edge]=int(_direction_claims.get(road.edge,0)) | (1 if road.dir>0 else 2)
			var section: String=single_line_sections.get(road.edge,"")
			if not section.is_empty() and not _automatic_set.has(sig.id):
				_section_directions[section]=road.dir
				var key: String=section+":"+str(road.dir)
				if not _section_claims.has(key):_section_claims[key]={}
				_section_claims[key][sig.id]=true
	_claims_dirty=false
	_claims_stamp=stamp
	_script_index_stale=false
	if _core!=null:_core.rebuild_index(not _cache_occupancy)


## One locked route's share of the fingerprint: which signal, how many
## sections, where it ends. Order-free, so any listing of the routes agrees.
func _route_stamp(sig: Dictionary) -> int:
	var route: Array = sig.route
	if route.is_empty():return 0
	return (str(sig.id).hash() ^ (route.size() * 7919)) + str(route[-1].edge).hash() * 31 + (int(route[0].dir) + 2) * 131


func _verify_route_index() -> void:
	var edges := {}; var points := {}; var directions := {}; var sections := {}; var section_directions := {}
	for sig in signals.values():
		if sig.route.is_empty():continue
		for road in sig.route:
			edges[road.edge]=sig.id
			if road.switch!="": points[road.switch]=sig.id
			directions[road.edge]=int(directions.get(road.edge,0)) | (1 if road.dir>0 else 2)
			var section: String=single_line_sections.get(road.edge,"")
			if not section.is_empty() and not _automatic_set.has(sig.id):
				section_directions[section]=road.dir
				var key: String=section+":"+str(road.dir)
				if not sections.has(key):sections[key]={}
				sections[key][sig.id]=true
	if edges!=_edge_claims or points!=_point_claims or directions!=_direction_claims or section_directions!=_section_directions or sections!=_section_claims or var_to_str(sections)!=var_to_str(_section_claims):
		route_index_mismatches += 1
		push_error("Route index differs from a fresh one at %.2f s" % time)


func conflicting_signals(entry: Dictionary, excluded: String) -> Array:
	_index_route_claims()
	if _native_live:
		var held: Array=[]
		for index in _core.conflicting(entry.edge,entry.switch,entry.dir,excluded):held.append(signals[_native_signal_ids[index]])
		if verify_native:
			_native_live=false
			if conflicting_signals(entry,excluded)!=held:_native_mismatch("conflicting_signals "+str(entry.edge))
			_native_live=true
		return held
	var ids := {}
	for sid in [_edge_claims.get(entry.edge,""),_point_claims.get(entry.switch,"")]:
		if not sid.is_empty() and sid!=excluded: ids[sid]=true
	var section: String=single_line_sections.get(entry.edge,"")
	for sid in _section_claims.get(section+":"+str(-entry.dir),{}):
		if sid!=excluded: ids[sid]=true
	return ids.keys().map(func(id):return signals[id])


func _ensure_automatic_index() -> void:
	if _automatic_set_size==automatic_signals.size():return
	_automatic_set={}
	for sid in automatic_signals:_automatic_set[sid]=true
	_automatic_set_size=automatic_signals.size()


## The signal whose locked route holds `edge` ("" if none): of several, the last
## in the order routes are listed, as a walk over routed_signals() would leave
## it. From the route index (Job D), not a walk over every route.
func route_holder(edge: String) -> String:
	if not _cache_occupancy:
		# Outside a step: walk the routes, so that asking never rebuilds the index.
		var found := ""
		for sig in routed_signals():
			for r in sig.route:
				if r.edge == edge:found = sig.id
		return found
	_index_route_claims()
	if _native_live:
		var holder: int=_core.claim_conflict(edge,"")
		var found: String="" if holder<0 else _native_signal_ids[holder]
		if verify_native and found!=_edge_claims.get(edge,""):_native_mismatch("route holder "+edge)
		return found
	return _edge_claims.get(edge,"")


## Whether `sig_id` is an automatic block signal: a set lookup, where
## `sig_id in automatic_signals` searched the whole list (Job D).
func is_automatic(sig_id: String) -> bool:
	_ensure_automatic_index()
	return _automatic_set.has(sig_id)


func routed_signals() -> Array:
	return _route_signals.values() if _cache_occupancy else signals.values().filter(func(s): return not s.route.is_empty())


func active_trains() -> Array:
	return _active_trains if _cache_occupancy else trains.values().filter(func(t): return t.lifecycle == "active")


func occupancy() -> Dictionary:
	if _cache_occupancy: return _cached_occupancy
	var occ := {}
	for t in active_trains():
		for seg in t.path:
			occ[seg.edge] = t.id
	return occ


## Edges protected by a signal, following current switch settings.
## Returns {edges: [{edge, switch}], end_signal ("" at a buffer stop), against: switch id or ""}.
func block_ahead(sig_id: String) -> Dictionary:
	var sig: Dictionary = signals[sig_id]
	var result := {edges = [], end_signal = "", against = ""}
	var cur := {edge = sig.edge, dir = sig.dir}
	for _i in 64:
		var nxt := graph.next(cur.edge, cur.dir)
		if nxt.is_empty():
			return result
		if nxt.against and result.against == "":
			result.against = nxt.switch
		result.edges.append({edge = nxt.edge, dir = nxt.dir, switch = nxt.switch})
		var here: Array = _signals_on.get(_key(nxt.edge, nxt.dir), [])
		if not here.is_empty():
			result.end_signal = here[0]
			return result
		cur = {edge = nxt.edge, dir = nxt.dir}
	return result


func aspect(sig_id: String, _depth: int = 0) -> Aspect:
	# (A failed signal shows red to a train let past it on an authority too.)
	if is_red(sig_id) or (disruptions != null and disruptions.keeps_red(sig_id)):
		return Aspect.RED
	var sig: Dictionary = signals[sig_id]
	if not signals.has(sig.destination) or _depth > 8:
		return Aspect.YELLOW
	return Aspect.YELLOW if is_red(sig.destination) or (disruptions != null and disruptions.keeps_red(sig.destination)) else Aspect.GREEN


## Exactly aspect(sig_id) == RED, without following the signals beyond it
## (that chain only distinguishes yellow from green).
func is_red(sig_id: String) -> bool:
	if _native_live:
		var red: bool=_core.is_red(sig_id)
		if verify_native:
			_native_live=false
			if is_red(sig_id)!=red:_native_mismatch("is_red "+sig_id)
			_native_live=true
		return red
	var sig: Dictionary = signals[sig_id]
	if not sig.cleared or sig.route.is_empty() or sig.owner != "":
		return true
	var occ := occupancy()
	for e in sig.route:
		if occ.has(e.edge):
			return true
		if e.switch != "" and graph.switches[e.switch].reversed != e.reversed:
			return true
	return false


## The next signal ahead of a train's head: {id, distance} or {} if none within `max_dist`.
## Inside a dispatcher slice (dispatch_memo) a train's answer at the usual range
## is kept until a signal is written (set_route moves points); no caller changes
## the Dictionary it is given.
func next_signal(train: Train, max_dist: float = 5000.0) -> Dictionary:
	if not _memo_on or max_dist!=5000.0:return _next_signal(train,max_dist)
	var kept=_signal_memo.get(train)
	if kept!=null:return kept
	var ahead:=_next_signal(train,max_dist)
	_signal_memo[train]=ahead
	return ahead


func _next_signal(train: Train, max_dist: float) -> Dictionary:
	if scenery.get("geographic",false) and max_dist==5000.0: max_dist=25000.0
	if _native_live:
		var head: Dictionary=train.path[0]
		var found: int=_core.next_signal(head.edge,head.dir,train.head_s,max_dist)
		var ahead:={} if found<0 else {id=_native_signal_ids[found],distance=_core.last_distance()}
		if verify_native:
			_native_live=false
			if next_signal(train,max_dist)!=ahead:_native_mismatch("next_signal "+train.id)
			_native_live=true
		return ahead
	var travelled := 0.0
	var cur: Dictionary = train.path[0]
	var from_s := train.head_s
	for _i in 64:
		var best := ""
		var best_d := INF
		for sid in _signals_on.get(_key(cur.edge, cur.dir), []):
			var d: float = (signals[sid].s - from_s) * cur.dir
			if d >= 0.0 and d < best_d and travelled + d <= max_dist:
				best = sid
				best_d = d
		if best != "":
			return {id = best, distance = travelled + best_d}
		travelled += absf(graph.exit_s(cur.edge, cur.dir) - from_s)
		if travelled > max_dist:
			return {}
		var nxt := graph.next(cur.edge, cur.dir)
		if nxt.is_empty():
			return {}
		cur = {edge = nxt.edge, dir = nxt.dir}
		from_s = graph.entry_s(cur.edge, cur.dir)
	return {}


## Distance from a train's head to the buffer stop or the end of what it can
## see (max_dist), following current switches.
func distance_to_buffer(train: Train, max_dist: float = 5000.0) -> float:
	if _native_live:
		var head: Dictionary=train.path[0]
		var native: float=_core.distance_to_buffer(head.edge,head.dir,train.head_s,max_dist)
		if verify_native:
			_native_live=false
			if distance_to_buffer(train,max_dist)!=native:_native_mismatch("distance_to_buffer "+train.id)
			_native_live=true
		return native
	var cur: Dictionary = train.path[0]
	var d := absf(graph.exit_s(cur.edge, cur.dir) - train.head_s)
	while d < max_dist:
		var nxt := graph.next(cur.edge, cur.dir)
		if nxt.is_empty():
			return d
		cur = {edge = nxt.edge, dir = nxt.dir}
		d += graph.edges[cur.edge].length
	return INF


## The limit in force on each timed zone's edges at the simulated clock time: an
## edge's speed_limit is its base limit, lowered by the variant of every zone it is
## in that holds at this minute of the day. Every train, driven or automatic, the
## look-ahead and the native mirror read speed_limit, so they all obey it. Returns
## true when a limit changed (the native mirror is then told).
func apply_timed_limits() -> bool:
	var minute: float=fposmod(clock_seconds()/60.0,1440.0)
	var state:=[]
	for zone: Dictionary in timed_limits:
		var active:=-1
		for k in zone.variants.size():
			var v: Dictionary=zone.variants[k]
			var inside: bool=(minute>=v.from and minute<v.to) if v.from<=v.to else (minute>=v.from or minute<v.to)
			if inside:
				active=k;break
		state.append(active)
	if state==_timed_state:return false
	if not _timed_state.is_empty():timed_changed_at=clock_seconds()
	_timed_state=state
	for zone: Dictionary in timed_limits:
		for id: String in zone.edges:graph.edges[id].speed_limit=graph.edges[id].base_limit
	for i in timed_limits.size():
		if state[i]<0:continue
		var limit: float=timed_limits[i].variants[state[i]].limit
		for id: String in timed_limits[i].edges:graph.edges[id].speed_limit=minf(graph.edges[id].speed_limit,limit)
	_forget_timed_routes()
	# The mirror is told the new limits (26 Dec 2026: it used to be dropped and built
	# again, 24 ms in the first step of every journey and at each change of a limit).
	# Its signals are still copied again in this step, as they were into the new one.
	if _core!=null:
		var ids:=PackedStringArray();var limits:=PackedFloat64Array()
		for zone: Dictionary in timed_limits:
			for id: String in zone.edges:ids.append(id);limits.append(float(graph.edges[id].speed_limit))
		_core.set_limits(ids,limits)
		_native_resync=true
	return true

## The routes kept for a signal hold their costs, and a cost goes by the limits: those over a track
## with a limit by the hour are worked out again when next asked for.
func _forget_timed_routes() -> void:
	for sid: String in _timed_routes:_route_options_cache.erase(sid)
	_timed_routes.clear()

## The variant of a timed zone in force now ("" when none), for views and tests.
func timed_variant(zone_id: String) -> String:
	for i in timed_limits.size():
		if timed_limits[i].id==zone_id and i<_timed_state.size() and _timed_state[i]>=0:return str(timed_limits[i].variants[_timed_state[i]].variant)
	return ""

## Lowest speed limit over the edges the train occupies (m/s).
func speed_limit_for(train: Train) -> float:
	var lim := INF
	for seg in train.path:
		lim = minf(lim, graph.edges[seg.edge].speed_limit)
	return lim


## Track curvature (1 / radius, in 1/m) under the leading end of a train,
## measured over the `span` metres behind the head. 0 on straight track.
func curvature_at(train: Train, span: float = 10.0) -> float:
	var a := train.locate_behind(graph, 0.0)
	var b := train.locate_behind(graph, minf(span, train.length))
	var ta := graph.tangent(a.edge, a.s, a.dir)
	var tb := graph.tangent(b.edge, b.s, b.dir)
	var dist := minf(span, train.length)
	return 0.0 if dist <= 0.0 else ta.angle_to(tb) / dist


## Why a switch can't be thrown right now, or "" if it can.
func switch_lock_reason(node_id: String) -> String:
	if disruptions != null and disruptions.points.has(node_id):
		return "cannot be moved: " + disruptions.points[node_id]
	for sig in routed_signals():
		for r in sig.route:
			if r.switch == node_id:
				return "locked by route from signal " + sig.id
	if _native_live:
		var near: PackedInt32Array=_core.trains_near_point(node_id)
		if verify_native:_native_verify_near(node_id,near)
		return "" if near.is_empty() else "train %s occupies the point clearance zone" % _active_trains[near[0]].id
	for t in active_trains():
		if _train_near_switch(t, node_id):
			return "train %s occupies the point clearance zone" % t.id
	return ""


## A berth may be occupied while the throat behind its tail is free.
## Station turnouts have long clearance zones; small test points use 12 m.
## A loop that leads to both mains has two distances (Berth.short_of): its long one keeps its two
## leads apart, and holds for a body on a lead. One on the loop itself is clear of both mains from
## `standing` on. With the long one alone a 475 m train at Aluva kept the points as long as it
## stood, and with them the home signal behind it: nobody could pass (27 Dec 2026).
func _train_near_switch(t: Train, node_id: String) -> bool:
	if _native_live:
		var native: int=_core.train_near_point(t.id,node_id)
		if native>=0:
			if verify_native:
				_native_live=false
				if _train_near_switch(t,node_id)!=(native==1):_native_mismatch("train_near_switch %s %s" % [t.id,node_id])
				_native_live=true
			return native==1
	var remaining := t.length
	for i in t.path.size():
		var seg: Dictionary = t.path[i]
		var edge: Dictionary = graph.edges[seg.edge]
		var start: float = t.head_s if i == 0 else graph.exit_s(seg.edge, seg.dir)
		var covered := minf(remaining, t._available_behind(graph, i))
		var end: float = start - seg.dir * covered
		var zone: float = preload("res://sim/berth_clearance.gd").short_of(graph.switches[node_id], seg.edge)
		if (edge.a == node_id and minf(start, end) < zone) or (edge.b == node_id and maxf(start, end) > edge.length - zone):
			return true
		remaining -= covered
	return false


## A long train can span several plain approach blocks while its head waits
## before the home signal. Only that approach is exempt from point clearance;
## a tail on either branch still prevents throwing the point underneath it.
func _train_waiting_before_point(t: Train, node_id: String, signal_id: String) -> bool:
	var head: Dictionary=t.path[0]
	var sig: Dictionary=signals[signal_id]
	if head.edge!=sig.edge or head.dir!=sig.dir or graph.exit_node(head.edge,head.dir)!=node_id:return false
	if (sig.s-t.head_s)*head.dir<0:return false
	for i in range(1,t.path.size()):
		var edge: Dictionary=graph.edges[t.path[i].edge]
		if edge.a==node_id or edge.b==node_id:return false
	return true


# --- controls ---------------------------------------------------------------

## Returns {ok, reason}.
func throw_switch(node_id: String) -> Dictionary:
	if not graph.switches.has(node_id):
		return {ok = false, reason = "no switch " + node_id}
	var why := switch_lock_reason(node_id)
	if why != "":
		return {ok = false, reason = "Switch %s %s" % [node_id, why]}
	var sw: Dictionary = graph.switches[node_id]
	sw.reversed = not sw.reversed
	return {ok = true, reason = ""}


## Clear (want = true) or put back (want = false) a signal. Returns {ok, reason}.
func set_signal(sig_id: String, want: bool) -> Dictionary:
	if not signals.has(sig_id):
		return {ok = false, reason = "Unknown signal " + sig_id}
	var sig: Dictionary = signals[sig_id]
	if not want:
		sig.cleared = false
		if sig.owner == "" and not _approach_locked(sig_id):
			sig.route = []
			_claims_dirty=true
		else:
			sig.cancel_pending = true
		_native_signal(sig)
		return {ok = true, reason = ""}
	if sig.cleared:
		return {ok = true, reason = ""}
	var blk := block_ahead(sig_id)
	if blk.against != "":
		return {ok = false, reason = "Signal %s: switch %s is set against the route" % [sig_id, blk.against]}
	# Compatibility shortcut: an explicit route following the current points.
	for option in route_options(sig_id):
		var aligned := true
		for e in option.edges:
			if e.switch != "" and graph.switches[e.switch].reversed != e.reversed:
				aligned = false
		if aligned:
			return set_route(sig_id, option.destination)
	return {ok = false, reason = "No route available"}


## Enumerate routes from one signal to the NEXT signal or buffer, with all
## turnout choices. This is a topology query: it never moves points.
func route_options(sig_id: String) -> Array:
	if not signals.has(sig_id):
		return []
	# Geographic layouts are immutable once assembled. Occupancy and point
	# settings are deliberately absent: this cache stores possible paths only.
	if scenery.get("geographic",false):
		# One integer, not a formatted string: this runs on every call (Job D).
		var topology: int = (graph.edges.size() * 1000003 + graph.switches.size()) * 1000003 + signals.size()
		if topology != _route_topology_size:
			_route_options_cache.clear();_feather_cache.clear()
			_route_topology_size=topology
		if _route_options_cache.has(sig_id): return _route_options_cache[sig_id]
	var sig: Dictionary = signals[sig_id]
	var options: Array = []
	_walk_routes(sig.edge, sig.dir, [], [sig.edge], options)
	# A crossover ladder can reach the same berth by several paths. Present
	# one stable, quickest route per exit instead of silently choosing the last
	# enumerated zigzag while the UI displays a different route.
	# The cost is running time, in metres at 100 km/h: a road's length scaled by
	# how far its limit is below that (1 December 2026). By length alone a 35 km/h
	# loop entered over 25 km/h ladders could be a few metres shorter than the
	# 100 km/h main beside it, and a passing train was sent round it
	# (Thiruvananthapuram North, V008). 50 more for each reversed set of points.
	var unique := {}
	for option in options:
		var cost := 0.0
		for r in option.edges:
			var e: Dictionary = graph.edges[r.edge]
			if e.has("base_limit"):_timed_routes[sig_id]=true
			var scale: float = ROUTE_REFERENCE_SPEED / clampf(float(e.speed_limit), 1.0, ROUTE_REFERENCE_SPEED) if route_cost_by_time else 1.0
			cost += float(e.length) * scale + (50.0 if r.reversed else 0.0)
		option.cost = cost
		if not unique.has(option.destination) or cost < unique[option.destination].cost:
			unique[option.destination] = option
	var result: Array=unique.values()
	if scenery.get("geographic",false): _route_options_cache[sig_id]=result
	return result


func _walk_routes(edge_id: String, dir: int, path: Array, visited: Array, options: Array) -> void:
	if visited.size() > 64:
		return
	var node := graph.exit_node(edge_id, dir)
	var exits: Array = []
	if graph.switches.has(node):
		var sw: Dictionary = graph.switches[node]
		exits = [sw.normal, sw.reverse] if edge_id == sw.trunk else [sw.trunk]
	else:
		for e in graph.nodes[node].edges:
			if e != edge_id:
				exits.append(e)
	if exits.is_empty() and not path.is_empty():
		options.append({destination = "BUFFER:" + node, edges = path})
	for e in exits:
		if e in visited:
			continue
		var travel := 1 if graph.edges[e].a == node else -1
		if not graph.allows(e, travel):
			continue
		var switch_id := node if graph.switches.has(node) else ""
		var reversed := false
		if switch_id != "":
			var sw: Dictionary = graph.switches[node]
			reversed = e == sw.reverse or edge_id == sw.reverse
		var extended := path.duplicate(true)
		extended.append({edge = e, dir = travel, switch = switch_id, reversed = reversed, seen = false})
		var here: Array = _signals_on.get(_key(e, travel), [])
		if not here.is_empty():
			options.append({destination = here[0], edges = extended})
		else:
			_walk_routes(e, travel, extended, visited + [e], options)


## Perf (exact): the dispatcher's repeated questions answered once per dispatcher
## slice. DispatchEngine._continue_cycle turns this on for its own work inside a
## step (mirror live) and off when it returns. There no train moves and the
## layout is fixed; the only writes are routes with their points (set_route), and
## every signal write passes _native_signal() or _on_pass_signal(), which drop the
## kept route answers and next signals. Berth limits (berth_clearance.gd) read
## only the layout. Off in the verify modes, which check every answer.
var _memo_on := false
var _reason_memo := {}
var _signal_memo := {}
var _limits_memo := {}
var _limits_memo_plain := {}
## Signal writes while the memos are on: answers the dispatcher keeps itself
## are valid while this is unchanged.
var _memo_writes := 0
## Set by the dispatcher (only while the memos are on) around a decision whose
## state it reads only for the status: no blocker list made then is ever read,
## so DispatchResources.blockers makes none (perf).
var _blockers_unused := false

func dispatch_memo(on: bool) -> void:
	_reason_memo.clear();_signal_memo.clear();_limits_memo.clear();_limits_memo_plain.clear()
	_memo_on = on and _native_live and not verify_native and not verify_route_index
	_blockers_unused = false
	# Answers kept against the write count belong to one slice (perf; see
	# DispatchPlanner._committed_routes).
	_memo_writes += 1

## A signal (route, points, owner) was written: the kept answers that read it go.
func _memo_signal_written() -> void:
	_reason_memo.clear();_signal_memo.clear()
	_memo_writes += 1


## Validate every resource before making any change. Point conflicts matter
## even when two routes protect different track blocks.
func route_reason(sig_id: String, destination: String) -> String:
	if not _memo_on:return _route_reason(sig_id, destination)
	var row = _reason_memo.get(sig_id)
	if row == null:
		row = {}
		_reason_memo[sig_id] = row
	var kept = row.get(destination)
	if kept != null:return kept
	var reason := _route_reason(sig_id, destination)
	row[destination] = reason
	return reason


func _route_reason(sig_id: String, destination: String) -> String:
	if not signals.has(sig_id):
		return "Unknown entrance signal"
	var sig: Dictionary = signals[sig_id]
	if not sig.route.is_empty():
		return "Route already set / awaiting tail clearance from " + sig_id
	var candidate := {}
	for option in route_options(sig_id):
		if option.destination == destination:
			candidate = option
	if candidate.is_empty():
		return "No route to " + destination
	if disruptions != null:
		var failed: String = disruptions.refuses(sig_id, candidate)
		if not failed.is_empty():return failed
	# A plain loop, not a lambda (perf; the same answer).
	var has_single := false
	for e in candidate.edges:
		if single_line_sections.has(e.edge):
			has_single = true
			break
	# A move between a station's platforms and its own depot stays inside the
	# station's limits even where the depot's access is the first stretch of a single
	# line (Thiruvananthapuram Central's south depot, on the line to Nemom): it is
	# not refused by the line's direction lock. Occupied blocks, other routes and
	# point clearance below still protect it (7 Dec 2026: rakes stood 14 minutes in
	# the depot while a train ran the 7.6 km to Nemom the other way).
	if has_single and _station_move(sig, candidate):has_single = false
	var direction_locks:=(_auto_direction_snapshot if _updating_automatic else single_line_directions()) if has_single else {}
	for entry in candidate.edges:
		var section: String=single_line_sections.get(entry.edge,"")
		if not section.is_empty() and direction_locks.has(section) and direction_locks[section]!=entry.dir:
			return "Single line "+section+" is locked for opposing traffic"
	var occ := occupancy()
	_index_route_claims()
	for e in candidate.edges:
		if occ.has(e.edge):
			return "Block %s occupied by %s" % [e.edge, occ[e.edge]]
		var conflict: String
		if _native_live:
			var holder: int=_core.claim_conflict(e.edge,e.switch)
			conflict="" if holder<0 else _native_signal_ids[holder]
			if verify_native and conflict!=_edge_claims.get(e.edge,_point_claims.get(e.switch,"")):_native_mismatch("route claim "+str(e.edge))
		else:conflict=_edge_claims.get(e.edge,_point_claims.get(e.switch,""))
		if not conflict.is_empty(): return "Conflicts with route from " + conflict
		if e.switch != "" and _native_live:
			var near: PackedInt32Array=_core.trains_near_point(e.switch)
			if verify_native:_native_verify_near(e.switch,near)
			for index in near:
				var t: Train=_active_trains[index]
				if not _train_waiting_before_point(t,e.switch,sig_id):
					return "Point clearance zone occupied by " + t.id
		elif e.switch != "":
			for t in active_trains():
				if not _train_near_switch(t, e.switch):
					continue
				# The train waiting at this entrance may occupy its approach.
				if not _train_waiting_before_point(t,e.switch,sig_id):
					return "Point clearance zone occupied by " + t.id
	if not _fouls.is_empty():
		var other: Dictionary = Fouling.first(self, sig, candidate.edges)
		if other.has("route"):return "Conflicts with route from " + other.route
		if other.has("train"):return "Track %s, too close beside this one, occupied by %s" % [other.edge, other.train]
	return ""


## Rows {a, a0, a1, b, b0, b1}: sim/fouling.gd. Once the signals are placed.
func set_fouls(rows: Array) -> void:
	foul_rows = rows
	_fouls = {} if rows.is_empty() else Fouling.index(self, rows)
	if not _fouls.is_empty():
		for sid: String in Fouling.to_be_cleared(self): automatic_signals.erase(sid)
	if _memo_on: _memo_signal_written()


## A route between a platform road of a station and a road of one of that
## station's depots, either way (_route_reason).
func _station_move(sig: Dictionary, candidate: Dictionary) -> bool:
	if depots.is_empty() or candidate.edges.is_empty():return false
	var last: String = candidate.edges[-1].edge
	var from_depot: bool = depots.has(sig.edge)
	if from_depot == depots.has(last):return false
	var depot: Dictionary = depots[sig.edge if from_depot else last]
	var st: Dictionary = preload("res://sim/line_frames.gd").platform_station(self, last if from_depot else sig.edge)
	return not st.is_empty() and str(st.get("code", "")) == str(depot.get("station", ""))


func set_route(sig_id: String, destination: String) -> Dictionary:
	var reason := route_reason(sig_id, destination)
	if reason != "":
		return {ok = false, reason = reason}
	var sig: Dictionary = signals[sig_id]
	for option in route_options(sig_id):
		if option.destination == destination:
			sig.route = option.edges.duplicate(true)
	for e in sig.route:
		if e.switch != "":
			graph.switches[e.switch].reversed = e.reversed
	sig.destination = destination
	sig.owner = ""
	sig.cancel_pending = false
	sig.cleared = true
	if _cache_occupancy:
		# A newly locked route joins the end of the list for the rest of this step.
		if not _route_signals.has(sig_id):_route_order_plain=false
		_route_signals[sig_id] = sig
		if _core!=null:_core.list_route(sig_id)
	else:
		_route_order_plain=false # not on the list of the step: the next one makes it anew
	_claims_dirty=true
	_native_signal(sig)
	return {ok = true, reason = ""}


func _approach_locked(sig_id: String) -> bool:
	for t in active_trains():
		var ns := next_signal(t)
		if not ns.is_empty() and ns.id == sig_id and t.speed > 0.1 and ns.distance < t.braking_distance() * 1.3 + 25.0:
			return true
	return false


## Clear the next signal ahead of a train ("request the road").
func request_signal_ahead(train_id: String) -> Dictionary:
	var ns := next_signal(trains[train_id])
	if ns.is_empty():
		return {ok = false, reason = "No signal ahead"}
	return set_signal(ns.id, true)


## Swap cabs (train must be stopped).
func reverse_train(train_id: String) -> Dictionary:
	var t: Train = trains[train_id]
	var refused: String = cab.refuses(t) if cab != null else ""
	if refused != "":return {ok = false, reason = refused}
	# A booked reversal (sim/reversal.gd): the timetable carries on the other way.
	if not Fouling.may_turn(self,t):return {ok = false, reason = "A train has the track that comes close behind this one: wait until it has passed"}
	if preload("res://sim/reversal.gd").pending(t.timetable):
		if not preload("res://sim/reversal.gd").change_ends(self,t):
			return {ok = false, reason = "Stop at the booked call before changing ends"}
		return {ok = true, reason = ""}
	if not t.can_change_ends:
		return {ok = false, reason = "This LHB rake needs a locomotive run-round. Restart the service for another trip."}
	if t.timetable != null and not t.timetable.complete():
		return {ok = false, reason = "Finish the current timetable before changing ends"}
	for sig in signals.values():
		if sig.owner == train_id and sig.route.any(func(r): return not r.seen):
			return {ok = false, reason = "Complete the movement into the reserved block before changing ends"}
	if not t.reverse(graph):
		return {ok = false, reason = "Stop the train before changing ends"}
	t.service_complete = false
	t.timetable = null # completed working stays complete; return movement is unscheduled
	return {ok = true, reason = ""}


## After a train changed ends in place (sim/reversal.gd): the same edges, the
## other way round. The step's occupancy is unchanged; the native mirror's copy
## of the train's path is brought up to date while it answers.
func reversed_train(t: Train) -> void:
	# (RailTrack.move_train keeps a path with the same head edge and length as it
	# was, directions included: a train on one road turned round would keep them.)
	if _native_live and _core != null:_core.sync_trains(_active_trains)
	elif _core != null:native_invalidate()


func release_emergency(train_id: String) -> Dictionary:
	var t: Train = trains[train_id]
	if t.speed > 0.01:
		return {ok = false, reason = "Emergency brake releases only at a stand"}
	if disruptions != null and disruptions.standing.has(train_id):
		return {ok = false, reason = "The train cannot go on yet: " + disruptions.reason(train_id)}
	var refused: String = cab.refuses(t) if cab != null else ""
	if refused != "":return {ok = false, reason = refused}
	t.emergency = false
	return {ok = true, reason = ""}


# --- simulation -------------------------------------------------------------

func step(dt: float) -> void:
	# Bound movement even at accelerated time / long frames. Each train sees
	# the preceding train's updated occupancy before it is allowed to move.
	var prelude := Time.get_ticks_usec() if profile_enabled else 0
	if not timed_limits.is_empty() and apply_timed_limits() and disruptions != null:disruptions.limits_reset()
	if disruptions != null:disruptions.advance()
	# One pass in trains' order, as active_trains() then occupancy() would give, but
	# without filtering every train twice through a lambda (perf).
	var active: Array
	var occ := {}
	# Native: the same loop (RailTrack.list_active), the same list and dictionary;
	# and the mirror's trains from that list as _native_begin's sync_trains would
	# copy them (list_active_sync: nothing reads or writes them in between).
	var synced: RefCounted = null
	if native_core and _core != null and not verify_native:
		active = _core.list_active_sync(trains, occ)
		synced = _core
	else:
		active = []
		for t: Train in trains.values():
			if t.lifecycle != "active":continue
			active.append(t)
			for seg in t.path:occ[seg.edge] = t.id
	_active_trains = active
	_cached_occupancy = occ
	if profile_enabled:prelude = _profile_phase("step_trains", prelude)
	# Was any route changed since the index was built, by the world or behind
	# its back (a test, a restored save)? Only then list and index them again.
	var route_stamp := 0; var routed := 0; var native_stamp := 0; var listed := false; var mirrored := false
	var trusted: bool = trust_signal_writes and native_core and _core != null and not verify_native and not _native_resync and not _claims_dirty and _route_order_plain
	if trusted:signal_trust_steps += 1
	if trusted and not verify_signal_trust:
		route_stamp = _claims_stamp; routed = _route_signals.size(); native_stamp = _core.signal_stamp() - _claims_stamp
	elif native_core and _core != null and not verify_native:
		# The same sums in the native library: the loop below over every signal,
		# 20 times a simulated second, was the step's largest cost (Job D).
		# A dirty or reordered index is listed again below whatever the sums: then
		# the same pass lists it (RailTrack.stamp_and_list), _route_signals unread till then.
		listed = _claims_dirty or not _route_order_plain
		# While its writes are trusted (above) the mirror knows which signals have a route and
		# their sums, so none is read (RailTrack.list_from_mirror; perf, exact).
		var sums: PackedInt64Array
		mirrored = listed and trust_signal_writes and not _native_resync and signals.size() == _native_signal_ids.size() and _core.has_method("list_from_mirror")
		if not listed:sums = _core.script_route_stamp(signals)
		elif mirrored:
			sums = [0, 0, _core.list_from_mirror(signals, _route_signals)]
			sums[1] = _route_signals.size()
		else:sums = _core.stamp_and_list(signals, _route_signals)
		if mirrored and verify_signal_trust:
			var whole := {}
			var read: PackedInt64Array = _core.stamp_and_list(signals, whole)
			if read[0] + read[2] != sums[2] or whole.keys() != _route_signals.keys() or not whole.keys().all(func(id): return is_same(whole[id], _route_signals[id])):
				signal_trust_mismatches += 1
				if signal_trust_mismatches <= 10:push_error("The mirror's routed signals differ at %.2f s" % time)
		route_stamp = sums[0]; routed = sums[1]; native_stamp = sums[2]
		if trusted and (route_stamp != _claims_stamp or routed != _route_signals.size() or route_stamp + native_stamp != _core.signal_stamp()):
			signal_trust_mismatches += 1
			if signal_trust_mismatches <= 10:push_error("Signals changed without the world's methods at %.2f s (trusted step)" % time)
	else:
		for sig in signals.values():
			if sig.route.is_empty():continue
			routed += 1
			route_stamp += _route_stamp(sig)
			if native_core:native_stamp += (5308455 if sig.cleared else 0) + (39083849 if sig.owner != "" else 0) + (7481 if sig.cancel_pending else 0)
		if verify_native and native_core and _core != null:
			var sums: PackedInt64Array = _core.script_route_stamp(signals)
			if sums[0] != route_stamp or sums[1] != routed or sums[2] != native_stamp:_native_mismatch("route stamp")
	var relisted:=false
	if _claims_dirty or not _route_order_plain or route_stamp != _claims_stamp or routed != _route_signals.size():
		relisted=true
		_claims_dirty=true
		if native_core and _core != null and not verify_native:
			if not listed:_core.list_routed(signals, _route_signals)
		else:
			_route_signals.clear()
			for sig in signals.values():
				if not sig.route.is_empty(): _route_signals[sig.id] = sig
			# The core was switched off in this railway: its list is no longer this one.
			if _core != null and not native_core:_native_resync=true
		_route_order_plain=true
	else:
		route_index_kept += 1
	_cache_occupancy = true
	if profile_enabled:prelude = _profile_phase("step_prelude", prelude)
	if native_core:_native_begin(route_stamp+native_stamp,relisted and not mirrored,synced)
	if profile_enabled:prelude = _profile_phase("native_begin", prelude)
	var remaining := maxf(dt, 0.0)
	while remaining > 0.000001:
		var slice := minf(remaining, 0.05)
		var stamp := Time.get_ticks_usec() if profile_enabled else 0
		time += slice
		if time >= _next_service_entry:
			_next_service_entry = time + 1.0
			_cache_occupancy = false
			var native_running:=_native_live
			_native_live=false
			_entering=native_running and not verify_native
			if _entering:_memo_writes+=1 # what the mirror kept of the trains' ways is from before they moved
			preload("res://sim/service_lifecycle.gd").update(self)
			_entering=false
			if profile_enabled: stamp = _profile_phase("service_entry", stamp)
			var entry_synced := false
			if native_running and not verify_native:
				# active_trains() then occupancy(), uncached: the step's first pass,
				# and sync_trains of that list in the same pass.
				var entered := {}
				_active_trains = _core.list_active_sync(trains, entered)
				_cached_occupancy = entered
				entry_synced = true
			else:
				_active_trains = active_trains()
				_cached_occupancy = occupancy()
			_cache_occupancy = true
			if native_running:
				if not entry_synced:_core.sync_trains(_active_trains)
				_native_live=true
		if _fouls.has("wide"): Fouling.drop_left_open(self)
		if _dispatcher != null: _dispatcher.advance()
		_update_automatic_blocks()
		if profile_enabled: stamp = _profile_phase("dispatch_and_signals", stamp)
		_step_route_directions=_reservation_directions()
		if profile_enabled: stamp = _profile_phase("reservation_index", stamp)
		_within_step=true
		var prepared: Array[Dictionary]=[]
		var point_revision:=_point_revision
		if simulation_workers>0:
			if _parallel_lookahead==null:_parallel_lookahead=ParallelLookahead.new()
			prepared=_parallel_lookahead.prepare(self,_active_trains,simulation_workers,trace_parallel,slice)
			parallel_batches+=1
			if trace_parallel:
				for result in prepared:
					if not result.is_empty():parallel_threads[result.thread]=true
		if profile_enabled:stamp=_profile_phase("parallel_lookahead",stamp)
		# Native: the whole turn of every train in a common state (running, also
		# from its depot to its origin, dwelling, exchanging passengers, waiting
		# for its starter or sounding its horns, unloading, empty stock, stabled), in
		# the trains' order, up to the next train the script must finish
		# (RailTrack.run_trains). The script's turn below is the same, step by step.
		var fused: bool=native_driver and _native_live and not verify_native and prepared.is_empty()
		var signal_range:=25000.0 if _native_geographic else 5000.0
		var now:=clock_seconds()
		var with_depots:=not depots.is_empty()
		var count:=_active_trains.size()
		var train_index:=0
		while train_index<count:
			var stage:=-1
			var run: PackedFloat64Array
			if fused:
				run=_core.run_trains(_active_trains,train_index,slice,lookahead_reuse_slices,DECIDE_EVERY_SLICE_WITHIN,signal_range,_native_distances,protection,_native_geographic,_cached_occupancy,lookahead_stats,now,_dwell_status,with_depots,dispatch_holds,_hold_status)
				native_moves+=int(run[1])
				if profile_enabled: stamp = _profile_phase("fused_trains", stamp)
				train_index=int(run[0])
				if train_index>=count:break
				stage=int(run[2])
			var t: Train=_active_trains[train_index]
			if stage==2:
				# Driven (or held at its stop) and moved natively: the step's events, then the timetable.
				native_moves+=1
				if run[6]>0.0:_native_step_events(t,run,7)
				if run[4]>0.0:_timetable_turn(t,run[5]>0.0)
				if profile_enabled: stamp = _profile_phase("fused_trains", stamp)
				train_index+=1
				continue
			if stage<0:
				if prepared.is_empty() or prepared[train_index].is_empty():Passengers.update(self,t,slice)
				else:Passengers.commit_release(t,prepared[train_index].passenger_release)
				Depot.update(self,t)
				if profile_enabled: stamp = _profile_phase("passengers_and_depots", stamp)
				if t.automatic:
					_drive_automatic(t, slice,prepared[train_index] if not prepared.is_empty() and prepared[train_index].has("envelope") and point_revision==_point_revision else {})
				else:
					preload("res://sim/departure_cues.gd").cancel(t)
				if profile_enabled: stamp = _profile_phase("driving", stamp)
			var previous_distance: float = t.odometer
			var moving: bool = t.speed > 0 or t.controller > 0
			if (cab != null and cab.takes(t)) or not (native_driver and _native_live and not verify_native and _native_step_train(t,train_index,slice,moving)):
				var previous_path: Array = t.path.duplicate() if moving else []
				_step_train(t, slice)
				if not previous_path.is_empty():
					for seg in previous_path:
						if _cached_occupancy.get(seg.edge, "") == t.id: _cached_occupancy.erase(seg.edge)
					for seg in t.path: _cached_occupancy[seg.edge] = t.id
					if _native_live:_core.move_train(train_index,t.path,t.head_s)
			if profile_enabled: stamp = _profile_phase("movement", stamp)
			_timetable_turn(t,t.odometer > previous_distance + 0.000001)
			if profile_enabled: stamp = _profile_phase("timetable", stamp)
			train_index+=1
		_release_routes()
		if profile_enabled: stamp = _profile_phase("route_release", stamp)
		_within_step=false
		_step_route_directions={}
		if verify_native and _native_live:_native_verify_state("slice end")
		remaining -= slice
	if profile_enabled:prelude = Time.get_ticks_usec()
	# The script's own claim dictionaries are left behind the mirror (perf): every
	# reader asks _index_route_claims() first, which outside a step rebuilds them.
	_native_live=false
	_cache_occupancy = false
	_cached_occupancy.clear()
	_active_trains.clear()
	if profile_enabled:_profile_phase("step_end", prelude)


func _profile_phase(phase: String, start: int) -> int:
	var now := Time.get_ticks_usec()
	profile_usec[phase] = int(profile_usec.get(phase, 0)) + now - start
	return now


## Where the current call counts, as the range of `ahead` (metres from the train's
## head to the stop marker, positive before it). AI trains: within 1.1 m of the
## marker. A human driver on the geographic map: anywhere the whole formation stands
## within the platform's usable length (berth_clearance.gd limits: 5 m clear of each
## platform end, clear of points and signals), whatever side of the marker.
func arrival_window(t: Train) -> Vector2:
	var exact:=Vector2(-1.1,1.1)
	if t.automatic or not scenery.get("geographic",false) or t.timetable==null or t.timetable.complete():return exact
	var stop: Dictionary=t.timetable.stops[t.timetable.index]
	var platform:=false
	for st in stations:
		if stop.block in st.platform_tracks:platform=true;break
	if not platform:return exact
	var bounds:=preload("res://sim/berth_clearance.gd").limits(self,stop.block)
	var low: float;var high: float
	if int(stop.direction)==1:
		low=float(stop.s)-bounds.y;high=float(stop.s)-bounds.x-t.length
	else:
		low=bounds.x-float(stop.s);high=bounds.y-t.length-float(stop.s)
	if low>high:return exact
	return Vector2(minf(low,exact.x),maxf(high,exact.y))

## The largest distance either side of the marker that is inside the window.
func _arrival_tolerance(t: Train) -> float:
	var window:=arrival_window(t)
	return maxf(0.0,minf(-window.x,window.y))

func _update_automatic_blocks() -> void:
	if time < _next_auto_update:
		return
	_next_auto_update = time + .5
	var began := Time.get_ticks_usec() if profile_enabled else 0
	var directions:=single_line_directions()
	_auto_direction_snapshot=directions
	_updating_automatic=true
	# Unoccupied automatic routes must not hold a single-line direction forever,
	# nor stay set against the direction the line is now locked in. A train going
	# into a depot off a single line's access locks it its way for a moment, and
	# the automatic routes beyond the depot junction are set for it though it
	# never uses them; when a train then takes the line the other way before
	# that moment's routes are cleared, they used to stand for good and block it
	# (Thiruvananthapuram Central, 1 Dec 2026: S028 against a depot move).
	var sections := _automatic_sections()
	# Perf (exact): the signals by index (_automatic_dicts: the very dictionaries
	# `signals` holds, the same list before this loop as after it, which writes only
	# their fields) and the sections list read once, not looked up for each signal.
	var autos: Array=_automatic_dicts()
	var of: Array[String]=sections.of
	for i: int in sections.single:
		var sig: Dictionary=autos[i]
		# Already clear: writing the same state again only marked the index dirty
		# twice a second for nothing (Job D). Asked first (perf, exact: nothing below
		# changes such a signal): most single lines have no train on them.
		if sig.route.is_empty() and not sig.cleared:continue
		var section: String=of[i]
		if not sig.owner.is_empty():continue
		if not directions.has(section) or (int(directions[section])!=int(sig.dir) and not sig.route.is_empty()):
			# Never back to danger in front of a train that has it as its next signal
			# (the protection stops of 7 Dec 2026, _without_station_moves).
			if sig.cleared and _approached_automatics().has(sig.id):continue
			sig.route=[];sig.cleared=false;_claims_dirty=true
			_native_signal(sig)
	# Perf (exact): each signal is taken by its index (_automatic_dicts), not looked
	# up by name, and its route, which most have, is asked first (both tests only
	# read; either one passes the signal over).
	var occ := occupancy()
	# Perf (exact): route_options(sid) answers from its cache when the layout is
	# geographic and the same size as when the cache was kept; nothing in this pass
	# changes the size of the layout (set_route writes routes and points only), so
	# that is checked once here, and a kept list is taken straight from the cache
	# (the one route_options returns); any other is asked of route_options.
	var kept_options: bool=scenery.get("geographic",false) and (graph.edges.size() * 1000003 + graph.switches.size()) * 1000003 + signals.size() == _route_topology_size
	# Perf (exact): `past`: the first signal after a run of one single line's; a line
	# with no direction gets no route (the test below), so its run is passed over whole.
	var past: PackedInt32Array=sections.past
	var next := 0
	while next<past.size():
		var i := next
		next=i+1
		if past[i]>next and not directions.has(of[i]):next=past[i];continue
		var auto: Dictionary=autos[i]
		if not auto.route.is_empty():
			continue
		var sid: String=automatic_signals[i]
		var section: String=of[i]
		if not section.is_empty() and directions.get(section,0)!=auto.dir:continue
		var options = _route_options_cache.get(sid) if kept_options else null
		if options == null:options = route_options(sid)
		# Perf (exact): no default list made for every signal; an entry is never empty.
		var judged = _automatic_eligible.get(sid)
		if judged == null or not is_same(judged[0], options):
			judged = [options, options.size() == 1 and not options[0].edges.any(func(r): return r.switch != "")]
			_automatic_eligible[sid] = judged
		if not judged[1]:
			continue # automatic block control is never allowed to move a point
		# A block with a train in it is refused (route_reason: no train moves in
		# this pass), so it is not asked (perf, exact: a refusal changes nothing; the
		# route index it would have brought up to date is brought up to date by the
		# next to ask, at the latest by the step's reservation index after this
		# pass, from the same routes).
		var occupied:=false
		for part: Dictionary in options[0].edges:
			if occ.has(part.edge):occupied=true;break
		if occupied:continue
		set_route(sid, options[0].destination)
	_updating_automatic=false
	_auto_direction_snapshot={}
	if profile_enabled:_profile_phase("s.automatic_blocks", began)

## The automatic signals themselves, by their index in `automatic_signals`
## (perf: the pass looked each up by name): the very dictionaries `signals` holds.
## Kept while `signals` is the same dictionary (a restore replaces it whole), no
## signal has been added (add_signal starts the list again) and neither list has
## changed size; nothing else puts a new dictionary in `signals`.
var _automatic_dicts_cache: Array = []
var _automatic_dicts_of: Dictionary = {}
var _automatic_dicts_key := -1
func _automatic_dicts() -> Array:
	var key: int = automatic_signals.size() * 1000003 + signals.size()
	if key != _automatic_dicts_key or not is_same(_automatic_dicts_of, signals):
		_automatic_dicts_cache = []
		for sid: String in automatic_signals:_automatic_dicts_cache.append(signals[sid])
		_automatic_dicts_of = signals
		_automatic_dicts_key = key
	return _automatic_dicts_cache

## Each automatic signal's single-line section ("" if none), by its index in
## `automatic_signals`, the indices of those on a single line, in order, and for each
## the index after the run of signals of its single line that it stands in.
## Fixed for a built layout; rebuilt if the lists change size.
func _automatic_sections() -> Dictionary:
	var key: int = (automatic_signals.size() * 1000003 + single_line_sections.size()) * 1000003 + signals.size()
	if _automatic_sections_cache.get("key", -1) == key:return _automatic_sections_cache
	var of: Array[String] = []
	var single: Array[int] = []
	for i in automatic_signals.size():
		var section: String = single_line_sections.get(signals[automatic_signals[i]].edge, "")
		of.append(section)
		if not section.is_empty():single.append(i)
	var past := PackedInt32Array()
	past.resize(of.size())
	for i in range(of.size() - 1, -1, -1):
		past[i] = past[i + 1] if i + 1 < of.size() and of[i + 1] == of[i] and not of[i].is_empty() else i + 1
	_automatic_sections_cache = {key = key, of = of, single = single, past = past}
	return _automatic_sections_cache


func single_line_directions() -> Dictionary:
	if single_line_sections.is_empty():return {}
	return _without_station_moves(_line_directions())

## The locked direction of each single line, from the routes and the trains on it
## (mirrored by RailTrack::single_line_directions).
func _line_directions() -> Dictionary:
	_index_route_claims()
	if _native_live:
		var native: Dictionary=_core.single_line_directions()
		if verify_native:
			_native_live=false
			var scripted:=_line_directions()
			if scripted!=native or scripted.keys()!=native.keys():_native_mismatch("single_line_directions")
			_native_live=true
		return native
	var result: Dictionary=_section_directions.duplicate()
	for t in active_trains():
		for seg in t.path:
			if single_line_sections.has(seg.edge):result[single_line_sections[seg.edge]]=seg.dir
	return result

## A move between a station's platforms and its own depot (_station_move) does not
## set a single line's direction, neither its route nor the train making it: it
## stays inside the station's limits. Counted, such a move over Thiruvananthapuram
## Central's south depot access (the first stretch of the line to Nemom) turned the
## line round under a train already out on it, so automatic block control cleared
## the automatic signals in front of that train (7 Dec 2026: L002 at TVC_NEM_M2-NA
## behind an ended local going into the depot; L071 at TVC_NEM_M3-SA behind a rake
## coming out: protection stops). Script-only, after the mirrored answer.
func _without_station_moves(raw: Dictionary) -> Dictionary:
	if depots.is_empty():return raw
	var moving:={}
	for sig: Dictionary in _station_move_signals():
		if sig.route.is_empty() or not _station_move(sig,{edges=sig.route}):continue
		moving[sig.id]=true
	var trains:={}
	for t in active_trains():
		if _in_station_move(t):trains[t.id]=true
	if moving.is_empty() and trains.is_empty():return raw
	var touched:={}
	for id in moving:
		for road in signals[id].route:
			var section: String=single_line_sections.get(road.edge,"")
			if not section.is_empty():touched[section]=true
	for t in active_trains():
		if not trains.has(t.id):continue
		for seg in t.path:
			var section: String=single_line_sections.get(seg.edge,"")
			if not section.is_empty():touched[section]=true
	if touched.is_empty():return raw
	var result:=raw.duplicate()
	for section: String in touched:
		var by_routes:={}
		for d in [1,-1]:
			for id in _section_claims.get(section+":"+str(d),{}):
				if not moving.has(id):by_routes[d]=true
		var dir:=0
		if by_routes.size()==1:dir=int(by_routes.keys()[0])
		elif by_routes.size()==2:dir=int(raw.get(section,0))
		for t in active_trains():
			if trains.has(t.id):continue
			for seg in t.path:
				if single_line_sections.get(seg.edge,"")==section:dir=int(seg.dir)
		if dir==0:result.erase(section)
		else:result[section]=dir
	return result

## The signals that trains on a single line have next ahead of them, made once per
## automatic block pass (asked only before a cleared automatic signal is put back).
var _approached_cache := {}
var _approached_time := -1.0
func _approached_automatics() -> Dictionary:
	if _approached_time==time:return _approached_cache
	_approached_time=time
	_approached_cache={}
	for t in active_trains():
		if t.path.is_empty() or not single_line_sections.has(t.path[0].edge):continue
		var ahead: Dictionary=next_signal(t)
		if not ahead.is_empty():_approached_cache[str(ahead.get("id",""))]=true
	return _approached_cache

## A train making a station move: an empty rake from its depot to its platform, or
## an empty working from the station where it ended into that station's own depot.
func _in_station_move(t: Train) -> bool:
	var phase: String=str(t.depot.get("phase",""))
	if phase=="positioning":return not t.depot.has("service")
	# (A train that has ended keeps its calls in completed_timetable.)
	var tt=t.completed_timetable if t.completed_timetable!=null else t.timetable
	if phase!="working" or tt==null or not depots.has(str(t.depot.get("road",""))):return false
	var st: Dictionary=preload("res://sim/line_frames.gd").platform_station(self,str(tt.stops[-1].block))
	return not st.is_empty() and str(st.get("code",""))==str(depots[str(t.depot.road)].get("station",""))

## Signals that can set a station move: those on depot roads and those on platform
## roads of a station with a depot (kept while the layout is the same size).
var _station_move_signals_cache := {}
func _station_move_signals() -> Array:
	var key: int=signals.size()*1000003+depots.size()
	# Of the signals there now: a restored state puts others in their place and keeps their
	# number, and the list then named signals nobody used (24 Dec 2026).
	if _station_move_signals_cache.get("key",-1)==key and is_same(_station_move_signals_cache.of,signals):return _station_move_signals_cache.list
	var codes:={}
	for road: String in depots:codes[str(depots[road].get("station",""))]=true
	var list: Array=[]
	for sid: String in signals:
		var sig: Dictionary=signals[sid]
		if depots.has(sig.edge):list.append(sig);continue
		var st: Dictionary=preload("res://sim/line_frames.gd").platform_station(self,sig.edge)
		if not st.is_empty() and codes.has(str(st.get("code",""))):list.append(sig)
	_station_move_signals_cache={key=key,list=list,of=signals}
	return list



## Braking curves include signals, buffers, occupied blocks and lower speed
## limits ahead. AI never requests or changes a route by itself.
func _drive_automatic(t: Train, dt: float = .05, prepared: Dictionary = {}) -> void:
	const Cues := preload("res://sim/departure_cues.gd")
	if t.timetable==null or not t.timetable.at_stop or t.completed_timetable!=null:Cues.cancel(t)
	if t.emergency:
		Cues.cancel(t)
		t.status = "Emergency — release at stand"
		t.controller = -1.0
		return
	var scheduled_stop := {}
	if t.timetable != null:
		var tt = t.timetable
		if tt.complete():
			Cues.cancel(t)
			if t.depot.is_empty():t.status = "Timetable complete"
			t.controller = -1.0
			return
		if tt.at_stop:
			# A train handed to the AI at a reversing call before its driver changed
			# ends: the AI does (sim/reversal.gd).
			if tt.stops[tt.index].get("reverse",false):preload("res://sim/reversal.gd").change_ends(self,t)
			var release: float = tt.release_time()
			if clock_seconds() + 0.000001 < release:
				Cues.cancel(t)
				# The same text, formatted once per release time, not every slice (Job D).
				var memo: Array = _dwell_status.get(t.id, [])
				if memo.is_empty() or memo[0] != release or memo[1] != (tt.index == 0):
					memo = [release, tt.index == 0, ("Departs " if tt.index == 0 else "Dwell until ") + Clock.format_time(release)]
					_dwell_status[t.id] = memo
				t.status = memo[2]
				t.controller = -1.0
				return
			var scenario_hold: String=preload("res://sim/priority_dispatch.gd").hold_reason(self,t)
			if not scenario_hold.is_empty():
				Cues.cancel(t)
				t.status=scenario_hold
				t.controller=-1.0
				return
			var starter: Dictionary=next_signal(t) if prepared.is_empty() else prepared.next_signal
			var inside_reserved_section:=false
			if _signals_on.get(_key(t.path[0].edge,t.path[0].dir),[]).is_empty():
				for signal_data in routed_signals():
					if signal_data.owner==t.id and signal_data.route.any(func(r): return r.edge==t.path[0].edge and r.dir==t.path[0].dir):
						inside_reserved_section=true
			if not inside_reserved_section and (starter.is_empty() or is_red(starter.id)):
				Cues.cancel(t)
				t.status = "Awaiting route" if starter.is_empty() else "Waiting for " + starter.id
				t.controller = -1.0
				return
			if Passengers.departure_blocked(t):
				Cues.cancel(t)
				t.status="Waiting for passenger doors"
				t.controller=-1.0
				return
			if t.completed_timetable==null and not Cues.update(t,clock_seconds(),true):
				t.status="Departure horns · brakes held"
				t.controller=-1.0
				return
		scheduled_stop = tt.stop_ahead()
		if tt.missed_stop:
			t.status = "Missed stop: " + scheduled_stop.block
			t.controller = -1.0
			return
	var pstamp: int=Time.get_ticks_usec() if profile_enabled else 0
	# Native: the rest of this function and AutomaticControl.drive in one call
	# (RailTrack.drive_tail); 0 when the mirror cannot answer, then the script.
	if native_driver and _native_live and prepared.is_empty() and not verify_native:
		if not _within_step:_index_route_claims()
		var tt=t.timetable
		var native: int=_core.drive_tail(t,dt,lookahead_reuse_slices,DECIDE_EVERY_SLICE_WITHIN,scheduled_stop,tt.index if tt!=null else -1,
			-1 if tt==null else (1 if tt.at_stop else 0),25000.0 if _native_geographic else 5000.0,_native_distances)
		if native!=0:
			if native==1:lookahead_stats.reused+=1
			elif native!=8:
				lookahead_stats.computed+=1
				if native==6:lookahead_stats.cached+=1
			if profile_enabled:_profile_phase("drv.native",pstamp)
			return
	# Reuse: a moving train well clear of its nearest stop point keeps the last
	# look-ahead (shifted by the distance travelled) and its controller setting
	# for a few slices. Anything close, slow, on a new edge or call recomputes.
	if lookahead_reuse_slices>1:
		var c: Dictionary=t.lookahead_cache
		var call_index: int=t.timetable.index if t.timetable!=null else -1
		var reuse_limit: int=lookahead_reuse_slices*maxi(1,roundi(.05/maxf(dt,.001)))
		if not c.is_empty() and c.slices<reuse_limit and c.call==call_index and c.edge==t.path[0].edge and t.speed>2.0:
			var moved: float=t.odometer-c.odometer
			var reused_stop: float=c.stop_at-moved
			var reused_station: float=c.station_distance-moved
			if _decide_rarely(t,reused_stop,reused_station):
				c.slices+=1;lookahead_stats.reused+=1
				t.status=c.status
				# Hold the decision, but keep moving the handle at its normal rate.
				t.controller=move_toward(t.controller,c.request,AutomaticControl.HANDLE_RATE*dt)
				if profile_enabled:pstamp=_profile_phase("drv.reused",pstamp)
				if t.service_complete and not Depot.active(t):t.controller=-1.0
				return
		t.lookahead_cache={}
	# Native: everything read from the track ahead in one call (see RailTrack.drive_scan).
	var scan:=PackedFloat64Array()
	if _native_live and prepared.is_empty():
		if not _within_step:_index_route_claims()
		scan=_core.drive_scan(t.path[0].edge,t.path[0].dir,t.head_s,t.id,t.speed,t.max_speed,t.service_decel,25000.0 if _native_geographic else 5000.0)
		if verify_native and not scan.is_empty():_native_verify_scan(t,scan)
	var scanned:=not scan.is_empty()
	var lookahead: float=scan[0] if scanned else (AutomaticControl.horizon(t, speed_limit_for(t)) if prepared.is_empty() else prepared.envelope.horizon)
	# The normal horizon already includes four seconds of anticipation, so a
	# constraint entering view up to 0.2 s late is still braked for in time.
	var caching: bool=lookahead_reuse_slices>1 and t.speed>2.0
	var buffer: float=scan[1] if scanned else (distance_to_buffer(t, lookahead) if prepared.is_empty() else prepared.buffer)
	if profile_enabled:pstamp=_profile_phase("drv.horizon_buffer",pstamp)
	var stop_at := buffer - preload("res://sim/berth_clearance.gd").BUFFER_MARGIN
	var ns: Dictionary
	if scanned:ns={} if scan[2]<0.0 else {id=_native_signal_ids[int(scan[2])],distance=scan[3]}
	else:ns=next_signal(t) if prepared.is_empty() else prepared.next_signal
	t.status = "Empty stock to " + t.depot.name if Depot.active(t) else "Running to " + t.destination
	var red_distance:=INF
	if scanned:red_distance=scan[5]
	elif prepared.is_empty():red_distance=_distance_to_red(t,lookahead)
	else:
		for candidate in prepared.red_candidates:
			if is_red(candidate.id):
				red_distance=candidate.distance;break
	stop_at = minf(stop_at, red_distance - 6.0)
	if profile_enabled:pstamp=_profile_phase("drv.red",pstamp)
	if not ns.is_empty() and (scan[4]>0.0 if scanned else is_red(ns.id)):
		stop_at = minf(stop_at, ns.distance - 6.0)
		if t.speed < 0.1:
			t.status = "Waiting for " + ns.id
	stop_at = minf(stop_at, (scan[6] if scanned else _distance_to_obstruction(t, lookahead,prepared)) - 3.0)
	if profile_enabled:pstamp=_profile_phase("drv.obstruction",pstamp)
	var station_distance := INF
	var station_zone := 0.0
	if not scheduled_stop.is_empty():
		var to_stop := _stop_distance(t.path[0].edge, t.path[0].dir, t.head_s, scheduled_stop, [])
		if is_inf(to_stop):
			t.controller = -1.0
			t.status = "Cannot reach stop: " + scheduled_stop.block
			return
		if scheduled_stop.get("boundary","")!="exit":
			stop_at = minf(stop_at, to_stop)
			station_distance = to_stop
			station_zone = maxf(900.0, float(graph.edges[scheduled_stop.block].length) + 250.0)
		# A cleared route to the wrong platform is still wrong for this
		# working. Stop at its entrance; never move points on the AI's behalf.
		if not ns.is_empty() and signals[ns.id].cleared:
			var route: Array = signals[ns.id].route
			if not route.is_empty():
				var last: Dictionary = route[-1]
				var contains_stop := route.any(func(r): return r.edge == scheduled_stop.block and r.dir == scheduled_stop.direction)
				if not contains_stop and is_inf(_stop_distance(last.edge, last.dir, graph.entry_s(last.edge, last.dir), scheduled_stop, [])):
					stop_at = minf(stop_at, ns.distance - 6.0)
					t.status = "Route must serve " + scheduled_stop.block
	if profile_enabled:pstamp=_profile_phase("drv.stop_distance",pstamp)
	lookahead_stats.computed+=1
	if caching and _decide_rarely(t,minf(stop_at,lookahead),station_distance):
		lookahead_stats.cached+=1
		t.lookahead_cache={odometer=t.odometer,stop_at=minf(stop_at,lookahead),station_distance=station_distance,station_zone=station_zone,
			status=t.status,slices=1,edge=t.path[0].edge,call=t.timetable.index if t.timetable!=null else -1}
	var envelope: Dictionary={target=scan[7],must_brake=scan[8]>0.0,horizon=scan[0]} if scanned else ({} if prepared.is_empty() else prepared.envelope)
	var request: float=AutomaticControl.drive(self, t, stop_at, dt,envelope,station_distance,station_zone)
	if not t.lookahead_cache.is_empty():t.lookahead_cache.request=request
	if profile_enabled:pstamp=_profile_phase("drv.control",pstamp)
	if t.service_complete and not Depot.active(t):
		t.controller = -1.0


## True when a train may hold its driver decisions for the reuse window: moving,
## and its stop point and next station call both lie well ahead.
func _decide_rarely(t: Train, stop_at: float, station_distance: float) -> bool:
	if t.speed<=2.0:return false
	var margin: float=DECIDE_EVERY_SLICE_WITHIN+t.speed*lookahead_reuse_slices*.05
	return stop_at>margin and station_distance>margin


## Distance via track topology, allowing points beyond a red signal to be
## set later. Actual movement still follows only dispatcher-set points.
func _stop_distance(edge: String, dir: int, from_s: float, stop: Dictionary, visited: Array) -> float:
	if _route_distances == null: _route_distances = preload("res://sim/route_distances.gd").new(graph)
	# Native: the mirror solves new stops while it is live; the cache, its
	# keys and its eviction stay the script's, so the answers keep one history.
	# A solve reads only the layout, so the mirror also answers outside a step and
	# while services enter, as long as it is of this layout (perf, the same numbers).
	_route_distances.mirror=_core
	_route_distances.mirror_live=_native_live or _mirror_fits()
	return _route_distances.distance(edge,dir,from_s,stop)


## Whether the stop is ahead by a way that is a way for a train: not at all, and round the
## map, are both no (RouteDistances.WAY_ROUND). Never ask is_finite(_stop_distance(...)): the lines
## form rings, so that is true both ways out of every station.
func _reaches(edge: String, dir: int, from_s: float, stop: Dictionary) -> bool:
	if _route_distances == null: _route_distances = preload("res://sim/route_distances.gd").new(graph)
	_route_distances.mirror=_core
	_route_distances.mirror_live=_native_live or _mirror_fits()
	return _route_distances.reaches(edge,dir,from_s,stop)

## Whether the stop can be reached, but only round the map.
func _only_round(edge: String, dir: int, stop: Dictionary) -> bool:
	if _route_distances == null: _route_distances = preload("res://sim/route_distances.gd").new(graph)
	_route_distances.mirror=_core
	_route_distances.mirror_live=_native_live or _mirror_fits()
	return _route_distances.only_round(edge,dir,stop)

## _reaches for train t: a train that is on its way round the map already (a save made
## before the rule, a road it was sent into by hand) has no other way to its next call, and
## runs on; for it the long way counts. Every other train is never given one.
func _leads(t: Train, edge: String, dir: int, from_s: float, stop: Dictionary) -> bool:
	return _reaches(edge,dir,from_s,stop) or (_only_round(edge,dir,stop) and _on_way_round(t))

func _on_way_round(t: Train) -> bool:
	if t.timetable == null or t.path.is_empty() or t.timetable.complete():return false
	# Standing at a reversing call it has yet to turn round: its way out is behind it.
	if preload("res://sim/reversal.gd").pending(t.timetable):return false
	return _only_round(t.path[0].edge,t.path[0].dir,t.timetable.stop_ahead())


func _mirror_fits() -> bool:
	return native_core and _core!=null and not verify_native and _native_topology==NativeCore.topology(self)


func _distance_to_red(t: Train, horizon: float = 5000.0) -> float:
	if _native_live:
		var head: Dictionary=t.path[0]
		var native: float=_core.distance_to_red(head.edge,head.dir,t.head_s,horizon)
		if verify_native:
			_native_live=false
			if _distance_to_red(t,horizon)!=native:_native_mismatch("distance_to_red "+t.id)
			_native_live=true
		return native
	var cur: Dictionary = t.path[0]
	var from_s := t.head_s
	var distance := 0.0
	for i in graph.edges.size():
		for sid in _signals_on.get(_key(cur.edge, cur.dir), []):
			var ahead: float = (signals[sid].s - from_s) * cur.dir
			if ahead >= 0 and is_red(sid):
				return distance + ahead
		distance += absf(graph.exit_s(cur.edge, cur.dir) - from_s)
		var nxt := graph.next(cur.edge, cur.dir)
		if nxt.is_empty() or distance > horizon:
			return INF
		cur = nxt
		from_s = graph.entry_s(cur.edge, cur.dir)
	return INF


## A hard block boundary prevents collisions even with driver protection off.
## This also protects against routes revoked after a signal was passed.
func _reservation_directions() -> Dictionary:
	_index_route_claims()
	return _direction_claims


func _distance_to_obstruction(t: Train, horizon: float = INF, prepared: Dictionary = {}) -> float:
	if _native_live and prepared.is_empty():
		if not _within_step:_index_route_claims()
		var head: Dictionary=t.path[0]
		var native: float=_core.distance_to_obstruction(head.edge,head.dir,t.head_s,horizon,t.id)
		if verify_native:
			_native_live=false
			if _distance_to_obstruction(t,horizon)!=native:_native_mismatch("distance_to_obstruction "+t.id)
			_native_live=true
		return native
	# Route paths are constant within a physics slice; occupancy is not. Keep
	# each earlier train's movement visible to the trains updated after it.
	var occupied := occupancy()
	var directions: Dictionary=_step_route_directions if _within_step else _reservation_directions()
	if not prepared.is_empty():
		for candidate in prepared.obstruction_candidates:
			if (occupied.has(candidate.edge) and occupied[candidate.edge]!=t.id) or candidate.against or int(directions.get(candidate.edge,0)) & (2 if candidate.dir>0 else 1):
				return candidate.distance
		return INF
	var cur: Dictionary = t.path[0]
	var distance := absf(graph.exit_s(cur.edge, cur.dir) - t.head_s)
	for i in graph.edges.size():
		if distance > horizon: return INF
		var nxt := graph.next(cur.edge, cur.dir)
		if nxt.is_empty():
			return INF
		if occupied.has(nxt.edge) and occupied[nxt.edge]!=t.id:
			return distance
		if nxt.against:
			return distance
		if int(directions.get(nxt.edge,0)) & (2 if nxt.dir>0 else 1):
			return distance
		cur = nxt
		distance += graph.edges[cur.edge].length
	return INF


func _step_train(t: Train, dt: float) -> void:
	if Passengers.departure_blocked(t):
		t.controller=-1.0
		t.status="Passenger exchange · %.0f s · %d aboard" % [maxf(0,t.passengers.duration-t.passengers.elapsed),t.passengers.onboard]
	var by_hand: bool = cab != null and cab.takes(t)
	if by_hand:
		if cab.brake(self,t,dt):return # it has moved the train itself (setting back)
	else:t.update_speed(dt)
	var d := t.speed * dt
	if d <= 0.0:
		return
	# Native: both probes in one call (see RailTrack.step_probe).
	var probed:=_native_live
	var obstruction: float
	var probe_signal:=-1
	var probe_distance:=0.0
	if probed:
		if not _within_step:_index_route_claims()
		obstruction=_core.step_probe(t.path[0].edge,t.path[0].dir,t.head_s,d,t.id,_native_geographic)
		probe_signal=_core.last_signal()
		if probe_signal>=0:probe_distance=_core.last_distance()
		if verify_native:
			_native_live=false
			if _distance_to_obstruction(t,d+1.0)!=obstruction:_native_mismatch("step obstruction "+t.id)
			_native_live=true
	else:obstruction=_distance_to_obstruction(t, d + 1.0)
	if d >= obstruction - 0.1:
		d = maxf(0.0, obstruction - 0.1)
		if not t.emergency:
			_event("safety", "Train %s stopped at occupied or conflicting block boundary" % t.id, t.id)
		t.emergency = true
		t.speed = 0.0
	var probe: Dictionary
	if probed:
		probe={} if probe_signal<0 else {id=_native_signal_ids[probe_signal],distance=probe_distance}
		if verify_native:
			_native_live=false
			if next_signal(t,d+1.0)!=probe:_native_mismatch("step signal "+t.id)
			_native_live=true
	else:probe=next_signal(t, d + 1.0)
	if not probe.is_empty() and probe.distance <= d:
		if is_red(probe.id) and protection and not by_hand:
			if not t.emergency:
				_event("spad", "Train %s attempted signal %s at danger — protection stop" % [t.id, probe.id], t.id)
			t.emergency = true
			t.speed = 0.0
			d = maxf(0.0, probe.distance - 0.05)
		else:
			_on_pass_signal(t, probe.id)
	var hit_speed := t.speed
	var res := t.advance(graph, d)
	for nxt in res.entered:
		# Only signals with a route can own one: within a step every such signal is
		# listed in _route_signals (step() relists, set_route adds, releases shrink).
		for sig in (_route_signals.values() if _cache_occupancy else signals.values()):
			if sig.owner == t.id:
				for r in sig.route:
					if r.edge == nxt.edge:
						r.seen = true
		if nxt.against:
			graph.switches[nxt.switch].reversed = not graph.switches[nxt.switch].reversed
			_point_revision+=1 # Later trains must discard precomputed geometry.
			_event("warning", "Train %s ran through switch %s set against it" % [t.id, nxt.switch], t.id)
	if res.get("buffer", false) and hit_speed > 1.5:
		_event("warning", "Train %s hit the buffer stop at %d km/h" % [t.id, roundi(hit_speed * 3.6)], t.id)


## _step_train and the occupancy update after it in step(), natively (see
## RailTrack.step_train): the script keeps the events, passing signals, marking
## routes seen and running through points. False when the mirror does not know
## the train; nothing was changed but the passenger-door hold, which the script
## path repeats.
func _native_step_train(t: Train, index: int, dt: float, moving: bool) -> bool:
	if Passengers.departure_blocked(t):
		t.controller=-1.0
		t.status="Passenger exchange · %.0f s · %d aboard" % [maxf(0,t.passengers.duration-t.passengers.elapsed),t.passengers.onboard]
	var out: PackedFloat64Array=_core.step_train(t,index,dt,moving,protection,_native_geographic,_cached_occupancy)
	if out[0]<0.0:return false
	native_moves+=1
	_native_step_events(t,out,0)
	return true


## What only the script does after RailTrack.step_train, from its result at
## `base` in `out`: the events, passing a signal, routes seen, points run through.
func _native_step_events(t: Train, out: PackedFloat64Array, base: int) -> void:
	var flags:=int(out[base])
	if flags&1:_event("safety", "Train %s stopped at occupied or conflicting block boundary" % t.id, t.id)
	if flags&2:_event("spad", "Train %s attempted signal %s at danger — protection stop" % [t.id, _native_signal_ids[int(out[base+1])]], t.id)
	if flags&4:_on_pass_signal(t,_native_signal_ids[int(out[base+1])],1 if flags&8 else 0)
	var at:=base+4+int(out[base+3])
	var entered:=int(out[at]);at+=1
	for i in entered:
		var edge: String=_core.edge_id(int(out[at]))
		for sig in (_route_signals.values() if _cache_occupancy else signals.values()):
			if sig.owner == t.id:
				for r in sig.route:
					if r.edge == edge:
						r.seen = true
		if out[at+3]>0.0:
			var switch_id: String=_core.point_id(int(out[at+2]))
			graph.switches[switch_id].reversed = not graph.switches[switch_id].reversed
			_point_revision+=1 # Later trains must discard precomputed geometry.
			_event("warning", "Train %s ran through switch %s set against it" % [t.id, switch_id], t.id)
		at+=4
	if flags&16:_event("warning", "Train %s hit the buffer stop at %d km/h" % [t.id, roundi(out[base+2] * 3.6)], t.id)


## PriorityDispatch.hold_reason(self, t), as _drive_automatic asks it at a call
## after its release: RailTrack.run_trains asks it there too, for a held train.
func _hold_status(t: Train) -> String:
	return preload("res://sim/priority_dispatch.gd").hold_reason(self,t)


## The end of a train's turn in step(): its timetable notes an arrival or a
## departure (`moved`: it travelled this slice), and the service may complete.
func _timetable_turn(t: Train, moved: bool) -> void:
	if t.timetable != null:
		t.timetable.observe(t, clock_seconds(), moved, 1.1, arrival_window(t))
		# An AI train changes ends on arriving at a reversing call (sim/reversal.gd);
		# the player's train when its driver does (reverse_train).
		if t.automatic and t.timetable.at_stop and t.timetable.stops[t.timetable.index].get("reverse",false):
			preload("res://sim/reversal.gd").change_ends(self,t)
		# A rake out of a yard through its headshunt is its service again at the platform (sim/shunt.gd).
		if t.depot.has("service"):preload("res://sim/shunt.gd").arrived(self,t)
	if t.timetable != null:
		t.service_complete = t.completed_timetable!=null or t.timetable.complete()
		if t.service_complete and t.depot.is_empty():
			t.status = "Arrived at " + t.destination
	elif t.destination != "" and t.speed < 0.01 and distance_to_buffer(t, 15.0) < 12.0:
		t.service_complete = true
		t.status = "Arrived at " + t.destination


## `was_red`: the signal's colour as the train reached it (1 red, 0 not), when
## the caller already knows it; -1 asks now.
func _on_pass_signal(t: Train, sig_id: String, was_red: int = -1) -> void:
	var sig: Dictionary = signals[sig_id]
	if (is_red(sig_id) if was_red<0 else was_red==1):
		_event("spad", "Train %s passed signal %s at danger" % [t.id, sig_id], t.id)
		if protection:
			t.emergency = true
	if cab != null and cab.takes(t) and cab.passing(self,t,sig_id):return # it goes back behind it
	sig.cleared = false  # the route stays locked until the train has cleared it
	if _memo_on:_memo_signal_written()
	if not sig.route.is_empty():
		sig.owner = t.id
	if _core!=null:
		_core.set_signal_flags(sig_id,false,sig.owner!="")
		_core.set_signal_link(sig_id,sig.owner,sig.destination)


func _release_routes() -> void:
	var occ := occupancy()
	# Most locked routes need nothing here. Native: only the listed signals with
	# an owner, a pending cancellation or an emptied route, in the same order;
	# and of those only the ones this loop would change (RailTrack.release_quiet:
	# read from these dictionaries and this occupancy, the rest would be left
	# exactly as they are, and none reads another's state here).
	var pending: Array
	if _native_live:
		pending=[]
		for index in (_core.release_candidates() if verify_native else _core.release_changes(signals,occ)):pending.append(signals[_native_signal_ids[index]])
		if verify_native and pending!=routed_signals().filter(func(s):return s.route.is_empty() or s.owner!="" or s.cancel_pending):_native_mismatch("release candidates")
	else:pending=routed_signals()
	for sig in pending:
		if sig.route.is_empty():
			_route_signals.erase(sig.id)
			if _core!=null:_core.unlist_route(sig.id)
			continue
		if sig.owner == "" and not sig.cancel_pending: continue
		if sig.cancel_pending and sig.owner == "" and not _approach_locked(sig.id):
			sig.route = []
			sig.cancel_pending = false
			_claims_dirty=true
			_native_signal(sig)
			continue
		var keep := []
		var altered:=false
		for r in sig.route:
			if sig.owner != "" and occ.get(r.edge, "") == sig.owner:
				r.seen = true
			# Release points only after the owning train's tail clears the
			# turnout, while keeping the occupied berth reserved.
			if r.seen and r.switch != "" and not _train_near_switch(trains[sig.owner], r.switch):
				r.switch = ""
				_claims_dirty=true
				altered=true
			if occ.has(r.edge) or not r.seen:
				keep.append(r)
			# seen and now clear: released
		# Once every section has been traversed and the entrance/points are
		# clear, this entrance may admit another train to a DIFFERENT berth.
		# Occupancy continues to protect the first train's entire body. Keeping
		# the entrance attached to that berth prevented multi-platform arrivals.
		if sig.owner != "" and occ.get(sig.edge, "") != sig.owner and keep.all(func(r): return r.seen and r.switch == ""):
			keep.clear()
		if keep.size()!=sig.route.size():
			_claims_dirty=true
			altered=true
			sig.route = keep
		if keep.is_empty():
			sig.owner = ""
			sig.destination = ""
			sig.cancel_pending = false
		if altered:_native_signal(sig)


# --- native track mirror ------------------------------------------------------

## True while the native mirror is answering (inside step with the flag on).
func native_live() -> bool:
	return _native_live


## Call after changing signals, routes or trains without RailWorld's own methods
## (a restored state): the next step copies everything again.
func native_invalidate() -> void:
	_native_resync=true


## One signal's state changed in script: copy it to the mirror.
func _native_signal(sig: Dictionary) -> void:
	if _memo_on:_memo_signal_written()
	if _core!=null:
		_core.set_signal(sig.id,sig.cleared,sig.owner!="",sig.cancel_pending,sig.route)
		_core.set_signal_link(sig.id,sig.owner,sig.destination)


## Start of step(): build the mirror if the track changed, copy the signals if
## their fingerprint differs from the mirror's, and copy the occupancy.
## `synced`: the core whose trains the step's first pass copied (list_active_sync).
func _native_begin(stamp: int, relisted: bool, synced: RefCounted = null) -> void:
	_native_live=false
	if not NativeCore.available():
		native_core=false
		return
	var topology: int=NativeCore.topology(self)
	if _core==null or topology!=_native_topology:
		_core=NativeCore.build(self)
		_native_topology=topology
		_native_signal_ids=PackedStringArray(signals.keys())
		_native_resync=true
	var copied:=false
	if _native_resync or _core.signal_stamp()!=stamp:
		# The mirror numbers signals in the order it was built with.
		if PackedStringArray(signals.keys())!=_native_signal_ids:
			_core=NativeCore.build(self)
			_native_signal_ids=PackedStringArray(signals.keys())
		_core.sync_signals(signals)
		_native_resync=false
		copied=true
	# The order routes are indexed in is the order of _route_signals.
	if relisted or copied:_core.list_routes(PackedStringArray(_route_signals.keys()))
	# A kept script index equals one built now from the same routes.
	if copied and not _claims_dirty:_core.rebuild_index(false)
	_native_index=simulation_workers==0 and not verify_route_index and not verify_native
	if synced == null or synced != _core:_core.sync_trains(_active_trains)
	_native_geographic=scenery.get("geographic",false)
	if native_driver:
		if _route_distances == null: _route_distances = preload("res://sim/route_distances.gd").new(graph)
		_native_distances=_route_distances.current_cache()
	_native_live=true
	if verify_native:_native_verify_state("step start")


func _native_mismatch(what: String) -> void:
	native_mismatches+=1
	if native_mismatches<=20:push_error("Native core differs from the script at %.2f s: %s" % [time,what])


func _native_verify_state(where: String) -> void:
	if not _core.occupancy_matches(_cached_occupancy,_active_trains):_native_mismatch("occupancy at "+where)
	if not _core.signals_match(signals):_native_mismatch("signals at "+where)
	if not _claims_dirty and not _script_index_stale:
		if not _core.claims_match(_direction_claims):_native_mismatch("route claims at "+where)
		if not _core.index_matches(_edge_claims,_point_claims,_section_claims,_section_directions,_route_signals.keys()):_native_mismatch("route index at "+where)


func _native_verify_near(node_id: String, near: PackedInt32Array) -> void:
	_native_live=false
	var expected:=PackedInt32Array()
	for index in _active_trains.size():
		if _train_near_switch(_active_trains[index],node_id):expected.append(index)
	_native_live=true
	if expected!=near:_native_mismatch("trains near point "+node_id)


func _native_verify_scan(t: Train, scan: PackedFloat64Array) -> void:
	_native_live=false
	var envelope: Dictionary=AutomaticControl.speed_envelope(self,t)
	var ns:=next_signal(t)
	var wrong:=[]
	if envelope.horizon!=scan[0]:wrong.append("horizon")
	if distance_to_buffer(t,envelope.horizon)!=scan[1]:wrong.append("buffer")
	if ns.is_empty()!=(scan[2]<0.0):wrong.append("signal")
	elif not ns.is_empty():
		if ns.id!=_native_signal_ids[int(scan[2])] or ns.distance!=scan[3]:wrong.append("signal")
		if is_red(ns.id)!=(scan[4]>0.0):wrong.append("signal aspect")
	if _distance_to_red(t,envelope.horizon)!=scan[5]:wrong.append("red")
	if _distance_to_obstruction(t,envelope.horizon)!=scan[6]:wrong.append("obstruction")
	if envelope.target!=scan[7]:wrong.append("target")
	if envelope.must_brake!=(scan[8]>0.0):wrong.append("must_brake")
	_native_live=true
	if not wrong.is_empty():_native_mismatch("drive_scan %s: %s" % [t.id,", ".join(wrong)])


func _event(kind: String, text: String, train_id: String = "") -> void:
	_event_seq += 1
	events.append({seq = _event_seq, t = time, clock = clock_seconds(), kind = kind, text = text, train = train_id})
	if events.size() > 50:
		events.pop_front()


static func _key(edge: String, dir: int) -> String:
	# Same text as "%s|%d" % [edge, dir]; concatenation is much cheaper.
	if dir==1:return edge+"|1"
	if dir==-1:return edge+"|-1"
	return "%s|%d" % [edge, dir]
