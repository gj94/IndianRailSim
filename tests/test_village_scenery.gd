extends RefCounted
## Placement rules of game/village_scenery.gd (docs/village-scenery.md) on a synthetic
## tile: a straight railway along z = 60, a lane along z = 150 with a side road meeting
## it, houses between the two and a town near by.
const Village:=preload("res://game/village_scenery.gd")
const Chunk:=preload("res://game/geographic_scenery_chunk.gd")
const RAIL_Z:=60.0
const ROAD_Z:=150.0
class Land:
	var station_sites:={}
	var vegetation_clearance=null
	func ground_at(_x: float,_z: float) -> float:return 3.0
	func nearest_rail(_x: float,z: float) -> Dictionary:return {distance=absf(z-60.0),s=10000.0}
## The same railway with the alignment the trackside details walk (rail_bins, segments).
class Railway extends Land:
	var segments:=[]
	var rail_bins:={}
	func _init() -> void:
		for k in 10:
			var a:=Vector3(-128+k*100,3,60);var b:=Vector3(-28+k*100,3,60)
			segments.append({a=a,b=b,s=500000.0+k*100,end_s=500100.0+k*100})
			for x in [floori(a.x/256),floori(b.x/256)]:
				var key:=Vector2i(x,0)
				if not rail_bins.has(key):rail_bins[key]=[]
				if not rail_bins[key].has(k):rail_bins[key].append(k)
	func bridge_at(_s: float) -> Dictionary:return {}
class Assets:
	var catalog:={}

func _chunk(tile_x: int, railway:=false) -> Chunk:
	var assets:=Assets.new()
	assets.catalog=JSON.parse_string(FileAccess.get_file_as_string("res://assets/models/scenery/manifest.json"))
	var land:Land=Railway.new() if railway else Land.new()
	# A town's station 760 m north of the line (only its town weight matters here).
	land.station_sites={Vector2i(0,-1):[{code="ALLP",centre=Vector3(256,0,-700),extent=Vector2(30,30),basis=Basis(),solid_centre=Vector3(256,0,-700),solid_extent=Vector2(30,30)}]}
	var c:=Chunk.new(land,{},assets)
	c.origin=Vector3(tile_x*512,0,0)
	c.mask.resize(4096);c.mask.fill(1)
	var o:=Vector2(c.origin.x,0)
	var a:=Vector2(-600,ROAD_Z)-o;var m:=Vector2(256,ROAD_Z)-o;var b:=Vector2(1200,ROAD_Z)-o
	c.tile_features=[
		{kind="road",id="lane",tags={"highway":"tertiary"},geometry={type="LineString",coordinates=[[a.x,a.y],[m.x,m.y],[b.x,b.y]]}},
		{kind="road",id="side",tags={"highway":"residential"},geometry={type="LineString",coordinates=[[m.x,m.y],[m.x,420.0]]}}]
	c._register_occupied(c.tile_features)
	# Houses between the line and the lane, fronts to the lane.
	for k in 14:
		var centre:=Vector2(20+k*34,ROAD_Z-12.0)
		if absf(centre.x-m.x)<12:continue
		var ring:=PackedVector2Array([centre+Vector2(-4.5,-4),centre+Vector2(4.5,-4),centre+Vector2(4.5,4),centre+Vector2(-4.5,4)])
		c.occupancy.add_polygon(ring,.6,"house%d" % k)
		c.rendered_buildings.append({id="house%d_%d" % [tile_x,k],tags={"building":"house"},ring=ring,centre=centre,floor_y=3.0,detail={kind="kerala_veranda",front=Vector2(0,1)}})
	# A second row backing onto the line, 40 m out, on a footpath (fronts away from it).
	for k in 9:
		var centre:=Vector2(40+k*52,RAIL_Z+40.0)
		var ring:=PackedVector2Array([centre+Vector2(-4.5,-4),centre+Vector2(4.5,-4),centre+Vector2(4.5,4),centre+Vector2(-4.5,4)])
		c.occupancy.add_polygon(ring,.6,"back%d" % k)
		c.rendered_buildings.append({id="back%d_%d" % [tile_x,k],tags={"building":"house"},ring=ring,centre=centre,floor_y=3.0,detail={kind="kerala_veranda",front=Vector2(0,1)}})
	return c

func _plan(tile_x: int) -> Array:
	var c:=_chunk(tile_x)
	var counts:={}
	var plan:=Village.plan(c,counts)
	return [plan,counts,c]

func test_village_things_stand_on_their_tile_clear_of_the_railway_lane_and_houses():
	var result:=_plan(0)
	var plan: Array=result[0];var counts: Dictionary=result[1];var c=result[2]
	if counts.yards<8:return "Too few backyards dressed: %s" % counts
	if counts.roadside<2:return "Too little roadside life: %s" % counts
	if counts.festoons<1:return "No festoons at the junction: %s" % counts
	for item in plan:
		if not item.has("ring"):continue
		for p: Vector2 in item.ring:
			if p.x<2 or p.y<2 or p.x>510 or p.y>510:return "%s crosses the tile edge at %s" % [item.kind,p]
			if absf(p.y-RAIL_Z)<Village.MIN_RAIL:return "%s inside the railway boundary: %.1f m from the line" % [item.kind,absf(p.y-RAIL_Z)]
		if Geometry2D.intersect_polygons(item.ring,PackedVector2Array([Vector2(-600,ROAD_Z-2.75),Vector2(1200,ROAD_Z-2.75),Vector2(1200,ROAD_Z+2.75),Vector2(-600,ROAD_Z+2.75)])).size()>0:
			return "%s on the lane" % item.kind
		for house in c.rendered_buildings:
			if Geometry2D.intersect_polygons(item.ring,house.ring).size()>0:return "%s inside %s" % [item.kind,house.id]
		for other in plan:
			if other!=item and other.has("ring") and Geometry2D.intersect_polygons(item.ring,other.ring).size()>0:return "%s overlaps %s" % [item.kind,other.kind]
	return true

func test_backyards_are_beside_or_behind_the_house_not_at_its_gate():
	var plan: Array=_plan(0)[0]
	for item in plan:
		# (Building material also lies on empty plots along the lane.)
		if not item.kind in Village.YARD_KINDS or item.kind=="village_materials":continue
		# The houses' fronts face +z (the lane): nothing between a house and its lane.
		if item.at.z>ROAD_Z-12.0+4.0 and item.at.z<ROAD_Z:return "%s in a front yard at %s" % [item.kind,item.at]
	return true

func test_hoardings_face_the_line():
	var plan: Array=_plan(0)[0]
	var seen:=0
	for item in plan:
		if item.kind!="village_hoarding":continue
		seen+=1
		var d: float=absf(item.at.z-RAIL_Z)
		if d<20 or d>60:return "Hoarding %.1f m from the line" % d
		var toward:=Vector2(0,signf(RAIL_Z-item.at.z))
		if item.facing.normalized().dot(toward)<.9:return "Hoarding turned away from the line: %s" % item.facing
	return true

func test_the_same_places_on_every_rebuild_and_none_shared_between_tiles():
	var first: Array=_plan(0)[0].map(func(i):return "%s %s" % [i.kind,i.get("at",Vector3.ZERO)])
	var second: Array=_plan(0)[0].map(func(i):return "%s %s" % [i.kind,i.get("at",Vector3.ZERO)])
	if first!=second:return "A rebuild placed things differently"
	if first.is_empty():return "Nothing placed"
	var absolute:={}
	for tile in [0,1]:
		for item in _plan(tile)[0]:
			if not item.has("at"):continue
			var key:="%s %d %d" % [item.kind,roundi(item.at.x+tile*512),roundi(item.at.z)]
			if absolute.has(key):return "Two tiles placed the same %s" % key
			absolute[key]=true
	return true

func test_signs_take_cells_of_the_atlas():
	var Signs:=preload("res://game/village_signs.gd")
	# Every cell inside the atlas and no two overlapping.
	var cells:=[]
	for i in Signs.HOARDINGS.size():cells.append(Signs.hoarding(i))
	for i in Signs.BOARDS.size():cells.append(Signs.board(i))
	for i in Signs.WALL_ADS.size():cells.append(Signs.wall_ad(i))
	for i in cells.size():
		var r: Rect2=cells[i]
		if r.position.x<-.0001 or r.position.y<-.0001 or r.end.x>1.0001 or r.end.y>1.0001:return "Cell %d outside the atlas: %s" % [i,r]
		for k in range(i+1,cells.size()):
			if r.grow(-.001).intersects(cells[k]):return "Cells %d and %d overlap" % [i,k]
	if not ResourceLoader.exists(Signs.ATLAS):return "No sign atlas (run tools/make_village_sign_atlas.gd)"
	return true

func test_wall_adverts_on_the_boundary_walls_face_the_line_and_litter_stays_on_the_verge():
	var c:=_chunk(0,true)
	var counts:={}
	var plan:=Village.plan(c,counts)
	var faces:=0
	for item in plan:
		if item.kind in ["wall_ad","wall_block"]:
			faces+=1
			var d: float=absf(item.a.z-RAIL_Z)
			# trackside_details.gd: walls 12-13.6 m out, 0.2 m thick; the paint just in front.
			if d<11.7 or d>13.6:return "%s %.2f m from the line, not on a boundary wall" % [item.kind,d]
			if item.n.z*(item.a.z-RAIL_Z)>=0:return "%s painted on the side away from the line" % item.kind
			if item.h<=0 or item.h>1.6:return "%s %.2f m tall" % [item.kind,item.h]
		if item.kind in ["village_litter","village_dump"]:
			for p: Vector2 in item.ring:
				var d: float=absf(p.y-RAIL_Z)
				if d<4.6 or d>11.5:return "%s %.1f m from the line (verge is 4.6-11.5 m)" % [item.kind,d]
		if item.kind=="festoon":
			for q: Vector2 in [item.a,item.b]:
				if absf(q.y-ROAD_Z)<2.75+1.0 and absf(q.x-256)>3.75:return "Festoon pole on the carriageway"
	if counts.litter+counts.dumps<4:return "Too little litter along 512 m of homesteads: %s" % counts
	if faces<1:return "No painted wall beside the houses: %s" % counts
	return true
