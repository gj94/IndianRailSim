extends RefCounted
## Boards and lineside furniture of the Walayar ghat (docs/ghat-works.md):
## - the forest department's ELEPHANT CROSSING ZONE caution boards (Malayalam in Kerala,
##   Tamil in Tamil Nadu) at the zone's ends and every 2 km, triangle elephant signs
##   between them;
## - the elephant restriction boards: 65 km/h by day, 45 km/h 18.00-06.00, goods 25 km/h
##   at night (docs/walayar-ghat.md section 1; DISPLAY ONLY: the sealed simulation's own
##   speed zones govern the trains; the yellow speed boards of track_speed_board_view.gd
##   are not touched);
## - whistle boards (W/L) before the underpasses, the alarm crossing and at the zone's ends;
## - gradient posts where the grade changes (the line's 500 m profile): "1 IN nnn" or
##   "LEVEL" on a plate, for each direction;
## - the forest department's range boards where line and reserve forest meet;
## - gang huts and stacked ballast on the cess.
## Boards stand on the left of the train they face (Indian Railways: left-hand running).
const W := preload("res://game/ghat_works.gd")
const Data := preload("res://game/ghat_data.gd")
const CELL_CAUTION_KL := Rect2(0,0,512,256)
const CELL_CAUTION_TN := Rect2(512,0,512,256)
const CELL_SPEED := Rect2(0,256,512,256)
const CELL_WHISTLE := Rect2(512,256,256,256)
const CELL_TRIANGLE := Rect2(768,256,256,256)
const CELL_FOREST_KL := Rect2(0,512,512,256)
const CELL_FOREST_TN := Rect2(512,512,512,256)
const CELL_ONE_IN := Rect2(640,768,128,128)
const CELL_LEVEL := Rect2(768,768,256,128)
## Axis lengths (m) of the zone: main axis from the first split to Madukkarai, the B legs.
const ZONE := {main=[57999.3,82514.8],split7=[0.0,12136.2],split8=[0.0,7982.4],split9=[0.0,2405.4]}

static var _plan: Array = []
static var _lock := Mutex.new()

## Every board of the ghat: {g, dir (1 faces trains running up the chainage, -1 down), kind}.
static func plan(data: Dictionary) -> Array:
	_lock.lock()
	if _plan.is_empty():_plan=_make_plan(data)
	_lock.unlock()
	return _plan

static func _make_plan(data: Dictionary) -> Array:
	var out:=[]
	for axis in ZONE:
		var b:=Data.base(axis)
		var a: float=ZONE[axis][0];var z: float=ZONE[axis][1]
		var main: bool=axis=="main"
		# The zone's ends: caution, restriction and whistle boards for the train entering.
		out.append({g=b+a+(-50.0 if main else 15.0),dir=1,kind="caution"})
		out.append({g=b+a+(0.0 if main else 45.0),dir=1,kind="speed"})
		out.append({g=b+a+(-100.0 if main else 75.0),dir=1,kind="whistle"})
		out.append({g=b+z+(350.0 if main else -15.0),dir=-1,kind="caution"})
		out.append({g=b+z+(300.0 if main else -45.0),dir=-1,kind="speed"})
		out.append({g=b+z+(400.0 if main else -75.0),dir=-1,kind="whistle"})
		# Repeats inside: caution every 2 km each way (staggered), restriction every 4 km,
		# triangle signs between.
		var k:=1
		while a+k*1000.0<z-300.0:
			var s:=a+k*1000.0
			if k%2==0:out.append({g=b+s,dir=1,kind="caution"})
			else:out.append({g=b+s,dir=-1,kind="caution"})
			if k%4==2:out.append({g=b+s+500.0,dir=1,kind="speed"})
			if k%4==0:out.append({g=b+s+500.0,dir=-1,kind="speed"})
			if k%4==1 or k%4==3:out.append({g=b+s+500.0,dir=1 if k%4==1 else -1,kind="triangle"})
			k+=1
	for under in data.underpasses:
		out.append({g=under.g-300.0,dir=1,kind="whistle"})
		out.append({g=under.g+300.0,dir=-1,kind="whistle"})
	if data.alarm>0:
		out.append({g=data.alarm-400.0,dir=1,kind="whistle"})
		out.append({g=data.alarm+400.0,dir=-1,kind="whistle"})
	for forest in data.forests:
		out.append({g=forest.g0+40.0,dir=1,kind="forest"})
		out.append({g=forest.g1-40.0,dir=-1,kind="forest"})
	for change in data.gradients:
		out.append({g=change.g,dir=1,kind="gradient",grade=change.after})
		out.append({g=change.g,dir=-1,kind="gradient",grade=-change.before})
	return out

static func add(w: Dictionary) -> void:
	for board in plan(w.data):
		var piece:=W.piece_at(w,board.g)
		if piece.is_empty():continue
		_board(w,piece,board)
	for piece in w.pieces:
		_cess(w,piece)

static func _board(w: Dictionary,piece: Dictionary,board: Dictionary) -> void:
	var c=w.c
	var g: float=board.g
	if W.on_bridge(w.geo,g,8):return
	var f:=W.frame(piece,g)
	if board.kind!="gradient" and W.near_station(w.geo,f.p,30):return
	var dir: float=board.dir
	var side:=-dir # the left of a train running in direction dir
	var d:=W.outer(w.geo,f,side,2.3,12.0,2.6)
	if d==INF:return
	d+=.25
	var p: Vector3=f.p+f.right*side*d
	var lp:=W.local(c,p)
	var ground: float=W.ground(c,p.x,p.z)
	# On a cut face or a high bank stand at the cess level beside the drain.
	var gy: float=ground if absf(ground-f.p.y)<1.6 else f.p.y-.3
	var foot:=Vector3(lp.x,gy,lp.z)
	var facing: Vector3=-f.along*dir # towards the approaching train
	var tn:=Data.tamil_nadu(g)>.5
	match board.kind:
		"caution":_plate(w,foot,facing,Vector2(1.9,.95),2.0,CELL_CAUTION_TN if tn else CELL_CAUTION_KL,2)
		"speed":_plate(w,foot,facing,Vector2(1.7,.85),1.9,CELL_SPEED,2)
		"whistle":_plate(w,foot,facing,Vector2(.75,.75),1.7,CELL_WHISTLE,1)
		"triangle":_plate(w,foot,facing,Vector2(.9,.9),1.7,CELL_TRIANGLE,1)
		"forest":
			# Further back, on the forest's edge.
			var q: Vector3=f.p+f.right*side*(d+5.0)
			var lq:=W.local(c,q)
			var gq: float=W.ground(c,q.x,q.z)
			if absf(gq-f.p.y)>2.5:gq=gy
			_plate(w,Vector3(lq.x,gq,lq.z),facing,Vector2(2.2,1.1),1.4,CELL_FOREST_TN if tn else CELL_FOREST_KL,2)
		"gradient":_gradient(w,foot,facing,float(board.grade))
	W.count(w,"boards")

## A painted board on GI posts with a steel back; the face from the atlas.
static func _plate(w: Dictionary,foot: Vector3,facing: Vector3,size: Vector2,bottom: float,cell: Rect2,posts: int) -> void:
	var c=w.c
	var right:=Vector3.UP.cross(facing).normalized()
	var steel:=W.col(.55,.56,.54,W.METAL)
	var centre:=foot+Vector3(0,bottom+size.y*.5,0)
	var basis:=Basis.looking_at(-facing,Vector3.UP)
	for k in posts:
		var x:=0.0 if posts==1 else (size.x*.35)*(1.0 if k==0 else -1.0)
		var at:=foot+right*x-facing*.06
		c.batch.box(W.DETAIL,at+Vector3(0,(bottom+size.y)*.5,0),Vector3(.07,bottom+size.y,.07),W.col(.88,.88,.84,W.METAL))
		# Black and white bands at the foot of the post.
		c.batch.box(W.DETAIL,at+Vector3(0,.35,0),Vector3(.08,.3,.08),W.col(.08,.08,.08))
	c.batch.box(W.DETAIL,centre-facing*.02,Vector3(size.x+.04,size.y+.04,.03),steel,basis)
	W.sign_face(w,centre+facing*.003,facing,size,cell)

## A gradient post: a white post with a plate "1 IN nnn" (or "LEVEL") for the grade the
## train meets beyond it, the plate raised at its far end for a rising grade.
static func _gradient(w: Dictionary,foot: Vector3,facing: Vector3,grade: float) -> void:
	var c=w.c
	var right:=Vector3.UP.cross(facing).normalized()
	c.batch.box(W.DETAIL,foot+Vector3(0,.75,0),Vector3(.12,1.5,.12),W.col(.90,.90,.86))
	c.batch.box(W.DETAIL,foot+Vector3(0,.25,0),Vector3(.13,.18,.13),W.col(.08,.08,.08))
	var cells:=[]
	if absf(grade)<1.0:
		cells=[[CELL_LEVEL,.6]]
	else:
		cells=[[CELL_ONE_IN,.3]]
		for ch in str(mini(999,roundi(1000.0/absf(grade)))):
			cells.append([Rect2(int(ch)*64,768,64,128),.15])
	var width:=0.0
	for cell in cells:width+=float(cell[1])
	# The plate tilts: up towards the track for a rising grade, down for a falling one.
	var tilt:=clampf(grade*1.5,-12.0,12.0)
	var pb:=Basis.looking_at(-facing,Vector3.UP).rotated(facing.normalized(),-deg_to_rad(tilt))
	var axis_r: Vector3=pb.x
	var up: Vector3=pb.y
	var centre:=foot+Vector3(0,1.55,0)
	c.batch.box(W.DETAIL,centre-facing*.02,Vector3(width+.06,.36,.03),W.col(.15,.15,.15),pb)
	var x:=-width*.5
	for cell in cells:
		var cw: float=cell[1]
		var a: Vector3=centre+axis_r*x-up*.15+facing*.003
		var b: Vector3=centre+axis_r*(x+cw)-up*.15+facing*.003
		W.sign_quad(w,a,b,b+up*.3,a+up*.3,facing,cell[0])
		x+=cw

# --- the cess: gang huts and stacked ballast --------------------------------------

static func _cess(w: Dictionary,piece: Dictionary) -> void:
	var hut_bin:=3000.0;var stack_bin:=2200.0
	for k in range(floori(piece.s/hut_bin),floori(piece.e/hut_bin)+1):
		var s:=(k+.3+.4*W.hash01(k,1001))*hut_bin
		if s>=piece.s and s<piece.e:_hut(w,piece,s)
	for k in range(floori(piece.s/stack_bin),floori(piece.e/stack_bin)+1):
		var s:=(k+.2+.6*W.hash01(k,1011))*stack_bin
		if s>=piece.s and s<piece.e:_ballast(w,piece,s)

## A gangmen's hut: plastered brick in the railway's ochre, a sloping sheet roof, a door,
## a tool rack beside it.
static func _hut(w: Dictionary,piece: Dictionary,s: float) -> void:
	var c=w.c
	if W.on_bridge(w.geo,s,20):return
	var f:=W.frame(piece,s)
	if W.near_station(w.geo,f.p,80):return
	if W.in_rock_cut(s):return
	var side:=-1.0 if W.hash01(s,1002)<.5 else 1.0
	var d:=W.outer(w.geo,f,side,3.5,16.0,3.0)
	if d==INF:return
	d+=2.2
	var p: Vector3=f.p+f.right*side*d
	var lp:=W.local(c,p)
	if lp.x<4 or lp.z<4 or lp.x>508 or lp.z>508:return
	var g: float=W.ground(c,p.x,p.z)
	if absf(g-f.p.y)>1.5:return
	for corner in [Vector2(2,1.8),Vector2(-2,1.8),Vector2(2,-1.8),Vector2(-2,-1.8)]:
		var q: Vector3=p+f.along*corner.x+f.right*corner.y
		if not W.track_clear(w.geo,q,2.0):return
		var lq:=W.local(c,q)
		if not c.occupancy.clear(Vector2(lq.x,lq.z),1.0):return
	var basis:=Basis(f.right*side,Vector3.UP,(f.right*side).cross(Vector3.UP))
	var o:=Vector3(lp.x,g,lp.z)
	var ochre:=W.col(.80,.64,.40,10.0/15.0)
	c.batch.box(W.DETAIL,o+Vector3(0,.15,0),Vector3(3.4,.3,4.0),W.col(.55,.54,.50),basis)
	c.batch.box(W.DETAIL,o+Vector3(0,1.45,0),Vector3(3.0,2.5,3.6),ochre,basis)
	c.batch.box(W.DETAIL,o+Vector3(0,.55,0),Vector3(3.02,.7,3.62),W.col(.42,.30,.22),basis)
	# Sheet roof sloping away from the track.
	var roof:=Basis(basis.x,Vector3.UP,basis.z).rotated(basis.z,deg_to_rad(-8.0)*1.0)
	c.batch.box(W.DETAIL,o+Vector3(0,2.85,0),Vector3(3.6,.06,4.2),W.col(.58,.58,.55),roof)
	# Door facing the track, a window, and a tool rack with a few crowbars and shovels.
	var toward: Vector3=-f.right*side
	c.batch.box(W.DETAIL,o+toward*1.51+Vector3(0,1.1,0)+f.along*.6,Vector3(.04,1.9,.9),W.col(.25,.30,.32,W.METAL),basis)
	c.batch.box(W.DETAIL,o+toward*1.51+Vector3(0,1.6,0)-f.along*.8,Vector3(.04,.7,.7),W.col(.15,.16,.15),basis)
	var rack: Vector3=o+toward*1.9+f.along*2.6
	c.batch.beam(W.DETAIL,rack,rack+Vector3(0,1.4,0),.07,W.col(.3,.25,.2))
	c.batch.beam(W.DETAIL,rack+f.along*1.2,rack+f.along*1.2+Vector3(0,1.4,0),.07,W.col(.3,.25,.2))
	c.batch.beam(W.DETAIL,rack+Vector3(0,1.2,0),rack+f.along*1.2+Vector3(0,1.2,0),.06,W.col(.3,.25,.2))
	for t in 4:
		var x: Vector3=rack+f.along*(.2+t*.27)
		c.batch.beam(W.DETAIL,x+Vector3(0,.05,0)+toward*.15,x+Vector3(0,1.3,0),.035,W.col(.18,.17,.16,W.METAL))
	W.count(w,"huts")

## Ballast stacked in measured heaps (regular prisms, about 3 x 1.6 m, 0.7 m high) on the
## cess, ready for the ghat's packing.
static func _ballast(w: Dictionary,piece: Dictionary,s: float) -> void:
	var c=w.c
	if W.on_bridge(w.geo,s,30):return
	var f:=W.frame(piece,s)
	if W.near_station(w.geo,f.p,60):return
	if W.in_rock_cut(s,20.0):return
	var side:=-1.0 if W.hash01(s,1012)<.5 else 1.0
	var d:=W.outer(w.geo,f,side,2.6,12.0,2.6)
	if d==INF:return
	d+=1.6
	var n:=2+int(3*W.hash01(s,1013))
	var dry:=Data.tamil_nadu(s)
	for i in n:
		var at: float=s+(i-n*.5)*3.6
		var fa:=W.frame(piece,at)
		var p: Vector3=fa.p+fa.right*side*d
		if not W.track_clear(w.geo,p,2.2):continue
		var lp:=W.local(c,p)
		if lp.x<0 or lp.z<0 or lp.x>512 or lp.z>512:continue
		var g: float=W.ground(c,p.x,p.z)
		if absf(g-fa.p.y)>1.2:continue
		var shade:=.92+.12*W.hash01(at,1014)
		var colour:=W.col(.56*shade,.55*shade,.53*shade,W.GNEISS)
		var base:=Vector3(lp.x,g,lp.z)
		var h:=.7
		var bot:=[Vector2(-1.5,-.8),Vector2(1.5,-.8),Vector2(1.5,.8),Vector2(-1.5,.8)]
		var top:=[Vector2(-1.15,-.5),Vector2(1.15,-.5),Vector2(1.15,.5),Vector2(-1.15,.5)]
		var pb:=[];var pt:=[]
		for k in 4:
			pb.append(base+fa.along*bot[k].x+fa.right*bot[k].y-Vector3(0,.05,0))
			pt.append(base+fa.along*top[k].x+fa.right*top[k].y+Vector3(0,h,0))
		for k in 4:
			var j:=(k+1)%4
			var out: Vector3=((pb[k]+pb[j])*.5-base);out.y=0
			W.rock_quad(w,pb[k],pb[j],pt[j],pt[k],colour,dry,out.normalized()+Vector3.UP*.5,0.0)
		W.rock_quad(w,pt[0],pt[1],pt[2],pt[3],colour,dry,Vector3.UP,0.0)
	W.count(w,"ballast")
