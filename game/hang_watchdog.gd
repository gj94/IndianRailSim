extends RefCounted
## Main-loop stall recorder. The main thread marks the stage it is in; a
## sleeping watchdog thread appends a line to user://logs/hang.jsonl when the
## main thread stops marking for STALL_MS, and again when it recovers. The
## frame stages include RenderingServer's pre/post-draw signals, so a stall
## inside the renderer or the graphics driver ("draw" without "drawn") is told
## apart from one inside game scripts. No scene-tree access off the main thread.
const STALL_MS := 1500   # was 4000; the 1 FPS frames of 2 December were 2-4.5 s each
const MAX_BYTES := 256*1024
var path := "user://logs/hang.jsonl"
var _mutex := Mutex.new()
var _thread := Thread.new()
var _stage := "start"
var _detail := ""
var _beat := 0
var _frames := 0
var _stop := false
var _header := {}
## The running recorder, so sound nodes and mixer helpers can mark themselves too.
static var current = null
const SLOW_MS := 100

## Marks where the main thread is (a stall names it) without needing the game.
static func mark(stage: String) -> void:
	if current!=null:current.at(stage)

## Records a single call that took SLOW_MS or more, with its name.
static func slow(where: String, ms: float) -> void:
	if current!=null and ms>=SLOW_MS:current._append({event="slow",where=where,ms=snappedf(ms,.1),wall_ms=Time.get_ticks_msec()})

func start(header: Dictionary, directory: String="user://logs") -> void:
	path=directory.path_join("hang.jsonl")
	_header=header.duplicate(true)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	_beat=Time.get_ticks_msec()
	current=self
	RenderingServer.frame_pre_draw.connect(_pre_draw)
	RenderingServer.frame_post_draw.connect(_post_draw)
	_thread.start(_watch,Thread.PRIORITY_LOW)

func at(stage: String, detail: String="") -> void:
	_mutex.lock()
	_stage=stage;_detail=detail;_beat=Time.get_ticks_msec()
	_mutex.unlock()

func _pre_draw() -> void:
	_mutex.lock();_frames+=1;_mutex.unlock()
	at("draw")

func _post_draw() -> void:
	at("drawn")

func close() -> void:
	if current==self:current=null
	if not _thread.is_started():return
	_mutex.lock();_stop=true;_mutex.unlock()
	_thread.wait_to_finish()
	if RenderingServer.frame_pre_draw.is_connected(_pre_draw):RenderingServer.frame_pre_draw.disconnect(_pre_draw)
	if RenderingServer.frame_post_draw.is_connected(_post_draw):RenderingServer.frame_post_draw.disconnect(_post_draw)

func _watch() -> void:
	var stalled_since:=0
	var stalled_stage:=""
	var reported:=0
	while true:
		OS.delay_msec(500)
		_mutex.lock()
		var stopping:=_stop;var beat:=_beat;var stage:=_stage;var detail:=_detail;var frames:=_frames
		_mutex.unlock()
		if stopping:return
		var now:=Time.get_ticks_msec()
		var gap:=now-beat
		if gap>=STALL_MS:
			# One line at the start of a stall, then every 30 s while it lasts.
			if stalled_since!=beat or gap-reported>=30000:
				if stalled_since!=beat:reported=0
				stalled_since=beat;stalled_stage=stage;reported=gap
				_append({event="stall",gap_ms=gap,stage=stage,detail=detail,frames=frames,wall_ms=now})
		elif stalled_since!=0:
			_append({event="recovered",after_ms=reported,stage=stalled_stage,frames=frames,wall_ms=now})
			stalled_since=0

## The watchdog's thread and the main thread (slow()) both write: one at a time (thread
## audit, 10 December 2026). Only file writes inside the lock.
var _file_lock := Mutex.new()
func _append(row: Dictionary) -> void:
	_file_lock.lock()
	_write(row)
	_file_lock.unlock()

func _write(row: Dictionary) -> void:
	var exists:=FileAccess.file_exists(path)
	var file:=FileAccess.open(path,FileAccess.READ_WRITE if exists else FileAccess.WRITE)
	if file==null:return
	if file.get_length()>MAX_BYTES:
		file.close();file=FileAccess.open(path,FileAccess.WRITE)
		if file==null:return
	file.seek_end()
	if file.get_length()==0 or row.event=="stall" and _header.get("written",false)==false:
		var head:=_header.duplicate();head.erase("written");head.event="session"
		file.store_line(JSON.stringify(head));_header.written=true
	file.store_line(JSON.stringify(row))
	file.flush();file.close()
