extends RefCounted
## The loading screen from the first moment to the lifted curtain (docs/first-start.md):
## one bar that never runs backwards, scenery let in by the helping, and nothing of it
## where there is no window.
const Curtain := preload("res://game/loading_curtain.gd")
const Loading := preload("res://game/loading_screen.gd")
const StartScreen := preload("res://game/start_screen.gd")

func _screen() -> Control:
	var screen: Control = Loading.new()
	screen._ready()
	return screen

func test_the_bar_never_runs_backwards_and_ends_full():
	var screen := _screen()
	var last := 0.0
	var steps := [[0, 0, 0], [10, 0, 400], [40, 100, 400], [40, 100, 900], [60, 300, 900], [80, 900, 900]]
	for step in steps:
		screen.pipelines(step[1], step[2], false)
		screen.report(step[0], 80, "", 1, 1, 0)
		if screen._bar < last: return "from %.3f back to %.3f at %s" % [last, screen._bar, step]
		last = screen._bar
	screen.free()
	return true if is_equal_approx(last, 1.0) else "all in, all through, and the bar stands at %.3f" % last

func test_scenery_alone_does_not_fill_the_bar_while_the_driver_works():
	var screen := _screen()
	screen.pipelines(0, 500, false); screen.report(80, 80, "", 0, 0, 0)
	var full: float = screen._bar
	screen.free()
	return true if full < .5 else "%.2f with no pipeline ready" % full

func test_scenery_waits_only_while_the_curtain_hangs():
	var curtain := Curtain.new()
	curtain.attached(1000)
	return true if curtain.may_attach() else "no curtain, and yet scenery is held back"

func test_threads_are_free_only_when_all_of_them_ran_at_once():
	if not Curtain._side_by_side(PackedInt64Array([100, 900, 1500])): return "three that overlapped"
	return true if not Curtain._side_by_side(PackedInt64Array([100, 900, 100 + Curtain.MOMENT_USEC])) else "one began after another had ended"

func test_without_a_window_there_is_no_screen_and_no_wait():
	if StartScreen.up(): return "a screen before there is one"
	if StartScreen.beat("anything", .5): return "a beat drew a frame with no screen"
	return true if Curtain.new().update(null, true) else "the curtain held a headless world back"

class Listener extends Node:
	var heard := []
	func _notification(what: int) -> void:
		if what in [NOTIFICATION_WM_CLOSE_REQUEST, NOTIFICATION_APPLICATION_FOCUS_OUT]: heard.append(what)

func test_the_close_button_pressed_during_the_set_up_reaches_the_journey_once():
	var Screen := preload("res://game/start_screen.gd")
	var tree: SceneTree = Engine.get_main_loop()
	Screen.show(tree)
	tree.root.close_requested.emit()
	tree.root.focus_exited.emit(); tree.root.focus_entered.emit()
	Screen.drop()
	var journey := Listener.new()
	Screen.tell(journey); Screen.tell(journey)
	var heard: Array = journey.heard.duplicate()
	journey.free()
	return true if heard == [Node.NOTIFICATION_WM_CLOSE_REQUEST] else "heard %s" % str(heard)
