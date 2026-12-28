extends RefCounted
## Packed geometry for the drawn houses (game/house_styles.gd): whole boxes and wall plates
## appended by the engine from templates, instead of corner by corner through a SurfaceTool.
## Several times faster to build, and four corners a face instead of six. It is one more part
## of the tile's own surfaces: geographic_mesh.gd puts it behind what its SurfaceTool holds, so
## there is no draw call and no material of its own.
##
## One of these is a building's pen, in its own frame: x along the front, z away from the street
## (the front looks along -z), y absolute. Faces are numbered 0 front, 1 right, 2 back, 3 left.

const MAIN := "architecture"
const DETAIL := "architecture_detail"

## What one kind of surface has so far. Everything is four-cornered faces, 0 1 2 0 2 3.
class Part:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var t := PackedFloat32Array()
	var c := PackedColorArray()
	var u := PackedVector2Array()

const FULL := 0   # six faces
const STOOD := 1  # no underside
const SIDES := 2  # the four walls
const FACES := [[0,1,2,3,4,5],[0,1,2,3,4],[0,1,2,3]]

static var _ready := false
static var _lock := Mutex.new()
static var _box_v := []        # by template: corners in the unit box (x, z -.5..5, y 0..1)
static var _box_u := []        # x 0..1 along the face, y 0..1 up
static var _none := []         # by template: no texture coordinates

static func _prepare() -> void:
	_lock.lock()
	if not _ready:
		var normals:=[Vector3.FORWARD,Vector3.RIGHT,Vector3.BACK,Vector3.LEFT,Vector3.UP,Vector3.DOWN]
		var corners:=[]
		for k in 6:
			var n: Vector3=normals[k]
			var side: Vector3=Vector3.UP.cross(n) if k<4 else Vector3.RIGHT
			var up: Vector3=Vector3.UP if k<4 else side.cross(n)
			# Seen from outside, clockwise: the engine's front face.
			var quad:=[]
			for s in [Vector2(-.5,-.5),Vector2(-.5,.5),Vector2(.5,.5),Vector2(.5,-.5)]:quad.append(n*.5+side*s.x+up*s.y)
			if (quad[1]-quad[0]).cross(quad[2]-quad[0]).dot(n)>0:quad.reverse()
			corners.append(quad)
		for list: Array in FACES:
			var v:=PackedVector3Array();var u:=PackedVector2Array()
			for k in list:
				var side: Vector3=Vector3.UP.cross(normals[k]) if k<4 else Vector3.RIGHT
				for p: Vector3 in corners[k]:
					v.append(p+Vector3(0,.5,0));u.append(Vector2(p.dot(side)+.5,p.y+.5 if k<4 else p.z+.5))
			_box_v.append(v);_box_u.append(u)
			var none:=PackedVector2Array();none.resize(v.size());_none.append(none)
		_ready=true
	_lock.unlock()

static func parts(batch) -> Dictionary:
	if not _ready:_prepare()
	return batch.bulk

## Joins a SurfaceTool's arrays (or none) and a part; called by geographic_mesh.gd finish().
static func join(arrays: Array,part: Part) -> Array:
	var had:=0
	var index:=PackedInt32Array()
	if not arrays.is_empty() and arrays[Mesh.ARRAY_VERTEX]!=null:
		had=arrays[Mesh.ARRAY_VERTEX].size()
		index=arrays[Mesh.ARRAY_INDEX]
		for pair in [[Mesh.ARRAY_VERTEX,part.v],[Mesh.ARRAY_NORMAL,part.n],[Mesh.ARRAY_TANGENT,part.t],[Mesh.ARRAY_COLOR,part.c],[Mesh.ARRAY_TEX_UV,part.u]]:
			arrays[pair[0]]=arrays[pair[0]]+pair[1]
	else:
		arrays=[];arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX]=part.v;arrays[Mesh.ARRAY_NORMAL]=part.n;arrays[Mesh.ARRAY_TANGENT]=part.t
		arrays[Mesh.ARRAY_COLOR]=part.c;arrays[Mesh.ARRAY_TEX_UV]=part.u
	var faces:=part.v.size()/4
	var from:=index.size()
	index.resize(from+faces*6)
	for k in faces:
		var i:=from+k*6;var a:=had+k*4
		index[i]=a;index[i+1]=a+1;index[i+2]=a+2;index[i+3]=a;index[i+4]=a+2;index[i+5]=a+3
	arrays[Mesh.ARRAY_INDEX]=index
	return arrays

# --- the pen ----------------------------------------------------------------------

var p: Vector3
var x: Vector3
var z: Vector3
var slot := 256.0      # this building's place in UV.x (scenery_architecture.gdshader)
var floor_y := 0.0     # walls count their height from here
var main: Part
var fine: Part
var _n := []           # templates' normals turned to this frame
var _t := []
var _face_n := []
var _face_t := []

func _init(batch,centre: Vector2,along: Vector2,out: Vector2) -> void:
	var all: Dictionary=parts(batch)
	if not all.has(MAIN):all[MAIN]=Part.new()
	if not all.has(DETAIL):all[DETAIL]=Part.new()
	main=all[MAIN];fine=all[DETAIL]
	x=Vector3(along.x,0,along.y).normalized();z=Vector3(out.x,0,out.y).normalized()
	if x.cross(Vector3.UP).dot(z)<0:x=-x
	z=x.cross(Vector3.UP)
	p=Vector3(centre.x,0,centre.y)
	var dirs:=[-z,x,z,-x,Vector3.UP,Vector3.DOWN]
	for k in 6:
		_face_n.append(PackedVector3Array([dirs[k],dirs[k],dirs[k],dirs[k]]))
		var s: Vector3=Vector3.UP.cross(dirs[k]) if k<4 else x
		_face_t.append(PackedFloat32Array([s.x,s.y,s.z,1,s.x,s.y,s.z,1,s.x,s.y,s.z,1,s.x,s.y,s.z,1]))
	for list: Array in FACES:
		var n:=PackedVector3Array();var t:=PackedFloat32Array()
		for k in list:n.append_array(_face_n[k]);t.append_array(_face_t[k])
		_n.append(n);_t.append(t)

func at(lx: float,y: float,lz: float) -> Vector3:
	return p+x*lx+z*lz+Vector3.UP*y

func _paint(part: Part,colour: Color) -> void:
	var from:=part.c.size();var to:=part.v.size()
	part.c.resize(to)
	for i in range(from,to):part.c[i]=colour

## A box standing from y0 to y1.
func box(lx: float,y0: float,y1: float,lz: float,sx: float,sz: float,colour: Color,template: int=STOOD,small: bool=false) -> void:
	var part:=fine if small else main
	part.v.append_array(Transform3D(x*sx,Vector3.UP*(y1-y0),z*sz,p+x*lx+z*lz+Vector3.UP*y0)*(_box_v[template] as PackedVector3Array))
	part.n.append_array(_n[template]);part.t.append_array(_t[template]);part.u.append_array(_none[template])
	_paint(part,colour)

## A painted wall block (category 13): as a box, with the height above the floor and the
## building's slot in the texture coordinates. `columns` above 0: with windows, that many
## across the front and a like spacing on the sides (category 5).
func walls(lx: float,y0: float,y1: float,lz: float,sx: float,sz: float,colour: Color,template: int=STOOD,columns: int=0,shift: float=0.0) -> void:
	main.v.append_array(Transform3D(x*sx,Vector3.UP*(y1-y0),z*sz,p+x*lx+z*lz+Vector3.UP*y0)*(_box_v[template] as PackedVector3Array))
	main.n.append_array(_n[template]);main.t.append_array(_t[template])
	var u:=Transform2D(Vector2(float(columns),0),Vector2(0,y1-y0),Vector2(slot+shift,y0-floor_y))*(_box_u[template] as PackedVector2Array)
	if columns>0:
		var deep:=float(maxi(1,roundi(columns*sz/sx)))
		for k in [1,3]:
			for i in range(k*4,k*4+4):u[i].x=slot+shift+20.0+k*10.0+(u[i].x-slot-shift)/columns*deep
		for i in range(16,u.size()):u[i]=Vector2(slot,-1.0)
	main.u.append_array(u)
	_paint(main,Color(colour.r,colour.g,colour.b,(5.0 if columns>0 else 13.0)/15.0))

## A flat plate on a wall: face 0-3, `u` along it (front and back: along x; the sides:
## along z), `off` metres out from the frame's middle. Its texture runs 0..panes, 0..1.
func plate(face: int,u: float,y0: float,y1: float,off: float,wide: float,colour: Color,small: bool=false,panes: float=1.0) -> void:
	var part:=fine if small else main
	var n: Vector3=-z if face==0 else (x if face==1 else (z if face==2 else -x))
	var s: Vector3=Vector3.UP.cross(n)*wide*.5
	var m:=p+n*off+(x if face%2==0 else z)*u+Vector3.UP*y0
	var up:=Vector3.UP*(y1-y0)
	part.v.append_array(PackedVector3Array([m-s,m-s+up,m+s+up,m+s]))
	part.n.append_array(_face_n[face]);part.t.append_array(_face_t[face])
	part.u.append_array(PackedVector2Array([Vector2(0,0),Vector2(0,1),Vector2(panes,1),Vector2(panes,0)]))
	part.c.append_array(PackedColorArray([colour,colour,colour,colour]))

## A box fixed to a wall: from `off` outwards by `deep`.
func ledge(face: int,u: float,y0: float,y1: float,off: float,wide: float,deep: float,colour: Color,small: bool=true,template: int=FULL) -> void:
	var o:=off+deep*.5
	match face:
		0:box(u,y0,y1,-o,wide,deep,colour,template,small)
		2:box(u,y0,y1,o,wide,deep,colour,template,small)
		1:box(o,y0,y1,u,deep,wide,colour,template,small)
		3:box(-o,y0,y1,u,deep,wide,colour,template,small)

## Any four corners in order round the face, in the world; turned to look along `normal`.
func quad(a: Vector3,b: Vector3,c: Vector3,d: Vector3,normal: Vector3,colour: Color,uv: PackedVector2Array=PackedVector2Array(),small: bool=false) -> void:
	var part:=fine if small else main
	var flat:=uv if uv.size()==4 else PackedVector2Array([Vector2.ZERO,Vector2.ZERO,Vector2.ZERO,Vector2.ZERO])
	if (b-a).cross(c-a).dot(normal)>0:
		part.v.append_array(PackedVector3Array([a,d,c,b]));part.u.append_array(PackedVector2Array([flat[0],flat[3],flat[2],flat[1]]))
	else:
		part.v.append_array(PackedVector3Array([a,b,c,d]));part.u.append_array(flat)
	part.n.append_array(PackedVector3Array([normal,normal,normal,normal]))
	var t:=(c-a).cross(normal)
	t=t.normalized() if t.length_squared()>1e-8 else x
	part.t.append_array(PackedFloat32Array([t.x,t.y,t.z,1,t.x,t.y,t.z,1,t.x,t.y,t.z,1,t.x,t.y,t.z,1]))
	part.c.append_array(PackedColorArray([colour,colour,colour,colour]))

func triangle(a: Vector3,b: Vector3,c: Vector3,normal: Vector3,colour: Color,uv: PackedVector2Array=PackedVector2Array()) -> void:
	quad(a,b,c,c,normal,colour,uv)

## A bar from a to b, four-sided.
func bar(a: Vector3,b: Vector3,wide: float,colour: Color,deep: float=-1.0,small: bool=true) -> void:
	if a.distance_squared_to(b)<1e-6:return
	var along:=(b-a).normalized()
	var s:=along.cross(Vector3.UP if absf(along.y)<.95 else x).normalized()
	var h:=s.cross(along).normalized()*(deep if deep>0 else wide)*.5
	s*=wide*.5
	quad(a+s+h,b+s+h,b+s-h,a+s-h,s.normalized(),colour,PackedVector2Array(),small)
	quad(a-s+h,b-s+h,b-s-h,a-s-h,-s.normalized(),colour,PackedVector2Array(),small)
	quad(a+h+s,b+h+s,b+h-s,a+h-s,h.normalized(),colour,PackedVector2Array(),small)
	quad(a-h+s,b-h+s,b-h-s,a-h-s,-h.normalized(),colour,PackedVector2Array(),small)

func drum(foot: Vector3,radius: float,tall: float,colour: Color,sides: int=8,small: bool=false) -> void:
	var top:=Vector3.UP*tall
	for i in sides:
		var a0:=TAU*i/sides;var a1:=TAU*(i+1)/sides
		var p0:=foot+Vector3(cos(a0),0,sin(a0))*radius;var p1:=foot+Vector3(cos(a1),0,sin(a1))*radius
		quad(p0,p1,p1+top,p0+top,Vector3(cos((a0+a1)*.5),0,sin((a0+a1)*.5)),colour,PackedVector2Array(),small)
		if i%2==0:
			var a2:=TAU*(i+2)/sides
			quad(foot+Vector3.UP*(tall+radius*.22),p0+top,p1+top,foot+Vector3(cos(a2),0,sin(a2))*radius+top,Vector3.UP,colour,PackedVector2Array(),small)
