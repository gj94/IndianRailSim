extends RefCounted
## The boundary walls between the houses and the line, where the real houses are mapped
## (docs/houses.md, "Walls along the line"). Beside the real line in a town one wall follows
## another for hundreds of metres, each plot's in its own make: grey cement plaster, white or
## painted, laterite, rubble; adverts painted on the longer ones; roofs and bananas over them.
##
## game/trackside_details.gd draws the walls of its own old rule first (other files repeat that
## rule to paint them and to put people on them). This one fills what that leaves open near
## houses: runs its draw left without a wall, the long gaps at their ends, and the places where
## a street or a house takes the 12 m line: there the wall stands nearer the track, as it does
## between a street and the railway.
##
## Built on the scenery thread into the tile's own architecture surface (game/house_mesh.gd): no
## draw call but for the painted adverts, one a tile. Everything hangs on route chainage alone.
## `c.root` meta "railway_walls" holds the walls for whoever dresses them: see add().
const Details := preload("res://game/trackside_details.gd")
const Styles := preload("res://game/house_styles.gd")
const Pen := preload("res://game/house_mesh.gd")
const Towns := preload("res://game/kerala_towns.gd")
const Tamil := preload("res://game/tamil_towns.gd")
const Signs := preload("res://game/village_signs.gd")
const MeshBuilder := preload("res://game/geographic_mesh.gd")

const SHORTEST := 3                     # panels of 6 m in a run
const PLOT_LEAST := 4                   # panels before the make may change
const NEARER := [10.4,9.2,8.4,7.7,7.1,6.4,5.7,5.0] # m from the alignment, tried in turn where the 12 m line is taken
const CLEAR_TRACK := 1.2                # beyond every track's envelope of 3.15 m: 4.35 m from the rails' middle, behind the masts
const CROSSING := 20.0                  # no wall this near a level crossing: road users see the train
const THICK := .2
const AD_RANGE := 300.0
const PAINTS := [Color(.93,.92,.88),Color(.90,.88,.80),Color(.86,.62,.62),Color(.66,.76,.84),Color(.72,.80,.64),Color(.88,.76,.50),Color(.80,.80,.78)]

static func _h(k: float,side: float,salt: int) -> float:
	return Styles._h(Vector2(k*1.37+side*11.0,k*.71-side*5.0),salt)

## `taken`: the steps where the old rule drew its wall or fence ({Vector2i(step, side): true}).
## Leaves in `c.root` meta "railway_walls" an array of {a, b (tile-local, on the wall's top),
## out (towards the track), step, side, d (m from the alignment), high (m)}, one a panel of 6 m;
## `fence` on one of wire.
static func add(c,pieces: Array,homes: Array,taken: Dictionary,crossings: Array) -> int:
	if homes.is_empty() or pieces.is_empty():return 0
	var panels:=[]
	var ads=null
	# Pieces that follow each other are one line; another line starts a new sequence.
	var lines:=[];var end:=INF
	for piece in pieces:
		if lines.is_empty() or absf(float(piece.s)-end)>.5:lines.append([])
		lines[-1].append(piece);end=piece.e
	for line: Array in lines:
		for side in [-1.0,1.0]:
			var steps:=_steps(c,line,side,homes,taken,crossings,panels)
			if steps.size()<2:continue
			ads=_draw(c,steps,side,panels,ads)
	if ads!=null:_finish(c,ads)
	Tamil.finish_signs(c)
	c.root.set_meta("railway_walls",panels)
	# Trees, yards and people keep off them from here on.
	for w: Dictionary in panels:c.occupancy.add_road(Vector2(w.a.x,w.a.z),Vector2(w.b.x,w.b.z),.12,"railway_wall")
	return panels.size()

## Where the wall stands at each step along one side: {k (step), p (absolute), d, out} or null.
static func _steps(c,line: Array,side: float,homes: Array,taken: Dictionary,crossings: Array,others: Array) -> Array:
	var out:=[]
	var held:=0.0
	var step: float=Details.STEP
	for piece: Dictionary in line:
		var s:=ceilf(piece.s/step)*step
		while s<piece.e:
			var k:=roundi(s/step)
			var f: Dictionary=Details._frame(piece,s)
			var found=null
			var far: float=Details.WALL_FROM+1.6*Details._hash01(floori(s/Details.RUN),(101 if side>0 else 211)+3)+.45
			var open:=not taken.has(Vector2i(k,int(side))) and _h(k,side,21)>.03 and not crossings.any(func(x):return absf(x.s-s)<CROSSING)
			if open:
				# The wall keeps its line along a plot and may step back at the next one.
				if _corner(k,side):held=0.0
				var tries: Array=([held] if held>0.0 else [])+[far]+NEARER
				for d: float in tries:
					var p: Vector3=f.p+f.right*side*d
					if not _free(c,p,s,d,far):continue
					if not Details.home_behind(c,p):continue
					held=d;found={k=k,p=p,d=d,toward=-f.right*side,along=f.along};break
			out.append(found)
			s+=step
	# Not across another line's wall.
	for i in out.size():
		if out[i]==null:continue
		var q: Vector2=Details._local(c,out[i].p)
		for w: Dictionary in others:
			if Vector2(w.a.x,w.a.z).distance_squared_to(q)<30.0:out[i]=null;break
	return out

## A plot ends here: another wall may begin (24 to 60 m apart).
static func _corner(k: int,side: float) -> bool:
	var bin:=floori(k/7.0)
	return k==bin*7+int(_h(bin,side,31)*3.99)

static func _free(c,p: Vector3,s: float,d: float,far: float) -> bool:
	var geo=c.geo
	var local: Vector2=Details._local(c,p)
	if local.x<0 or local.y<0 or local.x>512 or local.y>512:return false
	if c._class_at(minf(local.x,511.9),minf(local.y,511.9)) in [2,4,5,8]:return false
	if not c.occupancy.clear(local,.5) or c._near_mapped_rail(local,4.5):return false
	if not Details._track_clear(geo,p,CLEAR_TRACK):return false
	if Details._on_bridge(geo,s,20) or Details._near_station(geo,p,25):return false
	if Details.GhatWorks.in_rock_cut(s,6.0):return false
	# Near the track only where the ground is about level with it: not half way down a bank.
	# And never so high that its top (2.3 m at most) reaches the driver's eye, 3.9 m over the rails: no wall hides a signal.
	var over: float=Details._h(c,local.x,local.y)-p.y
	return over<1.2 and over>(-3.5 if d>=far-.01 else -1.8) and not Details.track_behind(c,p)

## A wall can run from one step to the next: no lane or path passes half way, and no hump buries it.
static func _between(c,a: Dictionary,b: Dictionary,d: float) -> bool:
	var end: Vector3=b.p+b.toward*(b.d-d)
	if absf(b.d-d)>.01 and not c.occupancy.clear(Details._local(c,end),.5):return false
	var from: Vector2=Details._local(c,a.p+a.toward*(a.d-d));var to: Vector2=Details._local(c,end)
	var low: float=Details._h(c,from.x,from.y);var high: float=Details._h(c,to.x,to.y)
	if absf(high-low)>2.2:return false
	for t in [.25,.5,.75]:
		var q:=from.lerp(to,t)
		if not c.occupancy.clear(q,.5 if t==.5 else .2):return false
		if Details._h(c,q.x,q.y)-lerpf(low,high,t)>.6:return false
	return true

static func _draw(c,steps: Array,side: float,panels: Array,ads):
	var towns: Array=Towns._towns(c)
	var i:=0
	while i<steps.size():
		if steps[i]==null:i+=1;continue
		# A run: as far as a wall can go on from step to step.
		var last:=i
		while last+1<steps.size() and steps[last+1]!=null and _between(c,steps[last],steps[last+1],steps[last].d):last+=1
		# A loose piece in a field is no boundary: three panels at least, or it may go on in the next tile.
		var joins:=_at_edge(c,steps[i].p) or _at_edge(c,steps[last].p)
		if last-i<(1 if joins else SHORTEST):i=last+1;continue
		var a:=i;var owner:=i
		while a<last:
			# One owner builds one wall: its make changes at a plot's border only, and no plot is a single odd panel.
			var b:=a
			while b<last:
				b+=1
				if absf(steps[b].d-steps[a].d)>.01 or b-owner>=PLOT_LEAST and last-b>=PLOT_LEAST and _corner(steps[b].k,side):break
			ads=_plot(c,steps,a,b,side,towns,panels,ads,steps[owner].k)
			if b-owner>=PLOT_LEAST and last-b>=PLOT_LEAST and _corner(steps[b].k,side):owner=b
			a=b
		i=last+1
	return ads

static func _at_edge(c,p: Vector3) -> bool:
	var l: Vector2=Details._local(c,p)
	return minf(minf(l.x,l.y),minf(512-l.x,512-l.y))<Details.STEP

## One piece of one owner's wall (`k`: where that wall begins, which decides its make).
static func _plot(c,steps: Array,i: int,j: int,side: float,towns: Array,panels: Array,ads,k: int):
	var from: Dictionary=steps[i]
	var here:=Vector2(from.p.x,from.p.z)
	var town: float=Towns.intensity(towns,here)
	var tamil: bool=Tamil.country(c,here)>.5 or Tamil.tn(c,here)>.5
	if tamil and _h(k,side,71)<Details.FENCED and Details.dry_country(c,from.p):
		_fence(c,steps,i,j,side,panels);return ads
	var street: bool=from.d<11.0 # between a street and the line: the railway's own wall
	var pick:=_h(k,side,41);var tone:=_h(k,side,43)
	var high:=lerpf(1.55,2.05,_h(k,side,47))+(.1 if street else 0.0)
	var colour: Color;var stone:=false
	var plain:=.34+(.16 if street else 0.0)
	if pick<plain:colour=Styles._as(Color(.55,.54,.50).srgb_to_linear()*lerpf(.62,1.05,tone),13.0/15.0)
	elif pick<plain+.36:
		var paint: Color=PAINTS[int(tone*97.0)%PAINTS.size()] if tone>.45 else PAINTS[int(tone*97.0)%2]
		colour=Styles._as(paint.srgb_to_linear(),13.0/15.0)
	elif pick<(.80 if not tamil else .72):
		# Rubble in mortar: the shader takes a greenish grey of the stone category for it.
		colour=Color(.115,.122,.095,Styles.STONE)*lerpf(.85,1.25,tone);colour.a=Styles.STONE;stone=true
	else:
		colour=Color(.175,.080,.050,Styles.STONE)*lerpf(.75,1.25,tone);colour.a=Styles.STONE;stone=true
	var cap: Color=Styles._as(Color(.50,.49,.45).srgb_to_linear()*lerpf(.7,1.0,tone),13.0/15.0)
	var pen:=Pen.new(c.batch,Vector2.ZERO,Vector2(from.along.x,from.along.z),Vector2(-from.along.z,from.along.x))
	# (From 100 on the shader draws a boundary wall: a splashed foot, streaks under the coping, moss.)
	pen.slot=256.0*float(100+posmod(k*7+int(side),397))
	var painted:=not stone and j-i>=2 and _h(k,side,53)<(.12+.5*town if not tamil else .10+.4*town)
	var ad:=int(_h(k,side,59)*97.0)%Signs.WALL_ADS.size()
	var piers:=_h(k,side,61)<.4 and not painted
	var prev:=_foot(c,from.p)
	if painted:colour=Styles._as(Color(.90,.90,.86).srgb_to_linear(),13.0/15.0)
	for n in range(i+1,j+1):
		var to: Dictionary=steps[n]
		# (The next plot's wall may stand on another line: this one runs on to its own end.)
		var spot: Vector3=to.p+to.toward*(to.d-from.d)
		var next:=_foot(c,spot)
		var toward: Vector3=((from.toward as Vector3)+(to.toward as Vector3)).normalized()
		# Down to the ground where that dips between the steps.
		var dip:=0.0
		for t in [.25,.5,.75]:
			var q:=prev.lerp(next,t);dip=maxf(dip,q.y-Details._h(c,q.x,q.z))
		_panel(pen,prev,next,toward,high,colour,cap,stone,dip)
		if piers or n==j:_pier(pen,next,high,cap if not stone else colour,stone)
		if n==i+1:_pier(pen,prev,high,cap if not stone else colour,stone)
		if painted:
			if tamil:
				if n%2==0:_advert_tamil(c,prev,next,toward,high,_h(k,side,67))
			else:
				if ads==null:ads=MeshBuilder.new()
				_advert(ads,prev,next,toward,high,ad)
		panels.append({a=prev+Vector3.UP*high,b=next+Vector3.UP*high,out=toward,step=int(steps[n-1].k),side=int(side),d=from.d,high=high})
		prev=next
	# Where the next wall stands on another line, a piece of wall across joins the two.
	if absf(steps[j].d-from.d)>.6:
		var over:=_foot(c,steps[j].p)
		_panel(pen,prev,over,(steps[j].along as Vector3)*-1.0,high,colour,cap,stone)
	return ads

## Tamil Nadu outside its towns: wire on posts (trackside_details.gd builds the same).
static func _fence(c,steps: Array,i: int,j: int,side: float,panels: Array) -> void:
	var points:=[]
	for n in range(i,j+1):points.append(steps[n].p+steps[n].toward*(steps[n].d-steps[i].d))
	Details._fence(c,points)
	for n in range(1,points.size()):
		panels.append({a=_foot(c,points[n-1])+Vector3.UP*1.3,b=_foot(c,points[n])+Vector3.UP*1.3,out=steps[i+n].toward,step=int(steps[i+n-1].k),side=int(side),d=steps[i].d,high=1.3,fence=true})

## The wall's foot (tile-local, on the ground).
static func _foot(c,at: Vector3) -> Vector3:
	var local: Vector2=Details._local(c,at)
	return Vector3(local.x,Details._h(c,local.x,local.y),local.y)

static func _panel(pen: Pen,a: Vector3,b: Vector3,toward: Vector3,high: float,colour: Color,cap: Color,stone: bool,dip: float=0.0) -> void:
	var half:=toward*THICK*.5
	var up:=Vector3.UP*high;var foot:=.35+dip;var down:=Vector3.DOWN*foot
	var u:=PackedVector2Array([Vector2(pen.slot+high+foot,-foot),Vector2(pen.slot,high),Vector2(pen.slot,high),Vector2(pen.slot+high+foot,-foot)])
	pen.quad(a+half+down,a+half+up,b+half+up,b+half+down,toward,colour,u,true)
	pen.quad(a-half+down,a-half+up,b-half+up,b-half+down,-toward,colour,u,true)
	# The coping: over both faces by 4 cm, 7 cm deep.
	var lip:=toward*(THICK*.5+.04)
	var c0:=up;var c1:=up+Vector3.UP*.07
	var top:=PackedVector2Array([Vector2(pen.slot,high),Vector2(pen.slot,high),Vector2(pen.slot,high),Vector2(pen.slot,high)])
	var tint:=cap if not stone else Color(cap.r*.8,cap.g*.8,cap.b*.8,cap.a)
	pen.quad(a+lip+c1,b+lip+c1,b-lip+c1,a-lip+c1,Vector3.UP,tint,top,true)
	pen.quad(a+lip+c0,a+lip+c1,b+lip+c1,b+lip+c0,toward,tint,top,true)
	pen.quad(a-lip+c0,a-lip+c1,b-lip+c1,b-lip+c0,-toward,tint,top,true)

static func _pier(pen: Pen,foot: Vector3,high: float,colour: Color,stone: bool) -> void:
	var lx:=foot.dot(pen.x);var lz:=foot.dot(pen.z)
	if stone:
		pen.box(lx,foot.y-.3,foot.y+high+.16,lz,.32,.32,colour,Pen.STOOD,true);return
	pen.floor_y=foot.y
	pen.walls(lx,foot.y-.3,foot.y+high+.16,lz,.32,.32,colour)

static func _advert(ads,a: Vector3,b: Vector3,toward: Vector3,high: float,ad: int) -> void:
	var off:=toward*(THICK*.5+.03)
	var p:=a.lerp(b,.02)+off;var q:=a.lerp(b,.98)+off
	if (q-p).dot(Vector3.UP.cross(toward))<0:var t:=p;p=q;q=t
	var low:=Vector3.UP*.38;var top:=Vector3.UP*(high-.06)
	Signs.face(ads,p+low,q+low,q+top,p+top,toward,Signs.wall_ad(ad),false)

static func _advert_tamil(c,a: Vector3,b: Vector3,toward: Vector3,high: float,seed: float) -> void:
	var up:=Vector3.UP*.45
	Tamil.advert(c,a.lerp(b,.06)+up+toward*(THICK*.5+.01),b.lerp(a,.06)+up+toward*(THICK*.5+.01),high-.55,toward,seed)

static func _finish(c,ads) -> void:
	var material=c.library.finishes.get("village_sign") if c.library!=null else null
	if material==null or ads.surfaces.is_empty():return
	var holder:=Node3D.new();holder.name="RailwayWallAdverts"
	ads.finish(holder,{"village_sign":material},"RailwayWallAdverts")
	for node in holder.get_children():
		if node is GeometryInstance3D:
			node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.visibility_range_end=AD_RANGE;node.visibility_range_end_margin=25
	c.root.add_child(holder)
