extends RefCounted
## Long background jobs on a thread of their own (game/own_thread.gd), called like the worker pool.
const OwnThread := preload("res://game/own_thread.gd")

func test_a_job_runs_away_from_the_main_thread_and_is_joined() -> Variant:
	var seen:=[0]
	var id:=OwnThread.add_task(func():seen[0]=OS.get_thread_caller_id(),false,"test job")
	OwnThread.wait_for_task_completion(id)
	if seen[0]==0:return "the job did not run before the wait ended"
	if seen[0]==OS.get_main_thread_id():return "the job ran on the main thread"
	return true

func test_two_jobs_are_told_apart_and_completion_is_seen() -> Variant:
	var gate:=Semaphore.new()
	var slow:=OwnThread.add_task(func():gate.wait(),false,"test slow")
	var quick:=OwnThread.add_task(func():pass,false,"test quick")
	if slow==quick:return "both jobs have one number"
	OwnThread.wait_for_task_completion(quick)
	var early:=OwnThread.is_task_completed(slow)
	gate.post()
	OwnThread.wait_for_task_completion(slow)
	return true if not early else "a waiting job counted as done"

## The jobs that were found holding a frame for up to a second stay out of the shared pool.
func test_the_long_jobs_stay_out_of_the_pool() -> Variant:
	for pair in [["geographic_horizon","Distant hills"],["yard_scenery","ard"],["geographic_road_traffic","Road traffic lanes"],["geographic_world","_underpass_task"]]:
		var found:=false
		for line in FileAccess.get_file_as_string("res://game/%s.gd" % pair[0]).split("\n"):
			if pair[1] in line and "WorkerThreadPool.add_task" in line:return "%s: %s is back in the pool" % pair
			found=found or "OwnThread.add_task" in line
		if not found:return pair[0]+": no job of its own thread"
	return true
