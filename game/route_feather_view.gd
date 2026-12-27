extends RefCounted
## Junction route indicators ("feathers") above a signal head: display only.
## Each arm is a thick black bar with five white lamps flush in it, rising from a
## block on the head's top, from its centre line at 45 deg (position 1), horizontal (2) or 135 deg (3) from
## vertical, towards the driver's left or right as the approaching train sees it.
## The signal node faces the train with local -Z, so the driver's left is local +X
## (world_view.gd builds the node with Basis.looking_at(-fwd)).
## Which arms exist and which is lit come from sim/route_feathers.gd; nothing here
## moves points, sets routes or changes aspects.
const Feathers := preload("res://sim/route_feathers.gd")
const ORIGIN := Vector3(0,6.86,-.1)  # top centre of the panel's root, on the head (its top is 6.5)
const FIRST := .2
const PITCH := .165
const LAMPS := 5
const RADIUS := .058
const BAR_WIDTH := .32           # each arm is a thick black bar the lamps sit flush in
const BAR_DEPTH := .16
const ROOT := Vector3(.5,.36,.2)  # the block the arms rise from, sitting on the head
const GLOW := .2               # lens quad across, at rest
static var _lamp_meshes := {}
static var _backing_meshes := {}
static var lit_material: ShaderMaterial
static var unlit_material: StandardMaterial3D
static var _dark: StandardMaterial3D
static var _trim: StandardMaterial3D

static func direction(side: String, position: int) -> Vector3:
	var angle:=deg_to_rad(45.0*clampi(position,1,3))
	return Vector3((1.0 if side=="left" else -1.0)*sin(angle),cos(angle),0)

## Lamp centres in the signal node's frame, nearest the head first.
static func lamp_positions(side: String, position: int) -> Array:
	var out:=[]
	var d:=direction(side,position)
	for k in LAMPS:out.append(ORIGIN+d*(FIRST+k*PITCH))
	return out

static func _prepare() -> void:
	if lit_material!=null:return
	# Lit lamps use the signal lens (game/signal_lens.gdshader): held to a few pixels
	# far off, so a lit arm still reads as a white bar where the aspect is readable.
	lit_material=ShaderMaterial.new();lit_material.shader=preload("res://game/signal_lens.gdshader")
	lit_material.set_shader_parameter("light_color",Color(1,.96,.86));lit_material.set_shader_parameter("lit",true)
	lit_material.set_shader_parameter("base_size",GLOW);lit_material.set_shader_parameter("min_pixels",3.5)
	var glow:=ShaderMaterial.new();glow.shader=preload("res://game/signal_lens_halo.gdshader")
	for key in ["light_color","lit","base_size","min_pixels"]:glow.set_shader_parameter(key,lit_material.get_shader_parameter(key))
	lit_material.next_pass=glow
	unlit_material=StandardMaterial3D.new()
	unlit_material.albedo_color=Color("3d4345");unlit_material.roughness=.55
	_dark=StandardMaterial3D.new();_dark.albedo_color=Color("15191a");_dark.roughness=.62
	_trim=StandardMaterial3D.new();_trim.albedo_color=Color("2c3133");_trim.roughness=.4;_trim.metallic=.4

## Every arm's meshes, made behind the loading screen: made for the first signal with arms in
## play, each lamp's disc was read back from the renderer on the main thread.
static func warm() -> void:
	_prepare()
	for side: String in ["left","right"]:
		for position in range(1,4):_backing_mesh(side,position);_bezel_mesh(side,position);_lamp_mesh(side,position)

static func _key(side: String, position: int) -> String:
	return "%s%d" % [side,position]

static func _lamp_mesh(side: String, position: int) -> ArrayMesh:
	var key:=_key(side,position)
	if not _lamp_meshes.has(key):
		var batch:=SurfaceTool.new();batch.begin(Mesh.PRIMITIVE_TRIANGLES)
		for at in lamp_positions(side,position):
			var disc:=CylinderMesh.new();disc.top_radius=RADIUS;disc.bottom_radius=RADIUS
			disc.height=.02;disc.radial_segments=20;disc.rings=1
			batch.append_from(disc,0,Transform3D(Basis(Vector3.RIGHT,PI*.5),at+Vector3(0,0,-.02)))
		_lamp_meshes[key]=batch.commit()
	return _lamp_meshes[key]

## The arm's body: a thick black bar from the panel's root, square-ended, with a
## bezel ring round each lamp, as on a real junction indicator.
static func _backing_mesh(side: String, position: int) -> ArrayMesh:
	var key:=_key(side,position)
	if not _backing_meshes.has(key):
		var d:=direction(side,position)
		var start:=-.1;var end:=FIRST+(LAMPS-1)*PITCH+.17
		var bar:=BoxMesh.new();bar.size=Vector3(BAR_WIDTH,end-start,BAR_DEPTH)
		var basis:=Basis(Vector3.BACK,-atan2(d.x,d.y))
		var batch:=SurfaceTool.new();batch.begin(Mesh.PRIMITIVE_TRIANGLES)
		batch.append_from(bar,0,Transform3D(basis,ORIGIN+d*(start+end)*.5+Vector3(0,0,BAR_DEPTH*.5)))
		_backing_meshes[key]=batch.commit()
	return _backing_meshes[key]

static var _bezel_meshes := {}
static func _bezel_mesh(side: String, position: int) -> ArrayMesh:
	var key:=_key(side,position)
	if not _bezel_meshes.has(key):
		var batch:=SurfaceTool.new();batch.begin(Mesh.PRIMITIVE_TRIANGLES)
		for at: Vector3 in lamp_positions(side,position):
			var ring:=CylinderMesh.new();ring.top_radius=RADIUS+.014;ring.bottom_radius=RADIUS+.014
			ring.height=.016;ring.radial_segments=20;ring.rings=1
			batch.append_from(ring,0,Transform3D(Basis(Vector3.RIGHT,PI*.5),at+Vector3(0,0,-.008)))
		_bezel_meshes[key]=batch.commit()
	return _bezel_meshes[key]

## Builds the arms under `parent` (the signal node). Returns {"left1": Node3D, ...}: each
## arm's lit lenses, shown only while that arm is lit; empty when the signal has no arms.
static func build(parent: Node3D, arms: Array) -> Dictionary:
	var made:={}
	if arms.is_empty():return made
	_prepare()
	# The panel's root: a block on the head's top that the arms rise from.
	var root:=MeshInstance3D.new();var box:=BoxMesh.new();box.size=ROOT
	root.mesh=box;root.position=Vector3(0,ORIGIN.y-ROOT.y*.5,ORIGIN.z+ROOT.z*.5);root.material_override=_dark
	parent.add_child(root)
	for arm: Dictionary in arms:
		var side: String=arm.side;var position: int=int(arm.position)
		var key:=_key(side,position)
		if made.has(key):continue
		var backing:=MeshInstance3D.new();backing.mesh=_backing_mesh(side,position);backing.material_override=_dark
		parent.add_child(backing)
		var bezels:=MeshInstance3D.new();bezels.mesh=_bezel_mesh(side,position);bezels.material_override=_trim
		parent.add_child(bezels)
		var lamps:=MeshInstance3D.new();lamps.mesh=_lamp_mesh(side,position);lamps.material_override=unlit_material
		lamps.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(lamps)
		var glow:=Node3D.new();glow.visible=false;parent.add_child(glow)
		for at: Vector3 in lamp_positions(side,position):
			var lens:=MeshInstance3D.new();var quad:=QuadMesh.new();quad.size=Vector2(GLOW,GLOW)
			lens.mesh=quad;lens.rotation.y=PI;lens.position=at+Vector3(0,0,-.045)
			lens.custom_aabb=AABB(Vector3(-8,-8,-.1),Vector3(16,16,.2))
			lens.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			lens.material_override=lit_material;glow.add_child(lens)
		made[key]=glow
	return made

## Lights the arm named by `lit` (sim/route_feathers.gd lit(): {} or {side, position, ...})
## and darkens the others. Cheap when nothing changed.
static func apply(arms: Dictionary, lit: Dictionary) -> void:
	if arms.is_empty():return
	var want:=_key(lit.side,int(lit.position)) if not lit.is_empty() else ""
	for key: String in arms:
		var glow: Node3D=arms[key]
		if glow.visible!=(key==want):glow.visible=key==want

## Per-frame entry: re-reads the lit feather only when the signal's aspect or
## destination changed (the feather table is cached only on geographic maps).
static func refresh(arms: Dictionary, world, sid: String) -> void:
	if arms.is_empty():return
	var sig: Dictionary=world.signals[sid]
	var state:="%d|%s|%d" % [world.aspect(sid),str(sig.destination),sig.route.size()]
	var first: Node3D=arms.values()[0]
	if first.get_meta("feather_state","")==state:return
	first.set_meta("feather_state",state)
	apply(arms,Feathers.lit(world,sid))
