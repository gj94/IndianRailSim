extends RefCounted
## What the renderer draws while the loading screen covers the world (docs/first-start.md).
##
## The engine starts building a surface's pipelines on its worker threads as soon as the
## surface enters the world, seen or not. A surface that has to be drawn before its
## pipelines are ready makes the render thread wait for them, and then no picture leaves
## the game at all: with the graphics driver's cache empty the loading screen stood still
## for up to 14 s at a time, 53 s of a start (24 December 2026). Behind an opaque screen
## nothing needs to be drawn, so the world is drawn through a camera of the renderer's own,
## far above the ground and seeing one metre: the sky, the effects and every setting stay
## on (the pipelines asked for depend on them), and no surface is in view. When the scenery
## is in, the screen stays up until the worker threads are through the pipelines, then the
## player's own camera draws a few frames behind it (REVEAL_FRAMES), and only then it lifts.
##
## How far the threads are is read without waiting: the renderer's own count of pipelines
## asked for, read on the render thread, and a task of ours put behind them in the same
## queue. When the task runs, everything asked for before it has been started.
##
## The queue must also stay short. The render loop is itself a task of the engine's thread
## pool, and such a thread, when it waits for one pipeline (an effect's, say), works through
## whatever else is queued until that one is done: with 450 pipelines asked for at once the
## render thread compiled for 15 s of a 19.7 s standstill. So the curtain hangs from before
## the first model is read (raise()), when the effects' own pipelines are all there is to
## wait for, and scenery enters the world a helping at a time, each when the queue has
## emptied (may_attach()). An empty queue is not enough while every thread is busy with a
## pipeline of two to six seconds: a shader the renderer needs at once then waits for one of
## them to finish. So the task of ours is FREE of them that take a moment each: when they
## all ran side by side, that many threads are free.
## Above everything: rain, lamp glows and the like have boxes a hundred kilometres wide and ten
## high, so that they are never culled. One of them in view and the renderer waits for its
## pipeline (this was so at 9 km: 2 to 5 s at a time).
const HEIGHT:=400000.0
const REVEAL_FRAMES:=4
const LONGEST_BREATH_MSEC:=8000
## The threads may never be quiet (a pipeline asked for again and again): lift all the same.
const LONGEST_MSEC:=240000
## Scenery nodes that may enter the world before the queue is looked at again: one while the
## driver has pipelines to build (sixty-four brought two hundred at once), twice as many each
## time it turned out to have them at hand, so that a later start is not held up.
const HELPING:=1
const LARGEST_HELPING:=192
## Threads that must be free: half of them. A surface asks for six to a dozen pipelines; with
## eight threads free the render thread got the ones left over, two to four seconds each, and
## the picture stood still as long. With sixteen it never did, and the whole took no longer
## (24 December 2026, docs/load-time.md).
static var FREE:=clampi(OS.get_processor_count()/2,1,16)
const MOMENT_USEC:=2000
static var _starts:=PackedInt64Array()
const KINDS:=[RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_MESH,RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SURFACE,RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW,RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SPECIALIZATION]
## TRAIN_GAME_PIPELINE_LOG=1: a line each time the counts change while the screen is up.
static var LOG:=OS.has_environment("TRAIN_GAME_PIPELINE_LOG")
var _logged:=[]
## The player's own camera is drawing behind the screen: what must be drawn once before play
## (the rain's height field, game/weather_rain.gd) is drawn now.
var revealing:=false
static var off:=OS.has_environment("TRAIN_GAME_NO_CURTAIN")
var asked:=0            # pipelines the renderer has asked for since the game began
var done:=0             # of those, how many the threads have got through (a lower bound)
var before:=-1          # `asked` as this screen went up
var _camera:=RID()
var _task:=-1
var _task_stamp:=0
var _quiet:=0
var _reading:=false
var _revealed:=0
var _viewport: Viewport
var _began:=0
var _helping:=HELPING
var _size:=HELPING
var _waited:=0
var _all_free:=true

## Every frame while the screen is up. `ready`: the scenery is in.
## Returns whether the screen may lift.
func update(viewport: Viewport,ready: bool) -> bool:
	if off or viewport==null or DisplayServer.get_name()=="headless":return ready
	if _began==0:_began=Time.get_ticks_msec();_viewport=viewport;_revealed=0;_quiet=0
	_count()
	if ready and (_quiet>=3 or _revealed>0 or Time.get_ticks_msec()-_began>LONGEST_MSEC):
		_draw_with(viewport.get_camera_3d())
		_revealed+=1;revealing=true
		if _revealed>REVEAL_FRAMES:
			finish()
			return true
		return false
	_revealed=0;revealing=false
	raise(viewport)
	return false

## The world is drawn through the camera that sees nothing from now on.
func raise(viewport: Viewport) -> void:
	if off or viewport==null or DisplayServer.get_name()=="headless":return
	_viewport=viewport
	if not _camera.is_valid():
		_camera=RenderingServer.camera_create()
		RenderingServer.camera_set_perspective(_camera,1.0,.05,1.0)
		RenderingServer.camera_set_transform(_camera,Transform3D(Basis(Vector3.RIGHT,PI*.5),Vector3.UP*HEIGHT)) # looking up
	RenderingServer.viewport_attach_camera(viewport.get_viewport_rid(),_camera)

## Whether more scenery may enter the world now; `count` nodes just did.
func may_attach() -> bool:return off or _camera.is_valid()==false or _helping>0
func attached(count: int) -> void:_helping-=count

func _draw_with(camera: Camera3D) -> void:
	if camera!=null:RenderingServer.viewport_attach_camera(_viewport.get_viewport_rid(),camera.get_camera_rid())

## From inside the set-up, before another model is read: waits, drawing the loading screen
## (`beat`), until the driver is through with what the last ones asked for.
func breathe(beat: Callable) -> void:
	if off or not _camera.is_valid():return
	var began:=Time.get_ticks_msec()
	while Time.get_ticks_msec()-began<LONGEST_BREATH_MSEC:
		_starts.resize(FREE)
		var task:=WorkerThreadPool.add_group_task(_passed,FREE,FREE,true,"Threads free")
		while not WorkerThreadPool.is_group_task_completed(task):beat.call();OS.delay_usec(500)
		WorkerThreadPool.wait_for_group_task_completion(task)
		if _side_by_side(_starts):return
		beat.call()

## The player's camera draws again; also when the world goes while the screen is up.
func finish() -> void:
	if _viewport!=null and is_instance_valid(_viewport):_draw_with(_viewport.get_camera_3d())
	if _camera.is_valid():RenderingServer.free_rid(_camera);_camera=RID()
	if _task>=0:WorkerThreadPool.wait_for_group_task_completion(_task);_task=-1
	_began=0;before=-1;_viewport=null;revealing=false;_helping=HELPING;_size=HELPING;_waited=0

func _count() -> void:
	if before<0 and asked>0:before=asked
	if not _reading:
		_reading=true
		RenderingServer.call_on_render_thread(_question())
	if _task>=0:
		if not WorkerThreadPool.is_group_task_completed(_task):_quiet=0;_waited+=1;return
		WorkerThreadPool.wait_for_group_task_completion(_task);_task=-1
		done=maxi(done,_task_stamp)
		_all_free=_side_by_side(_starts)
		if not _all_free:_waited+=1
	if asked>done or not _all_free:
		_quiet=0;_task_stamp=asked
		_starts.resize(FREE)
		_task=WorkerThreadPool.add_group_task(_passed,FREE,FREE,true,"Pipelines asked for so far")
	else:
		_quiet+=1
		if _helping<=0:_size=mini(_size*2,LARGEST_HELPING) if _waited<=1 else HELPING
		_helping=_size;_waited=0

static func _passed(index: int) -> void:
	_starts[index]=Time.get_ticks_usec()
	OS.delay_usec(MOMENT_USEC)

## Whether these all ran at once: none began after the first was over.
static func _side_by_side(starts: PackedInt64Array) -> bool:
	var first:=starts[0];var last:=starts[0]
	for at in starts:first=mini(first,at);last=maxi(last,at)
	return last-first<MOMENT_USEC

## A method given to the render thread does not keep its object: the object let go before the
## renderer came to the question, the release engine crashed (it calls without looking, the editor's
## engine only complains; 24 December 2026, one cold start in seven, as the loading screen lifted
## and pipelines_ahead.gd went). Bound to itself the curtain lives until it has answered.
func _question() -> Callable:return _read.bind(self)

## On the render thread, where the answer is at hand (from the main thread it is a wait).
func _read(_held: RefCounted) -> void:
	var counts:=[]
	for kind in KINDS:counts.append(RenderingServer.get_rendering_info(kind))
	if LOG and counts!=_logged:
		_logged=counts
		print("PIPELINES %.2f s asked for: loading %d, entering %d, drawing %d, special %d; through %d" % [Time.get_ticks_msec()*.001,counts[0],counts[1],counts[2],counts[3],done])
	asked=counts[0]+counts[1]+counts[2];_reading=false
