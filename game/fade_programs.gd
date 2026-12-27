extends RefCounted
## The graphics program for a thing seen half faded, asked for before it is seen
## (docs/train-hitches.md, 25 December 2026).
##
## Godot 4.7 works out which programs a mesh node needs in the first frame drawn after the node
## is made. Whether it fades with distance is told to the renderer only once the node stands in
## the scene and is shown, and the question is not asked again. Scenery is made by the builders
## long before that, so the half-seen program of every new kind of figure, animal, vehicle or
## house was missing, and the picture stood still while the graphics driver made it: 0.2 to
## 0.4 s each on an installation the driver had not seen before.
##
## For each new kind a stand-in is made here that is half seen from the start. It is never in a
## scene; one frame drawn is enough, after which the driver works in the background while the
## thing itself is still far off.
const DrawPace := preload("res://game/draw_pace.gd")
const FRAMES := 60 # drawn frames a stand-in is kept
static var _lock := Mutex.new()
static var _asked := {}       # kind -> true, for this railway
static var _held: Array = []  # [frame made, stand-in]
static var off := DisplayServer.get_name() == "headless"

## Everything under `top` that fades with distance. For a section just built, on its builder.
static func ask(top: Node) -> void:
	if off or top == null: return
	var walk: Array[Node] = [top]
	while not walk.is_empty():
		var node: Node = walk.pop_back()
		walk.append_array(node.get_children(true))
		if not node is GeometryInstance3D or not fades(node): continue
		var mesh: Mesh = node.mesh if node is MeshInstance3D else (node.multimesh.mesh if node is MultiMeshInstance3D and node.multimesh != null else null)
		if mesh == null or not _new_kind(node, mesh): continue
		DrawPace.mesh(mesh)
		var stand_in := _stand_in(node, mesh)
		_lock.lock(); _held.append([Engine.get_frames_drawn(), stand_in]); _lock.unlock()

static func fades(node: GeometryInstance3D) -> bool:
	return node.visibility_range_fade_mode == GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF and (node.visibility_range_end > 0.0 or node.visibility_range_begin > 0.0)

## A kind is a vertex layout and a shader: what the driver makes a program from.
static func _new_kind(node: GeometryInstance3D, mesh: Mesh) -> bool:
	var fresh := false
	for i in mesh.get_surface_count():
		var layout := "%d %d" % [mesh.surface_get_primitive_type(i), mesh.surface_get_format(i)] if mesh is ArrayMesh else mesh.get_class()
		var material: Material = node.material_override
		if material == null and node is MeshInstance3D: material = node.get_surface_override_material(i)
		if material == null: material = mesh.surface_get_material(i)
		for used: Material in [material, node.material_overlay]:
			while used != null:
				var shader: Object = used.shader if used is ShaderMaterial and used.shader != null else used
				var kind := "%s %d" % [layout, shader.get_instance_id()]
				_lock.lock()
				if not _asked.has(kind): _asked[kind] = true; fresh = true
				_lock.unlock()
				used = used.next_pass
	return fresh

static func _stand_in(node: GeometryInstance3D, mesh: Mesh) -> MeshInstance3D:
	var out := MeshInstance3D.new()
	# (All of it before the mesh: with the mesh the renderer makes its record.)
	out.transparency = .5
	out.material_override = node.material_override
	out.material_overlay = node.material_overlay
	out.mesh = mesh
	if node is MeshInstance3D:
		for i in mesh.get_surface_count():
			if node.get_surface_override_material(i) != null: out.set_surface_override_material(i, node.get_surface_override_material(i))
	return out

## Lets go of the stand-ins that have been seen to. Main thread, any frame.
static func tidy(all: bool = false) -> void:
	if _held.is_empty() and not all: return
	var done: Array = []
	_lock.lock()
	while not _held.is_empty() and (all or Engine.get_frames_drawn() - int(_held[0][0]) > FRAMES): done.append(_held.pop_front()[1])
	if all: _asked.clear()
	_lock.unlock()
	for stand_in: Node in done: stand_in.free()

static func waiting() -> int:
	return _held.size()
