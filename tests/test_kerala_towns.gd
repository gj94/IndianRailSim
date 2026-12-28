extends RefCounted
## Town cores (game/kerala_towns.gd): shop rows along main roads near a town's
## station, continuous in the core, clear of the road, absent far from towns.
const Towns:=preload("res://game/kerala_towns.gd")
const Occupancy:=preload("res://game/geographic_scenery_occupancy.gd")

class Geo:
	extends RefCounted
	var station_sites:={}
	var vegetation_clearance=null
	var road_profiles=null
	func nearest_rail(_x: float,_z: float) -> Dictionary:return {distance=90.0}

class Tile:
	extends RefCounted
	var origin:=Vector3.ZERO
	var geo:=Geo.new()
	var batch=preload("res://game/geographic_mesh.gd").new()
	var occupancy=Occupancy.new()
	var mapped_rail_clearance=Occupancy.new()
	var mapped_road_clearance=Occupancy.new()
	var water_levels:=[]
	var tile_features:=[]
	func _class_at(_x: float,_z: float) -> int:return 0
	func _inside(_p: Vector2,_g: Dictionary) -> bool:return false
	func _ground(x: float,z: float) -> float:return x*.004+z*.002
	func _lines(geometry: Dictionary) -> Array:return [geometry.coordinates]

static func _town(code: String,at: Vector3) -> Tile:
	var c:=Tile.new()
	var zone:={code=code,centre=at,basis=Basis.IDENTITY,extent=Vector2(20,20),solid_centre=at,solid_extent=Vector2(5,5),major=true}
	c.geo.station_sites[Vector2i(0,0)]=[zone]
	c.tile_features=[{id="main",kind="road",tags={highway="secondary"},geometry={type="LineString",coordinates=[[20,200],[490,200]]}}]
	c.mapped_road_clearance.add_road(Vector2(20,200),Vector2(490,200),3.25+.65)
	c.occupancy.add_road(Vector2(20,200),Vector2(490,200),3.25+1)
	return c

func test_city_core_gets_a_continuous_row_clear_of_the_carriageway():
	var c:=_town("ERS",Vector3(256,0,460))
	var placed:=Towns.add(c)
	if placed<80:return "Too few shop-houses in a city core: %d" % placed
	if not c.batch.bulk.has("architecture"):return "No architecture drawn"
	var half: float=preload("res://game/geographic_road_surface.gd").width_of({highway="secondary"})*.5
	# Nothing of the shop row stands over the carriageway (awnings may shade the verge).
	# (game/shop_styles.gd draws with the pen: game/house_mesh.gd)
	for p: Vector3 in c.batch.bulk.architecture.v+c.batch.bulk.architecture_detail.v:
		if absf(p.z-200)<half+.05 and p.y>-1:return "Shop geometry on the road at %s" % p
	return true

func test_no_rows_far_from_any_town_and_lanes_stay_houses_at_the_fringe():
	var c:=_town("XYZ",Vector3(256,0,5000))
	if Towns.add(c)!=0:return "Shops built far from every town"
	var towns:=[{centre=Vector2.ZERO,weight=1.0,radius=1450.0}]
	if Towns.intensity(towns,Vector2(100,0))<.95:return "City core not full intensity"
	if Towns.intensity(towns,Vector2(1500,0))!=0.0:return "Intensity beyond the town radius"
	return Towns.intensity(towns,Vector2(900,0))<Towns.ROW_FROM.residential
