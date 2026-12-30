extends RefCounted
## Open only the platform-side passenger doors. Closed source geometry is retained.
## Interior VB saloon doors are replaced by separate sliding leaves the walker opens.
## The outside doors move as in game/coach_side_doors.gd: the model's own leaves
## where it has them (ICF, LHB, Vande Bharat), else a leaf cut out of the body.
const Doors := preload("res://game/passage_doors.gd")
const Side := preload("res://game/coach_side_doors.gd")
static var _shaders:={}
static var _variants:={}
static var _origin:={}       # variant shader -> the source it was made from
static var _leaf_shaders:={}
static var _materials:={}
static var _doors:={}
static var _hidden: ShaderMaterial
const BODY := preload("res://game/shaders/door_cut_body.gdshader")
const BODY_ALPHA := preload("res://game/shaders/door_cut_body_alpha.gdshader")
var meshes: Array[MeshInstance3D]=[]
## [{node, side, index, kind, end, toward, travel, rest, amount, clones}] one per opening door.
var leaves:=[]
var model_key:=""
var last:=Vector2(INF,INF)
var positions:=[]
var passage_doors:=[]   # [{node, door}] VB saloon sliding glass leaves
static var _glass: StandardMaterial3D
static var _frame: StandardMaterial3D
static var _frit: StandardMaterial3D

## The source shader with the passenger cut-outs (door openings, gangway
## passages) added: one per distinct source shader, compiled once.
static func variant(source: Shader) -> Shader:
	if _variants.has(source):return source
	if _shaders.has(source):return _shaders[source]
	var shader:=Shader.new()
	var code: String=source.code
	code=code.replace("void vertex() {","uniform vec4 passage_low[8];\nuniform vec4 passage_high[8];\nuniform int passage_count=0;\ninstance uniform vec2 passage_connected;\nvoid vertex() {")
	code=code.replace("void vertex() {","uniform mat4 passenger_from_mesh;\nuniform vec2 passenger_vertical;\nuniform float passenger_door_half=0.4;\ninstance uniform vec4 passenger_openings;\nvarying vec3 passenger_local;\nvoid vertex() {\n passenger_local=(passenger_from_mesh*vec4(VERTEX,1.0)).xyz;")
	code=code.replace("void fragment() {","void fragment() {\n if (passenger_openings.y>0.001 && passenger_local.x*passenger_openings.x>%.2f && passenger_local.y>passenger_vertical.x && passenger_local.y<passenger_vertical.y && min(abs(passenger_local.z-passenger_openings.z),abs(passenger_local.z-passenger_openings.w))<passenger_door_half) { discard; }" % Side.SIDE_SKIN)
	code=code.replace("void fragment() {","void fragment() {\n for (int i=0;i<8;i++) { if (i>=passage_count) break; float e=passage_low[i].w; bool opened=abs(e)<0.5 || (e<0.0 ? passage_connected.x>0.5 : passage_connected.y>0.5); if (opened && all(greaterThan(passenger_local,passage_low[i].xyz)) && all(lessThan(passenger_local,passage_high[i].xyz))) discard; }")
	shader.code=code;_shaders[source]=shader;_variants[shader]=true;_origin[shader]=source
	return shader

## The source shader drawing only what lies inside a box in carriage space, for a
## door leaf cut out of the body. The box is given per leaf (instance uniforms);
## a leaf that slides into the wall is also clipped to the doorway it leaves.
static func leaf_variant(source: Shader) -> Shader:
	source=_origin.get(source,source)
	if _leaf_shaders.has(source):return _leaf_shaders[source]
	var shader:=Shader.new()
	var code: String=source.code
	code=code.replace("void vertex() {","uniform mat4 passenger_from_mesh;\ninstance uniform vec4 leaf_low;\ninstance uniform vec4 leaf_high;\ninstance uniform vec4 leaf_shift;\nvarying vec3 passenger_local;\nvoid vertex() {\n passenger_local=(passenger_from_mesh*vec4(VERTEX,1.0)).xyz;")
	code=code.replace("void fragment() {","void fragment() {\n vec3 moved=passenger_local+leaf_shift.xyz;\n if (any(lessThan(passenger_local,leaf_low.xyz)) || any(greaterThan(passenger_local,leaf_high.xyz)) || any(lessThan(moved,leaf_low.xyz)) || any(greaterThan(moved,leaf_high.xyz))) { discard; }")
	shader.code=code;_leaf_shaders[source]=shader
	return shader

static func _relative(model: Node3D, node: Node3D) -> Transform3D:
	var t:=Transform3D.IDENTITY;var at: Node=node
	while at!=model and at is Node3D:
		t=(at as Node3D).transform*t;at=at.get_parent()
	return t

## The model's own door leaves: [{node (the hinge or slide node), mesh, box (carriage space), kind}].
static func authored_leaves(model: Node3D) -> Array:
	var found:=[]
	for mesh: MeshInstance3D in model.find_children("Visual_DOOR_*","MeshInstance3D",true,false):
		var name:=str(mesh.name)
		var kind:="slide" if name.ends_with("_SLIDE") else ("swing" if name.ends_with("_PIVOT") else "")
		if kind.is_empty() or not mesh.get_parent() is Node3D:continue
		found.append({node=mesh.get_parent(),mesh=mesh,box=_relative(model,mesh)*mesh.get_aabb(),kind=kind})
	return found

func _init(model: Node3D, key: String, spec: Dictionary, connected: Array=[]) -> void:
	model_key=key
	if spec.passengers.is_empty():return
	if _doors.is_empty():_doors=JSON.parse_string(FileAccess.get_file_as_string("res://data/interiors/exterior_doors.json"))
	var floor: float=spec.passengers[0].position[1]-.08
	var passage: Dictionary=preload("res://game/gangway_connection.gd").load_profiles()[key]
	var passage_low:=PackedVector4Array();var passage_high:=PackedVector4Array()
	# WC doors were baked as passage boxes but are never walked through: keep them drawn.
	var boxes: Array=passage.open_doors.filter(func(b):return not Doors.keep_drawn(b))
	for i in 8:
		var box: Dictionary=boxes[i] if i<boxes.size() else {}
		var lo: Array=box.get("lo",[0,0,0]);var hi: Array=box.get("hi",[0,0,0])
		var end: int=signi(lo[2]) if absf(lo[2])>passage.gangway_join-1.2 else 0
		passage_low.append(Vector4(lo[0],maxf(lo[1],passage.gangway_floor+.035),lo[2],end))
		passage_high.append(Vector4(hi[0],hi[1],hi[2],0))
	_build_passage_doors(model,key)
	positions=_doors.get(key,{}).get("doors",[]).filter(func(d):return not (key=="vb_dtc" and absf(d.point[0])>1.61))
	# Match each opening door to the model's own leaf, if it has one.
	var authored:=authored_leaves(model)
	var matched:={}
	var leaf_meshes:={}
	for a in authored:leaf_meshes[a.mesh]=true
	var way:=Side.doorway(key)
	var half: float=way[0]
	var vertical:=Vector2(way[1],way[2])
	for side in [-1,1]:
		for index in indices(side):
			var d: Dictionary=positions[index]
			var best:=0.8
			for a in authored:
				var centre: Vector3=a.box.get_center()
				if signf(centre.x)!=signf(d.point[0]):continue
				var gap:=absf(centre.z-float(d.point[1]))
				if gap<best:best=gap;matched[index]=a
			if matched.has(index):
				var box: AABB=matched[index].box
				half=box.size.z*.5+.01
				vertical=Vector2(box.position.y-.02,box.end.y+.02)
	# The doorways a leaf is cut out of: their meshes' standard materials become
	# shader materials, so the doorway can be cut from the body and drawn on the leaf.
	var baked:=[]
	for side in [-1,1]:
		for index in indices(side):
			if not matched.has(index):baked.append(_doorway_box(key,positions[index],side))
	for mesh: MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
		if str(mesh.name).begins_with("Shadow_") or leaf_meshes.has(mesh):continue
		meshes.append(mesh)
		var joined:=Vector2(1 if -1 in connected else 0,1 if 1 in connected else 0)
		mesh.set_instance_shader_parameter("passage_connected",joined)
		# Kept here too, for who copies a mesh (turned_panes.gd, train_shadow_shapes.gd): asking the renderer for it back,
		# get_instance_shader_parameter(), stops the game until the render thread has caught up.
		mesh.set_meta("passage_connected",joined)
		var place:=_relative(model,mesh)
		var cut:=baked.any(func(box):return (place*mesh.get_aabb()).intersects(box))
		for i in mesh.mesh.get_surface_count():
			var source: Material=mesh.get_active_material(i)
			if cut and source is BaseMaterial3D:
				var converted:=as_shader_material(source)
				if converted!=null:source=converted
			if not source is ShaderMaterial:continue
			var identity: String=key+"/"+str(mesh.name)+"/"+str(i)
			if not _materials.has(identity):
				var material: ShaderMaterial=preload("res://game/material_copy.gd").of(source)
				material.shader=variant(source.shader)
				material.set_shader_parameter("passenger_from_mesh",_relative(model,mesh))
				material.set_shader_parameter("passenger_vertical",vertical)
				material.set_shader_parameter("passenger_door_half",half)
				material.set_shader_parameter("passage_low",passage_low)
				material.set_shader_parameter("passage_high",passage_high)
				material.set_shader_parameter("passage_count",boxes.size())
				if material.has_meta("lit_window"):preload("res://game/fleet_surface.gd").keep_lit(material)
				_materials[identity]=material
			mesh.set_surface_override_material(i,_materials[identity])
	# Every leaf cut out of the body, trimmed from each mesh in one pass (the build did it: train_shapes.gd).
	preload("res://game/train_shapes.gd").give_doors(key,_trimmed)
	var pieces:=[]
	for side in [-1,1]:
		for index in indices(side):
			if not matched.has(index):pieces.append_array(_doorway_pieces(key,positions[index],side).map(func(p):return p[0]))
	for mesh in meshes:
		var place:=_relative(model,mesh)
		var reach:=pieces.filter(func(box):return (place*mesh.get_aabb()).intersects(box) and not _trimmed.has(key+"/"+str(mesh.name)+"/"+str(box)))
		if not reach.is_empty():_trim_all(key+"/"+str(mesh.name),mesh.mesh,place,reach)
	for side in [-1,1]:
		for index in indices(side):
			var d: Dictionary=positions[index]
			var end:=1 if float(d.point[1])>=0.0 else -1
			if not matched.has(index):
				for leaf in _baked_leaves(model,key,d,side,index,end):leaves.append(leaf)
				continue
			if matched.has(index):
				var a: Dictionary=matched[index]
				var hinge: Node3D=a.node
				var box: AABB=a.box
				var pivot:=_relative(model,hinge).origin
				hinge.set_meta("closed",hinge.transform)
				leaves.append({node=hinge,side=side,index=index,kind=Side.kind_for(key,a.kind),end=end,
					toward=1 if box.get_center().z>pivot.z else -1,travel=box.size.z+.02,rest=hinge.transform,amount=0.0,clones=[]})

## The doorway of a door drawn as part of the body, in carriage space.
static func _doorway_box(key: String, d: Dictionary, side: int) -> AABB:
	var way:=Side.doorway(key)
	var z: float=float(d.point[1])
	var x0:=Side.SIDE_SKIN if side>0 else -3.0
	return AABB(Vector3(x0,way[1],z-way[0]),Vector3(3.0-Side.SIDE_SKIN,way[2]-way[1],way[0]*2.0))

## The leaves of a doorway drawn as part of the body, in carriage space: one
## hinged leaf, or for unit cars two that part ([AABB, dir] each).
static func _doorway_pieces(key: String, d: Dictionary, side: int) -> Array:
	var door:=_doorway_box(key,d,side)
	if Side.kind_for(key,"")=="swing":return [[door,0]]
	var out:=[]
	for part in [-1,1]:
		var piece:=door
		piece.size.z*=.5
		if part>0:piece.position.z+=piece.size.z
		out.append([piece,part])
	return out

## A door drawn as part of the body. Each leaf is the body's triangles in its doorway.
func _baked_leaves(model: Node3D, key: String, d: Dictionary, side: int, index: int, end: int) -> Array:
	var kind:=Side.kind_for(key,"")
	var out:=[]
	for item in _doorway_pieces(key,d,side):
		var piece: AABB=item[0]
		if kind=="swing":
			var hinge:=Vector3(float(d.point[0]),piece.position.y,float(d.point[1])+end*piece.size.z*.5)
			out.append(_baked_leaf(model,key,piece,hinge,{node=null,side=side,index=index,kind=kind,end=end,toward=-end,travel=piece.size.z+.02}))
		else:
			var centre:=Vector3(float(d.point[0]),piece.position.y,piece.get_center().z)
			out.append(_baked_leaf(model,key,piece,centre,{node=null,side=side,index=index,kind=kind,end=end,dir=item[1],toward=item[1],travel=piece.size.z+.02}))
	return out

func _baked_leaf(model: Node3D, key: String, door: AABB, at: Vector3, leaf: Dictionary) -> Dictionary:
	var hinge:=Node3D.new();hinge.name="SideDoorLeaf";model.add_child(hinge)
	hinge.position=at
	var low:=Vector4(door.position.x,door.position.y,door.position.z,0)
	var high:=Vector4(door.end.x,door.end.y,door.end.z,0)
	var clones:=[]
	for mesh in meshes:
		var place:=_relative(model,mesh)
		if not (place*mesh.get_aabb()).intersects(door):continue
		var piece: Dictionary=trimmed(key+"/"+str(mesh.name)+"/"+str(door),mesh.mesh,place,door)
		if piece.surfaces.is_empty():continue
		var clone:=MeshInstance3D.new();clone.mesh=piece.mesh;clone.name="Leaf_"+str(mesh.name)
		hinge.add_child(clone)
		clone.transform=hinge.transform.affine_inverse()*place
		clone.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		clone.visibility_range_end=60
		for n in piece.surfaces.size():
			var i: int=piece.surfaces[n]
			var source: Material=mesh.get_active_material(i)
			var identity: String=key+"/"+str(mesh.name)+"/"+str(i)+"/leaf"
			if not _materials.has(identity):
				if source is ShaderMaterial:
					var material: ShaderMaterial=preload("res://game/material_copy.gd").of(source)
					material.shader=leaf_variant(source.shader)
					material.set_shader_parameter("passenger_from_mesh",place)
					if material.has_meta("lit_window"):preload("res://game/fleet_surface.gd").keep_lit(material)
					_materials[identity]=material
				else:
					_materials[identity]=_nothing()
			clone.set_surface_override_material(n,_materials[identity])
		clone.set_instance_shader_parameter("leaf_low",low)
		clone.set_instance_shader_parameter("leaf_high",high)
		clone.set_instance_shader_parameter("leaf_shift",Vector4.ZERO)
		clones.append(clone)
	hinge.visible=false
	leaf.node=hinge;leaf.rest=hinge.transform;leaf.amount=0.0;leaf.clones=clones;leaf.box=door
	return leaf

## A standard material as a shader material that looks the same (the features
## the gj94 bodies use: colour, texture, normal map, emission, alpha glass), so the
## door cut-outs can be added to it. Null for a feature it does not carry.
static var _converted:={}
static func as_shader_material(source: BaseMaterial3D) -> ShaderMaterial:
	if _converted.has(source):return _converted[source]
	var out: ShaderMaterial=null
	var plain:=not (source.uv1_triplanar or source.detail_enabled or source.heightmap_enabled or source.roughness_texture!=null or source.metallic_texture!=null or source.emission_texture!=null)
	if plain and source.transparency in [BaseMaterial3D.TRANSPARENCY_DISABLED,BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS,BaseMaterial3D.TRANSPARENCY_ALPHA]:
		out=ShaderMaterial.new();out.resource_name=source.resource_name
		for known in ["plain_glass","lit_window","frosted","inner_pane","density_by_day"]:   # (as glass it is cleared from inside, and lit by night)
			if source.has_meta(known):out.set_meta(known,source.get_meta(known))
		out.shader=BODY_ALPHA if source.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED else BODY
		out.set_shader_parameter("albedo",source.albedo_color)
		out.set_shader_parameter("use_albedo_texture",source.albedo_texture!=null)
		if source.albedo_texture!=null:out.set_shader_parameter("texture_albedo",source.albedo_texture)
		out.set_shader_parameter("roughness",source.roughness)
		out.set_shader_parameter("metallic",source.metallic)
		out.set_shader_parameter("specular",source.metallic_specular)
		out.set_shader_parameter("use_normal",source.normal_enabled and source.normal_texture!=null)
		if source.normal_enabled and source.normal_texture!=null:
			out.set_shader_parameter("texture_normal",source.normal_texture)
			out.set_shader_parameter("normal_scale",source.normal_scale)
		if source.emission_enabled:
			out.set_shader_parameter("emission",source.emission)
			out.set_shader_parameter("emission_energy",source.emission_energy_multiplier)
	_converted[source]=out
	return out

## The triangles of a mesh that reach into a box (carriage space), as a mesh of
## their own: {mesh, surfaces (the source surface of each of its surfaces)}. A leaf
## cut out of the body draws only this, not the whole coach. Made once per model,
## for all its doorways in one pass (_trim_all, from _init).
static var _trimmed:={}
static func trimmed(identity: String, source: Mesh, place: Transform3D, box: AABB) -> Dictionary:
	if not _trimmed.has(identity):_trim_all(identity.get_slice("/",0)+"/"+identity.get_slice("/",1),source,place,[box])
	return _trimmed[identity]

static func _trim_all(prefix: String, source: Mesh, place: Transform3D, boxes: Array) -> void:
	var local:=boxes.map(func(box):return (place.affine_inverse()*box).grow(.02))
	var near:=INF   # a triangle must reach past this |x| to touch any doorway
	for box: AABB in local:near=minf(near,minf(absf(box.position.x),absf(box.end.x)))
	var keeps:=boxes.map(func(_b):return [])
	var out:=boxes.map(func(_b):return ArrayMesh.new())
	var surfaces:=boxes.map(func(_b):return [])
	for i in source.get_surface_count():
		var arrays:=source.surface_get_arrays(i)
		var verts: PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
		var index: PackedInt32Array=arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX]!=null else PackedInt32Array(range(verts.size()))
		var kept:=[]
		for k in boxes.size():kept.append(PackedInt32Array())
		for t in range(0,index.size(),3):
			var a:=verts[index[t]];var b:=verts[index[t+1]];var c:=verts[index[t+2]]
			var x0:=minf(a.x,minf(b.x,c.x));var x1:=maxf(a.x,maxf(b.x,c.x))
			if x1<near and x0>-near:continue
			var z0:=minf(a.z,minf(b.z,c.z));var z1:=maxf(a.z,maxf(b.z,c.z))
			var y0:=minf(a.y,minf(b.y,c.y));var y1:=maxf(a.y,maxf(b.y,c.y))
			for k in local.size():
				var box: AABB=local[k]
				if x1<box.position.x or x0>box.end.x or z1<box.position.z or z0>box.end.z or y1<box.position.y or y0>box.end.y:continue
				kept[k].append(index[t]);kept[k].append(index[t+1]);kept[k].append(index[t+2])
		for k in boxes.size():
			var keep: PackedInt32Array=kept[k]
			if keep.is_empty():continue
			# Only the vertices those triangles use, renumbered.
			var renumber:=PackedInt32Array();renumber.resize(verts.size());renumber.fill(-1)
			var used:=PackedInt32Array()
			for n in keep.size():
				var v:=keep[n]
				if renumber[v]<0:renumber[v]=used.size();used.append(v)
				keep[n]=renumber[v]
			var piece:=[];piece.resize(Mesh.ARRAY_MAX)
			for kind in [Mesh.ARRAY_VERTEX,Mesh.ARRAY_NORMAL,Mesh.ARRAY_TANGENT,Mesh.ARRAY_COLOR,Mesh.ARRAY_TEX_UV,Mesh.ARRAY_TEX_UV2]:
				var data=arrays[kind]
				if data==null:continue
				var width:=4 if kind==Mesh.ARRAY_TANGENT else 1
				var copy=data.duplicate();copy.resize(used.size()*width)
				for n in used.size():
					for w in width:copy[n*width+w]=data[used[n]*width+w]
				piece[kind]=copy
			piece[Mesh.ARRAY_INDEX]=keep
			out[k].add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,piece)
			surfaces[k].append(i)
	for k in boxes.size():_trimmed[prefix+"/"+str(boxes[k])]={mesh=out[k],surfaces=surfaces[k]}

## Draws nothing: a surface of a cut-out leaf whose material cannot be clipped.
static func _nothing() -> ShaderMaterial:
	if _hidden==null:
		var shader:=Shader.new();shader.code="shader_type spatial;\nvoid fragment() { discard; }\n"
		_hidden=ShaderMaterial.new();_hidden.shader=shader
	return _hidden

func _build_passage_doors(model: Node3D, key: String) -> void:
	if _glass==null:
		_glass=StandardMaterial3D.new();_glass.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
		_glass.albedo_color=Color(.74,.84,.86,.24);_glass.roughness=.04;_glass.metallic=.1;_glass.metallic_specular=.7
		_glass.cull_mode=BaseMaterial3D.CULL_DISABLED
		_frame=StandardMaterial3D.new();_frame.albedo_color=Color("b8bdc1");_frame.metallic=.8;_frame.roughness=.34
		_frit=StandardMaterial3D.new();_frit.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
		_frit.albedo_color=Color(.93,.95,.96,.62);_frit.roughness=.6;_frit.cull_mode=BaseMaterial3D.CULL_DISABLED
	for door in Doors.doors(key):
		var lo: Vector3=door.lo;var hi: Vector3=door.hi
		var leaf:=Node3D.new();leaf.name="PassageDoor"
		model.add_child(leaf)
		leaf.position=Vector3(0,lo.y,door.z)
		var w: float=door.half*2.0;var h: float=hi.y-lo.y
		var parts:=[[Vector3(w-.07,h-.1,.012),Vector3(0,h*.5,0),_glass],
			[Vector3(.035,h,.032),Vector3(-door.half+.0175,h*.5,0),_frame],
			[Vector3(.035,h,.032),Vector3(door.half-.0175,h*.5,0),_frame],
			[Vector3(w,.05,.032),Vector3(0,.025,0),_frame],
			[Vector3(w,.05,.032),Vector3(0,h-.025,0),_frame],
			[Vector3(w-.07,.07,.016),Vector3(0,2.19-lo.y,0),_frit],
			[Vector3(w-.07,.05,.016),Vector3(0,2.95-lo.y,0),_frit]]
		for part in parts:
			var mesh:=MeshInstance3D.new();var box:=BoxMesh.new();box.size=part[0]
			mesh.mesh=box;mesh.position=part[1];mesh.material_override=part[2]
			mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mesh.visibility_range_end=60
			leaf.add_child(mesh)
		passage_doors.append({node=leaf,door=door})

## Slide a saloon door leaf; 0 closed, 1 fully open.
func set_passage_door(index: int, amount: float) -> void:
	if index<0 or index>=passage_doors.size():return
	passage_doors[index].node.position.x=Doors.SLIDE*clampf(amount,0,1)

func indices(side: int) -> Array:
	var found:=[]
	for i in positions.size():
		if signi(positions[i].point[0])==side:found.append(i)
	found.sort_custom(func(a,b):return positions[a].point[1]<positions[b].point[1])
	return [found[0],found[-1]] if found.size()>1 else found

func update(side: int, amount: float) -> void:
	if last.is_equal_approx(Vector2(side,amount)):return
	last=Vector2(side,amount)
	var ds:=indices(side)
	var openings:=Vector4(side,amount,positions[ds[0]].point[1],positions[ds[-1]].point[1]) if not ds.is_empty() else Vector4.ZERO
	for mesh in meshes:mesh.set_instance_shader_parameter("passenger_openings",openings)
	for leaf in leaves:
		var a: float=amount if leaf.side==side else 0.0
		if a==leaf.amount:continue
		leaf.amount=a
		var p:=Side.pose(leaf,a)
		var rest: Transform3D=leaf.rest
		leaf.node.transform=Transform3D(p.basis*rest.basis,rest.origin+p.origin)
		if not leaf.clones.is_empty():
			# A leaf slid fully into the wall is clipped away: not drawn at all.
			leaf.node.visible=a>.001 and not (leaf.kind=="pocket" and a>.999)
			for clone: MeshInstance3D in leaf.clones:clone.set_instance_shader_parameter("leaf_shift",Vector4(p.origin.x,p.origin.y,p.origin.z,0))
