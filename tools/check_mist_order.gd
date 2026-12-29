extends "res://tools/check_track_edges.gd"
## Whether everything that stands on the land is drawn before the mist (docs/ground-mist.md "How it is drawn"):
##   <godot> --headless --path . --script res://tools/check_mist_order.gd -- "--at=between:KYJ-OCR;SRTL"
## Lists every material round the places that is drawn among the transparent things, with its priority. One with alpha to coverage
## (a leaf, a railing, a far tree: it writes depth) and not LEAVES_FIRST is a fault: mist would lie behind it.
const Mist := preload("res://game/ground_mist.gd")
var seen := {}

func _check(_place: Dictionary,_placed: Array,_walker) -> void:_walk(root)

func _walk(node: Node) -> void:
	if node is GeometryInstance3D:
		var mats:=[node.material_override,node.material_overlay];var mesh: Mesh=null
		if node is MultiMeshInstance3D and node.multimesh!=null:mesh=node.multimesh.mesh
		elif node is MeshInstance3D:
			mesh=node.mesh
			for i in node.get_surface_override_material_count():mats.append(node.get_surface_override_material(i))
		if mesh!=null and node.material_override==null:
			for i in mesh.get_surface_count():mats.append(mesh.surface_get_material(i))
		for m in mats:
			if m!=null and not seen.has(m):seen[m]=true;_one(m,node)
	for child in node.get_children():_walk(child)

func _one(m: Material,node: Node) -> void:
	var name:="";var clear:=false;var covers:=false
	if m is ShaderMaterial:
		var code:=_code(m.shader.code,0);name=m.shader.resource_path.get_file()
		covers="alpha_to_coverage" in code
		clear=covers or "blend_add" in code or "blend_sub" in code or "blend_mul" in code or "hint_screen_texture" in code or "hint_depth_texture" in code or "depth_draw_never" in code or (RegEx.create_from_string("\\bALPHA\\s*[*+-]?=").search(code)!=null and not "ALPHA_SCISSOR_THRESHOLD" in code)
	elif m is BaseMaterial3D:
		name="standard "+(m.resource_name if m.resource_name!="" else m.resource_path.get_file())
		covers=m.alpha_antialiasing_mode!=BaseMaterial3D.ALPHA_ANTIALIASING_OFF and m.transparency in [BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR,BaseMaterial3D.TRANSPARENCY_ALPHA_HASH]
		clear=covers or m.transparency in [BaseMaterial3D.TRANSPARENCY_ALPHA,BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS] or m.blend_mode!=BaseMaterial3D.BLEND_MODE_MIX
	if not clear:return
	var key:="%s, priority %d, %s" % [name,m.render_priority,"alpha to coverage" if covers else "see-through"]
	if seen.has(key):return
	seen[key]=true
	var fault: bool=covers and m.render_priority!=Mist.LEAVES_FIRST;bad+=int(fault)
	print("MISTORDER %s%s (%s)" % ["FAULT " if fault else "",key,node.name])

func _code(code: String,deep: int) -> String:
	if deep>4:return code
	for found in RegEx.create_from_string("#include \"([^\"]+)\"").search_all(code):
		var part=load(found.get_string(1))
		if part!=null:code+=_code(part.code,deep+1)
	return code
