extends RefCounted
const Homesteads:=preload("res://game/kerala_homesteads.gd")
const Chunk:=preload("res://game/geographic_scenery_chunk.gd")
const RAIL_Z:=60.0
const ROAD_Z:=150.0
class Land:
	var station_sites:={}
	var vegetation_clearance=null
	func ground_at(_x: float,_z: float) -> float:return 3.0
	func nearest_rail(_x: float,z: float) -> Dictionary:return {distance=absf(z-60.0),s=10000.0}
class Assets:
	var catalog:={}

func _chunk(tile_x: int) -> Chunk:
	var assets:=Assets.new()
	assets.catalog=JSON.parse_string(FileAccess.get_file_as_string("res://assets/models/scenery/manifest.json"))
	var c:=Chunk.new(Land.new(),{},assets)
	c.origin=Vector3(tile_x*512,0,0)
	c.mask.resize(4096);c.mask.fill(1)
	# One residential lane running east-west across both tiles.
	var a:=Vector2(-600,ROAD_Z)-Vector2(c.origin.x,0);var b:=Vector2(1200,ROAD_Z)-Vector2(c.origin.x,0)
	c.tile_features=[{kind="road",id="lane",tags={"highway":"residential"},geometry={type="LineString",coordinates=[[a.x,a.y],[b.x,b.y]]}}]
	c._register_occupied(c.tile_features)
	return c

func _houses(tile_x: int) -> Array:
	var c:=_chunk(tile_x)
	return Homesteads.infill(c,c.tile_features)

func test_homesteads_line_the_lane_inside_their_tile_and_clear_of_the_railway():
	var ids:={}
	for tile in [0,1]:
		var houses:=_houses(tile)
		if houses.size()<8:return "Too few homesteads on a 512 m lane: %d" % houses.size()
		for h in houses:
			if ids.has(h.id):return "Same homestead built by two tiles: "+h.id
			ids[h.id]=true
			for p in h.geometry.coordinates[0]:
				if p[0]<0 or p[0]>512 or p[1]<0 or p[1]>512:return "Footprint crosses the tile edge: "+h.id
				if absf(p[1]+0.0-ROAD_Z)<2.25+1.0:return "House on the carriageway: "+h.id
				if absf(p[1]+0.0-RAIL_Z)<Homesteads.MIN_RAIL-1:return "House inside the railway margin: "+h.id
			if h.tags.get("source","")!="reconstructed_infill":return "Infill not marked as reconstructed"
	return true

func test_homesteads_are_stable_across_rebuilds():
	var first:=_houses(0).map(func(h):return h.id)
	var second:=_houses(0).map(func(h):return h.id)
	return first==second if not first.is_empty() else "No homesteads"

func test_lane_poles_stand_on_the_shoulder_at_regular_spacing():
	var c:=_chunk(0)
	c.batch=preload("res://game/geographic_mesh.gd").new()
	c.library=preload("res://game/scenery_library.gd").new(null)
	var counts:={walls=0,poles=0,bikes=0}
	preload("res://game/kerala_roadside.gd")._poles(c,counts)
	var poles: Array=c.library.placements.get("utility_pole",[])
	if poles.size()<10:return "Too few poles along a 512 m lane: %d" % poles.size()
	var xs:=[]
	for t: Transform3D in poles:
		var off: float=absf(t.origin.z-ROAD_Z)
		if off<2.25+.9 or off>2.25+1.3:return "Pole not on the shoulder: %.2f m from the centreline" % off
		xs.append(t.origin.x)
	xs.sort()
	for i in range(1,xs.size()):
		if xs[i]-xs[i-1]<30:return "Poles too close: %.1f m" % (xs[i]-xs[i-1])
	return true
