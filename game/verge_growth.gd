extends RefCounted
## Rank growth on the railway's own land (agent verge, docs/verge-scenery.md): tall wet
## grass, weed bushes, creeper mounds, taro in the wet hollows, massed right up to the cess
## with a ragged edge, as every frame of the Kerala lineside shows it, instead of a lawn
## with tufts.
##
## Each clump is three crossed alpha-tested cards (6 triangles) showing one cell of a
## painted atlas (assets/textures/verge/verge_atlas.png, tools/blender/scenery_verge.py):
## many large cards rather than many thin blades, so the mass costs fill, not primitives.
## One MultiMesh per 40 m cell for every kind; the instance's custom data picks the atlas
## cell and its tint (game/shaders/verge_growth.gdshader).
##
## Placement: along every running line's reference alignment, both sides, in rows from just
## beyond the tracks' clearance envelope (game/vegetation_clearance.gd, the cards' own
## half-width kept outside it) out to the railway's boundary, and thinner in the gardens
## beyond. Every draw comes from a hash of the absolute chainage (or of the absolute map
## position for the fields: wet hollows, dry stretches, cleared patches), so a rebuilt tile
## shows the same plants, and nothing here draws from the chunk's random sequence. A clump
## belongs to the tile its centre stands in. Kept off water, sand, roads, buildings,
## platforms, station sites, bridges, the Walayar ghat, the gang huts, ballast heaps and
## cabinets of pway_scenery.gd, and the boundary walls' line.
##
## Off: TRAIN_GAME_NO_VERGE=1 (paired pictures and measurements).
const Details := preload("res://game/trackside_details.gd")
const StationSites := preload("res://game/coastal_station_sites.gd")
const GhatData := preload("res://game/ghat_data.gd")
const Flora := preload("res://game/regional_flora.gd")
const Support := preload("res://game/geographic_road_support.gd")
const VergeShader := preload("res://game/shaders/verge_growth.gdshader")
const Atlas := preload("res://assets/textures/verge/verge_atlas.png")

const STEP := 1.1           # m of chainage between clumps of a row
const BIN := 6.0            # m of chainage per envelope probe
const ROW_GAP := 1.05       # m between rows across the band
const BOUNDARY := 11.3      # the railway's land ends here (trackside_details.gd WALL_FROM 12 m)
const BEYOND := Vector2(14.6,30.0) # the thinner growth past the boundary walls' line
const CELL := 40.0          # MultiMesh cells (m), for the visibility range
const RANGE := 115.0        # cards end (fading over RANGE_FADE)
const RANGE_FADE := 30.0
## Atlas cells (tools/blender/scenery_verge.py).
const RANK := 0
const RANK_YELLOW := 1
const DRY := 2
const WEED := 3
const CREEPER := 4
const LOW := 5
const TARO := 6
const SEDGE := 7
## Card width at scale 1 (m); a card is half as tall as it is wide. Per variant: the
## width range and the height scale (the painted plant's own height within its cell).
const SIZE := {
	RANK: Vector3(1.7,2.6,1.15), RANK_YELLOW: Vector3(1.8,2.8,1.2), DRY: Vector3(1.6,2.4,1.0),
	WEED: Vector3(2.0,3.0,1.25), CREEPER: Vector3(2.2,3.2,1.3), LOW: Vector3(1.3,2.0,.9),
	TARO: Vector3(1.6,2.4,1.1), SEDGE: Vector3(1.6,2.4,1.0)}

static var _mesh: ArrayMesh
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

## The clump: three crossed cards, unit width (x -0.5..0.5), half a unit tall, the
## first across the line (model x along the line after the instance's turn). Normals
## lean out of the clump's middle so the cards light as one mass.
static func mesh() -> ArrayMesh:
	# Made on the main thread before the builders start (prepare(), from
	# geographic_world.gd); a builder that comes first makes its own copy outside the
	# lock and only the assignment is locked (docs/thread-audit.md).
	_lock.lock()
	var made: ArrayMesh=_mesh
	_lock.unlock()
	if made!=null:return made
	var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var centre:=Vector3(0,-.35,0)
	for k in 3:
		var theta:=PI*.5+k*PI/3.0+(.12 if k==1 else (-.1 if k==2 else 0.0))
		var d:=Vector3(cos(theta),0,sin(theta))
		# Each card leans out (alternately, about 23 degrees): seen from the cab's height the
		# clump shows its top as well as its side.
		var lean:=d.cross(Vector3.UP)*(.2 if k%2==0 else -.22)
		var corners:=[-d*.5,d*.5,d*.5+Vector3(0,.5,0)+lean,-d*.5+Vector3(0,.5,0)+lean]
		var uvs:=[Vector2(0,1),Vector2(1,1),Vector2(1,0),Vector2(0,0)]
		for i in [0,1,2,0,2,3]:
			var v: Vector3=corners[i]
			st.set_normal((v-centre).normalized().lerp(Vector3.UP,.15).normalized())
			st.set_uv(uvs[i])
			# UV2.x: the card (0..2), for per-card variation in the shader.
			st.set_uv2(Vector2(k,0))
			st.add_vertex(v)
	st.index()
	var m:=st.commit()
	var mat:=ShaderMaterial.new()
	mat.shader=VergeShader
	mat.set_shader_parameter("verge_atlas",Atlas)
	preload("res://game/world_motion.gd").opt_in(mat,true) # agent motion: wind fronts, the train's slipstream (docs/world-motion.md)
	m.surface_set_material(0,mat)
	# Room for the instances' sway and lean.
	m.custom_aabb=AABB(Vector3(-.75,-.1,-.75),Vector3(1.5,.8,1.5))
	_lock.lock()
	if _mesh==null:_mesh=m
	made=_mesh
	_lock.unlock()
	return made

## Main thread, before the tile builders start (geographic_world.gd, with the library's
## preloads): the clump mesh and its material are made once here.
static func prepare() -> void:
	mesh()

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

# --- placement ---------------------------------------------------------------------------

## Called from coastal_vegetation.gd groundcover() for a detailed tile, before the grass
## patches (which keep out of the cells returned: the cards cover that ground).
## Returns the tile-local 4 m cells holding clumps.
static func add(c) -> Dictionary:
	var counts:={clumps=0,cells=0}
	var covered:={}
	if not enabled():
		c.root.set_meta("verge",counts);return covered
	var began:=Time.get_ticks_usec()
	var pieces:=_pieces(c)
	var busy:=_busy(c)
	var by_cell:={}
	var t1:=Time.get_ticks_usec()
	for piece in pieces:
		if GhatData.in_ghat(piece.s) or GhatData.in_ghat(piece.e):continue
		_piece(c,piece,busy,by_cell,covered,counts)
	counts.erase("_fields")
	counts.erase("_drift")
	if _prof:t1=_tick(counts,"us_rows_total",t1)
	_creepers(c,pieces,by_cell,counts)
	if _prof:t1=_tick(counts,"us_creepers",t1)
	if record:
		var placed:=[]
		for cell in by_cell:
			for item in by_cell[cell]:placed.append({transform=item[0],custom=item[1]})
		c.root.set_meta("verge_placed",placed)
	_flush(c,by_cell,counts)
	if _prof:t1=_tick(counts,"us_flush",t1)
	c.root.set_meta("verge",counts)
	if OS.get_environment("TRAIN_GAME_VERGE_DEBUG")=="1":
		print("VERGE tile %s %s in %.1f ms" % [c.root.name,counts,(Time.get_ticks_usec()-began)/1000.0])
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

static func _piece(c,piece: Dictionary,busy: Array,by_cell: Dictionary,covered: Dictionary,counts: Dictionary) -> void:
	var geo=c.geo
	var o:=Vector2(c.origin.x,c.origin.z)
	var along: Vector3=piece.b-piece.a;along.y=0;along=along.normalized()
	var right: Vector3=along.cross(Vector3.UP)
	var s0:=ceilf(piece.s/BIN)*BIN
	var bin_s:=s0
	while bin_s<piece.e:
		var f:=Details._frame(piece,bin_s)
		var p0: Vector3=f.p
		# Bins wholly off this tile (with the band's reach) do nothing.
		if p0.x<o.x-BEYOND.y-BIN or p0.z<o.y-BEYOND.y-BIN or p0.x>o.x+512+BEYOND.y+BIN or p0.z>o.y+512+BEYOND.y+BIN:
			bin_s+=BIN;continue
		if Details._on_bridge(geo,bin_s+BIN*.5,4.0) or Details._near_station(geo,p0,6.0):
			bin_s+=BIN;continue
		# Only bins within reach of a station site test each clump against it.
		var near_station:=Details._near_station(geo,p0,BEYOND.y+BIN)
		for side in [-1.0,1.0]:
			var d0:=Details._outer(geo,f,side,.3,9.5)
			if d0==INF:continue
			_bin(c,piece,bin_s,side,d0,near_station,along,right,busy,by_cell,covered,counts)
		bin_s+=BIN

## One 6 m bin of chainage, one side: rows across the band.
static func _bin(c,piece: Dictionary,bin_s: float,side: float,d0: float,near_station: bool,along: Vector3,right: Vector3,busy: Array,by_cell: Dictionary,covered: Dictionary,counts: Dictionary) -> void:
	var geo=c.geo
	var salt_side:=1 if side>0 else 2
	var rows:=int(ceilf((BEYOND.y-d0)/ROW_GAP))
	var n_along:=int(BIN/STEP)
	var cache: Dictionary=counts.get("_fields",{})
	counts["_fields"]=cache
	var drift_cache: Dictionary=counts.get("_drift",{})
	counts["_drift"]=drift_cache
	for i in n_along:
		var sa:=bin_s+(i+.5)*STEP
		if sa>=piece.e:break
		var key:=roundi(sa*4.0)
		var base: Vector3=piece.a+(piece.b-piece.a)*clampf((sa-piece.s)/(piece.e-piece.s),0,1)
		for row in rows:
			var salt:=row*2+salt_side
			# Rows stagger and wander, so the edge against the cess is ragged.
			# Two hashes give the clump's eight draws (a byte each).
			var ha:=hash_int(key,salt,101)
			var d:=d0+.45+row*ROW_GAP+(_byte(ha,0)-.5)*.9
			if d>BEYOND.y:break
			var beyond:=d>BOUNDARY
			# In the gardens every other clump, a fifth larger (fewer to place, the same cover).
			if d>BEYOND.x and i%2==1:continue
			var gap:=beyond and d<BEYOND.x # the boundary walls' line: only low weeds at their foot
			var p:=base+right*side*d+along*(_byte(ha,1)-.5)*STEP*.8
			var local:=Vector2(p.x-c.origin.x,p.z-c.origin.z)
			if local.x<0 or local.y<0 or local.x>=512 or local.y>=512:continue
			var t0:=Time.get_ticks_usec() if _prof else 0
			var land: int=c._class_at(local.x,local.y)
			if _prof:t0=_tick(counts,"us_class",t0)
			if land in [4,5,6,7,8]:_count(counts,"land");continue
			if land==2 and d>d0+8.0:_count(counts,"paddy");continue # beyond the embankment's foot stays open
			# The fields change over 11 m and more: one value per 4 m cell.
			var fkey:=Vector2i(floori(p.x/4.0),floori(p.z/4.0))
			var fld: Vector4
			if cache.has(fkey):fld=cache[fkey]
			else:
				fld=fields(fkey.x*4.0+2.0,fkey.y*4.0+2.0);cache[fkey]=fld
			# Drifts of height (11 m) and irregular gaps showing soil and litter (6.5 m, the
			# ground shader's verge_gap): one value per 4 m cell as well.
			var dg: Vector2
			if drift_cache.has(fkey):dg=drift_cache[fkey]
			else:
				var cx:=fkey.x*4.0+2.0;var cz:=fkey.y*4.0+2.0
				dg=Vector2(noise(cx,cz,11.0,61),gap_at(cx,cz));drift_cache[fkey]=dg
			# Density: thinner past the boundary, gaps where the ground is cleared.
			var keep:=(1.0-smoothstep(.60,.76,fld.z)*.92)*(1.0-dg.y*.7)
			if beyond and not gap:keep*=.9
			var dry:=fld.y
			var regional_dry:=0.0
			if not c.flora.is_empty():
				var w: Dictionary=Flora.at(c.flora,local.x,local.y)
				if float(w.forest)>.3:_count(counts,"forest");continue
				regional_dry=maxf(float(w.dry),float(w.tn))
				# The dry country keeps its own look (regional_flora.gd's grass and scrub).
				if regional_dry>.45:_count(counts,"dry_country");continue
				keep*=1.0-1.2*regional_dry
				dry=maxf(dry,regional_dry)
			if _prof:t0=_tick(counts,"us_fields_flora",t0)
			if _byte(ha,2)>keep:_count(counts,"thin");continue
			var hb:=hash_int(key,salt,102)
			var variant:=LOW if gap else _variant(row,d-d0,fld,dry,regional_dry,_byte(ha,3),_byte(hb,0))
			# Single tall stems standing out of the cess edge: a narrow card of seeding grass.
			var stem:=not gap and d-d0<1.2 and _byte(hb,0)>.45 and _byte(hb,0)<.6
			if stem:variant=RANK_YELLOW
			var size: Vector3=SIZE[variant]
			var width:=lerpf(size.x,size.y,_byte(hb,1))
			if beyond and not gap:width*=1.2
			if stem:width*=.45
			if variant!=LOW and fld.z>.5:width*=.8 # cleared: what is left is shorter
			# The card's inner end keeps outside the tracks' envelope (3.15 m from a track
			# centre): its half-width is the clearance radius.
			var radius:=width*.42
			# Off the trodden path (d0 is about 3.45 m from the outer track's centre).
			if _prof:t0=_tick(counts,"us_variant",t0)
			if d-d0<4.0 and d-d0+3.45-radius*.4<3.25+path_width(p.x,p.z):_count(counts,"path");continue
			if _prof:t0=_tick(counts,"us_path",t0)
			if not Details._track_clear(geo,p,radius):_count(counts,"track");continue
			if _prof:t0=_tick(counts,"us_track",t0)
			if not c.occupancy.clear(local,radius*.95):_count(counts,"occupied");continue
			if _prof:t0=_tick(counts,"us_occupancy",t0)
			if near_station and StationSites.contains(geo.station_sites,p.x,p.z,1.5):_count(counts,"station");continue
			var blocked:=false
			for b: Vector3 in busy:
				if Vector2(b.x,b.y).distance_squared_to(local)<(b.z+radius)*(b.z+radius):blocked=true;break
			if blocked:_count(counts,"pway");continue
			# The rendered ground (cached per 8 m cell). Water is off by the land-cover mask
			# (planting_site.gd's polygon tests cost most of the tile in the backwaters).
			var g: float=Details._h(c,local.x,local.y) if record else Support.surface_height(c,local)
			if _prof:t0=_tick(counts,"us_station_pway_height",t0)
			if not is_finite(g):_count(counts,"water");continue
			# Ankle to head high in drifts: the drift noise and the place's vigour.
			var tall:=size.z*lerpf(.55,1.4,dg.x*.65+fld.w*.35)*lerpf(.85,1.15,_byte(hb,2))
			if stem:tall*=2.0
			if dry>.6:tall*=.85
			tall=minf(tall,2.4/(width*.5)) # head-high at most
			# Turned about the line: one card across it, a little either way.
			var yaw:=atan2(-along.x,-along.z)+(_byte(hb,3)-.5)*.9
			var basis:=Basis(Vector3.UP,yaw).scaled(Vector3(width,width*tall,width))
			# On a bank the card's foot follows the lower side (no foot hanging in the air).
			if not record and not beyond:
				var across:=Vector2(right.x,right.z)*width*.4
				g=minf(g,minf(Support.surface_height(c,local+across),Support.surface_height(c,local-across))+.05)
			var at:=Vector3(local.x,g-.12,local.y)
			var cell:=Vector2i(floori(local.x/CELL),floori(local.y/CELL))
			if not by_cell.has(cell):by_cell[cell]=[]
			# Custom data: r the atlas cell, g a tint seed, b wetness, a dryness.
			by_cell[cell].append([Transform3D(basis,at),Color((variant+.5)/8.0,float((ha^(hb>>7))&1023)/1023.0,fld.x,clampf(dry,0,1))])
			covered[Vector2i(floori(local.x/4.0),floori(local.y/4.0))]=true
			counts.clumps+=1
			if _prof:_tick(counts,"us_bank_add",t0)

static func _count(counts: Dictionary,reason: String) -> void:
	counts[reason]=int(counts.get(reason,0))+1

## Which plant: the cess edge gets the low weeds; wet hollows taro, sedge and creeper;
## dry stretches yellowing and straw grass; elsewhere rank grass with weed bushes and
## creeper mounds among it.
static func _variant(row: int,offset: float,fld: Vector4,dry: float,regional_dry: float,h: float,h2: float) -> int:
	if regional_dry>.5:return DRY if h<.75 else LOW
	if offset<.8 and h2<.45:return LOW
	if fld.z>.62:return LOW if h<.45 else RANK
	if fld.x>.6:
		if h<.2:return TARO
		if h<.5:return SEDGE
		if h<.62:return CREEPER
		return RANK if h<.85 else RANK_YELLOW
	if dry>.62:
		if h<.45:return DRY
		if h<.9:return RANK_YELLOW
		return WEED
	# Mostly rank grass going to seed; bushes and creeper mounds only here and there.
	if h<.48:return RANK
	if h<.78:return RANK_YELLOW
	if h<.86:return WEED
	if h<.92:return CREEPER
	return SEDGE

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

## Creeper sheets (Mikania, ivy gourd) hanging over the railway's boundary walls and fences
## on the track side, and climbing some trunks and poles near the line: the creeper cell
## of the atlas hung upside down (dense along the top, a ragged hem below), a few cards each.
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
				if _byte(draw,0)>.5:continue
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
				var tall: float=(b.height if b.style<2 else 1.35)+.25
				var width:=lerpf(2.6,4.6,_byte(draw,1))
				# On the track side of the wall's face (0.2 m thick).
				var at: Vector3=Vector3(local.x,g-.05,local.y)-f.right*side*.16
				var basis:=Basis(f.along*width,Vector3.UP*(tall/.5),f.right*side*.08)
				_add(by_cell,at,basis,CREEPER,true,_byte(draw,2),.6,0.0)
				counts.drapes=int(counts.get("drapes",0))+1
	# Trunks and poles within 30 m of the line, one in three.
	if c.library==null:return
	for kind in ["coconut_palm","mango_tree","rain_tree","tree_small_02","utility_pole"]:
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
			var width:=lerpf(.8,1.15,_byte(draw,2))
			var basis:=Basis(Vector3.UP,_byte(draw,3)*TAU).scaled(Vector3(width,tall/.5,width))
			_add(by_cell,q+Vector3(0,-.05,0),basis,CREEPER,true,_byte(draw,2),.6,0.0)
			counts.climbers=int(counts.get("climbers",0))+1

static func _add(by_cell: Dictionary,at: Vector3,basis: Basis,variant: int,hanging: bool,seed: float,wet: float,dry: float) -> void:
	var cell:=Vector2i(floori(at.x/CELL),floori(at.z/CELL))
	if not by_cell.has(cell):by_cell[cell]=[]
	by_cell[cell].append([Transform3D(basis,at),Color((variant+.5)/8.0+(1.0 if hanging else 0.0),seed,wet,dry)])

static func _flush(c,by_cell: Dictionary,counts: Dictionary) -> void:
	var m:=mesh()
	for cell: Vector2i in by_cell:
		var items: Array=by_cell[cell]
		var origin:=Vector3(cell.x*CELL+CELL*.5,0,cell.y*CELL+CELL*.5)
		# The cell's own height: the instances' mean ground.
		var y:=0.0
		for item in items:y+=item[0].origin.y
		origin.y=y/items.size()
		var mm:=MultiMesh.new()
		mm.transform_format=MultiMesh.TRANSFORM_3D
		mm.use_custom_data=true
		mm.mesh=m
		mm.instance_count=items.size()
		for i in items.size():
			var t: Transform3D=items[i][0]
			t.origin-=origin
			mm.set_instance_transform(i,t)
			mm.set_instance_custom_data(i,items[i][1])
		var node:=MultiMeshInstance3D.new()
		node.name="Verge_%d_%d" % [cell.x,cell.y]
		node.set_meta("scenery_kind","verge_growth")
		node.multimesh=mm
		node.position=origin
		node.visibility_range_end=RANGE
		node.visibility_range_end_margin=RANGE_FADE
		node.visibility_range_fade_mode=GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		c.root.add_child(node)
		counts.cells+=1
