extends RefCounted
## Stand-offs at the ends of single lines (docs/new-day.md, "Stand-offs").
## Shoranur (pack t4, 8 Dec 2026, every run stopped at 10:50): a long Nilambur train off
## the Thrissur leg (M145) can use only road 1, the Down main: the Up side's roads do
## not lead to the branch and roads 4 and 6 are too short for it. Rule other_side_road
## kept road 1 for the Down line's trains while a long train of that line (S017) was
## coming, and S017 was kept off road 1 for M145 ("another road keeps the roads of the
## trains behind") and off road 5 by the same rule; M145 stood on the leg, which locked
## it for the train on road 2 waiting to leave over it.
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const Rest := preload("res://tests/test_rest_of_map.gd")
const Trial := preload("res://sim/trial_services.gd")

static func _world() -> RailWorld:
	Rest.switches(Rest.COMBINATIONS.PNC)
	var w := Kerala.build(false)
	Rest.switches([])
	w.clock_start = 8.0 * 3600.0
	return w

## Runs until every train has finished or `seconds` have passed; {longest = {id: s}, done = bool, note}.
static func _run(w: RailWorld, ids: Array, seconds: float) -> Dictionary:
	w.dispatcher().enabled = true
	var longest := {}
	var now := {}
	var note := {}
	var elapsed := 0.0
	while elapsed < seconds:
		w.step(.5); elapsed += .5
		if not w.events.is_empty(): return {error = "events: %s" % [w.events.slice(0, 2)]}
		var done := true
		for id: String in ids:
			var t: Train = w.trains[id]
			if t.lifecycle != "active":
				if t.lifecycle == "scheduled": done = false
				continue
			if t.service_complete: continue
			done = false
			var standing: bool = absf(t.speed) < .05 and not (t.timetable.at_stop and w.clock_seconds() < t.timetable.release_time())
			now[id] = float(now.get(id, 0.0)) + .5 if standing else 0.0
			if now[id] > float(longest.get(id, 0.0)):
				longest[id] = now[id]
				note[id] = "%s on %s: %s" % [w.clock_text(), t.path[0].edge, w.dispatcher().states.get(id, {}).get("reason", t.status)]
		if done: return {longest = longest, done = true, note = note}
	return {longest = longest, done = false, note = note}

func _scene(serving: bool, s_dep: String, release: bool) -> Dictionary:
	var w := _world()
	w.dispatcher().rules.serving_side = serving
	w.dispatcher().rules.section_release = release
	w.dispatcher().rules.open_ring = false # (it opens this one too, by the names in the refusals)
	var l := Trial.service(w, "L", "memu3", [["SRR", 1, "", [6]], ["VTK", 1]], "08:12")
	var m := Trial.service(w, "M", "icf", [["VTK", -1], ["SRR", -1, "", [5]], ["AAM", 1]], "08:00")
	var s := Trial.service(w, "S", "humsafar", [["KRKD", 1], ["SRR", 1, "", [5]], ["TCR", 1]], s_dep, 60.0, true)
	if l == null or m == null or s == null: return {error = "not bookable: %s %s %s" % [l, m, s]}
	l.dispatch_priority = 30; m.dispatch_priority = 55; s.dispatch_priority = 75
	return _run(w, ["L", "M", "S"], 60.0 * 60.0)

## M off the Thrissur leg first, S coming from Kozhikode two minutes behind it, L on
## road 2 waiting to leave over the leg. Without either rule the three stand for good;
## with serving_side M takes road 1 at once; with section_release alone M takes it once
## it has stood SECTION_RELEASE_AFTER on the leg.
func test_a_long_train_off_a_leg_is_not_kept_off_the_one_road_that_serves_it():
	if not RailWorld.native_core: return "Run with TRAIN_GAME_NATIVE_CORE=1"
	var before := _scene(false, "08:04", false)
	if before.has("error"): return before.error
	if before.done: return "without the rules the three no longer stand off: rework this test (%s)" % [before.longest]
	for case in [[true, false, 600.0], [false, true, 900.0], [true, true, 600.0]]:
		var after := _scene(case[0], "08:04", case[1])
		if after.has("error"): return after.error
		if not after.done: return "serving_side %s, section_release %s: not finished: %s" % [case[0], case[1], after.note]
		for id in after.longest:
			if after.longest[id] > case[2]: return "serving_side %s, section_release %s: %s stood %.0f s: %s" % [case[0], case[1], id, after.longest[id], after.note[id]]
	return true
