extends RefCounted
## A job for the engine's shared threads that the render thread never does.
##
## With the renderer on a thread of its own (the packaged game), the render loop is itself
## one of WorkerThreadPool's jobs, and whenever it has run out of commands it takes the next
## job waiting in the pool, whatever that is. The picture then stands still until the job is
## done: a frame of a second was one road's lanes being laid out. It happens by chance, in
## the moment between a job being handed over and a free thread waking up for it
## (docs/first-start.md, 24 December 2026; found by a trace of the render thread).
##
## The same three calls as WorkerThreadPool. A job that lands on the render thread is put
## back in the queue, and the thread waits the few microseconds until another has taken it.
##
## TRAIN_GAME_POOL_JOBS=count   prints the jobs the render thread was handed, and each kind
##                              of job's longest time
## TRAIN_GAME_POOL_JOBS=before  the same, but the render thread does them, as it used to
const PATIENCE_USEC := 2000
static var _mode := OS.get_environment("TRAIN_GAME_POOL_JOBS")
static var _lock := Mutex.new()
static var _jobs := {}
static var _last := 0
static var _render := -1     # the render thread, once it has said so
static var _asked := false
static var _longest := {}    # job name -> msec, for the counting modes
static var handed_back := 0  # jobs kept off the render thread since the game began

static func add_task(work: Callable, high_priority: bool = false, name: String = "") -> int:
	if not _asked:
		_asked = true
		RenderingServer.call_on_render_thread(func(): _render = OS.get_thread_caller_id())
	_lock.lock()
	_last += 1
	var id := _last
	var job := {work = work, high = high_priority, name = name, tasks = [], taken = false, done = false}
	_jobs[id] = job
	job.tasks.append(WorkerThreadPool.add_task(_run.bind(job), high_priority, name))
	_lock.unlock()
	return id

static func is_task_completed(id: int) -> bool:
	_lock.lock()
	var done: bool = _jobs[id].done if _jobs.has(id) else true
	_lock.unlock()
	return done

## Must be called once for every job, as with the pool itself.
static func wait_for_task_completion(id: int) -> void:
	_lock.lock()
	var job = _jobs.get(id)
	_jobs.erase(id)
	_lock.unlock()
	if job == null: return
	# A job that was put back has another task behind the first, added before that one ended.
	var at := 0
	while true:
		_lock.lock()
		var task: int = job.tasks[at] if at < job.tasks.size() else -1
		_lock.unlock()
		if task < 0: return
		WorkerThreadPool.wait_for_task_completion(task)
		at += 1

static func _run(job: Dictionary) -> void:
	if OS.get_thread_caller_id() == _render:
		if _mode != "before":
			_put_back(job)
			return
		var from := Time.get_ticks_usec()
		job.work.call()
		print("POOLJOB the render thread did \"%s\" for %.1f ms" % [job.name, (Time.get_ticks_usec() - from) * .001])
	else:
		_lock.lock(); job.taken = true; _lock.unlock()
		var from := Time.get_ticks_usec()
		job.work.call()
		if not _mode.is_empty(): _count(job.name, (Time.get_ticks_usec() - from) * .001)
	_lock.lock(); job.done = true; _lock.unlock()

static func _put_back(job: Dictionary) -> void:
	var from := Time.get_ticks_usec()
	_lock.lock()
	job.tasks.append(WorkerThreadPool.add_task(_run.bind(job), job.high, job.name))
	handed_back += 1
	_lock.unlock()
	while Time.get_ticks_usec() - from < PATIENCE_USEC:
		_lock.lock()
		var taken: bool = job.taken
		_lock.unlock()
		if taken: break # (No sleep in between: Windows makes at least a millisecond of it.)
	if not _mode.is_empty(): print("POOLJOB \"%s\" kept off the render thread in %.2f ms" % [job.name, (Time.get_ticks_usec() - from) * .001])

static func _count(name: String, msec: float) -> void:
	_lock.lock()
	var longer: bool = msec > float(_longest.get(name, 4.0)) * 1.2
	if longer: _longest[name] = msec
	_lock.unlock()
	if longer: print("POOLJOB \"%s\" took %.1f ms" % [name, msec])
