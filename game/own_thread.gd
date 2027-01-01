extends RefCounted
## Long background jobs on a thread of their own, called as WorkerThreadPool is
## (24 December 2026, docs/open-trackside-data.md "Frames that stood still").
##
## With a render thread of its own (the packaged game: thread_model.template=2) the drawing is
## itself a job in the engine's shared pool, and while it waits for the next frame it may take up
## another job from there. The picture then stands still until that job is done: one stretch of road
## lanes near Kollam held it for 1,084 ms. So a job longer than a few milliseconds goes here,
## and the shared pool is left to short ones.
##
## Every job must be waited for once, as in the pool, before what it works on is freed. Main
## thread only.
static var _jobs := {}
static var _last := 0
## Longest job so far by name, in ms (tools/look.gd --trace prints them).
static var longest := {}

static func add_task(work: Callable, _high_priority: bool=false, name: String="") -> int:
	_last+=1
	var thread:=Thread.new()
	_jobs[_last]=thread
	thread.start(_run.bind(work,name),Thread.PRIORITY_LOW)
	return _last

static func _run(work: Callable, name: String) -> void:
	var began:=Time.get_ticks_usec()
	# (The first of each kind alone, "Yard TBM" as "Yard": first_alone.gd.)
	preload("res://game/first_alone.gd").run(name.get_slice(" ",0),work)
	_note.call_deferred(name,(Time.get_ticks_usec()-began)*.001)
static func _note(name: String, ms: float) -> void:
	longest[name]=maxf(float(longest.get(name,0.0)),ms)

static func is_task_completed(id: int) -> bool:
	return not _jobs.has(id) or not _jobs[id].is_alive()

static func wait_for_task_completion(id: int) -> void:
	if not _jobs.has(id):return
	var thread: Thread=_jobs[id];_jobs.erase(id)
	# The job may itself be waiting for the renderer to answer (game/stream_worker.gd close()).
	while thread.is_alive():
		RenderingServer.force_sync()
		OS.delay_usec(200)
	thread.wait_to_finish()
