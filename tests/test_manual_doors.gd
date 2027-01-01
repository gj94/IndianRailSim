extends RefCounted
## Manual doors (docs/doors.md, sim/passenger_service.gd): the player's train opens
## and closes its doors on command; a call counts once they have been open
## MIN_DOORS_OPEN seconds. Every other train keeps automatic doors.
const Pax:=preload("res://sim/passenger_service.gd")
const Base:=preload("res://tests/test_passenger_service.gd")

func fixture() -> RailWorld:
	var w: RailWorld=Base.new().fixture()
	w.door_control_train="PAX"
	return w

func conservation(t: Train) -> bool:
	return Base.new().conservation(t)

## Steps the doors in game-sized slices.
func run(w: RailWorld, t: Train, seconds: float) -> void:
	for i in roundi(seconds/.05):Pax.update(w,t,.05)

func test_doors_stay_shut_until_the_player_opens_them():
	var w:=fixture();var t: Train=w.trains.PAX
	run(w,t,5)
	if Pax.departure_blocked(t) or t.passengers.phase!="riding":return "Opened by themselves: %s" % t.passengers.phase
	if t.passengers.get("door_call",-1)!=0:return "The call was not marked as the player's"
	var state:=Pax.door_state(w,t)
	if state.state!="closed" or not state.can_open or state.served:return "State %s" % [state]
	var opened:=Pax.open_doors(w,t)
	if not opened.ok:return "Open refused: "+opened.reason
	return Pax.departure_blocked(t) and Pax.door_state(w,t).state=="opening"

func test_doors_stay_open_after_the_exchange_until_closed():
	var w:=fixture();var t: Train=w.trains.PAX
	Pax.update(w,t,.05);Pax.open_doors(w,t)
	var natural: float=t.passengers.natural
	run(w,t,natural+30)
	var p:=t.passengers
	if p.phase!="exchange" or p.door_open<1.0 or not Pax.departure_blocked(t):return "Closed by themselves: %s %.2f" % [p.phase,p.door_open]
	if p.events.any(func(e):return e.state!=2):return "Exchange not finished"
	if not Pax.door_state(w,t).served:return "Not served after %.0f s open" % p.open_total
	if not Pax.close_doors(w,t).ok:return "Close refused"
	if Pax.door_state(w,t).state!="closing":return "Not closing"
	run(w,t,Pax.CLOSE_SECONDS+.1)
	return p.phase=="ready" and not Pax.departure_blocked(t) and conservation(t) and not Pax.unserved(t,0)

func test_closing_before_the_minimum_leaves_the_call_unserved_and_it_can_reopen():
	var w:=fixture();var t: Train=w.trains.PAX
	Pax.update(w,t,.05);Pax.open_doors(w,t)
	run(w,t,12)
	if Pax.door_state(w,t).served:return "Served after 12 s"
	Pax.close_doors(w,t)
	var p:=t.passengers
	if p.events.any(func(e):return e.state!=2):return "Someone still walking through the shut doors"
	if not conservation(t):return "Conservation after closing"
	var left: int=p.left.size()
	if left==0:return "Nobody left on the platform after 12 s (fixture boards 8-20+ a coach)"
	run(w,t,Pax.CLOSE_SECONDS+.1)
	if p.phase!="ready" or not Pax.unserved(t,0):return "Should be shut and unserved"
	if not Pax.door_state(w,t).can_open:return "Cannot reopen: "+Pax.door_state(w,t).reason
	var boarded_before: int=p.boarded
	Pax.open_doors(w,t)
	var boarders: int=p.events.filter(func(e):return e.kind=="board").size()
	if boarders>left:return "Reopening boarded %d, only %d were waiting" % [boarders,left]
	run(w,t,Pax.MIN_DOORS_OPEN-12+.2)
	if not Pax.door_state(w,t).served:return "Open time is summed over the openings at a call"
	run(w,t,60);Pax.close_doors(w,t);run(w,t,4)
	return p.boarded==boarded_before+boarders and conservation(t) and not Pax.unserved(t,0)

func test_closing_after_the_minimum_counts_the_call_and_stops_the_exchange():
	var w:=fixture();var t: Train=w.trains.PAX
	Pax.update(w,t,.05);Pax.open_doors(w,t)
	run(w,t,Pax.MIN_DOORS_OPEN+1)
	var p:=t.passengers
	if p.events.all(func(e):return e.state==2):return "Fixture exchange already done; nothing to stop"
	Pax.close_doors(w,t);run(w,t,4)
	return p.phase=="ready" and not Pax.unserved(t,0) and p.left.size()>0 and conservation(t)

func test_alighters_not_yet_at_the_door_stay_aboard_and_get_off_next_call():
	var w:=fixture();var t: Train=w.trains.PAX
	Pax.update(w,t,.05);Pax.open_doors(w,t);run(w,t,200);Pax.close_doors(w,t);run(w,t,4)
	t.timetable.index=1
	run(w,t,.1)
	if t.passengers.get("door_call",-1)!=1:return "Second call not the player's"
	Pax.open_doors(w,t)
	var p:=t.passengers
	var alighting: int=p.events.filter(func(e):return e.kind=="alight").size()
	if alighting==0:return "Fixture has nobody for the middle call"
	run(w,t,Pax.OPEN_SECONDS+2) # the first alighters have left their seats, none at a door yet
	Pax.close_doors(w,t)
	if p.alighted>0:return "Someone got off before reaching a door"
	if not conservation(t):return "Conservation"
	run(w,t,4)
	# Still aboard, with this call as their destination: the next call lets them off.
	t.timetable.index=2;t.service_complete=true
	run(w,t,.1);Pax.open_doors(w,t);run(w,t,300)
	return p.alighted>=alighting and conservation(t)

func test_open_is_refused_while_moving_or_away_from_a_booked_platform():
	var w:=fixture();var t: Train=w.trains.PAX
	Pax.update(w,t,.05) # its passengers are there, as in the game from the first step
	t.speed=1.0
	if Pax.open_doors(w,t).ok:return "Opened while moving"
	t.speed=0;t.timetable.at_stop=false
	if Pax.open_doors(w,t).ok:return "Opened away from a booked stop"
	t.timetable.at_stop=true;w.stations[0].platform_details.P.platform_width=0
	if Pax.open_doors(w,t).ok:return "Opened without a platform"
	w.stations[0].platform_details.P.platform_width=5
	var opened:=Pax.open_doors(w,t)
	return true if opened.ok else "Refused at the platform: "+opened.reason

func test_leaving_without_serving_marks_the_call_not_served():
	var w:=fixture();var t: Train=w.trains.PAX
	var tt=t.timetable
	tt.stops[2].s=1100.0 # the fixture has all three calls in one place: it would arrive at the next at once
	tt.index=1;tt.at_stop=true;tt.actual_arrivals[0]=0.0;tt.actual_departures[0]=0.0;tt.actual_arrivals[1]=w.clock_seconds()
	run(w,t,1)
	tt.observe(t,w.clock_seconds(),true)
	if not tt.stops[1].get("unserved",false) or tt.row_status(1,w.clock_seconds())!="NOT SERVED":return "Not marked: %s" % tt.row_status(1,w.clock_seconds())
	var progress:=preload("res://sim/service_progress.gd").snapshot(w,t)
	return true if (progress.skipped==1 and progress.completed==1) else "Progress %s" % [progress]

func test_a_served_call_departs_normally():
	var w:=fixture();var t: Train=w.trains.PAX
	var tt=t.timetable
	tt.index=1;tt.at_stop=true;tt.actual_arrivals[1]=w.clock_seconds()
	run(w,t,.1);Pax.open_doors(w,t);run(w,t,Pax.MIN_DOORS_OPEN+.5);Pax.close_doors(w,t);run(w,t,4)
	tt.observe(t,w.clock_seconds(),true)
	return not tt.stops[1].get("skipped",false) and tt.index==2

## Only the named train, and only while driven by hand: AI (and any other train)
## exchanges exactly as before, with no manual-door keys in its record.
func test_ai_and_other_trains_keep_automatic_doors():
	var a: RailWorld=Base.new().fixture();var b:=fixture()
	var ta: Train=a.trains.PAX;var tb: Train=b.trains.PAX
	tb.automatic=true;ta.automatic=true
	for i in 1200:
		Pax.update(a,ta,.05);Pax.update(b,tb,.05)
		if ta.passengers!=tb.passengers:return "AI differs at step %d" % i
	var c: RailWorld=Base.new().fixture();c.door_control_train="OTHER"
	var tc: Train=c.trains.PAX;Pax.update(c,tc,.05)
	if not Pax.departure_blocked(tc):return "Another train's name stopped automatic doors"
	return Pax.door_state(b,tb).is_empty() and not tb.passengers.has("door_call")

func test_handing_to_ai_closes_held_doors_after_the_exchange():
	var w:=fixture();var t: Train=w.trains.PAX
	Pax.update(w,t,.05);Pax.open_doors(w,t);run(w,t,5)
	var natural: float=t.passengers.natural
	t.automatic=true
	run(w,t,natural+Pax.CLOSE_SECONDS)
	var p:=t.passengers
	return p.phase=="ready" and not p.held and p.events.all(func(e):return e.state==2) and conservation(t)

func test_handing_to_ai_before_opening_lets_ai_serve_the_call():
	var w:=fixture();var t: Train=w.trains.PAX
	var tt=t.timetable
	tt.index=1;tt.at_stop=true;tt.actual_arrivals[1]=w.clock_seconds()
	run(w,t,1)
	if Pax.departure_blocked(t):return "Opened by themselves"
	t.automatic=true;run(w,t,.1)
	if not Pax.departure_blocked(t):return "AI did not open the doors"
	run(w,t,300)
	tt.observe(t,w.clock_seconds(),true)
	return not tt.stops[1].get("unserved",false)

## Taken over while AI's exchange runs (every short drive begins so): the strip says that the stop
## counts, not "Closed early" or "Open them", and that is what becomes of it.
func test_a_stop_ai_has_begun_reads_as_counted_after_the_player_takes_over():
	const Control_:=preload("res://game/door_control.gd")
	var w:=fixture();var t: Train=w.trains.PAX
	t.automatic=true;run(w,t,10);t.automatic=false
	var shown: Dictionary=Control_.as_shown(Pax.door_state(w,t),t)
	if shown.state!="open" or not shown.served or not shown.get("by_itself",false):return "boarding: %s" % shown
	run(w,t,t.passengers.duration)
	shown=Control_.as_shown(Pax.door_state(w,t),t)
	if shown.state!="closed" or not shown.served:return "after it: %s" % shown
	# The player's own doors are worded as before.
	var o:=fixture();var u: Train=o.trains.PAX
	Pax.update(o,u,.05)
	if Control_.as_shown(Pax.door_state(o,u),u).served:return "counted before they were opened"
	Pax.open_doors(o,u);run(o,u,5);Pax.close_doors(o,u)
	shown=Control_.as_shown(Pax.door_state(o,u),u)
	return shown.state=="closing" and not shown.served
