extends RefCounted
## Where taro, ferns and screwpine grow (docs/trees.md "Plants of damp ground"): taro in dense strips along ditches,
## ponds and in wet hollows, ferns in shade, on banks and beside water, screwpine by water and in the low coast country.
## Hardly any of them in the dry country. They stand in groups of different size, never on the ballast, the path beside
## it, a road or a yard. Called by the tile builders (threads): nothing here outlives the tile but its own numbers.
const Verge := preload("res://game/verge_growth.gd")
const Sites := preload("res://game/coastal_station_sites.gd")
const Planting := preload("res://game/geographic_planting_site.gd")
const Open := preload("res://game/open_trackside.gd")
const TARO := "tf3_KL_LS_Colocasia_Clump"
const FERN := "tf3_KL_LS_Fern_Clump"
const SCREWPINE := "tf3_KL_LS_Pandanus_Clump"
const KINDS := [TARO,FERN,SCREWPINE]
const RAIL := 7.4            # metres from a track's centre to a plant's: past the path (verge_growth.gd path_width)
const BANK_REACH := 120.0    # from the railway, along ditches and ponds
const MOST := 520            # plants a tile, of all three
const CELL := 32.0
## TRAIN_GAME_DAMP=0: the plants spread evenly as before, for comparing.
static var OFF := OS.get_environment("TRAIN_GAME_DAMP")=="0"

static func _h(p: Vector2,salt: int) -> float:
	return fposmod(sin(floorf(p.x*4.0)*12.9898+floorf(p.y*4.0)*78.233+salt*37.719)*43758.5453,1.0)

## The tile's waters: the edges of ponds and backwaters and the lines of ditches, drains, canals and streams, each
## [a, b, half its width, the feature's name], in cells of 32 m.
static func waters(c) -> Dictionary:
	if c.has_meta("damp_waters"):return c.get_meta("damp_waters")
	var cells:={};var list:=[]
	var tile:=Rect2(-16,-16,544,544)
	for feature: Dictionary in c.tile_features:
		if feature.kind=="stream":
			if str(feature.tags.get("waterway","")) not in ["river","stream","canal","drain","ditch"]:continue
			if feature.tags.get("tunnel","no")!="no" or feature.tags.get("covered","no")=="yes":continue
			var half:=4.0 if feature.tags.get("waterway")=="river" else 1.2 # (geographic_stream_surface.gd)
			for line in c._lines(feature.geometry):_edges(list,line,half,str(feature.get("id","")),tile)
		elif feature.kind=="water":
			var polys: Array=feature.geometry.coordinates if feature.geometry.type=="MultiPolygon" else [feature.geometry.coordinates]
			for poly in polys:
				for ring in poly:_edges(list,ring,0.0,str(feature.get("id","")),tile)
	for item in list:
		var box:=Rect2(item[0],Vector2.ZERO).expand(item[1])
		for x in range(floori(box.position.x/CELL),floori(box.end.x/CELL)+1):
			for z in range(floori(box.position.y/CELL),floori(box.end.y/CELL)+1):
				var key:=Vector2i(x,z)
				if not cells.has(key):cells[key]=[]
				cells[key].append(item)
	var made:={cells=cells,list=list,planted=0}
	c.set_meta("damp_waters",made)
	return made

static func _edges(list: Array,line: Array,half: float,name: String,tile: Rect2) -> void:
	for i in range(1,line.size()):
		var a:=Vector2(line[i-1][0],line[i-1][1]);var b:=Vector2(line[i][0],line[i][1])
		if a.distance_squared_to(b)<.04 or not tile.intersects(Rect2(a,Vector2.ZERO).expand(b).grow(.1)):continue
		list.append([a,b,half,name])

## Metres to the nearest water's edge (INF beyond about 32 m), and the way that edge runs.
static func water_near(c,p: Vector2) -> Dictionary:
	var best:=INF;var way:=Vector2.ZERO;var name:=""
	var cells: Dictionary=waters(c).cells;var home:=Vector2i(floori(p.x/CELL),floori(p.y/CELL))
	for x in range(home.x-1,home.x+2):
		for z in range(home.y-1,home.y+2):
			for item in cells.get(Vector2i(x,z),[]):
				var d:=maxf(p.distance_to(Geometry2D.get_closest_point_to_segment(p,item[0],item[1]))-float(item[2]),0.0)
				if d<best:best=d;way=(item[1]-item[0]).normalized();name=item[3]
	return {distance=best,way=way,name=name}

## How well each kind likes a place, 0..1: {TARO, FERN, SCREWPINE}. `height`: metres above the sea.
static func liking(water: float,wet: float,shade: float,steep: float,height: float,dry: float) -> Dictionary:
	var near:=1.0-smoothstep(1.5,12.0,water)
	var hollow:=smoothstep(.54,.68,wet)*(1.0-smoothstep(.25,.5,steep))
	var damp:=maxf(near,hollow*.9)
	var moist:=1.0-.96*smoothstep(.08,.42,dry)
	var low:=1.0-smoothstep(4.0,16.0,height)
	return {TARO:damp*moist,FERN:maxf(maxf(damp*.55,smoothstep(.45,.9,shade)*.5),smoothstep(.3,.6,steep)*.8)*moist,
		SCREWPINE:maxf(near*lerpf(.45,.95,low),low*.34)*moist}

static func _liking_at(c,p: Vector2,y: float) -> Dictionary:
	var a:=Vector2(p.x+c.origin.x,p.y+c.origin.z)
	var shade: float=.5 if c.open.is_empty() else clampf(Open.cover_near(c.open,p.x,p.y)*1.3,0,1)
	var steep:=absf(c._ground(p.x+2.0,p.y)-c._ground(p.x-2.0,p.y))*.25+absf(c._ground(p.x,p.y+2.0)-c._ground(p.x,p.y-2.0))*.25
	var water:=water_near(c,p)
	var out:=liking(water.distance,Verge.fields(a.x,a.y).x,shade,steep,y,Verge.dryness_at(a.x,a.y))
	out.water=water
	return out

## The undergrowth's draw at a place (`kind` one of KINDS) as what really grows there, planted as a group.
## False: none of the three; the caller plants what it likes there.
static func undergrowth(c,p: Vector3,kind: String,rail: Dictionary) -> bool:
	var at:=Vector2(p.x,p.z);var a:=Vector2(p.x+c.origin.x,p.z+c.origin.z)
	var likes:=_liking_at(c,at,p.y)
	var pick:=""
	if _h(a,301)<float(likes[kind]):pick=kind
	else:
		var best:=0.0 # (the likeliest of the others)
		for other: String in KINDS:
			if other!=kind and _h(a,307)*.9<float(likes[other]) and float(likes[other])>best:best=likes[other];pick=other
	if pick.is_empty():return false
	return _group(c,at,pick,rail,likes.water)>0

## A hedge's screwpine: by water and in the low country; elsewhere the hedge is hibiscus and croton.
static func hedge(c,p: Vector3) -> bool:
	return _h(Vector2(p.x+c.origin.x,p.z+c.origin.z),311)<minf(float(_liking_at(c,Vector2(p.x,p.z),p.y)[SCREWPINE])*1.6,1.0)

static func _group(c,at: Vector2,kind: String,rail: Dictionary,water: Dictionary) -> int:
	var a:=Vector2(at.x+c.origin.x,at.y+c.origin.z)
	var roll:=_h(a,313);var n:=0
	if kind==TARO:
		# A strip along the water, or along the foot of the bank: two or three deep, 3 to 9 plants.
		var way: Vector2=water.way if float(water.distance)<14.0 else (_along_rail(c,a) if float(rail.distance)<40.0 else Vector2.from_angle(_h(a,317)*TAU))
		var count:=3+int(roll*roll*7.0);var side:=way.orthogonal()
		for i in count:
			var q:=at+way*((i-(count-1)*.5)*.80+(_h(a,331+i)-.5)*.5)+side*(_h(a,347+i)-.5)*1.7
			n+=int(plant(c,q,kind,lerpf(.62,1.15,_h(a,359+i))*(1.0-.25*absf(i*2.0/maxf(count-1,1)-1.0)),water.name))
	elif kind==FERN:
		var count:=2+int(roll*4.0)
		for i in count:
			var q:=at+Vector2.from_angle(i*2.4+roll*TAU)*(.0 if i==0 else lerpf(.7,1.7,_h(a,331+i)))
			n+=int(plant(c,q,kind,lerpf(.6,1.3,_h(a,359+i))*(1.0 if i==0 else .85)))
	else:
		var count:=1+int(roll*roll*2.99)
		for i in count:
			var q: Vector2=at+(water.way if float(water.distance)<14.0 else Vector2.from_angle(roll*TAU))*(i*2.0*(1 if i%2==0 else -1))
			n+=int(plant(c,q,kind,lerpf(.8,1.35,_h(a,359+i))))
	return n

static func _along_rail(c,a: Vector2) -> Vector2:
	var out:=Vector2(c.geo.rail_distance(a.x+1,a.y)-c.geo.rail_distance(a.x-1,a.y),c.geo.rail_distance(a.x,a.y+1)-c.geo.rail_distance(a.x,a.y-1))
	return out.normalized().orthogonal() if out.length_squared()>.01 else Vector2.RIGHT

## One plant, if nothing is in its way.
static func plant(c,p: Vector2,kind: String,size: float,ditch:="") -> bool:
	var note: Dictionary=waters(c)
	if note.planted>=MOST or not fits(c,p,kind,size,ditch):return false
	var y:=Planting.height(c,p,.3)
	if not is_finite(y):return false
	var a:=Vector2(p.x+c.origin.x,p.y+c.origin.z)
	c.library.place(kind,Vector3(p.x,y-.03,p.y),_h(a,367)*TAU,Vector3.ONE*size)
	note.planted+=1
	return true

const REACHES := {TARO:.75,FERN:.55,SCREWPINE:1.15} # to where the leaves are in the way of something, at a size of 1
## `ditch`: the water it stands beside, whose reserved strip is no hindrance.
static func fits(c,p: Vector2,kind: String,size: float,ditch:="") -> bool:
	if p.x<1 or p.y<1 or p.x>511 or p.y>511:return false
	var a:=Vector2(p.x+c.origin.x,p.y+c.origin.z);var reach: float=REACHES[kind]*size
	if c._class_at(p.x,p.y) in [5,6,7,8]:return false
	if c.geo.rail_distance(a.x,a.y)<RAIL+maxf(reach-.8,0.0) or c._near_mapped_rail(p,5.0+reach):return false
	if Sites.contains(c.geo.station_sites,a.x,a.y,2.0):return false
	if not c.mapped_road_clearance.clear(p,reach+.5):return false
	if not ditch.is_empty():
		var e:=.2
		if not c.occupancy.clear_polygon(PackedVector2Array([p+Vector2(-e,-e),p+Vector2(e,-e),p+Vector2(e,e),p+Vector2(-e,e)]),reach,[ditch]):return false
	elif not c.occupancy.clear(p,reach+.3):return false
	return c.geo.vegetation_clearance==null or c.geo.vegetation_clearance.clear(a,reach+.6)

## Along the mapped ditches, canals and ponds: long stretches of taro, screwpine and fern with open bank between.
static func banks(c) -> int:
	if OFF:return 0
	var n:=0;var o:=Vector2(c.origin.x,c.origin.z)
	for item in waters(c).list:
		var a: Vector2=item[0];var b: Vector2=item[1]
		var length:=a.distance_to(b);var way:=(b-a)/length;var side:=way.orthogonal()
		var step:=.85;var s:=ceilf((a+o).dot(way)/step)*step-(a+o).dot(way)
		while s<length:
			var p:=a+way*s;s+=step
			if p.x<1 or p.y<1 or p.x>511 or p.y>511:continue
			var here:=p+o
			var rail: float=c.geo.rail_distance(here.x,here.y)
			if rail<RAIL or rail>BANK_REACH:continue
			var dry:=Verge.dryness_at(here.x,here.y)
			for sign_ in [1.0,-1.0]:
				# Stretches of some 10 to 40 m; a thin one is a gap. Far from the line only every other plant.
				var drift:=Verge.noise(here.x+sign_*400.0,here.y,21.0,401)*.7+Verge.noise(here.x+sign_*400.0,here.y,6.0,403)*.3
				if drift<.46+.5*smoothstep(.08,.4,dry):continue
				if _h(here,409+int(sign_))>smoothstep(.46,.60,drift)*(1.0 if rail<50.0 else .45):continue
				var what:=Verge.noise(here.x-sign_*300.0,here.y,33.0,407)
				var kind: String=TARO if what<.56 else (SCREWPINE if what>.64 else FERN)
				if kind==SCREWPINE and _h(here,419)>.34:continue # (each is three metres wide)
				var off:=float(item[2])+(.35 if kind==TARO else (.8 if kind==FERN else 1.3))+_h(here,421)*(1.3 if kind==TARO else .9)
				n+=int(plant(c,p+side*sign_*off,kind,lerpf(.6,1.2,_h(here,431))*(1.0 if kind!=SCREWPINE else 1.1),item[3]))
	return n

## The low ground just past the path, where rain from the bank stands: strips of taro with fern where it is wet
## (verge_growth.gd fields: the ground is painted wet there too), between 7.4 and 12 m from the track.
static func side_drains(c) -> int:
	if OFF:return 0
	var n:=0;var o:=Vector2(c.origin.x,c.origin.z)
	for cx in 32:
		for cz in 32:
			var m:=Vector2(cx*16+8,cz*16+8)+o
			if c.geo.rail_distance(m.x,m.y)>24.0 or Sites.contains(c.geo.station_sites,m.x,m.y,45.0):continue
			for b in 16: # blocks of 4 m first: most are dry or too far
				var block:=Vector2(cx*16+(b%4)*4,cz*16+(b>>2)*4);var middle:=block+Vector2.ONE*2.0+o
				var off: float=c.geo.rail_distance(middle.x,middle.y)
				if off<RAIL-3.0 or off>15.0:continue
				var wet:=smoothstep(.585,.68,Verge.fields(middle.x,middle.y).x)
				if wet<=0.0 or _h(middle,523)<smoothstep(.06,.3,Verge.dryness_at(middle.x,middle.y)):continue
				for i in 4:
					var p:=block+Vector2(i%2,i>>1)*2.0+Vector2.ONE*.3
					p+=Vector2(_h(p+o,503),_h(p+o,509))*1.4
					var here:=p+o
					if _h(here,521)>wet*.8:continue
					var rail: float=c.geo.rail_distance(here.x,here.y)
					if rail<RAIL or rail>12.0:continue
					if absf(c._ground(p.x+1.5,p.y)-c._ground(p.x-1.5,p.y))+absf(c._ground(p.x,p.y+1.5)-c._ground(p.x,p.y-1.5))>1.5:continue # (a slope drains)
					n+=int(plant(c,p,TARO if Verge.noise(here.x,here.y,24.0,541)<.60 else FERN,lerpf(.55,1.05,_h(here,547))))
	return n
