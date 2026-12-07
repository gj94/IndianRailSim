extends RefCounted
## Writes a day run's saved states (tools/prepare_timetable_variant.gd --snapshots) off the
## simulation thread. The simulation still takes each picture of the world: Snapshot.capture
## has to see it at one instant, and what it returns is detached from the live world (deep
## copies; the capture cache only reuses entries the world no longer changes). Compressing,
## writing and hashing the picture run here, on STATE_THREADS threads, with the same
## store_var and compression the synchronous writer used, so the bytes on disk and their
## checksums are the same.
## The files that list earlier states with their checksums (the departure catalogue after
## each start, the resume bookkeeping beside each time) are ordered jobs on one more thread:
## each waits until the states it lists are on disk, then fills their checksums into its
## own copy of the rows and writes. A value handed to the writer is the writer's: the caller
## never touches it again.
const STATE_THREADS := 3
## Pictures waiting at most (each is tens of MB in memory); the simulation waits for room.
const MAX_QUEUED := 6
## An ordered job gives up on a state that never arrives after this long (a bug, not a slow disk).
const ORDER_TIMEOUT_MSEC := 600000

var _mutex := Mutex.new()
var _states: Array = []
var _ordered: Array = []
var _state_wake := Semaphore.new()
var _ordered_wake := Semaphore.new()
var _room := Semaphore.new()
var _done := {}
var _failed := ""
var _threads: Array[Thread] = []
var _ordered_thread := Thread.new()
var _finished := false
## Microseconds the simulation thread spent waiting for room in the queue.
var waited_usec := 0
## Microseconds the writer threads spent compressing, writing and hashing states.
var work_usec := 0
var written := 0

func _init() -> void:
	for i in MAX_QUEUED: _room.post()
	for i in STATE_THREADS:
		var thread := Thread.new()
		thread.start(_state_loop)
		_threads.append(thread)
	_ordered_thread.start(_ordered_loop)

## A saved state, written as FileAccess.open_compressed(ZSTD) + store_var; its checksum is
## kept for the rows that list it (sha(), and the ordered jobs' fills).
func state(path: String, value: Dictionary) -> void:
	var began := Time.get_ticks_usec()
	_room.wait()
	waited_usec += Time.get_ticks_usec() - began
	_mutex.lock()
	_states.append({path = path, value = value})
	_mutex.unlock()
	_state_wake.post()

## A file written once the states its rows list are on disk. `kind` "json" (tab-indented JSON,
## as json_file wrote it) or "var" (ZSTD-compressed store_var). `fills` lists [rows, directory]
## pairs inside `value`: each row with an empty sha256 gets that of directory/row.file.
func ordered(kind: String, path: String, value, fills: Array = []) -> void:
	_mutex.lock()
	_ordered.append({kind = kind, path = path, value = value, fills = fills})
	_mutex.unlock()
	_ordered_wake.post()

## The checksum of a written state, waiting for it if it is still queued ("" if it failed).
func sha(path: String) -> String:
	return _wait_for(path)

## For the run's progress lines: states written, the writer threads' time, the simulation's wait.
func stats() -> Dictionary:
	_mutex.lock()
	var result := {written = written, work_usec = work_usec, waited_usec = waited_usec}
	_mutex.unlock()
	return result

## Writes everything still queued and stops the threads. Returns "" or what failed.
func finish() -> String:
	if not _finished:
		_finished = true
		for i in STATE_THREADS: _state_wake.post()
		_ordered_wake.post()
		for thread in _threads: thread.wait_to_finish()
		_ordered_thread.wait_to_finish()
	_mutex.lock()
	var failed := _failed
	_mutex.unlock()
	return failed

func _state_loop() -> void:
	while true:
		_state_wake.wait()
		_mutex.lock()
		if _states.is_empty():
			_mutex.unlock()
			return
		var job: Dictionary = _states.pop_front()
		_mutex.unlock()
		var began := Time.get_ticks_usec()
		var digest := ""
		var f := FileAccess.open_compressed(job.path, FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD)
		if f != null:
			f.store_var(job.value)
			f.close()
			digest = FileAccess.get_sha256(job.path)
		var spent := Time.get_ticks_usec() - began
		_mutex.lock()
		if digest.is_empty() and _failed.is_empty(): _failed = "Cannot write " + str(job.path)
		_done[job.path] = digest
		work_usec += spent
		written += 1
		_mutex.unlock()
		job.clear()
		_room.post()

func _ordered_loop() -> void:
	while true:
		_ordered_wake.wait()
		_mutex.lock()
		if _ordered.is_empty():
			_mutex.unlock()
			return
		var job: Dictionary = _ordered.pop_front()
		_mutex.unlock()
		for fill: Array in job.fills:
			for row: Dictionary in fill[0]:
				if str(row.get("sha256", "")).is_empty(): row.sha256 = _wait_for(str(fill[1]).path_join(row.file))
		var f: FileAccess
		if job.kind == "json":
			f = FileAccess.open(job.path, FileAccess.WRITE)
			if f != null: f.store_string(JSON.stringify(job.value, "\t"))
		else:
			f = FileAccess.open_compressed(job.path, FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD)
			if f != null: f.store_var(job.value)
		if f == null:
			_mutex.lock()
			if _failed.is_empty(): _failed = "Cannot write " + str(job.path)
			_mutex.unlock()
		else:
			f.close()

func _wait_for(path: String) -> String:
	var began := Time.get_ticks_msec()
	while true:
		_mutex.lock()
		var found = _done.get(path)
		var failed := _failed
		_mutex.unlock()
		if found != null: return found
		if not failed.is_empty(): return ""
		if Time.get_ticks_msec() - began > ORDER_TIMEOUT_MSEC:
			_mutex.lock()
			if _failed.is_empty(): _failed = "No saved state " + path
			_mutex.unlock()
			return ""
		OS.delay_msec(2)
	return ""
