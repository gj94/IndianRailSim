extends SceneTree
## Turns the trees made by tools/blender/trees/*.py (plain triangles in .local/trees) into meshes:
##   <godot> --headless --path . --script res://tools/build_trees.gd [-- --only=Coconut]
## Writes assets/models/scenery/trees/<name>_<level>.res; game/tree_models.gd gives them their materials.
const FROM := "res://.local/trees/"
const TO := "res://assets/models/scenery/trees/"

func _init() -> void:
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):only=a.substr(7)
	for file in DirAccess.get_files_at(FROM):
		if file.ends_with(".tree") and file.begins_with(only):_one(file)
	quit()

func _one(file: String) -> void:
	var f:=FileAccess.open(FROM+file,FileAccess.READ)
	var head: Dictionary=JSON.parse_string(f.get_buffer(f.get_32()).get_string_from_utf8())
	var mesh:=ArrayMesh.new();var total:=0
	for s in head.surfaces:
		var n:=int(s.vertices)
		var arrays:=[];arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX]=f.get_buffer(n*12).to_vector3_array()
		var flags:=0
		if not s.plain:
			arrays[Mesh.ARRAY_NORMAL]=f.get_buffer(n*12).to_vector3_array()
			arrays[Mesh.ARRAY_TANGENT]=f.get_buffer(n*16).to_float32_array()
			arrays[Mesh.ARRAY_TEX_UV]=f.get_buffer(n*8).to_vector2_array()
			arrays[Mesh.ARRAY_COLOR]=f.get_buffer(n*16).to_color_array()
			flags=Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES
		arrays[Mesh.ARRAY_INDEX]=f.get_buffer(int(s.indices)*4).to_int32_array()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays,[],{},flags)
		mesh.surface_set_name(mesh.get_surface_count()-1,s.name)
		total+=int(s.indices)/3
	assert(ResourceSaver.save(mesh,TO+file.trim_suffix(".tree")+".res",ResourceSaver.FLAG_COMPRESS)==OK)
	print("TREE %s: %d triangles" % [file.trim_suffix(".tree"),total])
