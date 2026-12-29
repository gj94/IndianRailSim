extends RefCounted
## The orange and grey Vande Bharat (docs/vb-orange.md): the blue train's own cars, dressed.
##
## The models, their shadows, doors, seats, cab and sounds are the blue train's. What differs is
## put on each car as it is built (game/ported_train_view.gd):
##  - letter(): the train's lettering and marks, one small mesh a car (vb_orange_marks.glb),
##  - paint(): a twin of each material that looks different, with the colours of
##    game/shaders/vb_orange_paint.gdshaderinc laid over the authored finish before the wear and
##    the rain. The blue train's materials are never touched; a twin is made once per material.
## Where the paint lies on each car is in orange_vande_bharat.json, which the pictures of
## tools/blender/vb_orange_scene.py read as well. Presentation only.
const MARKS := "res://assets/models/ported/vb_orange_marks.glb"
const DATA := "res://game/orange_vande_bharat.json"
const INCLUDE := "#include \"res://game/shaders/vb_orange_paint.gdshaderinc\"\n"
const MARKS_SHADER := preload("res://game/shaders/vb_orange_marks.gdshader")
const CLOSING := " AO = train_ambient_visibility(COLOR.rg);"

const OUTSIDE_UNIFORMS := """
uniform vec4 vbo_panel;
uniform vec4 vbo_cab;
uniform vec2 vbo_doors;
uniform float vbo_mode = 0.0;
"""
const OUTSIDE := """
 {
  float vbo_px=max(length(dFdx(author_position)),length(dFdy(author_position)));
  vec3 vbo_finish;
  vec3 vbo_colour=vb_orange_outside(author_position,author_normal,vbo_panel,vbo_cab,vbo_doors,vbo_px,vbo_finish);
  if(vbo_mode<1.5) {
   if(vb_orange_unlettered(author_position)>.5) discard;
   if(vbo_mode>.5) {
    if(author_position.x>11.70 && abs(author_position.y)<.30) discard;
    vbo_colour=mix(vbo_colour,vec3(.62,.62,.60),vb_orange_notice(author_position));
   }
  }
  if(vbo_finish.z>.5 && vb_orange_reaches(author_position,vbo_mode,vbo_cab)>.5) {
   ALBEDO=vbo_colour; ROUGHNESS=vbo_finish.x; METALLIC=vbo_finish.y;
  }
 }
"""
const INSIDE_UNIFORMS := """
uniform vec4 vbo_seats;
uniform float vbo_part = 0.0;
"""
const INSIDE := """
 {
  float vbo_px=max(length(dFdx(author_position)),length(dFdy(author_position)));
  vec3 vbo_finish;
  vec3 vbo_colour=vb_orange_inside(author_position,author_normal,vbo_part,vbo_seats,vbo_px,vbo_finish);
  ALBEDO=mix(ALBEDO,vbo_colour,vbo_finish.y); ROUGHNESS=mix(ROUGHNESS,vbo_finish.x,vbo_finish.y);
  NORMAL=normalize(mix(NORMAL,vbo_normal,vbo_finish.y*vbo_finish.z));
 }
"""

static var _data := {}
static var _twins := {}     # material -> its orange twin
static var _shaders := {}   # [shader, inside] -> the shader with the paint in it
static var _marks := {}     # model -> {mesh, material}
static var _lock := Mutex.new()

static func data() -> Dictionary:
	_lock.lock()
	if _data.is_empty(): _data = JSON.parse_string(FileAccess.get_file_as_string(DATA))
	_lock.unlock()
	return _data

## The authored role of a material: its name without the model's.
static func role(material_name: String, model: String) -> String:
	return material_name.trim_prefix(model + "_")

## Hangs the lettering and marks on a car whose materials are in place, before the door
## cut-outs are made (they cut the marks beside a doorway too).
static func letter(model: Node3D, key: String) -> void:
	_lock.lock()
	var made = _marks.get(key)
	if made == null:
		made = _make_marks(model, key)
		_marks[key] = made
	_lock.unlock()
	if made.is_empty(): return
	var node := MeshInstance3D.new()
	node.name = "OrangeMarks"
	node.mesh = made.mesh
	node.set_surface_override_material(0, made.material)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	node.visibility_range_end = 400.0
	model.add_child(node)

static func _make_marks(model: Node3D, key: String) -> Dictionary:
	var scene: Node3D = (load(MARKS) as PackedScene).instantiate()
	var part := scene.find_child("Marks_" + key, true, false) as MeshInstance3D
	var out := {}
	# The frame and the wear of the car's own body, as lettering (stock_wear.gd).
	var body: ShaderMaterial = null
	var node := model.find_child("Visual_BODY", true, false) as MeshInstance3D
	if node != null:
		for s in node.mesh.get_surface_count():
			var material := node.get_active_material(s)
			if material is ShaderMaterial and role(material.resource_name, key) == "VB02_white": body = material
	if part != null and body != null:
		var material := ShaderMaterial.new()
		material.resource_name = key + "_VB_orange_lettering"
		material.shader = MARKS_SHADER
		for name in ["author_from_mesh", "stock_frame", "stock_box", "stock_age", "train_wet_outside"]:
			var value = body.get_shader_parameter(name)
			if value != null: material.set_shader_parameter(name, value)
		material.set_shader_parameter("stock_part", preload("res://game/stock_wear.gd").LETTERING)
		material.set_meta("optical_glass", false)
		out = {mesh = part.mesh, material = material}
	scene.free()
	return out

## Gives every surface that differs its orange twin. After passenger_portals.gd.
static func paint(model: Node3D, key: String) -> void:
	var rules: Dictionary = data().materials
	var car: Dictionary = data().cars[key]
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if str(mesh.name).begins_with("Shadow_") or mesh.mesh == null: continue
		for s in mesh.mesh.get_surface_count():
			var source := mesh.get_active_material(s) as ShaderMaterial
			if source == null: continue
			var rule = rules.get(role(source.resource_name, key))
			if rule == null: continue
			_lock.lock()
			var twin = _twins.get(source)
			if twin == null:
				twin = _twin(source, rule, car, mesh, key)
				_twins[source] = twin
			_lock.unlock()
			mesh.set_surface_override_material(s, twin)

static func _twin(source: ShaderMaterial, rule: Dictionary, car: Dictionary, mesh: MeshInstance3D, key: String) -> ShaderMaterial:
	var from := source
	if rule.has("as"):
		# Executive upholstery: the same cloth as the chair car's, woven by the shader of the
		# headrest linen beside it (one graph draws both, only the colour differs).
		for s in mesh.mesh.get_surface_count():
			var other := mesh.get_active_material(s) as ShaderMaterial
			if other != null and role(other.resource_name, key) == "VB02_INT_Powder_blue_headrest_linen": from = other
		if from == source: return source
	var twin: ShaderMaterial = preload("res://game/material_copy.gd").of(from)
	twin.resource_name = source.resource_name
	if rule.has("as") or rule.has("colour"):
		# (A copy of the numbers: the array is the blue train's own, and its executive headrests turned royal blue.)
		var values: PackedFloat32Array = (from.get_shader_parameter("source_values") as PackedFloat32Array).duplicate()
		var at := 7 if rule.has("as") else 0
		var colour: Array = data().cloth if rule.has("as") else rule.colour
		for i in 3: values[at + i] = colour[i]
		twin.set_shader_parameter("source_values", values)
		return twin
	var inside := rule.has("inside")
	twin.shader = painted(source.shader, inside)
	if inside:
		twin.set_shader_parameter("vbo_seats", _vector(car.seats))
		twin.set_shader_parameter("vbo_part", float(rule.inside))
	else:
		twin.set_shader_parameter("vbo_panel", _vector(car.panel))
		twin.set_shader_parameter("vbo_cab", Vector4(car.cab[0], car.cab[1], car.cab[2], car.stripes))
		twin.set_shader_parameter("vbo_doors", Vector2(car.doors[0], car.doors[1]))
		twin.set_shader_parameter("vbo_mode", float(rule.outside))
	return twin

static func _vector(v: Array) -> Vector4:
	return Vector4(v[0], v[1], v[2], v[3])

## A generated train shader with the orange paint laid over its finish, one for each source.
static func painted(source: Shader, inside: bool) -> Shader:
	var name := [source, inside]
	if _shaders.has(name): return _shaders[name]
	var code := source.code
	assert(code.count(CLOSING) == 1 and code.contains("void vertex() {") and code.contains("void fragment() {"), "A train shader of another form: " + source.resource_path)
	code = code.replace("void vertex() {", INCLUDE + (INSIDE_UNIFORMS if inside else OUTSIDE_UNIFORMS) + "void vertex() {")
	if inside: code = code.replace("void fragment() {", "void fragment() {\n vec3 vbo_normal=NORMAL;")
	code = code.replace(CLOSING, (INSIDE if inside else OUTSIDE) + CLOSING)
	var shader := Shader.new()
	shader.code = code
	_shaders[name] = shader
	return shader
