extends RefCounted
## A train wider than the list of close tracks is made for (ported_stock.gd WIDE_HALF, the suburban EMUs) and what may stand
## or run beside it: the second list of sim/track_fouling.gd and how sim/fouling.gd asks it (docs/chennai/emu.md). Two made-up
## lines side by side, A and B, three tracks each with a signal before every one; the list is measured on them, not written.
const Close := preload("res://sim/track_fouling.gd")
const Fouling := preload("res://sim/fouling.gd")
const Stock := preload("res://sim/stock/ported_stock.gd")
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const EMU := "emu_chn"
const EXPRESS := "lhb"

class Said:
	var wrong := PackedStringArray()
	func check(right: bool, words: String) -> void:
		if not right: wrong.append(words)
	func said(): return true if wrong.is_empty() else "%d: %s" % [wrong.size(), "; ".join(wrong.slice(0, 5))]

## The lines 9 m apart, but `gap` from 300 m to 700 m of their middle tracks.
static func _lines(gap: float, wide: bool = true) -> RailWorld:
	var w := RailWorld.new()
	for line in ["A", "B"]:
		for i in 4: w.graph.add_node("%s_%d" % [line, i], Vector3(-1500.0 + 1000.0 * i, 0, 0.0 if line == "A" else 9.0))
		for i in 3:
			if line == "B" and i == 1:
				w.graph.add_edge("B1", "B_1", "B_2", [Vector3(-500, 0, 9), Vector3(-300, 0, 9), Vector3(-200, 0, gap), Vector3(200, 0, gap), Vector3(300, 0, 9), Vector3(500, 0, 9)])
			else: w.graph.add_edge("%s%d" % [line, i], "%s_%d" % [line, i], "%s_%d" % [line, i + 1])
		w.add_signal("S" + line, line + "0", 1, 40.0)
		w.add_signal("E" + line, line + "1", 1, 40.0)
		w.add_signal("X" + line, line + "2", 1, 40.0)
		w.add_signal("W" + line, line + "2", -1, 40.0)
	w.set_fouls(Close.both(w.graph) if wide else Close.of(w.graph))
	return w

static func _train(w: RailWorld, id: String, stock: String, edge: String, head: float, dir: int = 1) -> Train:
	var t := Train.new(id, 200.0)
	t.stock_kind = "ported:" + stock
	w.place_train(t, edge, head, dir)
	return t

static func _asked(w: RailWorld, line: String) -> String: return w.route_reason("S" + line, "E" + line)

## One stands at the narrow place, the other asks to pass: with 3.9 m between the tracks two expresses may, no EMU beside
## anything. With 3.4 m nobody may, with 4.3 m everybody.
func test_who_may_pass_whom():
	var t := Said.new()
	for case in [[3.4, "today"], [3.9, "wide"], [4.3, ""]]:
		for stands in [EMU, EXPRESS]:
			for asks in [EMU, EXPRESS]:
				for lines in [["A", "B"], ["B", "A"]]:
					var w := _lines(case[0])
					_train(w, "T", stands, lines[0] + "1", 550.0)
					_train(w, "U", asks, lines[1] + "0", 900.0)
					var shut: bool = case[1] == "today" or (case[1] == "wide" and EMU in [stands, asks])
					var said := _asked(w, lines[1])
					t.check((said != "") == shut and (not shut or "occupied by T" in said), "%s asks to pass %s on %s, %.1f m: '%s'" % [asks, stands, lines[0], case[0], said])
					# And a route set, its train still before its signal.
					w = _lines(case[0])
					_train(w, "T", stands, lines[0] + "0", 900.0)
					_train(w, "U", asks, lines[1] + "0", 900.0)
					t.check(w.set_route("S" + lines[0], "E" + lines[0]).ok, "no first route")
					said = _asked(w, lines[1])
					t.check((said != "") == shut and (not shut or said == "Conflicts with route from S" + lines[0]), "%s asks beside the route of %s on %s, %.1f m: '%s'" % [asks, stands, lines[0], case[0], said])
	return t.said()

## Where the EMU is not at the narrow place it is in nobody's way.
func test_only_the_place_itself_is_kept():
	for head in [50.0, 951.0]:
		var w := _lines(3.9)
		_train(w, "T", EMU, "A1", head, 1 if head > 500.0 else -1)
		_train(w, "U", EMU, "B0", 900.0)
		if _asked(w, "B") != "": return "at %.0f m: %s" % [head, _asked(w, "B")]
	return true

func test_a_train_that_is_not_known_counts_as_wide():
	for lines in [["A", "B"], ["B", "A"]]:
		var w := _lines(3.9)
		_train(w, "U", EXPRESS, lines[1] + "0", 900.0)
		if not w.set_route("S" + lines[0], "E" + lines[0]).ok: return "no first route"
		if _asked(w, lines[1]) == "": return "an express beside a route set for nobody"
		w = _lines(3.9)
		_train(w, "T", EXPRESS, lines[0] + "1", 550.0)
		if _asked(w, lines[1]) == "": return "a route for nobody beside an express"
		w = _lines(3.9)
		_train(w, "T", "no_such_stock", lines[0] + "1", 550.0)
		_train(w, "U", EXPRESS, lines[1] + "0", 900.0)
		if _asked(w, lines[1]) == "": return "an express beside a train of no known kind"
	return true

## The train a route is for may be more than a signal away: it is found along the routes that lead there.
func test_a_route_is_for_the_train_that_will_come():
	for stock in [EMU, EXPRESS]:
		var w := _lines(3.9)
		w.graph.add_node("A_-1", Vector3(-2500, 0, 0)); w.graph.add_edge("A-1", "A_-1", "A_0"); w.add_signal("RA", "A-1", 1, 40.0)
		w.set_fouls(Close.both(w.graph))
		_train(w, "T", stock, "A-1", 700.0)
		_train(w, "U", EXPRESS, "B0", 900.0)
		if not w.set_route("RA", "SA").ok or not w.set_route("SA", "EA").ok: return "no routes for T"
		if Fouling.bound(w, "SA") != "T": return "the route is for '%s'" % Fouling.bound(w, "SA")
		if (_asked(w, "B") != "") != (stock == EMU): return "%s two signals away: '%s'" % [stock, _asked(w, "B")]
		# One nearer takes its place: the next to come is an EMU.
		_train(w, "V", EMU, "A0", 900.0)
		if _asked(w, "B") == "": return "an EMU nearer than T is not seen"
	return true

## Two trains on one track, the narrow one first: the wide one behind it is seen all the same.
func test_a_second_train_on_the_track_is_seen():
	for order in [["T", "U"], ["U", "T"]]:
		var w := _lines(3.9)
		for id in order: _train(w, id, EMU if id == "T" else EXPRESS, "A1", 550.0 if id == "T" else 900.0)
		_train(w, "V", EXPRESS, "B0", 900.0)
		if not "occupied by T" in _asked(w, "B"): return "%s: '%s'" % [order, _asked(w, "B")]
	return true

## And two before the signal that asks: the nearer one goes next, whichever was placed first.
func test_the_nearest_train_is_the_one_that_asks():
	for order in [["T", "U"], ["U", "T"]]:
		for near in ["T", "U"]:
			var w := _lines(3.9)
			_train(w, "V", EXPRESS, "A1", 550.0)
			for id in order: _train(w, id, EMU if id == "T" else EXPRESS, "B0", 900.0 if id == near else 500.0)
			if (_asked(w, "B") != "") != (near == "T"): return "placed %s, %s next: '%s'" % [order, near, _asked(w, "B")]
	return true

## The second list never lets through what today's list stops: every state here, asked with and without it.
func test_nothing_is_allowed_that_was_not():
	var stopped := 0; var more := 0
	var there := [[], ["A1", 550.0, 1], ["A1", 950.0, 1], ["A1", 200.0, 1], ["A1", 300.0, -1], ["A0", 900.0, 1], ["A2", 100.0, 1]]
	for gap in [3.3, 3.5, 3.6, 3.7, 3.9]:
		for stock in [EMU, EXPRESS]:
			for asks in [EMU, EXPRESS, ""]:
				for place in there:
					for set_too in [false, true]:
						var said := []
						for wide in [false, true]:
							var w := _lines(gap, wide)
							if not place.is_empty(): _train(w, "T", stock, place[0], place[1], place[2])
							if asks != "": _train(w, "U", asks, "B0", 900.0)
							if set_too: w.set_route("SA", "EA")
							said.append(_asked(w, "B") != "")
						if said[0] and not said[1]: return "allowed with the second list only: %.1f m, %s at %s, %s asks" % [gap, stock, place, asks]
						stopped += int(said[0]); more += int(said[1] and not said[0])
	return true if stopped > 100 and more > 30 else "stopped %d, more with the second list %d" % [stopped, more]

## Trains on the way: two EMUs get past, one after the other and never side by side; two expresses go together, as today.
func test_emus_pass_the_place_one_after_the_other():
	for native in [false, true]:
		for stock in [EMU, EXPRESS]:
			var w := _lines(3.9)
			w.native_core = native
			for line in ["A", "B"]:
				var t := _train(w, line, stock, line + "0", 700.0)
				t.automatic = true
				w.set_timetable(line, {departure = "08:00", stops = [{block = line + "0", position_m = 700.0, minutes_from_origin = 0.0}, {block = line + "2", position_m = 600.0, minutes_from_origin = 5.0}]})
			w.dispatcher().enabled = true
			var both := false
			for i in 9000:
				w.step(.1)
				if not w.events.is_empty(): return str(w.events)
				both = both or ["A", "B"].all(func(line): return Fouling.on_it(w, w.trains[line], line + "1", 350.0, 650.0))
				if w.trains.values().all(func(t): return t.service_complete): break
			if not w.trains.values().all(func(t): return t.service_complete): return "%s did not both get past (library %s): %s" % [stock, native, w.dispatcher().states.values().map(func(s): return s.get("reason", ""))]
			if both != (stock == EXPRESS): return "%s side by side: %s (library %s)" % [stock, both, native]
	return true

## An express let in beside a route that is for another express: that one may not turn away and leave its route to who comes
## next, an EMU perhaps, while the first is at the place.
func test_a_train_does_not_leave_its_route_to_a_wide_one():
	for stock in [EMU, EXPRESS]:
		var w := _lines(3.9)
		var t := _train(w, "T", "vb16" if stock == EXPRESS else EMU, "A0", 900.0)
		t.can_change_ends = true
		if not w.set_route("SA", "EA").ok: return "no route for T"
		if stock == EXPRESS and not w.reverse_train("T").ok: return "it cannot turn with nobody at the place"
		if stock == EMU: continue
		w = _lines(3.9)
		t = _train(w, "T", "vb16", "A0", 900.0); t.can_change_ends = true
		_train(w, "U", EXPRESS, "B0", 900.0)
		if not w.set_route("SA", "EA").ok or not w.set_route("SB", "EB").ok: return "two narrow trains are not let in"
		if w.reverse_train("T").ok: return "it turned away from its route, another train bound for the place"
	return true

## The express for which a route was set leaves the map before it has used it, another express let in beside it: the route is taken
## back, and the EMU that comes next gets none while that one is there. The other's route stays. With and without the library.
func test_a_route_left_by_a_train_that_is_gone_is_taken_back():
	for native in [false, true]:
		for gone in ["stored", "exited", "erased"]:
			for next in [EMU, EXPRESS, ""]:
				var w := _lines(3.9); w.native_core = native
				_train(w, "T", EXPRESS, "A0", 900.0); _train(w, "U", EXPRESS, "B0", 900.0)
				if next != "": _train(w, "V", next, "A0", 600.0)
				if not w.set_route("SA", "EA").ok or not w.set_route("SB", "EB").ok: return "two expresses are not let in"
				w.step(.05)
				if w.signals.SA.route.is_empty() or w.signals.SB.route.is_empty(): return "a route is taken back with its train there"
				if gone == "erased": w.trains.erase("T")
				else: w.trains.T.lifecycle = gone
				w.step(.05)
				var case := "%s, %s next, library %s" % [gone, next, native]
				if w.signals.SA.route.is_empty() != (next != EXPRESS): return "T %s: its route is %s" % [case, w.signals.SA.route]
				if w.signals.SA.route.is_empty() and w.signals.SA.cleared: return "T %s: no route and a clear signal" % case
				if w.signals.SB.route.is_empty(): return "T %s: the other's route is gone too" % case
				if next != EXPRESS and _asked(w, "A") == "": return "T %s: a new route is given at once" % case
	return true

## Nobody beside it: the route may stay, and is a wide train's from then on.
func test_a_route_left_with_nobody_beside_it_stays_and_counts_as_wide():
	var w := _lines(3.9)
	_train(w, "T", EXPRESS, "A0", 900.0); _train(w, "U", EXPRESS, "B0", 900.0)
	if not w.set_route("SA", "EA").ok: return "no route for T"
	w.step(.05); w.trains.T.lifecycle = "stored"; w.step(.05)
	if w.signals.SA.route.is_empty(): return "taken back for nothing"
	return true if _asked(w, "B") != "" else "an express beside a route for nobody known"

## Under way: the EMU behind the one that is gone waits, and never comes beside the express.
func test_an_emu_behind_a_train_that_is_gone_never_comes_beside_the_other():
	for native in [false, true]:
		var w := _lines(3.9); w.native_core = native
		for id in ["U", "V"]:
			var line := "B" if id == "U" else "A"
			var t := _train(w, id, EXPRESS if id == "U" else EMU, line + "0", 900.0 if id == "U" else 600.0)
			t.automatic = true
			w.set_timetable(id, {departure = "08:00", stops = [{block = line + "0", position_m = t.head_s, minutes_from_origin = 0.0}, {block = line + "2", position_m = 600.0, minutes_from_origin = 5.0}]})
		_train(w, "T", EXPRESS, "A0", 900.0)
		if not w.set_route("SA", "EA").ok or not w.set_route("SB", "EB").ok: return "two expresses are not let in"
		w.step(.05); w.trains.T.lifecycle = "stored"
		w.dispatcher().enabled = true
		for i in 9000:
			w.step(.1)
			if not w.events.is_empty(): return str(w.events)
			if Fouling.on_it(w, w.trains.U, "B1", 350.0, 650.0) and Fouling.on_it(w, w.trains.V, "A1", 350.0, 650.0): return "side by side (library %s)" % native
			if w.trains.U.service_complete and w.trains.V.service_complete: break
		if not w.trains.U.service_complete or not w.trains.V.service_complete: return "they did not both get past (library %s): %s" % [native, w.dispatcher().states.values().map(func(s): return s.get("reason", ""))]
	return true

## A route left by a train that went another way: an EMU is not led to it while an express is beside it; an express is.
func test_an_emu_is_not_led_to_a_route_that_was_a_narrow_trains():
	for next in [EMU, EXPRESS]:
		var w := _lines(3.9)
		w.graph.add_node("A_-1", Vector3(-2500, 0, 0)); w.graph.add_edge("A-1", "A_-1", "A_0"); w.add_signal("RA", "A-1", 1, 40.0)
		w.set_fouls(Close.both(w.graph))
		var t := _train(w, "T", EXPRESS, "A0", 900.0); _train(w, "U", EXPRESS, "B0", 900.0)
		if not w.set_route("SA", "EA").ok or not w.set_route("SB", "EB").ok: return "two expresses are not let in"
		t.path = [{edge = "B2", dir = 1}]; t.head_s = 900.0
		_train(w, "V", next, "A-1", 700.0)
		var said := w.route_reason("RA", "SA")
		if (said != "") != (next == EMU): return "%s is led there: '%s'" % [next, said]
	return true

## Which roads count as one for the dispatcher does not follow from the second list.
func test_roads_do_not_count_as_one_for_every_train():
	const Station := preload("res://tests/test_crossing_plan_way_out.gd")
	var row := {a = "PA_P1", a0 = 300.0, a1 = 900.0, b = "PA_P2", b0 = 300.0, b1 = 900.0}
	var w: RailWorld = Station._crossing(false)
	w.set_fouls([row])
	if w._fouls.as_one.is_empty() or w._fouls.has("wide"): return "the row itself does not make them one: the test shows nothing"
	row.wide = true
	w.set_fouls([row])
	return true if w._fouls.as_one.is_empty() and w._fouls.wide else "as one: %s" % [w._fouls.as_one]

## WIDE_BODY is the widest stock there is, and two of it need more than any other two bodies on any curve: so one second
## list does. A new and wider kind of train fails here until WIDE_BODY is made for it and the lists are stored again.
func test_the_wide_body_covers_the_stock():
	var t := Said.new()
	var throws := func(b: Array) -> float: return (b[1] * b[1] - b[2] * b[2]) / 8.0
	var most := 0.0
	for model: String in Stock.WIDE_HALF:
		var spec: Dictionary = Stock.geometry(model)
		most = maxf(most, Stock.WIDE_HALF[model])
		t.check(absf(spec.bogie * 2.0 - Close.WIDE_BODY[2]) < .001 and Close.WIDE_BODY[1] < spec.pitch and Close.WIDE_BODY[1] > spec.pitch - 1.0, "%s is another body" % model)
	t.check(is_equal_approx(most, Close.WIDE_BODY[0]), "the widest is %.3f" % most)
	for bend in [0.0, 1.0 / 1000.0, 1.0 / 400.0, 1.0 / 170.0]:
		var plain := [Close.HALF, Close.LONG, Close.PIVOTS]
		var two: float = 2.0 * Close.WIDE_BODY[0] + 2.0 * throws.call(Close.WIDE_BODY) * bend
		t.check(two >= Close.HALF + Close.WIDE_BODY[0] + (throws.call(Close.WIDE_BODY) + throws.call(plain)) * bend and two >= Close.HALF + Close.WIDE_BODY[0] + 2.0 * throws.call(plain) * bend - .001 and two >= 2.0 * Close.HALF + 2.0 * throws.call(plain) * bend, "on a curve of 1/%s" % bend)
		t.check(two + 2.0 * Close.MARGIN < Close.WIDE, "the search does not look that far")
	var w := RailWorld.new(); var x := Train.new("X", 200.0); w.trains.X = x
	for choice: String in Stock.CHOICES:
		x.stock_kind = "ported:" + choice
		t.check(Fouling.is_wide(w, "X") == (choice in ["emu", "emu_chn"]), "%s wide: %s" % [choice, Fouling.is_wide(w, "X")])
	return t.said()

## The railway as shipped has no second list; the one with the line into Chennai has it whole, and stored.
func test_the_second_list_comes_with_the_suburban_line():
	var t := Said.new()
	Kerala.todays_railway(false); Kerala.chennai_line = false
	var w: RailWorld = Kerala.build(true)
	t.check(w.foul_rows.size() > 100 and not w._fouls.has("wide") and not w.foul_rows.any(func(r): return r.has("wide")), "wide places with the switch off")
	Kerala.chennai_line = true
	w = Kerala.build(true)
	Kerala.chennai_line = false
	var rows := w.foul_rows.filter(func(r): return r.get("wide", false)); var name := Close.key(w.graph) + "-wide"
	t.check(w._fouls.get("wide", false) and rows.size() > 50, "%d wide places with the switch on" % rows.size())
	var stored = Close._stored(name); var made := Close.measure_wide(w.graph)
	t.check(stored != null, "the stored list is of another railway: run tools/build_track_fouling.gd")
	if stored != null: t.check(JSON.stringify(stored) == JSON.stringify(JSON.parse_string(JSON.stringify(made))), "the stored list differs from the railway's")
	# Every place two wide bodies need is held by the one list or the other.
	var both := {}
	for r: Dictionary in w.foul_rows: both.get_or_add(r.a + "|" + r.b, []).append(r)
	for r: Dictionary in Close.measure(w.graph, Close.WIDE_BODY):
		t.check(both.get(r.a + "|" + r.b, []).any(func(q): return q.a0 <= r.a0 + .11 and r.a1 <= q.a1 + .11 and q.b0 <= r.b0 + .11 and r.b1 <= q.b1 + .11), "%s / %s is in neither list" % [r.a, r.b])
	Kerala.todays_railway()
	return t.said()
