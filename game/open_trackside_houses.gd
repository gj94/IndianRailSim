extends RefCounted
## The houses of the open trackside data (game/open_trackside.gd): the existing models where
## one fits the footprint without being pulled out of shape, and otherwise a house drawn to the
## footprint itself. Drawn kinds: the concrete house most of coastal Kerala lives in now (flat
## slab, a sit-out at the front, sunshades, often a coloured sheet roof on posts over the
## terrace, or tiles laid on a sloping slab), sheds and lean-to kitchens, and long halls.
## Everything drawn goes into the tile's own architecture meshes: no new draw calls.
const Kit := preload("res://game/tamil_towns.gd") # its frame, box and face helpers
const Foundations := preload("res://game/geographic_foundations.gd")
const Towns := preload("res://game/kerala_towns.gd")
const PLAIN := 8.0/15.0
const DISTEMPER := 10.0/15.0
const WALL := 1.0/15.0
const TILE := 2.0/15.0
const METAL := 3.0/15.0
const GLASS := 4.0/15.0
const WOOD := 9.0/15.0
const DETAIL := "architecture_detail"
const MAIN := "architecture"
## Painted plaster of the coast: whites and creams most, then pale greens, blues, pinks and
## yellows, now and then a loud one; and bare cement. Dulled: the sun and the monsoon do that.
const PAINTS := [Color(.80,.78,.70),Color(.82,.80,.74),Color(.80,.74,.58),Color(.84,.76,.50),Color(.62,.74,.60),
	Color(.60,.72,.78),Color(.82,.62,.56),Color(.78,.70,.62),Color(.56,.55,.52),Color(.74,.76,.70),
	Color(.50,.66,.70),Color(.82,.52,.34),Color(.70,.60,.74),Color(.60,.59,.56),Color(.86,.80,.62)]
const TRIMS := [Color(.86,.84,.78),Color(.52,.30,.22),Color(.44,.46,.46),Color(.86,.84,.78),Color(.34,.46,.42)]
## Sheet roofs: galvanised, oxide red, blue, green.
const SHEETS := [Color(.62,.64,.64),Color(.52,.26,.20),Color(.30,.42,.56),Color(.60,.61,.60),Color(.34,.48,.40),Color(.46,.45,.42)]
const CLAY := Color(.74,.48,.37)
const SINGLE := ["kerala_veranda","laterite_cottage","tiled_house","tiled_cottage","kerala_bungalow","tf3_BLD_Home_Concrete_01"]
const DOUBLE := ["balcony_villa","townhouse"]
const HEAVY := ["kerala_veranda","coastal_shop"] # 34,000 triangles and more: only close to the line
const HEAVY_RAIL := 45.0

static func _h(p: Vector2,salt: int) -> float:
	return float(posmod(hash(Vector3i(roundi(p.x*4.0),roundi(p.y*4.0),salt)),100000))/100000.0

## Draws or places one building; returns what stands there ({} when nothing fits its kind and
## the chunk's own mapped-outline drawing should take it).
static func build(c,feature: Dictionary,rail: float) -> bool:
	var Open:=preload("res://game/open_trackside.gd")
	var b: Dictionary=feature.open
	if b.kind==Open.BLOCK:return false
	var ring: PackedVector2Array=feature.ring
	var centre:=Vector2(b.x,b.y)
	var absolute:=centre+Vector2(c.origin.x,c.origin.z)
	var face: Vector2=Open.facing(b)
	var footing:=Foundations.outline(ring,c._ground)
	if c._over_earthwork(footing):return true
	var low:=INF;var high:=-INF
	for p: Vector3 in footing:low=minf(low,p.y);high=maxf(high,p.y)
	high=maxf(high,Foundations.surface_height(c._ground,centre.x,centre.y))
	var across:=Vector2(face.y,-face.x)
	var width: float=b.d if b.front%2==0 else b.w
	var depth: float=b.w if b.front%2==0 else b.d
	var seed:=_h(absolute,1)
	var residence:={id=str(feature.id),tags=feature.tags,ring=ring,centre=centre,floor_y=high,detail={}}
	match int(b.kind):
		Open.HOUSE:
			# About half the smaller houses are the models (tiles, verandas, old concrete);
			# the rest, and whatever no model fits, are drawn.
			var fitted:={}
			if _h(absolute,2)<(.58 if b.storeys==1 else .42):fitted=fit(c,b,absolute,rail,face,width,depth)
			if not fitted.is_empty():
				Foundations.skirt(c.batch,footing,high)
				_pad(c,ring,high)
				residence.detail=fitted
				c.library.place(fitted.kind,Vector3(fitted.position.x,high,fitted.position.z),fitted.angle,fitted.scale)
			else:
				concrete_house(c,centre,across,-face,width,depth,int(b.storeys),absolute,low,high,rail)
				residence.detail={kind="open_house",front=face}
		Open.SHOP:
			var units:=maxi(1,roundi(width/5.5))
			for k in units:
				var at:=centre+across*((k+.5)/units-.5)*width
				var unit:={centre=at,along=across,out=-face,width=width/units-.04,depth=depth,low=low,high=high,storeys=int(b.storeys),
					seed=_h(absolute+Vector2(k*7,k*3),5),tamil=false,neighbours=[]}
				for n in [k-1,k+1]:
					if n>=0 and n<units:unit.neighbours.append({centre=centre+across*((n+.5)/units-.5)*width,top=1.0e6,depth=depth})
				Towns._draw(c,unit)
			residence.detail={kind="open_shop",front=face}
		Open.HALL:hall(c,b,absolute,low,high,rail)
		_:outhouse(c,b,centre,across,-face,width,depth,absolute,low,high,b.kind==Open.ANNEXE)
	c.rendered_buildings.append(residence)
	return true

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

static func _paint(colour: Color,category: float) -> Color:
	return Color(colour.r,colour.g,colour.b,category)

## The footing: laterite blocks or rubble, half of them plastered.
static func _plinth(at: Vector2) -> Color:
	var pick:=_h(at,151)
	return _paint(Color(.33,.19,.13) if pick<.45 else (Color(.30,.28,.25) if pick<.8 else Color(.36,.13,.09)),WALL)

## A window with its sunshade; the grille and frame only where the train can see them.
static func _window(c,f,cx: float,y0: float,lz: float,half: float,tall: float,normal: Vector3,glass: float,trim: Color,close: bool) -> void:
	var away:=-1.0 if lz<0 else 1.0
	Kit._face(c,f,cx-half,cx+half,y0,y0+tall,lz+away*.03,normal,Color(glass,.17,.18,GLASS))
	if not close:return
	Kit._box(c,f,cx,y0+tall+.12,y0+tall+.20,lz+away*.26,half*2+.4,.55,trim,DETAIL)
	for x in [cx-half,cx,cx+half]:Kit._box(c,f,x,y0-.04,y0+tall+.04,lz+away*.05,.07,.07,_paint(Color(.30,.24,.18),WOOD),DETAIL)
	Kit._box(c,f,cx,y0-.08,y0-.02,lz+away*.08,half*2+.2,.16,trim,DETAIL)

static func _side_window(c,f,lx: float,cz: float,y0: float,half: float,tall: float,glass: float,trim: Color,close: bool) -> void:
	var s:=signf(lx)
	c.batch.quad(MAIN,f.at(lx+s*.03,y0,cz-half),f.at(lx+s*.03,y0,cz+half),f.at(lx+s*.03,y0+tall,cz+half),f.at(lx+s*.03,y0+tall,cz-half),f.x*s,Color(glass,.17,.18,GLASS))
	if not close:return
	Kit._box(c,f,lx+s*.26,y0+tall+.12,y0+tall+.20,cz,.55,half*2+.4,trim,DETAIL)
	for z in [cz-half,cz,cz+half]:Kit._box(c,f,lx+s*.05,y0-.04,y0+tall+.04,z,.07,.07,_paint(Color(.30,.24,.18),WOOD),DETAIL)

## A concrete house on its own footprint.
static func concrete_house(c,centre: Vector2,along: Vector2,out: Vector2,width: float,depth: float,storeys: int,at: Vector2,low: float,high: float,rail: float) -> void:
	var f:=Kit.Frame.new(centre,along,out)
	var close:=rail<130.0
	var pick:=_h(at,41);var roof_pick:=_h(at,43);var mirror:=-1.0 if _h(at,47)<.5 else 1.0
	# The mapped outline is the roof's: the walls stand back under its edge.
	var eave:=clampf(minf(width,depth)*.055,.25,.55)
	var w:=width-eave*2;var d:=depth-eave*2
	var colour: Color=PAINTS[int(pick*997.0)%PAINTS.size()]
	var wall:=_paint(colour,DISTEMPER)
	var trim:=_paint(TRIMS[int(pick*7919.0)%TRIMS.size()],DISTEMPER)
	var concrete:=_paint(Color(.52,.51,.47),WALL)
	var base:=_plinth(at)
	var floor_y:=high+.42
	var tall:=3.05
	var first:=floor_y+tall
	Kit._box(c,f,0,low-.5,floor_y,0,w+.10,d+.10,base)
	# A sit-out in one front corner: the front room stands forward beside it.
	var deep:=clampf(d*.24,1.3,2.3) if d>5.4 and w>4.6 else 0.0
	var room:=w*lerpf(.46,.60,_h(at,53))
	var body_z:=deep*.5;var body_d:=d-deep
	Kit._box(c,f,0,floor_y,first,body_z,w,body_d,wall)
	if deep>0:
		Kit._box(c,f,mirror*(w-room)*.5,floor_y,first,-d*.5+deep*.5,room,deep,wall)
		var open_w:=w-room
		var px:=-mirror*(w*.5-.16)
		Kit._box(c,f,px,floor_y,first,-d*.5+.16,.26,.26,trim)
		# The sit-out's red oxide floor and its low parapet with a gap for the step.
		Kit._box(c,f,-mirror*(w-open_w)*.5,floor_y,floor_y+.03,-d*.5+deep*.5,open_w,deep,_paint(Color(.40,.13,.09),PLAIN),DETAIL)
		if close:Kit._box(c,f,-mirror*(w*.5-.06),floor_y,floor_y+.55,-d*.5+deep*.5,.10,deep,trim,DETAIL)
	# Steps to the door.
	var door_x:=-mirror*(room*.5 if deep>0 else w*.18)
	var door_z:=-d*.5+deep
	Kit._box(c,f,door_x,low-.3,floor_y-.21,-d*.5-.45,1.3,.62,base,DETAIL)
	Kit._face(c,f,door_x-.48,door_x+.48,floor_y,floor_y+2.05,door_z-.03,-f.z,_paint(Color(.27,.15,.08),WOOD))
	var upper_w:=w;var upper_z:=body_z;var upper_d:=body_d;var upper_x:=0.0
	if storeys>1:
		# The first floor covers all the house or leaves a terrace on one side.
		if _h(at,59)<.55 and w>7.0:upper_w=w*lerpf(.55,.78,_h(at,61));upper_x=mirror*(w-upper_w)*.5
		Kit._box(c,f,upper_x,first+.12,first+tall*(storeys-1),upper_z,upper_w,upper_d,wall)
	var top:=floor_y+tall*storeys
	# Slabs: the ground floor's edge all round, then the roof's.
	Kit._box(c,f,0,first-.02,first+.12,0,width,depth,concrete if storeys==1 else trim)
	# Windows by room.
	var y0:=floor_y+.95
	for level in storeys:
		var bw:=w if level==0 else upper_w;var bx:=0.0 if level==0 else upper_x
		var sill:=y0+tall*level
		var columns:=clampi(floori(bw/2.9),1,4)
		for k in columns:
			var cx:=bx+((k+.5)/columns-.5)*bw
			var glass:=_h(at+Vector2(k*3,level*5),67)
			# Front: the room beside the sit-out has its window forward.
			var z_front:=-d*.5+deep
			if level==0 and deep>0 and mirror*cx>w*.5-room+.7:z_front=-d*.5
			if not (level==0 and absf(cx-door_x)<1.25):
				_window(c,f,cx,sill,z_front,.62,1.25,-f.z,glass,trim,close)
			if k!=int(pick*31.0)%columns or level>0:
				_window(c,f,cx,sill+.05,d*.5,.52,1.15,f.z,glass,trim,close)
			elif level==0:
				Kit._face(c,f,cx+.42,cx-.42,floor_y,floor_y+2.0,d*.5+.03,f.z,_paint(Color(.24,.17,.12),WOOD))
		for s in [-1.0,1.0]:
			var side_n:=1 if upper_d<6.5 else 2
			for k in side_n:
				_side_window(c,f,bx+s*bw*.5,upper_z+((k+.5)/side_n-.5)*body_d,sill,.52,1.2,_h(at+Vector2(s*9,k*3+level),71),trim,close)
	# Damp-dark band over the plinth and a painted band at the slab, as houses here are finished.
	if close:Kit._box(c,f,0,floor_y,floor_y+.30,body_z,w+.03,body_d+.03,_paint(colour.darkened(.45),DISTEMPER),DETAIL)
	_roof(c,f,at,roof_pick,width,depth,w,d,upper_x,upper_z,upper_w,upper_d,storeys,first,top,wall,trim,concrete,mirror,close)

static func _roof(c,f,at: Vector2,pick: float,width: float,depth: float,w: float,d: float,ux: float,uz: float,uw: float,ud: float,storeys: int,first: float,top: float,wall: Color,trim: Color,concrete: Color,mirror: float,close: bool) -> void:
	var rx:=ux;var rz:=uz;var rw:=uw+.7;var rd:=ud+.7
	if storeys==1:rx=0.0;rz=0.0;rw=width;rd=depth
	else:Kit._box(c,f,rx,top,top+.13,rz,rw,rd,concrete)
	var y:=top+.12
	if pick<.27:
		# Tiles on a sloping slab: a gable along the longer side.
		_gable(c,f,rx,rz,rw+.3,rd+.3,y,clampf(minf(rw,rd)*.24,1.0,2.4),_paint(CLAY.darkened(.10+.35*_h(at,83)),TILE),wall)
		return
	if pick<.60:
		# A sheet roof on steel posts over the terrace.
		var sheet:=_paint(SHEETS[int(_h(at,79)*SHEETS.size())%SHEETS.size()],METAL)
		var lift:=lerpf(1.9,2.4,_h(at,89)) if pick<.44 else .25
		if lift>1.0:
			for sx in [-1.0,1.0]:
				for sz in [-1.0,1.0]:Kit._box(c,f,rx+sx*(rw*.5-.3),y,y+lift,rz+sz*(rd*.5-.3),.09,.09,_paint(Color(.34,.35,.35),METAL))
			_parapet(c,f,rx,rz,rw-.5,rd-.5,y,.75,wall,trim,close)
		_gable(c,f,rx,rz,rw+.5,rd+.5,y+lift,clampf(minf(rw,rd)*.13,.5,1.2),sheet,sheet if lift>1.0 else wall)
		return
	# The bare terrace: a parapet on most, a tank, a stair head, a dish.
	if pick<.88:_parapet(c,f,rx,rz,rw-.3,rd-.3,y,.55 if pick<.7 else .85,wall,trim,close)
	if not close:return
	var tx:=rx+mirror*rw*.24;var tz:=rz+rd*.22
	Kit._box(c,f,tx,y,y+.6,tz,1.2,1.2,concrete,DETAIL)
	Kit.cylinder(c.batch,MAIN,f.at(tx,y+.6,tz),.55,1.15,Color(.05,.055,.05,0) if pick<.94 else Color(.20,.30,.50,0),8,true)
	if storeys==1 and rw>6.5 and rd>6.5 and pick>.72:
		Kit._box(c,f,rx-mirror*rw*.25,y,y+2.2,rz+rd*.18,2.3,2.8,wall)
		Kit._box(c,f,rx-mirror*rw*.25,y+2.2,y+2.32,rz+rd*.18,2.8,3.3,concrete)
	elif _h(at,97)<.5:preload("res://game/house_wear.gd").dish(c.batch,f.at(rx-mirror*rw*.3,y,rz-rd*.2))

static func _parapet(c,f,x: float,z: float,w: float,d: float,y: float,tall: float,wall: Color,trim: Color,close: bool) -> void:
	for edge in [[x,z-d*.5,w,.13],[x,z+d*.5,w,.13],[x-w*.5,z,.13,d],[x+w*.5,z,.13,d]]:
		Kit._box(c,f,edge[0],y,y+tall,edge[1],edge[2],edge[3],wall)
		if close:Kit._box(c,f,edge[0],y+tall,y+tall+.07,edge[1],edge[2]+.07,edge[3]+.07,trim,DETAIL)

## Two slopes and two gable ends, the ridge along the longer side; the sheet has a
## thickness at the eaves, and the underside is there for whoever looks up at it.
static func _gable(c,f,x: float,z: float,w: float,d: float,y: float,rise: float,roof: Color,gable: Color) -> void:
	var long_x:=w>=d
	var half:=(d if long_x else w)*.5;var run:=(w if long_x else d)*.5
	var at:=func(u: float,v: float,h: float) -> Vector3:return f.at(x+(u if long_x else v),y+h,z+(v if long_x else u))
	var up:=rise/half
	for s in [-1.0,1.0]:
		var a: Vector3=at.call(-run,s*half,0.0);var b: Vector3=at.call(run,s*half,0.0)
		var r0: Vector3=at.call(-run,0.0,rise);var r1: Vector3=at.call(run,0.0,rise)
		var n: Vector3=((f.z if long_x else f.x)*s*up+Vector3.UP).normalized()
		var slope:=sqrt(half*half+rise*rise)
		c.batch.quad(MAIN,a,b,r1,r0,n,roof,[Vector2(0,0),Vector2(run*2,0),Vector2(run*2,slope),Vector2(0,slope)])
		c.batch.quad(MAIN,a,b,r1,r0,-n,Color(roof.r*.55,roof.g*.55,roof.b*.55,roof.a))
		# Fascia at the eaves.
		c.batch.quad(DETAIL,a-Vector3.UP*.12,b-Vector3.UP*.12,b+Vector3.UP*.02,a+Vector3.UP*.02,(f.z if long_x else f.x)*s,Color(roof.r*.6,roof.g*.6,roof.b*.6,PLAIN))
		var g0: Vector3=at.call(s*(run-.28),-half+.3,0.0);var g1: Vector3=at.call(s*(run-.28),half-.3,0.0);var g2: Vector3=at.call(s*(run-.28),0.0,rise-.04)
		var end: Vector3=(f.x if long_x else f.z)*s
		c.batch.triangle(MAIN,g0,g1,g2,end,gable)
		c.batch.triangle(MAIN,g0,g1,g2,-end,gable)
	c.batch.beam(DETAIL,at.call(-run,0.0,rise+.03),at.call(run,0.0,rise+.03),.2,Color(roof.r*.8,roof.g*.8,roof.b*.8,roof.a),.10)

## A shed by itself, or the lean-to kitchen and store built on to a house.
static func outhouse(c,b: Dictionary,centre: Vector2,along: Vector2,out: Vector2,width: float,depth: float,at: Vector2,low: float,high: float,annexe: bool) -> void:
	var f:=Kit.Frame.new(centre,along,out)
	var pick:=_h(at,101)
	var w:=width-.3;var d:=depth-.3
	var floor_y:=high+.12
	var tall:=2.35+.35*_h(at,103)
	var block:=pick<.34
	var colour:=Color(.50,.34,.26) if block else (PAINTS[int(pick*997.0)%PAINTS.size()] as Color).darkened(.12)
	if pick>.80:colour=Color(.50,.49,.46)
	var wall:=_paint(colour,DISTEMPER)
	var roof: Color=_paint(CLAY.darkened(.35*_h(at,107)),TILE) if pick<.5 else (_paint(Color(.47,.46,.43),PLAIN) if pick<.75 else _paint(SHEETS[int(pick*991.0)%SHEETS.size()],METAL))
	Kit._box(c,f,0,low-.4,floor_y,0,w+.08,d+.08,_plinth(at))
	Kit._box(c,f,0,floor_y,floor_y+tall,0,w,d,wall)
	Kit._face(c,f,-w*.18-.42,-w*.18+.42,floor_y,floor_y+1.95,-d*.5-.03,-f.z,_paint(Color(.25,.17,.10),WOOD))
	if w>3.0:Kit._face(c,f,w*.24-.35,w*.24+.35,floor_y+1.1,floor_y+1.75,-d*.5-.03,-f.z,Color(_h(at,109),.17,.18,GLASS))
	for s in [-1.0,1.0]:
		if d>2.6:c.batch.quad(MAIN,f.at(s*(w*.5+.03),floor_y+1.1,-.35),f.at(s*(w*.5+.03),floor_y+1.1,.35),f.at(s*(w*.5+.03),floor_y+1.75,.35),f.at(s*(w*.5+.03),floor_y+1.75,-.35),f.x*s,Color(_h(at,113),.17,.18,GLASS))
	if annexe and pick>.6:
		# A flat slab over a kitchen or a bathroom.
		Kit._box(c,f,0,floor_y+tall,floor_y+tall+.12,0,width,depth,_paint(Color(.52,.51,.47),WALL))
		return
	if maxf(width,depth)<4.2 or annexe:
		# One slope, falling to the back.
		var fall:=minf(.8,depth*.18)
		var a:=f.at(-width*.5,floor_y+tall+fall,-depth*.5-.15);var e:=f.at(width*.5,floor_y+tall+fall,-depth*.5-.15)
		var g:=f.at(width*.5,floor_y+tall+.02,depth*.5+.15);var h:=f.at(-width*.5,floor_y+tall+.02,depth*.5+.15)
		var n: Vector3=(Vector3.UP+f.z*fall/depth).normalized()
		c.batch.quad(MAIN,a,e,g,h,n,roof,[Vector2(0,0),Vector2(width,0),Vector2(width,depth),Vector2(0,depth)])
		c.batch.quad(MAIN,a,e,g,h,-n,Color(roof.r*.5,roof.g*.5,roof.b*.5,roof.a))
		Kit._box(c,f,0,floor_y+tall,floor_y+tall+fall-.02,-d*.5+.06,w,.12,wall)
		for s in [-1.0,1.0]:
			var p0:=f.at(s*w*.5,floor_y+tall,-d*.5);var p1:=f.at(s*w*.5,floor_y+tall,d*.5);var p2:=f.at(s*w*.5,floor_y+tall+fall-.03,-d*.5)
			c.batch.triangle(MAIN,p0,p1,p2,f.x*s,wall)
		return
	_gable(c,f,0,0,width+.3,depth+.3,floor_y+tall,clampf(minf(width,depth)*.26,.7,1.8),roof,wall)

## A long hall (a cashew factory, a store, a workshop, a school wing under tiles): gables side
## by side where it is wide, openings along both long walls.
static func hall(c,b: Dictionary,at: Vector2,low: float,high: float,rail: float) -> void:
	var u:=Vector2(cos(b.a),sin(b.a))
	var f:=Kit.Frame.new(Vector2(b.x,b.y),u,Vector2(-u.y,u.x))
	var pick:=_h(at,121)
	var length: float=b.w;var depth: float=b.d
	var tiled:=pick<.55
	var spans:=maxi(1,ceili(depth/(13.0 if tiled else 17.0)))
	var tall:=3.6+1.4*_h(at,127) if depth<22.0 else 4.6+1.2*_h(at,127)
	var floor_y:=high+.2
	var colour: Color=[Color(.74,.72,.64),Color(.70,.62,.46),Color(.60,.59,.55),Color(.66,.70,.66)][int(pick*97.0)%4]
	var wall:=_paint(colour,DISTEMPER)
	var trim:=_paint(Color(.50,.48,.44),WALL)
	var w:=length-1.0;var d:=depth-1.0
	Kit._box(c,f,0,low-.5,floor_y,0,w+.1,d+.1,_plinth(at))
	Kit._box(c,f,0,floor_y,floor_y+tall,0,w,d,wall)
	var roof:=_paint(CLAY.darkened(.12+.35*_h(at,131)),TILE) if tiled else _paint(SHEETS[int(pick*991.0)%SHEETS.size()],METAL)
	for k in spans:
		var z:=((k+.5)/spans-.5)*depth
		_gable(c,f,0,z,length,depth/spans,floor_y+tall,depth/spans*(.27 if tiled else .15),roof,wall)
	var bays:=maxi(2,floori(w/4.2))
	for side in [-1.0,1.0]:
		for k in bays:
			var cx:=((k+.5)/bays-.5)*w
			var lz: float=side*d*.5
			if k%5==2:
				Kit._face(c,f,cx-side*-1.2,cx+side*-1.2,floor_y-.1,floor_y+2.9,lz+side*.03,f.z*side,_paint(Color(.22,.26,.27),METAL))
				Kit._box(c,f,cx,floor_y+3.0,floor_y+3.12,lz+side*.5,3.2,1.0,trim,DETAIL)
				continue
			_window(c,f,cx,floor_y+1.3,lz,.75,1.35,f.z*side,_h(at+Vector2(k,side),137),trim,rail<130.0)
		# Buttress piers between the bays.
		for k in bays+1:Kit._box(c,f,(k/float(bays)-.5)*w,floor_y-.1,floor_y+tall-.1,side*(d*.5+.09),.36,.2,wall)
	for s in [-1.0,1.0]:
		for k in spans:
			var z:=((k+.5)/spans-.5)*depth
			_side_window(c,f,s*w*.5,z-depth/spans*.25,floor_y+1.3,.7,1.35,_h(at+Vector2(s,k),139),trim,rail<130.0)
			_side_window(c,f,s*w*.5,z+depth/spans*.25,floor_y+1.3,.7,1.35,_h(at+Vector2(k,s),149),trim,rail<130.0)
