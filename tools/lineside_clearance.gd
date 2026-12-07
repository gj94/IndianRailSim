extends RefCounted
## Lineside clearance: whether anything drawn beside the railway stands inside a track's
## structure gauge (docs/lineside-clearance.md). Used by tools/survey_lineside_clearance.gd
## (the whole map or a few stations) and tests/test_lineside_clearance.gd.
##
## The gauge is the Indian Railways Schedule of Dimensions, broad gauge (1676 mm), for
## new works: the minimum horizontal distance from the centre of a track to any structure,
## by height above rail level. The railway relaid in R109 is new work, and everything the
## game draws is placed anew, so the new-works figures apply everywhere:
##   below rail level (to the sleeper bottoms, 0.5 m down) and up to 305 mm above: 1905 mm
##   305 mm to 1065 mm: 1905 mm increasing to 2360 mm
##   1065 mm to 4420 mm: 2360 mm
##   4420 mm to 4800 mm: nothing within 1700 mm (over the vehicle; the contact wire and
##   its fittings hang at 5.5-6.1 m, footbridges and girders higher)
## Cess grass is no structure: a tuft keeps the 1.905 m at any height (no grass on a track's
## ballast shoulder or in its four-foot); people (platform crowds, gangs) keep 1.75 m, clear
## of the widest coach (LHB, 3.24 m). Platforms are the schedule's own exception: the coping stands 1670-1680 mm from the
## track centre at 760-840 mm above rail. Surfaces of a station up to 0.9 m above rail
## are allowed from 1.6 m.
##
## A track is every edge of the railway's graph (running lines, loops, sidings, yard and
## depot roads); its centre line is the edge's own polyline, the one the track is drawn
## on. Beyond a buffer stop (a node with one edge) no gauge applies.
const RAIL_TOP := .5      # rail top over the graph's track reference (game/track_view.gd)
const LOW := -.5          # below this (sleeper bottoms, the ballast bed: culverts pass under) nothing is checked
const HIGH := 4.8
const REACH := 2.7        # the widest requirement and a margin: tracks further off are not asked
const PLATFORM_HEIGHT := .9
const PLATFORM_REACH := 1.6
const CELL := 4.0
const COARSE := 16.0

var seg_a := PackedVector2Array()
var seg_b := PackedVector2Array()
var seg_y := PackedVector2Array()   # track reference height at a and b
var seg_s := PackedVector2Array()   # s along its edge at a and b
var seg_edge := PackedInt32Array()
var seg_end := PackedInt32Array()   # bit 1: a is a buffer stop, bit 2: b is one
var edge_names: Array[String] = []
var _coarse := {}
var _fine := {}
## Findings by kind, place and 10 m of track: {kind, edge, s, d, h, need, point}.
var findings := {}
## Objects (or meshes) looked at, by kind.
var looked := {}
## Vertices looked at.
var vertices := 0
## MultiMesh instances a headless run cannot read, by kind (see scan()).
var unread := {}
var HEADLESS: bool=DisplayServer.get_name()=="headless"

## The minimum distance from the track centre at `h` metres over rail level; 0 for none.
static func required(h: float) -> float:
	if h<LOW or h>=HIGH:return 0.0
	if h<.305:return 1.905
	if h<1.065:return lerpf(1.905,2.36,(h-.305)/.76)
	if h<4.42:return 2.36
	return 1.7

## `areas`: only tracks with a point in one of these rectangles (x, z) are indexed;
## empty for the whole railway.
func _init(graph, areas: Array=[]) -> void:
	var degree := {}
	for id: String in graph.edges:
		var e: Dictionary=graph.edges[id]
		degree[e.a]=int(degree.get(e.a,0))+1
		degree[e.b]=int(degree.get(e.b,0))+1
	for id: String in graph.edges:
		var e: Dictionary=graph.edges[id]
		var pts: PackedVector3Array=e.points
		if not areas.is_empty() and not _touches(pts,areas):continue
		var number:=edge_names.size();edge_names.append(id)
		var cum: Array=e.cum
		for i in range(1,pts.size()):
			var a:=Vector2(pts[i-1].x,pts[i-1].z);var b:=Vector2(pts[i].x,pts[i].z)
			if a.distance_squared_to(b)<1e-6:continue
			var index:=seg_a.size()
			seg_a.append(a);seg_b.append(b)
			seg_y.append(Vector2(pts[i-1].y,pts[i].y))
			seg_s.append(Vector2(float(cum[i-1]),float(cum[i])))
			seg_edge.append(number)
			var flags:=0
			if i==1 and int(degree.get(e.a,0))==1:flags|=1
			if i==pts.size()-1 and int(degree.get(e.b,0))==1:flags|=2
			seg_end.append(flags)
			var lo:=Vector2(minf(a.x,b.x),minf(a.y,b.y))-Vector2.ONE*(REACH+CELL*1.5)
			var hi:=Vector2(maxf(a.x,b.x),maxf(a.y,b.y))+Vector2.ONE*(REACH+CELL*1.5)
			for x in range(floori(lo.x/COARSE),floori(hi.x/COARSE)+1):
				for z in range(floori(lo.y/COARSE),floori(hi.y/COARSE)+1):
					var key:=Vector2i(x,z)
					if not _coarse.has(key):_coarse[key]=PackedInt32Array()
					_coarse[key].append(index)

static func _touches(pts: PackedVector3Array, areas: Array) -> bool:
	for i in range(0,pts.size(),4)+[pts.size()-1]:
		for r: Rect2 in areas:
			if r.has_point(Vector2(pts[i].x,pts[i].z)):return true
	return false

## Segments that may come within REACH of a CELL square (memoised).
func _near(x: float, z: float) -> PackedInt32Array:
	var cx:=floori(x/CELL);var cz:=floori(z/CELL)
	var key:=(cx+(1<<24))*(1<<26)+(cz+(1<<24))
	var found=_fine.get(key)
	if found!=null:return found
	var list:=PackedInt32Array()
	var centre:=Vector2((cx+.5)*CELL,(cz+.5)*CELL)
	var limit:=REACH+CELL*.75
	var source=_coarse.get(Vector2i(floori(centre.x/COARSE),floori(centre.y/COARSE)))
	if source!=null:
		for i: int in source:
			if centre.distance_to(Geometry2D.get_closest_point_to_segment(centre,seg_a[i],seg_b[i]))<limit:list.append(i)
	_fine[key]=list
	return list

## Checks absolute points of one kind of object. `station`: the platform exception applies.
## Two kinds are no structures and keep a flat distance at any height: "cess_grass" the
## gauge's 1.905 m at rail level (no tuft on a track's ballast shoulder or in its
## four-foot), "person..." (passengers, workers) PERSON, clear of the widest coach.
const PERSON := 1.75
func points(list: PackedVector3Array, kind: String, station: bool=false) -> void:
	var flat:=1.905 if kind=="cess_grass" else (PERSON if kind.begins_with("person") else 0.0)
	vertices+=list.size()
	for p: Vector3 in list:
		var near:=_near(p.x,p.z)
		if near.is_empty():continue
		var q:=Vector2(p.x,p.z)
		for i: int in near:
			var a:=seg_a[i];var ab:=seg_b[i]-a
			var t:=(q-a).dot(ab)/ab.length_squared()
			if (t<0.0 and seg_end[i]&1) or (t>1.0 and seg_end[i]&2):continue
			t=clampf(t,0,1)
			var d:=q.distance_to(a+ab*t)
			if d>=REACH:continue
			var h:=p.y-(lerpf(seg_y[i].x,seg_y[i].y,t)+RAIL_TOP)
			var need:=flat if flat>0.0 else required(h)
			if d>=need:continue
			if station and h<=PLATFORM_HEIGHT and d>=PLATFORM_REACH:continue
			_record(kind,i,t,d,h,need,p)

func _record(kind: String, i: int, t: float, d: float, h: float, need: float, p: Vector3) -> void:
	var edge:=edge_names[seg_edge[i]]
	var s:=lerpf(seg_s[i].x,seg_s[i].y,t)
	var key:="%s|%s|%d" % [kind,edge,floori(s/10.0)]
	var old=findings.get(key)
	if old!=null and need-d<=float(old.need)-float(old.d):return
	findings[key]={kind=kind,edge=edge,s=s,d=d,h=h,need=need,point=p}

## Checks every mesh under `node` (not yet in a tree), whose parent stands at `base`
## (absolute). `kind_of(node) -> String` names the kind of each mesh; "" leaves it out.
func scan(node: Node, base: Transform3D, kind_of: Callable, station: bool=false) -> void:
	var xf:=base
	if node is Node3D:
		if not (node as Node3D).visible:return
		xf=base*(node as Node3D).transform
	if node is MeshInstance3D and (node as MeshInstance3D).mesh!=null:
		var kind: String=kind_of.call(node)
		if not kind.is_empty():
			looked[kind]=int(looked.get(kind,0))+1
			var mesh: Mesh=(node as MeshInstance3D).mesh
			for k in mesh.get_surface_count():
				var arrays:=mesh.surface_get_arrays(k)
				if arrays.is_empty() or arrays[Mesh.ARRAY_VERTEX]==null:continue
				points(xf*(arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array),kind,station)
	elif node is MultiMeshInstance3D and (node as MultiMeshInstance3D).multimesh!=null:
		var kind: String=kind_of.call(node)
		var mm: MultiMesh=(node as MultiMeshInstance3D).multimesh
		if not kind.is_empty() and mm.mesh!=null:
			if HEADLESS:
				# The dummy renderer of a headless run keeps no instance transforms (every
				# instance reads as the node's own place): count them as not looked at.
				unread[kind]=int(unread.get(kind,0))+mm.instance_count
			else:
				looked[kind]=int(looked.get(kind,0))+mm.instance_count
				var shape:=_shape(mm.mesh)
				for n in mm.instance_count:points(xf*mm.get_instance_transform(n)*shape,kind,station)
	for child in node.get_children():scan(child,xf,kind_of,station)

## The vertices of a mesh's outline in plan (its convex hull in x, z): for a rule that
## does not change with height, as near to any line outside it as the whole mesh is.
static func outline(mesh: Mesh) -> PackedVector3Array:
	var all: PackedVector3Array=mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var flat:=PackedVector2Array()
	for p in all:flat.append(Vector2(p.x,p.z))
	var out:=PackedVector3Array()
	for q in Geometry2D.convex_hull(flat):out.append(Vector3(q.x,0,q.y))
	return out

## A mesh's bounding box's corners.
static func corners(mesh: Mesh) -> PackedVector3Array:
	var out:=PackedVector3Array()
	var box:=mesh.get_aabb()
	for c in 8:out.append(box.get_endpoint(c))
	return out

## A mesh's vertices (every n-th of a big one, at most about 2000), or its bounding
## box's corners when its arrays cannot be read.
static var _shapes := {}
static func _shape(mesh: Mesh) -> PackedVector3Array:
	if _shapes.has(mesh):return _shapes[mesh]
	var all:=PackedVector3Array()
	for k in mesh.get_surface_count():
		var arrays:=mesh.surface_get_arrays(k)
		if arrays.is_empty() or arrays[Mesh.ARRAY_VERTEX]==null:continue
		all.append_array(arrays[Mesh.ARRAY_VERTEX])
	var out:=PackedVector3Array()
	if all.is_empty():
		var box:=mesh.get_aabb()
		for c in 8:out.append(box.get_endpoint(c))
	else:
		var stride:=maxi(1,all.size()/2000)
		for i in range(0,all.size(),stride):out.append(all[i])
	_shapes[mesh]=out
	return out

## Findings, worst first, merged into objects: one per kind and 10 m of track, and a
## run of neighbouring 10 m pieces of the same kind and track is one object.
func objects() -> Array:
	var list:=findings.values()
	list.sort_custom(func(a,b):return a.kind<b.kind if a.kind!=b.kind else (a.edge<b.edge if a.edge!=b.edge else a.s<b.s))
	var out:=[]
	for f: Dictionary in list:
		if not out.is_empty():
			var last: Dictionary=out[-1]
			if last.kind==f.kind and last.edge==f.edge and f.s-last.s_end<=12.0:
				last.s_end=f.s
				if f.need-f.d>last.need-last.d:
					for key in ["d","h","need","point","s"]:last[key]=f[key]
				continue
		var entry:=f.duplicate();entry.s_end=f.s
		out.append(entry)
	out.sort_custom(func(a,b):return a.need-a.d>b.need-b.d)
	return out
