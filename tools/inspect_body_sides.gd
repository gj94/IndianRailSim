extends SceneTree
## Lists a vehicle model's large exterior parts with the side they are on and
## their materials, to compare the two sides of the body.
## Usage: godot --headless --path . --script res://tools/inspect_body_sides.gd -- --model=vb_tc_cc [--min=6]
func _initialize() -> void:
	var key:="vb_tc_cc";var minimum:=6.0
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--model="):key=arg.trim_prefix("--model=")
		if arg.begins_with("--min="):minimum=float(arg.trim_prefix("--min="))
	var model: Node3D=(load("res://assets/models/ported/%s.glb"%key) as PackedScene).instantiate()
	get_root().add_child(model)
	for mesh: MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
		var box: AABB=mesh.global_transform*mesh.get_aabb()
		if box.size.z<minimum and box.size.x<minimum:continue
		if "INTERIOR" in str(mesh.name) or "DESK_REST" in str(mesh.name):continue
		print("SIDES %s | %s  x %.2f..%.2f  y %.2f..%.2f  length %.1f"%[key,mesh.name,box.position.x,box.end.x,box.position.y,box.end.y,box.size.z])
		for i in mesh.mesh.get_surface_count():
			var material:=mesh.mesh.surface_get_material(i)
			var vertices: PackedVector3Array=mesh.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]
			# Per side: every vertex, and those on the outer skin above the underframe
			# (the part of the body you see from the lineside).
			var all:=[0,0];var skin:=[0,0];var low:=[INF,INF];var high:=[-INF,-INF];var back:=[INF,INF];var front:=[-INF,-INF]
			for v in vertices:
				var p: Vector3=mesh.global_transform*v
				if absf(p.x)<1.0:continue
				var side:=0 if p.x<0 else 1
				all[side]+=1
				if absf(p.x)>1.45 and p.y>1.25:
					skin[side]+=1
					low[side]=minf(low[side],p.y);high[side]=maxf(high[side],p.y);back[side]=minf(back[side],p.z);front[side]=maxf(front[side],p.z)
			var name: String=material.resource_name.trim_prefix(key+"_") if material!=null else "none"
			var flag:="" if absi(skin[0]-skin[1])<=maxi(8,int(maxi(skin[0],skin[1])*.05)) else "   <-- the two sides differ"
			if skin[0]+skin[1]>0:
				print("SIDES   %-36s skin vertices left %6d right %6d | left y %.2f..%.2f z %.1f..%.1f | right y %.2f..%.2f z %.1f..%.1f%s"%[name,skin[0],skin[1],low[0],high[0],back[0],front[0],low[1],high[1],back[1],front[1],flag])
	quit()
