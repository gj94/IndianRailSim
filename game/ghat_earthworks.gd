extends RefCounted
## The ghat's cuttings as the cab sees them (docs/ghat-works.md): the terrain mesh already
## cuts the ground to the formation (game/geographic_earthworks.gd, not changed here);
## along every gneiss cutting of ghat.json this draws the faces that the railway blasted
## and dressed, standing a little proud of that graded ground so they never sink into it:
## - a lined side drain at the foot of each face;
## - a steep blasted rock face (presplit drill traces, foliation, iron staining in the
##   shader), a bench (ledge) at about 6 m, a second steep lift above 11 m depth, then
##   the weathered upper slope following the ground to the crest and a lip of soil;
## - masonry breast walls instead of rock where the cutting is shallow near its ends
##   (weathered rock and soil held back, as on the ghat's older cuttings);
## - a catch-water drain and its spoil bund along the crest of the deeper cuttings;
## - a rock-fall fence on the first bench of the deep ones;
## - fallen boulders in the cess and rock outcrops on the cleared strip in Tamil Nadu.
## Columns every STEP m of global chainage, so tiles and pieces meet column to column.
const W := preload("res://game/ghat_works.gd")
const Data := preload("res://game/ghat_data.gd")
const STEP := 3.0
const SAMPLE_FROM := 8.0   # the formation is graded at least 14 m either side
const SAMPLE_TO := 80.0
const BENCH := 6.0         # first bench height above formation (m)
const LIFT := 5.0          # second lift above the first bench, on deep cuttings
const PROUD := .3          # faces stand this far in front of the graded ground
const BREAST_REACH := 45.0 # breast walls within this of a cutting's end
const BREAST_DEPTH := 6.0  # ... and where the cutting is shallower than this

static func add(w: Dictionary) -> void:
	var cuts: Array=w.data.cuttings
	for piece in w.pieces:
		for cut in Data.within(cuts,piece.s,piece.e):
			if cut.material!="gneiss_rock":continue
			_cutting(w,piece,cut)
	_outcrops(w)

static func _cutting(w: Dictionary,piece: Dictionary,cut: Dictionary) -> void:
	var lo:=maxf(piece.s,cut.g0);var hi:=minf(piece.e,cut.g1)
	if lo>=hi:return
	var first:=ceilf(lo/STEP)*STEP
	# One column past the piece's end (when the cutting goes on) joins the next piece.
	var last:=hi
	if hi>=piece.e-.001 and cut.g1>piece.e:last=ceilf(piece.e/STEP)*STEP
	for side in [-1.0,1.0]:
		var columns:=[]
		var s:=first
		while s<=last+.001:
			columns.append(_column(w,piece,cut,s,side))
			s+=STEP
		for i in columns.size():
			var column: Dictionary=columns[i]
			var previous: Dictionary=columns[i-1] if i>0 else {}
			if not column.is_empty() and not previous.is_empty():
				_strip(w,columns,i-1,side)
			# Close the ends of each run of face (the gap under the top to the graded ground),
			# except at a piece's joint where the next piece goes on with it.
			if not column.is_empty() and previous.is_empty() and not (i==0 and lo>cut.g0+1.0 and lo==piece.s):
				_end_face(w,column,-1.0)
			if column.is_empty() and not previous.is_empty():_end_face(w,previous,1.0)
			if not column.is_empty() and i==columns.size()-1 and last<=hi+.001:_end_face(w,column,1.0)
	W.count(w,"cut_m",roundi(hi-lo))

## The ground's cross-section at s on one side: [d, height] every metre from the formation.
static func _profile(w: Dictionary,f: Dictionary,s: float,side: float,formation: float,depth_hint: float,exact: bool) -> Array:
	var c=w.c
	var out:=[]
	var d:=maxf(SAMPLE_FROM,floorf(W.Earthworks.cut_half_width(w.geo.formation_bins,s))-2.0)
	var toe:=-1
	var flat:=0
	var reach:=SAMPLE_TO
	while d<=reach:
		var h: float
		if exact:
			var p: Vector3=f.p+f.right*side*d
			h=W.ground(c,p.x,p.z)
		else:h=W.ground_beside(w,f,s,side,d)
		out.append(Vector2(d,h))
		var i:=out.size()-1
		if toe<0:
			if h>formation+.5:toe=i;reach=minf(SAMPLE_TO,d+depth_hint*1.6+14.0)
			elif d>SAMPLE_FROM+18.0:return [] # no face near the line here
		else:
			flat=flat+1 if h-out[i-1].y<.45 else 0
			if flat>=3:break
		d+=1.0
	return out if toe>=0 else []

## Horizontal distance at which the profile reaches height y (beyond the toe).
static func _d_at(profile: Array,y: float,from: int) -> float:
	for i in range(maxi(1,from),profile.size()):
		if profile[i].y>=y:
			var a: Vector2=profile[i-1];var b: Vector2=profile[i]
			return lerpf(a.x,b.x,clampf((y-a.y)/maxf(.001,b.y-a.y),0,1))
	return profile[-1].x

## One column: its points across the face (tile-local), the material of each strip
## between them and the base colour. Empty where no face stands.
static func _column(w: Dictionary,piece: Dictionary,cut: Dictionary,s: float,side: float) -> Dictionary:
	var c=w.c
	var f:=W.frame(piece,s)
	if W.on_bridge(w.geo,s,10):return {}
	var formation: float=f.p.y-.15
	# Another track nearer than this line beside the face (a double line, the other line
	# near Walayar): its grading governs, so read the exact ground there.
	var probe: Vector3=f.p+f.right*side*18.0
	var exact: bool=w.geo.nearest_rail(probe.x,probe.z).distance<17.0
	if exact:W.count(w,"exact_columns")
	var profile:=_profile(w,f,s,side,formation,float(cut.depth),exact)
	if profile.size()<3:return {}
	var toe_i:=0
	while toe_i<profile.size() and profile[toe_i].y<=formation+.5:toe_i+=1
	if toe_i>=profile.size():return {}
	# The toe: where the graded ground leaves the formation (and its drain) behind.
	var toe: float=profile[maxi(0,toe_i-1)].x
	# Crest: where the face flattens into the hillside.
	var crest_i:=toe_i
	for i in range(toe_i+1,profile.size()):
		if profile[i].y-profile[i-1].y<.45:break
		crest_i=i
	var crest_y: float=profile[crest_i].y
	var crest_d: float=profile[crest_i].x
	var depth:=crest_y-formation
	if depth<2.2:return {}
	var dry:=Data.tamil_nadu(s)
	var near_end:=minf(s-float(cut.g0),float(cut.g1)-s)
	var breast:=near_end<BREAST_REACH and depth<BREAST_DEPTH and W.hash01(floorf(s/60.0),901+int(side))<.75
	var jitter:=func(row: int) -> float:return .55*W.hash01(s*7.0+row,911+int(side)*3)
	var batter:=.08 if breast else .16
	var y0:=formation
	# The face stands where a single line's rock cutting has it, about 6-7 m from the
	# track (clear of the other line, masts, signals and boards), not at the toe of the
	# graded trench; shallow ends lean back to the graded ground so the cut fades out.
	var narrow:=W.outer(w.geo,f,side,2.9,toe,3.0)
	narrow=clampf((narrow if narrow!=INF else toe)+2.4,6.4,toe)
	var front:=lerpf(toe,narrow,smoothstep(2.2,5.0,depth))
	var h1:=depth if depth<=8.0 else minf(BENCH,depth*.55)
	var pts:=[]
	# Lined side drain at the foot: lip on the track side, floor, the face's foot.
	pts.append(Vector2(front-1.9,y0+.06))
	pts.append(Vector2(front-1.85,y0-.22))
	pts.append(Vector2(front-.3,y0-.22))
	pts.append(Vector2(front-.3,y0-.1))
	# The lower lift: steep (blasted rock, or a battered masonry wall).
	var foot_d:=front-.3
	pts.append(Vector2(foot_d+batter*h1*.5-(0.0 if breast else jitter.call(4)),y0+h1*.5))
	pts.append(Vector2(foot_d+batter*h1,y0+h1))
	# A bench and the second lift on the deep cuttings.
	var h2:=depth-h1
	var ledge:=1.8 if h2>.5 else 0.0
	pts.append(Vector2(pts[-1].x+ledge,y0+h1+(.03 if ledge>0 else 0.0)))
	pts.append(Vector2(pts[-1].x+batter*h2*.5-(jitter.call(7) if h2>.5 else 0.0),y0+h1+h2*.5))
	pts.append(Vector2(pts[6].x+batter*h2,crest_y))
	# The top of the cut: level ground back to where the graded slope reaches the crest
	# (it covers the graded trench's upper slope), then a lip of soil over the crest.
	pts.append(Vector2(maxf(pts[-1].x+.3,crest_d-.3),crest_y+.05))
	var lip_d:=maxf(crest_d+.8,pts[-1].x+.5)
	var lip_p: Vector3=f.p+f.right*side*lip_d
	pts.append(Vector2(lip_d,(W.ground(c,lip_p.x,lip_p.z) if exact else W.ground_beside(w,f,s,side,lip_d))+.1))
	# Strip materials: drain (concrete x3), lower lift (rock or masonry x2), bench, upper
	# lift x2, the top and the lip (earth with growth).
	var wall:=W.MASONRY if breast else W.GNEISS
	var kinds:=[W.CONCRETE,W.CONCRETE,W.CONCRETE,wall,wall,W.GNEISS,W.GNEISS,W.GNEISS,W.EARTH,W.EARTH]
	# Grey gneiss, browner and paler in the dry east; cement dust about Walayar.
	var shade:=.92+.16*W.hash01(floorf(s/9.0),921+int(side))
	var grey:=Color(.47,.46,.44).lerp(Color(.55,.53,.50),dry)*shade
	var points:=[]
	for q: Vector2 in pts:
		points.append(W.local(c,f.p+f.right*side*q.x+Vector3(0,q.y-f.p.y,0)))
	var colours:=[]
	for k in kinds.size():
		var base:=grey
		var kind: float=kinds[k]
		if kind==W.CONCRETE:base=Color(.66,.65,.61) if k!=1 else Color(.42,.40,.35)
		elif kind==W.MASONRY:base=Color(.74,.70,.64)*shade
		elif kind==W.EARTH:base=Color(.62,.45,.33).lerp(Color(.66,.55,.42),dry)
		elif k>=6:base=base.lerp(Color(.50,.46,.40),.12*(k-5)) # upper lifts weather a little browner
		colours.append(W.col(base.r,base.g,base.b,kinds[k]))
	var column:={points=points,colours=colours,dry=dry,s=s,f=f,side=side,depth=depth,breast=breast,b1=y0+h1,crest_d=crest_d,crest_y=crest_y,toe=front,bench_front=pts[5],bench_back=pts[6],pts=pts,exact=exact}
	_extras(w,column,f,side,depth,breast)
	return column

## The end of a run of face: from each point of the column down to the graded ground.
static func _end_face(w: Dictionary,column: Dictionary,dir: float) -> void:
	var f: Dictionary=column.f
	var c=w.c
	var pts: Array=column.pts
	var ground:=[]
	for q: Vector2 in pts:
		var p: Vector3=f.p+f.right*column.side*q.x
		var g: float=W.ground(c,p.x,p.z) if column.exact else W.ground_beside(w,f,column.s,column.side,q.x)
		ground.append(W.local(c,Vector3(p.x,minf(g,q.y),p.z)))
	var facing: Vector3=(f.along as Vector3)*dir
	for k in range(3,pts.size()-1):
		var colour: Color=column.colours[k]
		W.rock_quad(w,ground[k],ground[k+1],column.points[k+1],column.points[k],colour,column.dry,facing)
	W.count(w,"cut_ends")

## Quads between two neighbouring columns of one side.
## Quad normal of strip k between columns i and i+1 (towards the track), or ZERO.
static func _strip_normal(columns: Array,i: int,k: int,facing: Vector3) -> Vector3:
	if i<0 or i+1>=columns.size() or columns[i].is_empty() or columns[i+1].is_empty():return Vector3.ZERO
	var a: Vector3=columns[i].points[k];var b: Vector3=columns[i+1].points[k]
	var d: Vector3=columns[i].points[k+1];var cc: Vector3=columns[i+1].points[k+1]
	var n:=(b-a).cross(d-a)+(cc-d).cross(cc-b)
	if n.length_squared()<1e-10:return Vector3.ZERO
	n=n.normalized()
	return n if n.dot(facing)>=0 else -n

## Quads between columns i and i+1 of one side. Normals are smoothed along the cutting
## (no 3 m panels) and kept sharp across it (drain, foot, bench edge, top edge).
static func _strip(w: Dictionary,columns: Array,i: int,side: float) -> void:
	var a: Dictionary=columns[i];var b: Dictionary=columns[i+1]
	var facing: Vector3=-(a.f.right as Vector3)*side+Vector3.UP*.2
	for k in range(a.points.size()-1):
		var colour: Color=a.colours[k]
		var here:=_strip_normal(columns,i,k,facing)
		if here==Vector3.ZERO:continue
		var na:=(here+_strip_normal(columns,i-1,k,facing)).normalized()
		var nb:=(here+_strip_normal(columns,i+1,k,facing)).normalized()
		var pa: Vector3=a.points[k];var pb: Vector3=b.points[k]
		var pc: Vector3=b.points[k+1];var pd: Vector3=a.points[k+1]
		var dry: float=a.dry
		var uv:=[Vector2(dry,0),Vector2(dry,0),Vector2(dry,0),Vector2(dry,0)]
		if k==1:
			# The drain floor: UV.y = 2 + pi + the way its water runs (radians, downhill along the
			# cutting) for ghat_rock.gdshader's flowing water in the rain.
			var run:=pb-pa if pb.y<=pa.y else pa-pb
			var code:=2.0+PI+atan2(run.z,run.x)
			uv=[Vector2(dry,code),Vector2(dry,code),Vector2(dry,code),Vector2(dry,code)]
		# Clockwise seen from the front (geographic_mesh.gd's convention).
		if (pb-pa).cross(pc-pa).dot(here)>0:
			w.own.quad_normals(W.ROCK,PackedVector3Array([pa,pd,pc,pb]),PackedVector3Array([na,na,nb,nb]),colour,uv)
		else:
			w.own.quad_normals(W.ROCK,PackedVector3Array([pa,pb,pc,pd]),PackedVector3Array([na,nb,nb,na]),colour,uv)
	# Masonry wall coping and weep holes are in the texture's scale; the catch-water
	# drain and spoil bund along the crest of the deeper cuttings.
	if a.depth>5.0 and b.depth>5.0 and W.hash01(floorf(a.s/90.0),931+int(side))<.8:
		var c=w.c
		var rows:=[]
		for col in [a,b]:
			var f: Dictionary=col.f
			var out:=[]
			for q in [[2.4,.02],[2.9,.5],[3.4,.03],[3.5,.05],[4.4,.05]]:
				var d: float=float(col.crest_d)+q[0]
				var p: Vector3=f.p+f.right*side*d
				out.append(W.local(c,Vector3(p.x,W.ground_beside(w,f,col.s,side,d)+q[1],p.z)))
			rows.append(out)
		var spoil:=W.col(.58,.44,.33,W.EARTH)
		var channel:=W.col(.20,.17,.14,W.EARTH)
		for k in 4:
			W.rock_quad(w,rows[0][k],rows[1][k],rows[1][k+1],rows[0][k+1],channel if k==3 else spoil,a.dry,Vector3.UP)

## Per-column extras: rock-fall fence posts on the bench, boulders fallen into the cess.
static func _extras(w: Dictionary,column: Dictionary,f: Dictionary,side: float,depth: float,breast: bool) -> void:
	var c=w.c
	var s: float=column.s
	if depth>8.5 and not breast and posmod(roundi(s/STEP),2)==0:
		# Rock-fall fence: steel posts 2.4 m, five strands, at the bench's front edge.
		var front: Vector2=column.bench_front
		var at: Vector3=f.p+f.right*side*(front.x+.5)
		var base:=Vector3(at.x,front.y,at.z)
		var post:=W.col(.36,.37,.36,W.METAL)
		c.batch.box(W.DETAIL,W.local(c,base+Vector3(0,1.15,0)),Vector3(.1,2.4,.1),post)
		var next: Vector3=f.p+f.along*2.0*STEP
		var at2: Vector3=next+f.right*side*(front.x+.5)
		var base2:=Vector3(at2.x,front.y,at2.z)
		var n: Vector3=f.right*-side
		for h in [.3,.75,1.2,1.65,2.1]:
			var a:=W.local(c,base+Vector3(0,h,0));var b:=W.local(c,base2+Vector3(0,h,0))
			c.batch.quad(W.DETAIL,a,b,b+Vector3(0,.03,0),a+Vector3(0,.03,0),n,W.col(.22,.22,.21))
			c.batch.quad(W.DETAIL,b,a,a+Vector3(0,.03,0),b+Vector3(0,.03,0),-n,W.col(.22,.22,.21))
		W.count(w,"rockfall_posts")
	if W.hash01(s*3.0,941+int(side))<.07:
		var d: float=column.toe-2.2-1.5*W.hash01(s,942)
		var p: Vector3=f.p+f.right*side*d
		if W.track_clear(w.geo,p,1.6):
			var size:=.35+.6*W.hash01(s,943)
			_boulder(w,Vector3(p.x,W.ground(c,p.x,p.z)+size*.25,p.z),size,column.dry,s)
			W.count(w,"boulders")

## An irregular boulder: a jittered icosahedron, flattened a little, in the rock surface.
static func _boulder(w: Dictionary,at: Vector3,size: float,dry: float,seed_s: float) -> void:
	var t:=(1.0+sqrt(5.0))*.5
	var v:=[Vector3(-1,t,0),Vector3(1,t,0),Vector3(-1,-t,0),Vector3(1,-t,0),Vector3(0,-1,t),Vector3(0,1,t),Vector3(0,-1,-t),Vector3(0,1,-t),Vector3(t,0,-1),Vector3(t,0,1),Vector3(-t,0,-1),Vector3(-t,0,1)]
	var faces:=[[0,11,5],[0,5,1],[0,1,7],[0,7,10],[0,10,11],[1,5,9],[5,11,4],[11,10,2],[10,7,6],[7,1,8],[3,9,4],[3,4,2],[3,2,6],[3,6,8],[3,8,9],[4,9,5],[2,4,11],[6,2,10],[8,6,7],[9,8,1]]
	var pts:=[]
	for k in v.size():
		var j:=.72+.5*W.hash01(seed_s*13.0+k,951)
		var q: Vector3=v[k].normalized()*j*size
		q.y*=.72
		pts.append(W.local(w.c,at+q))
	var shade:=.85+.25*W.hash01(seed_s,952)
	var grey:=Color(.50,.48,.45).lerp(Color(.60,.55,.48),dry)*shade
	var colour:=W.col(grey.r,grey.g,grey.b,W.GNEISS)
	var centre:=W.local(w.c,at)
	for face in faces:
		var a: Vector3=pts[face[0]];var b: Vector3=pts[face[1]];var cc: Vector3=pts[face[2]]
		var n:=(b-a).cross(cc-a).normalized()
		if n.dot((a+b+cc)/3.0-centre)<0:n=-n
		w.own.triangle(W.ROCK,a,b,cc,n,colour,[Vector2(dry,0),Vector2(dry,0),Vector2(dry,0)])

## Rock outcrops and loose boulders on the cleared strip in the dry Tamil Nadu stretch
## (Bolampatti's "rocky, steep terrain with dry grass"), not in cuttings or on banks.
static func _outcrops(w: Dictionary) -> void:
	var c=w.c
	for piece in w.pieces:
		var bin:=60.0
		for k in range(floori(piece.s/bin),floori(piece.e/bin)+1):
			var s:=(k+.2+.6*W.hash01(k,961))*bin
			if s<piece.s or s>=piece.e:continue
			var dry:=Data.tamil_nadu(s)
			if W.hash01(k,962)>.12+.3*dry:continue
			if W.on_bridge(w.geo,s,20) or W.in_rock_cut(s,15.0):continue
			var f:=W.frame(piece,s)
			if W.near_station(w.geo,f.p,80):continue
			var side:=-1.0 if W.hash01(k,963)<.5 else 1.0
			var d:=W.outer(w.geo,f,side,3.0,16.0,4.0)
			if d==INF:continue
			d+=2.0+5.0*W.hash01(k,964)
			var p: Vector3=f.p+f.right*side*d
			var lp:=W.local(c,p)
			if lp.x<0 or lp.z<0 or lp.x>512 or lp.z>512:continue
			var g: float=W.ground(c,p.x,p.z)
			if absf(g-(f.p.y-.15))>2.5:continue
			if not c.occupancy.clear(Vector2(lp.x,lp.z),2.0):continue
			var n:=1+int(3*W.hash01(k,965))
			for i in n:
				var size:=.5+1.3*W.hash01(k*7+i,966)*(.6+.4*dry)
				var off: Vector3=f.along*(W.hash01(k*7+i,967)-.5)*5.0+f.right*side*(W.hash01(k*7+i,968)-.3)*3.0
				var q: Vector3=p+off
				_boulder(w,Vector3(q.x,W.ground(c,q.x,q.z)+size*.15,q.z),size,dry,s+i*17.0)
			W.count(w,"outcrops")
