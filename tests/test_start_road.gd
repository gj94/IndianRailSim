extends RefCounted
## Rule start_road (sim/depot_starts.gd): a train whose own road is taken does not go onto the road
## another is booked to start from soon while a third will do; with no other it still may.
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const Services := preload("res://sim/trial_services.gd")

## The railway with a mail at the home signal of Shoranur from Pattambi, its call there next:
## {w, mail, stop, home, first}: `first` tells the road it would be sent to now.
static func _at_home() -> Dictionary:
	Kerala.todays_railway(false)
	var w := Kerala.build(true)
	Kerala.todays_railway(true)
	w.clock_start = 9.2 * 3600.0
	var mail := Services.service(w, "M", "memu3", [["PTB", 1], ["SRR", 1], ["WKI", 1]], "09:10", 60.0, true)
	if mail == null: return {}
	mail.timetable.index = 1; mail.timetable.at_stop = false; mail.lifecycle = "active"
	var home := ""
	for id: String in w.signals:
		var sig: Dictionary = w.signals[id]
		if sig.dir == 1 and "KRKD" in sig.edge and w.route_options(id).any(func(o): return o.edges[-1].edge == mail.timetable.stops[1].block): home = id
	if home.is_empty(): return {}
	w.place_train(mail, w.signals[home].edge, w.signals[home].s - 20.0, 1)
	var first := func() -> String:
		for c: Dictionary in w.dispatcher()._planner.candidates(w, mail, home):
			if c.eligible and w.route_reason(home, c.destination).is_empty(): return c.option.edges[-1].edge
		return "none"
	return {w = w, mail = mail, stop = mail.timetable.stops[1], home = home, first = first}

static func _stand(w: RailWorld, id: String, road: String) -> void:
	w.place_train(Train.new(id, 150.0), road, w.graph.edges[road].length * .5 + 75.0, 1)

## Rule own_road (priority_dispatch.gd): the booked road is taken when it can be had, whichever road
## the way in would favour, and another when it cannot.
func test_the_booked_road_is_taken_when_free_and_no_other_is_waited_for():
	var at := _at_home()
	if at.is_empty(): return "not set up"
	var w: RailWorld = at.w
	w.dispatcher().rules.start_road = false; w.dispatcher().rules.own_road = false
	var favoured: String = at.first.call()
	var booked := ""
	for c: Dictionary in w.dispatcher()._planner.candidates(w, at.mail, at.home):
		if c.available and c.option.edges[-1].edge != favoured: booked = c.option.edges[-1].edge
	if favoured == "none" or booked.is_empty(): return "no two roads: rework this test"
	at.stop.block = booked
	if at.first.call() != favoured: return "it follows its booking without the rule too: rework this test"
	w.dispatcher().rules.own_road = true
	if at.first.call() != booked: return "booked on %s, free, it goes to %s" % [booked, at.first.call()]
	_stand(w, "A", booked)
	return true if at.first.call() not in ["none", booked] else "its road taken, it gets none"

func test_the_road_of_a_train_that_starts_soon_is_taken_last():
	var at := _at_home()
	if at.is_empty(): return "not set up"
	var w: RailWorld = at.w; var first: Callable = at.first
	_stand(w, "A", str(at.stop.block)) # its own road is taken
	var without: String = first.call()
	if without in ["none", str(at.stop.block)]: return "no second road: rework this test (%s)" % without
	var next := Services.service(w, "N", "memu3", [["SRR", 1], ["WKI", 1]], "09:25", 60.0, true)
	next.timetable.stops[0].block = without
	w.dispatcher().rules.start_road = false
	if first.call() != without: return "it takes another road without the rule too: rework this test"
	w.dispatcher().rules.start_road = true
	w.dispatcher().starting_soon.clear()
	var third: String = first.call()
	if third in ["none", without]: return "it still goes to %s, the road of the 09:25" % third
	next.timetable.departure += 3600.0; w.dispatcher().starting_soon.clear()
	if first.call() != without: return "it keeps off %s an hour before the train starts" % without
	next.timetable.departure -= 3600.0; w.dispatcher().starting_soon.clear()
	# With every other road taken it is not kept out.
	for i in 20:
		var road: String = first.call()
		if road == "none": return "kept out altogether, last road " + without
		if road == without: return true
		_stand(w, "B%d" % i, road)
	return "never got to " + without
