extends SceneTree
## Where the first use of a detailed vehicle model spends its time (needs the real
## renderer: run without --headless). Usage:
##   godot --path . --script res://tools/profile_vehicle_bundle.gd -- [--model=lhb_gs] [--threaded]
func _initialize() -> void:call_deferred("run")
func ms(since: int) -> float:return (Time.get_ticks_usec()-since)*.001
func run() -> void:
	var key:="lhb_gs";var threaded:=false
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--model="):key=arg.trim_prefix("--model=")
		if arg=="--threaded":threaded=true
	var root: String="res://assets/models/ported/"+key+"_detail/"
	var t:=Time.get_ticks_usec()
	var scene:=load("res://assets/models/ported/%s.glb"%key) as PackedScene
	print("PROFILE %s model load %.0f ms"%[key,ms(t)]);t=Time.get_ticks_usec()
	var model: Node3D=scene.instantiate()
	print("PROFILE instantiate %.0f ms"%ms(t));t=Time.get_ticks_usec()
	root.length()
	var index: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(root+"materials.json"))
	print("PROFILE materials.json %.0f ms (%d materials)"%[ms(t),index.materials.size()]);t=Time.get_ticks_usec()
	var paths:={}
	for entry in index.materials:
		paths[root+"shaders/"+entry.shader]=true
		for uniform in entry.get("textures",{}):paths[root+"textures/"+str(entry.textures[uniform])]=true
	if threaded:
		for path in paths:ResourceLoader.load_threaded_request(path)
		var waiting:=true;var frames:=0;var worst:=0.0
		while waiting:
			var f:=Time.get_ticks_usec()
			await process_frame
			worst=maxf(worst,ms(f));frames+=1
			waiting=false
			for path in paths:
				if ResourceLoader.load_threaded_get_status(path)==ResourceLoader.THREAD_LOAD_IN_PROGRESS:waiting=true
		print("PROFILE threaded load of %d files: %.0f ms over %d frames, worst frame %.0f ms"%[paths.size(),ms(t),frames,worst]);t=Time.get_ticks_usec()
	var shadows:=(load(root+"shadows.glb") as PackedScene).instantiate()
	print("PROFILE shadows.glb load+instantiate %.0f ms"%ms(t));t=Time.get_ticks_usec()
	shadows.free()
	var shader_ms:=0.0;var texture_ms:=0.0;var held:=[]
	for path in paths:
		var s:=Time.get_ticks_usec()
		held.append(ResourceLoader.load_threaded_get(path) if threaded else load(path))
		if "/shaders/" in path:shader_ms+=ms(s)
		else:texture_ms+=ms(s)
	print("PROFILE %d shaders %.0f ms, %d textures %.0f ms"%[paths.keys().filter(func(p):return "/shaders/" in p).size(),shader_ms,paths.keys().filter(func(p):return "/textures/" in p).size(),texture_ms]);t=Time.get_ticks_usec()
	var bundle: Dictionary=preload("res://game/authored_vehicle_materials.gd")._bundle(model,key) if key!="wap7" else {}
	print("PROFILE bundle (materials built from loaded files) %.0f ms"%ms(t));t=Time.get_ticks_usec()
	if key!="wap7":preload("res://game/authored_vehicle_materials.gd").apply(model,key)
	else:preload("res://game/fleet_surface.gd").apply(model,false)
	print("PROFILE apply to the model %.0f ms"%ms(t));t=Time.get_ticks_usec()
	root.length()
	get_root().add_child(model)
	var cam:=Camera3D.new();get_root().add_child(cam);cam.position=Vector3(8,3,14);cam.look_at(Vector3(0,2,0))
	for i in 4:
		var f:=Time.get_ticks_usec()
		await process_frame
		print("PROFILE frame %d after adding to the scene: %.0f ms"%[i,ms(f)])
	quit()
