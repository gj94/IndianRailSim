extends RefCounted
## How far a render placement stands from the tracks near it (docs/lineside-clearance.md),
## without an index of the whole railway: the tracks a few nodes from the given ones
## (a station's roads and their throats, a platform road's converging neighbours), cut to
## the segments within `radius` of `centre`. Absolute coordinates. Rendering only;
## builder threads make their own.
var _a := PackedVector2Array()
var _b := PackedVector2Array()
var _owner := PackedStringArray()

## `seeds`: edge ids; `depth`: how many nodes out to look for more tracks.
func _init(graph, seeds: Array, depth: int=2, centre: Vector3=Vector3.ZERO, radius: float=INF) -> void:
	var found:={}
	var frontier:=[]
	for id in seeds:
		if graph.edges.has(id) and not found.has(id):found[id]=true;frontier.append(id)
	for level in depth:
		var next:=[]
		for id in frontier:
			var e: Dictionary=graph.edges[id]
			for node in [e.a,e.b]:
				if not graph.nodes.has(node):continue
				for other in graph.nodes[node].edges:
					if not found.has(other):found[other]=true;next.append(other)
		frontier=next
	var c:=Vector2(centre.x,centre.z)
	for id: String in found:
		var pts: PackedVector3Array=graph.edges[id].points
		for i in range(1,pts.size()):
			var a:=Vector2(pts[i-1].x,pts[i-1].z);var b:=Vector2(pts[i].x,pts[i].z)
			if radius<INF and Geometry2D.get_closest_point_to_segment(c,a,b).distance_to(c)>radius:continue
			_a.append(a);_b.append(b);_owner.append(id)

## Metres from p to the nearest track centre line (INF with none), leaving out `skip`.
func nearest(p: Vector3, skip: String="") -> float:
	var q:=Vector2(p.x,p.z)
	var best:=INF
	for i in _a.size():
		if not skip.is_empty() and _owner[i]==skip:continue
		var d:=q.distance_squared_to(Geometry2D.get_closest_point_to_segment(q,_a[i],_b[i]))
		if d<best:best=d
	return sqrt(best)

## Whether every point keeps `metres` from every track (but `skip`).
func clear(points: Array, metres: float, skip: String="") -> bool:
	for p: Vector3 in points:
		if nearest(p,skip)<metres:return false
	return true
