extends RefCounted
## The renderer's second group of shader variants (motion vectors, SDFGI), switched on before
## there is a second thread (docs/train-hitches.md, 25 December 2026).
##
## Godot 4.7 switches it on in the first frame drawn with TAA or SDFGI: ShaderRD::enable_group
## raises its flag, then compiles the group for every shader there is. A shader made on another
## thread meanwhile sees the flag and compiles the group itself, and is then compiled a second
## time into the same record, which holds two lists of its inputs from there on. Everything
## drawn with it fails for the rest of the run ("Uniforms were never supplied for set (4)", in
## the package 'Parameter "uniform_set" is null'), is missing from the picture, and leaves the
## graphics driver with half of its inputs bound. The journey's shaders are made by the builders
## while its first frames are drawn, so now and then one was hit.
##
## tools/shader_race.gd shows it: 6 of 30 runs without this, none of 30 with it.

## Main thread, before anything is loaded on another.
static func switch_on(under: Node) -> void:
	if DisplayServer.get_name() == "headless" or RenderingServer.get_rendering_device() == null: return
	var view := SubViewport.new()
	view.size = Vector2i(64, 64)
	view.own_world_3d = true
	view.use_taa = true
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var camera := Camera3D.new()
	view.add_child(camera)
	under.add_child(view)
	camera.make_current()
	RenderingServer.force_draw(false)
	RenderingServer.force_sync()
	view.free()
