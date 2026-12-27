extends RefCounted
## How many things to draw may be made in one frame of play by the threads that build scenery.
##
## Godot 4.7 works out a mesh node's draw records (every surface, with all its graphics
## programs looked up) in the first frame drawn after the node is MADE, whether or not it is
## in the scene. A region of scenery is 1,000 to 2,000 nodes, made by a thread in a few
## milliseconds and added to the scene a few a frame (geographic_world.gd _activate): the
## adding cost nothing, and the one frame after the making took 15 to 30 ms longer
## (docs/train-hitches.md, 24 December 2026).
##
## A builder calls room() before each node it makes. Over the frame's count it waits for the
## next frame. Behind the loading screen, on the main thread and in tests nobody waits.
const PER_FRAME := 120          # surfaces, of all the builders together; about 4 usec each
const PATIENCE_USEC := 100000   # a window that draws nothing (minimised) must not hold a builder up

static var open := false        # in play (geographic_world.gd)
static var waited := 0          # times a builder waited, for the traces
static var _lock := Mutex.new()
static var _frame := -1
static var _made := 0

static func room(surfaces: int) -> void:
	if not open or OS.get_thread_caller_id() == OS.get_main_thread_id(): return
	var began := Time.get_ticks_usec()
	while open:
		_lock.lock()
		var frame := Engine.get_frames_drawn()
		if frame != _frame: _frame = frame; _made = 0
		# (One node over the count is let through in an empty frame, however large.)
		var fits := _made == 0 or _made + surfaces <= PER_FRAME
		if fits: _made += surfaces
		else: waited += 1
		_lock.unlock()
		if fits or Time.get_ticks_usec() - began > PATIENCE_USEC: return
		OS.delay_usec(500)

static func mesh(m: Mesh) -> void:
	if open and m != null: room(m.get_surface_count())
