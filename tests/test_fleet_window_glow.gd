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
	if not window.emission_enabled or window.emission_energy_multiplier < .3: failure = "a passenger window is dark at night"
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

func test_glass_in_a_body_with_cut_doorways_is_cleared_from_inside_and_follows_the_night():
	# Those bodies' plain materials become shaders: their windows were no glass to the game then. From
	# inside a MEMU they were dark sheets by day and plain cream ones at night, and from outside they
	# kept the light of the moment the train was made.
	var View := preload("res://game/ported_train_view.gd")
	var Portals := preload("res://game/passenger_portals.gd")
	var catalog: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/models/ported/manifest.json"))
	var kept: float = NightLights._night
	var said := ""
	for key in ["ir_memu_dmc", "ir_emu_dmc", "ab2_sl"]:
		NightLights.set_night(0.0)
		var model: Node3D = (load("res://assets/models/ported/%s.glb" % key) as PackedScene).instantiate()
		View.apply_materials(model, key, catalog[key])
		var portals = Portals.new(model, key, catalog[key], [])
		var windows := 0
		for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
			if str(mesh.name).begins_with("Shadow_"): continue
			for s in mesh.mesh.get_surface_count():
				var material := mesh.get_active_material(s) as ShaderMaterial
				var name := str(mesh.mesh.surface_get_material(s).resource_name).to_lower() if mesh.mesh.surface_get_material(s) != null else ""
				if material == null or not name.ends_with("_ab_glass"): continue
				windows += 1
				if not View.seen_through(material, key, catalog[key]):
					said = key + ": a window is not seen through"
					continue
				var clear := View.clear_glass(material) as ShaderMaterial
				if (clear.get_shader_parameter("albedo") as Color).a > 0.0: said = key + ": the glass stays dark from inside"
				NightLights.set_night(1.0)
				if float(material.get_shader_parameter("emission_energy")) < .3: said = key + ": dark from outside at night"
				if float(clear.get_shader_parameter("emission_energy")) > 0.0: said = key + ": shines at the passenger"
				NightLights.set_night(0.0)
				if float(material.get_shader_parameter("emission_energy")) > 0.0: said = key + ": lit by day"
		if windows == 0: said = key + ": no window found in the cut body"
		portals = null
		model.free()
	NightLights.set_night(kept)
	return true if said.is_empty() else said

func test_the_glow_does_not_cover_the_lit_coach():
	# (29 December 2026: a pane .82 dense that glowed at .9 stood as a white slab before the lit coach of a Humsafar.)
	var View := preload("res://game/ported_train_view.gd")
	var Portals := preload("res://game/passenger_portals.gd")
	var catalog: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/models/ported/manifest.json"))
	var kept: float = NightLights._night
	var said := ""
	for key in ["ir_humsafar_3a", "ir_tejas_cc", "ir_garibrath_3a", "ir_vistadome", "ir_ddeck", "ir_antyodaya_gs", "ir_pantry", "ir_eog", "ab2_sl", "ir_memu_dmc"]:
		NightLights.set_night(.4)   # (made in the dusk: what the pane is by day must not be taken from that moment)
		var model: Node3D = (load("res://assets/models/ported/%s.glb" % key) as PackedScene).instantiate()
		View.apply_materials(model, key, catalog[key])
		var portals = Portals.new(model, key, catalog[key], []) if not catalog[key].passengers.is_empty() else null
		var panes := {}
		for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
			if str(mesh.name).begins_with("Shadow_"): continue
			for s in mesh.mesh.get_surface_count():
				var m := mesh.get_active_material(s)
				if m == null or not m.has_meta("lit_window"): continue
				if m.has_meta("inner_pane"):
					NightLights.set_night(1.0)
					if (float(m.get_shader_parameter("emission_energy")) if m is ShaderMaterial else (m as StandardMaterial3D).emission_energy_multiplier) > 0.0: said = key + ": both sheets of a window glow"
				elif not m.has_meta("frosted"):
					panes[m] = true
					var near: Material = Fleet.with_lamps(m)
					if near == m or Fleet.with_lamps(m) != near: said = key + ": no pane of its own for a coach whose lamps are lit"
					panes[near] = true
		if panes.is_empty(): said = key + ": no lit window found"
		for m: Material in panes:
			var last := 2.0; var gave := -1.0
			for step in 21:
				NightLights.set_night(step / 20.0)
				var a: float = (m as StandardMaterial3D).albedo_color.a if m is StandardMaterial3D else (m.get_shader_parameter("albedo") as Color).a
				var light: float = a * ((m as StandardMaterial3D).emission_energy_multiplier if m is StandardMaterial3D else float(m.get_shader_parameter("emission_energy")))
				if step == 0 and (a < .6 or light > 0.0): said = "%s: %s is not dark glass by day (%.2f, %.2f)" % [key, m.resource_name, a, light]
				if step == 20 and (a > .2 or light < .05 or light > (.16 if m.has_meta("lamps_lit") else .35)): said = "%s: %s hides the lit coach (%.2f, %.2f)" % [key, m.resource_name, a, light]
				if a > last + .0001 or last - a > .12 and step > 0 and last < 1.5 or light < gave: said = "%s: %s jumps at %.2f of the night" % [key, m.resource_name, step / 20.0]
				last = a; gave = light
		portals = null
		model.free()
	NightLights.set_night(kept)
	return true if said.is_empty() else said

func test_both_sides_of_a_coach_have_glass():
	# The models' sheets all face the same way: from the left there was none (game/turned_panes.gd).
	var View := preload("res://game/ported_train_view.gd")
	var catalog: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/models/ported/manifest.json"))
	for key in ["ir_humsafar_3a", "ir_tejas_cc", "ir_garibrath_3a", "ir_vistadome", "ir_ddeck", "ir_antyodaya_gs", "ab2_sl", "ir_memu_dmc", "ir_chn_dmc", "ir_chn_tc", "ir_chn_tl"]:
		var model: Node3D = (load("res://assets/models/ported/%s.glb" % key) as PackedScene).instantiate()
		View.apply_materials(model, key, catalog[key])
		preload("res://game/passenger_portals.gd").new(model, key, catalog[key], [])
		var node := preload("res://game/turned_panes.gd").add(model, key)
		if node == null: model.free(); return key + ": no turned sheets"
		var area := {-1.0: 0.0, 1.0: 0.0}
		var body := model.find_child("Visual_BODY_PIVOT", true, false) as MeshInstance3D
		for mesh: MeshInstance3D in [body, node]:
			for s in mesh.mesh.get_surface_count():
				var m := mesh.get_active_material(s)
				if m == null or not m.has_meta("lit_window") or m.has_meta("inner_pane"): continue
				var a: Array = mesh.mesh.surface_get_arrays(s); var v: PackedVector3Array = mesh.transform * (a[Mesh.ARRAY_VERTEX] as PackedVector3Array); var i: PackedInt32Array = a[Mesh.ARRAY_INDEX]
				for t in range(0, i.size(), 3):
					var way := (v[i[t + 2]] - v[i[t]]).cross(v[i[t + 1]] - v[i[t]]) * .5
					if absf(way.x) > .8 * way.length() and signf(way.x) == signf(v[i[t]].x): area[signf(way.x)] += way.length()
		for s in node.mesh.get_surface_count():
			if node.get_active_material(s) != body.get_active_material(node.mesh.get_meta("surfaces")[s]): model.free(); return key + ": a turned sheet has another material"
			if node.mesh.surface_get_format(s) != body.mesh.surface_get_format(node.mesh.get_meta("surfaces")[s]): model.free(); return key + ": a turned sheet has another vertex format (a shader would be compiled in play)"
		model.free()
		if area[-1.0] < .6 * area[1.0] or area[1.0] < .6 * area[-1.0]: return "%s: %.1f m2 of glass on the left, %.1f on the right" % [key, area[-1.0], area[1.0]]
	return true

## Asking the renderer for a value back stops the game until the render thread has caught up: R137 did it for every coach that was
## built (found 29 December 2026). What is copied from mesh to mesh is kept in the mesh's meta.
func test_the_game_never_asks_the_renderer_for_an_instance_value():
	var found := []
	var folders := ["res://game"]
	while not folders.is_empty():
		var folder: String = folders.pop_back()
		for sub in DirAccess.get_directories_at(folder): folders.append(folder.path_join(sub))
		for file in DirAccess.get_files_at(folder):
			if file.get_extension() != "gd": continue
			var number := 0
			for line in FileAccess.get_file_as_string(folder.path_join(file)).split("\n"):
				number += 1
				if "get_instance_shader_parameter(" in line.get_slice("#", 0): found.append("%s:%d" % [folder.path_join(file), number])
	return true if found.is_empty() else "asks the renderer back: " + ", ".join(found)

func test_a_turned_sheet_and_the_shadows_know_the_open_passage():
	var View := preload("res://game/ported_train_view.gd")
	var catalog: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/models/ported/manifest.json"))
	for key in ["ir_humsafar_3a", "ir_memu_dmc"]:
		for ends in [[], [1], [-1, 1]]:
			var model: Node3D = (load("res://assets/models/ported/%s.glb" % key) as PackedScene).instantiate()
			View.apply_materials(model, key, catalog[key])
			var portal = preload("res://game/passenger_portals.gd").new(model, key, catalog[key], ends)
			var node := preload("res://game/turned_panes.gd").add(model, key)
			preload("res://game/train_shadow_shapes.gd").dress(model, key, portal)
			var want := Vector2(1 if -1 in ends else 0, 1 if 1 in ends else 0)
			var said := ""
			if node == null: said = "no turned sheets"
			elif node.get_instance_shader_parameter("passage_connected") != want: said = "the turned sheet has %s, not %s" % [node.get_instance_shader_parameter("passage_connected"), want]
			for mesh: MeshInstance3D in portal.meshes:
				if str(mesh.name).begins_with("Shadow_") and mesh.get_instance_shader_parameter("passage_connected") != want: said = "%s does not know the passage" % mesh.name
			portal = null
			model.free()
			if said != "": return "%s %s: %s" % [key, ends, said]
	return true
