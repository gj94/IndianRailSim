extends RefCounted
## Road bridges and flyovers (docs/road-bridges.md): their piers keep off the tracks, their decks are wider than the road and
## their girders deep, and they stay clear of the wires.
const Works:=preload("res://game/road_bridge_works.gd")
const Kerala:=preload("res://sim/layouts/kerala_coast.gd")
static var _data:={}
static var _tracks:={}
func data() -> Dictionary:
	if _data.is_empty():_data=JSON.parse_string(FileAccess.get_file_as_string(Works.PATH))
	return _data
static var _heights
## The road heights of the whole map (the runner starts each test on a part of it).
func heights():
	if _heights==null:
		Kerala.todays_railway(false)
		_heights=preload("res://game/geographic_road_profiles.gd").new()
		Kerala.todays_railway(true)
	return _heights
## Every track of the whole map as pieces in 64 m cells: [a, b] with heights.
func tracks() -> Dictionary:
	if not _tracks.is_empty():return _tracks
	Kerala.todays_railway(false)
	var world=Kerala.build()
	Kerala.todays_railway(true)
	for edge: Dictionary in world.graph.edges.values():
		for i in range(1,edge.points.size()):
			var a: Vector3=edge.points[i-1];var b: Vector3=edge.points[i]
			for x in range(floori(minf(a.x,b.x)/64),floori(maxf(a.x,b.x)/64)+1):
				for z in range(floori(minf(a.z,b.z)/64),floori(maxf(a.z,b.z)/64)+1):
					if not _tracks.has(Vector2i(x,z)):_tracks[Vector2i(x,z)]=[]
					_tracks[Vector2i(x,z)].append([a,b])
	return _tracks
## The nearest track lower than `below`: {distance, along, height}.
func nearest(p: Vector2,below: float) -> Dictionary:
	var best:={distance=INF,along=Vector2.ZERO,height=0.0}
	var cell:=Vector2i(floori(p.x/64),floori(p.y/64))
	for x in range(cell.x-1,cell.x+2):
		for z in range(cell.y-1,cell.y+2):
			for piece: Array in tracks().get(Vector2i(x,z),[]):
				if piece[0].y>below:continue
				var a:=Vector2(piece[0].x-p.x,piece[0].z-p.y);var b:=Vector2(piece[1].x-p.x,piece[1].z-p.y)
				var q:=Geometry2D.get_closest_point_to_segment(Vector2.ZERO,a,b)
				if q.length()<best.distance:best={distance=q.length(),along=(b-a).normalized(),height=piece[0].y}
	return best
func columns(row: Array) -> Array:
	var at:=Vector2(row[0],row[1]);var cap:=Vector2(row[2],row[3])
	if row.size()==12:return [at+cap*row[10],at+cap*row[11]]
	var middle: Vector2=at+cap*(row[4]-row[5])*.5
	var wide: float=row[4]+row[5]
	var reach: float=wide*({0:.27 if wide<13.0 else .36,1:0.0,2:.37,4:.5} as Dictionary).get(int(row[6]),.5)
	return [middle-cap*reach,middle,middle+cap*reach]
func test_no_pier_stands_on_a_track():
	var profiles=heights()
	var close:=[];var count:=0
	for tile in data().supports.values():
		for row: Array in tile:
			var sample: Dictionary=profiles.sample(row[8],Vector2(row[0],row[1]))
			if sample.is_empty():continue
			count+=1
			for p: Vector2 in columns(row):
				if nearest(p,sample.height-4.0).distance<2.9:close.append([row[8],p,int(row[6]),snappedf(nearest(p,sample.height-4.0).distance,.01)]);break
	if count<7000:return "Only %d piers have a road over them" % count
	# One yard is wider than any span: its pier is known (docs/road-bridges.md).
	return true if close.size()<=6 else "%d of %d piers stand on a track: %s" % [close.size(),count,str(close.slice(0,24))]
func test_piers_stand_along_the_track_under_a_slanting_bridge():
	var profiles=heights()
	var along:=0;var across:=0
	for tile in data().supports.values():
		for row: Array in tile:
			if int(row[6])>2:continue
			var sample: Dictionary=profiles.sample(row[8],Vector2(row[0],row[1]))
			if sample.is_empty():continue
			var track:=nearest(Vector2(row[0],row[1]),sample.height-4.0)
			if track.distance>15.0:continue
			if absf(track.along.dot(Vector2(row[2],row[3])))>.97:along+=1
			else:across+=1
	return true if along>across*3 and along>300 else "%d piers along their track, %d not" % [along,across]
func test_a_deck_over_the_railway_is_deep_and_wider_than_its_road():
	var deep:=0
	for way in data().ways:
		for run: Array in data().ways[way]:
			if int(run[0])==0 and int(run[1])<2 and is_equal_approx(run[2],2.2):deep+=1
	if deep<250:return "%d decks with full girders" % deep
	return Works.girders(12.0)>=5 and Works.girders(8.5)>=4 and Works.girders(3.0)==2
func test_girders_clear_the_wires():
	# Contact wire 5.5 m and catenary 7.1 m over the track; the road's surface less its girders stays over them.
	var profiles=heights()
	var low:=[]
	for way in data().ways:
		for run: Array in data().ways[way]:
			if int(run[0])!=0:continue
			var v: Array=run[4]
			for i in range(0,v.size(),4):
				var p:=Vector2(v[i],v[i+1])
				var sample: Dictionary=profiles.sample(way,p)
				if sample.is_empty():continue
				var track:=nearest(p,sample.height-4.0)
				if track.distance<2.0 and sample.height-run[2]-track.height<6.9:low.append([way,p,sample.height-run[2]-track.height]);break
	return true if low.size()<=3 else "%d decks hang into the wires: %s" % [low.size(),str(low.slice(0,6))]
func test_footbridges_clear_the_tracks_and_the_wires():
	var bad:=[];var count:=0
	for tile in data().foot.values():
		for row: Array in tile:
			count+=1
			var a:=Vector2(row[0],row[1]);var b:=Vector2(row[2],row[3]);var axis:=(b-a).normalized()
			# The landings and their stairs beside the line, 3 m and more from the nearest track to their middles.
			for end in 2:
				var at:=a if end==0 else b
				var down:=Vector2(row[5+end*2],row[6+end*2])
				for k in 20:
					if nearest(at+down*k,row[4]-4.0).distance<3.6:bad.append(["stair",at,k]);break
			for t in row[10]:
				if nearest(a+axis*float(t),row[4]-4.0).distance<2.9:bad.append(["trestle",a,t])
			for k in 21:
				var track:=nearest(a.lerp(b,k/20.0),row[4]-4.0)
				if track.distance<2.0 and row[4]-Works.FOOT_DEEP-track.height<7.4:bad.append(["low",a,row[4]-track.height])
	if count<10:return "Only %d footbridges" % count
	return true if bad.is_empty() else str(bad.slice(0,8))

class Tile:
	var origin:=Vector3.ZERO
	var mapped_road_clearance:=preload("res://game/geographic_scenery_occupancy.gd").new()
## A house may stand beside a deck or a ramp's wall, not under its edge.
func test_houses_keep_off_the_whole_width_of_a_deck():
	var looked:=0
	var tiles: Array=data().near.keys()
	for n in range(0,tiles.size(),maxi(1,tiles.size()/40)):
		var tile:=Tile.new();var parts: PackedStringArray=str(tiles[n]).split("_")
		tile.origin=Vector3(int(parts[0])*512,0,int(parts[1])*512)
		Works.reserve(tile)
		var here:=Vector2(tile.origin.x,tile.origin.z)
		for way: String in data().near[tiles[n]].slice(0,3):
			for run: Array in data().ways[way]:
				var v: Array=run[4]
				for i in range(4,v.size(),4):
					var a:=Vector2(v[i-4],v[i-3])-here;var b:=Vector2(v[i],v[i+1])-here
					var middle:=(a+b)*.5
					if a.distance_to(b)<4 or not Rect2(0,0,512,512).has_point(middle):continue
					var right:=(b-a).normalized().orthogonal()
					for edge: Vector2 in [middle-right*(v[i-2]+v[i+2])*.5,middle+right*(v[i-1]+v[i+3])*.5]:
						looked+=1
						if tile.mapped_road_clearance.clear_polygon(PackedVector2Array([edge,edge+Vector2(.1,0),edge+Vector2(.1,.1)]),.05):return "%s: a house could stand in the edge of the deck at %s" % [way,edge+here]
	return true if looked>50 else "only %d places looked at" % looked

## Where two raised roads meet, footpath and barrier go round the corner without a break: the edge turns by less than 50
## degrees from one point to the next, and does not jump in height. Both roads leave their own barriers out there.
func test_the_edge_goes_round_the_corner_between_raised_roads():
	const Corners := preload("res://game/road_corners.gd")
	const Shifts := preload("res://game/road_shifts.gd")
	const Works := preload("res://game/road_bridge_works.gd")
	const Surface := preload("res://game/geographic_road_surface.gd")
	var Map:=preload("res://sim/layouts/kerala_coast.gd");Map.todays_railway(false)
	var w=Map.build(true)
	var geo=preload("res://game/geographic_data.gd").new(w.scenery.route);geo.install_railway(w)
	geo.road_profiles=preload("res://game/geographic_road_profiles.gd").new()
	Map.todays_railway(true)
	Works._load()
	var tiles:={}
	for way: String in Works._ways:
		for run: Dictionary in Works._ways[way]:
			var at: Vector2=run.bounds.get_center();tiles[Vector2i(floori(at.x/512),floori(at.y/512))]=true
	var made:=0;var wrong:=[];var keys:=tiles.keys();keys.sort()
	for i in range(0,keys.size(),4):
		var key: Vector2i=keys[i]
		var c=preload("res://game/geographic_scenery_chunk.gd").new(geo,{},null);c.origin=Vector3(key.x*512,0,key.y*512);c.tile_features=geo.tile(key).get("features",[])
		var halves:={}
		for f: Dictionary in c.tile_features:
			if f.kind=="road":halves[f.id]=Surface.width_of(f.tags)*.5
		for corner: Dictionary in Shifts.corners(key):
			if not halves.has(corner.a) or not halves.has(corner.b):continue
			var edge:=Corners.raised(c,corner,halves[corner.a],halves[corner.b])
			if edge.is_empty():continue
			made+=1
			if not Corners.openings(c).has(corner.a) or not Corners.openings(c).has(corner.b):wrong.append("no opening %s" % (corner.points[0]+Vector2(key*512)))
			for k in range(1,edge.points.size()):
				if absf((edge.out[k-1] as Vector2).angle_to(edge.out[k]))>deg_to_rad(50) or absf(edge.heights[k]-edge.heights[k-1])>.6:
					wrong.append("%s at %.0f,%.0f" % [corner.a,corner.points[0].x+key.x*512,corner.points[0].y+key.y*512]);break
	print("raised corners ",made,", with a break ",wrong.size()," ",wrong.slice(0,10))
	return true if made>40 and wrong.size()<=made/50 else "%d of %d corners break: %s" % [wrong.size(),made,wrong.slice(0,5)]
