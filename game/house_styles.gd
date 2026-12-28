extends RefCounted
## What the houses, flats and offices beside the line look like (docs/houses.md): families by
## region, age, size and surroundings, each drawn to a footprint. Nothing here is surveyed: the
## place, size and heading come from the data, the look from here, the same at every visit.
## Storeys are 3 m; a door is 2.1 m, a sill 0.9 m, a lintel 2.2 m.
##
## Kerala: TILED (the old house: laterite or plaster under clay tiles, a veranda), SLAB (the
## concrete house of the 1980s and 1990s: sunshades, a sit-out, now often a sheet roof on posts
## over the terrace), SLOPED (from about 1995: tiles on sloping slabs, cross gables), BOX
## (today's villa: white and grey boxes, stone, wide glass), SMALL (block and laterite).
## Tamil Nadu: PLAIN (flat roof, open stair, strong colours), VILLAGE (thinnai under tiles or
## thatch), ROW (wall to wall). Both: LODGE (three and four storeys), TOWER (flats), OFFICE.
##
## Leaves s.porch: where the lamp by the door hangs (game/residential_lighting.gd).
##
## s: w, d (m, front and depth), storeys, low, high (ground, m), at (absolute position: the seed),
## wing (part of a bigger house drawn with the same `at`: no sit-out, nothing on its roof),
## rail (m to the line), blank (bit k: face k stands against a neighbour), town 0-1, tamil.
const Pen := preload("res://game/house_mesh.gd")

enum {TILED,SLAB,SLOPED,BOX,SMALL,PLAIN,VILLAGE,ROW,LODGE,TOWER,OFFICE}
const NAMES := ["tiled","slab","sloped","box","small","plain","village","row","lodge","tower","office"]
const STOREY := 3.0
const NEAR := 80.0    # every part to this far from the line
const FAR := 135.0    # beyond: windows are drawn by the shader, small parts left out

const CLOTH := 0.0
const RENDER := 1.0/15.0
const TILE := 2.0/15.0
const METAL := 3.0/15.0
const STONE := 6.0/15.0
const SHEET := 7.0/15.0
const PLAIN_PAINT := 8.0/15.0
const WOOD := 9.0/15.0
const PLASTER := 10.0/15.0
const PANE := 12.0/15.0

## As the eye sees them (sRGB); turned to the linear values the shader wants once, at load.
static var KERALA := _linear([Color(.93,.92,.87),Color(.95,.93,.84),Color(.94,.88,.72),Color(.90,.92,.90),Color(.95,.84,.60),Color(.80,.88,.76),
	Color(.74,.84,.90),Color(.90,.68,.72),Color(.86,.62,.68),Color(.90,.64,.50),Color(.93,.90,.80),Color(.72,.80,.62),Color(.84,.80,.90),Color(.91,.91,.88),Color(.96,.78,.44),Color(.62,.78,.80)])
static var OLD := _linear([Color(.90,.88,.80),Color(.88,.84,.72),Color(.92,.76,.76),Color(.78,.84,.80),Color(.92,.84,.58),Color(.72,.80,.86),Color(.86,.80,.74)])
static var MODERN := _linear([Color(.93,.93,.91),Color(.88,.87,.83),Color(.95,.94,.90),Color(.78,.78,.76),Color(.90,.86,.76),Color(.93,.93,.91),Color(.84,.80,.72)])
static var ACCENTS := _linear([Color(.30,.31,.33),Color(.62,.26,.16),Color(.80,.56,.18),Color(.42,.30,.22),Color(.36,.44,.44),Color(.52,.52,.50),Color(.70,.36,.20),Color(.44,.50,.30)])
static var TAMIL := _linear([Color(.36,.72,.76),Color(.90,.52,.66),Color(.68,.82,.42),Color(.96,.66,.34),Color(.66,.56,.84),Color(.97,.86,.42),Color(.46,.62,.88),Color(.82,.80,.76),
	Color(.70,.69,.66),Color(.94,.93,.88),Color(.92,.56,.46),Color(.58,.82,.70),Color(.96,.92,.78),Color(.80,.34,.40),Color(.90,.80,.62)])
static var TRIMS := _linear([Color(.95,.94,.90),Color(.56,.24,.16),Color(.94,.93,.88),Color(.40,.42,.42),Color(.93,.92,.86),Color(.70,.42,.24),Color(.36,.50,.46)])
## Roof sheets from new to old: grey, white, the blue, green and brick red of coated steel.
static var SHEETS := _linear([Color(.66,.68,.68),Color(.36,.46,.42),Color(.30,.44,.62),Color(.60,.26,.20),Color(.80,.81,.80),Color(.40,.42,.43),Color(.27,.40,.34),Color(.56,.57,.56),Color(.46,.24,.20)])
static var CLAY := _linear([Color(.80,.47,.35),Color(.70,.40,.30),Color(.76,.52,.42),Color(.62,.36,.28)])
static var ROOF_TILES := _linear([Color(.72,.40,.30),Color(.50,.34,.28),Color(.44,.44,.45),Color(.66,.30,.24),Color(.56,.42,.34)])
static var STONES := _linear([Color(.46,.42,.38),Color(.58,.50,.40),Color(.36,.36,.37),Color(.62,.56,.48),Color(.44,.34,.28)])
static var LATERITE := Color(.51,.355,.275).srgb_to_linear()
static var CEMENT := Color(.66,.65,.61).srgb_to_linear()
static var CONCRETE := Color(.76,.75,.71).srgb_to_linear()
static var OXIDE := Color(.56,.24,.19).srgb_to_linear()
static var SHEER := Color(1,.24,.25,4.0/15.0) # glass with no room behind it: the shader never lights a red of 1
static var THATCH := Color(.36,.27,.15,CLOTH)
static var STEEL := Color(.55,.57,.57).srgb_to_linear()
static var TIMBER := Color(.38,.24,.15).srgb_to_linear()

static func _linear(list: Array) -> PackedColorArray:
	var out:=PackedColorArray()
	for c: Color in list:out.append(c.srgb_to_linear())
	return out

static func _h(p: Vector2,salt: int) -> float:
	return float(posmod(hash(Vector3i(roundi(p.x*4.0),roundi(p.y*4.0),salt)),100000))/100000.0

static func _of(list: PackedColorArray,share: float) -> Color:
	return list[int(share*7919.0)%list.size()]

static func _as(c: Color,category: float,light: float=1.0) -> Color:
	return Color(c.r*light,c.g*light,c.b*light,category)

## Which family stands here. `kind` is the data's idea of its use (game/open_trackside.gd).
static func family(s: Dictionary) -> int:
	var at: Vector2=s.at
	var pick:=_h(at,301)
	var area: float=s.w*s.d
	if int(s.storeys)>=5:return TOWER
	if int(s.storeys)>=3 and area>105.0:return LODGE
	if s.get("tamil",false):
		if s.get("village",false):return VILLAGE if pick<(.62 if s.storeys==1 else .0) else (ROW if minf(s.w,s.d)<6.6 and pick<.85 else PLAIN)
		return ROW if s.w<6.4 and pick<.45 and s.storeys<3 else PLAIN
	if minf(s.w,s.d)<4.4 or area<34.0:return SMALL
	# Whole lanes are of an age: a slow drift over about 150 m leans the choice.
	var age:=_drift(at/150.0)
	var town: float=s.town
	if int(s.storeys)==1:
		var tiled:=clampf(.40+(age-.5)*.5-town*.28,.08,.62)
		if area<62.0 and pick<.30:return SMALL
		if pick<.10+tiled:return TILED
		if pick>.93-.06*(1.0-age):return BOX
		if pick>.80:return SLOPED
		return SLAB
	if pick<.07+(age-.5)*.12:return TILED
	if pick<.30+(1.0-age)*.10:return BOX
	if pick<.52:return SLOPED
	return SLAB

## Smooth 0..1 over one unit.
static func _drift(q: Vector2) -> float:
	var c:=q.floor();var f:=q-c
	f=f*f*(Vector2(3,3)-2.0*f)
	return lerpf(lerpf(_h(c,307),_h(c+Vector2(1,0),307),f.x),lerpf(_h(c+Vector2(0,1),307),_h(c+Vector2(1,1),307),f.x),f.y)

## Draws a building of `kind` (or the family the place calls for) and returns the family.
static func draw(batch,centre: Vector2,along: Vector2,out: Vector2,s: Dictionary,kind: int=-1) -> int:
	if kind<0:kind=family(s)
	var pen:=Pen.new(batch,centre,along,out)
	var at: Vector2=s.at
	# Today's villas and one house in six are freshly painted (scenery_architecture.gdshader).
	pen.slot=256.0*(1+int(_h(at,311)*11.9) if kind==BOX or kind==OFFICE or _h(at,309)<.16 else 13+int(_h(at,311)*27.9))
	s.mirror=-1.0 if _h(at,313)<.5 else 1.0
	s.near=s.rail<NEAR;s.mid=s.rail<FAR
	match kind:
		TILED:_tiled(pen,s)
		SLAB:_slab(pen,s)
		SLOPED:_sloped(pen,s)
		BOX:_villa(pen,s)
		SMALL:_small(pen,s)
		PLAIN:_plain(pen,s)
		VILLAGE:_village(pen,s)
		ROW:_row(pen,s)
		LODGE:_lodge(pen,s)
		TOWER:_tower(pen,s)
		_:_office(pen,s)
	return kind

# --- parts ---------------------------------------------------------------------------

static func _blank(s: Dictionary,face: int) -> bool:
	return (int(s.get("blank",0))>>face)&1==1

static func _glass(seed: float,kind: int=0) -> Color:
	return Color(seed,kind*.5,0,PANE)

## The seed of a home's room k (the shader lights it while the hour's share of lit rooms is above
## the seed): most homes have one to three rooms lit in the evening, few late at night.
static func _room(at: Vector2,k: int,salt: int) -> float:
	var pick:=_h(at+Vector2(k*3,k*2),salt)
	var seed:=0.0
	if k==int(_h(at,929)*3.0) or pick<.30:seed=lerpf(.46,.62,fposmod(pick*7.3,1.0)) # out between about ten and midnight
	elif pick<.35:seed=lerpf(.05,.38,fposmod(pick*17.0,1.0))                       # burns all night
	else:return lerpf(.80,1.0,pick)
	return _lit(seed)

## The seed nearest above one whose lamp the shader does not leave off.
static func _lit(seed: float) -> float:
	while fposmod(seed*61.7+.31,1.0)<.32:seed+=.0045
	return seed

## A second colour beside `paint`: nearly always white or a paler or deeper tone of it.
static func _mate(paint: Color,list: PackedColorArray,share: float) -> Color:
	if share<.36:return paint
	if share<.66:return TRIMS[0]
	if share<.80:return paint.lerp(Color(.88,.86,.80),.6)
	if share<.93:return Color(paint.r*.62,paint.g*.62,paint.b*.62)
	return _of(list,fposmod(share*31.0,1.0))

## A row of windows along a wall between u0 and u1, with a sunshade over each (shade > 0).
static func _windows(pen,s: Dictionary,face: int,u0: float,u1: float,y: float,off: float,count: int,wide: float,tall: float,kind: int,salt: int,trim: Color,shade: float=.5,skip: float=INF) -> void:
	if _blank(s,face):return
	for k in count:
		var u:=lerpf(u0,u1,(k+.5)/count)
		if absf(u-skip)<wide*.5+.75:continue
		var seed:=_room(s.at,k+face*3+int(y)%7,salt)
		pen.plate(face,u,y,y+tall,off+.03,wide,_glass(seed,kind),false,maxf(1.0,roundf(wide/.62)))
		if not s.mid:continue
		if shade>0:pen.ledge(face,u,y+tall+.10,y+tall+.18,off,wide+.36,shade,trim)
		if s.near:pen.ledge(face,u,y-.09,y-.02,off,wide+.16,.10,trim)

static func _door(pen,face: int,u: float,y: float,off: float,wide: float=.95,colour: Color=TIMBER) -> void:
	pen.plate(face,u,y,y+2.1,off+.03,wide,_as(colour,WOOD))

## Steps up to a floor.
static func _steps(pen,u: float,front: float,low: float,floor_y: float,wide: float,colour: Color) -> void:
	var rise:=floor_y-low
	pen.box(u,low-.3,floor_y-rise*.36,front-.18,wide,.40,colour,Pen.STOOD,true)
	pen.box(u,low-.3,floor_y-rise*.70,front-.52,wide+.1,.36,colour,Pen.STOOD,true)

## Two slopes and their gables, the ridge along x (or along z). `gable`: what fills the ends
## (alpha 0: open). `under`: colour of the underside.
static func _gable(pen,x: float,z: float,w: float,d: float,y: float,rise: float,roof: Color,gable: Color,inset: float,ridge_x: bool,s: Dictionary,thick: float=.09,closed: bool=true) -> void:
	var half:=(d if ridge_x else w)*.5;var run:=(w if ridge_x else d)*.5
	var slope:=sqrt(half*half+rise*rise)
	var under:=_as(roof,WOOD if roof.a==TILE else SHEET,.42)
	for sg in [-1.0,1.0]:
		var a: Vector3;var b: Vector3;var r0: Vector3;var r1: Vector3;var n: Vector3;var face: Vector3
		if ridge_x:
			a=pen.at(x-run,y,z+sg*half);b=pen.at(x+run,y,z+sg*half);r0=pen.at(x-run,y+rise,z);r1=pen.at(x+run,y+rise,z);face=pen.z*sg
		else:
			a=pen.at(x+sg*half,y,z-run);b=pen.at(x+sg*half,y,z+run);r0=pen.at(x,y+rise,z-run);r1=pen.at(x,y+rise,z+run);face=pen.x*sg
		n=(face*rise/half+Vector3.UP).normalized()
		pen.quad(a,b,r1,r0,n,roof,PackedVector2Array([Vector2(0,0),Vector2(run*2,0),Vector2(run*2,slope),Vector2(0,slope)]))
		var t:=Vector3.UP*thick
		pen.quad(a-t,b-t,r1-t,r0-t,-n,under)
		if s.mid:pen.quad(a-t,b-t,b,a,face,_as(roof,PLAIN_PAINT,.62),PackedVector2Array(),true)
		if not closed:continue
		var g0: Vector3;var g1: Vector3;var g2: Vector3;var end: Vector3
		if ridge_x:
			g0=pen.at(x+sg*(run-inset),y-thick,z-half+.05);g1=pen.at(x+sg*(run-inset),y-thick,z+half-.05);g2=pen.at(x+sg*(run-inset),y+rise-thick-.02,z);end=pen.x*sg
		else:
			g0=pen.at(x-half+.05,y-thick,z+sg*(run-inset));g1=pen.at(x+half-.05,y-thick,z+sg*(run-inset));g2=pen.at(x,y+rise-thick-.02,z+sg*(run-inset));end=pen.z*sg
		pen.triangle(g0,g1,g2,end,gable)
		if inset>.3:pen.triangle(g0,g1,g2,-end,gable)
	if s.mid:
		if ridge_x:pen.bar(pen.at(x-run,y+rise+.03,z),pen.at(x+run,y+rise+.03,z),.24,_as(roof,roof.a if roof.a==TILE else METAL,.78),.10)
		else:pen.bar(pen.at(x,y+rise+.03,z-run),pen.at(x,y+rise+.03,z+run),.24,_as(roof,roof.a if roof.a==TILE else METAL,.78),.10)

## Four slopes. The ridge runs along the longer side; `gablet` lifts small gables at its ends.
static func _hip(pen,x: float,z: float,w: float,d: float,y: float,rise: float,roof: Color,s: Dictionary,gablet: float=0.0,wall: Color=Color(0,0,0,0)) -> void:
	var long_x:=w>=d
	var run:=(w if long_x else d)*.5;var half:=(d if long_x else w)*.5
	var ridge:=maxf(run-half,0.0)
	if gablet>0:ridge+=(run-ridge)*gablet
	var put:=func(u: float,v: float,h: float) -> Vector3:return pen.at(x+(u if long_x else v),y+h,z+(v if long_x else u))
	var ux: Vector3=pen.x if long_x else pen.z;var vz: Vector3=pen.z if long_x else pen.x
	var under:=_as(roof,WOOD if roof.a==TILE else SHEET,.42)
	var slope:=sqrt(half*half+rise*rise)
	var t:=Vector3.UP*.09
	var cut:=rise*(1.0-gablet) # where the end slopes meet the gablet
	for sg in [-1.0,1.0]:
		var a: Vector3=put.call(-run,sg*half,0.0);var b: Vector3=put.call(run,sg*half,0.0)
		var n: Vector3=(vz*sg*rise/half+Vector3.UP).normalized()
		if gablet>0:
			# The long slope in two: a trapezium to the gablets' foot, then a full strip to the ridge.
			var v1:=half*gablet
			var m0: Vector3=put.call(-ridge,sg*v1,cut);var m1: Vector3=put.call(ridge,sg*v1,cut)
			pen.quad(a,b,m1,m0,n,roof,PackedVector2Array([Vector2(0,0),Vector2(run*2,0),Vector2(run+ridge,slope*.7),Vector2(run-ridge,slope*.7)]))
			pen.quad(m0,m1,put.call(ridge,0.0,rise),put.call(-ridge,0.0,rise),n,roof,PackedVector2Array([Vector2(0,0),Vector2(ridge*2,0),Vector2(ridge*2,1),Vector2(0,1)]))
			var gx: float=sg*(ridge-.12)
			pen.triangle(put.call(gx,-v1,cut),put.call(gx,v1,cut),put.call(gx,0.0,rise-.03),ux*sg,wall)
		else:
			pen.quad(a,b,put.call(ridge,0.0,rise),put.call(-ridge,0.0,rise),n,roof,PackedVector2Array([Vector2(0,0),Vector2(run*2,0),Vector2(run+ridge,slope),Vector2(run-ridge,slope)]))
		var e0: Vector3=put.call(sg*run,-half,0.0);var e1: Vector3=put.call(sg*run,half,0.0)
		var span:=run-ridge
		var top:=cut if gablet>0 else rise
		var m: Vector3=(ux*sg*top/maxf(span,.1)+Vector3.UP).normalized()
		if gablet>0:pen.quad(e0,e1,put.call(sg*ridge,half*gablet,cut),put.call(sg*ridge,-half*gablet,cut),m,roof,PackedVector2Array([Vector2(0,0),Vector2(half*2,0),Vector2(half*1.3,span),Vector2(half*.7,span)]))
		else:pen.triangle(e0,e1,put.call(sg*ridge,0.0,rise),m,roof,PackedVector2Array([Vector2(0,0),Vector2(half*2,0),Vector2(half,span),Vector2(half,span)]))
		if s.mid:
			pen.quad(a-t,b-t,b,a,vz*sg,_as(roof,PLAIN_PAINT,.62),PackedVector2Array(),true)
			pen.quad(e0-t,e1-t,e1,e0,ux*sg,_as(roof,PLAIN_PAINT,.62),PackedVector2Array(),true)
			if s.near and roof.a==TILE:
				for q in [-1.0,1.0]:pen.bar(put.call(sg*run,q*half,.04),put.call(sg*ridge,q*half*gablet,top+.04),.20,_as(roof,TILE,.8),.09)
	pen.quad(put.call(-run,-half,-.09),put.call(run,-half,-.09),put.call(run,half,-.09),put.call(-run,half,-.09),Vector3.DOWN,under)
	if s.mid and ridge>.3:pen.bar(put.call(-ridge,0.0,rise+.03),put.call(ridge,0.0,rise+.03),.24,_as(roof,roof.a if roof.a==TILE else METAL,.78),.10)

## The sheet roof on steel posts that keeps the rain off a terrace, wide over its walls.
static func _truss(pen,s: Dictionary,x: float,z: float,w: float,d: float,y: float,lift: float,salt: int=0) -> void:
	var at: Vector2=s.at
	var sheet:=_as(_of(SHEETS,_h(at,331+salt)),SHEET,lerpf(.72,1.0,_h(at,333+salt)))
	var over:=.85
	var W:=w+over*2;var D:=d+over*2
	var ridge_x:=W>=D
	var rise:=clampf(minf(W,D)*lerpf(.13,.19,_h(at,337+salt)),.8,2.0)
	var form:=_h(at,347+salt)
	var post:=_as(STEEL,METAL,.62)
	var top:=y+lift
	var along:=maxi(2,ceili((w if ridge_x else d)/4.2)+1)
	for k in along:
		for sg in [-1.0,1.0]:
			var u:=lerpf(-.5,.5,k/float(along-1))*((w if ridge_x else d)-.3);var v: float=sg*((d if ridge_x else w)*.5-.15)
			pen.box(x+(u if ridge_x else v),y,top,z+(v if ridge_x else u),.09,.09,post,Pen.SIDES)
		if s.near:
			# A truss over each pair of posts: tie and king post.
			var u2:=lerpf(-.5,.5,k/float(along-1))*((w if ridge_x else d)-.3);var r:=(D if ridge_x else W)*.5-.15
			var a: Vector3=pen.at(x+(u2 if ridge_x else -r),top-.06,z+(-r if ridge_x else u2));var b: Vector3=pen.at(x+(u2 if ridge_x else r),top-.06,z+(r if ridge_x else u2))
			pen.bar(a,b,.06,post)
			for q in [.25,.5,.75]:pen.bar(a.lerp(b,q),a.lerp(b,q)+Vector3.UP*(rise*(1.0-absf(q-.5)*2.0)-.1),.05,post)
	if form<.30:_hip(pen,x,z,W,D,top,rise,sheet,s)
	else:_gable(pen,x,z,W,D,top,rise,sheet,_as(sheet,SHEET,.80),over*.55,ridge_x,s,.05,form<.80)

static func _parapet(pen,s: Dictionary,x: float,z: float,w: float,d: float,y: float,tall: float,wall: Color,cap: Color,rails: bool=false) -> void:
	# The terrace inside is bare grey concrete, whatever the colour of its edge.
	var e0:=w*.5-.12;var e1:=d*.5-.12
	pen.quad(pen.at(x-e0,y+.02,z-e1),pen.at(x+e0,y+.02,z-e1),pen.at(x+e0,y+.02,z+e1),pen.at(x-e0,y+.02,z+e1),Vector3.UP,_as(CONCRETE,RENDER,.8))
	var sides:=[[x,z-d*.5+.06,w,.12],[x,z+d*.5-.06,w,.12],[x-w*.5+.06,z,.12,d-.24],[x+w*.5-.06,z,.12,d-.24]]
	if rails and s.near:
		# Low kerb, posts and two pipes, as terraces with nothing to hide have.
		for e in sides:pen.box(e[0],y,y+.25,e[1],e[2],e[3],wall)
		var steel:=_as(STEEL,METAL,.9)
		for r in [.55,.85]:
			for sg in [-1.0,1.0]:
				pen.bar(pen.at(x-w*.5,y+r,z+sg*(d*.5-.06)),pen.at(x+w*.5,y+r,z+sg*(d*.5-.06)),.05,steel)
				pen.bar(pen.at(x+sg*(w*.5-.06),y+r,z-d*.5),pen.at(x+sg*(w*.5-.06),y+r,z+d*.5),.05,steel)
		return
	for e in sides:
		pen.walls(e[0],y,y+tall,e[1],e[2],e[3],wall)
		if s.mid:pen.box(e[0],y+tall,y+tall+.07,e[1],e[2]+.08,e[3]+.08,cap,Pen.STOOD,true)

## What stands on a flat roof: tank, stair head, dish, solar heater.
static func _on_roof(pen,s: Dictionary,x: float,z: float,w: float,d: float,y: float,wall: Color) -> void:
	if not s.mid or s.get("wing",false):return
	var at: Vector2=s.at;var m: float=s.mirror
	var pick:=_h(at,351)
	var stair: bool=pick<.42 and w>6.4 and d>6.4 and s.storeys<3
	if stair:
		pen.walls(x-m*(w*.5-1.75),y,y+2.35,z+d*.5-2.0,2.5,3.0,wall)
		pen.box(x-m*(w*.5-1.75),y+2.35,y+2.47,z+d*.5-2.0,3.0,3.5,_as(CONCRETE,RENDER),Pen.FULL)
	var tank:=Color(.012,.013,.014,CLOTH) if _h(at,353)<.80 else (Color(.05,.12,.32,CLOTH) if _h(at,353)<.9 else Color(.55,.55,.50,CLOTH))
	if stair and _h(at,357)<.6:
		pen.drum(pen.at(x-m*(w*.5-1.75),y+2.47,z+d*.5-2.0),.55,1.15,tank,8)
	else:
		var tx:=x+m*(w*.5-1.3);var tz:=z+d*.5-1.4;var up:=.35 if _h(at,359)<.6 else 1.7
		if up>1.0:
			for a in [-.5,.5]:
				for b in [-.5,.5]:pen.box(tx+a,y,y+up,tz+b,.14,.14,_as(CONCRETE,RENDER),Pen.SIDES,true)
			pen.box(tx,y+up-.12,y+up,tz,1.35,1.35,_as(CONCRETE,RENDER),Pen.FULL,true)
		else:pen.box(tx,y,y+up,tz,1.2,1.2,_as(CONCRETE,RENDER),Pen.STOOD,true)
		pen.drum(pen.at(tx,y+up,tz),.55,1.15,tank,8)
	if not s.near:return
	if pick>.5 and pick<.62:
		# A solar water heater: the sloping collector and its drum.
		var c: Vector3=pen.at(x-m*w*.2,y+.3,z-d*.1)
		pen.quad(c+pen.x*-1.0,c+pen.x*1.0,c+pen.x*1.0+pen.z*1.4+Vector3.UP*.8,c-pen.x*1.0+pen.z*1.4+Vector3.UP*.8,(Vector3.UP-pen.z*.5).normalized(),SHEER)
		pen.bar(c-pen.x*1.1+pen.z*1.5+Vector3.UP*.95,c+pen.x*1.1+pen.z*1.5+Vector3.UP*.95,.42,Color(.60,.61,.60,METAL))
	elif pick>.62:
		var Wear:=preload("res://game/house_wear.gd")
		Wear.dish(_Dish.new(pen),pen.at(x+m*w*.28,y,z-d*.28))
	if pick>.80:
		# Washing on the terrace.
		for k in 5:
			var cc:=Color(_h(at,361+k),_h(at,371+k),_h(at,381+k)).srgb_to_linear()
			pen.plate(0,x+(k-2)*.8,y+.75,y+1.65,-(z+d*.15),.6,Color(cc.r,cc.g,cc.b,CLOTH),true)
			pen.plate(2,x+(k-2)*.8,y+.75,y+1.65,z+d*.15,.6,Color(cc.r,cc.g,cc.b,CLOTH),true)
		pen.bar(pen.at(x-2.4,y+1.66,z+d*.15),pen.at(x+2.4,y+1.66,z+d*.15),.02,Color(.1,.1,.1,CLOTH))

## house_wear.gd's dish draws into a batch: this passes its calls on to the pen.
class _Dish:
	var pen
	func _init(p) -> void:pen=p
	func triangle(_k: String,a: Vector3,b: Vector3,c: Vector3,n: Vector3,colour: Color) -> void:pen.triangle(a,b,c,n,colour)
	func beam(_k: String,a: Vector3,b: Vector3,wide: float,colour: Color) -> void:pen.bar(a,b,wide,colour)
	func box(_k: String,at: Vector3,size: Vector3,colour: Color) -> void:pen.bar(at-Vector3.UP*size.y*.5,at+Vector3.UP*size.y*.5,size.x,colour)

## Drain pipes and an air conditioner's outdoor unit.
static func _fittings(pen,s: Dictionary,w: float,back: float,front: float,y0: float,y1: float) -> void:
	if not s.near:return
	var at: Vector2=s.at
	var pipe:=Color(.62,.62,.58,PLAIN_PAINT) if _h(at,391)<.7 else Color(.20,.21,.21,PLAIN_PAINT)
	for sg in [-1.0,1.0]:
		var face:=1 if sg>0 else 3
		if _blank(s,face):continue
		pen.ledge(face,back-.35,y0,y1,w*.5,.11,.11,pipe,true,Pen.SIDES)
		if _h(at,393+face)<.26*(.5+s.town):
			var u:=lerpf(front,back,.35)
			pen.ledge(face,u,y1-.95,y1-.35,w*.5+.05,.82,.30,Color(.62,.62,.58,PLAIN_PAINT))
			pen.plate(face,u-.08,y1-.91,y1-.39,w*.5+.36,.50,Color(.05,.05,.05,PLAIN_PAINT),true)

static func _foot(pen,s: Dictionary,w: float,d: float,rise: float,colour: Color) -> float:
	pen.floor_y=s.high+rise
	pen.box(0,s.low-.5,pen.floor_y,0,w,d,colour)
	return pen.floor_y

static func _plinth(at: Vector2) -> Color:
	var pick:=_h(at,397)
	return _as(LATERITE,STONE,.8) if pick<.34 else (_as(CEMENT,RENDER,.62) if pick<.62 else (_as(OXIDE,PLASTER,.8) if pick<.78 else _as(_of(STONES,pick),STONE,.8)))

# --- Kerala --------------------------------------------------------------------------

## The old house: one storey (now and then two) under clay tiles, hipped with small gables at
## the ridge or plain gabled, the front slope carried down over a veranda on pillars.
static func _tiled(pen,s: Dictionary) -> void:
	var at: Vector2=s.at;var m: float=s.mirror
	var eave:=.62
	var w: float=s.w-eave*2;var d: float=s.d-eave*2
	var pick:=_h(at,401)
	var bare:=pick<.22 # laterite blocks never plastered
	var paint:=_of(OLD,_h(at,403))
	var wall:=_as(LATERITE,STONE) if bare else paint
	var trim:=_as(_of(TRIMS,_h(at,407)),PLASTER)
	var y:=_foot(pen,s,w+.12,d+.12,.50,_plinth(at))
	var tall:=2.75
	var deep:=clampf(d*.22,1.2,1.9) if d>5.2 and not s.get("wing",false) else 0.0
	var body_d:=d-deep;var body_z:=deep*.5
	var levels: int=mini(s.storeys,2)
	var top:=y+tall+STOREY*(levels-1)
	if bare:pen.box(0,y,top,body_z,w,body_d,wall)
	else:pen.walls(0,y,top,body_z,w,body_d,wall,Pen.STOOD,0 if s.mid else maxi(1,roundi(w/3.0)))
	var front:=-d*.5+deep
	if s.mid:
		var kind:=1 if pick<.75 else 0
		var n:=maxi(2,roundi(w/2.7))
		var door:=lerpf(-w*.5,w*.5,(n/2+.5)/n)
		for level in levels:
			var sill:=y+.92+STOREY*level
			_windows(pen,s,0,-w*.5,w*.5,sill,-front,n,.95,1.12,kind,411,trim,0.0,door if level==0 else INF)
			for f in [1,3]:_windows(pen,s,f,body_z-body_d*.5,body_z+body_d*.5,sill,w*.5,1 if body_d<5.5 else 2,.85,1.05,kind,413,trim,0.0 if level==levels-1 else .45)
			_windows(pen,s,2,-w*.5,w*.5,sill,d*.5,maxi(1,n-1),.85,1.0,kind,417,trim,0.0,m*w*.3 if level==0 else INF)
		_door(pen,0,door,y,-front,1.1)
		_door(pen,2,m*w*.3,y,d*.5,.85)
	# The veranda: oxide floor, pillars, a low wall to one side of the steps.
	s.porch=pen.at(0,y+2.05,front-.7 if deep>0 else -d*.5-.3)
	var veranda_y:=y+2.28
	if deep>0:
		if s.mid:
			pen.box(0,y,y+.03,-d*.5+deep*.5,w,deep,_as(OXIDE,PLAIN_PAINT,.8),Pen.STOOD,true)
			var posts:=maxi(3,roundi(w/2.4)+1)
			var round_:=_h(at,419)<.45
			for k in posts:
				var px:=lerpf(-w*.5+.18,w*.5-.18,k/float(posts-1))
				if round_ and s.near:pen.drum(pen.at(px,y,-d*.5+.2),.13,2.25,_as(paint,PLASTER,.95),6)
				else:pen.box(px,y,y+2.25,-d*.5+.2,.22 if pick>.5 else .15,.22 if pick>.5 else .15,_as(TIMBER,WOOD) if pick<.38 else trim,Pen.SIDES)
			if pick>.45:
				for sg in [-1.0,1.0]:pen.walls(sg*(w*.25+.35),y,y+.62,-d*.5+.2,w*.5-.7,.14,paint)
			_steps(pen,0,-d*.5,s.low,y,1.5,_plinth(at))
	# The roof.
	var clay:=_as(_of(CLAY,_h(at,421)),TILE,lerpf(.42,.95,_h(at,423))) # most have gone dark
	var W:float=w+eave*2;var over_z:=body_d+eave*2
	var rise:=clampf(minf(W,over_z)*.34,1.2,3.2)
	var shape:=_h(at,427)
	if shape<.62:_hip(pen,0,body_z,W,over_z,top,rise,clay,s,.26 if shape<.40 else 0.0,_as(TIMBER,WOOD))
	else:_gable(pen,0,body_z,W,over_z,top,rise,clay,_as(paint if not bare else LATERITE,PLASTER if not bare else STONE),eave,W>=over_z,s)
	if deep>0:
		# The veranda's own slope, a step below the main eave.
		var a: Vector3=pen.at(-W*.5,veranda_y-.12,-d*.5-eave*.8);var b: Vector3=pen.at(W*.5,veranda_y-.12,-d*.5-eave*.8)
		var hi:=minf(top-.12,veranda_y+.95)
		var e: Vector3=pen.at(W*.5,hi,front);var g: Vector3=pen.at(-W*.5,hi,front)
		var tin:=_h(at,431)<.24
		var sheet:=_as(_of(SHEETS,_h(at,433)),SHEET) if tin else clay
		var n: Vector3=(Vector3.UP-pen.z*.5).normalized()
		var run:=deep+eave
		pen.quad(a,b,e,g,n,sheet,PackedVector2Array([Vector2(0,0),Vector2(W,0),Vector2(W,run),Vector2(0,run)]))
		pen.quad(a-Vector3.UP*.07,b-Vector3.UP*.07,e-Vector3.UP*.07,g-Vector3.UP*.07,-n,_as(sheet,WOOD,.4))
		if s.mid:pen.quad(a-Vector3.UP*.07,b-Vector3.UP*.07,b,a,-pen.z,_as(sheet,PLAIN_PAINT,.6),PackedVector2Array(),true)
	if s.near and pick>.86:pen.bar(pen.at(m*w*.3,top+rise*.5,d*.2),pen.at(m*w*.3,top+rise+.7,d*.2),.45,_as(CEMENT,RENDER,.6),-1,false) # kitchen chimney

## The concrete house: rooms behind a sit-out, a sunshade all round or over each window, a slab
## roof with a parapet, and what has been added on the terrace since.
static func _slab(pen,s: Dictionary) -> void:
	var at: Vector2=s.at;var m: float=s.mirror
	var eave:=clampf(minf(s.w,s.d)*.06,.30,.60)
	var w: float=s.w-eave*2;var d: float=s.d-eave*2
	var pick:=_h(at,441)
	var paint:=_of(KERALA,_h(at,443))
	var second:=_mate(paint,KERALA,_h(at,445)) # upper floor or front room
	var trim:=_as(_of(TRIMS,_h(at,447)),PLASTER)
	var white:=_as(TRIMS[0],PLASTER,.92)
	var concrete:=_as(CONCRETE,RENDER)
	var y:=_foot(pen,s,w+.10,d+.10,.45,_plinth(at))
	var levels: int=s.storeys
	var deep:=clampf(d*.26,1.5,2.6) if d>5.6 and w>5.0 and not s.get("wing",false) else 0.0
	var room:=w*lerpf(.44,.60,_h(at,449))
	var columns:=0 if s.mid else maxi(1,roundi(w/2.9))
	var body_d:=d-deep;var body_z:=deep*.5;var front:=-d*.5+deep
	var first:=y+STOREY
	var door_x:=-m*(room*.5) if deep>0 else -m*w*.18
	# Ground floor.
	pen.walls(0,y,first,body_z,w,body_d,paint,Pen.SIDES,columns)
	if deep>0:
		pen.walls(m*(w-room)*.5,y,first,-d*.5+deep*.5,room,deep,second,Pen.SIDES,0 if s.mid else maxi(1,roundi(room/2.9)),3.0)
		var open_w:=w-room
		var px:=-m*(w*.5-.20)
		if _h(at,451)<.45 and s.near:pen.drum(pen.at(px,y,-d*.5+.20),.15,STOREY,trim,8)
		else:pen.box(px,y,first,-d*.5+.20,.28,.28,trim if pick>.3 else _as(_of(STONES,pick),STONE),Pen.SIDES)
		if s.mid:
			pen.box(-m*(w-open_w)*.5,y,y+.03,-d*.5+deep*.5,open_w,deep,_as(OXIDE,PLAIN_PAINT,.8),Pen.STOOD,true)
			if _h(at,453)<.5:pen.walls(-m*(w*.5-.07),y,y+.60,-d*.5+deep*.5,.12,deep-.4,paint)
			else:
				# A steel grille closes the sit-out, as most now do.
				var g:=_as(Color(.30,.31,.30) if pick<.5 else Color(.12,.20,.19),METAL)
				for k in maxi(3,int(open_w/.42)):pen.box(-m*(w*.5-.32-k*.42),y+.03,first-.55,-d*.5+.12,.035,.035,g,Pen.SIDES,true)
				for r in [.5,1.4,2.4]:pen.box(-m*(w-open_w)*.5,y+r,y+r+.04,-d*.5+.12,open_w-.5,.035,g,Pen.FULL,true)
	var step_x:=door_x if deep>0 else -m*w*.18
	s.porch=pen.at(door_x,y+2.7 if deep>0 else y+2.5,front-.7)
	if s.mid:
		_steps(pen,step_x,-d*.5,s.low,y,1.4,_as(CEMENT,RENDER,.8))
		_door(pen,0,door_x,y,-front,1.0)
	# Upper floors: over all of it, or leaving an open terrace on one side.
	var part:=levels>1 and _h(at,457)<.55 and w>7.4
	var uw:=w*lerpf(.56,.76,_h(at,459)) if part else w
	var ux:=m*(w-uw)*.5 if part else 0.0
	var ud:=body_d if levels>1 and _h(at,461)<.6 else d
	var uz:=body_z if ud<d else 0.0
	var top:=y+STOREY*levels
	if levels>1:pen.walls(ux,first+.12,top,uz,uw,ud,second,Pen.SIDES,0 if s.mid else maxi(1,roundi(uw/2.9)),6.0)
	# Slab over the ground floor; a band of sunshade at lintel height on half the houses.
	pen.box(0,first-.02,first+.12,0,s.w,s.d,white if pick<.6 else concrete,Pen.FULL)
	var band:=_h(at,463)<.5
	if s.mid and band:
		for f in 4:
			if _blank(s,f) or (f==0 and deep>0):continue
			pen.ledge(f,0.0 if f%2==0 else body_z,y+2.28,y+2.37,d*.5 if f==2 else (w*.5 if f%2==1 else -front),(w if f%2==0 else body_d)+(.8 if f%2==0 else 0.0),.55,white,false)
	for level in levels:
		if not s.mid:break
		var bw:=w if level==0 else uw;var bx:=0.0 if level==0 else ux
		var bz:=body_z if level==0 else uz;var bd:=body_d if level==0 else ud
		var sill:=y+.92+STOREY*level
		var shade:=0.0 if band and level==0 else .52
		var wide:=1.25 if bw>7.5 else 1.05
		if level==0 and deep>0:
			_windows(pen,s,0,m*(w*.5-room),m*w*.5,sill,d*.5,1 if room<5.2 else 2,1.55,1.3,0,467,trim,.55)
			_windows(pen,s,0,-m*w*.5,-m*(room-w*.5),sill,-front,1,.9,1.2,0,469,trim,0.0,door_x)
		else:_windows(pen,s,0,bx-bw*.5,bx+bw*.5,sill,bd*.5-bz,maxi(2,roundi(bw/3.0)),wide,1.3,0,471+level,trim,shade,door_x if level==0 else INF)
		for f in [1,3]:
			_windows(pen,s,f,bz-bd*.5,bz+bd*.5,sill,bw*.5+(bx if f==1 else -bx),1 if bd<5.8 else (2 if bd<10.0 else 3),1.05,1.25,0,475+level,trim,shade)
		_windows(pen,s,2,bx-bw*.5,bx+bw*.5,sill,bz+bd*.5,maxi(1,roundi(bw/3.4)),1.0,1.2,0,479+level,trim,shade,-m*w*.25 if level==0 else INF)
	if s.mid:_door(pen,2,-m*w*.25,y,d*.5,.9)
	if levels>1:
		if deep>0 and ud<d:
			# The sit-out's roof is the upper floor's balcony.
			var rail_y:=first+.12
			if _h(at,483)<.5:pen.walls(0,rail_y,rail_y+.85,-d*.5+.06,w,.12,second)
			elif s.mid:
				var g:=_as(STEEL,METAL,.9) if pick<.6 else _as(Color(.05,.05,.055),METAL)
				for r in [.40,.65,.95]:pen.bar(pen.at(-w*.5,rail_y+r,-d*.5+.08),pen.at(w*.5,rail_y+r,-d*.5+.08),.05,g)
				for k in maxi(3,int(w/1.4)):pen.box(lerpf(-w*.5,w*.5,k/float(maxi(3,int(w/1.4))-1)),rail_y,rail_y+.95,-d*.5+.08,.05,.05,g,Pen.SIDES,true)
			if s.mid:_door(pen,0,ux-m*uw*.28,first+.12,-front,.9)
		if part:_parapet(pen,s,-m*(uw*.5),0,w-uw,d,first+.12,.75,paint,white)
		pen.box(ux,top,top+.12,uz,uw+eave*2,ud+eave*2,white if pick<.6 else concrete,Pen.FULL)
	_fittings(pen,s,w,d*.5,front,y,first)
	# On the terrace.
	var rx:=ux if levels>1 else 0.0;var rz:=uz if levels>1 else 0.0
	var rw:=(uw if levels>1 else w)+eave;var rd:=(ud if levels>1 else d)+eave
	var ry:=top+.12
	var roof:=_h(at,487)
	if roof<.54:
		_parapet(pen,s,rx,rz,rw-.1,rd-.1,ry,.70,second,white,roof>.36)
		_truss(pen,s,rx,rz,rw,rd,ry,lerpf(2.0,2.6,_h(at,491)))
	else:
		if roof<.93:_parapet(pen,s,rx,rz,rw-.1,rd-.1,ry,.42 if roof<.64 else .80,second,white,roof>.86)
		_on_roof(pen,s,rx,rz,rw,rd,ry,second)

## Tiles laid on sloping slabs: a main roof and a gabled front room across it, a car porch.
static func _sloped(pen,s: Dictionary) -> void:
	var at: Vector2=s.at;var m: float=s.mirror
	var eave:=.55
	var w: float=s.w-eave*2;var d: float=s.d-eave*2
	var pick:=_h(at,501)
	var paint:=_of(KERALA,_h(at,503));var white:=_as(TRIMS[0],PLASTER,.95)
	var trim:=_as(_of(TRIMS,_h(at,507)),PLASTER)
	var tiles:=_as(_of(ROOF_TILES,_h(at,509)),TILE,1.15)
	var stone:=_as(_of(STONES,_h(at,511)),STONE)
	var y:=_foot(pen,s,w+.1,d+.1,.5,_plinth(at))
	var levels: int=s.storeys
	var deep:=clampf(d*.24,1.4,2.6) if d>6.0 and not s.get("wing",false) else 0.0
	var room:=clampf(w*.42,2.8,5.0)
	var body_z:=deep*.5;var body_d:=d-deep;var front:=-d*.5+deep
	var top:=y+STOREY*levels
	var rx:=m*(w-room)*.5
	var n:=maxi(1,roundi(w/3.0))
	pen.walls(0,y,top,body_z,w,body_d,paint,Pen.SIDES,0 if s.mid else n)
	if deep>0:pen.walls(rx,y,top-.15,-d*.5+deep*.5+.1,room,deep+.2,_mate(paint,KERALA,_h(at,513)),Pen.SIDES,0 if s.mid else 1,3.0)
	if s.mid:
		var door:=-m*clampf(w*.5-room*.5-.6,.3,3.0)*.4
		for level in levels:
			var sill:=y+.92+STOREY*level
			if deep>0:_windows(pen,s,0,rx-room*.5,rx+room*.5,sill,d*.5,1,1.7,1.35,0 if pick<.5 else 2,517+level,trim,.55)
			var a:=-w*.5 if m>0 else -w*.5+room;var b:=w*.5-room if m>0 else w*.5
			if deep<=0:a=-w*.5;b=w*.5
			_windows(pen,s,0,a,b,sill,-front,maxi(1,roundi((b-a)/2.8)),1.1,1.3,0,521+level,trim,.5 if level==0 else 0.0,door if level==0 else INF)
			for f in [1,3]:_windows(pen,s,f,body_z-body_d*.5,body_z+body_d*.5,sill,w*.5,1 if body_d<6.0 else 2,1.1,1.25,0,527+level,trim,.5 if level<levels-1 else 0.0)
			_windows(pen,s,2,-w*.5,w*.5,sill,d*.5,n,1.0,1.2,0,531+level,trim,.5 if level<levels-1 else 0.0)
		_door(pen,0,door,y,-front,1.1)
		_steps(pen,door,front,s.low,y,1.6,_as(CEMENT,RENDER))
		s.porch=pen.at(door,y+2.6,front-.6)
		# A porch or sit-out before the door: pillars faced in stone, a small tiled slope.
		if deep>0:
			var pw:=w-room
			var pz:=-d*.5+deep*.5-.15
			var px:=-m*room*.5
			var py:=y+2.75
			for k in [-.5,.5]:
				if k*m>0:continue
				pen.box(px+k*(pw-.5),s.low,py,pz-deep*.5-.1,.38,.38,stone,Pen.SIDES)
			pen.box(px,py,py+.14,pz,pw,deep+.3,white,Pen.FULL)
			if levels>1 and pick<.55:_parapet(pen,s,px,pz,pw,deep+.3,py+.14,.8,paint,white,pick<.3)
			else:
				var a0: Vector3=pen.at(px-pw*.5-.2,py+.12,pz-deep*.5-.5);var a1: Vector3=pen.at(px+pw*.5+.2,py+.12,pz-deep*.5-.5)
				var b1: Vector3=pen.at(px+pw*.5+.2,py+1.05,front+.02);var b0: Vector3=pen.at(px-pw*.5-.2,py+1.05,front+.02)
				pen.quad(a0,a1,b1,b0,(Vector3.UP-pen.z*.35).normalized(),tiles,PackedVector2Array([Vector2(0,0),Vector2(pw,0),Vector2(pw,deep),Vector2(0,deep)]))
				pen.quad(a0-Vector3.UP*.12,a1-Vector3.UP*.12,a1,a0,-pen.z,white,PackedVector2Array(),true)
	elif deep>0:pen.box(-m*room*.5,y+2.6,y+2.8,-d*.5+deep*.5,w-room,deep,white,Pen.FULL)
	if levels>1:pen.box(0,y+STOREY-.06,y+STOREY+.06,body_z,w+.24,body_d+.24,white,Pen.SIDES)
	# Main roof with its ridge along the front, the front room's gable against it.
	var W: float=w+eave*2;var D:=body_d+eave*2
	var rise:=clampf(D*.5*.52,1.1,3.0)
	if pick<.28:_hip(pen,0,body_z,W,D,top,rise,tiles,s)
	else:_gable(pen,0,body_z,W,D,top,rise,tiles,_as(paint,PLASTER),eave,true,s,.14)
	if deep>0:
		var half:=room*.5+.45
		var up:=minf(half*.56,rise-.1)
		var reach:=deep+eave+D*.5*(up/rise)
		_gable(pen,rx,-d*.5-.45+reach*.5,half*2,reach,top-.15,up+.1,tiles,_as(paint,PLASTER),.45,false,s,.14)
		if s.near:
			# White barge boards, a round or slatted vent in the gable.
			for sg in [-1.0,1.0]:pen.bar(pen.at(rx+sg*half,top-.12,-d*.5-.47),pen.at(rx,top+up+.02,-d*.5-.47),.06,white,.22)
			pen.plate(0,rx,top+up*.28,top+up*.28+.55,d*.5+.02,.55,_as(TIMBER,WOOD) if pick<.5 else white,true)
	_fittings(pen,s,w,d*.5,front,y,top)

## Today's villa: boxes of different heights, one in a strong colour or stone, a frame round the
## upper window, a car porch on one pillar, glass or steel at the balcony, no eaves at all.
static func _villa(pen,s: Dictionary) -> void:
	var at: Vector2=s.at;var m: float=s.mirror
	var w: float=s.w-.3;var d: float=s.d-.3
	var pick:=_h(at,541)
	var paint:=_of(MODERN,_h(at,543));var accent:=_of(ACCENTS,_h(at,547));var white:=_as(MODERN[2],PLASTER)
	var stone:=_as(_of(STONES,_h(at,549)),STONE)
	var y:=_foot(pen,s,w,d,.40,_as(_of(STONES,pick),STONE,.8))
	var levels: int=s.storeys
	var deep:=clampf(d*.28,1.6,3.2) if d>6.4 else .9
	var side:=w*lerpf(.36,.46,_h(at,551))      # the taller, forward block
	var tower:=clampf(w*.13,1.1,2.0)           # the stone or coloured fin between
	var top:=y+STOREY*levels
	var front:=-d*.5+deep
	var sx:=m*(w-side)*.5
	var lower:=top-(0.0 if levels==1 or pick<.45 else STOREY)  # some leave a terrace over the porch side
	var cols:=0 if s.mid else 1
	pen.walls(-m*side*.5,y,lower+.45,deep*.5,w-side,d-deep,paint,Pen.STOOD,maxi(1,roundi((w-side)/3.4)) if not s.mid else 0)
	if lower<top:pen.walls(-m*side*.5,lower,top+.35,d*.18,w-side-.4,d*.5,paint,Pen.STOOD,cols,4.0)
	# Terraces are grey within their white edges.
	for e in [[-m*side*.5,lower+.45,deep*.5,w-side,d-deep],[sx,top+.75,0.0,side,d]]:pen.box(e[0],e[1],e[1]+.02,e[2],e[3]-.36,e[4]-.36,_as(CONCRETE,RENDER,.8))
	pen.walls(sx,y,top+.75,0,side,d,paint if pick<.35 else white,Pen.STOOD,maxi(1,roundi(side/3.4)) if not s.mid else 0,8.0)
	var fx:=m*(w*.5-side)-m*tower*.5
	pen.box(fx,y-.2,top+1.25,front*.5+d*.05-.2,tower,d*.45+.5,stone if pick<.55 else _as(accent,PLASTER))
	var fz:=-(front*.5+d*.05-.2-(d*.45+.5)*.5)
	pen.plate(0,fx,y+.9,top+.4,fz+.03,minf(.62,tower*.5),_glass(_h(at,553),2),false,1.0)
	if s.mid:
		for level in levels:
			var sill:=y+.70+STOREY*level
			_windows(pen,s,0,sx-side*.5,sx+side*.5,sill,d*.5,1,minf(side*.62,2.6),1.65,2,557+level,white,0.0)
			for f in [1,3]:_windows(pen,s,f,-d*.5+(deep if f==(3 if m>0 else 1) else 0.0),d*.5,sill+.2,w*.5,2,1.3,1.35,2,561+level,white,.42)
			_windows(pen,s,2,-w*.5,w*.5,sill+.25,d*.5,maxi(2,roundi(w/3.4)),1.3,1.25,2,567+level,white,.42)
		var px:=-m*side*.5-m*tower*.5
		var pw:=w-side-tower
		_door(pen,0,px+m*pw*.28,y,-front,1.15)
		_windows(pen,s,0,px-pw*.5,px+pw*.5,y+.6,-front,1,minf(1.5,pw*.4),1.7,2,571,white,0.0,px+m*pw*.28)
		if levels>1 and lower==top:_windows(pen,s,0,px-pw*.5,px+pw*.5,y+STOREY+.15,-front,1,minf(pw*.7,3.2),2.25,2,573,white,0.0)
		# A frame round the upper window of the forward block, standing out from the wall.
		var fy0:=y+STOREY*(levels-1)+.45;var fy1:=y+STOREY*(levels-1)+2.65;var fw:=minf(side*.80,3.3)
		var frame:=_as(accent,PLASTER) if pick<.6 else white
		pen.ledge(0,sx,fy1,fy1+.16,d*.5,fw+.32,.60,frame,false)
		pen.ledge(0,sx,fy0-.16,fy0,d*.5,fw+.32,.60,frame,false)
		for sg in [-1.0,1.0]:pen.ledge(0,sx+sg*(fw*.5+.08),fy0,fy1,d*.5,.16,.60,frame,false,Pen.SIDES)
		if s.near and _h(at,577)<.5:
			# Slats of wood or steel beside it.
			for k in 6:pen.ledge(0,sx-side*.5+.22,y+.9+k*.30,y+1.06+k*.30,d*.5,.34,.07,_as(TIMBER,WOOD,1.3))
	# The car porch: a deep slab on one pillar, a terrace over it.
	var slab_y:=y+2.72
	s.porch=pen.at(-m*side*.5,slab_y-.12,front-.8)
	var po:=w-side-.05;var pox:=-m*side*.5
	pen.box(pox,slab_y,slab_y+.30,-d*.5+deep*.5-.15,po,deep+.3,white if pick<.7 else _as(accent,PLASTER),Pen.FULL)
	pen.box(-m*(w*.5-.35),s.low-.3,slab_y,-d*.5+.25,.42,.42,stone,Pen.SIDES)
	if s.mid and levels>1:
		if pick<.6:
			pen.plate(0,pox,slab_y+.30,slab_y+1.25,d*.5+.18,po-.1,SHEER,true) # toughened glass
			pen.plate(2,pox,slab_y+.30,slab_y+1.25,-d*.5-.16,po-.1,SHEER,true)
			pen.bar(pen.at(pox-po*.5,slab_y+1.28,-d*.5-.17),pen.at(pox+po*.5,slab_y+1.28,-d*.5-.17),.05,_as(STEEL,METAL,1.2))
		else:
			for r in 5:pen.bar(pen.at(pox-po*.5,slab_y+.45+r*.19,-d*.5-.12),pen.at(pox+po*.5,slab_y+.45+r*.19,-d*.5-.12),.035,_as(Color(.03,.03,.035),METAL))
	_fittings(pen,s,w,d*.5,front,y,y+STOREY)
	if _h(at,579)<.20:_truss(pen,s,-m*side*.5,deep*.5,w-side-.4,d-deep,lower+.45,2.1)
	else:_on_roof(pen,s,-m*side*.5,deep*.5,w-side,d-deep,(top if lower==top else lower)+.40,paint)

## Blocks or laterite under sheet or tile: one or two rooms.
static func _small(pen,s: Dictionary) -> void:
	var at: Vector2=s.at;var m: float=s.mirror
	var w: float=s.w-.5;var d: float=s.d-.5
	var pick:=_h(at,601)
	var y:=_foot(pen,s,w+.08,d+.08,.30,_plinth(at))
	var tall:=2.5+.3*_h(at,603)
	var paint:=_of(OLD,_h(at,607))
	if pick<.26:pen.box(0,y,y+tall,0,w,d,_as(LATERITE,STONE))
	else:pen.walls(0,y,y+tall,0,w,d,CEMENT if pick<.40 else paint) # some never painted
	var trim:=_as(CONCRETE,RENDER)
	if s.mid:
		_door(pen,0,-m*w*.2,y,d*.5,.85,TIMBER if pick<.6 else Color(.12,.28,.34))
		if w>3.4:_windows(pen,s,0,m*w*.05,m*w*.45,y+1.0,d*.5,1,.8,.95,0,609,trim,.35)
		for f in [1,3]:
			if d>2.8:_windows(pen,s,f,-d*.4,d*.4,y+1.05,w*.5,1,.75,.9,0,611,trim,.35)
		_steps(pen,-m*w*.2,-d*.5,s.low,y,1.0,trim)
	if pick>.78:
		pen.box(0,y+tall,y+tall+.12,0,s.w,s.d,trim,Pen.FULL)
		if s.near and pick>.9:pen.drum(pen.at(m*w*.25,y+tall+.12,d*.2),.45,.95,Color(.012,.013,.014,CLOTH),8)
		return
	var roof:=_as(_of(CLAY,pick*3.1),TILE,.8) if pick<.36 else _as(_of(SHEETS,_h(at,613)),SHEET,lerpf(.6,1.0,_h(at,617)))
	_gable(pen,0,0,s.w+.2,s.d+.2,y+tall,clampf(minf(w,d)*(.30 if pick<.36 else .18),.6,1.8),roof,_as(LATERITE,STONE) if pick<.26 else _as(paint,PLASTER),.35,s.w>=s.d,s)
	if s.near and pick>.56 and pick<.66:
		# A blue sheet tied over the leaking side.
		var half: float=s.d*.5 if s.w>=s.d else s.w*.5
		var rise:=clampf(minf(w,d)*.18,.6,1.8)
		var tarp:=Color(.02,.13,.42,CLOTH)
		if s.w>=s.d:pen.quad(pen.at(-w*.3,y+tall+.05,-half-.1),pen.at(w*.25,y+tall+.05,-half-.1),pen.at(w*.22,y+tall+rise+.05,0),pen.at(-w*.3,y+tall+rise+.05,0),(Vector3.UP-pen.z*.3).normalized(),tarp)
		else:pen.quad(pen.at(-half-.1,y+tall+.05,-d*.3),pen.at(-half-.1,y+tall+.05,d*.25),pen.at(0,y+tall+rise+.05,d*.25),pen.at(0,y+tall+rise+.05,-d*.3),(Vector3.UP-pen.x*.3).normalized(),tarp)

# --- Tamil Nadu -------------------------------------------------------------------------

## The flat-roofed house: two strong colours, a porch slab, a stair up the side to the terrace.
static func _plain(pen,s: Dictionary) -> void:
	var at: Vector2=s.at;var m: float=s.mirror
	var pick:=_h(at,621)
	var paint:=_of(TAMIL,_h(at,623));var second:=_of(TAMIL,_h(at,627))
	var bare:=_h(at,629)<.13 # never painted
	if bare:paint=CEMENT;second=CEMENT
	var trim:=_as(second if pick<.6 else TRIMS[0],PLASTER)
	var stair: bool=s.w>5.6 and _h(at,631)<.62 and not _blank(s,1 if m>0 else 3)
	var w: float=s.w-.3-(1.05 if stair else 0.0);var d: float=s.d-.3
	var bx:=-m*.52 if stair else 0.0
	var y:=_foot(pen,s,s.w-.2,s.d-.2,.42,_as(OXIDE,PLASTER,.8) if pick>.5 else _as(CEMENT,RENDER,.7))
	var levels: int=s.storeys
	var porch:=clampf(d*.18,1.1,1.8) if d>6.0 and _h(at,633)<.7 else 0.0
	var body_d:=d-porch;var bz:=porch*.5;var front:=-d*.5+porch
	var top:=y+STOREY*levels
	var n:=maxi(2,roundi(w/2.7))
	pen.walls(bx,y,top,bz,w,body_d,paint,Pen.SIDES,0 if s.mid else n)
	if s.mid and not bare:
		# The other colour below the sills and round the corners.
		for f in 4:
			if not _blank(s,f):pen.plate(f,bx if f%2==0 else bz,y,y+.85,(d*.5 if f==2 else -front) if f%2==0 else w*.5+(bx if f==1 else -bx)+.012,w if f%2==0 else body_d,_as(second,PLASTER,.92))
	var door:=lerpf(-w*.5,w*.5,(int(pick*53.0)%n+.5)/n)+bx
	if s.mid:
		for level in levels:
			var sill:=y+.92+STOREY*level
			_windows(pen,s,0,bx-w*.5,bx+w*.5,sill,-front,n,1.1,1.25,0,637+level,trim,.5 if porch<=0 or level>0 else 0.0,door if level==0 else INF)
			for f in [1,3]:
				if f==(1 if m>0 else 3) and stair:continue
				_windows(pen,s,f,bz-body_d*.5,bz+body_d*.5,sill,w*.5+(bx if f==1 else -bx),1 if body_d<7.0 else 2,1.0,1.15,0,641+level,trim,.45)
			_windows(pen,s,2,bx-w*.5,bx+w*.5,sill,d*.5,maxi(1,n-1),.95,1.1,0,647+level,trim,.45)
			if level>0:pen.box(bx,y+STOREY*level-.08,y+STOREY*level+.08,bz,w+.20,body_d+.20,trim,Pen.SIDES)
		_door(pen,0,door,y,-front,1.0,[TIMBER,Color(.05,.18,.26),Color(.24,.08,.04)][int(pick*31.0)%3])
		_steps(pen,door,-d*.5,s.low,y,1.5,_as(OXIDE,PLAIN_PAINT))
	if porch>0:
		pen.box(bx,y+2.6,y+2.74,-d*.5+porch*.5,w+.3,porch+.35,trim,Pen.FULL)
		if s.mid:
			for k in [-.5,.5]:pen.box(bx+k*(w-.4),y,y+2.6,-d*.5+.2,.26,.26,trim,Pen.SIDES)
			if s.near and pick<.5:
				for k in 9:pen.box(bx+lerpf(-w*.5+.4,w*.5-.4,k/8.0),y,y+2.6,-d*.5+.2,.03,.03,_as(Color(.10,.12,.12),METAL),Pen.SIDES,true)
		if levels>1:_parapet(pen,s,bx,-d*.5+porch*.5,w,porch,y+2.74,.8,second,_as(TRIMS[0],PLASTER))
	pen.box(bx,top,top+.13,bz,w+.42,body_d+.42,_as(CONCRETE,RENDER),Pen.FULL)
	s.porch=pen.at(door,y+2.45,front-.5)
	_parapet(pen,s,bx,bz,w,body_d,top+.13,.85 if pick<.8 else .5,paint,_as(second,PLASTER))
	_on_roof(pen,s,bx,bz,w,body_d,top+.13,paint)
	if s.near and pick>.88:
		# Bars left standing for the floor that comes when there is money.
		for a in [-1.0,1.0]:
			for b in [-1.0,1.0]:
				pen.box(bx+a*(w*.5-.2),top+.13,top+1.5,bz+b*(body_d*.5-.2),.26,.26,_as(CEMENT,RENDER,.8))
				pen.box(bx+a*(w*.5-.2),top+1.5,top+2.2,bz+b*(body_d*.5-.2),.10,.10,_as(OXIDE,METAL,.5),Pen.SIDES,true)
	if stair:
		var sx: float=m*(s.w*.5-.6);var run:=minf(d-1.4,4.4);var z0:=-d*.5+.4
		var a: Vector3=pen.at(sx,s.high+.1,z0);var b: Vector3=pen.at(sx,y+STOREY,z0+run)
		var grey:=_as(CONCRETE,RENDER,.8)
		pen.bar(a,b,.92,grey,.20,false)
		pen.bar(a+pen.x*m*.46+Vector3.UP*.48,b+pen.x*m*.46+Vector3.UP*.48,.10,_as(paint,PLASTER),.80,false)
		pen.box(sx,y+STOREY-.12,y+STOREY,z0+run+.55,.95,1.15,grey,Pen.FULL)
		if s.near:
			for k in 14:pen.box(sx,a.lerp(b,(k+.5)/14.0).y+.02,a.lerp(b,(k+.5)/14.0).y+.16,z0+run*(k+.5)/14.0,.88,.28,grey,Pen.STOOD,true)
	_kolam(pen,s,door,-d*.5)

## White lines drawn on the swept ground at the door each morning.
static func _kolam(pen,s: Dictionary,x: float,front: float) -> void:
	if not s.near or _h(s.at,653)>.6:return
	var chalk:=Color(.80,.79,.75,PLAIN_PAINT)
	var c: Vector3=pen.at(x,s.high+.05,front-1.9)
	for k in 4:
		var a:=k*PI*.25
		var u: Vector3=pen.x*cos(a)+pen.z*sin(a);var v:=u.cross(Vector3.UP)*.03
		pen.quad(c-u*.62-v,c+u*.62-v,c+u*.62+v,c-u*.62+v,Vector3.UP,chalk,PackedVector2Array(),true)
		var r0: Vector3=c+(pen.x*cos(a*2.0)+pen.z*sin(a*2.0))*.62;var r1: Vector3=c+(pen.x*cos(a*2.0+PI*.5)+pen.z*sin(a*2.0+PI*.5))*.62
		var o:=(r1-r0).cross(Vector3.UP).normalized()*.03
		pen.quad(r0-o,r1-o,r1+o,r0+o,Vector3.UP,chalk,PackedVector2Array(),true)

## The village house: lime wash and an ochre band under Mangalore tiles, country tiles or thatch,
## the slope brought low over the thinnai, the raised seat each side of the door.
static func _village(pen,s: Dictionary) -> void:
	var at: Vector2=s.at
	var pick:=_h(at,661)
	var w: float=s.w-.9;var d: float=s.d-.8
	var thatch: bool=pick<.20 and s.w*s.d<70.0
	var paint:=TRIMS[0] if _h(at,663)<.5 else _of(TAMIL,_h(at,667))
	var y:=_foot(pen,s,w,d,.42,_as(CEMENT,RENDER,.8))
	var deep:=clampf(d*.24,1.2,1.8);var front:=-d*.5+deep
	var tall:=2.55
	pen.walls(0,y,y+tall,deep*.5,w-.1,d-deep,paint,Pen.SIDES,0 if s.mid else maxi(1,roundi(w/3.0)))
	var ochre:=_as(OXIDE,PLASTER)
	s.porch=pen.at(.8,y+2.0,front-.5)
	if s.mid:
		for f in 4:
			if not _blank(s,f):pen.plate(f,0.0 if f%2==0 else deep*.5,y,y+.62,((d*.5 if f==2 else -front) if f%2==0 else w*.5-.05)+.012,w-.1 if f%2==0 else d-deep,ochre)
		pen.box(0,y,y+.06,-d*.5+deep*.5,w,deep,_as(OXIDE,PLAIN_PAINT,.8),Pen.STOOD,true)
		for sg in [-1.0,1.0]:
			pen.box(sg*(w*.25+.3),y,y+.42,front-.45,w*.5-.7,.85,_as(paint,PLASTER)) # the seats
			_windows(pen,s,0,sg*w*.25-.5,sg*w*.25+.5,y+1.15,-front,1,.75,.85,1,671,ochre,0.0)
			_windows(pen,s,1 if sg>0 else 3,-d*.1,d*.4,y+1.15,w*.5-.05,1,.65,.75,1,673,ochre,0.0)
		var posts:=maxi(4,roundi(w/2.2)+1)
		for k in posts:pen.box(lerpf(-w*.5+.15,w*.5-.15,k/float(posts-1)),y,y+2.0,-d*.5+.18,.14,.14,_as(TIMBER,WOOD) if pick<.7 else _as(paint,PLASTER),Pen.SIDES)
		_door(pen,0,0,y,-front,1.0,TIMBER)
		_steps(pen,0,-d*.5,s.low,y,1.4,ochre)
	var roof:=THATCH if thatch else _as(_of(CLAY,_h(at,677)),TILE,.9)
	var body:=d-deep
	var W: float=s.w;var rise:=clampf((d+.8)*.5*(.78 if thatch else .56),1.3,3.4)
	var ridge_z:=deep*.35;var eave_f:=y+1.98;var eave_b:=y+tall-.05
	var ridge:=eave_b+rise
	var a: Vector3=pen.at(-W*.5,eave_f,-d*.5-.4);var b: Vector3=pen.at(W*.5,eave_f,-d*.5-.4)
	var r0: Vector3=pen.at(-W*.5,ridge,ridge_z);var r1: Vector3=pen.at(W*.5,ridge,ridge_z)
	var e: Vector3=pen.at(-W*.5,eave_b-.2,d*.5+.4);var g: Vector3=pen.at(W*.5,eave_b-.2,d*.5+.4)
	var nf:=(b-a).cross(r0-a).normalized();nf=nf if nf.y>0 else -nf
	var nb:=(g-e).cross(r0-e).normalized();nb=nb if nb.y>0 else -nb
	var t:=Vector3.UP*(.22 if thatch else .08)
	pen.quad(a,b,r1,r0,nf,roof);pen.quad(e,g,r1,r0,nb,roof)
	pen.quad(a-t,b-t,r1-t,r0-t,-nf,_as(TIMBER,WOOD,.6));pen.quad(e-t,g-t,r1-t,r0-t,-nb,_as(TIMBER,WOOD,.6))
	if s.mid:
		pen.quad(a-t,b-t,b,a,-pen.z,_as(roof,PLAIN_PAINT,.6),PackedVector2Array(),true)
		pen.quad(e-t,g-t,g,e,pen.z,_as(roof,PLAIN_PAINT,.6),PackedVector2Array(),true)
		pen.bar(r0+Vector3.UP*.05,r1+Vector3.UP*.05,.26,_as(roof,roof.a,.75),.14)
	for sg in [-1.0,1.0]:
		var gx: float=sg*(w*.5-.05)
		var lo_f:=lerpf(eave_f,ridge,(front+d*.5+.4)/(ridge_z+d*.5+.4))-.08
		pen.quad(pen.at(gx,y+tall-.02,front),pen.at(gx,maxf(lo_f,y+tall),front),pen.at(gx,ridge-.12,ridge_z),pen.at(gx,y+tall-.02,ridge_z),pen.x*sg,_as(paint,PLASTER))
		pen.quad(pen.at(gx,y+tall-.02,ridge_z),pen.at(gx,ridge-.12,ridge_z),pen.at(gx,y+tall+.02,d*.5),pen.at(gx,y+tall-.02,d*.5),pen.x*sg,_as(paint,PLASTER))
	_kolam(pen,s,0,-d*.5)

## A house in a wall-to-wall street: party walls, a thinnai under a short tiled slope or a slab,
## and a terrace behind the parapet with the year or a lotus in plaster over the door.
static func _row(pen,s: Dictionary) -> void:
	var at: Vector2=s.at
	var pick:=_h(at,681)
	var w: float=s.w-.04;var d: float=s.d-.2
	var paint:=_of(TAMIL,_h(at,683));var second:=_of(TAMIL,_h(at,687))
	var trim:=_as(TRIMS[0] if pick<.5 else second,PLASTER)
	var y:=_foot(pen,s,w,d,.50,_as(OXIDE,PLASTER,.8) if pick<.6 else _as(CEMENT,RENDER,.8))
	var deep:=clampf(d*.13,1.0,1.5);var front:=-d*.5+deep
	var levels: int=mini(s.storeys,2);var top:=y+STOREY*levels
	pen.walls(0,y,top,deep*.5,w,d-deep,paint,Pen.SIDES,0 if s.mid else maxi(1,roundi(w/2.6)))
	pen.box(0,top,top+.10,deep*.5,w,d-deep,_as(CONCRETE,RENDER))
	_parapet(pen,s,0,deep*.5,w,d-deep,top+.10,.85,paint,trim)
	s.porch=pen.at(0,y+2.35,front-.4)
	if s.mid:
		pen.ledge(0,0,top+.95,top+1.45,-front-.14,minf(w*.42,2.2),.14,_as(second,PLASTER)) # raised middle of the parapet
		var door:=(-1.0 if pick<.5 else 1.0)*w*.14
		_door(pen,0,door,y,-front,1.0,TIMBER)
		_windows(pen,s,0,-w*.5,w*.5,y+.95,-front,2,.85,1.05,1,691,trim,0.0,door)
		_windows(pen,s,2,-w*.5,w*.5,y+1.0,d*.5,1,.9,1.0,0,693,trim,.4)
		for f in [1,3]:
			for level in levels:_windows(pen,s,f,-d*.25,d*.45,y+1.0+STOREY*level,w*.5,1,.8,.9,0,697+level,trim,.35)
		if levels>1:_windows(pen,s,0,-w*.5,w*.5,y+.95+STOREY,-front,2,.95,1.15,0,699,trim,.45)
		for sg in [-1.0,1.0]:pen.box(sg*(w*.28),y,y+.40,-d*.5+deep*.5,w*.36,deep-.1,_as(OXIDE,PLAIN_PAINT,.9))
		for k in [-.5,-.18,.18,.5]:pen.box(k*(w-.3),y,y+2.15,-d*.5+.14,.13,.13,_as(TIMBER,WOOD) if pick<.6 else trim,Pen.SIDES)
		_steps(pen,door,-d*.5,s.low,y,1.2,_as(CEMENT,RENDER))
	if pick<.62:
		var clay:=_as(_of(CLAY,_h(at,701)),TILE,.95)
		var a: Vector3=pen.at(-w*.5,y+2.12,-d*.5-.35);var b: Vector3=pen.at(w*.5,y+2.12,-d*.5-.35)
		var e: Vector3=pen.at(w*.5,y+2.85,front);var g: Vector3=pen.at(-w*.5,y+2.85,front)
		var n: Vector3=(Vector3.UP-pen.z*.5).normalized()
		pen.quad(a,b,e,g,n,clay);pen.quad(a-Vector3.UP*.07,b-Vector3.UP*.07,e-Vector3.UP*.07,g-Vector3.UP*.07,-n,_as(TIMBER,WOOD,.6))
	else:pen.box(0,y+2.45,y+2.58,-d*.5+deep*.5-.15,w,deep+.3,trim,Pen.FULL)
	_on_roof(pen,s,0,deep*.5,w,d-deep,top+.10,paint)
	_kolam(pen,s,0,-d*.5)

# --- three storeys and more ------------------------------------------------------------

## Three or four storeys: a lodge, quarters, a hostel, a family's houses one over another. A
## sunshade round every floor, an open stair or gallery, often a dark sheet roof over all.
static func _lodge(pen,s: Dictionary) -> void:
	var at: Vector2=s.at;var m: float=s.mirror
	var pick:=_h(at,711)
	var colours:=TAMIL if s.get("tamil",false) else KERALA
	var w: float=s.w-.9;var d: float=s.d-.9
	var paint:=_of(colours,_h(at,713));var second:=_mate(paint,colours,_h(at,717))
	var white:=_as(TRIMS[0],PLASTER,.92)
	var y:=_foot(pen,s,w,d,.45,_as(CEMENT,RENDER,.7))
	var levels: int=s.storeys;var top:=y+STOREY*levels
	var n:=maxi(2,roundi(w/3.1));var side:=maxi(1,roundi(d/3.4))
	var gallery: bool=(s.get("gallery",false) or _h(at,719)<.42) and d>8.0 and w>9.0
	var deep:=1.5 if gallery else 0.0
	pen.walls(0,y,top,deep*.5,w,d-deep,paint,Pen.SIDES,0 if s.near else n)
	pen.box(0,top,top+.14,0,w+.9,d+.9,white,Pen.FULL)
	for level in levels:
		var base:=y+STOREY*level
		if level>0 and s.mid:pen.box(0,base-.12,base,0,w+.24,d+.24,white if not gallery else _as(second,PLASTER),Pen.FULL)
		if gallery:
			# Rooms open off a gallery along the front, one to a floor.
			if level>0:pen.walls(0,base,base+.95,-d*.5+.07,w,.13,second)
			for k in n+1:
				if s.mid:pen.box(lerpf(-w*.5+.15,w*.5-.15,k/float(n)),base,base+STOREY-.12,-d*.5+.13,.24,.24,_as(second,PLASTER),Pen.SIDES)
		if not s.near:
			if s.mid:
				for f in 4:
					if not _blank(s,f) and not (gallery and f==0):pen.ledge(f,0,base+2.26,base+2.35,(d if f%2==0 else w)*.5,(w if f%2==0 else d),.5,white,false)
			continue
		var front:=d*.5-deep
		for f in 4:
			if _blank(s,f):continue
			var off:=front if f==0 else (d*.5 if f==2 else w*.5)
			var half:=(w if f%2==0 else d)*.5
			_windows(pen,s,f,-half,half,base+.92,off,n if f%2==0 else side,1.25,1.3,0 if pick<.7 else 2,723+level*4+f,white,0.0,m*w*.05 if f==0 and level==0 else INF)
			if not (gallery and f==0):pen.ledge(f,0,base+2.32,base+2.41,off,half*2.0+(.55 if f%2==0 else 0.0),.55,white,false)
		if gallery:
			for k in n:_door(pen,0,lerpf(-w*.5,w*.5,(k+.86)/n)-.35,base,front,.85,TIMBER)
		elif level>0 and _h(at,727)<.7:
			# Balconies at the front, the same column all the way up.
			for k in n:
				if (k+int(pick*7.0))%2==1:continue
				var u:=lerpf(-w*.5,w*.5,(k+.5)/n)
				pen.ledge(0,u,base-.10,base+.02,d*.5,2.5,1.0,white,false)
				pen.ledge(0,u,base+.02,base+.88,d*.5+.90,2.5,.09,_as(second,PLASTER),false)
				for sg in [-1.0,1.0]:pen.ledge(0,u+sg*1.2,base+.02,base+.88,d*.5,.09,.92,_as(second,PLASTER),false)
	if s.near:
		_door(pen,0,m*w*.05,y,d*.5-deep,1.4,Color(.10,.12,.12))
		_steps(pen,m*w*.05,-d*.5,s.low,y,2.0,_as(CEMENT,RENDER))
		s.porch=pen.at(m*w*.05,y+2.2,-d*.5-.35)
		_fittings(pen,s,w,d*.5,-d*.5,y,top)
	_parapet(pen,s,0,0,w+.6,d+.6,top+.14,.85,second,white)
	if _h(at,729)<.64:_truss(pen,s,0,0,w,d,top+.14,2.4)
	else:_on_roof(pen,s,0,0,w,d,top+.14,paint)

## Flats: a slab or a cross of bays with the same balconies and windows from the second floor to
## the top, cars under it on stilts, lift room and tanks above.
static func _tower(pen,s: Dictionary) -> void:
	var at: Vector2=s.at;var m: float=s.mirror
	var pick:=_h(at,741)
	var w: float=s.w-1.6;var d: float=s.d-1.6
	var paint:=_of(MODERN if pick<.6 else KERALA,_h(at,743));var second:=_of(ACCENTS,_h(at,747)) if pick<.5 else _mate(paint,KERALA,_h(at,747))
	pen.slot=256.0*(41+int(_h(at,749)*19.9))
	var levels: int=clampi(s.storeys,5,45)
	var y:=_foot(pen,s,w+1.6,d+1.6,.20,_as(CEMENT,RENDER,.8))
	var top:=y+STOREY*levels
	var n:=maxi(3,roundi(w/3.6))
	var white:=_as(TRIMS[0],PLASTER,.92)
	if minf(s.w,s.d)<9.0:
		# A slim part of a bigger block (the map draws many towers in parts): its walls and windows from
		# the ground up, a band every fifth floor, a parapet. The rest stands on the part beside it.
		w=s.w-.2;d=s.d-.2
		pen.walls(0,y,top,0,w,d,paint,Pen.STOOD,maxi(1,roundi(w/3.4)))
		for level in range(5,levels,5):pen.box(0,y+STOREY*level-.12,y+STOREY*level+.12,0,w+.16,d+.16,white,Pen.FULL)
		_parapet(pen,s,0,0,w,d,top,1.05,paint,white)
		return
	# Under the building: pillars and shade for the cars, or shops along a busy street.
	pen.box(0,y,y+STOREY,0,w-2.6,d-2.6,Color(.05,.05,.05,PLAIN_PAINT),Pen.SIDES)
	if s.town>.45 and _h(at,753)<(.75 if int(s.get("road",0))==3 else .30):
		var board:=_as(second,PLAIN_PAINT)
		for k in n:
			var seed:=_h(at+Vector2(k*7,3),821);var wide:=w/n-.7
			pen.plate(0,lerpf(-w*.5,w*.5,(k+.5)/n),y+.04,y+2.55,d*.5-.25,wide,Color(seed,(int(seed*37.0)%7+.02)/16.0,minf(wide/12.0,1.0),14.0/15.0),false,wide)
		pen.ledge(0,0,y+2.50,y+STOREY-.15,d*.5-.35,w,.5,board,false)
	for k in n+1:
		for sg in [-1.0,1.0]:pen.box(lerpf(-w*.5+.3,w*.5-.3,k/float(n)),y,y+STOREY,sg*(d*.5-.3),.55,.45,_as(CONCRETE,RENDER),Pen.SIDES)
	for k in maxi(1,roundi(d/6.0))-1:
		for sg in [-1.0,1.0]:pen.box(sg*(w*.5-.3),y,y+STOREY,lerpf(-d*.5,d*.5,(k+1.0)/maxi(1,roundi(d/6.0))),.45,.55,_as(CONCRETE,RENDER),Pen.SIDES)
	pen.walls(0,y+STOREY,top,0,w,d,paint,Pen.STOOD,n)
	pen.box(0,y+STOREY-.15,y+STOREY+.15,0,w+.3,d+.3,white,Pen.FULL)
	# Bays standing out at the corners break the block up; their colour runs up the whole height.
	var bay:=clampf(w*.26,3.4,6.5)
	for sg in [-1.0,1.0]:
		for sz in [-1.0,1.0]:
			pen.walls(sg*(w*.5-bay*.5+.8),y+STOREY,top+.9,sz*(d*.5-bay*.35+.8),bay,bay*.7,second if (sg*m>0)==(pick<.75) else paint,Pen.STOOD,maxi(1,roundi(bay/3.4)),11.0+sg*2.0)
	if s.rail<260.0:
		# Balconies one over the other on front and back between the bays; farther off, or up a high
		# block, slab and rail are one piece. The shader draws the doors behind them.
		var room:=w-bay*2-.4
		var fine: bool=s.mid and levels<=10
		var count:=clampi(roundi(room/4.4),1,4 if fine else 3)
		var wide:=minf(3.4,room/count-.5)
		var rail:=_as(second,PLASTER) if pick<.5 else SHEER
		for level in range(1,levels):
			var base:=y+STOREY*level
			for k in count:
				var u:=lerpf(-room*.5,room*.5,(k+.5)/count)
				for f in [0,2]:
					if not fine:pen.ledge(f,u,base-.10,base+1.0,d*.5,wide,1.2,rail if pick<.5 else white,false);continue
					pen.ledge(f,u,base-.10,base+.04,d*.5,wide,1.25,white,false)
					pen.ledge(f,u,base+.04,base+1.0,d*.5+1.16,wide,.07,rail,false,Pen.STOOD)
	# A strip of colour or glass up the stair, over the roof line.
	pen.box(m*w*.08,y,top+3.3,0,3.4,d+.5,_as(second,PLASTER))
	for f in [0,2]:
		for level in range(1,levels):pen.plate(f,m*w*.08,y+STOREY*level+.8,y+STOREY*level+2.0,(d+.5)*.5+.03,1.1,_glass(_h(at+Vector2(level,f),751),2),false,2.0)
	pen.box(m*w*.08,top+3.5,top+5.6,d*.10,3.0,3.6,white,Pen.STOOD) # the lift's machine room
	pen.box(m*w*.08,top+3.3,top+3.5,0,4.2,d*.6,white,Pen.FULL)
	_parapet(pen,s,0,0,w,d,top,1.05,paint,white)
	for k in 3:pen.drum(pen.at(-m*w*.25+k*1.5,top+.4,d*.12),.62,1.5,Color(.012,.013,.014,CLOTH),8)
	if pick>.45:
		# An open concrete frame crowns it.
		for sg in [-1.0,1.0]:
			pen.box(sg*(w*.5-.6),top,top+3.6,-d*.5+.4,.5,.5,white,Pen.SIDES)
		pen.box(0,top+3.4,top+3.8,-d*.5+.4,w-.6,.55,white,Pen.FULL)

## Offices, showrooms, a hospital or a hotel in town: floors of glass and coloured panels to the
## street, plain windows on the other sides.
static func _office(pen,s: Dictionary) -> void:
	var at: Vector2=s.at;var m: float=s.mirror
	var pick:=_h(at,761)
	var w: float=s.w-.4;var d: float=s.d-1.2
	var paint:=_of(MODERN if not s.get("tamil",false) else TAMIL,_h(at,763));var accent:=_of(ACCENTS,_h(at,767))
	if accent.r>accent.b*4.0 and accent.r>accent.g*2.5 and _h(at,769)>.15:accent=_of(STONES,_h(at,771)) # a strong red front is rare
	var levels: int=maxi(2,s.storeys)
	var y:=_foot(pen,s,w,s.d,.25,_as(CEMENT,RENDER,.7))
	var top:=y+3.6+STOREY*(levels-1)
	pen.floor_y=y+.6
	pen.walls(0,y,top,.4,w,d,paint,Pen.SIDES,maxi(2,roundi(w/3.2)))
	pen.box(0,top,top+.16,.4,w+.2,d+.2,_as(CONCRETE,RENDER),Pen.FULL)
	_parapet(pen,s,0,.4,w,d,top+.16,.95,paint,_as(TRIMS[0],PLASTER))
	var front:=d*.5-.4
	# The street side: panels of one colour round bands of dark glass.
	var panel:=_as(accent,PLAIN_PAINT) if pick<(.7 if levels<6 else .35) else _as(MODERN[0],PLAIN_PAINT)
	pen.ledge(0,0,y+3.5,top+1.0,front,w,.35,panel,false)
	# Street level: showrooms and shops, or a glass lobby with its doors.
	var fronts:=maxi(2,roundi(w/4.6));var let: bool=_h(at,775)<.35+.35*s.town
	for k in fronts:
		var x:=lerpf(-w*.5+.7,w*.5-.7,(k+.5)/fronts);var wide:=(w-1.4)/fronts-.35
		var seed:=_h(at+Vector2(k*7,5),821)
		if let:pen.plate(0,x,y+.05,y+2.75,front+.03,wide,Color(seed,(int(seed*37.0)%7+.02)/16.0,minf(wide/12.0,1.0),14.0/15.0),false,wide)
		else:pen.plate(0,x,y+.10,y+2.85,front+.03,wide,_glass(_lit(lerpf(.30,.62,seed)) if seed<.85 else .95,2),false,maxf(2.0,roundf(wide/1.2)))
	for level in range(1,levels):
		var base:=y+3.6+STOREY*(level-1)
		var bays:=maxi(2,roundi(w/3.6))
		for k in bays:
			if pick>.5 and k==int(pick*17.0)%bays:continue
			pen.plate(0,lerpf(-w*.5+.3,w*.5-.3,(k+.5)/bays),base+.55,base+2.55,front+.38,(w-.6)/bays-.35,_glass(_h(at+Vector2(k,level),771),2),false,3.0)
	var stone:=_as(_of(STONES,_h(at,773)),STONE)
	for sg in [-1.0,1.0]:pen.ledge(0,sg*(w*.5-.35),y,top+1.4,front,.7,.55,stone if pick<.5 else _as(TRIMS[0],PLASTER),false)
	pen.ledge(0,0,y+3.1,y+3.3,front,w,1.5,_as(CONCRETE,RENDER),false)
	s.front_y=y;s.front_off=front
	if levels>=5:
		# Lift room, water tanks and the chillers' housing.
		pen.walls(m*w*.22,top+.16,top+3.4,d*.16,minf(5.0,w*.4),minf(6.0,d*.4),paint)
		pen.box(m*w*.22,top+3.4,top+3.55,d*.16,minf(5.6,w*.45),minf(6.6,d*.45),_as(CONCRETE,RENDER),Pen.FULL)
		for k in 3:pen.drum(pen.at(-m*w*.22+k*1.5,top+.3,d*.15),.62,1.5,Color(.012,.013,.014,CLOTH),8)
		pen.box(-m*w*.20,top+.5,top+2.1,-d*.10,minf(4.0,w*.3),2.0,_as(STEEL,METAL,1.4),Pen.STOOD)
	_on_roof(pen,s,0,.4,w,d,top+.16,paint)

# --- beside the houses --------------------------------------------------------------------

## A shed by itself, or the lean-to kitchen, store or bathroom built on to a house.
static func shed(batch,centre: Vector2,along: Vector2,out: Vector2,s: Dictionary,annexe: bool) -> void:
	var pen:=Pen.new(batch,centre,along,out)
	var at: Vector2=s.at
	var pick:=_h(at,781)
	pen.slot=256.0*(13+int(_h(at,783)*27.9))
	s.near=s.rail<NEAR;s.mid=s.rail<FAR
	var w: float=s.w-.3;var d: float=s.d-.3
	var y:=_foot(pen,s,w+.08,d+.08,.12,_plinth(at))
	var tall:=2.25+.35*_h(at,787)
	if pick<.24:pen.box(0,y,y+tall,0,w,d,_as(LATERITE,STONE))
	elif pick<.42:pen.box(0,y,y+tall,0,w,d,_as(CEMENT,RENDER,1.25))
	else:pen.walls(0,y,y+tall,0,w,d,_of(OLD if not s.get("tamil",false) else TAMIL,_h(at,789)))
	_door(pen,0,-w*.18,y,d*.5,.8,TIMBER if pick<.7 else Color(.12,.26,.30))
	if w>2.8:pen.plate(0,w*.24,y+1.15,y+1.75,d*.5+.03,.65,_glass(_h(at,791)))
	for f in [1,3]:
		if d>2.6 and not _blank(s,f):pen.plate(f,0,y+1.15,y+1.75,w*.5+.03,.65,_glass(_h(at,793+f)))
	if annexe and pick>.6:
		pen.box(0,y+tall,y+tall+.12,0,s.w,s.d,_as(CONCRETE,RENDER),Pen.FULL)
		return
	var roof:=_as(_of(CLAY,_h(at,797)),TILE,.85) if pick<.40 else _as(_of(SHEETS,_h(at,799)),SHEET,lerpf(.55,.95,pick))
	if maxf(s.w,s.d)>=4.2 and not annexe:
		_gable(pen,0,0,s.w+.3,s.d+.3,y+tall,clampf(minf(s.w,s.d)*.24,.6,1.8),roof,_as(LATERITE,STONE) if pick<.24 else _as(CEMENT,RENDER,.8),.15,s.w>=s.d,s,.05)
		return
	# One slope, falling to the back.
	var fall:=minf(.8,s.d*.18)
	var W: float=s.w*.5+.05;var D: float=s.d*.5+.15
	var a: Vector3=pen.at(-W,y+tall+fall,-D);var b: Vector3=pen.at(W,y+tall+fall,-D);var e: Vector3=pen.at(W,y+tall+.02,D);var g: Vector3=pen.at(-W,y+tall+.02,D)
	var n: Vector3=(Vector3.UP+pen.z*fall/s.d).normalized()
	pen.quad(a,b,e,g,n,roof,PackedVector2Array([Vector2(0,0),Vector2(W*2,0),Vector2(W*2,D*2),Vector2(0,D*2)]))
	pen.quad(a-Vector3.UP*.05,b-Vector3.UP*.05,e-Vector3.UP*.05,g-Vector3.UP*.05,-n,_as(roof,roof.a,.45))
	var grey:=_as(CEMENT,RENDER,.8)
	pen.box(0,y+tall,y+tall+fall-.05,-d*.5+.06,w,.12,grey)
	for sg in [-1.0,1.0]:pen.triangle(pen.at(sg*w*.5,y+tall,-d*.5),pen.at(sg*w*.5,y+tall,d*.5),pen.at(sg*w*.5,y+tall+fall-.05,-d*.5),pen.x*sg,grey)

## A long hall: a cashew factory, a store, a workshop, a mill, a school wing under tiles. Gables
## side by side where it is wide, openings along both long walls. s.w is the longer side.
static func hall(batch,centre: Vector2,along: Vector2,out: Vector2,s: Dictionary) -> void:
	var pen:=Pen.new(batch,centre,along,out)
	var at: Vector2=s.at
	var pick:=_h(at,961)
	pen.slot=256.0*(13+int(_h(at,963)*27.9))
	s.near=s.rail<NEAR;s.mid=s.rail<FAR
	var length: float=s.w;var depth: float=s.d
	var tiled: bool=pick<.42 and not s.get("industry",false)
	var spans:=maxi(1,ceili(depth/(13.0 if tiled else 19.0)))
	var tall:=3.4+1.3*_h(at,967) if depth<18.0 else 5.0+2.0*_h(at,967)
	# A measured height is that of the roof's middle, half way up the slope.
	if s.get("tall",0.0)>0.0:tall=clampf(s.tall-depth/spans*(.27 if tiled else .13)*.5-.2,2.9,12.5)
	var w:=length-1.0;var d:=depth-1.0
	var y:=_foot(pen,s,w+.1,d+.1,.2,_plinth(at))
	var paint:=_of(OLD,_h(at,969))
	var steel: bool=not tiled and pick>.72 # clad in sheet down to a low wall
	if steel:
		pen.walls(0,y,y+1.2,0,w,d,paint,Pen.SIDES)
		var skin:=_as(_of(SHEETS,_h(at,971)),SHEET,.9)
		for f in 4:pen.plate(f,0,y+1.2,y+tall,(d if f%2==0 else w)*.5,w if f%2==0 else d,skin,false,w if f%2==0 else d)
	else:pen.walls(0,y,y+tall,0,w,d,paint,Pen.SIDES)
	var roof:=_as(_of(CLAY,_h(at,973)),TILE,lerpf(.6,.95,pick)) if tiled else _as(_of(SHEETS,_h(at,977)),SHEET,lerpf(.6,1.0,_h(at,979)))
	var gable:=_as(paint,PLASTER) if not steel else _as(_of(SHEETS,_h(at,971)),SHEET,.85)
	for k in spans:
		var z:=((k+.5)/spans-.5)*depth
		_gable(pen,0,z,length+.4,depth/spans+(.5 if spans==1 else 0.0),y+tall,depth/spans*(.27 if tiled else .13),roof,gable,.3,true,s,.06)
		if s.mid and not tiled and pick>.5:
			# Turning ventilators along the ridge.
			for v in maxi(1,int(length/14.0)):pen.drum(pen.at((v+.5)/maxi(1,int(length/14.0))*length-length*.5,y+tall+depth/spans*.13,z),.32,.5,_as(STEEL,METAL,1.3),6,true)
	var trim:=_as(CONCRETE,RENDER,.8)
	var bays:=maxi(2,floori(w/4.2))
	for f in [0,2]:
		for k in bays:
			var x:=((k+.5)/bays-.5)*w
			if k%5==2:
				var door:=_of(SHEETS,_h(at+Vector2(k,f),981))
				pen.plate(f,x,y,y+3.0,d*.5+.04,3.0,_as(door,SHEET,.6),false,3.0)
				if s.mid:pen.ledge(f,x,y+3.05,y+3.17,d*.5,3.6,1.1,trim)
				continue
			if steel:continue
			pen.plate(f,x,y+1.2,y+2.5,d*.5+.03,1.6,_glass(_h(at+Vector2(k,f),983),1 if tiled else 0),false,3.0)
			if s.mid:pen.ledge(f,x,y+2.62,y+2.70,d*.5,2.0,.5,trim)
			if tall>6.4:pen.plate(f,x,y+tall-2.1,y+tall-.8,d*.5+.03,2.2,_glass(_h(at+Vector2(k,f),991),0),false,4.0)
		if s.mid and not steel:
			for k in bays+1:pen.ledge(f,(k/float(bays)-.5)*w,y,y+tall-.1,d*.5,.36,.18,_as(paint,PLASTER),false,Pen.SIDES)
	for f in [1,3]:
		for k in spans:
			var z:=((k+.5)/spans-.5)*depth
			pen.plate(f,z,y+tall+depth/spans*.02,y+tall+depth/spans*.02+.6,w*.5+.05,1.1,_glass(_h(at+Vector2(f,k),987)),false,2.0)

# --- far off ---------------------------------------------------------------------------------

## The outward look of the building draw() would put up: {kind, wall, bare, roofed (else a bare
## slab), roof, hip, lift (m the roof stands over the walls)}. For houses drawn as plain boxes.
static func look(s: Dictionary) -> Dictionary:
	var at: Vector2=s.at
	var kind:=family(s)
	var none:=Color(0,0,0,0)
	var out:={kind=kind,wall=Color.WHITE,bare=false,roofed=false,roof=none,hip=false,lift=0.0}
	var colours:=TAMIL if s.get("tamil",false) else KERALA
	match kind:
		TILED:
			out.bare=_h(at,401)<.22
			out.wall=LATERITE if out.bare else _of(OLD,_h(at,403))
			out.roof=_as(_of(CLAY,_h(at,421)),TILE,lerpf(.42,.95,_h(at,423)));out.hip=_h(at,427)<.62
		SLOPED:
			out.wall=_of(KERALA,_h(at,503));out.roof=_as(_of(ROOF_TILES,_h(at,509)),TILE,1.15);out.hip=_h(at,501)<.28
		BOX:out.wall=_of(MODERN,_h(at,543))
		SMALL:
			var pick:=_h(at,601)
			out.bare=pick<.26
			out.wall=LATERITE if out.bare else (CEMENT if pick<.40 else _of(OLD,_h(at,607)))
			if pick<=.78:out.roof=_as(_of(CLAY,pick*3.1),TILE,.8) if pick<.36 else _as(_of(SHEETS,_h(at,613)),SHEET,lerpf(.6,1.0,_h(at,617)))
		PLAIN:out.wall=CEMENT if _h(at,629)<.13 else _of(TAMIL,_h(at,623))
		VILLAGE:
			out.wall=TRIMS[0] if _h(at,663)<.5 else _of(TAMIL,_h(at,667))
			out.roof=THATCH if _h(at,661)<.20 and s.w*s.d<70.0 else _as(_of(CLAY,_h(at,677)),TILE,.9);out.roofed=true
		ROW:out.wall=_of(TAMIL,_h(at,683))
		LODGE:out.wall=_of(colours,_h(at,713))
		TOWER:out.wall=_of(MODERN if _h(at,741)<.6 else KERALA,_h(at,743))
		OFFICE:out.wall=_of(MODERN,_h(at,763))
		_:out.wall=_of(KERALA,_h(at,443))
	if (kind==SLAB and _h(at,487)<.54) or (kind==LODGE and _h(at,729)<.64):
		out.roof=_as(_of(SHEETS,_h(at,331)),SHEET,lerpf(.72,1.0,_h(at,333)));out.hip=_h(at,347)<.30;out.lift=2.3
	out.roofed=out.roofed or out.roof.a>0.0
	return out

## A building hundreds of metres from the line: a box with its windows in the shader and its
## roof, in the colours draw() would give it. 10 to 18 triangles. Needs w, d, storeys, low,
## high, at, town, tamil; for a `hall` also tall (the measured
## height, 0: unknown).
static func distant(batch,centre: Vector2,along: Vector2,out: Vector2,s: Dictionary,is_hall: bool=false) -> void:
	var pen:=Pen.new(batch,centre,along,out)
	var at: Vector2=s.at
	var it:=look(s)
	var y: float=s.high+.45
	pen.floor_y=y
	pen.slot=256.0*((1+int(_h(at,311)*11.9)) if it.kind==BOX or _h(at,309)<.16 else ((41+int(_h(at,749)*19.9)) if it.kind==TOWER else 13+int(_h(at,311)*27.9)))
	s.near=false;s.mid=false
	var top: float=y+STOREY*s.storeys+(1.8 if is_hall else 0.0)
	if is_hall and s.get("tall",0.0)>0.0:top=y+clampf(s.tall-minf(s.w,s.d)*.07,2.9,12.5)
	var roof: Color=it.roof
	if is_hall:roof=_as(_of(SHEETS,_h(at,977)),SHEET,lerpf(.6,1.0,_h(at,979)));it.lift=0.0
	var pitched: bool=is_hall or it.roofed
	var inset:=.5 if pitched and it.lift==0.0 else .1
	var w: float=s.w-inset*2;var d: float=s.d-inset*2
	if it.bare:pen.box(0,s.low-.5,top,0,w,d,_as(it.wall,STONE),Pen.SIDES)
	else:pen.walls(0,s.low-.5,top+(0.0 if pitched and it.lift==0.0 else .55),0,w,d,it.wall,Pen.SIDES,maxi(1,roundi(w/3.0)))
	if not pitched or it.lift>0.0:pen.quad(pen.at(-w*.5,top+.5,-d*.5),pen.at(w*.5,top+.5,-d*.5),pen.at(w*.5,top+.5,d*.5),pen.at(-w*.5,top+.5,d*.5),Vector3.UP,_as(CONCRETE,RENDER,.85))
	if it.kind==TOWER:pen.box(s.w*.08,top,top+3.4,0,3.4,d*.7,_as(it.wall,PLASTER),Pen.STOOD) # stair and lift
	if not pitched:return
	var base: float=top+it.lift
	var rise:=clampf(minf(s.w,s.d)*(.28 if roof.a==TILE else (.39 if roof==THATCH else .15)),.7,2.8)
	if it.hip and not is_hall:_hip(pen,0,0,s.w,s.d,base,rise,roof,s)
	else:_gable(pen,0,0,s.w,s.d,base,rise,roof,_as(it.wall,PLASTER) if it.lift==0.0 else _as(roof,SHEET,.8),inset,s.w>=s.d,s,.06)
