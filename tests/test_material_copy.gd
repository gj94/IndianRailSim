extends RefCounted
## game/material_copy.gd: a copied material keeps every setting. Material.duplicate() drops the transforms.
const Copy := preload("res://game/material_copy.gd")
const View := preload("res://game/ported_train_view.gd")
const Portals := preload("res://game/passenger_portals.gd")
const Orange := preload("res://game/orange_vande_bharat.gd")

## What the copy is meant to change, everything else must be the source's.
const OWN := {"portals": ["passenger_from_mesh", "passenger_vertical", "passenger_door_half", "passage_low", "passage_high", "passage_count"],
	"orange": ["source_values"], "inside": ["onboard_glass", "albedo", "emission_energy", "window_glow"]}

static func _materials(model: Node3D) -> Dictionary:
	var out := {}
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh == null: continue
		for s in mesh.mesh.get_surface_count():
			var material := mesh.get_active_material(s) as ShaderMaterial
			if material != null and material.shader != null: out["%s/%d" % [model.get_path_to(mesh), s]] = material
	return out

static func _names(material: ShaderMaterial) -> Array: return material.shader.get_shader_uniform_list().map(func(u): return u.name)

## The settings as they are now: a careless copy takes them from the source too, so they are noted before.
static func _noted(of_these: Dictionary) -> Dictionary:
	var out := {}
	for at: String in of_these:
		var values := {}
		for name: String in _names(of_these[at]):
			values[name] = of_these[at].get_shader_parameter(name)
			# (An array is handed out itself, not a copy: a change to it would change what is noted here too.)
			if typeof(values[name]) >= TYPE_ARRAY: values[name] = values[name].duplicate()
		out[at] = values
	return out

static func _differs(noted: Dictionary, to: ShaderMaterial, own: Array) -> String:
	for name: String in noted:
		if name in own or noted[name] == null: continue
		var a = noted[name]; var b = to.get_shader_parameter(name)
		if typeof(a) != typeof(b) or a != b: return "%s: %s was %s, the copy has %s" % [to.resource_name, name, str(a).left(80), str(b).left(80)]
	return ""

func test_every_vehicle_keeps_its_settings_through_the_doorways_and_the_paints():
	var catalog: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/models/ported/manifest.json"))
	var compared := 0
	for key: String in catalog:
		if not ResourceLoader.exists("res://assets/models/ported/%s.glb" % key) or not catalog[key].has("passengers"): continue
		var spec: Dictionary = catalog[key]
		var model: Node3D = (load("res://assets/models/ported/%s.glb" % key) as PackedScene).instantiate()
		View.apply_materials(model, key, spec)
		var plain := _materials(model); var plain_noted := _noted(plain)
		if not spec.passengers.is_empty(): Portals.new(model, key, spec, [])
		var cut := _materials(model); var cut_noted := _noted(cut); var said := ""
		for at: String in plain:
			if said.is_empty() and cut.has(at): said = _differs(plain_noted[at], cut[at], OWN.portals); compared += 1
			if said.is_empty() and View.seen_through(cut[at], key, spec): said = _differs(cut_noted[at], View.clear_glass(cut[at]), OWN.inside)
		if said.is_empty() and Orange.data().cars.has(key):
			Orange.paint(model, key)
			var painted := _materials(model)
			for at: String in cut:
				# (The executive cloth is another cloth's shader on purpose: only where it lies must be right.)
				var own: Array = OWN.orange if painted[at].shader.code.contains("vb_orange_") or painted[at] == cut[at] else _names(cut[at]).filter(func(n): return StringName(n) not in Copy.TRANSFORMS)
				if said.is_empty() and painted.has(at): said = _differs(cut_noted[at], painted[at], own); compared += 1
				if said.is_empty(): said = _differs(cut_noted[at], cut[at], [])
				if not said.is_empty(): said = "painting: " + said; break
		model.free()
		if not said.is_empty(): return "%s, %s" % [key, said]
	return true if compared > 2000 else "only %d compared" % compared

func test_a_copy_has_the_transforms_and_a_plain_material_copies_too():
	var shader := Shader.new(); shader.code = "shader_type spatial;\nuniform mat4 author_from_mesh;\nvoid fragment() { ALBEDO = author_from_mesh[3].xyz; }"
	var source := ShaderMaterial.new(); source.shader = shader
	var place := Transform3D(Basis.from_euler(Vector3(.1, .2, .3)), Vector3(1, 2, 3)); source.set_shader_parameter("author_from_mesh", place)
	if (Copy.of(source) as ShaderMaterial).get_shader_parameter("author_from_mesh") != place: return "the copy has no transform"
	if source.get_shader_parameter("author_from_mesh") != place: return "the source lost its transform"
	return Copy.of(StandardMaterial3D.new()) is StandardMaterial3D
