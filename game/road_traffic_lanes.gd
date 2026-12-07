extends RefCounted
## Traffic lanes on one 512 m map tile, for game/geographic_road_traffic.gd. Built on a
## worker thread from the tile's mapped roads, only where geographic_road_surface.gd draws
## them: inside the railway corridor, not over water (a ditch under the road excepted),
## not down a cliff, not into the railway's boundary where the map has no crossing
## (the same geographic_road_reservations.gd clip), and at the same heights (the
## rendered ground's 8 m triangles, bridge and approach profiles, decks over cuttings,
## the level crossings' own decks and ramps). Rendering only; nothing here is read by
## the simulation.
##
## A way is cut into pieces where another way meets it; each piece gives two lanes,
## each kept to the left of its road's centre line. Lanes are tile-local (x, z) with the
## absolute height in y; their ends carry absolute node keys (half-metre grid) so lanes
## of neighbouring tiles join.
const Road := preload("res://game/geographic_road_surface.gd")
const Level := preload("res://game/geographic_level_crossings.gd")
const Gates := preload("res://game/level_crossing_view.gd")
const Towns := preload("res://game/kerala_towns.gd")
const Regions := preload("res://game/scenery_regions.gd")
const Budget := preload("res://game/railway_render_budget.gd")
const RoadWater := preload("res://game/geographic_road_water.gd")
const TILE := 512.0
## Road class by OSM highway: 0 national highway, 1 state highway, 2 major district
## road, 3 other district road, 4 village lane. Footways, tracks and service ways carry none.
const CLASSES := {"motorway":0,"trunk":0,"trunk_link":0,"primary":1,"primary_link":1,"secondary":2,"secondary_link":2,
	"tertiary":3,"tertiary_link":3,"unclassified":4,"residential":4,"living_street":4}
const STEP := 4.0
const FINE := 1.0            # point spacing near a level crossing (its deck and ramps)
const DITCH := 12.0          # a gap in the drawn road this short (water, a culvert's banks) is driven across
const LATERAL_ACCEL := 2.2   # m/s^2 a vehicle takes round a bend
const BRAKE := 2.0           # m/s^2 for slowing before a bend

## Where a lane keeps from its road's centre line: a lane's middle on a two-lane road,
## nearer the middle on a village lane (a car's width from the edge).
static func lane_offset(width: float) -> float:
	return clampf(width*.25,.95,2.4)

## Stands in for the scenery chunk in geographic_road_surface.gd's helpers.
class Context:
	var geo
	var origin:=Vector3.ZERO
	var tile_features: Array=[]
	var heights:={}
	func _lines(geometry: Dictionary) -> Array:
		return geometry.coordinates if geometry.type=="MultiLineString" else ([geometry.coordinates] if geometry.type=="LineString" else [])
	func _ground(x: float,z: float) -> float:
		var key:=Vector2(x,z)
		if heights.has(key):return heights[key]
		var h: float=geo.ground_at(origin.x+x,origin.z+z)
		heights[key]=h
		return h
	func _corridor(x: float,z: float) -> bool:
		return geo.nearest_rail(origin.x+x,origin.z+z).distance<=Budget.CORRIDOR_WIDTH
	## The drawn ground ribbon's height at tile-local (x, z): the rendered terrain's 8 m
	## cells, two triangles each (geographic_ground_ribbon.gd), plus the ribbon's 7 cm.
	func surface(x: float,z: float) -> float:
		var cx:=floorf(x/8.0)*8.0;var cz:=floorf(z/8.0)*8.0
		var fx:=(x-cx)/8.0;var fz:=(z-cz)/8.0
		var h0:=_ground(cx,cz);var h1:=_ground(cx+8.0,cz);var h2:=_ground(cx+8.0,cz+8.0);var h3:=_ground(cx,cz+8.0)
		if fx>=fz:return h0+fx*(h1-h0)+fz*(h2-h1)+.07
		return h0+fz*(h3-h0)+fx*(h2-h3)+.07

static func _key(x: float,z: float) -> Vector2i:
	return Vector2i(roundi(x*10.0),roundi(z*10.0))

## Absolute node key (half-metre grid).
static func node_key(x: float,z: float) -> Vector2i:
	return Vector2i(roundi(x*2.0),roundi(z*2.0))

## The level crossings as the lanes need them (Gates.jobs() with a deck frame each).
static var _crossings:=[]
static var _crossings_read:=false
static var _crossings_lock:=Mutex.new()
static func crossings() -> Array:
	_crossings_lock.lock()
	if not _crossings_read:
		_crossings_read=true
		for job: Dictionary in Gates.jobs():
			if job.item!="level_crossing":continue
			var spots: Array=Gates.gate_spots(job)
			var low:=0.0;var high:=0.0
			for g: Dictionary in spots:low=minf(low,float(g.z));high=maxf(high,float(g.z))
			_crossings.append({id=job.id,job=job,point=Vector2(job.point.x,job.point.z),track=job.track,road=Vector2(job.road.x,job.road.y).normalized(),
				low=low,high=high,basis=Basis.looking_at(job.forward,Vector3.UP),lift=float(job.rail_y)-.2,way=str(job.get("way",""))})
	var result:=_crossings
	_crossings_lock.unlock()
	return result

## The lanes of tile `key`: {key, pieces: [{cls, width, town, tamil, lanes: [lane, lane]}]},
## a lane {pts: PackedVector3Array (tile-local x, z; absolute y), caps: PackedFloat32Array
## (speed limit at each point, m/s), from, to (node keys), from_junction, to_junction,
## stops: [{crossing, s (stop line), enter, clear}]}.
static func build(geo,key: Vector2i,explain: bool=false) -> Dictionary:
	var result:={key=key,pieces=[]}
	if explain:result.cuts=[]
	var tile: Dictionary=geo.tile(key)
	var features: Array=tile.get("features",[])
	if features.is_empty():return result
	var c:=Context.new()
	c.geo=geo;c.origin=Vector3(key.x*TILE,0,key.y*TILE);c.tile_features=features
	var driven:=[]
	var degree:={}
	for f: Dictionary in features:
		if f.kind!="road":continue
		var tags: Dictionary=f.tags
		if not CLASSES.has(str(tags.get("highway",""))):continue
		if tags.get("tunnel","no")!="no" or float(tags.get("layer","0"))<0:continue
		driven.append(f)
		for line in c._lines(f.geometry):
			for i in line.size():
				var k:=_key(line[i][0],line[i][1])
				degree[k]=int(degree.get(k,0))+(1 if i==0 or i==line.size()-1 else 2)
	if driven.is_empty():return result
	var water:=RoadWater.new(features)
	var level:=Level.new(geo,key,features)
	var towns: Array=Towns.towns_near(c)
	var near_crossings:=[]
	var area:=Rect2(c.origin.x-60.0,c.origin.z-60.0,TILE+120.0,TILE+120.0)
	for crossing: Dictionary in crossings():
		if area.has_point(crossing.point):near_crossings.append(crossing)
	for f: Dictionary in driven:
		for source in c._lines(f.geometry):
			for piece in _pieces(c,f,source,degree,water,level,result.get("cuts")):
				var made:=_lanes(c,f,piece,near_crossings,towns)
				if not made.is_empty():result.pieces.append(made)
	return result

## Cuts one mapped line into drawn pieces: [{points: Array[Vector3], profiled: Array[bool],
## start_junction, end_junction}] (tile-local, heights absolute).
static func _pieces(c: Context,f: Dictionary,source: Array,degree: Dictionary,water,level,cuts=null) -> Array:
	var tags: Dictionary=f.tags
	var width: float=Road.width_of(tags)
	var profiles=c.geo.road_profiles
	var reservations=c.geo.road_reservations
	var profiled_way: bool=profiles!=null and profiles.profile_ways.has(f.id)
	var line: Array=source if profiled_way else Road._rounded(c,f,source)
	if line.size()<2:return []
	var pts: Array[Vector3]=[]
	var junction: Array[bool]=[]
	for i in range(1,line.size()):
		var a:=Vector3(line[i-1][0],0,line[i-1][1]);var b:=Vector3(line[i][0],0,line[i][1])
		var steps:=maxi(1,ceili(a.distance_to(b)/STEP))
		for j in steps:
			var p:=a.lerp(b,j/float(steps))
			if pts.is_empty() or pts[-1].distance_squared_to(p)>1e-6:
				pts.append(p);junction.append(j==0 and int(degree.get(_key(a.x,a.z),0))>=3)
	var last:=Vector3(line[-1][0],0,line[-1][1])
	if pts[-1].distance_squared_to(last)>1e-6:
		pts.append(last);junction.append(int(degree.get(_key(last.x,last.z),0))>=3)
	var n:=pts.size()
	if n<2:return []
	var profiled: Array[bool]=[]
	for i in n:
		var sample: Dictionary={} if profiles==null else profiles.sample(f.id,Vector2(pts[i].x+c.origin.x,pts[i].z+c.origin.z))
		if not sample.is_empty():pts[i].y=float(sample.height);profiled.append(true)
		else:pts[i].y=c.surface(pts[i].x,pts[i].z);profiled.append(false)
	var decks: Dictionary=Road.cut_decks(c,pts,profiled)
	for i in decks:pts[i].y=decks[i];profiled[i]=true
	# Which segments are drawn (geographic_road_surface.gd draw()).
	var ok: Array[bool]=[]
	var wet: Array[bool]=[]
	for i in n-1:
		var p:=pts[i];var q:=pts[i+1]
		var mid:=p.lerp(q,.5)
		var drawn:=c._corridor(mid.x,mid.z)
		var flooded:=false
		var sample: Dictionary={} if profiles==null else profiles.sample(f.id,Vector2(mid.x+c.origin.x,mid.z+c.origin.z))
		var engineered: bool=not sample.is_empty() or (decks.has(i) and decks.has(i+1))
		var bridge: bool=bool(sample.get("bridge",false)) or (engineered and maxf(p.y-c._ground(p.x,p.z),q.y-c._ground(q.x,q.z))>1.27)
		if drawn and not bridge and water.wet(Vector2(mid.x,mid.z)):drawn=false;flooded=true
		if drawn and tags.get("bridge","no")!="no" and sample.is_empty():drawn=false
		if drawn and not bridge and not profiled[i] and not profiled[i+1]:
			var length:=Vector2(q.x-p.x,q.z-p.z).length()
			var steep:=absf(c._ground(q.x,q.z)-c._ground(p.x,p.z))>length*Road.MAX_DRAPE_GRADE
			if not steep:steep=Road._cross_slope(c,p,Road._miter(pts,i)*width*.5)>Road.MAX_CROSS_SLOPE or Road._cross_slope(c,q,Road._miter(pts,i+1)*width*.5)>Road.MAX_CROSS_SLOPE
			if steep and not Level.site_on_road(Vector2(mid.x+c.origin.x,mid.z+c.origin.z),Vector2(q.x-p.x,q.z-p.z),Road.CROSSING_APPROACH,8.0,null,.5):drawn=false;flooded=true
		var why:="" if drawn else ("water or steep" if flooded else ("corridor" if not c._corridor(mid.x,mid.z) else "bridge tag"))
		if (drawn or flooded) and reservations!=null and not _clear(reservations,c,p,q,level,f.id):drawn=false;flooded=false;why="railway boundary"
		if cuts!=null and not drawn:cuts.append({way=f.id,at=Vector2(mid.x+c.origin.x,mid.z+c.origin.z),why=why})
		ok.append(drawn);wet.append(flooded)
	# Short gaps (a ditch or stream under the road, a culvert's steep banks) are driven across.
	var i0:=0
	while i0<n-1:
		if ok[i0]:i0+=1;continue
		var i1:=i0
		var all_wet:=true;var length:=0.0
		while i1<n-1 and not ok[i1]:
			all_wet=all_wet and wet[i1];length+=pts[i1].distance_to(pts[i1+1]);i1+=1
		if all_wet and length<=DITCH and i0>0 and i1<n-1:
			for k in range(i0,i1):ok[k]=true
		i0=i1
	# Runs of drawn segments, split where another way joins.
	var pieces:=[]
	var current: Array[Vector3]=[]
	var flags: Array[bool]=[]
	var start_junction:=false
	for i in n-1:
		if not ok[i]:
			if current.size()>=2:pieces.append({points=current,profiled=flags,start_junction=start_junction,end_junction=false})
			current=[];flags=[]
			continue
		if current.is_empty():
			current.append(pts[i]);flags.append(profiled[i]);start_junction=junction[i]
		current.append(pts[i+1]);flags.append(profiled[i+1])
		if junction[i+1]:
			pieces.append({points=current,profiled=flags,start_junction=start_junction,end_junction=true})
			current=[];flags=[]
	if current.size()>=2:pieces.append({points=current,profiled=flags,start_junction=start_junction,end_junction=junction[n-1]})
	return pieces

## Whether the road surface is drawn along p-q: a strip a metre wide along its centre line,
## clipped as the road ribbon is (railway boundary, platforms, station buildings).
static func _clear(reservations,c: Context,p: Vector3,q: Vector3,level,way: String) -> bool:
	var axis:=Vector2(q.x-p.x,q.z-p.z)
	var length:=axis.length()
	if length<.001:return true
	var side:=Vector2(-axis.y,axis.x)/length*.5
	var a:=Vector2(p.x,p.z);var b:=Vector2(q.x,q.z)
	var ring:=PackedVector2Array([a-side,b-side,b+side,a+side])
	if Geometry2D.is_polygon_clockwise(ring):ring.reverse()
	var parts: Array=reservations.clip(ring,c.origin,minf(p.y,q.y)-.45,maxf(p.y,q.y)+.02,axis,[],level,way)
	var area:=0.0
	for part: PackedVector2Array in parts:
		for k in part.size():area+=part[k].cross(part[(k+1)%part.size()])*.5
	return absf(area)>=length*.5

## A piece's two lanes, offset to the left of their way, with heights, speed caps,
## node keys and the level crossings they pass. {} for a scrap of road.
static func _lanes(c: Context,f: Dictionary,piece: Dictionary,near_crossings: Array,towns: Array) -> Dictionary:
	var points: Array[Vector3]=piece.points
	var profiled: Array[bool]=piece.profiled
	var tags: Dictionary=f.tags
	var cls: int=CLASSES[str(tags.highway)]
	var width: float=Road.width_of(tags)
	var length:=0.0
	for i in range(1,points.size()):length+=Vector2(points[i].x-points[i-1].x,points[i].z-points[i-1].z).length()
	if length<2.0:return {}
	var origin2:=Vector2(c.origin.x,c.origin.z)
	var head:=Vector2(points[0].x,points[0].z)+origin2
	var tail:=Vector2(points[-1].x,points[-1].z)+origin2
	var a_key:=node_key(head.x,head.y);var b_key:=node_key(tail.x,tail.y)
	# Level crossings this piece runs over.
	var crossed:=[]
	for crossing: Dictionary in near_crossings:
		var local: Vector2=crossing.point-origin2
		for i in range(1,points.size()):
			var a:=Vector2(points[i-1].x,points[i-1].z);var b:=Vector2(points[i].x,points[i].z)
			if (b-a).length_squared()<1e-6:continue
			var nearest:=Geometry2D.get_closest_point_to_segment(local,a,b)
			if nearest.distance_to(local)<4.0 and absf((b-a).normalized().dot(crossing.road))>.75:
				if not crossed.has(crossing):crossed.append(crossing)
				break
	# Near a crossing the deck and ramps need finer points.
	if not crossed.is_empty():
		var fine: Array[Vector3]=[];var fine_profiled: Array[bool]=[]
		for i in range(1,points.size()):
			var a: Vector3=points[i-1];var b: Vector3=points[i]
			var near_any:=false
			for crossing: Dictionary in crossed:
				if Geometry2D.get_closest_point_to_segment(crossing.point-origin2,Vector2(a.x,a.z),Vector2(b.x,b.z)).distance_to(crossing.point-origin2)<40.0:near_any=true
			var steps:=maxi(1,ceili(a.distance_to(b)/FINE)) if near_any else 1
			for j in steps:
				fine.append(a.lerp(b,j/float(steps)));fine_profiled.append(profiled[i-1] if j==0 else (profiled[i-1] and profiled[i]))
		fine.append(points[-1]);fine_profiled.append(profiled[-1])
		points=fine;profiled=fine_profiled
	var mid: Vector3=points[points.size()/2]
	var mid_abs:=Vector2(mid.x,mid.z)+origin2
	var town: float=Towns.core(towns,mid_abs).x if not towns.is_empty() else 0.0
	var offset:=lane_offset(width)
	var trim:=clampf(width*.5+1.5,2.5,6.0)
	var lanes:=[]
	for direction in [1,-1]:
		var src: Array[Vector3]=points.duplicate()
		var prof: Array[bool]=profiled.duplicate()
		if direction<0:src.reverse();prof.reverse()
		var pts:=PackedVector3Array()
		for i in src.size():
			var left: Vector3=-Road._miter(src,i)*offset
			var p: Vector3=src[i]+left
			if not prof[i]:p.y=c.surface(p.x,p.z)
			pts.append(p)
		var from_junction: bool=piece.start_junction if direction>0 else piece.end_junction
		var to_junction: bool=piece.end_junction if direction>0 else piece.start_junction
		# Over a level crossing: its deck and ramps.
		for crossing: Dictionary in crossed:
			var inverse: Basis=(crossing.basis as Basis).inverse()
			var reach: float=maxf(absf(crossing.low),absf(crossing.high))+18.0
			var deck=null
			for i in pts.size():
				var at:=Vector3(pts[i].x+c.origin.x,0,pts[i].z+c.origin.z)
				var local: Vector3=inverse*(at-Vector3(crossing.job.point.x,0,crossing.job.point.z))
				if absf(local.z)>reach or absf(local.x)>float(crossing.job.width)*.5+1.5:continue
				if deck==null:deck=_deck(c,crossing)
				var y: float=crossing.lift+deck.surface(Vector2(local.x,local.z))
				pts[i].y=maxf(pts[i].y,y)
		lanes.append({pts=pts,from=a_key if direction>0 else b_key,to=b_key if direction>0 else a_key,from_junction=from_junction,to_junction=to_junction})
	# Pull back from junctions, so a turn has room for its curve.
	for lane: Dictionary in lanes:
		var pts: PackedVector3Array=lane.pts
		var total:=_length(pts)
		var cut:=minf(trim,total*.3)
		if lane.from_junction:pts=_cut_start(pts,cut)
		if lane.to_junction:
			pts.reverse();pts=_cut_start(pts,cut);pts.reverse()
		lane.pts=pts
		lane.caps=_caps(pts)
		lane.stops=[]
		for crossing: Dictionary in crossed:
			var stop:=_stop(c,pts,crossing)
			if not stop.is_empty():lane.stops.append(stop)
	return {cls=cls,width=width,town=town,tamil=Regions.tamil_nadu(mid_abs.x,mid_abs.y)>.5,lanes=lanes,way=str(f.id)}

static func _deck(c: Context,crossing: Dictionary):
	var job: Dictionary=crossing.job
	var basis: Basis=crossing.basis
	var point: Vector3=job.point
	var lift: float=crossing.lift
	var geo=c.geo
	var ground_of:=func(x: float,z: float)->float:
		var p: Vector3=point+basis*Vector3(x,0,z)
		return float(geo.ground_at(p.x,p.z))-lift
	return Gates._deck(job,ground_of)

## Where a lane meets a crossing: {crossing, s: its stop line (front bumper), enter: the
## near barrier, clear: past the far barrier and its stop line}. Measured along the lane.
static func _stop(c: Context,pts: PackedVector3Array,crossing: Dictionary) -> Dictionary:
	var local: Vector2=crossing.point-Vector2(c.origin.x,c.origin.z)
	var best:=INF;var at:=0.0;var along:=Vector2.ZERO;var travelled:=0.0
	for i in range(1,pts.size()):
		var a:=Vector2(pts[i-1].x,pts[i-1].z);var b:=Vector2(pts[i].x,pts[i].z)
		var step:=a.distance_to(b)
		if step<1e-4:continue
		var nearest:=Geometry2D.get_closest_point_to_segment(local,a,b)
		var d:=nearest.distance_to(local)
		if d<best:best=d;at=travelled+a.distance_to(nearest);along=(b-a)/step
		travelled+=step
	if best>6.0:return {}
	# The crossing's road runs along local -Z = `road`: travelling with it, a vehicle comes
	# from the +Z side and meets the gate at `high` first.
	var with_road: bool=along.dot(crossing.road)>0.0
	var near_gate: float=absf(float(crossing.high if with_road else crossing.low))
	var far_gate: float=absf(float(crossing.low if with_road else crossing.high))
	return {crossing=crossing.id,s=at-near_gate-Gates.STOP_LINE-.3,enter=at-near_gate,clear=at+far_gate+Gates.STOP_LINE}

static func _length(pts: PackedVector3Array) -> float:
	var total:=0.0
	for i in range(1,pts.size()):total+=Vector2(pts[i].x-pts[i-1].x,pts[i].z-pts[i-1].z).length()
	return total

static func _cut_start(pts: PackedVector3Array,cut: float) -> PackedVector3Array:
	if cut<=0.0:return pts
	var travelled:=0.0
	for i in range(1,pts.size()):
		var step:=Vector2(pts[i].x-pts[i-1].x,pts[i].z-pts[i-1].z).length()
		if travelled+step>cut:
			var result:=PackedVector3Array([pts[i-1].lerp(pts[i],(cut-travelled)/step)])
			result.append_array(pts.slice(i))
			return result
		travelled+=step
	return pts.slice(pts.size()-2)

## Speed limit at each point from the bend there, eased back so traffic slows before it.
static func _caps(pts: PackedVector3Array) -> PackedFloat32Array:
	var n:=pts.size()
	var caps:=PackedFloat32Array();caps.resize(n)
	caps.fill(40.0)
	for i in range(1,n-1):
		var a:=Vector2(pts[i].x-pts[i-1].x,pts[i].z-pts[i-1].z);var b:=Vector2(pts[i+1].x-pts[i].x,pts[i+1].z-pts[i].z)
		if a.length_squared()<1e-6 or b.length_squared()<1e-6:continue
		var turn:=absf(a.angle_to(b))
		if turn<.02:continue
		var radius:=(a.length()+b.length())*.5/turn
		caps[i]=sqrt(LATERAL_ACCEL*radius)
	for i in range(n-2,-1,-1):
		var step:=Vector2(pts[i+1].x-pts[i].x,pts[i+1].z-pts[i].z).length()
		caps[i]=minf(caps[i],sqrt(caps[i+1]*caps[i+1]+2.0*BRAKE*step))
	return caps
