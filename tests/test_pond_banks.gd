extends RefCounted
const Chunk:=preload("res://game/geographic_scenery_chunk.gd")
const Banks:=preload("res://game/geographic_water_bank.gd")
const Streams:=preload("res://game/geographic_stream_surface.gd")
const Surface:=preload("res://game/geographic_road_support.gd")
class Ground:
	var station_sites:={}
	var formation_support=null
	var rail_distance:=100.0
	var rail_height:=-INF
	var curved:=false
	var tiles:={}
	func tile(key):return tiles.get(key,{})
	func ground_at(x,z):return 2.0+sin(x*.1)*2+cos(z*.15) if curved else 2.0
	func nearest_rail(_x,_z):return {distance=rail_distance,height=rail_height}
func fixture(distance: float):
	var geo=Ground.new();geo.rail_distance=distance
	var c=Chunk.new(geo,{},null)
	c.water_levels=[{height=6.0,geometry={type="Polygon",coordinates=[[[30,30],[60,30],[60,60],[30,60],[30,30]]]}}]
	c._index_shores();return c
func test_low_pond_bank_rises_to_water_without_modifying_rail_corridor():
	return fixture(100)._ground(29,45)>6 and fixture(10)._ground(29,45)==2.0
func test_bank_rise_fades_gradually_away_from_rail_and_shore():
	var last:=2.0
	for distance in [16.0,18.0,22.0,26.0,28.0]:
		var h: float=fixture(distance)._ground(29,45)
		if h<last or h>6.22:return "Nonmonotonic rail transition"
		last=h
	var c=fixture(100)
	return c._ground(20,45)==2.0 and c._ground(25,45)<c._ground(29,45)
func test_confined_bank_has_grounded_face_and_clear_formation():
	var c=fixture(10);var water=c.water_levels[0];var faces:=Banks.faces(c,{geometry=water.geometry,water_height=water.height})
	if faces.is_empty():return "Missing confined pond face"
	for face in faces:
		if face.top<6.06 or face.low_a>2 or face.low_b>2:return "Suspended face"
	c.geo.rail_distance=2
	return Banks.faces(c,{geometry=water.geometry,water_height=water.height}).is_empty()
func test_no_retaining_face_on_artificial_tile_boundary():
	var c=fixture(10)
	var feature={geometry={type="Polygon",coordinates=[[[0,0],[512,0],[512,512],[0,512],[0,0]]]},water_height=6.0}
	return Banks.faces(c,feature).is_empty()
func test_stream_triangles_follow_actual_ground_including_bends():
	var c=Chunk.new(Ground.new(),{},null);c.geo.curved=true
	c.batch=preload("res://game/geographic_mesh.gd").new()
	Streams.draw(c,{tags={waterway="stream"},geometry={type="LineString",coordinates=[[10,10],[80,80],[100,30]]}})
	var arrays=c.batch.surfaces.water.commit().surface_get_arrays(0)
	var points: PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
	for i in range(0,points.size(),3):
		for p in [points[i],points[i+1],points[i+2],(points[i]+points[i+1]+points[i+2])/3]:
			if absf(p.y-Surface.surface_height(c,Vector2(p.x,p.z))-.04)>.0001:return "Stream leaves terrain plane"
	return true
func test_covered_stream_emits_no_water_mesh():
	var c=Chunk.new(Ground.new(),{},null);c.batch=preload("res://game/geographic_mesh.gd").new()
	Streams.draw(c,{tags={waterway="stream",covered="yes"},geometry={type="LineString",coordinates=[[10,10],[80,80]]}})
	return c.batch.surfaces.is_empty()

func test_retaining_faces_leave_adjacent_roads_open():
	var c=fixture(10)
	c.geo.tiles[Vector2i.ZERO]={features=[{kind="road",tags={highway="residential"},geometry={type="LineString",coordinates=[[30,20],[30,70]]}}]}
	var water=c.water_levels[0]
	var faces:=Banks.faces(c,{geometry=water.geometry,water_height=water.height})
	return not faces.is_empty() and faces.all(func(face):return minf(face.a.x,face.b.x)>33)

## Beside a track that lies well over the water the bank comes up to it; where the track is low the ground stays.
func test_bank_comes_up_beside_a_high_track_and_not_beside_a_low_one():
	var c=fixture(10);c.geo.rail_height=7.0
	if c._ground(29,45)<=6.0:return "The bank beside a high track lies under the water"
	if c._ground(15,45)!=2.0:return "Ground far from the water was raised"
	c=fixture(10);c.geo.rail_height=6.6
	return c._ground(29,45)==2.0

## Two pieces of one lake have no wall between them; a pond that stands higher keeps its own.
func test_no_wall_between_two_pieces_of_one_lake():
	var c=fixture(100);var own={geometry=c.water_levels[0].geometry,water_height=6.0}
	var beside:={height=6.0,geometry={type="Polygon",coordinates=[[[60,20],[90,20],[90,70],[60,70],[60,20]]]}}
	var there:=func(): return Banks.faces(c,own).any(func(f):return is_equal_approx(f.a.x,60.0) and is_equal_approx(f.b.x,60.0))
	c.geo.rail_distance=10
	if not there.call():return "The test's pond has no wall to begin with"
	c.water_levels.append(beside);c.ground_samples.clear()
	if there.call():return "A wall stands in the lake"
	beside.height=4.0;c.ground_samples.clear()
	return there.call()

## The whole map: how many metres of wall hold water back from lower land at the railway's own bridges over it. There
## were 2,644 m at 146 places before the banks came up. And the ground of the track's bed is not touched by that.
func test_few_walls_hold_the_lakes_back_at_the_bridges():
	var Map:=preload("res://sim/layouts/kerala_coast.gd");Map.todays_railway(false)
	var w=Map.build(true)
	var geo=preload("res://game/geographic_data.gd").new(w.scenery.route);geo.install_railway(w)
	Map.todays_railway(true)
	var tiles:={};var spans:={}
	for s: Dictionary in geo.segments:
		var span: Dictionary=geo.bridge_at(s.s)
		if span.is_empty() or span.get("water_height")==null:continue
		for p: Vector3 in [s.a,s.b]:
			for x in [-60,60]:
				for z in [-60,60]:tiles[Vector2i(floori((p.x+x)/512),floori((p.z+z)/512))]=true
	var metres:=0.0;var between:=0.0;var moved:=[]
	for key: Vector2i in tiles:
		var c=Chunk.new(geo,{},null);c.origin=Vector3(key.x*512,0,key.y*512);c.tile_features=geo.tile(key).get("features",[])
		for f: Dictionary in c.tile_features:
			if f.kind=="water":c.water_levels.append({geometry=f.geometry,height=f.get("water_height",0.0)})
		c._index_shores()
		for f: Dictionary in c.tile_features:
			if f.kind!="water":continue
			for face: Dictionary in Banks.faces(c,f):
				if face.rail_distance>40.0:continue
				if Banks.water_goes_on(c,f,(face.a+face.b)*.5+face.side*.6,f.get("water_height",0.0)):between+=1
				metres+=face.a.distance_to(face.b)
		for s: Dictionary in geo.segments:
			var p: Vector3=(s.a+s.b)*.5
			if floori(p.x/512)!=key.x or floori(p.z/512)!=key.y or not geo.bridge_at(s.s).is_empty():continue
			var side: Vector3=(s.b-s.a).normalized().cross(Vector3.UP)*2.0
			for q: Vector3 in [p-side,p,p+side]:
				var is_:=float(c._ground(q.x-c.origin.x,q.z-c.origin.z));var was: float=geo.ground_at(q.x,q.z)
				if is_>was+.02 and is_>p.y-.45:moved.append("%.0f,%.0f %+.2f" % [q.x,q.z,is_-was])
	if not moved.is_empty():return "%d places were raised into the track's bed: %s" % [moved.size(),moved.slice(0,4)]
	print("walls ",metres," between ",between," tiles ",tiles.size())
	return true if between==0 and metres<400.0 and tiles.size()>100 else "%.0f m of wall, %.0f pieces inside a lake, %d tiles" % [metres,between,tiles.size()]
