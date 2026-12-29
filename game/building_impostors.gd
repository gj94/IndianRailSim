extends RefCounted
## Native-material, six-palette atlases for the existing architectural kit.
const ROOT:="res://assets/models/scenery/impostors/"
const Cells:=preload("res://game/spatial_batches.gd")
const NEAR:=220.0
static var catalog:={}
static var hulls:={}
## Dwellings and shops take the Kerala house palette; sheds stay plain.
const PLAIN:=["warehouse","workshop"]
static func prepare(library) -> void:
	catalog=JSON.parse_string(FileAccess.get_file_as_string(ROOT+"buildings_catalog.json"))
	var house: ShaderMaterial=library.material("architecture").duplicate()
	house.set_shader_parameter("house_palette",true)
	library.finishes["house_architecture"]=house
	# Tamil lettering on Tamil Nadu's shop boards and wall adverts (game/tamil_towns.gd).
	# Kept with the finishes so the night code lights it with the windows.
	if ResourceLoader.exists("res://assets/textures/tamil_signs.png"):
		var signs:=ShaderMaterial.new();signs.shader=load("res://game/shaders/tamil_sign.gdshader")
		signs.set_shader_parameter("letters",load("res://assets/textures/tamil_signs.png"))
		library.finishes["tn_sign"]=signs
	for kind in catalog:
		var data: Dictionary=catalog[kind]
		var quad:=QuadMesh.new();quad.size=Vector2.ONE*float(data.width)
		quad.center_offset=Vector3(0,data.centre[1],0)
		var material:=ShaderMaterial.new();material.shader=load("res://game/shaders/scenery_impostor.gdshader");material.render_priority=-2 # (before the mist: docs/ground-mist.md)
		material.set_shader_parameter("centre_y",0.0);material.set_shader_parameter("palettes",6.0)
		material.set_shader_parameter("building_wear",preload("res://game/house_wear.gd").strength())
		material.set_shader_parameter("colour_atlas",load(ROOT+kind+"_albedo.png"))
		material.set_shader_parameter("normal_atlas",load(ROOT+kind+"_normal.png"))
		if ResourceLoader.exists(ROOT+kind+"_windows.png"):
			material.set_shader_parameter("window_mask",load(ROOT+kind+"_windows.png"))
			material.set_shader_parameter("has_window_mask",true)
		quad.material=material;library.impostors[kind]=quad
		var hull:=BoxMesh.new();hull.size=Vector3(data.size[0],data.size[1],data.size[2])
		hulls[kind]=hull

static func flush(library,kind: String) -> void:
	var data: Dictionary=catalog[kind]
	var offset:=Transform3D(Basis.IDENTITY,Vector3(data.centre[0],0,data.centre[2]))
	var shadow_offset:=offset;shadow_offset.origin.y=data.centre[1]
	var parts: Array=library.asset(kind).duplicate()
	parts.append({mesh=library.impostors[kind],transform=offset,impostor=true})
	parts.append({mesh=hulls[kind],transform=shadow_offset})
	for group in preload("res://game/scenery_lod.gd").groups(library.placements[kind],parts):
		for part in library.asset(kind):
			var node:=_batch(library,kind,group,part.mesh,part.transform,0,NEAR,0)
			if not kind in PLAIN and library.finishes.has("house_architecture") and _single_architecture(part.mesh):
				node.material_override=library.finishes.house_architecture
		_batch(library,kind,group,library.impostors[kind],offset,NEAR,1800,1)
		_batch(library,kind,group,hulls[kind],shadow_offset,NEAR,700,2)

static func _single_architecture(mesh: Mesh) -> bool:
	for surface in mesh.get_surface_count():
		var material:=mesh.surface_get_material(surface)
		if not (material is ShaderMaterial and material.shader!=null and material.shader.resource_path.ends_with("scenery_architecture.gdshader")):return false
	return mesh.get_surface_count()>0

static func _batch(library,kind: String,group: Dictionary,mesh: Mesh,offset: Transform3D,start: float,finish: float,role: int) -> MultiMeshInstance3D:
	var node:=preload("res://game/scenery_lod.gd").instance(group,{mesh=mesh,transform=offset,impostor=role==1})
	node.name="HouseLOD_"+str(role)+"_"+kind
	node.set_meta("house_lod_role",role);node.set_meta("scenery_kind",kind)
	var Lod:=preload("res://game/scenery_lod.gd")
	if role==1:Lod.billboard(node,group,start,finish,kind,true)
	else:Lod.joined(node,start,finish,role==2) # (the model gives way to the hull's shadow: no gap between them)
	if role==1:
		node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.set_meta("impostor",true)
	elif role==2:node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	library.view.root.add_child(node)
	return node

static func set_reference(root: Node,enabled: bool) -> void:
	for node in root.find_children("HouseLOD_*","MultiMeshInstance3D",true,false):
		var role: int=node.get_meta("house_lod_role")
		if role==0:node.visibility_range_end=1800.0 if enabled else NEAR+.5
		else:node.visible=not enabled
