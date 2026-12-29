extends RefCounted
## The corners where roads meet, rounded: a patch of the wider road's tar between the two roads' edges and an arc that
## touches both, with a narrow verge outside it (docs/road-shifts.md). Drawn once for a tile, with its first road.
const Shifts := preload("res://game/road_shifts.gd")
const Surface := preload("res://game/geographic_road_surface.gd")
const Finishes := preload("res://game/geographic_road_finishes.gd")
const VERGE := .5
const BEFORE := 3.0      # m of straight edge before and after a raised corner's arc
const Works := preload("res://game/road_bridge_works.gd")

static func draw(c) -> void:
	if c.has_meta("road_corners"):return
	c.set_meta("road_corners",true)
	var origin: Vector3=c.origin
	var found:=Shifts.corners(Vector2i(floori(origin.x/512.0),floori(origin.z/512.0)))
	if found.is_empty():return
	var roads:={}
	for f: Dictionary in c.tile_features:
		if f.kind=="road" and not roads.has(f.id):roads[f.id]=f.tags
	var profiles=c.geo.road_profiles
	for corner: Dictionary in found:
		var points: PackedVector2Array=corner.points
		if not c._corridor(points[0].x,points[0].y):continue
		if profiles!=null and (profiles.station_walkways.has(corner.a) or profiles.station_walkways.has(corner.b)):continue
		var a: Dictionary=roads.get(corner.a,{});var b: Dictionary=roads.get(corner.b,{})
		if a.is_empty():a=b
		if b.is_empty():b=a
		if a.is_empty():continue
		var first: bool=Surface.width_of(a)>=Surface.width_of(b)
		var way: String=corner.a if first else corner.b
		var tags: Dictionary=a if first else b
		var finish: String="road" if profiles==null else profiles.finishes.material(way,tags)
		var earth: bool=tags.get("highway","") in Surface.EARTH_EDGES
		var heights:=_heights(c,profiles,corner,Surface.width_of(a)*.5,Surface.width_of(b)*.5)
		var outer:=_outside(points)
		if heights.is_empty():
			if c.road_water!=null and c.road_water.wet(points[0]):continue
			var ring: Array[Vector3]=[]
			for p in points:ring.append(Vector3(p.x,0,p.y))
			var from:=ring[1];var to:=ring[-1]
			Surface._surface(c,finish,ring,from,to,Color.WHITE,false,true)
			for k in range(2,points.size()):
				var band: Array[Vector3]=[ring[k-1],ring[k],Vector3(outer[k].x,0,outer[k].y),Vector3(outer[k-1].x,0,outer[k-1].y)]
				Surface._surface(c,"road_earth" if earth else "road_shoulder",band,ring[k-1],ring[k],Color.WHITE,false,true,Vector2.ONE,"",true)
		else:
			# On a bridge's approach: on the planes of the two roads.
			var offset:=Vector2(origin.x,origin.z)
			var edge:=raised(c,corner,Surface.width_of(a)*.5,Surface.width_of(b)*.5)
			if not edge.is_empty():points=edge.arc
			for k in range(2,points.size()):
				var tri:=[Vector3(points[0].x,heights[0],points[0].y),Vector3(points[k-1].x,heights[k-1],points[k-1].y),Vector3(points[k].x,heights[k],points[k].y)]
				var normal: Vector3=(tri[2]-tri[0]).cross(tri[1]-tri[0]).normalized()
				if normal.y<0:normal=-normal
				c.batch.triangle(finish,tri[0],tri[1],tri[2],normal,Color.WHITE,[points[0]+offset,points[k-1]+offset,points[k]+offset],[Vector2(.3,0),Vector2(.3,0),Vector2(.3,0)])
			if not edge.is_empty():_edge(c,edge)

## Where two raised roads meet: the deck between them with its footpath, barrier and edge beam round the arc, as wide as
## theirs, on a wall down to the ground beside a ramp. {} at a corner on the ground or too tight for it.
## {points, out: away from the road at each, heights, half, wide: the footpath and barrier, kind, look, colour}
static func raised(c,corner: Dictionary,half_a: float,half_b: float) -> Dictionary:
	var profiles=c.geo.road_profiles
	var heights:=_heights(c,profiles,corner,half_a,half_b)
	if heights.is_empty():return {}
	var points: PackedVector2Array=corner.points.duplicate();var last:=points.size()-1
	if maxf(heights[1]-c._ground(points[1].x,points[1].y),heights[last]-c._ground(points[last].x,points[last].y))<1.2:return {}
	var sides:=[];var offset:=Vector2(c.origin.x,c.origin.z)
	for k in 2:
		var at: Vector2=points[1] if k==0 else points[last];var on:=(points[0]-at).normalized()
		var out:=on.orthogonal()
		if out.dot((points[last] if k==0 else points[1])-at)<0:out=-out
		var half: float=half_a if k==0 else half_b
		# (Beside the other road a deck is narrower: its width before that counts, and the edge begins there.)
		var way: String=corner.a if k==0 else corner.b
		var from:=_edge_near(profiles,way,at-on*BEFORE+offset,half,on,out)
		var here:=_edge_near(profiles,way,at+offset,half,on,out)
		if from.is_empty() or here.is_empty():return {}
		var info: Dictionary=Works.at(c,way,from.at-from.out*half,on)
		if info.is_empty():return {}
		sides.append({off=here.at-offset-at,at=from.at-offset,on=on,out=from.out,info=info,height=from.height,wide=(info.left if out.dot(Vector2(-on.y,on.x))>0 else info.right)-half})
	var gap: float=absf((-sides[0].on).angle_to(-sides[1].on))
	if minf(sides[0].wide,sides[1].wide)<Works.BARRIER_FOOT-.03 or points[0].distance_to(points[1])*tan(gap*.5)<maxf(sides[0].wide,sides[1].wide)+.4:return {}
	# The arc touches straight edges. Where a road bends there, its end goes to the road's own edge.
	for k in range(1,last+1):
		var t:=smoothstep(0.0,1.0,(k-1)/float(last-1))
		points[k]+=(sides[0].off as Vector2)*(1.0-t)+(sides[1].off as Vector2)*t
	# From BEFORE metres ahead of the arc on the one road, round it, to as far behind it on the other.
	var line:=PackedVector2Array([sides[0].at]);var outs:=[sides[0].out];var levels:=[sides[0].height]
	for k in range(1,last+1):
		var n: Vector2=(points[mini(k+1,last)]-(points[k-1] if k>1 else sides[0].at)).normalized().orthogonal() if k<last else (sides[1].at-points[k-1]).normalized().orthogonal()
		if n.dot((sides[0].out as Vector2).lerp(sides[1].out,(k-1)/float(last-1)))<0:n=-n
		outs.append(n);line.append(points[k]);levels.append(heights[k])
	line.append(sides[1].at);outs.append(sides[1].out);levels.append(sides[1].height)
	var ramp: bool=Works.Kind.RAMP in [sides[0].info.kind,sides[1].info.kind]
	# The barriers of the two roads leave this much of their edges open: from the arc on to the middle of the other road.
	var slant:=maxf(.3,sin(gap))
	return {way=corner.a,arc=points,points=line,out=outs,heights=levels,cross=Vector3(points[0].x,heights[0],points[0].y),wide=[sides[0].wide,sides[1].wide],ramp=ramp,info=sides[0].info,
		openings=[{way=corner.a,at=line[0],on=sides[0].on,length=line[0].distance_to(points[0])+half_b/slant+.5},
			{way=corner.b,at=line[-1],on=sides[1].on,length=line[-1].distance_to(points[0])+half_a/slant+.5}]}

static func _edge(c,edge: Dictionary) -> void:
	var points: PackedVector2Array=edge.points;var last:=points.size()-1;var colour:=Works.tone(edge.info.look);var along:=0.0
	const HALF:=3.0   # (the pieces are measured from a line this far inside the arc)
	for k in range(1,last+1):
		var u:=Vector3(edge.out[k-1].x,0,edge.out[k-1].y);var v:=Vector3(edge.out[k].x,0,edge.out[k].y)
		var a:=Vector3(points[k-1].x,edge.heights[k-1],points[k-1].y);var b:=Vector3(points[k].x,edge.heights[k],points[k].y)
		var wide_a: float=lerpf(edge.wide[0],edge.wide[1],(k-1)/float(last));var wide_b: float=lerpf(edge.wide[0],edge.wide[1],k/float(last))
		Works.edge(c,edge.way,a-u*HALF,b-v*HALF,u,v,HALF+wide_a,HALF+wide_b,HALF,along,a.distance_to(b),edge.info,colour)
		along+=a.distance_to(b)
		var x: Vector3=edge.cross+Vector3.DOWN*Works.FASCIA
		var p:=a+u*wide_a+Vector3.DOWN*Works.FASCIA;var q:=b+v*wide_b+Vector3.DOWN*Works.FASCIA
		var o:=Vector2(c.origin.x,c.origin.z)
		c.batch.triangle(Works.CONCRETE,x,p,q,Vector3.DOWN,colour*Color(.80,.79,.77),[Vector2(x.x,x.z)+o,Vector2(p.x,p.z)+o,Vector2(q.x,q.z)+o])
		if edge.ramp:
			var low_p:=Vector3(p.x,minf(p.y,c._ground(p.x,p.z)-.3),p.z);var low_q:=Vector3(q.x,minf(q.y,c._ground(q.x,q.z)-.3),q.z)
			c.batch.quad(Works.CONCRETE,low_p,low_q,q+Vector3.UP*.15,p+Vector3.UP*.15,(u+v).normalized(),colour)

## The stretches of raised roads' edges that such corners take: {way: [{at, on: along the edge towards the other road, length}]}.
static func openings(c) -> Dictionary:
	if c.has_meta("road_openings"):return c.get_meta("road_openings")
	var out:={};var tile:=Vector2i(floori(c.origin.x/512.0),floori(c.origin.z/512.0));var halves:={}
	for f: Dictionary in c.tile_features:
		if f.kind=="road":halves[f.id]=Surface.width_of(f.tags)*.5
	for x in [-1,0,1]:
		for z in [-1,0,1]:
			for corner: Dictionary in Shifts.corners(tile+Vector2i(x,z)):
				var points: PackedVector2Array=corner.points
				for k in points.size():points[k]+=Vector2(x,z)*512.0
				if not Rect2(-8,-8,528,528).has_point(points[0]):continue
				if not halves.has(corner.a) and not halves.has(corner.b):continue
				corner.points=points
				var edge:=raised(c,corner,halves.get(corner.a,halves.get(corner.b)),halves.get(corner.b,halves.get(corner.a)))
				if edge.is_empty():continue
				for o: Dictionary in edge.openings:out.get_or_add(o.way,[]).append(o)
	c.set_meta("road_openings",out)
	return out

const TAPER := 15.0       # a road widens over this length to the wider road it goes on as

## The width at each point of a road's line: its own, and towards an end where it goes on straight as a wider road that
## road's width. Not on a bridge's approach, whose walls stand at its own width.
static func widths(c,id: String,points: Array[Vector3],profiled: Array[bool],width: float) -> PackedFloat32Array:
	var out:=PackedFloat32Array();out.resize(points.size());out.fill(width)
	for end in 2:
		var first: int=0 if end==0 else points.size()-1
		var step: int=1 if end==0 else -1
		var goal:=_goes_on(c,id,points[first],points[first]-points[first+step],width)
		if goal<=width+.2 or profiled[first]:continue
		var run:=0.0;var i:=first
		while i>=0 and i<points.size() and run<TAPER and not profiled[i]:
			out[i]=maxf(out[i],lerpf(goal,width,smoothstep(0.0,1.0,run/TAPER)))
			var next:=i+step
			if next>=0 and next<points.size():run+=Vector2(points[next].x-points[i].x,points[next].z-points[i].z).length()
			i=next
	return out

## The width of the one road that begins where this one ends and goes on within 40 degrees of it; else 0.
static func _goes_on(c,id: String,at: Vector3,way: Vector3,width: float) -> float:
	if not c.has_meta("road_ends"):
		var ends:={}
		for f: Dictionary in c.tile_features:
			if f.kind!="road":continue
			for line: Array in c._lines(f.geometry):
				for k in line.size():
					var key:=Vector2i(roundi(line[k][0]*10),roundi(line[k][1]*10))
					if k>0 and k<line.size()-1:
						if ends.has(key):ends[key].append([])
						continue
					var other: Array=line[mini(1,line.size()-1)] if k==0 else line[k-1]
					if not ends.has(key):ends[key]=[]
					ends[key].append([f.id,Surface.width_of(f.tags),Vector2(other[0]-line[k][0],other[1]-line[k][1])])
		c.set_meta("road_ends",ends)
	var found: Array=c.get_meta("road_ends").get(Vector2i(roundi(at.x*10),roundi(at.z*10)),[])
	if found.size()!=2:return 0.0
	for road: Array in found:
		if not road.is_empty() and road[1]>width and absf(road[2].angle_to(Vector2(way.x,way.z)))<.7:return road[1]
	return 0.0

## The arc moved out by VERGE (index 0 is the crossing of the edges, unused).
static func _outside(points: PackedVector2Array) -> PackedVector2Array:
	var out:=points.duplicate()
	for k in range(1,points.size()):
		var along:=(points[mini(k+1,points.size()-1)]-points[maxi(1,k-1)]).normalized().orthogonal()
		if along.dot(points[k]-points[0])<0:along=-along
		out[k]=points[k]+along*VERGE
	return out

## Heights at the corner's points where one of its roads is on an approach's profile, else [].
static func _heights(c,profiles,corner: Dictionary,half_a: float,half_b: float) -> Array:
	if profiles==null or not (profiles.profile_ways.has(corner.a) or profiles.profile_ways.has(corner.b)):return []
	var points: PackedVector2Array=corner.points
	var offset:=Vector2(c.origin.x,c.origin.z)
	var ha=_height(profiles,corner.a,points[1]+offset,half_a)
	var hb=_height(profiles,corner.b,points[-1]+offset,half_b)
	if ha==null and hb==null:return []
	if ha==null:ha=float(c._ground(points[1].x,points[1].y))+.07
	if hb==null:hb=float(c._ground(points[-1].x,points[-1].y))+.07
	# Where the edges cross both roads are at one height, also when one of them goes down from there.
	var x=[_height(profiles,corner.a,points[0]+offset,half_a),_height(profiles,corner.b,points[0]+offset,half_b)].filter(func(h):return h!=null)
	var out:=[(ha+hb)*.5 if x.is_empty() else x.max()]
	for k in range(1,points.size()):out.append(lerpf(ha,hb,(k-1)/float(points.size()-2)))
	return out

## The edge of road `way` near `p`, on the side `out` lies on, also where the road bends: {at, out, height} or {}.
static func _edge_near(profiles,way: String,p: Vector2,half: float,on: Vector2,out: Vector2) -> Dictionary:
	if not profiles.profile_ways.has(way):return {}
	var best:=(half+1.5)*(half+1.5);var found:={}
	for x in [-1,0,1]:
		for z in [-1,0,1]:
			for item: Dictionary in profiles.way_cells[way].get(Vector2i(floori((p.x+x*half)/profiles.CELL),floori((p.y+z*half)/profiles.CELL)),[]):
				var t:=clampf((p-item.a).dot(item.b-item.a)/maxf(.000001,item.a.distance_squared_to(item.b)),0,1)
				var foot: Vector2=item.a.lerp(item.b,t);var n: Vector2=(item.b-item.a).normalized().orthogonal()
				if absf(n.dot(on))>.6 or p.distance_squared_to(foot)>=best:continue
				if n.dot(out)<0:n=-n
				best=p.distance_squared_to(foot);found={at=foot+n*half,out=n,height=lerpf(item.ya,item.yb,t)}
	return found

## The height of road `way` beside the point `p` on its edge, or null.
static func _height(profiles,way: String,p: Vector2,half: float):
	if not profiles.profile_ways.has(way):return null
	var best:=(half+.4)*(half+.4);var height=null
	for x in [-1,0,1]:
		for z in [-1,0,1]:
			for item: Dictionary in profiles.way_cells[way].get(Vector2i(floori((p.x+x*half)/profiles.CELL),floori((p.y+z*half)/profiles.CELL)),[]):
				var t:=clampf((p-item.a).dot(item.b-item.a)/maxf(.000001,item.a.distance_squared_to(item.b)),0,1)
				var d: float=p.distance_squared_to(item.a.lerp(item.b,t))
				if d<best:best=d;height=lerpf(item.ya,item.yb,t)
	return height
