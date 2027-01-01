extends RefCounted
## Level-crossing dressing (crossings agent, 10 Dec 2026, docs/crossings-and-bridges.md):
## what the user's video shows at Kerala's manned gates and level_crossing_view.gd lacked.
## - each site's own finish: grey precast RCC panels, or red-brown paver blocks (frame 27),
##   with a worn tar line where the road's asphalt meets the deck;
## - booms in red and white or (as in frames 26 and 27) black and yellow bands, a heavier
##   counterweight, a hanging grille ("skirt") under the boom that stays upright as the boom
##   lifts, and the gateman's winch pedestal with its crank wheel and wire to the post;
## - a rough fence of dark timber slats running along the railway from each gate post;
## - a "stop, look" board (Malayalam and English) on each approach;
## - the gatekeeper's lodge only at the busier crossings (frames 26 and 27 show none).
## Deterministic per site (its id); render only. TRAIN_GAME_NO_CROSSING_DRESSING=1 turns
## it all off (level_crossing_view.gd then draws what it drew before), for measuring.
const Words := preload("res://game/label_words.gd")

const FENCE_LENGTH := 4.6     # along the railway from each gate post (pway_scenery.gd cabinets may stand 8 m out)
const FENCE_FROM := .55       # beyond the gate line, away from the tracks
const SLAT_STEP := .21
const SKIRT_DEPTH := .55
const SKIRT_STEP := .26

static func enabled() -> bool:
	return OS.get_environment("TRAIN_GAME_NO_CROSSING_DRESSING") not in ["1","true","yes"]

## A stable number in [0, 1) for a site and a purpose.
static func roll(id: String, salt: int) -> float:
	return fposmod(sin(float(hash(id) % 100003) * 12.9898 + salt * 78.233) * 43758.5453, 1.0)

## "brick" (red-brown paver blocks) or "concrete" (precast RCC panels).
static func finish(job: Dictionary) -> String:
	if not enabled():return "concrete"
	return "brick" if roll(str(job.get("id","")), 11) < .4 else "concrete"

## Boom paint: {a, b} band kinds and colours (the lineside lc_white/lc_red/black materials
## take vertex colour). Red and white mostly; black and yellow at about a third.
static func boom_paint(job: Dictionary) -> Dictionary:
	if enabled() and roll(str(job.get("id","")), 23) < .35:
		return {a="lc_white",ca=Color(1.0,.78,.06),b="black",cb=Color.WHITE,skirt=Color(.85,.66,.05)}
	return {a="lc_red",ca=Color.WHITE,b="lc_white",cb=Color.WHITE,skirt=Color(.62,.07,.05)}

## Whether the gatekeeper's lodge is built: at a primary or trunk road, and at two in five
## secondary roads. Quiet village gates have only the boom, as in the footage.
static func busy(job: Dictionary) -> bool:
	if not enabled():return true
	var road: String=str(job.get("highway",""))
	if road in ["primary","trunk"]:return true
	if road=="secondary":return roll(str(job.get("id","")),31)<.4
	return false

## Paver tone for the n-th block of a brick deck (red-brown, some grey replacements).
static func paver_tone(number: int) -> Color:
	var r:=fposmod(sin(number*12.9898)*43758.5453,1.0)
	var g:=fposmod(sin(number*4.1414+1.7)*24634.6345,1.0)
	if g<.18:var t:=.8+.15*r;return Color(t,t,t*.97)   # a grey concrete block put back after repairs
	return Color(1.0,.60+.10*r,.47+.08*r)*(.78+.2*r)

# --- boom skirt -------------------------------------------------------------------------

static var _skirt_material: ShaderMaterial
static var _lock:=Mutex.new()
static func skirt_material() -> ShaderMaterial:
	_lock.lock()
	if _skirt_material==null:
		var m:=ShaderMaterial.new();m.shader=preload("res://game/shaders/crossing_skirt.gdshader")
		_skirt_material=m
	var out:=_skirt_material
	_lock.unlock()
	return out

## The hanging grille under a boom `length` long running along +X*swing from the pivot.
## Each vertex keeps (UV2.x) the point of the boom it hangs from; the shader swings every
## rod back by the boom's angle (instance "lift"), so the grille hangs upright, as the real
## parallelogram-linked skirts do. Returns the mesh node (added under the pivot).
static func skirt(pivot: Node3D, length: float, swing: float, colour: Color) -> MeshInstance3D:
	# Packed arrays filled from a box template (perf agent, 10 Dec 2026): the same vertices
	# in the same order as _box() gave the SurfaceTool, for less of the frame (a crossing is
	# built on the main thread as it streams in).
	var mesh:=SkirtMesh.new(_box_template())
	var z:=.075   # hangs beside the boom, clear of it when the boom stands up
	var x:=.7
	var tops:=[]
	while x<length-.25:
		tops.append(x);x+=SKIRT_STEP
	for t: float in tops:
		mesh.box(Vector3(t*swing,-.06-SKIRT_DEPTH*.5,z),Vector3(.028,SKIRT_DEPTH,.028),t*swing)
	# Bottom bar in short pieces, each hanging from its own point.
	for i in tops.size()-1:
		var a: float=tops[i];var b: float=tops[i+1]
		mesh.box(Vector3((a+b)*.5*swing,-.06-SKIRT_DEPTH,z),Vector3(b-a+.03,.04,.035),(a+b)*.5*swing)
	var node:=MeshInstance3D.new();node.name="BoomSkirt"
	node.mesh=mesh.commit(colour);node.material_override=skirt_material()
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visibility_range_end=260
	node.set_instance_shader_parameter("lift",pivot.rotation.z)
	pivot.add_child(node)
	pivot.set_meta("skirt",node)
	return node

static func _box(st: SurfaceTool, p: Vector3, size: Vector3, colour: Color, hang: float) -> void:
	var v:=[]
	for s in [Vector3(-1,-1,-1),Vector3(1,-1,-1),Vector3(1,1,-1),Vector3(-1,1,-1),Vector3(-1,-1,1),Vector3(1,-1,1),Vector3(1,1,1),Vector3(-1,1,1)]:
		v.append(p+s*size*.5)
	for face in [[0,1,2,3,Vector3.FORWARD],[4,5,6,7,Vector3.BACK],[0,4,7,3,Vector3.LEFT],[1,5,6,2,Vector3.RIGHT],[0,1,5,4,Vector3.DOWN],[3,2,6,7,Vector3.UP]]:
		for tri in [[0,1,2],[0,2,3]]:
			var a: Vector3=v[face[tri[0]]];var b: Vector3=v[face[tri[1]]];var c: Vector3=v[face[tri[2]]]
			# Front faces wind clockwise seen from outside (as geographic_mesh.gd's).
			if (b-a).cross(c-a).dot(face[4])>0:var swap:=b;b=c;c=swap
			for corner in [a,b,c]:
				st.set_normal(face[4]);st.set_color(colour);st.set_uv2(Vector2(hang,0));st.add_vertex(corner)

## _box()'s 36 corners as signs of the half size, with their face normals, in its order
## and winding. A box's sizes are positive, so the winding test gives the same answer on the
## unit box as on the real one. Read-only once made (under the lock: builders may ask).
static var _template: Array = []
static func _box_template() -> Array:
	_lock.lock()
	if _template.is_empty():
		var corners:=[Vector3(-1,-1,-1),Vector3(1,-1,-1),Vector3(1,1,-1),Vector3(-1,1,-1),Vector3(-1,-1,1),Vector3(1,-1,1),Vector3(1,1,1),Vector3(-1,1,1)]
		var out:=[]
		for face in [[0,1,2,3,Vector3.FORWARD],[4,5,6,7,Vector3.BACK],[0,4,7,3,Vector3.LEFT],[1,5,6,2,Vector3.RIGHT],[0,1,5,4,Vector3.DOWN],[3,2,6,7,Vector3.UP]]:
			for tri in [[0,1,2],[0,2,3]]:
				var a: Vector3=corners[face[tri[0]]];var b: Vector3=corners[face[tri[1]]];var c: Vector3=corners[face[tri[2]]]
				if (b-a).cross(c-a).dot(face[4])>0:var swap:=b;b=c;c=swap
				for corner in [a,b,c]:out.append([corner,face[4]])
		_template=out
	var made:=_template
	_lock.unlock()
	return made

## A skirt's boxes gathered straight into arrays.
class SkirtMesh:
	var vertices:=PackedVector3Array()
	var normals:=PackedVector3Array()
	var uv2:=PackedVector2Array()
	var template: Array
	func _init(corners: Array) -> void:
		template=corners
	func box(p: Vector3, size: Vector3, hang: float) -> void:
		var hanging:=Vector2(hang,0)
		for corner in template:
			vertices.append(p+(corner[0] as Vector3)*size*.5);normals.append(corner[1]);uv2.append(hanging)
	func commit(colour: Color) -> ArrayMesh:
		var colours:=PackedColorArray();colours.resize(vertices.size());colours.fill(colour)
		var arrays:=[];arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX]=vertices;arrays[Mesh.ARRAY_NORMAL]=normals
		arrays[Mesh.ARRAY_COLOR]=colours;arrays[Mesh.ARRAY_TEX_UV2]=uv2
		var mesh:=ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
		return mesh

## Keeps a pivot's skirt upright (level_crossing_view.gd refresh()).
static func follow(pivot: Node3D) -> void:
	# has_meta first: get_meta() with a null default still reports an error (and printing it
	# each refresh cost frame time with the dressing off).
	if not pivot.has_meta("skirt"):return
	var node=pivot.get_meta("skirt")
	if node==null or not is_instance_valid(node):return
	var angle:=pivot.rotation.z
	if absf(float(pivot.get_meta("skirt_angle",-99.0))-angle)<.0005:return
	pivot.set_meta("skirt_angle",angle)
	(node as GeometryInstance3D).set_instance_shader_parameter("lift",angle)

# --- winch, fence, board ----------------------------------------------------------------

## Pushes a point (local plan) along `away` until it stands `clear` metres from the road's
## centre line (the map's approach paths, both sides, through the crossing's middle): the
## mapped road may bend or widen at a junction just past the gates.
static func off_road(deck, q: Vector2, away: Vector2, clear: float) -> Vector2:
	if away.length_squared()<.0001:return q
	away=away.normalized()
	for i in 16:
		if _road_distance(deck,q)>=clear:return q
		q+=away*.4
	return q

static func _road_distance(deck, q: Vector2) -> float:
	var best:=q.distance_to(Geometry2D.get_closest_point_to_segment(q,Vector2(0,-2.5),Vector2(0,2.5)))
	for side in [-1,1]:
		var last:=Vector2.ZERO
		for p: Vector2 in deck.paths.get(side,[]):
			best=minf(best,q.distance_to(Geometry2D.get_closest_point_to_segment(q,last,p)))
			last=p
	return best

## The gateman's winch on a concrete plinth beside the post (`post`: local, on the road side
## away from the tracks), its crank wheel facing along the road, a wire to the boom's post.
static func winch(batch, deck, post: Vector3, side: float) -> void:
	batch.set_meta("no_shadow",true)
	var across:=signf(post.x) if not is_zero_approx(post.x) else 1.0
	var at:=off_road(deck,Vector2(post.x+across*1.15,post.z+side*2.1),Vector2(across,0),float(deck.road)+1.3)
	var y: float=deck.ground_y(at)
	batch.box("concrete",Vector3(at.x,y+.08,at.y),Vector3(.62,.3,.5))
	batch.box("lc_shade",Vector3(at.x,y+.6,at.y),Vector3(.36,.75,.3),Color(1.0,1.0,1.0))
	batch.box("lc_shade",Vector3(at.x,y+1.0,at.y),Vector3(.42,.06,.36))
	# The crank wheel and its handle, on the face towards the road's traffic.
	var face:=Vector3(at.x,y+.72,at.y+side*.17)
	_ring(batch,"black",face,.27,side)
	batch.box("black",face+Vector3(0,0,side*.03),Vector3(.5,.03,.03))
	batch.box("black",face+Vector3(0,0,side*.03),Vector3(.03,.5,.03))
	batch.box("lc_red",face+Vector3(.22,.12,side*.12),Vector3(.04,.04,.18))
	# The wire rope up to the post's winch housing.
	batch.beam("black",Vector3(at.x,y+1.02,at.y),Vector3(post.x,post.y+.85,post.z+side*.05),.014)

## A ring of eight bars (the crank wheel's rim), facing z (`facing` +1 or -1).
static func _ring(batch, kind: String, centre: Vector3, radius: float, facing: float) -> void:
	for i in 8:
		var a:=TAU*i/8.0;var b:=TAU*(i+1)/8.0
		batch.beam(kind,centre+Vector3(cos(a),sin(a),0)*radius,centre+Vector3(cos(b),sin(b),0)*radius,.035)

## Rough timber-slat fences along the railway from each gate post, both sides of the road,
## away from the road (frame 26). `a0`: the first track's direction (local plan, x >= 0).
## `avoid`: Rect2s (local plan) where nothing may stand (the lodge).
static func fences(batch, deck, spots: Array, id: String, avoid: Array=[]) -> void:
	batch.set_meta("no_shadow",true)
	var a0: Vector2=deck.a0
	var n:=0
	for spot: Dictionary in spots:
		var side:=signf(float(spot.z)) if not is_zero_approx(float(spot.z)) else 1.0
		for across: float in [-1.0,1.0]:
			n+=1
			if roll(id,40+n)<.15:continue    # a gap: a footpath, or the fence long gone
			var start:=Vector2(across*(float(deck.half)+.45),float(spot.z)+side*FENCE_FROM)
			var dir: Vector2=a0*across
			var length:=FENCE_LENGTH*(.75+.25*roll(id,50+n))
			_fence(batch,deck,start,dir,length,id,n,avoid)

static func _fence(batch, deck, start: Vector2, dir: Vector2, length: float, id: String, n: int, avoid: Array) -> void:
	# Ground every post (1.6 m); slats between take the line between their heights.
	var posts:=maxi(1,ceili(length/1.6))
	var heights:=[]
	for i in posts+1:heights.append(float(deck.ground_y(start+dir*length*i/posts)))
	var height_at:=func(t: float)->float:
		var f:=clampf(t/length,0.0,1.0)*posts
		var i:=mini(int(f),posts-1)
		return lerpf(heights[i],heights[i+1],f-i)
	var out:=Vector2(-dir.y,dir.x)
	var free:=func(q: Vector2)->bool:
		for r: Rect2 in avoid:
			if r.has_point(q):return false
		return true
	# Posts and two rails.
	for i in posts+1:
		var q:=start+dir*length*i/posts
		if not free.call(q):continue
		var y: float=heights[i]
		batch.box("lc_wood",Vector3(q.x,y+.6,q.y),Vector3(.09,1.25,.09),Color(.62,.55,.5))
	for rail in [.38,.92]:
		for i in posts:
			var qa:=start+dir*length*i/posts;var qb:=start+dir*length*(i+1)/posts
			if not free.call(qa) or not free.call(qb):continue
			var wob:=(roll(id,n*31+i)-.5)*.08
			batch.beam("lc_wood",Vector3(qa.x,float(heights[i])+rail,qa.y)+Vector3(out.x,0,out.y)*.06,
				Vector3(qb.x,float(heights[i+1])+rail+wob,qb.y)+Vector3(out.x,0,out.y)*.06,.05,Color(.55,.48,.42),.07)
	# Slats: uneven heights, a slight lean, weathered greys and browns, some missing.
	var t:=.1;var k:=0
	while t<length:
		k+=1
		var r:=fposmod(sin((n*131+k)*12.9898)*43758.5453,1.0)
		var q:=start+dir*t+out*.11
		t+=SLAT_STEP*(.8+.5*r)
		if r<.08 or not free.call(q):continue
		var y: float=height_at.call(t)
		var h:=.95+.3*fposmod(r*7.31,1.0)
		var lean:=(fposmod(r*13.7,1.0)-.5)*.12
		var tone:=.55+.35*fposmod(r*3.7,1.0)
		var colour:=Color(tone*1.05,tone*.95,tone*.88)
		batch.beam("lc_wood",Vector3(q.x,y-.05,q.y),Vector3(q.x+dir.x*lean,y+h,q.y+dir.y*lean),.12,colour,.025)

## The "stop, look" board on an approach, on the traffic's left, `item` from deck.frame().
static func stop_look(assembly: Node3D, batch, deck, item: Dictionary, side: float) -> void:
	if item.is_empty():return
	var turn: Basis=item.turn
	var r: float=deck.road
	var away: Vector2=(item.across as Vector2)*(-side)
	# The board (1.3 m wide on its post) keeps clear of a passing bus's mirrors.
	var at: Vector2=off_road(deck,(item.at as Vector2)+away*(r+1.7),away,r+1.8)
	var foot: float=deck.ground_y(at)
	var out: Vector3=turn*Vector3(0,0,side)
	# Black-and-white banded post.
	for i in 6:
		batch.box("lc_white" if i%2==0 else "black",Vector3(at.x,foot+.2+i*.4,at.y),Vector3(.08,.4,.08),Color.WHITE,turn)
	var centre:=Vector3(at.x,foot+2.75,at.y)+out*.06
	var face:=Basis.looking_at(-out,Vector3.UP)
	batch.box("lc_red",centre,Vector3(1.3,.74,.03),Color.WHITE,face)
	batch.box("lc_white",centre+out*.018,Vector3(1.2,.64,.01),Color.WHITE,face)
	var font=preload("res://game/geographic_railway_chunk.gd").label_font()
	var lines:=[["നിൽക്കുക  നോക്കുക",.12,64],["STOP · LOOK · GO",-.14,88]]
	for line in lines:
		var label:=Label3D.new()
		Words.put(label,&"font",font);Words.put(label,&"text",line[0]);Words.put(label,&"font_size",line[2]);Words.put(label,&"pixel_size",.0014)
		Words.put(label,&"modulate",Color("b0150f") if line[1]<0 else Color("141414"))
		Words.put(label,&"outline_size",0);Words.put(label,&"shaded",true);Words.put(label,&"double_sided",false)
		label.position=centre+out*.03+Vector3(0,float(line[1]),0)
		label.basis=face
		label.visibility_range_end=110
		assembly.add_child(label)
