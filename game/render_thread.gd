extends RefCounted
## Whether the renderer runs on its own thread (the packaged game's default since R102;
## tools and source runs keep the main-thread renderer unless started with
## `--render-thread separate`). Then RenderingServer.frame_pre_draw / frame_post_draw
## are emitted on the render thread, not the main thread, and the main thread does not
## wait for the draw: nothing that touches the game may hang off those signals
## (4 Dec 2026: the simulation step ran from them and raced the main thread: crashes).
##
## Asked of the engine itself, not read from the command line or the project setting:
## Godot consumes `--render-thread`, so it never shows in OS.get_cmdline_args(), and a
## source run started with it has the setting at "safe". Reading those made a source run
## with `--render-thread separate` step the simulation in the draw, on the render thread.
static var _known:=false
static var _separate:=false
static func separate() -> bool:
	if _known:return _separate
	var on_render:=RenderingServer.is_on_render_thread()
	if OS.get_thread_caller_id()==OS.get_main_thread_id():
		_separate=not on_render;_known=true
		return _separate
	# First asked from another thread: only the render thread itself can tell.
	return on_render
