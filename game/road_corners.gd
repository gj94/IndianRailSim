extends RefCounted
## The corners where roads meet, rounded: a patch of the wider road's tar between the two roads' edges and an arc that
## touches both, with a narrow verge outside it (docs/road-shifts.md). Drawn once for a tile, with its first road.
const Shifts := preload("res://game/road_shifts.gd")
const Surface := preload("res://game/geographic_road_surface.gd")
const Finishes := preload("res://game/geographic_road_finishes.gd")
const VERGE := .5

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
			for k in range(2,points.size()):
				var tri:=[Vector3(points[0].x,heights[0],points[0].y),Vector3(points[k-1].x,heights[k-1],points[k-1].y),Vector3(points[k].x,heights[k],points[k].y)]
				var normal: Vector3=(tri[2]-tri[0]).cross(tri[1]-tri[0]).normalized()
				if normal.y<0:normal=-normal
				c.batch.triangle(finish,tri[0],tri[1],tri[2],normal,Color.WHITE,[points[0]+offset,points[k-1]+offset,points[k]+offset],[Vector2(.3,0),Vector2(.3,0),Vector2(.3,0)])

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
	var out:=[(ha+hb)*.5]
	for k in range(1,points.size()):out.append(lerpf(ha,hb,(k-1)/float(points.size()-2)))
	return out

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
