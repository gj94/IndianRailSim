extends RefCounted
## Per-car source graph materials and shared simplified shadow geometry.
# A route contains dozens of detailed stations. Chunks keep their live resources;
# the lookup cache must not pin every passed station until the process exits.
# The finite rolling-stock catalogue retains its existing reusable bundles.
static var _cache:=preload("res://game/immutable_asset_cache.gd").new(8,"station_")

## `portals`: a passenger vehicle, whose materials get the door and gangway
## cut-out shader straight away (game/passenger_portals.gd) and not the plain
## one first: each is a separate compile on the main thread.
## (A resting desk is finished as the cab interior it was taken from: wap7_detail.gd finished_as().)
const Detail:=preload("res://game/wap7_detail.gd")
static func apply(model: Node3D, key: String, portals: bool=false) -> Dictionary:
	var bundle:=_bundle(model,key,portals)
	var materials: Dictionary=bundle.materials
	var stats:={paint=0,metal=0,glass=0,authored=true}
	for mesh in model.find_children("*","MeshInstance3D",true,false):
		var part:=Detail.finished_as(str(mesh.name))
		for i in mesh.mesh.get_surface_count():
			var original: Material=mesh.mesh.surface_get_material(i)
			var identity: String=part+"/"+original.resource_name
			mesh.set_surface_override_material(i,materials[identity])
			stats.glass+=int(materials[identity].get_meta("optical_glass"))
		if "INTERIOR" in part:
			mesh.visibility_range_end=120
			mesh.visibility_range_end_margin=20
		mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if part!=str(mesh.name):continue
		var shadow:=MeshInstance3D.new()
		shadow.name="Shadow_"+str(mesh.name)
		shadow.mesh=bundle.shadows[str(mesh.name)]
		shadow.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		shadow.visibility_range_end=mesh.visibility_range_end
		shadow.visibility_range_end_margin=mesh.visibility_range_end_margin
		mesh.add_child(shadow)
	model.set_meta("surface_finish",stats)
	model.set_meta("detailed_authored_vehicle",true)
	model.set_meta("detailed_vande_bharat",key.begins_with("vb_"))
	return stats

static func _bundle(model: Node3D,key: String,portals: bool=false) -> Dictionary:
	var cached: Dictionary=_cache.fetch(key)
	if not cached.is_empty():return cached
	# Build privately, then publish an immutable bundle. A station loader never
	# holds the cache lock while doing I/O or contends with live train materials.
	var root: String="res://assets/models/ported/"+key+"_detail/"
	var index: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(root+"materials.json"))
	var instance: Node3D=(load(root+"shadows.glb") as PackedScene).instantiate()
	var meshes:={}
	for part in instance.find_children("*","MeshInstance3D",true,false):
		meshes[str(part.name).trim_prefix("Shadow_")]=part.mesh
	instance.free()
	var materials:={}
	# Service wear (docs/stock-weathering.md): the vehicle's frame from its own geometry.
	var Wear:=preload("res://game/stock_wear.gd")
	const Sealed:=preload("res://game/sealed_glass.gd")
	var wear_scale:=0.0 if key.begins_with("station_") else Wear.strength()
	var wear_frame:=Wear.frame(model,key) if wear_scale>0.0 else {}
	for mesh in model.find_children("*","MeshInstance3D",true,false):
		var part:=Detail.finished_as(str(mesh.name))
		var frame: Array=index.frames[part]
		var transform:=Transform3D(Basis(
			Vector3(frame[0][0],frame[1][0],frame[2][0]),
			Vector3(frame[0][1],frame[1][1],frame[2][1]),
			Vector3(frame[0][2],frame[1][2],frame[2][2])),
			Vector3(frame[0][3],frame[1][3],frame[2][3]))
		for i in mesh.mesh.get_surface_count():
			var original: Material=mesh.mesh.surface_get_material(i)
			var identity: String=part+"/"+original.resource_name
			if not materials.has(identity):
				var entry: Dictionary={}
				for candidate in index.materials:
					if candidate.name==original.resource_name:
						entry=candidate
						break
				assert(not entry.is_empty(),"Missing authored material: "+original.resource_name)
				var material:=ShaderMaterial.new()
				material.resource_name=original.resource_name
				# Coach types and stations each carry a copy of the same shader files.
				var shader: Shader=preload("res://game/shared_shaders.gd").canonical(load(root+"shaders/"+entry.shader))
				var sealed: int=Sealed.faces(key,original.resource_name)
				if sealed>0:shader=Sealed.variant(shader)
				material.shader=preload("res://game/passenger_portals.gd").variant(shader) if portals else shader
				material.set_shader_parameter("author_from_mesh",transform)
				material.set_shader_parameter("source_values",preload("res://game/coach_livery.gd").values(key,entry))
				for uniform in entry.get("textures",{}):
					material.set_shader_parameter(uniform,load(root+"textures/"+str(entry.textures[uniform])))
				material.set_shader_parameter("noise_volume",load("res://assets/models/ported/wap7_detail/microfinish.res"))
				material.set_meta("optical_glass",entry.glass)
				# Passenger glazing lights up at night (global train_night_glow).
				material.set_shader_parameter("window_glow",bool(entry.glass) and not key.begins_with("wap7"))
				if sealed>0:Sealed.place(material,Wear.model_from(model,mesh)*transform.affine_inverse(),sealed)
				preload("res://game/train_material_finish.gd").apply(material,key)
				if wear_scale>0.0:
					Wear.dress(material,key,Wear.part(original.resource_name,bool(entry.glass)),
						wear_frame.from_model*Wear.model_from(model,mesh)*transform.affine_inverse(),wear_frame.box,wear_scale)
				materials[identity]=material
	return _cache.publish(key,{materials=materials,shadows=meshes})
