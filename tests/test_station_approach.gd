extends RefCounted
const Fixtures := preload("res://tests/test_automatic_driving.gd")
const Cues := preload("res://sim/departure_cues.gd")

func approach(reverse: bool=false):
	var f:=Fixtures.new()
	var w:=f.straight([110,40,110],[3000,180,1000]) if not reverse else f.straight([110,40,110],[1000,180,3000])
	var origin:="E2" if reverse else "E0"
	var destination:="E0" if reverse else "E2"
	var direction:=-1 if reverse else 1
	var t:=f.train_at(w,origin,2300 if reverse else 700,direction,0)
	var assigned:=w.set_timetable(t.id,{departure="08:00",stops=[
		{block=origin,position_m=2300 if reverse else 700,direction=direction,minutes_from_origin=0},
		{block=destination,position_m=250 if reverse else 750,direction=direction,minutes_from_origin=5}]})
	if not assigned.ok:return assigned.reason
	t.speed=100.0/3.6
	t.timetable.at_stop=false;t.timetable.index=1
	var peak_increase:=0.0
	var previous:=t.speed
	var lowest:=INF
	var max_final_decel:=0.0
	var frames:=0
	for i in 14000:
		w.step(.05)
		if not t.station_approach.is_empty():
			lowest=minf(lowest,t.speed)
			peak_increase=maxf(peak_increase,t.speed-lowest)
			if t.speed>.5 and t.speed<2.0:max_final_decel=maxf(max_final_decel,(previous-t.speed)/.05)
			frames+=1
		previous=t.speed
		if t.timetable.complete():
			if peak_increase>.12:return "Approach accelerated again by %.3f m/s" % peak_increase
			if max_final_decel>.30:return "Final stop remained harsh: %.3f m/s2" % max_final_decel
			return frames>100 and absf(t.head_s-(250 if reverse else 750))<1.1 and w.events.is_empty()
	return "Arrival never completed"

func test_station_entry_restriction_does_not_trigger_reacceleration():return approach()
func test_reverse_station_approach_is_monotone():return approach(true)

func test_short_leg_can_accelerate_before_its_braking_phase():
	var f:=Fixtures.new();var w:=f.straight([90,90],[700,700])
	var t:=f.train_at(w,"E0",500,1,0)
	w.set_timetable(t.id,{departure="08:00",stops=[{block="E0",position_m=500,minutes_from_origin=0},{block="E1",position_m=600,minutes_from_origin=3}]})
	t.timetable.at_stop=false;t.timetable.index=1
	var peak:=0.0
	for i in 8000:
		w.step(.05);peak=maxf(peak,t.speed)
		if t.timetable.complete():return peak>8 and w.events.is_empty()
	return "Short leg stalled"

func test_two_departure_cues_use_simulation_time_and_do_not_repeat():
	var t:=Train.new("A",200)
	t.automatic=true
	Cues.update(t,100,true)
	if t.horn_sequence!=1:return false
	for now in [100.0,101.0,103.49]:
		if Cues.update(t,now,true):return "Brakes released before the second call"
	if t.horn_sequence!=1:return false
	if Cues.update(t,103.5,true):return "Brakes released during second call"
	if t.horn_sequence!=2 or t.horn_pending_at!=-1:return false
	if Cues.update(t,104.64,true):return "Second call was cut short"
	if not Cues.update(t,104.65,true):return "Brakes did not release"
	Cues.update(t,200,true)
	if t.horn_sequence!=2:return false
	Cues.cancel(t)
	Cues.update(t,300,true);Cues.update(t,600,true)
	return t.horn_sequence==4 and t.horn_emitted_at==303.5

func test_held_approach_can_restart_after_clearance():
	var f:=Fixtures.new();var w:=f.straight([60,60],[1000,1000])
	var t:=f.train_at(w,"E0",700,1,0)
	w.set_timetable(t.id,{departure="08:00",stops=[{block="E0",position_m=700,minutes_from_origin=0},{block="E1",position_m=500,minutes_from_origin=4}]})
	t.timetable.at_stop=false;t.timetable.index=1
	t.station_approach={key="1:E1:1",ceiling=2.0}
	var peak:=0.0
	for i in 12000:
		w.step(.05);peak=maxf(peak,t.speed)
		if t.timetable.complete():return w.events.is_empty() and peak>8.0
	return "Stopped arrival ceiling prevented restart"

## The home signal clears as the train comes down to it: it runs on to the platform, and does not
## creep there at the speed it had. (The driver in the script and in the native library.)
func test_a_signal_cleared_late_does_not_leave_the_train_creeping():
	var script=load("res://sim/rail_world.gd");var was: bool=script.native_driver
	var results:=[]
	for native in [false,true]:
		script.native_driver=native
		results.append(cleared_late(native))
	script.native_driver=was
	for r in results:
		if r is String:return r
	return true if absf(results[0]-results[1])<.06 else "Script and library differ: %s" % [results]

func cleared_late(native: bool):
	var f:=Fixtures.new();var w:=f.straight([80,80],[2000,1000])
	w.add_signal("H","E0",1)
	w.add_signal("X","E1",1)
	var t:=f.train_at(w,"E0",700,1,0)
	w.set_timetable(t.id,{departure="08:00",stops=[{block="E0",position_m=700,minutes_from_origin=0},{block="E1",position_m=500,minutes_from_origin=4}]})
	t.timetable.at_stop=false;t.timetable.index=1
	w.native_core=native
	var cleared:=-1.0
	for i in 16000:
		w.step(.05)
		if cleared<0 and t.head_s>1700 and t.speed<2.0:
			if t.speed<.1:return "It stood before the signal cleared"
			var set_route: Dictionary=w.set_route("H","X")
			if not set_route.ok:return str(set_route)
			cleared=w.time
		if t.timetable.complete():
			if cleared<0:return "It never came down to the signal"
			if w.time-cleared>120:return "From the signal to the platform, 500 m, in %.0f s" % (w.time-cleared)
			return w.time-cleared
	return "Arrival never completed"

## The next signal is red as well: it stops before that one, without a hard brake; and a player who
## takes the train as the first signal clears, and gives it back, leaves no creeping train.
func test_a_signal_cleared_late_keeps_the_next_red_and_a_players_hand():
	var script=load("res://sim/rail_world.gd");var was: bool=script.native_driver
	var said=true
	for native in [false,true]:
		script.native_driver=native
		for player in [false,true]:
			var one=cleared_to_a_red(native,player)
			if one is String:said="%s (library %s, player %s)" % [one,native,player]
	script.native_driver=was
	return said

func cleared_to_a_red(native: bool, player: bool):
	var f:=Fixtures.new();var w:=f.straight([80,80,80],[2000,400,1000])
	w.add_signal("H","E0",1);w.add_signal("I","E1",1);w.add_signal("X","E2",1)
	var t:=f.train_at(w,"E0",700,1,0)
	w.set_timetable(t.id,{departure="08:00",stops=[{block="E0",position_m=700,minutes_from_origin=0},{block="E2",position_m=300,minutes_from_origin=4}]})
	t.timetable.at_stop=false;t.timetable.index=1
	w.native_core=native
	var cleared:=-1.0;var opened:=-1.0;var peak:=0.0;var hardest:=0.0
	for i in 20000:
		w.step(.05)
		if cleared<0 and t.head_s>1700 and t.speed<2.0:
			if not w.set_route("H","I").ok:return "H was not cleared"
			cleared=w.time
			if player:t.automatic=false;t.controller=.2
		if player and cleared>0 and w.time-cleared>8.0 and not t.automatic:t.automatic=true
		if cleared>0 and opened<0:
			peak=maxf(peak,t.speed);hardest=minf(hardest,t.controller if t.speed>1.0 else 0.0)
			if t.path[0].edge=="E2" or t.path[0].edge=="E1" and t.head_s>390.0:return "It passed the red signal"
			if w.time-cleared>110:
				if t.speed>.05 or peak<6.0:return "110 s after H: %.1f m/s, at most %.1f" % [t.speed,peak]
				if hardest<-.8:return "It braked with %.2f of the handle" % -hardest
				if not w.set_route("I","X").ok:return "I was not cleared"
				opened=w.time
		if t.timetable.complete():return true if w.events.is_empty() and w.time-opened<130 else "Late or an event: %s" % [w.events]
	return "Arrival never completed"

## A train that stood at its red home signal, or only braked for it, runs up again on the platform's
## track: the speed at which it came onto it, still gathering way, is not its ceiling to the stop.
func test_a_train_let_go_at_its_home_signal_runs_up_on_the_platforms_track():
	var script=load("res://sim/rail_world.gd");var was: bool=script.native_driver
	var said=true
	for below in [0.0,2.4,6.0,10.0]: # the speed it is down to as the signal clears
		var times:=[]
		for native in [false,true]:
			script.native_driver=native
			var took=let_go_at_the_home(native,below)
			if took is String:said="%s (cleared at %.1f m/s, library %s)" % [took,below,native]
			else:times.append(took)
		if said is String:break
		if times.size()==2 and absf(times[0]-times[1])>.06:said="Script and library differ at %.1f m/s: %s" % [below,times]
	script.native_driver=was
	return said

func let_go_at_the_home(native: bool, below: float):
	var f:=Fixtures.new();var w:=f.straight([80,80],[2000,1000])
	w.add_signal("H","E0",1)
	w.add_signal("X","E1",1)
	var t:=f.train_at(w,"E0",700,1,0)
	w.set_timetable(t.id,{departure="08:00",stops=[{block="E0",position_m=700,minutes_from_origin=0},{block="E1",position_m=700,minutes_from_origin=4}]})
	t.timetable.at_stop=false;t.timetable.index=1
	w.native_core=native
	var cleared:=-1.0;var peak:=0.0
	for i in 16000:
		w.step(.05)
		if cleared<0 and t.head_s>1500 and t.speed<=below:
			if not w.set_route("H","X").ok:return "H was not cleared"
			cleared=w.time
		if t.path[0].edge=="E1":peak=maxf(peak,t.speed)
		if t.timetable.complete():
			if cleared<0:return "It never came down to the signal"
			return w.time-cleared if peak>10.0 and w.time-cleared<145.0 else "%.0f s to the platform, at most %.1f m/s on its track" % [w.time-cleared,peak]
	return "Arrival never completed"
