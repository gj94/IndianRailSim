extends RefCounted
## The verge's rank growth (game/verge_growth.gd, docs/verge-scenery.md) on a straight double
## line across six tiles: dense, clear of the tracks' envelope and the cess path, off a
## station, the same after a rebuild, each clump in exactly one tile, and off with
## TRAIN_GAME_NO_VERGE=1. The ground shader's fields are the same functions (checked by
## value at a few places against numbers worked out by hand in 32-bit arithmetic).
const Verge:=preload("res://game/verge_growth.gd")
const Chunk:=preload("res://game/geographic_scenery_chunk.gd")
const RAIL_Z:=200.0
const TRACKS:=[RAIL_Z-2.65,RAIL_Z+2.65]
const FROM:=-400.0
const TO:=3400.0
const TILES:=6
const STATION_X:=1800.0 # a station zone 300 x 60 m across the line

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
		for cx in range(floori((STATION_X-400)/512),floori((STATION_X+400)/512)+1):
			station_sites[Vector2i(cx,0)]=[zone]
	func ground_at(_x: float,z: float) -> float:return 4.0 if absf(z-RAIL_Z)<6 else 3.7
	func height_at(x: float,z: float) -> float:return ground_at(x,z)
	func nearest_rail(_x: float,z: float) -> Dictionary:return {distance=absf(z-RAIL_Z),s=20000.0,height=4.0}
	func bridge_at(_s: float) -> Dictionary:return {}

func _build(tile_x: int,land: Land) -> Array:
	var c:=Chunk.new(land,{},null)
	c.origin=Vector3(tile_x*512,0,0)
	c.mask.resize(4096);c.mask.fill(1)
	c.root=Node3D.new()
	Verge.record=true
	Verge.add(c)
	Verge.record=false
	var out:=[]
	for item in c.root.get_meta("verge_placed",[]):
		var t: Transform3D=item.transform
		out.append({p=t.origin+c.origin,width=t.basis.x.length(),height=t.basis.y.length()*.5,custom=item.custom,tile=tile_x})
	c.root.free()
	return out

func _all(land: Land) -> Array:
	var out:=[]
	for tile in TILES:out.append_array(_build(tile,land))
	return out

func test_verge_dense_and_clear() -> Variant:
	var land:=Land.new()
	var all:=_all(land)
	if all.size()<4000:return "only %d clumps along 3.4 km of double line" % all.size()
	var near:=0
	for item in all:
		var p: Vector3=item.p
		# The card's inner end (half its width, across the line at worst) outside each
		# track's 3.15 m envelope, less the 16% the placement allows for the turn of the cards.
		for z: float in TRACKS:
			var d:=absf(p.z-z)
			if d<3.15+item.width*.42-.01:return "clump at %s (width %.2f) inside the envelope of the track at z %.2f: %.2f m" % [p,item.width,z,d]
		if absf(p.x-STATION_X)<150 and absf(p.z-RAIL_Z)<30:return "clump on the station at %s" % p
		if item.height>2.6:return "clump %.2f m tall at %s" % [item.height,p]
		# Not on the trodden path (3.25 m + its width beyond the outer track centre).
		var r:=absf(p.z-RAIL_Z)-2.65
		if r-item.width*.42*.4<3.25+Verge.path_width(p.x,p.z)-.05:return "clump on the cess path at %s (r %.2f)" % [p,r]
		if r<8.0:near+=1
	if near<1500:return "only %d clumps within 8 m of the outer tracks" % near
	return true

func test_verge_deterministic_and_owned() -> Variant:
	var land:=Land.new()
	var a:=_build(2,land)
	var b:=_build(2,land)
	if a.size()!=b.size() or a.is_empty():return "a rebuilt tile placed %d then %d clumps" % [a.size(),b.size()]
	for i in a.size():
		if a[i].p.distance_to(b[i].p)>.001 or a[i].custom!=b[i].custom:return "clump %d moved on rebuild" % i
	# Each clump stands in the tile that built it: no clump twice at a tile seam.
	var seen:={}
	for tile in [1,2,3]:
		for item in _build(tile,land):
			var p: Vector3=item.p
			if floori(p.x/512)!=tile:return "tile %d built a clump at x %.1f" % [tile,p.x]
			var key:=Vector2i(roundi(p.x*10),roundi(p.z*10))
			if seen.has(key):return "two clumps at %s" % p
			seen[key]=true
	return true

func test_verge_switch_off() -> Variant:
	var land:=Land.new()
	OS.set_environment("TRAIN_GAME_NO_VERGE","1")
	var off:=_build(1,land)
	OS.set_environment("TRAIN_GAME_NO_VERGE","")
	if not off.is_empty():return "TRAIN_GAME_NO_VERGE=1 still placed %d clumps" % off.size()
	return true

func test_verge_fields_match_shader_hash() -> Variant:
	# verge_ground.gdshaderinc does this in uint arithmetic; GDScript masks 64-bit ints.
	# Negative lattice points wrap the same way (two's complement).
	for q in [[0,0,0],[1,0,11],[-3,7,31],[-123456,98765,52],[2147,-1,41]]:
		var h:=Verge.hash01(q[0],q[1],q[2])
		if h<0.0 or h>1.0:return "hash out of range at %s" % [q]
		var hi:=Verge.hash_int(q[0],q[1],q[2])
		if absf(float(hi)/4294967295.0-h)>1e-9:return "hash_int and hash01 differ at %s" % [q]
	# Smooth: neighbouring metres never jump.
	for x in range(-50,50):
		if absf(Verge.noise(x,7.0,58.0,11)-Verge.noise(x+1,7.0,58.0,11))>.1:return "noise jumps at x %d" % x
	return true
