extends RefCounted
## Buffer stop at every dead end of the track graph (a node joined by one edge).
## Rendering only: the simulation already stops trains at the node. Built from
## primitives in the style of the other permanent-way hardware: a rail-built
## stop with raked struts, a red-and-white buffer beam with two buffer heads
## at the Indian broad-gauge spacing, a stop board, and a short stub of track
## on a ballast pad beyond the end of the running rails.
const RAIL_CENTRE := (1.676 + .072) * .5
const BUFFER_SPACING := 1.956 # broad-gauge buffer centres
const BUFFER_HEIGHT := 1.105  # buffer centre above rail top
const RAIL_TOP := .5
const VISIBLE := 700.0

## Ends of `eid` that are dead ends: [{s, outward}] with s = 0 or the length.
## `graph` may be a LocalGraph, whose node lists hold only the selected edges,
## so topology is read from its source graph.
static func ends(graph, eid: String) -> Array:
	var topology = graph.get("source")
	if topology == null: topology = graph
	var edge: Dictionary = graph.edges[eid]
	var result := []
	for end in [0, 1]:
		var node: String = edge.a if end == 0 else edge.b
		if not topology.nodes.has(node) or topology.nodes[node].edges.size() != 1: continue
		# A boundary-network portal road ends at <code>_NETWORK_<lane>
		# (sim/layouts/kerala_coast.gd _boundary): the line runs on off the map
		# there, so it gets no stop.
		if node.contains("_NETWORK_"): continue
		var s: float = 0.0 if end == 0 else float(edge.length)
		var outward: Vector3 = graph.tangent(eid, s, 1) * (-1.0 if end == 0 else 1.0)
		outward.y = 0.0
		if outward.length_squared() < .000001: continue
		result.append({s = s, outward = outward.normalized(), node = node})
	return result

## Transforms (relative to `origin`) of the stops that belong to the chunk
## [start, end] of `eid`: each end is owned by exactly one chunk.
static func transforms(graph, eid: String, start: float, end: float, origin: Vector3) -> Array:
	var result := []
	var length: float = graph.edges[eid].length
	for stop in ends(graph, eid):
		var owned: bool = (stop.s == 0.0 and start <= .001) or (stop.s > 0.0 and end >= length - .001)
		if not owned: continue
		var p: Vector3 = graph.position(eid, stop.s)
		# Basis.looking_at points -Z outward; +X is the right-hand rail.
		result.append(Transform3D(Basis.looking_at(stop.outward, Vector3.UP), p - origin))
	return result

static func place(parent: Node3D, mesh: Mesh, transforms: Array) -> void:
	for t: Transform3D in transforms:
		var mi := MeshInstance3D.new()
		mi.name = "BufferStop"
		mi.mesh = mesh
		mi.transform = t
		mi.visibility_range_end = VISIBLE
		mi.visibility_range_end_margin = 20
		mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		parent.add_child(mi)

static func _material(colour: Color, metallic := 0.0, roughness := .8) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = colour; m.metallic = metallic; m.roughness = roughness
	preload("res://game/weather_soak.gd").add(m, .65 if roughness > .85 else .3)
	return m

static func _box(st: SurfaceTool, size: Vector3, centre: Vector3, basis := Basis.IDENTITY) -> void:
	var box := BoxMesh.new(); box.size = size
	st.append_from(box, 0, Transform3D(basis, centre))

## A box whose long (Y) axis runs from a to b.
static func _strut(st: SurfaceTool, a: Vector3, b: Vector3, thickness: float) -> void:
	var axis := (b - a).normalized()
	var basis := Basis(Quaternion(Vector3.UP, axis))
	_box(st, Vector3(thickness, a.distance_to(b), thickness), (a + b) * .5, basis)

## Local frame: origin on the track centre line at the end node, rail top at
## y = RAIL_TOP, -Z running outward past the end of the rails.
static func build_mesh() -> ArrayMesh:
	var parts := {}
	for kind in ["stone", "concrete", "steel", "red", "white"]:
		var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES); parts[kind] = st
	var beam_y := RAIL_TOP + BUFFER_HEIGHT
	# Ballast pad and sleepers carrying the stub of track under the stop.
	_box(parts.stone, Vector3(4.4, .24, 3.4), Vector3(0, .12, -1.7))
	for z in [-.35, -1.0, -1.65, -2.3, -2.95]:
		_box(parts.concrete, Vector3(2.75, .17, .25), Vector3(0, .235, z))
	for side in [-1.0, 1.0]:
		var x: float = side * RAIL_CENTRE
		# Stub rails continue the running rails (slight overlap hides the joint).
		_box(parts.steel, Vector3(.072, .172, 3.1), Vector3(x, RAIL_TOP - .086, -1.5))
		# Rail-built upright and a raked strut back to the stub rail.
		_box(parts.steel, Vector3(.15, beam_y - RAIL_TOP + .1, .15), Vector3(x, (beam_y + RAIL_TOP) * .5, -.32))
		_strut(parts.steel, Vector3(x, beam_y - .05, -.38), Vector3(x, RAIL_TOP + .02, -2.75), .14)
		# Bracing between upright and strut.
		_strut(parts.steel, Vector3(x, RAIL_TOP + .35, -.38), Vector3(x, beam_y - .25, -1.35), .08)
		# Buffer head on a short stock, facing the track.
		_box(parts.steel, Vector3(.16, .16, .22), Vector3(side * BUFFER_SPACING * .5, beam_y, .02))
		_box(parts.steel, Vector3(.42, .42, .06), Vector3(side * BUFFER_SPACING * .5, beam_y, .15))
	# Cross ties between the struts.
	_box(parts.steel, Vector3(RAIL_CENTRE * 2 + .14, .12, .12), Vector3(0, RAIL_TOP + .45, -1.9))
	# Buffer beam, painted in red and white bands.
	var bands := 7
	var width := 3.15
	for i in bands:
		var x := -width * .5 + width * (i + .5) / bands
		_box(parts.red if i % 2 == 0 else parts.white, Vector3(width / bands, .38, .3), Vector3(x, beam_y, -.17))
	# Stop board: a red disc-like square on a white backing above the beam.
	_box(parts.steel, Vector3(.08, .62, .08), Vector3(0, beam_y + .5, -.24))
	_box(parts.white, Vector3(.66, .66, .03), Vector3(0, beam_y + .95, -.2))
	_box(parts.red, Vector3(.5, .5, .03), Vector3(0, beam_y + .95, -.18))
	var mesh := ArrayMesh.new()
	var finish := {
		stone = _material(Color(.47, .46, .43), 0.0, .96),
		concrete = _material(Color(.64, .63, .60), 0.0, .9),
		steel = _material(Color(.30, .28, .26), .45, .7),
		red = _material(Color(.66, .09, .07), 0.0, .62),
		white = _material(Color(.88, .87, .82), 0.0, .62)}
	for kind in parts:
		var st: SurfaceTool = parts[kind]
		st.index()
		st.commit(mesh)
		mesh.surface_set_material(mesh.get_surface_count() - 1, finish[kind])
	return mesh
