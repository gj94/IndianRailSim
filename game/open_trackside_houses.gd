extends RefCounted
## The houses of the open trackside data (game/open_trackside.gd): what each footprint gets.
## The place, size, heading, storeys and sometimes the use are the data's; what a house looks
## like is chosen from the families of game/house_styles.gd and game/shop_styles.gd
## (docs/houses.md) by region, size and surroundings, and one small house in six is one of the
## older models where it fits without being pulled out of shape. Everything drawn goes into the
## tile's own architecture meshes: no new draw calls.
const Foundations := preload("res://game/geographic_foundations.gd")
const Styles := preload("res://game/house_styles.gd")
const Shops := preload("res://game/shop_styles.gd")
const Towns := preload("res://game/kerala_towns.gd")
const Tamil := preload("res://game/tamil_towns.gd")
## `use` in the data (0 where nothing is known); its 6 is shops and offices.
enum {NO_USE,SCHOOL,HOSPITAL,WORSHIP,INDUSTRY,FLATS,OFFICES,HOTEL,PUBLIC,FARM}
const REGION_TAMIL := 3
const SINGLE := ["kerala_veranda","laterite_cottage","tiled_house","tiled_cottage","kerala_bungalow","tf3_BLD_Home_Concrete_01"]
const DOUBLE := ["balcony_villa","townhouse"]
const HEAVY := ["kerala_veranda","coastal_shop"] # 34,000 triangles and more: only close to the line
const HEAVY_RAIL := 45.0
const MODELS := .16

static func _h(p: Vector2,salt: int) -> float:
	return float(posmod(hash(Vector3i(roundi(p.x*4.0),roundi(p.y*4.0),salt)),100000))/100000.0

## Draws or places one building. False: the chunk's own mapped-outline drawing should take it.
static func build(c,feature: Dictionary,rail: float) -> bool:
	var Open:=preload("res://game/open_trackside.gd")
	var b: Dictionary=feature.open
	var use:=int(b.get("use",NO_USE))
	if use==WORSHIP and b.kind==Open.BLOCK:return false
	var ring: PackedVector2Array=feature.ring
	var centre:=Vector2(b.x,b.y)
	var origin:=Vector2(c.origin.x,c.origin.z)
	var absolute:=centre+origin
	var face: Vector2=Open.facing(b)
	var footing:=Foundations.outline(ring,c._ground)
	if c._over_earthwork(footing):return true
	var low:=INF;var high:=-INF
	for p: Vector3 in footing:high=maxf(high,p.y)
	footing=Foundations.let_down(c,footing)
	for p: Vector3 in footing:low=minf(low,p.y)
	high=maxf(high,Foundations.surface_height(c._ground,centre.x,centre.y))
	var across:=Vector2(face.y,-face.x)
	var width: float=b.d if b.front%2==0 else b.w
	var depth: float=b.w if b.front%2==0 else b.d
	var residence:={id=str(feature.id),tags=feature.tags,ring=ring,centre=centre,floor_y=high,detail={}}
	c.rendered_buildings.append(residence)
	# The parts of one outline are one house: its first block's place is the seed for all.
	var main:=_main(c,b)
	var at:=Vector2(main.x,main.y)+origin
	var town:=Towns.core(Towns._towns(c),absolute).x
	var country:=Tamil.country(c,absolute) if not b.has("region") or int(b.region)==REGION_TAMIL else 0.0
	var known:=what(b,at,maxf(town,float(b.get("town",0.0))*.8),int(main.kind))
	if main!=b and known.kind==Open.BLOCK:known.family=what(main,at,maxf(town,float(main.get("town",0.0))*.8)).family # a wing looks like its block
	var storeys: int=known.storeys
	var tamil:=int(b.get("region",0))==REGION_TAMIL or country>_h(at,3)*.9+.05
	var s:={w=width,d=depth,storeys=storeys,low=low,high=high,at=at,rail=rail,town=maxf(town,float(b.get("town",0.0))*.8),tamil=tamil,
		village=tamil and town<.2 and Tamil.village(c,absolute),blank=_blank(b,face),wing=main!=b}
	s.road=int(b.get("road",2));s.tall=known.tall
	var kind: int=known.kind
	match kind:
		Open.HOUSE:
			var fitted:={}
			if not tamil and not s.wing and use==NO_USE and storeys==int(b.storeys) and _h(at,2)<MODELS:fitted=fit(c,b,absolute,rail,face,width,depth)
			if fitted.is_empty():
				s.kind=Styles.draw(c.batch,centre,across,-face,s)
				residence.detail={kind="open_house",front=face}
			else:
				Foundations.skirt(c.batch,footing,high)
				_pad(c,ring,high)
				residence.detail=fitted
				c.library.place(fitted.kind,Vector3(fitted.position.x,high,fitted.position.z),fitted.angle,fitted.scale)
		Open.SHOP:
			Shops.draw(c,{centre=centre,along=across,out=-face,width=width,depth=depth,low=low,high=high,storeys=storeys,seed=_h(at,5),tamil=tamil,
				units=maxi(1,roundi(width/4.4)),at=at,rail=rail,town=s.town,blank=s.blank,road=s.road})
			residence.detail={kind="open_shop",front=face}
		Open.HALL:
			var u:=Vector2(cos(b.a),sin(b.a))
			s.w=b.w;s.d=b.d;s.industry=use==INDUSTRY
			var out:=Vector2(-u.y,u.x)
			if b.d>b.w:s.w=b.d;s.d=b.w;out=u;u=Vector2(-u.y,u.x)
			Styles.hall(c.batch,centre,u,out,s)
		Open.BLOCK:
			var family: int=known.family
			if use==SCHOOL:s.gallery=true
			s.storeys=maxi(storeys,2)
			Styles.draw(c.batch,centre,across,-face,s,family)
			residence.detail={kind="open_block",front=face}
		_:Styles.shed(c.batch,centre,across,-face,s,kind==Open.ANNEXE)
	# The lamp by the door (game/residential_lighting.gd), where the line can see it.
	if s.has("porch") and rail<200.0 and not s.wing:
		if not c.library.has_meta("drawn_porches"):c.library.set_meta("drawn_porches",[])
		c.library.get_meta("drawn_porches").append({position=s.porch,seed=_h(at,11)})
	if rail<120.0 and storeys<=4 and kind in [Open.HOUSE,Open.SHOP,Open.BLOCK] and _h(at,13)<.6:_back_lamp(c,centre,across,face,width,depth,high,at)
	return true

## The bulb by the kitchen door: on the wall towards the line, where that is not the front.
static func _back_lamp(c,centre: Vector2,across: Vector2,face: Vector2,width: float,depth: float,high: float,at: Vector2) -> void:
	var o:=centre+Vector2(c.origin.x,c.origin.z)
	var to_rail:=Vector2(c.geo.nearest_rail(o.x-2,o.y).distance-c.geo.nearest_rail(o.x+2,o.y).distance,c.geo.nearest_rail(o.x,o.y-2).distance-c.geo.nearest_rail(o.x,o.y+2).distance)
	var best:=face;var half:=depth*.5;var length:=width
	for side: Array in [[-face,depth*.5,width],[across,width*.5,depth],[-across,width*.5,depth]]:
		if to_rail.dot(side[0])>to_rail.dot(best)+.01:best=side[0];half=side[1];length=side[2]
	if best==face:return
	var spot:=centre+best*(half+.12)+Vector2(-best.y,best.x)*length*(_h(at,15)-.5)*.6
	if not c.library.has_meta("drawn_porches"):c.library.set_meta("drawn_porches",[])
	# Weaker than the porch lamp and mostly warm; its seed says when it is on, and which colour (warmth()).
	var seed:=.12+.75*_h(at,17)
	if fposmod(seed*5.71,1.0)>.5 and _h(at,19)<.7:seed-=.5/5.71
	c.library.get_meta("drawn_porches").append({position=Vector3(spot.x,high+2.5,spot.y),seed=seed,power=.65})

## What a footprint is: {kind, storeys, family, tall (m to the roof, 0: not measured)}. The use on
## the map comes first, then the measured height with the size, then a likely guess.
static func what(b: Dictionary,at: Vector2,town: float,main_kind: int=-1) -> Dictionary:
	var Open:=preload("res://game/open_trackside.gd")
	var use:=int(b.get("use",NO_USE));var kind:=int(b.kind)
	var area: float=b.w*b.d;var narrow:=minf(b.w,b.d)
	var tall: float=b.get("height",0.0)
	var storeys:=int(b.storeys)
	if tall>0.0:
		# A parapet or half a roof stands over the top floor. A tree over a small roof is no fourth floor.
		storeys=clampi(roundi((tall-.8)/Styles.STOREY),1,2 if area<45.0 else (3 if area<80.0 else (5 if area<130.0 else 45)))
		# A wing as high as a house, or a house as high as flats, is more than the plan alone said.
		if kind in [Open.ANNEXE,Open.SHED] and storeys>=2 and area>=21.0:kind=main_kind if main_kind in [Open.HOUSE,Open.BLOCK] else Open.HOUSE
		if kind in [Open.HOUSE,Open.HALL] and storeys>=5:kind=Open.BLOCK
		if kind==Open.HALL and tall>13.5:kind=Open.BLOCK
	var wing:=int(b.kind) in [Open.ANNEXE,Open.SHED]
	var wide:=area>420.0 and (tall<=0.0 or narrow>13.0)
	if kind==Open.BLOCK:
		# Low and wide: a hall, a godown, a works. In a town centre half of them are floors after all.
		if use==INDUSTRY and tall<15.0 or use==FARM:kind=Open.HALL
		elif use==NO_USE and storeys<=2 and wide:kind=Open.HALL
		elif use==NO_USE and tall>0.0 and tall<=13.0 and wide and (_h(at,8)<.85 if town<.65 else area>900.0 and _h(at,8)<.5):kind=Open.HALL
		elif storeys<=4 and not wing and (use==OFFICES or use==NO_USE and _h(at,5)<.25+.55*town) and (_h(at,7)<.6 or area<160.0):kind=Open.SHOP
	elif kind==Open.HOUSE and use==OFFICES and storeys<=4:kind=Open.SHOP
	var family:=Styles.LODGE
	if use in [HOSPITAL,HOTEL,OFFICES,PUBLIC]:family=Styles.OFFICE if storeys>=2 else Styles.LODGE
	elif storeys>=5:family=Styles.OFFICE if use==INDUSTRY or use==NO_USE and _h(at,9)<.10+.25*town else Styles.TOWER
	return {kind=kind,storeys=storeys,family=family,tall=tall}

## The block whose place seeds a building's look: itself, or the first part of its group.
static func _main(c,b: Dictionary) -> Dictionary:
	if int(b.get("part",0))==0:return b
	if not c.has_meta("open_groups"):
		var groups:={}
		var data=c.get("open")
		for other: Dictionary in (data.get("buildings",[]) if data is Dictionary else []):
			if int(other.get("part",0))!=0:continue
			var key:=int(other.get("group",0))
			if not groups.has(key):groups[key]=[]
			groups[key].append(other)
		c.set_meta("open_groups",groups)
	var best:=b;var least:=60.0*60.0
	for other: Dictionary in c.get_meta("open_groups").get(int(b.get("group",0)),[]):
		var d:=Vector2(other.x-b.x,other.y-b.y).length_squared()
		if d<least:least=d;best=other
	return best

## The data's party walls (bit k: side k of the outline, counted as `front` is) as the pen's
## faces: 0 the front, 1 and 3 the sides, 2 the back.
static func _blank(b: Dictionary,face: Vector2) -> int:
	var party:=int(b.get("party",0))
	if party==0:return 0
	var bits:=0
	# The pen's x: the frame of game/house_mesh.gd turns `along` until x, up and out agree.
	var x:=Vector2(face.y,-face.x)
	if x.cross(-face)<0.0:x=-x
	for k in 4:
		if (party>>k)&1==0:continue
		var way:=Vector2(cos(b.a+k*PI*.5),sin(b.a+k*PI*.5))
		if way.dot(face)>.7:bits|=1
		elif way.dot(face)<-.7:bits|=4
		elif way.dot(x)>0.0:bits|=2
		else:bits|=8
	return bits

## The model whose proportions are nearest the footprint, turned to its front; {} when every
## one would have to be stretched. Height follows the plan a little, never more than a sixth.
static func fit(c,b: Dictionary,absolute: Vector2,rail: float,face: Vector2,width: float,depth: float) -> Dictionary:
	var kinds: Array=SINGLE if b.storeys==1 else DOUBLE
	if b.storeys>2:return {}
	var best:={};var least:=.42
	for k in kinds.size():
		var kind: String=kinds[k]
		if kind in HEAVY and rail>HEAVY_RAIL:continue
		var data: Dictionary=c.assets.catalog.get(kind,{})
		if data.is_empty():continue
		for turn in 2:
			# turn 1: the front looks along the plot instead (a narrow house end-on to its lane).
			var w: float=width if turn==0 else depth
			var d: float=depth if turn==0 else width
			var sx: float=w/float(data.godot_size[0]);var sz: float=d/float(data.godot_size[2])
			if minf(sx,sz)<.66 or maxf(sx,sz)>1.5:continue
			var cost: float=absf(log(sx/sz))+.35*absf(log(sqrt(sx*sz)))+turn*.22+_h(absolute,31+k)*.26
			if cost>=least:continue
			least=cost
			var front:=face if turn==0 else Vector2(-face.y,face.x)
			var axis:=Vector2(-front.y,front.x);var cross:=-front
			var scale:=Vector3(sx,clampf(sqrt(sx*sz),.90,1.14),sz)
			var basis:=Basis(Vector3(axis.x,0,axis.y),Vector3.UP,Vector3(cross.x,0,cross.y))
			var middle:=Vector3((data.godot_min[0]+data.godot_max[0])*.5,0,(data.godot_min[2]+data.godot_max[2])*.5)
			best={kind=kind,position=Vector3(b.x,0,b.y)-basis*(middle*scale),angle=atan2(-axis.y,axis.x),scale=scale,front=front}
	return best

static func _pad(c,ring: PackedVector2Array,y: float) -> void:
	var p:=[]
	for q in ring:p.append(Vector3(q.x,y,q.y))
	c.batch.quad("forecourt",p[0],p[1],p[2],p[3],Vector3.UP)
