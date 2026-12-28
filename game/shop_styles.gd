extends RefCounted
## The shop buildings of Kerala's and Tamil Nadu's towns and villages (docs/houses.md), drawn
## with the houses' pen (game/house_mesh.gd): open fronts one looks into, each with its trade,
## a painted name board (game/tamil_sign_words.gd: invented names), goods and tin awnings before
## it, a rolling shutter at night. Three forms: OLD (one or two storeys under clay tiles, the
## eave over the pavement on posts), PLAIN (the concrete shop house: sunshade slab, rooms or an
## open gallery above, often a sheet roof on posts) and NEW (panels of one colour and glass).
##
## u: centre, along, out (away from the street), width, depth, low, high, storeys, seed, tamil,
## neighbours [{centre, top, depth}]; and for mapped buildings: units (shops side by side), at
## (absolute, the seed), rail (m), road (3: a main road), town (0-1), blank (as house_styles).
const Pen := preload("res://game/house_mesh.gd")
const Styles := preload("res://game/house_styles.gd")
const Tamil := preload("res://game/tamil_towns.gd")
const Words := preload("res://game/tamil_sign_words.gd")
const SHOP := 14.0/15.0
const FIRST := 3.4   # ground floor, upper floors, parapet (m): kerala_towns.gd _top() counts on them
const UPPER := 3.1
enum {OLD,PLAIN,NEW}

static var BOARDS := Styles._linear([Color(.80,.12,.10),Color(.10,.24,.62),Color(.96,.80,.14),Color(.10,.46,.22),Color(.95,.95,.91),Color(.55,.10,.40),Color(.95,.48,.10),Color(.12,.12,.13),Color(.94,.94,.90),Color(.06,.40,.46)])
static var TARPS := Styles._linear([Color(.14,.32,.68),Color(.12,.44,.26),Color(.85,.40,.12),Color(.72,.14,.12),Color(.60,.62,.60)])
static var CRATES := Styles._linear([Color(.12,.36,.66),Color(.80,.20,.14),Color(.14,.50,.28),Color(.90,.68,.14)])
static var FRUIT := Styles._linear([Color(.90,.52,.12),Color(.78,.16,.12),Color(.40,.60,.16),Color(.92,.78,.20),Color(.44,.18,.34),Color(.62,.44,.24)])

static func top_of(u: Dictionary) -> float:
	return float(u.high)+.18+FIRST+UPPER*(int(u.storeys)-1)+.85

static func form(u: Dictionary) -> int:
	var at: Vector2=u.get("at",u.centre)
	var pick:=Styles._h(at,801)
	var town: float=u.get("town",.6)
	if u.storeys<=2 and pick<(.46 if u.storeys==1 else .22)*(1.25-town):return OLD
	if u.storeys>=2 and pick>.84-.20*town:return NEW
	return PLAIN

static func draw(c,u: Dictionary) -> int:
	var at: Vector2=u.get("at",Vector2(u.centre.x+c.origin.x,u.centre.y+c.origin.z))
	u.at=at
	var kind:=form(u)
	var pen:=Pen.new(c.batch,u.centre,u.along,u.out)
	var pick:=Styles._h(at,803)
	var tamil: bool=u.get("tamil",false)
	var rail: float=u.get("rail",60.0)
	var near:=rail<95.0;var mid:=rail<150.0
	var w: float=u.width;var d: float=u.depth;var storeys: int=u.storeys
	var units: int=u.get("units",maxi(1,roundi(w/4.6)))
	var paints: PackedColorArray=Styles.TAMIL if tamil else Styles.KERALA
	var paint:=Styles._of(paints,Styles._h(at,807))
	var second:=Styles._mate(paint,paints,Styles._h(at,809))
	var trim:=Styles._as(Styles._of(Styles.TRIMS,Styles._h(at,811)),Styles.PLASTER)
	var concrete:=Styles._as(Styles.CONCRETE,Styles.RENDER)
	pen.slot=256.0*(1+int(pick*11.9) if kind==NEW or Styles._h(at,813)<.12 else 13+int(pick*27.9))
	pen.floor_y=float(u.high)+.18
	var y:=pen.floor_y
	var top:=top_of(u)-.85
	var first:=y+FIRST
	var front:=d*.5
	# Which side walls stand free, and from what height.
	var bottom:=[-INF,float(u.low),-INF,float(u.low)]
	var x2:=Vector2(pen.x.x,pen.x.z)
	for n in u.get("neighbours",[]):
		var k:=1 if (n.centre-u.centre).dot(x2)>0 else 3
		bottom[k]=maxf(bottom[k],float(n.top))
	for k in [1,3]:
		if (int(u.get("blank",0))>>k)&1:bottom[k]=INF
	pen.box(0,float(u.low)-.5,y,0,w,d,Styles._as(Styles.CEMENT,Styles.RENDER,.8))
	var awn: float=1.1
	if kind==OLD:
		_old(pen,u,at,w,d,y,top,paint,trim,near,mid,tamil)
	else:
		pen.walls(0,y,top,0,w,d,paint,Pen.SIDES)
		pen.box(0,top,top+.12,0,w,d,concrete)
		if kind==NEW and storeys>1:_panels(pen,at,w,front,first,top,storeys,mid)
		elif storeys>1:_upper(pen,u,at,w,front,first,storeys,units,paint,second,trim,near,mid)
		# The sunshade over the shops, the boards standing on its edge.
		pen.ledge(0,0,first-.60,first-.46,front,w,awn,concrete,false)
		var lid: float=.80 if kind==NEW or pick<.7 else .45
		for e in [[0.0,-d*.5+.07,w,.14],[0.0,d*.5-.07,w,.14],[-w*.5+.07,0.0,.14,d-.28],[w*.5-.07,0.0,.14,d-.28]]:pen.walls(e[0],top+.12,top+.12+lid,e[1],e[2],e[3],second)
		var roof:=Styles._h(at,817)
		var s:={at=at,near=near,mid=mid,mirror=1.0 if pick<.5 else -1.0,storeys=storeys,town=float(u.get("town",.6))}
		if roof<(.12 if tamil else .36) and w>4.0:Styles._truss(pen,s,0,0,w-.8,d,top+.12,2.3)
		elif mid:Styles._on_roof(pen,s,0,0,w,d,top+.12,second)
	# The shops themselves.
	var bay:=w/units
	for k in units:_front(c,pen,u,at+Vector2(k*7,k*3),(k+.5)*bay-w*.5,bay,y,front,first,kind,trim,near,mid,tamil,awn)
	if kind!=OLD:_flanks(c,pen,u,at,w,d,y,top,bottom,storeys,trim,near,mid,tamil)
	return kind

## One shop: the open room, its board, awning and goods.
static func _front(c,pen,u: Dictionary,at: Vector2,x: float,bay: float,y: float,front: float,first: float,kind: int,trim: Color,near: bool,mid: bool,tamil: bool,awn: float) -> void:
	var seed:=Styles._h(at,821)
	var word:=Words.shop(Styles._h(at,823),tamil)
	var trade:=word.y
	var wide:=bay-.44
	var head:=y+2.62
	var busy: bool=int(u.get("road",0))==3 # on a main road
	var shut:=Styles._h(at,827)<(.06 if busy else .11) # to let, or closed today
	# A pier at each side stands out a little; the last one closes the row.
	for sg in ([-1.0,1.0] if mid else []):pen.ledge(0,x+sg*(bay*.5-.11),y,first-.6 if kind!=OLD else y+2.7,front,.22,.09,trim,true,Pen.SIDES)
	if shut:
		var steel:=[Color(.40,.42,.43),Color(.10,.22,.34),Color(.12,.28,.20)][int(seed*3.0)%3] as Color
		pen.plate(0,x,y+.04,head,front+.03,wide,Color(steel.r,steel.g,steel.b,Styles.SHEET),false,wide*.5)
	else:pen.plate(0,x,y+.04,head,front+.03,wide,Color(seed,(trade+.02)/16.0,minf(wide/12.0,1.0),SHOP),false,wide)
	# The board: on the slab's edge, or under the eave of an old house.
	var board:=Styles._of(BOARDS,Styles._h(at,829))
	var bw:=minf(bay-.25,6.4);var bh:=clampf(bw*.135,.50,.80)
	var by:=first-.46 if kind!=OLD else y+2.22 # an old shop's hangs at the pent roof's edge
	var off:=front+awn if kind!=OLD else front+1.62
	if kind==OLD:bw=minf(bay-.7,3.6);bh=.46
	pen.ledge(0,x,by,by+bh,off-.13,bw,.09,Styles._as(board,Styles.PLAIN_PAINT),false)
	if c.has_meta("no_signs"):pass
	elif mid or tamil or seed<.5:
		var o:=off+.02
		var a: Vector3=pen.at(x-bw*.5,by,-o);var b: Vector3=pen.at(x+bw*.5,by,-o)
		Tamil.lettering(c,a,b,b+Vector3.UP*bh,a+Vector3.UP*bh,-pen.z,word.x,board,board.get_luminance()>.35,clampf(seed,.03,.97) if not shut else 0.0)
	if kind==OLD:pass
	elif Styles._h(at,831)<(.55 if tamil else .42):
		# Tin or a tarpaulin carried on from the slab, over the goods.
		var tin:=Styles._h(at,833)<(.65 if tamil else .5)
		var cloth:=Styles._as(Styles._of(Styles.SHEETS,seed),Styles.SHEET,.9) if tin else Styles._as(Styles._of(TARPS,seed),Styles.CLOTH)
		var a0: Vector3=pen.at(x-bay*.5+.05,first-.62,-front-awn+.05);var a1: Vector3=pen.at(x+bay*.5-.05,first-.62,-front-awn+.05)
		var b0: Vector3=pen.at(x-bay*.5+.05,first-1.05,-front-1.80);var b1: Vector3=pen.at(x+bay*.5-.05,first-1.05,-front-1.80)
		var up: Vector3=(Vector3.UP-pen.z*.5).normalized()
		if tin or not preload("res://game/world_motion.gd").tarp(c.batch,c.get("materials"),a0,a1,b1,b0,up,cloth,seed): # a tarpaulin flaps in the wind (docs/world-motion.md)
			var uv:=PackedVector2Array([Vector2(0,0),Vector2(bay,0),Vector2(bay,1),Vector2(0,1)])
			pen.quad(a0,a1,b1,b0,up,cloth,uv);pen.quad(a0,a1,b1,b0,-up,Styles._as(cloth,cloth.a,.5),uv)
	# The light that falls out on the pavement, for as long as the shop is open (game/residential_lighting.gd).
	if near and not shut and c.get("library")!=null:
		if not c.library.has_meta("drawn_porches"):c.library.set_meta("drawn_porches",[])
		c.library.get_meta("drawn_porches").append({position=pen.at(x,y+2.42,-front-.75),seed=seed*.20+.40})
	if near and not shut:
		_goods(pen,at,trade,x,bay,y,front,float(u.high))
		if busy and Styles._h(at,837)<.55:
			# A painted board standing on the pavement, and sacks or tins stacked beside it.
			var bx:=x+(bay*.5-.55)*(1.0 if Styles._h(at,839)<.5 else -1.0)
			pen.box(bx,float(u.high)-.02,y+1.05,-front-1.15,.62,.09,Styles._as(board,Styles.PLAIN_PAINT),Pen.STOOD,true)
			for k in 3:pen.box(bx,y+.02+k*.24,y+.25+k*.24,-front-.60,.66-.05*k,.42,Color(.50,.46,.36,Styles.CLOTH),Pen.STOOD,true)

## What stands before a shop by day and evening, within 1.3 m of it.
static func _goods(pen,at: Vector2,trade: int,x: float,bay: float,y: float,front: float,ground: float) -> void:
	var h:=func(k: int) -> float:return Styles._h(at+Vector2(k,k*2),841)
	var side:=1.0 if h.call(0)<.5 else -1.0
	var x0:=x+side*bay*.26
	var foot:=ground-.02
	match trade:
		Words.GROCERY,Words.VEGETABLES:
			var n:=5 if trade==Words.VEGETABLES else 3
			for k in n:
				# Crates tilted to the street, heaped.
				var cx:=x0-side*(k-n*.5)*.52
				if absf(cx-x)>bay*.45:continue
				var up:=.34+.10*(k%2)
				pen.box(cx,foot,y+up,-front-.55,.48,.62,Styles._as(CRATES[int(h.call(k+3)*4.0)%4],Styles.CLOTH),Pen.STOOD,true)
				pen.box(cx,y+up,y+up+.10,-front-.55,.42,.54,Styles._as(FRUIT[int(h.call(k+9)*6.0)%6],Styles.CLOTH),Pen.STOOD,true)
			# Bananas in bunches from the lintel.
			for k in 3:
				var bx:=x-side*(bay*.18+k*.30)
				pen.drum(pen.at(bx,y+1.55,-front-.28),.12,.62,Styles._as(FRUIT[3] if h.call(k+15)<.6 else FRUIT[2],Styles.CLOTH),5,true)
				pen.bar(pen.at(bx,y+2.15,-front-.28),pen.at(bx,y+2.72,-front-.28),.02,Color(.05,.04,.03,Styles.CLOTH))
			if trade==Words.GROCERY:
				for k in 2:pen.drum(pen.at(x-side*(bay*.30-k*.5),y,-front-.45),.22,.55,Color(.52,.44,.30,Styles.CLOTH),6,true)
		Words.BAKERY,Words.MEDICAL,Words.MOBILE:
			if h.call(1)<.6:
				# A tall cooler with a lit door, red or blue: no name on it.
				var body:=Color(.55,.05,.04,Styles.PLAIN_PAINT) if h.call(2)<.5 else Color(.05,.14,.42,Styles.PLAIN_PAINT)
				pen.box(x0,y,y+1.85,-front-.36,.62,.60,body,Pen.STOOD,true)
				pen.plate(0,x0,y+.25,y+1.55,front+.67,.50,Styles._glass(.18,2),true)
			else:
				pen.box(x0,foot,y+.95,-front-.42,1.0,.5,Color(.42,.42,.40,Styles.METAL),Pen.STOOD,true)
				pen.box(x0,y+.95,y+1.35,-front-.42,.96,.46,Styles._glass(.3,2),Pen.STOOD,true)
		Words.TEXTILE:
			for k in 7:
				var cx:=x+(k-3)*.42
				if absf(cx-x)>bay*.45:break
				var cc:=Color(h.call(k+20),h.call(k+30),h.call(k+40)).srgb_to_linear()
				var hang:=y+2.35
				for f in [0,2]:pen.plate(f,cx,hang-lerpf(.7,1.15,h.call(k+50)),hang,front+.42 if f==0 else -front-.40,.36,Color(cc.r,cc.g,cc.b,Styles.CLOTH),true)
			pen.bar(pen.at(x-bay*.45,y+2.38,-front-.41),pen.at(x+bay*.45,y+2.38,-front-.41),.03,Color(.3,.3,.3,Styles.METAL))
		Words.HARDWARE:
			for k in 5:
				var pipe:=Color(.50,.50,.46,Styles.PLAIN_PAINT) if k%2==0 else Color(.05,.05,.05,Styles.PLAIN_PAINT)
				pen.bar(pen.at(x0+side*k*.10,foot,-front-.55),pen.at(x0+side*k*.10+.25,y+2.5,-front-.08),.07,pipe)
			for k in 3:pen.drum(pen.at(x-side*(bay*.12+k*.42),y,-front-.4),.17,.36+.2*(k%2),Styles._as(CRATES[int(h.call(k+60)*4.0)%4],Styles.CLOTH),7,true)
			if h.call(5)<.5:pen.drum(pen.at(x-side*bay*.34,y,-front-.65),.5,1.0,Color(.012,.013,.014,Styles.CLOTH),8,true)
		Words.HOTEL:
			# The tea counter by the door: samovar, glass case.
			pen.box(x0,foot,y+.92,-front-.40,1.15,.60,Color(.44,.43,.40,Styles.METAL),Pen.STOOD,true)
			pen.drum(pen.at(x0-side*.30,y+.92,-front-.40),.16,.50,Color(.55,.40,.20,Styles.METAL),8,true)
			pen.box(x0+side*.25,y+.92,y+1.40,-front-.40,.5,.42,Styles._glass(.22,2),Pen.STOOD,true)
			for k in 2:pen.box(x-side*(bay*.20+k*.7),y+.40,y+.45,-front-.65,.6,.28,Styles._as(Styles.TIMBER,Styles.WOOD),Pen.FULL,true)
			for k in 4:pen.box(x-side*(bay*.20+(k/2)*.7)+(k%2-.5)*.5,foot,y+.40,-front-.65,.05,.24,Styles._as(Styles.TIMBER,Styles.WOOD),Pen.SIDES,true)
		_:
			pen.box(x0,foot,y+.42,-front-.45,1.1,.35,Styles._as(Styles.TIMBER,Styles.WOOD),Pen.STOOD,true)

## Clay tiles over plastered brick, the front slope carried over the pavement on posts.
static func _old(pen,u: Dictionary,at: Vector2,w: float,d: float,y: float,top: float,paint: Color,trim: Color,near: bool,mid: bool,tamil: bool) -> void:
	pen.walls(0,y,top-.1,0,w,d,paint,Pen.SIDES)
	var roof:=Styles._as(Styles._of(Styles.CLAY,Styles._h(at,851)),Styles.TILE,lerpf(.62,.95,Styles._h(at,853)))
	if Styles._h(at,857)<.22:roof=Styles._as(Styles._of(Styles.SHEETS,Styles._h(at,859)),Styles.SHEET,.8)
	var s:={at=at,near=near,mid=mid}
	var rise:=clampf(d*.5*.52,1.2,3.4)
	Styles._gable(pen,0,0,w+.1,d+.9,top-.1,rise,roof,Styles._as(paint,Styles.PLASTER),.05,true,s)
	if u.storeys>1:
		# A timber gallery or shuttered windows over the shops.
		var n:=maxi(2,roundi(w/1.9))
		for k in n:pen.plate(0,lerpf(-w*.5,w*.5,(k+.5)/n),y+FIRST+.75,y+FIRST+2.05,d*.5+.03,.95,Styles._glass(Styles._h(at+Vector2(k,1),861),1),false,1.0)
		if near:pen.ledge(0,0,y+FIRST+.60,y+FIRST+.70,d*.5,w,.14,trim)
	# The pent roof on posts.
	var lo:=y+2.36;var hi:=y+3.22
	var a: Vector3=pen.at(-w*.5,lo,-d*.5-1.55);var b: Vector3=pen.at(w*.5,lo,-d*.5-1.55)
	var e: Vector3=pen.at(w*.5,hi,-d*.5);var g: Vector3=pen.at(-w*.5,hi,-d*.5)
	var up: Vector3=(Vector3.UP-pen.z*.5).normalized()
	var skin:=roof if Styles._h(at,863)<.6 else Styles._as(Styles._of(Styles.SHEETS,Styles._h(at,867)),Styles.SHEET,.85)
	var uv:=PackedVector2Array([Vector2(0,0),Vector2(w,0),Vector2(w,1.7),Vector2(0,1.7)])
	pen.quad(a,b,e,g,up,skin,uv)
	pen.quad(a-Vector3.UP*.06,b-Vector3.UP*.06,e-Vector3.UP*.06,g-Vector3.UP*.06,-up,Styles._as(skin,Styles.WOOD,.4))
	if mid:
		var posts:=maxi(2,roundi(w/2.8)+1)
		for k in posts:pen.box(lerpf(-w*.5+.12,w*.5-.12,k/float(posts-1)),float(u.low)-.1,lo-.02,-d*.5-1.42,.12,.12,Styles._as(Styles.TIMBER,Styles.WOOD) if not tamil else trim,Pen.SIDES)
	# The ends.
	for f in [1,3]:
		if (int(u.get("blank",0))>>f)&1:continue
		pen.plate(f,d*.12,y+1.1,y+2.1,w*.5+.03,.8,Styles._glass(Styles._h(at,869+f),1))
	pen.plate(2,-w*.2,y,y+2.0,d*.5+.03,.9,Styles._as(Styles.TIMBER,Styles.WOOD))
	pen.plate(2,w*.2,y+1.0,y+2.0,d*.5+.03,.9,Styles._glass(Styles._h(at,873),1))

## Upper floors of a concrete shop house: windows under sunshades, or an open gallery.
static func _upper(pen,u: Dictionary,at: Vector2,w: float,front: float,first: float,storeys: int,units: int,paint: Color,second: Color,trim: Color,near: bool,mid: bool) -> void:
	var gallery:=Styles._h(at,881)<.34
	var n:=maxi(1,roundi(w/2.5))
	var white:=Styles._as(Styles.TRIMS[0],Styles.PLASTER,.92)
	var band:=Styles._as(second,Styles.PLASTER)
	for level in range(1,storeys):
		var base:=first+UPPER*(level-1)
		if gallery:
			# Stands out over the sunshade: floor, rail wall, posts, the doors behind in shade.
			pen.ledge(0,0,base-.10,base+.04,front,w,1.05,white,false)
			pen.ledge(0,0,base+.04,base+.92,front+.95,w,.10,band,false)
			if level==storeys-1:pen.ledge(0,0,base+UPPER-.10,base+UPPER+.05,front,w,1.15,white,false)
			for k in n+1:
				if mid:pen.ledge(0,lerpf(-w*.5+.11,w*.5-.11,k/float(n)),base+.92,base+UPPER-.1,front+.90,.18,.18,band,true,Pen.SIDES)
			for k in n:
				var x:=lerpf(-w*.5,w*.5,(k+.5)/n)
				pen.plate(0,x-.35,base+.04,base+2.1,front+.03,.8,Styles._as(Styles.TIMBER,Styles.WOOD))
				pen.plate(0,x+.55,base+.95,base+2.1,front+.03,.85,Styles._glass(Styles._h(at+Vector2(k,level),883)))
			continue
		if mid:pen.ledge(0,0,base-.08,base+.06,front,w,.10,white)
		for k in n:
			var x:=lerpf(-w*.5,w*.5,(k+.5)/n)
			var seed:=Styles._h(at+Vector2(k,level),887)
			pen.plate(0,x,base+.9,base+2.25,front+.03,1.35,Styles._glass(seed,0 if at.x>at.y or seed<.7 else 2),false,2.0)
			if mid:pen.ledge(0,x,base+2.36,base+2.44,front,1.75,.55,white)
			if near and seed>.80:
				# An air conditioner on its bracket under the window.
				pen.ledge(0,x,base+.22,base+.78,front+.06,.84,.30,Color(.62,.62,.58,Styles.PLAIN_PAINT))
				pen.plate(0,x-.08,base+.27,base+.73,front+.37,.50,Color(.05,.05,.05,Styles.PLAIN_PAINT),true)

## A front of coloured panels with bands of glass.
static func _panels(pen,at: Vector2,w: float,front: float,first: float,top: float,storeys: int,mid: bool) -> void:
	var pick:=Styles._h(at,891)
	var panel:=Styles._as(Styles._of(Styles.ACCENTS if pick<.6 else BOARDS,Styles._h(at,893)),Styles.PLAIN_PAINT)
	pen.ledge(0,0,first+.10,top+1.05,front,w,.30,panel,false)
	var glass:=w*lerpf(.45,.85,Styles._h(at,897))
	var x:=(w-glass)*.5*(1.0 if pick<.5 else -1.0)*.8
	for level in range(1,storeys):
		var base:=first+UPPER*(level-1)
		pen.plate(0,x,base+.55,base+2.65,front+.33,glass-.3,Styles._glass(Styles._h(at+Vector2(level,2),899),2),false,maxf(2.0,roundf(glass/1.2)))
	if mid:
		for sg in [-1.0,1.0]:pen.ledge(0,sg*(w*.5-.2),first-.5,top+1.2,front,.4,.46,Styles._as(Styles.TRIMS[0],Styles.PLASTER),false)

## Side and back walls left standing free: small windows, or a painted advert.
static func _flanks(c,pen,u: Dictionary,at: Vector2,w: float,d: float,y: float,top: float,bottom: Array,storeys: int,trim: Color,near: bool,mid: bool,tamil: bool) -> void:
	for f in [1,3]:
		var from: float=bottom[f]
		if top-from<2.4:continue
		if Styles._h(at+Vector2(f,0),901)<.38 and top-from>4.2 and d>5.0:
			var wide:=minf(d-1.4,7.5);var tall:=minf(top-from-1.2,wide*.42)
			var share:=Styles._h(at+Vector2(f,3),903)
			var field:=Styles._of(BOARDS,share)
			var y0:=top-.7-tall
			pen.plate(f,0,y0,y0+tall,w*.5+.02,wide,Styles._as(field,Styles.PLAIN_PAINT))
			var n: Vector3=pen.x*(1.0 if f==1 else -1.0)
			var a: Vector3=pen.at((w*.5+.05)*(1.0 if f==1 else -1.0),y0+tall*.24,-wide*.46);var b: Vector3=pen.at((w*.5+.05)*(1.0 if f==1 else -1.0),y0+tall*.24,wide*.46)
			var index: int=Words.ADVERTS[int(share*313.0)%Words.ADVERTS.size()] if tamil else Words.shop(share,false).x
			var up:=Vector3.UP*minf(tall*.55,wide*.15)
			if not c.has_meta("no_signs"):Tamil.lettering(c,a,b,b+up,a+up,n,index,field,field.get_luminance()>.35)
			continue
		var count:=1 if d<7.0 else 2
		for level in storeys:
			var sill:=y+(1.35 if level==0 else FIRST+UPPER*(level-1)+.95)
			if sill<from+.3:continue
			for k in count:
				var z:=lerpf(-d*.5,d*.5,(k+.5)/count)
				pen.plate(f,z,sill,sill+1.1,w*.5+.03,.95,Styles._glass(Styles._h(at+Vector2(level*2+f,k),907)))
				if mid:pen.ledge(f,z,sill+1.2,sill+1.28,w*.5,1.3,.42,trim)
	if (int(u.get("blank",0))>>2)&1:return
	var n2:=maxi(1,roundi(w/3.6))
	for level in storeys:
		for k in n2:
			var sill:=y+(1.2 if level==0 else FIRST+UPPER*(level-1)+.95)
			pen.plate(2,lerpf(-w*.5,w*.5,(k+.5)/n2),sill,sill+1.1,d*.5+.03,1.0,Styles._glass(Styles._h(at+Vector2(level,k),911)))
	if near:
		for sg in [-1.0,1.0]:pen.ledge(2,sg*(w*.5-.3),y,top,d*.5,.11,.11,Color(.60,.60,.56,Styles.PLAIN_PAINT),true,Pen.SIDES)
