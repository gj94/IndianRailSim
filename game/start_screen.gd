extends RefCounted
## The loading screen from the moment the railway is read until the scenery takes over, and
## the frames drawn while one long call prepares the journey (docs/first-start.md).
##
## main.gd's _ready() sets the whole journey up in one call: 20 to 30 s from source, with no
## frame in between, so the picture stood still on every start, first or not (24 December
## 2026), and Windows calls a game that answers nothing for five seconds "Not Responding".
## The set-up stays one call (its order is what the tools and tests rely on); here and there
## it calls beat(), which draws one frame of this screen from inside it.
##
## The screen goes up a moment before the change of scene, as a child of the window, and
## geographic_world.gd goes on with it (lend()) as its own loading screen: one screen, one
## clock, from start to end. Without it (tools, tests, a scene started on its own) every
## call here returns at once.
const FrameTrace:=preload("res://game/frame_trace.gd")
const Loading:=preload("res://game/loading_screen.gd")
## A beat costs a millisecond or two; ten a second look alive.
const EVERY_USEC:=90000
static var layer: CanvasLayer
static var screen: Control
static var _last:=0
static var _what:=""
static var _share:=0.0
static var _in_flight:=false
## Waits until the graphics driver keeps up (game/loading_curtain.gd breathe()); called after
## a frame drawn here, from the moment the world has a sky.
static var breather:=Callable()
static var _breathing:=false
## What the window was told during a beat, when there is no journey yet to hear it: the close
## button, and that the player went to another window. tell() passes it on afterwards.
static var _closing:=false
static var _away:=false

## Shows the screen, lets it be laid out and drawn, and goes to the scene.
static func enter(tree: SceneTree,path: String) -> void:
	if DisplayServer.get_name()=="headless":tree.change_scene_to_file.call_deferred(path);return
	show(tree)
	for i in 3:await tree.process_frame
	tree.change_scene_to_file(path)

static func show(tree: SceneTree) -> void:
	drop()
	layer=CanvasLayer.new();layer.name="StartScreen";layer.layer=8
	screen=Loading.new();layer.add_child(screen)
	tree.root.add_child(layer)
	_closing=false;_away=false
	if not tree.root.close_requested.is_connected(_close_pressed):
		tree.root.close_requested.connect(_close_pressed)
		tree.root.focus_exited.connect(_went_away.bind(true));tree.root.focus_entered.connect(_went_away.bind(false))
	_what="";_share=0.0;_last=0;_in_flight=false;breather=Callable();_breathing=false

## Called from inside the set-up: `what` is being done, `share` of the set-up is behind us.
## Returns whether a frame was drawn.
static func beat(what: String="",share: float=-1.0) -> bool:
	if screen==null or OS.get_thread_caller_id()!=OS.get_main_thread_id():return false
	var now:=Time.get_ticks_usec()
	if not what.is_empty():_what=what
	if share>=0.0:_share=maxf(_share,share)
	if now-_last<EVERY_USEC or _in_flight:return false
	if not is_instance_valid(screen):screen=null;return false
	_last=now
	screen.set_up(_what,_share)
	preload("res://game/pipelines_ahead.gd").step()
	# The window's messages, so that Windows sees a live window. Keys and clicks still
	# count as pressed or let go, but nothing half built is told of them.
	var window: Window=screen.get_tree().root
	var deaf:=window.gui_disable_input
	window.gui_disable_input=true
	DisplayServer.process_events()
	window.gui_disable_input=deaf
	_in_flight=true
	RenderingServer.force_draw(true,EVERY_USEC*.000001)
	RenderingServer.call_on_render_thread(_drawn)
	if breather.is_valid() and not _breathing:_breathing=true;breather.call(beat);_breathing=false
	return true

## The render thread has drawn the last beat: no more than one waits for it at a time.
static func _drawn() -> void:
	_in_flight=false
	FrameTrace._presented()

static func _close_pressed() -> void:
	if screen!=null:_closing=true
static func _went_away(away: bool) -> void:
	if screen!=null:_away=away

## The set-up is over: the journey hears what it would have heard then without the beats.
static func tell(game: Node) -> void:
	if _closing:game.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	elif _away:game.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	_closing=false;_away=false

static func up() -> bool:return screen!=null

## The scenery's own loading screen too; null when there is none.
static func lend() -> CanvasLayer:return layer if screen!=null and is_instance_valid(layer) else null

## No beat after this: the player's camera is about to be made, and a frame drawn from here
## would show the renderer the world.
static func done() -> void:layer=null;screen=null;breather=Callable()

static func drop() -> void:
	if is_instance_valid(layer):layer.queue_free()
	layer=null;screen=null
