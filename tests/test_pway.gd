extends RefCounted
## Gang huts, rest shelters, ballast heaps, S&T cabinets and boundary pillars (game/pway_scenery.gd,
## docs/pway-scenery.md) on a straight double line across 26 tiles (13 km).
const Pway:=preload("res://game/pway_scenery.gd")
const Details:=preload("res://game/trackside_details.gd")
const Chunk:=preload("res://game/geographic_scenery_chunk.gd")
const RAIL_Z:=200.0
const TRACKS:=[RAIL_Z-2.65,RAIL_Z+2.65]
const FROM:=-400.0
const TO:=13000.0
const TILES:=25
## A station across the line at this x (its zone 300 x 60 m).
const STATION_X:=6400.0

class Land:
	var station_sites:={}
	var vegetation_clearance
	var segments:=[]
	var rail_bins:={}
	func _init() -> void:
		vegetation_clearance=preload("res://game/geographic_scenery_occupancy.gd").new()
		for z in [RAIL_Z-2.65,RAIL_Z+2.65]:vegetation_clearance.add_road(Vector2(FROM,z),Vector2(TO,z),3.15)
		var x:=FROM
		while x<TO:
			var index:=segments.size()
			segments.append({a=Vector3(x,4.0,RAIL_Z),b=Vector3(x+25,4.0,RAIL_Z),s=x+20000.0,end_s=x+20025.0,bridge=false})
			for cx in range(floori(x/256.0)-1,floori((x+25)/256.0)+2):
				var key:=Vector2i(cx,floori(RAIL_Z/256.0))
				if not rail_bins.has(key):rail_bins[key]=[]
				rail_bins[key].append(index)
			x+=25.0
		var zone:={id="TST",code="TST",centre=Vector3(STATION_X,4.0,RAIL_Z),basis=Basis.IDENTITY,extent=Vector2(300,60),
			solid_centre=Vector3(STATION_X,4.0,RAIL_Z),solid_extent=Vector2(300,60)}
		for cx in range(floori((STATION_X-200)/512),floori((STATION_X+200)/512)+1):
			station_sites[Vector2i(cx,0)]=[zone]
	func ground_at(_x: float,z: float) -> float:return 4.0 if absf(z-RAIL_Z)<6 else 3.7
	func height_at(x: float,z: float) -> float:return ground_at(x,z)
	func nearest_rail(_x: float,z: float) -> Dictionary:return {distance=absf(z-RAIL_Z),s=20000.0,height=4.0}
	func bridge_at(_s: float) -> Dictionary:return {}

func _chunk(tile_x: int,land: Land) -> Chunk:
	var c:=Chunk.new(land,{},null)
	c.origin=Vector3(tile_x*512,0,0)
	c.mask.resize(4096);c.mask.fill(1)
	c.root=Node3D.new()
	c.batch=preload("res://game/geographic_mesh.gd").new()
	# Homesteads along the north side of the first 300 m of tile 0: compound walls there.
	if tile_x==0:
		for x in range(20,300,30):
			c.rendered_buildings.append({centre=Vector2(x,RAIL_Z+40),ring=PackedVector2Array(),detail={}})
	return c

static func _vertices(builder,kind: String) -> PackedVector3Array:
	if not builder.surfaces.has(kind):return PackedVector3Array()
	return (builder.surfaces[kind] as SurfaceTool).commit_to_arrays()[Mesh.ARRAY_VERTEX]

## One tile: what pway placed (absolute), its own surfaces' vertices (absolute), the
## merged detail vertices (tile-local) with and without pway.
func _build(tile_x: int,land: Land=null) -> Dictionary:
	if land==null:land=Land.new()
	var c:=_chunk(tile_x,land)
	Details.add(c)
	var before:=_vertices(c.batch,Details.KIND)
	Pway.add(c)
	var own:=PackedVector3Array()
	for node in c.root.get_children():
		if node is MeshInstance3D and str(node.name).begins_with("Pway_"):
			for v: Vector3 in (node.mesh as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:own.append(v+c.origin)
	for v: Vector3 in _vertices(c.batch,Pway.BALLAST):own.append(v+c.origin)
	var out:={counts=c.root.get_meta("pway"),placed=c.root.get_meta("pway_placed",[]),own=own,before=before,
		after=_vertices(c.batch,Details.KIND),origin=c.origin}
	c.root.free()
	return out

func _all() -> Array:
	var land:=Land.new()
	var out:=[]
	for tile in TILES:out.append(_build(tile,land))
	return out

static func _corners(item: Dictionary) -> Array:
	var turn:=Basis(Vector3.UP,item.angle)
	var out:=[]
	var x:=Pway.HUT_X if item.kind==Pway.HUT else Vector2(-Pway.SHELTER_HALF.x,Pway.SHELTER_HALF.x)
	var z:=Pway.HUT_Z if item.kind==Pway.HUT else Vector2(-Pway.SHELTER_HALF.y,Pway.SHELTER_HALF.y)
	for m in [Vector3(x.x,0,z.x),Vector3(x.y,0,z.x),Vector3(x.y,0,z.y),Vector3(x.x,0,z.y)]:out.append(item.position+turn*m)
	return out

static func _track_distance(p: Vector3) -> float:
	return minf(absf(p.z-TRACKS[0]),absf(p.z-TRACKS[1]))

func test_huts_stacks_and_pillars_appear():
	var total:={huts=0,shelters=0,heaps=0,pillars=0,cabinets=0}
	for built in _all():
		for key in total:total[key]+=int(built.counts[key])
	if total.huts<2:return "Fewer than two gang huts in 13 km: %s" % total
	if total.heaps<3:return "Fewer than three ballast heaps in 13 km: %s" % total
	if total.pillars<50:return "Fewer than 50 boundary pillars in 13 km: %s" % total
	if total.cabinets<2:return "Fewer than two S&T cabinets in 13 km: %s" % total
	return true

func test_everything_keeps_out_of_the_structure_gauge():
	for built in _all():
		for item in built.placed:
			if item.kind in [Pway.HUT,Pway.SHELTER]:
				for q: Vector3 in _corners(item):
					# A hut is a building: well beyond the 2.36 m of the gauge, off the cess path.
					if _track_distance(q)<4.0:return "%s corner %.2f m from a track at %s" % [item.kind,_track_distance(q),q]
		for v: Vector3 in built.own:
			# Heaps and lettering: never within the gauge (2.36 m) nor on the cess path (3.55 m).
			if _track_distance(v)<3.55:return "Stack or board vertex %.2f m from a track at %s" % [_track_distance(v),v]
		for v: Vector3 in built.after:
			if _track_distance(v+built.origin)<3.6 and v.y>3.0:return "Detail inside the track envelope at %s" % (v+built.origin)
	return true

func test_nothing_at_the_station():
	for built in _all():
		for item in built.placed:
			if absf(item.position.x-STATION_X)<150+20 and absf(item.position.z-RAIL_Z)<30+20:return "%s inside the station at %s" % [item.kind,item.position]
	return true

func test_pillars_stand_where_no_wall_is_drawn():
	var built:=_build(0)
	if int(built.counts.pillars)<1:return "No pillar in tile 0: %s" % built.counts
	var walls:=[]
	for v: Vector3 in built.before:
		if v.z>RAIL_Z+8:walls.append(v)
	if walls.is_empty():return "No compound wall drawn in tile 0 to test against"
	# Pillar vertices are those added after the details; none within 1.5 m of a wall's.
	var added: PackedVector3Array=(built.after as PackedVector3Array).slice((built.before as PackedVector3Array).size())
	for p: Vector3 in added:
		if absf(p.z-RAIL_Z)<8:continue
		for q: Vector3 in walls:
			if Vector2(p.x-q.x,p.z-q.z).length()<1.5:return "A boundary pillar stands in a compound wall at %s" % p
	return true

func test_same_place_shows_the_same_things():
	var land:=Land.new()
	for tile in range(TILES):
		var first:=_build(tile,land)
		if first.placed.is_empty():continue
		var second:=_build(tile,Land.new())
		if str(first.placed)!=str(second.placed) or first.own!=second.own or first.after!=second.after:return "Rebuilding tile %d changed its permanent-way things" % tile
		return true
	return "No tile with a hut or stack to compare"

func test_switch_leaves_them_out():
	OS.set_environment("TRAIN_GAME_NO_PWAY","1")
	var built:=_build(0)
	OS.unset_environment("TRAIN_GAME_NO_PWAY")
	if built.after!=built.before or not built.own.is_empty():return "Permanent-way things built with the switch set"
	return true
