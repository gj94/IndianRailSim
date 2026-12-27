extends RefCounted
## When an AI-driven train sounds its horn, as Indian Railways drivers do
## (docs/horn-practice.md): intermittent long blasts from the W/L board to a level
## crossing, through a station run through without stopping, approaching a tunnel
## portal; one blast entering a platform to stop; one long blast after two minutes
## held at a signal out in the section. The departure calls are the simulation's
## (sim/departure_cues.gd) and are left to it.
##
## Presentation only: it reads the railway (positions, speeds, the way ahead as the
## points lie, booked calls) and the render-only maps of level crossings and tunnels,
## and says when a blast is due. It writes nothing into the world and is not saved;
## a restored game simply starts afresh (past places are not sounded again).
##
## Cost: the way ahead (HORIZON metres) is followed when a train is first heard,
## when its head moves onto another piece of track, when its call changes, and
## after REWALK metres; at most WALKS_PER_POLL walks a poll. Between walks a poll
## is a comparison of the odometer with the next blast's place.
const PoolJob := preload("res://game/pool_job.gd")

const Frames := preload("res://sim/line_frames.gd")
const CROSSINGS_PATH := "res://data/terrain/level_crossings.json"
const TUNNELS_PATH := "res://data/terrain/tunnels.json"

const HORIZON := 1400.0        # metres of the way ahead followed in one walk
const REWALK := 400.0          # walk again after this far even on one long piece of track
const MAX_EDGES := 80
const STALE := 150.0           # metres past its place, a blast not yet sounded is dropped
const SLACK := 30.0            # a place passed by less than this at a walk still sounds
const FORGET := 4000.0         # a sounded place is forgotten this far on (a train may come back)
const BOARD := 600.0           # W/L board before a level crossing when the map has none (IRPWM)
const ON_TRACK := 45.0         # a crossing's mapped point lies within this of the track walked
const LC_SECOND := 300.0       # second blast this far before the crossing (board far enough)
const LC_LAST := 80.0          # last blast as the engine nears the crossing
const THROUGH_AT := [500.0, 250.0, 0.0]   # before the station's centre, running through
const ARRIVE_AT := 350.0       # before the station's centre, arriving to stop
const TUNNEL_AT := [250.0, 20.0]          # before the portal (W board, then entering)
const HELD_SECONDS := 120.0    # standing at a signal in the section this long: one long blast
const LONG := 0.0              # length 0: the whole recorded blast (horn_1.ogg, 1.9 s)
const SHORT := .7
const MOVING := 1.0            # m/s: a train slower than this sounds nothing on the move
const THROUGH_SPEED := 10.0 / 3.6
const ARRIVE_SPEED := 15.0 / 3.6
## Between two blasts of one train (real seconds): the recorded blast and a breath.
const GAP_MS := 2400
## A blast that cannot start within this of its place is dropped, not queued up.
const LATE_MS := 4000
const WALKS_PER_POLL := 1

var crossings: Array = []      # sorted by chainage: {c, id, number, point: Vector2, boards: [Vector2]}
var tunnels: Array = []        # {start, end, id, name}
var _stations: Array = []      # sorted by chainage: {c, code, slot}
var _roads := {}               # platform road -> station code
var _indexed_for: RailWorld
var _states := {}              # train id -> State
var _walks := 0
var _loading := -1
var _loaded := {}
var ready := false
var walk_worst_us := 0         # for checks: the slowest walk so far

class State:
	var blasts: Array = []      # {at (odometer), key, kind, place, length, min_speed}, sorted by `at`
	var next := 0
	var walked_at := -INF       # odometer of the last walk
	var head := ""              # head edge at the last walk
	var head_dir := 0
	var call := -1              # the call being made for at the last walk (_call_key)
	var sounded := {}           # key -> odometer when sounded or passed
	var last_ms := -1000000
	var waiting_since := -1     # ms a due blast has waited for the gap
	var held_since := -1.0      # clock seconds standing at a signal in the section
	var held_sounded := false
	var train: Train

## Reads both maps. Pure file and JSON work: safe on a worker thread, done once.
static func read_maps() -> Dictionary:
	var out := {crossings = [], tunnels = []}
	if FileAccess.file_exists(CROSSINGS_PATH):
		var data = JSON.parse_string(FileAccess.get_file_as_string(CROSSINGS_PATH))
		if data is Dictionary:
			var number := 0
			for row: Dictionary in data.get("crossings", []):
				number += 1
				var p: Array = row.point
				var boards: Array = []
				for board: Dictionary in row.get("boards", []):
					boards.append(Vector2(float(board.point[0]) - float(p[0]), float(board.point[2]) - float(p[2])))
				out.crossings.append({c = float(row.km) * 1000.0, id = str(row.id), number = int(row.get("number", number)),
					point = Vector2(float(p[0]), float(p[2])), boards = boards})
	if FileAccess.file_exists(TUNNELS_PATH):
		var data = JSON.parse_string(FileAccess.get_file_as_string(TUNNELS_PATH))
		if data is Dictionary:
			for row: Dictionary in data.get("tunnels", []):
				out.tunnels.append({start = float(row.start), end = float(row.end), id = str(row.id), name = str(row.get("name", row.id))})
	out.crossings.sort_custom(func(a, b): return a.c < b.c)
	return out

func set_maps(maps: Dictionary) -> void:
	crossings = maps.get("crossings", [])   # sorted by chainage (read_maps)
	tunnels = maps.get("tunnels", [])
	_states.clear()
	ready = true

## Reads the maps on a worker; true once they are in. Call every poll until then.
func prepare() -> bool:
	if ready: return true
	if _loading < 0:
		_loading = PoolJob.add_task(func(): _loaded = read_maps(), false, "horn practice maps")
		return false
	if not PoolJob.is_task_completed(_loading): return false
	PoolJob.wait_for_task_completion(_loading)
	set_maps(_loaded)
	_loaded = {}
	return true

## Indexes the world's stations ahead of play (call behind the loading screen).
func warm(world: RailWorld) -> void:
	if ready: _index(world)

func forget(id: String) -> void:
	_states.erase(id)

func _index(world: RailWorld) -> void:
	if _indexed_for == world: return
	_indexed_for = world
	_states.clear()
	_stations.clear(); _roads.clear()
	for station: Dictionary in world.stations:
		if not station.has("s"): continue
		_stations.append({c = float(station.s), code = str(station.code), slot = Frames.slot(float(station.s))})
		for road: String in station.get("platform_tracks", []): _roads[road] = str(station.code)
	_stations.sort_custom(func(a, b): return a.c < b.c)

## Begin a new poll round (bounds the walks done in it).
func begin() -> void:
	_walks = 0

## The blast due now for `t`, or {}. `heard`: the train is near enough to be heard
## (only heard trains are looked at). `now_ms`: real milliseconds (the blasts play
## in real time whatever the simulation rate). A returned blast is
## {kind, place, length (0 = the whole recorded blast), key}.
func poll(world: RailWorld, t: Train, heard: bool, now_ms: int) -> Dictionary:
	if not ready or t == null: return {}
	_index(world)
	if not heard or t.lifecycle != "active" or t.path.is_empty():
		_states.erase(t.id)
		return {}
	var state: State = _states.get(t.id)
	if state == null or state.train != t:
		state = State.new(); state.train = t
		_states[t.id] = state
	var clock := world.clock_seconds()
	var held := _held(world, t, state, clock)
	if not held.is_empty():
		return _sound(state, held, now_ms) if t.automatic else {}
	var head: Dictionary = t.path[0]
	var call := _call_key(t)
	if (head.edge != state.head or int(head.dir) != state.head_dir or call != state.call or t.odometer - state.walked_at > REWALK) and _walks < WALKS_PER_POLL:
		_walks += 1
		var began := Time.get_ticks_usec()
		_walk(world, t, state)
		walk_worst_us = maxi(walk_worst_us, Time.get_ticks_usec() - began)
		state.head = head.edge; state.head_dir = int(head.dir); state.call = call
	# Forget places long behind.
	if state.sounded.size() > 24:
		for key in state.sounded.keys():
			if t.odometer - float(state.sounded[key]) > FORGET: state.sounded.erase(key)
	while state.next < state.blasts.size():
		var blast: Dictionary = state.blasts[state.next]
		if t.odometer < float(blast.at): return {}
		# Long past its place (a time skip, a jump between trains): not sounded late.
		if state.sounded.has(blast.key) or t.odometer - float(blast.at) > STALE:
			state.sounded[blast.key] = t.odometer
			state.next += 1; continue
		# Due. The departure calls are the simulation's: wait for them to finish.
		if t.horn_ready_at >= 0.0 and clock < t.horn_ready_at + .5 and absf(t.speed) < 3.0:
			return {}
		# Standing on its place (at a stop, at a signal) it waits to move off;
		# creeping by slower than the blast's speed it is left out.
		if t.automatic and absf(t.speed) < .3: return {}
		var drop: bool = not t.automatic or absf(t.speed) < float(blast.min_speed)
		if not drop and now_ms - state.last_ms < GAP_MS:
			if state.waiting_since < 0: state.waiting_since = now_ms
			if now_ms - state.waiting_since < LATE_MS: return {}
			drop = true
		state.sounded[blast.key] = t.odometer
		state.next += 1
		state.waiting_since = -1
		if drop: continue
		state.last_ms = now_ms
		return blast
	return {}

func _sound(state: State, blast: Dictionary, now_ms: int) -> Dictionary:
	if now_ms - state.last_ms < GAP_MS: return {}
	state.last_ms = now_ms
	return blast

## Standing at a signal out in the section (not at a booked stop, not on a
## platform road): one long blast after HELD_SECONDS, once a hold.
func _held(_world: RailWorld, t: Train, state: State, clock: float) -> Dictionary:
	var standing: bool = absf(t.speed) < .2
	var tt = t.timetable
	var at_call: bool = tt != null and not tt.complete() and tt.at_stop
	if not standing or at_call or _roads.has(t.path[0].edge) or t.depot.size() > 0:
		state.held_since = -1.0; state.held_sounded = false
		return {}
	if state.held_since < 0.0: state.held_since = clock
	if state.held_sounded or clock - state.held_since < HELD_SECONDS: return {}
	state.held_sounded = true
	return {kind = "held", place = "held at a signal", length = LONG, key = "held"}

func _call_key(t: Train) -> int:
	var tt = t.timetable
	if tt == null: return -1
	return int(tt.index) * 4 + (2 if tt.at_stop else 0) + (1 if tt.complete() else 0)

## Station codes of the call being made for (arriving: a blast entering the
## platform) and of the one just made (not sounded again on leaving it).
func _calls(t: Train) -> Dictionary:
	var tt = t.timetable
	if tt == null or tt.stops.is_empty() or tt.complete(): return {next = "", here = "", block = "", dir = 0, s = 0.0}
	var next_i: int = tt.index + 1 if tt.at_stop else tt.index
	var here_i: int = tt.index if tt.at_stop else tt.index - 1
	var next := ""
	var here := ""
	if next_i >= 0 and next_i < tt.stops.size(): next = _road_code(str(tt.stops[next_i].block))
	if here_i >= 0 and here_i < tt.stops.size(): here = _road_code(str(tt.stops[here_i].block))
	var out := {next = next, here = here, block = "", dir = 0, s = 0.0}
	if not next.is_empty():
		out.block = str(tt.stops[next_i].block); out.dir = int(tt.stops[next_i].direction); out.s = float(tt.stops[next_i].s)
	return out

func _road_code(road: String) -> String:
	return str(_roads.get(road, road.get_slice("_P", 0)))

## Follows the way ahead as the points lie and lays out this train's blasts, as
## odometer readings, replacing the last walk's (places already sounded stay so).
func _walk(world: RailWorld, t: Train, state: State) -> void:
	var graph := world.graph
	var blasts: Array = []
	var seen := {}
	var calls := _calls(t)
	var cur: Dictionary = t.path[0]
	var from_s: float = t.head_s
	var travelled := 0.0
	var stop_at := INF          # where the head stops at the call ahead, if within the walk
	for _i in MAX_EDGES:
		if cur.edge == calls.block and int(cur.dir) == int(calls.dir) and not is_finite(stop_at):
			stop_at = travelled + maxf(0.0, (float(calls.s) - from_s) * int(cur.dir))
		var e: Dictionary = graph.edges[cur.edge]
		var to_s: float = graph.exit_s(cur.edge, cur.dir)
		var length: float = e.length
		if e.has("chainage_start") and length > 0.0:
			var cs: float = e.chainage_start
			var ce: float = e.chainage_end
			var c_from: float = lerpf(cs, ce, from_s / length)
			var c_to: float = lerpf(cs, ce, to_s / length)
			var lo := minf(c_from, c_to)
			var hi := maxf(c_from, c_to)
			if hi - lo > .01:
				var per_m: float = absf(c_to - c_from) / absf(to_s - from_s)
				# Level crossings on this piece of track.
				var k := _first(crossings, lo)
				while k < crossings.size() and float(crossings[k].c) <= hi:
					var lc: Dictionary = crossings[k]
					k += 1
					if seen.has(lc.id): continue
					var s_at: float = from_s + (to_s - from_s) * (float(lc.c) - c_from) / (c_to - c_from)
					var p: Vector3 = graph.position(cur.edge, s_at)
					if Vector2(p.x, p.z).distance_to(lc.point) > ON_TRACK: continue
					seen[lc.id] = true
					var ahead: float = travelled + absf(s_at - from_s)
					var heading: Vector3 = graph.tangent(cur.edge, s_at, cur.dir)
					var lead := _board(lc, Vector2(heading.x, heading.z))
					_crossing(blasts, t, lc, ahead, lead, stop_at)
				# Stations: run through, or arriving to stop.
				var slot := Frames.slot(lo)
				var j := _first(_stations, lo)
				while j < _stations.size() and float(_stations[j].c) <= hi:
					var station: Dictionary = _stations[j]
					j += 1
					if station.slot != slot or seen.has(station.code) or station.code == calls.here: continue
					seen[station.code] = true
					var ahead: float = travelled + absf(float(station.c) - c_from) / per_m
					if station.code == calls.next:
						_add(blasts, t, ahead - ARRIVE_AT, "st:%s:arrive" % station.code, "arriving to stop", station.code, ARRIVE_SPEED)
					else:
						for n in THROUGH_AT.size():
							_add(blasts, t, ahead - THROUGH_AT[n], "st:%s:%d" % [station.code, n], "running through", station.code, THROUGH_SPEED)
				# Tunnel portals: the end reached first.
				for tunnel: Dictionary in tunnels:
					if seen.has(tunnel.id) or Frames.slot(tunnel.start) != slot: continue
					var portal: float = tunnel.start if c_to > c_from else tunnel.end
					if portal < lo or portal > hi: continue
					seen[tunnel.id] = true
					var ahead: float = travelled + absf(portal - c_from) / per_m
					for n in TUNNEL_AT.size():
						_add(blasts, t, ahead - TUNNEL_AT[n], "tn:%s:%d" % [tunnel.id, n], "tunnel", str(tunnel.name), MOVING)
		travelled += absf(to_s - from_s)
		if travelled > HORIZON: break
		var onward := graph.next(cur.edge, cur.dir)
		if onward.is_empty(): break
		cur = {edge = onward.edge, dir = onward.dir}
		from_s = graph.entry_s(cur.edge, cur.dir)
	blasts.sort_custom(func(a, b): return a.at < b.at)
	state.blasts = blasts
	state.next = 0
	state.walked_at = t.odometer

## The blasts for one level crossing `ahead` metres on with its board `lead` before
## it: at the board, half way (a far board), and as the engine nears the crossing.
## A crossing just beyond the stop being made for is whistled for on moving off
## again, after the departure calls, not while running in to the stop; one first
## seen with every blast place behind (inside the board) gets one blast at once.
func _crossing(blasts: Array, t: Train, lc: Dictionary, ahead: float, lead: float, stop_at: float) -> void:
	var place := "LC %d" % lc.number
	var marks := [[lead, "board"]]
	if lead >= LC_SECOND + 150.0: marks.append([LC_SECOND, "mid"])
	marks.append([LC_LAST, "near"])
	var laid := 0
	for mark in marks:
		var at: float = ahead - float(mark[0])
		if at < -SLACK: continue
		if stop_at < ahead and at < stop_at: continue
		_add(blasts, t, at, "lc:%s:%s" % [lc.id, mark[1]], "level crossing", place, MOVING)
		laid += 1
	if laid == 0 and ahead > 10.0:
		var at := stop_at + 5.0 if stop_at < ahead else 0.0
		_add(blasts, t, at, "lc:%s:near" % lc.id, "level crossing", place, MOVING)

## Index of the first entry of `sorted` (by `c`) at or beyond chainage `c`.
static func _first(sorted: Array, c: float) -> int:
	var a := 0
	var b := sorted.size()
	while a < b:
		var m := (a + b) >> 1
		if float(sorted[m].c) < c: a = m + 1
		else: b = m
	return a

func _add(blasts: Array, t: Train, ahead: float, key: String, kind: String, place: String, min_speed: float) -> void:
	# A place already passed when first seen is not sounded late.
	if ahead < -SLACK: return
	blasts.append({at = t.odometer + maxf(ahead, 0.0), key = key, kind = kind, place = place, length = LONG, min_speed = min_speed})

## Distance of the W/L board before the crossing for a train heading `heading`:
## the mapped board on the approach side, else the IRPWM 600 m.
static func _board(lc: Dictionary, heading: Vector2) -> float:
	var best := 0.0
	for offset: Vector2 in lc.boards:
		if offset.dot(heading) < 0.0: best = maxf(best, offset.length())
	return best if best > 50.0 else BOARD

## For the probe and tests: the blasts laid out for `t` at its last walk.
func planned(id: String) -> Array:
	var state: State = _states.get(id)
	return state.blasts if state != null else []
