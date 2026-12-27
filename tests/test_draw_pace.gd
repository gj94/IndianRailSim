extends RefCounted
## The builders' allowance of things to draw a frame (game/draw_pace.gd, docs/train-hitches.md).
const Pace := preload("res://game/draw_pace.gd")

func _on_thread(work: Callable) -> int:
	var t := Thread.new()
	var began := Time.get_ticks_usec()
	t.start(work)
	t.wait_to_finish()
	return Time.get_ticks_usec() - began

func test_a_builder_waits_only_in_play_and_only_over_the_allowance() -> Variant:
	var was := Pace.open
	# (No frame is drawn while a test runs: a wait lasts its full patience.)
	Pace._frame = -1; Pace.open = false
	var shut := _on_thread(func(): for i in 20: Pace.room(Pace.PER_FRAME))
	Pace.open = true
	var within := _on_thread(func(): Pace.room(Pace.PER_FRAME / 2); Pace.room(Pace.PER_FRAME / 2))
	var over := _on_thread(func(): Pace.room(1))
	var began := Time.get_ticks_usec()
	for i in 20: Pace.room(Pace.PER_FRAME)
	var main := Time.get_ticks_usec() - began
	Pace._frame = -1
	var large := _on_thread(func(): Pace.room(Pace.PER_FRAME * 3))
	Pace.open = was
	if shut >= Pace.PATIENCE_USEC: return "a builder waited with no journey in play"
	if within >= Pace.PATIENCE_USEC: return "a builder waited within the allowance"
	if over < Pace.PATIENCE_USEC: return "a builder went over the allowance without waiting"
	if main >= Pace.PATIENCE_USEC: return "the main thread waited"
	if large >= Pace.PATIENCE_USEC: return "a node larger than the allowance never has its turn"
	return true

func test_closing_the_journey_lets_a_waiting_builder_go() -> Variant:
	var was := Pace.open
	Pace._frame = -1; Pace.open = true
	Pace.room(0)
	var t := Thread.new()
	t.start(func() -> int:
		Pace.room(Pace.PER_FRAME)
		var began := Time.get_ticks_usec()
		Pace.room(Pace.PER_FRAME)
		return Time.get_ticks_usec() - began)
	OS.delay_msec(20)
	Pace.open = false
	var waited: int = t.wait_to_finish()
	Pace.open = was
	return true if waited < Pace.PATIENCE_USEC else "it waited %d ms after the journey closed" % (waited / 1000)
