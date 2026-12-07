extends RefCounted
## Paces how much new mesh data the scenery builders hand to the renderer per frame
## (4 December 2026). A builder thread asks before it commits a mesh; the main thread
## grants BYTES_PER_FRAME each frame. Several chunks finishing together used to upload
## in the same frame (32-71 ms hitches around big stations); now their meshes go to the
## renderer over the following frames, nearest work first as the builders run it.
##
## A mesh larger than a frame's grant is let through once the balance is positive and
## leaves a debt the next frames pay off, so the average is held, not each mesh.
## Never blocks the main thread (it uploads at once), never blocks behind the loading
## screen (`unlimited`), and a builder waits at most WAIT_LIMIT_MS for a grant, so a
## tool with no frame loop cannot hang.
const BYTES_PER_FRAME := 1500000
const CARRY_FRAMES := 2
const WAIT_LIMIT_MS := 400
static var _mutex := Mutex.new()
static var _balance := 0
static var unlimited := true      # until the first grant: tools, tests
static var granted_frames := 0
static var bytes_total := 0       # all bytes asked for (the frame trace reads these)
static var waits := 0
static var wait_ms_total := 0.0

## Main thread, once a frame.
static func grant(free_run: bool) -> void:
	_mutex.lock()
	unlimited=free_run
	_balance=mini(_balance+BYTES_PER_FRAME,BYTES_PER_FRAME*CARRY_FRAMES)
	granted_frames+=1
	_mutex.unlock()

## A builder, before committing `bytes` of mesh data.
static func acquire(bytes: int) -> void:
	var main:=OS.get_thread_caller_id()==OS.get_main_thread_id()
	var began:=Time.get_ticks_usec()
	var waited:=false
	while true:
		_mutex.lock()
		if main or unlimited or _balance>0 or Time.get_ticks_usec()-began>WAIT_LIMIT_MS*1000:
			_balance-=bytes;bytes_total+=bytes
			if waited:
				waits+=1;wait_ms_total+=(Time.get_ticks_usec()-began)*.001
			_mutex.unlock()
			return
		_mutex.unlock()
		waited=true
		OS.delay_usec(1000)

## Vertex and index data of a surface about to be committed.
static func size_of(arrays: Array) -> int:
	var vertices: int=arrays[Mesh.ARRAY_VERTEX].size() if arrays[Mesh.ARRAY_VERTEX]!=null else 0
	var indices: int=arrays[Mesh.ARRAY_INDEX].size() if arrays[Mesh.ARRAY_INDEX]!=null else 0
	return vertices*40+indices*4
