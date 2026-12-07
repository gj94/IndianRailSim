extends SceneTree
## Can a detailed vehicle's materials be made ready on a worker thread? Builds them
## on a thread while the main loop keeps drawing, reports the worst main-thread
## frame meanwhile, then times the first real use. Needs the real renderer.
## Usage: godot --path . --script res://tools/profile_threaded_materials.gd -- [--model=wap7] [--main]
var _done:=false
func _initialize() -> void:call_deferred("run")
func ms(since: int) -> float:return (Time.get_ticks_usec()-since)*.001
func prepare(scene: PackedScene,key: String) -> void:
	var instance: Node3D=scene.instantiate()
	apply(instance,key)
	instance.free()
	_done=true
func apply(model: Node3D,key: String) -> void:
	if key=="wap7":preload("res://game/fleet_surface.gd").apply(model,false)
	else:preload("res://game/authored_vehicle_materials.gd").apply(model,key,true)
func run() -> void:
	var key:="wap7";var on_main:=false
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--model="):key=arg.trim_prefix("--model=")
		if arg=="--main":on_main=true
	var cam:=Camera3D.new();get_root().add_child(cam);cam.position=Vector3(8,3,14);cam.look_at(Vector3(0,2,0))
	var scene:=load("res://assets/models/ported/%s.glb"%key) as PackedScene
	for path in preload("res://game/train_build_queue.gd").detail_paths(key):load(path)
	for i in 30:await process_frame
	var t:=Time.get_ticks_usec();var worst:=0.0;var frames:=0
	if on_main:
		prepare(scene,key)
		print("THREADED %s prepared on the MAIN thread in %.0f ms"%[key,ms(t)])
	else:
		var thread:=Thread.new();thread.start(prepare.bind(scene,key))
		while not _done:
			var f:=Time.get_ticks_usec()
			await process_frame
			worst=maxf(worst,ms(f));frames+=1
		thread.wait_to_finish()
		print("THREADED %s prepared on a worker thread in %.0f ms; main thread drew %d frames meanwhile, worst %.0f ms"%[key,ms(t),frames,worst])
	t=Time.get_ticks_usec()
	var model: Node3D=scene.instantiate()
	apply(model,key)
	print("THREADED first real use afterwards: apply %.0f ms"%ms(t))
	get_root().add_child(model)
	for i in 5:
		var f:=Time.get_ticks_usec()
		await process_frame
		print("THREADED frame %d with the model on screen: %.0f ms"%[i,ms(f)])
	quit()
