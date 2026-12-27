extends RefCounted
## Thinner windscreen stone guards on the gj94 locomotives.
##
## The models' guards are 12 mm square bars (22 mm frames). From the driver's
## seat, 0.7-1 m behind them, each bar hides about a degree of the view and the
## grid reads as a cage. Every bar is kept, at a third of its thickness, which is
## closer to the rod and mesh guards of the real locomotives. The source models
## are not changed: the body mesh's guard surface is hidden and a thinned copy
## drawn in its place, built once per model.
##
## The WAP-4 and the WAP-5 (BARS) have no net but upright bars with two cross bars in a plain
## frame (docs/cabs/wap4.md, docs/cabs/wap5.md), the WDP-4s one. These are made from the numbers below, in the
## plane and outline of the model's net: nothing is read from its mesh, and the shapes the
## build keeps (game/train_shapes.gd) are not asked. Drawn 5 mm thick, about a third of a
## degree from the seat: a little finer than the WAP-7's bars look from its own.
const BARS := {
	# middle and width of a window's net; its foot and head: height and distance from the middle of the locomotive
	"ir_wap4": {middle = .68, width = 1.18, foot = Vector2(2.970, 8.7484), head = Vector2(3.670, 8.6211), upright = 14},
	"ir_wap5": {middle = .70, width = 1.26, foot = Vector2(2.690, 8.4311), head = Vector2(3.490, 8.0942), upright = 14},
	# The WDP-4s (docs/cabs/wdp4.md): one cross bar near the foot. The WDP-4 and WDP-4B have one cab, and no net in their
	# models: theirs hang on the body beside nothing, painted as its black parts.
	"ir_wdp4": {middle = .68, width = 1.27, foot = Vector2(3.020, 8.766), head = Vector2(3.940, 8.387), upright = 14, cross = [.11], ends = [-1.0]},
	"ir_wdp4b": {middle = .715, width = 1.37, foot = Vector2(3.020, 8.766), head = Vector2(3.940, 8.387), upright = 14, cross = [.11], ends = [-1.0]},
	"ir_wdp4d": {middle = .715, width = 1.37, foot = Vector2(3.020, 10.630), head = Vector2(3.940, 10.251), upright = 14, cross = [.11]},
}
const BAR := .0050     # thickness of a bar
const EDGE := .0076    # of the frame, as the thinned net's
const KEEP := 0.34
const Shapes := preload("res://game/train_shapes.gd")
const MATERIAL_SUFFIX := "_AB_Mesh"
static var _thin := {}
static var _bars := {}
static var _hidden: ShaderMaterial

static func apply(model: Node3D) -> void:
	for body: MeshInstance3D in model.find_children("Visual_BODY_PIVOT*", "MeshInstance3D", true, false):
		if body.mesh == null: continue
		_without_net(body)
		for surface in body.mesh.get_surface_count():
			var source := body.mesh.surface_get_material(surface)
			if source == null or not source.resource_name.ends_with(MATERIAL_SUFFIX): continue
			var bars_of := source.resource_name.trim_suffix(MATERIAL_SUFFIX)
			if BARS.has(bars_of):
				if not _bars.has(bars_of): _bars[bars_of] = bars(BARS[bars_of])
				_stand(body, surface, _bars[bars_of]); continue
			var key := "%s:%d" % [body.mesh.resource_path if not body.mesh.resource_path.is_empty() else str(body.mesh.get_instance_id()), surface]
			if not _thin.has(key):
				var kept = Shapes.of("guards").get(key) # as the build left it, or worked out here
				_thin[key] = thinned(body.mesh, surface) if kept == null else (Shapes.mesh_of(kept) if not kept.is_empty() else null)
			if _thin[key] == null: continue
			_stand(body, surface, _thin[key])

## Bars for a body whose model has no net to put them in the place of.
static func _without_net(body: MeshInstance3D) -> void:
	var paint := -1; var key := ""
	for surface in body.mesh.get_surface_count():
		var source := body.mesh.surface_get_material(surface)
		if source == null: continue
		if source.resource_name.ends_with(MATERIAL_SUFFIX): return
		if source.resource_name.ends_with("_AB_Black"): paint = surface; key = source.resource_name.trim_suffix("_AB_Black")
	if not BARS.has(key): return
	if not _bars.has(key): _bars[key] = bars(BARS[key])
	_guard(body, body.get_active_material(paint), _bars[key])

## The guard's own node on the body, whose net is hidden.
static func _stand(body: MeshInstance3D, surface: int, mesh: Mesh) -> void:
	_guard(body, body.get_active_material(surface), mesh)
	body.set_surface_override_material(surface, _hide())

static func _guard(body: MeshInstance3D, material: Material, mesh: Mesh) -> void:
	var guard := MeshInstance3D.new()
	guard.name = "StoneGuards"
	guard.mesh = mesh
	guard.material_override = material
	guard.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	guard.layers = body.layers
	body.add_child(guard)

## Upright bars, two cross bars (or as `cross` says), a frame with rounded corners and four feet, before
## each windscreen: of both ends, or of those in `ends`.
static func bars(of: Dictionary) -> ArrayMesh:
	var made := SurfaceTool.new(); made.begin(Mesh.PRIMITIVE_TRIANGLES)
	var foot: Vector2 = of.foot; var head: Vector2 = of.head; var half: float = of.width * .5
	var count: int = of.upright
	for end: float in of.get("ends", [-1.0, 1.0]):
		for side: float in [-1.0, 1.0]:
			# A place in the net's plane: across from the window's middle, and 0..1 from foot to head.
			var at := func(across: float, up: float) -> Vector3:
				var p := foot.lerp(head, up); return Vector3(side * of.middle + across, p.x, end * p.y)
			for i in count:
				var x: float = -half + of.width * (i + 1) / (count + 1.0)
				_rod(made, [at.call(x, 0.0), at.call(x, 1.0)], BAR)
			for up: float in of.get("cross", [.1, .9]): _rod(made, [at.call(-half, up), at.call(half, up)], BAR)
			var ring := []; var tall := foot.distance_to(head); var r := .045
			for corner: Array in [[half - r, tall - r, 0.0], [-half + r, tall - r, 90.0], [-half + r, r, 180.0], [half - r, r, 270.0]]:
				for k in 5:
					var a := deg_to_rad(float(corner[2]) + 22.5 * k)
					ring.append(at.call(corner[0] + r * cos(a), (corner[1] + r * sin(a)) / tall))
			ring.append(ring[0]); _rod(made, ring, EDGE)
			for x: float in [-half, half]:
				for up: float in [.12, .88]:
					var p: Vector3 = at.call(x, up); _rod(made, [p, p - Vector3(0, 0, end * .072)], EDGE)      # the body stands 50 to 70 mm behind
	made.index()      # (game/cab_glass.gd reads what stands before a windscreen by its triangles)
	return made.commit()

## A round bar along a line of points, six-sided; its ends run into what it is fixed to.
static func _rod(made: SurfaceTool, line: Array, thick: float) -> void:
	var closed: bool = line[0].is_equal_approx(line[-1]); var n := line.size(); var rows := []
	for i in n:
		var before: Vector3 = line[i - 1] if i > 0 else (line[n - 2] if closed else line[0])
		var after: Vector3 = line[i + 1] if i < n - 1 else (line[1] if closed else line[i])
		var along := (after - before).normalized()
		var across := along.cross(Vector3.BACK if absf(along.z) < .7 else Vector3.RIGHT).normalized()
		var out := along.cross(across); var row := []
		for k in 6: row.append(across * cos(TAU * k / 6.0) + out * sin(TAU * k / 6.0))
		rows.append(row)
	for i in n - 1:
		for k in 6:
			var j := (k + 1) % 6
			for c: Array in [[i, k], [i + 1, j], [i, j], [i, k], [i + 1, k], [i + 1, j]]:
				var normal: Vector3 = rows[c[0]][c[1]]
				made.set_normal(normal); made.set_uv(Vector2.ZERO); made.add_vertex(line[c[0]] + normal * thick * .5)

## The surface's bars, each shrunk about its own axis. Null if the surface is
## not a set of separate bars (then it is left as it is).
static func thinned(mesh: Mesh, surface: int) -> ArrayMesh:
	var arrays := mesh.surface_get_arrays(surface)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	if vertices.is_empty() or indices.is_empty(): return null
	# Faces do not share vertices (flat shading), so join them by position first.
	var welded := {}
	var canonical := PackedInt32Array(); canonical.resize(vertices.size())
	for i in vertices.size():
		var cell := Vector3i(roundi(vertices[i].x * 2000.0), roundi(vertices[i].y * 2000.0), roundi(vertices[i].z * 2000.0))
		if not welded.has(cell): welded[cell] = welded.size()
		canonical[i] = welded[cell]
	var parent := PackedInt32Array(); parent.resize(welded.size())
	for i in parent.size(): parent[i] = i
	for t in range(0, indices.size() - 2, 3):
		var a := _root(parent, canonical[indices[t]])
		parent[_root(parent, canonical[indices[t + 1]])] = a
		parent[_root(parent, canonical[indices[t + 2]])] = a
	var bars := {}
	for i in vertices.size():
		var bar := _root(parent, canonical[i])
		if not bars.has(bar): bars[bar] = PackedInt32Array()
		bars[bar].append(i)
	var moved := vertices.duplicate()
	for bar: int in bars:
		var members: PackedInt32Array = bars[bar]
		if members.size() > 64: return null # one welded lattice, not separate bars
		var centre := Vector3.ZERO
		for i in members: centre += vertices[i]
		centre /= members.size()
		# The bar's axis: the direction between its two most distant corners.
		var axis := Vector3.ZERO; var longest := 0.0
		for i in members:
			for j in members:
				var span := vertices[i].distance_squared_to(vertices[j])
				if span > longest:
					longest = span; axis = vertices[j] - vertices[i]
		if longest < .000001: continue
		axis = axis.normalized()
		for i in members:
			var offset := vertices[i] - centre
			var along := axis * offset.dot(axis)
			moved[i] = centre + along + (offset - along) * KEEP
	arrays[Mesh.ARRAY_VERTEX] = moved
	var result := ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return result

static func _root(parent: PackedInt32Array, index: int) -> int:
	while parent[index] != index:
		parent[index] = parent[parent[index]]
		index = parent[index]
	return index

static func _hide() -> ShaderMaterial:
	if _hidden == null:
		var shader := Shader.new()
		shader.code = "shader_type spatial;\nrender_mode unshaded, shadows_disabled;\nvoid vertex() { POSITION = vec4(2.0, 2.0, 2.0, 1.0); }\nvoid fragment() { discard; }\n"
		_hidden = ShaderMaterial.new()
		_hidden.shader = shader
	return _hidden
