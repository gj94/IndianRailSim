extends RefCounted
## Rule vb_not_behind (sim/priority_dispatch.gd, conflict and maintain) on the real railway:
## a forecast that says "follow" does not let a local out in front of a Vande Bharat that
## would crawl behind it to the next passing place. docs/new-day.md, "Vande Bharats let to
## follow a local".
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const Rest := preload("res://tests/test_rest_of_map.gd")
const Trial := preload("res://sim/trial_services.gd")
const Policy := preload("res://sim/priority_dispatch.gd")
const Frames := preload("res://sim/line_frames.gd")

## A forecast that says one train had better follow this one (`action` "follow"), or that it
## passes it at a later station (`action` "pass").
class Says extends "res://sim/predictive_dispatch.gd":
	var action := "follow"
	var by := ""
	func plan(_w: RailWorld, _t: Train) -> Dictionary: return {action = action, other = by, participants = [by], station = "KVU", chainage = 0.0, direction = -1}
	func choice(_w: RailWorld, _t: Train, other: Train, _st: Dictionary) -> int: return 0 if other.id == by else -1
	func choice_from(_p: Dictionary, other: Train, _st: Dictionary) -> int: return 0 if other.id == by else -1
	func road(_w: RailWorld, _t: Train, _station: String) -> String: return ""
	func can_defer_plan(_w: RailWorld, _hold: Dictionary, _p: Dictionary) -> bool: return true

## A local at its call at Murukkampuzha, a fast train of `priority` booked out of
## Thiruvananthapuram Central at 12:`minute`, and that forecast.
func _held(minute: int, priority: int, action: String) -> Dictionary:
	Rest.switches(Rest.COMBINATIONS.PNC)
	var w := Kerala.build(false)
	Rest.switches([])
	w.clock_start = 11.9 * 3600.0
	var l := Trial.service(w, "L", "memu3", [["TVC", -1], ["KZK", -1], ["MQU", -1, "", [2]], ["KVU", -1], ["VAK", -1], ["QLN", -1]], "12:00", 60.0, true)
	var v := Trial.service(w, "V", "humsafar", [["TVC", -1], ["QLN", -1]], "12:%02d" % minute, 90.0, true)
	if l == null or v == null: return {error = "not bookable %s %s" % [l, v]}
	l.dispatch_priority = 30; v.dispatch_priority = priority
	w.dispatcher().enabled = true
	var st := Frames.by_code(w, "MQU")
	var elapsed := 0.0
	while elapsed < 2400.0:
		w.step(.5); elapsed += .5
		if not w.events.is_empty(): return {error = "events: %s" % [w.events.slice(0, 2)]}
		if l.lifecycle == "active" and l.timetable.at_stop and Policy.station(w, l.path[0].edge).get("code", "") == "MQU": break
	if elapsed >= 2400.0: return {error = "the local did not reach Murukkampuzha"}
	if v.lifecycle != "active": return {error = "the fast train has not started"}
	var says := Says.new()
	says.enabled = true; says.by = "V"; says.action = action
	w.dispatcher().predictive = says
	var next := Policy.passing_place(w, l, st, -1)
	var out := {behind = Policy.eta(w, v, st.s) / 60.0, loss = Policy._loss_at(w, l, v, next, Policy._slow_to(w, l, next))}
	for rule in [false, true]:
		w.dispatcher().rules.vb_not_behind = rule
		out["on" if rule else "off"] = Policy.conflict(w, l, st)
	# The hold is kept although the forecast goes on saying "follow".
	if not out.on.is_empty():
		w.dispatch_holds["L"] = out.on
		Policy.maintain(w)
		out.kept = w.dispatch_holds.has("L")
	return out

func test_a_local_waits_for_a_vande_bharat_the_forecast_would_let_follow():
	# (12:13, not 12:14 as below: since rule own_road the local has Thiruvananthapuram's road 1, its booked
	# one, and the fast train comes off road 5, 24 s later at Murukkampuzha.)
	var r := _held(13, 95, "follow")
	if r.has("error"): return r.error
	if is_inf(r.behind): return "the fast train is past already: rework this test (%s)" % [r]
	if r.loss <= Policy.VB_FOLLOW_LOSS: return "the fast train loses only %.0f s here: rework this test (%s)" % [r.loss, r]
	if not r.off.is_empty(): return "held without the rule: rework this test (%s)" % [r]
	if r.on.get("other", "") != "V" or r.on.get("kind", "") != "overtake": return "the local is still let out ahead (%s)" % [r]
	return true if r.get("kept", false) else "the forecast cancelled the hold again (%s)" % [r]

func test_the_forecast_stands_for_other_trains_and_later_passes():
	var superfast := _held(14, 75, "follow")
	if superfast.has("error"): return superfast.error
	if not superfast.on.is_empty(): return "held for a superfast the forecast lets follow (%s)" % [superfast]
	var later := _held(14, 95, "pass")
	if later.has("error"): return later.error
	return true if later.on.is_empty() else "held although the pass is planned further on (%s)" % [later]
