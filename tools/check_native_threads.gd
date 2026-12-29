extends SceneTree
## Many threads ask for the native library at once in a process that has not loaded it yet.
## Prints "NATIVE THREADS <how many were told yes> of <how many asked>". tests/test_native_threads.gd runs it.
const NativeCore := preload("res://sim/native_core.gd")
const ASKING := 12

func _init() -> void:
	var gate := Semaphore.new()
	var threads: Array[Thread] = []
	for i in ASKING:
		var thread := Thread.new(); threads.append(thread)
		thread.start(func() -> bool:
			gate.wait()
			return NativeCore.available())
	OS.delay_msec(100)
	for i in ASKING: gate.post()
	var yes := 0
	for thread in threads: yes += int(thread.wait_to_finish())
	print("NATIVE THREADS %d of %d" % [yes, ASKING])
	quit()
