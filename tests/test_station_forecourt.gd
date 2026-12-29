extends RefCounted
## Placement rules of game/station_forecourt.gd (docs/station-forecourt.md) on a synthetic
## tile: a straight double line along z = 60, a platform behind it to z = 70, a town
## station's building on the platform's rear edge (its paved precinct to z = 105), a road
## along z = 140, and a halt 300 m along.
const Forecourt:=preload("res://game/station_forecourt.gd")
const Chunk:=preload("res://game/geographic_scenery_chunk.gd")
const RAIL_Z:=60.0
const PLATFORM_REAR:=70.0
const ROAD_Z:=140.0

## Tracks (3.15 m round each of z = 57.5 and 62.5) and the platform to its rear edge.
class Clearance:
	func _blocked(p: Vector2,r: float) -> bool:
		return p.y>57.5-3.15-r and p.y<PLATFORM_REAR+r
	func clear(p: Vector2,r: float) -> bool:return not _blocked(p,r)
	func clear_polygon(ring: PackedVector2Array,margin: float=0.0) -> bool:
		var lo:=INF;var hi:=-INF
		for p in ring:lo=minf(lo,p.y);hi=maxf(hi,p.y)
		return hi<57.5-3.15-margin or lo>PLATFORM_REAR+margin
class Land:
	var station_sites:={}
	var vegetation_clearance=Clearance.new()
	var segments:=[]
	var rail_bins:={}
	func _init() -> void:
		for k in 12:
			var a:=Vector3(-300+k*100,3,RAIL_Z);var b:=Vector3(-200+k*100,3,RAIL_Z)
			segments.append({a=a,b=b,s=500000.0+k*100,end_s=500100.0+k*100})
			for x in [floori(a.x/256),floori(b.x/256)]:
				var key:=Vector2i(x,0)
				if not rail_bins.has(key):rail_bins[key]=[]
				if not rail_bins[key].has(k):rail_bins[key].append(k)
	func ground_at(_x: float,_z: float) -> float:return 3.0
	func nearest_rail(_x: float,z: float) -> Dictionary:return {distance=absf(z-RAIL_Z),s=10000.0}
	func bridge_at(_s: float) -> Dictionary:return {}
class Assets:
	var catalog:={}

## A site as station_precinct_plan.gd _plan() makes it: building 30 x 12 m, back on the
## platform's rear edge, local z toward the tracks (world -z).
static func site(code: String,x: float,halt: bool,major: bool) -> Dictionary:
	var size:=Vector2(30,12) if not halt else Vector2(14,7)
	var basis:=Basis(Vector3(-1,0,0),Vector3.UP,Vector3(0,0,-1))
	var p:=Vector3(x,3,PLATFORM_REAR+size.y*.5)
	var depth:=0.0 if halt else (31.0 if major else 23.0)
	var half:=size.x*.5 if halt else maxf(27,size.x*.5+7)
	var front:=-size.y*.5;var back:=size.y*.5;var outer:=front-depth
	return {id=code,code=code,centre=p+basis.z*(back+outer)*.5,basis=basis,extent=Vector2(half*2,back-outer),
		solid_centre=p,solid_extent=size,height=p.y-.09,building=p,footprint=size,
		half=half,front=front,outer=outer,back=back,major=major,halt=halt,access=[]}

func _chunk(tile_x: int,major:=false,quiet:=false) -> Chunk:
	var assets:=Assets.new()
	assets.catalog=JSON.parse_string(FileAccess.get_file_as_string("res://assets/models/scenery/manifest.json"))
	var land:=Land.new()
	var town:=site("TOWN",200.0,false,major)
	var halt:=site("HALT",520.0,true,false)
	if quiet:town.quiet=true
	for zone in [town,halt]:
		var key:=Vector2i(floori(zone.centre.x/512),floori(zone.centre.z/512))
		if not land.station_sites.has(key):land.station_sites[key]=[]
		land.station_sites[key].append(zone)
	var c:=Chunk.new(land,{},assets)
	c.origin=Vector3(tile_x*512,0,0)
	c.mask.resize(4096);c.mask.fill(1)
	var o:=Vector2(c.origin.x,0)
	var a:=Vector2(-600,ROAD_Z)-o;var b:=Vector2(1200,ROAD_Z)-o
	c.tile_features=[{kind="road",id="road",tags={"highway":"tertiary"},geometry={type="LineString",coordinates=[[a.x,a.y],[b.x,b.y]]}}]
	c._register_occupied(c.tile_features)
	return c

func _plan(tile_x: int,major:=false,quiet:=false) -> Array:
	Forecourt.record=true
	var c:=_chunk(tile_x,major,quiet)
	var plan:=Forecourt.plan(c)
	Forecourt.record=false
	return [plan,c]

func _rect(zone: Dictionary,solid: bool) -> PackedVector2Array:
	var c: Vector3=zone.solid_centre if solid else zone.centre
	var e: Vector2=zone.solid_extent if solid else zone.extent
	var out:=PackedVector2Array()
	for k in [Vector2(-1,-1),Vector2(1,-1),Vector2(1,1),Vector2(-1,1)]:
		var p: Vector3=c+zone.basis.x*k.x*e.x*.5+zone.basis.z*k.y*e.y*.5
		out.append(Vector2(p.x,p.z))
	return out

func test_things_stand_clear_of_tracks_platform_building_precinct_road_and_each_other():
	var result:=_plan(0)
	var plan: Dictionary=result[0];var c=result[1]
	if plan.items.size()<6:return "Too few things placed: %s" % [plan.items.map(func(i):return i.kind)]
	var town: Dictionary=c.geo.station_sites[Vector2i(0,0)][0]
	for item in plan.items:
		var ring: PackedVector2Array=item.ring
		for p in ring:
			if p.x-c.origin.x<1 or p.y<1 or p.x-c.origin.x>511 or p.y>511:return "%s crosses the tile edge at %s" % [item.kind,p]
			if p.y<PLATFORM_REAR+.5:return "%s on the platform or the tracks (z %.1f)" % [item.kind,p.y]
			if absf(p.y-ROAD_Z)<3.0:return "%s on the road (z %.1f)" % [item.kind,p.y]
		for zone in c.geo.station_sites[Vector2i(0,0)]+c.geo.station_sites.get(Vector2i(1,0),[]):
			if Geometry2D.intersect_polygons(ring,_rect(zone,true)).size()>0:return "%s inside %s's building" % [item.kind,zone.code]
		if item.kind!="forecourt_parcels":
			for p in ring:
				var q:=Forecourt.to_local(town,p)
				if absf(q.x)<town.half and q.y>town.outer and q.y<town.front:return "%s inside the paved precinct" % item.kind
		for other in plan.items:
			if other!=item and Geometry2D.intersect_polygons(ring,other.ring).size()>0:return "%s overlaps %s" % [item.kind,other.kind]
	return true

func test_a_town_station_has_its_stand_shed_and_stalls_and_a_halt_almost_nothing():
	var plan: Dictionary=_plan(0)[0]
	var kinds:={}
	for item in plan.items:
		var zone:="TOWN" if item.ring[0].x<400 else "HALT"
		kinds[zone+" "+item.kind]=int(kinds.get(zone+" "+item.kind,0))+1
	for want in ["TOWN forecourt_auto_stand","TOWN forecourt_bike_shed","TOWN auto_rickshaw"]:
		if not kinds.has(want):return "Missing %s: %s" % [want,kinds]
	if int(kinds.get("TOWN auto_rickshaw",0))<3:return "Fewer than three autos at the stand: %s" % kinds
	if not (kinds.has("TOWN forecourt_tea_stall") or kinds.has("TOWN forecourt_cart_stall")):return "No stall: %s" % kinds
	var halt:=0
	for k in kinds:
		if k.begins_with("HALT"):
			halt+=kinds[k]
			if k.ends_with("bike_shed") or k.ends_with("auto_stand") or k.ends_with("water_tank"):return "A halt has a %s" % k
	if halt>5:return "Too much at a halt: %s" % kinds
	return true

## Where no train of the day calls (game/station_calls.gd): the stand with one auto, no taxis.
func test_a_quiet_station_has_one_auto_and_no_taxis():
	for major in [false,true]:
		var kinds:={}
		for item in _plan(0,major,true)[0].items:
			if item.ring[0].x<400:kinds[item.kind]=int(kinds.get(item.kind,0))+1
		if int(kinds.get("auto_rickshaw",0))!=1 or kinds.has("hatchback") or kinds.has("forecourt_bikes_loose"):return "Not quiet: %s" % kinds
		if not kinds.has("forecourt_auto_stand"):return "The stand's board is gone: %s" % kinds
	return true

func test_a_major_station_has_more():
	var town: Dictionary=_plan(0)[0];var major: Dictionary=_plan(0,true)[0]
	if major.items.size()<=town.items.size():return "Major %d things, town %d" % [major.items.size(),town.items.size()]
	return true

func test_stalls_face_the_entrance_and_the_stand_faces_the_road():
	var plan: Dictionary=_plan(0)[0]
	for item in plan.items:
		var f: Vector2=item.facing
		# The building is at z 76, the road at z 140: toward the station is -z.
		if item.kind in ["forecourt_tea_stall","forecourt_cart_stall"] and item.ring[0].x<400 and f.dot(Vector2(0,-1))<.9:return "Stall turned away from the station: %s" % f
		if item.kind=="forecourt_auto_stand" and f.dot(Vector2(0,1))<.9:return "Auto stand board turned away from the road: %s" % f
	return true

func test_the_ground_skin_keeps_off_tracks_platform_building_precinct_and_road():
	var result:=_plan(0)
	var plan: Dictionary=result[0];var c=result[1]
	var drawn:=0;var tar:=0;var weeds:=0
	for key: Vector2i in plan.cells:
		var w=plan.cells[key]
		if w==null:continue
		drawn+=1
		var p:=Vector2((key.x+.5)*2.0,(key.y+.5)*2.0)+Vector2(c.origin.x,c.origin.z)
		if p.y<PLATFORM_REAR and p.y>57.5-3.15:return "Skin on the platform or tracks at %s" % p
		if absf(p.y-ROAD_Z)<2.5:return "Skin on the road at %s" % p
		for zone in c.geo.station_sites[Vector2i(0,0)]:
			if Forecourt._in_rect(zone,p,true,0.0):return "Skin inside %s's building" % zone.code
			var q:=Forecourt.to_local(zone,p)
			if not zone.halt and absf(q.x)<zone.half-.5 and q.y>zone.outer+.5 and q.y<zone.front-.5:return "Skin over the paved precinct at %s" % p
		if w.r>.5:tar+=1
		if w.b>.5:weeds+=1
	if drawn<300:return "Too little ground dressed: %d cells" % drawn
	if tar<20:return "No tar approach: %d" % tar
	if weeds<40:return "No weeds at the fences: %d" % weeds
	return true

func test_the_band_behind_the_platform_is_dressed_with_weeds():
	var plan: Dictionary=_plan(0)[0]
	var behind:=0
	for key: Vector2i in plan.cells:
		var w=plan.cells[key]
		if w==null:continue
		var z:=(key.y+.5)*2.0
		if z>PLATFORM_REAR and z<PLATFORM_REAR+14.0 and (key.x*2.0<150.0 or key.x*2.0>260.0):behind+=1
	if behind<30:return "The ground behind the platform is not dressed: %d cells" % behind
	if plan.clumps.size()<50:return "Too few weed clumps: %d" % plan.clumps.size()
	return true

func test_the_same_places_on_every_rebuild_and_none_shared_between_tiles():
	var describe:=func(plan: Dictionary,tile: int) -> Array:
		return plan.items.map(func(i):return "%s %d %d" % [i.kind,roundi(i.at.x+tile*512),roundi(i.at.z)])
	var first: Array=describe.call(_plan(0)[0],0)
	var second: Array=describe.call(_plan(0)[0],0)
	if first!=second:return "A rebuild placed things differently"
	var seen:={}
	for tile in [0,1]:
		for key in describe.call(_plan(tile)[0],tile):
			if seen.has(key):return "Two tiles placed the same %s" % key
			seen[key]=true
	return true

func test_off_switch_and_every_kind_preloaded():
	var assets:=preload("res://game/kerala_scenery.gd").ASSETS
	for kind in Forecourt.KINDS:
		if not assets.has(kind):return "%s is not preloaded (docs/thread-audit.md)" % kind
	if not FileAccess.file_exists("res://assets/models/scenery/%s.glb" % Forecourt.KINDS.keys()[0]):return "Models not built"
	return true

## A stand-in building's paved apron has lamp posts along its outer edge, inside it and clear of the tea shop
## (station_precinct_view.gd standin_forecourt()): 104 stations had none.
func test_an_apron_has_lamp_posts_clear_of_the_tea_shop():
	var Plan:=preload("res://game/station_precinct_plan.gd")
	for half: float in [16.0,20.0,44.0]:
		var plan:={standin=true,halt=false,half=half,outer=-17.0,building=Vector3(100,5,200),basis=Basis(Vector3.UP,.7)}
		var posts: Array[Vector3]=Plan.apron_posts(plan)
		if posts.size()<2:return "%d posts on an apron %.0f m wide" % [posts.size(),half*2]
		for at in posts:
			var local: Vector3=plan.basis.inverse()*(at-plan.building)
			if absf(local.x)>half-1.0 or local.z<-17.0 or local.z>-16.0:return "a post stands at %s" % local
			if absf(local.x-minf(15.0,half-1.8))<2.0:return "a post stands in the tea shop"
	if not Plan.apron_posts({standin=true,halt=true}).is_empty():return "a halt has forecourt lamps"
	return true
