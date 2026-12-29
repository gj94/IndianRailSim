extends RefCounted
## At most one detached group is in flight. Polling never joins unfinished work.
## The owner applies returned proposals later, after revalidating current state.
const Solver:=preload("res://sim/overtake_solver.gd")
var _topology: Dictionary
var _group: int=-1
var _job

class Job extends RefCounted:
	var topology: Dictionary
	var frame: Dictionary
	var results: Array=[]
	var began: int
	func _init(network: Dictionary,snapshot: Dictionary,handed_over: bool=false) -> void:
		topology=network
		if handed_over:
			# Perf (exact): a frame its owner never touches again (the live dispatcher's
			# forecast, PredictiveDispatch.update) needs no deep copy. Its train items,
			# their current call and tail lists and its occupancy and holds are made for
			# this frame alone; a train's list of calls is shared with the train
			# (DispatchForecastInput.train) but is only ever replaced, never changed;
			# and the solver and the owner's accept() only read their input. So workers
			# read data nobody writes while they run. The claims may be the owner's own
			# table, which it clears in place: they are copied. The list is put in id
			# order as below (ids are unique, so any sort gives the same order).
			frame=snapshot.duplicate();frame.claims=snapshot.claims.duplicate()
			var rows:=[]
			for i in snapshot.trains.size():rows.append([snapshot.trains[i].id,i])
			rows.sort()
			var ordered:=[]
			for row: Array in rows:ordered.append(snapshot.trains[row[1]])
			frame.trains=ordered
		else:
			frame=snapshot.duplicate(true)
			frame.trains.sort_custom(func(a,b):return a.id<b.id)
		results.resize(frame.trains.size());began=Time.get_ticks_usec()
	func calculate(index: int) -> void:
		var start:=Time.get_ticks_usec()
		var plan: Dictionary=Solver.new(topology).for_train(frame,frame.trains[index])
		# Each task owns one preallocated slot. No dictionary/list resizing is
		# shared between workers, and nobody reads results before the group joins.
		results[index]={plan=plan,thread=OS.get_thread_caller_id(),usec=Time.get_ticks_usec()-start}
	func finish() -> Dictionary:
		var plans:=[];var threads:=[];var cpu:=0
		for result: Dictionary in results:
			if not result.plan.is_empty():plans.append(result.plan)
			if result.thread not in threads:threads.append(result.thread)
			cpu+=result.usec
		return {clock=frame.clock,time=frame.time,generation=frame.get("generation",0),plans=plans,inputs=frame.trains,
			occupied=frame.occupied,claims=frame.claims,worker_threads=threads,cpu_usec=cpu,wall_usec=Time.get_ticks_usec()-began}

func _init(topology: Dictionary) -> void:
	_topology=topology.duplicate(true)
	# One native forecast for every solver made from this copy (native core only).
	preload("res://sim/dispatch_forecast.gd").prepare_native(_topology)

## The limits of the tracks in the zones by the hour have changed. Not while a forecast is being made.
func limits_changed(w: RailWorld) -> void:
	var changed:={}
	for zone: Dictionary in w.timed_limits:
		for id: String in zone.edges:
			if _topology.edges.has(id):changed[id]=float(w.graph.edges[id].speed_limit)
	for id: String in changed:_topology.edges[id].limit=w.graph.edges[id].speed_limit
	preload("res://sim/dispatch_forecast.gd").limits_changed(_topology,changed)

## `handed_over`: the caller never reads or writes `frame` again (see Job).
func submit(frame: Dictionary,threads: int=2,handed_over: bool=false) -> bool:
	if _group>=0 or frame.trains.is_empty():return false
	_job=Job.new(_topology,frame,handed_over)
	_group=WorkerThreadPool.add_group_task(_job.calculate,_job.results.size(),clampi(threads,1,4),false,"Predictive dispatcher forecasts")
	return true

func take() -> Dictionary:
	if _group<0 or not WorkerThreadPool.is_group_task_completed(_group):return {}
	WorkerThreadPool.wait_for_group_task_completion(_group)
	var result: Dictionary=_job.finish();_group=-1;_job=null
	return result

func busy() -> bool:return _group>=0

func close() -> void:
	# Shutdown only. The live dispatch loop exclusively uses nonblocking take().
	if _group>=0:WorkerThreadPool.wait_for_group_task_completion(_group)
	_group=-1;_job=null

func _notification(what: int) -> void:
	if what==NOTIFICATION_PREDELETE and _group>=0:
		WorkerThreadPool.wait_for_group_task_completion(_group)
		_group=-1;_job=null

func synchronous(frame: Dictionary) -> Dictionary:
	var job:=Job.new(_topology,frame)
	for i in job.results.size():job.calculate(i)
	return job.finish()

func parallel_complete(frame: Dictionary,threads: int=4) -> Dictionary:
	# Offline preparation / the dedicated time-skip owner only. Parallel compute
	# with an ordered join gives repeatable railway states without renderer waits.
	if frame.trains.is_empty():return synchronous(frame)
	assert(not busy())
	submit(frame,threads)
	WorkerThreadPool.wait_for_group_task_completion(_group)
	var result: Dictionary=_job.finish();_group=-1;_job=null
	return result
