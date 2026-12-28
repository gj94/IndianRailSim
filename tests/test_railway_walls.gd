extends RefCounted
## No wall or fence stands on the railway's own ground (docs/houses.md, "Walls along the line"): tiles beside
## stations of every line, held against the tracks as the simulation lays them, loops and yard roads too.
## TRAIN_GAME_WALLS=1 prints the count; TRAIN_GAME_WALLS=all takes a tile beside every station.
const Kerala:=preload("res://sim/layouts/kerala_coast.gd")
const Open:=preload("res://game/open_trackside.gd")
const LEAST:=3.5      # m from the middle of any track
const BEHIND:=12.0    # m: a track this near on the far side means "between two tracks"
const TILE:=512.0

func test_walls_keep_off_every_track_and_platform():
	var was: bool=Open.enabled
	Kerala.todays_railway(false)
	var result=_check()
	Kerala.todays_railway(true);Open.enabled=was
	return result

func _check():
	var w: RailWorld=Kerala.build(true)
	w.trains.clear()
	var stand_in:=Train.new("LOOK",20.0);stand_in.lifecycle="active"
	stand_in.path=[{edge=w.stations[0].platform_tracks[0],dir=1}];stand_in.head_s=100.0
	w.trains[stand_in.id]=stand_in
	Open.prepare();Open.enabled=true
	var keys:=_tiles(w)
	if keys.is_empty():return true # a copy without the packs of houses
	var tree: SceneTree=Engine.get_main_loop()
	var stage:=Node3D.new();tree.root.add_child(stage)
	var view=preload("res://game/geographic_world.gd").new()
	view.selected_train=stand_in.id
	view.build(w,stage)
	# Every piece of track by the cells of 64 m it touches, straight from the graph.
	var bins:={}
	for id: String in w.graph.edges:
		var line: PackedVector3Array=PackedVector3Array(w.graph.edges[id].points)
		for i in range(1,line.size()):
			var a:=Vector2(line[i-1].x,line[i-1].z);var b:=Vector2(line[i].x,line[i].z)
			var low:=Vector2i((a.min(b)/64.0).floor());var high:=Vector2i((a.max(b)/64.0).floor())
			for x in range(low.x,high.x+1):
				for y in range(low.y,high.y+1):
					if not bins.has(Vector2i(x,y)):bins[Vector2i(x,y)]=[]
					bins[Vector2i(x,y)].append([a,b])
	var platforms:=_platforms(w)
	var wrong:=[];var count:=0
	for key: Vector2i in keys:
		var c=preload("res://game/geographic_scenery_chunk.gd").new(view.geo,view.materials,view.assets)
		var built: Dictionary=c.build(key)
		var o:=Vector2(key)*TILE
		var spans:=[] # [from, to] on the ground, absolute
		for p: Dictionary in built.node.get_meta("railway_walls",[]):spans.append([Vector2(p.a.x,p.a.z)+o,Vector2(p.b.x,p.b.z)+o])
		for run: Array in built.node.get_meta("old_boundary",[]):
			for i in range(1,run.size()):spans.append([Vector2(run[i-1].x,run[i-1].z),Vector2(run[i].x,run[i].z)])
		for span: Array in spans:
			count+=1
			var fault:=_fault(span[0],span[1],bins,platforms)
			if not fault.is_empty():wrong.append("%s at xz:%.0f,%.0f" % [fault,span[0].x,span[0].y])
		built.node.free()
	stage.free()
	if OS.get_environment("TRAIN_GAME_WALLS")!="":print("WALLS %d panels in %d tiles, %d wrong %s" % [count,keys.size(),wrong.size(),wrong.slice(0,12)])
	if count<60:return "Only %d panels in %d tiles: this proves nothing" % [count,keys.size()]
	return true if wrong.is_empty() else "%d of %d panels: %s" % [wrong.size(),count,wrong.slice(0,3)]

## A tile at one end of the station with the most tracks on each line (and on the coast north and south).
func _tiles(w: RailWorld) -> Array:
	var best: Variant={}
	for i in w.stations.size():
		var station: Dictionary=w.stations[i]
		if station.get("cabin",false) or station.platform_tracks.is_empty():continue
		var line:="%s%s" % [station.get("line",""),station.get("north",false)]
		if not best.has(line) or station.platform_tracks.size()>w.stations[best[line]].platform_tracks.size():best[line]=i
	# (Two where walls once stood between the station's tracks, 27 Dec 2026.)
	var out:=[Vector2i(395,10),Vector2i(340,166)].filter(func(key):return Open.covers(key))
	if OS.get_environment("TRAIN_GAME_WALLS")=="all":best=w.stations.size() # every station, some minutes
	for i: int in (range(best) if best is int else best.values()):
		if w.stations[i].platform_tracks.is_empty():continue
		var edge: String=w.stations[i].platform_tracks[0]
		var length: float=w.graph.edges[edge].length
		for s in [length if i%2==0 else 0.0]:
			var p: Vector3=w.graph.position(edge,s)+w.graph.tangent(edge,s,1)*(250.0 if s>0.0 else -250.0)
			var key:=Vector2i(floori(p.x/TILE),floori(p.z/TILE))
			if Open.covers(key) and not out.has(key):out.append(key)
	return out

func _platforms(w: RailWorld) -> Array:
	var out:=[]
	for station in w.stations:
		for face in preload("res://sim/platform_faces.gd").entries(station):
			var span:=preload("res://sim/berth_clearance.gd").platform_span(w,face.edge)
			for s in range(floori(span.x),ceili(span.y),12):
				var a:=w.graph.position(face.edge,s);var b:=w.graph.position(face.edge,minf(s+12,span.y))
				var right: Vector3=w.graph.tangent(face.edge,s,1).cross(Vector3.UP)*face.platform_side
				var ring:=PackedVector2Array()
				for p: Vector3 in [a+right*1.7,b+right*1.7,b+right*(2.1+face.platform_width),a+right*(2.1+face.platform_width)]:ring.append(Vector2(p.x,p.z))
				out.append(ring)
	return out

func _fault(a: Vector2,b: Vector2,bins: Dictionary,platforms: Array) -> String:
	var near:=[]
	var low:=Vector2i(((a.min(b)-Vector2(20,20))/64.0).floor());var high:=Vector2i(((a.max(b)+Vector2(20,20))/64.0).floor())
	for x in range(low.x,high.x+1):
		for y in range(low.y,high.y+1):near.append_array(bins.get(Vector2i(x,y),[]))
	if near.is_empty():return "" # no track within reach
	var middle:=(a+b)*.5
	var least:=INF;var foot:=middle
	for piece: Array in near:
		var q:=Geometry2D.get_closest_points_between_segments(a,b,piece[0],piece[1])
		if q[0].distance_to(q[1])<LEAST:return "%.1f m from a track" % q[0].distance_to(q[1])
		var on:=Geometry2D.get_closest_point_to_segment(middle,piece[0],piece[1])
		if on.distance_to(middle)<least:least=on.distance_to(middle);foot=on
	var beyond:=middle+(middle-foot).normalized()*BEHIND
	for piece: Array in near:
		if Geometry2D.segment_intersects_segment(middle,beyond,piece[0],piece[1])!=null:return "between two tracks"
	for ring: PackedVector2Array in platforms:
		if ring[0].distance_squared_to(middle)<900.0 and Geometry2D.is_point_in_polygon(middle,ring):return "on a platform"
	return ""
