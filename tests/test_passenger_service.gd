extends RefCounted
const Pax:=preload("res://sim/passenger_service.gd")
const Stock:=preload("res://sim/stock/ported_stock.gd")

func fixture() -> RailWorld:
	var w:=RailWorld.new();w.graph.add_node("a",Vector3.ZERO);w.graph.add_node("b",Vector3(1200,0,0));w.graph.add_edge("P","a","b")
	w.scenery.geographic=true
	w.stations=[{code="TEST",name="Test",major=true,platform_tracks=["P"],platform_details={P={platform_width=5.0,platform_side=1}}}]
	var t:=Train.new("PAX",192);Stock.configure(t,"vb8");w.place_train(t,"P",696,1)
	t.timetable=preload("res://sim/timetable.gd").new()
	t.timetable.departure=w.clock_seconds()
	t.timetable.stops=[{block="P",name="Origin",direction=1,s=696.0,minutes_from_origin=0,dwell_minutes=0},{block="P",name="Middle",direction=1,s=696.0,minutes_from_origin=5,dwell_minutes=1},{block="P",name="Terminal",direction=1,s=696.0,minutes_from_origin=10,dwell_minutes=0}]
	t.timetable.actual_arrivals.assign([-1.0,-1.0,-1.0]);t.timetable.actual_departures.assign([-1.0,-1.0,-1.0])
	return w

func test_origin_has_destination_bound_passengers_and_exact_model_capacity():
	var w:=fixture();var t: Train=w.trains.PAX;Pax.update(w,t,.05)
	var catalog: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://assets/models/ported/manifest.json"))
	for model in Pax.CAPACITY:
		if Pax.CAPACITY[model]!=catalog[model].passengers.size():return "Capacity mismatch "+model
	return t.passengers.onboard>0 and t.passengers.events.all(func(e):return e.kind=="board" and e.destination>0)

func test_exchange_interlocks_manual_traction_until_every_door_closes():
	var w:=fixture();var t: Train=w.trains.PAX
	w.step(.05);t.controller=1;w.step(1)
	if t.speed!=0 or not Pax.departure_blocked(t):return "Departed during boarding"
	Pax.update(w,t,120)
	return not Pax.departure_blocked(t) and t.passengers.door_open==0 and t.passengers.boarded>0

func test_unscheduled_free_drive_has_riders_without_a_departure_hold():
	var w:=fixture();var t: Train=w.trains.PAX;t.timetable=null
	Pax.update(w,t,1)
	return t.passengers.onboard>0 and not Pax.departure_blocked(t) and conservation(t)

func test_alight_before_boarding_and_never_sell_the_same_seat_twice():
	var w:=fixture();var t: Train=w.trains.PAX;Pax.update(w,t,.05);Pax.update(w,t,120)
	t.timetable.index=1;Pax.update(w,t,.05)
	for board in t.passengers.events:
		if board.kind!="board":continue
		for off in t.passengers.events:
			if off.kind=="alight" and off.car==board.car and off.door==board.door and off.end>board.begin:return "Boarding before alighting"
	Pax.update(w,t,180)
	return conservation(t)

func test_dispatch_departure_forecast_includes_the_door_closing_time():
	var w:=fixture();var t: Train=w.trains.PAX;Pax.update(w,t,0)
	return is_equal_approx(t.timetable.release_time(),w.clock_seconds()+t.passengers.duration)

func test_terminal_unloads_everyone_and_never_boards_depot_passengers():
	var w:=fixture();var t: Train=w.trains.PAX;Pax.update(w,t,.05);Pax.update(w,t,120)
	t.timetable.index=2;t.service_complete=true;Pax.update(w,t,.05)
	if t.passengers.events.any(func(e):return e.kind=="board"):return "Terminal boarding"
	Pax.update(w,t,180)
	return t.passengers.onboard==0 and conservation(t) and t.passengers.cars.all(func(c):return c.seats.all(func(d):return d<0))

func test_no_exchange_while_moving_at_signals_or_without_a_platform():
	var w:=fixture();var t: Train=w.trains.PAX;t.speed=1;Pax.update(w,t,1)
	if Pax.departure_blocked(t):return "Moving exchange"
	t.speed=0;w.stations[0].platform_details.P.platform_width=0;Pax.update(w,t,1)
	if Pax.departure_blocked(t):return "Through-road boarding"
	w.stations[0].platform_details.P.platform_width=5;t.head_s=100;Pax.update(w,t,1)
	return not Pax.departure_blocked(t)

func test_paused_time_and_fast_forward_preserve_the_same_journeys():
	var a:=fixture();var b:=fixture();var ta: Train=a.trains.PAX;var tb: Train=b.trains.PAX
	Pax.update(a,ta,0);Pax.update(b,tb,0)
	var before:=ta.passengers.duplicate(true);Pax.update(a,ta,0)
	if ta.passengers!=before:return "Pause changed passengers"
	for i in 2400:Pax.update(a,ta,.05)
	Pax.update(b,tb,120)
	return ta.passengers.cars==tb.passengers.cars and ta.passengers.onboard==tb.passengers.onboard and conservation(ta)

## Job D: a pass over the door lanes is skipped until the next event is due. A
## twin that passes over every lane every step must stand the same at each step.
func test_skipping_lanes_until_an_event_is_due_changes_nothing():
	var a:=fixture();var b:=fixture();var ta: Train=a.trains.PAX;var tb: Train=b.trains.PAX
	Pax.update(a,ta,0);Pax.update(b,tb,0)
	var skipped:=0
	for i in 2400:
		tb.passenger_next_due=-INF
		var before: float=ta.passenger_next_due
		Pax.update(a,ta,.05);Pax.update(b,tb,.05)
		if ta.passengers.has("elapsed") and ta.passengers.elapsed<before:skipped+=1
		if ta.passengers!=tb.passengers:return "Differs after step %d" % i
	if skipped==0:return "No pass was ever skipped"
	return conservation(ta)

func test_mid_exchange_interruption_does_not_duplicate_or_lose_people():
	var w:=fixture();var t: Train=w.trains.PAX;Pax.update(w,t,0);Pax.update(w,t,120)
	t.timetable.index=1;Pax.update(w,t,0);Pax.update(w,t,7);t.speed=2;Pax.update(w,t,.05)
	return t.passengers.phase=="interrupted" and conservation(t)

func test_station_layout_paths_cover_every_model_seat_and_door():
	var routes: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/interiors/passenger_paths.json"))
	for model in Pax.CAPACITY:
		if not routes.has(model) or routes[model].unreachable!=0:return "Missing route "+model
		for door in routes[model].paths:
			if door.size()!=Pax.CAPACITY[model] or door.any(func(path):return path.is_empty()):return "Missing seat access "+model
	return true

func conservation(t: Train):
	var p:=t.passengers;var seated:=0;var transferring:=0
	for car in p.cars:
		for d in car.seats:seated+=int(d>=0)
	for e in p.events:transferring+=int(e.kind=="alight" and e.state==1)
	return seated+transferring==p.onboard and p.initial+p.boarded-p.alighted==p.onboard

## A coach with doorways all along its side (Pax.DOORS): a stop of the suburban train.
func suburban(major: bool=false) -> RailWorld:
	var w:=fixture();var t: Train=w.trains.PAX
	Stock.configure(t,"emu_chn");t.head_s=600+t.length*.5
	for stop in t.timetable.stops:stop.s=t.head_s
	w.stations[0].major=major
	return w

func _at_the_middle_call(w: RailWorld) -> Train:
	var t: Train=w.trains.PAX
	Pax.update(w,t,.05);Pax.update(w,t,200);t.timetable.index=1;Pax.update(w,t,.05)
	return t

func test_a_suburban_stop_is_short_and_nobody_is_lost():
	for major in [false,true]:
		var w:=suburban(major);var t:=_at_the_middle_call(w);var p:=t.passengers
		if p.events.filter(func(e):return e.kind=="alight").size()<30 or p.events.filter(func(e):return e.kind=="board").size()<60:return "Too few people to show anything: %d"%p.events.size()
		if p.duration<20 or p.duration>42:return "%.1f s"%p.duration
		for i in 800:
			Pax.update(w,t,.05)
			if not conservation(t):return "People lost after %.1f s"%p.elapsed
			if not t.passenger_ordered:return "The doorways are not kept in order"
		if p.phase!="ready" or p.events.any(func(e):return e.state!=2):return "Not done"
	return true

## The library walks the doorways as the script does.
func test_the_library_serves_a_suburban_stop_alike():
	var worlds:=[]
	for native in [false,true]:
		var w:=suburban();w.native_core=native;w.trains.PAX.automatic=true;_at_the_middle_call(w);worlds.append(w)
	for i in 1000:
		for w in worlds:w.step(.05)
		if worlds[0].trains.PAX.passengers!=worlds[1].trains.PAX.passengers:return "Differs after step %d"%i
	return true if worlds[0].trains.PAX.passengers.phase=="ready" else "Never done"

func test_other_coaches_keep_their_two_doors_and_their_times():
	var w:=fixture();var t: Train=w.trains.PAX;Pax.update(w,t,.05);Pax.update(w,t,120);t.timetable.index=1;Pax.update(w,t,.05)
	for model in Pax.CAPACITY:
		if model.begins_with("ir_chn")!=Pax.DOORS.has(model):return "Doorways of "+model
	for e in t.passengers.events:
		if e.door!=e.seat%2 or e.end!=e.begin+22.0:return "Another way through the door: %s"%e
	return t.passengers.duration>50

## At a doorway the first boarder comes to it when the last alighter is through.
func test_nobody_meets_in_a_suburban_doorway():
	var t:=_at_the_middle_call(suburban(true));var off:={};var on:={}
	for e in t.passengers.events:
		var key: int=e.car*8+e.door;var walk: float=e.end-e.begin
		if e.kind=="alight":off[key]=maxf(off.get(key,0.0),e.begin+walk*(Pax.ALIGHT_AT_DOOR+.1))
		else:on[key]=minf(on.get(key,INF),e.begin+walk*Pax.BOARD_AT_DOOR)
	var both:=0
	for key in on:
		if not off.has(key):continue
		both+=1
		if on[key]<off[key]:return "Doorway %d: in at %.1f, out at %.1f"%[key,on[key],off[key]]
	return true if both>20 else "only %d doorways used both ways"%both

## The table against the model: as many doorways as people can use there, each seat with the nearest, and nobody has to run.
## The game draws the walk with .65 of its time inside, .1 in the doorway and .25 on the platform (game/passenger_crowd.gd).
func test_doorways_and_walks_are_those_of_the_model():
	var routes: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/interiors/passenger_paths.json"))
	var catalog: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://assets/models/ported/manifest.json"))
	var crowd=preload("res://game/passenger_crowd.gd").new();var wrong:=""
	for model in Pax.DOORS:
		var doors: Dictionary=Pax.DOORS[model];var data: Dictionary=routes[model]
		if doors.seats.reduce(func(sum,n):return sum+n,0)!=Pax.CAPACITY[model]:wrong="Seats of "+model
		for side in [1,-1]:
			var here: Array=crowd._door_indices(data,model,side)
			if here.size()!=doors.seats.size() or here.size()!=data.doors.filter(func(d):return signf(d.point[0])==side).size():wrong="%s has %d doorways on a side"%[model,here.size()];continue
			for seat in Pax.CAPACITY[model]:
				var ways:=here.map(func(i):return _inside(catalog[model].passengers[seat].position,data.paths[i][seat]))
				var door:=Pax.door_of(doors,seat)
				if ways[door]>ways.min()+.01:wrong="%s seat %d uses doorway %d, %.1f m, not the nearest, %.1f m"%[model,seat,door,ways[door],ways.min()]
				if ways[door]>1.4*.65*doors.walk:wrong="%s seat %d has %.1f m to go inside"%[model,seat,ways[door]]
			# From the last point inside to the platform 2.6 m from the track's middle, and on to the farthest place to wait.
			if 2.6-1.04>1.4*.1*doors.walk or Vector2(3.5,1.04).length()>1.4*.25*doors.walk:wrong="Too quick at the doorway of "+model
	if crowd._door_indices(routes.lhb_gs,"lhb_gs",1).size()!=2:wrong="More than two doorways for a coach without the table"
	crowd.free()
	return true if wrong.is_empty() else wrong

func _inside(seat: Array, way: Array) -> float:
	var at:=Vector3(seat[0],seat[1],seat[2]);var length:=0.0
	for p in way:
		var next:=Vector3(p[0],p[1],p[2]);length+=at.distance_to(next);at=next
	return length
