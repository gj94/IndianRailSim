extends RefCounted
## tools/whole_map/wide_count.gd finds what the rule for wide trains holds up, and nothing where the rule has no part.
const Count := preload("res://tools/whole_map/wide_count.gd")
const Lines := preload("res://tests/test_wide_trains.gd")

## T stands at the narrow place of line A, U wants to pass it on line B. Counted: [waits, seconds of the longest].
static func _pass(gap: float, stands: String, asks: String) -> Array:
	var w := Lines._lines(gap)
	Lines._train(w, "T", stands, "A1", 550.0)
	var u := Lines._train(w, "U", asks, "B0", 700.0); u.automatic = true
	w.set_timetable("U", {departure = "08:00", stops = [{block = "B0", position_m = 700.0, minutes_from_origin = 0.0}, {block = "B2", position_m = 600.0, minutes_from_origin = 5.0}]})
	w.dispatcher().enabled = true
	var c := Count.new()
	for i in 6000: w.step(.1); c.look(w)
	if c.looks < 50 or not c.forbidden.is_empty(): return [-1, 0]
	var longest := 0.0
	for k: String in c.kept:
		if not k.begins_with("U|SB|T"): return [-2, 0]
		longest = maxf(longest, c.kept[k].seconds)
	return [c.kept.size(), longest]

func test_a_wait_beside_a_wide_train_is_found():
	for case in [[Lines.EMU, Lines.EXPRESS], [Lines.EXPRESS, Lines.EMU], [Lines.EMU, Lines.EMU]]:
		var got := _pass(3.9, case[0], case[1])
		if got[0] != 1 or got[1] < 240.0: return "%s passes %s: %s" % [case[1], case[0], got]
	return true

func test_nothing_is_found_where_the_rule_has_no_part():
	for case in [[3.9, Lines.EXPRESS, Lines.EXPRESS], [4.3, Lines.EMU, Lines.EMU], [3.4, Lines.EXPRESS, Lines.EXPRESS]]:
		var got := _pass(case[0], case[1], case[2])
		if got[0] != 0: return "%.1f m, %s passes %s: %s" % [case[0], case[2], case[1], got]
	return true

func test_a_route_taken_back_is_found():
	for next in [Lines.EMU, Lines.EXPRESS]:
		var w := Lines._lines(3.9); var c := Count.new()
		Lines._train(w, "T", Lines.EXPRESS, "A0", 900.0); Lines._train(w, "U", Lines.EXPRESS, "B0", 900.0); Lines._train(w, "V", next, "A0", 600.0)
		if not w.set_route("SA", "EA").ok or not w.set_route("SB", "EB").ok: return "two expresses are not let in"
		w.step(.05); c.look(w); w.trains.T.lifecycle = "stored"; w.step(.05); c.look(w)
		if c.backs.size() != (1 if next == Lines.EMU else 0): return "%s next: %s" % [next, c.backs]
	return true

## Put there by hand, past the interlocking: two at the place at once, and two routes over it.
func test_what_the_rule_forbids_is_found():
	for case in [[Lines.EMU, Lines.EXPRESS, true], [Lines.EMU, Lines.EMU, true], [Lines.EXPRESS, Lines.EXPRESS, false]]:
		var w := Lines._lines(3.9); var c := Count.new()
		Lines._train(w, "T", case[0], "A1", 550.0); Lines._train(w, "U", case[1], "B1", 550.0)
		c.look(w)
		if (c.forbidden.keys() == ["BODIES|T|U|A1"]) != case[2]: return "side by side, %s: %s" % [case, c.forbidden]
		w = Lines._lines(3.9); c = Count.new()
		Lines._train(w, "T", Lines.EXPRESS, "A0", 900.0); Lines._train(w, "U", Lines.EXPRESS, "B0", 900.0)
		if not w.set_route("SA", "EA").ok or not w.set_route("SB", "EB").ok: return "two expresses are not let in"
		w.trains.T.stock_kind = "ported:" + case[0]; w.trains.U.stock_kind = "ported:" + case[1]
		c.look(w)
		if (c.forbidden.size() == 2) != case[2]: return "two routes, %s: %s" % [case, c.forbidden]
	return true
