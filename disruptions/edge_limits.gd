extends RefCounted
## Brings the native track mirror and the forecasts up to date after limits on track have
## changed, without building either anew. Building them costs one step of some 85 ms on the
## shipped map (5 000 pieces of track walked twice in script); what differs is a few
## numbers in one list. The lists that do not change are kept here: they are made a slice
## a second after the disruptions are chosen, so that no step pays for them all.
## The answers are the ones of a mirror and a forecast built anew (tests/test_slow_orders.gd).
const NativeCore := preload("res://sim/native_core.gd")
const SLICE := 600 # pieces of track looked at in one simulated second

# The mirror's (NativeCore.build), in the graph's order.
var _ids := PackedStringArray()
var _at := {}
var _a := PackedInt32Array()
var _b := PackedInt32Array()
var _lengths := PackedFloat64Array()
var _speeds := PackedFloat64Array()
var _allowed := PackedInt32Array()
var _hashes := PackedInt64Array()
var _nodes := {}
var _edge_keys: Array = []
# The forecast's (DispatchForecast._build_native), in its topology's order.
var _topology: Dictionary = {}
var _f_ids := PackedStringArray()
var _f_at := {}
var _f_lengths := PackedFloat64Array()
var _f_limits := PackedFloat64Array()
var _f_offsets := PackedInt32Array()
var _f_states := PackedInt32Array()
var _f_done := 0

## A slice of the lists, while there is something left to make. Once a simulated second.
func prepare(w: RailWorld) -> void:
	if not RailWorld.native_core or not NativeCore.available(): return
	if not _track(w, SLICE): return
	if _speeds.size() < _ids.size(): _read_speeds(w, SLICE)
	else: _forecast(_worker(w), SLICE)

## The speeds of the mirror's list, `most` pieces further. What changes later is told by tell_mirror(),
## or everything is read again (timed_limits_changed()).
func _read_speeds(w: RailWorld, most: int) -> void:
	for i in range(_speeds.size(), mini(_ids.size(), _speeds.size() + most)): _speeds.append(float(w.graph.edges[_ids[i]].speed_limit))

static func _worker(w: RailWorld): return w.dispatcher().predictive._worker

## The mirror's lists, `most` pieces further. True when they are complete.
func _track(w: RailWorld, most: int) -> bool:
	var g := w.graph
	if _edge_keys.size() != g.edges.size() or _nodes.size() != g.nodes.size():
		_edge_keys = g.edges.keys()
		_nodes = {}
		for id in g.nodes: _nodes[id] = _nodes.size()
		_ids.clear(); _at.clear(); _a.clear(); _b.clear(); _lengths.clear(); _speeds.clear(); _allowed.clear(); _hashes.clear()
	var until := mini(_edge_keys.size(), _ids.size() + most)
	for i in range(_ids.size(), until):
		var id = _edge_keys[i]
		var e: Dictionary = g.edges[id]
		_at[id] = i
		_ids.append(id); _a.append(_nodes[e.a]); _b.append(_nodes[e.b]); _lengths.append(float(e.length))
		_allowed.append(int(e.allowed_dir)); _hashes.append(str(id).hash())
	return until == _edge_keys.size()

func _forecast(worker, most: int) -> bool:
	if worker == null: return false
	if not is_same(worker._topology, _topology):
		_topology = worker._topology
		_f_ids = PackedStringArray(_topology.edges.keys())
		_f_at.clear(); _f_lengths.clear(); _f_limits.clear(); _f_states.clear(); _f_done = 0
		for id in _f_ids: _f_at[id] = _f_at.size()
		_f_offsets = PackedInt32Array([0])
		return false
	var until := mini(_f_ids.size(), _f_done + most)
	for i in range(_f_done, until):
		var e: Dictionary = _topology.edges[_f_ids[i]]
		_f_lengths.append(float(e.length)); _f_limits.append(float(e.limit))
		for direction in ["-1", "1"]:
			for next: Dictionary in e.next[direction]:
				if _f_at.has(next.edge): _f_states.append(_f_at[next.edge] * 2 + (1 if next.dir == 1 else 0))
			_f_offsets.append(_f_states.size())
	_f_done = until
	return until == _f_ids.size()

## RailWorld.apply_timed_limits has written limits of its own.
func timed_limits_changed() -> void: _speeds.clear()

## The limits of `changed` edges are written: tell the mirror. Between steps only.
func tell_mirror(w: RailWorld, changed: Array) -> void:
	if w._core != null and NativeCore.topology(w) != w._native_topology: w._core = null
	if w._core == null: # built from the graph at the next step; the speeds here are read again
		_speeds.clear()
		return
	while not _track(w, 1 << 30): pass
	for edge: String in changed:
		if _at[edge] < _speeds.size(): _speeds[_at[edge]] = float(w.graph.edges[edge].speed_limit)
	_read_speeds(w, 1 << 30)
	# set_edges also forgets the list of claimed track, by which old claims are taken off (and who
	# stands where, which every step copies). So first the claims of roads given up since the last
	# step go, by that list: they would stay for good. After it the list is found again from the
	# roads, and the claims are made as a step makes them.
	w._core.rebuild_index(false)
	w._core.set_edges(_ids, _a, _b, _lengths, _speeds, _allowed, _hashes)
	w._core.rebuild_claims()
	w._core.rebuild_index(false)

## The forecast's own copy of the limits. Not while a forecast is being made from it.
func tell_forecast(w: RailWorld, changed: Array, all: bool) -> void:
	var worker = _worker(w)
	if worker == null: return # makes its copy when it starts
	var topology: Dictionary = worker._topology
	if all:
		# Mostly none is another: at the start of a journey the limits of the hour are written once more as they were.
		changed = []
		for edge: String in topology.edges:
			if topology.edges[edge].limit != w.graph.edges[edge].speed_limit: changed.append(edge)
		if changed.is_empty() and topology.has("native_forecast"): return
	# What has been read ahead goes with it, also while the forecast has no native form yet: later only what changes is written.
	var read: bool = is_same(topology, _topology)
	for edge: String in changed:
		if not topology.edges.has(edge): continue
		topology.edges[edge].limit = w.graph.edges[edge].speed_limit
		if read and _f_at.has(edge) and _f_at[edge] < _f_limits.size(): _f_limits[_f_at[edge]] = float(topology.edges[edge].limit)
	if not topology.has("native_forecast"): return
	while not _forecast(worker, 1 << 30): pass
	var made: RefCounted = ClassDB.instantiate(&"RailForecast")
	made.setup(_f_ids, _f_lengths, _f_limits, _f_offsets, _f_states)
	topology.native_forecast = made
