extends RefCounted
## The driver's card of the line ahead: game/line_ahead.gd reads the railway,
## game/line_ahead_card.gd decides what to show of it.
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const Progress := preload("res://sim/service_progress.gd")
const Line := preload("res://game/line_ahead.gd")
const Card := preload("res://game/line_ahead_card.gd")

## Every assist on: the card tests describe the full card.
func _all(_id: String) -> bool:
	return true

static var _world: RailWorld

func _traffic() -> RailWorld:
	if _world == null: _world = Kerala.build_traffic()
	return _world

func _station(w: RailWorld, code: String) -> Dictionary:
	return w.stations.filter(func(s): return s.code == code)[0]

func _kinds(items: Array) -> Array:
	return items.map(func(item): return item.kind)

func test_an_express_sees_the_stations_it_runs_through_then_its_stop():
	var w := _traffic()
	var t: Train = w.trains.K3      # the Vande Bharat: Kumbalam, Turavur, Alappuzha...
	var line: Dictionary = Line.new().ahead(w, t, Progress.snapshot(w, t))
	if line.here.get("code", "") != "KUMM": return "it stands at Kumbalam: " + str(line.here.get("name", ""))
	var names: Array = line.rows.map(func(r): return r.name)
	if names.slice(0, 3) != ["Aroor", "Ezhupunna", "Turavur"]: return "order ahead: " + str(names)
	if line.rows[0].stop or line.rows[1].stop or not line.rows[2].stop: return "only Turavur is a stop"
	if not line.rows[-1].stop or line.rows[-1].name != "Alappuzha": return "the walk ends at the stop after next: " + str(names)
	for i in range(1, line.rows.size()):
		if line.rows[i].distance_m <= line.rows[i - 1].distance_m: return "distances must grow: " + str(names[i])
	for row: Dictionary in line.rows:
		if row.roads.filter(func(m): return m.own).size() != 1: return row.name + " needs exactly one road of its own"
	return true

func test_the_stop_is_shown_on_its_booked_road():
	var w := _traffic()
	var t: Train = w.trains.K3
	var line: Dictionary = Line.new().ahead(w, t, {})
	var stop: Dictionary = line.rows.filter(func(r): return r.stop)[0]
	var booked: String = t.timetable.stops[1].block
	return true if "TUVR_P%d" % stop.road == booked else "booked %s, shown road %d" % [booked, stop.road]

func test_nothing_is_called_set_past_a_signal_at_danger():
	var w := _traffic()
	var t: Train = w.trains.K3
	var ahead := w.next_signal(t)
	if ahead.is_empty() or w.signals[ahead.id].cleared: return "the fixture's starter should be at danger"
	var line: Dictionary = Line.new().ahead(w, t, {})
	return true if line.rows.all(func(r): return not r.route_set) else "rows beyond a red starter were shown as set"

func test_roads_are_laid_out_as_seen_from_the_cab():
	var w := _traffic()
	var station := _station(w, "ERS")
	var reader := Line.new()
	var down: Array = reader._row(w, station, "ERS_P1", 1, true, true, 0.0).roads.map(func(m): return m.number)
	var up: Array = reader._row(w, station, "ERS_P1", -1, true, true, 0.0).roads.map(func(m): return m.number)
	var mirrored := down.duplicate()
	mirrored.reverse()
	if up != mirrored: return "the other way round it is a mirror image: %s against %s" % [down, up]
	# Road 1 lies at the edge of Ernakulam's six: nothing beyond it on one side.
	return true if down.size() == 6 and (down[0] == 1 or down[-1] == 1) else "Ernakulam: " + str(down)

func test_only_roads_with_a_platform_are_counted_but_the_trains_own_is_always_shown():
	var w := _traffic()
	var reader := Line.new()
	var kollam: Dictionary = reader._row(w, _station(w, "QLN"), "QLN_P2", -1, true, true, 0.0)
	if kollam.roads.size() != 6: return "Kollam has six platform roads among its twelve: %d" % kollam.roads.size()
	var varkala := _station(w, "VAK")
	var through: Dictionary = reader._row(w, varkala, "VAK_P1", 1, false, true, 0.0)   # the down main has no face
	if through.road != 1 or through.face: return "the road taken is named even without a platform"
	if through.roads.size() != 4: return "three platform roads and the train's own: %d" % through.roads.size()
	return true if reader._row(w, varkala, "VAK_P2", -1, false, true, 0.0).roads.size() == 3 else "Varkala has three platform roads"

func _rows(count: int, stop_at: int, later := true) -> Array:
	var rows: Array = []
	for i in count:
		rows.append({code = "S%d" % i, name = "Station %d" % i, stop = i == stop_at or (later and i == count - 1), route_set = i < 2,
			distance_m = 4000.0 * (i + 1), road = 1, face = true, roads = [{number = 1, own = true, face = true}]})
	return rows

func test_the_card_shows_two_stations_counts_the_rest_and_ends_with_the_stop_after():
	var journey := {scheduled = true, next_name = "Station 4", distance_m = 20000.0, estimated_seconds = 840.0}
	var items: Array = Card.plan(journey, {here = {}, rows = _rows(8, 4), late_seconds = 200.0}, _all)
	if _kinds(items) != ["train", "run", "run", "gap", "stop", "later"]: return str(_kinds(items))
	if items[3].count != 2: return "two more stations before the stop: %d" % items[3].count
	if items[4].row.name != "Station 4" or items[4].far != "20 km" or items[4].eta != "14 min": return "the stop: " + str(items[4])
	return true if items[5].row.name == "Station 7" and items[5].between == 2 else "the stop after: " + str(items[5])

func test_lateness_has_a_colour_and_a_figure():
	var Look := preload("res://game/menu_theme.gd")
	if Card.tone(-240.0) != Look.PROCEED or Card.tone(30.0) != Look.PROCEED: return "early and on time are green"
	if Card.tone(180.0) != Look.GOLD or Card.tone(900.0) != Look.DANGER: return "a few minutes down is amber, more is red"
	var journey := {scheduled = true, next_name = "Station 0", distance_m = 4000.0, estimated_seconds = 300.0}
	var late: Dictionary = Card.plan(journey, {here = {}, rows = _rows(1, 0, false), late_seconds = 200.0}, _all)[1]
	var early: Dictionary = Card.plan(journey, {here = {}, rows = _rows(1, 0, false), late_seconds = -130.0}, _all)[1]
	var punctual: Dictionary = Card.plan(journey, {here = {}, rows = _rows(1, 0, false), late_seconds = 20.0}, _all)[1]
	return true if late.delta == "+3" and early.delta == "−2" and punctual.delta == "" else "%s %s %s" % [late.delta, early.delta, punctual.delta]

func test_a_missed_stop_and_a_missing_route_promise_no_time():
	var journey := {scheduled = true, next_name = "Station 0", distance_m = INF, estimated_seconds = INF}
	var waiting: Dictionary = Card.plan(journey, {here = {}, rows = []}, _all)[1]
	if waiting.kind != "stop" or waiting.row.name != "Station 0" or waiting.note != "Awaiting route" or waiting.eta != "": return "no route: " + str(waiting)
	journey.missed = true
	var missed: Dictionary = Card.plan(journey, {here = {}, rows = []}, _all)[1]
	return true if missed.warn and missed.note.begins_with("Missed") and missed.eta == "" else "missed: " + str(missed)

func test_standing_at_a_platform_says_what_is_happening_and_for_how_long():
	var here: Dictionary = _rows(1, 0, false)[0]
	var journey := {scheduled = true, current = "Station 0", next_name = "Station 1", distance_m = 9000.0, estimated_seconds = 600.0,
		passengers = {phase = "exchange", onboard = 404, seconds = 30.0}}
	var boarding: Dictionary = Card.plan(journey, {here = here, rows = [], dwell_seconds = 45.0}, _all)[0]
	if boarding.kind != "here" or boarding.status != "Boarding" or Card.countdown(boarding.seconds) != "0:30": return "boarding: " + str(boarding)
	journey.passengers = {}
	var booked: Dictionary = Card.plan(journey, {here = here, rows = [], dwell_seconds = 95.0}, _all)[0]
	if booked.status != "Departs" or Card.countdown(booked.seconds) != "1:35": return "waiting time: " + str(booked)
	journey.waiting = "Wait for K3"
	var held: Dictionary = Card.plan(journey, {here = here, rows = [], dwell_seconds = -5.0}, _all)[0]
	return true if held.status == "Held" and held.warn else "held: " + str(held)

func test_a_train_with_no_booked_stops_still_sees_the_stations_ahead():
	var items: Array = Card.plan({scheduled = false}, {here = {}, rows = _rows(5, -1, false)}, _all)
	if _kinds(items) != ["train", "run", "run", "run", "note"]: return str(_kinds(items))
	return true if items[-1].text == "No scheduled stops" else str(items[-1])

func test_a_far_stop_after_next_comes_from_the_timetable_on_its_booked_road():
	var w := _traffic()
	var t: Train = w.trains.K3
	var stop: Dictionary = t.timetable.stops[2]      # Alappuzha, two calls on
	var row: Dictionary = Line.new()._booked(w, t, stop)
	if row.is_empty() or row.name != "Alappuzha" or not row.stop or row.route_set: return "booked row: " + str(row)
	if "ALLP_P%d" % row.road != stop.block: return "booked %s, shown road %d" % [stop.block, row.road]
	return true if row.distance_m > 40000.0 else "it is about 49 km away: %.0f" % row.distance_m

func test_the_way_ahead_is_followed_once_a_second_but_the_countdown_is_always_fresh():
	var w := _traffic()
	var t: Train = w.trains.K3
	var reader := Line.new()
	var first: Dictionary = reader.ahead(w, t, {})
	var held: float = w.time
	w.time += 5.0
	var second: Dictionary = reader.ahead(w, t, {})
	w.time = held
	if not is_same(first.rows, second.rows): return "within a second the last walk stands"
	return true if is_equal_approx(first.dwell_seconds - second.dwell_seconds, 5.0) else "the wait must tick: %s then %s" % [first.dwell_seconds, second.dwell_seconds]

func test_a_walk_spread_over_frames_finds_what_a_whole_one_does():
	var w := _traffic()
	for id: String in ["K3", w.trains.keys()[0], w.trains.keys()[1]]:
		var t: Train = w.trains[id]
		var line := Line.new()
		var whole: Dictionary = line.ahead(w, t, {})
		line.spread = true
		line._walked.when = -100000
		line._walked.rows = []
		if not line.ahead(w, t, {}).rows.is_empty(): return "the walk was made at once"
		var frames := 0
		while not line._walking.is_empty() and frames < 100000:
			line._follow(line._walking, 1) # one look at the clock and it stops: then a real share
			line.work(); frames += 1
		if line._walked.rows != whole.rows: return "%s: %s, whole %s" % [id, line._walked.rows, whole.rows]
	return true
