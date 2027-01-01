extends RefCounted
## Service wear on the stock (docs/stock-weathering.md, 10 December 2026). The body shaders
## draw it (game/shaders/stock_wear.gdshaderinc, through train_wet.gdshaderinc for the
## detailed ICF, LHB, Vande Bharat and WAP-7 graphs and fleet_surface.gdshader for the rest);
## this sets each shared material's part of the vehicle, the vehicle's frame and the family's
## age, and gives each car its own seed. Nothing per frame, no material per vehicle.
##
## TRAIN_GAME_NO_STOCK_WEAR=1 turns it off (the finish as before); TRAIN_GAME_STOCK_WEAR=<0..1.5>
## scales it (1 by default). Read when a type's materials are made, so once a session.

## Parts of a vehicle, as the shader knows them.
const NONE := 0
const PAINT := 1
const ROOF := 2
const GEAR := 3
const GLASS := 4
const LETTERING := 5
const METAL := 6

## The user's strength, 0 when switched off.
static func strength() -> float:
	if OS.get_environment("TRAIN_GAME_NO_STOCK_WEAR") == "1": return 0.0
	var text := OS.get_environment("TRAIN_GAME_STOCK_WEAR").strip_edges()
	if text.is_valid_float(): return clampf(text.to_float(), 0.0, 1.5)
	return 1.0

## How worn a family looks, before the user's strength: Vande Bharat and Tejas nearly
## clean, LHB light, ICF, the units and freight engines heavier, vans heaviest.
static func age(model: String) -> float:
	if model.begins_with("vb_"): return .12
	if model == "ir_tejas_cc": return .15
	if model == "ir_eog" or model.ends_with("_eog") or model == "ab2_slrd": return 1.05
	if model == "ir_pantry": return .6
	if model.begins_with("ab2_"): return .45 if model == "ab2_wap5" else .28
	if model.begins_with("lhb_"): return .55
	if model in ["ir_humsafar_3a", "ir_garibrath_3a", "ir_antyodaya_gs", "ir_ddeck", "ir_vistadome"]: return .55
	if model.begins_with("icf_"): return .8
	if model in ["ir_memu_dmc", "ir_demu_dpc", "ir_emu_dmc"] or model.begins_with("ir_chn") or model.begins_with("memu"): return .8
	if model.begins_with("wag"): return 1.0
	if model.begins_with("ir_wd"): return .85
	if model == "ir_wap5": return .55
	if model == "wap7" or model == "ir_wap4": return .72
	return .5

## The Humsafar's side is a printed film, not paint: nobody repaints a rectangle of it. The shader paints those from an
## age of .3 on (stock_wear.gdshaderinc), and through the printed pattern one read as a fault (29 December 2026). Its
## roof, underframe and dust on the frames keep the coach's own age.
const FILM := .29
static func film(model: String) -> bool:
	return model == "ir_humsafar_3a"

## What a vehicle is, for the shader: 1 passenger car, 2 electric locomotive, 3 diesel, 0 other.
static func kind(model: String) -> int:
	if model.begins_with("ir_wd"): return 3
	if model in ["wap7", "ab2_wap5", "ir_wap4", "ir_wap5"] or model.begins_with("wag"): return 2
	if model == "ir_eog" or model.ends_with("_eog") or model == "ab2_slrd": return 0
	return 1

## Inside the shell (saloons, cabs, the WAP-7's machine room) beyond train_material_finish's list.
const _INSIDE := ["_int_", "vb02_cab_", "machv02", "frost", "privacy", "toilet", "wc_", "linen", "fabric", "cloth"]
const _LETTERING := ["letter", "lettering", "ink", "stencil", "sign", "label", "plate", "number", "decal", "hindi class",
	"board", "print", "legend", "emblem", "flag", "chevron", "identification", "class_hi", "witness"]
const _NONE := ["lamp", "lens", "_led", "led_", "emissive", "diffuser", "screen", "display", "mirror", "wheel tread", "wheel_tread", "wheeltread", "tread polished",
	"rolling_band", "rolling band", "amber", "vb02_green", "vb02_red", "porcelain", "copper", "brass", "chrome", "hard chrome"]
const _ROOF := ["roof", "rmpu", "pantograph", "collector"]
const _GEAR := ["gear", "running", "underframe", "bogie", "brake", "wheel", "spring", "axle", "cast steel", "cast_steel",
	"coupler", "buffer", "damper", "rubber", "hose", "oxide", "rg_", "suspension", "battery", "cabinet", "reservoir",
	"transformer", "equipment", "pipe", "valve", "pneumatic", "fastener", "fixing", "pmicro", "chain", "knuckle",
	"hub", "piston", "washer", "grease", "joint", "dark_metal", "structural", "graphite", "frame", "powdercoat", "recess"]
const _METAL := ["stainless", "brushed", "alloy", "aluminium", "satin", "zinc", "galvanised", "steel"]

## The part a material is, from its name (the authored role) and whether it is glass.
static func part(role: String, glass: bool) -> int:
	var name := role.to_lower()
	if not preload("res://game/train_material_finish.gd").outside(role): return NONE
	for word in _INSIDE:
		if word in name: return NONE
	if glass:
		for word in ["optical", "lens", "lamp", "signal", "mirror"]:
			if word in name: return NONE
		return GLASS
	for word in _NONE:
		if word in name: return NONE
	for word in _LETTERING:
		if word in name: return LETTERING
	for word in _ROOF:
		if word in name: return ROOF
	for word in _GEAR:
		if word in name: return GEAR
	for word in _METAL:
		if word in name: return METAL
	return PAINT

## The gj94 stock (ir_*, ab2_*) paints its bodies with textured standard materials named
## by colour (`<model>_AB_PaintBlue`); these are the outside ones. Walls, ceilings, seats,
## consoles and bare metal (used inside and out) are left as they are.
const GJ94_PAINT := ["paintblue", "paintwhite", "paintgrey", "paintblack", "paintnavy", "paintyellow", "paintmaroon",
	"paintgreen", "muorange", "memugrey", "locored", "locowhite", "lococream", "locoblue", "locoyellow", "locogrey",
	"locomid", "locopanel", "waporange", "skirtgrey", "coachgrey", "orange", "shutterred", "tejasyellow", "tejaswrap",
	"tejasorange", "humwrap", "rajred", "udayred", "cream", "demublue", "emupurple", "oxidered", "vistablue", "bufferred"]
static func gj94_part(material_name: String) -> int:
	var at := material_name.to_lower().rfind("ab_")
	if at < 0: return NONE
	var colour := material_name.to_lower().substr(at + 3)
	if colour in GJ94_PAINT: return PAINT
	if colour == "roofdark": return ROOF
	if colour in ["under", "bogie"]: return GEAR
	return NONE

## fleet_surface.gd's finishes (enamel, roof, running gear, exposed metal) as parts.
static func fleet_part(finish: int, gear_part: bool) -> int:
	match finish:
		0: return PAINT
		1: return ROOF
		2: return GEAR
	return GEAR if gear_part else METAL

static func model_from(model: Node3D, mesh: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var at: Node = mesh
	while at != null and at != model:
		if at is Node3D: t = (at as Node3D).transform * t
		at = at.get_parent()
	return t

## The vehicle frame from the model's own geometry: {from_model: Transform3D (model ->
## vehicle: x across, y up from the lowest point, the wheel treads on the rail, z along,
## centred), box: Vector4 (half width, body top, half length, kind)}. Model space is y up.
static func frame(model: Node3D, model_name: String) -> Dictionary:
	var bounds := AABB()
	var first := true
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh == null or str(mesh.name).begins_with("Shadow_"): continue
		var box := model_from(model, mesh) * mesh.get_aabb()
		if first: bounds = box; first = false
		else: bounds = bounds.merge(box)
	var size := bounds.size
	var centre := bounds.get_center()
	var along_x := size.x > size.z
	var basis := Basis.IDENTITY
	if along_x: basis = Basis(Vector3.UP, -PI * .5)  # model x becomes the vehicle's z
	var origin := Vector3(centre.x, bounds.position.y, centre.z)
	var from_model := Transform3D(basis, -(basis * origin))
	var half_width := (size.z if along_x else size.x) * .5
	var half_length := (size.x if along_x else size.z) * .5
	return {from_model = from_model, box = Vector4(half_width, size.y, half_length, kind(model_name))}

## Sets the wear on one shared material. `vehicle_from_source` maps the shader's source
## coordinates (author_position, or fleet_surface's vehicle_pos) to the vehicle frame.
static func dress(material: ShaderMaterial, model_name: String, wear_part: int, vehicle_from_source: Transform3D, box: Vector4, scale: float = -1.0) -> void:
	if scale < 0.0: scale = strength()
	var amount := age(model_name) * scale
	if wear_part == PAINT and film(model_name): amount = minf(amount, FILM)
	if wear_part == NONE or amount <= 0.0:
		material.set_shader_parameter("stock_age", 0.0)
		return
	material.set_shader_parameter("stock_age", amount)
	material.set_shader_parameter("stock_part", wear_part)
	material.set_shader_parameter("stock_frame", vehicle_from_source)
	material.set_shader_parameter("stock_box", box)

## A car's own seed (0..1), the same every run for the same train and place in it.
static func seed(train_id: String, index: int) -> float:
	return float(hash("%s#%d" % [train_id, index]) & 0xffff) / 65535.0

## Gives every drawn part of a car its seed (an instance uniform: no material is copied).
static func mark(model: Node3D, car_seed: float) -> void:
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if str(mesh.name).begins_with("Shadow_"): continue
		mesh.set_instance_shader_parameter("stock_seed", car_seed)
