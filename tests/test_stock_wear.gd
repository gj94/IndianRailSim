extends RefCounted
## Service wear on the stock (docs/stock-weathering.md): which part of a vehicle each material
## is, the vehicle frame measured from the model, the families' ages, the off switch and
## strength, one shared material per type with a seed per car, and the shader's limits
## (no texture lookups, never the emission). No window needed.
const Wear := preload("res://game/stock_wear.gd")

func _with_env(name: String, value: String, call: Callable):
	var old := OS.get_environment(name)
	OS.set_environment(name, value)
	var result = call.call()
	if old == "": OS.unset_environment(name)
	else: OS.set_environment(name, old)
	return result

func test_strength_off_switch_and_scale():
	var off: float = _with_env("TRAIN_GAME_NO_STOCK_WEAR", "1", func(): return Wear.strength())
	if off != 0.0: return "TRAIN_GAME_NO_STOCK_WEAR=1 turns the wear off, got %s" % off
	var half: float = _with_env("TRAIN_GAME_STOCK_WEAR", "0.5", func(): return Wear.strength())
	if absf(half - .5) > .001: return "TRAIN_GAME_STOCK_WEAR scales it, got %s" % half
	var high: float = _with_env("TRAIN_GAME_STOCK_WEAR", "9", func(): return Wear.strength())
	if absf(high - 1.5) > .001: return "the strength stops at 1.5, got %s" % high
	var junk: float = _with_env("TRAIN_GAME_STOCK_WEAR", "lots", func(): return Wear.strength())
	if junk != 1.0: return "an unreadable strength is the default, got %s" % junk
	return true

func test_family_ages_run_from_new_to_old():
	var order := ["vb_tc_cc", "ir_tejas_cc", "lhb_3a", "icf_sl", "wag9", "ir_eog"]
	for i in order.size() - 1:
		if Wear.age(order[i]) > Wear.age(order[i + 1]):
			return "%s should look no older than %s" % [order[i], order[i + 1]]
	if Wear.age("vb_dtc") > .2: return "a Vande Bharat is nearly clean"
	if Wear.age("ir_memu_dmc") < Wear.age("lhb_2a"): return "a MEMU is more worn than an LHB coach"
	if Wear.kind("wap7") != 2 or Wear.kind("ir_wdp4d") != 3 or Wear.kind("icf_gs") != 1 or Wear.kind("ir_eog") != 0:
		return "electric, diesel, passenger and van are told apart"
	return true

func test_parts_from_material_names():
	var cases := {
		"icf_sl_ICF blue enamel": Wear.PAINT, "lhb_3a_Class_livery": Wear.PAINT, "lhb_3a_Lower_body_light_grey": Wear.PAINT,
		"wap7_SURFV02_White_side_1_enamel": Wear.PAINT, "vb_tc_cc_VB02_white": Wear.PAINT,
		"icf_sl_Painted steel roof softly weathered": Wear.ROOF, "wap7_SURFV02_Graphite_roof_enamel": Wear.ROOF,
		"lhb_3a_RMPU_satin_galvanised_cover": Wear.ROOF, "wap7_SURFV02_Faded_ochre_pantograph_enamel": Wear.ROOF,
		"icf_sl_ICF running gear graphite paint": Wear.GEAR, "lhb_3a_LHB_GEAR_graphite_cast_steel": Wear.GEAR,
		"icf_sl_ICF oiled suspension spring steel": Wear.GEAR, "wap7_SURFV02_Cast_coupler_steel": Wear.GEAR,
		"wap7_V02_RG_composite brake block": Wear.GEAR,
		"icf_sl_ICF maintenance stencil": Wear.LETTERING, "lhb_3a_Railway_identification_ink": Wear.LETTERING,
		"wap7_DECAL • number_black.png": Wear.LETTERING, "icf_sl_Painted Hindi class SL": Wear.LETTERING,
		"lhb_3a_Coach_position_board_ochre": Wear.LETTERING,
		"lhb_3a_Satin_stainless": Wear.METAL, "icf_sl_Window dull satin aluminium": Wear.METAL,
		# Never touched: lamps, lenses, burnished treads, anything inside.
		"wap7_SURFV02_Ruby_signal_lens": Wear.NONE, "vb_dtc_VB02_unlit_tail_lens": Wear.NONE,
		"icf_sl_ICF turned wheel tread polished steel": Wear.NONE, "lhb_3a_LHB_GEAR_machined_rolling_bands": Wear.NONE,
		"icf_sl_Blue passenger upholstery": Wear.NONE, "lhb_3a_Warm_FRP_liners": Wear.NONE,
		"wap7_CABV02_Warm grey interior enamel": Wear.NONE, "wap7_MACHV02_Grey green structural enamel": Wear.NONE,
		"vb_tc_cc_VB02_INT_Ivory_laminate": Wear.NONE, "lhb_3a_Warm_light_diffuser": Wear.NONE,
		"lhb_3a_Cotton_linen": Wear.NONE}
	for name: String in cases:
		var got := Wear.part(name, false)
		if got != cases[name]: return "%s should be part %d, got %d" % [name, cases[name], got]
	if Wear.part("icf_sl_GLASS sealed passenger glazing alpha fallback", true) != Wear.GLASS: return "passenger glazing gets dust"
	if Wear.part("vb_tc_cc_VB02_glass", true) != Wear.GLASS: return "Vande Bharat glazing gets dust"
	if Wear.part("wap7_SURFV02_Moulded_optical_glass", true) != Wear.NONE: return "lamp optics stay clear"
	if Wear.part("vb_tc_cc_VB02_INT_Clear_saloon_toughened_glass", true) != Wear.NONE: return "saloon glass inside stays clean"
	if Wear.gj94_part("ir_memu_dmc_AB_PaintBlue") != Wear.PAINT or Wear.gj94_part("ir_wdp4d_AB_LocoCream") != Wear.PAINT 		or Wear.gj94_part("ir_memu_dmc_AB_RoofDark") != Wear.ROOF or Wear.gj94_part("ir_wdp4d_AB_Under") != Wear.GEAR:
		return "the gj94 textured paints are named by colour"
	for inside in ["ir_memu_dmc_AB_Wall", "ir_memu_dmc_AB_Ceiling", "ir_tejas_cc_AB_Seat", "ir_memu_dmc_AB_Console", "ir_memu_dmc_AB_Steel", "ir_memu_dmc_AB_DirtBand"]:
		if Wear.gj94_part(inside) != Wear.NONE: return "%s stays as it is" % inside
	if Wear.fleet_part(0, false) != Wear.PAINT or Wear.fleet_part(1, false) != Wear.ROOF or Wear.fleet_part(2, true) != Wear.GEAR \
		or Wear.fleet_part(3, true) != Wear.GEAR or Wear.fleet_part(3, false) != Wear.METAL:
		return "fleet_surface's finishes map to parts"
	return true

func test_vehicle_frame_from_the_model():
	var model: Node3D = (load("res://assets/models/ported/icf_gs.glb") as PackedScene).instantiate()
	var frame: Dictionary = Wear.frame(model, "icf_gs")
	model.free()
	var box: Vector4 = frame.box
	if box.x < 1.4 or box.x > 2.0: return "an ICF coach is about 3.2-3.7 m wide, half %.2f" % box.x
	if box.z < 10.5 or box.z > 12.5: return "an ICF coach is about 22-24 m long, half %.2f" % box.z
	if box.y < 3.7 or box.y > 4.6: return "an ICF coach stands about 4 m over the rail, got %.2f" % box.y
	if box.w != 1.0: return "a passenger coach"
	# A model lying along x is turned so the vehicle's z runs along it; its lowest point is the rail.
	var long := Node3D.new()
	var part := MeshInstance3D.new()
	var mesh := BoxMesh.new(); mesh.size = Vector3(20, 4, 3)
	part.mesh = mesh; part.position = Vector3(5, 2.5, 1)
	long.add_child(part)
	var f2: Dictionary = Wear.frame(long, "wag9")
	long.free()
	var t: Transform3D = f2.from_model
	var front: Vector3 = t * Vector3(15, .5, 1)
	if absf(absf(front.z) - 10.0) > .01 or absf(front.x) > .01 or absf(front.y) > .01:
		return "the model's x end lies on the vehicle's z axis at the rail, got %s" % front
	if absf(f2.box.z - 10.0) > .01 or absf(f2.box.x - 1.5) > .01: return "half length 10, half width 1.5, got %s" % f2.box
	return true

func test_dress_sets_shared_parameters_and_the_switch_clears_them():
	var m := ShaderMaterial.new()
	m.shader = preload("res://game/shaders/fleet_surface.gdshader")
	Wear.dress(m, "icf_sl", Wear.PAINT, Transform3D.IDENTITY, Vector4(1.6, 4, 11, 1), 1.0)
	if absf(float(m.get_shader_parameter("stock_age")) - Wear.age("icf_sl")) > .001: return "the family's age at strength 1"
	if int(m.get_shader_parameter("stock_part")) != Wear.PAINT: return "the part is set"
	Wear.dress(m, "icf_sl", Wear.PAINT, Transform3D.IDENTITY, Vector4(1.6, 4, 11, 1), 0.0)
	if float(m.get_shader_parameter("stock_age")) != 0.0: return "strength 0 leaves the finish untouched"
	Wear.dress(m, "icf_sl", Wear.NONE, Transform3D.IDENTITY, Vector4(1.6, 4, 11, 1), 1.0)
	if float(m.get_shader_parameter("stock_age")) != 0.0: return "an untouched part has no wear"
	return true

func test_one_material_per_type_and_a_seed_per_car():
	var a: Node3D = (load("res://assets/models/ported/icf_gs.glb") as PackedScene).instantiate()
	var b: Node3D = (load("res://assets/models/ported/icf_gs.glb") as PackedScene).instantiate()
	preload("res://game/authored_vehicle_materials.gd").apply(a, "icf_gs", true)
	preload("res://game/authored_vehicle_materials.gd").apply(b, "icf_gs", true)
	var worn := 0
	var mesh_a: MeshInstance3D = a.find_child("Visual_SHELL_SIDE_L", true, false)
	var mesh_b: MeshInstance3D = b.find_child("Visual_SHELL_SIDE_L", true, false)
	if mesh_a == null or mesh_b == null: a.free(); b.free(); return "the ICF shell side is found"
	for i in mesh_a.mesh.get_surface_count():
		if mesh_a.get_active_material(i) != mesh_b.get_active_material(i): a.free(); b.free(); return "two coaches of a type share each material"
		var m := mesh_a.get_active_material(i) as ShaderMaterial
		if m != null and float(m.get_shader_parameter("stock_age")) > 0.0: worn += 1
	if worn == 0 and Wear.strength() > 0.0: a.free(); b.free(); return "the shell's paint is worn"
	var s0 := Wear.seed("K1", 3)
	if s0 != Wear.seed("K1", 3): a.free(); b.free(); return "a car's seed is the same every run"
	if s0 == Wear.seed("K1", 4) and Wear.seed("K1", 4) == Wear.seed("K1", 5): a.free(); b.free(); return "cars differ"
	if s0 < 0.0 or s0 > 1.0: a.free(); b.free(); return "a seed is 0..1"
	Wear.mark(a, .25)
	var seeded := float(mesh_a.get_instance_shader_parameter("stock_seed"))
	a.free(); b.free()
	if absf(seeded - .25) > .001: return "the car's parts carry its seed as an instance uniform, got %s" % seeded
	return true

func test_shader_limits():
	var inc := FileAccess.get_file_as_string("res://game/shaders/stock_wear.gdshaderinc")
	if inc.is_empty(): return "the wear shader exists"
	if "texture(" in inc or "textureLod(" in inc: return "no texture lookups"
	if "EMISSION" in inc or "emission" in inc.replace("never touched", ""):
		# Only the comment may name it.
		for line in inc.split("\n"):
			if not line.strip_edges().begins_with("//") and ("EMISSION" in line or "emission" in line): return "never writes the emission: " + line
	if not "instance uniform float stock_seed" in inc: return "the seed is an instance uniform"
	var wet := FileAccess.get_file_as_string("res://game/shaders/train_wet.gdshaderinc")
	if not "stock_wear.gdshaderinc" in wet: return "the detailed stock's wet layer draws the wear first"
	if wet.find("stock_wear_apply(") > wet.find("if(!train_is_wet()"): return "the wear comes before the rain, so the rain wets it"
	var fleet := FileAccess.get_file_as_string("res://game/shaders/fleet_surface.gdshader")
	if not "stock_wear.gdshaderinc" in fleet: return "the fleet finish draws the wear"
	if fleet.find("stock_wear_apply(") > fleet.find("if(train_is_wet()"): return "the fleet wear comes before the rain"
	return true

func test_a_printed_film_is_not_repainted_in_rectangles():
	# game/shaders/stock_wear.gdshaderinc paints a fresher rectangle here and there on paint older than .3.
	var side := ShaderMaterial.new(); var roof := ShaderMaterial.new(); var painted := ShaderMaterial.new()
	for m: ShaderMaterial in [side, roof, painted]: m.shader = preload("res://game/shaders/door_cut_body.gdshader")
	Wear.dress(side, "ir_humsafar_3a", Wear.PAINT, Transform3D.IDENTITY, Vector4.ONE, 1.5)
	Wear.dress(roof, "ir_humsafar_3a", Wear.ROOF, Transform3D.IDENTITY, Vector4.ONE, 1.0)
	Wear.dress(painted, "ir_garibrath_3a", Wear.PAINT, Transform3D.IDENTITY, Vector4.ONE, 1.0)
	if float(side.get_shader_parameter("stock_age")) > .3: return "the Humsafar's film gets repainted rectangles"
	if float(roof.get_shader_parameter("stock_age")) < .5: return "the Humsafar's roof lost its soot"
	if float(painted.get_shader_parameter("stock_age")) < .5: return "a painted coach lost its wear"
	return true
