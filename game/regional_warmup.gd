extends RefCounted
## Reads the five new lines' scenery data while the railway and the world view are set
## up (docs/regional-loading.md): the region lattice of game/scenery_regions.gd (the
## line files and ghat.json, about 70-100 ms), the ghat works' data
## (game/ghat_data.gd) and the industry list (game/industry_view.gd). Each is read once
## under its own lock; without this the first scenery builder to ask reads it while
## the others that need it wait. On a pool thread: the main thread is not held up.
## main.gd calls start() once before the world view is built. Nothing changes in what
## is built: the same data, read earlier.
const PoolJob := preload("res://game/pool_job.gd")
const Regions := preload("res://game/scenery_regions.gd")
const GhatData := preload("res://game/ghat_data.gd")
const Industry := preload("res://game/industry_view.gd")

static var _task := -1
static var last_ms := 0.0

static func start() -> void:
	if _task>=0:return
	_task=PoolJob.add_task(_warm,false,"Regional scenery data")

static func _warm() -> void:
	var began:=Time.get_ticks_usec()
	warm()
	last_ms=(Time.get_ticks_usec()-began)/1000.0
	# The pool wants every task waited for: the main thread does it once this is done.
	_join.call_deferred()

## The same reads, on the calling thread (tests and tools).
static func warm() -> void:
	Regions.tamil_nadu(0.0,0.0)
	GhatData.get_data()
	Industry.sites()

static func _join() -> void:
	if _task<0:return
	PoolJob.wait_for_task_completion(_task)
	_task=-1
