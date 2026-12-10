extends RefCounted
## House weathering and the mapped buildings' facades (docs/house-weathering.md).
##
## The wear itself is drawn by game/shaders/house_wear.gdshaderinc inside
## scenery_architecture.gdshader (no geometry, no textures, no draw calls). This file
## holds the off switch and the few parts a plain mapped extrusion gets on top of its
## shader facade: a door on the wall that faces the road, balconies, a stair-head room
## and a black plastic water tank on flat roofs. Everything goes into the chunk's
## existing "architecture"/"architecture_detail" batches, so it adds triangles only.
## Pure functions of the building's seed and footprint: no shared state is written,
## so tile builders on worker threads may call them freely.

const CATEGORY := 11.0/15.0 # scenery_architecture.gdshader: a mapped building's wall
const WOOD := 9.0/15.0
const METAL := 3.0/15.0
const PLAIN := 1.0/15.0
const STOREY := 3.1 # geographic_scenery_chunk.gd places windows on 3.1 m storeys
const BALCONY_DEPTH := .9

## False when TRAIN_GAME_NO_HOUSE_WEAR=1: the old look exactly (shader and geometry).
static func enabled() -> bool:
	return OS.get_environment("TRAIN_GAME_NO_HOUSE_WEAR")!="1"

## The value scenery_architecture.gdshader's house_wear takes.
static func strength() -> float:
	if not enabled():return 0.0
	# TRAIN_GAME_HOUSE_WEAR=<0..1> scales it, for comparisons.
	var scale:=OS.get_environment("TRAIN_GAME_HOUSE_WEAR")
	if scale=="debug":return 2.0 # flat colours by material, to see what the wear covers
	return clampf(float(scale),0.0,1.0) if scale.is_valid_float() else 1.0

## Which building the shader's seed comes from (61 kinds keep UV.x small and exact).
static func building_slot(seed_value: int) -> int:
	return posmod(seed_value,61)+1

## One wall of a mapped extrusion. With the wear on, it carries category 11 and its
## facade coordinates in UV (x: 256 per building plus the window-column coordinate,
## whole numbers on the column lines; y: height above the floor).
static func wall(batch,a: Vector3,b: Vector3,height: float,normal: Vector3,color: Color,seed_value: int) -> void:
	if not enabled():
		batch.quad("architecture",a,b,b+Vector3.UP*height,a+Vector3.UP*height,normal,color)
		return
	var span:=Vector2(a.x,a.z).distance_to(Vector2(b.x,b.z))
	var columns:=float(maxi(1,floori(span/3.0)))
	var u0:=256.0*building_slot(seed_value)
	var c:=Color(color.r,color.g,color.b,CATEGORY)
	batch.quad("architecture",a,b,b+Vector3.UP*height,a+Vector3.UP*height,normal,c,
		[Vector2(u0,0),Vector2(u0+columns,0),Vector2(u0+columns,height),Vector2(u0,height)])

## The window column of the wall that faces the road (or the first wall) that holds
## the front door instead of a ground-floor window.
static func door_here(seed_value: int,face: int,floor_index: int,column: int,columns: int,normal: Vector3,front: Vector2) -> bool:
	if not enabled() or floor_index!=0:return false
	if not facing_front(face,normal,front):return false
	return column==posmod(seed_value/5,columns)

static func facing_front(face: int,normal: Vector3,front: Vector2) -> bool:
	if front.length()<.5:return face==0
	return Vector2(normal.x,normal.z).dot(front.normalized())>.70

## A door (or a shop's rolling shutter) where a ground-floor window stood: the leaf,
## its frame, a concrete step and a sunshade. p is that window's centre, 1.65 m up.
static func door(batch,p: Vector3,along: Vector3,normal: Vector3,seed_value: int,cell_width: float,front: Vector2) -> void:
	var floor_y:=p.y-1.65
	var shop:=posmod(seed_value,4)==0 and front.length()>.5 and front.length()<19.0
	var half:=minf(1.2 if shop else .5,cell_width*.42)
	var tall:=2.35 if shop else 2.1
	var base:=Vector3(p.x,floor_y,p.z)+normal*.03
	var r:=along*half
	var leaf:=Color(.28,.16,.085,WOOD)
	if shop:leaf=[Color(.30,.38,.44,METAL),Color(.24,.36,.30,METAL),Color(.46,.44,.40,METAL)][posmod(seed_value/4,3)]
	elif posmod(seed_value,3)==0:leaf=Color(.32,.24,.14,WOOD)
	batch.quad("architecture",base-r,base+r,base+r+Vector3.UP*tall,base-r+Vector3.UP*tall,normal,leaf)
	var frame:=Color(.22,.20,.17,0)
	batch.beam("architecture_detail",base-r,base-r+Vector3.UP*tall,.08,frame)
	batch.beam("architecture_detail",base+r,base+r+Vector3.UP*tall,.08,frame)
	batch.beam("architecture_detail",base-r+Vector3.UP*tall,base+r+Vector3.UP*tall,.09,frame)
	if shop:
		# The rolled shutter's drum box over the opening.
		batch.box("architecture_detail",base+Vector3.UP*(tall+.13)+normal*.10,Vector3(half*2+.1,.24,.22),Color(.34,.36,.36,METAL),Basis.looking_at(-normal))
	var step_c:=Color(.46,.45,.41,PLAIN)
	batch.box("architecture_detail",base+normal*.36+Vector3.UP*.08,Vector3(half*2+.5,.16,.70),step_c,Basis.looking_at(-normal))
	batch.box("architecture_detail",base+Vector3.UP*(tall+.32)+normal*.36,Vector3(half*2+.6,.09,.75),Color(.52,.52,.47,PLAIN),Basis.looking_at(-normal))

## A balcony in front of an upper-floor window: slab and a solid parapet painted
## like the trim, on about a third of the road-facing walls.
static func balcony_here(seed_value: int,face: int,floor_index: int,column: int,columns: int,normal: Vector3,front: Vector2) -> bool:
	if not enabled() or floor_index<1 or floor_index>4:return false
	if posmod(seed_value/7,3)!=0 or not facing_front(face,normal,front):return false
	return columns<=2 or posmod(column+seed_value,2)==0

static func balcony(batch,p: Vector3,along: Vector3,normal: Vector3,cell_width: float,color: Color) -> void:
	var floor_y:=p.y-1.65
	var width:=minf(cell_width*.92,3.4)
	var basis:=Basis.looking_at(-normal)
	var paint:=Color(color.r*1.08,color.g*1.08,color.b*1.08,PLAIN)
	# At most BALCONY_DEPTH out from the wall: inside the 1 m the chunk keeps clear of roads.
	var d:=BALCONY_DEPTH
	batch.box("architecture",Vector3(p.x,floor_y-.06,p.z)+normal*d*.5,Vector3(width,.14,d),Color(.50,.50,.46,PLAIN),basis)
	batch.box("architecture",Vector3(p.x,floor_y+.47,p.z)+normal*(d-.05),Vector3(width,.92,.10),paint,basis)
	for s in [-1.0,1.0]:
		batch.box("architecture",Vector3(p.x,floor_y+.47,p.z)+normal*d*.5+along*(width*.5-.05)*s,Vector3(.10,.92,d-.02),paint,basis)

## On a flat roof: a black plastic water tank on a short stand, and on taller
## buildings a stair-head room, both kept inside the footprint.
static func roof_top(batch,ring: PackedVector2Array,centre: Vector2,top_y: float,levels: int,seed_value: int) -> void:
	if not enabled():
		if seed_value%2==0:batch.box("architecture",Vector3(centre.x,top_y+.65,centre.y),Vector3(1.2,1.3,1.2),Color(.045,.055,.05,0))
		return
	var stair:=Vector2.INF
	if levels>=2 and posmod(seed_value/3,5)<3:
		for share in [.42,.30]:
			var at: Vector2=centre+(ring[posmod(seed_value,ring.size())]-centre)*float(share)
			if _inside(ring,at,1.5):stair=at;break
	if stair!=Vector2.INF:
		batch.box("architecture",Vector3(stair.x,top_y+1.15,stair.y),Vector3(2.6,2.3,2.6),Color(.62,.61,.56,PLAIN))
		batch.box("architecture",Vector3(stair.x,top_y+2.36,stair.y),Vector3(3.0,.12,3.0),Color(.50,.50,.46,PLAIN))
	if seed_value%2==0 or stair!=Vector2.INF:
		var tank:=centre if stair==Vector2.INF else stair
		var lift:=2.42 if stair!=Vector2.INF else .0
		if stair==Vector2.INF:
			batch.box("architecture",Vector3(tank.x,top_y+.25,tank.y),Vector3(1.3,.5,1.3),Color(.50,.50,.46,PLAIN))
			lift=.5
		var Tamil:=preload("res://game/tamil_towns.gd")
		Tamil.cylinder(batch,"architecture",Vector3(tank.x,top_y+lift,tank.y),.58,1.15,Color(.05,.055,.05,0),8,true)
		batch.box("architecture",Vector3(tank.x,top_y+lift+1.2,tank.y),Vector3(.42,.1,.42),Color(.06,.06,.06,0))
	# A satellite-TV dish on most roofs, near a corner, looking up to the south-east.
	if posmod(seed_value/11,4)!=0:
		var corner: Vector2=centre+(ring[posmod(seed_value+2,ring.size())]-centre)*.72
		if _inside(ring,corner,.5) and (stair==Vector2.INF or corner.distance_to(stair)>2.2):
			dish(batch,Vector3(corner.x,top_y,corner.y))

## A DTH dish (0.6 m) on a short pole: the satellites stand high in the south-east
## sky from Kerala (azimuth about 145 degrees, elevation about 72).
const DISH_FACING := Vector3(.177,.951,.253)
static func dish(batch,foot: Vector3) -> void:
	var c:=foot+Vector3.UP*1.05
	var n:=DISH_FACING
	var u:=n.cross(Vector3.UP).normalized();var v:=n.cross(u)
	var white:=Color(.80,.80,.76,METAL)
	var rim:=[]
	for i in 8:rim.append(c+(u*cos(TAU*i/8.0)+v*sin(TAU*i/8.0))*.30)
	var hollow:=c-n*.06
	for i in 8:
		batch.triangle("architecture",hollow,rim[i],rim[(i+1)%8],n,white)
		batch.triangle("architecture",hollow,rim[(i+1)%8],rim[i],-n,Color(.55,.55,.52,METAL))
	var pole:=Color(.20,.20,.19,0)
	batch.beam("architecture_detail",foot,c-n*.08,.04,pole)
	batch.beam("architecture_detail",c-v*.28,c+n*.38,.018,pole)
	batch.box("architecture_detail",c+n*.40,Vector3(.07,.07,.10),Color(.30,.30,.28,0))

## The textured kit buildings (tf3_BLD_*): their walls, roofs, tin and timber take
## house_wear_standard.gdshader, which draws the source material as it was plus the
## wear. One material per source (the houses share theirs), made under a lock; any
## other material, or the wear switched off, is returned unchanged.
const STANDARD_KINDS := {"plaster":1,"lime_cream":1,"concrete":1,"laterite":1,"oxide_red":1,
	"roof_clay":2,"roof_dark":2,"roof_light":2,"metal_aged":3,"wood_faded":9,"wood_dark":9}
static var _standard:={}
static var _standard_lock:=Mutex.new()
static func standard(source: Material,asset_kind: String) -> Material:
	if not enabled() or not asset_kind.begins_with("tf3_BLD_") or not source is StandardMaterial3D:return source
	var base: StandardMaterial3D=source
	if base.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED:return source
	var name:=base.resource_name.trim_prefix("TF3_BLD_MAT_")
	var category:=0
	for key: String in STANDARD_KINDS:
		if name.begins_with(key):category=STANDARD_KINDS[key];break
	if category==0:return source
	var key:="%s|%s|%s" % [base.resource_name,base.albedo_texture.resource_path if base.albedo_texture!=null else "",base.albedo_color]
	# Looked up and kept under the lock; the material is made outside it (a script
	# error inside a held lock would hang every builder, docs/thread-audit.md).
	_standard_lock.lock()
	var made: ShaderMaterial=_standard.get(key)
	_standard_lock.unlock()
	if made!=null:return made
	made=ShaderMaterial.new();made.shader=preload("res://game/shaders/house_wear_standard.gdshader")
	made.resource_name=base.resource_name
	made.set_shader_parameter("albedo_colour",base.albedo_color)
	if base.albedo_texture!=null:
		made.set_shader_parameter("albedo_texture",base.albedo_texture);made.set_shader_parameter("has_albedo_texture",true)
	if base.normal_enabled and base.normal_texture!=null:
		made.set_shader_parameter("normal_texture",base.normal_texture);made.set_shader_parameter("has_normal_texture",true)
		made.set_shader_parameter("normal_scale",base.normal_scale)
	if base.roughness_texture!=null:
		made.set_shader_parameter("orm_texture",base.roughness_texture);made.set_shader_parameter("has_orm_texture",true)
	made.set_shader_parameter("roughness_value",base.roughness)
	made.set_shader_parameter("metallic_value",base.metallic)
	made.set_shader_parameter("specular_value",base.metallic_specular)
	made.set_shader_parameter("uv_scale",base.uv1_scale)
	made.set_shader_parameter("uv_offset",base.uv1_offset)
	made.set_shader_parameter("wear_category",category)
	made.set_shader_parameter("house_wear",strength())
	_standard_lock.lock()
	if _standard.has(key):made=_standard[key]
	else:_standard[key]=made
	_standard_lock.unlock()
	return made

static func _inside(ring: PackedVector2Array,p: Vector2,half: float) -> bool:
	for corner in [Vector2(-half,-half),Vector2(half,-half),Vector2(half,half),Vector2(-half,half)]:
		if not Geometry2D.is_point_in_polygon(p+corner,ring):return false
	return true
