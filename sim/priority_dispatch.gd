extends RefCounted
## Geographic dispatch decisions use actual progress, booked departure and priority.
## They only choose/withhold ordinary interlocked routes, never override protection.
const Precedence := preload("res://sim/precedence.gd")
const Frames := preload("res://sim/line_frames.gd")
const LOOKAHEAD_SECONDS := 240.0
const MAX_HOLD_ETA := 300.0
const STATION_WAIT_TARGET := 600.0
const STATION_WAIT_BUDGET := 1800.0
## Verify mode only: set while `conflict` is answered again by the script alone.
static var _script_only := false

static func ready_wait(w: RailWorld,t: Train,station_code: String) -> float:
	# One budget for the whole booked call, not one new timer per express.
	# release_time includes actual arrival, minimum dwell and passenger exchange;
	# destination lateness and waits at previous stations do not consume it.
	if t.timetable==null or not t.timetable.at_stop or t.service_complete:return 0.0
	if station(w,t.path[0].edge).get("code","")!=station_code:return 0.0
	return maxf(0,w.clock_seconds()-t.timetable.release_time())

static func chainage(w: RailWorld,t: Train) -> float:
	var e: Dictionary=w.graph.edges[t.path[0].edge]
	return lerpf(e.get("chainage_start",0),e.get("chainage_end",0),t.head_s/e.length)

static func station(w: RailWorld,edge: String) -> Dictionary:
	if not edge.get_slice("_P",1).is_valid_int():return {}
	# The first station with this code, from the index (perf; same answer).
	return Frames.by_code(w,edge.get_slice("_P",0))

## The station whose roads these routes end at: of the first that ends at one, for a starter from
## which others lead to a depot or out on the line (no home signal between: Nagercoil Jn to
## Nagercoil Town). The first route alone said "none", and the road there went by its length.
static func station_ahead(w: RailWorld,options: Array) -> Dictionary:
	for option in options:
		var st:=station(w,option.edges[-1].edge)
		if not st.is_empty():return st
	return {}

## w.stations.filter(func(s):return s.code==code)[0]: the first station with
## this code, from the index (perf; same answer, and the same error if none).
static func _coded(w: RailWorld,code: String) -> Dictionary:
	var st:=Frames.by_code(w,code)
	return st if not st.is_empty() else w.stations.filter(func(s):return s.code==code)[0]

static func eta(w: RailWorld,t: Train,s: float) -> float:
	return preload("res://sim/dispatch_prediction.gd").arrival_seconds(w,t,s)

static func departure_committed(w: RailWorld,t: Train) -> bool:
	# A valid starter route has already won the departure decision. Creating
	# an advisory overtake hold now can trap its intended overtaker behind that
	# same locked route, especially while the departing train sounds its horns.
	if t.timetable==null or not t.timetable.at_stop:return false
	var next:=w.next_signal(t)
	if next.is_empty():return false
	var sig: Dictionary=w.signals[next.id]
	return sig.edge==t.path[0].edge and sig.cleared and not sig.route.is_empty() and sig.owner in ["",t.id]

## Fast path (RailWorld.native_core): hands the track mirror what an arrival
## estimate needs for every active train, so that `conflict` can ask for all of
## them against one station in a single call. Only valid while no train moves:
## `update` builds it for its own pass and nothing else uses it. The table also
## lists each direction's trains not yet complete (conflict's lanes) and keeps
## the pass's dwell_left answers (_dwell_left_in).
static func arrival_table(w: RailWorld) -> Dictionary:
	const Prediction:=preload("res://sim/dispatch_prediction.gd")
	var trains: Array=w.active_trains()
	var frames: Array=w.scenery.get("frames",[])
	var frame:=Frames.packed(frames)
	var rows:=PackedFloat64Array();rows.resize(trains.size()*8)
	var offsets:=PackedInt32Array([0]);var places:=PackedFloat64Array();var adds:=PackedFloat64Array()
	var k:=0
	# Each direction's trains not yet complete, as [index, train] in this order, and
	# their dispatch priorities (see conflict).
	var up:=[];var down:=[];var index:=0
	var up_priority:=PackedInt32Array();var down_priority:=PackedInt32Array()
	# The clock, read once: nothing here moves it.
	var now: float=w.clock_seconds()
	for other: Train in trains:
		if not other.service_complete:
			var dir=other.path[0].dir
			if dir==1:
				up.append([index,other]);up_priority.append(other.dispatch_priority)
			elif dir==-1:
				down.append([index,other]);down_priority.append(other.dispatch_priority)
		index+=1
		# Perf (exact): on a road with both chainages (every road of a geographic
		# layout), Prediction.chainage and chainage() are the same lerp of the same
		# values: it is made once, here, as Prediction.chainage makes it.
		var road: Dictionary=w.graph.edges[other.path[0].edge]
		var at: float
		var along: float
		if road.has("chainage_start") and road.has("chainage_end"):
			at=lerpf(road.chainage_start,road.chainage_end,other.head_s/road.length);along=at
		else:
			at=Prediction.chainage(w,other);along=chainage(w,other)
		var limit:=Prediction.cruise(other)
		rows[k]=at;rows[k+1]=along;rows[k+2]=other.path[0].dir;rows[k+3]=other.length
		rows[k+4]=other.speed;rows[k+5]=limit;rows[k+6]=other.max_accel
		var tt=other.timetable
		if tt==null:rows[k+7]=-1.0
		else:
			rows[k+7]=maxf(0,tt.release_time()-now) if tt.at_stop else 0.0
			var calls:=Prediction.remaining_calls(w,other,at,frames,limit)
			places.append_array(calls.places);adds.append_array(calls.adds)
		offsets.append(places.size());k+=8
	w._core.set_arrivals(rows,offsets,places,adds,frame)
	return {count=trains.size(),up=up,down=down,up_priority=up_priority,down_priority=down_priority,dwell={}}

static func conflict(w: RailWorld,t: Train,st: Dictionary,table: Dictionary={}) -> Dictionary:
	if st.is_empty() or st.through_halt:return {}
	if departure_committed(w,t):return {}
	if w.dispatcher().future_clearances.controls_order(t.id):return {}
	var direction: int=t.path[0].dir
	var at:=chainage(w,t)
	var frames: Array=w.scenery.get("frames",[])
	# Walayar's Down roads stand on line B (LineFrames.station_s); elsewhere st.s.
	var st_s: float=Frames.station_s(st,at,frames,direction)
	var own_eta:=eta(w,t,st_s)
	var st_at: float=Frames.seen(frames,st_s,at)
	var best:={}
	var best_eta:=INF
	var best_leaves:=INF
	var waited:=ready_wait(w,t,st.code)
	# Fast path (RailWorld.native_core): this train's forecast plan is looked up
	# once for the whole pass instead of once per other train. Nothing in the
	# loop changes the railway, so the plan is the same each time; it is still
	# looked up at the moment the script path first would, or never.
	var predictive=w.dispatcher().predictive
	var fast: bool=RailWorld.native_core and predictive.enabled and not _script_only
	var planned:={};var planned_known:=false
	# Fast path: every other train's estimate to this station and its position
	# seen from here come from the mirror in one call (see arrival_table).
	var batch:=PackedFloat64Array()
	var count: int=table.get("count",0)
	if count>0 and not _script_only and count==w.active_trains().size():batch=w._core.arrivals(st_s,at)
	# Each category has its own budget for successive optional passes at
	# one station: passengers are sidelined far longer than a superfast.
	# Physical authority and an overtake already alongside stay protected.
	var budget:=Precedence.hold_budget(t.dispatch_priority)
	# Rule hold_bound (below): the same for every train let by but a Vande Bharat.
	var bound:=hold_bound(w,t,st)
	if bound<budget and t.path[0].edge in st.get("platform_tracks",[]):waited=maxf(waited,w.dispatcher().waited_seconds(w,t))
	# Perf (exact): a train whose turn below can only end in `continue`, whatever
	# its estimates, is passed over before they are made. Every test moved ahead of
	# the estimates is one the full check makes too, and none of them changes
	# anything. Crossings apply only where the onward approach is single line, so
	# no opposing train is a candidate anywhere else: once that is known (up front
	# when it is the station's own count of tracks, which cannot fail; otherwise
	# where the full check first asks), the other opposing trains are passed over.
	# A same-direction train is passed over only once looking at it can change
	# nothing: the forecast plan is already known (or there is none to look up).
	# Until then the full check runs, so the plan is still looked up for the same
	# train as before, or never.
	var single_known:=false;var single_beyond:=false
	var adjacent=st.get("adjacent_tracks")
	if adjacent is Dictionary and adjacent.get("R" if direction>0 else "L") is int:
		single_beyond=Frames.tracks_beyond(w,st,direction)==1;single_known=true
	var settled: bool=not predictive.enabled
	# Station searches that do not depend on the other train, made once (perf).
	var crossing_next:={};var crossing_known:=false
	var catch_next:={};var catch_slow:=INF;var catch_known:=false
	var lossy: bool=w.dispatcher().rules.get("overtake_loss",false)
	# Rule booked_passers (10 Dec 2026): the trains the timetable books to pass this one
	# here (`passers` at its call at st), and those it books to pass it at a later call.
	var booked_here:={};var booked_later:={}
	if w.dispatcher().rules.get("booked_passers",false) and t.timetable!=null:
		var tt=t.timetable
		for i in range(tt.index,tt.stops.size()):
			var named=tt.stops[i].get("passers")
			if named==null:continue
			var at_st: bool=Frames.call_code(tt.stops[i])==st.code
			for id in named:
				if at_st:booked_here[str(id)]=tt.planned_departure(i)
				else:booked_later[str(id)]=true
	# Perf (exact): where it is known up front that no opposing train is a candidate
	# (see above), and the table of this pass is in use, only this direction's
	# trains not yet complete are looked at, in the same order (arrival_table): every
	# other train's turn ends at the first two tests below, which change nothing.
	var trains: Array=w.active_trains()
	var lane: Array=[]
	var laned: bool=not batch.is_empty() and single_known and not single_beyond and table.has("up")
	var priorities:=PackedInt32Array()
	if laned:
		lane=table.up if direction==1 else (table.down if direction==-1 else [])
		priorities=table.up_priority if direction==1 else (table.down_priority if direction==-1 else PackedInt32Array())
	var end: int=lane.size() if laned else trains.size()
	# Perf (exact): in a lane, once `settled`, a train whose dispatch priority is
	# not above this one's ends its turn at the first tests below, and so does
	# every train once this one's budget is used up, so they are passed over by
	# their priorities alone. The train itself is one of them; `settled` never
	# turns back to false.
	var priority: int=t.dispatch_priority
	var n:=-1
	while true:
		n+=1
		if laned and settled:
			if waited>=budget:break
			while n<end and priorities[n]<=priority:n+=1
		if n>=end:break
		var i: int=lane[n][0] if laned else n
		var other: Train=trains[i]
		if other==t or other.service_complete:continue
		var opposing: bool=other.path[0].dir!=direction
		if opposing and single_known and not single_beyond:continue
		if not opposing and settled and (waited>=budget or other.dispatch_priority<=t.dispatch_priority):continue
		var other_at: float
		var other_eta: float
		if batch.is_empty():other_at=Frames.seen(frames,chainage(w,other),at)
		else:other_at=batch[count+i]
		if opposing:
			if (other_at-st_at)*direction<500:continue # already in/past this station
			# Honour the meet already chosen at the other end of a long section.
			# Otherwise both first arrivals can wait in different station loops.
			var existing: Dictionary=w.dispatch_holds.get(other.id,{})
			if existing.get("kind","")=="crossing" and existing.get("other","")==t.id:continue
			if existing.get("station","")==st.code:continue
		elif settled and (at-other_at)*direction<0:continue
		if batch.is_empty():other_eta=eta(w,other,st_s)
		else:
			other_eta=batch[i]
			if RailWorld.verify_native and (other_at!=Frames.seen(frames,chainage(w,other),at) or other_eta!=eta(w,other,st_s)):
				RailWorld.native_mismatches+=1
				push_error("Fast path differs from the script: arrival table for %s seen by %s" % [other.id,t.id])
		if other_eta>best_eta:continue
		if opposing:
			if not crossing_known:
				crossing_next=_crossing_station(w,st,direction);crossing_known=true
			if other_eta>own_eta+_crossing_window_to(crossing_next,t,other,st):continue
			if own_eta>other_eta+10.0:continue # the first arrival takes the loop
			# Crossing applies only where the onward approach is single line.
			if not single_known:
				single_beyond=Frames.tracks_beyond(w,st,direction)==1;single_known=true
			if not single_beyond:continue
		var window:=LOOKAHEAD_SECONDS
		var over:=false
		if not opposing:
			var forecast: int=-1
			if fast:
				if not planned_known:
					planned=predictive.plan(w,t);planned_known=true;settled=true
				forecast=predictive.choice_from(planned,other,st)
				if RailWorld.verify_native and forecast!=predictive.choice(w,t,other,st):
					RailWorld.native_mismatches+=1
					push_error("Fast path differs from the script: forecast choice for %s against %s" % [t.id,other.id])
			elif predictive.enabled:forecast=predictive.choice(w,t,other,st)
			# Booked to pass it further on: not held for it here. Booked to pass it here:
			# held for it (below), while it is no more than BOOKED_PATIENCE away.
			# The booking stands while the passer is due, and the clock is, within
			# BOOKED_PATIENCE of this train's booked departure there; after that it has
			# lapsed and the forecast decides as for any other train (R3 trial: locals
			# stood 40 to 56 min for a Vande Bharat always "a few minutes away").
			var here: bool=booked_here.has(other.id)
			# Rule booked_not_elsewhere (off since trial P1, 11 Dec 2026: a late local let
			# go because its passer was booked to pass it further on was caught on the
			# way, and the Vande Bharats ran 17 min a train behind slower trains).
			# Rule vb_first (11 Dec 2026, the user: "get VBs running on time even if locals
			# and mails get more delays ... VBs not more than 10 mins"). For a Vande Bharat
			# behind a slower class the stand is not weighed against its worth, capped, or
			# left to a later booked station: the slower train is held wherever the Vande
			# Bharat would catch it before the next passing place, within its class's
			# budget. On the long-haul trial day Vande Bharats lost 12 min a train running
			# behind superfasts, mails and locals let out ahead of them (Kollam to
			# Thiruvananthapuram: every southbound one, 10 to 14 min).
			var vbf: bool=other.dispatch_priority>=90 and t.dispatch_priority<90 and w.dispatcher().rules.get("vb_first",false)
			# Rule vb_near (13 Dec 2026): a Vande Bharat more than VB_HOLD_AHEAD away is judged
			# as any other train (a Guruvayur local stood 40 min at Thrissur and a mail 42 at
			# Piravom Road for one that far off).
			if vbf and other_eta-own_eta>VB_HOLD_AHEAD and w.dispatcher().rules.get("vb_near",false):vbf=false
			if not here and not vbf and booked_later.has(other.id) and w.dispatcher().rules.get("booked_not_elsewhere",true):continue
			if here:
				var until: float=float(booked_here[other.id])+BOOKED_PATIENCE
				var due: float=other_eta+(_dwell_left_in(w,other,st,table) if w.dispatcher().rules.get("overtake_departs",false) else 0.0)
				if due>until or w.clock_seconds()>until:here=false
				else:forecast=1
			# Rule vb_not_behind (23 Dec 2026): the forecast's "follow" (an overtake gains the
			# railway nothing) does not overrule vb_first where the Vande Bharat would lose more
			# than VB_FOLLOW_LOSS behind this train before the next passing place. L022 was let
			# out of Paravur 6.5 min ahead of V009, which then crawled behind it into Kollam (18 to
			# 45 min late on the enlarged railway). A plan to pass further on still stands.
			if forecast==0 and vbf and waited<budget and (at-other_at)*direction>0 and w.dispatcher().rules.get("vb_not_behind",false) and predictive.plan(w,t).get("action","pass")=="follow":
				if not catch_known:
					catch_next=passing_place(w,t,st,direction) if lossy else next_loop(w,st,direction);catch_known=true
					if not catch_next.is_empty():catch_slow=_slow_to(w,t,catch_next) if lossy else eta(w,t,catch_next.s)
				if _loss_at(w,t,other,catch_next,catch_slow)>VB_FOLLOW_LOSS:
					over=true;forecast=-1
			if forecast==0:continue
			if waited>=(budget if other.dispatch_priority>=90 else bound):continue
			if (other.dispatch_priority<=t.dispatch_priority and not here) or (at-other_at)*direction<0:continue
			# Rule overtake_departs (Job C, 1 Dec 2026): a held train waits until the
			# overtaker LEAVES, so an overtaker with a booked stop here is judged by
			# its departure, not its arrival (Thiruvananthapuram North: L042 held 13
			# minutes on the main for M062, parked beside it for a 13-minute call).
			var other_leaves: float=other_eta
			if w.dispatcher().rules.get("overtake_departs",false):other_leaves+=_dwell_left_in(w,other,st,table)
			if waited+maxf(0,other_leaves-own_eta)>(budget if other.dispatch_priority>=90 else bound):continue
			# Sideline here when the faster train would otherwise catch this one
			# before it can reach the next passing loop, not only when it is close.
			# Rule overtake_worth (9 Dec 2026): the stand is weighed against what it is
			# worth to the follower where the forecast names this station too, on double
			# line with a passing place ahead (_worth_judged).
			var judged: bool=forecast<0
			if forecast>0 and not here and not vbf and lossy and w.dispatcher().rules.get("overtake_worth",false):
				if not single_known:
					single_beyond=Frames.tracks_beyond(w,st,direction)==1;single_known=true
				judged=not single_beyond
			if judged:
				if not catch_known:
					catch_next=passing_place(w,t,st,direction) if lossy else next_loop(w,st,direction);catch_known=true
					if not catch_next.is_empty():catch_slow=_slow_to(w,t,catch_next) if lossy else eta(w,t,catch_next.s)
				# The forecast's choice stands where there is no place ahead to pass at.
				if forecast>0 and (catch_next.is_empty() or is_inf(catch_slow)):judged=false
				elif lossy and not vbf:
					# Rule overtake_loss: held no longer than the stand is worth to the follower.
					var loss:=_loss_at(w,t,other,catch_next,catch_slow)
					if w.dispatcher().rules.get("overtake_worth",false):loss=maxf(0.0,loss-_pass_cost(w,t,other,st))
					if loss>0.0:window=clampf(loss*_weight(t,other),LOOKAHEAD_SECONDS,budget)
				elif _catches_at(w,t,other,catch_next,catch_slow):window=budget
			# Rule hold_limits (10 Dec 2026), on double line: no stand for an overtaker due
			# more than HOLD_WINDOW_CAP away, whatever its weight makes the stand worth (a
			# local stood 20 min at its Kollam start for a Vande Bharat 34 min late); and a
			# train that has stood HOLD_CHAIN_AFTER at the station already is held again only
			# for one within LOOKAHEAD_SECONDS (28 min at Varkala for three mails in a row).
			if judged and lossy and not vbf and w.dispatcher().rules.get("hold_limits",false):
				if not single_known:
					single_beyond=Frames.tracks_beyond(w,st,direction)==1;single_known=true
				if not single_beyond:
					window=minf(window,HOLD_WINDOW_CAP)
					if waited>=HOLD_CHAIN_AFTER:window=minf(window,LOOKAHEAD_SECONDS)
			if judged and other_leaves>own_eta+window:continue
			if forecast<0 and other.max_speed<=t.max_speed and not (t.timetable!=null and t.timetable.at_stop):continue
		# Several lines only: no overtake by a train that leaves by another way (below).
		if not opposing and _ways_part(w,t,other,st):continue
		if not opposing and preload("res://sim/side_line.gd").other_pair(w,t,other,st):continue
		# Rule ends_here (24 Dec 2026): nor, where t leaves over a single line, by one that ends
		# its run here: it goes no further, and t loses its turn on the line for it.
		if not opposing and _ends_here(w,t,other,st):continue
		# Nor by one, nor a crossing with one, whose way does not lead here at all.
		if not _comes(w,other,st):continue
		best={other=other.id,station=st.code,chainage=st.s,kind="crossing" if opposing else "overtake",direction=direction,created=w.time,window=window}
		if not opposing and over:best.over_follow=true
		best_eta=other_eta
		best_leaves=other_eta+(_dwell_left_in(w,other,st,table) if not opposing else 0.0)
	# No overtake where the held train's refuge is the other line's road while
	# that line's trains are due (_refuge_wanted).
	if best.get("kind","")=="overtake" and _refuge_wanted(w,t,st,st_s,best_leaves):best={}
	if RailWorld.verify_native and not _script_only and (fast or not batch.is_empty()):
		_script_only=true
		var scripted:=conflict(w,t,st)
		_script_only=false
		if scripted!=best:
			RailWorld.native_mismatches+=1
			push_error("Fast path differs from the script: conflict for %s at %s" % [t.id,st.code])
	return best

## Rule refuge_road (7 Dec 2026): at a double-line station where a train held for
## an overtake has no free loop to stand in, on either side (none with a platform
## where it calls), it would stand on the other line's main.
## That road is the other line's way through the station: a train of that line due
## before the overtaker has gone finds it taken. Murukkampuzha, two platform roads
## (and a faceless loop on the Up side): northbound locals overtaken there stood
## on road 1, the southbound main, and the evening's southbound stream queued
## outside block by block (the retiming pass's day2: L027 27.6 min, then M101,
## S031, L157...). So the overtake is not held there while a train of the other
## line is due at the station before the overtaker leaves it (with OPPOSING_MARGIN);
## the held train goes on and the overtake falls to the next station with a loop.
const OPPOSING_MARGIN := 120.0
static func _refuge_wanted(w: RailWorld,t: Train,st: Dictionary,st_s: float,leaves: float) -> bool:
	if not w.dispatcher().rules.get("refuge_road",true):return false
	if _single_both(w,st) or t.timetable==null or t.path.is_empty():return false
	var direction: int=t.path[0].dir
	var own_lane: String="D" if direction==1 else "U"
	var other_lane: String="U" if direction==1 else "D"
	var calls: bool=false
	for i in range(t.timetable.index,t.timetable.stops.size()):
		var code: String=Frames.call_code(t.timetable.stops[i])
		if code==st.code:calls=true;break
		if i>t.timetable.index+1:break
	const Berth:=preload("res://sim/berth_clearance.gd")
	var occ:=w.occupancy()
	# Each side's main: its lowest-numbered road (kerala_overtakes._main_road).
	var mains:={}
	var low:={}
	for r: String in st.platform_tracks:
		var x: Dictionary=st.platform_details.get(r,{})
		var lane: String=str(x.get("lane",""))
		if int(x.get("road",99))<int(low.get(lane,99)):low[lane]=int(x.get("road",99));mains[lane]=r
	var other_side:=false
	for r: String in st.platform_tracks:
		var x: Dictionary=st.platform_details.get(r,{})
		if not w.graph.allows(r,direction):continue
		if calls and float(x.get("platform_width",0.0))<=0.0:continue
		if Berth.capacity(w,r,calls)<t.length:continue
		var lane: String=str(x.get("lane",""))
		# Only the other line's main is the other line's way through: a loop on
		# either side is a refuge (Angamaly: a southbound local on the Up loop, road 3).
		var through: bool=lane==other_lane and r==str(mains.get(other_lane,""))
		# Where it stands now counts as its refuge (a train already at the station).
		if t.path[0].edge==r:
			if through:other_side=true;continue
			return false
		if occ.has(r) and occ[r]!=t.id:continue
		if r==str(mains.get(own_lane,"")):continue
		if through:other_side=true
		elif lane in [own_lane,other_lane]:return false # a loop
	if not other_side:return false
	# A train of the other line due here before the overtaker has left.
	var own_eta:=eta(w,t,st_s)
	var until: float=maxf(leaves,own_eta)+OPPOSING_MARGIN
	var at:=chainage(w,t)
	var frames: Array=w.scenery.get("frames",[])
	for o: Train in w.active_trains():
		if o==t or o.service_complete or o.path.is_empty() or o.path[0].dir!=-direction:continue
		var o_at: float=Frames.seen(frames,chainage(w,o),at)
		if (Frames.seen(frames,st_s,at)-o_at)*(-direction)<-500.0:continue # past the station
		var o_eta:=eta(w,o,st_s)
		if is_finite(o_eta) and o_eta<until and _comes(w,o,st):return true
	return false

## Several lines only: o's own booked way leads to or through st (sim/booked_way.gd). A
## place on the station's axis and the direction are not enough: every line has them.
static func _comes(w: RailWorld,o: Train,st: Dictionary) -> bool:
	var frames: Array=w.scenery.get("frames",[])
	if frames.is_empty() or not frames[0].has("net"):return true
	return w.dispatcher()._planner.booked_way.comes_to(w,o,st.code)

## Two trains the same way at st that leave it by different ways: one over a
## single line that begins there, the other not, or by another one (several
## lines only). The faster cannot pass the slower beyond the station, so the
## slower is not held there for it: at Ernakulam Jn a MEMU for Kottayam (over
## the D cabin leg) stood 25 minutes for a Vande Bharat for Thrissur that was
## itself standing on the coast line, both "northbound" out of the station (the
## new day's delayed trial, L189 and V004, 6 Dec 2026).
static func _ways_part(w: RailWorld,t: Train,other: Train,st: Dictionary) -> bool:
	var frames: Array=w.scenery.get("frames",[])
	if frames.is_empty() or not frames[0].has("net"):return false
	var planner=w.dispatcher()._planner
	if planner._adjacent_sections(w,st).is_empty():return false
	var ways: Array=[planner.onward_section(w,t,st),planner.onward_section(w,other,st)]
	if ways[0]==ways[1]:return false
	# Not over the coast's own single lines, which keep their rules: there every train
	# the same way goes on over the same line (and with this rule a local left
	# Mararikulam ahead of the Vande Bharat it stood beside, which then waited 45
	# minutes for a road at Kalavur: the delayed trial stopped). Judged by the lines,
	# not the station: Ernakulam Jn is a coast station (its south line is the coast's)
	# and its D cabin leg, the case this rule was made for, is not.
	for way: String in ways:
		if not way.is_empty() and planner.old_coast_section(w,way):return false
	return true

## Rule ends_here: `other`'s last call is at st, and t goes on from st over a single line. With rule
## ends_anywhere (28 Dec 2026) over any line: it goes no further, so it never catches t beyond st, and
## t standing there only keeps a road it could come in on (39 min in seven such holds on the fourth
## edition's calm day, at Kollam, Kozhikode, Kottayam and Madurai).
static func _ends_here(w: RailWorld,t: Train,other: Train,st: Dictionary) -> bool:
	if not w.dispatcher().rules.get("ends_here",false) or other.timetable==null or other.timetable.stops.is_empty():return false
	if Frames.call_code(other.timetable.stops[-1])!=st.code:return false
	return w.dispatcher().rules.get("ends_anywhere",false) or not w.dispatcher()._planner.onward_section(w,t,st).is_empty()

## Seconds a train will still stand at st for a booked call there: what is left
## of the call it is making now, or the booked dwell of a call still ahead.
static func dwell_left(w: RailWorld,t: Train,st: Dictionary) -> float:
	var tt=t.timetable
	if tt==null or t.service_complete:return 0.0
	if tt.at_stop and station(w,t.path[0].edge).get("code","")==st.code:return maxf(0.0,tt.release_time()-w.clock_seconds())
	var code: String=st.code
	if code.contains("_P"):
		for i in range(tt.index+(1 if tt.at_stop else 0),tt.stops.size()):
			if Frames.call_code(tt.stops[i])==st.code:return float(tt.stops[i].dwell_minutes)*60.0
		return 0.0
	# Perf (exact): for a code without "_P", a block's text before its first "_P"
	# (all of it when it has none) is the code exactly when the block is the code
	# or starts with the code and "_P" (the first "_P" cannot begin earlier: the
	# code has none, and the character after it is "_"); no slice is made.
	var prefix: String=code+"_P"
	var stops: Array=tt.stops
	for i in range(tt.index+(1 if tt.at_stop else 0),stops.size()):
		var block: String=str(stops[i].block)
		if (block==code or block.begins_with(prefix)) and not stops[i].has("boundary"):return float(stops[i].dwell_minutes)*60.0
	return 0.0

## dwell_left, kept for the length of one scan in its table (perf, exact: scan
## changes no timetable, train or clock, only holds, which it does not read).
static func _dwell_left_in(w: RailWorld,t: Train,st: Dictionary,table: Dictionary) -> float:
	var memo=table.get("dwell")
	if memo==null:return dwell_left(w,t,st)
	var by_train=memo.get(st.code)
	if by_train==null:
		by_train={}
		memo[st.code]=by_train
	var kept=by_train.get(t)
	if kept==null:
		kept=dwell_left(w,t,st)
		by_train[t]=kept
	return kept

## Rule stopper_loop (Job C, 1 Dec 2026): a higher-category train that does not
## call at st is due through it before t, stopping there, would leave. Then t's
## call goes on a platform loop and the main is kept for the through train.
static func through_due(w: RailWorld,t: Train,st: Dictionary,stop: Dictionary) -> bool:
	if not w.dispatcher().rules.get("stopper_loop",false):return false
	var direction: int=t.path[0].dir
	var at:=chainage(w,t)
	var frames: Array=w.scenery.get("frames",[])
	var leaves:=eta(w,t,st.s)+float(stop.get("dwell_minutes",0.0))*60.0+120.0
	for other: Train in w.active_trains():
		if other==t or other.service_complete or other.path[0].dir!=direction:continue
		if not Precedence.outranks(other.dispatch_priority,t.dispatch_priority):continue
		if (at-Frames.seen(frames,chainage(w,other),at))*direction<=0:continue # not behind
		# Perf (exact): the arrival test before the two walks over the other train's
		# calls (string work for every call left), not after them. The answer is
		# whether ANY train passes all four tests, and none of them changes anything
		# (an estimate only keeps its train's table of calls, Train.eta_calls, the
		# one a later estimate would make), so their order cannot change it.
		if not (eta(w,other,st.s)<leaves):continue
		if dwell_left(w,other,st)>0.0:continue # it calls here too
		var tt=other.timetable
		if tt!=null and range(tt.index,tt.stops.size()).any(func(i):return Frames.call_code(tt.stops[i])==st.code):continue
		if not _comes(w,other,st):continue
		return true
	return false

static func next_loop(w: RailWorld,st: Dictionary,direction: int) -> Dictionary:
	# The next station beyond st where a same-direction train can be sidelined.
	var next: Dictionary=Frames.neighbour(w,st,direction)
	while not next.is_empty():
		if not next.get("through_halt",false) and (next.platform_tracks.size()>=3 or _single_both(w,next)):return next
		next=Frames.neighbour(w,next,direction)
	return {}

## Rule overtake_loss (8 Dec 2026). The next place beyond st where a train of
## this direction could be passed: the next loop (next_loop), or before it a call
## of t's own with a booked stand of at least PASS_STAND at a station with a second
## road this direction can run through. The timetable books its overtakes at such
## stands (the planner's passing places include the other line's road where the
## station's crossovers let both directions use both roads): on the physics day
## L140 was booked 12 min at Ollur, two roads, for two expresses to pass, and was
## held 35 min at Chalakudi instead, for those two and a third, because the next
## loop seen from Chalakudi was Thrissur (the trials of 7 Dec 2026).
const PASS_STAND := 180.0
static func passing_place(w: RailWorld,t: Train,st: Dictionary,direction: int) -> Dictionary:
	var loop:=next_loop(w,st,direction)
	var tt=t.timetable
	if tt==null:return loop
	var frames: Array=w.scenery.get("frames",[])
	var at:=chainage(w,t)
	var st_at: float=Frames.seen(frames,st.s,at)
	var limit: float=INF if loop.is_empty() else (Frames.seen(frames,loop.s,at)-st_at)*direction
	for i in range(tt.index+(1 if tt.at_stop else 0),tt.stops.size()-1):
		var stop: Dictionary=tt.stops[i]
		if float(stop.dwell_minutes)*60.0<PASS_STAND:continue
		var there:=station(w,stop.block)
		if there.is_empty() or there.code==st.code:continue
		var ahead: float=(Frames.seen(frames,there.s,at)-st_at)*direction
		if ahead<=0.0:continue
		if ahead>=limit:break
		var through:=0
		for r: String in there.platform_tracks:
			if not there.platform_details[r].get("storage",false) and w.graph.allows(r,direction):through+=1
		if through>=2:return there
	return loop

## Seconds until t reaches `place`: the estimate, or its booking from its departure
## here when that is longer (the runs are booked from the trains' own physics).
static func _slow_to(w: RailWorld,t: Train,place: Dictionary) -> float:
	var seconds:=eta(w,t,place.s)
	var tt=t.timetable
	if tt==null or not tt.at_stop or is_inf(seconds):return seconds
	for i in range(tt.index+1,tt.stops.size()):
		if station(w,tt.stops[i].block).get("code","")==place.code:
			var booked: float=tt.planned_arrival(i)-tt.planned_departure(tt.index)
			return maxf(seconds,maxf(0.0,tt.release_time()-w.clock_seconds())+booked)
	return seconds

## What `other` would lose behind t before `place` if t went on now: 0 when t is
## clear into it first (the clearance of _catches_at).
static func _loss_at(w: RailWorld,t: Train,other: Train,place: Dictionary,slow_there: float) -> float:
	if place.is_empty() or is_inf(slow_there):return 0.0
	var fast_there:=eta(w,other,place.s)
	if is_inf(fast_there):return 0.0
	var clearance: float=t.length/maxf(5.0,t.max_speed*.5)+60.0
	return maxf(0.0,slow_there+clearance-fast_there)

## Rule overtake_worth (9 December 2026). Two faults of the hold for an overtake, from
## L156 (the 21:28 Thiruvananthapuram Central-Kollam local) held 20 min at Murukkampuzha
## on the shipped day and, on the K1-held days of the 479-service day, 23 min there, 15
## at Kadakavur and 44 at Varkala for three mails in a row (92 min late into Kollam):
## - where the forecast named the station, the stand was taken whatever it was worth:
##   the superfast 7 min behind would have lost 23 s had the local run on to Kadakavur's
##   loop; the mail it stood 18 min for at Varkala would have lost nothing. Now such a
##   stand is weighed as any other (overtake_loss), on double line with a passing place
##   ahead; on single line, or with none ahead, the forecast's choice stands as before.
## - the stand was counted at its full worth to the follower even where the held train
##   stands on the follower's fastest road through the station, so that it passes by a
##   slower one (Murukkampuzha: the local on the Up main, its only platform road, the
##   superfast round it by the 35 km/h loop or over the crossovers). What the follower
##   loses by that (_pass_cost) is taken off what it gains.
## Seconds `other` loses running through st by its fastest road other than the one t
## stands on (or is booked to): 0 where that road is as fast.
const CROSSOVER_SPEED := 8.3
const HOLD_WINDOW_CAP := 600.0
const BOOKED_PATIENCE := 300.0
const VB_HOLD_AHEAD := 900.0
const HOLD_CHAIN_AFTER := 600.0
const VB_FOLLOW_LOSS := 120.0
## Rule hold_bound (24 Dec 2026, taken up again on the 26th for the whole-map day): all the
## trains a train lets by at one station together cost it no longer than it may stand there at
## all, whatever its class: HOLD_MAJOR at a station of MAJOR_ROADS or more, HOLD_MINOR at a smaller
## one. A class's own budget (precedence.gd, 40 min for a mail, an hour for a local) counted the
## holds alone, and the wait for a single line came on top: M060 stood 41 min at Thiruvananthapuram,
## 20 for two trains to pass and then, the line taken against it, 21 more. So no more than
## HOLD_BEFORE_LINE of it where the train goes on over a single line, for which it has yet to
## wait. A Vande Bharat is let by within the class's budget as before. It only ends the giving
## way, never a crossing: the train then asks for its route as any other, and every check of the
## way ahead holds.
const HOLD_MAJOR := 1800.0
const HOLD_MINOR := 1200.0
const MAJOR_ROADS := 5
const HOLD_BEFORE_LINE := .5
static func hold_bound(w: RailWorld,t: Train,st: Dictionary) -> float:
	var budget:=Precedence.hold_budget(t.dispatch_priority)
	if not w.dispatcher().rules.get("hold_bound",false) or st.is_empty():return budget
	var most:=HOLD_MAJOR if st.get("platform_tracks",[]).size()>=MAJOR_ROADS else HOLD_MINOR
	return minf(budget,most if w.dispatcher()._planner.onward_section(w,t,st).is_empty() else most*HOLD_BEFORE_LINE)
static func _pass_cost(w: RailWorld,t: Train,other: Train,st: Dictionary) -> float:
	if t.timetable==null or other.path.is_empty():return 0.0
	var mine:=""
	if t.timetable.at_stop and station(w,t.path[0].edge).get("code","")==st.code:mine=t.path[0].edge
	else:
		var stop: Dictionary=t.timetable.stop_ahead()
		if station(w,str(stop.get("block",""))).get("code","")==st.code:mine=str(stop.block)
	if mine.is_empty() or not w.graph.edges.has(mine):return 0.0
	var direction: int=other.path[0].dir
	var own_lane: String="D" if direction==1 else "U"
	var both: bool=_single_both(w,st)
	var best:=0.0
	for r: String in st.platform_tracks:
		if r==mine or not w.graph.allows(r,direction):continue
		var x: Dictionary=st.platform_details.get(r,{})
		if x.get("storage",false):continue
		var limit:=float(w.graph.edges[r].speed_limit)
		# A road of the other line's side is reached over the crossovers.
		if not both and str(x.get("lane",own_lane))!=own_lane:limit=minf(limit,CROSSOVER_SPEED)
		best=maxf(best,limit)
	if best<=0.0:return 0.0
	var fast:=minf(float(w.graph.edges[mine].speed_limit),other.max_speed)
	var slow:=minf(best,other.max_speed)
	if slow>=fast or slow<=0.0:return 0.0
	return float(w.graph.edges[mine].length)*(1.0/slow-1.0/fast)

## The priority weight of the forecast comparison (dispatch_order_comparison.gd).
static func _weight(t: Train,other: Train) -> float:
	return (10.0+other.dispatch_priority)/(10.0+t.dispatch_priority)

static func _catches_before_next_loop(w: RailWorld,t: Train,other: Train,st: Dictionary) -> bool:
	var next:=next_loop(w,st,t.path[0].dir)
	if next.is_empty():return false
	return _catches_at(w,t,other,next,eta(w,t,next.s))

## _catches_before_next_loop with the next loop and t's estimate to it already
## found (conflict finds them once for all the other trains).
static func _catches_at(w: RailWorld,t: Train,other: Train,next: Dictionary,slow_there: float) -> bool:
	if next.is_empty():return false
	var fast_there:=eta(w,other,next.s)
	if is_inf(slow_there) or is_inf(fast_there):return false
	# Time for the whole slow train to draw clear of the main into that loop.
	var clearance: float=t.length/maxf(5.0,t.max_speed*.5)+60.0
	return fast_there<slow_there+clearance

static func _crossing_window(w: RailWorld,t: Train,other: Train,st: Dictionary) -> float:
	return _crossing_window_to(_crossing_station(w,st,t.path[0].dir),t,other,st)

## The next station beyond st in this direction that is not a through halt, or {}.
static func _crossing_station(w: RailWorld,st: Dictionary,direction: int) -> Dictionary:
	var next: Dictionary=Frames.neighbour(w,st,direction)
	while not next.is_empty():
		if not next.get("through_halt",false):return next
		next=Frames.neighbour(w,next,direction)
	return {}

static func _crossing_window_to(next: Dictionary,t: Train,other: Train,st: Dictionary) -> float:
	# A single-line meet must be considered across the entire next section, not
	# just a four-minute radius. Otherwise the first arrival takes the main and
	# is trapped there when its opposing train has a long approach through halts.
	if next.is_empty():return LOOKAHEAD_SECONDS
	return maxf(LOOKAHEAD_SECONDS,absf(next.s-st.s)/minf(t.max_speed,other.max_speed)+120)

static func update(w: RailWorld) -> void:
	maintain(w)
	scan(w)

## The first half of update: existing holds kept, released or retired.
static func maintain(w: RailWorld) -> void:
	if not w.scenery.get("geographic",false):return
	for id in w.dispatch_holds.keys():
		if w.dispatcher().future_clearances.controls_order(id):
			w.dispatch_holds.erase(id)
			continue
		var hold: Dictionary=w.dispatch_holds[id]
		var t: Train=w.trains[id]
		var other: Train=w.trains[hold.other]
		# The held train's forecast plan, looked up once for both questions below
		# (perf, exact: nothing between them changes what the check reads, and a
		# second check could not refresh the gate's claims, see _no_road).
		var planned:={}
		if w.dispatcher().predictive.enabled:planned=w.dispatcher().predictive.plan(w,t)
		if w.dispatcher().predictive.enabled and not hold.get("over_follow",false) and w.dispatcher().predictive.can_defer_plan(w,hold,planned):
			w.dispatch_holds.erase(id)
			continue
		if hold.kind=="overtake" and departure_committed(w,t):
			w.dispatch_holds.erase(id)
			continue
		if hold.kind=="overtake":
			# An arrival commits the departure order, including the short interval
			# after its head leaves the station but before its whole train clears.
			hold.created=hold.get("created",w.time)
			hold.arrived=hold.get("arrived",false) or station(w,other.path[0].edge).get("code","")==hold.station
		var passed: bool=(chainage(w,other)-Frames.seen(w.scenery.get("frames",[]),hold.chainage,chainage(w,other)))*other.path[0].dir>other.length+500
		var withdrawn: bool=eta(w,other,hold.chainage)>maxf(MAX_HOLD_ETA,hold.get("window",0.0)+60.0)
		if hold.kind=="overtake" and w.dispatcher().predictive.enabled and w.dispatcher().predictive.maintains_plan(planned,hold):withdrawn=false
		# Rule overtake_departs: an overtaker standing here on a long booked call
		# does not keep the held train waiting, unless it would leave in time to
		# catch it before the next loop.
		if hold.kind=="overtake" and w.dispatcher().rules.get("overtake_departs",false) and t.timetable!=null and t.timetable.at_stop:
			var hold_st: Dictionary=station(w,t.path[0].edge)
			if hold_st.get("code","")==hold.station and dwell_left(w,other,hold_st)>LOOKAHEAD_SECONDS and not _catches_before_next_loop(w,t,other,hold_st):withdrawn=true
		# No hold for an overtake the overtaker cannot arrive for (Cherthala, 1 Dec
		# 2026): while it is still on its way, it must have a road to be received on
		# at this station. Holds were already refused on this ground when made; one
		# made while a road was free was kept after the station filled.
		if hold.kind=="overtake" and not hold.get("arrived",false) and w.dispatcher().rules.get("overtake_road",true):
			var held_at: Dictionary=station(w,t.path[0].edge)
			if held_at.get("code","")==hold.station and not overtaker_has_road(w,other,held_at,t.path[0].edge):withdrawn=true
		if withdrawn and hold.kind=="crossing":
			var st: Dictionary=_coded(w,hold.station)
			withdrawn=conflict(w,t,st).get("other","")!=other.id
		if hold.kind=="crossing":
			var st: Dictionary=_coded(w,hold.station)
			if station(w,t.path[0].edge).get("code","")==st.code and not _passing_road_available(w,other,st,t.path[0].edge):withdrawn=true
		if passed or other.service_complete or withdrawn:
			if passed:
				w.dispatch_history.append({train=id,other=other.id,station=hold.station,kind=hold.kind,time=w.clock_seconds()})
				if w.dispatch_history.size()>128:w.dispatch_history.pop_front()
			w.dispatch_holds.erase(id)

## The second half of update: new overtake holds for services standing at a
## station. The dispatcher's spread cycle runs it in a slice of its own, after the
## first half (the dispatcher step at the 99th percentile, 2 Dec 2026).
static func scan(w: RailWorld) -> void:
	if not w.scenery.get("geographic",false):return
	# A newly approaching express can also overtake a service already dwelling.
	var table:={}
	for t: Train in w.active_trains():
		if t.service_complete or w.dispatch_holds.has(t.id) or t.timetable==null or not t.timetable.at_stop:continue
		if preload("res://sim/depot_starts.gd").standing_start(w,t):continue
		var st:=station(w,t.path[0].edge)
		# No train moves during this pass, so one table serves every station.
		if table.is_empty() and w.native_live() and not st.is_empty() and not st.through_halt:table=arrival_table(w)
		var decision:=conflict(w,t,st,table)
		if decision.is_empty() or decision.kind!="overtake":continue
		if st.platform_tracks.size()<3 and not _single_both(w,st):continue
		# A free opposite-line road is not necessarily reachable from this approach.
		if _passing_road_available(w,w.trains[decision.other],st,t.path[0].edge) or _vb_here(w,t,w.trains[decision.other],st):
			w.dispatch_holds[t.id]=decision

## Rule vb_beside (23 Dec 2026): the overtaker is a Vande Bharat that stands at the station
## already, on its own road. _passing_road_available looks for a road it could still be
## received on, finds none, and the slower train beside it was let out first (S034 left
## Kollam 23 s before V008 was ready, both at their calls: 5 min lost, and V008 behind it
## from there). Not for one the dispatcher is itself holding. Vande Bharats only: for every
## faster train, a local at Thrissur let four mails and a Vande Bharat go by, 33 min.
static func _vb_here(w: RailWorld,t: Train,other: Train,st: Dictionary) -> bool:
	if not w.dispatcher().rules.get("vb_beside",false) or other.dispatch_priority<90 or t.dispatch_priority>=90:return false
	var road: String=other.path[0].edge
	return road!=t.path[0].edge and road in st.platform_tracks and str(w.dispatcher().states.get(other.id,{}).get("status",""))!="held"

## A road at `st` the overtaking train `other` could be received on while the
## held train stands on `held_edge`: not occupied, not promised to another
## train, and not locked in a route that is for another train.
static func overtaker_has_road(w: RailWorld,other: Train,st: Dictionary,held_edge: String) -> bool:
	var occ:=w.occupancy()
	var direction: int=other.path[0].dir
	var future=w.dispatcher().future_clearances
	var own_lane: String="D" if direction==1 else "U"
	var both: bool=_single_both(w,st)
	var locked:={}
	var approached:={}
	var last:=""
	for ahead: Dictionary in w.dispatcher()._planner.approach_signals(w,other):approached[ahead.id]=true;last=ahead.id
	# Rule road_given_ahead (23 Dec 2026): a road cleared for it further ahead than its next
	# controlled signal is its own too. The entrance to the station set for a run through the
	# one before (DispatchEngine._prepare_run_through) carries no owner, and was taken for
	# another train's: the hold was dropped at the moment its overtaker got the road to pass.
	if w.dispatcher().rules.get("road_given_ahead",false):
		while not last.is_empty():
			var given: Dictionary=w.signals[last]
			if not given.cleared or given.route.is_empty() or given.owner not in ["",other.id]:break
			last=str(given.destination)
			if approached.has(last) or not w.signals.has(last):break
			approached[last]=true
	# Only this station's roads are ever looked up in `locked`, so only the routes
	# that can hold them are looked at (perf, exact; see _locked_roads).
	locked=_locked_roads(w,other,st,approached)
	var free: Array=st.platform_tracks.filter(func(r):return r!=held_edge and not locked.has(r) and occ.get(r,other.id)==other.id and future.owner(r) in ["",other.id] and (both or str(st.platform_details[r].get("lane",own_lane))==own_lane))
	return not preload("res://sim/receiving_berths.gd").roads(w,other,st,other.path[0].edge,direction,free,0,true).is_empty()

## overtaker_has_road's locked roads of st: those in a locked route that is not
## passed over, as the walk over routed_signals() finds them, looking only at the
## signals whose routes can hold them (Planner.road_signals), each as the walk
## sees it: listed in the step's route list (in a step) or with a route (outside
## one). `locked` is only asked has(), so the order it is filled in does not matter.
static func _locked_roads(w: RailWorld,other: Train,st: Dictionary,approached: Dictionary) -> Dictionary:
	var locked:={}
	var planner=w.dispatcher()._planner
	var in_step: bool=w._cache_occupancy
	for road: String in st.platform_tracks:
		for sid: String in planner.road_signals(w,road):
			var sig: Dictionary=w._route_signals.get(sid,{}) if in_step else w.signals.get(sid,{})
			if sig.is_empty() or sig.route.is_empty():continue
			if sig.owner==other.id or (sig.owner.is_empty() and approached.has(sig.id)):continue
			var holds:=false
			for part: Dictionary in sig.route:
				if part.edge==road:holds=true;break
			if holds:
				locked[road]=true
				break
	if RailWorld.verify_native:
		var walked:={}
		for sig: Dictionary in w.routed_signals():
			if sig.owner==other.id or (sig.owner.is_empty() and approached.has(sig.id)):continue
			for part: Dictionary in sig.route:
				if part.edge in st.platform_tracks:walked[part.edge]=true
		var same: bool=walked.size()==locked.size()
		for road in walked:same=same and locked.has(road)
		if not same:w._native_mismatch("locked platform roads at "+str(st.code))
	return locked

static func _passing_road_available(w: RailWorld,other: Train,st: Dictionary,held_edge: String) -> bool:
	var occ:=w.occupancy()
	var direction: int=other.path[0].dir
	var approach: float=(Frames.seen(w.scenery.get("frames",[]),Frames.station_s(st,chainage(w,other),w.scenery.get("frames",[]),direction),chainage(w,other))-chainage(w,other))*direction
	var future=w.dispatcher().future_clearances
	# The passing train runs through on its own side: crossing over to the
	# opposite line's roads would block the other main and crawl at 30 km/h.
	var own_lane: String="D" if direction==1 else "U"
	var both: bool=_single_both(w,st)
	var free: Array=st.platform_tracks.filter(func(r):return r!=held_edge and not occ.has(r) and future.owner(r) in ["",other.id] and (both or str(st.platform_details[r].get("lane",own_lane))==own_lane))
	var compatible:=preload("res://sim/receiving_berths.gd").roads(w,other,st,other.path[0].edge,direction,free,0,true)
	for road: String in compatible:
		var goal:={block=road,direction=direction,s=w.graph.edges[road].length*.5}
		var distance:=w._stop_distance(other.path[0].edge,direction,other.head_s,goal,[])
		if distance<maxf(0,approach)+2000:return true
	return false

static func overtake_in_progress(w: RailWorld, hold: Dictionary) -> bool:
	if hold.get("kind","")!="overtake" or not hold.get("arrived",false):return false
	var other: Train=w.trains.get(hold.get("other",""))
	if other==null or other.service_complete or other.emergency:return false
	if other.path[0].dir!=hold.get("direction",other.path[0].dir):return false
	var engine=w.dispatcher()
	if engine.operator_holds.has(other.id) or engine.inhibited_signals.has(w.next_signal(other).get("id","")):return false
	if other.timetable!=null and other.timetable.at_stop and other.timetable.release_time()-w.clock_seconds()>MAX_HOLD_ETA:return false
	return true

static func _single_both(w: RailWorld,st: Dictionary) -> bool:
	# Ernakulam, where the line continued north joins a mirrored throat: every
	# road serves both directions, as it did when the map ended there.
	if st.get("north_join",false):return true
	return Frames.tracks_beyond(w,st,-1)<2 and Frames.tracks_beyond(w,st,1)<2

static func hold_reason(w: RailWorld,t: Train,approaching: bool=false) -> String:
	if approaching and t.timetable!=null and t.timetable.missed_stop:
		return "Missed stop: %s. Open PROGRESS / F12 to skip this call and continue." % t.timetable.stops[t.timetable.index].name
	if not w.dispatch_holds.has(t.id):return w.dispatch_notices.get(t.id,"") if approaching else ""
	var hold: Dictionary=w.dispatch_holds[t.id]
	if not approaching and station(w,t.path[0].edge).get("code","")!=hold.station:return ""
	var other: Train=w.trains[hold.other]
	var action: String="crosses" if hold.kind=="crossing" else "overtakes"
	return "Expect a wait at %s until %s (%s) %s" % [hold.station,other.service_name,other.id,action]

static func refresh_notices(w: RailWorld) -> void:
	if not w.scenery.get("geographic",false):return
	w.dispatch_notices.clear()
	var occ:=w.occupancy()
	for t: Train in w.active_trains():
		if t.service_complete or w.dispatch_holds.has(t.id):continue
		var ns:=w.next_signal(t)
		if ns.is_empty() or ns.distance>1500 or not w.is_red(ns.id):continue
		var blocker: Train=null
		for option in w.route_options(ns.id):
			for entry in option.edges:
				var section: String=w.single_line_sections.get(entry.edge,"")
				for other: Train in w.active_trains():
					if other==t:continue
					if not section.is_empty() and other.path.any(func(p):return w.single_line_sections.get(p.edge,"")==section and p.dir!=entry.dir):
						blocker=other;break
				if blocker!=null:break
				if occ.has(entry.edge) and occ[entry.edge]!=t.id:blocker=w.trains[occ[entry.edge]];break
			if blocker!=null:break
		if blocker!=null:
			var action:="crosses" if blocker.path[0].dir!=t.path[0].dir else "clears the section"
			w.dispatch_notices[t.id]="Expect a wait here until %s (%s) %s" % [blocker.service_name,blocker.id,action]

## Extra preference cost for a road on the opposite line's side of a double-line
## station: used when this side is full or blocked, never as a first choice.
const OTHER_SIDE_COST := 60.0
## Extra cost for a road that is not one of the platforms a call books
## (`platforms`, the real train's): taken when they are busy, never first.
const OFF_PLATFORM_COST := 150.0
## Rule own_road (27 Dec 2026): what the road a call is booked on is better by than any other. More
## than a main kept clear for a train due through (`keep_main`); nothing for the main while another
## train is to pass here (`decision`). Never a hold: refused, or taken, another will do.
## The booked road counted for nothing before, and the train whose road was then taken waited. The
## same for a train that ends its journey, and for the rake of one that starts.
const OWN_ROAD_GAIN := 150.0

## A road of `st` facing one of the platform numbers in `platforms`.
static func real_platform(st: Dictionary,road: String,platforms: Array) -> bool:
	var detail: Dictionary=st.get("platform_details",{}).get(road,{})
	var numbers: Array=detail.get("platform_numbers",[int(road.get_slice("_P",1))])
	for n in numbers:
		if int(n) in platforms:return true
	return false

## Rule `depot_starts`, at a station with a depot: a service ending there, or an
## empty rake coming out of the depot to start one, takes the highest-numbered
## passenger platform it can have now, one that holds it and is not the platform
## another rake out of a depot is running to. A terminating train's platform must
## leave its outgoing running line free for the move to the depot; a starting
## rake's must reach its next call, and on a double line a road on its own line's
## side comes first. {} keeps the booked road.
static func _highest_platform(w: RailWorld,t: Train,options: Array,stop: Dictionary,st: Dictionary,signal_id: String,starting: bool) -> Dictionary:
	const DepotStarts := preload("res://sim/depot_starts.gd")
	const Berth := preload("res://sim/berth_clearance.gd")
	if not DepotStarts.enabled(w) or not DepotStarts.depot_station(w,st.code):return {}
	var targeted:={}
	# Several lines only: a rake keeps its platform from the rakes of later trains,
	# not from an earlier train's (at Ernakulam Jn the rake of S037, due 10:25 and
	# still in the depot, could not take platform 2 because the rake of L136, due
	# 10:38, had come out for it: it left 10 minutes late).
	var frames: Array=w.scenery.get("frames",[])
	var several: bool=starting and not frames.is_empty() and frames[0].has("net")
	for other: Train in w.active_trains():
		if other==t or not DepotStarts.positioning(other):continue
		if several and (t.timetable.departure<other.timetable.departure or (t.timetable.departure==other.timetable.departure and t.id<other.id)):continue
		targeted[other.timetable.stops[-1 if other.depot.has("service") else 0].block]=true
	var own_lane: String="D" if t.path[0].dir==1 else "U"
	var double: bool=starting # own side first for a start, single line ahead or double
	# (While a shunting move is under way at a station with a yard behind a headshunt, a rake
	# out of a depot holds out for its own side, sim/shunt.gd keep_side.)
	var own_only: bool=starting and w.scenery.has("shunt_yards") and preload("res://sim/shunt.gd").keep_side(w,t,st)
	var ranked:=[]
	var kept_cache:={}
	var own_road: bool=w.dispatcher().rules.get("own_road",false)
	var starts: Dictionary={} if starting else DepotStarts.start_roads(w,st)
	var shut_out=null # the booked road has no way into the yard (asked once, of a rake for one)
	for option in options:
		var last: Dictionary=option.edges[-1]
		if last.edge not in st.platform_tracks or targeted.has(last.edge):continue
		# (Nor a road kept for a train due before this one that starts from it, depot_starts.kept_for_start.)
		if starting and DepotStarts.kept_for_start(w,last.edge,t,kept_cache):continue
		if st.platform_details[last.edge].get("platform_width",0)<=0:continue
		if not starting and not preload("res://sim/turnround.gd").ends_on(w,t,st,last.edge,last.dir,option.edges if st.has("fan_leads") else []):continue
		var own: bool=not double or str(st.platform_details[last.edge].get("lane",own_lane))==("D" if stop.direction==1 else "U")
		if own_only and not own:continue
		# (A terminating rake whose yard lies beyond a headshunt: a road that reaches it, sim/shunt.gd.)
		var yard_side: bool=not starting and w.scenery.has("shunt_yards") and preload("res://sim/shunt.gd").prefers(w,t,st,last.edge,last.dir)
		# (Or that reaches it once the rake has changed ends there, sim/yard_turn.gd.)
		var turn_side: bool=not starting and w.scenery.has("turn_starts")
		if turn_side:yard_side=yard_side or preload("res://sim/yard_turn.gd").leads_in(w,t,st,last.edge,last.dir)
		# (A rake out of a yard through its headshunt: its service's booked platform when it can have it.)
		var booked: bool=starting and t.depot.has("service") and last.edge==str(t.depot.get("booked",""))
		# (Any rake out of a depot: a road of its first call's booked platforms first. The planner
		# lets it have no other while one of those is free (dispatch_planner._booked_platform_ahead),
		# so a rake that preferred another road, its own side's or a higher number, stood in the
		# depot for good: Ernakulam Jn's yard at D reaches platform 1 since the mapped north throat.)
		if own_road and last.edge==(str(t.depot.get("booked","")) if starting else str(stop.block)):booked=true
		if starting and not booked and stop.has("platforms") and real_platform(st,last.edge,stop.platforms):booked=true
		# (Booked on a road without a way into the yard, it takes one that has it first: rule own_road
		# sent rakes from Shoranur empty to Thrissur, 33 km, past the yard they had ended at.)
		if yard_side and own_road and not booked and shut_out==null:shut_out=not options.any(func(o):return o.edges[-1].edge==str(stop.block) and (preload("res://sim/shunt.gd").leads_in(w,t,st,o.edges[-1].edge,o.edges[-1].dir) or (turn_side and preload("res://sim/yard_turn.gd").leads_in(w,t,st,o.edges[-1].edge,o.edges[-1].dir))))
		ranked.append({option=option,last=last,rank=(1000 if own else 0)+((5000 if shut_out==true else 2000) if yard_side else 0)+(4000 if booked else 0)-(5000 if starts.has(last.edge) and last.edge!=str(stop.block) else 0)+int(last.edge.get_slice("_P",1))})
	ranked.sort_custom(func(a,b):return a.rank>b.rank)
	# Rule rake_admitted (27 Dec 2026): the first of them that the dispatcher's checks let it
	# have too. It may take no other road than the one chosen here, so choosing one that they keep
	# from it shut it in the depot: at Shoranur road 1 was "kept, take another" for a train off the
	# Nilambur line and road 5, free as well, was "not the one chosen", from 07:40 on; the
	# train was still there 20 min after its time. With none admitted, the first, whose refusal is told.
	var admitted: bool=starting and signal_id==w.next_signal(t).get("id","") and w.dispatcher().rules.get("rake_admitted",false)
	var first:={}
	for entry in ranked:
		var last: Dictionary=entry.last
		if w.route_reason(signal_id,entry.option.destination)!="":continue
		var goal:=stop.duplicate()
		goal.block=last.edge;goal.s=Berth.marker(w,t,last.edge,last.dir)
		if not Berth.fits(w,t,last.edge,goal.s,last.dir):continue
		if starting:
			# (A rake out of a yard through its headshunt: its service's second call, sim/shunt.gd.)
			var following: Dictionary=t.depot.service.stops[1] if t.depot.has("service") else t.timetable.stops[1]
			# (One that leaves towards the neck turns round at its platform first, sim/shunt.gd.)
			var leaving: int=-int(last.dir) if t.depot.get("turn",false) else int(last.dir)
			if not w._reaches(last.edge,leaving,w.graph.entry_s(last.edge,leaving),following):continue
		var choice:={option=entry.option,stop=goal,hold={}}
		if not admitted or w.dispatcher()._planner.admission_reason(w,t,entry.option).is_empty():return choice
		if first.is_empty():first=choice
	return first

## Whether choose_platform's walk over the options would pass over every one before
## its score: none at this station, with a platform face when stopping, that the
## interlocking would grant now (route_reason). The walk then returns {} whatever
## conflict(), through_due() and the forecast road would say, so they need not be
## asked, when asking them changes nothing: no train moves and nothing is written
## in a dispatcher slice (only while RailWorld.dispatch_memo is on; route_reason
## answers from its memo, and the walk asks it again for the same signal and
## destination), the arrival estimates only keep each train's table of calls (the
## one a later estimate would make), and the one write they can make, the
## forecast gate's claims refreshed by its first valid() after a route was set
## (predictive_dispatch.gd), cannot happen while those claims are current, nor
## when no forecast plan is this train's own or has it as the overtaker (only
## those plans are checked for this train). Otherwise they are asked as before.
static func _no_road(w: RailWorld,t: Train,options: Array,st: Dictionary,stopping: bool,signal_id: String) -> bool:
	var predictive=w.dispatcher().predictive
	if predictive.enabled and predictive._claims_dirty and predictive.involves(t.id):return false
	for option in options:
		var last: Dictionary=option.edges[-1]
		if station(w,last.edge).get("code","")!=st.code:continue
		if stopping and st.platform_details[last.edge].platform_width<=0:continue
		if w.route_reason(signal_id,option.destination)=="":return false
	return true

## Rule loop_for_hold (27 Dec 2026): `conflict` for a train that does not call at st, less an
## overtake it would not be held for there. The loop was taken on the bare word of `conflict`,
## minutes before the train came, and the hold then refused (no road free for the overtaker at
## that moment) or taken back a second later (`maintain`: the forecast has the pass further on):
## a mail and an express went through Ollur's loop at 34 km/h, the main empty, and were not
## overtaken. Without such a decision the train keeps to its main, or waits for it while it is
## far enough off (dispatch_engine._main_clearing), and is asked again as it comes nearer.
static func giving_way(w: RailWorld,t: Train,st: Dictionary) -> Dictionary:
	var decision:=conflict(w,t,st)
	if decision.get("kind","")!="overtake" or not w.dispatcher().rules.get("loop_for_hold",false):return decision
	var predictive=w.dispatcher().predictive
	if predictive.enabled and not decision.get("over_follow",false) and predictive.can_defer(w,t,decision):return {}
	var other: Train=w.trains[decision.other]
	# The loops it might stand in (as in choose_platform): its own side's, where there are any.
	var both:=_single_both(w,st)
	var loops: Array=st.platform_tracks.filter(func(r):return r.get_slice("_P",1).to_int()>(1 if both else 2))
	var own_side: Array=loops.filter(func(r):return str(st.platform_details[r].get("lane",""))==("D" if t.path[0].dir==1 else "U"))
	if not both and not own_side.is_empty():loops=own_side
	if loops.any(func(r):return _passing_road_available(w,other,st,r)):return decision
	return {}

static func choose_platform(w: RailWorld,t: Train,options: Array,stop: Dictionary,signal_id: String="") -> Dictionary:
	if not w.scenery.get("geographic",false) or options.is_empty():return {}
	# Advance preparation can be several automatic signals beyond next_signal.
	# Check these alternatives from their own home, otherwise every platform is
	# rejected and the planner falls back to geometric route length.
	if signal_id.is_empty():signal_id=w.next_signal(t).get("id","")
	var st:=station_ahead(w,options)
	if st.is_empty() or st.through_halt:return {}
	var stopping: bool=station(w,stop.block).get("code","")==st.code
	# An empty rake out of a depot: the highest-numbered platform it can have
	# when its route is set (not necessarily the one in view when it came out).
	if t.depot.get("phase","")=="positioning":return _highest_platform(w,t,options,stop,st,signal_id,true) if stopping else {}
	# Finished services keep their allocated terminal road clear of the main.
	if stopping and t.timetable.index>=t.timetable.stops.size()-1:return _highest_platform(w,t,options,stop,st,signal_id,false)
	# Perf (exact): with no road here that the interlocking would grant now, no
	# option is chosen, whatever the questions below would answer (_no_road).
	if w._memo_on and _no_road(w,t,options,st,stopping,signal_id):
		return {}
	var decision:=conflict(w,t,st) if stopping else giving_way(w,t,st)
	var keep_main: bool=stopping and decision.is_empty() and through_due(w,t,st,stop)
	var forecast_road: String=w.dispatcher().predictive.road(w,t,st.code) if w.dispatcher().predictive.enabled else ""
	# Several lines only: the train's side of the station is judged by its direction
	# on the road itself, not on the road its head is on now. A choice prepared from
	# another line's frame saw the station the wrong way round: a train off the
	# Shoranur chord (running "Up" on the Palakkad line) was sent through Vallathol
	# Nagar on the Up road over two 30 km/h crossovers, its own Down road free (V016,
	# 6 Dec 2026). On one line the two directions are the same.
	var net: Array=w.scenery.get("frames",[])
	var several: bool=not net.is_empty() and net[0].has("net")
	var primary:=1 if _single_both(w,st) or t.path[0].dir==1 else 2
	# (A station with a yard behind a headshunt: the platforms rakes coming out are running to, sim/shunt.gd.)
	var rake_targets: Dictionary=preload("res://sim/shunt.gd").targets(w,str(st.code)) if stopping and (w.scenery.has("shunt_yards") or w.scenery.has("turn_starts")) else {}
	var between: bool=w.dispatcher().rules.get("loop_between",false)
	var starts: Dictionary=preload("res://sim/depot_starts.gd").start_roads(w,st)
	var own_road: bool=w.dispatcher().rules.get("own_road",false)
	var best:={}
	var cost:=INF
	for option in options:
		var last: Dictionary=option.edges[-1]
		if station(w,last.edge).get("code","")!=st.code:continue
		var road: int=int(last.edge.get_slice("_P",1))
		if stopping and st.platform_details[last.edge].platform_width<=0:continue
		# Every road is reachable from both lines through the station crossovers.
		# Prefer this train's own side; a road on the opposite line's side means
		# crossing the other main twice, so it counts as a loop and costs more.
		var facing: int=int(last.dir) if several else int(t.path[0].dir)
		if several:primary=1 if _single_both(w,st) or facing==1 else 2
		var own_lane: String="D" if facing==1 else "U"
		var other_side: bool=not _single_both(w,st) and str(st.platform_details[last.edge].get("lane",own_lane))!=own_lane
		if other_side and road>2 and between and between_mains(w,st,option):other_side=false
		var is_loop: bool=other_side or (road!=primary and (road>2 or _single_both(w,st)))
		if w.route_reason(signal_id,option.destination)!="":continue
		var goal:=stop.duplicate()
		if stopping:
			goal.block=last.edge;goal.s=preload("res://sim/berth_clearance.gd").marker(w,t,last.edge,last.dir)
			if not preload("res://sim/berth_clearance.gd").fits(w,t,last.edge,goal.s,last.dir):continue
		if not w._leads(t,last.edge,last.dir,w.graph.entry_s(last.edge,last.dir),goal):continue
		var score: float=option.cost*.001+(0 if road==primary else 20)+(OTHER_SIDE_COST if other_side else 0.0)
		if not decision.is_empty():score+=-100 if is_loop else 100
		elif keep_main:score+=-60 if is_loop else 60
		if last.edge==forecast_road:score-=400
		# (Not a main it is booked on while another train is to pass it here: it has to get off it. Nor
		# ever the main of the other direction: a service made by hand is booked on the first road. tests/test_loop_between.gd holds both.)
		if own_road and stopping and last.edge==str(stop.block) and not (other_side and road<=2) and (decision.is_empty() or is_loop):score-=OWN_ROAD_GAIN
		# Not the platform a rake coming out of the yard is running to while another will do
		# (Shunt.TARGET_COST): the rake has only the roads that hold it and reach the neck.
		if starts.has(last.edge) and last.edge!=str(stop.block):score+=preload("res://sim/depot_starts.gd").START_COST
		if rake_targets.has(last.edge):score+=preload("res://sim/shunt.gd").TARGET_COST
		if stopping and stop.has("platforms") and not real_platform(st,last.edge,stop.platforms):score+=OFF_PLATFORM_COST
		# A reversing call needs a road worked both ways that leads back to the
		# following call (sim/reversal.gd).
		if stopping and preload("res://sim/reversal.gd").is_reversal(stop):
			var following_index: int=t.timetable.index+(1 if t.timetable.at_stop else 0)+1
			if following_index<t.timetable.stops.size() and not preload("res://sim/reversal.gd").serves(w,t,last.edge,last.dir,t.timetable.stops[following_index]):continue
		if score<cost:
			cost=score
			var hold: Dictionary=decision if is_loop else {}
			if not hold.is_empty() and not _passing_road_available(w,w.trains[hold.other],st,last.edge):hold={}
			best={option=option,stop=goal if stopping else {},hold=hold}
	# Called on the mains only by its booking, and to be passed here: it need not wait for them.
	if between and stopping and not best.is_empty() and not best.hold.is_empty() and stop.has("platforms"):
		best.off_main=st.platform_tracks.all(func(r):return int(r.get_slice("_P",1))<=2 or not real_platform(st,r,stop.platforms))
	return best

## Rule loop_between (27 Dec 2026): is the road this option ends on a loop its train comes to and
## leaves without the opposite main, although it is filed on that side? Tanur and Tirur have one
## loop, between the mains, which leads into both. As a road across the other main it cost an Up
## train about to be passed more than that main itself, so it stood there, on the Down line; or,
## booked on its own main, it stayed on it and the express had to go round by the Down main at
## 29 km/h. Layout only, kept: neither the way in nor the way out touches the track that
## joins either end of the opposite main's road.
static var _between:={}
static func between_mains(w: RailWorld,st: Dictionary,option: Dictionary) -> bool:
	var last: Dictionary=option.edges[-1]
	var key: String="%s|%d|%s|%d" % [last.edge,last.dir,option.edges[0].edge,w.graph.edges.size()]
	if _between.has(key):return _between[key]
	var other: String="%s_P%d" % [st.code,2 if last.dir==1 else 1]
	var result:=false
	if other in st.platform_tracks:
		var way: Array=option.edges.map(func(e):return e.edge)
		var leaves:=false
		for id: String in w._signals_on.get(w._key(last.edge,last.dir),[]):
			if w.is_automatic(id):continue
			for out: Dictionary in w.route_options(id):
				way.append_array(out.edges.map(func(e):return e.edge));leaves=true
		var ends:={}
		for node: String in [w.graph.edges[other].a,w.graph.edges[other].b]:
			for e: String in w.graph.nodes[node].edges:ends[e]=true
		result=leaves and not way.any(func(e):return ends.has(e))
	_between[key]=result
	return result

