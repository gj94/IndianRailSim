extends RefCounted
## Threads that ask for the native library while another still loads it must get its answer, not a
## no (28 Dec 2026: 11 of 12 were told there was none and would have used the scripts).
const NativeCore := preload("res://sim/native_core.gd")

func test_every_thread_that_asks_at_once_gets_the_library():
	if not NativeCore.available(): return "The native core is not built"
	for round in 5: # a fresh process each time: a library is loaded only once in one
		var said: Array = []
		var code := OS.execute(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"),
			"--script", "res://tools/check_native_threads.gd"], said, true)
		var text := "".join(said)
		if code != 0 or not "NATIVE THREADS 12 of 12" in text: return "Exit %d: %s" % [code, text.right(300)]
	return true
