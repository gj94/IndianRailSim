extends RefCounted
## The elephant works of the Walayar ghat (docs/walayar-ghat.md sections 4 and 8,
## ghat.json "elephants"; docs/ghat-works.md):
## - solar fences: the 12 V ground fence (posts and five strands, 1.5 m) and, on line A's
##   forest side in Kerala, the hanging fence (tall poles, a top wire, wires dangling to
##   about 1.3 m off the ground) (TNM21, TNM22);
## - the fence of old rails on line B in Tamil Nadu (DTNext 2026);
## - the elephant-proof trench near Madukkarai, read from the line as its spoil bank and
##   the dark cut beyond (MONG 2017);
## - the AI camera towers (Madukkarai range: 12 towers, 500 m apart, thermal and normal
##   cameras, solar powered) (DTN26, ETV26, DTE);
## - solar lamps along line B Kanjikode-Walayar and at the two lit cuttings on line A;
## - the underpasses' approaches (earth ramps down to the opening, masonry wing walls,
##   old-rail guide fences funnelling to the mouth) and Project Kaliru's earth ramps up
##   the bank (3 each side over 250 m) with its one watchtower (MONG 2018);
## - the honeybee alarm at the crossing between Kanjikode and Walayar (TNM21).
## Small parts go into the chunk's merged detail surface; faces that need the atlas into
## the ghat sign surface; earth and stone into the ghat rock surface.
const W := preload("res://game/ghat_works.gd")
const Data := preload("res://game/ghat_data.gd")
const FENCE_STEP := 4.0
const GALV := Color(.62,.63,.61)  # galvanised steel
const RUST := Color(.30,.23,.19)  # old rails, rust under grime
const WIRE := Color(.55,.56,.55)
# Atlas cells (tools/make_ghat_atlas.gd).
const CELL_WHITE := Rect2(8,904,48,48)
const CELL_SOLAR := Rect2(512,896,128,64)
const CELL_GLASS := Rect2(264,904,48,48)
const CELL_YELLOW := Rect2(72,904,48,48)
const CELL_TRIANGLE := Rect2(768,256,256,256)
const CELL_AI := Rect2(640,896,384,64)

static func add(w: Dictionary) -> void:
	var data: Dictionary=w.data
	for piece in w.pieces:
		for fence in Data.within(data.fences,piece.s,piece.e):
			_fence(w,piece,fence)
		for tower in Data.within(data.towers,piece.s,piece.e-.001):
			if tower.g>=piece.s and tower.g<piece.e:_tower(w,piece,tower)
		for lamps in Data.within(data.lamps,piece.s,piece.e):
			_lamps(w,piece,lamps)
		for under in Data.within(data.underpasses,piece.s,piece.e-.001):
			if under.g>=piece.s and under.g<piece.e:_underpass(w,piece,under)
		for ramps in Data.within(data.ramps,piece.s,piece.e):
			_ramps(w,piece,ramps)
		if data.alarm>=piece.s and data.alarm<piece.e:_alarm(w,piece,data.alarm)

## The side (+1 or -1 along the piece's outward normal) that faces north.
static func north(f: Dictionary) -> float:
	return 1.0 if (f.right as Vector3).z<0 else -1.0

# --- fences -----------------------------------------------------------------

static func _fence(w: Dictionary,piece: Dictionary,fence: Dictionary) -> void:
	var lo:=maxf(piece.s,fence.g0);var hi:=minf(piece.e,fence.g1)
	if lo>=hi:return
	var mid:=W.frame(piece,(lo+hi)*.5)
	var kind: String=fence.kind
	var sides:=[-1.0,1.0]
	if fence.sides=="north":sides=[north(mid)]
	# Line A's Kerala fence (main axis): the hanging fence on its forest (north) side.
	var main_axis:=int(floor((lo+20000.0)/Data.SLOT_BASE))==Data.MAIN_SLOT
	for side in sides:
		var style:=kind
		if kind=="solar_fence_ground" and main_axis and side==north(mid):style="hanging"
		var offset: float={solar_fence_ground=10.5,hanging=11.5,old_rail_fence=9.0,elephant_proof_trench=24.0}.get(style,10.0)
		var run:=[]
		var s:=ceilf(lo/FENCE_STEP)*FENCE_STEP
		var end:=hi
		if hi>=piece.e-.001 and fence.g1>piece.e:end=ceilf(piece.e/FENCE_STEP)*FENCE_STEP
		while s<=end+.001:
			var p:=_fence_point(w,piece,s,side,offset,style)
			if p==Vector3.INF:
				_emit(w,run,style,side);run=[]
			else:
				run.append(p)
			s+=FENCE_STEP
		_emit(w,run,style,side)

## Where the fence stands at s (absolute, on the ground), or INF where it breaks
## (bridges, stations, the underpasses' mouths, steep cut faces, roads, water).
static func _fence_point(w: Dictionary,piece: Dictionary,s: float,side: float,offset: float,style: String) -> Vector3:
	var geo=w.geo
	var c=w.c
	if W.on_bridge(geo,s,6.0 if style!="old_rail_fence" else 14.0):return Vector3.INF
	if style!="elephant_proof_trench" and W.in_rock_cut(s,4.0):return Vector3.INF
	var f:=W.frame(piece,s)
	if W.near_station(geo,f.p,40):return Vector3.INF
	var d:=offset
	# The trench runs on the forest side of both lines: beyond line B where it runs
	# alongside (split 9 near Madukkarai, up to 135 m off).
	if style=="elephant_proof_trench":
		for k in range(10,170,20):
			if not W.track_clear(geo,f.p+f.right*side*float(k),8.0):d=maxf(d,k+offset)
	# Keep clear of the other line, loops and signals.
	if not W.track_clear(geo,f.p+f.right*side*d,3.0):
		var o:=W.outer(geo,f,side,3.0,offset+14.0,offset)
		if o==INF:return Vector3.INF
		d=o
	var p: Vector3=f.p+f.right*side*d
	var lp:=W.local(c,p)
	if lp.x<-8 or lp.z<-8 or lp.x>520 or lp.z>520:return Vector3.INF
	var g: float=W.ground(c,p.x,p.z)
	# In a cutting the fence runs along the crest; on steep faces and high banks it breaks.
	if absf(g-(f.p.y-.15))>3.0 and style!="elephant_proof_trench":
		return Vector3.INF
	var cx:=clampf(lp.x,0,511.9);var cz:=clampf(lp.z,0,511.9)
	if c._class_at(cx,cz) in [2,4,5,6,8]:return Vector3.INF
	if c._near_mapped_rail(Vector2(lp.x,lp.z),5):return Vector3.INF
	return Vector3(p.x,g,p.z)

static func _emit(w: Dictionary,run: Array,style: String,side: float) -> void:
	if run.size()<2:return
	match style:
		"solar_fence_ground":_ground_fence(w,run)
		"hanging":_hanging_fence(w,run)
		"old_rail_fence":_rail_fence(w,run)
		"elephant_proof_trench":_trench(w,run,side)
	W.count(w,style+"_m",roundi((run.size()-1)*FENCE_STEP))

## Thin double-sided ribbon between two tile-local points.
static func _wire(c,a: Vector3,b: Vector3,colour: Color,width: float=.025) -> void:
	var n:=(b-a).cross(Vector3.UP).normalized()
	if n.length_squared()<.5:n=Vector3.FORWARD
	var up:=Vector3(0,width,0)
	c.batch.quad(W.DETAIL,a,b,b+up,a+up,n,colour)
	c.batch.quad(W.DETAIL,b,a,a+up,b+up,-n,colour)

static func _ground_fence(w: Dictionary,run: Array) -> void:
	var c=w.c
	var post:=W.col(GALV.r,GALV.g,GALV.b,W.METAL)
	var wire:=W.col(WIRE.r,WIRE.g,WIRE.b)
	var feet:=[]
	for p: Vector3 in run:
		var lp:=W.local(c,p)
		c.batch.box(W.DETAIL,lp+Vector3(0,.78,0),Vector3(.06,1.6,.06),post)
		feet.append(lp)
	for i in range(1,feet.size()):
		for h in [.3,.55,.8,1.05,1.35]:
			_wire(c,feet[i-1]+Vector3(0,h,0),feet[i]+Vector3(0,h,0),wire,.02)
	# A yellow warning plate every tenth post.
	for i in range(0,feet.size(),10):
		var n:=Vector3(1,0,0)
		if i+1<feet.size():n=(feet[i+1]-feet[i]).cross(Vector3.UP).normalized()
		c.batch.box(W.DETAIL,feet[i]+Vector3(0,1.2,0)+n*.05,Vector3(.25,.18,.02),W.col(.92,.76,.10),Basis.looking_at(n,Vector3.UP))

static func _hanging_fence(w: Dictionary,run: Array) -> void:
	var c=w.c
	var post:=W.col(GALV.r,GALV.g,GALV.b,W.METAL)
	var wire:=W.col(WIRE.r,WIRE.g,WIRE.b)
	# Poles every second point (8 m), the top wire at 4.4 m, droppers every 0.5 m to 1.3 m.
	var poles:=[]
	for i in range(0,run.size(),2):poles.append(W.local(c,run[i]))
	if poles.size()<2:return
	for p: Vector3 in poles:
		c.batch.box(W.DETAIL,p+Vector3(0,2.3,0),Vector3(.09,4.6,.09),post)
		c.batch.box(W.DETAIL,p+Vector3(0,4.45,0),Vector3(.5,.06,.06),post,Basis())
	for i in range(1,poles.size()):
		var a: Vector3=poles[i-1];var b: Vector3=poles[i]
		var top_a:=a+Vector3(0,4.4,0);var top_b:=b+Vector3(0,4.4,0)
		_wire(c,top_a,top_b,wire,.03)
		var n:=maxi(2,roundi(a.distance_to(b)/.5))
		var side:=(b-a).cross(Vector3.UP).normalized()
		for k in range(1,n):
			var t:=k/float(n)
			var top:=top_a.lerp(top_b,t)-Vector3(0,.15*sin(PI*t),0) # the top wire sags
			var foot_y:=lerpf(a.y,b.y,t)+1.3
			# Vertical ribbon, both faces.
			var bottom:=Vector3(top.x,foot_y,top.z)
			var x:=(b-a).normalized()*.012
			c.batch.quad(W.DETAIL,bottom-x,bottom+x,top+x,top-x,side,wire)
			c.batch.quad(W.DETAIL,bottom+x,bottom-x,top-x,top+x,-side,wire)

static func _rail_fence(w: Dictionary,run: Array) -> void:
	var c=w.c
	var rust:=W.col(RUST.r,RUST.g,RUST.b)
	var feet:=[]
	# Posts every 2 m (two per fence step): old rails standing 1.8 m, two rails across.
	for i in run.size():
		feet.append(W.local(c,run[i]))
		if i+1<run.size():feet.append(W.local(c,(run[i]+run[i+1])*.5))
	for i in feet.size():
		var p: Vector3=feet[i]
		var dir: Vector3=(feet[mini(i+1,feet.size()-1)]-feet[maxi(i-1,0)]);dir.y=0
		var basis:=Basis.looking_at(dir.normalized() if dir.length()>.1 else Vector3.FORWARD,Vector3.UP)
		c.batch.box(W.DETAIL,p+Vector3(0,.85,0),Vector3(.08,1.9,.14),rust,basis)
	for i in range(1,feet.size()):
		for h in [.75,1.55]:
			c.batch.beam(W.DETAIL,feet[i-1]+Vector3(0,h,0),feet[i]+Vector3(0,h,0),.07,rust,.15)

## The trench (2.5 m wide, 2 m deep): the dark cut with its spoil heaped on the line's side.
static func _trench(w: Dictionary,run: Array,side: float) -> void:
	var c=w.c
	var spoil:=W.col(.60,.47,.35,W.EARTH)
	var dark:=W.col(.12,.10,.08,W.EARTH)
	var rows:=[]
	for i in run.size():
		var p: Vector3=run[i]
		var q: Vector3=run[mini(i+1,run.size()-1)]-run[maxi(i-1,0)];q.y=0
		var out:=q.normalized().cross(Vector3.UP)
		# out * side points away from the line (runs are built in the direction of chainage).
		var pts:=[]
		for k in [[-3.2,.03],[-2.2,.9],[-1.4,.95],[-.6,.1],[-.5,.05],[2.0,.05]]:
			var a: Vector3=p+out*k[0]*side
			pts.append(W.local(c,Vector3(a.x,W.ground(c,a.x,a.z)+k[1],a.z)))
		rows.append(pts)
	for i in range(1,rows.size()):
		for k in 5:
			W.rock_quad(w,rows[i-1][k],rows[i][k],rows[i][k+1],rows[i-1][k+1],dark if k==4 else spoil,.9,Vector3.UP)

# --- camera towers ------------------------------------------------------------

## A 15 m galvanised lattice tower: three legs tapering, braced every 2.5 m, a platform
## with a railing, two camera housings looking up and down the line, a solar array on
## a frame, the equipment cabinet at the foot and a chain-link compound.
static func _tower(w: Dictionary,piece: Dictionary,tower: Dictionary) -> void:
	var c=w.c
	var f:=W.frame(piece,tower.g)
	var side:=north(f) if tower.side=="north" else -north(f)
	var d:=W.outer(w.geo,f,side,4.0,30.0,6.0)
	if d==INF:return
	d+=2.5
	var base_abs: Vector3=f.p+f.right*side*d
	var g: float=W.ground(c,base_abs.x,base_abs.z)
	# Not down a cut face: stand on the crest instead.
	if absf(g-f.p.y)>3.0:
		var o:=d
		while o<d+30.0:
			var q: Vector3=f.p+f.right*side*o
			var h: float=W.ground(c,q.x,q.z)
			var h2: float=W.ground(c,q.x+f.right.x*side*2.0,q.z+f.right.z*side*2.0)
			if absf(h2-h)<.6:break
			o+=1.0
		base_abs=f.p+f.right*side*(o+2.0)
		g=W.ground(c,base_abs.x,base_abs.z)
	var base:=W.local(c,Vector3(base_abs.x,g,base_abs.z))
	var height: float=tower.height
	var steel:=W.col(GALV.r,GALV.g,GALV.b,W.METAL)
	var toward: Vector3=-f.right*side # towards the track
	var legs:=[]
	for k in 3:
		var a:=TAU*k/3.0+.5
		legs.append(Vector3(cos(a),0,sin(a)))
	var foot_r:=1.3;var top_r:=.45
	var corner:=func(k: int,h: float) -> Vector3:
		var r:=lerpf(foot_r,top_r,h/height)
		return base+legs[k]*r+Vector3(0,h,0)
	for k in 3:
		c.batch.beam(W.DETAIL,corner.call(k,0.0),corner.call(k,height),.09,steel)
		var h:=0.0
		while h<height-.1:
			var h2:=minf(height,h+2.5)
			var nk:=(k+1)%3
			c.batch.beam(W.DETAIL,corner.call(k,h2),corner.call(nk,h2),.05,steel)
			c.batch.beam(W.DETAIL,corner.call(k,h),corner.call(nk,h2),.04,steel)
			h=h2
	# Platform and railing.
	var top:=base+Vector3(0,height,0)
	c.batch.box(W.DETAIL,top+Vector3(0,.05,0),Vector3(1.9,.1,1.9),steel)
	for k in 4:
		var a:=Vector3(.95,0,.95).rotated(Vector3.UP,PI*.5*k)
		var b:=Vector3(.95,0,.95).rotated(Vector3.UP,PI*.5*(k+1))
		c.batch.beam(W.DETAIL,top+a+Vector3(0,1.0,0),top+b+Vector3(0,1.0,0),.04,steel)
		c.batch.beam(W.DETAIL,top+a,top+a+Vector3(0,1.0,0),.04,steel)
	# Cameras on a short mast: a thermal and a normal housing, one each way along the line.
	c.batch.beam(W.DETAIL,top,top+Vector3(0,1.6,0),.08,steel)
	for k in 2:
		var dir: Vector3=f.along*(1.0 if k==0 else -1.0)
		var basis:=Basis.looking_at(-(dir*.8+toward*.35).normalized(),Vector3.UP)
		var at:=top+Vector3(0,1.45-.3*k,0)+dir*.25
		c.batch.box(W.DETAIL,at,Vector3(.24,.24,.5),W.col(.90,.90,.88),basis)
		c.batch.box(W.DETAIL,at+Vector3(0,.15,0),Vector3(.3,.03,.6),W.col(.88,.88,.86),basis)
		W.sign_face(w,at-(basis.z)*.26,-(basis.z),Vector2(.18,.16),CELL_GLASS)
	# Solar array on a frame at about 4 m, facing south, and the plate.
	var south:=Vector3(0,0,1)
	var panel_c:=base+Vector3(0,4.2,0)+south*1.2
	var tilt:=deg_to_rad(18.0)
	var e:=Vector3(1,0,0)*1.0
	var up:=Vector3(0,sin(tilt),-cos(tilt))*.75*-1.0
	var normal:=Vector3(0,cos(tilt),sin(tilt)).normalized()
	W.sign_quad(w,panel_c-e-up,panel_c+e-up,panel_c+e+up,panel_c-e+up,normal,CELL_SOLAR)
	c.batch.beam(W.DETAIL,base+south*.6+Vector3(0,3.6,0),panel_c,.05,steel)
	# Cabinet at the foot, the AI plate on it, the compound fence.
	var cab: Vector3=base+toward*1.9+Vector3(0,.8,0)
	var cbasis:=Basis.looking_at(-toward,Vector3.UP)
	c.batch.box(W.DETAIL,cab,Vector3(.9,1.6,.6),W.col(.82,.82,.78),cbasis)
	c.batch.box(W.DETAIL,cab-Vector3(0,.75,0),Vector3(1.1,.15,.8),W.col(.55,.55,.52),cbasis)
	W.sign_face(w,cab+toward*.31+Vector3(0,.35,0),toward,Vector2(.85,.15),CELL_AI)
	var corners:=[]
	for k in 4:corners.append(base+Vector3(2.6,0,2.6).rotated(Vector3.UP,PI*.5*k))
	for k in 4:
		var a: Vector3=corners[k];var b: Vector3=corners[(k+1)%4]
		a.y=W.ground(c,a.x+c.origin.x,a.z+c.origin.z);b.y=W.ground(c,b.x+c.origin.x,b.z+c.origin.z)
		c.batch.box(W.DETAIL,a+Vector3(0,.9,0),Vector3(.06,1.8,.06),steel)
		for h in [.1,.9,1.75]:_wire(c,a+Vector3(0,h,0),b+Vector3(0,h,0),W.col(.5,.52,.5),.035)
	W.count(w,"towers")

# --- solar lamps ----------------------------------------------------------------

static func _lamps(w: Dictionary,piece: Dictionary,lamps: Dictionary) -> void:
	var lo:=maxf(piece.s,lamps.g0);var hi:=minf(piece.e,lamps.g1)
	var spacing: float=lamps.spacing
	var k:=ceili(lo/spacing)
	while k*spacing<hi:
		var s:=k*spacing
		var f:=W.frame(piece,s)
		var sides:=[-1.0,1.0] if lamps.both else [north(f)]
		for side in sides:
			# Staggered on the two sides.
			var at:=s if side>0 or not lamps.both else s+spacing*.5
			if at>=hi:continue
			_lamp(w,piece,at,side)
		k+=1

static func _lamp(w: Dictionary,piece: Dictionary,s: float,side: float) -> void:
	var c=w.c
	if W.on_bridge(w.geo,s,6):return
	var f:=W.frame(piece,s)
	if W.near_station(w.geo,f.p,30):return
	var d:=W.outer(w.geo,f,side,2.6,10.0,3.0)
	if d==INF:return
	d+=.6
	var p: Vector3=f.p+f.right*side*d
	var lp:=W.local(c,p)
	if lp.x<0 or lp.z<0 or lp.x>512 or lp.z>512:return
	var g: float=W.ground(c,p.x,p.z)
	if absf(g-f.p.y)>2.0:return
	var foot:=Vector3(lp.x,g,lp.z)
	var steel:=W.col(GALV.r,GALV.g,GALV.b,W.METAL)
	var toward: Vector3=-f.right*side
	c.batch.box(W.DETAIL,foot+Vector3(0,.15,0),Vector3(.4,.3,.4),W.col(.62,.61,.58)) # footing
	c.batch.beam(W.DETAIL,foot,foot+Vector3(0,6.2,0),.085,steel)
	var arm_end:=foot+Vector3(0,6.0,0)+toward*1.1
	c.batch.beam(W.DETAIL,foot+Vector3(0,5.85,0),arm_end,.05,steel)
	# LED head (lit at night) under the arm's end.
	var head:=arm_end+Vector3(0,-.06,0)
	c.batch.box(W.DETAIL,head+Vector3(0,.03,0),Vector3(.22,.07,.5),W.col(.30,.31,.31,W.METAL),Basis.looking_at(toward,Vector3.UP))
	var hb:=Basis.looking_at(toward,Vector3.UP)
	var hx: Vector3=hb.x*.09;var hz: Vector3=hb.z*.22
	W.sign_quad(w,head-hx-hz,head+hx-hz,head+hx+hz,head-hx+hz,Vector3.DOWN,CELL_WHITE,Color(1,1,1,0))
	# Panel on top, tilted to the south.
	var tilt:=deg_to_rad(15.0)
	var pc:=foot+Vector3(0,6.35,0)
	var e:=Vector3(.45,0,0)
	var up:=Vector3(0,sin(tilt),-cos(tilt))*-.33
	W.sign_quad(w,pc-e-up,pc+e-up,pc+e+up,pc-e+up,Vector3(0,cos(tilt),sin(tilt)),CELL_SOLAR)
	c.batch.box(W.DETAIL,pc-Vector3(0,.06,0),Vector3(.92,.04,.6),steel)
	# Battery box at 2.8 m.
	c.batch.box(W.DETAIL,foot+Vector3(0,2.8,0)-toward*.14,Vector3(.32,.45,.22),W.col(.86,.86,.82),hb)
	W.count(w,"lamps")

# --- underpasses, ramps, the watchtower ---------------------------------------------

## The approaches of an elephant underpass: earth ramps graded down from the forest floor
## to the opening on both sides, masonry wing walls at the four corners, and old-rail
## guide fences splaying out from the mouth to lead the herds in.
static func _underpass(w: Dictionary,piece: Dictionary,under: Dictionary) -> void:
	var c=w.c
	var span: Dictionary=w.geo.bridge_at(under.g)
	var g0: float=float(span.get("start",under.g-under.span*.5))
	var g1: float=float(span.get("end",under.g+under.span*.5))
	var half:=(g1-g0)*.5
	var mid:=(g0+g1)*.5
	var f:=W.frame(piece,mid)
	var rail_y: float=f.p.y
	var dry:=Data.tamil_nadu(mid)
	for side in [-1.0,1.0]:
		var inner:=5.5;var outer:=30.0
		var pi: Vector3=f.p+f.right*side*inner
		var floor_y: float=W.ground(c,pi.x,pi.z)
		# The approach: a trampled earth track on the ground, as wide as the opening at the
		# mouth and narrowing a little outwards (the herds' path), into the opening.
		var rows:=[]
		for k in 7:
			var t:=k/6.0
			var d:=lerpf(inner,outer,t)
			var row:=[]
			var wide:=lerpf(half-1.0,half-4.0,t)
			for e in [-wide,wide]:
				var p: Vector3=f.p+f.right*side*d+f.along*e
				row.append(W.local(c,Vector3(p.x,W.ground(c,p.x,p.z)+.06,p.z)))
			rows.append(row)
		var earth:=W.col(.42,.33,.25,W.EARTH)
		for k in range(1,rows.size()):
			W.rock_quad(w,rows[k-1][0],rows[k-1][1],rows[k][1],rows[k][0],earth,dry,Vector3.UP,.3)
		# Wing walls: masonry, from the abutment face splaying out and down.
		var stone:=W.col(.72,.68,.62,W.MASONRY)
		for e in [-1.0,1.0]:
			var root: Vector3=f.p+f.right*side*4.5+f.along*e*half
			# A long wall across the bank's end stands here instead (bridge_end_banks.gd).
			const Ends:=preload("res://game/bridge_end_banks.gd")
			var face: Vector3=f.p+f.along*e*half
			if Ends.walled(Ends.at(Vector2(face.x,face.z),g0 if e<0 else g1),f.right)[0 if side<0 else 1]:continue
			var tip: Vector3=root+f.right*side*6.0+f.along*e*3.5
			var top_root:=rail_y-.4
			var tip_y: float=minf(W.ground(c,tip.x,tip.z)+.5,top_root)   # (never out of the bank's flat top)
			var a:=W.local(c,Vector3(root.x,floor_y-.3,root.z));var b:=W.local(c,Vector3(tip.x,floor_y-.3,tip.z))
			var bt:=W.local(c,Vector3(tip.x,tip_y,tip.z));var at:=W.local(c,Vector3(root.x,top_root,root.z))
			var inward: Vector3=f.along*-e
			W.rock_quad(w,a,b,bt,at,stone,dry,inward)
			# Back face and coping.
			var th: Vector3=f.along*e*.45
			W.rock_quad(w,a+th,b+th,bt+th,at+th,stone,dry,-inward)
			W.rock_quad(w,at,bt,bt+th,at+th,W.col(.80,.78,.74,W.CONCRETE),dry,Vector3.UP)
		# Guide fences of old rails splaying out from the mouth.
		for e in [-1.0,1.0]:
			var run:=[]
			for k in 7:
				var t:=k/6.0
				var p: Vector3=f.p+f.right*side*lerpf(11.0,32.0,t)+f.along*e*lerpf(half+2.5,half+18.0,t)
				run.append(Vector3(p.x,W.ground(c,p.x,p.z),p.z))
			_rail_fence(w,run)
	# Forest department board facing the line at the mouth.
	W.count(w,"underpasses")

## Project Kaliru's earth ramps up the bank, so herds can step over the line where it
## stands raised; three each side over 250 m, kept clear of bridges.
static func _ramps(w: Dictionary,piece: Dictionary,ramps: Dictionary) -> void:
	var c=w.c
	var n: int=ramps.count
	var length: float=ramps.g1-ramps.g0
	for k in n:
		var s:=float(ramps.g0)+(k+.5)*length/n
		if s<piece.s or s>=piece.e:continue
		if W.on_bridge(w.geo,s,25):continue
		var f:=W.frame(piece,s)
		var dry:=Data.tamil_nadu(s)
		for side in [-1.0,1.0]:
			var formation: float=f.p.y-.15
			var start:=4.2
			var rows:=[]
			for t in [0.0,.25,.5,.75,1.0]:
				var d:=lerpf(start,start+14.0,t)
				var row:=[]
				for e in [-2.8,2.8]:
					var p: Vector3=f.p+f.right*side*d+f.along*e
					var ground: float=W.ground(c,p.x,p.z)
					row.append(W.local(c,Vector3(p.x,maxf(ground+.05,lerpf(formation,ground,t)+.08),p.z)))
				rows.append(row)
			var earth:=W.col(.48,.37,.28,W.EARTH)
			for i in range(1,rows.size()):
				W.rock_quad(w,rows[i-1][0],rows[i-1][1],rows[i][1],rows[i][0],earth,dry,Vector3.UP)
				# Side faces down to the ground.
				for j in 2:
					var a: Vector3=rows[i-1][j];var b: Vector3=rows[i][j]
					var ga:=Vector3(a.x,W.ground(c,a.x+c.origin.x,a.z+c.origin.z)-.2,a.z)
					var gb:=Vector3(b.x,W.ground(c,b.x+c.origin.x,b.z+c.origin.z)-.2,b.z)
					W.rock_quad(w,ga,gb,b,a,earth,dry,f.along*(-1.0 if j==0 else 1.0))
		W.count(w,"ramps")
		# The watchtower (one, beside the middle ramp): a steel machan 6 m up with a roof.
		if k==n/2:_watchtower(w,f,north(f))

static func _watchtower(w: Dictionary,f: Dictionary,side: float) -> void:
	var c=w.c
	var d:=W.outer(w.geo,f,side,5.0,40.0,14.0)
	if d==INF:return
	var p: Vector3=f.p+f.right*side*(d+4.0)
	var base:=W.local(c,Vector3(p.x,W.ground(c,p.x,p.z),p.z))
	var steel:=W.col(.32,.36,.30,W.METAL) # forest green paint
	var h:=6.0
	for k in 4:
		var o:=Vector3(1.3,0,1.3).rotated(Vector3.UP,PI*.5*k)
		var o2:=Vector3(1.0,0,1.0).rotated(Vector3.UP,PI*.5*k)
		c.batch.beam(W.DETAIL,base+o,base+o2+Vector3(0,h+2.4,0),.1,steel)
		var n:=Vector3(1.3,0,1.3).rotated(Vector3.UP,PI*.5*(k+1))
		c.batch.beam(W.DETAIL,base+o+Vector3(0,.3,0),base+n+Vector3(0,3.0,0),.05,steel)
		var o3:=Vector3(1.1,0,1.1).rotated(Vector3.UP,PI*.5*k)
		var n3:=Vector3(1.1,0,1.1).rotated(Vector3.UP,PI*.5*(k+1))
		c.batch.beam(W.DETAIL,base+o3+Vector3(0,h+1.0,0),base+n3+Vector3(0,h+1.0,0),.05,steel)
	c.batch.box(W.DETAIL,base+Vector3(0,h,0),Vector3(2.6,.12,2.6),W.col(.42,.30,.20))
	c.batch.box(W.DETAIL,base+Vector3(0,h+2.5,0),Vector3(3.0,.1,3.0),W.col(.48,.42,.36))
	# Ladder.
	c.batch.beam(W.DETAIL,base+Vector3(1.8,0,0),base+Vector3(1.3,h,0),.06,steel)
	c.batch.beam(W.DETAIL,base+Vector3(1.8,0,.5),base+Vector3(1.3,h,.5),.06,steel)
	W.count(w,"watchtowers")

# --- the honeybee alarm ----------------------------------------------------------

## At the level crossing: a galvanised pole with two horn speakers (the bee-buzz alarm
## that keeps herds off the line), a solar panel and the controller box.
static func _alarm(w: Dictionary,piece: Dictionary,g: float) -> void:
	var c=w.c
	for along in [-1.0,1.0]:
		var s: float=g+along*14.0
		var f:=W.frame(piece,s)
		var side: float=-along
		var d:=W.outer(w.geo,f,side,2.6,12.0,3.0)
		if d==INF:continue
		var p: Vector3=f.p+f.right*side*(d+.8)
		var foot:=W.local(c,Vector3(p.x,W.ground(c,p.x,p.z),p.z))
		var steel:=W.col(GALV.r,GALV.g,GALV.b,W.METAL)
		c.batch.beam(W.DETAIL,foot,foot+Vector3(0,4.6,0),.1,steel)
		for k in 2:
			var dir: Vector3=f.along*(1.0 if k==0 else -1.0)
			var hb:=Basis.looking_at(-dir,Vector3.UP)
			var at:=foot+Vector3(0,4.2-.35*k,0)+dir*.18
			c.batch.box(W.DETAIL,at,Vector3(.32,.26,.3),W.col(.90,.88,.84),hb)
			c.batch.box(W.DETAIL,at+dir*.2,Vector3(.42,.34,.08),W.col(.15,.15,.15),hb)
		var tilt:=deg_to_rad(20.0)
		var pc:=foot+Vector3(0,4.75,0)
		var e:=Vector3(.35,0,0);var up:=Vector3(0,sin(tilt),-cos(tilt))*-.28
		W.sign_quad(w,pc-e-up,pc+e-up,pc+e+up,pc-e+up,Vector3(0,cos(tilt),sin(tilt)),CELL_SOLAR)
		var toward: Vector3=-f.right*side
		c.batch.box(W.DETAIL,foot+Vector3(0,1.4,0)+toward*.12,Vector3(.4,.5,.2),W.col(.84,.84,.80),Basis.looking_at(toward,Vector3.UP))
		# The forest department's triangle sign on the pole.
		W.sign_face(w,foot+Vector3(0,2.6,0)+f.along*-along*.06,f.along*-along,Vector2(.7,.7),CELL_TRIANGLE)
	W.count(w,"alarm")
