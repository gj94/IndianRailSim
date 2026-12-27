extends RefCounted
## The threads a frame waits for go first for a processor (26 Dec 2026).
##
## Every five seconds the dispatcher hands its forecasts to four pool threads, and scenery,
## weather and traffic use the pool too. Windows likes to wake such a thread on the
## processor it last ran on: when that was the one the railway's step (or the main thread)
## was busy on, the step stood still for a whole turn of 24 to 33 ms, with 28 of the 32
## processors of the player's PC idle. Plain arithmetic stood still as well: it was no
## lock and no work. With a higher priority the woken thread goes elsewhere.
## (Godot's own Thread priorities do nothing on Windows: RailThread, tools/native/railcore.)
## Two steps above normal: Windows lifts a thread it wakes by one for a moment, and at one
## step a pause of 20 ms still came now and then.
const LEVEL := 2
static var off := OS.get_environment("TRAIN_GAME_THREAD_PRIORITY") == "0"

## Call on the thread itself: the main thread, the step's, the renderer's.
static func waited_for(level: int = LEVEL) -> bool:
	if off or not preload("res://sim/native_core.gd").available() or not ClassDB.class_exists(&"RailThread"): return false
	return ClassDB.class_call_static(&"RailThread", &"set_priority", level)

## The render thread. (Static, as in pool_job.gd: nothing it needs can be gone when its turn comes.)
static func renderer() -> void:
	RenderingServer.call_on_render_thread(func(): waited_for())
