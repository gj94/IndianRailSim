extends RefCounted
## physics_booking.gd slack (8 Dec 2026, docs/timetable-realism.md): where the
## recovery allowance is booked, and the major stations found from the railway alone.
const Booking = preload("res://tools/timetables/physics_booking.gd")

## A small railway: A (an end, three faces) - B (two faces) - C (three faces, lines to D
## and, through the cabin K, to E) - D (three faces) - G (an end, two faces); C - K - E (an end,
## two faces). F stands alone with three faces and a depot, H with six faces.
func model() -> Dictionary:
	var stations := {}
	var roads := {}
	var faces := {"A": 3, "B": 2, "C": 3, "D": 3, "G": 2, "K": 0, "E": 2, "F": 3, "H": 6}
	for code: String in faces:
		var list := []
		for k in maxi(1, faces[code]):
			var r := "%s_P%d" % [code, k + 1]
			list.append(r)
			roads[r] = {station = code, face = k < faces[code]}
		stations[code] = {code = code, roads = list, halt = false, cabin = code == "K", depot = code == "F"}
	var links := {}
	var join := func(a: String, b: String) -> void:
		links[a + "_P1|1"] = links.get(a + "_P1|1", []) + [[b + "_P1", 1, [], []]]
		links[b + "_P1|-1"] = links.get(b + "_P1|-1", []) + [[a + "_P1", -1, [], []]]
	join.call("A", "B"); join.call("B", "C"); join.call("C", "D"); join.call("C", "K"); join.call("K", "E"); join.call("D", "G")
	return {stations = stations, roads = roads, links = links, timed = []}

func booker(m: Dictionary) -> Booking:
	var w := {stations = [{code = "A"}, {code = "B"}, {code = "C"}, {code = "D"}]}
	return Booking.new(w, m, .07)

func test_majors_are_junctions_ends_and_depots_with_three_faces():
	var found := Booking.majors(model())
	var want := {"A": true, "C": true, "F": true, "H": true}
	if found.keys().size() != want.size():return "majors %s, want A, C, F, H" % [found.keys()]
	for code in want:
		if not found.has(code):return "%s not major: %s" % [code, found.keys()]
	var near := Booking.neighbours(model(), "C")
	if not (near.has("B") and near.has("D") and near.has("E")) or near.has("K"):return "C's neighbours through the cabin: %s" % [near.keys()]
	return true

func test_off_by_default_spreads_the_whole_allowance():
	var b := booker(model())
	b._cache[b._key("t", [1, 2], true, true, 0.0)] = [0.0, 600.0]
	var out := b.booked(null, "t", [1, 2], true, true, 0.0)
	if not b.slack.is_empty() or not b.major.is_empty():return "slack set by default"
	return true if is_equal_approx(float(out[1]), 642.0) else "booked %s, want 642" % [out]

func test_slack_spreads_part_and_books_the_rest_before_a_major_call():
	var b := booker(model())
	b.set_slack({"spread": .04, "major_seconds": 120.0})
	b._cache[b._key("t", [1, 2], true, true, 0.0)] = [0.0, 600.0]
	b._cache[b._key("t", [0, 1], true, true, 0.0)] = [0.0, 600.0]
	b._cache[b._key("t", [1, 2, 3], true, true, 0.0)] = [0.0, 600.0, 900.0]
	b._cache[b._key("t", [1, 2], true, false, 0.0)] = [0.0, 600.0]
	# Into C (major): 4 % spread and two minutes more on the arrival.
	var into_major := b.booked(null, "t", [1, 2], true, true, 0.0)
	if not is_equal_approx(float(into_major[1]), 624.0 + 120.0):return "into a major call %s, want 744" % [into_major]
	# Into B (not major): the spread only.
	var into_minor := b.booked(null, "t", [0, 1], true, true, 0.0)
	if not is_equal_approx(float(into_minor[1]), 624.0):return "into a wayside call %s, want 624" % [into_minor]
	# Passing C on the way to D: no slack at C, none at D (not major).
	var through := b.booked(null, "t", [1, 2, 3], true, true, 0.0)
	if not (is_equal_approx(float(through[1]), 624.0) and is_equal_approx(float(through[2]), 936.0)):return "through a major station %s" % [through]
	# A run that ends at C without a call there (towards a portal): no slack.
	var no_call := b.booked(null, "t", [1, 2], true, false, 0.0)
	if not is_equal_approx(float(no_call[1]), 624.0):return "no call at the major station %s" % [no_call]
	b.set_slack({})
	return true if is_equal_approx(float(b.booked(null, "t", [1, 2], true, true, 0.0)[1]), 642.0) else "set_slack({}) did not restore the spread allowance"
