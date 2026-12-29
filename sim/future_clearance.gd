extends RefCounted
## A bounded three-train crossing transaction. Forecasts select opportunities;
## physical occupation and ordinary interlocking advance the transaction.
const Planner := preload("res://sim/dispatch_planner.gd")
const Berths := preload("res://sim/receiving_berths.gd")
const Prediction := preload("res://sim/dispatch_prediction.gd")
const Reversal := preload("res://sim/reversal.gd")
const HORIZON := 1200.0
## The longest a planned crossing may hold its opponent for the incoming train.
const MAX_OPPONENT_WAIT := 600.0
const MAX_VB_WAIT := 120.0
## Rule crossing_outsider_wait (8 Dec 2026): the longest a plan's reserved sections may
## hold back a train that takes no part in it. A plan is made when its three trains are
## close; when one of them is then late, the plan kept the escape section closed for the
## rest: M005 stood 47 min outside Kumbalam ("Escape section protected for L004") with K1
## held 20 min, the day stood on the coast single line. After this wait the plan is
## withdrawn, unless its incoming train is already on, or routed into, its approach
## section; ordinary admission takes over (physical routes and occupation stay protected
## by the interlocking), and no plan over those sections is made while that train still
## waits. A refusal is remembered in the plan (`refused`: id -> [first, last]).
const MAX_OUTSIDER_WAIT := 600.0
## Off while a route is only previewed (dispatch_engine.route_preview): a refusal counts
## only when the dispatcher itself is asked.
var record_refusals := true
var enabled := true
var plans: Array = []
var _next_search := 0.0
var _planner := Planner.new()
## Within one search nothing in the railway moves, so these pure answers are kept
## for its length (perf): each train's approach, its committed routes, and the
## roads that routed signals hold. Empty outside a search.
var _searching := false
var _approaches := {}
var _committed := {}
var _routed_roads := {}

func update(w, engine, discover: bool) -> void:
	for p in plans.duplicate():
		if [p.incoming,p.opponent,p.vacater].any(func(id):return not w.trains.has(id)):
			# Service replacement builds a new world; never transfer promises to IDs.
			plans.erase(p)
			continue
		p.received = p.received or _contained(w.trains[p.incoming],p.future_road)
		p.opponent_received = p.opponent_received or _contained(w.trains[p.opponent],p.opponent_road)
		# (crossing_opponent_ready: or on any road of the station: it has come through.)
		if engine.rules.get("crossing_opponent_ready",false) and not p.opponent_received:
			var o: Train=w.trains[p.opponent]
			p.opponent_received=o.path.size()==1 and str(o.path[0].edge).get_slice("_P",0)==p.station and str(o.path[0].edge).get_slice("_P",1).is_valid_int()
		p.escaped = p.escaped or _contained(w.trains[p.vacater],p.escape_road)
		# A completed/replaced working cannot fulfil an outstanding arrival.
		# Withdraw only the planning promise; physical routes and occupation
		# remain protected by the ordinary interlocking. Late/emergency/manual
		# participants stay reserved while their working remains active.
		var abandoned:=false
		for actor in [{id=p.incoming,arrived=p.received},{id=p.opponent,arrived=p.opponent_received},{id=p.vacater,arrived=p.escaped}]:
			var t: Train=w.trains[actor.id]
			if not actor.arrived and (t.lifecycle!="active" or t.service_complete):abandoned=true
		if abandoned:
			engine._record(w,"crossing_cancelled",p.incoming,"Working ended before its planned arrival at "+p.station)
			plans.erase(p)
			continue
		# The promise is fulfilled once all three full formations have arrived.
		# Waiting for the opponent to depart can keep the vacater's now-empty
		# escape berth reserved and trap both departures behind that stale claim.
		# Normal occupation, tail clearance and interlocking protect every later
		# movement; retiring this transaction grants no route or vacancy.
		if p.received and p.opponent_received and p.escaped:
			engine._record(w,"crossing_complete",p.incoming,"Planned platform succession completed at "+p.station)
			plans.erase(p)
			continue
		if engine.rules.get("crossing_opponent_ready",false) and not p.opponent_received and _opponent_late(w,p,OPPONENT_OVERDUE):
			engine._record(w,"crossing_cancelled",p.incoming,"Planned crossing at "+p.station+" withdrawn: "+p.opponent+" more than %d min past when it was due" % roundi(OPPONENT_OVERDUE/60.0))
			plans.erase(p)
			continue
		# Rule crossing_queue: and withdrawn when such a train has come to the station since.
		if engine.rules.get("crossing_queue",false) and not p.escaped:
			var here: Dictionary=preload("res://sim/line_frames.gd").by_code(w,p.station)
			var v: Train=w.trains[p.vacater]
			if not here.is_empty() and not v.path.is_empty() and _queued_departure(w,here,[p.incoming,p.opponent,p.vacater],v.path[0].dir,p.escape_section):
				engine._record(w,"crossing_cancelled",p.incoming,"Planned crossing at "+p.station+" withdrawn: another train there is to leave over the escape section")
				plans.erase(p)
				continue
		if engine.rules.get("plan_stalled",false) and _stalled(w,engine,p):
			engine._record(w,"crossing_cancelled",p.incoming,"Planned crossing at "+p.station+" withdrawn: its trains have all stood for more than %d min" % roundi(STALLED_AFTER/60.0))
			plans.erase(p)
			continue
		if engine.rules.get("crossing_outsider_wait",false):
			var held:=_outsider_held(w,engine,p)
			if not held.is_empty():
				engine._record(w,"crossing_cancelled",p.incoming,"Planned crossing at "+p.station+" withdrawn: "+held+" held more than %d min outside its reserved sections" % roundi(MAX_OUTSIDER_WAIT/60.0))
				plans.erase(p)
	if not enabled or not discover or w.time < _next_search: return
	# Not with several lines: there a train enters a single line only with a road
	# kept for it at the far end (dispatch_planner keep_crossing_road and admission),
	# and a planned succession let one enter behind a vacater that was itself waiting
	# for a third train to arrive (Vaniyambalam, 20 minutes in the section).
	# (The coast's own single lines keep them: dispatch_planner.old_coast_section.)
	_next_search = w.time + 10.0
	var trains: Array = w.active_trains().duplicate()
	trains.sort_custom(func(a,b):return a.id<b.id)
	_searching=true;_approaches.clear();_committed.clear();_routed_roads.clear()
	for sig in w.routed_signals():
		for e in sig.route:_routed_roads[e.edge]=true
	for t: Train in trains:
		if t.service_complete or t.timetable==null or (not t.automatic and engine.manual_service!=t.id):continue
		if t.timetable.at_stop and t.timetable.release_time()>w.clock_seconds():continue
		var proposed := propose(w,engine,t)
		if proposed.is_empty():continue
		plans.append(proposed)
		engine._record(w,"crossing_plan",t.id,"Approach "+proposed.station+"; receive into "+proposed.future_road+" after "+proposed.vacater+" clears; hold "+proposed.opponent+" until arrival")
	_searching=false;_approaches.clear();_committed.clear();_routed_roads.clear()

func propose(w, engine, t: Train) -> Dictionary:
	if not w.scenery.get("geographic",false) or _participant(t.id) or _unavailable(engine,t):return {}
	var ns: Dictionary=w.next_signal(t)
	if ns.is_empty() or w.is_automatic(ns.id) or engine.inhibited_signals.has(ns.id):return {}
	var approach := _approach(w,t)
	if approach.is_empty():return {}
	var st: Dictionary=approach.station
	if st.through_halt:return {}
	if _arrival_fixed(w,t,st):return {}
	var occ: Dictionary=w.occupancy()
	var free: Array=st.platform_tracks.filter(func(road):return not occ.has(road) and not _reserved(w,road))
	var own_free:=Berths.roads(w,t,st,approach.edge,t.path[0].dir,free)
	# The stopping train may have no free passenger face yet (one-platform yard).
	# The opponent still needs a separate usable road and a free escape berth.
	# More complicated yards keep the ordinary conservative admission policy.
	if own_free.size()>1:return {}
	for road: String in st.platform_tracks:
		if not occ.has(road) or _reserved(w,road):continue
		var v: Train=w.trains[occ[road]]
		if v==t or _participant(v.id) or not v.automatic or _unavailable(engine,v):continue
		if not engine.inhibited_signals.is_empty() and engine.inhibited_signals.has(w.next_signal(v).get("id","")):continue
		if v.path[0].dir!=t.path[0].dir or not _contained(v,road) or v.speed>.01:continue
		if v.timetable==null or not v.timetable.at_stop or v.timetable.complete():continue
		# An overdue AI departure can still vacate after its opposing arrival.
		# Readiness is not a prediction that an occupied route is already clear.
		var release: float=maxf(0,v.timetable.release_time()-w.clock_seconds())
		if release>HORIZON:continue
		if Berths.roads(w,t,st,approach.edge,t.path[0].dir,[road]).is_empty():continue
		var escape:=_approach(w,v)
		if escape.is_empty() or escape.section==approach.section or escape.station.code==st.code:continue
		if _arrival_fixed(w,v,escape.station):continue
		# The vacater must leave AWAY from the incoming train's single line.
		var escape_free: Array=escape.station.platform_tracks.filter(func(r):return not occ.has(r) and not _reserved(w,r))
		var escape_roads:=Berths.roads(w,v,escape.station,escape.edge,v.path[0].dir,escape_free)
		if escape_roads.is_empty():continue
		for o: Train in w.active_trains():
			if o==t or o==v or _participant(o.id) or not o.automatic or _unavailable(engine,o):continue
			if not engine.inhibited_signals.is_empty() and engine.inhibited_signals.has(w.next_signal(o).get("id","")):continue
			if o.timetable==null or o.service_complete or o.path[0].dir==t.path[0].dir:continue
			var other:=_approach(w,o)
			if other.is_empty() or other.station.code!=st.code or other.section!=escape.section:continue
			if _arrival_fixed(w,o,st):continue
			var other_roads:=Berths.roads(w,o,st,other.edge,o.path[0].dir,free)
			if other_roads.is_empty():continue
			if Planner._can_berth([{id=t.id,roads=own_free},{id=o.id,roads=other_roads}]):continue
			# Empty track is not necessarily unclaimed capacity: a service may
			# already be approaching the escape station from its other end. The
			# opponent leaves before this vacater, but every other admitted or
			# routed arrival must still fit beside the promised escape berth.
			var escape_claims:=_planner._station_claims(w,escape.station).filter(func(c):return c.id not in [v.id,o.id])
			var available_escape:=escape_roads.filter(func(r):return Planner._can_berth(escape_claims+[{id=v.id,roads=[r]}]))
			if available_escape.is_empty():continue
			# And from that berth the trains at the escape station must still have a way past
			# those coming to meet them: ordinary admission asks it of every train that enters
			# a single line, but passes over one with a road assigned by a plan. The opponent
			# is not counted there, it leaves first (Palliyadi's last road given to L025 with
			# Eraniel full of trains the other way, 22 Dec 2026: four trains stood for good).
			available_escape=available_escape.filter(func(r):return _planner._escape_capacity(w,v,escape.station,Reversal.out_direction(v,escape.station,v.path[0].dir),[r],{},0,o.id).is_empty())
			if available_escape.is_empty():continue
			if engine.rules.get("plan_stalled",false) and _all_stood(w,engine,[t.id,o.id,v.id]):continue
			# No optimistic chain of future vacancies: the escape berth is free NOW.
			var actors: Array=[t.id,o.id,v.id]
			if actors.any(func(id):return engine.platform_preferences.has(id)):continue
			# This transaction protects the whole exit section for its vacater.
			# Do not monopolise it while another platform occupant is already
			# due to leave that way. Ordinary admission can serve that queue.
			if _waiting_departure(w,st,actors,v.path[0].dir):continue
			if engine.rules.get("crossing_queue",false) and _queued_departure(w,st,actors,v.path[0].dir,escape.section):continue
			var sections: Array=[approach.section,escape.section]
			if Planner._network(w) and not (Planner.old_coast_section(w,approach.section) and Planner.old_coast_section(w,escape.section)):continue
			if not _exclusive(w,sections,actors):continue
			if engine.rules.get("crossing_outsider_wait",false) and _outsider_waiting(w,engine,sections,actors):continue
			if plans.any(func(p):return p.station==st.code or p.escape_station==st.code or p.station==escape.station.code or p.escape_station==escape.station.code or p.approach_section in sections or p.escape_section in sections):continue
			if _departure_committed(w,o,approach.section):continue
			var opposing_eta:=Prediction.arrival_seconds(w,o,st.s)
			var incoming_eta:=Prediction.arrival_seconds(w,t,st.s)
			var opposing_there:=opposing_eta
			if engine.rules.get("crossing_booked",false):
				incoming_eta=maxf(incoming_eta,_booked_before(w,t,st))
				opposing_there=maxf(opposing_eta,_booked_before(w,o,st))
			var exit_signal: Dictionary=w.next_signal(v)
			if exit_signal.is_empty():continue
			var tail_clearance:=Prediction.travel_seconds(exit_signal.distance+v.length,0,minf(v.max_speed,40.0/3.6),v.max_accel)
			var ready:=maxf(release,opposing_there)+tail_clearance
			if opposing_eta>HORIZON or incoming_eta>HORIZON or incoming_eta>ready+300:continue
			# Rule crossing_wait_cap (2 Dec 2026): the opponent is held here until the
			# incoming train arrives. Not when that is a long wait: Cherthala, M064 held
			# 25 min for L057, still on a 23-minute booked call at Vayalar.
			if engine.rules.get("crossing_wait_cap",false):
				var opponent_ready: float=opposing_there+preload("res://sim/priority_dispatch.gd").dwell_left(w,o,st)
				# Rule crossing_vb_wait (23 Dec 2026): and not a Vande Bharat for a lower class
				# longer than an ordinary crossing takes (V010 stood 8 min at Punnapra for L032 to
				# come up behind L018; without the plan L032 waits for it one station back).
				var longest:=MAX_OPPONENT_WAIT
				if o.dispatch_priority>=90 and t.dispatch_priority<90 and engine.rules.get("crossing_vb_wait",false):longest=MAX_VB_WAIT
				if incoming_eta+_call_being_made(w,t)>opponent_ready+longest:continue
			# Rule crossing_opponent_ready (below): nor when the opponent stands at a call booked
			# to leave that long after the vacater could go.
			if engine.rules.get("crossing_opponent_ready",false) and _opponent_booked_later(w,o,release):continue
			return {station=st.code,escape_station=escape.station.code,incoming=t.id,opponent=o.id,vacater=v.id,
				future_road=road,opponent_road=_booked_first(w,engine,o,st,other_roads),escape_road=_booked_first(w,engine,v,escape.station,available_escape),
				approach_section=approach.section,escape_section=escape.section,direction=t.path[0].dir,
				received=false,opponent_received=false,escaped=false,created=w.time,opponent_due=w.time+opposing_eta}
	return {}

## Rule crossing_booked (24 Dec 2026): the seconds until t can be at st at the earliest by its
## timetable: it leaves no call on the way before the time booked there, and the arrival
## estimate counts only the length of a call. Asked of the opponent too. At Tumboli a Vande Bharat (V010) was made to
## wait for L086, whose empty rake was still running into Alappuzha at 14:22 for a
## departure at 14:40: 18 min.
func _booked_before(w,t: Train,st: Dictionary) -> float:
	var tt=t.timetable
	if tt==null:return 0.0
	var least:=0.0
	var frames: Array=w.scenery.get("frames",[])
	for i in range(tt.index,tt.stops.size()):
		if tt.stops[i].has("boundary"):continue
		var there: Dictionary=preload("res://sim/line_frames.gd").by_code(w,preload("res://sim/line_frames.gd").call_code(tt.stops[i]))
		if there.is_empty():break
		# To go from there to st. (A train that does not call at st: its next call is beyond.)
		var left: float=(float(st.s)-preload("res://sim/line_frames.gd").seen(frames,there.s,st.s))*int(tt.stops[i].direction)
		if left<=0.0:break
		var run: float=left/maxf(5.0,t.max_speed)
		least=maxf(least,tt.planned_departure(i)-w.clock_seconds()+run)
	return least

## The rest of the call 	 is drawing in to make, in seconds: the arrival estimate
## leaves out a call less than 100 m ahead (L057 drawing into Vayalar for 23 minutes
## counted as 4.6 min from Cherthala, 1 Dec 2026).
func _call_being_made(w,t: Train) -> float:
	var tt=t.timetable
	if tt==null or tt.at_stop or tt.index>=tt.stops.size():return 0.0
	var call: Dictionary=tt.stops[tt.index]
	if t.path[0].edge!=call.block or absf(float(call.s)-t.head_s)>100.0:return 0.0
	return maxf(tt.stand_seconds(tt.index),tt.planned_departure(tt.index)-w.clock_seconds())

func _waiting_departure(w,st: Dictionary,actors: Array,direction: int) -> bool:
	for other: Train in w.active_trains():
		if other.id in actors or other.path[0].dir!=direction:continue
		if other.timetable==null or not other.timetable.at_stop or other.timetable.release_time()>w.clock_seconds():continue
		if other.path.any(func(seg):return seg.edge in st.platform_tracks):return true
	return false

## Rule crossing_queue (8 Dec 2026): nor while another train at the station, not yet
## ready, is to leave the same way over the escape section within HORIZON: the plan sends
## its vacater first into the escape station's last road and leaves that train behind it
## with nowhere to go (Alappuzha, pack t4: V002 stood 35 min behind S002, the vacater, which
## took Tumboli's last face beside K1).
func _queued_departure(w,st: Dictionary,actors: Array,direction: int,section: String) -> bool:
	for other: Train in w.active_trains():
		if other.id in actors or other.path.is_empty() or other.path[0].dir!=direction:continue
		if other.timetable==null or not other.timetable.at_stop or other.timetable.release_time()>w.clock_seconds()+HORIZON:continue
		if not other.path.any(func(seg):return seg.edge in st.platform_tracks):continue
		if _planner.onward_section(w,other,st)==section:return true
	return false

func _arrival_fixed(w,t: Train,st: Dictionary) -> bool:
	# A home route may still traverse a single-line depot access, but its
	# platform is already committed. Never promise a different arrival road.
	# Include prepared homes beyond the next automatic signal as well.
	var committed: Array
	if _searching:
		if not _committed.has(t.id):_committed[t.id]=_planner._committed_routes(w,t)
		committed=_committed[t.id]
	else:committed=_planner._committed_routes(w,t)
	return (t.path+committed).any(func(seg):return seg.edge in st.platform_tracks)

func _approach(w,t: Train) -> Dictionary:
	if _searching:
		if not _approaches.has(t.id):_approaches[t.id]=_find_approach(w,t)
		return _approaches[t.id]
	return _find_approach(w,t)

func _find_approach(w,t: Train) -> Dictionary:
	var ns: Dictionary=w.next_signal(t)
	if ns.is_empty():return {}
	for option in w.route_options(ns.id):
		for entry in option.edges:
			var section: String=w.single_line_sections.get(entry.edge,"")
			if section.is_empty():continue
			var destination: Dictionary=_planner._exit_station(w,section,entry.dir)
			if destination.is_empty():continue
			if not _working_reaches(w,t,destination):continue
			return {section=section,station=destination,edge=entry.edge}
	return {}

func _working_reaches(w,t: Train,destination: Dictionary) -> bool:
	# Route options can continue beyond the final passenger stop into a depot
	# junction. Only promise stations reached by this working before a reversal.
	if t.timetable==null or t.service_complete:return false
	var direction: int=t.path[0].dir
	for i in range(t.timetable.index,t.timetable.stops.size()):
		var stop: Dictionary=t.timetable.stops[i]
		if int(stop.direction)!=direction:return false
		if stop.block in destination.platform_tracks:return true
		var edge: Dictionary=w.graph.edges[stop.block]
		var at: float=preload("res://sim/line_frames.gd").seen(w.scenery.get("frames",[]),lerpf(edge.get("chainage_start",0),edge.get("chainage_end",0),stop.s/edge.length),float(destination.s))
		if (at-float(destination.s))*direction>0:return true
	return false

func _unavailable(engine,t: Train) -> bool:
	return t.service_complete or t.emergency or engine.operator_holds.has(t.id) or (t.timetable!=null and t.timetable.missed_stop)

func _reserved(w,road: String) -> bool:
	if not owner(road).is_empty():return true
	# Only a signal with a route can hold one (Job D: not every signal on the map).
	if _searching:return _routed_roads.has(road)
	return w.routed_signals().any(func(sig):return sig.route.any(func(e):return e.edge==road))

func _exclusive(w,sections: Array,actors: Array) -> bool:
	for t: Train in w.active_trains():
		if t.id not in actors and t.path.any(func(seg):return w.single_line_sections.get(seg.edge,"") in sections):return false
	for sig in w.routed_signals():
		if w.is_automatic(sig.id) or not sig.route.any(func(seg):return w.single_line_sections.get(seg.edge,"") in sections):continue
		var found:=false
		for id in actors:
			if sig.owner==id or _planner.approach_signals(w,w.trains[id]).any(func(a):return a.id==sig.id):found=true
		if not found:return false
	return true

## crossing_outsider_wait: a train outside plan p that p still refuses (asked in the last
## 30 s) and that has waited more than MAX_OUTSIDER_WAIT, counted from the first refusal
## or from when it began to wait, whichever is earlier, when p's incoming train is not yet
## on or routed into its approach section; else "".
func _outsider_held(w,engine,p: Dictionary) -> String:
	var refused: Dictionary=p.get("refused",{})
	if refused.is_empty() or p.received:return ""
	var incoming: Train=w.trains[p.incoming]
	if incoming.path.any(func(seg):return w.single_line_sections.get(seg.edge,"")==p.approach_section) or _departure_committed(w,incoming,p.approach_section):return ""
	var ids:=refused.keys()
	ids.sort()
	for id in ids:
		var r: Array=refused[id]
		var since: float=minf(float(r[0]),float(engine._wait_since.get(id,r[0])))
		if w.time-float(r[1])<=30.0 and float(r[1])-since>MAX_OUTSIDER_WAIT:return id
	return ""

## crossing_outsider_wait: a train other than `actors` standing for more than
## MAX_OUTSIDER_WAIT at a signal whose routes enter one of `sections`.
func _outsider_waiting(w,engine,sections: Array,actors: Array) -> bool:
	for o: Train in w.active_trains():
		if o.id in actors or o.speed>.01 or w.time-float(engine._wait_since.get(o.id,w.time))<=MAX_OUTSIDER_WAIT:continue
		var ns: Dictionary=w.next_signal(o)
		if ns.is_empty():continue
		for option in w.route_options(ns.id):
			if option.edges.any(func(entry):return w.single_line_sections.get(entry.edge,"") in sections):return true
	return false

## Rule crossing_opponent_ready (8 Dec 2026, evening): a plan holds its vacater at the
## station until the opponent has come through the escape section, and the incoming
## train outside until the vacater has gone. It is not made when the opponent stands at a
## call booked to leave more than MAX_OPPONENT_WAIT after the vacater could go (Thiruvananthapuram
## South, pack t4: L066 stood 30 min for L067, a train booked to leave the Central 14 min
## after the plan was made, with S018 and M064 queued behind and then the Central full:
## K1 85 min there). And a plan whose opponent is more than OPPONENT_OVERDUE past when it
## was due, and not on or routed into the escape section, is withdrawn as a whole (the
## vacater, the incoming train and the sections are all released, not only the vacater's
## hold). An opponent standing on any road of the station has come through.
const OPPONENT_OVERDUE := 300.0
## crossing_opponent_ready: the opponent stands at a call of its own (its origin or a
## booked stop) and is booked to leave it more than MAX_OPPONENT_WAIT after the vacater's
## release (`release`, seconds from now). Not a running opponent: a plan for one that is
## late on the way is the usual crossing (the R118 delayed day's order at Tumboli).
func _opponent_booked_later(w,o: Train,release: float) -> bool:
	if o.timetable==null or not o.timetable.at_stop:return false
	return o.timetable.release_time()-w.clock_seconds()>release+MAX_OPPONENT_WAIT

## Rule crossing_late_opponent (8 Dec 2026): the vacater waits for the opponent to come
## through the escape section first only while the opponent keeps to the time the plan was
## made on. A's longest wait, Kalavur: M068 (vacater) stood 24 min for K1 (opponent, 19 min
## late), V002 (incoming, already on its approach) 26 min, and the reserved sections held
## S002 and V001 behind them. Once the opponent is more than MAX_OPPONENT_WAIT past when it
## was due and is not yet on or routed into the escape section, the vacater goes first: to
## its own reserved escape road, which is free; the line's direction lock then holds the
## opponent back until the vacater is through, and the opponent's road here stays reserved.
## Plans made before the rule carry no due time and are left as they are.
func _opponent_late(w,p: Dictionary,limit: float=MAX_OPPONENT_WAIT) -> bool:
	if not p.has("opponent_due") or w.time<=float(p.opponent_due)+limit:return false
	var o: Train=w.trains[p.opponent]
	if o.path.any(func(seg):return w.single_line_sections.get(seg.edge,"")==p.escape_section):return false
	return not _departure_committed(w,o,p.escape_section)

func _departure_committed(w,t: Train,section: String) -> bool:
	var ns: Dictionary=w.next_signal(t)
	return not ns.is_empty() and w.signals[ns.id].route.any(func(seg):return w.single_line_sections.get(seg.edge,"")==section)

## Rule plan_platform (27 Dec 2026): of the roads a plan can promise t at st, one of the platforms its
## call there is booked on, if one is among them.
func _booked_first(w,engine,t: Train,st: Dictionary,roads: Array) -> String:
	if engine.rules.get("plan_platform",false) and t.timetable!=null:
		for i in range(t.timetable.index+(1 if t.timetable.at_stop else 0),t.timetable.stops.size()):
			var stop: Dictionary=t.timetable.stops[i]
			if preload("res://sim/line_frames.gd").call_code(stop)!=st.code:continue
			for road: String in roads:
				if stop.has("platforms") and preload("res://sim/priority_dispatch.gd").real_platform(st,road,stop.platforms):return road
			break
	return roads[0]

## Rule plan_stalled (27 Dec 2026): the general end of a plan. When every train of it that has not
## arrived yet has stood waiting for STALLED_AFTER, none of them is on its way to let another go: the
## plan is withdrawn and the ordinary rules decide anew; nor is one made for three such trains.
## (Kulitturai: the vacater was promised Palliyadi's road 2 and booked on platform 1. The plan refused
## it the one, the booked platform the other, with the incoming train already behind it on the single
## line, where crossing_outsider_wait does not end a plan. Four trains stood for good.)
const STALLED_AFTER := 300.0
func _stalled(w,engine,p: Dictionary) -> bool:
	var left:=[]
	if not p.received:left.append(p.incoming)
	if not p.opponent_received:left.append(p.opponent)
	if not p.escaped:left.append(p.vacater)
	return _all_stood(w,engine,left)

func _all_stood(w,engine,ids: Array) -> bool:
	return ids.all(func(id):return w.trains[id].speed<.01 and w.time-float(engine._wait_since.get(id,w.time))>STALLED_AFTER)

func _participant(id: String) -> bool:
	# Perf (exact): with no plan no train takes part; any() of an empty list is
	# false without a call, but the test was a new lambda on every call.
	if plans.is_empty():return false
	return plans.any(func(p):return id in [p.incoming,p.opponent,p.vacater])

func controls_order(id: String) -> bool:
	# These three movements already have an interdependent departure order.
	# A separate priority overtake must not hold the promised platform vacater.
	return _participant(id)

static func _contained(t: Train,road: String) -> bool:
	return t.path.size()==1 and t.path[0].edge==road

## Roads a disruption keeps out of use (disruptions/control.gd fills it; empty without any):
## their owner is no train, so no plan counts on them.
const BLOCKED := "@blocked"
var blocked := {}

func owner(road: String) -> String:
	if not blocked.is_empty() and blocked.has(road):return BLOCKED
	for p in plans:
		if road==p.future_road:return p.incoming
		if road==p.opponent_road:return p.opponent
		if road==p.escape_road:return p.vacater
	return ""

func assigned(t: Train,station_code: String) -> String:
	for p in plans:
		if t.id==p.incoming and station_code==p.station and not p.received:return p.future_road
		if t.id==p.opponent and station_code==p.station and not p.opponent_received:return p.opponent_road
		if t.id==p.vacater and station_code==p.escape_station and not p.escaped:return p.escape_road
	return ""

func admission(t: Train,section: String) -> bool:
	for p in plans:
		if t.id==p.incoming and section==p.approach_section and not p.received:return true
		if t.id==p.opponent and section==p.escape_section and not p.opponent_received:return true
		if t.id==p.vacater and section==p.escape_section and not p.escaped:return true
	return false

func route_reason(t: Train,option: Dictionary) -> String:
	for entry in option.edges:
		var owner_id:=owner(entry.edge)
		if not owner_id.is_empty() and owner_id!=t.id:return "Platform "+entry.edge+" reserved for planned crossing service "+owner_id
	return ""

func advice(w,t: Train) -> String:
	for p in plans:
		if t.id==p.incoming and not p.received:
			return "Planned crossing at "+p.station+": enter "+p.future_road+" after "+w.trains[p.vacater].service_name+" ("+p.vacater+") clears; "+p.opponent+" will wait for your arrival"
	return ""

func section_reason(w,t: Train,option: Dictionary) -> String:
	# With no plan no section is reserved and no road has an owner (owner() is ""
	# for every road), so the answer is "" without the walk (perf, exact).
	if plans.is_empty():return ""
	for p in plans:
		for entry in option.edges:
			var section: String=w.single_line_sections.get(entry.edge,"")
			if section==p.approach_section:
				if t.id==p.incoming or (t.id==p.opponent and p.received):continue
				_refusal(w,p,t)
				return "Approach reserved for "+p.incoming+" to enter "+p.future_road
			if section==p.escape_section:
				if t.id==p.opponent or t.id==p.vacater or (t.id==p.incoming and p.received):continue
				_refusal(w,p,t)
				return "Escape section protected for "+p.vacater+" at "+p.station
	return route_reason(t,option)

## A plan refused train t a section (crossing_outsider_wait): first and last time.
func _refusal(w,p: Dictionary,t: Train) -> void:
	if not record_refusals or t.id.is_empty() or not w.trains.has(t.id):return
	if not p.has("refused"):p.refused={}
	var r: Array=p.refused.get(t.id,[])
	# A gap of more than 30 s starts the count again.
	if r.is_empty() or w.time-float(r[1])>30.0:p.refused[t.id]=[w.time,w.time]
	else:r[1]=w.time

## The trains of the plans that keep t from a road or a section: the others of its own plan, or
## those of every plan where it has none.
func partners(t: Train) -> Array:
	var own:=plans.filter(func(p):return t.id in [p.incoming,p.opponent,p.vacater])
	var names:={}
	for p in own if not own.is_empty() else plans:
		for id in [p.incoming,p.opponent,p.vacater]:
			if id!=t.id:names[id]=p.station
	return names.keys().map(func(id):return {train=id,kind="planned_crossing",resource=names[id]})

func hold(w,t: Train) -> String:
	for p in plans:
		if t.id==p.opponent and _contained(t,p.opponent_road) and not p.received:
			return "Expect a wait at "+p.station+" until "+w.trains[p.incoming].service_name+" ("+p.incoming+") enters "+p.future_road+" after "+p.vacater+" leaves"
		if t.id==p.vacater and _contained(t,p.future_road) and not p.opponent_received:
			if w.dispatcher().rules.get("crossing_late_opponent",false) and _opponent_late(w,p):continue
			return "Expect a wait at "+p.station+" until "+w.trains[p.opponent].service_name+" ("+p.opponent+") clears the escape approach"
	return ""
