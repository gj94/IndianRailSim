extends RefCounted
const First := preload("res://game/first_alone.gd")

func test_the_first_of_a_kind_runs_alone_and_the_others_after_it():
	var state := {now = 0, most = 0, first_done = false, early = 0, runs = 0}; var lock := Mutex.new(); var threads: Array[Thread] = []
	for i in 6:
		var thread := Thread.new(); threads.append(thread)
		thread.start(func():
			First.run("test-kind", func():
				lock.lock(); state.runs += 1; var first: bool = state.runs == 1
				if not first and not state.first_done: state.early += 1
				lock.unlock()
				OS.delay_msec(30 if first else 5)
				lock.lock(); if first: state.first_done = true
				lock.unlock()))
	for thread in threads: thread.wait_to_finish()
	return true if state.runs == 6 and state.early == 0 else "%d ran, %d of them beside the first" % [state.runs, state.early]

func test_kinds_of_one_lane_take_turns_and_a_known_kind_never_waits():
	if not First.enter("test-a", "test-lane"): return "the first of a kind was not alone"
	var thread := Thread.new(); var said := [false]
	thread.start(func(): said[0] = First.enter("test-b", "test-lane"); if said[0]: First.leave("test-b", "test-lane"))
	OS.delay_msec(20)
	if not thread.is_alive(): return "another kind of the lane did not wait"
	First.leave("test-a", "test-lane"); thread.wait_to_finish()
	if not said[0]: return "the first of the other kind was not alone"
	var held := First.enter("test-c", "test-lane"); var known := First.enter("test-a", "test-lane")
	if held: First.leave("test-c", "test-lane")
	return true if held and not known else "a known kind waited"

## Its own lines are what several threads begin together: every value in it has a type.
func test_no_type_is_left_out_in_it():
	var untyped := RegEx.create_from_string("(?m)^\\t*(static )?var \\w+ *=|\\(\\w+[,)]\\) *->").search(FileAccess.get_file_as_string("res://game/first_alone.gd"))
	return true if untyped == null else "no type: %s" % untyped.get_string()

func test_the_builders_go_through_it():
	for path in ["geographic_world.gd", "own_thread.gd", "geographic_horizon.gd"]:
		if not "first_alone.gd" in FileAccess.get_file_as_string("res://game/" + path): return "%s lets several threads begin together" % path
	return true
