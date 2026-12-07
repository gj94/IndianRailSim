extends RefCounted
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const Planner := preload("res://sim/dispatch_planner.gd")
const Berth := preload("res://sim/berth_clearance.gd")


## These scenarios fill or measure the mapped (R61) roads at Kumbalam, Turavur
## and other single-line stations; run them without the R62 capacity loops.
func _init() -> void:preload("res://sim/layouts/kerala_coast.gd").mapped_roads_requests+=1
func _notification(what: int) -> void:
	if what==NOTIFICATION_PREDELETE:preload("res://sim/layouts/kerala_coast.gd").mapped_roads_requests-=1

func add(w, id: String, roads: Array, direction: int) -> Train:
	var t:=Train.new(id,180)
	preload("res://sim/stock/ported_stock.gd").configure(t,"icf","passenger")
	w.place_train(t,roads[0],Berth.marker(w,t,roads[0],direction),direction)
	var stops:=[]
	for road in roads:
		stops.append({name=road,block=road,direction=direction,position_m=Berth.marker(w,t,road,direction),minutes_from_origin=stops.size(),dwell_minutes=0})
	assert(w.set_timetable(id,{departure="08:00",stops=stops}).ok)
	t.automatic=true
	return t

func fixture() -> RailWorld:
	var w:=Kerala.build()
	w.dispatcher().future_clearances.enabled=false
	return w

func rejection(w,t: Train,station: String) -> Dictionary:
	var options: Array=w.route_options(w.next_signal(t).id)
	assert(not options.is_empty())
	for option in options:
		if w.depots.has(option.edges[-1].edge):continue
		var result: Dictionary=Planner.new().admission_reason(w,t,option)
		if result.is_empty():return {}
		if not str(result.reason).contains(station):return {unexpected=result}
	return {blocked=true}

func test_last_turavur_face_cannot_trap_opposing_kumbalam_passenger():
	var w:=fixture()
	add(w,"S",["KUMM_P3","TUVR_P2","SRTL_P1"],1)
	add(w,"N1",["TUVR_P3","KUMM_P3","ERS_P4"],-1)
	var t:=add(w,"N2",["SRTL_P2","TUVR_P2","KUMM_P3","ERS_P6"],-1)
	return rejection(w,t,"Kumbalam").get("blocked",false)

func test_kumbalam_admission_preserves_escape_for_two_turavur_locals():
	var w:=fixture()
	add(w,"N1",["TUVR_P3","KUMM_P3","ERS_P4"],-1)
	add(w,"N2",["TUVR_P2","KUMM_P3","ERS_P6"],-1)
	var t:=add(w,"S",["ERS_P1","KUMM_P3","TUVR_P2","SRTL_P1"],1)
	return rejection(w,t,"Turavur").get("blocked",false)

func test_nonstopping_opponent_can_escape_via_nonplatform_main():
	var w:=fixture()
	add(w,"N1",["TUVR_P3","ERS_P4"],-1)
	add(w,"N2",["TUVR_P2","KUMM_P3","ERS_P6"],-1)
	var t:=add(w,"S",["ERS_P1","KUMM_P3","TUVR_P2","SRTL_P1"],1)
	return rejection(w,t,"").is_empty()

func test_spare_compatible_kumbalam_face_allows_crossing():
	var w:=fixture()
	for st in w.stations:
		if st.code=="KUMM":st.platform_details.KUMM_P2.platform_width=3.43
	add(w,"N1",["TUVR_P3","KUMM_P3","ERS_P4"],-1)
	add(w,"N2",["TUVR_P2","KUMM_P3","ERS_P6"],-1)
	var t:=add(w,"S",["ERS_P1","KUMM_P3","TUVR_P2","SRTL_P1"],1)
	return rejection(w,t,"").is_empty()

func test_home_platform_selection_cannot_consume_the_escape_face():
	var w:=fixture()
	add(w,"N1",["TUVR_P3","KUMM_P3","ERS_P4"],-1)
	add(w,"N2",["TUVR_P2","KUMM_P3","ERS_P6"],-1)
	var t:=add(w,"S",["ERS_P1","KUMM_P3","TUVR_P2","SRTL_P1"],1)
	var approach: String=preload("res://tests/kerala_fixture.gd").kumbalam_approach(w)
	w.place_train(t,approach,w.graph.edges[approach].length-100,1)
	t.timetable.index=1;t.timetable.at_stop=false
	var choices: Array=Planner.new().candidates(w,t,w.next_signal(t).id)
	return choices.any(func(o):return o.option.edges[-1].edge=="KUMM_P3" and o.reason.contains("preserve a crossing")) and not choices.any(func(o):return o.available)

func test_committed_kumbalam_arrival_protects_last_turavur_face():
	var w:=fixture()
	var south:=add(w,"S",["ERS_P1","KUMM_P3","TUVR_P2","SRTL_P1"],1)
	var approach: String=preload("res://tests/kerala_fixture.gd").kumbalam_approach(w)
	w.place_train(south,approach,w.graph.edges[approach].length-100,1)
	south.timetable.index=1;south.timetable.at_stop=false
	var home: String=w.next_signal(south).id
	var options: Array=w.route_options(home)
	var option: Dictionary=options.filter(func(o):return o.edges[-1].edge=="KUMM_P3")[0]
	assert(w.set_route(home,option.destination).ok)
	add(w,"N1",["TUVR_P3","KUMM_P3","ERS_P4"],-1)
	var t:=add(w,"N2",["SRTL_P2","TUVR_P2","KUMM_P3","ERS_P6"],-1)
	return rejection(w,t,"Kumbalam").get("blocked",false)

func test_three_full_rakes_complete_the_crossing_without_a_cycle():
	var w:=fixture()
	var south:=add(w,"S",["KUMM_P3","TUVR_P2","SRTL_P1"],1)
	var north1:=add(w,"N1",["TUVR_P3","KUMM_P3","ERS_P4"],-1)
	var north2:=add(w,"N2",["SRTL_P2","TUVR_P2","KUMM_P3","ERS_P6"],-1)
	w.dispatcher().enabled=true
	for i in 2700:
		w.step(2.0)
		if not w.events.is_empty():return str(w.events)
		if [south,north1,north2].all(func(t):return t.service_complete):return true
	return "Crossing did not drain: "+south.status+" / "+north1.status+" / "+north2.status

func test_approaching_local_counts_before_its_home_route_is_reserved():
	var w:=fixture()
	add(w,"N1",["TUVR_P3","KUMM_P3","ERS_P4"],-1)
	var north:=add(w,"N2",["SRTL_P2","TUVR_P2","KUMM_P3","ERS_P6"],-1)
	var home:={}
	for sig in w.signals.values():
		if sig.dir==-1 and w.route_options(sig.id).any(func(o):return o.edges[-1].edge=="TUVR_P2"):
			home=sig;break
	assert(not home.is_empty())
	w.place_train(north,home.edge,home.s+100,-1)
	north.timetable.index=1;north.timetable.at_stop=false
	var south:=add(w,"S",["ERS_P1","KUMM_P3","TUVR_P2","SRTL_P1"],1)
	return rejection(w,south,"Turavur").get("blocked",false)

func prepared_fixture() -> Dictionary:
	var w:=fixture()
	add(w,"N1",["TUVR_P3","KUMM_P3","ERS_P4"],-1)
	var north:=add(w,"N2",["SRTL_P2","TUVR_P2","KUMM_P3","ERS_P6"],-1)
	var home:={}
	for sig in w.signals.values():
		if sig.dir==-1 and w.route_options(sig.id).any(func(o):return o.edges[-1].edge=="TUVR_P2"):
			home=sig;break
	assert(not home.is_empty())
	var previous:={}
	for id in w.automatic_signals:
		if w.route_options(id).any(func(o):return o.destination==home.id):previous=w.signals[id];break
	assert(not previous.is_empty())
	w.place_train(north,previous.edge,previous.s+100,-1)
	north.timetable.index=1;north.timetable.at_stop=false
	assert(w.set_route(previous.id,home.id).ok)
	var option: Dictionary=w.route_options(home.id).filter(func(o):return o.edges[-1].edge=="TUVR_P2")[0]
	assert(w.set_route(home.id,option.destination).ok)
	assert(home.owner=="") # prepared ahead of the next automatic signal
	var south:=add(w,"S",["ERS_P1","KUMM_P3","TUVR_P2","SRTL_P1"],1)
	return {world=w,south=south}

func test_prepared_home_route_counts_its_approaching_owner_only_once():
	var f:=prepared_fixture()
	var claims: Array=Planner.new()._station_claims(f.world,preload("res://sim/priority_dispatch.gd").station(f.world,"TUVR_P2"))
	if claims.size()!=2 or claims.any(func(c):return c.id not in ["N1","N2"]):return "Prepared home has an anonymous/double berth claim"
	return rejection(f.world,f.south,"Turavur").get("blocked",false)

func test_prepared_arrival_does_not_consume_two_platforms_and_cause_false_hold():
	var f:=prepared_fixture()
	f.world.trains.erase("N1")
	return rejection(f.world,f.south,"").is_empty()

func test_through_train_cannot_steal_last_passenger_road_from_admitted_opponent():
	var w:=fixture()
	add(w,"K1",["TUVR_P2","SRTL_P1"],1)
	var opponent:=add(w,"B045",["SRTL_P2","TUVR_P2","KUMM_P3"],-1)
	w.place_train(opponent,"TUVR_VAY_M0",500,-1)
	opponent.timetable.index=1;opponent.timetable.at_stop=false
	var vb:=add(w,"VB",["KUMM_P3","ALLP_P1"],1)
	var home:={}
	for sig in w.signals.values():
		if sig.dir==1 and w.route_options(sig.id).any(func(o):return o.edges[-1].edge=="TUVR_P1"):
			home=sig;break
	assert(not home.is_empty())
	w.place_train(vb,home.edge,home.s-100,1)
	vb.timetable.index=1;vb.timetable.at_stop=false
	var candidates: Array=Planner.new().candidates(w,vb,home.id)
	var main: Array=candidates.filter(func(c):return c.option.edges[-1].edge=="TUVR_P1")
	var loop: Array=candidates.filter(func(c):return c.option.edges[-1].edge=="TUVR_P3")
	if main.size()!=1 or not main[0].available:return "Through main should remain usable"
	return loop.size()==1 and not loop[0].available and loop[0].blockers.any(func(b):return b.train=="B045")

func test_through_road_assignment_preserves_an_admitted_trains_onward_escape():
	var w:=fixture()
	add(w,"B037",["KUMM_P3","TUVR_P2","SRTL_P1"],1)
	var local:=add(w,"B013",["SRTL_P2","TUVR_P2","KUMM_P3","ERS_P4"],-1)
	w.place_train(local,"TUVR_VAY_M0",500,-1)
	local.timetable.index=1;local.timetable.at_stop=false
	var express:=add(w,"B005",["KUMM_P3","SRTL_P1"],1)
	var home:={}
	for sig in w.signals.values():
		if sig.dir==1 and w.route_options(sig.id).any(func(o):return o.edges[-1].edge=="TUVR_P1"):
			home=sig;break
	assert(not home.is_empty())
	w.place_train(express,home.edge,home.s-100,1)
	express.timetable.index=1;express.timetable.at_stop=false
	var choices: Array=Planner.new().candidates(w,express,home.id)
	var main: Array=choices.filter(func(c):return c.option.edges[-1].edge=="TUVR_P1")
	var loops: Array=choices.filter(func(c):return c.option.edges[-1].edge in ["TUVR_P2","TUVR_P3"])
	if main.size()!=1 or not main[0].available:return "Through main must keep both crossing passenger faces available"
	return loops.size()==2 and loops.all(func(c):return not c.available and c.blockers.any(func(b):return b.train=="B013"))

func test_same_direction_occupant_cannot_be_assumed_to_leave_against_admitted_opponent():
	var w:=fixture()
	add(w,"B005",["TUVR_P2","SRTL_P1"],1)
	var north:=add(w,"B013",["SRTL_P2","TUVR_P2","KUMM_P3","ERS_P4"],-1)
	w.place_train(north,"TUVR_VAY_M0",500,-1)
	north.timetable.index=1;north.timetable.at_stop=false
	var south:=add(w,"B037",["ERS_P3","KUMM_P3","TUVR_P2","SRTL_P1"],1)
	return rejection(w,south,"Turavur").get("blocked",false)

