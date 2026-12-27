extends RefCounted
## Exact railway-segment clearance in a small spatial index; rendering only.
const CELL := 64.0
## Kept by the native library (tools/native/railcore/src/rail_ground.cpp RailTracks); `bins`
## and `segments` are the script's own store, used only without it.
const Native := preload("res://sim/native_core.gd")
var bins := {}
var segments := []
var _native: RefCounted
## The whole railway's index, made once for each railway: seven places ask for it.
static var _known := {} # the graph's instance id -> index
static var _lock := Mutex.new()
static func of(graph):
	var key: int=graph.get_instance_id()
	_lock.lock()
	if not _known.has(key):
		while _known.size()>=2:_known.erase(_known.keys()[0])
		_known[key]=load("res://game/scenery_clearance.gd").new(graph)
	var found=_known[key]
	_lock.unlock()
	return found
func _init(graph=null) -> void:
	if Native.scenery():
		_native=ClassDB.instantiate(&"RailTracks")
		if graph!=null:
			for edge in graph.edges.values():_native.add_line(PackedVector3Array(edge.points))
		return
	if graph==null: return
	for edge in graph.edges.values():
		for i in range(1,edge.points.size()):
			var a:=Vector2(edge.points[i-1].x,edge.points[i-1].z)
			var b:=Vector2(edge.points[i].x,edge.points[i].z)
			var index:=segments.size()
			segments.append([a,b])
			for x in range(floori(minf(a.x,b.x)/CELL),floori(maxf(a.x,b.x)/CELL)+1):
				for z in range(floori(minf(a.y,b.y)/CELL),floori(maxf(a.y,b.y)/CELL)+1):
					var cell:=Vector2i(x,z)
					if not bins.has(cell): bins[cell]=[]
					bins[cell].append(index)
## A segment's two ends, and the segments of a 64 m cell.
func segment(index: int) -> Array:
	if _native==null:return segments[index]
	var ends: PackedVector2Array=_native.segment(index)
	return [ends[0],ends[1]]
func cell(key: Vector2i) -> Array:
	return Array(_native.cell(key)) if _native!=null else bins.get(key,[])
## Segments near an area, each once: to be walked with `for`.
func candidates(area: Rect2):
	if _native!=null:return _native.candidates(area)
	var found:={}
	for x in range(floori(area.position.x/CELL),floori(area.end.x/CELL)+1):
		for z in range(floori(area.position.y/CELL),floori(area.end.y/CELL)+1):
			for index in bins.get(Vector2i(x,z),[]): found[index]=true
	return found
func clear_point(point: Vector3,metres: float) -> bool:
	if _native!=null:return _native.clear_point(point,metres)
	var p:=Vector2(point.x,point.z)
	for index in candidates(Rect2(p-Vector2.ONE*metres,Vector2.ONE*metres*2)):
		var s: Array=segments[index]
		if p.distance_squared_to(Geometry2D.get_closest_point_to_segment(p,s[0],s[1]))<metres*metres: return false
	return true
func clear_rect(rect: Rect2,margin: float=0.0) -> bool:
	var expanded:=rect.grow(margin)
	var corners:=[expanded.position,Vector2(expanded.end.x,expanded.position.y),expanded.end,Vector2(expanded.position.x,expanded.end.y)]
	for index in candidates(expanded):
		var s: Array=segment(index)
		if expanded.has_point(s[0]) or expanded.has_point(s[1]): return false
		for i in 4:
			if Geometry2D.segment_intersects_segment(s[0],s[1],corners[i],corners[(i+1)%4])!=null: return false
	return true
