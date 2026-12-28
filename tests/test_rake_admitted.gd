extends RefCounted
## Rule rake_admitted (sim/priority_dispatch.gd _highest_platform): an empty rake is sent to the
## best platform that the dispatcher's checks let it have, not only to the best one. At
## Shoranur road 1 was kept for a train off the Nilambur line while road 5 stood free, and the
## rake of the 08:00 to Coimbatore stood in the depot until after 08:20.
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const Services := preload("res://sim/trial_services.gd")

class Keeps extends "res://sim/dispatch_planner.gd":
	var kept := [] # roads the checks keep from the rake
	func admission_reason(_w, _t: Train, option: Dictionary) -> Dictionary:
		return {reason = "kept", blockers = []} if option.edges[-1].edge in kept else {}

func test_a_rake_takes_the_best_platform_it_is_let_into():
	Kerala.todays_railway(false)
	var w := Kerala.build(true)
	Kerala.todays_railway(true)
	w.clock_start = 7.7 * 3600.0
	var t := Services.service(w, "R", "icf", [["SRR", 1], ["OTP", 1]], "08:00", 60.0, true)
	if t == null: return "not booked"
	w.place_train(t, "SRR_DEPOT_LU_ROAD2", w.signals["SRR_DEPOT_LU_ROAD2-X"].s - w.signals["SRR_DEPOT_LU_ROAD2-X"].dir * 8.0, int(w.signals["SRR_DEPOT_LU_ROAD2-X"].dir))
	t.lifecycle = "active"; t.timetable.index = 0; t.timetable.at_stop = false
	t.depot = {phase = "positioning", road = "SRR_DEPOT_LU_ROAD2", booked = "SRR_P1", booked_s = 0.0, priority = 30, since = w.clock_seconds()}
	var planner := Keeps.new()
	w.dispatcher()._planner = planner
	var road := func() -> String:
		for c: Dictionary in planner.candidates(w, t, "SRR_DEPOT_LU_ROAD2-X"):
			if c.available: return c.option.edges[-1].edge
		return "none"
	w.dispatcher().rules.rake_admitted = true
	var first: String = road.call()
	if first == "none": return "no platform at all: rework this test"
	planner.kept = [first]
	var second: String = road.call()
	if second in ["none", first]: return "with %s kept from it the rake may have %s" % [first, second]
	w.dispatcher().rules.rake_admitted = false
	return true if road.call() == "none" else "it gets another platform without the rule too: rework this test"
