extends RefCounted
## Station fixes (sites): what is cleared from a station site, and buildings
## checked against roads across tile borders and against railway earthworks.
const Chunk:=preload("res://game/geographic_scenery_chunk.gd")
const Grid:=preload("res://game/geographic_scenery_occupancy.gd")
const Plans:=preload("res://game/station_precinct_plan.gd")
const Sites:=preload("res://game/coastal_station_sites.gd")

class FakeGeo extends RefCounted:
	var station_sites:={}
	var vegetation_clearance
	var formation_support
	var tiles:={}
	var operating_ways:={}
	func tile(key: Vector2i) -> Dictionary:return tiles.get(key,{})
	func nearest_rail(_x: float,_z: float) -> Dictionary:return {distance=100.0}
	func ground_at(_x: float,_z: float) -> float:return 0.0
	## Natural surface: level to x=20, then a 1:1.25 hillside.
	func height_at(x: float,_z: float) -> float:return 20.0 if x<20 else 20.0-(x-20)*.8

static var _world
static var _bins:={}
func fixture():
	if _world==null:
		_world=preload("res://sim/layouts/kerala_coast.gd").build()
		_bins=Plans.build(_world)
	return _world

func rectangle(a: Vector2,b: Vector2) -> PackedVector2Array:
	return PackedVector2Array([a,Vector2(b.x,a.y),b,Vector2(a.x,b.y)])

func test_every_station_without_an_assembly_has_a_cleared_standin_site():
	var w=fixture();var count:=0
	for station in w.stations:
		# Surveyed assemblies, and TNU's surveyed footprint, already have a precinct.
		if not Plans.entries(_bins,station).is_empty():continue
		var zones:=[]
		for list in _bins.values():
			for zone in list:
				if zone.code==station.code and zone.get("standin",false) and not zones.has(zone):zones.append(zone)
		if zones.size()!=1:return "No stand-in site for "+station.code
		var zone: Dictionary=zones[0]
		count+=1
		# The drawn building (kerala_station_building.gd draws it from the plan).
		var building: Vector3=zone.building
		var f: Vector3=zone.basis.x;var r: Vector3=zone.basis.z
		for corner in [Vector2(-1,-1),Vector2(1,-1),Vector2(1,1),Vector2(-1,1)]:
			var c: Vector3=building+f*corner.x*zone.footprint.x*.5+r*corner.y*zone.footprint.y*.5
			if not Sites.contains(_bins,c.x,c.z):return "Building corner outside the site "+station.code
		# Not a drawn precinct: no grading, no access links.
		if absf(Plans.ground(_bins,building.x,building.z,123.0)-123.0)>.001:return "Stand-in grades the ground "+station.code
		if not zone.access.is_empty():return "Stand-in has access links "+station.code
		# Never over a running track.
		for eid in station.platform_tracks:
			var q: Vector3=w.graph.position(eid,w.graph.edges[eid].length*.5)
			if Sites.contains({Vector2i(floori(q.x/512),floori(q.z/512)):[zone]},q.x,q.z,1.0):return "Stand-in site covers track "+eid
	if count<20:return "Expected the northern stations among the stand-ins; got "+str(count)
	return true

func test_thrissur_site_clears_the_house_in_front_of_its_building():
	var w=fixture()
	var tcr: Dictionary=w.stations.filter(func(s):return s.code=="TCR")[0]
	var zone: Dictionary
	for list in _bins.values():
		for z in list:
			if z.code=="TCR" and z.get("standin",false):zone=z
	if zone.is_empty():return "No TCR site"
	if not Plans.entries(_bins,tcr).is_empty():return "Stand-in drawn as a precinct (forecourt, lights)"
	# A 10 x 8 m house straddling the building's front wall.
	var front: Vector3=zone.building-zone.basis.z*(zone.footprint.y*.5)
	var ring:=PackedVector2Array()
	for c in [Vector2(-5,-4),Vector2(5,-4),Vector2(5,4),Vector2(-5,4)]:
		var p: Vector3=front+zone.basis.x*c.x+zone.basis.z*c.y
		ring.append(Vector2(p.x,p.z))
	return true if Sites.intersect(_bins,ring,Vector3.ZERO) else "House not cleared at "+tcr.code

func test_mapped_siding_is_kept_off_real_track_platforms_and_station_sites():
	var geo:=FakeGeo.new()
	geo.vegetation_clearance=Grid.new()
	geo.vegetation_clearance.add_road(Vector2(-500,0),Vector2(500,0),3.15)
	geo.vegetation_clearance.add_polygon(rectangle(Vector2(-200,-10),Vector2(200,-6)),.15)
	var zone:={centre=Vector3(0,0,60),basis=Basis.IDENTITY,extent=Vector2(80,30),solid_centre=Vector3(0,0,60),solid_extent=Vector2(60,10),height=0.0}
	geo.station_sites={Vector2i(0,0):[zone],Vector2i(-1,0):[zone]}
	var chunk=Chunk.new(geo,{},null)
	if chunk._mapped_rail_piece_clear(Vector3(10,0,4),Vector3(15,0,4)):return "Siding drawn 4 m from a running road"
	if chunk._mapped_rail_piece_clear(Vector3(10,0,-12),Vector3(15,0,-12)):return "Siding drawn against a platform wall"
	if chunk._mapped_rail_piece_clear(Vector3(10,0,60),Vector3(15,0,60)):return "Siding drawn under a station building"
	if chunk._mapped_rail_piece_clear(Vector3(10,0,47),Vector3(15,0,47)):return "Siding drawn in a station forecourt"
	if not chunk._mapped_rail_piece_clear(Vector3(10,0,-16),Vector3(15,0,-16)):return "Clear siding removed"
	if not chunk._mapped_rail_piece_clear(Vector3(100,0,60),Vector3(105,0,60)):return "Siding beyond the site removed"
	return true

func test_old_yard_road_through_a_platform_is_dropped_whole_but_a_touching_siding_is_kept():
	var geo:=FakeGeo.new()
	geo.vegetation_clearance=Grid.new()
	# A rebuilt platform 60 m long beside x 100..160.
	geo.vegetation_clearance.add_polygon(rectangle(Vector2(100,-2),Vector2(160,2)),.15)
	var through:={id="w1",kind="rail",tags={railway="rail"},geometry={type="LineString",coordinates=[[50,0],[250,0]]}}
	var touching:={id="w2",kind="rail",tags={railway="rail"},geometry={type="LineString",coordinates=[[150,3],[155,6],[400,6]]}}
	var chunk=Chunk.new(geo,{},null)
	chunk.batch=preload("res://game/geographic_mesh.gd").new()
	chunk._mapped_rail(through)
	if not chunk.batch.surfaces.is_empty():return "Stubs of a yard road drawn either side of a platform"
	chunk._mapped_rail(touching)
	return true if not chunk.batch.surfaces.is_empty() else "Siding that only touches a platform end removed"

func test_buildings_are_kept_off_roads_stored_in_a_neighbouring_tile():
	var geo:=FakeGeo.new()
	# A trunk road 3 m inside the east neighbour, and a footway that reserves nothing.
	geo.tiles[Vector2i(1,0)]={features=[
		{kind="road",tags={highway="trunk"},geometry={type="LineString",coordinates=[[3,0],[3,512]]}},
		{kind="road",tags={highway="footway"},geometry={type="LineString",coordinates=[[1,0],[1,512]]}}]}
	geo.tiles[Vector2i(-1,0)]={features=[
		{kind="road",tags={highway="residential",tunnel="yes",layer="-1"},geometry={type="LineString",coordinates=[[510,0],[510,512]]}}]}
	var chunk=Chunk.new(geo,{},null)
	chunk._register_border_roads(Vector2i(0,0))
	if chunk.mapped_road_clearance.clear_polygon(rectangle(Vector2(500,200),Vector2(511,210)),1.0):return "Building over the neighbour's trunk road kept"
	if not chunk.mapped_road_clearance.clear_polygon(rectangle(Vector2(480,200),Vector2(495,210)),1.0):return "Building clear of the road removed"
	if not chunk.mapped_road_clearance.clear_polygon(rectangle(Vector2(1,200),Vector2(10,210)),1.0):return "Tunnel in the west neighbour reserved"
	# The parsed neighbour is cached on the worker's data copy.
	geo.tiles.clear()
	var again=Chunk.new(geo,{},null)
	again._register_border_roads(Vector2i(0,0))
	return true if not again.mapped_road_clearance.clear_polygon(rectangle(Vector2(500,200),Vector2(511,210)),1.0) else "Neighbour roads not cached"

func test_building_hanging_over_a_railway_cutting_is_not_drawn():
	var geo:=FakeGeo.new()
	var chunk=Chunk.new(geo,{},null)
	var over_cut:=[Vector3(0,20,0),Vector3(10,20,0),Vector3(10,12,4),Vector3(0,20,4)]
	if not chunk._over_earthwork(over_cut):return "Foundation hanging into a cutting kept"
	var hillside:=[Vector3(20,20,20),Vector3(30,12,20),Vector3(30,12,24),Vector3(20,20,24)]
	if chunk._over_earthwork(hillside):return "Natural hillside building removed"
	var gentle:=[Vector3(0,20,0),Vector3(10,18.5,0),Vector3(10,18.5,4),Vector3(0,20,4)]
	return true if not chunk._over_earthwork(gentle) else "Building with a low plinth beside a cutting removed"
