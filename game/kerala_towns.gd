extends RefCounted
## Kerala town cores: unbroken rows of two- to four-storey shop-houses along the
## main roads near each town's station, in painted plaster with shop boards,
## lettering, concrete sunshades, tarpaulin awnings, shop fronts that light up
## at night, black roof tanks and a paved strip to the road. Reconstruction,
## not survey: every unit stands on an absolute lattice along its mapped road,
## only where the plot is clear of mapped buildings, roads, water, the railway
## and station sites. Everything goes into the tile's existing architecture
## batches (no new draw calls or materials).
const Budget := preload("res://game/railway_render_budget.gd")
const StationSites := preload("res://game/coastal_station_sites.gd")
const Road := preload("res://game/geographic_road_surface.gd")
const Tamil := preload("res://game/tamil_towns.gd")

## Town weight by station code: 1 = city core (Kochi, Thiruvananthapuram,
## Kozhikode, Kollam), less for district and market towns. Unlisted stations
## take MAJOR or HALT.
const TOWNS := {"ERS":1.0,"ERN":1.0,"TVC":1.0,"CLT":1.0,"QLN":.95,"KTYM":.85,"TCR":.9,
	"ALLP":.8,"KYJ":.7,"AWY":.75,"CNGR":.65,"TRVL":.65,"SRR":.55,"TIR":.6,"VAK":.55,"NYY":.6,
	"KPY":.55,"HAD":.45,"SRTL":.5,"CKI":.55,"ANGM":.5,"BDJ":.55,"QLD":.5,"PGI":.45,"FK":.45,
	"KTU":.45,"TVP":.5,"KZK":.4,"PRND":.35,"TUVR":.4,"MVLK":.45,"CGY":.5,"ETM":.4,"TNU":.45}
## The new lines (docs/tamil-nadu-look.md): Coimbatore is a city, Podanur its
## railway suburb, Madukkarai a cement town; Palakkad Jn stands at Olavakkode,
## a suburb 3 km from the town centre. Then the Dindigul and Pollachi lines' towns.
const NEW_TOWNS := {"CBE":1.0,"PTJ":.62,"MDKI":.45,"ETMD":.28,"WRA":.32,"KJKD":.40,"PGT":.55,"OTP":.5,"GUV":.62,"NIL":.45,
	# Nagercoil - Madurai - Dindigul: two cities, the cotton and match towns, junctions in open country.
	"MDU":1.0,"TEN":.9,"DG":.75,"VPT":.6,"CVP":.6,"SRT":.5,"TMQ":.45,"TDN":.55,"MP":.45,"TYT":.6,"PCO":.55,"MES":.7,
	"KON":.45,"VLY":.42,"SDN":.35,"VDP":.35,"AAY":.3,"NNN":.3,"KDU":.3,"MEJ":.25,"KQN":.28,
	# Palakkad - Pollachi - Palani: market towns and a temple town.
	"PGTN":.6,"POY":.72,"UDT":.6,"PLNI":.65,"ODC":.45,"KLGD":.35,"PDGM":.3,"CNV":.35,"MDKM":.3}
const MAJOR := .42
const HALT := .2
## Least town weight at which a road of each class carries a shop row.
const ROW_FROM := {"trunk":.10,"primary":.10,"secondary":.14,"tertiary":.22,"unclassified":.56,"residential":.62,"living_street":.66}
const LANES := ["unclassified","residential","living_street"]
const SLOT := 6.5          # frontage of one shop-house (m)
const FRONT_GAP := 1.9     # road edge to shop front: shoulder and paved strip
const MAX_UNITS := 420
static var DEBUG:=OS.has_environment("TOWNS_DEBUG")
const WALLS := [Color(1,.50,.60),Color(.45,.70,1),Color(.58,1,.50),Color(1,.86,.36),Color(1,.96,.84),
	Color(1,.64,.40),Color(.82,.82,.78),Color(.95,.95,.92),Color(.48,.96,.80),Color(.80,1,.42),Color(1,.78,.70)]
const BOARDS := [Color(.78,.09,.07),Color(.07,.21,.60),Color(.95,.76,.08),Color(.08,.46,.19),
	Color(.95,.95,.91),Color(.52,.07,.38),Color(.95,.44,.05),Color(.10,.10,.10)]
const TARPS := [Color(.13,.28,.62),Color(.10,.42,.22),Color(.78,.30,.06),Color(.70,.10,.08),Color(.55,.55,.52)]
const WALL := 1.0/15.0
const GLASS := 4.0/15.0
const METAL := 3.0/15.0
const PLAIN := 8.0/15.0
const DISTEMPER := 10.0/15.0 # scenery_architecture.gdshader: painted plaster, weathered


static func _h(a: float,b: float,salt: int) -> float:
	return float(posmod(hash(Vector3i(roundi(a*4.0),roundi(b*4.0),salt)),100000))/100000.0

## Station towns within reach of this tile: [{centre: Vector2, weight, radius}].
static func towns_near(c) -> Array:
	var sites=c.geo.get("station_sites") if c.geo is Object else null
	if sites==null:return []
	var key:=Vector2i(floori(c.origin.x/512),floori(c.origin.z/512))
	var seen:={};var result:=[]
	for dx in range(-3,4):
		for dz in range(-3,4):
			for zone in sites.get(key+Vector2i(dx,dz),[]):
				var code:=str(zone.get("code",""))
				if code.is_empty() or seen.has(code) or zone.get("access_zone",false):continue
				if zone.get("cabin",false):continue # a signal cabin has no town round it
				seen[code]=true
				var weight: float=TOWNS.get(code,MAJOR if zone.get("major",false) else HALT)
				if NEW_TOWNS.has(code) and not Tamil.OFF:weight=NEW_TOWNS[code]
				var centre: Vector3=zone.centre
				result.append({centre=Vector2(centre.x,centre.z),weight=weight,radius=350.0+1100.0*weight})
	return result

## Town intensity 0..1 at an absolute point.
static func intensity(towns: Array,p: Vector2) -> float:
	return core(towns,p).x

## x: town intensity 0..1, y: the weight of the town giving it (1 = a city:
## Kochi, Thiruvananthapuram, Kozhikode; only those get 4-5 storeys).
static func core(towns: Array,p: Vector2) -> Vector2:
	var best:=Vector2.ZERO
	for town in towns:
		var d: float=p.distance_to(town.centre)/float(town.radius)
		if d<1.0:
			var value: float=float(town.weight)*(1.0-smoothstep(.25,1.0,d))
			if value>best.x:best=Vector2(value,float(town.weight))
	return best

static func _towns(c) -> Array:
	if not c.has_meta("towns_near"):c.set_meta("towns_near",towns_near(c))
	return c.get_meta("towns_near")

## True where a town's shop row owns the road frontage, so homestead infill
## (game/kerala_homesteads.gd) leaves the plot to it. abs_at: absolute metres.
static func claims(c,abs_at: Vector2,highway: String) -> bool:
	if DISABLED or not ROW_FROM.has(highway):return false
	var towns:=_towns(c)
	return not towns.is_empty() and intensity(towns,abs_at)>=float(ROW_FROM[highway])+.12

static var DISABLED:=OS.has_environment("TOWNS_OFF") # measuring aid: build without shop rows
static func add(c) -> int:
	if DISABLED:return 0
	# Where the houses are mapped, so are the shops (game/open_trackside.gd).
	if c.get("open") is Dictionary and not c.open.is_empty():return 0
	var began:=Time.get_ticks_usec()
	var placed:=_rows(c)
	if DEBUG:print("TOWNS tile %s: %d units in %.1f ms" % [c.origin,placed,(Time.get_ticks_usec()-began)/1000.0])
	return placed

static func _rows(c) -> int:
	var towns:=_towns(c)
	if towns.is_empty():return 0
	var origin:=Vector2(c.origin.x,c.origin.z)
	var placed:=0
	var profiles=c.geo.get("road_profiles") if c.geo is Object else null
	for feature in c.tile_features:
		if feature.kind!="road":continue
		var tags: Dictionary=feature.tags
		var highway: String=tags.get("highway","")
		if not ROW_FROM.has(highway) or tags.get("bridge","no")!="no" or tags.get("tunnel","no")!="no" or float(tags.get("layer","0"))!=0:continue
		if profiles!=null and profiles.profile_ways.has(feature.id):continue
		var half: float=Road.width_of(tags)*.5
		var least: float=ROW_FROM[highway]
		for line in c._lines(feature.geometry):
			for i in range(1,line.size()):
				var a:=Vector2(line[i-1][0],line[i-1][1]);var b:=Vector2(line[i][0],line[i][1])
				var length:=a.distance_to(b)
				if length<SLOT*1.5:continue
				var along:=(b-a)/length;var normal:=Vector2(-along.y,along.x)
				# Rough test at the segment's middle: most tiles have no town.
				if intensity(towns,(a+b)*.5+origin)<least*.6 and intensity(towns,a+origin)<least and intensity(towns,b+origin)<least:continue
				var first:=ceilf((a+origin).dot(along)/SLOT)*SLOT
				var t:=first-(a+origin).dot(along)+SLOT*.5
				var rows:={-1:{},1:{}}
				var slot:=0
				while t<length-SLOT*.5:
					var at:=a+along*t
					t+=SLOT;slot+=1
					var abs_at:=at+origin
					var here:=core(towns,abs_at)
					var town:=here.x
					if town<least:continue
					for side in [-1,1]:
						# Fringe plots stay gardens; the core is continuous.
						if _h(abs_at.x,abs_at.y,side*7)>smoothstep(least,least+.22,town)*1.08:continue
						if placed>=MAX_UNITS:break
						var unit:=_unit(c,at,along*float(side),normal*float(side),half,town*(.75 if highway in LANES else 1.0),here.y>=.99 and not highway in LANES)
						if unit.is_empty():
							# Inside the core the paved strip runs on past a gap (a lane mouth, a mapped house).
							if town>=least+.15:rows[side][slot]={gap=true,at=at,along=along*float(side),out=normal*float(side),half=half}
							continue
						rows[side][slot]=unit;placed+=1
						if DEBUG and placed%40==1:print("TOWNS unit at xz:%d,%d town %.2f %s" % [abs_at.x,abs_at.y,town,highway])
				# A shop-house standing alone is a low building; tall ones stand in rows.
				for side in rows:
					var row: Dictionary=rows[side]
					for k in row:
						var unit: Dictionary=row[k]
						if unit.has("gap"):
							var lone: bool=not (row.has(k-1) and not row[k-1].has("gap")) or not (row.has(k+1) and not row[k+1].has("gap"))
							if not lone:_gap_strip(c,unit)
							continue
						if not (_built(row,k-1) or _built(row,k+1)):unit.storeys=mini(unit.storeys,2)
						unit.top=_top(unit)
					for k in row:
						var unit: Dictionary=row[k]
						if unit.has("gap"):continue
						unit.neighbours=[]
						for n in [k-1,k+1]:
							if _built(row,n):unit.neighbours.append({centre=row[n].centre,top=row[n].top,depth=row[n].depth})
						_draw(c,unit)
	return placed

static func _built(row: Dictionary,k: int) -> bool:
	return row.has(k) and not row[k].has("gap")

static func _top(unit: Dictionary) -> float:
	return unit.high+.18+3.4+3.1*(unit.storeys-1)+.85

## The paved strip across a gap in a core row, where nothing stands on it.
static func _gap_strip(c,gap: Dictionary) -> void:
	var at: Vector2=gap.at;var out: Vector2=gap.out
	var mid: Vector2=at+out*(gap.half+FRONT_GAP*.5)
	if mid.x<1 or mid.y<1 or mid.x>511 or mid.y>511:return
	if c.get("road_water")!=null and c.road_water.wet(mid):return
	if _in_building(c,mid):return
	var h: float=c._ground(mid.x,mid.y)
	_strip(c,at,gap.along,out,gap.half,SLOT,h,h)

static func _unit(c,at: Vector2,along: Vector2,out: Vector2,half: float,town: float,city: bool=false) -> Dictionary:
	var origin:=Vector2(c.origin.x,c.origin.z)
	var abs_at:=at+origin
	var seed:=_h(abs_at.x,abs_at.y,1 if out.x>0 else 2)
	var width:=SLOT-.04
	var front:=half+FRONT_GAP
	if c._class_at(at.x+out.x*(front+5),at.y+out.y*(front+5)) in [4,5,8]:return {}
	# A house or road right behind the frontage rules the plot out at once.
	if not c.occupancy.clear(at+out*(front+1.0),.8):return {}
	# Cheap occupancy tests pick the deepest plot that fits; the costlier
	# railway, station, water and clearance tests then run once.
	# The shallowest is a shop front built out before a set-back house.
	for depth in [11.0,7.0,4.6]:
		var centre: Vector2=at+out*(front+depth*.5)
		var ring:=PackedVector2Array()
		var inset:=PackedVector2Array() # neighbours share party walls
		for corner in [Vector2(-.5,-.5),Vector2(.5,-.5),Vector2(.5,.5),Vector2(-.5,.5)]:
			ring.append(centre+along*corner.x*width+out*corner.y*depth)
			inset.append(centre+along*corner.x*(width-1.0)+out*corner.y*depth)
		if not _fits(c,ring,inset):continue
		if not _sited(c,ring,centre,depth):return {}
		var heights:=[]
		for p in ring:heights.append(c._ground(p.x,p.y))
		if not heights.all(func(h):return is_finite(h)) or heights.max()-heights.min()>1.8:return {}
		c.occupancy.add_polygon(ring,0.0,"shop_%d_%d" % [roundi(abs_at.x),roundi(abs_at.y)])
		_strip(c,at,along,out,half,width,heights[0],heights[1])
		# Mostly two and three storeys; four or five only in a city core.
		var storeys:=1 if town<.42 else 2
		if town>=.55 and _h(abs_at.y,abs_at.x,47)<lerpf(.35,.55,town):storeys=3
		if city and town>.88 and seed>.86:storeys=4
		if city and town>.94 and seed>.965:storeys=5
		if depth<5:storeys=mini(storeys,2)
		var tamil: bool=Tamil.tn(c,centre+origin)>_h(abs_at.y,abs_at.x,89)*.9+.05
		# Coimbatore's centre is a city of four- and five-storey blocks.
		if tamil and city and town>.75 and seed>.70:storeys=maxi(storeys,4 if seed<.9 else 5)
		return {centre=centre,along=along,out=out,width=width,depth=depth,low=heights.min(),high=heights.max(),storeys=storeys,seed=seed,tamil=tamil}
	return {}

static func _in_building(c,p: Vector2) -> bool:
	for b in c.rendered_buildings:
		if b.centre.distance_to(p)<30 and Geometry2D.is_point_in_polygon(p,b.ring):return true
	return false

static func _fits(c,ring: PackedVector2Array,inset: PackedVector2Array) -> bool:
	for p in ring:
		if p.x<2 or p.y<2 or p.x>510 or p.y>510:return false
		if c._class_at(p.x,p.y) in [4,5,8]:return false
	if not c.occupancy.clear_polygon(inset,.35):return false
	if not c.mapped_road_clearance.clear_polygon(ring,.25):return false
	return c.mapped_rail_clearance.clear_polygon(ring,6.0)

## Railway distance on a 16 m lattice, cached per tile (thousands of plots ask).
static func _rail(c,p: Vector2) -> float:
	if not c.has_meta("towns_rail"):c.set_meta("towns_rail",{})
	var cache: Dictionary=c.get_meta("towns_rail")
	var key:=Vector2i(floori(p.x/16),floori(p.y/16))
	if not cache.has(key):
		var q:=(Vector2(key)+Vector2(.5,.5))*16+Vector2(c.origin.x,c.origin.z)
		cache[key]=c.geo.nearest_rail(q.x,q.y).distance
	return cache[key]

static func _sited(c,ring: PackedVector2Array,centre: Vector2,depth: float) -> bool:
	var rail:=_rail(c,centre)
	if rail<20+depth*.5+12 or rail>Budget.CORRIDOR_WIDTH-4:
		# Near the line or the corridor edge the lattice is too coarse: measure.
		var absolute:=centre+Vector2(c.origin.x,c.origin.z)
		rail=c.geo.nearest_rail(absolute.x,absolute.y).distance
		if rail<20+depth*.5 or rail>Budget.CORRIDOR_WIDTH:return false
	var absolute:=centre+Vector2(c.origin.x,c.origin.z)
	if StationSites.contains(c.geo.station_sites,absolute.x,absolute.y,depth*.5+6):return false
	if StationSites.intersect(c.geo.station_sites,ring,c.origin):return false
	if c.get("road_water")!=null:
		if c.road_water.wet(centre):return false
	else:
		for water in c.water_levels:
			if c._inside(centre,water.geometry):return false
	if c.geo.vegetation_clearance!=null:
		var envelope:=PackedVector2Array()
		for p in ring:envelope.append(p+Vector2(c.origin.x,c.origin.z))
		if not c.geo.vegetation_clearance.clear_polygon(envelope,1.0):return false
	return true

## Paved strip between the road's edge and the shop fronts.
static func _strip(c,at: Vector2,along: Vector2,out: Vector2,half: float,width: float,front_a: float,front_b: float) -> void:
	var points:=[]
	for corner in [Vector2(-.5,half+.05),Vector2(.5,half+.05)]:
		var p: Vector2=at+along*corner.x*width+out*corner.y
		points.append(Vector3(p.x,c._ground(p.x,p.y)+.06,p.y))
	for corner in [Vector2(.5,half+FRONT_GAP+.15),Vector2(-.5,half+FRONT_GAP+.15)]:
		var p: Vector2=at+along*corner.x*width+out*corner.y
		points.append(Vector3(p.x,(front_b if corner.x>0 else front_a)+.06,p.y))
	c.batch.quad("forecourt",points[0],points[1],points[2],points[3],Vector3.UP)

static func _draw(c,unit: Dictionary) -> void:
	var centre: Vector2=unit.centre;var along: Vector2=unit.along;var out: Vector2=unit.out
	var width: float=unit.width;var depth: float=unit.depth;var low: float=unit.low;var high: float=unit.high
	var seed: float=unit.seed;var storeys: int=unit.storeys
	var x:=Vector3(along.x,0,along.y);var z:=Vector3(out.x,0,out.y)
	if x.cross(Vector3.UP).dot(z)<0:x=-x
	var basis:=Basis(x,Vector3.UP,x.cross(Vector3.UP))
	var floor_y:=high+.18
	var top:=_top(unit)
	var p3:=Vector3(centre.x,0,centre.y)
	var paint: Color=WALLS[int(seed*997)%WALLS.size()]
	var wall:=Color(paint.r*.70,paint.g*.70,paint.b*.70,DISTEMPER)
	var tamil: bool=unit.get("tamil",false)
	if tamil:wall=Tamil.paint_for(seed)
	var at:=func(lx: float,y: float,lz: float) -> Vector3:return p3+x*lx+z*lz+Vector3.UP*y
	# Body down to the lowest corner: a plinth on sloping ground.
	c.batch.box("architecture",at.call(0,(low-.5+top)*.5,0),Vector3(width,top-low+.5,depth),wall,basis)
	var face:=-depth*.5-.03
	var normal:=-z
	var w:=width*.5-.32
	# Ground floor shop front: glazed/open front (lights up at night) or a shutter.
	var shut:=_h(seed*91.0,centre.x,3)<.28
	var shop: Color=Color(.42,.44,.45,METAL) if shut else Color(_h(centre.x,seed*53.0,5),.17,.18,GLASS)
	c.batch.quad("architecture",at.call(-w,floor_y+.1,face),at.call(w,floor_y+.1,face),at.call(w,floor_y+2.65,face),at.call(-w,floor_y+2.65,face),normal,shop)
	# Concrete sunshade slab with the shop board on its edge.
	var slab:=wall.lerp(Color(.80,.80,.76,WALL),.6);slab.a=WALL
	c.batch.box("architecture",at.call(0,floor_y+2.80,-depth*.5-.55),Vector3(width,.14,1.1),slab,basis)
	var board: Color=BOARDS[int(seed*7919)%BOARDS.size()]
	var light:=board.get_luminance()>.5
	board.a=PLAIN
	var board_z:=-depth*.5-1.04
	c.batch.box("architecture",at.call(0,floor_y+3.22,board_z),Vector3(width-.25,.70,.10),board,basis)
	if tamil:
		# A real Tamil shop name on the board (game/tamil_sign_words.gd).
		var bw2:=(width-.25)*.5
		Tamil.shop_sign(c,at.call(-bw2,0,board_z-.05),at.call(bw2,0,board_z-.05),.62,floor_y+3.22,normal,seed,Color(board.r,board.g,board.b))
	# Lettering: a word or two of blocks across the board (reads as text from the street).
	var ink: Color=[Color(.75,.08,.06),Color(.06,.10,.30),Color(.05,.05,.05)][int(seed*31)%3] if light else [Color(.97,.96,.90),Color(.98,.84,.20)][int(seed*37)%2]
	ink.a=0
	var span:=lerpf(.45,.75,_h(centre.y,seed*13.0,43))*(width-.25)*.5
	var cursor:=-span
	var stop:=span
	var k:=0
	while cursor<stop-.15 and not tamil:
		var glyph:=lerpf(.07,.17,_h(centre.x+k,centre.y,11))
		if _h(centre.y,centre.x+k,13)<.18:cursor+=.20;k+=1;continue # word space
		var tall:=lerpf(.16,.27,_h(centre.x,centre.y+k,17))
		var lz:=board_z-.06
		c.batch.quad("architecture_detail",at.call(cursor,floor_y+3.22-tall*.5,lz),at.call(cursor+glyph,floor_y+3.22-tall*.5,lz),at.call(cursor+glyph,floor_y+3.22+tall*.5,lz),at.call(cursor,floor_y+3.22+tall*.5,lz),normal,ink)
		cursor+=glyph+.05;k+=1
	# A tarpaulin awning hung from the slab over the goods, about one shop in three.
	if _h(centre.x,seed*17.0,19)<(.5 if tamil else .36):
		var tarp: Color=TARPS[int(seed*577)%TARPS.size()];tarp.a=0
		if tamil and seed>.35:tarp=Color(.60,.60,.58,METAL) # corrugated tin
		var a0: Vector3=at.call(-w,floor_y+2.72,-depth*.5-1.05);var a1: Vector3=at.call(w,floor_y+2.72,-depth*.5-1.05)
		var b0: Vector3=at.call(-w,floor_y+2.30,-depth*.5-1.80);var b1: Vector3=at.call(w,floor_y+2.30,-depth*.5-1.80)
		var up:=(Vector3.UP-z*.4).normalized()
		if not preload("res://game/world_motion.gd").tarp(c.batch,c.get("materials"),a0,a1,b1,b0,up,tarp,seed): # agent motion: a tarpaulin flaps in the wind (docs/world-motion.md); tin and the off switch keep the plain quads
			c.batch.quad("architecture",a0,a1,b1,b0,up,tarp)
			c.batch.quad("architecture",a0,a1,b1,b0,-up,tarp)
	# The upper floors often project over the shop's sunshade; floor bands
	# and a coping give the facade its horizontal lines.
	if storeys>=2 and _h(centre.y,seed*3.0,37)<.38:
		c.batch.box("architecture",at.call(0,(floor_y+3.05+top)*.5,-.45),Vector3(width,top-floor_y-3.05,depth+.9),wall,basis)
		face-=.9
	for level in range(1,storeys):
		c.batch.box("architecture_detail",at.call(0,floor_y+3.4+3.1*(level-1)-.05,face-.12),Vector3(width,.16,.3),slab,basis)
	var coping_z:=(face+.03+depth*.5)*.5
	var roof:=Color(.60,.58,.54).lerp(wall,.15);roof.a=WALL
	c.batch.box("architecture",at.call(0,top+.06,coping_z),Vector3(width+.08,.14,depth-(face+.03+depth*.5)+.12),roof,basis)
	if tamil:
		# Terrace parapet along the street front, painted with the facade.
		c.batch.box("architecture",at.call(0,top+.55,face+.1),Vector3(width+.08,.85,.16),wall,basis)
	# Upper floors: windows with their sunshades (lit at night).
	var columns:=maxi(1,floori((width-1.0)/2.3))
	for level in range(1,storeys):
		var sill:=floor_y+3.4+3.1*(level-1)+.9
		for column in columns:
			var cx:=(column+.5)/columns*width-width*.5
			var glass:=Color(_h(centre.x+level,centre.y+column,23),.17,.18,GLASS)
			c.batch.quad("architecture",at.call(cx-.62,sill,face),at.call(cx+.62,sill,face),at.call(cx+.62,sill+1.35,face),at.call(cx-.62,sill+1.35,face),normal,glass)
			c.batch.box("architecture_detail",at.call(cx,sill+1.5,face-.25),Vector3(1.6,.08,.55),slab,basis)
	# Side walls left standing (a row end, a lower neighbour): small windows
	# on each floor, or a painted wall advert, never a blank slab.
	var x2:=Vector2(x.x,x.z)
	for sgn in [-1.0,1.0]:
		var bottom:=low
		for n in unit.get("neighbours",[]):
			if signf((n.centre-centre).dot(x2))==sgn:bottom=maxf(bottom,float(n.top))
		if top-bottom<2.6:continue
		var lx: float=sgn*(width*.5+.03)
		var side_n: Vector3=x*sgn
		var reach:=depth*.5-.6
		if _h(centre.x+sgn,centre.y,53)<.42 and top-bottom>4.2:
			# A painted advert: a bright field with big block lettering.
			var ad: Color=BOARDS[int(_h(centre.y,centre.x+sgn,59)*7919)%BOARDS.size()];ad.a=PLAIN
			var ad_ink:=Color(.97,.95,.88,0) if ad.get_luminance()<.5 else Color(.70,.07,.05,0)
			var aw:=minf(depth-1.6,7.5);var ah:=minf(top-bottom-1.4,3.6)
			var ay:=top-.9-ah*.5
			var a0: Vector3=at.call(lx,ay-ah*.5,-aw*.5);var a1: Vector3=at.call(lx,ay-ah*.5,aw*.5)
			c.batch.quad("architecture",a0,a1,a1+Vector3.UP*ah,a0+Vector3.UP*ah,side_n,ad)
			var cz:=-aw*.5+.5;var ak:=0
			if tamil:
				Tamil.advert(c,a0+Vector3.UP*ah*.3,a1+Vector3.UP*ah*.3,ah*.4,side_n,_h(centre.y,centre.x+sgn,63))
				cz=aw
			while cz<aw*.5-.6:
				var gw:=lerpf(.25,.6,_h(centre.x+ak,centre.y+sgn,61))
				if _h(centre.y+ak,centre.x,67)<.15:cz+=.4;ak+=1;continue
				var gh:=ah*lerpf(.38,.55,_h(centre.x,centre.y+ak,71))
				var lx2: float=lx+sgn*.02
				var g0: Vector3=at.call(lx2,ay-gh*.5,cz);var g1: Vector3=at.call(lx2,ay-gh*.5,cz+gw)
				c.batch.quad("architecture_detail",g0,g1,g1+Vector3.UP*gh,g0+Vector3.UP*gh,side_n,ad_ink)
				cz+=gw+.14;ak+=1
		else:
			for level in storeys:
				var sill:=floor_y+.9+3.1*level+(.3 if level==0 else .0)
				if sill<bottom+.4 or sill+1.0>top-.6:continue
				for lz in ([-reach*.45,reach*.45] if depth>8 else [0.0]):
					var g0: Vector3=at.call(lx,sill,lz-.4);var g1: Vector3=at.call(lx,sill,lz+.4)
					c.batch.quad("architecture",g0,g1,g1+Vector3.UP*1.0,g0+Vector3.UP*1.0,side_n,Color(_h(centre.x+level,lz,73),.17,.18,GLASS))
	# Back windows, one or two a floor, over the yard behind.
	var back:=depth*.5+.03
	for level in range(1,storeys):
		var sill:=floor_y+3.4+3.1*(level-1)+.95
		for column in mini(columns,2):
			var cx:=(column+.5)/mini(columns,2)*width-width*.5
			c.batch.quad("architecture",at.call(cx-.5,sill,back),at.call(cx+.5,sill,back),at.call(cx+.5,sill+1.15,back),at.call(cx-.5,sill+1.15,back),z,Color(_h(centre.y+level,centre.x+column,41),.17,.18,GLASS))
	# Roof: black plastic tank, sometimes a stair cabin.
	if _h(seed*7.0,centre.y,29)<(.85 if tamil else .62):
		c.batch.box("architecture_detail",at.call(lerpf(-1.2,1.2,seed),top+.55,depth*.5-1.6),Vector3(1.15,1.2,1.15),Color(.055,.055,.06,0),basis)
	if storeys>=2 and _h(centre.y,seed*5.0,31)<.3:
		c.batch.box("architecture",at.call(-width*.5+1.4,top+1.2,depth*.25),Vector3(2.4,2.5,2.6),wall,basis)
