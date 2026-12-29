extends RefCounted
## The closed verge on the railway's own land (docs/ground-as-it-is.md; before it docs/verge-scenery.md):
## a raised carpet of creepers and weeds from the ballast's edge outwards (game/verge_carpet.gd), and in
## it what stands out of it: weeds, grass clumps, ferns, taro in the wet hollows, wild shrubs, elephant
## grass, on a cutting leaning out from its face. Thick in the wet west, thin and dry in Tamil Nadu.
##
## A plant is a handful of cards, each one whole plant photographed from a modelled one with air
## round it (assets/textures/carpet/sprigs_*.png, tools/blender/scenery_carpet.py): no card's edge
## is ever seen. One MultiMesh per 32 m cell and mesh; the instance's custom data picks the
## plants and their tint (game/shaders/verge_growth.gdshader). They stand where the carpet's squares
## are, by hashes of the absolute place: a rebuilt tile shows the same plants, nothing stands in rows,
## and nothing here draws from the chunk's random sequence. Kept off water, sand, roads, buildings,
## platforms, station sites, bridges, the Walayar ghat, the gang huts, ballast heaps and cabinets of
## pway_scenery.gd.
##
## Off: TRAIN_GAME_NO_VERGE=1 (paired pictures and measurements).
const Details := preload("res://game/trackside_details.gd")
const StationSites := preload("res://game/coastal_station_sites.gd")
const GhatData := preload("res://game/ghat_data.gd")
const Flora := preload("res://game/regional_flora.gd")
const Support := preload("res://game/geographic_road_support.gd")
const Carpet := preload("res://game/verge_carpet.gd")
const VergeShader := preload("res://game/shaders/verge_growth.gdshader")
const CarpetShader := preload("res://game/shaders/verge_carpet.gdshader")
const BasinShader := preload("res://game/shaders/palm_basin.gdshader")
const TEX := {
	carpet_leaf=preload("res://assets/textures/carpet/leaf_col.png"),carpet_leaf_n=preload("res://assets/textures/carpet/leaf_nor.png"),
	carpet_grass=preload("res://assets/textures/carpet/grass_col.png"),carpet_grass_n=preload("res://assets/textures/carpet/grass_nor.png"),
	carpet_litter=preload("res://assets/textures/carpet/litter_col.png"),carpet_litter_n=preload("res://assets/textures/carpet/litter_nor.png"),
	sprigs=preload("res://assets/textures/carpet/sprigs_col.png"),sprigs_n=preload("res://assets/textures/carpet/sprigs_nor.png")}

const BEYOND := Vector2(14.6,30.0) # how far beside the line a piece can matter to a tile
const GATE_EDGE := .8              # m beside a gate's road (and a metre more for the 2 m squares)
const CELL := 32.0          # MultiMesh cells (m), for the visibility range
const RANGE := 100.0        # the plants have shrunk into the carpet by here (the shader)
## Cells of the picture (tools/blender/scenery_carpet.py): two views of most plants.
const CREEPER := Vector2i(0,1)
const WEED := Vector2i(2,3)
const RANK := Vector2i(4,5)
const SHORT := Vector2i(6,6)
const DRY := Vector2i(7,7)
const FERN := Vector2i(8,9)
const TARO := Vector2i(10,10)
const SHRUB := Vector2i(11,11)
const LANTANA := Vector2i(12,11)
const SCRUB := Vector2i(13,13)
const HANGING := Vector2i(14,14)
const ELEPHANT := Vector2i(15,4)
const ON_WALL := .05 # the kind (creeper) of what grows over a wall, and how a test knows it
## The side of a plant's cards (m), least and most; the plant fills about .4 to .8 of its height.
const SIZE := {
	CREEPER: Vector2(.85,1.45), WEED: Vector2(.75,1.35), RANK: Vector2(.8,1.6), SHORT: Vector2(.7,1.1),
	DRY: Vector2(.7,1.2), FERN: Vector2(.9,1.5), TARO: Vector2(1.0,1.6), SHRUB: Vector2(1.1,2.1),
	LANTANA: Vector2(1.0,1.8), SCRUB: Vector2(1.0,1.8), ELEPHANT: Vector2(2.0,3.1)}

static var _tuft: ArrayMesh
static var _bush: ArrayMesh
static var _ground: ShaderMaterial
static var _plants: ShaderMaterial
static var _basin: ArrayMesh
static var _basins: ShaderMaterial
static var _lock := Mutex.new()
## Tests only (tests/test_verge.gd): keep every clump in the tile's meta "verge_placed"
## and take the ground from geo.ground_at (a synthetic land has no rendered terrain).
static var record := false
## TRAIN_GAME_VERGE_DEBUG=1: time the placement's parts per tile (printed with the tile).
static var _prof := OS.get_environment("TRAIN_GAME_VERGE_DEBUG")=="1"

static func _tick(counts: Dictionary,key: String,since: int) -> int:
	var now:=Time.get_ticks_usec()
	counts[key]=int(counts.get(key,0))+now-since
	return now

static func enabled() -> bool:
	return OS.get_environment("TRAIN_GAME_NO_VERGE")!="1"

## Everything shared is made on the main thread before the tile builders start
## (geographic_world.gd, with the library's preloads; docs/thread-audit.md). A builder that comes
## first waits for the lock.
static func prepare() -> void:
	_lock.lock()
	if _tuft==null:
		_plants=ShaderMaterial.new();_plants.render_priority=-2;_plants.shader=VergeShader
		for name in ["sprigs","sprigs_n"]:_plants.set_shader_parameter(name,TEX[name])
		_plants.set_shader_parameter("macro_noise",_noise)
		preload("res://game/world_motion.gd").opt_in(_plants,true) # agent motion: wind fronts, the train's slipstream (docs/world-motion.md)
		_ground=ShaderMaterial.new();_ground.shader=CarpetShader
		dress(_ground);_ground.set_shader_parameter("macro_noise",_noise)
		_bush=_cards([[.10,.20,18],[.10,.20,24],[.10,.20,20],[.12,.42,52],[.12,.42,58],[.12,.42,48],[.12,.42,55],[.02,.0,4],[.02,.0,-6]])
		Carpet.mesh()
		_basins=ShaderMaterial.new();_basins.shader=BasinShader
		dress(_basins);_basins.set_shader_parameter("macro_noise",_noise)
		_basin=_ring()
		preload("res://game/paddy_rice.gd").prepare(TEX.sprigs,_noise)
		_tuft=_cards([[.16,.06,16],[.20,.04,24],[.14,.05,12],[.22,.05,28],[.05,.0,-5]])
	_lock.unlock()

static var _noise: Texture2D
## The world's noise and the carpet's pictures for a ground material (geographic_world.gd).
static func dress(material: ShaderMaterial,noise: Texture2D=null) -> void:
	if noise!=null:
		_noise=noise
		for own in [_plants,_ground,_basins]:
			if own!=null:own.set_shader_parameter("macro_noise",noise)
		if _tuft!=null:preload("res://game/paddy_rice.gd").prepare(TEX.sprigs,noise)
	for name: String in TEX:
		if name.begins_with("carpet_"):material.set_shader_parameter(name,TEX[name])

static func mesh() -> ArrayMesh:
	prepare();return _tuft

## Upright cards of one unit's side round a middle, [out from it, up, lean out in degrees] each, the
## foot at the bottom of the card. Normals lean out of the plant's middle, so it lights as one mass.
static func _cards(list: Array) -> ArrayMesh:
	var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var golden:=2.39996
	for k in list.size():
		var a:=k*golden+.3
		var out:=Vector3(cos(a),0,sin(a));var side:=Vector3(-out.z,0,out.x)
		var lean:=deg_to_rad(list[k][2])
		var up:=Vector3.UP*cos(lean)+out*sin(lean)
		var face:=out*cos(lean)-Vector3.UP*sin(lean)
		var foot: Vector3=out*float(list[k][0])+Vector3.UP*float(list[k][1])*.5
		var uvs:=[Vector2(0,1),Vector2(1,1),Vector2(1,0),Vector2(0,0)]
		for i in [0,1,2,0,2,3]:
			var uv: Vector2=uvs[i]
			var v:=foot+side*(uv.x-.5)+up*(1.0-uv.y)
			var mass:=(Vector3(v.x,v.y*.9+.15,v.z)).normalized()
			st.set_normal((mass+face*.35+Vector3.UP*.35).normalized())
			st.set_tangent(Plane(side,1.0))
			st.set_uv(uv)
			st.set_uv2(Vector2(k,lean)) # (the shader cuts the card down to its picture's own height)
			st.add_vertex(v)
	st.index()
	var m:=st.commit()
	m.surface_set_material(0,_plants)
	m.custom_aabb=AABB(Vector3(-1.1,-.15,-1.1),Vector3(2.2,1.5,2.2)) # room for the sway
	return m

# --- the fields: absolute map position, the same function as the ground shader's -------

## A well-mixed hash of a lattice point, 0..1 (game/shaders/verge_ground.gdshaderinc
## verge_hash does the same in 32-bit unsigned arithmetic).
static func hash01(ix: int,iz: int,salt: int) -> float:
	var h: int=((ix*0x27d4eb2d)^(iz*0x165667b1)^(salt*0x9E3779B1))&0xFFFFFFFF
	h^=h>>15;h=(h*0x2c1b3c6d)&0xFFFFFFFF
	h^=h>>12;h=(h*0x297a2d39)&0xFFFFFFFF
	h^=h>>15
	return float(h)/4294967295.0

## The same hash as 32 bits (four 0..1 draws of a byte each: _byte).
static func hash_int(ix: int,iz: int,salt: int) -> int:
	var h: int=((ix*0x27d4eb2d)^(iz*0x165667b1)^(salt*0x9E3779B1))&0xFFFFFFFF
	h^=h>>15;h=(h*0x2c1b3c6d)&0xFFFFFFFF
	h^=h>>12;h=(h*0x297a2d39)&0xFFFFFFFF
	return h^(h>>15)

static func _byte(h: int,i: int) -> float:
	return ((h>>(i*8))&255)/255.0

## Smooth value noise over a lattice of `scale` metres, 0..1.
static func noise(x: float,z: float,scale: float,salt: int) -> float:
	var u:=x/scale;var v:=z/scale
	var i:=floori(u);var j:=floori(v)
	var fu:=u-i;var fv:=v-j
	fu=fu*fu*(3.0-2.0*fu);fv=fv*fv*(3.0-2.0*fv)
	var a:=hash01(i,j,salt);var b:=hash01(i+1,j,salt)
	var c:=hash01(i,j+1,salt);var d:=hash01(i+1,j+1,salt)
	return lerpf(lerpf(a,b,fu),lerpf(c,d,fu),fv)

## The growth at an absolute place: x wet (hollows that hold water: taro, sedge, deep
## green), y dry (yellowing, straw), z cleared (trodden, cut or grazed: by houses and
## paths, thin and short), w vigour (how tall it stands).
static func fields(x: float,z: float) -> Vector4:
	var wet:=noise(x,z,58.0,11)*.7+noise(x,z,17.0,12)*.3
	var dry:=noise(x,z,93.0,21)*.75+noise(x,z,23.0,22)*.25
	var cleared:=noise(x,z,37.0,31)*.65+noise(x,z,11.0,32)*.35
	var vigour:=noise(x,z,29.0,41)
	return Vector4(wet,dry,cleared,vigour)

## How wide the trodden cess path is at an absolute place, metres beyond the cess
## shoulder (3.25 m from the outer track's centre); verge_ground.gdshaderinc draws it.
static func path_width(x: float,z: float) -> float:
	var walk:=noise(x,z,31.0,51)*.75+noise(x,z,7.0,52)*.25
	return lerpf(.10,1.7,smoothstep(.48,.78,walk))

## Irregular gaps in the growth (0 none .. 1 a gap): verge_ground.gdshaderinc verge_gap.
static func gap_at(x: float,z: float) -> float:
	return smoothstep(.62,.80,noise(x,z,6.5,71))

## How dry the country is at an absolute place, as the carpet and the regional ground take it.
static func dryness_at(x: float,z: float) -> float:
	var w: Dictionary=Flora.Regions.sample(x,z)
	return clampf(float(w.dry)*.5+float(w.east)*.45,0,1)

## What grows: 0 creepers and broad weeds, .5 grass, 1 dead grass (verge_ground.gdshaderinc verge_kind).
static func kind_at(x: float,z: float,f: Vector4,dry: float) -> float:
	return kind_of(noise(x,z,19.0,81),f,dry)
static func kind_of(stretch: float,f: Vector4,dry: float) -> float:
	var g:=smoothstep(.40,.62,stretch-.12*smoothstep(.55,.75,f.x))
	var k:=g*.5+smoothstep(.62,.84,f.y)*.22
	return clampf(maxf(k,smoothstep(.10,.62,dry)*.98)-.18*smoothstep(.5,.75,f.x)*dry,0,1)

# --- placement ---------------------------------------------------------------------------

## Called from coastal_vegetation.gd groundcover() for a detailed tile, before the grass
## patches (which keep out of the cells returned: the carpet covers that ground).
## Returns the tile-local 4 m cells it covers.
static func add(c) -> Dictionary:
	(load("res://game/ground_mist.gd") as GDScript).tile(c) # where mist lies on a calm morning (docs/ground-mist.md)
	var counts:={clumps=0,squares=0,cells=0}
	var covered:={}
	if not enabled():
		c.root.set_meta("verge",counts);return covered
	(load("res://game/track_edges.gd") as GDScript).add(c) # the bushes, tall grass and scrub that stand in it (docs/track-edges.md)
	(load("res://game/water_mat.gd") as GDScript).add(c) # water hyacinth
	prepare()
	var t1:=Time.get_ticks_usec();var began:=t1
	var pieces:=_pieces(c)
	if pieces.is_empty():
		c.root.set_meta("verge",counts);return covered
	var ghat:=false
	for piece in pieces:
		if GhatData.in_ghat(piece.s) or GhatData.in_ghat(piece.e):ghat=true
	var by_cell:={}
	var squares:=[]
	var carpet=null
	if not ghat:
		carpet=Carpet.new(c,_busy(c)+_bridges(c,pieces)+_gate_roads(c),(load("res://game/verge_growth.gd") as GDScript),record)
		squares=carpet.build()
		if _prof:t1=_tick(counts,"us_carpet",t1)
		_plant(c,carpet,squares,by_cell,covered,counts)
		_hang(c,carpet,by_cell,counts)
		_face(c,carpet,by_cell,counts)
		if _prof:t1=_tick(counts,"us_plants",t1)
	_creepers(c,pieces,by_cell,counts)
	if _prof:t1=_tick(counts,"us_creepers",t1)
	if record:
		var placed:=[]
		for cell in by_cell:
			for item in by_cell[cell]:placed.append({transform=item[0],custom=item[1]})
		c.root.set_meta("verge_placed",placed)
		c.root.set_meta("verge_carpet",carpet);c.root.set_meta("verge_squares",squares)
	if carpet!=null:counts.cells+=carpet.flush(squares,_ground)
	counts.squares=squares.size()
	_flush(c,by_cell,counts)
	if _prof:t1=_tick(counts,"us_flush",t1)
	c.root.set_meta("verge",counts)
	if _prof:print("VERGE tile %s %s in %.1f ms" % [c.root.name,counts,(Time.get_ticks_usec()-began)/1000.0])
	return covered

## Every running-line alignment piece that crosses this tile (not only those starting in
## it: a clump belongs to the tile its centre stands in), without the bridge ends' extra
## indexed roads (pway_scenery.gd _reference) or yards and depots.
static func _pieces(c) -> Array:
	var out:=[]
	var seen:={}
	var geo=c.geo
	var o:=Vector2(c.origin.x,c.origin.z)
	var cell:=256.0
	for x in range(floori(o.x/cell)-1,floori((o.x+512)/cell)+1):
		for z in range(floori(o.y/cell)-1,floori((o.y+512)/cell)+1):
			for index in geo.rail_bins.get(Vector2i(x,z),[]):
				if seen.has(index):continue
				seen[index]=true
				var seg: Dictionary=geo.segments[index]
				if seg.has("yard") or seg.get("depot",false):continue
				var a: Vector3=seg.a;var b: Vector3=seg.b
				# Only pieces within reach of the tile.
				var lo:=Vector2(minf(a.x,b.x),minf(a.z,b.z))-Vector2(BEYOND.y,BEYOND.y)
				var hi:=Vector2(maxf(a.x,b.x),maxf(a.z,b.z))+Vector2(BEYOND.y,BEYOND.y)
				if hi.x<o.x or hi.y<o.y or lo.x>o.x+512 or lo.y>o.y+512:continue
				var e: float=float(seg.get("end_s",seg.s+a.distance_to(b)))
				if e<=float(seg.s):continue
				out.append({a=a,b=b,s=float(seg.s),e=e})
	out.sort_custom(func(p,q):return p.s<q.s)
	return out

## What pway_scenery.gd stood beside the line (huts, shelters, heaps, cabinets): tile-local
## discs the growth keeps out of.
static func _busy(c) -> Array:
	var out:=[]
	var placed: Array=c.root.get_meta("pway_placed",[])
	for item in placed:
		var r:=5.2 if item.kind in ["pway_gang_hut","pway_rest_shelter"] else (4.6 if item.kind=="ballast_heap" else 2.6)
		var p: Vector3=item.position
		var local:=Vector2(p.x-c.origin.x,p.z-c.origin.z)
		if item.kind=="cabinets":
			# A row of up to five, a metre apart, along the line from its first.
			out.append(Vector3(local.x,local.y,r+4.0))
		else:out.append(Vector3(local.x,local.y,r))
	return out

## The roads up to the level crossings as the gates draw them (geographic_level_crossings.gd by_gate_road), wider than the
## map's road beside the track: discs along them.
static func _gate_roads(c) -> Array:
	const Gates:=preload("res://game/geographic_level_crossings.gd")
	var out:=[];var o:=Vector2(c.origin.x,c.origin.z);var cells: Dictionary=Gates.site_cells()
	for x in range(floori((o.x-BEYOND.y)/Gates.SITE_CELL),floori((o.x+512.0+BEYOND.y)/Gates.SITE_CELL)+1):
		for z in range(floori((o.y-BEYOND.y)/Gates.SITE_CELL),floori((o.y+512.0+BEYOND.y)/Gates.SITE_CELL)+1):
			for site: Dictionary in cells.get(Vector2i(x,z),[]):
				var road: Vector2=site.road
				for side: Array in site.row.get("approaches",[]):
					for q: Array in side:
						if absf(q[1])>BEYOND.y:break
						var p: Vector2=site.point-road*float(q[1])+Vector2(-road.y,road.x)*float(q[0])-o
						out.append(Vector3(p.x,p.y,site.half+GATE_EDGE))
	return out

## Bridges and their ends: discs along the deck (tile-local x, z, radius) kept bare.
static func _bridges(c,pieces: Array) -> Array:
	var out:=[]
	for piece in pieces:
		var s: float=ceilf(piece.s/6.0)*6.0
		while s<piece.e:
			if Details._on_bridge(c.geo,s,4.0):
				var p: Vector3=Details._frame(piece,s).p
				out.append(Vector3(p.x-c.origin.x,p.z-c.origin.z,14.0))
			s+=6.0
	return out

## What stands out of the carpet, square by square: more near the track (it is seen from there).
static func _plant(c,carpet,squares: Array,by_cell: Dictionary,covered: Dictionary,counts: Dictionary) -> void:
	var ox:=roundi(c.origin.x*.5);var oz:=roundi(c.origin.z*.5)
	var n:=Carpet.N
	var cover: PackedFloat32Array=carpet.cover;var kinds: PackedFloat32Array=carpet.kind
	var ground: PackedFloat32Array=carpet.ground;var reach: PackedFloat32Array=carpet.reach;var steeps: PackedFloat32Array=carpet.steep
	for q: Vector2i in squares:
		covered[Vector2i(q.x>>1,q.y>>1)]=true
		var i:=q.y*n+q.x
		var r:=reach[i]
		var tries:=6 if r<8.0 or steeps[i]>.40 else (4 if r<13.0 or steeps[i]>.18 else 2)
		for t in tries:
			var h:=hash_int(ox+q.x,oz+q.y,101+t)
			var u:=_byte(h,0)*.999;var v:=_byte(h,1)*.999
			var w00:=(1.0-u)*(1.0-v);var w10:=u*(1.0-v);var w01:=(1.0-u)*v;var w11:=u*v
			var high:=cover[i]*w00+cover[i+1]*w10+cover[i+n]*w01+cover[i+n+1]*w11
			var k:=kinds[i]
			# Where little grows a few low tufts stand about; where much does, one everywhere.
			if _byte(h,2)>maxf(smoothstep(.0,.2,high)*.95,.85*smoothstep(.0,.03 if steeps[i]<.45 else .012,high)):_count(counts,"thin");continue
			var here:=reach[i]*w00+reach[i+1]*w10+reach[i+n]*w01+reach[i+n+1]*w11
			var p:=Vector2((q.x+u)*Carpet.CELL,(q.y+v)*Carpet.CELL)
			var a:=Vector2(p.x+c.origin.x,p.y+c.origin.z)
			var h2:=hash_int(ox+q.x,oz+q.y,151+t)
			var f: Vector4=carpet.square_fields(p)
			var steep:=steeps[i]
			var what:=_plant_kind(high,here,k,f,steep,_byte(h,3),_byte(h2,0))
			var size: Vector2=SIZE[what]
			# Plants of a kind stand together: thick and tall in the middle of a drift, small and few between.
			var drift: float=carpet._noise(a.x,a.y,3.7,87)
			if _byte(h2,1)>lerpf(.42 if high>.12 else .85,1.5,smoothstep(.32,.62,drift)):_count(counts,"thin");continue
			var u2:=fposmod(_byte(h2,1)*7.31+_byte(h2,3),1.0)
			var s:=lerpf(size.x*.65,size.y*1.15,clampf(u2*u2*.5+clampf(high/.7,0,1)*.2+smoothstep(.35,.75,drift)*.45,0,1))
			if here>12.0:s*=.85
			var radius:=s*.45
			# Nothing leans into the tracks' envelope (3.15 m) or over the trodden path.
			if here<7.0 and here-radius*.6<3.25+carpet.path_width(a.x,a.y):
				s*=.62;radius=s*.45
				if here-radius*.6<3.2+carpet.path_width(a.x,a.y)*.45:_count(counts,"path");continue
			if not Details._track_clear(c.geo,Vector3(a.x,0,a.y),radius+.1):_count(counts,"track");continue
			if carpet.behind_wall(p):_count(counts,"walled");continue
			if s>1.5 and not c.occupancy.clear(p,radius+.3):_count(counts,"occupied");continue
			var g:=ground[i]*w00+ground[i+1]*w10+ground[i+n]*w01+ground[i+n+1]*w11
			# On a slope a plant leans out of it, half way to its normal.
			var up:=Vector3.UP
			if steep>.2:
				up=Vector3(-(ground[i+1]-ground[i]+ground[i+n+1]-ground[i+n])*.25,1.0,-(ground[i+n]-ground[i]+ground[i+n+1]-ground[i+1])*.25).normalized()
				up=(up+Vector3.UP*.8).normalized()
			var turn:=Basis(Quaternion(Vector3.UP,up)) if up.y<.9999 else Basis.IDENTITY
			var tall:=lerpf(.8,1.2,_byte(h2,2))
			var basis:=turn*Basis(Vector3.UP,_byte(h2,3)*TAU).scaled(Vector3(s,s*tall,s))
			_add(by_cell,Vector3(p.x,g-.05*s+high*.25,p.y),basis,what,false,float((h^(h2>>5))&1023)/1023.0,k)
			counts.clumps+=1

## Ferns, creepers and grass leaning out over the crest of a cutting.
static func _hang(c,carpet,by_cell: Dictionary,counts: Dictionary) -> void:
	var ox:=roundi(c.origin.x*.5);var oz:=roundi(c.origin.z*.5)
	for item: Array in carpet.crests():
		var i: int=item[1]*Carpet.N+item[0]
		var down: Vector2=item[2]
		var out:=Vector3(down.x,0,down.y);var along:=out.cross(Vector3.UP)
		for t in 5:
			var h:=hash_int(ox+item[0],oz+item[1],171+t)
			var h2:=hash_int(ox+item[0],oz+item[1],181+t)
			var back:=_byte(h2,0)*1.6-.4
			var at:=Vector3(item[0]*Carpet.CELL,carpet.ground[i],item[1]*Carpet.CELL)+along*(_byte(h,1)-.5)*2.6
			at-=out*back*.6
			if at.x<0 or at.z<0 or at.x>=512 or at.z>=512:continue
			var pick:=_byte(h,0)
			var what:=CREEPER if pick<.42 else (FERN if pick<.68 else (RANK if pick<.85 else WEED))
			var s:=lerpf(.8,1.5,_byte(h,2))
			var up:=(out*.45+Vector3.UP).normalized()
			var basis:=Basis(Quaternion(Vector3.UP,up))*Basis(Vector3.UP,_byte(h,3)*TAU).scaled(Vector3(s*1.2,s,s*1.2))
			at.y=carpet.height(Vector2(at.x,at.z))
			if not c.occupancy.clear(Vector2(at.x,at.z),.5):continue
			_add(by_cell,at-up*.12*s,basis,what,false,float(h2&1023)/1023.0,carpet.kind[i])
			counts.crest=int(counts.get("crest",0))+1

## Ferns, creepers and a shrub now and then rooted in the gullies of a steep face; the laterite stays bare
## between them.
static func _face(c,carpet,by_cell: Dictionary,counts: Dictionary) -> void:
	var ox:=roundi(c.origin.x*.5);var oz:=roundi(c.origin.z*.5)
	for item: Array in carpet.faces():
		var i: int=item[1]*Carpet.N+item[0]
		var down: Vector2=item[2]
		var out:=Vector3(down.x,0,down.y)
		for t in 6:
			var h:=hash_int(ox+item[0],oz+item[1],191+t);var h2:=hash_int(ox+item[0],oz+item[1],211+t)
			if _byte(h,0)>float(item[3]):continue
			var at:=Vector2(item[0]+_byte(h,1)-.5,item[1]+_byte(h,2)-.5)*Carpet.CELL
			if at.x<0 or at.y<0 or at.x>=512 or at.y>=512:continue
			var pick:=_byte(h,3)
			var what:=FERN if pick<.36 else (CREEPER if pick<.70 else (WEED if pick<.82 else (RANK if pick<.94 else SHRUB)))
			var k: float=carpet.kind[i]*.5 # moist in the gullies: greener than the land round it
			if carpet.kind[i]>.72: # but not in dry country, where it stood out like paint
				k=carpet.kind[i]
				what=DRY if pick<.60 else (SHORT if pick<.82 else (SCRUB if pick<.90 else WEED))
			var u:=_byte(h2,0);var s:=lerpf(.65,1.9,u*u)
			# They grow up along the face, half of each in it: a clump that clings, not one that sticks out.
			var up:=(out*.34+Vector3.UP).normalized()
			var basis:=Basis(Quaternion(Vector3.UP,up))*Basis(Vector3.UP,_byte(h2,1)*TAU).scaled(Vector3(s*1.2,s,s*1.2))
			_add(by_cell,Vector3(at.x,carpet.height(at),at.y)-up*.2*s-out*.06*s,basis,what,false,float((h2>>16)&1023)/1023.0,k)
			counts.face=int(counts.get("face",0))+1

## What stood in the open land beside the railway's: tufts among the gardens and fields
## (coastal_vegetation.gd), [place, turn, scale] each, tile-local.
static func scatter(c,items: Array) -> void:
	if items.is_empty():return
	prepare()
	var by_cell:={}
	for item: Array in items:
		var p: Vector3=item[0]
		var x: float=p.x+c.origin.x;var z: float=p.z+c.origin.z
		var f:=fields(floorf(x/4.0)*4.0+2.0,floorf(z/4.0)*4.0+2.0)
		var dry:=0.0;var shade:=0.0
		if not c.flora.is_empty():
			var w: Dictionary=Flora.at(c.flora,p.x,p.z)
			dry=clampf(float(w.dry)*.5+float(w.tn)*.45,0,1)
		var k:=kind_at(x,z,f,dry)
		for t in 3:
			var h:=hash_int(roundi(x*8.0),roundi(z*8.0),301+t)
			var at:=p+Vector3((_byte(h,0)-.5)*2.6,0,(_byte(h,1)-.5)*2.6)
			if at.x<0 or at.z<0 or at.x>=512 or at.z>=512:continue
			var what:=_plant_kind(.12+.3*f.w,6.0,k,f,0.0,_byte(h,2),.5)
			var size: Vector2=SIZE[what]
			var s: float=lerpf(size.x,size.y,_byte(h,3)*.6)*item[2]
			if t>0:at.y=Support.surface_height(c,Vector2(at.x,at.z))
			if not is_finite(at.y):continue
			_add(by_cell,at-Vector3(0,.06*s,0),Basis(Vector3.UP,float(item[1])+t*2.1).scaled(Vector3(s,s,s)),what,false,float(h&1023)/1023.0,k)
	_flush(c,by_cell,{cells=0})

## The basin round a coconut palm: rings of [radius, height, hollow 1..0].
static func _ring() -> ArrayMesh:
	var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var profile:=[[.15,.035,1.0],[.55,.03,1.0],[.85,.12,.25],[1.02,.13,.0],[1.45,-.10,.1]]
	for r: Array in profile:
		for k in 15:
			var a:=k*TAU/14.0
			st.set_uv(Vector2(r[2],k/14.0));st.set_normal(Vector3.UP);st.add_vertex(Vector3(cos(a)*r[0],r[1],sin(a)*r[0]))
	for i in profile.size()-1:
		for k in 14:
			var a:=i*15+k
			for v: int in [a,a+16,a+1,a,a+15,a+16]:st.add_index(v)
	st.generate_normals();st.generate_tangents()
	var m:=st.commit();m.surface_set_material(0,_basins)
	return m

## Basins round the coconut palms near the line that stand on even, dry, open ground.
static func basins(c) -> void:
	if not enabled():return
	prepare()
	var cells:={}
	for kind: String in c.library.placements:
		if not ("Coconut" in kind or "coconut" in kind):continue
		for t: Transform3D in c.library.placements[kind]:
			var p:=t.origin
			var h:=hash_int(roundi(p.x*4.0+c.origin.x*4.0),roundi(p.z*4.0+c.origin.z*4.0),401)
			if _byte(h,0)>.7:continue # some are overgrown
			if p.x<2 or p.z<2 or p.x>510 or p.z>510 or c._class_at(p.x,p.z) in [2,4,5,6,7,8]:continue
			var rail: float=c.geo.nearest_rail(p.x+c.origin.x,p.z+c.origin.z).distance
			if rail<9.0 or rail>75.0:continue
			var least:=INF;var most:=-INF;var sum:=0.0
			for o: Vector2 in [Vector2(1.2,0),Vector2(-1.2,0),Vector2(0,1.2),Vector2(0,-1.2)]:
				var y:=Support.surface_height(c,Vector2(p.x,p.z)+o)
				least=minf(least,y);most=maxf(most,y);sum+=y*.25
			if not is_finite(sum) or most-least>.16:continue
			var key:=Vector2i(floori(p.x/64.0),floori(p.z/64.0))
			if not cells.has(key):cells[key]=[]
			var s:=lerpf(.85,1.25,_byte(h,1))
			cells[key].append(Transform3D(Basis(Vector3.UP,_byte(h,2)*TAU).scaled(Vector3(s,1,s)),Vector3(p.x,sum,p.z)))
	var n:=0
	for key: Vector2i in cells:
		var list: Array=cells[key]
		var centre:=Vector3(key.x*64.0+32.0,list[0].origin.y,key.y*64.0+32.0)
		var mm:=MultiMesh.new();mm.transform_format=MultiMesh.TRANSFORM_3D;mm.mesh=_basin;mm.instance_count=list.size()
		for i in list.size():
			var t: Transform3D=list[i];t.origin-=centre;mm.set_instance_transform(i,t)
		var node:=MultiMeshInstance3D.new();node.name="PalmBasins_%d_%d" % [key.x,key.y];node.set_meta("scenery_kind","palm_basins")
		node.multimesh=mm;node.position=centre;node.visibility_range_end=130.0
		node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;node.gi_mode=GeometryInstance3D.GI_MODE_DISABLED
		c.root.add_child(node);n+=list.size()
	c.root.set_meta("palm_basins",n)

static func _count(counts: Dictionary,reason: String) -> void:
	counts[reason]=int(counts.get(reason,0))+1

## Which plant. `high` the carpet's height here, r metres beyond the outer track, k creeper..straw.
static func _plant_kind(high: float,r: float,k: float,f: Vector4,steep: float,h: float,h2: float) -> Vector2i:
	if k>.72: # dry country
		if h2<.05 and r>6.0:return SCRUB
		return DRY if h<.72 else (SHORT if h<.9 else WEED)
	if r>7.5 and h2<.045+.05*smoothstep(.45,.8,f.w):
		return LANTANA if h<.45 else SHRUB
	if steep>.4:
		if h<.40:return FERN
		if h<.62:return CREEPER
		return WEED if h<.8 else RANK
	if f.x>.6 and r>5.5:
		if h<.22:return TARO
		if h<.40:return FERN
	if f.x>.52 and h2>.965 and r>7.0:return ELEPHANT
	if k>.28: # grass
		if high<.16:return SHORT if h<.75 else WEED
		if h<.48:return RANK
		if h<.80:return SHORT
		return DRY if f.y>.6 and h<.88 else WEED
	if high<.14:return CREEPER if h<.45 else (WEED if h<.7 else SHORT)
	if h<.50:return CREEPER
	if h<.80:return WEED
	return RANK if h<.93 else FERN

# --- creepers over walls, fences, trunks and poles ---------------------------------------

## The boundary of trackside_details.gd at chainage s on one side (its own choice repeated:
## same runs, hashes and checks): 0 laterite wall, 1 plastered wall, 2 post-and-wire fence,
## -1 none. Its checks read the tile's occupancy, which has only grown since it ran, so this
## errs towards "none".
static func _boundary_style(c,piece: Dictionary,s: float,side: float,homes: Array) -> Dictionary:
	var salt:=101 if side>0 else 211
	var run:=floori(s/Details.RUN)
	var roll:=Details._hash01(run,salt)
	var f:=Details._frame(piece,s)
	var d:=Details.WALL_FROM+1.6*Details._hash01(run,salt+3)
	var point: Vector3=f.p+f.right*side*d
	var local:=Details._local(c,point)
	var style:=-1
	if Details._home_near(homes,local,48.0):style=0 if roll<.62 else (1 if roll<.9 else -1)
	elif roll<.3:style=2
	var inside:=fposmod(s,Details.RUN)
	if inside<3.0+12.0*Details._hash01(run,salt+1) or inside>Details.RUN-3.0-9.0*Details._hash01(run,salt+2):style=-1
	if style>=0 and not Details._boundary_ok(c,point,s):style=-1
	return {style=style,point=point,frame=f,height=1.3+.4*Details._hash01(run,311)}

## Creepers (Mikania, ivy gourd) heaped over the railway's boundary walls and fences on the track side,
## and climbing some trunks and poles near the line.
## In the stretches where the edge is thickest nine panels in ten (docs/track-edges.md), not half.
static func _overgrown(piece: Dictionary,s: float,roll: float) -> bool:
	var p: Vector3=piece.a.lerp(piece.b,clampf((s-piece.s)/maxf(piece.e-piece.s,.01),0,1))
	return _overgrown_at(p.x,p.z,roll)
static func _overgrown_at(x: float,z: float,roll: float) -> bool:
	return roll<.90*(load("res://game/track_edges.gd") as GDScript).thickness(x,z)
static func _creepers(c,pieces: Array,by_cell: Dictionary,counts: Dictionary) -> void:
	var homes: Array=Details._homes(c)
	var o:=Vector2(c.origin.x,c.origin.z)
	for piece in pieces:
		if GhatData.in_ghat(piece.s) or GhatData.in_ghat(piece.e):continue
		for side in [-1.0,1.0]:
			var s:=ceilf(piece.s/Details.STEP)*Details.STEP
			while s<piece.e:
				var here:=s
				s+=Details.STEP
				var draw:=hash_int(roundi(here),201 if side>0 else 202,203)
				if _byte(draw,0)>.5 and not _overgrown(piece,here,_byte(draw,0)):continue
				var b:=_boundary_style(c,piece,here,side,homes)
				if b.style<0:_count(counts,"drape_none");continue
				var p: Vector3=b.point
				var local:=Vector2(p.x-o.x,p.z-o.y)
				if local.x<0 or local.y<0 or local.x>=512 or local.y>=512:continue
				# Only inside a run (the neighbours either side are boundary too): never a sheet
				# hanging in the air at a run's end.
				if _boundary_style(c,piece,here-Details.STEP,side,homes).style<0 or _boundary_style(c,piece,here+Details.STEP,side,homes).style<0:_count(counts,"drape_end");continue
				if not c.flora.is_empty():
					var w: Dictionary=Flora.at(c.flora,local.x,local.y)
					if float(w.forest)>.3 or maxf(float(w.dry),float(w.tn))>.45:continue
				var f: Dictionary=b.frame
				var g: float=Support.surface_height(c,local)
				if not is_finite(g):continue
				# Heaps side by side on the track side of the wall (0.2 m thick).
				for i in 1+roundi(_byte(draw,1)*3.0):
					var d2:=hash_int(roundi(here),i,209)
					var high: float=b.height if b.style<2 else 1.3
					_on_wall(by_cell,Vector3(local.x,g+high,local.y)+f.along*(i*1.05-1.5),high,-f.right*side,d2)
				counts.drapes=int(counts.get("drapes",0))+1
	# The walls before the real houses (game/railway_walls.gd): half their panels are grown over.
	for w: Dictionary in c.root.get_meta("railway_walls",[]):
		var draw:=hash_int(int(w.step),201 if int(w.side)>0 else 202,203)
		if _byte(draw,0)>.5 and not _overgrown_at(w.a.x+o.x,w.a.z+o.y,_byte(draw,0)):continue
		var a: Vector3=w.a;var b: Vector3=w.b
		var along:=Vector3(b.x-a.x,0,b.z-a.z);var out:=Vector3(w.out.x,0,w.out.z).normalized()
		if along.length_squared()<4.0:continue
		var long:=along.length();along/=long
		if not c.flora.is_empty():
			var f: Dictionary=Flora.at(c.flora,clampf(a.x,0,511),clampf(a.z,0,511))
			if float(f.forest)>.3 or maxf(float(f.dry),float(f.tn))>.45:continue
		for i in 1+roundi(_byte(draw,1)*3.0):
			var d2:=hash_int(int(w.step),i,209)
			var place:=long*.5+i*1.05-1.5
			if place<.7 or place>long-.7:continue
			var at:=a.lerp(b,place/long)
			if at.x<0 or at.z<0 or at.x>=512 or at.z>=512:continue
			_on_wall(by_cell,at,float(w.high),out,d2)
		counts.drapes=int(counts.get("drapes",0))+1
	# Trunks and poles within 30 m of the line, one in three.
	if c.library==null:return
	var kinds:=["coconut_palm","mango_tree","rain_tree","tree_small_02"]
	if (load("res://game/track_edges.gd") as GDScript).OFF:kinds.append("utility_pole") # (else track_edges.gd _trunks: this curtain hung in the air beside the pole)
	for kind in kinds:
		for t: Transform3D in c.library.placements.get(kind,[]):
			var q: Vector3=t.origin
			var draw:=hash_int(roundi((q.x+o.x)*4.0),roundi((q.z+o.y)*4.0),207)
			if _byte(draw,0)>.33:continue
			if q.x<0 or q.z<0 or q.x>=512 or q.z>=512:continue
			if c.geo.nearest_rail(q.x+o.x,q.z+o.y).distance>30.0:continue
			if not c.flora.is_empty():
				var w: Dictionary=Flora.at(c.flora,q.x,q.z)
				if float(w.forest)>.3 or maxf(float(w.dry),float(w.tn))>.45:continue
			var pole: bool=kind=="utility_pole"
			var tall:=lerpf(2.2,3.2,_byte(draw,1)) if pole else lerpf(2.6,4.4,_byte(draw,1))
			var width:=lerpf(.75,1.05,_byte(draw,2))
			var basis:=Basis(Vector3.UP,_byte(draw,3)*TAU).scaled(Vector3(width,tall,width))
			_add(by_cell,q+Vector3(0,-.05,0),basis,HANGING,true,_byte(draw,2),0.0)
			counts.climbers=int(counts.get("climbers",0))+1

## Creepers over a wall: one heap on its coping, two climbing from its foot, their tips at uneven heights.
## (Curtains hung over it looked cut out: a straight upper edge, a fringe below.) `top` on the coping,
## `out` towards the track.
static func _on_wall(by_cell: Dictionary,top: Vector3,high: float,out: Vector3,draw: int) -> void:
	var along:=Vector3(-out.z,0,out.x)
	for k in 3:
		var h:=hash_int(draw,k,211)
		var wide:=lerpf(.75,1.25,_byte(h,0)) if k==0 else lerpf(1.0,1.7,_byte(h,0))
		var tall:=lerpf(.45,.80,_byte(h,1)) if k==0 else high*lerpf(.75,1.45,_byte(h,1))
		var at:=top+along*((_byte(h,2)-.5)*1.1)+(Vector3.DOWN*.14 if k==0 else out*.30+Vector3.DOWN*(high+.05))
		_add(by_cell,at,Basis(Vector3.UP,_byte(h,3)*TAU).scaled(Vector3(wide,tall,wide)),CREEPER if k==0 or _byte(h,0)<.6 else WEED,false,_byte(h,1),ON_WALL)

static func _add(by_cell: Dictionary,at: Vector3,basis: Basis,what: Vector2i,hanging: bool,seed: float,k: float) -> void:
	var bush:=1 if what in [SHRUB,LANTANA,SCRUB] else 0
	var cell:=Vector3i(floori(at.x/CELL),floori(at.z/CELL),bush)
	if not by_cell.has(cell):by_cell[cell]=[]
	# Custom data: r the picture's cell (+ 16 hangs from its top), g a seed, b creeper to straw, a the second cell.
	by_cell[cell].append([Transform3D(basis,at),Color(what.x+(16.0 if hanging else 0.0),seed,k,what.y)])

static func _flush(c,by_cell: Dictionary,counts: Dictionary) -> void:
	for cell: Vector3i in by_cell:
		var items: Array=by_cell[cell]
		var origin:=Vector3(cell.x*CELL+CELL*.5,0,cell.y*CELL+CELL*.5)
		# The cell's own height: the instances' mean ground.
		var y:=0.0
		for item in items:y+=item[0].origin.y
		origin.y=y/items.size()
		var poses:=[];var customs:=PackedColorArray()
		for item in items:
			var t: Transform3D=item[0]
			t.origin-=origin
			poses.append(t);customs.append(item[1])
		var node:=MultiMeshInstance3D.new()
		node.name="Verge_%d_%d_%d" % [cell.x,cell.y,cell.z]
		node.set_meta("scenery_kind","verge_growth")
		node.multimesh=preload("res://game/instance_buffer.gd").make(_bush if cell.z==1 else _tuft,poses,customs)
		node.position=origin
		node.visibility_range_end=RANGE+CELL*.75
		node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		c.root.add_child(node)
		counts.cells+=1
