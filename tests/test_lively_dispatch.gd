extends RefCounted
## Category precedence: sidelining slow trains before a faster one catches
## them, and holding lower categories off a single line for a higher one.
const Priority:=preload("res://sim/priority_dispatch.gd")
const Planner:=preload("res://sim/dispatch_planner.gd")
const Kerala:=preload("res://sim/layouts/kerala_coast.gd")
const Stock:=preload("res://sim/stock/ported_stock.gd")
const Berth:=preload("res://sim/berth_clearance.gd")


## These scenarios fill or measure the mapped (R61) roads at Kumbalam, Turavur
## and other single-line stations; run them without the R62 capacity loops.
func _init() -> void:preload("res://sim/layouts/kerala_coast.gd").mapped_roads_requests+=1
func _notification(what: int) -> void:
	if what==NOTIFICATION_PREDELETE:preload("res://sim/layouts/kerala_coast.gd").mapped_roads_requests-=1

func _long_line(next_loop_at: float) -> Dictionary:
	var w:=RailWorld.new()
	for i in 31:w.graph.add_node(str(i),Vector3(i*1000,0,0))
	for i in 30:
		var id:="E"+str(i)
		w.graph.add_edge(id,str(i),str(i+1))
		w.graph.edges[id].chainage_start=i*1000.0
		w.graph.edges[id].chainage_end=(i+1)*1000.0
	var here:={code="LOOP",s=10000.0,through_halt=false,platform_tracks=["A","B","C"]}
	var next:={code="NEXT",s=next_loop_at,through_halt=false,platform_tracks=["A","B","C"]}
	w.stations=[here,next]
	# Estimates assume 85% of each train's cap (R62): these caps keep the
	# estimated running speeds at 15 and 25 m/s.
	var slow:=Train.new("LOCAL",100);slow.max_speed=15/.85;slow.speed=15;slow.dispatch_priority=30
	var fast:=Train.new("VB",100);fast.max_speed=25/.85;fast.speed=25;fast.dispatch_priority=95
	w.place_train(slow,"E8",0,1)
	w.place_train(fast,"E0",0,1)
	return {w=w,slow=slow,fast=fast,st=here}

func test_slow_train_is_sidelined_when_express_would_catch_it_before_next_loop():
	# The VB is about 4.5 min behind at this loop: outside the old fixed
	# four-minute window, but it would catch the local long before the next loop.
	var f:=_long_line(25000.0)
	var decision:=Priority.conflict(f.w,f.slow,f.st)
	if decision.get("kind","")!="overtake" or decision.get("other","")!="VB":return "Local was not sidelined: %s" % str(decision)
	return decision.get("window",0.0)>Priority.LOOKAHEAD_SECONDS

func test_slow_train_runs_on_when_it_reaches_the_next_loop_first():
	var f:=_long_line(12000.0)
	return Priority.conflict(f.w,f.slow,f.st).is_empty()

func test_long_overtake_hold_is_not_withdrawn_while_express_approaches():
	var f:=_long_line(25000.0)
	var decision:=Priority.conflict(f.w,f.slow,f.st)
	f.w.scenery={geographic=true}
	f.w.dispatch_holds[f.slow.id]=decision
	Priority.update(f.w)
	return f.w.dispatch_holds.has(f.slow.id)

## A local ready to leave a crossing station onto a single line, with a VB (or
## other train) waiting at the far end. Eraniel has three roads; Neyyattinkara two.
func _single_line_meet(other_priority: int, at_eraniel: bool=true) -> Dictionary:
	var w:=Kerala.build()
	w.clock_start=9*3600;w.time=1800
	w.dispatcher().future_clearances.enabled=false
	var lroad:="ERL_P2" if at_eraniel else "NYY_P1"
	var ldir:=-1 if at_eraniel else 1
	var lend:="NYY_P2" if at_eraniel else "KZT_P1"
	var vroad:="KZT_P1" if at_eraniel else "PASA_P1"
	var vend:="NCJ_P1" if at_eraniel else "TVC_P2"
	var local:=Train.new("L1",100);Stock.configure(local,"icf","passenger");local.dispatch_priority=30;local.automatic=true
	w.place_train(local,lroad,Berth.marker(w,local,lroad,ldir),ldir)
	var ok:=w.set_timetable("L1",{departure="09:00",stops=[{block=lroad,direction=ldir,minutes_from_origin=0},{block=lend,direction=ldir,minutes_from_origin=40}]})
	assert(ok.ok,ok.reason)
	var vb:=Train.new("V1",100);Stock.configure(vb,"vb8","fixed");vb.dispatch_priority=other_priority;vb.automatic=true
	w.place_train(vb,vroad,Berth.marker(w,vb,vroad,-ldir),-ldir)
	ok=w.set_timetable("V1",{departure="09:00",stops=[{block=vroad,direction=-ldir,minutes_from_origin=0},{block=vend,direction=-ldir,minutes_from_origin=40}]})
	assert(ok.ok,ok.reason)
	local.timetable.at_stop=true;vb.timetable.at_stop=true
	return {w=w,reasons=_reasons(w,local)}

func _reasons(w: RailWorld,local: Train) -> Array:
	var planner:=Planner.new()
	var reasons:=[]
	for option in w.route_options(w.next_signal(local).id):
		if not option.edges.any(func(e):return w.single_line_sections.has(e.edge)):continue
		reasons.append(str(planner.admission_reason(w,local,option).get("reason","")))
	return reasons

func _held(reasons: Array) -> bool:
	return reasons.any(func(r):return r.contains("has precedence"))

func test_local_waits_in_loop_for_opposing_vb_on_single_line():
	var f:=_single_line_meet(95)
	if f.reasons.is_empty():return "No single-line departure route found"
	if not f.reasons.all(func(r):return r.contains("has precedence")):return "Reasons: %s" % str(f.reasons)
	return true

func test_two_road_crossing_station_is_never_filled_by_a_precedence_hold():
	# Neyyattinkara has two roads: holding the local there for the VB would
	# fill the station, which chained into gridlock on the full R48 day.
	var f:=_single_line_meet(95,false)
	if f.reasons.is_empty():return "No single-line departure route found"
	if _held(f.reasons):return "Held at a two-road station: %s" % str(f.reasons)
	return true

func test_precedence_hold_ends_at_budget_even_away_from_a_booked_stop():
	var f:=_single_line_meet(95)
	var w: RailWorld=f.w;var local: Train=w.trains.L1
	# Not a booked call here: only the dispatcher's own wait clock applies.
	local.timetable.at_stop=false
	w.dispatcher()._wait_since.L1=w.time-preload("res://sim/precedence.gd").hold_budget(30)-1
	if _held(_reasons(w,local)):return "Still held after its budget"
	return true

func test_local_not_held_when_that_would_trap_superfasts_behind_it():
	# Eraniel's two free roads: one for the VB, one for the first superfast;
	# the second superfast following the local would then be trapped.
	var f:=_single_line_meet(95)
	var w: RailWorld=f.w
	if not _held(f.reasons):return "Precondition: local should be held without followers"
	var road:="ERL_VRLR_U0";var length: float=w.graph.edges[road].length
	for spec in [["S1",.35],["S2",.75]]:
		# Short eight-car set at superfast priority: the test is about category.
		var sf:=Train.new(spec[0],100);Stock.configure(sf,"vb8","fixed");sf.dispatch_priority=75;sf.automatic=true
		var ok:={ok=false,reason="no origin road fits"}
		for origin in ["NJT_P1","NJT_P2","NJT_P3","NCJ_P1","NCJ_P3","NCJ_P4"]:
			if not Berth.fits(w,sf,origin,Berth.marker(w,sf,origin,-1),-1):continue
			w.place_train(sf,origin,Berth.marker(w,sf,origin,-1),-1)
			ok=w.set_timetable(spec[0],{departure="08:30",stops=[{block=origin,direction=-1,minutes_from_origin=0},{block="NYY_P2",direction=-1,minutes_from_origin=60}]})
			if ok.ok:break
		if not ok.ok:return "Follower setup: "+str(ok.reason)
		# Already running towards Eraniel, behind the local.
		w.place_train(sf,road,length*spec[1],-1)
		sf.timetable.index=1;sf.timetable.at_stop=false;sf.speed=20.0
	if _held(_reasons(w,w.trains.L1)):return "Local held although it traps a superfast"
	return true

func test_only_a_vb_gets_single_line_precedence():
	# A superfast coming the other way doesn't hold the local; only a VB does.
	var f:=_single_line_meet(75)
	if f.reasons.is_empty():return "No single-line departure route found"
	if _held(f.reasons):return "Held for a superfast: %s" % str(f.reasons)
	return true

func test_equal_category_opposing_train_does_not_hold_the_local():
	var f:=_single_line_meet(25)
	if f.reasons.is_empty():return "No single-line departure route found"
	if _held(f.reasons):return "Reasons: %s" % str(f.reasons)
	return true
