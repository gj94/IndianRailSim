extends RefCounted
## Render-time railway position, one physics tick behind simulation.
## Samples distance along the occupied route: wheels stay on rails through curves
## and edge boundaries. Simulation and its reservations are never interpolated.
var train: Train
var graph: TrackGraph
var coordinate_origin := Vector3.ZERO
var _route: Train
var _current_path: Array = []
var _current_s := 0.0
var _current_odometer := 0.0
var _current_cab := 1
var _before_path: Array = []
var _before_s := 0.0
var _before_odometer := 0.0
var _before_cab := 1
var _distance := 0.0
var _lag := 0.0
## The train as it was last looked at here, and (between `hold` and `take_up`) the
## state after a step whose movement is not shown yet.
var _seen_path: Array = []
var _seen_s := 0.0
var _seen_odometer := 0.0
var _seen_cab := 1
var _after := {}
var _points := {}
var _point_origin := Vector3.ZERO

func _init(t: Train, g: TrackGraph) -> void:
	train = t
	graph = g
	_route = Train.new(t.id, t.length)
	reset()

func reset() -> void:
	_after = {}
	_show({path=train.path.duplicate(true), s=train.head_s, odometer=train.odometer, cab=train.cab_end})
	_seen_path = _current_path; _seen_s = _current_s; _seen_odometer = _current_odometer; _seen_cab = _current_cab

## The shown position becomes `state`, at rest.
func _show(state: Dictionary) -> void:
	_points.clear()
	_segments_valid=false
	version+=1
	_current_path = state.path
	_current_s = state.s
	_current_odometer = state.odometer
	_current_cab = state.cab
	_route.path = _current_path.duplicate(true)
	_route.head_s = _current_s
	_route.length = train.length
	_distance = 0.0
	_lag = 0.0

func begin_tick() -> void:
	_before_path = train.path.duplicate(true)
	_before_s = train.head_s
	_before_odometer = train.odometer
	_before_cab = train.cab_end

func end_tick() -> void:
	hold()
	take_up()

## The step has run: note where the train is now, without showing it yet. The
## game steps the railway while a frame is drawn and shows that step's movement
## only from the next step on (main.gd `_step_loop`), so that what is drawn stays
## one even sweep.
func hold() -> void:
	_after = {path=train.path.duplicate(true), s=train.head_s, odometer=train.odometer, cab=train.cab_end}
	_seen_path = _after.path; _seen_s = _after.s; _seen_odometer = _after.odometer; _seen_cab = _after.cab

## Show the movement of the step noted by `hold`.
func take_up() -> void:
	if _after.is_empty():
		return
	var after := _after
	_after = {}
	_show(after)
	var travelled: float = after.odometer - _before_odometer
	if _before_path.is_empty() or after.cab != _before_cab or travelled < 0.0 or travelled > 40.0:
		return
	# Retain the old tail edge for the fraction of the tick before it cleared.
	# Never re-query current point settings for a route the train already took.
	for overlap in range(mini(_route.path.size(), _before_path.size()), 0, -1):
		if _route.path.slice(_route.path.size() - overlap) == _before_path.slice(0, overlap):
			_route.path.append_array(_before_path.slice(overlap))
			_segments_valid=false
			version+=1
			break
	var past := _route.locate_behind(graph, travelled)
	var before: Dictionary = _before_path[0]
	var anchor: Vector3 = graph.nodes[graph.edges[before.edge].a].pos
	if past.dir != before.dir or graph.position_relative(past.edge,past.s,anchor).distance_to(graph.position_relative(before.edge,_before_s,anchor)) > .01:
		reset()
		return # Teleport/reversal: snap instead of sweeping across unrelated track.
	_distance = travelled
	_lag = travelled

func _sync_external_change() -> void:
	if train.odometer != _seen_odometer or train.head_s != _seen_s or train.cab_end != _seen_cab or train.path != _seen_path:
		reset() # Direct test placement, scenario changes and cab reversal.

func sample(fraction: float) -> void:
	_sync_external_change()
	var lag:=_distance * (1.0 - clampf(fraction, 0.0, 1.0))
	if lag!=_lag:_points.clear()
	_lag=lag

func locate(back: float) -> Dictionary:
	_sync_external_change()
	return _route.locate_behind(graph, back + _lag)

func point(back: float) -> Vector3:
	_sync_external_change()
	if _point_origin!=coordinate_origin:
		_points.clear();_point_origin=coordinate_origin
	if not _points.has(back):
		var loc := _route.locate_behind(graph,back+_lag)
		_points[back]=graph.position_relative(loc.edge, loc.s, coordinate_origin)
	return _points[back]

func odometer() -> float:
	_sync_external_change()
	return _current_odometer - _lag

## The shown route as plain arrays, for many look-ups a frame (points_into, locate_into):
## the same walk as Train.locate_behind on `_route`, without its dictionaries.
var _segments_valid := false
## Grows whenever the shown route changes (a view's poses then change too).
var version := 0
var _seg_edges := PackedStringArray()
var _seg_dirs := PackedInt32Array()
var _seg_avail := PackedFloat64Array()
var _seg_from := PackedFloat64Array()
var _seg_data: Array = []

func _segments() -> void:
	if _segments_valid: return
	_segments_valid=true
	var path: Array=_route.path
	var n:=path.size()
	_seg_edges.resize(n);_seg_dirs.resize(n);_seg_avail.resize(n);_seg_from.resize(n);_seg_data.resize(n)
	for i in n:
		var seg: Dictionary=path[i]
		_seg_edges[i]=seg.edge;_seg_dirs[i]=seg.dir;_seg_data[i]=graph.edges[seg.edge]
		_seg_avail[i]=absf(_route.head_s-graph.entry_s(seg.edge,seg.dir)) if i==0 else float(graph.edges[seg.edge].length)
		_seg_from[i]=_route.head_s if i==0 else graph.exit_s(seg.edge,seg.dir)

## point() for every distance in `backs` at once, into `out` (same positions, one sync).
func points_into(backs: PackedFloat64Array,out: PackedVector3Array) -> void:
	_sync_external_change()
	_segments()
	var n:=_seg_avail.size()
	if n==0:
		out.resize(0);return
	out.resize(backs.size())
	var last:=n-1
	for k in backs.size():
		var remaining: float=backs[k]+_lag
		var i:=0
		while remaining>_seg_avail[i] and i<last:
			remaining-=_seg_avail[i];i+=1
		out[k]=_relative(i,_seg_from[i]-_seg_dirs[i]*minf(remaining,_seg_avail[i]))

## locate() for every distance in `backs` at once: {edge, dir, s} each, as locate() gives.
func locate_into(backs: Array,out: Array) -> void:
	_sync_external_change()
	_segments()
	out.resize(backs.size())
	var n:=_seg_avail.size()
	if n==0:
		out.fill({});return
	var last:=n-1
	for k in backs.size():
		var remaining: float=float(backs[k])+_lag
		var i:=0
		while remaining>_seg_avail[i] and i<last:
			remaining-=_seg_avail[i];i+=1
		out[k]={edge=_seg_edges[i],dir=_seg_dirs[i],s=_seg_from[i]-_seg_dirs[i]*minf(remaining,_seg_avail[i])}

## TrackGraph.position_relative on segment `index`'s edge, with the edge already in hand.
func _relative(index: int,s: float) -> Vector3:
	var e: Dictionary=_seg_data[index]
	if not e.has("local_points"): return graph.position(_seg_edges[index],s)-coordinate_origin
	var cum: PackedFloat32Array=e.cum
	var i:=clampi(cum.bsearch(clampf(s,0.0,e.length))-1,0,cum.size()-2)
	var length: float=cum[i+1]-cum[i]
	var weight:=clampf((s-cum[i])/length,0,1) if length>0 else 0.0
	var points=e.local_points
	var p: Vector3=points[i].lerp(points[i+1],weight)
	var origin: Array=e.metric_origin
	return Vector3(float(origin[0])-float(coordinate_origin.x)+float(p.x),
		float(origin[1])-float(coordinate_origin.y)+float(p.y),float(origin[2])-float(coordinate_origin.z)+float(p.z))
