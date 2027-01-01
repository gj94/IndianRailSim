extends RefCounted
## A rake that ends one service and goes out again as the next (sim/turnround.gd), on the made-up
## suburban pair of tests/test_parallel_lines.gd: buffers at both ends, five halts between.
const Lines := preload("res://tests/test_parallel_lines.gd")
const Services := preload("res://sim/trial_services.gd")
const Turnround := preload("res://sim/turnround.gd")
const Trial := preload("res://tests/disruption_trial.gd")
const Snapshot := preload("res://sim/world_snapshot.gd")
const STOPS := ["PB1", "PB2", "PB3", "PB4", "PB5", "PB6", "PB9"]

static func calls(dir: int, codes: Array = STOPS) -> Array:
	var result: Array = codes.map(func(c): return [c, dir])
	if dir == -1: result.reverse()
	return result

static func railway() -> RailWorld:
	var w := Lines.lay()
	Trial.steady(w)
	w.clock_start = 10.0 * 3600.0
	w.dispatcher().enabled = true
	return w

## Runs until every service is done or `minutes` have gone; what broke a rule, or "".
static func run(w: RailWorld, minutes: float, watch: Callable = Callable()) -> String:
	var seen: int = w._event_seq
	while w.time < minutes * 60.0:
		w.step(.1)
		for e: Dictionary in w.events:
			if e.seq > seen and e.kind in Trial.UNSAFE: return "%s: %s" % [w.clock_text(), e.text]
		seen = w._event_seq
		if watch.is_valid():
			var said: String = watch.call()
			if said != "": return said
		if w.trains.values().all(func(t): return t.lifecycle == "stored" or t.service_complete): break
	return ""

func _three(w: RailWorld) -> Array:
	var a := Services.service(w, "E1", "emu", calls(1), "10:05", 35.0, true)
	var b := Services.service(w, "E2", "emu", calls(-1), "10:36", 35.0, true)
	var c := Services.service(w, "E3", "emu", calls(1), "11:08", 35.0, true)
	return [a, b, c]

func test_one_rake_works_three_services():
	var w := railway()
	var trains := _three(w)
	if trains.has(null): return "A service cannot be booked: %s" % [trains]
	for i in 2:
		var no := Turnround.link(w, trains[i], trains[i + 1])
		if no != "": return no
	var together := [0]
	var wrong := run(w, 100.0, func():
		together[0] = maxi(together[0], w.active_trains().size())
		return "")
	if wrong != "": return wrong
	if together[0] != 1: return "%d rakes on the railway at once" % together[0]
	for t: Train in trains:
		if not t.service_complete: return "%s did not arrive: %s" % [t.id, t.status]
	for i in 2:
		var ended = trains[i].timetable; var began = trains[i + 1].timetable
		if began.stops[0].block != ended.stops[-1].block: return "%s left from %s, its rake came to %s" % [trains[i + 1].id, began.stops[0].block, ended.stops[-1].block]
		if trains[i].lifecycle != "stored": return "%s is %s" % [trains[i].id, trains[i].lifecycle]
		var late: float = began.actual_departures[0] - began.departure
		if late < 0.0 or late > 60.0: return "%s left %.0f s late" % [trains[i + 1].id, late]
	return true

## A late rake makes the next service late, never an empty platform or a second rake.
func test_the_next_service_waits_for_a_late_rake():
	var w := railway()
	var trains := _three(w)
	w.trains.erase("E3")
	trains[1].timetable.departure = trains[0].timetable.planned_arrival(6) + 300.0
	var no := Turnround.link(w, trains[0], trains[1])
	if no != "": return no
	trains[0].timetable.departure += 600.0
	var wrong := run(w, 90.0)
	if wrong != "": return wrong
	var stood: float = trains[1].timetable.actual_departures[0] - trains[0].timetable.actual_arrivals[-1]
	if stood < 300.0 or stood > 420.0: return "Turned round in %.0f s" % stood
	return true

## The link, a rake that waits for its next service, and what comes of it are all in the save.
func test_a_saved_turnround_goes_on_the_same():
	var w := railway()
	var trains := _three(w)
	for i in 2: Turnround.link(w, trains[i], trains[i + 1])
	while w.clock_seconds() < trains[0].timetable.planned_arrival(6) + 120.0: w.step(.1)
	if Turnround.forms(w, trains[0]) != trains[1]: return "The rake does not wait for its service: " + trains[0].status
	var saved := Snapshot.capture(w)
	Lines.Kerala.test_lines = Lines.FIXTURE
	var restored := Snapshot.restore(saved)
	Lines.Kerala.test_lines = []
	if not restored.ok: return restored.reason
	Trial.steady(restored.world)
	for i in 6000:
		w.step(.1); restored.world.step(.1)
	if Trial.world_hash(w) != Trial.world_hash(restored.world): return "The restored railway went another way"
	return w.trains.E2.lifecycle == "active"

func test_what_cannot_be_linked_is_refused():
	var w := railway()
	var trains := _three(w)
	if Turnround.link(w, trains[1], trains[0]) == "": return "Linked to a service that leaves earlier"
	if Turnround.link(w, trains[0], trains[2]) == "": return "Linked to a service from another station"
	var other := Services.service(w, "M1", "memu3", calls(-1), "10:40", 35.0, true)
	if Turnround.link(w, trains[0], other) == "": return "Linked to another kind of rake"
	if Turnround.link(w, trains[0], trains[1]) != "": return "A good link refused"
	return Turnround.link(w, trains[0], trains[1]) != ""
