extends RefCounted
## game/fade_programs.gd: a half-seen stand-in for each new kind of thing that fades with distance.
const Fades := preload("res://game/fade_programs.gd")

func _thing(mesh: Mesh, far: float, multi: bool) -> GeometryInstance3D:
	var node: GeometryInstance3D
	if multi:
		node = MultiMeshInstance3D.new(); node.multimesh = MultiMesh.new(); node.multimesh.mesh = mesh
	else: node = MeshInstance3D.new(); node.mesh = mesh
	if far > 0.0:
		node.visibility_range_end = far; node.visibility_range_end_margin = 10.0
		node.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	return node

func test_each_kind_that_fades_gets_one_stand_in():
	var was: bool = Fades.off
	Fades.tidy(true); Fades.off = false
	var a := BoxMesh.new(); a.material = StandardMaterial3D.new()
	var b := SphereMesh.new(); b.material = ShaderMaterial.new(); b.material.shader = Shader.new()
	var top := Node3D.new(); var inner := Node3D.new(); top.add_child(inner)
	for node in [_thing(a, 100.0, true), _thing(a, 60.0, false), _thing(b, 80.0, true), _thing(SphereMesh.new(), 0.0, false)]: inner.add_child(node)
	Fades.ask(top)
	var first: int = Fades.waiting()
	var half_seen: bool = Fades._held.all(func(h): return h[1].transparency == .5 and h[1].mesh != null and not h[1].is_inside_tree())
	Fades.ask(top)
	var again: int = Fades.waiting()
	Fades.tidy(true); Fades.off = was
	var left: int = Fades.waiting()
	top.free()
	if first != 2: return "%d stand-ins for two kinds that fade" % first
	if not half_seen: return "a stand-in must be half seen, with its mesh, outside any scene"
	if again != 2: return "a kind already asked for was asked for again"
	return true if left == 0 else "stand-ins left behind"
