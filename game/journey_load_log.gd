extends RefCounted
## Everything between pressing Drive (or Continue) and the paused journey coming into view,
## a line each in the game's log (`user://logs/godot.log`), for finding what a load spends
## its time on (the user, 9 Dec 2026). Each line: seconds since the press, milliseconds
## since the line before, what happened. Lines from worker threads say so.
## Closed (every call returns at once) outside a load.
static var open := false
static var _start := 0
static var _last := 0
static var _main := 0
static var _lock := Mutex.new()

static func begin(what: String) -> void:
	_lock.lock()
	_start = Time.get_ticks_usec(); _last = _start; _main = OS.get_main_thread_id(); open = true
	_lock.unlock()
	print("LOAD ==== %s · %s · program up for %.1f s" % [what, Time.get_datetime_string_from_system(), Time.get_ticks_msec() * .001])

static func mark(what: String) -> void:
	if not open: return
	_lock.lock()
	var now := Time.get_ticks_usec()
	var line := "LOAD %8.3f s  +%6d ms  %s%s" % [(now - _start) * .000001, roundi((now - _last) * .001), "" if OS.get_thread_caller_id() == _main else "[worker] ", what]
	_last = now
	_lock.unlock()
	print(line)

static func end(what: String) -> void:
	if not open: return
	mark(what)
	print("LOAD ==== ready after %.1f s" % ((Time.get_ticks_usec() - _start) * .000001))
	open = false
