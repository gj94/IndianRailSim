extends RefCounted
## Rule crossing_outsider_wait (sim/future_clearance.gd, 8 Dec 2026): a planned
## crossing's reserved sections hold back a train outside the plan for at most
## MAX_OUTSIDER_WAIT; then the plan is withdrawn, unless its incoming train is already
## routed into or on its approach section. On the real railway (Kumbalam's planned
## crossing: K1 incoming, K2 opposing, K3 the vacater escaping towards Turavur).
const Future := preload("res://sim/future_clearance.gd")
const Crossing := preload("res://tests/test_future_clearance.gd")

func _init() -> void:preload("res://sim/layouts/kerala_coast.gd").mapped_roads_requests+=1
func _notification(what: int) -> void:
	if what==NOTIFICATION_PREDELETE:preload("res://sim/layouts/kerala_coast.gd").mapped_roads_requests-=1

## The planned crossing, its incoming train not yet routed onto the single line, and a
## train outside it that asks for the plan's escape section.
func _held_outside() -> Dictionary:
	var c := Crossing.new()
	var w: RailWorld = c._world()
	var e = c._activate(w)
	if e.future_clearances.plans.size()!=1:return {}
	var p: Dictionary=e.future_clearances.plans[0]
	for id in w.signals:
		if w.signals[id].route.any(func(seg):return w.single_line_sections.get(seg.edge,"")==p.approach_section):w.signals[id].route=[]
	var other := Train.new("OTHER", 100)
	w.trains["OTHER"]=other
	return {w=w,e=e,p=p,other=other,escape={edges=[{edge="KUMM_AROR_M0",dir=1}]}}

## Asks for the section every 20 s from `from` to `to` (as a waiting train is asked).
func _ask(s: Dictionary, from: float, to: float) -> bool:
	var refused := true
	var at := from
	while at <= to:
		s.w.time=at
		refused=refused and not s.e.future_clearances.section_reason(s.w,s.other,s.escape).is_empty()
		at+=20.0
	return refused

func test_plan_withdrawn_after_an_outside_train_waits_too_long():
	var s := _held_outside()
	if s.is_empty():return "No crossing plan"
	var start: float=s.w.time
	if not _ask(s,start,start+Future.MAX_OUTSIDER_WAIT-60.0):return "The escape section was not reserved"
	s.e.future_clearances.update(s.w,s.e,false)
	if s.e.future_clearances.plans.is_empty():return "Withdrawn before the wait was up"
	_ask(s,start+Future.MAX_OUTSIDER_WAIT-40.0,start+Future.MAX_OUTSIDER_WAIT+40.0)
	s.e.future_clearances.update(s.w,s.e,false)
	if not s.e.future_clearances.plans.is_empty():return "Still planned after %.0f s" % (s.w.time-start)
	if not s.e.future_clearances.section_reason(s.w,s.other,s.escape).is_empty():return "The section is still refused"
	return s.e.journal.any(func(j):return str(j.get("text","")).contains("withdrawn"))

func test_a_gap_in_the_asking_starts_the_count_again():
	var s := _held_outside()
	if s.is_empty():return "No crossing plan"
	var start: float=s.w.time
	_ask(s,start,start+400.0)
	_ask(s,start+500.0,start+Future.MAX_OUTSIDER_WAIT+100.0)
	s.e.future_clearances.update(s.w,s.e,false)
	return s.e.future_clearances.plans.size()==1

func test_the_wait_counts_from_when_the_outside_train_began_to_wait():
	var s := _held_outside()
	if s.is_empty():return "No crossing plan"
	var start: float=s.w.time
	s.e._wait_since["OTHER"]=start-Future.MAX_OUTSIDER_WAIT+120.0
	_ask(s,start,start+60.0)
	s.e.future_clearances.update(s.w,s.e,false)
	if s.e.future_clearances.plans.is_empty():return "Withdrawn before the wait was up"
	_ask(s,start+80.0,start+200.0)
	s.e.future_clearances.update(s.w,s.e,false)
	return s.e.future_clearances.plans.is_empty()

func test_plan_kept_once_its_incoming_train_is_on_its_way():
	var s := _held_outside()
	if s.is_empty():return "No crossing plan"
	var k1: Train=s.w.trains.K1
	var approach: String=s.p.approach_section
	var edge := ""
	for id in s.w.single_line_sections:
		if s.w.single_line_sections[id]==approach:edge=id
	if edge.is_empty():return "No approach edge"
	k1.path=[{edge=edge,dir=1}]
	var start: float=s.w.time
	_ask(s,start,start+Future.MAX_OUTSIDER_WAIT+100.0)
	s.e.future_clearances.update(s.w,s.e,false)
	return s.e.future_clearances.plans.size()==1

func test_rule_off_keeps_the_plan():
	var s := _held_outside()
	if s.is_empty():return "No crossing plan"
	s.e.rules.crossing_outsider_wait=false
	var start: float=s.w.time
	_ask(s,start,start+Future.MAX_OUTSIDER_WAIT+100.0)
	s.e.future_clearances.update(s.w,s.e,false)
	return s.e.future_clearances.plans.size()==1

func test_a_route_preview_does_not_count_as_a_refusal():
	var s := _held_outside()
	if s.is_empty():return "No crossing plan"
	s.e.future_clearances.record_refusals=false
	s.e.future_clearances.section_reason(s.w,s.other,s.escape)
	s.e.future_clearances.record_refusals=true
	return not s.p.has("refused")
