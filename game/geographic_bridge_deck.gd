extends RefCounted
## Actual track footprints own their bridge slabs. Shared chainage is not a
## common cross-section in a yard: diverging roads can be metres ahead/behind.
const HALF_WIDTH:=4.2
const DEPTH:=1.35        # what the wires' supports and the sounds take for a bridge without a type

static func strips(graph: TrackGraph,eid: String,lo: float,hi: float,origin: Vector3) -> Array:
	var e: Dictionary=graph.edges[eid]
	var cuts: Array[float]=[lo]
	for s in e.cum:
		if s>lo and s<hi:cuts.append(s)
	cuts.append(hi)
	var result:=[]
	for j in range(1,cuts.size()):
		var count:=maxi(1,ceili((cuts[j]-cuts[j-1])/8))
		for k in count:
			var sa:=lerpf(cuts[j-1],cuts[j],float(k)/count)
			var sb:=lerpf(cuts[j-1],cuts[j],float(k+1)/count)
			if sb-sa<.001:continue
			var a:=graph.position_relative(eid,sa,origin);var b:=graph.position_relative(eid,sb,origin)
			var ar:=side(graph,eid,sa);var br:=side(graph,eid,sb)
			var ring:=PackedVector2Array()
			for p in [a-ar*HALF_WIDTH,b-br*HALF_WIDTH,b+br*HALF_WIDTH,a+ar*HALF_WIDTH]:ring.append(Vector2(p.x,p.z))
			var bounds:=Rect2(ring[0],Vector2.ZERO)
			for p in ring:bounds=bounds.expand(p)
			result.append({ring=ring,bounds=bounds,a=a,b=b,ar=ar,br=br,lo=sa,hi=sb})
	return result

static func side(graph: TrackGraph,eid: String,s: float) -> Vector3:
	var before:=graph.tangent(eid,maxf(0,s-.01),1);before.y=0;before=before.normalized()
	var after:=graph.tangent(eid,minf(graph.edges[eid].length,s+.01),1);after.y=0;after=after.normalized()
	var normal:=(before+after).normalized().cross(Vector3.UP)
	# Miter the two strips at a polyline vertex rather than leave a triangular
	# slit on the outside of a bend. The route has no reversal within an edge.
	return normal/maxf(.5,normal.dot(after.cross(Vector3.UP)))

static func peers(graph: TrackGraph,layout,eid: String,span: Dictionary,origin: Vector3) -> Array:
	var roads:={};var result:=[]
	for key in range(floori(span.start/250),floori(span.end/250)+1):
		for road: String in layout.bins.get(key,[]):
			if road<eid:roads[road]=true
	var ordered:=roads.keys();ordered.sort()
	for road: String in ordered:
		var e: Dictionary=graph.edges[road]
		var scale: float=e.length/(e.chainage_end-e.chainage_start)
		var lo: float=maxf(0,(span.start-e.chainage_start)*scale)
		var hi: float=minf(e.length,(span.end-e.chainage_start)*scale)
		if hi>lo:result.append_array(strips(graph,road,lo,hi,origin))
	return result

static func visible_parts(strip: Dictionary,others: Array) -> Array:
	var parts: Array=[strip.ring]
	for other in others:
		if not strip.bounds.intersects(other.bounds):continue
		var next:=[]
		for part in parts:next.append_array(subtract_convex(part,other.ring))
		parts=next
		if parts.is_empty():break
	return parts

static func subtract_convex(poly: PackedVector2Array,cut: PackedVector2Array) -> Array:
	return preload("res://game/geographic_polygon_difference.gd").subtract_convex(poly,cut)

static func height(strip: Dictionary,p: Vector2) -> float:
	var a:=Vector2(strip.a.x,strip.a.z);var b:=Vector2(strip.b.x,strip.b.z)
	var t:=clampf((p-a).dot(b-a)/a.distance_squared_to(b),0,1)
	return lerpf(strip.a.y,strip.b.y,t)-.02

## With `graph`: a track that runs four metres below or more (Podanur's flyover) is not beside this one.
static func railing_clear(layout,a: Vector3,b: Vector3,origin: Vector3,graph: TrackGraph = null) -> bool:
	var steps:=maxi(1,ceili(a.distance_to(b)))
	for i in range(steps+1):
		var p:=a.lerp(b,float(i)/steps)+origin
		if layout.clearance.clear_point(p,3.28):continue
		if graph==null or not _only_below(layout,graph,p):return false
	return true

static var _level: Dictionary={}   # graph -> [[middle, [segments that are not below]]] where a track passes over another
static var _lock:=Mutex.new()
static func _only_below(layout,graph: TrackGraph,p: Vector3) -> bool:
	var places=layout.get("rail_bridges")
	if places==null or places.is_empty():return false
	_lock.lock()
	if not _level.has(graph.get_instance_id()):
		_level.clear();var rows:=[]
		for o: Dictionary in places:
			var q:=graph.position(o.over,o.s);var middle:=Vector2(q.x,q.z);var near:=[]
			for e: Dictionary in graph.edges.values():
				var pts: PackedVector3Array=e.points
				for k in range(1,pts.size()):
					if maxf(pts[k-1].y,pts[k].y)<q.y-4.0:continue
					var a:=Vector2(pts[k-1].x,pts[k-1].z);var b:=Vector2(pts[k].x,pts[k].z)
					if middle.distance_to(Geometry2D.get_closest_point_to_segment(middle,a,b))<70.0:near.append([a,b])
			rows.append([middle,near])
		_level[graph.get_instance_id()]=rows
	var rows: Array=_level[graph.get_instance_id()]
	_lock.unlock()
	var at:=Vector2(p.x,p.z)
	for row: Array in rows:
		if at.distance_to(row[0])>60.0:continue
		return not row[1].any(func(s: Array) -> bool:return at.distance_to(Geometry2D.get_closest_point_to_segment(at,s[0],s[1]))<3.28)
	return false

static func pier_clear(geo,ring: PackedVector2Array,top: float,bottom: float) -> bool:
	# Road clearance knows carriageway widths; its rendered shoulder extends
	# another 65 cm. Expand the candidate pier for that shoulder plus rounding.
	for expanded in Geometry2D.offset_polygon(ring,.7,Geometry2D.JOIN_MITER):
		if not preload("res://game/geographic_bridge_clearance.gd").clear(geo,expanded,top,bottom):return false
	return true

## Every bridge has a type now (geographic_bridge_styles.gd): nothing is drawn as one plain slab any more.
static func draw(batch,graph: TrackGraph,geo,layout,eid: String,interval: Dictionary,origin: Vector3) -> void:
	preload("res://game/geographic_bridge_styles.gd").draw(batch,graph,geo,layout,eid,interval,origin)
