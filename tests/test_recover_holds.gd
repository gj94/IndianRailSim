extends RefCounted
## Rule recover_holds (sim/timetable.gd, 11 Dec 2026): a late train leaves a booked
## stop at its booked departure if it can, standing at least a minute (two where
## the day books two minutes or more of station time); on single line and at a
## reversal the whole booked dwell is stood.
const Clock := preload("res://sim/world_clock.gd")
const Line := preload("res://sim/layouts/first_line.gd")

func _timetable(stop: Dictionary) -> RefCounted:
	var w := Line.build()
	var call := {block = "mrt_loop", minutes_from_origin = 4, direction = 1}
	call.merge(stop)
	var result := w.set_timetable("T1", {departure = "08:00", stops = [
		{block = "cpm_p1", minutes_from_origin = 0, direction = 1}, call,
		{block = "kdp_plat", minutes_from_origin = 20, direction = 1}]})
	assert(result.ok, result.reason)
	var tt = w.trains.T1.timetable
	tt.index = 1
	return tt

func _left(tt, late_minutes: float) -> float:
	var booked: float = tt.planned_arrival(1)
	tt.actual_arrivals[1] = booked + late_minutes * 60.0
	tt.passenger_release = 0.0
	return (tt.release_time() - booked) / 60.0

func test_a_train_five_minutes_late_into_a_ten_minute_stop_stands_five():
	var tt = _timetable({dwell_minutes = 10.0, booked_wait_minutes = 9.0})
	return is_equal_approx(_left(tt, 5.0), 10.0)

func test_a_train_on_time_leaves_at_its_booked_departure():
	var tt = _timetable({dwell_minutes = 10.0, booked_wait_minutes = 9.0})
	return is_equal_approx(_left(tt, 0.0), 10.0)

func test_however_late_it_stands_a_minute_at_a_small_station():
	var tt = _timetable({dwell_minutes = 10.0, booked_wait_minutes = 9.0})
	return is_equal_approx(_left(tt, 30.0), 31.0)

func test_however_late_it_stands_two_minutes_at_a_larger_station():
	var tt = _timetable({dwell_minutes = 10.0, booked_wait_minutes = 7.0})
	return is_equal_approx(_left(tt, 30.0), 32.0) and is_equal_approx(_left(_timetable({dwell_minutes = 5.0}), 30.0), 32.0)

func test_on_single_line_the_whole_booked_stop_is_stood():
	var tt = _timetable({dwell_minutes = 10.0, booked_wait_minutes = 9.0})
	tt.stops[1].single_line = true
	return is_equal_approx(_left(tt, 5.0), 15.0)

func test_with_the_rule_off_the_whole_booked_stop_is_stood():
	var tt = _timetable({dwell_minutes = 10.0, booked_wait_minutes = 9.0})
	tt.get_script().recover_holds = false
	var left := _left(tt, 5.0)
	tt.get_script().recover_holds = true
	return is_equal_approx(left, 15.0)
