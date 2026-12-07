extends RefCounted
## Rear parapet of an outer platform, in metres: a plastered brick wall painted
## cream with a chocolate-brown plinth and cap, as Southern Railway paints its
## Kerala stations, with a pier every 6 m. Its outer face runs down to the
## ground behind the platform. One wall piece is a handful of quads (the old
## precast palisade drew a box per picket).
const HEIGHT:=1.05      # over the platform surface
const THICK:=.23
const PLINTH:=.25       # brown band at the platform floor
const OUTER_BAND:=.45   # brown band at the ground outside
const CAP:=.08
const CREAM:=Color(.86,.80,.62)
const BROWN:=Color(.34,.19,.11)

## One wall piece between a and b: points on the wall's inner (track-side)
## face at platform-floor level. `out` points away from the track. ground_a/b:
## ground height outside at each end. Caps close an end left open by a gap.
static func wall(batch,a: Vector3,b: Vector3,out: Vector3,ground_a: float,ground_b: float,cap_a: bool,cap_b: bool,pier: bool) -> void:
	var along:=b-a;along.y=0
	if along.length()<.15:return
	var up:=Vector3.UP
	var o:=out*THICK
	var top:=HEIGHT
	# Inner face: plinth, cream, cap band.
	_face(batch,a,b,0.0,PLINTH,-out,BROWN,0.0)
	_face(batch,a,b,PLINTH,top-CAP,-out,CREAM,PLINTH)
	_face(batch,a,b,top-CAP,top,-out,BROWN,top-CAP)
	# Outer face, from the ground outside up to the cap.
	var ga:=minf(ground_a,a.y)-.05;var gb:=minf(ground_b,b.y)-.05
	var oa:=a+o;var ob:=b+o
	var band_a:=ga+OUTER_BAND;var band_b:=gb+OUTER_BAND
	_quad(batch,Vector3(oa.x,ga,oa.z),Vector3(ob.x,gb,ob.z),Vector3(ob.x,band_b,ob.z),Vector3(oa.x,band_a,oa.z),out,BROWN,Vector4(0,0,OUTER_BAND,OUTER_BAND))
	_quad(batch,Vector3(oa.x,band_a,oa.z),Vector3(ob.x,band_b,ob.z),ob+up*(top-CAP),oa+up*(top-CAP),out,CREAM,Vector4(OUTER_BAND,OUTER_BAND,b.y+top-CAP-gb,a.y+top-CAP-ga))
	_quad(batch,oa+up*(top-CAP),ob+up*(top-CAP),ob+up*top,oa+up*top,out,BROWN,Vector4(9,9,9,9))
	# Cap.
	_quad(batch,a+up*top,b+up*top,ob+up*top,oa+up*top,up,BROWN,Vector4(9,9,9,9))
	for end in [0,1]:
		if (end==0 and not cap_a) or (end==1 and not cap_b):continue
		var p: Vector3=a if end==0 else b
		var g: float=ga if end==0 else gb
		var n: Vector3=(-along if end==0 else along).normalized()
		_quad(batch,Vector3(p.x,g,p.z),Vector3(p.x+o.x,g,p.z+o.z),p+o+up*top,p+up*top,n,CREAM,Vector4(0,0,9,9))
	if pier:
		# A pier a little proud of both faces, with its own brown cap.
		var c: Vector3=a+o*.5
		var basis:=Basis(along.normalized(),Vector3.UP,out)
		var h:=top+.12-(-.05)
		batch.box("furniture",c+up*(h*.5-.05),Vector3(.34,h,THICK+.12),(CREAM*Color(.97,.97,.97)).srgb_to_linear(),basis)
		batch.box("furniture",c+up*(top+.15),Vector3(.40,.07,THICK+.18),BROWN.srgb_to_linear(),basis)

static func _face(batch,a: Vector3,b: Vector3,from: float,to: float,normal: Vector3,colour: Color,foot: float) -> void:
	_quad(batch,a+Vector3.UP*from,b+Vector3.UP*from,b+Vector3.UP*to,a+Vector3.UP*to,normal,colour,Vector4(foot,foot,foot+to-from,foot+to-from))

## Quad in the painted masonry finish (station_boundary.gdshader): UV2.x is the
## height over the wall's foot at corners a, b, c, d.
static func _quad(batch,a: Vector3,b: Vector3,c: Vector3,d: Vector3,normal: Vector3,colour: Color,heights: Vector4) -> void:
	var uv:=[Vector2(a.x+a.z,a.y),Vector2(b.x+b.z,b.y),Vector2(c.x+c.z,c.y),Vector2(d.x+d.z,d.y)]
	var h:=[Vector2(heights.x,0),Vector2(heights.y,0),Vector2(heights.z,0),Vector2(heights.w,0)]
	var paint:=colour.srgb_to_linear()
	batch.triangle("station_boundary",a,b,c,normal,paint,[uv[0],uv[1],uv[2]],[h[0],h[1],h[2]])
	batch.triangle("station_boundary",a,c,d,normal,paint,[uv[0],uv[2],uv[3]],[h[0],h[2],h[3]])

## Indian Railways-style precast concrete palisade (station precinct fences).
static func section(batch,a: Vector3,b: Vector3) -> void:
	var direction: Vector3=(b-a);direction.y=0
	var length:=direction.length()
	if length<.15:return
	# The masonry finish reads its foot height from UV2; the palisade has none of
	# its own, so it stands as clean as before.
	batch.surface("station_boundary").set_uv2(Vector2(1.5,0))
	var along:=direction/length
	var normal:=along.cross(Vector3.UP)
	var basis:=Basis(along,Vector3.UP,normal)
	var post:=Color(.60,.54,.40,a.y)
	batch.box("station_boundary",a+Vector3.UP*1.04,Vector3(.24,2.08,.24),post,basis)
	for h in [.24,1.48]:
		batch.beam("station_boundary",a+Vector3.UP*h,b+Vector3.UP*h,.12,Color(.72,.72,.66,(a.y+b.y)*.5),.15)
	var count:=maxi(2,roundi(length/.22))
	for i in range(1,count):
		var p:=a.lerp(b,float(i)/count)
		var tone:=.94+.05*sin(p.x*17+p.z*31)
		var color:=Color(.77*tone,.77*tone,.70*tone,p.y)
		batch.box("station_boundary",p+Vector3.UP*.98,Vector3(.115,1.82,.085),color,basis)
		# Small bevelled head, rather than a row of square metal bars.
		var left:=p-along*.0575+Vector3.UP*1.89
		var right:=p+along*.0575+Vector3.UP*1.89
		for signum in [-1,1]:
			var shift: Vector3=normal*signum*.0425
			batch.quad("station_boundary",left+shift,right+shift,right-along*.023+Vector3.UP*.065+shift,left+along*.023+Vector3.UP*.065+shift,normal*signum,color)
		batch.box("station_boundary",p+Vector3.UP*1.95,Vector3(.069,.018,.085),color,basis)
