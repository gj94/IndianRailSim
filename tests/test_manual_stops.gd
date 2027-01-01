extends RefCounted
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const Dispatch := preload("res://sim/dispatch_plan.gd")

func test_manual_stop_accepts_full_train_inside_platform_without_precise_marker():
	var w:=preload("res://tests/kerala_fixture.gd").historical_crossing()
	var t: Train=w.trains.K1
	t.automatic=false
	t.timetable.index=1;t.timetable.at_stop=false
	w.place_train(t,"TNU_P1",t.timetable.stops[1].s+35,1)
	t.timetable.observe(t,w.clock_seconds(),false,1.1,w.arrival_window(t))
	return t.timetable.at_stop and t.timetable.actual_arrivals[1]>=0

func test_manual_stop_outside_platform_is_not_counted():
	var w:=preload("res://tests/kerala_fixture.gd").historical_crossing()
	var t: Train=w.trains.K1
	t.automatic=false
	t.timetable.index=1;t.timetable.at_stop=false
	w.place_train(t,"TNU_P1",980,1)
	t.timetable.observe(t,w.clock_seconds(),false,1.1,w.arrival_window(t))
	return not t.timetable.at_stop and t.timetable.missed_stop

func test_missed_first_call_explains_kumbalam_deadlock_and_explicit_skip_releases_free_road():
	var w:=preload("res://tests/kerala_fixture.gd").historical_crossing()
	var t: Train=w.trains.K1
	t.automatic=false;t.timetable.index=1;t.timetable.at_stop=false;t.timetable.missed_stop=true
	var road:=preload("res://tests/kerala_fixture.gd").kumbalam_approach(w)
	w.place_train(t,road,w.graph.edges[road].length-80,1)
	var opposing: Train=w.trains.K2
	w.place_train(opposing,"KUMM_P1",400,-1)
	opposing.timetable.index=1;opposing.timetable.at_stop=true;opposing.timetable.actual_arrivals[1]=w.clock_seconds()
	w.trains.erase("K3") # VB has left its platform, as in the reported sequence.
	w.time=20*60
	Dispatch.update(w,false,t.id)
	var ns:=w.next_signal(t)
	if w.signals[ns.id].cleared:return "Fixture did not reproduce rejected alternative platforms"
	if not preload("res://sim/priority_dispatch.gd").hold_reason(w,t,true).contains("Missed stop: Tirunettur"):return "Misleading traffic advice"
	if not t.timetable.skip_missed_stop():return "Explicit recovery failed"
	Dispatch.update(w,false,t.id)
	return w.signals[ns.id].cleared and t.timetable.actual_arrivals[1]<0 and t.timetable.stops[1].skipped and t.timetable.stops[2].block!="KUMM_P1"

## The whole formation on the platform counts, even well off-centre from the marker;
## any part off the platform's usable length does not (and short of it is not missed).
func test_manual_stop_counts_anywhere_the_whole_train_is_on_the_platform():
	var w:=preload("res://tests/kerala_fixture.gd").historical_crossing()
	var t: Train=w.trains.K1
	t.automatic=false
	t.timetable.index=1;t.timetable.at_stop=false
	var stop: Dictionary=t.timetable.stops[1]
	var bounds:=preload("res://sim/berth_clearance.gd").limits(w,stop.block)
	var dir:=int(stop.direction)
	# Head positions at the two extremes of the usable length, and just beyond each.
	var first: float=bounds.x+t.length if dir==1 else bounds.x
	var last: float=bounds.y if dir==1 else bounds.y-t.length
	var results:=[]
	for at in [first+.5,last-.5,first-2.0,last+2.0]:
		t.timetable.at_stop=false;t.timetable.missed_stop=false;t.timetable.actual_arrivals[1]=-1.0
		w.place_train(t,stop.block,at,dir)
		t.timetable.observe(t,w.clock_seconds(),false,1.1,w.arrival_window(t))
		results.append([t.timetable.at_stop,t.timetable.missed_stop])
	var short: Array=results[2] if dir==1 else results[3]
	var beyond: Array=results[3] if dir==1 else results[2]
	if not results[0][0] or not results[1][0]:return "Whole train on the platform not counted %s" % [results]
	if short[0] or short[1]:return "Short of the platform counted or missed %s" % [short]
	return true if (not beyond[0] and beyond[1]) else "Beyond the platform %s" % [beyond]
