extends RefCounted
## Track wear (docs/track-wear.md, game/track_wear.gd): colours only, never geometry.
const Track := preload("res://game/track_view.gd")
const Wear := preload("res://game/track_wear.gd")
const SHADERS := ["res://game/shaders/track_ballast.gdshader","res://game/shaders/track_concrete.gdshader",
	"res://game/shaders/track_rail.gdshader","res://game/shaders/track_shoulder.gdshader"]

## A (buffer) --e0-- S (switch) --e1 (normal)-- B, --e2 (reverse)-- C
static func _graph() -> TrackGraph:
	var g := TrackGraph.new()
	g.add_node("A",Vector3(0,0,0));g.add_node("S",Vector3(100,0,0))
	g.add_node("B",Vector3(300,0,0));g.add_node("C",Vector3(300,0,20))
	g.add_edge("e0","A","S");g.add_edge("e1","S","B");g.add_edge("e2","S","C",[Vector3(150,0,20)])
	g.add_switch("S","e0","e1","e2")
	return g

static func _materials() -> Dictionary:
	var m := {}
	for kind in ["ballast","concrete","rail","shoulder","hardware","fittings","stone"]: m[kind]=ShaderMaterial.new()
	return m

## Records every instanced batch (a headless MultiMesh keeps no transforms or colours).
class Recorder extends "res://game/track_view.gd":
	var placed := []
	func _instances(mesh: Mesh, transforms: Array, parent: Node3D, material: Material, label: String, distance: float, colors: Array = []) -> void:
		placed.append([label,transforms.duplicate(),colors.duplicate()])
		super(mesh,transforms,parent,material,label,distance,colors)

## The permanent way of the whole little graph, built as a geographic chunk builds it.
static func _build(worn: bool) -> Node3D:
	var before := OS.get_environment("TRAIN_GAME_NO_TRACK_WEAR")
	OS.set_environment("TRAIN_GAME_NO_TRACK_WEAR","" if worn else "1")
	preload("res://game/track_detail.gd").prepare()
	var t := Recorder.new()
	t.graph = _graph()
	t.root = Node3D.new()
	t.materials = _materials()
	t.sleeper = t._sleeper_mesh();t.bearer = t._sleeper_mesh(true);t.fastening = t._fastening_mesh()
	t.stone = t._stone_mesh();t.fishplate = t._fishplate_mesh();t.single_fishplate = t._fishplate_mesh(true)
	t._find_junctions()
	for eid in t.graph.edges:
		var length: float = t.graph.edges[eid].length
		for chunk in ceili(length/Track.CHUNK):
			t._build_chunk(eid,chunk*Track.CHUNK,minf(length,(chunk+1)*Track.CHUNK))
	t._build_check_rails()
	t._build_points()
	OS.set_environment("TRAIN_GAME_NO_TRACK_WEAR",before)
	t.root.set_meta("placed",t.placed);t.root.set_meta("track",t)
	return t.root

static func _meshes(root: Node, label: String) -> Array:
	var out := []
	for node in root.find_children(label,"MeshInstance3D",true,false): out.append((node as MeshInstance3D).mesh)
	return out

func test_running_lines_loops_and_sidings_are_told_apart():
	var main := Wear.use_of("EZP_TUVR_M2",{speed_limit=110/3.6})
	var loop := Wear.use_of("TUVR_P3",{speed_limit=35/3.6})
	var ladder := Wear.use_of("KTYM_LADDER_LD0",{speed_limit=25/3.6})
	var siding := Wear.use_of("X_SIDING1",{speed_limit=15/3.6})
	var depot := Wear.use_of("CLT_DEPOT_RD_ROAD1",{speed_limit=30/3.6})
	if main!=1.0:return "A running line must be fully used: %s" % main
	if not (loop<.6 and ladder<loop and siding<ladder and depot<=.1):
		return "Loops, ladders, sidings and depot roads must be less used in turn: %s %s %s %s" % [loop,ladder,siding,depot]
	return true

func test_trains_stand_in_the_middle_of_platform_roads():
	var road := {length=1040.0,a="TUVR_LD",b="TUVR_RD"}
	if not Wear.platform_road("TUVR_P3") or Wear.platform_road("EZP_TUVR_M2") or Wear.platform_road("X_PUMP"):
		return "Platform roads are <CODE>_P<n>"
	if Wear.standing("TUVR_P1",road,520.0)<.99:return "Middle of a platform road not stood on"
	if Wear.standing("TUVR_P1",road,20.0)>.01:return "Platform road ends count as standing"
	var plain := {length=900.0,a="EZP_TUVR_M1",b="EZP_TUVR_M2"}
	if Wear.standing("EZP_TUVR_M2",plain,450.0)!=0.0:return "Plain line counts as standing"
	var approach := {length=900.0,a="EZP_TUVR_M2",b="TUVR_LM"}
	if Wear.standing("EZP_TUVR_M3",approach,850.0)<=0.0 or Wear.standing("EZP_TUVR_M3",approach,300.0)!=0.0:
		return "Braking for a station marks only the last few hundred metres"
	return true

## Colours change, positions never: the bed, rails, tongues, sleepers, clips and stones are
## exactly where they were with the wear switched off, and so are the joints' gaps.
func test_wear_moves_no_vertex_and_no_sleeper():
	var on := _build(true)
	var off := _build(false)
	var result = true
	for label in ["Ballast","Formation","Rails","MachinedTongue","CrossingCheckRail"]:
		var a := _meshes(on,label)
		var b := _meshes(off,label)
		if a.size()!=b.size() or (a.is_empty() and label in ["Ballast","Rails","MachinedTongue"]):
			result = "%s count differs or is empty: %d %d" % [label,a.size(),b.size()];break
		for i in a.size():
			if (a[i] as ArrayMesh).get_faces()!=(b[i] as ArrayMesh).get_faces():result = label+" geometry moved";break
		if result is String:break
	if result is bool:
		var a: Array = on.get_meta("placed")
		var b: Array = off.get_meta("placed")
		if a.size()!=b.size() or a.is_empty():result = "Instanced batches differ: %d %d" % [a.size(),b.size()]
		else:
			for i in a.size():
				if a[i][0]!=b[i][0] or a[i][1]!=b[i][1]:result = "%s moved or changed in number" % a[i][0];break
	on.free();off.free()
	return result

func test_wear_off_restores_the_old_colours():
	var off := _build(false)
	var result = true
	for batch: Array in off.get_meta("placed"):
		if not (batch[2] as Array).is_empty():result = "%s given wear colours with the wear off" % batch[0]
	for mesh: ArrayMesh in _meshes(off,"Ballast"):
		var arrays := mesh.surface_get_arrays(0)
		if arrays[Mesh.ARRAY_TEX_UV2]!=null:result = "Ballast has UV2 with the wear off"
	off.free()
	return result

func test_the_same_chunk_wears_the_same_every_build():
	var a := _build(true)
	var b := _build(true)
	var result = true
	var ma := _meshes(a,"Ballast")
	var mb := _meshes(b,"Ballast")
	for i in ma.size():
		var ca: PackedColorArray = (ma[i] as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_COLOR]
		var cb: PackedColorArray = (mb[i] as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_COLOR]
		if ca!=cb:result = "Ballast colours differ between builds";break
	var pa: Array = a.get_meta("placed")
	var pb: Array = b.get_meta("placed")
	var seeds := {}
	for i in pa.size():
		if pa[i][2]!=pb[i][2]:result = "%s colours differ between builds" % pa[i][0];break
		if pa[i][0] in ["Sleepers","TurnoutBearers"]:
			if (pa[i][2] as Array).size()!=(pa[i][1] as Array).size():result = pa[i][0]+" lack a colour each";break
			for c: Color in pa[i][2]: seeds[snappedf(c.b,.01)] = true
	if result is bool and seeds.size()<20:result = "Sleeper seeds barely vary: %d" % seeds.size()
	a.free();b.free()
	return result

## The fouling mark stands where the two roads' centres are 4265 mm apart, midway between them.
func test_fouling_mark_between_the_roads_at_4265_mm():
	var t := Track.new()
	t.graph = _graph()
	var sw: Dictionary = t.graph.switches["S"]
	var mark := t.fouling_point("S",sw)
	if mark.is_empty():return "No fouling point found"
	var p: Vector3 = mark.position
	if p.x<110.0 or p.x>200.0:return "Fouling point not beyond the switch: %s" % p
	if absf(p.z-Track.FOULING_CENTRES*.5)>.25:return "Fouling point not midway at 4265 mm: %s" % p
	var on := _build(true)
	var off := _build(false)
	var with: int = (_meshes(on,"PointMachine")[0] as ArrayMesh).get_faces().size()
	var without: int = (_meshes(off,"PointMachine")[0] as ArrayMesh).get_faces().size()
	on.free();off.free()
	if with<=without:return "Fouling mark not drawn in the point machine's batch"
	return true

## Shaders: one switch, arithmetic noise, no per-instance storage, few added lookups.
func test_track_shaders_share_the_wear_switch():
	var include := FileAccess.get_file_as_string("res://game/shaders/track_wear.gdshaderinc")
	if include.contains("texture("):return "The wear include must be arithmetic only"
	if not include.contains("uniform float track_wear = 1.0;"):return "Wear switch missing"
	for path in SHADERS:
		var source := FileAccess.get_file_as_string(path)
		if not source.contains("track_wear.gdshaderinc") or not source.contains("if(track_wear>0.0)") and not source.contains("if (track_wear > 0.0)"):
			return "No wear block in "+path
		if source.contains("instance uniform"):return "Per-instance storage in "+path
		if source.count("// +1 lookup")>2:return "More than two added texture lookups in "+path
	return true

## Pieces in a row share one mesh each for bed, formation and rails (track_view.gd open_run): the same triangles in the same places.
func test_pieces_in_a_row_are_one_mesh_and_nothing_moves():
	var apart := _build(true)
	var t := Recorder.new()
	preload("res://game/track_detail.gd").prepare()
	t.graph = _graph(); t.root = Node3D.new(); t.materials = _materials()
	t.sleeper = t._sleeper_mesh();t.bearer = t._sleeper_mesh(true);t.fastening = t._fastening_mesh()
	t.stone = t._stone_mesh();t.fishplate = t._fishplate_mesh();t.single_fishplate = t._fishplate_mesh(true)
	t._find_junctions()
	for eid in t.graph.edges:
		var length: float = t.graph.edges[eid].length
		var joined := Node3D.new();t.root.add_child(joined);joined.position = t.graph.position(eid,length*.5)
		t.open_run(joined.position)
		for chunk in ceili(length/Track.CHUNK): t._build_chunk(eid,chunk*Track.CHUNK,minf(length,(chunk+1)*Track.CHUNK))
		t.close_run(joined)
	var result = true
	for label in ["Ballast","Formation","Rails"]:
		var a := _corners(apart,label);var b := _corners(t.root,label)
		if a.size()!=b.size() or a.is_empty():result = "%s: %d corners apart, %d joined" % [label,a.size(),b.size()];break
		for i in a.size():
			if a[i].distance_to(b[i])>.001:result = "%s: a corner moved by %.4f m" % [label,a[i].distance_to(b[i])];break
		if result is String:break
		if t.root.find_children(label,"MeshInstance3D",true,false).size()>t.graph.edges.size():result = label+" is still in pieces";break
	apart.free();t.root.free()
	return result

static func _corners(root: Node3D,label: String) -> PackedVector3Array:
	var out := PackedVector3Array()
	for node: MeshInstance3D in root.find_children(label,"MeshInstance3D",true,false):
		out.append_array(Transform3D(Basis.IDENTITY,(node.get_parent() as Node3D).position)*node.mesh.get_faces())
	return out

## Thrown points move until they lie, say so meanwhile, and are left alone after (geographic_world.gd asks by that).
func test_points_say_whether_their_blades_still_move() -> Variant:
	var root := _build(true); var t = root.get_meta("track")
	var said := ""
	var id = t.point_blades.keys()[0]; var sw = t.graph.switches[id]
	for i in 2000: # (as long as it takes: how long 5 ms last depends on what else the PC does)
		t.update_points()
		if not t.points_moving and i > 2: break
		OS.delay_msec(5)
	if t.points_moving: said = "blades that lie still are said to move"
	sw.reversed = not sw.reversed
	t.update_points()
	if not t.points_moving: said = "thrown, but nobody moves"
	var blade: Node3D = t.point_blades[id][0].node; var before := blade.basis; var steps := 0
	while t.points_moving and steps < 2000: OS.delay_msec(5); t.update_points(); steps += 1
	if steps >= 2000: said = "the blades never come to rest"
	elif steps < 3: said = "the blades jump"
	if before.is_equal_approx(blade.basis) : said = "the blade stayed where it was"
	sw.reversed = not sw.reversed
	root.set_meta("track",null); root.free()
	return true if said.is_empty() else said
