extends "res://tools/capture_save_lighting.gd"
## Hide each group of scene nodes in turn and measure a screen patch, to find
## which objects produce a glow there. Uses the saved journey's view.
## Usage (windowed): <godot> --path . --script res://tools/find_glow_source.gd -- --rect=980,512,1060,545
var rect := Rect2i(980,512,80,33)

func patch() -> float:
	for i in 20:await process_frame
	await RenderingServer.frame_post_draw
	var img: Image=root.get_texture().get_image()
	var s:=0.0;var n:=0
	for x in range(rect.position.x,rect.end.x,2):
		for y in range(rect.position.y,rect.end.y,2):
			var c:=img.get_pixel(x,y);s+=c.get_luminance()*255.0;n+=1
	return s/n

func run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--rect="):
			var v:=arg.trim_prefix("--rect=").split(",");rect=Rect2i(int(v[0]),int(v[1]),int(v[2])-int(v[0]),int(v[3])-int(v[1]))
	Engine.max_fps=30;root.size=Vector2i(1920,1080)
	change_scene_to_file("res://game/main.tscn")
	await process_frame;await process_frame
	game=current_scene
	game.journey_tools.autosaves=false
	game.save_load.store.directory="res://.local/save-lighting"
	game.journey_tools.save_directory="res://.local/save-lighting/recovery"
	await settle()
	game._set_paused(true);game.hud.show_modal("");game.hud.hide()
	await settle()
	print("GLOW baseline ",snappedf(await patch(),.01))
	var target:=""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--node="):target=arg.trim_prefix("--node=")
	if not target.is_empty():
		var found: Node=game.wv.root.find_child(target,true,false)
		if found==null:print("GLOW missing ",target);quit(1);return
		for child in found.get_children():
			if not child is Node3D:continue
			var info:=""
			if child is MeshInstance3D:
				var m: Mesh=child.mesh
				var mat=child.material_override if child.material_override!=null else (m.surface_get_material(0) if m!=null and m.get_surface_count()>0 else null)
				info="mesh aabb=%s surfaces=%d mat=%s gi=%d" % [str(child.get_aabb()),m.get_surface_count() if m else 0,str(mat.resource_path if mat else "none"),child.gi_mode]
			elif child is MultiMeshInstance3D:
				info="multimesh count=%d aabb=%s gi=%d" % [child.multimesh.instance_count,str(child.get_aabb()),child.gi_mode]
			child.visible=false
			var v:=await patch()
			child.visible=true
			print("GLOW part %-24s %.2f %s" % [child.name,v,info])
		print("GLOW node global=",(found as Node3D).global_position," cam=",game.cam.global_position)
		var sleepers: MultiMeshInstance3D=found.get_node_or_null("Sleepers")
		if sleepers!=null:
			var mm: MultiMesh=sleepers.multimesh
			var dets:=[]
			for i in mm.instance_count:
				var t:=mm.get_instance_transform(i)
				var det:=t.basis.determinant()
				var bad:=not is_finite(det) or absf(det)<.2 or absf(det)>5.0 or not t.origin.is_finite() or t.basis.x.length()>3.0
				if bad:print("GLOW sleeper ",i," det=",det," origin=",t.origin," basis=",t.basis)
				dets.append(det)
			dets.sort()
			print("GLOW sleeper det range ",dets[0]," .. ",dets[-1]," count=",mm.instance_count," mesh=",mm.mesh)
		print("GLOW_DONE");quit();return
	# Walk the tree breadth-first two levels under the scene and the world root.
	var groups: Array[Node3D]=[]
	for top in [game,game.wv.root]:
		for child in top.get_children():
			if child is Node3D and child.visible:groups.append(child)
			for grand in child.get_children():
				if grand is Node3D and grand.visible and child!=game.wv.root:groups.append(grand)
	for node in groups:
		if not is_instance_valid(node) or node==game.cam or node is Camera3D:continue
		node.visible=false
		var v:=await patch()
		node.visible=true
		print("GLOW hide %-60s %.2f" % [str(node.get_path()).right(60),v])
	print("GLOW_DONE")
	quit()
