extends RefCounted
## One buffer in place of a call for every instance (game/instance_buffer.gd): the same instances.
const InstanceBuffer := preload("res://game/instance_buffer.gd")
const Lod := preload("res://game/scenery_lod.gd")

func test_layout_is_the_engines_own() -> Variant:
	# The engine's layout, read back row by row: transform * vector must agree.
	var pose:=Transform3D(Basis(Vector3(.3,.8,.5).normalized(),1.1).scaled(Vector3(1.2,.7,2)),Vector3(3,-4,5))
	var b:=InstanceBuffer.pack([Transform3D.IDENTITY,pose],PackedColorArray([Color(0,0,0,0),Color(.1,190,32,2)]))
	if b.size()!=32:return "size %d" % b.size()
	var v:=Vector3(1.5,-2,.25);var got:=Vector3()
	for row in 3:got[row]=b[16+row*4]*v.x+b[17+row*4]*v.y+b[18+row*4]*v.z+b[19+row*4]
	if not got.is_equal_approx(pose*v):return "%s is not %s" % [got,pose*v]
	if not is_equal_approx(b[28],.1) or b[29]!=190.0 or b[30]!=32.0 or b[31]!=2.0:return "custom data changed"
	return true

func test_levels_of_a_batch_share_poses_and_the_billboard_has_its_own() -> Variant:
	var part:={mesh=BoxMesh.new(),transform=Transform3D.IDENTITY}
	var card:={mesh=QuadMesh.new(),transform=Transform3D(Basis.IDENTITY,Vector3(1,0,2)),impostor=true}
	var group: Dictionary=Lod.groups([Transform3D(Basis.IDENTITY,Vector3(9,0,4)),Transform3D(Basis.IDENTITY,Vector3(30,1,7))],[part,card])[0]
	var plain:=Lod._packed(group,part)
	var other:=Lod._packed(group,card)
	var again:=Lod._packed(group,part)
	if plain!=again:return "a level lost its poses after the billboard"
	if other[3]!=plain[3]+1.0 or other[11]!=plain[11]+2.0:return "the billboard's own place is missing"
	if plain[15]!=1.0 or other[13]!=0.0:return "custom data mixed up"
	var node:=Lod.instance(group,card)
	Lod.billboard(node,group,190,2700,"tf3_KL_LS_Jackfruit_Tree")
	var left:=node.has_meta("packed")
	node.free()
	return true if not left else "the buffer stays on the node"

## The renderer reads a whole batch back from the graphics card, every frame under way finished
## first, when one instance is written into a batch that only ever came as a buffer (26 December
## 2026: about 20 ms in one frame). A script that does both must go through InstanceBuffer.blank.
func test_no_batch_sent_whole_is_then_written_one_by_one() -> Variant:
	var bad:=[]
	for file in DirAccess.get_files_at("res://game"):
		if not file.ends_with(".gd") or file=="instance_buffer.gd":continue
		var text:=FileAccess.get_file_as_string("res://game/"+file)
		var single:=RegEx.create_from_string("\\.set_instance_(transform|color|custom_data)\\(").search(text)!=null
		var whole:=RegEx.create_from_string("\\.buffer\\s*=[^=]|InstanceBuffer\\.make\\(").search(text)!=null
		if single and whole and not text.contains("instance_buffer.gd\").blank("):bad.append(file)
	return true if bad.is_empty() else "one by one after a whole buffer: %s" % [bad]

func test_the_kit_houses_send_their_billboards_whole() -> Variant:
	var text:=FileAccess.get_file_as_string("res://game/building_impostors.gd")
	return true if text.contains("impostor=role==1}") else "a house's billboard batch is not marked as one"
