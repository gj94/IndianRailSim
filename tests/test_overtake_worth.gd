extends RefCounted
## Rule overtake_worth (sim/priority_dispatch.gd, conflict and _pass_cost) on the real
## railway: where the forecast names a station for an overtake, the local is stood there
## only when the stand is worth it to the train behind. docs/new-day.md, "A local held
## for one express after another".
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const Rest := preload("res://tests/test_rest_of_map.gd")
const Trial := preload("res://sim/trial_services.gd")
const Policy := preload("res://sim/priority_dispatch.gd")
const Frames := preload("res://sim/line_frames.gd")

## A forecast that names one station for one overtake (what predictive_dispatch.gd's
## plan would say), so the dispatcher's own decision there is what is tested.
class Named extends "res://sim/predictive_dispatch.gd":
	var station := ""
	var by := ""
	func plan(_w: RailWorld, _t: Train) -> Dictionary: return {}
	func choice(_w: RailWorld, _t: Train, other: Train, st: Dictionary) -> int: return 1 if other.id == by and st.code == station else -1
	func choice_from(_p: Dictionary, other: Train, st: Dictionary) -> int: return 1 if other.id == by and st.code == station else -1
	func road(_w: RailWorld, _t: Train, _station: String) -> String: return ""

static func _world(clock: float) -> RailWorld:
	Rest.switches(Rest.COMBINATIONS.PNC)
	var w := Kerala.build(false)
	Rest.switches([])
	w.clock_start = clock * 3600.0
	w.dispatcher().rules.own_road = false # the start road is not the matter here, and it moves the scene by a minute
	return w

## A local from Thiruvananthapuram Central standing at its call at Murukkampuzha (two
## platform roads, both mains, and a faceless loop; Kadakavur's loops are next), a
## superfast for Kollam `gap` minutes behind it out of the Central, and a forecast that
## names Murukkampuzha for the overtake. {held = the dispatcher holds the local there
## with the rule off / on, behind = minutes the superfast is behind, cost = _pass_cost}.
func _at_murukkampuzha(gap: int) -> Dictionary:
	var w := _world(11.9)
	var l := Trial.service(w, "L", "memu3", [["TVC", -1], ["KZK", -1], ["MQU", -1, "", [2]], ["KVU", -1], ["VAK", -1], ["QLN", -1]], "12:00", 60.0, true)
	var e := Trial.service(w, "E", "humsafar", [["TVC", -1], ["QLN", -1]], "12:%02d" % gap, 90.0, true)
	if l == null or e == null: return {error = "not bookable %s %s" % [l, e]}
	l.dispatch_priority = 30; e.dispatch_priority = 75
	w.dispatcher().enabled = true
	var st := Frames.by_code(w, "MQU")
	var elapsed := 0.0
	while elapsed < 40.0 * 60.0:
		w.step(.5); elapsed += .5
		if not w.events.is_empty(): return {error = "events: %s" % [w.events.slice(0, 2)]}
		if l.lifecycle == "active" and l.timetable.at_stop and Policy.station(w, l.path[0].edge).get("code", "") == "MQU": break
	if not (l.lifecycle == "active" and l.timetable.at_stop and Policy.station(w, l.path[0].edge).get("code", "") == "MQU"): return {error = "the local did not reach Murukkampuzha"}
	if e.lifecycle != "active": return {error = "the superfast has not started"}
	var named := Named.new()
	named.enabled = true; named.station = "MQU"; named.by = "E"
	w.dispatcher().predictive = named
	var out := {behind = Policy.eta(w, e, st.s) / 60.0, cost = Policy._pass_cost(w, l, e, st), road = l.path[0].edge}
	for rule in [false, true]:
		w.dispatcher().rules.overtake_worth = rule
		var hold := Policy.conflict(w, l, st)
		out["on" if rule else "off"] = hold.get("kind", "") == "overtake" and hold.get("other", "") == "E"
	return out

## The superfast ten minutes behind: the forecast's stand was taken without the
## rule; with it the local runs on (it is clear into Kadakavur's loop before the
## superfast is there, which loses next to nothing).
func test_a_local_is_not_stood_for_an_express_well_behind():
	if not RailWorld.native_core: return "Run with TRAIN_GAME_NATIVE_CORE=1"
	var r := _at_murukkampuzha(16)
	if r.has("error"): return r.error
	if float(r.behind) < 5.0: return "the superfast is only %.1f min behind: rework this test (%s)" % [r.behind, r]
	if not r.off: return "without the rule the forecast's stand is no longer taken: rework this test (%s)" % [r]
	if r.on: return "the local is still stood at Murukkampuzha for a superfast %.1f min behind (%s)" % [r.behind, r]
	return true

## The superfast five minutes behind: it would lose minutes behind the local to Kadakavur, so
## the stand is taken with the rule too.
func test_a_local_is_still_stood_for_an_express_close_behind():
	if not RailWorld.native_core: return "Run with TRAIN_GAME_NATIVE_CORE=1"
	var r := _at_murukkampuzha(10)
	if r.has("error"): return r.error
	if float(r.behind) > 5.5: return "the superfast is %.1f min behind: rework this test (%s)" % [r.behind, r]
	if not r.off or not r.on: return "the local is not stood for a superfast %.1f min behind (%s)" % [r.behind, r]
	return true

## What the train behind loses by passing round the held one: at Murukkampuzha the local
## stands on the Up main, its only platform road, and the superfast's other roads are the
## 35 km/h loop and the other line's main over the crossovers; a train in a loop costs it
## nothing.
func test_passing_round_a_train_on_the_main_costs_the_follower():
	if not RailWorld.native_core: return "Run with TRAIN_GAME_NATIVE_CORE=1"
	var r := _at_murukkampuzha(16)
	if r.has("error"): return r.error
	if float(r.cost) < 30.0 or float(r.cost) > 180.0: return "passing round the local on %s is counted at %.0f s" % [r.road, r.cost]
	return true
