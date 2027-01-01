extends RefCounted
## The closed verge (game/verge_growth.gd, verge_carpet.gd, docs/ground-as-it-is.md) on a straight double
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

class Formation:
	var fine_cells:={};var earth_cells:={}
	func nearest(p: Vector2) -> Dictionary:return {distance=minf(absf(p.y-RAIL_Z+2.65),absf(p.y-RAIL_Z-2.65))}

class Land:
	var formation_support:=Formation.new()
	const CELL:=256.0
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
		# Not on the trodden path (3.2 m + the inner half of its width beyond the outer track centre).
		var r:=absf(p.z-RAIL_Z)-2.65
		if r-item.width*.42*.4<3.2+Verge.path_width(p.x,p.z)*.45-.05:return "clump on the cess path at %s (r %.2f)" % [p,r]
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
	for tile: int in [1,2,3]:
		for item in _build(tile,land):
			var p: Vector3=item.p
			if floori(p.x/512)!=tile:return "tile %d built a clump at x %.1f" % [tile,p.x]
			var key:=Vector2i(roundi(p.x*500),roundi(p.z*500))
			if seen.get(key,tile)!=tile:return "two clumps at %s" % p
			seen[key]=tile
	return true

func test_verge_carpet_joins() -> Variant:
	# The raised carpet: a point's growth is the same worked out from either tile, it keeps off the
	# station, the cess path and the tracks, and along the open line it is closed.
	var land:=Land.new()
	var edges:=[]
	var open:=0;var grown:=0
	for tile: int in [1,2,3]:
		var c:=Chunk.new(land,{},null)
		c.origin=Vector3(tile*512,0,0);c.mask.resize(4096);c.mask.fill(1);c.root=Node3D.new()
		Verge.record=true;Verge.add(c);Verge.record=false
		var carpet=c.root.get_meta("verge_carpet")
		var n: int=carpet.N
		for k in 40: # its kept lattices give the plain functions' values
			var x:=tile*512+k*12.7;var z:=k*13.1
			var f: Vector4=carpet.fields(x,z)
			if f.distance_to(Verge.fields(x,z))>1e-4 or absf(carpet.path_width(x,z)-Verge.path_width(x,z))>1e-4 or absf(carpet.kind_at(x,z,f,.2)-Verge.kind_at(x,z,f,.2))>1e-4 or absf(carpet.gap_at(x,z)-Verge.gap_at(x,z))>1e-4:
				return "the carpet's fields differ from the verge's at (%.0f, %.0f)" % [x,z]
		var left:=PackedFloat32Array();var right:=PackedFloat32Array()
		for iz in n:
			left.append(carpet.cover[carpet._at(0,iz)]);right.append(carpet.cover[carpet._at(n-1,iz)])
			for ix: int in range(0,n,4):
				var i: int=carpet._at(ix,iz)
				var x:=tile*512+ix*2.0;var z:=iz*2.0
				var r:=absf(z-RAIL_Z)-2.65
				if carpet.cover[i]>.02:
					if r<3.2:return "carpet on the cess at (%.0f, %.0f)" % [x,z]
					if absf(x-STATION_X)<150 and absf(z-RAIL_Z)<30:return "carpet on the station at (%.0f, %.0f)" % [x,z]
				if r>6.0 and r<14.0 and absf(x-STATION_X)>170:
					open+=1
					if carpet.cover[i]>.02:grown+=1
		edges.append([left,right])
		if c.root.find_children("VergeCarpet_*","MultiMeshInstance3D",false,false).is_empty():
			c.root.free();return "no carpet drawn in tile %d" % tile
		c.root.free()
	for k in 2:
		for i in edges[k][1].size():
			if absf(edges[k][1][i]-edges[k+1][0][i])>.001:return "the carpet does not meet at the seam after tile %d, z %d" % [k+1,i*2]
	if grown<open*.85:return "only %d of %d places from 6 to 14 m are grown over" % [grown,open]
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

func test_verge_ends_at_house_walls() -> Variant:
	# game/railway_walls.gd leaves its panels in the tile's root: nothing grows behind them, but in front.
	var land:=Land.new()
	var c:=Chunk.new(land,{},null)
	c.origin=Vector3(1024,0,0);c.mask.resize(4096);c.mask.fill(1);c.root=Node3D.new()
	var walls:=[];var z:=RAIL_Z+10.0
	for k in 10:walls.append({a=Vector3(100+k*6,5.5,z),b=Vector3(106+k*6,5.5,z),out=Vector3(0,0,-1),step=k,side=1,d=10.0,high=1.8})
	c.root.set_meta("railway_walls",walls)
	Verge.record=true;Verge.add(c);Verge.record=false
	var front:=0;var hung:=0;var fault:=""
	for item in c.root.get_meta("verge_placed",[]):
		var p: Vector3=item.transform.origin
		if p.x<102 or p.x>158 or p.z<RAIL_Z:continue
		if is_equal_approx(item.custom.b,Verge.ON_WALL):
			if absf(p.z-z)<.7:hung+=1 # (the others are on the old walls farther out)
		elif p.z>z+.8:fault="growth behind the wall at %s" % p
		else:front+=1
	c.root.free()
	if fault!="":return fault
	if front<40:return "only %d plants before the walls" % front
	return true if hung>0 else "nothing on ten panels"

func test_verge_kind_known_at_the_edges() -> Variant:
	# Every corner of a square that is drawn knows what grows there, bare or not (else its edge is green in dry country).
	var c:=Chunk.new(Land.new(),{},null)
	# (A metre off the lattice: the points lie 2.x and 4.x m from the track, bare and grown.)
	c.origin=Vector3(1024,0,1);c.mask.resize(4096);c.mask.fill(1);c.root=Node3D.new()
	Verge.record=true;Verge.add(c);Verge.record=false
	var carpet=c.root.get_meta("verge_carpet");var bare:=0;var fault:=""
	for q: Vector2i in c.root.get_meta("verge_squares"):
		for at: Vector2i in [q,q+Vector2i(1,0),q+Vector2i(0,1),q+Vector2i(1,1)]:
			var i: int=at.y*carpet.N+at.x
			if carpet.cover[i]>0.0:continue
			bare+=1
			var x: float=at.x*2.0+c.origin.x;var z: float=at.y*2.0+c.origin.z
			var want:=Verge.kind_at(x,z,Verge.fields(x,z),0.0)
			if absf(carpet.kind[i]-want)>.01:fault="kind %.2f at a bare corner (%.0f, %.0f), not %.2f" % [carpet.kind[i],x,z,want]
	c.root.free()
	if fault!="":return fault
	return true if bare>50 else "only %d bare corners looked at" % bare

class GateTile extends RefCounted:
	var origin:=Vector3.ZERO

func test_verge_keeps_off_every_gates_road() -> Variant:
	const Gates:=preload("res://game/geographic_level_crossings.gd")
	var seen:=0
	for cell: Array in Gates.site_cells().values():
		for site: Dictionary in cell:
			if seen>=40:return true
			seen+=1
			var c:=GateTile.new();c.origin=Vector3(floorf(site.point.x/512.0)*512.0,0,floorf(site.point.y/512.0)*512.0)
			var discs: Array=Verge._gate_roads(c)
			for m: float in [-8.0,-5.0,5.0,8.0]:
				var side: Array=site.row.approaches[0 if m<0 else 1]
				if side.is_empty():continue
				var q: Array=side[0]
				for other: Array in side:
					if absf(absf(other[1])-absf(m))<absf(absf(q[1])-absf(m)):q=other
				var p: Vector2=site.point-site.road*float(q[1])+Vector2(-site.road.y,site.road.x)*(float(q[0])+site.half)-Vector2(c.origin.x,c.origin.z)
				if not discs.any(func(b: Vector3) -> bool:return Vector2(b.x,b.y).distance_to(p)<b.z+1.0):return "plants may stand at the edge of the road of gate %s" % site.row.id
	return "no gates" if seen==0 else true
