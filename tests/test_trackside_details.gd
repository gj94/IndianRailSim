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
	var out:=PackedVector3Array()
	if c.batch.surfaces.get(Details.KIND)!=null:out=(c.batch.surfaces[Details.KIND] as SurfaceTool).commit_to_arrays()[Mesh.ARRAY_VERTEX]
	if c.batch.bulk.has(Details.KIND):out.append_array(c.batch.bulk[Details.KIND].v)
	return out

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

## With a loop beside the line, the headwall between the two is not drawn; the one on the other side
## is, and the water keeps both mouths.
func test_no_headwall_between_two_tracks():
	const Culverts:=preload("res://game/weather_water_culverts.gd")
	const LOOP:=RAIL_Z+12.0
	var found:=0
	for tile in [0,1]:
		var land:=Land.new()
		land.vegetation_clearance.add_road(Vector2(-800,LOOP),Vector2(1600,LOOP),3.15)
		Culverts.clear()
		var c:=_chunk(tile,land)
		Details.add(c)
		var walls: Array=c.root.get_meta("culvert_walls",[])
		c.root.free()
		for w: Dictionary in walls:
			var between: bool=w.at.z>RAIL_Z and w.at.z<LOOP
			if between:found+=1
			if w.drawn==between:return "Headwall at %s, loop at %.0f: drawn %s" % [w.at,LOOP,w.drawn]
			if Culverts.nearest(Vector2(w.at.x,w.at.z),1,1.0).is_empty():return "No mouth for the water at %s" % w.at
	Culverts.clear()
	return true if found>0 else "No culvert between the line and its loop to test"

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

## Where the real houses are mapped (game/railway_walls.gd) the walls go on where the old rule
## leaves off: hardly a gap beside 300 m of houses, clear of tracks and crossings, none without houses.
func test_walls_follow_one_another_beside_mapped_houses():
	const Walls:=preload("res://game/railway_walls.gd")
	var land:=Land.new()
	var c:=_chunk(0,land)
	c.open={full=true}
	Details.add(c)
	var panels: Array=c.root.get_meta("railway_walls",[])
	var error:=""
	var covered:={}
	for w: Dictionary in panels:
		covered[w.step]=true
		if absf(w.a.z-RAIL_Z)<2.65+3.15+Walls.CLEAR_TRACK-.2:error="A wall %.1f m from the line's middle" % absf(w.a.z-RAIL_Z)
		if w.high<1.4 or w.high>2.4:error="A wall %.1f m high" % w.high
		if w.a.x>290+40+Details.STEP or w.a.z<RAIL_Z:error="A wall without a house behind it at %.0f, %.0f" % [w.a.x,w.a.z]
		if (w.out as Vector3).z*(RAIL_Z-w.a.z)<=0:error="The wall's face looks away from the line"
		if c.occupancy.clear(Vector2(w.a.x,w.a.z).lerp(Vector2(w.b.x,w.b.z),.5),.1):error="A wall the trees know nothing of"
	c.root.free()
	if not error.is_empty():return error
	var runs:={}
	for step: int in covered:
		if not covered.has(step-1):
			var n:=0
			while covered.has(step+n):n+=1
			runs[step]=n
	if runs.values().min()<2:return "A loose panel: runs %s" % runs
	if panels.size()<3:return "Only %d wall panels fill the gaps beside the houses" % panels.size()
	# The same place shows the same walls.
	var again:=_chunk(0,land);again.open={full=true}
	Details.add(again)
	var second: Array=again.root.get_meta("railway_walls",[])
	again.root.free()
	if str(second)!=str(panels):return "Another visit, other walls"
	# And without the mapped houses nothing of it.
	var plain:=_chunk(0,land)
	Details.add(plain)
	var none: bool=plain.root.has_meta("railway_walls")
	plain.root.free()
	return true if not none else "Walls of the mapped houses where none are mapped"
