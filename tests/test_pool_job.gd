extends RefCounted
## Jobs for the shared threads that the render thread hands back (game/pool_job.gd,
## docs/first-start.md).
const PoolJob := preload("res://game/pool_job.gd")

func test_a_job_is_done_once_and_can_be_waited_for():
	var done := [0]
	var id: int = PoolJob.add_task(func(): OS.delay_msec(20); done[0] += 1)
	PoolJob.wait_for_task_completion(id)
	if done[0] != 1: return "done %d times" % done[0]
	return true if PoolJob.is_task_completed(id) else "still known after it was waited for"

func test_many_jobs_at_once_are_each_done_once():
	var lock := Mutex.new()
	var count := [0]
	var ids := []; var before := PoolJob._jobs.size()   # (another test may have left one)
	for i in 200: ids.append(PoolJob.add_task(func(): lock.lock(); count[0] += 1; lock.unlock()))
	for id in ids: PoolJob.wait_for_task_completion(id)
	return true if count[0] == 200 and PoolJob._jobs.size() == before else "%d done, %d left over" % [count[0], PoolJob._jobs.size() - before]

func test_the_render_thread_puts_a_job_back_for_another_thread():
	# One pool thread plays the render thread: it is handed the job itself.
	var ran_on := [-1]
	var job := {work = func(): ran_on[0] = OS.get_thread_caller_id(), high = false, name = "test", tasks = [], taken = false, done = false}
	var kept := PoolJob._render
	PoolJob._asked = true
	var played := [-1]
	var player := Thread.new()
	player.start(func():
		played[0] = OS.get_thread_caller_id()
		PoolJob._render = played[0]
		PoolJob._run(job))
	player.wait_to_finish()
	for task in job.tasks: WorkerThreadPool.wait_for_task_completion(task)
	PoolJob._render = kept
	if not job.done: return "the job was dropped"
	return true if ran_on[0] != played[0] else "the render thread did it"

## The rain on the trains asks a passed train's water whether its last step is done. Asked of the
## engine's pool, which does not know these numbers, that was an error every frame, for ever:
## 10 to 30 ms each time a train had gone (24 December 2026).
func test_a_passed_trains_water_is_let_go_when_its_step_is_done():
	var script := GDScript.new()
	script.source_code = "extends Node3D\nvar _task := -1\n"
	script.reload()
	var lead: Node3D = script.new()
	lead.set("_task", PoolJob.add_task(func(): OS.delay_msec(5), false, "test"))
	var until := Time.get_ticks_msec() + 2000
	var idle := false
	while not idle and Time.get_ticks_msec() < until:
		idle = preload("res://game/weather_body_water.gd")._idle(lead)
		OS.delay_msec(2)
	PoolJob.wait_for_task_completion(lead.get("_task"))
	lead.free()
	return true if idle else "its water was never let go"
