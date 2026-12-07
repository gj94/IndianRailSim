extends RefCounted
## Exact rendered platform/precinct footprints. Clip the full road ribbon,
## including shoulders and paint; a midpoint cannot protect a wide road.
var cells:={}
var count:=0
## A road at rail level that does not cross the railway on the map ends here,
## measured from the outermost track centre: past the 3.95 m formation
## shoulder a verge of grass, as at a fenced railway boundary.
const BOUNDARY:=7.0
## Edge of the drawn earth formation shoulder (track_view.gd, 3.95 m).
const FORMATION:=4.0
## Tracks closer than this share one railway corridor; no road between them.
const CORRIDOR_GAP:=14.0
## A road this far below the rail head still meets the track (not an underpass).
const GRADE_DEPTH:=.6
## A road piece this far along its road from a level-crossing gate site still
## leads to that crossing (geographic_level_crossings.gd site_on_road).
const SITE_REACH:=40.0
func _init(world: RailWorld=null,sites: Dictionary={}) -> void:
	if world==null:return
	# Sample every track once (12 m chords), then build the rings: the chord
	# index lets each sample find a neighbouring track across the corridor.
	var samples:=[];var chords:=Chords.new()
	for eid in world.graph.edges:
		var length: float=world.graph.edges[eid].length
		var points:=[];var normals:=[]
		for s in range(0,ceili(length),12):
			points.append(world.graph.position(eid,s))
			normals.append(world.graph.tangent(eid,s,1).cross(Vector3.UP).normalized())
		points.append(world.graph.position(eid,length))
		normals.append(world.graph.tangent(eid,length,1).cross(Vector3.UP).normalized())
		for i in range(1,points.size()):chords.add(points[i-1],points[i])
		chords.end(points[0]);chords.end(points[-1])
		samples.append([points,normals])
	# At-grade crossings may meet the rail head; true flyovers pass above OHE.
	# Omit inconsistent map fragments through the intervening train envelope.
	for sample in samples:
		var points: Array=sample[0];var normals: Array=sample[1]
		var reach:=[]
		for i in points.size():reach.append(_reach(chords,points[i],normals[i]))
		for i in range(1,points.size()):
			var a: Vector3=points[i-1];var b: Vector3=points[i]
			if a.distance_squared_to(b)<.0001:continue
			# Include the ballast shoulder and a 35 cm verge clearance. This also
			# covers short chords between the mapped railway's curved samples.
			var an: Vector3=normals[i-1];var bn: Vector3=normals[i]
			var ar:=an*3.15;var br:=bn*3.15
			var ring:=PackedVector2Array()
			for p in [a-ar,b-br,b+br,a+ar]:ring.append(Vector2(p.x,p.z))
			# Where the map has no crossing, a road at rail level stops at the
			# railway boundary, and the corridor between close tracks is closed.
			var reach_a: Vector2=reach[i-1];var reach_b: Vector2=reach[i]
			# Past a dead end (stabling road, siding) the boundary runs on too.
			var wa:=a;var wb:=b
			var along:=Vector3(b.x-a.x,0,b.z-a.z).normalized()
			if i==1 and chords.dead_end(a):wa-=along*BOUNDARY
			if i==points.size()-1 and chords.dead_end(b):wb+=along*BOUNDARY
			var wide:=PackedVector2Array()
			for p in [wa-an*_side(reach_a.y,BOUNDARY),wb-bn*_side(reach_b.y,BOUNDARY),wb+bn*_side(reach_b.x,BOUNDARY),wa+an*_side(reach_a.x,BOUNDARY)]:wide.append(Vector2(p.x,p.z))
			# A road along the line stays off the formation shoulder; it may run
			# beside the railway, never between its tracks.
			var corridor:=PackedVector2Array()
			for p in [a-an*_side(reach_a.y,FORMATION),b-bn*_side(reach_b.y,FORMATION),b+bn*_side(reach_b.x,FORMATION),a+an*_side(reach_a.x,FORMATION)]:corridor.append(Vector2(p.x,p.z))
			add(ring,maxf(a.y,b.y)+9.05,minf(a.y,b.y)+.52,Vector2(b.x-a.x,b.z-a.z).normalized(),wide,minf(a.y,b.y)-GRADE_DEPTH,corridor)
	for station in world.stations:
		for face in preload("res://sim/platform_faces.gd").entries(station):
			var span:=preload("res://sim/berth_clearance.gd").platform_span(world,face.edge)
			for s in range(floori(span.x),ceili(span.y),12):
				var a:=world.graph.position(face.edge,s);var b:=world.graph.position(face.edge,minf(s+12,span.y))
				var r: Vector3=world.graph.tangent(face.edge,s,1).cross(Vector3.UP)*face.platform_side
				var ring:=PackedVector2Array()
				for p in [a+r*1.7,b+r*1.7,b+r*(2.02+face.platform_width+.6),a+r*(2.02+face.platform_width+.6)]:ring.append(Vector2(p.x,p.z))
				add(ring,maxf(a.y,b.y)+7.3) # roof/footbridge; road flyovers may pass above
	var seen:={}
	for zones in sites.values():
		for zone in zones:
			if seen.has(zone.id) or zone.get("access_zone",false):continue
			seen[zone.id]=true
			var ring:=PackedVector2Array()
			for corner in [Vector2(-1,-1),Vector2(1,-1),Vector2(1,1),Vector2(-1,1)]:
				var p: Vector3=zone.centre+zone.basis.x*corner.x*zone.extent.x*.5+zone.basis.z*corner.y*zone.extent.y*.5
				ring.append(Vector2(p.x,p.z))
			add(ring,zone.height+5.0)
			# A flyover can clear an open forecourt, never the station building.
			var building:=PackedVector2Array()
			for corner in [Vector2(-1,-1),Vector2(1,-1),Vector2(1,1),Vector2(-1,1)]:
				var p: Vector3=zone.solid_centre+zone.basis.x*corner.x*(zone.solid_extent.x*.5+.5)+zone.basis.z*corner.y*(zone.solid_extent.y*.5+.5)
				building.append(Vector2(p.x,p.z))
			add(building,INF)
## Distance (right, left) from p to a neighbouring track centre within
## CORRIDOR_GAP, or INF where there is none.
static func _reach(chords: Chords,p: Vector3,normal: Vector3) -> Vector2:
	var result:=Vector2(INF,INF)
	var n:=Vector2(normal.x,normal.z)
	for side in 2:
		var direction:=n*(1.0 if side==0 else -1.0)
		var hit: float=chords.ray(Vector2(p.x,p.z)+direction*.5,direction*(CORRIDOR_GAP-.5))
		if hit<INF:result[side]=hit+.5
	return result
## Ring half-width on one side: `base`, or across the gap to a neighbouring track.
static func _side(gap: float,base: float) -> float:
	return base if gap==INF else maxf(base,gap)
## Track chords in a 32 m grid; only for building the boundary rings.
class Chords:
	var a:=PackedVector2Array()
	var b:=PackedVector2Array()
	var grid:={}
	var ends:={}
	## Edge ends meeting at one place (half-metre key); one alone is a dead end.
	func end(p: Vector3) -> void:
		var key:=Vector2i(roundi(p.x*2),roundi(p.z*2))
		ends[key]=ends.get(key,0)+1
	func dead_end(p: Vector3) -> bool:
		var key:=Vector2i(roundi(p.x*2),roundi(p.z*2))
		for x in [-1,0,1]:
			for z in [-1,0,1]:
				if ends.get(key+Vector2i(x,z),0)>(1 if x==0 and z==0 else 0):return false
		return true
	func add(p: Vector3,q: Vector3) -> void:
		var i:=a.size();var u:=Vector2(p.x,p.z);var v:=Vector2(q.x,q.z)
		a.append(u);b.append(v)
		for x in range(floori(minf(u.x,v.x)/32),floori(maxf(u.x,v.x)/32)+1):
			for z in range(floori(minf(u.y,v.y)/32),floori(maxf(u.y,v.y)/32)+1):
				var key:=Vector2i(x,z)
				if not grid.has(key):grid[key]=PackedInt32Array()
				grid[key].append(i)
	## Distance from `from` to the first chord along `span`, or INF.
	func ray(from: Vector2,span: Vector2) -> float:
		var to:=from+span;var best:=INF
		for x in range(floori(minf(from.x,to.x)/32),floori(maxf(from.x,to.x)/32)+1):
			for z in range(floori(minf(from.y,to.y)/32),floori(maxf(from.y,to.y)/32)+1):
				for i in grid.get(Vector2i(x,z),PackedInt32Array()):
					var hit=Geometry2D.segment_intersects_segment(from,to,a[i],b[i])
					if hit!=null:best=minf(best,from.distance_to(hit))
		return best
## grade_ring/grade_floor: a wider railway-boundary ring that applies to a road
## at rail level unless the map has that road crossing the railway nearby.
## corridor_ring: what a rail-level road running along the line may not enter
## (ballast plus the space between close tracks); defaults to grade_ring.
func add(ring: PackedVector2Array,ceiling: float,floor_height: float=-INF,rail_axis: Vector2=Vector2.ZERO,grade_ring: PackedVector2Array=PackedVector2Array(),grade_floor: float=INF,corridor_ring: PackedVector2Array=PackedVector2Array()) -> void:
	var bounds:=Rect2(ring[0],Vector2.ZERO)
	for p in ring:bounds=bounds.expand(p)
	for p in grade_ring:bounds=bounds.expand(p)
	for p in corridor_ring:bounds=bounds.expand(p)
	if corridor_ring.is_empty():corridor_ring=grade_ring
	var item:={id=count,ring=ring,ceiling=ceiling,floor_height=floor_height,bounds=bounds,rail_axis=rail_axis,grade_ring=grade_ring,grade_floor=grade_floor,corridor_ring=corridor_ring};count+=1
	for x in range(floori(bounds.position.x/64),floori(bounds.end.x/64)+1):
		for z in range(floori(bounds.position.y/64),floori(bounds.end.y/64)+1):
			var key:=Vector2i(x,z)
			if not cells.has(key):cells[key]=[]
			cells[key].append(item)
func near_parallel(ring: PackedVector2Array,origin: Vector3,axis: Vector2) -> bool:
	var offset:=Vector2(origin.x,origin.z);var bounds:=Rect2(ring[0]+offset,Vector2.ZERO)
	for p in ring:bounds=bounds.expand(p+offset)
	axis=axis.normalized()
	for x in range(floori(bounds.position.x/64),floori(bounds.end.x/64)+1):
		for z in range(floori(bounds.position.y/64),floori(bounds.end.y/64)+1):
			for item in cells.get(Vector2i(x,z),[]):
				if bounds.intersects(item.bounds) and absf(axis.dot(item.rail_axis))>.9396926:return true
	return false

## level: a geographic_level_crossings.gd for the road `way` (null: the map
## has no crossing here). It is consulted only when a rail-level road reaches
## the railway boundary, so most road pieces never read a neighbouring tile.
func clip(ring: PackedVector2Array,origin: Vector3,minimum_height: float,maximum_height: float=INF,road_axis: Vector2=Vector2.ZERO,crossings: Array=[],level=null,way: String="") -> Array:
	if maximum_height==INF:maximum_height=minimum_height+.45
	var offset:=Vector2(origin.x,origin.z)
	var bounds:=Rect2(ring[0]+offset,Vector2.ZERO)
	for p in ring:bounds=bounds.expand(p+offset)
	var result:=[ring];var used:={}
	for x in range(floori(bounds.position.x/64),floori(bounds.end.x/64)+1):
		for z in range(floori(bounds.position.y/64),floori(bounds.end.y/64)+1):
			for item in cells.get(Vector2i(x,z),[]):
				if used.has(item.id) or not bounds.intersects(item.bounds):continue
				var floor_height: float=item.floor_height
				var polygon: PackedVector2Array=item.ring
				# A road running within 20 degrees of the track is not an at-grade
				# crossing. Keep its full ribbon off the rail/ballast at railhead level.
				# True cross roads, low underpasses and clear flyovers retain their rules.
				var parallel:=road_axis!=Vector2.ZERO and absf(road_axis.normalized().dot(item.rail_axis))>.9396926
				if parallel:floor_height-=1.02
				# A rail-level road the map does not carry across this railway
				# stops at the railway boundary on each side (phantom crossing).
				var known:=-1
				if road_axis!=Vector2.ZERO and not item.grade_ring.is_empty() and minimum_height<=item.floor_height and maximum_height>=item.grade_floor:
					known=0 if level==null else level.near(way,item.bounds)
					# The map often splits the road into two ways at the railway, and
					# only one of them crosses it there: a piece of road leading
					# straight to a gate site the game builds is that crossing too.
					if not parallel and (known&1)==0 and level!=null and level.has_method("site_on_road"):
						var centre:=Vector2.ZERO
						for p in ring:centre+=p
						if level.site_on_road(centre/ring.size()+offset,road_axis,SITE_REACH):known|=3
					if parallel or (known&1)==0:
						polygon=item.corridor_ring if parallel else item.grade_ring;floor_height=item.grade_floor
				if minimum_height>item.ceiling or maximum_height<floor_height:continue
				used[item.id]=true
				var local:=PackedVector2Array()
				for p in polygon:local.append(p-offset)
				var reserved: Array=[local]
				# Parallel roads keep their mouth at a crossing the map has.
				if parallel and maximum_height<item.floor_height and (known<0 or (known&2)!=0):
					for crossing in crossings:
						if absf(crossing.axis.dot(item.rail_axis))>.85 or crossing.height<minimum_height-.35 or crossing.height>maximum_height+.35:continue
						var remainder:=[]
						for part in reserved:remainder.append_array(preload("res://game/geographic_polygon_difference.gd").subtract_convex(part,crossing.ring))
						reserved=remainder
				for reserved_part in reserved:
					var next:=[]
					for part in result:
						var cut:=Geometry2D.clip_polygons(part,reserved_part)
						# Keep the established conservative handling of enclosed
						# obstacles; never triangulate a hole as filled road surface.
						if cut.any(func(p):return Geometry2D.is_polygon_clockwise(p)):continue
						next.append_array(cut)
					result=next
				if result.is_empty():return []
	return result
