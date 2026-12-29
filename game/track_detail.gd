extends RefCounted
## Shared distant silhouettes; original running rails, gaps and pointwork stay intact.
static var meshes:={}
static func prepare() -> void:
	if not meshes.is_empty():return
	# A real sleeper is lower between the rails and stands hardly over the stones there. A plain
	# box stood 4 cm out of them all the way across: from 125 m on, every one turned a whole pale
	# face to the headlight, and the far track was as bright as the near (the user, 28 December 2026).
	meshes.sleeper=_sleeper([[-1.375,.297],[-1.08,.321],[-.67,.321],[-.42,.289],[.42,.289],[.67,.321],[1.08,.321],[1.375,.297]])
	meshes.bearer=_sleeper([[-1.375,.321],[1.375,.321]])
	var clips:=SurfaceTool.new();clips.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side in [-1.0,1.0]:
		var x: float=side*.874
		_box(clips,Vector3(.30,.032,.205),Vector3(x,.340,0))
		for outer in [-1.0,1.0]:
			_box(clips,Vector3(.085,.022,.108),Vector3(x+outer*.107,.37,0))
	meshes.fastening=clips.commit()

## The top and the two long sides through `tops` ([x, height]), leaning as the near sleeper's
## do (track_view.gd _sleeper_mesh). The ends and the underside lie in the ballast.
static func _sleeper(tops: Array) -> ArrayMesh:
	var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES);st.set_smooth_group(-1)
	for i in tops.size()-1:
		var a: Array=tops[i];var b: Array=tops[i+1]
		var ra:=[Vector3(a[0],.12,-.145),Vector3(a[0],a[1],-.115),Vector3(a[0],a[1],.115),Vector3(a[0],.12,.145)]
		var rb:=[Vector3(b[0],.12,-.145),Vector3(b[0],b[1],-.115),Vector3(b[0],b[1],.115),Vector3(b[0],.12,.145)]
		for j in 3:
			for v: Vector3 in [ra[j],rb[j],ra[j+1],rb[j],rb[j+1],ra[j+1]]:
				st.set_uv(Vector2(v.x,v.z));st.add_vertex(v)
	st.generate_normals();st.generate_tangents();st.index()
	return st.commit()

static func _box(st: SurfaceTool,size: Vector3,position: Vector3) -> void:
	var box:=BoxMesh.new();box.size=size
	st.append_from(box,0,Transform3D(Basis.IDENTITY,position))

static func attach(near_node: MultiMeshInstance3D,label: String,far_distance: float,transforms: Array,colors: Array=[]) -> void:
	if label not in ["Sleepers","TurnoutBearers","Fastenings"]:return
	var transition:=48.0 if label=="Fastenings" else 125.0
	var far:=near_node.duplicate() as MultiMeshInstance3D
	far.name="HLOD_"+label
	var mm:=MultiMesh.new();mm.transform_format=MultiMesh.TRANSFORM_3D;mm.use_colors=true
	# Set the source mesh before allocation: worker-built buffers may upload immediately.
	mm.mesh=meshes.fastening if label=="Fastenings" else (meshes.bearer if label=="TurnoutBearers" else meshes.sleeper)
	mm.instance_count=transforms.size()
	for i in transforms.size():
		mm.set_instance_transform(i,transforms[i])
		var tone:=.84+.16*fposmod(i*.618034,1)
		mm.set_instance_color(i,colors[i] if i<colors.size() else Color(tone,tone,tone)) # track wear (track_wear.gd)
	far.multimesh=mm
	far.visibility_range_begin=transition;far.visibility_range_begin_margin=18
	far.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	near_node.visibility_range_end=transition
	far.set_meta("full_detail_node",near_node)
	far.set_meta("full_detail_end",far_distance)
	near_node.get_parent().add_child(far)

static func set_reference(root: Node,enabled: bool) -> void:
	for node in root.find_children("HLOD_*","MultiMeshInstance3D",true,false):
		var near_node: MultiMeshInstance3D=node.get_meta("full_detail_node")
		near_node.visibility_range_end=float(node.get_meta("full_detail_end")) if enabled else node.visibility_range_begin
		node.visible=not enabled
