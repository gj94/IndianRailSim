extends RefCounted
## What the railway and the forest department built through the Walayar ghat
## (docs/ghat-works.md; research docs/walayar-ghat.md; data ghat.json via game/ghat_data.gd):
## - ghat_earthworks.gd: grey gneiss cut faces, benched and blasted, lined side drains,
##   catch-water drains, masonry breast walls, rock-fall fences, boulders;
## - elephant_works.gd: solar fences (ground and hanging), the old-rail fence, the
##   elephant-proof trench, the AI camera towers, solar lamps, the underpass ramps and
##   guide fences, the honeybee-alarm crossing;
## - ghat_boards.gd: caution and whistle boards, the night restriction boards, gradient
##   posts, forest boards, gang huts and stacked ballast.
## Called from geographic_scenery_chunk.gd build() for a detailed tile, on the scenery
## builder thread. Off the ghat (every tile of the coast, Kottayam, Kozhikode lines and
## the rest of the new lines) it returns before reading anything: no mesh, no node, no
## draw call. Seeded from chainage only; nothing is added to the tile's occupancy (the
## chunk's planting stays the same random sequence).
## TRAIN_GAME_NO_GHAT_WORKS=1 leaves all of it out (A/B pictures with the same code);
## TRAIN_GAME_GHAT_DEBUG=1 prints counts and build ms per tile.
const Data := preload("res://game/ghat_data.gd")
const MeshBuilder := preload("res://game/geographic_mesh.gd")
const StationSites := preload("res://game/coastal_station_sites.gd")
const RockShader := preload("res://game/shaders/ghat_rock.gdshader")
const SignShader := preload("res://game/shaders/ghat_sign.gdshader")
const Atlas := preload("res://assets/textures/ghat/ghat_boards.png")
const MASONRY_ALBEDO := preload("res://assets/polyhaven/stone_block_wall/stone_block_wall_diff_2k.jpg")
const MASONRY_NORMAL := preload("res://assets/polyhaven/stone_block_wall/stone_block_wall_nor_gl_2k.jpg")
const EARTH_ALBEDO := preload("res://assets/polyhaven/red_laterite_soil_stones/red_laterite_soil_stones_diff_2k.jpg")
const EARTH_NORMAL := preload("res://assets/polyhaven/red_laterite_soil_stones/red_laterite_soil_stones_nor_gl_2k.jpg")
const CONCRETE_ALBEDO := preload("res://assets/polyhaven/brushed_concrete/brushed_concrete_diff_2k.jpg")
const DETAIL := "architecture_detail" # the chunk's merged detail surface (posts, wires, frames)
const ROCK := "ghat_rock"             # this module's: faces and stonework (game/shaders/ghat_rock.gdshader)
const SIGN := "ghat_sign"             # this module's: board faces, panels, lamp heads (ghat_sign.gdshader)
# Material kinds in the rock surface's vertex alpha (ghat_rock.gdshader).
const GNEISS := 0.0
const MASONRY := 1.0/3.0
const EARTH := 2.0/3.0
const CONCRETE := 1.0
const PLAIN := 0.0 # architecture shader category 0 (vertex colour, weathering)
const METAL := 3.0/15.0 # architecture shader category 3 (painted steel)

static var _materials: Dictionary = {}
static var _lock := Mutex.new()

static func materials() -> Dictionary:
	_lock.lock()
	if _materials.is_empty():
		var rock:=ShaderMaterial.new()
		rock.shader=RockShader
		rock.set_shader_parameter("masonry_albedo",MASONRY_ALBEDO)
		rock.set_shader_parameter("masonry_normal",MASONRY_NORMAL)
		rock.set_shader_parameter("earth_albedo",EARTH_ALBEDO)
		rock.set_shader_parameter("earth_normal",EARTH_NORMAL)
		rock.set_shader_parameter("concrete_albedo",CONCRETE_ALBEDO)
		var sign:=ShaderMaterial.new()
		sign.shader=SignShader
		sign.set_shader_parameter("atlas",Atlas)
		_materials={ghat_rock=rock,ghat_sign=sign}
	_lock.unlock()
	return _materials

static func add(c) -> void:
	if OS.get_environment("TRAIN_GAME_NO_GHAT_WORKS")=="1":return
	# Cheap test first: is any running-line piece of this tile in the ghat?
	var pieces:=alignment(c)
	if pieces.is_empty():return
	var data:=Data.get_data()
	if not data.ok:return
	var began:=Time.get_ticks_usec()
	var own:=MeshBuilder.new()
	var w:={c=c,geo=c.geo,data=data,pieces=pieces,own=own,counts={}}
	var t0:=Time.get_ticks_usec()
	preload("res://game/ghat_earthworks.gd").add(w)
	var t1:=Time.get_ticks_usec()
	preload("res://game/elephant_works.gd").add(w)
	var t2:=Time.get_ticks_usec()
	preload("res://game/ghat_boards.gd").add(w)
	var t3:=Time.get_ticks_usec()
	if OS.get_environment("TRAIN_GAME_GHAT_DEBUG")=="1":w.counts.ms_parts=[(t1-t0)/1000,(t2-t1)/1000,(t3-t2)/1000]
	if not own.surfaces.is_empty():
		_finish(own,c.root)
		c.root.set_meta("ghat_works",w.counts)
	if OS.get_environment("TRAIN_GAME_GHAT_DEBUG")=="1":
		print("GHAT tile %s %s in %.1f ms" % [c.root.name,w.counts,(Time.get_ticks_usec()-began)/1000.0])

## True inside one of the ghat's rock cuttings (with a margin), where the faces stand
## a few metres from the track: nothing else may stand beyond the cess there.
## Cheap off the ghat (no data read).
static func in_rock_cut(g: float,margin: float=12.0) -> bool:
	if not Data.in_ghat(g):return false
	var data:=Data.get_data()
	if not data.ok:return false
	for cut in data.cuttings:
		if cut.material=="gneiss_rock" and g>=cut.g0-margin and g<=cut.g1+margin:return true
	return false

## As geographic_mesh.gd finish(), without tangents (neither shader reads them: the
## rock shader builds its own frame, the signs have no normal map) and without
## de-duplicating vertices (every quad here has its own), through the upload pacer.
static func _finish(own,parent: Node3D) -> void:
	var mats:=materials()
	for kind in own.surfaces:
		var st: SurfaceTool=own.surfaces[kind]
		var arrays:=st.commit_to_arrays()
		preload("res://game/upload_pacer.gd").acquire(preload("res://game/upload_pacer.gd").size_of(arrays))
		var mesh:=ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
		var node:=MeshInstance3D.new()
		node.name="Ghat_"+kind
		node.mesh=mesh
		node.material_override=mats[kind]
		if kind==SIGN:
			# Small plates and panels: gone beyond 700 m (no fade: nothing hands over to them),
			# and they cast no shadow worth its pass.
			node.visibility_range_end=700
			node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(node)
	own.surfaces.clear()

static func count(w: Dictionary,what: String,n: int=1) -> void:
	w.counts[what]=int(w.counts.get(what,0))+n

## Running-line pieces whose chainage start lies in this tile and in the ghat:
## {a, b (absolute), s, e, r0, r1 (outward normals at the ends, the bisectors with the
## neighbouring pieces, so columns built either side of a joint meet)}.
static func alignment(c) -> Array:
	var out:=[]
	var seen:={}
	var geo=c.geo
	var o:=Vector2(c.origin.x,c.origin.z)
	var cell:=256.0 # geographic_data.gd CELL
	for x in range(floori(o.x/cell),floori((o.x+512)/cell)+1):
		for z in range(floori(o.y/cell),floori((o.y+512)/cell)+1):
			for index in geo.rail_bins.get(Vector2i(x,z),[]):
				if seen.has(index):continue
				seen[index]=true
				var seg: Dictionary=geo.segments[index]
				if seg.get("yard",false) or seg.get("depot",false):continue
				if not Data.in_ghat(float(seg.s)):continue
				var a: Vector3=seg.a
				if a.x<o.x or a.z<o.y or a.x>=o.x+512 or a.z>=o.y+512:continue
				var e: float=float(seg.get("end_s",seg.s+a.distance_to(seg.b)))
				if e<=float(seg.s):continue
				var right:=_right(a,seg.b)
				var r0:=right;var r1:=right
				if index>0:
					var prev: Dictionary=geo.segments[index-1]
					if prev.b.distance_to(a)<.5:r0=(right+_right(prev.a,prev.b)).normalized()
				if index+1<geo.segments.size():
					var next: Dictionary=geo.segments[index+1]
					if next.a.distance_to(seg.b)<.5:r1=(right+_right(next.a,next.b)).normalized()
				out.append({a=a,b=seg.b,s=float(seg.s),e=e,r0=r0,r1=r1,index=index})
	out.sort_custom(func(p,q):return p.s<q.s)
	return out

static func _right(a: Vector3,b: Vector3) -> Vector3:
	var along:=b-a;along.y=0
	return along.normalized().cross(Vector3.UP)

## Absolute point, tangent and outward normal (right of the direction of chainage) at s.
## Past the piece's ends the line is extended straight.
static func frame(piece: Dictionary,s: float) -> Dictionary:
	var t: float=(s-piece.s)/(piece.e-piece.s)
	var p: Vector3=piece.a+(piece.b-piece.a)*t
	var right: Vector3=(piece.r0 as Vector3).lerp(piece.r1,clampf(t,0,1)).normalized()
	return {p=p,along=Vector3.UP.cross(right).normalized(),right=right}

## The piece of this tile holding global chainage g, or {}.
static func piece_at(w: Dictionary,g: float) -> Dictionary:
	for piece in w.pieces:
		if g>=piece.s and g<piece.e:return piece
	return {}

static func hash01(s: float,salt: int) -> float:
	return float(posmod(hash(Vector2i(roundi(s),salt)),100003))/100003.0

## sRGB colour (the shaders take COLOR as linear) with a category in alpha.
static func col(r: float,g: float,b: float,a: float=PLAIN) -> Color:
	var l:=Color(r,g,b).srgb_to_linear()
	return Color(l.r,l.g,l.b,a)

static func local(c,p: Vector3) -> Vector3:
	return Vector3(p.x-c.origin.x,p.y,p.z-c.origin.z)

static func ground(c,x: float,z: float) -> float:
	return c.geo.ground_at(x,z)

const Earthworks := preload("res://game/geographic_earthworks.gd")
## The graded ground at lateral d from this line at s, as geo.ground_at gives it where this
## line is the nearest track (no search for the nearest rail, no station or underpass
## grading: about a tenth of the cost). Callers check the nearest rail once per column.
static func ground_beside(w: Dictionary,f: Dictionary,s: float,side: float,d: float) -> float:
	var geo=w.geo
	var p: Vector3=f.p+f.right*side*d
	var natural: float=geo.height_at(p.x,p.z)
	var rail:={distance=d,height=f.p.y,s=s,bridge=false}
	var width: float=Earthworks.half_width(geo.formation_bins,s)
	return Earthworks.grade(natural,rail,width,Earthworks.cut_half_width(geo.formation_bins,s))

static func track_clear(geo,p: Vector3,radius: float) -> bool:
	if geo.vegetation_clearance==null:return true
	if radius>6.0:return _clear_wide(geo.vegetation_clearance,Vector2(p.x,p.z),radius)
	return geo.vegetation_clearance.clear(Vector2(p.x,p.z),radius)

## The occupancy's clear() for a radius beyond the 6 m its broad phase is built for
## (the elephant trench's 8 m search): the same test, item for item, without its
## assertion. In a build from source each failed assertion printed an error and a
## backtrace: 1280 of them made one ghat tile take 14 s (docs/regional-loading.md).
## A release build strips the assertion and runs exactly this.
static func _clear_wide(occupancy,p: Vector2,radius: float) -> bool:
	const Occupancy := preload("res://game/geographic_scenery_occupancy.gd")
	for item in occupancy.cells.get(Vector2i(floori(p.x/32),floori(p.y/32)),[]):
		if item.has("ring"):
			if not item.bounds.grow(radius+item.margin).has_point(p):continue
			if Geometry2D.is_point_in_polygon(p,item.ring):return false
			for i in item.ring.size():
				if Occupancy.distance(p,item.ring[i],item.ring[(i+1)%item.ring.size()])<radius+item.margin:return false
		elif Occupancy.distance(p,item.a,item.b)<radius+item.width:return false
	return true

## First distance out from the alignment that keeps `radius` beyond every track's
## envelope (the other line's too), INF if none within reach.
static func outer(geo,f: Dictionary,side: float,radius: float,reach: float=14.0,from: float=2.0) -> float:
	# Half-metre steps, then the last one halved twice: a quarter metre as before, in
	# about half the clearance tests.
	var d:=from
	while d<=reach:
		if track_clear(geo,f.p+f.right*side*d,radius):
			if d>from and track_clear(geo,f.p+f.right*side*(d-.25),radius):d-=.25
			return d
		d+=.5
	return INF

static func near_station(geo,p: Vector3,margin: float) -> bool:
	return StationSites.contains(geo.station_sites,p.x,p.z,margin)

static func on_bridge(geo,g: float,margin: float) -> bool:
	for k in [g-margin,g,g+margin]:
		if not geo.bridge_at(k).is_empty():return true
	return false

## A box in this module's rock surface (UV.x carries the dryness for the shader).
static func rock_box(w: Dictionary,p: Vector3,size: Vector3,colour: Color,basis: Basis,dry: float) -> void:
	var v:=[]
	for s in [Vector3(-1,-1,-1),Vector3(1,-1,-1),Vector3(1,1,-1),Vector3(-1,1,-1),Vector3(-1,-1,1),Vector3(1,-1,1),Vector3(1,1,1),Vector3(-1,1,1)]:
		v.append(p+basis*(s*size*.5))
	var uv:=[Vector2(dry,0),Vector2(dry,0),Vector2(dry,0),Vector2(dry,0)]
	for face in [[0,1,2,3,Vector3.FORWARD],[4,5,6,7,Vector3.BACK],[0,4,7,3,Vector3.LEFT],[1,5,6,2,Vector3.RIGHT],[3,2,6,7,Vector3.UP]]:
		w.own.quad(ROCK,v[face[0]],v[face[1]],v[face[2]],v[face[3]],basis*face[4],colour,uv)

## A quad in the rock surface with its own facing normal.
## `growth` 0 keeps the shader's grass off its top (ballast, concrete).
static func rock_quad(w: Dictionary,a: Vector3,b: Vector3,cc: Vector3,d: Vector3,colour: Color,dry: float,facing: Vector3,growth: float=1.0) -> void:
	var n:=(b-a).cross(d-a)
	if n.length_squared()<1e-8:n=(cc-b).cross(d-b)
	if n.length_squared()<1e-8:return
	n=n.normalized()
	if n.dot(facing)<0:n=-n
	var uv:=[Vector2(dry,1.0-growth),Vector2(dry,1.0-growth),Vector2(dry,1.0-growth),Vector2(dry,1.0-growth)]
	w.own.quad(ROCK,a,b,cc,d,n,colour,uv)

## A board face in the sign surface: a rectangle centred at p (tile-local), facing
## `normal`, `size` (width, height), atlas pixel rectangle `cell`.
static func sign_face(w: Dictionary,p: Vector3,normal: Vector3,size: Vector2,cell: Rect2,tint: Color=Color(1,1,1,1)) -> void:
	var right:=Vector3.UP.cross(normal).normalized()
	var hx:=right*size.x*.5;var hy:=Vector3.UP*size.y*.5
	var u0:=cell.position.x/1024.0;var v0:=cell.position.y/1024.0
	var u1:=cell.end.x/1024.0;var v1:=cell.end.y/1024.0
	w.own.quad(SIGN,p-hx-hy,p+hx-hy,p+hx+hy,p-hx+hy,normal,tint,[Vector2(u0,v1),Vector2(u1,v1),Vector2(u1,v0),Vector2(u0,v0)])

## A flat panel in the sign surface given its four corners (counter-clockwise seen
## from the front) and an atlas cell.
static func sign_quad(w: Dictionary,a: Vector3,b: Vector3,cc: Vector3,d: Vector3,normal: Vector3,cell: Rect2,tint: Color=Color(1,1,1,1)) -> void:
	var u0:=cell.position.x/1024.0;var v0:=cell.position.y/1024.0
	var u1:=cell.end.x/1024.0;var v1:=cell.end.y/1024.0
	w.own.quad(SIGN,a,b,cc,d,normal,tint,[Vector2(u0,v1),Vector2(u1,v1),Vector2(u1,v0),Vector2(u0,v0)])
