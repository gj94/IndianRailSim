extends RefCounted
## W/L ("whistle, level crossing ahead") boards for the level crossings: on each approach,
## WARN metres before the crossing along the track trains run on that way, on the driver's
## left, clear of every track. Indian Railways runs on the left, so on a double line the
## trains each way use the track furthest to their left; on a single line both use the
## one track and get a board each side. Written into data/terrain/level_crossings.json by
## tools/maps/build_level_crossings.gd; render only.
const WARN := 600.0
## Tried in this order when the board at WARN would stand on a platform, in a station
## yard or between tracks: nearer the crossing first, then a little further, then (a
## station close before the crossing) down to 250 m.
const DISTANCES := [600.0,560.0,520.0,480.0,640.0,440.0,400.0,680.0,360.0,320.0,280.0,250.0]
## Metres from the track centre to the post, nearest first.
const OFFSETS := [3.4,3.9,4.4,5.0,5.6,6.2]
const STEP := 4.0
const BIN := 64.0
const CLEAR := 3.0
var graph
var segments := {}   # Vector2i -> [[a: Vector2, b: Vector2, y: float, edge: String, s at a, s at b]]

func _init(track_graph=null) -> void:
	if track_graph==null:return
	graph=track_graph
	for id: String in graph.edges:
		if "_DEPOT_" in id:continue
		var edge: Dictionary=graph.edges[id]
		var count:=maxi(1,ceili(edge.length/STEP))
		var last: Vector3=graph.position(id,0.0)
		for i in range(1,count+1):
			var p: Vector3=graph.position(id,edge.length*i/count)
			var a:=Vector2(last.x,last.z);var b:=Vector2(p.x,p.z)
			var box:=Rect2(a,Vector2.ZERO).expand(b)
			for x in range(floori(box.position.x/BIN),floori(box.end.x/BIN)+1):
				for z in range(floori(box.position.y/BIN),floori(box.end.y/BIN)+1):
					var key:=Vector2i(x,z)
					if not segments.has(key):segments[key]=[]
					segments[key].append([a,b,(last.y+p.y)*.5,id,edge.length*(i-1)/count,edge.length*i/count])
			last=p

## Where the segment a-b crosses a track: [{point, y, edge, s, track}].
func hits(a: Vector2, b: Vector2) -> Array:
	var out:=[];var seen:={}
	var box:=Rect2(a,Vector2.ZERO).expand(b)
	for x in range(floori(box.position.x/BIN),floori(box.end.x/BIN)+1):
		for z in range(floori(box.position.y/BIN),floori(box.end.y/BIN)+1):
			for s: Array in segments.get(Vector2i(x,z),[]):
				var hit=Geometry2D.segment_intersects_segment(a,b,s[0],s[1])
				if hit==null:continue
				var key:="%d,%d" % [roundi(hit.x*10),roundi(hit.y*10)]
				if seen.has(key):continue
				seen[key]=true
				var t: float=(hit-s[0]).length()/maxf(.0001,(s[1]-s[0]).length())
				out.append({point=hit,y=s[2],edge=s[3],s=lerpf(s[4],s[5],t),track=(s[1]-s[0]).normalized()})
	return out

## No track centre within `metres` of p.
func clear(p: Vector2, metres: float) -> bool:
	for x in range(floori((p.x-metres)/BIN),floori((p.x+metres)/BIN)+1):
		for z in range(floori((p.y-metres)/BIN),floori((p.y+metres)/BIN)+1):
			for s: Array in segments.get(Vector2i(x,z),[]):
				if p.distance_to(Geometry2D.get_closest_point_to_segment(p,s[0],s[1]))<metres:return false
	return true

## Follows the track `distance` metres from s on edge, travelling dir: {edge, s, dir}
## (dir: the way the walk was going on that edge), or {} past the end of the line.
func walk(edge: String, s: float, dir: int, distance: float) -> Dictionary:
	var left:=distance
	for i in 96:
		var to_end: float=absf(graph.exit_s(edge,dir)-s)
		if left<=to_end:return {edge=edge,s=s+dir*left,dir=dir}
		left-=to_end
		var next:=_next(edge,dir)
		if next.is_empty() or "_DEPOT_" in str(next.edge):return {}
		edge=next.edge;dir=next.dir;s=graph.entry_s(edge,dir)
	return {}

## The edge beyond `edge` leaving it in dir, either way along one-way lines (the walk goes
## against the traffic), through the points on their normal road.
func _next(edge: String, dir: int) -> Dictionary:
	var n: String=graph.exit_node(edge,dir)
	var out:=""
	if graph.switches.has(n):
		var sw: Dictionary=graph.switches[n]
		out=str(sw.normal) if edge==str(sw.trunk) else str(sw.trunk)
	else:
		for e in graph.nodes[n].edges:
			if e!=edge:out=e;break
	if out=="":return {}
	return {edge=out,dir=1 if graph.edges[out].a==n else -1}

static func platform(edge: String) -> bool:
	var at:=edge.rfind("_P")
	return at>=0 and edge.substr(at+2).is_valid_int()

## Boards for the crossing at `point` whose road runs along `road`, its gates `reach`
## metres either side: [{point: [x, y, z], forward: [x, z]}] (forward: the way the train
## runs as it passes the board). `allowed`: p (Vector3) -> false where a board may not
## stand (a station yard, say).
func boards(point: Vector2, road: Vector2, reach: float, allowed: Callable=Callable()) -> Array:
	var found:=hits(point-road*reach,point+road*reach)
	var out:=[]
	if found.is_empty():return out
	var t0: Vector3=graph.tangent(found[0].edge,float(found[0].s),1)
	for sense in [1.0,-1.0]:
		# One direction of travel in the world; each line's own edge may run either way.
		var way: Vector3=t0*sense
		var left0:=Vector3.UP.cross(way).normalized()
		var best:={};var most:=-INF
		for h: Dictionary in found:
			# Only tracks running across the road the same way as the first (not a siding's end).
			if absf(graph.tangent(h.edge,float(h.s),1).dot(t0))<.8:continue
			var lateral:=Vector2(left0.x,left0.z).dot(h.point)
			if best.is_empty() or lateral>most+.5:most=lateral;best=h
		if best.is_empty():continue
		var d:=1 if graph.tangent(best.edge,float(best.s),1).dot(way)>0 else -1
		var board:=_place(best.edge,float(best.s),d,allowed)
		if not board.is_empty():out.append(board)
	return out

## The first clear spot on the driver's left, WARN (or DISTANCES) metres back along the
## line from s on edge, for a train travelling dir there.
func _place(edge: String, s: float, d: int, allowed: Callable) -> Dictionary:
	for distance: float in DISTANCES:
		var at:=walk(edge,s,-d,distance)
		if at.is_empty() or platform(str(at.edge)):continue
		# The walk went against the traffic: the train runs the other way.
		var forward: Vector3=graph.tangent(at.edge,float(at.s),-int(at.dir))
		var p: Vector3=graph.position(at.edge,float(at.s))
		var left:=Vector3.UP.cross(forward).normalized()
		for offset: float in OFFSETS:
			var q: Vector3=p+left*offset
			if not clear(Vector2(q.x,q.z),CLEAR):continue
			if allowed.is_valid() and not allowed.call(q):continue
			return {point=[snappedf(q.x,.01),snappedf(p.y,.01),snappedf(q.z,.01)],forward=[snappedf(forward.x,.0001),snappedf(forward.z,.0001)]}
	return {}
