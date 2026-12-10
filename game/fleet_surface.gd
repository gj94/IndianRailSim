extends RefCounted
## Non-destructive PBR finishing of authored stock. Textures, labels and rigs stay intact.
const SURFACE := preload("res://game/shaders/fleet_surface.gdshader")
## Finished materials by the model's own material, then by where it sits in the model:
## made once and shared by every vehicle of the type (they are never changed afterwards).
## Making them anew for each vehicle cost a locomotive 30-40 ms on the main thread, most
## of it waiting for the renderer when a glass material was copied. Nothing here needs
## the model to be in the scene, so a model can be prepared on a worker thread
## (ported_train_view.gd prepare_materials).
static var _finished := {}
## Passenger windows of this stock glow at night as the authored coaches' do (the user, 8 December
## 2026: a train that crossed "was fully dark when seen from outside": the Amrit Bharat cars, the
## gj94 coaches and the EMU, MEMU and DEMU had plain dark glass, so only ICF, LHB and Vande Bharat
## trains showed lit windows). Their glass materials are kept here and take a warm emission with
## the night (game/train_night_lights.gd set_night); cab glass stays dark.
const WINDOW_GLOW := Color(1.0, .95, .84)
const WINDOW_GLOW_ENERGY := 0.9
static var _lit_glass: Array[StandardMaterial3D] = []
static var _lit_lock := Mutex.new()
static var _night := 0.0
static func set_night(night: float) -> void:
	_lit_lock.lock()
	_night = night
	for glass in _lit_glass: glass.emission_energy_multiplier = WINDOW_GLOW_ENERGY * night
	_lit_lock.unlock()

## Is this glass a passenger window (lit at night)? Not a cab's.
static func lit_window(material_name: String) -> bool:
	return not "cab" in material_name and not "windscreen" in material_name and not "windshield" in material_name

static func _within(model: Node3D, mesh: Node3D) -> String:
	var names := PackedStringArray()
	var at: Node = mesh
	while at != null and at != model:
		names.append(str(at.name)); at = at.get_parent()
	names.append(str(model.name)); names.reverse()
	return "/".join(names).to_lower()

static func _from_model(model: Node3D, mesh: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var at: Node = mesh
	while at != null and at != model:
		if at is Node3D: t = (at as Node3D).transform * t
		at = at.get_parent()
	return t

static func apply(model: Node3D, modern: bool = false, lit: bool = false, stock_model: String = "") -> Dictionary:
	if model.find_child("CABV02_1_Rear_door_hinge", true, false) != null:
		return preload("res://game/wap7_detail.gd").apply(model)
	var stats := {paint=0, metal=0, glass=0}
	# Service wear (docs/stock-weathering.md), measured only when a material is made.
	var Wear := preload("res://game/stock_wear.gd")
	var wear_scale := Wear.strength()
	var wear_frame := {}
	var model_name := stock_model if stock_model != "" else str(model.name)
	for mesh: MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
		var node_path := _within(model, mesh)
		var wheel_part := "axle" in node_path or "wheelset" in node_path or "_wheel" in node_path
		var gear_part := wheel_part or "bogie" in node_path
		for surface in mesh.mesh.get_surface_count():
			var source := mesh.get_active_material(surface) as StandardMaterial3D
			if source==null: continue
			var name := source.resource_name.to_lower()
			if source.emission_enabled: continue
			# The gj94 bodies' textured paint is worn too (docs/stock-weathering.md); with the
			# wear off it stays the authored standard material, as before.
			var textured_part := 0
			if source.albedo_texture!=null:
				if wear_scale > 0.0 and source.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED:
					textured_part = Wear.gj94_part(source.resource_name)
				if textured_part == 0: continue
			var made: Dictionary = _finished.get(source, {})
			var key := "%s|%d|%s|%s" % [node_path, surface, modern, lit]
			if made.has(key):
				var kept: Material = made[key]
				mesh.set_surface_override_material(surface, kept)
				if kept is StandardMaterial3D: stats.glass += 1
				else:
					var finish := int((kept as ShaderMaterial).get_meta("finish", 0))
					stats.paint += int(finish==0); stats.metal += int(finish!=0)
				continue
			if textured_part != 0:
				var worn := _worn_textured(source)
				if worn == null: continue
				if wear_frame.is_empty(): wear_frame = Wear.frame(model, model_name)
				Wear.dress(worn, model_name, textured_part, wear_frame.from_model * _from_model(model, mesh), wear_frame.box, wear_scale)
				worn.set_meta("finish", 2 if textured_part == Wear.GEAR else 0)
				mesh.set_surface_override_material(surface, worn)
				made[key] = worn; _finished[source] = made
				stats.paint += int(textured_part != Wear.GEAR); stats.metal += int(textured_part == Wear.GEAR)
				continue
			if "glass" in name or "glazing" in name:
				if "headlamp" in name or "lens" in name: continue
				var glass := source.duplicate() as StandardMaterial3D
				# Real exterior glazing has a dark reflection; it is cleared only for
				# the occupied cab/coach by the existing onboard camera code.
				if source.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
					glass.albedo_color = Color(.035,.055,.065,.82 if modern else .67)
				else:
					glass.albedo_color = Color(.045,.078,.093,1)
				glass.metallic = .28
				glass.roughness = .10
				glass.metallic_specular = .8
				if lit and lit_window(name):
					glass.emission_enabled = true
					glass.emission = WINDOW_GLOW
					_lit_lock.lock()
					glass.emission_energy_multiplier = WINDOW_GLOW_ENERGY * _night
					_lit_glass.append(glass)
					_lit_lock.unlock()
				mesh.set_surface_override_material(surface,glass)
				made[key] = glass; _finished[source] = made
				stats.glass += 1
				continue
			var kind := _kind(name)
			if kind<0: continue
			var m := ShaderMaterial.new()
			m.shader = SURFACE
			m.resource_name = source.resource_name+"_ServiceFinish"
			m.set_shader_parameter("paint_color",source.albedo_color)
			m.set_shader_parameter("base_roughness",clampf(source.roughness,.27,.88))
			m.set_shader_parameter("base_metallic",source.metallic)
			m.set_shader_parameter("finish",kind)
			m.set_shader_parameter("wear_amount",.43 if modern else .8)
			m.set_shader_parameter("gear_part",gear_part)
			m.set_shader_parameter("wheel_part",wheel_part)
			m.set_shader_parameter("vehicle_from_mesh",_from_model(model,mesh))
			m.set_meta("finish",kind)
			if wear_scale > 0.0:
				if wear_frame.is_empty(): wear_frame = Wear.frame(model, model_name)
				Wear.dress(m, model_name, Wear.fleet_part(kind, gear_part), wear_frame.from_model, wear_frame.box, wear_scale)
			mesh.set_surface_override_material(surface,m)
			made[key] = m; _finished[source] = made
			stats.paint += int(kind==0)
			stats.metal += int(kind!=0)
	model.set_meta("surface_finish",stats)
	return stats

## A gj94 textured paint as the door cut-out body shader (passenger_portals.gd
## as_shader_material makes the same, for the doorways it cuts) with the wear's parameters:
## a material of its own for each place in the model, as the frame is per mesh. Null for a
## material that shader cannot draw.
const _WORN_BODY := preload("res://game/shaders/door_cut_body.gdshader")
static func _worn_textured(source: StandardMaterial3D) -> ShaderMaterial:
	if source.uv1_triplanar or source.detail_enabled or source.heightmap_enabled or source.roughness_texture!=null 		or source.metallic_texture!=null or source.emission_texture!=null or source.uv1_scale!=Vector3.ONE or source.uv1_offset!=Vector3.ZERO:
		return null
	var out := ShaderMaterial.new()
	out.resource_name = source.resource_name
	out.shader = _WORN_BODY
	out.set_shader_parameter("albedo", source.albedo_color)
	out.set_shader_parameter("use_albedo_texture", true)
	out.set_shader_parameter("texture_albedo", source.albedo_texture)
	out.set_shader_parameter("roughness", source.roughness)
	out.set_shader_parameter("metallic", source.metallic)
	out.set_shader_parameter("specular", source.metallic_specular)
	out.set_shader_parameter("use_normal", source.normal_enabled and source.normal_texture!=null)
	if source.normal_enabled and source.normal_texture!=null:
		out.set_shader_parameter("texture_normal", source.normal_texture)
		out.set_shader_parameter("normal_scale", source.normal_scale)
	return out

static func _kind(name: String) -> int:
	for protected in ["letter","flag","signs","sign_","control","gauge","desk","cab_","cab ","headlamp","tail","marker","warning","screen","display","diffuser","instrument","upholstery","seat","interior","liner","laminate","headrest"]:
		if protected in name: return -1
	if "roof" in name: return 1
	for word in ["tread","machined wheel","wheel rim","burnished","brushed","stainless","handrail","silver","steel","door"]:
		if word in name: return 3
	for word in ["under","bogie","graphite","spring","frame","brake","coupler","motor","damper","tank","pipe","rubber","equipment"]:
		if word in name: return 2
	for word in ["enamel","livery","body","pearl","cobalt","window band","belt","signal white","access_panel","ir_blue","cyan_chevron","nose_dark"]:
		if word in name: return 0
	if name in ["memu_white","memu_blue","memu_orange","memu_yellow","wap7_ivory","wap7_red","lhb_red","lhb_grey","lhb_blue"]:
		return 0
	# Amrit Bharat 2.0 (gj94/Amrit-Bharat): plain-colour PBR livery materials.
	for paint in ["_ab_coachgrey","_ab_orange","_ab_locogrey","_ab_locomid","_ab_locopanel","_ab_red","_ab_shutterred"]:
		if name.ends_with(paint): return 0
	return -1
