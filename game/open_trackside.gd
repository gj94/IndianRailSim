extends RefCounted
## What really stands beside the line, where open data has it (docs/open-trackside-data.md):
## mapped footprints with their sizes and headings instead of invented homesteads, and trees
## where the canopy is, as tall as it is. Built by tools/maps/open_trackside.py into
## data/scenery/open_trackside/ (rendering data: never in data/routes/kerala_coast, whose
## files seal the prepared day). A 512 m tile the data covers takes its houses and trees from
## here; every other tile is built as before. TRAIN_GAME_NO_OPEN_TRACKSIDE=1 leaves it out, and
## `enabled` can be turned over in play (the tiles built after it follow it).
const ROOT := "res://data/scenery/open_trackside/"
const Houses := preload("res://game/open_trackside_houses.gd")
const Occupancy := preload("res://game/geographic_scenery_occupancy.gd")
const StationSites := preload("res://game/coastal_station_sites.gd")
enum {HOUSE,ANNEXE,SHED,HALL,SHOP,BLOCK}
const REACH := 300.0     # houses are drawn to this far from the line
const MESH_RAIL := 42.0  # trees nearer the line than this are models; farther out billboards
const MESH_YARD := 18.0  # the same beside yard and depot roads, which no journey runs along
const PALM_CLEAR := 4.7  # a trunk with a crown stands this far beyond the track envelope at least

static var enabled := OS.get_environment("TRAIN_GAME_NO_OPEN_TRACKSIDE")!="1"
static var _index := {}    # Vector2i -> [file, offset, packed, raw, full]
static var _dropped := {}  # mapped (OSM) buildings the open data draws better
static var _ready := false
static var _lock := Mutex.new()

## Reads the indexes. Main thread, before the tile builders start (geographic_world.gd).
static func prepare() -> void:
	_lock.lock()
	if not _ready:
		var index:={};var dropped:={}
		for file in _packs():
			var text:=FileAccess.get_file_as_string(ROOT+file)
			var data=JSON.parse_string(text)
			if not data is Dictionary or int(data.get("version",0))!=1:push_warning("Open trackside data not read: "+file);continue
			var pack: String=ROOT+file.get_basename()+".bin"
			for key: String in data.tiles:
				var at: Array=data.tiles[key]
				index[Vector2i(key.get_slice("_",0).to_int(),key.get_slice("_",1).to_int())]=[pack,int(at[0]),int(at[1]),int(at[2]),int(at[3])==1]
			for id in data.dropped:dropped[str(id)]=true
		_index=index;_dropped=dropped;_ready=true
	_lock.unlock()

static func _packs() -> Array:
	var out:=[]
	for file in DirAccess.get_files_at(ROOT):
		if file.ends_with(".json"):out.append(file)
	return out

static func covers(key: Vector2i) -> bool:
	if not enabled:return false
	if not _ready:prepare()
	return _index.has(key)

## One tile's data ({} where there is none): {buildings, border, trees, share, tall, full}.
## `share` and `tall` are 64 x 64 cells of 8 m: canopy cover (0-255) and its mean height (x 0.2 m).
static func read(key: Vector2i) -> Dictionary:
	if not covers(key):return {}
	var at: Array=_index[key]
	var file:=FileAccess.open(at[0],FileAccess.READ)
	if file==null:return {}
	file.seek(at[1])
	var raw:=file.get_buffer(at[2]).decompress(at[3],FileAccess.COMPRESSION_DEFLATE)
	if raw.size()!=int(at[3]):push_warning("Open trackside tile damaged: "+str(key));return {}
	var mine:=raw.decode_u16(0);var border:=raw.decode_u16(2);var count:=raw.decode_u16(4)
	var o:=6
	var buildings:=[];var beside:=[]
	for i in mine+border:
		var b:={x=raw.decode_s16(o)/40.0,y=raw.decode_s16(o+2)/40.0,w=raw.decode_u16(o+4)*.01,d=raw.decode_u16(o+6)*.01,
			a=raw.decode_u16(o+8)/65535.0*PI,kind=raw[o+10],storeys=raw[o+11],front=raw[o+12],town=raw[o+13]/255.0}
		o+=14
		(buildings if i<mine else beside).append(b)
	var trees:=PackedFloat32Array();trees.resize(count*5)
	for i in count:
		var k:=i*5
		trees[k]=raw.decode_u16(o)/127.0;trees[k+1]=raw.decode_u16(o+2)/127.0
		trees[k+2]=raw[o+4]*.2;trees[k+3]=raw[o+5]*.05;trees[k+4]=raw[o+6]*.05
		o+=7
	return {buildings=buildings,border=beside,trees=trees,share=raw.slice(o,o+4096),tall=raw.slice(o+4096,o+8192),full=at[4]}

static func hash01(p: Vector2,salt: int) -> float:
	return float(posmod(hash(Vector3i(roundi(p.x*4.0),roundi(p.y*4.0),salt)),100000))/100000.0

## The mapped features without the outlines the open data replaces.
static func without_replaced(features: Array) -> Array:
	return features.filter(func(f):return f.kind!="building" or not _dropped.has(str(f.get("id",""))))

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
	c.root.set_meta("open_trackside",{houses=out.size(),refused=refused,trees=data.trees.size()/5})
	if OS.get_environment("TRAIN_GAME_OPEN_TRACKSIDE_DEBUG")=="1":
		print("OPEN tile %s houses %d refused %s trees %d" % [c.root.name,out.size(),refused,data.trees.size()/5])
	return out

static func _refused(c,b: Dictionary,ring: PackedVector2Array,origin: Vector2) -> String:
	var at:=Vector2(b.x,b.y)+origin
	var rail: Dictionary=c.geo.nearest_rail(at.x,at.y)
	if rail.distance>REACH:return "far"
	if rail.get("depot",false) and rail.distance<22.0:return "depot"
	if StationSites.intersect(c.geo.station_sites,ring,c.origin):return "station"
	if not c.mapped_rail_clearance.clear_polygon(ring,1.0):return "siding"
	if not c.mapped_road_clearance.clear_polygon(ring,.05):return "road"
	if c.geo.vegetation_clearance!=null:
		var absolute:=PackedVector2Array()
		for p in ring:absolute.append(p+origin)
		if not c.geo.vegetation_clearance.clear_polygon(absolute,2.4):return "track"
	var low:=INF;var high:=-INF
	for p in ring:
		var h: float=c._ground(p.x,p.y)
		if c.wet_samples.get(p,false):return "water"
		low=minf(low,h);high=maxf(high,h)
	if not is_finite(low) or high-low>3.2:return "slope"
	b.low=low;b.high=high
	return ""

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

## How tall and wide each model stands (m), and the billboard shown for it farther out
## (scenery_library.gd FAR_ALIASES draws one species' picture for several).
const MADE := {"coconut_palm":Vector2(14.77,0),"tf3_KL_LS_Coconut_Leaning_B":Vector2(11.67,0),"young_palm":Vector2(4.28,0),
	"land_areca_palm":Vector2(15.77,0),"rain_tree":Vector2(9.1,12.3),"mango_tree":Vector2(8.41,9.2),"tree_small_02":Vector2(4.55,4.3),"neem_tree":Vector2(9.33,10.3),"teak_tree":Vector2(14.58,6.75),
	"banana_clump":Vector2(4.66,0),"shrub":Vector2(1.76,0)}
const MADE_FAR := {"coconut_palm":14.77,"tf3_KL_LS_Coconut_Leaning_B":11.67,"young_palm":11.67,"land_areca_palm":15.77,"mango_tree":8.41,"banana_clump":4.66,"neem_tree":9.33,"teak_tree":14.58}

static func _sized(kind: String,h: float,width: float,low: float,high: float) -> Dictionary:
	return {kind=kind,scale=Vector3(width,clampf(h/float(MADE[kind].x),low,high),width)}

## Smooth noise 0..1 over about 30 m.
static func _patch(p: Vector2) -> float:
	var q:=p/30.0;var c:=q.floor();var f:=q-c
	f=f*f*(Vector2(3,3)-2.0*f)
	return lerpf(lerpf(hash01(c,19),hash01(c+Vector2(1,0),19),f.x),lerpf(hash01(c+Vector2(0,1),19),hash01(c+Vector2(1,1),19),f.x),f.y)

## Which tree a crown of this height and spread is. A coconut stands alone over its
## neighbours on a narrow crown; a wide, level top is a broadleaf (jackfruit, mango, rain
## tree). `beside`: near the line, where models stand and only the lighter ones are used;
## elsewhere only kinds that have a billboard of their own size.
static func species(h: float,radius: float,peak: float,p: Vector2,beside: bool) -> Dictionary:
	var roll:=hash01(p,11);var vary:=hash01(p,13)
	if h<4.6:
		# Banana, young palms, small fruit trees, and a garden shrub here and there.
		if roll<.26:return _sized("banana_clump",h,clampf(h/4.6,.6,1.05),.6,1.05)
		if roll<.44 and beside:return _sized("young_palm",h,clampf(h/4.28,.65,1.1),.65,1.1)
		if roll<.80:
			var small:="tree_small_02" if beside else "mango_tree"
			var tall:=h/float(MADE[small].x)
			return {kind=small,scale=Vector3(tall*lerpf(1.0,1.3,vary),tall,tall*lerpf(1.3,1.0,vary))}
		var s:=clampf(h/1.76,1.1,1.7)
		return {kind="shrub",scale=Vector3(s*lerpf(1.0,1.45,vary),s,s*lerpf(1.45,1.0,vary))}
	# `radius` reads wide where crowns touch (median 5.5 m), so it only leans the choice; whole
	# gardens are mostly palms or mostly fruit trees (30 m patches).
	var palm:=.64+(peak-1.4)*.09-(radius-5.5)*.10+(_patch(p)-.5)*.55
	if h>13.0:palm+=.22 if beside else .08
	if h<7.0:palm-=.12
	palm=clampf(palm,.12,.93)
	if roll<palm:
		if h>9.0 and roll<palm*.14:return _sized("land_areca_palm",h,lerpf(.9,1.1,vary),.6,1.2)
		var w:=lerpf(.88,1.08,vary)
		return _sized("tf3_KL_LS_Coconut_Leaning_B" if roll>palm*.70 else "coconut_palm",h,w,.4,1.5)
	# The scanned jackfruit is 345,000 triangles, and the leaves of the plain country's neem
	# and teak are single large cards: neither stands beside the line. No crown is drawn out
	# of its shape by more than a third.
	var wide:=clampf(minf(maxf(radius,2.6)*1.65,h*1.15),4.0,12.0)
	var kind:="mango_tree"
	var lot:=hash01(p,23)
	if beside:kind="tree_small_02" if h<8.0 and lot<.75 else "rain_tree"
	elif h>12.0 and lot<.22:kind="teak_tree"
	var up:=clampf(h/float(MADE[kind].x),.45,2.2)
	var over:=clampf(wide/float(MADE[kind].y),up/(1.6 if not beside else 1.35),up*1.35)
	return {kind=kind,scale=Vector3(over*lerpf(.93,1.07,vary),up,over*lerpf(1.07,.93,vary))}

static func plant(c,data: Dictionary) -> Dictionary:
	var counts:={models=0,billboards=0,low=0,refused=0}
	var origin:=Vector2(c.origin.x,c.origin.z)
	var trees: PackedFloat32Array=data.trees
	var Site:=preload("res://game/geographic_planting_site.gd")
	for k in range(0,trees.size(),5):
		var p:=Vector2(trees[k],trees[k+1])
		var h:=trees[k+2]
		var absolute:=p+origin
		var rail: Dictionary=c.geo.nearest_rail(absolute.x,absolute.y)
		var beside: bool=rail.distance<(MESH_YARD if rail.get("depot",false) else MESH_RAIL)
		var pick:=species(h,trees[k+3],trees[k+4],absolute,beside)
		var low: bool=h<4.6
		if beside and pick.kind=="rain_tree" and c.geo.vegetation_clearance!=null:
			# A wide crown keeps off the track; where it would hang over it a palm stands.
			if not c.geo.vegetation_clearance.clear(absolute,minf(4.9*float(pick.scale.x),6.0)):pick=_sized("coconut_palm",h,lerpf(.88,1.08,hash01(absolute,13)),.4,1.5)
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
		elif pick.kind=="shrub":
			# No billboard of its own: a model near enough to be seen, nothing beyond.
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
