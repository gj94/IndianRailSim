extends RefCounted
## People walking in the rain are asked about a roof over them a few at a time
## (game/weather_umbrellas.gd _roof_over(); docs/train-hitches.md, 25 December 2026).

class Counted extends "res://game/weather_umbrellas.gd":
	var asked := 0
	var slow := 0
	func _walker_covered(_at: Vector3) -> bool:
		asked += 1
		if slow > 0: OS.delay_usec(slow)
		return false

func test_an_answer_holds_and_is_renewed():
	var u := Counted.new()
	var now := 5000000
	var first := u._roof_over(1, Vector3.ZERO, now)
	for k in 10: u._roof_over(1, Vector3.ZERO, now + 1000 * k)
	var held := u.asked
	u._roof_over(1, Vector3.ZERO, now + u.ASK_AGAIN + 1)
	var renewed := u.asked
	u.free()
	if first: return "the answer itself is given at once"
	if held != 1: return "asked %d times while the answer held" % held
	return true if renewed == 2 else "not renewed after its time"

func test_a_crowd_is_not_asked_in_one_frame():
	var u := Counted.new()
	u.slow = 200
	for id in 100: u._roof_over(id, Vector3.ZERO, 5000000)
	var in_one := u.asked
	for frame in range(1, 240):
		for id in 100: u._roof_over(id, Vector3.ZERO, 5000000 + frame * 16000)
	var in_all: int = u._walker_cache.size()
	u.free()
	if in_one > 4: return "%d walkers asked about in one frame" % in_one
	return true if in_all >= 100 else "only %d of 100 walkers asked about in four seconds" % in_all
