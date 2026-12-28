extends RefCounted
## The swept yard round a house and the trodden path from it to the road (docs/ground-as-it-is.md).
## Kerala's muttam: bare earth, swept every morning, deeper before the house than behind it.
##
## One small picture a tile, a metre a pixel, read by the ground's own shader
## (game/shaders/geographic_ground.gdshaderinc): no triangles, nothing laid on the ground that could
## flicker. Both channels are distances, so an edge stays sharp between the pixels: .5 at the edge,
## 1/8 a metre, more inside. Red a yard, green a path.
## Reconstruction: the houses are real where open data has them, the yard's size and the path's way are not.
const SIZE := 512
const REACH := 170.0      # houses farther from the line have none: trees and houses hide the ground there
const FIELD := 4.0        # m a distance reaches each way
const PATH := .62         # half a path's width
const PATH_LENGTH := 45.0
const ROADS := ["residential","service","unclassified","tertiary","secondary","track","path","footway","living_street"]
static var DISABLED := OS.get_environment("TRAIN_GAME_NO_YARDS")=="1" # before/after pictures
static var PROFILE := OS.get_environment("TRAIN_GAME_VERGE_DEBUG")=="1"

var yards := PackedByteArray() # two bytes a pixel
var any := false
var counts := {yards=0,paths=0}

static func _h(p: Vector2,salt: int) -> float:
	return float(posmod(hash(Vector3i(roundi(p.x*4.0),roundi(p.y*4.0),salt)),100000))/100000.0

## The tile's yards and paths (null: none). `c` a tile being built, its houses drawn already.
static func plan(c):
	if DISABLED or c.rendered_buildings.is_empty():return null
	var began:=Time.get_ticks_usec()
	var out=(load("res://game/yard_ground.gd") as GDScript).new()
	out._plan(c)
	if PROFILE:print("YARDS %s houses %d %s in %.1f ms" % [c.root.name,c.rendered_buildings.size(),out.counts,(Time.get_ticks_usec()-began)/1000.0])
	return out if out.any else null

func _plan(c) -> void:
	yards.resize(SIZE*SIZE*2)
	var origin:=Vector2(c.origin.x,c.origin.z)
	var roads:=_roads(c)
	for b: Dictionary in c.rendered_buildings:
		var ring: PackedVector2Array=b.ring
		var front:=front_of(b)
		if front==Vector2.ZERO or ring.size()<4:continue
		var middle:=Vector2.ZERO
		for p in ring:middle+=p/ring.size()
		if c.geo.nearest_rail(middle.x+origin.x,middle.y+origin.y).distance>REACH:continue
		var box:=box_of(ring,front)
		yard(box,origin)
		if not b.has("path"):path(c,box,b,roads,origin)
	# Next door's houses at the seam: their yard goes on here.
	if c.open is Dictionary:
		for b: Dictionary in c.open.get("border",[]):
			if int(b.kind)!=0:continue
			var front:=Vector2(cos(b.a+b.front*PI*.5),sin(b.a+b.front*PI*.5))
			yard({middle=Vector2(b.x,b.y),front=front,deep=(b.w if b.front%2==0 else b.d)*.5,wide=(b.d if b.front%2==0 else b.w)*.5},origin)

## Which way a house looks; nought for what has no yard (shops, halls, sheds, what the map draws itself).
static func front_of(b: Dictionary) -> Vector2:
	var detail: Dictionary=b.get("detail",{})
	if detail.is_empty():return Vector2.ZERO
	if detail.get("kind","") in ["open_shop","coastal_shop"]:return Vector2.ZERO
	if detail.has("front"):return (detail.front as Vector2).normalized()
	if not detail.has("angle"):return Vector2.ZERO
	var f:=Basis(Vector3.UP,detail.angle)*Vector3.FORWARD
	return Vector2(f.x,f.z).normalized()

static func box_of(ring: PackedVector2Array,front: Vector2) -> Dictionary:
	var side:=Vector2(-front.y,front.x)
	var lo:=Vector2(INF,INF);var hi:=-lo
	for p in ring:
		var q:=Vector2(p.dot(front),p.dot(side));lo=lo.min(q);hi=hi.max(q)
	var m:=(lo+hi)*.5
	return {middle=front*m.x+side*m.y,front=front,deep=(hi.x-lo.x)*.5,wide=(hi.y-lo.y)*.5}

## A box with round corners round the house, pushed out before its front.
func yard(box: Dictionary,origin: Vector2) -> void:
	var at: Vector2=box.middle+origin
	var before:=lerpf(3.0,7.5,_h(at,11));var behind:=lerpf(.8,3.0,_h(at,12))
	var left:=lerpf(1.0,3.4,_h(at,13));var right:=lerpf(1.0,3.4,_h(at,14))
	var f: Vector2=box.front;var s:=Vector2(-f.y,f.x)
	var middle: Vector2=box.middle+f*(before-behind)*.5+s*(right-left)*.5
	var half:=Vector2(box.deep+(before+behind)*.5,box.wide+(left+right)*.5)
	var round:=minf(2.6,minf(half.x,half.y)*.6)
	var core:=half-Vector2(round,round)
	var span:=Vector2(absf(f.x)*half.x+absf(s.x)*half.y,absf(f.y)*half.x+absf(s.y)*half.y)+Vector2(FIELD,FIELD)
	var x0:=maxi(floori(middle.x-span.x),0);var x1:=mini(ceili(middle.x+span.x),SIZE-1)
	var y0:=maxi(floori(middle.y-span.y),0);var y1:=mini(ceili(middle.y+span.y),SIZE-1)
	if x1<x0 or y1<y0:return
	any=true;counts.yards+=1
	for y in range(y0,y1+1):
		# Along a row both distances run evenly: two additions a pixel.
		var dx:=x0+.5-middle.x;var dy:=y+.5-middle.y
		var u:=dx*f.x+dy*f.y;var v:=dx*s.x+dy*s.y
		var k:=(y*SIZE+x0)*2
		for x in range(x0,x1+1):
			var a:=absf(u)-core.x;var b:=absf(v)-core.y
			var d:=(sqrt(a*a+b*b) if a>0.0 and b>0.0 else maxf(a,b))-round
			if d<FIELD:
				var value:=int(127.5-maxf(d,-FIELD)*(127.5/FIELD))
				if value>yards[k]:yards[k]=value
			u+=f.x;v+=s.x;k+=2

## From the yard's front to the nearest road before it, a little bent; none through another house.
func path(c,box: Dictionary,b: Dictionary,roads: Dictionary,origin: Vector2) -> void:
	var f: Vector2=box.front
	var a: Vector2=box.middle+f*(box.deep+1.0)
	var best:=PATH_LENGTH;var end:=Vector2.INF
	for road: Array in roads.get(Vector2i(floori(a.x/BIN),floori(a.y/BIN)),[]):
		var q:=Geometry2D.get_closest_point_to_segment(a,road[0],road[1])
		var d:=q.distance_to(a)
		if d>=best or d<1.0 or (q-a).dot(f)<d*.25:continue
		best=d;end=q
	if end==Vector2.INF or best<3.0:return
	var bend: Vector2=(a+end)*.5+Vector2(-(end-a).y,(end-a).x)*(_h(a+origin,21)-.5)*.5
	var points:=PackedVector2Array()
	var n:=maxi(2,ceili(best/3.0))
	for i in n+1:
		var t:=float(i)/n
		var p:=a.lerp(bend,t).lerp(bend.lerp(end,t),t)
		if i>0 and i<n-1 and best*(1.0-t)>4.0 and not c.occupancy.clear_polygon(PackedVector2Array([p-Vector2(.6,0),p+Vector2(0,.6),p+Vector2(.6,0)]),.1,[str(b.id)]):return
		points.append(p)
	counts.paths+=1
	for i in n:line(points[i],points[i+1])

func line(a: Vector2,b: Vector2) -> void:
	var lo:=a.min(b)-Vector2(3,3);var hi:=a.max(b)+Vector2(3,3)
	for y in range(maxi(floori(lo.y),0),mini(ceili(hi.y),SIZE-1)+1):
		for x in range(maxi(floori(lo.x),0),mini(ceili(hi.x),SIZE-1)+1):
			var p:=Vector2(x+.5,y+.5)
			var d:=p.distance_to(Geometry2D.get_closest_point_to_segment(p,a,b))-PATH
			if d>=FIELD:continue
			var value:=int(127.5-d*(127.5/FIELD))
			var k:=(y*SIZE+x)*2+1
			if value>yards[k]:yards[k]=value;any=true

## The roads' pieces by the squares from which one could be reached.
const BIN := 64.0
static func _roads(c) -> Dictionary:
	var out:={}
	for feature: Dictionary in c.tile_features:
		if feature.kind!="road" or not feature.tags.get("highway","") in ROADS:continue
		if feature.tags.get("bridge","no")!="no" or feature.tags.get("tunnel","no")!="no":continue
		for line in c._lines(feature.geometry):
			for i in range(1,line.size()):
				var piece:=[Vector2(line[i-1][0],line[i-1][1]),Vector2(line[i][0],line[i][1])]
				var reach:=Vector2(PATH_LENGTH,PATH_LENGTH)
				var lo: Vector2=((piece[0].min(piece[1])-reach)/BIN).floor().max(Vector2.ZERO)
				var hi: Vector2=((piece[0].max(piece[1])+reach)/BIN).floor().min(Vector2.ONE*7.0)
				for z in range(int(lo.y),int(hi.y)+1):
					for x in range(int(lo.x),int(hi.x)+1):
						var key:=Vector2i(x,z)
						if not out.has(key):out[key]=[]
						out[key].append(piece)
	return out

## How far inside a yard or on a path a tile-local place is (m; less than nought: outside).
func inside(p: Vector2) -> float:
	var k:=(clampi(int(p.y),0,SIZE-1)*SIZE+clampi(int(p.x),0,SIZE-1))*2
	return (maxi(yards[k],yards[k+1])-127.5)*(FIELD/127.5)

## Gives the tile's ground this picture: the same material with one more.
func dress(c) -> void:
	var picture: ImageTexture=null
	for node in c.root.get_children():
		var mi:=node as MeshInstance3D
		if mi==null or mi.mesh==null or not String(mi.name).ends_with("_ground") and not String(mi.name).ends_with("_ground_dry"):continue
		var plain: ShaderMaterial=mi.material_override if mi.material_override!=null else mi.mesh.surface_get_material(0)
		if plain==null:continue
		if picture==null:
			var image:=Image.create_from_data(SIZE,SIZE,false,Image.FORMAT_RG8,yards)
			image.generate_mipmaps()
			preload("res://game/upload_pacer.gd").acquire(SIZE*SIZE*8/3)
			picture=ImageTexture.create_from_image(image)
		var own: ShaderMaterial=plain.duplicate()
		own.set_shader_parameter("tile_yards",picture)
		own.set_shader_parameter("tile_origin",Vector2(c.origin.x,c.origin.z))
		mi.material_override=own
