extends RefCounted
## Culverts, boundary walls and fences, sleeper stacks (game/trackside_details.gd) on a
## straight double line across two tiles.
const Details:=preload("res://game/trackside_details.gd")
const Chunk:=preload("res://game/geographic_scenery_chunk.gd")
const Occupancy:=preload("res://game/geographic_scenery_occupancy.gd")
const RAIL_Z:=200.0
const TRACKS:=[RAIL_Z-2.65,RAIL_Z+2.65]
const ROADS_X:=[600.0,800.0,950.0]

class Land:
	var station_sites:={}
	var vegetation_clearance
	var segments:=[]
	var rail_bins:={}
	func _init() -> void:
		vegetation_clearance=preload("res://game/geographic_scenery_occupancy.gd").new()
		for z in [RAIL_Z-2.65,RAIL_Z+2.65]:vegetation_clearance.add_road(Vector2(-800,z),Vector2(1600,z),3.15)
		var x:=-800.0
		while x<1600.0:
			var index:=segments.size()
			segments.append({a=Vector3(x,4.0,RAIL_Z),b=Vector3(x+25,4.0,RAIL_Z),s=x+10000.0,end_s=x+10025.0,bridge=false})
			for cx in range(floori(x/256.0)-1,floori((x+25)/256.0)+2):
				var key:=Vector2i(cx,floori(RAIL_Z/256.0))
				if not rail_bins.has(key):rail_bins[key]=[]
				rail_bins[key].append(index)
			x+=25.0
	func ground_at(_x: float,z: float) -> float:return 4.0 if absf(z-RAIL_Z)<6 else 2.0
	func nearest_rail(_x: float,z: float) -> Dictionary:return {distance=absf(z-RAIL_Z),s=10000.0,height=4.0}
	func bridge_at(_s: float) -> Dictionary:return {}

func _chunk(tile_x: int,land: Land) -> Chunk:
	var c:=Chunk.new(land,{},null)
	c.origin=Vector3(tile_x*512,0,0)
	c.mask.resize(4096);c.mask.fill(1)
	c.root=Node3D.new()
	c.batch=preload("res://game/geographic_mesh.gd").new()
	# Three lanes cross the line at grade in tile 1 (level crossings).
	if tile_x==1:
		for x in ROADS_X:
			var lx: float=x-c.origin.x
			c.tile_features.append({kind="road",id="lane%d" % x,tags={"highway":"residential"},geometry={type="LineString",coordinates=[[lx,0.0],[lx,511.0]]}})
		c._register_occupied(c.tile_features)
	# Homesteads along the north side of the first 300 m of tile 0 only.
	if tile_x==0:
		for x in range(20,300,30):
			c.rendered_buildings.append({centre=Vector2(x,RAIL_Z+40),ring=PackedVector2Array(),detail={}})
	return c

func _vertices(c: Chunk) -> PackedVector3Array:
	if not c.batch.surfaces.has(Details.KIND):return PackedVector3Array()
	var arrays: Array=(c.batch.surfaces[Details.KIND] as SurfaceTool).commit_to_arrays()
	return arrays[Mesh.ARRAY_VERTEX]

func _build(tile_x: int) -> Dictionary:
	var c:=_chunk(tile_x,Land.new())
	Details.add(c)
	var out:={counts=c.root.get_meta("trackside_details"),vertices=_vertices(c)}
	c.root.free()
	return out

func test_details_stand_clear_of_both_tracks():
	for tile in [0,1]:
		var built:=_build(tile)
		for v: Vector3 in built.vertices:
			for z in TRACKS:
				# 3.15 m: the cleared envelope the rest of the scenery keeps (masts, gauge).
				if absf(v.z-z)<3.6 and v.y>3.0:return "Detail inside the track envelope at %s" % v
	return true

func test_culverts_walls_and_cess_material_appear():
	var a: Dictionary=_build(0).counts;var b: Dictionary=_build(1).counts
	if a.culverts+b.culverts<1:return "No culvert in 1 km of plain line: %s %s" % [a,b]
	if a.walls<1:return "No compound wall beside 300 m of homesteads: %s" % a
	if b.walls>0:return "Compound walls with no homes behind them: %s" % b
	if a.stacks+b.stacks+a.rails+b.rails<1:return "No permanent-way material on 1 km of cess: %s %s" % [a,b]
	return true

func test_relay_huts_by_level_crossings_keep_off_the_road():
	var built:=_build(1)
	if built.counts.huts<1:return "No relay hut at three level crossings: %s" % built.counts
	for v: Vector3 in built.vertices:
		for x in ROADS_X:
			if absf(v.x+512.0-x)<2.25+.5 and absf(v.z-RAIL_Z)<40 and v.y>2.5:return "Something stands on the crossing road at %s" % v
	return true

func test_same_place_shows_the_same_things():
	var first:=_build(0);var second:=_build(0)
	if first.vertices!=second.vertices:return "Rebuilding a tile changed its lineside details"
	return true

func test_switch_leaves_them_out():
	OS.set_environment("TRAIN_GAME_NO_TRACKSIDE_DETAILS","1")
	var built:=_build(0)
	OS.unset_environment("TRAIN_GAME_NO_TRACKSIDE_DETAILS")
	return true if built.vertices.is_empty() else "Details built with the switch set"
