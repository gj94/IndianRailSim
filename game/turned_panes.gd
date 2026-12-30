extends RefCounted
## The window glass of the gj94 stock is one sheet a pane, and the sheets of both sides of a coach face the same way in the
## models: drawn from the front only, one side of every such train had no glass at all from outside (29 December 2026). The
## sheets that face inwards are drawn once more here, turned round: a small mesh beside the body, in the body's own materials
## and vertex format, so there is no new shader and nothing is compiled for it. Made by tools/bake_turned_panes.gd.
const ROOT := "res://assets/models/ported/panes/"

static func paths(model: String) -> Array:
	return [ROOT + model + ".res"] if ResourceLoader.exists(ROOT + model + ".res") else []

## After the doorways are cut (passenger_portals.gd), before the windows are gathered. The mesh is there by then: the worker
## that prepares the materials of a model has loaded it.
static func add(model: Node3D, model_name: String) -> MeshInstance3D:
	var found := paths(model_name)
	if found.is_empty(): return null
	var mesh: ArrayMesh = load(found[0])
	var body := model.find_child(mesh.get_meta("body"), true, false) as MeshInstance3D
	if body == null: return null
	var node := MeshInstance3D.new()
	node.name = "Visual_TURNED_PANES"
	node.mesh = mesh
	node.transform = body.transform
	node.layers = body.layers
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var from: PackedInt32Array = mesh.get_meta("surfaces")
	for s in from.size(): node.set_surface_override_material(s, body.get_active_material(from[s]))
	body.get_parent().add_child(node)
	# From the body's meta, never from the renderer, which would stop the game until the render thread has caught up (R137 did,
	# for every coach that was built). The doorways' openings are not set yet here: the portal tells this sheet with the rest.
	if body.has_meta("passage_connected"): node.set_instance_shader_parameter("passage_connected", body.get_meta("passage_connected"))
	return node
