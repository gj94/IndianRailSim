extends RefCounted
## Shared static head/ladder batches plus three small directional optical sources.
## Indian Railways colour-light head: a black backplate with a white border on the
## face the driver sees, a plain dark back, hooded lenses and a grey rear ladder.
static var shell: ArrayMesh
static var metal: ArrayMesh
static var dark: StandardMaterial3D
static var trim: StandardMaterial3D
static var lenses: Array[ShaderMaterial]=[]
static var unlit: ShaderMaterial
const LENS := .26                       # lens quad across (shader base_size)
const COLOURS := [Color("24ff72"),Color("ffb921"),Color("ff2615")]
## Night level of each lens (green, yellow, red): the brightest each shows under
## AgX and still reads as its own colour (game/signal_lens.gdshader).
const NIGHT_LEVELS := [1.05,1.1,.8]
const BLACK := Color("121516")          # housing, hoods and the backplate face
const BORDER := Color("e9e8e2")         # white border round the face
const BACK := Color("2b2f30")           # the plain painted back of the plate

static func material(colour: Color, metallic: float=0.0) -> StandardMaterial3D:
	var m:=StandardMaterial3D.new();m.albedo_color=colour;m.roughness=.68;m.metallic=metallic;return preload("res://game/weather_soak.gd").add(m,.3)
## A primitive into a batch with one vertex colour (BoxMesh etc. carry none of their own).
static func shape(batch: SurfaceTool, mesh: PrimitiveMesh, xf: Transform3D, colour: Color) -> void:
	_add(batch,preload("res://game/primitive_arrays.gd").of(mesh),xf,colour)
static func _add(batch: SurfaceTool, arrays: Dictionary, xf: Transform3D, colour: Color) -> void:
	var verts: PackedVector3Array=arrays.vertices
	var normals: PackedVector3Array=arrays.normals
	var indices: PackedInt32Array=arrays.indices
	for i in indices:
		batch.set_color(colour);batch.set_normal((xf.basis*normals[i]).normalized());batch.add_vertex(xf*verts[i])
static func box(batch: SurfaceTool, size: Vector3, pos: Vector3, colour: Color=BLACK) -> void:
	_add(batch,preload("res://game/primitive_arrays.gd").box(size),Transform3D(Basis.IDENTITY,pos),colour)
static func cylinder(batch: SurfaceTool, radius: float, height: float, pos: Vector3, basis: Basis=Basis.IDENTITY, colour: Color=BLACK) -> void:
	var c:=CylinderMesh.new();c.top_radius=radius;c.bottom_radius=radius
	c.height=height;c.radial_segments=16;c.rings=1
	shape(batch,c,Transform3D(basis,pos),colour)
## A curved hood: `segments` overlapping tiles around `centre` from `from` to `to`
## radians (0 = the right, PI/2 = the top), `depth` metres towards the train.
static func hood(batch: SurfaceTool, centre: Vector3, radius: float, thick: float, depth: float, from: float, to: float, segments: int) -> void:
	var step:=(to-from)/segments
	for k in segments:
		var angle:=from+step*(k+.5)
		var tile:=BoxMesh.new();tile.size=Vector3(radius*absf(step)*1.25,thick,depth)
		var at:=centre+Vector3(cos(angle)*radius,sin(angle)*radius,-depth*.5)
		shape(batch,tile,Transform3D(Basis(Vector3.BACK,angle-PI*.5),at),BLACK)
## Backplate with rounded corners (radius r), as a core and two stepped bands at the
## top and bottom: no curved geometry is needed at the size a plate is seen.
static func plate(batch: SurfaceTool, w: float, h: float, z: float, depth: float, colour: Color) -> void:
	var r:=.09
	box(batch,Vector3(w,h-2*r,depth),Vector3(0,5.6,z),colour)
	for sign in [1.0,-1.0]:
		box(batch,Vector3(w-.06*r,r*.5,depth),Vector3(0,5.6+sign*(h*.5-r*.75),z),colour)
		box(batch,Vector3(w-.68*r,r*.5,depth),Vector3(0,5.6+sign*(h*.5-r*.25),z),colour)
static func prepare() -> void:
	if shell!=null:return
	dark=material(Color.WHITE);dark.vertex_color_use_as_albedo=true;dark.vertex_color_is_srgb=true
	trim=material(Color("797e7b"),.45)
	var a:=SurfaceTool.new();a.begin(Mesh.PRIMITIVE_TRIANGLES)
	var b:=SurfaceTool.new();b.begin(Mesh.PRIMITIVE_TRIANGLES)
	box(a,Vector3(.66,1.8,.29),Vector3(0,5.6,.02))
	# Face (black), white border behind it showing as a ~55 mm band, and the plain back.
	plate(a,.90,2.02,.150,.02,BLACK)
	plate(a,1.01,2.13,.170,.02,BORDER)
	plate(a,1.005,2.125,.190,.02,BACK)
	for k in 3:
		var y:=6.1-k*.5
		# Dark bezel ring, lens housing and a smooth hood: a continuous shell over the
		# top and down the sides, open below so the lens is seen on approach.
		cylinder(a,.162,.04,Vector3(0,y,-.15),Basis(Vector3.RIGHT,PI*.5),Color("1c2021"))
		cylinder(a,.140,.05,Vector3(0,y,-.18),Basis(Vector3.RIGHT,PI*.5))
		hood(a,Vector3(0,y,-.16),.185,.022,.22,-PI*.12,PI*1.12,28)
	# Rear access ladder, standoff brackets and a compact service platform.
	var steel:=Color.WHITE
	for x in [-.23,.23]:box(b,Vector3(.035,5.5,.035),Vector3(x,2.95,.55),steel)
	for rung in 17:box(b,Vector3(.49,.025,.03),Vector3(0,.35+rung*.31,.55),steel)
	for y in [1.1,3.1,4.9]:box(b,Vector3(.055,.055,.5),Vector3(0,y,.28),steel)
	box(b,Vector3(.65,.05,.48),Vector3(0,4.47,.46),steel)
	a.index();b.index()
	shell=a.commit();metal=b.commit()
	unlit=ShaderMaterial.new();unlit.shader=preload("res://game/signal_lens.gdshader")
	unlit.set_shader_parameter("lit",false);unlit.set_shader_parameter("base_size",LENS)
	for k in COLOURS.size():
		var m:=ShaderMaterial.new();m.shader=unlit.shader
		m.set_shader_parameter("light_color",COLOURS[k]);m.set_shader_parameter("lit",true)
		m.set_shader_parameter("night_level",NIGHT_LEVELS[k]);m.set_shader_parameter("night_white",0.0)
		m.set_shader_parameter("base_size",LENS);lenses.append(m)
		# Its glow, blended, after the solid disc (game/signal_lens_halo.gdshader).
		var glow:=ShaderMaterial.new();glow.shader=preload("res://game/signal_lens_halo.gdshader")
		for key in ["light_color","lit","night_level","night_white","base_size"]:glow.set_shader_parameter(key,m.get_shader_parameter(key))
		m.next_pass=glow

## `lift`: the head (and its ladder) this much higher: a tall post's or a hung head's
## (game/signal_post_place.gd placements, game/signal_mount.gd). `ladder`: false for a head
## hung from a gantry or bracket, reached from the structure's walkway.
static func build(parent: Node3D, lift: float=0.0, ladder: bool=true) -> Array:
	prepare()
	for entry in ([[shell,dark],[metal,trim]] if ladder else [[shell,dark]]):
		var body:=MeshInstance3D.new();body.mesh=entry[0];body.material_override=entry[1];body.position.y=lift;parent.add_child(body)
	var lamps:=[]
	for i in 3:
		# The central illuminated disc is approximately 125 mm across close up.
		var lamp:=MeshInstance3D.new();var quad:=QuadMesh.new();quad.size=Vector2(LENS,LENS)
		lamp.mesh=quad;lamp.rotation.y=PI;lamp.position=Vector3(0,6.1-i*.5+lift,-.218)
		lamp.custom_aabb=AABB(Vector3(-14,-14,-.1),Vector3(28,28,.2))
		lamp.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		lamp.material_override=unlit;parent.add_child(lamp);lamps.append(lamp)
	return lamps

## What signal `sid` shows a driver: RailWorld.Aspect, or -1 when it has gone out (to the railway
## it is at danger then; docs/disruptions/signals.md).
static func shown(world, sid: String) -> int:
	if world.disruptions!=null and preload("res://disruptions/signal_working.gd").look(world,sid)=="dark":return -1
	return world.aspect(sid)

## `aspect`: RailWorld.Aspect; -1: no light at all (a signal that has gone out).
static func apply(lamps: Array, aspect: int) -> void:
	if lamps[0].get_meta("aspect",-2)==aspect:return # (-2: never set yet)
	lamps[0].set_meta("aspect",aspect)
	var lit:=2-clampi(aspect,0,2) if aspect>=0 else -1
	for i in 3:lamps[i].material_override=lenses[i] if i==lit else unlit
