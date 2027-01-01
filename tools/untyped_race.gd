extends SceneTree
## <godot console> --headless --script tools/untyped_race.gd -- --way=together (crashes within seconds) or --way=first (runs through, 40 s)
## The engine's fault by itself (game/first_alone.gd): fresh scripts full of untyped sums, each run for the first time by several threads at once (--way=together),
## or by one thread first and then by all (--way=first).
const LINES := 400
func _initialize() -> void:
	var first := "--way=first" in OS.get_cmdline_user_args(); var until := Time.get_ticks_msec() + 40000; var rounds := 0
	while Time.get_ticks_msec() < until:
		var text := "extends RefCounted\n# %d\nstatic func run(gate: Array, a, b):\n\tgate[0].wait()\n\tvar c = a\n" % rounds
		for i in LINES: text += "\tc = a - b\n" if i % 2 == 0 else "\tc = c + b\n"
		text += "\treturn c\n"
		var script := GDScript.new(); script.source_code = text; script.reload()
		var gate := [Semaphore.new()]; var threads := []
		if first: gate[0].post(); script.run(gate, Vector3(1, 2, 3), Vector3(3, 2, 1))
		for t in 10:
			var thread := Thread.new(); thread.start(func(): script.run(gate, Vector3(1, 2, 3), Vector3(3, 2, 1))); threads.append(thread)
		OS.delay_usec(300)
		for t in 10: gate[0].post()
		for thread in threads: thread.wait_to_finish()
		rounds += 1
	print("RACE ran through, ", rounds, " scripts, ", "one first" if first else "all together"); quit()
