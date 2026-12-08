extends RefCounted
## Rule crossing_late_opponent (sim/future_clearance.gd, 8 Dec 2026, off by default): a
## planned crossing's vacater waits for its opponent only while the opponent keeps to the
## time the plan was made on. On the real railway (Kumbalam's planned crossing: K1 incoming,
## K2 the opponent, K3 the vacater escaping south).
const Future := preload("res://sim/future_clearance.gd")
const Crossing := preload("res://tests/test_future_clearance.gd")

func _init() -> void:preload("res://sim/layouts/kerala_coast.gd").mapped_roads_requests+=1
func _notification(what: int) -> void:
	if what==NOTIFICATION_PREDELETE:preload("res://sim/layouts/kerala_coast.gd").mapped_roads_requests-=1

## The planned crossing with the vacater standing in the incoming train's road and the
## opponent not routed into the escape section; the rule on.
func _planned() -> Dictionary:
	var c := Crossing.new()
	var w: RailWorld = c._world()
	var e = c._activate(w)
	if e.future_clearances.plans.size()!=1:return {}
	var p: Dictionary=e.future_clearances.plans[0]
	for id in w.signals:
		if w.signals[id].route.any(func(seg):return w.single_line_sections.get(seg.edge,"")==p.escape_section):w.signals[id].route=[]
	e.rules.crossing_late_opponent=true
	return {w=w,e=e,p=p,vacater=w.trains[p.vacater]}

func test_the_plan_records_when_its_opponent_is_due():
	var s := _planned()
	if s.is_empty():return "No crossing plan"
	return s.p.has("opponent_due") and float(s.p.opponent_due)>=s.w.time

func test_vacater_waits_for_an_opponent_on_time():
	var s := _planned()
	if s.is_empty():return "No crossing plan"
	if s.e.future_clearances.hold(s.w,s.vacater).is_empty():return "The vacater is not held for its opponent"
	s.w.time=float(s.p.opponent_due)+Future.MAX_OPPONENT_WAIT-10.0
	return not s.e.future_clearances.hold(s.w,s.vacater).is_empty()

func test_vacater_goes_first_when_the_opponent_is_late():
	var s := _planned()
	if s.is_empty():return "No crossing plan"
	s.w.time=float(s.p.opponent_due)+Future.MAX_OPPONENT_WAIT+10.0
	if not s.e.future_clearances.hold(s.w,s.vacater).is_empty():return "Still held for a late opponent"
	# The rest of the plan stands: the opponent's road and the escape road stay reserved.
	return s.e.future_clearances.plans.size()==1 and s.e.future_clearances.owner(s.p.opponent_road)==s.p.opponent and s.e.future_clearances.owner(s.p.escape_road)==s.p.vacater

func test_vacater_still_waits_once_the_late_opponent_is_on_its_way():
	var s := _planned()
	if s.is_empty():return "No crossing plan"
	s.w.time=float(s.p.opponent_due)+Future.MAX_OPPONENT_WAIT+10.0
	var edge := ""
	for id in s.w.single_line_sections:
		if s.w.single_line_sections[id]==s.p.escape_section:edge=id
	if edge.is_empty():return "No escape edge"
	s.w.trains[s.p.opponent].path=[{edge=edge,dir=-int(s.p.direction)}]
	return not s.e.future_clearances.hold(s.w,s.vacater).is_empty()

func test_rule_off_or_an_older_plan_keeps_the_wait():
	var s := _planned()
	if s.is_empty():return "No crossing plan"
	s.w.time=float(s.p.opponent_due)+Future.MAX_OPPONENT_WAIT+10.0
	s.e.rules.crossing_late_opponent=false
	if s.e.future_clearances.hold(s.w,s.vacater).is_empty():return "Released with the rule off"
	s.e.rules.crossing_late_opponent=true
	s.p.erase("opponent_due")
	return not s.e.future_clearances.hold(s.w,s.vacater).is_empty()
