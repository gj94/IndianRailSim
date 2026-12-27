extends RefCounted
## What is handed to the render thread must still be there when its turn comes: the release
## engine calls a method of a freed object without looking and crashes (docs/train-hitches.md).

## In a function of its own: what get_ref() gives stays alive to the end of the function that asked.
static func _there(weak: WeakRef) -> bool: return weak.get_ref() != null

func test_a_question_to_the_renderer_keeps_its_asker():
	var curtain: RefCounted = preload("res://game/loading_curtain.gd").new()
	var asked: Callable = curtain._question()
	var weak: WeakRef = weakref(curtain)
	curtain = null
	if not _there(weak) or not asked.is_valid(): return "the loading curtain is gone before the renderer answers"
	asked = Callable()
	if _there(weak): return "the question keeps the curtain for ever"
	var memory: RefCounted = preload("res://game/geographic_world.gd").VideoMemory.new()
	asked = memory.question(); weak = weakref(memory); memory = null
	if not _there(weak) or not asked.is_valid(): return "the video memory reading is gone before the renderer answers"
	return true

class Kept extends "res://game/render_telemetry.gd":
	static var last: Callable
	func _enqueue(work: Callable) -> void: last = work
	func _read(_viewport: RID) -> Vector2: return Vector2.ONE

func test_the_frame_timing_keeps_its_asker():
	var timing := Kept.new()
	timing.sample(RID())
	var weak: WeakRef = weakref(timing)
	timing = null
	var ok: bool = weak.get_ref() != null and Kept.last.is_valid()
	Kept.last = Callable()
	return ok

## Any new place that hands the render thread a plain method of an object.
func test_no_plain_method_is_handed_to_the_render_thread():
	var allowed := {"start_screen.gd": "_drawn", "pool_job.gd": "func():", "frame_threads.gd": "func():", "render_telemetry.gd": "work", "loading_curtain.gd": "_question()", "geographic_world.gd": "_video_memory.question()"} # static, a lambda of a static, or bound to the asker
	for name in DirAccess.get_files_at("res://game"):
		if not name.ends_with(".gd"): continue
		for line in FileAccess.get_file_as_string("res://game/" + name).split("\n"):
			var at := line.find("call_on_render_thread(")
			if at < 0 or line.strip_edges().begins_with("#"): continue
			# (Bound to its asker, or a lambda in the one static function there: the next test holds it to that.)
			if name == "glass_water.gd" and (line.strip_edges().ends_with("self))") or line.strip_edges().ends_with("(func():")): continue
			if not line.substr(at + 22).begins_with(allowed.get(name, "\n")): return "%s hands the render thread %s: bind the asker to it" % [name, line.strip_edges()]
	return true

func test_the_windscreen_water_is_kept_till_its_work_is_done():
	var water: RefCounted = preload("res://game/glass_water.gd").new()
	var asked: Callable = water._create.bind(water)
	var weak: WeakRef = weakref(water)
	water = null
	if not _there(weak) or not asked.is_valid(): return "the water is gone before the render thread makes it"
	asked = Callable()
	if _there(weak): return "the work keeps the water for ever"
	return true
