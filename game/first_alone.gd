extends RefCounted
## The first job of a kind runs alone; the others of its kind wait for it, then go on a few milliseconds apart.
##
## The engine finds out how to work out a sum of values without a declared type (`a - b`) when a script's line runs for the first time,
## and keeps that beside the line: first the types, then the function for them (gdscript_vm.cpp, OPCODE_OPERATOR). A second thread that
## comes to the same line in between finds the types right and calls a function that is not there yet: the game stops at address 0. The
## section builders all begin the same code at the same moment, so about one start in forty ended so (1 January 2027; the dump of one:
## two Vector3, the answer made ready, the call to nothing). tools/untyped_race.gd shows it within seconds, and never when the script
## has run once before.
##
## So nothing in here may leave a type out, and code that several threads begin together goes through run() or enter() and leave().
static var _lock := Mutex.new()
static var _seen: Dictionary[String, int] = {}       # kind -> jobs done alone
static var _lanes: Dictionary[String, Mutex] = {}

## Before a job. Kinds that share code share a `lane`; `times`: how many of the kind run alone. True: this one is alone, and must leave().
static func enter(kind: String, lane: String = "", times: int = 1) -> bool:
	var name: String = kind if lane.is_empty() else lane
	_lock.lock()
	var known: bool = _seen.get(kind, 0) >= times
	if not known and not _lanes.has(name): _lanes[name] = Mutex.new()
	var gate: Mutex = null if known else _lanes[name]
	_lock.unlock()
	if known: return false
	gate.lock()
	_lock.lock()
	known = _seen.get(kind, 0) >= times
	_lock.unlock()
	if not known: return true
	# It has waited for the first: not in step with the others that did.
	OS.delay_usec(4000)
	gate.unlock()
	return false

static func leave(kind: String, lane: String = "") -> void:
	var name: String = kind if lane.is_empty() else lane
	_lock.lock()
	var done: int = _seen.get(kind, 0)
	_seen[kind] = done + 1
	var gate: Mutex = _lanes[name]
	_lock.unlock()
	gate.unlock()

static func run(kind: String, work: Callable) -> void:
	var alone: bool = enter(kind)
	work.call()
	if alone: leave(kind)
