extends SceneTree
## Shows the engine's race that game/shader_group.gd avoids: shaders made on threads while the
## renderer switches on its second group of variants. Needs a window; twenty runs each way say
## something, one does not (the first few fill the shader cache and are slow):
##   godot --path . --rendering-driver d3d12 --script res://tools/shader_race.gd -- [early]
## Bad runs print "Uniforms were never supplied for set (4)" for every frame of the last part.
var threads: Array = []
var made: Array = []
var lock := Mutex.new()
var stop := false
const CODE := "shader_type spatial;\nuniform float a%d = 1.0;\nvoid fragment(){ALBEDO=vec3(a%d*%f);ROUGHNESS=%f;}\n"
func _make(lane: int) -> void:
	var i := 0
	while not stop:
		var n := lane * 1000 + i
		i += 1
		var s := Shader.new(); s.code = CODE % [n, n, .001 * i, .001 * i]
		var m := ShaderMaterial.new(); m.shader = s; m.get_rid()
		lock.lock(); made.append(m); lock.unlock()
		if i > 60: return
		OS.delay_msec(12)
func _view(taa: bool) -> SubViewport:
	var v := SubViewport.new(); v.size = Vector2i(64, 64); v.own_world_3d = true; v.use_taa = taa
	v.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var c := Camera3D.new(); v.add_child(c); root.add_child(v); c.make_current()
	return v
func _initialize() -> void:
	_go.call_deferred()
func _go() -> void:
	var early := "early" in OS.get_cmdline_user_args()
	if early:
		load("res://game/shader_group.gd").switch_on(root)
		await process_frame
	for i in 6:
		var t := Thread.new(); t.start(_make.bind(i)); threads.append(t)
	while made.size() < 150: await process_frame
	var late := _view(true)
	for t: Thread in threads:
		while t.is_alive(): await process_frame
		t.wait_to_finish()
	print("RACE made ", made.size())
	var camera: Camera3D = late.get_child(0); camera.position.z = 40
	for i in made.size():
		var n := MeshInstance3D.new(); n.mesh = BoxMesh.new(); n.material_override = made[i]
		n.position = Vector3(i % 40 - 20, i / 40 - 12, 0); late.add_child(n)
	for i in 120: await process_frame
	print("RACE done"); OS.kill(OS.get_process_id())
