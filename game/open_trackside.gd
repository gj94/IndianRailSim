extends RefCounted
## What really stands beside the line, where open data has it (docs/open-trackside-data.md):
## mapped footprints with their sizes and headings instead of invented homesteads, and trees
## where the canopy is, as tall as it is, of the kind that most likely stands there. Built by
## tools/maps/open_trackside.py into assets/open_trackside/ (rendering data: never in
## data/routes/kerala_coast, whose files seal the prepared day). A 512 m tile the data covers
## takes its houses and trees from here; every other tile is built as before.
## TRAIN_GAME_NO_OPEN_TRACKSIDE=1 leaves it out, and `enabled` can be turned over in play (the
## tiles built after it follow it).
##
## Only the index is read at start; a tile's own data is read by the builder thread that needs
## it and goes with the builder.
const ROOT := "res://assets/open_trackside/"
## The first stretch, Kollam to Kayamkulam, in the format before (no kinds of tree, no far houses).
## A tile ROOT has is taken from there.
const FIRST := "res://data/scenery/open_trackside/"
## The same beside the railway into Chennai (tools/maps/chennai_trackside.py), read only with its switch on; a tile it has is taken from there.
const CHENNAI := "res://assets/open_trackside_chennai/"
const Houses := preload("res://game/open_trackside_houses.gd")
const Occupancy := preload("res://game/geographic_scenery_occupancy.gd")
const Styles := preload("res://game/house_styles.gd")
const Towns := preload("res://game/kerala_towns.gd")
const StationSites := preload("res://game/coastal_station_sites.gd")
const Gates := preload("res://game/geographic_level_crossings.gd")
enum {HOUSE,ANNEXE,SHED,HALL,SHOP,BLOCK}
## The kinds of tree the data names (tools/maps/open_trackside_trees.py NAMES).
enum {ANY,COCONUT,ARECA,PALMYRA,BANANA,JACKFRUIT,MANGO,RUBBER,TEAK,NEEM,THORN,RAIN_TREE,TAMARIND,CASUARINA,BAMBOO,GARDEN,SHRUB,FOREST,BANYAN,MANGROVE,CASHEW}
## The setting of a 32 m cell, for the tiles without single trees.
enum {GARDENS,RUBBER_STAND,TEAK_STAND,WOODS,DRY_WOODS,DRY_COUNTRY,COCONUT_FARM}
const TREE := 6          # numbers a tree has in `trees`: x, z, height, crown radius, how far it stands out, kind
const REACH := 300.0     # houses are drawn whole to this far from the line, beyond as far houses
const MESH_RAIL := 42.0  # trees nearer the line than this are models; farther out billboards
const MESH_PALM := 80.0  # coconut palms, whose billboards look like blobs nearer than this (costs under 0.1 ms)
const MESH_YARD := 18.0  # the same beside yard and depot roads, which no journey runs along
const GATE_CLEAR := 1.0  # a house nearer than this to the road that leads up to a level crossing is left out
const PALM_CLEAR := 4.7  # a trunk with a crown stands this far beyond the track envelope at least

static var enabled := OS.get_environment("TRAIN_GAME_NO_OPEN_TRACKSIDE")!="1"
## Held ready, off: trees that stand behind this many others, seen square from the line, are billboards though near it (0 = none).
static var behind := OS.get_environment("TRAIN_GAME_TREES_BEHIND").to_int()
static var _version := 3  # of ROOT: in 2 a far house had no storeys of its own beyond eight
static var _index := {}    # "x_z" -> [pack number, offset, packed, raw, full]
static var _packs: Array = []
static var _first := {}    # the same of FIRST
static var _first_packs: Array = []
static var _first_dropped := {} # mapped (OSM) buildings FIRST draws better (ROOT's tiles name their own)
static var _ready := false
static var _lock := Mutex.new()

## Reads the indexes. Main thread, before the tile builders start (geographic_world.gd).
static func prepare() -> void:
	_lock.lock()
	if not _ready:
		var data=JSON.parse_string(FileAccess.get_file_as_string(ROOT+"index.json")) if FileAccess.file_exists(ROOT+"index.json") else null
		if data is Dictionary and int(data.get("version",0)) in [2,3]:
			_index=data.tiles;_packs=data.packs.map(func(pack):return ROOT+str(pack));_version=int(data.version)
		if preload("res://game/scenery_tables.gd").on() and FileAccess.file_exists(CHENNAI+"index.json"):
			var more: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(CHENNAI+"index.json"))
			if int(more.version)==_version:
				for key: String in more.tiles:
					var at: Array=more.tiles[key];at[0]=int(at[0])+_packs.size();_index[key]=at
				_packs.append_array(more.packs.map(func(pack):return CHENNAI+str(pack)))
			else:push_warning("Open trackside data of another version not read: "+CHENNAI)
		var first:={};var dropped:={};var packs:=[]
		for file in DirAccess.get_files_at(FIRST):
			if not file.ends_with(".json"):continue
			var old=JSON.parse_string(FileAccess.get_file_as_string(FIRST+file))
			if not old is Dictionary or int(old.get("version",0))!=1:push_warning("Open trackside data not read: "+file);continue
			var used:=false
			for key: String in old.tiles:
				if _index.has(key):continue
				var at: Array=old.tiles[key]
				first[key]=[packs.size(),at[0],at[1],at[2],at[3]];used=true
			if not used:continue
			packs.append(file.get_basename())
			for id in old.dropped:dropped[str(id)]=true
		_first=first;_first_packs=packs;_first_dropped=dropped;_ready=true
	_lock.unlock()

static func covers(key: Vector2i) -> bool:
	if not enabled:return false
	if not _ready:prepare()
	var name:="%d_%d" % [key.x,key.y]
	return _index.has(name) or _first.has(name)

## The tiles with houses and trees of their own (for tests and tools).
static func full_tiles() -> Array:
	if not _ready:prepare()
	var out:=[]
	for index: Dictionary in [_index,_first]:
		for name: String in index:
			if int(index[name][4])==1:out.append(Vector2i(name.get_slice("_",0).to_int(),name.get_slice("_",1).to_int()))
	out.sort()
	return out

## One tile's data ({} where there is none):
##   buildings, border   houses; the next tiles' houses close to the seam
##   trees               TREE numbers each
##   far                 PackedByteArray of the houses beyond REACH, by column (far_houses()), far_count of them
##   dropped             ids of the mapped buildings the data draws better
##   share, tall         64 x 64 cells of 8 m: canopy cover (0-255) and its mean height (x 0.2 m)
##   setting, palms      16 x 16 cells of 32 m: what kind of land, and the coconut palms' share (0-255)
##   full, kinds         whether houses and trees are in it; whether its trees have kinds
static func read(key: Vector2i) -> Dictionary:
	if not covers(key):return {}
	var name:="%d_%d" % [key.x,key.y]
	var named:=_index.has(name)
	var at: Array=_index[name] if named else _first[name]
	var file:=FileAccess.open((_packs[int(at[0])] if named else FIRST+_first_packs[int(at[0])])+".bin",FileAccess.READ)
	if file==null:return {}
	file.seek(int(at[1]))
	var raw:=file.get_buffer(int(at[2])).decompress(int(at[3]),FileAccess.COMPRESSION_DEFLATE)
	if raw.size()!=int(at[3]):push_warning("Open trackside tile damaged: "+str(key));return {}
	return _decode(raw,int(at[4])==1) if named else _decode_first(raw,int(at[4])==1)

static func _decode(raw: PackedByteArray,full: bool) -> Dictionary:
	var mine:=raw.decode_u16(0);var border:=raw.decode_u16(2);var count:=raw.decode_u16(4);var far:=raw.decode_u16(6);var gone:=raw.decode_u16(8)
	var o:=10
	var buildings:=[];var beside:=[]
	for i in mine+border:
		var sides:=raw[o+12]
		(buildings if i<mine else beside).append({x=raw.decode_s16(o)/40.0,y=raw.decode_s16(o+2)/40.0,w=raw.decode_u16(o+4)*.01,d=raw.decode_u16(o+6)*.01,
			a=raw.decode_u16(o+8)/65536.0*PI,kind=raw[o+10],storeys=raw[o+11],front=sides&3,party=(sides>>2)&15,road=sides>>6,town=raw[o+13]/255.0,
			height=raw[o+14]*.25,use=raw[o+15],part=raw[o+16],region=raw[o+17],group=raw.decode_u16(o+18)})
		o+=22
	var trees:=PackedFloat32Array();trees.resize(count*TREE)
	for i in count:
		var k:=i*TREE
		trees[k]=raw.decode_u16(o+i*2)/127.0;trees[k+1]=raw.decode_u16(o+(count+i)*2)/127.0
		trees[k+2]=raw[o+count*4+i]*.2;trees[k+3]=raw[o+count*5+i]*.05;trees[k+4]=raw[o+count*6+i]*.05;trees[k+5]=raw[o+count*7+i]
	o+=count*8
	var bytes:=9 if _version>2 else 8
	var away:=raw.slice(o,o+far*bytes);o+=far*bytes
	if _version<3: # storeys stood in the low bits of the kind
		for i in far:away.append((raw[o-far+i]&7)+1)
	var dropped:={}
	for i in gone:
		dropped[char(raw[o])+str(raw.decode_u64(o+1))]=true;o+=9
	return {buildings=buildings,border=beside,trees=trees,far=away,far_count=far,dropped=dropped,share=raw.slice(o,o+4096),tall=raw.slice(o+4096,o+8192),
		setting=raw.slice(o+8192,o+8448),palms=raw.slice(o+8448,o+8704),full=full,kinds=true}

static func _decode_first(raw: PackedByteArray,full: bool) -> Dictionary:
	var mine:=raw.decode_u16(0);var border:=raw.decode_u16(2);var count:=raw.decode_u16(4)
	var o:=6
	var buildings:=[];var beside:=[]
	for i in mine+border:
		(buildings if i<mine else beside).append({x=raw.decode_s16(o)/40.0,y=raw.decode_s16(o+2)/40.0,w=raw.decode_u16(o+4)*.01,d=raw.decode_u16(o+6)*.01,
			a=raw.decode_u16(o+8)/65535.0*PI,kind=raw[o+10],storeys=raw[o+11],front=raw[o+12],town=raw[o+13]/255.0,
			party=0,road=0,height=0.0,use=0,part=0,region=0,group=0})
		o+=14
	var trees:=PackedFloat32Array();trees.resize(count*TREE)
	for i in count:
		var k:=i*TREE
		trees[k]=raw.decode_u16(o)/127.0;trees[k+1]=raw.decode_u16(o+2)/127.0
		trees[k+2]=raw[o+4]*.2;trees[k+3]=raw[o+5]*.05;trees[k+4]=raw[o+6]*.05
		o+=7
	return {buildings=buildings,border=beside,trees=trees,far=PackedByteArray(),far_count=0,dropped=_first_dropped,share=raw.slice(o,o+4096),tall=raw.slice(o+4096,o+8192),
		setting=PackedByteArray(),palms=PackedByteArray(),full=full,kinds=false}

static func hash01(p: Vector2,salt: int) -> float:
	return float(posmod(hash(Vector3i(roundi(p.x*4.0),roundi(p.y*4.0),salt)),100000))/100000.0

## The mapped features without the outlines the open data replaces.
static func without_replaced(features: Array,data: Dictionary) -> Array:
	return features.filter(func(f):return f.kind!="building" or not data.dropped.has(str(f.get("id",""))))

static func outline(b: Dictionary) -> PackedVector2Array:
	var u:=Vector2(cos(b.a),sin(b.a));var v:=Vector2(-u.y,u.x)
	var c:=Vector2(b.x,b.y)
	return PackedVector2Array([c-u*b.w*.5-v*b.d*.5,c+u*b.w*.5-v*b.d*.5,c+u*b.w*.5+v*b.d*.5,c-u*b.w*.5+v*b.d*.5])

## The way the front faces (towards the road, or away from the line).
static func facing(b: Dictionary) -> Vector2:
	return Vector2(cos(b.a+b.front*PI*.5),sin(b.a+b.front*PI*.5))

## The tile's buildings as scenery features. What only the built railway knows is tested here:
## platforms and yard roads, signals, station sites, sidings, and ground too steep to build on.
static func features(c,data: Dictionary) -> Array:
	var out:=[]
	var origin:=Vector2(c.origin.x,c.origin.z)
	var refused:={}
	for b: Dictionary in data.buildings:
		var ring:=outline(b)
		var why:=_refused(c,b,ring,origin)
		if not why.is_empty():refused[why]=int(refused.get(why,0))+1;continue
		var closed:=[]
		for p in ring:closed.append([p.x,p.y])
		closed.append([ring[0].x,ring[0].y])
		var id:="open_%d_%d" % [roundi(b.x+origin.x),roundi(b.y+origin.y)]
		out.append({kind="building",id=id,geometry={type="Polygon",coordinates=[closed]},open=b,ring=ring,
			tags={"building":["house","house","shed","industrial","commercial","yes"][b.kind],"building:levels":str(b.storeys),"source":"open_buildings"}})
	# Next door's houses near the seam: their ground is taken here too.
	for b: Dictionary in data.border:c.occupancy.add_polygon(outline(b),.6,"open_border")
	c.root.set_meta("open_trackside",{houses=out.size(),refused=refused,trees=data.trees.size()/TREE})
	if OS.get_environment("TRAIN_GAME_OPEN_TRACKSIDE_DEBUG")=="1":
		print("OPEN tile %s houses %d refused %s trees %d" % [c.root.name,out.size(),refused,data.trees.size()/TREE])
	return out

static func _refused(c,b: Dictionary,ring: PackedVector2Array,origin: Vector2) -> String:
	var at:=Vector2(b.x,b.y)+origin
	var rail: Dictionary=c.geo.nearest_rail(at.x,at.y)
	if rail.distance>REACH:return "far"
	if rail.get("depot",false) and rail.distance<22.0:return "depot"
	if StationSites.intersect(c.geo.station_sites,ring,c.origin):return "station"
	if not c.mapped_rail_clearance.clear_polygon(ring,1.0):return "siding"
	if not c.mapped_road_clearance.clear_polygon(ring,.05):return "road"
	var there:=PackedVector2Array()
	for p in ring:there.append(p+origin)
	if Gates.by_gate_road(there,GATE_CLEAR):return "gate"
	if c.geo.vegetation_clearance!=null:
		if not preload("res://game/platform_back.gd").leaves(c.geo.vegetation_clearance,there,2.4):return "track"
	var low:=INF;var high:=-INF
	for p in ring:
		var h: float=c._ground(p.x,p.y)
		if c.wet_samples.get(p,false):return "water"
		low=minf(low,h);high=maxf(high,h)
	if not is_finite(low) or high-low>3.2:return "slope"
	b.low=low;b.high=high
	return ""

# --- houses far from the line -----------------------------------------------------------

## The houses beyond REACH, in the tile's own architecture mesh: a box with its windows and its roof each, in
## the colours the same house would have beside the line (house_styles.gd distant(), 10 to 28 triangles).
static func far_houses(c,data: Dictionary) -> int:
	var raw: PackedByteArray=data.far
	var n:=int(data.far_count)
	var drawn:=0
	var towns: Array=Towns._towns(c)
	var built:=n*80.0/262144.0*1.3 # how built up the tile is, as the builder's `town` counts it
	for i in n:
		var p:=Vector2(raw.decode_u16(i*2)/127.0,raw.decode_u16((n+i)*2)/127.0)
		var absolute:=p+Vector2(c.origin.x,c.origin.z)
		var w:=raw[n*4+i]*.4;var d:=raw[n*5+i]*.4;var a:=raw[n*6+i]/256.0*PI;var what:=raw[n*7+i]
		var y: float=c._ground(p.x,p.y)
		if not is_finite(y) or c.wet_samples.get(p,false):continue
		if c.geo.rail_distance(absolute.x,absolute.y)<60.0+maxf(w,d)*.5:continue # a yard's or a depot's own ground
		var u:=Vector2(cos(a),sin(a));var out:=Vector2(-u.y,u.x)
		if hash01(absolute,73)<.5:u=-u;out=-out
		var town:=clampf(maxf(Towns.core(towns,absolute).x,built),0.0,1.0)
		Styles.distant(c.batch,p,u,out,{w=w,d=d,storeys=int(raw[n*8+i]),low=y-1.0,high=y,at=absolute,town=town,tamil=(what>>6)==3,village=(what>>6)==3 and town<.2},((what>>3)&7) in [HALL,SHED])
		drawn+=1
	return drawn

# --- the canopy's share and height at a point -----------------------------------------

static func share_at(data: Dictionary,x: float,z: float) -> float:
	return data.share[clampi(floori(z/8.0),0,63)*64+clampi(floori(x/8.0),0,63)]/255.0
static func tall_at(data: Dictionary,x: float,z: float) -> float:
	return data.tall[clampi(floori(z/8.0),0,63)*64+clampi(floori(x/8.0),0,63)]*.2
## Mean cover over the cells within about 16 m.
static func cover_near(data: Dictionary,x: float,z: float) -> float:
	var cx:=clampi(floori(x/8.0),0,63);var cz:=clampi(floori(z/8.0),0,63)
	var sum:=0.0;var n:=0
	for dz in range(maxi(cz-2,0),mini(cz+2,63)+1):
		for dx in range(maxi(cx-2,0),mini(cx+2,63)+1):sum+=data.share[dz*64+dx];n+=1
	return sum/(n*255.0)

# --- trees -------------------------------------------------------------------------

const Trees := preload("res://game/tree_models.gd")
## What a scale of 1 of canopy_tree()'s billboards stands for (m).
const MADE_FAR := {"coconut_palm":14.77,"tf3_KL_LS_Coconut_Leaning_B":11.67,"young_palm":11.67,"land_areca_palm":15.77,"mango_tree":8.41,"banana_clump":4.66,"neem_tree":9.33,"teak_tree":14.58}

## Smooth noise 0..1 over about 30 m.
static func _patch(p: Vector2) -> float:
	var q:=p/30.0;var c:=q.floor();var f:=q-c
	f=f*f*(Vector2(3,3)-2.0*f)
	return lerpf(lerpf(hash01(c,19),hash01(c+Vector2(1,0),19),f.x),lerpf(hash01(c+Vector2(0,1),19),hash01(c+Vector2(1,1),19),f.x),f.y)

## The kind of a tree the data gives no kind for (the first stretch's files): a coconut stands alone over its
## neighbours on a narrow crown; a wide, level top is a broadleaf.
static func species(h: float,radius: float,peak: float,p: Vector2) -> int:
	var roll:=hash01(p,11);var lot:=hash01(p,23)
	if h<4.6:return BANANA if roll<.26 else (COCONUT if roll<.44 else (GARDEN if roll<.80 else SHRUB))
	# `radius` reads wide where crowns touch (median 5.5 m), so it only leans the choice; whole
	# gardens are mostly palms or mostly fruit trees (30 m patches).
	var palm:=.64+(peak-1.4)*.09-(radius-5.5)*.10+(_patch(p)-.5)*.55
	if h>13.0:palm+=.15
	if h<7.0:palm-=.12
	palm=clampf(palm,.12,.93)
	if roll<palm:return ARECA if h>9.0 and roll<palm*.14 else COCONUT
	return TEAK if h>12.0 and lot<.22 else (JACKFRUIT if lot<.6 else MANGO)

## The models of each kind (game/tree_models.gd has their sizes); among several the one nearest the measured shape
## is the likeliest. A coconut is asked for by height alone, tree_models.gd choose() takes the young or old one.
const KINDS := {COCONUT:["coconut_palm","coconut_palm","tf3_KL_LS_Coconut_Leaning_B"],
	ARECA:["tree_Areca_A"],PALMYRA:["tree_Palmyra_A"],BANANA:["tree_Banana_A","tree_Banana_B"],
	JACKFRUIT:["tree_Jackfruit_A"],MANGO:["tree_Mango_A","tree_Mango_B"],RUBBER:["tree_Rubber_A","tree_Rubber_B"],TEAK:["tree_Teak_A"],
	NEEM:["tree_Neem_A","tree_Neem_B"],THORN:["tree_Thorn_A","tree_Thorn_B"],RAIN_TREE:["tree_Rain_A"],TAMARIND:["tree_Tamarind_A"],
	CASUARINA:["tree_Casuarina_A"],BAMBOO:["tree_Bamboo_A"],GARDEN:["tree_Garden_A","tree_Garden_B"],SHRUB:["tree_Bush_A","tree_Bush_B","tree_Bush_C"],
	FOREST:["tree_Forest_A"],BANYAN:["tree_Banyan_A"],MANGROVE:["tree_Garden_A","tree_Garden_B"],CASHEW:["tree_Cashew_A"]}
## A model is drawn at .7 to 1.4 of its size; where that is not the measured height another kind stands. What is
## planted young or keeps a full crown on a short stem may be smaller.
const LEAST := {GARDEN:.6,MANGROVE:.6,THORN:.58,BANANA:.5,RUBBER:.35,TEAK:.35,CASUARINA:.35,ARECA:.4,PALMYRA:.35,BAMBOO:.45}
const SMALLER := {ARECA:BANANA,PALMYRA:THORN,RUBBER:GARDEN,TEAK:GARDEN,CASUARINA:GARDEN,BAMBOO:GARDEN,MANGO:GARDEN,JACKFRUIT:MANGO,RAIN_TREE:MANGO,TAMARIND:MANGO,FOREST:MANGO,BANYAN:MANGO,CASHEW:GARDEN,GARDEN:SHRUB,MANGROVE:SHRUB,NEEM:THORN,THORN:SHRUB}
const TALLER := {SHRUB:GARDEN,GARDEN:MANGO,MANGROVE:MANGO,THORN:NEEM,CASHEW:MANGO,BANANA:GARDEN,MANGO:FOREST,JACKFRUIT:FOREST,NEEM:FOREST,TAMARIND:FOREST,RAIN_TREE:FOREST,BANYAN:FOREST}
## With TRAIN_GAME_OLD_TREES=1 the models before these stand for the kinds.
const OLD := {ARECA:"land_areca_palm",PALMYRA:"palmyra_palm",BANANA:"banana_clump",RUBBER:"land_rubber_tree",TEAK:"teak_tree",NEEM:"neem_tree",THORN:"thorn_scrub",
	CASUARINA:"land_rubber_tree",BAMBOO:"bamboo_clump",GARDEN:"tree_small_02",SHRUB:"shrub",MANGROVE:"tree_small_02",CASHEW:"tree_small_02"}

## The kind that can stand `h` metres tall in place of `kind`: itself if it can.
static func standing(kind: int,h: float) -> int:
	for turn in 4:
		var low:=INF;var high:=0.0
		for name: String in KINDS[kind]:
			var made: float=Trees.MODELS[name].height
			low=minf(low,made*LEAST.get(kind,.7));high=maxf(high,made*1.4)
		if h<low and SMALLER.has(kind):kind=SMALLER[kind]
		elif h>high and TALLER.has(kind):kind=TALLER[kind]
		else:break
	return kind

## What stands for a tree of a named kind: {kind, scale, width (m)}. The height is the measured one, the crown
## follows the mapped spread, and no model is drawn out of its shape by more than a third.
static func model_for(kind: int,h: float,radius: float,p: Vector2) -> Dictionary:
	var vary:=hash01(p,13);var lot:=hash01(p,23)
	if kind==COCONUT:
		var palm: String=KINDS[kind][mini(int(lot*3.0),2)]
		var w:=lerpf(.88,1.08,vary)
		return {kind=palm,scale=Vector3(w,h/float(Trees.ASKED[palm]),w),width=0.0}
	var wide:=clampf(minf(maxf(radius,1.0)*1.65,h*1.3),1.8,18.0)
	var name:="";var size:=Vector2.ONE;var least:=.35
	if Trees.off:
		name=OLD.get(kind,"mango_tree" if h>6.5 else "tree_small_02");size=Trees.BROAD[name].size
	else:
		kind=standing(kind,h);least=LEAST.get(kind,.7)
		var best:=INF;var k:=0
		for n: String in KINDS[kind]:
			var made:=Vector2(Trees.MODELS[n].get("height",1.0),Trees.MODELS[n].get("width",0.0)*.9) # leaves stand out over what reads as the crown
			var off:=absf(log(h/made.x))+(.7*absf(log(wide/made.y)) if made.y>0.0 else 0.0)+.6*hash01(p,41+k)
			if h/made.x<minf(least,.6) or h/made.x>1.6:off+=10.0 # it cannot be drawn that small or tall: another of the kind can
			if off<best:best=off;name=n;size=made
			k+=1
	var up:=clampf(h/size.x,minf(least,.6),1.6)
	if size.y<=0.0 or kind in [PALMYRA,BANANA]: # a tall one is no wider
		var w:=clampf(up,.72,1.12)*lerpf(.92,1.08,vary)
		return {kind=name,scale=Vector3(w,up,w),width=0.0}
	var over:=clampf(wide/size.y,up*.74,minf(up*1.35,1.6))
	return {kind=name,scale=Vector3(over*lerpf(.93,1.07,vary),up,over*lerpf(1.07,.93,vary)),width=over*size.y}

## The billboard of a tile without single trees: the kind follows its 32 m cell, the height the 8 m one.
static func canopy(data: Dictionary,x: float,z: float,absolute: Vector2) -> Dictionary:
	var cell:=clampi(floori(z/32.0),0,15)*16+clampi(floori(x/32.0),0,15)
	var h:=clampf(tall_at(data,x,z)*lerpf(.85,1.3,hash01(absolute,31)),2.6,30.0)
	var roll:=hash01(absolute,11);var lot:=hash01(absolute,37)
	var kind:=MANGO
	match int(data.setting[cell]):
		RUBBER_STAND:kind=RUBBER
		TEAK_STAND:kind=TEAK
		WOODS:kind=TEAK if roll<.34 else (BAMBOO if roll>.88 else FOREST)
		DRY_WOODS:kind=THORN if h<7.0 or roll<.4 else NEEM
		COCONUT_FARM:kind=COCONUT if roll<.92 else NEEM
		_:
			var dry:=int(data.setting[cell])==DRY_COUNTRY
			if h>4.6 and roll<data.palms[cell]/255.0:kind=COCONUT if lot>.12 or dry else ARECA
			elif dry:kind=THORN if h<6.0 or lot<.3 else (PALMYRA if lot>.88 and h>8.0 else NEEM)
			elif h<5.0:kind=BANANA if lot<.4 else GARDEN
	return model_for(kind,h,h*.38,absolute)

## The trees near the line that stand behind `behind` others at least three quarters their height: {place in `trees`: true}.
static func _hidden(c,trees: PackedFloat32Array,origin: Vector2) -> Dictionary:
	var rows:={} # 4 m of the line -> [distance, along, height, crown radius, x, z]
	var asked:=[]
	for k in range(0,trees.size(),TREE):
		var rail: Dictionary=c.geo.nearest_rail(trees[k]+origin.x,trees[k+1]+origin.y)
		if rail.distance>=MESH_PALM or rail.get("depot",false):continue
		var row:=[rail.distance,rail.s,trees[k+2],trees[k+3],trees[k],trees[k+1],k]
		var bin:=floori(rail.s/4.0)
		if not rows.has(bin):rows[bin]=[]
		rows[bin].append(row)
		if rail.distance>15.0:asked.append(row)
	var out:={}
	for t: Array in asked:
		var before:=0
		var bin:=floori(t[1]/4.0)
		for b in range(bin-1,bin+2):
			for q: Array in rows.get(b,[]):
				if q[0]>t[0]-1.5 or q[2]<t[2]*.75 or absf(q[1]-t[1])>q[3]*.8:continue
				if Vector2(q[4]-t[4],q[5]-t[5]).length()<t[0]-q[0]+2.0:before+=1 # the same side of the line
		if before>=behind:out[t[6]]=true
	return out

static func plant(c,data: Dictionary) -> Dictionary:
	var counts:={models=0,billboards=0,low=0,refused=0}
	var origin:=Vector2(c.origin.x,c.origin.z)
	var trees: PackedFloat32Array=data.trees
	var Site:=preload("res://game/geographic_planting_site.gd")
	var hidden:=_hidden(c,trees,origin) if behind>0 else {}
	for k in range(0,trees.size(),TREE):
		var p:=Vector2(trees[k],trees[k+1])
		var h:=trees[k+2]
		var absolute:=p+origin
		var rail: Dictionary=c.geo.nearest_rail(absolute.x,absolute.y)
		var beside: bool=rail.distance<(MESH_YARD if rail.get("depot",false) else MESH_RAIL)
		var named:=int(trees[k+5])
		if named==COCONUT and not rail.get("depot",false) and rail.distance<MESH_PALM:beside=true
		if named==ANY:named=species(h,trees[k+3],trees[k+4],absolute)
		var pick:=model_for(named,h,trees[k+3],absolute)
		if hidden.has(k):beside=false;counts.behind=counts.get("behind",0)+1
		var low: bool=h<4.6
		if beside and not low and pick.width>0.0 and c.geo.vegetation_clearance!=null:
			# A wide crown keeps off the track; where it would hang over it a palm stands (in the dry country a thorn).
			if not c.geo.vegetation_clearance.clear(absolute,minf(.42*pick.width,6.0)):
				var dry: bool=named in [NEEM,TAMARIND,THORN,PALMYRA]
				pick=model_for(THORN if dry else COCONUT,minf(h,5.5) if dry else h,trees[k+3],absolute)
		if StationSites.contains(c.geo.station_sites,absolute.x,absolute.y,1.5 if low else 3.0):counts.refused+=1;continue
		if beside:
			if c._near_mapped_rail(p,3.4 if low else 5.5):counts.refused+=1;continue
			if c.geo.vegetation_clearance!=null and not c.geo.vegetation_clearance.clear(absolute,2.0 if low else PALM_CLEAR):counts.refused+=1;continue
		if not c.occupancy.clear(p,.2):counts.refused+=1;continue
		var y: float=Site.height(c,p,.3)
		if not is_finite(y):counts.refused+=1;continue
		var at:=Vector3(p.x,y,p.y);var turn:=hash01(absolute,17)*TAU
		if beside:
			c.library.place(pick.kind,at,turn,pick.scale)
			counts.models+=1
			c.occupancy.add_road(p,p,.35 if not low else .9)
		elif Trees.off and pick.kind=="shrub": # that one has no billboard
			if rail.distance<130.0:c.library.place("shrub",at,turn,pick.scale);counts.low+=1
		else:
			c.library.place_far(pick.kind,at,turn,pick.scale)
			counts.billboards+=1
			c.occupancy.add_road(p,p,.3)
	c.root.set_meta("open_trees",counts)
	return counts

## A canopy billboard's scale from the mapped height of its 8 m cell (landscape tiles, which
## have the cover grid only): the height of `pick` as canopy_tree() chose it is replaced.
static func fit_height(pick: Dictionary,h: float,roll: float) -> void:
	pick.scale.y=clampf(clampf(h*lerpf(.9,1.3,roll),2.6,26.0)/float(MADE_FAR.get(pick.kind,10.0)),.45,2.2)
