extends RefCounted
## The vertices of a box or cylinder without asking the renderer for them.
##
## `PrimitiveMesh.get_mesh_arrays()` makes the mesh in the renderer and reads it back: with
## the renderer on its own thread (the packaged game) the caller stands still until that
## thread has got through everything before it. A signal gantry is a hundred and fifty boxes:
## a hundred and fifty waits in one frame, 45-75 ms on the main thread as the train came
## towards a junction (24 December 2026, docs/performance.md). Each shape is read back once
## here; a box is the one-metre box, scaled.
static var _box: Array
static var _cylinders := {}
static var _mutex := Mutex.new()

## {vertices, normals, uvs, indices} of a mesh; the arrays are shared, not to be written to.
static func of(mesh: PrimitiveMesh) -> Dictionary:
	if mesh is BoxMesh and mesh.subdivide_width == 0 and mesh.subdivide_height == 0 and mesh.subdivide_depth == 0 and not mesh.flip_faces:
		return box(mesh.size)
	if mesh is CylinderMesh and not mesh.flip_faces:
		var key := [mesh.top_radius, mesh.bottom_radius, mesh.height, mesh.radial_segments, mesh.rings, mesh.cap_top, mesh.cap_bottom]
		_mutex.lock()
		if not _cylinders.has(key): _cylinders[key] = _read(mesh)
		var found: Dictionary = _cylinders[key]
		_mutex.unlock()
		return found
	return _read(mesh)

static func box(size: Vector3) -> Dictionary:
	_mutex.lock()
	if _box.is_empty(): _box = [_read(BoxMesh.new())]
	var unit: Dictionary = _box[0]
	_mutex.unlock()
	return {vertices = Transform3D(Basis.from_scale(size), Vector3.ZERO) * (unit.vertices as PackedVector3Array),
		normals = unit.normals, uvs = unit.uvs, indices = unit.indices}

static func _read(mesh: PrimitiveMesh) -> Dictionary:
	var arrays := mesh.get_mesh_arrays()
	return {vertices = arrays[Mesh.ARRAY_VERTEX], normals = arrays[Mesh.ARRAY_NORMAL], uvs = arrays[Mesh.ARRAY_TEX_UV], indices = arrays[Mesh.ARRAY_INDEX]}
