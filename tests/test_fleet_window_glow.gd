extends RefCounted
## Night glow of the plain-glass stock's passenger windows (game/fleet_surface.gd): the Amrit
## Bharat cars, the gj94 coaches and the EMU, MEMU and DEMU show lit windows from outside at
## night, as the authored ICF, LHB and Vande Bharat coaches do; cabs stay dark.
const Fleet := preload("res://game/fleet_surface.gd")
const NightLights := preload("res://game/train_night_lights.gd")

func _model(names: Array) -> Node3D:
	var model := Node3D.new()
	for n in names:
		var mesh := MeshInstance3D.new()
		var box := BoxMesh.new()
		var material := StandardMaterial3D.new()
		material.resource_name = n
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		box.material = material
		mesh.mesh = box
		mesh.name = str(n)
		model.add_child(mesh)
	return model

func test_passenger_glass_glows_with_the_night_and_cab_glass_does_not():
	var model := _model(["ir_memu_dmc_ab_glass", "ir_memu_dmc_ab_glasstint", "ir_memu_dmc_ab_glasscab"])
	Fleet.apply(model, true, true)
	var kept: float = NightLights._night
	NightLights.set_night(0.0)
	NightLights.set_night(1.0)
	var window := (model.get_child(0) as MeshInstance3D).get_active_material(0) as StandardMaterial3D
	var tint := (model.get_child(1) as MeshInstance3D).get_active_material(0) as StandardMaterial3D
	var cab := (model.get_child(2) as MeshInstance3D).get_active_material(0) as StandardMaterial3D
	var failure := ""
	if not window.emission_enabled or window.emission_energy_multiplier < .5: failure = "a passenger window is dark at night"
	elif not tint.emission_enabled: failure = "a tinted passenger window is dark at night"
	elif cab.emission_enabled: failure = "the cab's glass glows"
	NightLights.set_night(0.0)
	if failure.is_empty() and window.emission_energy_multiplier > 0.0: failure = "the windows glow by day"
	NightLights.set_night(kept)
	model.free()
	return true if failure.is_empty() else failure

func test_a_locomotive_keeps_dark_glass():
	var model := _model(["ir_wap4_ab_glass"])
	Fleet.apply(model, true, false)
	var glass := (model.get_child(0) as MeshInstance3D).get_active_material(0) as StandardMaterial3D
	var lit := glass.emission_enabled
	model.free()
	return "a locomotive's glass glows" if lit else true
